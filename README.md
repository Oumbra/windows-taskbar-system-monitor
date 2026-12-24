# Windows Taskbar System Monitor

Live CPU, GPU, fan, memory and network readings, shown as small tiles directly in the Windows 11 taskbar.

![The eight tiles in the taskbar, next to the notification area](docs/preview.png)

One double-click installs everything and gives the same display, in the same place, on any compatible PC.

## Contents

**Getting started**

- [What it does](#what-it-does)
- [What it uses](#what-it-uses)
- [Requirements](#requirements)
- [Install](#install)
- [Update](#update)
- [Uninstall](#uninstall)
- [Troubleshooting](#troubleshooting)

**Advanced**

- [Architecture](#architecture)
- [Repository layout](#repository-layout)
- [What the installer does](#what-the-installer-does)
- [Sensor detection](#sensor-detection)
- [Settings](#settings)
- [Customize the tiles](#customize-the-tiles)
- [Design decisions](#design-decisions)
- [Versions](#versions)
- [Security](#security)
- [Known limitations](#known-limitations)
- [Licenses](#licenses)

---

## What it does

Hardware monitors usually show their readings in a desktop overlay, which other windows hide. This project puts them in the taskbar, just left of the notification area, so they stay visible as long as the taskbar does.

| Tile | Shows | Color |
| --- | --- | --- |
| CPU Temp | Processor temperature, in °C | Orange |
| CPU Load | Processor usage, averaged over 4 seconds | Blue |
| CPU Fan | Processor fan speed | Green |
| GPU Temp | Graphics card temperature, in °C | Orange |
| GPU Load | Graphics card usage, averaged over 4 seconds | Blue |
| GPU Fan | Graphics card fan speed | Green |
| RAM | Memory in use | Purple |
| Network | Upload and download speed, added together | Yellow |

Readings refresh every second. A dash (`–`) means the PC does not provide that reading.

The monitor starts by itself when you sign in, without a User Account Control (UAC) prompt.

## What it uses

| Tool | Role here |
| --- | --- |
| [TrafficMonitor](https://github.com/zhongyang219/TrafficMonitor) | Host program: places a window in the taskbar and collects the readings |
| [HardwareMonitor plugin](https://github.com/zhongyang219/TrafficMonitorPlugins) | Gives TrafficMonitor the fan speeds |
| [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor) | Library that reads the hardware sensors |
| [PawnIO](https://github.com/namazso/PawnIO) | Signed driver that gives the library access to the CPU and motherboard sensors |
| Tuiles plugin ([source](src/Tuiles.cpp)) | Written for this project: draws the tiles ("tuiles" is French for "tiles") |
| [Visual C++ Runtime](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist) | Microsoft component that TrafficMonitor needs |

Exact versions are listed under [Versions](#versions).

## Requirements

- Windows 11, x64. Windows 10 is untested, and ARM PCs are not supported.
- An administrator account, because reading the sensors requires it.
- An internet connection, only if Visual C++ Runtime is missing.

## Install

1. Download this repository (**Code > Download ZIP**) and extract it, or clone it.
2. Double-click `install.cmd`.
3. Accept the UAC prompt.

The tiles appear on the right side of the taskbar. The installer prints its messages in French; success ends with `Installation terminée`, and failure with `ÉCHEC` followed by the reason.

Files go to `C:\Program Files\TrafficMonitor`. To choose another folder:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -InstallDir "D:\Apps\TrafficMonitor"
```

The folder must be empty, new, or already contain this monitor.

## Update

Get the latest version of this repository and run `install.cmd` again. It finds the existing installation and replaces it. The previous settings are saved next to the new ones with a `.bak` extension.

## Uninstall

Double-click `uninstall.cmd` and accept the UAC prompt. This removes the automatic start and the installation folder, including its settings.

PawnIO and Visual C++ Runtime stay installed, because other programs may use them. You can remove them from **Settings > Apps > Installed apps** if nothing else needs them.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| The installation fails | Read the message after `ÉCHEC`, then the log: `%TEMP%\windows-taskbar-system-monitor.log` |
| `Fichier manquant` or `Fichier modifié` | The copy is incomplete, or the antivirus removed a file. Download the repository again |
| `Un autre TrafficMonitor tourne déjà` | Another copy of TrafficMonitor is running. Close it, then run the installer again |
| No tiles after signing in | Open Task Scheduler and run the task `TrafficMonitor (barre des taches)` |
| CPU Temp and CPU Fan both show `–` | The driver is probably stopped. Run `sc query PawnIO`: the state should be `RUNNING`. If not, restart Windows |
| Only a fan shows `–` | The PC does not report that fan, which is common on laptops |
| CPU Fan shows the wrong fan | See [Sensor detection](#sensor-detection) |
| Text is hard to read | The colors are designed for a dark or colored taskbar, not a light one. See [Customize the tiles](#customize-the-tiles) |
| Tiles cover taskbar icons | They need about 550 px at 100% scaling. Unpin some icons |
| Values differ from another monitor | Small gaps are normal. See [Design decisions](#design-decisions) for how each value is measured |

If the problem remains, open an issue with the installation log. It contains your Windows user name and PC name, so remove them first.

---

# Advanced

## Architecture

```mermaid
flowchart TD
    A[Sign-in] --> B[Scheduled task, elevated]
    B -->|1. starts| C[PawnIO driver]
    B -->|2. starts| D[TrafficMonitor.exe]
    C --> E[LibreHardwareMonitorLib]
    E -->|temperatures| D
    E -->|fan speeds| F[HardwareMonitor plugin]
    D -->|loads, temperatures, network| G[Tuiles plugin]
    F -->|fan speeds| G
    G --> H[Tiles in the taskbar]
```

- **Scheduled task**: `TrafficMonitor (barre des taches)` runs 5 seconds after sign-in with the highest privileges.
- **Tuiles plugin**: one TrafficMonitor item that draws all eight tiles. It gets most readings from TrafficMonitor, the fan speeds from the HardwareMonitor plugin loaded in the same process, and memory usage from Windows.
- **Translucent background**: TrafficMonitor offers no real transparency here. The plugin reads the taskbar color just above and below the tiles, then draws a white veil over it. The tiles therefore follow the wallpaper and accent color.

## Repository layout

| Path | Content |
| --- | --- |
| `install.cmd`, `install.ps1` | Installation and update |
| `uninstall.cmd`, `uninstall.ps1` | Removal |
| `detecter-capteurs.ps1` | Sensor detection, called by the installer |
| `app/` | TrafficMonitor, its plugins and their libraries |
| `config/config.ini` | Settings template |
| `prerequis/` | Official PawnIO installer |
| `src/` | Source code of the Tuiles plugin, with its preview tool |
| `licences/` | Licenses of bundled components |
| `SHA256SUMS.txt`, `maj-sommes.ps1` | File checksums, and the script that regenerates them |

## What the installer does

1. Checks the PC, then compares every packaged file with `SHA256SUMS.txt`.
2. Installs Visual C++ Runtime if it is missing. It is downloaded from Microsoft and its signature is checked.
3. Installs PawnIO if it is missing, after checking its signature, then starts it.
4. [Detects the sensors](#sensor-detection).
5. Stops the running monitor, backs up its settings and copies the files.
6. Writes the settings for this PC.
7. Restricts the folder to administrators (see [Security](#security)).
8. Creates the scheduled task and starts the monitor.

## Sensor detection

Sensor names depend on the hardware, so the installer picks them on each PC:

| Reading | Choice, in order |
| --- | --- |
| CPU temperature | `Core (Tctl/Tdie)`, `Core (Tctl)`, `Core (Tdie)`, `CPU Package`, `Core Average`, `Core Max`, then the first one found |
| CPU fan | Named `CPU Fan`, then any name containing `CPU`, then the first fan that is spinning |
| GPU fan | First fan of the NVIDIA card, then AMD, then Intel |

In the last CPU fan case, the installer warns you and lists every fan it found. To choose another one:

1. Quit TrafficMonitor.
2. As an administrator, open `plugins\HardwareMonitor.ini` and `plugins\Tuiles.ini` in the installation folder.
3. Replace the fan identifier in **both** files with one from the installer's list.
4. Run the scheduled task again.

Running the installer again overwrites this change.

## Settings

| File, in the installation folder | Content |
| --- | --- |
| `config.ini` | TrafficMonitor settings: position, refresh rate, CPU sensor |
| `plugins\HardwareMonitor.ini` | Fans to read |
| `plugins\Tuiles.ini` | Fans shown in the tiles |
| `global_cfg.ini` | Keeps all settings in the installation folder |

Right-click the tiles to open TrafficMonitor's own menu. Quit TrafficMonitor before editing a file by hand, because it may overwrite your changes.

To apply a setting to every PC, change `config/config.ini` in this repository, run `maj-sommes.ps1`, then run the installer. Keep the `{{CPU_SENSOR}}` placeholder: the installer fills it in.

## Customize the tiles

Colors, sizes, labels and order are defined in [`src/Tuiles.cpp`](src/Tuiles.cpp). Building it requires [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/) with the C++ x64 tools.

1. Edit `src/Tuiles.cpp`.
2. Run `src\build.cmd test`. This rebuilds the plugin into `app\plugins\` and draws a preview in `src\out\apercu.png`.
3. Run `maj-sommes.ps1` to update the checksums. Otherwise the installer rejects the new file.
4. Run `install.cmd`.

TrafficMonitor limits the tiles to 32 px in height at 100% scaling.

## Design decisions

- **Newer sensor library.** TrafficMonitor 1.86 ships with LibreHardwareMonitor 0.9.4, which relies on WinRing0, a driver with known vulnerabilities. This package uses version 0.9.6, which relies on PawnIO. TrafficMonitor's author does not provide this combination.
- **Update check turned off.** Updating TrafficMonitor by itself could bring the old library back.
- **CPU temperature sensor.** On AMD Ryzen, the package reads `Tctl/Tdie`, the processor's reference temperature. With its default setting, TrafficMonitor may fall back to a per-chiplet sensor that jumps much more.
- **CPU load.** The tile shows actual busy time. TrafficMonitor's default counter, `% Processor Utility`, also rises with turbo frequency, so Task Manager may show a higher number.
- **Averaging.** CPU and GPU loads are averaged over 4 seconds to stay readable. Very short peaks are less visible.

## Versions

| Component | Version |
| --- | --- |
| TrafficMonitor | 1.86, x64 standard edition |
| HardwareMonitor plugin | 1.00 |
| LibreHardwareMonitorLib | 0.9.6 |
| PawnIO | 2.2.0 |
| Tuiles plugin | 1.0 |

## Security

- **The monitor runs as an administrator.** Sensors cannot be read otherwise. The scheduled task starts it without a UAC prompt.
- **The installation folder is writable by administrators only.** Without this, malware running under your account could replace a file and gain administrator rights at the next sign-in.
- **Some bundled files are not signed**, including TrafficMonitor, LibreHardwareMonitor and the Tuiles plugin. `SHA256SUMS.txt` detects a damaged or incomplete copy. It does not prove where the files come from.

## Known limitations

- Tested on one PC: Windows 11, AMD Ryzen 7 5800X3D, NVIDIA GeForce RTX 5070 Ti. Installing the prerequisites on a clean PC and uninstalling have not been tested yet.
- The tiles appear on the main screen's taskbar only.
- Installer messages are in French.

## Licenses

Bundled components keep their own licenses:

| Component | License |
| --- | --- |
| TrafficMonitor | [Anti-996 License](licences/LICENSE-TrafficMonitor.txt) |
| HardwareMonitor plugin | [MIT](licences/LICENSE-TrafficMonitorPlugins.txt) |
| LibreHardwareMonitor | [MPL 2.0](licences/LICENSE-LibreHardwareMonitor.txt) |
| PawnIO | [GPL 2.0 or later, with exceptions](https://github.com/namazso/PawnIO#license) |

The other libraries in `app/` are dependencies of LibreHardwareMonitor and have their own licenses too. No license has been chosen yet for this project's own code.
