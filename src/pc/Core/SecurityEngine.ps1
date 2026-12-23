#requires -Version 5.1

function Convert-PCMCommandToExecutable {
    param([AllowNull()][string]$Command)
    if(-not $Command){return ''}
    $expanded=[Environment]::ExpandEnvironmentVariables($Command.Trim())
    if($expanded -match '^\s*"([^"]+\.(?:exe|com|bat|cmd|ps1|vbs|js))"'){return $matches[1]}
    if($expanded -match '^\s*([^\s]+\.(?:exe|com|bat|cmd|ps1|vbs|js))(?:\s|$)'){return $matches[1].Trim('"')}
    return ''
}

function Get-PCMFileTrust {
    param([string]$Path)
    if(-not $Path -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return [pscustomobject]@{Există=$false;Semnătură='Lipsește';Editor='';SHA256=''}}
    try{$signature=Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop}catch{$signature=$null}
    $publisher=if($signature -and $signature.SignerCertificate){$signature.SignerCertificate.Subject}else{''}
    $hash='';try{$hash=(Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash}catch{}
    return [pscustomobject]@{Există=$true;Semnătură=if($signature){[string]$signature.Status}else{'Necunoscut'};Editor=$publisher;SHA256=$hash}
}

function New-PCMPersistenceRow {
    param([string]$Type,[string]$Name,[string]$Command,[string]$Location,[string]$Account='')
    $path=Convert-PCMCommandToExecutable $Command;$trust=Get-PCMFileTrust $path;$reasons=New-Object 'System.Collections.Generic.List[string]'
    $expanded=[Environment]::ExpandEnvironmentVariables([string]$Command)
    if($path -and -not $trust.Există){$reasons.Add('fișierul țintă lipsește')|Out-Null}
    if($trust.Există -and $trust.Semnătură -notin @('Valid','NotSigned')){$reasons.Add("semnătură $($trust.Semnătură)")|Out-Null}
    if($trust.Există -and $trust.Semnătură -eq 'NotSigned'){$reasons.Add('fișier nesemnat')|Out-Null}
    if($path -match '(?i)\\AppData\\|\\Temp\\|\\Downloads\\|\\Users\\Public\\'){$reasons.Add('rulează dintr-o locație modificabilă de utilizator')|Out-Null}
    if($expanded -match '(?i)powershell(?:\.exe)?\s+.*-(?:enc|encodedcommand)|mshta(?:\.exe)?|rundll32(?:\.exe)?\s+https?'){ $reasons.Add('comandă care necesită verificare manuală')|Out-Null }
    return [pscustomobject][ordered]@{Tip=$Type;Nume=$Name;Comandă=$Command;Executabil=$path;Locație=$Location;Cont=$Account;Există=$trust.Există;Semnătură=$trust.Semnătură;Editor=$trust.Editor;SHA256=$trust.SHA256;Evaluare=if($reasons.Count){'Verifică'}else{'Fără indicator evident'};Motive=($reasons -join '; ')}
}

function Get-PCMBrowserExtensionInventory {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($browser in @(
        @{Name='Chrome';Path=(Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data')},
        @{Name='Edge';Path=(Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data')}
    )){
        if(-not(Test-Path -LiteralPath $browser.Path)){continue}
        foreach($profile in @(Get-ChildItem -LiteralPath $browser.Path -Directory -ErrorAction SilentlyContinue|Where-Object{$_.Name -eq 'Default' -or $_.Name -like 'Profile *'})){
            $extensions=Join-Path $profile.FullName 'Extensions';if(-not(Test-Path -LiteralPath $extensions)){continue}
            foreach($idFolder in @(Get-ChildItem -LiteralPath $extensions -Directory -ErrorAction SilentlyContinue)){
                $version=Get-ChildItem -LiteralPath $idFolder.FullName -Directory -ErrorAction SilentlyContinue|Sort-Object Name -Descending|Select-Object -First 1
                $manifest=if($version){Join-Path $version.FullName 'manifest.json'}else{''};$name=''
                if($manifest -and (Test-Path -LiteralPath $manifest)){try{$data=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8|ConvertFrom-Json;$name=[string]$data.name}catch{}}
                $rows.Add([pscustomobject]@{Browser=$browser.Name;Profil=$profile.Name;ID=$idFolder.Name;Versiune=if($version){$version.Name}else{''};Nume=$name;Locație=$idFolder.FullName})|Out-Null
            }
        }
    }
    foreach($policy in @(
        @{Browser='Chrome';Path='HKLM:\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist'},
        @{Browser='Edge';Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist'}
    )){
        if(Test-Path $policy.Path){$item=Get-ItemProperty $policy.Path -ErrorAction SilentlyContinue;foreach($property in @($item.PSObject.Properties|Where-Object{$_.Name -notmatch '^PS'})){$rows.Add([pscustomobject]@{Browser=$policy.Browser;Profil='Policy';ID=([string]$property.Value -split ';')[0];Versiune='Gestionată';Nume='Extensie forțată prin politică';Locație=$policy.Path})|Out-Null}}
    }
    return $rows.ToArray()
}

function Invoke-PCMPersistenceAudit {
    [CmdletBinding()]
    param()
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($registryPath in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run','HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce','HKLM:\Software\Microsoft\Windows\CurrentVersion\Run','HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')){
        if(-not(Test-Path $registryPath)){continue};$item=Get-ItemProperty $registryPath -ErrorAction SilentlyContinue
        foreach($property in @($item.PSObject.Properties|Where-Object{$_.Name -notmatch '^PS'})){$rows.Add((New-PCMPersistenceRow 'Registry Run' $property.Name ([string]$property.Value) $registryPath))|Out-Null}
    }
    try{foreach($startup in @(Get-CimInstance Win32_StartupCommand -ErrorAction Stop)){$rows.Add((New-PCMPersistenceRow 'Startup' $startup.Name $startup.Command $startup.Location $startup.User))|Out-Null}}catch{}
    try{foreach($service in @(Get-CimInstance Win32_Service -Filter "StartMode='Auto'" -ErrorAction Stop)){$rows.Add((New-PCMPersistenceRow 'Serviciu automat' $service.Name $service.PathName 'Win32_Service' $service.StartName))|Out-Null}}catch{}
    try{
        foreach($task in @(Get-ScheduledTask -ErrorAction Stop|Where-Object{$_.State -ne 'Disabled'})){
            $triggerText=@($task.Triggers|ForEach-Object{[string]$_.CimClass.CimClassName}) -join ', '
            if($triggerText -notmatch '(?i)Logon|Boot|Startup'){continue}
            foreach($action in @($task.Actions)){$command=("$($action.Execute) $($action.Arguments)").Trim();$rows.Add((New-PCMPersistenceRow 'Scheduled Task' $task.TaskName $command "$($task.TaskPath) [$triggerText]" $task.Principal.UserId))|Out-Null}
        }
    }catch{}
    try{
        foreach($consumer in @(Get-CimInstance -Namespace root\subscription -ClassName __EventConsumer -ErrorAction Stop)){$command=[string]$consumer.CommandLineTemplate;if(-not $command){$command=[string]$consumer.ScriptText};$rows.Add((New-PCMPersistenceRow 'WMI permanent' $consumer.Name $command 'root\subscription'))|Out-Null}
    }catch{}
    $extensions=@(Get-PCMBrowserExtensionInventory)
    $review=@($rows|Where-Object Evaluare -eq 'Verifică')
    $details="Au fost inventariate $($rows.Count) intrări de persistență și $($extensions.Count) extensii de browser. $($review.Count) intrări necesită verificare manuală. O intrare nesemnată nu este automat malițioasă."
    return [pscustomobject]@{Success=$true;Summary="Audit persistență: $($review.Count) din $($rows.Count) intrări necesită verificare.";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;PersistenceRows=$rows.ToArray();SuspiciousRows=$review;BrowserExtensions=$extensions}
}

function Invoke-PCMFileTrustReview {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return [pscustomobject]@{Success=$false;Summary='Fișierul nu există.';Details=$Path;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $item=Get-Item -LiteralPath $Path;$trust=Get-PCMFileTrust $Path;$version=$item.VersionInfo
    $row=[pscustomobject][ordered]@{Fișier=$item.FullName;MB=[math]::Round($item.Length/1MB,2);SHA256=$trust.SHA256;Semnătură=$trust.Semnătură;Editor=$trust.Editor;Companie=$version.CompanyName;Produs=$version.ProductName;Versiune=$version.FileVersion;Modificat=$item.LastWriteTime}
    $details=@($row.PSObject.Properties|ForEach-Object{"$($_.Name): $($_.Value)"}) -join "`r`n"
    return [pscustomobject]@{Success=$true;Summary="Fișier analizat: $($item.Name); semnătură $($trust.Semnătură).";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;FileTrust=$row}
}

function Find-PCMSafetyScanner {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $path=Join-Path $ToolRoot 'Integrations\MicrosoftSafetyScanner\msert.exe'
    if(Test-Path -LiteralPath $path -PathType Leaf){return $path}
    return ''
}

function Invoke-PCMSafetyScanner {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[ValidateSet('Quick','Full')][string]$ScanType='Quick',[int]$TimeoutMinutes=180)
    $scanner=Find-PCMSafetyScanner $ToolRoot
    if(-not $scanner){return [pscustomobject]@{Success=$false;Summary='Microsoft Safety Scanner nu este disponibil.';Details='Descarcă o copie proaspătă din fila Utilitare. Executabilul expiră după 10 zile.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $age=((Get-Date)-(Get-Item -LiteralPath $scanner).LastWriteTime).TotalDays
    if($age -gt 10){return [pscustomobject]@{Success=$false;Summary='Microsoft Safety Scanner este expirat.';Details="Copia locală are $([math]::Round($age,1)) zile. Descarcă din nou înainte de scanare.";ExitCode=3;RebootRecommended=$false;CompletedAt=Get-Date}}
    $log=Join-Path $env:windir 'debug\msert.log';$before=if(Test-Path -LiteralPath $log){(Get-Item -LiteralPath $log).Length}else{0}
    $arguments=if($ScanType -eq 'Full'){@('/Q','/F:Y')}else{@('/Q')}
    $process=Start-Process -FilePath $scanner -ArgumentList $arguments -PassThru -WindowStyle Hidden
    $handle=$process.Handle
    if(-not $process.WaitForExit($TimeoutMinutes*60*1000)){try{$process.Kill()}catch{};return [pscustomobject]@{Success=$false;Summary='Microsoft Safety Scanner a depășit timpul permis.';Details='Procesul a fost oprit. Verifică msert.log.';ExitCode=1460;RebootRecommended=$false;CompletedAt=Get-Date}}
    $process.Refresh();$logText=''
    if(Test-Path -LiteralPath $log){try{$content=Get-Content -LiteralPath $log -Tail 160 -ErrorAction Stop;$logText=$content -join "`r`n"}catch{}}
    $success=$process.ExitCode -eq 0
    return [pscustomobject]@{Success=$success;Summary="Microsoft Safety Scanner $ScanType s-a încheiat cu codul $($process.ExitCode).";Details="Vârsta definițiilor locale: $([math]::Round($age,1)) zile.`r`nJurnal: $log`r`n`r`n$logText";ExitCode=$process.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;SafetyScannerLog=$log;ScanType=$ScanType}
}
