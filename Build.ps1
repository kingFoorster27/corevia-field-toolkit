#requires -Version 7.0
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) Corevia Tech Solutions
[CmdletBinding()]
param(
    [string]$WebView2Package,
    [string]$WinUtilSource,
    [switch]$Test
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Use PowerShell 7 x64 on Windows.' }
$compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
if (!(Test-Path -LiteralPath $compiler)) { throw 'The .NET Framework 4.x C# compiler is required.' }
$root = $PSScriptRoot
$version = '6.0.0'
$run = Join-Path $root ('artifacts/' + [guid]::NewGuid().ToString('N'))
$bundle = Join-Path $run 'Corevia-Field-Toolkit-LITE'
$null = New-Item -ItemType Directory -Path $bundle

# Restore only the four files needed by the embedded camera console and the upstream notices.
$sdk = '1.0.4078.44'
if (!$WebView2Package) {
    $WebView2Package = Join-Path $run 'webview2.nupkg'
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$sdk/microsoft.web.webview2.$sdk.nupkg" -OutFile $WebView2Package
}
$WebView2Package = (Resolve-Path -LiteralPath $WebView2Package).Path
if ((Get-FileHash -LiteralPath $WebView2Package).Hash -ne 'DC4D1D9168DF26B830398303E50210B6E1729F6CE5A7AC69D2C766852F489962') {
    throw 'WebView2 package does not match the pinned SHA-256.'
}
function Install-WebView2([string]$Destination) {
    $sdkFiles = @{
        'lib/net462/Microsoft.Web.WebView2.Core.dll' = 'Microsoft.Web.WebView2.Core.dll'
        'lib/net462/Microsoft.Web.WebView2.Wpf.dll' = 'Microsoft.Web.WebView2.Wpf.dll'
        'build/native/x64/WebView2Loader.dll' = 'x64/WebView2Loader.dll'
        'build/native/x86/WebView2Loader.dll' = 'x86/WebView2Loader.dll'
        'LICENSE.txt' = 'LICENSE.txt'
        'NOTICE.txt' = 'NOTICE.txt'
    }
    $archive = [IO.Compression.ZipFile]::OpenRead($WebView2Package)
    try {
        foreach ($entry in $sdkFiles.Keys) {
            $to = Join-Path $Destination $sdkFiles[$entry]
            $null = [IO.Directory]::CreateDirectory((Split-Path $to))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry($entry), $to)
        }
    } finally { $archive.Dispose() }
}

$tools = @(
    @{Id='pc'; Folder='Corevia-PC-Toolkit-6.0.0'; Exe='Corevia PC Toolkit LITE.exe'; Icon='CoreviaPC.ico'; Main='MaintenanceTool.ps1'}
    @{Id='camera'; Folder='Corevia-Camera-Configurator'; Exe='Corevia Camera Configurator LITE.exe'; Icon='CoreviaCamera.ico'; Main='CameraConfigurator.ps1'}
    @{Id='net'; Folder='Corevia-NET-OPS'; Exe='Corevia NET OPS.exe'; Icon='CoreviaPC.ico'; Main='NetworkToolkit.ps1'}
)
foreach ($file in 'LICENSE','NOTICE.md','START.txt') {
    Copy-Item -LiteralPath (Join-Path $root $file) -Destination $bundle
}
foreach ($tool in $tools) {
    $source = Join-Path $root ('src/' + $tool.Id)
    $out = Join-Path $bundle $tool.Folder
    $null = New-Item -Path "$out/Launcher" -ItemType Directory
    # Do not collect logs, user profiles, screenshots or backups from a working directory.
    $files = @($tool.Main, ('Launcher/' + $tool.Icon))
    $files += @(Get-ChildItem -LiteralPath "$source/Core" -File | Where-Object Extension -in '.ps1','.xaml','.cs' | ForEach-Object { 'Core/' + $_.Name })
    if ($tool.Id -eq 'camera') {
        $files += 'Config/app-settings.json','Config/profiles.json','Config/strings.ro-RO.json','Views/Main.xaml','Views/Theme.xaml'
        Install-WebView2 "$out/Dependencies/WebView2"
    } else { $files += 'logoalbmic.png' }
    foreach ($rel in $files) {
        $from = Join-Path $source $rel
        if ($rel.EndsWith('.ps1')) {
            $issues = $null
            $null = [Management.Automation.Language.Parser]::ParseFile($from,[ref]$null,[ref]$issues)
            if ($issues.Count) { throw "$rel : $($issues[0].Message)" }
        }
        $dest = Join-Path $out $rel
        $null = [IO.Directory]::CreateDirectory((Split-Path $dest))
        Copy-Item -LiteralPath $from -Destination $dest
    }
    $options = @('/nologo','/target:winexe','/optimize+','/platform:anycpu','/reference:System.Windows.Forms.dll',
        "/win32icon:$out\Launcher\$($tool.Icon)", "/out:$out\$($tool.Exe)")
    if ($tool.Id -eq 'pc') { $options += "/win32manifest:$source\Launcher\CoreviaLauncher.Lite.manifest" }
    & $compiler @options "$source\Launcher\Launcher.cs"
    if ($LASTEXITCODE) { throw "Compilation failed: $($tool.Id)" }
    if ($tool.Id -eq 'pc') {
        & "$root/build/New-WinUtil.ps1" -Archive $WinUtilSource -Destination "$out/WinUtil"
    }
    $manifest = foreach ($f in Get-ChildItem -LiteralPath $out -Recurse -File | Sort-Object FullName) {
        (Get-FileHash -LiteralPath $f.FullName).Hash + '  ' + [IO.Path]::GetRelativePath($out,$f.FullName)
    }
    Set-Content -LiteralPath "$out/manifest.sha256" -Value $manifest -Encoding utf8NoBOM
}
$zip = Join-Path $run 'Corevia-Field-Toolkit-LITE.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($bundle,$zip,[IO.Compression.CompressionLevel]::Optimal,$true)
$hash = (Get-FileHash -LiteralPath $zip).Hash
Set-Content -LiteralPath "$run/SHA256SUMS.txt" -Value ($hash + '  ' + (Split-Path -Leaf $zip)) -Encoding ascii
if ($Test) {
    $qa = Join-Path $run 'test'
    Expand-Archive -LiteralPath $zip -DestinationPath $qa
    foreach ($tool in $tools) {
        $dir = Join-Path "$qa/Corevia-Field-Toolkit-LITE" $tool.Folder
        $lines = Get-Content -LiteralPath "$dir/manifest.sha256"
        if ($lines.Count + 1 -ne @(Get-ChildItem -LiteralPath $dir -File -Recurse).Count) { throw 'Unexpected file count' }
        foreach ($line in $lines) {
            $check = Get-FileHash -LiteralPath (Join-Path $dir $line.Substring(66))
            if ($check.Hash -ne $line.Substring(0,64)) { throw "Checksum mismatch: $line" }
        }
        $app = Start-Process -FilePath (Join-Path $dir $tool.Exe) -ArgumentList '--self-test' -WorkingDirectory $dir -WindowStyle Hidden -PassThru
        try {
            if (!$app.WaitForExit(180000)) { throw "Timed out: $($tool.Id)" }
            if ($app.ExitCode -ne 0) { throw "Self-test failed: $($tool.Id), code $($app.ExitCode)" }
            Write-Host "PASS $($tool.Id) / checksums and launcher self-test"
        } finally { $app.Dispose() }
    }
}
Write-Host "LITE $version / $zip"
Write-Host "SHA256 $hash"
