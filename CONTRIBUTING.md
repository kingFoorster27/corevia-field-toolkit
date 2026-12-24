# Contributing to Corevia Field Toolkit LITE

This repository covers the three LITE applications. Please keep contributions focused on LITE. By submitting a change, you agree to license it under GPL-3.0-only. Submit only material you have the right to contribute. No permission to use a contribution in a proprietary edition is implied.

## Build and test

Use Windows x64, PowerShell 7 x64, and the .NET Framework 4.x compiler at `%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe`. Run from a writable checkout in an interactive desktop session. No administrator access is required for the build.

```powershell
.\Build.ps1 -Test
```

A new `artifacts/<run-id>/` contains the working files, `Corevia-Field-Toolkit-LITE.zip`, and `SHA256SUMS.txt`. The build downloads one pinned [WebView2 SDK package](https://www.nuget.org/packages/Microsoft.Web.WebView2/1.0.4078.44) from NuGet and checks its SHA-256 before extraction. It does not install the WebView2 Runtime.

The build also verifies the [WinUtil source archive](https://codeload.github.com/ChrisTitusTech/winutil/zip/7a08b9683b053f75883619d59b4a65645e7b6284) against the SHA-256 in `build/New-WinUtil.ps1`. For an offline build supply both files:

```powershell
.\Build.ps1 -WebView2Package .\microsoft.web.webview2.1.0.4078.44.nupkg -WinUtilSource .\winutil.zip -Test
```

The build checks PowerShell syntax and compiles the C# launcher in each application's `Launcher` directory. With `-Test`, it unpacks the finished ZIP in a separate folder, checks each file against the app's manifest, then starts each LITE executable with `--self-test`. Expect one PASS per application. The tests exercise offline layouts and simulated inputs, not real hardware compatibility. If your organization blocks script execution, contact your administrator.

## Submit a change

1. Open a focused issue or pull request. Include the app, Windows and PowerShell versions, steps to reproduce, expected result and actual result.
2. Keep operational identifiers independent of display text. Check English and Romanian with Ctrl+Shift+L. For layout changes, check both small and large displays.
3. Build and test from a clean checkout. Use the extracted copy for manual testing. Never commit generated binaries, real device inventories, addresses, settings, reports, credentials or customer data.
4. Include the test results and describe any hardware checks separately. Keep third-party licenses and attribution intact.

For sensitive security reports, use [private contact instructions](SECURITY.md).
