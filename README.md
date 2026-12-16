# exwy_windows

Windows 11 setup for my desktop (Ryzen 7 5800X3D, GTX 1070, 32 GB RAM, SATA SSD).

## New PC or fresh Windows

1. Get this repo onto the PC (clone it, or download the ZIP from GitHub).
2. In PowerShell, in the repo folder, apply the settings and install the apps:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup.ps1 -InstallApps
   ```

3. Sign out and back in.
4. Do the manual steps below.

Run it as your normal user, not as administrator. App installers may ask for permission.

## Commands

| Command | What it does |
| --- | --- |
| `setup.ps1` | Apply settings; old values are saved to `backups\` first |
| `setup.ps1 -Check` | Show what differs, change nothing |
| `setup.ps1 -InstallApps` | Also install the apps |
| `setup.ps1 -Restore` | Put back this PC's original values |

## Files

- `settings.json`: power, mouse, keyboard and registry settings. Edit this to change the setup.
  Windows stays in English (`en-US`) with only the Italian keyboard. Mouse speed is 1-20.
- `apps.json`: winget apps to install.
- `backups\`: each PC's original values. Not committed.

## Manual steps

- **RAM speed (BIOS):** the RAM runs at 2133 MT/s, but the sticks are rated 3000 and 3200.
  In the ASUS BIOS (press Del at startup), turn on D.O.C.P. and choose 3000, since the slower
  pair sets the limit. The two kits are mixed, so run a memory test afterwards. If the PC is
  unstable or doesn't start, go back to Auto.
- **GPU driver:** install the current NVIDIA driver for the GTX 1070 from nvidia.com.
- **Sleep:** automatic sleep is off because this PC crashed both times it tried to sleep
  (17 Dec 2026, "Kernel-Power 41"). Don't use Start > Sleep until that is fixed. `-Restore` goes
  back to the Balanced plan, which sleeps after 15 minutes, so turn sleep off there too.
- **Network:** use an Ethernet cable if possible. Otherwise try the built-in Wi-Fi 6 card
  ("Wi-Fi 2", needs the motherboard antennas) instead of the USB adapter.
- **Razer Cortex:** not in `apps.json`; install it from razer.com if wanted.

## Left alone on purpose

Defender, firewall, Windows Update, SysMain, search indexing and the page file. Turning them off
costs security or stability for little or no speed on this hardware.
