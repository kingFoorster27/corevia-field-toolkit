# Windows tools in PC Toolkit 6

## Prepare a workstation

1. Open **WinUtil → Install** in PC Toolkit. Search by app name, filter by category and check the apps you want. **Selected only** shows the items you checked. Switch between category groups and A–Z, or choose **Reset filters** to see everything without losing your selection.
2. Select **WinUtil / Install →**. Confirm that you want to open the administrator workspace. Windows may show a UAC prompt. If you decline, the catalog stays available.
3. Review the checked apps in WinUtil. Choose your package manager and start the install there. The catalog ships locally; downloads still need Internet access.
4. Use **Back to PC Toolkit** to close the workspace. If a job is still running, read WinUtil’s close prompt first.

[![Prepare an app selection](images/winutil-en-9.0.0.png)](images/winutil-en-9.0.0.png)

Selections are separate for each section. **Save custom** stores the selected application IDs locally. Select **Custom** and **+ Preset** to add them to a future selection. Installation and package-manager progress stay in the separate upstream workspace. Relaunch the workspace from a different section to transfer that section’s choices. Some switches **inside WinUtil** take effect immediately. Export a profile from WinUtil’s settings to reuse it later.

| Section | Select in Corevia | Continue in the admin workspace |
| --- | --- | --- |
| Install | 237 applications | Install, upgrade or remove packages |
| Tweaks | 38 selectable adjustments | Review presets, toggles, DNS and undo options |
| Config | 9 optional components | Manage Windows features, repairs and Control Panel tools |
| Updates | Open the policy page | Compare update options. Turning updates off can leave the PC unpatched. |
| Win11ISO | Open the image workflow | Prepare installation media. Writing a USB drive can erase its contents. |
| AppX | 34 Windows packages | Inspect, install or remove built-in apps |

Corevia’s offline switch blocks the Install route. It does not isolate your PC from the network. The original workspace uses English labels. The Corevia navigation, instructions and diagnostics support English and Romanian.

## Activation and Windows editions

Open **Licensing → Check licenses**. Windows and Office results come from local licensing providers. The Microsoft 365 check is best effort; confirm the active account and subscription in **Office → File → Account**. An unknown result is not proof of an invalid license. No key entry form is included in Corevia.

[![Example licensing dashboard with simulated data](images/licensing-en-9.0.0.png)](images/licensing-en-9.0.0.png)

- **Change edition on the installed system**: use Windows Activation settings. A supported upgrade, such as Home to Pro, may require a license before it starts.
- **Install first and activate later**: use official Microsoft media. When Windows Setup offers the option to proceed without a key, select the edition you intend to activate. Some devices select an edition automatically. Back up your files before installation.
- **FULL only**: the elevated edition can list OS upgrade targets and inspect a mounted Windows ISO for WIM or ESD images. It passes only the selected image index to interactive Windows Setup after confirmation. The Setup signature alone does not verify the ISO. Use a verified Microsoft image. Unattended media are not supported.

See [Microsoft’s edition upgrade paths](https://learn.microsoft.com/windows/deployment/upgrade/windows-edition-upgrades), [Windows activation](https://support.microsoft.com/en-us/windows/activation/activate-windows), and [Office licensing diagnostics](https://learn.microsoft.com/microsoft-365-apps/licensing-activation/vnextdiag).

## Credits and differences from upstream

[Chris Titus Tech’s WinUtil](https://github.com/ChrisTitusTech/winutil/tree/7a08b9683b053f75883619d59b4a65645e7b6284) 26.12.13 · Copyright (c) 2022 CT Tech Group LLC · [MIT](../build/WinUtil-LICENSE.txt). Thanks to Chris Titus, MyDrift-user, Marterich, DeveloperDurp and the WinUtil contributors. This integration is maintained by Corevia, not the upstream project.

Corevia builds a separate PowerShell workspace from the pinned source. It adds the navigation frame, preselection, a dark palette and small-screen scrolling. It replaces upstream self-elevation with an explicit approval flow and does not change PowerShell execution policy. The CTT profile install entry opens the author’s project instead of executing a remote installer.

The bundled catalog omits four network analysis tools, the options to disable BitLocker and unsigned RDP warnings, and changes to Defender sample submission. The image workflow omits upstream overrides for hardware checks, account setup, device encryption and automatic update policy. For an unmodified installation use the original Microsoft ISO, not a customized image.

[View the in-app credits](images/credits-en-9.0.0.png) · [Integration build](../build/New-WinUtil.ps1) · [Native host](../build/WinUtilFrame.ps1)
