#requires -Version 5.1

function Get-PCMUtilityCatalog {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)

    $integrations = Join-Path $ToolRoot 'Integrations'
    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $architecture = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x64' }
    $javaUrl = "https://api.adoptium.net/v3/binary/latest/17/ga/windows/$architecture/jre/hotspot/normal/eclipse"

    return @(
        [pscustomobject]@{Id='LibreHardwareMonitor';Name='Libre Hardware Monitor';Category='Senzori';Kind='GitHubZip';License='MPL-2.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Temperaturi, ventilatoare, tensiuni, frecvențe și sarcină hardware.';Repo='LibreHardwareMonitor/LibreHardwareMonitor';Asset='^LibreHardwareMonitor\.zip$';Folder=(Join-Path $integrations 'LibreHardwareMonitor');Executables=@('LibreHardwareMonitor.exe');Source='https://github.com/LibreHardwareMonitor/LibreHardwareMonitor'}
        [pscustomobject]@{Id='WinDirStat';Name='WinDirStat';Category='Stocare';Kind='GitHubZip';License='GPL-2.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Analiză vizuală a spațiului ocupat, fișierelor mari și duplicatelor.';Repo='windirstat/windirstat';Asset='^WinDirStat\.zip$';Folder=(Join-Path $integrations 'WinDirStat');Executables=@('WinDirStat.exe');Source='https://github.com/windirstat/windirstat'}
        [pscustomobject]@{Id='WhyNotWin11';Name='WhyNotWin11';Category='Compatibilitate';Kind='GitHubZip';License='LGPL-3.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Verifică în detaliu compatibilitatea pentru Windows 11.';Repo='rcmaehl/WhyNotWin11';Asset='^WhyNotWin11\.zip$';Folder=(Join-Path $integrations 'WhyNotWin11');Executables=@('WhyNotWin11.exe');Source='https://github.com/rcmaehl/WhyNotWin11'}
        [pscustomobject]@{Id='Sysinternals';Name='Microsoft Sysinternals Suite';Category='Diagnostic avansat';Kind='OfficialZip';License='Microsoft Sysinternals EULA';Portable=$true;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Process Explorer, Process Monitor, Autoruns, TCPView, RAMMap, Sigcheck, CpuStres, PsPing și alte instrumente Microsoft.';Url='https://download.sysinternals.com/files/SysinternalsSuite.zip';Version='curent';Folder=(Join-Path $integrations 'Sysinternals');Executables=@('Autoruns64.exe','Autoruns.exe');Source='https://learn.microsoft.com/sysinternals/downloads/sysinternals-suite';OnDemandOnly=$true;RestrictedRedistribution=$true}

        [pscustomobject]@{Id='CrystalDiskInfo';Name='CrystalDiskInfo';Category='Stocare';Kind='SourceForgeZip';License='MIT';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='S.M.A.R.T., temperatură, sănătate, uzură și ore de funcționare pentru HDD, SSD și NVMe.';Project='crystaldiskinfo';Folder=(Join-Path $integrations 'CrystalDiskInfo');Executables=@('DiskInfo64.exe','DiskInfoA64.exe','DiskInfo32.exe');Source='https://crystalmark.info/en/software/CrystalDiskInfo/'}
        [pscustomobject]@{Id='Smartmontools';Name='Smartmontools / smartctl';Category='Stocare';Kind='GitHubInstallerExtract';License='GPL-2.0-or-later';Portable=$true;Recommended=$true;Launchable=$false;RequiresAdmin=$true;Description='Motor CLI pentru audit SMART/NVMe în JSON și self-test-uri controlate. Installerul oficial este extras pe SSD fără instalare în Windows.';Repo='smartmontools/smartmontools';Asset='(?i)^smartmontools-[0-9.]+\.win32-setup\.exe$';Folder=(Join-Path $integrations 'Smartmontools');Executables=@('smartctl.exe');Source='https://github.com/smartmontools/smartmontools/releases'}
        [pscustomobject]@{Id='CrystalDiskMark';Name='CrystalDiskMark';Category='Benchmark';Kind='SourceForgeZip';License='MIT';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Benchmark vizual pentru stocare. Rulează-l numai la cerere deoarece scrie date de test pe unitate.';Project='crystaldiskmark';Folder=(Join-Path $integrations 'CrystalDiskMark');Executables=@('DiskMark64.exe','DiskMarkA64.exe','DiskMark32.exe');Source='https://crystalmark.info/en/software/CrystalDiskMark/'}
        [pscustomobject]@{Id='DiskSpd';Name='Microsoft DiskSpd';Category='Benchmark';Kind='GitHubZip';License='MIT';Portable=$true;Recommended=$true;Launchable=$false;RequiresAdmin=$false;Description='Motor Microsoft pentru măsurarea reproductibilă a throughput-ului, IOPS și latenței stocării.';Repo='microsoft/diskspd';Asset='(?i)^DiskSpd\.zip$';Folder=(Join-Path $integrations 'DiskSpd');Executables=@('diskspd.exe');Source='https://github.com/microsoft/diskspd'}
        [pscustomobject]@{Id='SevenZip';Name='7-Zip Benchmark Engine';Category='Benchmark';Kind='OfficialExe';License='LGPL-2.1-or-later';Portable=$true;Recommended=$true;Launchable=$false;RequiresAdmin=$false;Description='Executabile console portabile x64/x86 folosite pentru benchmark CPU/RAM, arhive și extragerea sigură a pachetelor.';Url='https://www.7-zip.org/a/7zr.exe';FileName='7zr.exe';ExtraUrl='https://www.7-zip.org/a/7z2602-extra.7z';FullUrl='https://www.7-zip.org/a/7z2602-x64.exe';Version='26.02';Folder=(Join-Path $integrations '7Zip');Executables=@('7za.exe','7zr.exe');Source='https://www.7-zip.org/download.html'}
        [pscustomobject]@{Id='TestDisk';Name='TestDisk & PhotoRec';Category='Recuperare';Kind='OfficialZip';License='GPL-2.0-or-later';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$true;Description='Recuperare de partiții și fișiere. Accesul la discuri fizice este permis numai din FULL.';Url='https://www.cgsecurity.org/testdisk-7.2.win64.zip';Version='7.2';Folder=(Join-Path $integrations 'TestDisk');Executables=@('qphotorec_win.exe','testdisk_win.exe');Source='https://www.cgsecurity.org/wiki/TestDisk_Download'}
        [pscustomobject]@{Id='MemTest86Plus';Name='Memtest86+ USB';Category='Bootabile';Kind='BootableExe';License='GPL-2.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$true;Description='Pregătește un stick USB bootabil pentru testarea aprofundată a memoriei în afara Windows.';Url='https://memtest.org/download/v8.10/mt86plus_8.10_USB_Installer.exe';FileName='mt86plus_8.10_USB_Installer.exe';Version='8.10';Folder=(Join-Path $integrations 'MemTest86Plus');PackageFiles=@('mt86plus_*_USB_Installer.exe');Source='https://www.memtest.org/'}

        [pscustomobject]@{Id='BurnInTest';Name='PassMark BurnInTest';Category='Benchmark';Kind='LicensedManual';License='Licență comercială PassMark';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$true;Description='Burn-in complet pentru CPU, RAM, GPU, stocare și periferice. Aplicația detectează și lansează numai copia licențiată furnizată de operator.';Folder=(Join-Path $integrations 'BurnInTest');Executables=@('bit.exe','bit64.exe','BurnInTest.exe');SearchPaths=@((Join-Path $env:ProgramFiles 'BurnInTest\bit.exe'),(Join-Path $env:ProgramFiles 'PassMark\BurnInTest\bit.exe'),(Join-Path $programFilesX86 'BurnInTest\bit.exe'));Source='https://www.passmark.com/products/burnintest/download.php'}
        [pscustomobject]@{Id='HWiNFO';Name='HWiNFO';Category='Senzori';Kind='LicensedManual';License='Licență comercială necesară pentru uz comercial';Portable=$true;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Monitorizare hardware extinsă. Se folosește numai copia licențiată adăugată de operator.';Folder=(Join-Path $integrations 'HWiNFO');Executables=@('HWiNFO64.exe','HWiNFO.exe');Source='https://www.hwinfo.com/download/'}
        [pscustomobject]@{Id='PolicyAnalyzer';Name='Microsoft Policy Analyzer';Category='Securitate';Kind='Manual';License='Microsoft license terms';Portable=$true;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Compară configurația cu baseline-uri Microsoft Security Compliance Toolkit.';Folder=(Join-Path $integrations 'SecurityComplianceToolkit');Executables=@('PolicyAnalyzer.exe');Source='https://www.microsoft.com/download/details.aspx?id=55319'}
        [pscustomobject]@{Id='MicrosoftSafetyScanner';Name='Microsoft Safety Scanner';Category='Securitate';Kind='OfficialExe';License='Microsoft license terms';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$true;Description='Scanner malware portabil Microsoft, descărcat proaspăt la cerere. Copia locală este considerată expirată după 10 zile.';Url='https://go.microsoft.com/fwlink/?LinkId=212732';FileName='msert.exe';Version='definiții curente';MaxAgeDays=10;Folder=(Join-Path $integrations 'MicrosoftSafetyScanner');Executables=@('msert.exe');Source='https://learn.microsoft.com/defender-endpoint/safety-scanner-download';OnDemandOnly=$true}

        [pscustomobject]@{Id='TaskManager';Name='Task Manager';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Procese, startup, utilizare CPU/RAM/disc/rețea.';Command='taskmgr.exe';Arguments=@();Source=''}
        [pscustomobject]@{Id='ResourceMonitor';Name='Resource Monitor';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Detalii live pentru CPU, memorie, disc și rețea.';Command='resmon.exe';Arguments=@();Source=''}
        [pscustomobject]@{Id='ReliabilityMonitor';Name='Reliability Monitor';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Timeline vizual pentru crash-uri, update-uri și probleme de stabilitate.';Command='perfmon.exe';Arguments=@('/rel');Source=''}
        [pscustomobject]@{Id='PerformanceMonitor';Name='Performance Monitor';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Contoare și Data Collector Sets pentru diagnostic aprofundat.';Command='perfmon.exe';Arguments=@();Source=''}
        [pscustomobject]@{Id='EventViewer';Name='Event Viewer';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Jurnale System, Application și Microsoft-Windows.';Command='eventvwr.msc';Arguments=@();Source=''}
        [pscustomobject]@{Id='DeviceManager';Name='Device Manager';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Dispozitive, erori PnP și drivere.';Command='devmgmt.msc';Arguments=@();Source=''}
        [pscustomobject]@{Id='DiskManagement';Name='Disk Management';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$true;Description='Volume, partiții și stare de bază a discurilor.';Command='diskmgmt.msc';Arguments=@();Source=''}
        [pscustomobject]@{Id='SystemInformation';Name='System Information';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Inventar MSInfo32 pentru hardware, drivere și resurse.';Command='msinfo32.exe';Arguments=@();Source=''}
        [pscustomobject]@{Id='MemoryDiagnostic';Name='Windows Memory Diagnostic';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$true;Description='Programează testarea RAM la repornire; nu repornește fără confirmarea Windows.';Command='mdsched.exe';Arguments=@();Source=''}
        [pscustomobject]@{Id='Services';Name='Services';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Starea și tipul de pornire al serviciilor.';Command='services.msc';Arguments=@();Source=''}
        [pscustomobject]@{Id='TaskScheduler';Name='Task Scheduler';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Task-uri programate și istoricul acestora.';Command='taskschd.msc';Arguments=@();Source=''}
        [pscustomobject]@{Id='NetworkAdapters';Name='Network Connections';Category='Windows';Kind='Builtin';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Adaptoare și proprietăți de rețea.';Command='ncpa.cpl';Arguments=@();Source=''}
        [pscustomobject]@{Id='StorageSettings';Name='Storage settings';Category='Windows';Kind='BuiltinUri';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Spațiu utilizat și Storage Sense.';Command='ms-settings:storagesense';Arguments=@();Source=''}
        [pscustomobject]@{Id='WindowsSecurity';Name='Windows Security';Category='Windows';Kind='BuiltinUri';License='Windows';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$false;Description='Defender, firewall, device security și protecția contului.';Command='windowsdefender:';Arguments=@();Source=''}
    )
}

function Get-PCMUtilityArchitectureAliases {
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { return @('arm64','aarch64','64') }
    if ([Environment]::Is64BitOperatingSystem) { return @('x64','amd64','win64','64') }
    return @('x86','win32','32')
}

function Find-PCMUtilityLocalFile {
    param($Utility,[ValidateSet('Executable','Package')][string]$FileType='Executable')

    if ($FileType -eq 'Executable' -and $Utility.Kind -in @('Builtin','BuiltinUri')) { return [string]$Utility.Command }
    $patterns = if ($FileType -eq 'Package') { @($Utility.PackageFiles) } else { @($Utility.Executables) }
    if ($patterns.Count -eq 0) { return '' }

    $matches = @()
    if ($FileType -eq 'Executable') {
        foreach ($candidate in @($Utility.SearchPaths)) {
            if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { $matches += Get-Item -LiteralPath $candidate }
        }
    }
    if ($Utility.Folder -and (Test-Path -LiteralPath $Utility.Folder)) {
        foreach ($pattern in $patterns) {
            $matches += @(Get-ChildItem -LiteralPath $Utility.Folder -Recurse -File -Filter $pattern -ErrorAction SilentlyContinue)
        }
    }
    if ($matches.Count -eq 0) { return '' }

    $aliases = @(Get-PCMUtilityArchitectureAliases)
    foreach ($alias in $aliases) {
        $preferred = @($matches | Where-Object { $_.FullName -match "(?i)[\\/][^\\/]*$([regex]::Escape($alias))[^\\/]*[\\/]" -or $_.Name -match "(?i)$([regex]::Escape($alias))" } | Select-Object -First 1)
        if ($preferred) { return [string]$preferred[0].FullName }
    }
    return [string](@($matches | Select-Object -First 1)[0].FullName)
}

function Find-PCMUtilityExecutable {
    param($Utility)
    return Find-PCMUtilityLocalFile -Utility $Utility -FileType Executable
}

function Get-PCMUtilityFolderSize {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return 0L }
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($null -eq $sum) { return 0L }
    return [int64]$sum
}

function Get-PCMUtilityStatus {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)

    $catalog = @(Get-PCMUtilityCatalog $ToolRoot)
    foreach ($utility in $catalog) {
        $executable = Find-PCMUtilityExecutable $utility
        $package = Find-PCMUtilityLocalFile -Utility $utility -FileType Package
        $missingDependencies = @()
        foreach ($dependencyId in @($utility.Dependencies)) {
            $dependency = $catalog | Where-Object Id -eq $dependencyId | Select-Object -First 1
            if ($dependency -and -not (Find-PCMUtilityExecutable $dependency)) { $missingDependencies += $dependency.Name }
        }

        $status = if ($utility.Kind -in @('Builtin','BuiltinUri')) {
            'Inclus în Windows'
        } elseif ($executable) {
            if ($utility.MaxAgeDays -and ((Get-Date)-(Get-Item -LiteralPath $executable).LastWriteTime).TotalDays -gt [double]$utility.MaxAgeDays) { 'Necesită actualizare' }
            elseif ($missingDependencies.Count) { 'Dependență lipsă' } else { 'Disponibil' }
        } elseif ($package) {
            'Pachet pregătit'
        } elseif ($utility.Kind -in @('Manual','LicensedManual')) {
            'Necesită configurare'
        } else {
            'Poate fi instalat'
        }

        $action = if ($executable -and $utility.Launchable) {'Deschide'} elseif ($package -and $utility.Launchable) {'Continuă instalarea'} elseif ($utility.Kind -in @('Manual','LicensedManual')) {'Configurare manuală'} elseif ($utility.Kind -in @('Builtin','BuiltinUri')) {'Deschide'} else {'Instalează'}
        $size = Get-PCMUtilityFolderSize $utility.Folder
        [pscustomobject][ordered]@{
            Id=$utility.Id;Nume=$utility.Name;Categorie=$utility.Category;Stare=$status
            Administrator=if($utility.RequiresAdmin){'Da'}elseif($utility.OptionalAdmin){'Opțional'}else{'Nu'}
            Portabil=if($utility.Portable){'Da'}else{'Nu'};Recomandat=if($utility.Recommended){'Da'}else{'Nu'};Licență=$utility.License
            Descriere=$utility.Description;Executabil=$executable;Pachet=$package;Tip=$utility.Kind;Sursă=$utility.Source
            Acțiune=$action;Lansabil=[bool]$utility.Launchable;DependențeLipsă=($missingDependencies -join ', ')
            DimensiuneBytes=$size;Dimensiune=if($size -gt 0){'{0:N1} MB' -f ($size/1MB)}else{'—'};Definition=$utility
        }
    }
}

function Test-PCMUtilityLaunchContracts {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $catalog=@(Get-PCMUtilityCatalog $ToolRoot)
    $ids=@{};$integrationRoot=[IO.Path]::GetFullPath((Join-Path $ToolRoot 'Integrations')).TrimEnd('\')+'\'
    foreach($utility in $catalog){
        $issues=New-Object 'System.Collections.Generic.List[string]'
        if([string]::IsNullOrWhiteSpace([string]$utility.Id)){$issues.Add('Id lipsă')|Out-Null}
        elseif($ids.ContainsKey([string]$utility.Id)){$issues.Add('Id duplicat')|Out-Null}else{$ids[[string]$utility.Id]=$true}
        if([string]::IsNullOrWhiteSpace([string]$utility.Name)){$issues.Add('Nume lipsă')|Out-Null}
        if([string]::IsNullOrWhiteSpace([string]$utility.Kind)){$issues.Add('Tip lipsă')|Out-Null}
        $rawArguments=if($null -eq $utility.Arguments){@()}else{@($utility.Arguments)}
        $arguments=@($rawArguments|Where-Object{$null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_)})
        if($rawArguments.Count -ne $arguments.Count){$issues.Add('Argument implicit nul sau gol')|Out-Null}
        if($utility.Kind -in @('Builtin','BuiltinUri') -and [string]::IsNullOrWhiteSpace([string]$utility.Command)){$issues.Add('Comandă Windows lipsă')|Out-Null}
        if($utility.Portable -and $utility.Folder){
            $folder=[IO.Path]::GetFullPath([string]$utility.Folder)
            if(-not($folder+'\').StartsWith($integrationRoot,[StringComparison]::OrdinalIgnoreCase)){$issues.Add('Folderul portabil iese din Integrations')|Out-Null}
        }
        if($utility.Launchable -and $utility.Kind -notin @('Builtin','BuiltinUri') -and @($utility.Executables).Count -eq 0 -and @($utility.PackageFiles).Count -eq 0){$issues.Add('Nu există executabil sau pachet de lansare')|Out-Null}
        $executable=Find-PCMUtilityExecutable $utility;$package=Find-PCMUtilityLocalFile -Utility $utility -FileType Package
        $resolution=if(-not $utility.Launchable){'Motor intern'}elseif($executable){'Executabil rezolvat'}elseif($package){'Pachet pregătit'}elseif($utility.Kind -in @('Manual','LicensedManual')){'Opțional / configurare manuală'}else{'Instalabil din catalog'}
        [pscustomobject][ordered]@{Id=$utility.Id;Nume=$utility.Name;Lansabil=[bool]$utility.Launchable;Tip=$utility.Kind;Rezoluție=$resolution;Argumente=$arguments -join ' ';Valid=($issues.Count -eq 0);Probleme=$issues -join '; '}
    }
}

function Resolve-PCMUtilityDownload {
    param($Utility)

    $headers = @{'User-Agent'='Corevia-PC-Toolkit'}
    $url = ''
    $version = if ($Utility.Version) { [string]$Utility.Version } else { 'direct' }
    $fileName = if ($Utility.FileName) { [string]$Utility.FileName } else { '' }

    if ($Utility.Kind -in @('GitHubZip','GitHubExe','GitHubInstallerExtract')) {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$($Utility.Repo)/releases/latest" -Headers $headers -ErrorAction Stop
        $asset = @($release.assets | Where-Object name -match $Utility.Asset | Select-Object -First 1)
        if (-not $asset) { throw "Nu a fost găsit pachetul Windows pentru $($Utility.Name)." }
        $url = [string]$asset.browser_download_url
        $version = [string]$release.tag_name
        $fileName = [string]$asset.name
    } elseif ($Utility.Kind -eq 'SourceForgeZip') {
        $release = Invoke-RestMethod -Uri "https://sourceforge.net/projects/$($Utility.Project)/best_release.json" -Headers $headers -ErrorAction Stop
        $windows = $release.platform_releases.windows
        if (-not $windows -or [string]$windows.mime_type -notmatch 'zip') { $windows = $release.release }
        if (-not $windows -or [string]$windows.filename -notmatch '\.zip$') { throw "SourceForge nu a returnat arhiva ZIP pentru $($Utility.Name)." }
        $url = [string]$windows.url
        $fileName = Split-Path ([string]$windows.filename) -Leaf
        $version = Split-Path (Split-Path ([string]$windows.filename) -Parent) -Leaf
    } elseif ($Utility.Kind -eq 'WebPageZip') {
        $page = Invoke-WebRequest -Uri $Utility.DownloadPage -UseBasicParsing -Headers $headers -ErrorAction Stop
        $link = @($page.Links | ForEach-Object { [string]$_.href } | Where-Object { $_ -match $Utility.LinkPattern } | Select-Object -First 1)
        if (-not $link) { throw "Pagina oficială nu a oferit arhiva portabilă pentru $($Utility.Name)." }
        $url = [Net.WebUtility]::HtmlDecode($link[0])
        if (-not [uri]::IsWellFormedUriString($url,[UriKind]::Absolute)) { $url = ([uri]::new([uri]$Utility.DownloadPage,$url)).AbsoluteUri }
        if ($Utility.FinalLinkPattern) {
            $finalPage = Invoke-WebRequest -Uri $url -UseBasicParsing -Headers $headers -ErrorAction Stop
            $finalLink = @($finalPage.Links | ForEach-Object { [string]$_.href } | Where-Object { $_ -match $Utility.FinalLinkPattern } | Select-Object -First 1)
            if (-not $finalLink) { throw "Pagina intermediară nu a oferit arhiva pentru $($Utility.Name)." }
            $url = [Net.WebUtility]::HtmlDecode($finalLink[0])
        }
        $fileName = Split-Path ([uri]$url).AbsolutePath -Leaf
        if ($fileName -match '([0-9]+(?:\.[0-9]+)+)') { $version = $matches[1] }
    } else {
        $url = [string]$Utility.Url
        if (-not $fileName) { $fileName = Split-Path ([uri]$url).AbsolutePath -Leaf }
    }

    if (-not $url) { throw "Nu există o sursă de descărcare pentru $($Utility.Name)." }
    return [pscustomobject]@{Url=$url;Version=$version;FileName=$fileName}
}

function Test-PCMDownloadedFile {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][bool]$ArchiveExpected)
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 2) { throw 'Fișierul descărcat este gol sau incomplet.' }
    $magic = '{0:X2}{1:X2}' -f $bytes[0],$bytes[1]
    if ($ArchiveExpected -and $magic -ne '504B') { throw 'Sursa nu a returnat o arhivă ZIP validă.' }
    if (-not $ArchiveExpected -and $magic -ne '4D5A') { throw 'Sursa nu a returnat un executabil Windows valid.' }
}

function Install-PCMUtility {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$UtilityId)

    $utility = Get-PCMUtilityCatalog $ToolRoot | Where-Object Id -eq $UtilityId | Select-Object -First 1
    if (-not $utility) { throw "Utilitar necunoscut: $UtilityId" }
    if ($utility.Kind -in @('Builtin','BuiltinUri')) { return [pscustomobject]@{Success=$true;Summary="$($utility.Name) este inclus în Windows.";Details='Nu este necesară instalarea.';ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;UtilityId=$UtilityId} }
    if ($utility.Kind -in @('Manual','LicensedManual')) { return [pscustomobject]@{Success=$false;Summary="$($utility.Name) necesită configurare manuală.";Details="Deschide sursa oficială și copiază versiunea licențiată în $($utility.Folder).";ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date;UtilityId=$UtilityId;Source=$utility.Source} }

    $integrationsRoot = [IO.Path]::GetFullPath((Join-Path $ToolRoot 'Integrations')).TrimEnd('\') + '\'
    if (-not (Test-Path -LiteralPath $utility.Folder)) { $null = New-Item -ItemType Directory -Path $utility.Folder -Force }
    $target = [IO.Path]::GetFullPath($utility.Folder).TrimEnd('\') + '\'
    if (-not $target.StartsWith($integrationsRoot,[StringComparison]::OrdinalIgnoreCase)) { throw 'Destinația utilitarului nu se află în Integrations.' }

    $download = $null
    $temporary = ''
    $extraTemporary = ''
    try {
        $download = Resolve-PCMUtilityDownload $utility
        $isArchive = $utility.Kind -in @('GitHubZip','OfficialZip','SourceForgeZip','WebPageZip')
        $extension = if ($isArchive) { '.zip' } else { '.exe' }
        $temporary = Join-Path $env:TEMP ("PCM-Utility-{0}{1}" -f [guid]::NewGuid().ToString('N'),$extension)
        Invoke-WebRequest -Uri $download.Url -OutFile $temporary -UseBasicParsing -Headers @{'User-Agent'='Corevia-PC-Toolkit'} -ErrorAction Stop
        Test-PCMDownloadedFile -Path $temporary -ArchiveExpected $isArchive
        $hash = (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash

        if ($isArchive) {
            Expand-Archive -LiteralPath $temporary -DestinationPath $utility.Folder -Force
        } elseif ($utility.Kind -eq 'GitHubInstallerExtract') {
            $extractor=@(
                (Join-Path $ToolRoot 'Integrations\7Zip\Full\7z.exe'),
                (Join-Path $ToolRoot 'Integrations\7Zip\7za.exe'),
                (Join-Path $ToolRoot 'Integrations\7Zip\7zr.exe')
            )|Where-Object{Test-Path -LiteralPath $_}|Select-Object -First 1
            if(-not $extractor){throw '7-Zip portabil este necesar pentru extragerea installerului fără modificarea Windows.'}
            $extractProcess=Start-Process -FilePath $extractor -ArgumentList @('x',("`"{0}`"" -f $temporary),("-o`"{0}`"" -f $utility.Folder),'-y','-aoa') -PassThru -WindowStyle Hidden
            $extractHandle=$extractProcess.Handle;$extractProcess.WaitForExit();$extractProcess.Refresh()
            if($extractProcess.ExitCode -ne 0){throw "Extragerea installerului $($utility.Name) a eșuat cu codul $($extractProcess.ExitCode)."}
            $installerName=if($download.FileName){$download.FileName}else{'upstream-installer.exe'}
            Copy-Item -LiteralPath $temporary -Destination (Join-Path $utility.Folder $installerName) -Force
        } else {
            $destinationName = if ($utility.FileName) { [string]$utility.FileName } elseif ($download.FileName) { [string]$download.FileName } else { Split-Path $download.Url -Leaf }
            Copy-Item -LiteralPath $temporary -Destination (Join-Path $utility.Folder $destinationName) -Force
        }

        $extraHash = ''
        if ($utility.ExtraUrl) {
            $extraTemporary = Join-Path $env:TEMP ("PCM-Utility-{0}.7z" -f [guid]::NewGuid().ToString('N'))
            Invoke-WebRequest -Uri $utility.ExtraUrl -OutFile $extraTemporary -UseBasicParsing -Headers @{'User-Agent'='Corevia-PC-Toolkit'} -ErrorAction Stop
            $extraHash = (Get-FileHash -LiteralPath $extraTemporary -Algorithm SHA256).Hash
            $extractor = Join-Path $utility.Folder '7zr.exe'
            if (-not (Test-Path -LiteralPath $extractor)) { throw 'Extractorul 7zr nu a fost găsit după descărcare.' }
            $extractProcess = Start-Process -FilePath $extractor -ArgumentList @('x',("`"{0}`"" -f $extraTemporary),("-o`"{0}`"" -f $utility.Folder),'-y') -PassThru -WindowStyle Hidden
            $extractProcess.WaitForExit()
            if ($extractProcess.ExitCode -ne 0) { throw "Extragerea pachetului 7-Zip Extra a eșuat cu codul $($extractProcess.ExitCode)." }
            Copy-Item -LiteralPath $extraTemporary -Destination (Join-Path $utility.Folder '7z2602-extra.7z') -Force
        }
        if($utility.FullUrl){
            $fullTemporary=Join-Path $env:TEMP ("PCM-Utility-{0}-full.exe" -f [guid]::NewGuid().ToString('N'))
            $fullFolder=Join-Path $utility.Folder 'Full'
            try{
                Invoke-WebRequest -Uri $utility.FullUrl -OutFile $fullTemporary -UseBasicParsing -Headers @{'User-Agent'='Corevia-PC-Toolkit'} -ErrorAction Stop
                Test-PCMDownloadedFile -Path $fullTemporary -ArchiveExpected $false
                if(-not(Test-Path -LiteralPath $fullFolder)){$null=New-Item -ItemType Directory -Path $fullFolder -Force}
                $bootstrap=Join-Path $utility.Folder '7zr.exe';if(-not(Test-Path -LiteralPath $bootstrap)){throw '7zr.exe lipsește pentru extragerea distribuției complete 7-Zip.'}
                $fullProcess=Start-Process -FilePath $bootstrap -ArgumentList @('x',("`"{0}`"" -f $fullTemporary),("-o`"{0}`"" -f $fullFolder),'-y') -PassThru -WindowStyle Hidden;$fullHandle=$fullProcess.Handle;$fullProcess.WaitForExit();$fullProcess.Refresh()
                if($fullProcess.ExitCode -ne 0 -or -not(Test-Path -LiteralPath (Join-Path $fullFolder '7z.exe'))){throw 'Distribuția completă 7-Zip nu a putut fi extrasă.'}
            }finally{Remove-Item -LiteralPath $fullTemporary -Force -ErrorAction SilentlyContinue}
        }

        if ($utility.Repo) {
            try {
                $licenseInfo = Invoke-RestMethod -Uri "https://api.github.com/repos/$($utility.Repo)/license" -Headers @{'User-Agent'='Corevia-PC-Toolkit'} -ErrorAction Stop
                $licenseText = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(([string]$licenseInfo.content -replace '\s','')))
                [IO.File]::WriteAllText((Join-Path $utility.Folder 'LICENSE-UPSTREAM.txt'),$licenseText,(New-Object Text.UTF8Encoding($true)))
            } catch {}
        }

        $executable = Find-PCMUtilityExecutable $utility
        $package = Find-PCMUtilityLocalFile -Utility $utility -FileType Package
        if (-not $executable -and -not $package) { throw 'Descărcarea s-a încheiat, dar fișierul așteptat nu a fost găsit.' }
        $mainFile = if ($executable) { $executable } else { $package }
        $signature = Get-AuthenticodeSignature -LiteralPath $mainFile
        $executableHash=if($executable){try{(Get-FileHash -LiteralPath $executable -Algorithm SHA256 -ErrorAction Stop).Hash}catch{''}}else{''}
        $metadata = [pscustomobject][ordered]@{Utility=$utility.Name;Version=$download.Version;DownloadedAt=Get-Date;Source=$download.Url;SHA256=$hash;ExtraSource=[string]$utility.ExtraUrl;ExtraSHA256=$extraHash;Executable=$executable;ExecutableSHA256=$executableHash;Package=$package;Authenticode=[string]$signature.Status;License=$utility.License;RestrictedRedistribution=[bool]$utility.RestrictedRedistribution}
        [IO.File]::WriteAllText((Join-Path $utility.Folder 'pcm-installation.json'),($metadata | ConvertTo-Json -Depth 4),(New-Object Text.UTF8Encoding($true)))
        $mode = if ($utility.Kind -in @('AssistedInstaller','BootableExe','PortablePackage') -or ($package -and -not $executable)) { 'Pachetul este pregătit; continuarea instalării rămâne interactivă.' } else { 'Utilitarul portabil este gata de utilizare.' }
        return [pscustomobject]@{Success=$true;Summary="$($utility.Name) $($download.Version) este disponibil.";Details="Sursă oficială: $($download.Url)`r`nSHA-256: $hash`r`nFișier principal: $mainFile`r`nAuthenticode: $($signature.Status)`r`n$mode";ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;UtilityId=$UtilityId;Executable=$executable;Package=$package}
    } catch {
        return [pscustomobject]@{Success=$false;Summary="Instalarea $($utility.Name) a eșuat.";Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date;UtilityId=$UtilityId}
    } finally {
        if ($temporary) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
        if ($extraTemporary) { Remove-Item -LiteralPath $extraTemporary -Force -ErrorAction SilentlyContinue }
    }
}

function Install-PCMBulkUtilities {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[string[]]$UtilityIds)

    if (-not $UtilityIds -or $UtilityIds.Count -eq 0) {
        $UtilityIds = @(Get-PCMUtilityCatalog $ToolRoot | Where-Object { $_.Recommended -and $_.Kind -notin @('Builtin','BuiltinUri','Manual','LicensedManual') } | ForEach-Object Id)
    }
    $results = New-Object 'System.Collections.Generic.List[object]'
    foreach ($id in $UtilityIds) { $null = $results.Add((Install-PCMUtility -ToolRoot $ToolRoot -UtilityId $id)) }
    $failed = @($results | Where-Object { -not $_.Success })
    $details = @($results | ForEach-Object { "$(if($_.Success){'OK'}else{'EROARE'}) - $($_.Summary)`r`n$($_.Details)" }) -join "`r`n`r`n"
    return [pscustomobject]@{Success=($failed.Count -eq 0);Summary="$($results.Count-$failed.Count) din $($results.Count) utilitare au fost pregătite.";Details=$details;ExitCode=if($failed.Count){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;UtilityId='Bulk';Results=$results.ToArray()}
}

function Start-PCMUtility {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Utility)

    $definition = if ($Utility.PSObject.Properties['Definition']) { $Utility.Definition } else { $Utility }
    if ($definition.PSObject.Properties['Launchable'] -and -not $definition.Launchable) { throw "$($definition.Name) este un motor intern și se folosește din centrul Benchmark." }
    $executable = if ($Utility.PSObject.Properties['Executabil']) { [string]$Utility.Executabil } else { Find-PCMUtilityExecutable $definition }
    if (-not $executable) { $executable = Find-PCMUtilityLocalFile -Utility $definition -FileType Package }
    if (-not $executable) { throw "$($definition.Name) nu este disponibil." }

    # PowerShell 5.1 respinge -ArgumentList dacă matricea conține $null sau
    # șiruri goale. Majoritatea utilitarelor grafice (inclusiv PuTTY) nu au
    # argumente implicite, deci construim parametrul numai când este necesar.
    $arguments = @($definition.Arguments | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_) })
    $startParameters=@{FilePath=$executable;PassThru=$true}
    if($arguments.Count){$startParameters.ArgumentList=$arguments}
    if ($definition.Id -eq 'AngryIPScanner') {
        $catalog = Get-PCMUtilityCatalog (Split-Path (Split-Path $definition.Folder -Parent) -Parent)
        $java = $catalog | Where-Object Id -eq 'Java17' | Select-Object -First 1
        $javaExecutable = Find-PCMUtilityExecutable $java
        if (-not $javaExecutable) { throw 'Java 17 Portable lipsește. Instalează mai întâi componenta Java 17 din catalog.' }
        $oldJavaHome = $env:JAVA_HOME
        $oldPath = $env:PATH
        try {
            $javaHome = Split-Path (Split-Path $javaExecutable -Parent) -Parent
            $env:JAVA_HOME = $javaHome
            $env:PATH = "$(Join-Path $javaHome 'bin');$oldPath"
            $null = Start-Process @startParameters
        } finally {
            $env:JAVA_HOME = $oldJavaHome
            $env:PATH = $oldPath
        }
    } elseif ($definition.Kind -eq 'BuiltinUri') {
        $null = Start-Process $executable
    } elseif ($executable -match '\.msc$|\.cpl$') {
        $null = Start-Process $executable
    } else {
        $null = Start-Process @startParameters
    }
    return $executable
}
