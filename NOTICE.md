# Corevia Field Toolkit LITE

Copyright (C) Corevia Tech Solutions. SPDX-License-Identifier: GPL-3.0-only.

Corevia Field Toolkit LITE is free software: you can redistribute it and/or
modify it under the terms of the GNU General Public License as published by
the Free Software Foundation, version 3 of the License only.

This program is distributed in the hope that it will be useful, but WITHOUT
ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
FOR A PARTICULAR PURPOSE. See the [GNU General Public License](LICENSE) for
more details. If you did not receive a copy, see https://www.gnu.org/licenses/.

## Scope

Starting with v5.6.1-lite, the Corevia-authored LITE files in this repository,
including the PowerShell modules, launchers, build scripts, UI resources and
documentation, are distributed under GPL-3.0-only. The ZIP is built from the
corresponding release tag. The original source for this version is available at:

https://github.com/kingFoorster27/corevia-field-toolkit/tree/v6.0.0-lite

These terms do not relicense previous release archives or the separately
distributed FULL edition, Recovery environment or Technician Suite launcher.
Shared code published here is available under GPL-3.0-only irrespective of its
use in other products. No trademark rights are granted. A fork is not an
official Corevia release merely because it uses this code.

## Third-party software

- [WinUtil 26.12.13](https://github.com/ChrisTitusTech/winutil/tree/7a08b9683b053f75883619d59b4a65645e7b6284)
  by Chris Titus Tech and contributors. Copyright (c) 2022 CT Tech Group LLC.
  [MIT license](build/WinUtil-LICENSE.txt), also shipped in the PC folder under WinUtil/LICENSE.txt.
  UI: MyDrift-user and Marterich. Runspaces: DeveloperDurp and Marterich.
  Corevia's integration and safety changes are described in [WinUtil integration](docs/windows.md).
  Application icons and trademarks belong to their respective owners.
- The Windows build restores [Microsoft.Web.WebView2 1.0.4078.44](https://www.nuget.org/packages/Microsoft.Web.WebView2/1.0.4078.44)
  from NuGet. Microsoft's SDK files retain their own license. The binary
  distribution includes the upstream LICENSE.txt and NOTICE.txt in
  Corevia-Camera-Configurator/Dependencies/WebView2 alongside the SDK files.
- Windows, .NET Framework, PowerShell and the Edge WebView2 Runtime are
  separately installed prerequisites. They are not included in this repository.
- Optional third-party utilities referenced by the tools are not bundled in
  this release. They are distributed by their respective publishers under
  separate terms.
