# Corevia Field Toolkit LITE

**Three Windows tools for field technicians:** diagnose a slow PC, configure a CCTV camera and check network ports. Free for personal and professional use. No Corevia account required.

[**Download LITE 5.5.2 · ZIP · 3.27 MiB**](https://github.com/kingFoorster27/corevia-field-toolkit/raw/refs/heads/main/downloads/Corevia-Field-Toolkit-LITE-5.5.2.zip) · [Română](README.md) · [PDF guide in Romanian](docs/ghid-field-toolkit.pdf) · [Corevia](https://corevia.ro/instrumente/toolkit/)

![NET OPS LITE showing an offline demo with eight ports, link speeds, traffic and PoE consumption](docs/images/net.png)

## Where to start

The interface is in Romanian. The labels below match what you will see on screen.

| Problem | Tool | First check |
| --- | --- | --- |
| A PC takes too long to boot. | **PC Toolkit 5.5.1** | Run **Audit rapid** (quick audit), then open **Field Mode → Analiză pornire** (startup analysis). For intermittent slowdowns, **Black Box · PC** records CPU, memory and disk activity. |
| You need the address of a newly installed camera. | **Camera Configurator 3.5.1** | Choose **Detectare rapidă** (quick discovery). Identify the device and open its web console inside the app. Configure network settings on supported devices or estimate recorder storage. |
| A camera keeps dropping offline. | **NET OPS 6.5.1** | Check its port on a MikroTik router running RouterOS 7. Compare link speed, traffic, errors and PoE where available. Choose **Exemplu offline** to explore the dashboard without a router. |

## Run the tools

1. Download the [LITE archive](https://github.com/kingFoorster27/corevia-field-toolkit/raw/refs/heads/main/downloads/Corevia-Field-Toolkit-LITE-5.5.2.zip). Check its [SHA-256 checksum](downloads/SHA256SUMS.txt) before extracting it into a new writable folder.
2. Open one of the folders below and start its executable. Keep the files together.
3. Start with a read-only check. Confirm the target and back up current settings before making changes.

| Folder | LITE executable |
| --- | --- |
| `Corevia-PC-Toolkit-5.5.1` | `Corevia PC Toolkit LITE.exe` |
| `Corevia-Camera-Configurator` | `Corevia Camera Configurator LITE.exe` |
| `Corevia-NET-OPS` | `Corevia NET OPS.exe` |

**Requirements:** Windows x64. We recommend PowerShell 7 x64 and Microsoft Edge WebView2 Runtime for the modern embedded browser. Features depend on model, firmware, available sensors and permissions. Only use these tools on systems and networks that you are authorized to manage.

> The Corevia executables and scripts are unsigned. If Windows or organizational policy blocks them, contact your administrator. Do not disable security controls. A checksum can detect a changed download but does not authenticate the publisher.

<details>
<summary>Check the download in PowerShell</summary>

Open PowerShell in your download folder and run:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\Corevia-Field-Toolkit-LITE-5.5.2.zip'
```

Compare the result with [SHA256SUMS.txt](downloads/SHA256SUMS.txt). If they differ, do not open the archive.

</details>

## Screenshots

These LITE screenshots use demo data. Select an image for a closer look.

| PC Toolkit · Overview | Camera Configurator · Inventory |
| --- | --- |
| [![PC health overview and quick actions](docs/images/pc.png)](docs/images/pc.png) | [![Camera list and network settings](docs/images/camera.png)](docs/images/camera.png) |

<details>
<summary>Field Mode · Recording an intermittent slowdown</summary>

![Field Mode CPU history with simulated data](docs/images/field-mode.png)

Recordings may contain process names. Review them before sharing.

</details>

## What is included?

The ZIP contains three standalone LITE applications, their runtime PowerShell scripts and dependencies. They start without requesting administrator privileges. LITE is not read-only: changing a device's IP address can interrupt your connection.

The [10-page Romanian guide](docs/ghid-field-toolkit.pdf) covers the whole product family. This download does not include the Technician Suite launcher, its Recovery menu, FULL editions, batch IP configuration or Video Wall. For other editions, visit [Corevia](https://corevia.ro/instrumente/toolkit/).

## License and feedback

The [Corevia freeware license (Romanian)](LICENSE.txt) allows free personal and professional use. You may charge for your services, not for the software. Resale and republication are not permitted. This is not an open-source license.

[Report a problem](https://github.com/kingFoorster27/corevia-field-toolkit/issues/new) with the app name, Windows version and steps to reproduce it. Do not post passwords, real IP addresses, serial numbers, client details or raw logs. For sensitive issues email [contact@corevia.ro](mailto:contact@corevia.ro).

**Corevia Tech Solutions** · [corevia.ro](https://corevia.ro/)
