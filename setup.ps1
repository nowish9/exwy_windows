<#
.SYNOPSIS
  Applies the Windows settings in settings.json. Safe to run repeatedly.
.EXAMPLE
  .\setup.ps1                Apply settings (old values are backed up first)
  .\setup.ps1 -Check         Only show what differs; changes nothing
  .\setup.ps1 -InstallApps   Apply settings and install the apps in apps.json
  .\setup.ps1 -Restore       Put back the values saved on this PC before the first run
#>
param([switch]$Check, [switch]$InstallApps, [switch]$Restore)

$ErrorActionPreference = 'Stop'
$config     = Get-Content "$PSScriptRoot\settings.json" -Raw | ConvertFrom-Json
$plan       = $config.power.plan
$backupFile = "$PSScriptRoot\backups\$env:COMPUTERNAME.json"

function Invoke-PowerCfg {
    $out = & powercfg.exe $args
    if ($LASTEXITCODE -ne 0) { throw "powercfg $args failed (exit code $LASTEXITCODE)" }
    $out
}
function Get-ActivePlan {
    [regex]::Match((Invoke-PowerCfg /getactivescheme), '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}').Value
}
function Get-PlanValue($s) {
    # The last two hex numbers are the AC and DC values, in any display language
    $hex = [regex]::Matches((Invoke-PowerCfg /query $plan $s.group $s.setting) -join "`n", '0x[0-9a-f]{8}')
    [Convert]::ToInt64($hex[$hex.Count - 2].Value, 16)
}
function Set-PlanValue($group, $setting, $value) {
    Invoke-PowerCfg /setacvalueindex $plan $group $setting $value | Out-Null
}
function Get-RegValue($r) {
    $key = Get-Item -LiteralPath $r.path -ErrorAction SilentlyContinue
    if ($key) { $key.GetValue($r.name, $null) }
}
function Set-RegValue($r) {
    if (-not (Test-Path -LiteralPath $r.path)) { New-Item -Path $r.path -Force | Out-Null }
    $value = if ($r.type -eq 'Binary') { , [byte[]]$r.value } else { $r.value }
    New-ItemProperty -LiteralPath $r.path -Name $r.name -PropertyType $r.type -Value $value -Force | Out-Null
}

# High performance is hidden or missing on some PCs; recreate it from the built-in template
if (-not $Check -and -not ((Invoke-PowerCfg /list) -match $plan)) {
    Invoke-PowerCfg /duplicatescheme $plan $plan | Out-Null
}

if ($Restore) {
    if (-not (Test-Path $backupFile)) { throw "No backup for this PC: $backupFile" }
    $b = Get-Content $backupFile -Raw | ConvertFrom-Json
    foreach ($p in $b.planValues) { Set-PlanValue $p.group $p.setting $p.value }
    Invoke-PowerCfg /setactive $b.activePlan | Out-Null
    foreach ($r in $b.registry) {
        if ($null -ne $r.value) { Set-RegValue $r }
        elseif ($null -ne (Get-RegValue $r)) { Remove-ItemProperty -LiteralPath $r.path -Name $r.name }
    }
    Write-Host 'Restored. Sign out and back in to finish.'
    return
}

# Keep the original values: existing backup entries are never overwritten, only new ones added
if (-not $Check) {
    $old = if (Test-Path $backupFile) { Get-Content $backupFile -Raw | ConvertFrom-Json }
    $planValues = @(foreach ($s in $config.power.settings) {
        $seen = $old.planValues | Where-Object { $_.group -eq $s.group -and $_.setting -eq $s.setting }
        if ($seen) { $seen } else { [pscustomobject]@{ group = $s.group; setting = $s.setting; value = Get-PlanValue $s } }
    })
    $registry = @(foreach ($r in $config.registry) {
        $seen = $old.registry | Where-Object { $_.path -eq $r.path -and $_.name -eq $r.name }
        if ($seen) { $seen } else { [pscustomobject]@{ path = $r.path; name = $r.name; type = $r.type; value = Get-RegValue $r } }
    })
    $activePlan = if ($old) { $old.activePlan } else { Get-ActivePlan }
    New-Item -ItemType Directory -Force (Split-Path $backupFile) | Out-Null
    [pscustomobject]@{ activePlan = $activePlan; planValues = $planValues; registry = $registry } |
        ConvertTo-Json -Depth 5 | Set-Content $backupFile -Encoding UTF8
}

$script:different = 0
function Sync-Setting($label, $current, $wanted, [scriptblock]$apply, [scriptblock]$read) {
    if ("$current" -eq "$wanted") { Write-Host "  ok       $label"; return }
    $shown = if ($null -eq $current) { 'not set' } else { $current }
    if (-not $Check) {
        & $apply
        if ("$(& $read)" -eq "$wanted") { Write-Host "  changed  $label ($shown -> $wanted)" -ForegroundColor Green; return }
    }
    $script:different++
    Write-Host "  DIFFERS  $label (is $shown, want $wanted)" -ForegroundColor Yellow
}

Write-Host 'Power'
if ((Invoke-PowerCfg /list) -match $plan) {
    foreach ($s in $config.power.settings) {
        Sync-Setting $s.why (Get-PlanValue $s) $s.value { Set-PlanValue $s.group $s.setting $s.value } { Get-PlanValue $s }
    }
}
Sync-Setting "Plan: $($config.power.planName)" (Get-ActivePlan) $plan { Invoke-PowerCfg /setactive $plan | Out-Null } { Get-ActivePlan }

Write-Host 'Registry'
foreach ($r in $config.registry) {
    Sync-Setting "$($r.why) [$($r.name)]" (Get-RegValue $r) $r.value { Set-RegValue $r } { Get-RegValue $r }
}

if ($InstallApps -and -not $Check) {
    Write-Host 'Apps'
    $apps = Get-Content "$PSScriptRoot\apps.json" -Raw | ConvertFrom-Json
    foreach ($app in $apps) {
        $wingetArgs = @('install', '--id', $app.id, '--exact', '--source', 'winget', '--no-upgrade',
                        '--accept-package-agreements', '--accept-source-agreements')
        if ($app.location) { $wingetArgs += '--location', $app.location }
        & winget.exe @wingetArgs
        # -1978335135 = already installed
        if ($LASTEXITCODE -notin 0, -1978335135) {
            $script:different++
            Write-Host "  FAILED   $($app.id) (exit code $LASTEXITCODE)" -ForegroundColor Yellow
        }
    }
}

# RAM running below its rated speed can only be fixed in the BIOS, so just report it
$ram = Get-CimInstance Win32_PhysicalMemory
Write-Host "RAM: $(($ram.ConfiguredClockSpeed | Sort-Object -Unique) -join '/') MT/s ($(($ram.PartNumber.Trim() | Sort-Object -Unique) -join ', '))"

if ($script:different) { Write-Host "$($script:different) item(s) not as wanted." -ForegroundColor Yellow; exit 1 }
Write-Host 'Everything matches.' -ForegroundColor Green
if (-not $Check) { Write-Host 'Sign out and back in for the visual changes to take full effect.' }
