#requires -Version 7.0
# Build the Corevia-hosted WinUtil component from the upstream MIT release.
[CmdletBinding()]
param([string]$Archive,[Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
$revision='7a08b9683b053f75883619d59b4a65645e7b6284'
$expected='5F5AD6B706D458131323070F18F11B720CF3C673C4FA65B6E380610C9BF261DC'
$stage=Join-Path ([IO.Path]::GetTempPath()) ('CoreviaWinUtil-'+[guid]::NewGuid().ToString('N'))
$null=New-Item $stage -ItemType Directory
if(!$Archive){
    $Archive="$stage/source.zip"
    Invoke-WebRequest "https://codeload.github.com/ChrisTitusTech/winutil/zip/$revision" -OutFile $Archive
}
if((Get-FileHash -LiteralPath $Archive).Hash -ne $expected){throw 'Wrong WinUtil source archive'}
[IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $Archive).Path,$stage)
$src="$stage/winutil-$revision"
$null=[IO.Directory]::CreateDirectory($Destination)
function Read-Source([string]$Name){ [IO.File]::ReadAllText("$src/$Name").Replace([string][char]13,'') }
function Pin-Replace([string]$Text,[string]$Old,[string]$New){
    if(!$Text.Contains($Old)){throw "Upstream integration point missing: $Old"}
    $Text.Replace($Old,$New)
}
$start=Read-Source 'scripts/start.ps1'
# Never inherit the upstream self-elevation / execution policy command.
$start=$start.Substring($start.IndexOf('# Variable to sync between runspaces')).Replace('#{replaceme}','26.12.13').Replace('#{islocalcompile}','true')
$start=$start.Substring(0,$start.IndexOf('$Host.UI.RawUI'))
$main=Read-Source 'scripts/main.ps1'
$main=$main.Substring($main.IndexOf('Write-WinUtilLog -Message')).Replace('$sync.preferences.theme = "Auto"','$sync.preferences.theme = "Dark"')
$main=$main.Substring(0,$main.IndexOf('function Remove-WinUtilTempScript')) + $main.Substring($main.IndexOf('# Start the interface on its own thread')).Replace('Remove-WinUtilTempScript','')
$header=@'
# WinUtil 26.12.13, Copyright (c) 2022 CT Tech Group LLC. MIT, see LICENSE.txt
# Corevia host: explicit section / selections. No autorun, no policy overrides.
[CmdletBinding()]
param([ValidateRange(1,6)][int]$Section=1,[string]$Selection='',[switch]$Offline,[switch]$Romanian,[switch]$UiTest)
if($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage'){throw 'PowerShell is restricted.'}
if(!$UiTest -and !([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'WinUtil requires administrator approval.'}
if($Selection -and $Selection -notmatch '^[a-zA-Z0-9._,-]{1,4096}$'){throw 'Invalid selection'}
if($Offline -and $Section -eq 1){throw 'Install is unavailable offline'}
$script:WinUtilIsFileProcess=$true
$PARAM_OFFLINE=[bool]$Offline
'@
$parts=[Collections.Generic.List[string]]::new()
$parts.Add($header)
$parts.Add($start)
$parts.Add('$sync.CoreviaSection=$Section; $sync.CoreviaTest=[bool]$UiTest; $sync.CoreviaRo=[bool]$Romanian')
$parts.Add([IO.File]::ReadAllText("$PSScriptRoot/WinUtilFrame.ps1"))
foreach($path in Get-ChildItem "$src/functions" -Recurse -File -Filter '*.ps1' | Sort-Object FullName){
    $code=[IO.File]::ReadAllText($path.FullName).Replace([string][char]13,'')
    switch($path.Name){
        'Invoke-WinUtilInstallPSProfile.ps1'{ $code=$code.Substring(0,$code.IndexOf('function Invoke-WinUtilInstallPSProfile'))+'function Invoke-WinUtilInstallPSProfile { Start-Process "https://github.com/ChrisTitusTech/powershell-profile" }' }
        'Start-WinUtilUserInterface.ps1'{
            $code=Pin-Replace $code '$sync["Form"].ShowDialog() | Out-Null' 'Show-CoreviaWinUtilFrame'
            $code=Pin-Replace $code 'Invoke-WPFTab "WPFTab1BT" -Yield  # Default to install tab' 'Invoke-WPFTab "WPFTab$($sync.CoreviaSection)BT" -Yield'
            $code=Pin-Replace $code 'Invoke-WPFTab "WPFTab2BT" -Yield' 'Invoke-WPFTab "WPFTab$($sync.CoreviaSection)BT" -Yield'
            $code=Pin-Replace $code '$sync.Form.MinWidth = "1150"' '$sync.Form.MinWidth = 580'
            $code=Pin-Replace $code '$sync["Form"].Add_ContentRendered({' ('$sync["Form"].Add_ContentRendered({'+[char]10+'        if($sync.CoreviaTest){return}')
            $code=Pin-Replace $code 'Set-WinUtilTaskbaritem -overlay "logo"' 'if(!$sync.CoreviaTest){Set-WinUtilTaskbaritem -overlay "logo"}'
        }
        'Invoke-WinUtilISOScript.ps1'{
            # Preserve Windows hardware, device encryption and automatic update defaults in prepared media.
            $code=$code -replace '(?im)^.*Set-WinUtilRegistryValue.*(LabConfig|BypassNRO|AllowUpgradesWithUnsupported|PreventDeviceEncryption|\\Policies\\Microsoft\\Windows\\WindowsUpdate|DontOfferThroughWUAU).*$',''
        }
        'Initialize-InstallAppEntries.ps1'{
            $code=Pin-Replace $code 'elseif ($sync.configs.applicationsHashtable[$appKey].link)' 'elseif (!$sync.CoreviaTest -and !$PARAM_OFFLINE -and $sync.configs.applicationsHashtable[$appKey].link)'
        }
        'Initialize-WinUtilTabContent.ps1'{
            $code=Pin-Replace $code 'if (Test-WinUtilUIAlive)' 'if (!$sync.CoreviaTest -and (Test-WinUtilUIAlive))'
        }
    }
    $parts.Add($code)
}
$catalog=@()
foreach($path in Get-ChildItem "$src/config" -Filter '*.json' -File | Sort-Object Name){
    $key=$path.BaseName
    $obj=[IO.File]::ReadAllText($path.FullName) | ConvertFrom-Json
    if($key -eq 'applications'){
        $apps=[ordered]@{}
        foreach($p in $obj.PSObject.Properties){
            if($p.Name -in 'advancedip','angryipscanner','nmap','wireshark'){continue}
            $apps["WPFInstall$($p.Name)"]=$p.Value
            $catalog+=[ordered]@{id=$p.Name;title=$p.Value.content;group=$p.Value.category;description=$p.Value.description;section=1}
        }
        $obj=$apps
    }
    if($key -in 'tweaks','feature','appx'){
        $section=@{tweaks=2;feature=3;appx=6}[$key]
        foreach($p in $obj.PSObject.Properties){
            if($p.Name -in 'WPFTweaksDisableWarningForUnsignedRdp','WPFTweaksDisableBitLocker' -or $p.Value.PSObject.Properties['Type']){continue}
            $description=if($p.Value.PSObject.Properties['Description']){$p.Value.description}else{''}
            $catalog+=[ordered]@{id=$p.Name;title=$p.Value.content;group=$p.Value.category;description=$description;section=$section}
        }
    }
    if($key -eq 'tweaks'){
        foreach($id in 'WPFTweaksDisableWarningForUnsignedRdp','WPFTweaksDisableBitLocker'){$obj.PSObject.Properties.Remove($id)}
        foreach($k in 'InvokeScript','UndoScript'){
            $obj.WPFTweaksTelemetry.$k=@($obj.WPFTweaksTelemetry.$k[0] -replace '(?s)^.*?(?=\[Environment\]::SetEnvironmentVariable)','')
        }
    }
    if($key -eq 'feature'){
        $obj.WPFWinUtilInstallPSProfile.Content='CTT PowerShell Profile - Project page'
    }
    if($key -eq 'themes'){
        $obj.Dark.MainBackgroundColor='#071423'
        $obj.Dark.SurfaceBackgroundColor='#10263B'
        $obj.Dark.AppInstallUnselectedColor='#112D43'
        $obj.Dark.AppInstallSelectedColor='#096461'
        $obj.Dark.ButtonBackgroundSelectedColor='#096461'
        $obj.Dark.BorderColor='#315771'
    }
    $parts.Add(('$sync.configs.'+$key+" = @'")+[char]10+($obj|ConvertTo-Json -Depth 16 -Compress)+[char]10+"'@ | ConvertFrom-Json")
}
$icons=[ordered]@{}
foreach($i in Get-ChildItem "$src/config/icons" -File -Filter '*.png' | Sort-Object Name){
    if($apps.Contains("WPFInstall$($i.BaseName)")){$icons[$i.BaseName]=[Convert]::ToBase64String([IO.File]::ReadAllBytes($i.FullName))}
}
$parts.Add('$sync.configs.icons = @'''+[char]10+($icons|ConvertTo-Json -Compress)+[char]10+"'@ | ConvertFrom-Json")
$parts.Add('$inputXML = @'''+[char]10+(Read-Source 'xaml/inputXML.xaml').Replace('Bypasses the TPM, Secure Boot, CPU, RAM and storage checks','Keeps Windows hardware compatibility checks').Replace('Skips the Microsoft account screen so you can use a local account','Keeps Windows account and device encryption defaults')+[char]10+"'@")
$answer=Read-Source 'tools/autounattend.xml'
$answer=$answer -replace '(?s)<!--https://schneegans\.de/.*?-->',''
$answer=$answer -replace '(?s)<RunSynchronousCommand [^>]+>\s*<Order>\d+</Order>\s*<Path>[^<]*(?:Bypass\w+|PreventDeviceEncryption)[^<]*</Path>\s*</RunSynchronousCommand>',''
$answer=$answer -replace '(?s)<RunSynchronous>\s*</RunSynchronous>',''
$answer=$answer -replace '(?im)^.*reg\.exe (?:add|delete).*(AllowUpgradesWithUnsupported|\\Policies\\Microsoft\\Windows\\WindowsUpdate|DontOfferThroughWUAU).*$',''
$null=[xml]$answer
if($answer -match 'PreventDeviceEncryption|LabConfig|BypassNRO|AllowUpgradesWithUnsupported'){throw 'Unexpected setup policy'}
$parts.Add('$WinUtilAutounattendXml = @'''+[char]10+$answer+[char]10+"'@")
$main=Pin-Replace $main '$sync.preferences.packagemanager = "Winget"' @'
$sync.preferences.packagemanager = "Winget"
if($Selection){
    $keys=@(foreach($id in $Selection.Split(',')){
        if($Section -eq 1){"WPFInstall$id"}
        elseif(($Section -eq 2 -and $id -like 'WPFTweaks*') -or ($Section -eq 3 -and $id -like 'WPFFeature*') -or ($Section -eq 6 -and $id -like 'WPFAppx*')){$id}
        else{throw 'Wrong selection type'}
    })
    Update-WinUtilSelections -flatJson $keys -Replace
    $sync.CoreviaKeys=$keys
}
'@
$parts.Add($main)
$code=$parts -join [char]10
$issues=$null
$null=[Management.Automation.Language.Parser]::ParseInput($code,[ref]$null,[ref]$issues)
if($issues.Count){throw $issues[0]}
if($code -match '(?i)-ExecutionPolicy\s+Bypass|Set-MpPreference'){throw 'Unexpected security override'}
[IO.File]::WriteAllText("$Destination/Workspace.ps1",$code,[Text.UTF8Encoding]::new($true))
foreach($entry in $catalog){
    if($entry.section -ne 1){continue}
    if(!$icons[$entry.id]){throw "Missing WinUtil icon: $($entry.id)"}
    $entry['icon']=$icons[$entry.id]
}
[IO.File]::WriteAllText("$Destination/Apps.json",($catalog|ConvertTo-Json -Depth 4 -Compress),[Text.UTF8Encoding]::new($true))
Copy-Item "$src/LICENSE" "$Destination/LICENSE.txt"
"WinUtil 26.12.13: $($catalog.Count) selectable entries"
