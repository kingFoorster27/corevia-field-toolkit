<div align="center">

# Corevia Field Toolkit LITE

**Find out why a PC is slow, bring a camera online or track down a dropped switch link.**

Windows x64 · PowerShell 7 · English and Romanian

[What's new in 9.7.0](#pc-toolkit-970) · [Four themes](#four-ways-to-work) · [Quick start](#quick-start)

[**Download LITE for Windows x64**](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest/download/Corevia-Field-Toolkit-LITE.zip) &nbsp; · &nbsp; [**Get FULL from Corevia**](https://corevia.ro/en/tools/toolkit/) &nbsp; · &nbsp; [9.7 field guide (PDF)](docs/Corevia-Field-Toolkit-LITE-Guide.pdf)

[GPL-3.0-only](LICENSE) &nbsp; / &nbsp; [Build from source](#build-from-source) &nbsp; / &nbsp; [Contribute](CONTRIBUTING.md) &nbsp; / &nbsp; [Report an issue](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new)

</div>

[![PC Toolkit LITE — workstation overview, live CPU, memory and disk charts, and the complete navigation menu](docs/images/pc-toolkit-en-9.7.0.png)](docs/images/pc-toolkit-en-9.7.0.png)

## PC Toolkit 9.7.0

If a workstation is slow after a restart, start with **Smart Diagnosis**. Save a reading before you change anything. After the next restart, take a second reading and compare the two. The same project can hold the camera and switch readings from that visit.

### What's new in 9.7

| On site | What to look for |
| --- | --- |
| A dashboard won't save | **Diagnostics → Recovery** can restore the previous layout. A locked preferences file now triggers a warning instead of a false success. |
| A camera has both Ethernet and Wi-Fi | The ONVIF setup checks which interface owns the selected IP. If there isn't a unique match, the change stops. |
| You're adjusting a camera's focus | Pin a reference frame and restart the preview on the same channel. Switching devices or channels clears the comparison. |
| A MikroTik switch changes ports | NET OPS prefers the board serial when available. Port readings still work if the account can't read that optional field. |
| You're checking a large project | Database health checks and hourly totals run in the background. Results from a previous project are discarded when you switch. |

**Reading the score.** Smart Diagnosis weighs available measurements such as free space, CPU load, memory pressure, device errors and battery capacity. Missing measurements are excluded. Open a finding to investigate it before deciding whether a repair is needed.

[![Smart Diagnosis with simulated PC readings](docs/images/studio-pc-9.7.0.png)](docs/images/studio-pc-9.7.0.png)

**Did the fix help?** Save a reading in **Project / Link**, make your change, then run the check again under similar load. Save the second reading and choose **Before / After**. You can also compare folder sizes, track available temperature sensors and test keyboard, mouse and display colors.

### One project, three tools

1. Open **Project / Link** in each application. Enter the same project name on the same Windows account.
2. In NET OPS, connect to a supported switch and save a current reading. The offline demo cannot be recorded as live data.
3. In Camera Configurator, select a camera, then choose its switch and port manually. Save the association. An uplink can lead to more than one device.
4. Save another switch reading. **Monitor** compares observed changes, port counters and PoE readings when available. Choose **Record every 60 s** in the PC or network monitor to refresh while it stays open.

Each tool has a local symptom assistant and a guided checklist. Opening a step does not mark it complete. Review settings before making changes.

**Privacy:** Project snapshots include device identifiers and may include process names. They are stored in a local SQLite database under `%LOCALAPPDATA%\Corevia\Field-Toolkit\9\projects.db`. Windows protects each payload for the current user. Recent history shows up to 500 records. Diagnostics lets you retain 6,000, 12,000 or 24,000 entries per project. The database is separate from portable preferences. Do not enter credentials as project names. Dashboard presentation mode does not redact other windows.

**Slow startup or an unexpected restart?** Open **Startup is slow** to look for delays, or **Crashes & updates** to review the last 14 days of Windows events. Switch between CPU, memory and disk charts on the dashboard. For a broader check, open the workspace, run **Quick audit** and review **Findings**.

**Setting up a workstation?** In **WinUtil**, browse 237 apps with icons, grouped by category or sorted A–Z. Choose **Selected only** to review your list. **Reset filters** keeps your choices; **Clear selection** removes them from the current section. Use **+ Preset** to add a selection for office, gaming, technician, media or fresh Windows setups. **Check installed** matches local Windows uninstall entries by name. An unmatched app may still be installed.

| Select apps in WinUtil | Check Windows and Office licenses |
| :---: | :---: |
| [![WinUtil catalog with three apps selected](docs/images/winutil-en-9.7.0.png)](docs/images/winutil-en-9.7.0.png) | [![Windows and Office status using demo data](docs/images/licensing-en-9.7.0.png)](docs/images/licensing-en-9.7.0.png) |

**Licensing** checks local activation status without displaying product keys. It links to Windows settings for edition changes and to official installation media. If Setup offers a keyless install, you can activate later. FULL also lets you select an edition from a mounted Windows ISO.

Based on [WinUtil by Chris Titus Tech and contributors](https://github.com/ChrisTitusTech/winutil/tree/26.12.13). The adapted English-language workspace opens in a separate administrator window. [See the integration notes and differences](docs/windows.md) · [Credits and license](docs/images/credits-en-9.7.0.png)

## Four ways to work

Pick a theme when a tool starts. **Dark** is the default for new profiles. Check **Use as default** to skip the prompt on your next launch. Press <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>T</kbd> to change the theme, accent, text size, navigation, spacing or motion.

### PC Toolkit

| Dark · Blue | Vanguard · Mint |
| :---: | :---: |
| [![PC in Dark](docs/images/pc-dark-9.7.0.png)](docs/images/pc-dark-9.7.0.png) | [![PC in Vanguard](docs/images/pc-vanguard-9.7.0.png)](docs/images/pc-vanguard-9.7.0.png) |
| **Relay · Compact** | **Pulse · Violet** |
| [![PC in Relay](docs/images/pc-relay-9.7.0.png)](docs/images/pc-relay-9.7.0.png) | [![PC in Pulse](docs/images/pc-pulse-9.7.0.png)](docs/images/pc-pulse-9.7.0.png) |

<details>
<summary><strong>Compare all four themes in Camera Configurator</strong></summary>

| Dark · Blue | Vanguard · Mint |
| :---: | :---: |
| [![Camera in Dark](docs/images/camera-dark-9.7.0.png)](docs/images/camera-dark-9.7.0.png) | [![Camera in Vanguard](docs/images/camera-vanguard-9.7.0.png)](docs/images/camera-vanguard-9.7.0.png) |
| **Relay · Compact** | **Pulse · Violet** |
| [![Camera in Relay](docs/images/camera-relay-9.7.0.png)](docs/images/camera-relay-9.7.0.png) | [![Camera in Pulse](docs/images/camera-pulse-9.7.0.png)](docs/images/camera-pulse-9.7.0.png) |

</details>

<details>
<summary><strong>Compare all four themes in NET OPS</strong></summary>

| Dark · Blue | Vanguard · Mint |
| :---: | :---: |
| [![Net in Dark](docs/images/net-dark-9.7.0.png)](docs/images/net-dark-9.7.0.png) | [![Net in Vanguard](docs/images/net-vanguard-9.7.0.png)](docs/images/net-vanguard-9.7.0.png) |
| **Relay · Compact** | **Pulse · Violet** |
| [![Net in Relay](docs/images/net-relay-9.7.0.png)](docs/images/net-relay-9.7.0.png) | [![Net in Pulse](docs/images/net-pulse-9.7.0.png)](docs/images/net-pulse-9.7.0.png) |

</details>

### Shortcuts and preferences

Press <kbd>Ctrl</kbd> + <kbd>K</kbd> to search the current app in English or Romanian. Try `battery`, `ONVIF` or `retea`. Use ↑ and ↓ to select, Enter to open and Esc to clear the search. With no search active, Esc returns to the workspace.

- **Simple** starts with common tasks. Switch to **Advanced** to browse the rest. Star a tool to keep it in **Pinned**. Undo restores the previous dashboard layout after a reset, even after restarting the app. It does not undo changes made to a PC or device.
- **Presentation** hides device details on the dashboard only. Check other windows, screenshots and reports before sharing.
- **Portable preferences:** create an empty `Corevia.portable` file next to the three application folders before launch. The tools will store appearance, language and dashboard preferences there. This does not move logs or credentials.

## Choose a tool

| What are you troubleshooting? | Open | First check |
| --- | --- | --- |
| A workstation takes several minutes to start. | **PC Toolkit** | Run **Quick audit**, review **Findings**, then open **Field Mode → Startup analysis**. |
| A newly installed camera needs an address. | **Camera Configurator** | Use **Quick discovery**, confirm the device identity and open its web console. Check existing settings before applying changes. |
| A camera keeps dropping offline. | **NET OPS** | Compare link speed, error counters and PoE readings on the camera's port. Select **Offline switch demo** to try the dashboard without a router. |

**Camera Configurator:** select a device and enter its credentials to preview JPEG frames without saving them to disk. Use − / + to switch channels on compatible Dahua and Hikvision devices. Generic ONVIF preview uses the first profile. This is a periodic still image, not a video stream. Open **Device dashboard** to compare in-memory frames, review configured ONVIF values and see clock offsets after reading them in Field Mode.

**NET OPS:** open the offline switch demo to inspect eight simulated ports. With a supported device, check the age of the last reading before interpreting traffic or power usage. The dashboard flags old readings after a connection failure. In **Virtual switch**, select a port for traffic, PoE and link changes. Click **Wi-Fi heatmap** to enter measured signal percentages in a session-only floor grid.

| Device dashboard | Virtual switch |
| :---: | :---: |
| [![Camera workspace](docs/images/studio-camera-9.7.0.png)](docs/images/studio-camera-9.7.0.png) | [![Virtual switch in offline demo mode](docs/images/studio-net-9.7.0.png)](docs/images/studio-net-9.7.0.png) |

| Camera Configurator | NET OPS |
| :---: | :---: |
| [![Camera inventory and network settings using documentation addresses](docs/images/camera-configurator-en-9.7.0.png)](docs/images/camera-configurator-en-9.7.0.png) | [![NET OPS in offline demo mode showing link speed, traffic and PoE for eight simulated MikroTik ports](docs/images/net-ops-en-9.7.0.png)](docs/images/net-ops-en-9.7.0.png) |

<details>
<summary><strong>Field Mode: record an intermittent slowdown</strong></summary>

In PC Toolkit, press <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>K</kbd> and choose **Black Box · PC**. Record a short session while reproducing the problem. Compare CPU, memory and disk activity around the time you noticed the slowdown.

![Field Mode showing a sample CPU recording](docs/images/field-mode-en-9.7.0.png)

Recordings can include process names. Review them before sharing.

</details>

## LITE or FULL?

**LITE** is open source. The [GitHub download](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest) contains three standalone applications, their PowerShell runtime scripts and dependencies. You can start them without elevation. LITE can still change device settings.

**Need the FULL edition?** [Get Corevia Technician Suite from Corevia](https://corevia.ro/en/tools/toolkit/). The separate, free proprietary suite includes a unified launcher, Recovery and FULL tools. Check the version on the site before downloading; the two editions ship independently.

## Quick start

1. Download **Corevia-Field-Toolkit-LITE.zip** from [Releases](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest), not the automatically generated source archives.
2. Compare the ZIP's SHA-256 with [SHA256SUMS.txt](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest/download/SHA256SUMS.txt). Extract the entire archive to a new writable folder.
3. Launch the tool you need. Keep its folder intact.

| Folder | Application |
| --- | --- |
| `Corevia-PC-Toolkit-9.7.0` | `Corevia PC Toolkit LITE.exe` |
| `Corevia-Camera-Configurator` | `Corevia Camera Configurator LITE.exe` |
| `Corevia-NET-OPS` | `Corevia NET OPS.exe` |

The main dashboards start in **English**. Select **EN / ro** or press <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>L</kbd> to switch to Romanian. Your preference applies to other tools on their next launch. The same setting controls prompts, tooltips and HTML reports. Device messages and raw data retain their original format.

### Compatibility

- **Windows x64**, tested with PowerShell 7 x64. The modern embedded browser uses Microsoft Edge WebView2 Runtime.
- **NET OPS** supports MikroTik RouterOS 7 over HTTPS with a trusted certificate. Other vendors may expose a subset of data over SNMP.
- **Camera Configurator** supports Dahua, Hikvision and compatible ONVIF devices. Available controls depend on firmware and permissions.

> [!IMPORTANT]
> Corevia executables and scripts are unsigned. If blocked by policy, contact your administrator. Do not disable security controls. A checksum detects differences but does not authenticate the publisher.

## Build from source

Use a Windows x64 desktop with PowerShell 7 x64 and the .NET Framework 4.x C# compiler. From the repository root in PowerShell:

```powershell
.\Build.ps1 -Test
```

The build checks the SHA-256 hashes of the pinned WinUtil source and WebView2 SDK, compiles three LITE launchers and produces a Windows ZIP and checksums under `artifacts/`. The optional tests run the launchers from a separate extracted copy. See [building and testing](CONTRIBUTING.md#build-and-test) for offline builds.

| Source | Entry point | What it covers |
| --- | --- | --- |
| [PC Toolkit](src/pc) | [MaintenanceTool.ps1](src/pc/MaintenanceTool.ps1) | Diagnostics, WinUtil and Windows licensing |
| [Camera Configurator](src/camera) | [CameraConfigurator.ps1](src/camera/CameraConfigurator.ps1) | Device inventory, configuration and embedded console |
| [NET OPS](src/net) | [NetworkToolkit.ps1](src/net/NetworkToolkit.ps1) | RouterOS, port monitoring and network checks |

## License and support

Corevia Field Toolkit LITE is licensed under the [GNU General Public License, version 3 only](LICENSE). You may use, modify, redistribute and sell copies under its terms. When redistributing binaries, meet the license's corresponding source requirements. The software comes without warranty.

The licenses of older release archives and the separate FULL edition have not changed. See [notices and third-party components](NOTICE.md).

Use only on systems you have permission to manage. Back up settings before changes. All screenshots here use simulated data.

[Report an issue](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new) with the tool name, Windows version and steps to reproduce it. Keep credentials, IP addresses, serial numbers, client details and raw logs out of public issues. For private correspondence, email [contact@corevia.ro](mailto:contact@corevia.ro).
