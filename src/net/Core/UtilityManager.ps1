#requires -Version 5.1

function Get-PCMUtilityCatalog {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)

    $integrations = Join-Path $ToolRoot 'Integrations'
    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $architecture = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x64' }
    $javaUrl = "https://api.adoptium.net/v3/binary/latest/17/ga/windows/$architecture/jre/hotspot/normal/eclipse"

    return @(

        [pscustomobject]@{Id='PuTTY';Name='PuTTY Suite';Category='Rețea și acces';Kind='OfficialZip';License='MIT';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='SSH/Telnet, SCP, SFTP, Plink, Pageant și generator de chei, în executabile standalone.';Url='https://the.earth.li/~sgtatham/putty/latest/w64/putty.zip';Version='0.84';Folder=(Join-Path $integrations 'PuTTY');Executables=@('putty.exe');Source='https://www.chiark.greenend.org.uk/~sgtatham/putty/latest.html'}
        [pscustomobject]@{Id='WinSCP';Name='WinSCP Portable';Category='Rețea și acces';Kind='WebPageZip';License='GPL-3.0-or-later';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Transfer și sincronizare SFTP, SCP, FTP, WebDAV și S3, cu setări păstrate pe SSD.';DownloadPage='https://winscp.net/downloads.php';LinkPattern='^/download/WinSCP-[0-9]+\.[0-9]+\.[0-9]+-Portable\.zip/download$';FinalLinkPattern='^https://winscp\.net/download/files/.+/WinSCP-[0-9.]+-Portable\.zip$';Version='stable';Folder=(Join-Path $integrations 'WinSCP');Executables=@('WinSCP.exe');Source='https://winscp.net/eng/docs/portable'}
        [pscustomobject]@{Id='WinMTR';Name='WinMTR Portable';Category='Rețea și acces';Kind='GitHubZip';License='GPL-2.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Traceroute și ping continuu pe fiecare hop, util pentru loss și rutare intermitentă.';Repo='WinMTR/WinMTR-Official';Asset='(?i)^WinMTR-v[0-9]+\.zip$';Folder=(Join-Path $integrations 'WinMTR');Executables=@('WinMTR.exe','WinMTR64.exe');Source='https://github.com/WinMTR/WinMTR-Official'}
        [pscustomobject]@{Id='Ethr';Name='Microsoft Ethr';Category='Rețea și acces';Kind='GitHubZip';License='MIT';Portable=$true;Recommended=$false;Launchable=$false;RequiresAdmin=$false;Description='Motor Microsoft pentru măsurători TCP/UDP/ICMP, lățime de bandă și conexiuni între două sisteme controlate.';Repo='microsoft/ethr';Asset='(?i)^ethr_windows\.zip$';Folder=(Join-Path $integrations 'Ethr');Executables=@('ethr.exe');Source='https://github.com/microsoft/ethr';OnDemandOnly=$true}
        [pscustomobject]@{Id='NTTTCP';Name='Microsoft NTTTCP';Category='Rețea și acces';Kind='GitHubExe';License='MIT';Portable=$true;Recommended=$false;Launchable=$false;RequiresAdmin=$false;Description='Benchmark Microsoft pentru throughput TCP între două sisteme Windows controlate, util pentru validarea debitului LAN/WAN.';Repo='microsoft/ntttcp';Asset='(?i)^ntttcp\.exe$';Folder=(Join-Path $integrations 'NTTTCP');Executables=@('ntttcp.exe');Source='https://github.com/microsoft/ntttcp';OnDemandOnly=$true}
        [pscustomobject]@{Id='Java17';Name='Java 17 Portable Runtime';Category='Componente';Kind='OfficialZip';License='GPL-2.0-with-Classpath-Exception';Portable=$true;Recommended=$true;Launchable=$false;RequiresAdmin=$false;Description='Runtime Eclipse Temurin portabil, păstrat local pentru Angry IP Scanner; nu instalează Java în Windows.';Url=$javaUrl;Version='17 LTS';Folder=(Join-Path $integrations 'Java17');Executables=@('java.exe');Source='https://adoptium.net/temurin/releases/?version=17'}
        [pscustomobject]@{Id='AngryIPScanner';Name='Angry IP Scanner';Category='Rețea și acces';Kind='GitHubExe';License='GPL-2.0';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;Description='Descoperire rapidă de dispozitive, nume, adrese MAC și porturi în intervalele autorizate.';Repo='angryip/ipscan';Asset='^ipscan-win64-[0-9.]+\.exe$';Folder=(Join-Path $integrations 'AngryIPScanner');Executables=@('ipscan-win64-*.exe');Dependencies=@('Java17');Source='https://angryip.org/download/'}

        [pscustomobject]@{Id='Wireshark';Name='Wireshark Portable';Category='Rețea și acces';Kind='PortablePackage';License='GPL-2.0-or-later';Portable=$true;Recommended=$true;Launchable=$true;RequiresAdmin=$false;OptionalAdmin=$true;Description='Analiză de capturi de rețea. Pachetul este portabil; pentru captură live, Npcap trebuie instalat separat cu drepturi administrative.';Url='https://www.wireshark.org/download/win64/WiresharkPortable64_4.6.7.paf.exe';FileName='WiresharkPortable64_latest.paf.exe';Version='4.6.7';Folder=(Join-Path $integrations 'Wireshark');Executables=@('WiresharkPortable.exe');PackageFiles=@('WiresharkPortable64_*.paf.exe');Source='https://www.wireshark.org/download.html';OnDemandOnly=$true}
        [pscustomobject]@{Id='Nmap';Name='Nmap + Npcap';Category='Rețea și acces';Kind='AssistedInstaller';License='Nmap Public Source License / Npcap License';Portable=$false;Recommended=$false;Launchable=$true;RequiresAdmin=$true;Description='Scanare avansată de dispozitive, porturi, servicii și sisteme de operare. Instalarea Npcap este interactivă și este permisă numai în FULL.';Url='https://nmap.org/dist/nmap-7.99-setup.exe';FileName='nmap-7.99-setup.exe';Version='7.99';Folder=(Join-Path $integrations 'Nmap');Executables=@('zenmap.exe','nmap.exe');PackageFiles=@('nmap-*-setup.exe');SearchPaths=@((Join-Path $env:ProgramFiles 'Nmap\zenmap.exe'),(Join-Path $env:ProgramFiles 'Nmap\nmap.exe'),(Join-Path $programFilesX86 'Nmap\zenmap.exe'),(Join-Path $programFilesX86 'Nmap\nmap.exe'));Source='https://nmap.org/download.html';OnDemandOnly=$true;RestrictedRedistribution=$true}
        [pscustomobject]@{Id='Iperf3';Name='iPerf3 Client (build Windows comunitar)';Category='Rețea și acces';Kind='GitHubZip';License='BSD-3-Clause';Portable=$true;Recommended=$false;Launchable=$false;RequiresAdmin=$false;Description='Test TCP/UDP între două echipamente. Codul este iPerf3 ESnet, iar binarul Windows este construit public de proiectul comunitar ar51an deoarece ESnet nu publică binare Windows.';Repo='ar51an/iperf3-win-builds';Asset='(?i)^iperf-[0-9.]+-win64\.zip$';Folder=(Join-Path $integrations 'Iperf3');Executables=@('iperf3.exe');Source='https://github.com/ar51an/iperf3-win-builds';Upstream='https://github.com/esnet/iperf';OnDemandOnly=$true;CommunityBuild=$true}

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
