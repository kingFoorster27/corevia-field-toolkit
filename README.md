<div align="center">

# Corevia Field Toolkit LITE

**Open-source Windows diagnostics, CCTV setup and network monitoring for field technicians**

[**Download LITE for Windows x64**](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest/download/Corevia-Field-Toolkit-LITE.zip) &nbsp; · &nbsp; [**Get FULL from Corevia**](https://corevia.ro/en/tools/toolkit/) &nbsp; · &nbsp; [Illustrated guide](docs/Corevia-Field-Toolkit-LITE-Guide.pdf)

[GPL-3.0-only](LICENSE) &nbsp; / &nbsp; [Build from source](#build-from-source) &nbsp; / &nbsp; [Contribute](CONTRIBUTING.md) &nbsp; / &nbsp; [Report an issue](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new)

</div>

[![NET OPS in offline demo mode showing link speed, traffic and PoE for eight simulated MikroTik ports](docs/images/net-ops-en-5.6.0.png)](docs/images/net-ops-en-5.6.0.png)

## Choose a tool

| What are you troubleshooting? | Open | First check |
| --- | --- | --- |
| A workstation takes several minutes to start. | **PC Toolkit** | Run **Quick audit**, review **Findings**, then open **Field Mode → Startup analysis**. |
| A newly installed camera needs an address. | **Camera Configurator** | Use **Quick discovery**, confirm the device identity and open its web console. Check existing settings before applying changes. |
| A camera keeps dropping offline. | **NET OPS** | Compare link speed, error counters and PoE readings on the camera's port. Select **Offline demo** to try the dashboard without a router. |

| PC Toolkit | Camera Configurator |
| :---: | :---: |
| [![Workstation overview with CPU, memory and disk charts](docs/images/pc-toolkit-en-5.6.0.png)](docs/images/pc-toolkit-en-5.6.0.png) | [![Camera inventory and network settings using documentation addresses](docs/images/camera-configurator-en-5.6.0.png)](docs/images/camera-configurator-en-5.6.0.png) |

<details>
<summary><strong>Field Mode: record an intermittent slowdown</strong></summary>

In PC Toolkit, press <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>K</kbd> and choose **Black Box · PC**. Record a short session while reproducing the problem. Compare CPU, memory and disk activity around the time you noticed the slowdown.

![Field Mode showing a sample CPU recording](docs/images/field-mode-en-5.6.0.png)

Recordings can include process names. Review them before sharing.

</details>

## LITE or FULL?

**LITE** is open source starting with [v5.6.1-lite](https://github.com/kingFoorster27/corevia-field-toolkit/releases/tag/v5.6.1-lite). The [GitHub download](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest) contains three standalone applications, their PowerShell runtime scripts and dependencies. You can start them without elevation. LITE can still change device settings.

**Need the FULL edition?** [Download Corevia Technician Suite from the official website](https://corevia.ro/en/tools/toolkit/). This separate, free proprietary edition includes the unified launcher, Recovery and FULL tools. Website releases are versioned separately and may have a different interface language.

## Quick start

1. Download **Corevia-Field-Toolkit-LITE.zip** from [Releases](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest), not the automatically generated source archives.
2. Compare the ZIP's SHA-256 with [SHA256SUMS.txt](https://github.com/kingFoorster27/corevia-field-toolkit/releases/latest/download/SHA256SUMS.txt). Extract the entire archive to a new writable folder.
3. Launch the tool you need. Keep its folder intact.

| Folder | Application |
| --- | --- |
| `Corevia-PC-Toolkit-5.5.1` | `Corevia PC Toolkit LITE.exe` |
| `Corevia-Camera-Configurator` | `Corevia Camera Configurator LITE.exe` |
| `Corevia-NET-OPS` | `Corevia NET OPS.exe` |

The main dashboards start in **English**. Select **EN / ro** or press <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>L</kbd> to switch to Romanian. Your preference applies to other tools on their next launch. Some secondary dialogs, diagnostic messages and reports remain in Romanian.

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

The build verifies a pinned WebView2 SDK package from NuGet, compiles three LITE launchers and produces a Windows ZIP and checksums under `artifacts/`. The optional tests run the launchers from a separate extracted copy. See [building and testing](CONTRIBUTING.md#build-and-test) for offline builds.

| Source | Entry point | What it covers |
| --- | --- | --- |
| [PC Toolkit](src/pc) | [MaintenanceTool.ps1](src/pc/MaintenanceTool.ps1) | PC diagnostics, health and performance |
| [Camera Configurator](src/camera) | [CameraConfigurator.ps1](src/camera/CameraConfigurator.ps1) | Device inventory, configuration and embedded console |
| [NET OPS](src/net) | [NetworkToolkit.ps1](src/net/NetworkToolkit.ps1) | RouterOS, port monitoring and network checks |

## License and support

Corevia Field Toolkit LITE is licensed under the [GNU General Public License, version 3 only](LICENSE). You may use, modify, redistribute and sell copies under its terms. When redistributing binaries, meet the license's corresponding source requirements. The software comes without warranty.

The licenses of older release archives and the separate FULL edition have not changed. See [notices and third-party components](NOTICE.md).

Use only on systems you have permission to manage. Back up settings before changes. All screenshots here use simulated data.

[Report an issue](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new) with the tool name, Windows version and steps to reproduce it. Keep credentials, IP addresses, serial numbers, client details and raw logs out of public issues. For private correspondence, email [contact@corevia.ro](mailto:contact@corevia.ro).
