#requires -Version 5.1

function Add-PCMCircularSample {
    param([Parameter(Mandatory=$true)][System.Collections.Generic.Queue[object]]$Buffer,[Parameter(Mandatory=$true)]$Sample,[int]$Maximum=720)
    while($Buffer.Count -ge [math]::Max(1,$Maximum)){$null=$Buffer.Dequeue()};$Buffer.Enqueue($Sample)
}

function Get-PCMPingMeasurement {
    param([string]$Target,[int]$TimeoutMs=900)
    if(-not $Target){return [pscustomobject]@{Succes=$false;Ms=$null;Eroare='Fără țintă'}};$ping=New-Object Net.NetworkInformation.Ping
    try{$reply=$ping.Send($Target,$TimeoutMs);if($reply.Status -eq [Net.NetworkInformation.IPStatus]::Success){return [pscustomobject]@{Succes=$true;Ms=[double]$reply.RoundtripTime;Eroare=''}};return [pscustomobject]@{Succes=$false;Ms=$null;Eroare=[string]$reply.Status}}catch{return [pscustomobject]@{Succes=$false;Ms=$null;Eroare=$_.Exception.Message}}finally{$ping.Dispose()}
}

function Get-PCMIncidentSample {
    param([string]$Target='')
    $cpu=0;$ram=0;$disk=0;$rx=0;$tx=0;$gateway=''
    try{$cpu=[math]::Round([double](Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop).PercentProcessorTime,1)}catch{}
    try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop;$ram=[math]::Round((1-([double]$os.FreePhysicalMemory/[double]$os.TotalVisibleMemorySize))*100,1)}catch{}
    try{$disk=[math]::Round([double](Get-CimInstance Win32_PerfFormattedData_PerfDisk_LogicalDisk -Filter "Name='_Total'" -ErrorAction Stop).PercentDiskTime,1)}catch{}
    try{$network=@(Get-CimInstance Win32_PerfFormattedData_Tcpip_NetworkInterface -ErrorAction Stop);$rx=[math]::Round((($network|Measure-Object BytesReceivedPersec -Sum).Sum*8)/1MB,2);$tx=[math]::Round((($network|Measure-Object BytesSentPersec -Sum).Sum*8)/1MB,2)}catch{}
    try{$gateway=@(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop|Sort-Object RouteMetric|Select-Object -ExpandProperty NextHop -First 1)[0]}catch{}
    $gatewayPing=Get-PCMPingMeasurement $gateway;$targetPing=if($Target){Get-PCMPingMeasurement $Target}else{[pscustomobject]@{Succes=$false;Ms=$null;Eroare='Țintă externă omisă'}}
    [pscustomobject][ordered]@{Timp=Get-Date;CPUProcente=$cpu;RAMProcente=$ram;DiscActivProcente=$disk;RxMbps=$rx;TxMbps=$tx;Gateway=$gateway;GatewayMs=$gatewayPing.Ms;GatewayOK=$gatewayPing.Succes;Țintă=$Target;ȚintăMs=$targetPing.Ms;ȚintăOK=$targetPing.Succes}
}

function Invoke-PCMIncidentRecorder {
    [CmdletBinding()]param([ValidateRange(10,21600)][int]$DurationSeconds=300,[ValidateRange(1,60)][int]$IntervalSeconds=5,[string]$Target='1.1.1.1',[ValidateRange(10,5000)][int]$MaximumSamples=720,[scriptblock]$SampleProvider=$null)
    $started=Get-Date;$buffer=New-Object 'System.Collections.Generic.Queue[object]';$iterations=[math]::Max(1,[math]::Ceiling($DurationSeconds/$IntervalSeconds))
    for($i=0;$i -lt $iterations;$i++){$sample=if($SampleProvider){& $SampleProvider $i}else{Get-PCMIncidentSample -Target $Target};Add-PCMCircularSample -Buffer $buffer -Sample $sample -Maximum $MaximumSamples;if($i -lt $iterations-1 -and -not $SampleProvider){Start-Sleep -Seconds $IntervalSeconds}}
    $samples=$buffer.ToArray();$findings=New-Object 'System.Collections.Generic.List[object]';$threshold=[math]::Max(2,[math]::Ceiling($samples.Count*0.2));$cpuHigh=@($samples|Where-Object CPUProcente -ge 85).Count;$ramHigh=@($samples|Where-Object RAMProcente -ge 85).Count;$diskHigh=@($samples|Where-Object DiscActivProcente -ge 95).Count;$gatewayLoss=@($samples|Where-Object{-not $_.GatewayOK}).Count;$targetLoss=@($samples|Where-Object{-not $_.ȚintăOK}).Count
    foreach($definition in @(
        @($cpuHigh,'CPU ridicat susținut',"$cpuHigh din $($samples.Count) eșantioane au depășit 85%",'Corelează cu procesele dominante și capturează WPR CPU.'),
        @($ramHigh,'Presiune RAM susținută',"$ramHigh din $($samples.Count) eșantioane au depășit 85%",'Verifică working set, commit și paging.'),
        @($diskHigh,'Stocare saturată susținut',"$diskHigh din $($samples.Count) eșantioane au depășit 95% active time",'Corelează cu procesele dominante și WPR DiskIO.'),
        @($gatewayLoss,'Pierderi către gateway',"$gatewayLoss răspunsuri lipsă",'Verifică adaptorul, cablul, Wi-Fi și switch-ul local.'),
        @($targetLoss,'Pierderi către ținta monitorizată',"$targetLoss răspunsuri lipsă",'Compară pierderile gateway versus WAN înainte de remediere.')
    )){if([int]$definition[0] -ge $threshold){$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='Incident Recorder';Constatare=$definition[1];Detalii=$definition[2];Recomandare=$definition[3]})|Out-Null}}
    if(-not $findings.Count){$findings.Add([pscustomobject]@{Severitate='OK';Categorie='Incident Recorder';Constatare='Nu au fost depășite susținut pragurile principale';Detalii="$($samples.Count) eșantioane analizate.";Recomandare='Repetă în timpul reproducerii incidentului dacă simptomele sunt intermitente.'})|Out-Null}
    $topProcesses=@();try{$topProcesses=@(Get-Process -ErrorAction Stop|Sort-Object WorkingSet64 -Descending|Select-Object -First 15 @{N='Proces';E={$_.ProcessName}},Id,@{N='RAM_MB';E={[math]::Round($_.WorkingSet64/1MB,1)}},@{N='CPU_TotalSec';E={if($null-ne$_.CPU){[math]::Round($_.CPU,1)}else{0}}})}catch{}
    $events=@();try{$events=@(Get-WinEvent -FilterHashtable @{LogName=@('System','Application');StartTime=$started;Level=@(1,2,3)} -MaxEvents 80 -ErrorAction Stop|Select-Object TimeCreated,LogName,Id,LevelDisplayName,ProviderName,@{N='Mesaj';E={([string]$_.Message -replace "`r|`n",' ')}})}catch{}
    $summary=[pscustomobject][ordered]@{DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1);IntervalSecunde=$IntervalSeconds;Eșantioane=$samples.Count;CapacitateBuffer=$MaximumSamples;CPU_Max=if($samples){[math]::Round(($samples|Measure-Object CPUProcente -Maximum).Maximum,1)}else{0};RAM_Max=if($samples){[math]::Round(($samples|Measure-Object RAMProcente -Maximum).Maximum,1)}else{0};Disc_Max=if($samples){[math]::Round(($samples|Measure-Object DiscActivProcente -Maximum).Maximum,1)}else{0};PierderiGateway=$gatewayLoss;PierderiȚintă=$targetLoss;Evenimente=$events.Count;PersistatAutomat='Nu'}
    [pscustomobject]@{Success=(@($findings|Where-Object Severitate -eq 'Critic').Count -eq 0);Summary="Incident Recorder: $($samples.Count) eșantioane, CPU max $($summary.CPU_Max)%, RAM max $($summary.RAM_Max)%, disc max $($summary.Disc_Max)%.";Details='Bufferul circular și rezultatele rămân în memorie; apar în fișier numai la exportul explicit al raportului.';ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;RecorderSummary=$summary;RecorderSamples=$samples;RecorderFindings=$findings.ToArray();RecorderTopProcesses=$topProcesses;RecorderEvents=$events}
}

function Get-PCMPlaybookStepCatalog {
    return @(
        [pscustomobject]@{Id='SystemSnapshot';Nume='Snapshot sistem';Modul='PC';Risc='Verde';Online=$false;Descriere='Windows, model, uptime, CPU și memorie.'},
        [pscustomobject]@{Id='StorageSnapshot';Nume='Snapshot stocare';Modul='PC';Risc='Verde';Online=$false;Descriere='Volume, spațiu și stare discuri fizice.'},
        [pscustomobject]@{Id='SecuritySnapshot';Nume='Snapshot securitate';Modul='PC';Risc='Verde';Online=$false;Descriere='Defender și profile Firewall.'},
        [pscustomobject]@{Id='RecentErrors';Nume='Erori recente';Modul='PC';Risc='Verde';Online=$false;Descriere='Evenimente critice/eroare din ultimele 24 ore.'},
        [pscustomobject]@{Id='VssWriters';Nume='VSS writers';Modul='PC';Risc='Verde';Online=$false;Descriere='Starea writerelor VSS, read-only.'},
        [pscustomobject]@{Id='AppUpdates';Nume='Aplicații cu update';Modul='PC';Risc='Verde';Online=$true;Descriere='Inventar WinGet read-only.'},
        [pscustomobject]@{Id='TopologySnapshot';Nume='Snapshot topologie';Modul='Network';Risc='Verde';Online=$false;Descriere='IP, gateway, DNS și vecini ARP/NDP.'},
        [pscustomobject]@{Id='GatewayProbe';Nume='Probe gateway';Modul='Network';Risc='Verde';Online=$false;Descriere='Latență ICMP către gateway.'},
        [pscustomobject]@{Id='DnsProbe';Nume='Probe DNS extern';Modul='Network';Risc='Verde';Online=$true;Descriere='Rezoluție DNS pentru www.microsoft.com.'}
    )
}

function Get-PCMDefaultPlaybooks {
    return @(
        [pscustomobject]@{Id='pc-rapid';Nume='PC - diagnostic rapid';Modul='PC';Descriere='Snapshot sigur pentru prima evaluare.';BuiltIn=$true;Steps=@('SystemSnapshot','StorageSnapshot','SecuritySnapshot','RecentErrors','VssWriters')},
        [pscustomobject]@{Id='network-incident';Nume='Rețea - incident';Modul='Network';Descriere='Topologie locală, gateway și DNS.';BuiltIn=$true;Steps=@('TopologySnapshot','GatewayProbe','DnsProbe','RecentErrors')},
        [pscustomobject]@{Id='pre-maintenance';Nume='PC - înainte de mentenanță';Modul='PC';Descriere='Baseline read-only înainte de schimbări.';BuiltIn=$true;Steps=@('SystemSnapshot','StorageSnapshot','SecuritySnapshot','VssWriters','AppUpdates')}
    )
}

function Get-PCMPlaybooks {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $items=New-Object 'System.Collections.Generic.List[object]';foreach($item in @(Get-PCMDefaultPlaybooks)){$items.Add($item)|Out-Null};$folder=Join-Path $ToolRoot 'Playbooks';if(Test-Path -LiteralPath $folder){foreach($file in @(Get-ChildItem -LiteralPath $folder -File -Filter '*.json' -ErrorAction SilentlyContinue|Sort-Object Name)){try{$value=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8|ConvertFrom-Json;$value|Add-Member -NotePropertyName BuiltIn -NotePropertyValue $false -Force;$value|Add-Member -NotePropertyName Path -NotePropertyValue $file.FullName -Force;$items.Add($value)|Out-Null}catch{}}};return $items.ToArray()
}

function Test-PCMPlaybook {
    param([Parameter(Mandatory=$true)]$Playbook,[ValidateSet('Full','Lite')][string]$Edition='Lite',[switch]$OfflineMode)
    $catalog=@{};foreach($item in @(Get-PCMPlaybookStepCatalog)){$catalog[$item.Id]=$item};$rows=New-Object 'System.Collections.Generic.List[object]';$valid=$true;$index=0
    foreach($id in @($Playbook.Steps)){$index++;if(-not $catalog.ContainsKey([string]$id)){$valid=$false;$rows.Add([pscustomobject]@{Pas=$index;Id=$id;Nume='Necunoscut';Stare='Blocat';Motiv='Pasul nu este în catalogul permis.'})|Out-Null;continue};$step=$catalog[[string]$id];$state=if($OfflineMode -and $step.Online){'Omis offline'}else{'Pregătit'};$rows.Add([pscustomobject]@{Pas=$index;Id=$id;Nume=$step.Nume;Stare=$state;Motiv=$step.Descriere})|Out-Null};if(-not @($Playbook.Steps).Count){$valid=$false};[pscustomobject]@{Valid=$valid;Steps=$rows.ToArray();Summary=if($valid){"$(@($Playbook.Steps).Count) pași validați; numai operații whitelist read-only."}else{'Playbook invalid sau gol.'}}
}

function Save-PCMPlaybook {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$Name,[ValidateSet('PC','Network')][string]$Module='PC',[string]$Description='',[Parameter(Mandatory=$true)][string[]]$Steps)
    $id=($Name.ToLowerInvariant() -replace '[^a-z0-9ăâîșț]+','-').Trim('-');if(-not $id){$id='playbook-'+(Get-Date -Format 'yyyyMMddHHmmss')};$playbook=[pscustomobject][ordered]@{SchemaVersion=1;Id=$id;Nume=$Name.Trim();Modul=$Module;Descriere=$Description.Trim();Steps=@($Steps);UpdatedAt=Get-Date};$validation=Test-PCMPlaybook $playbook;if(-not $validation.Valid){throw $validation.Summary};$folder=Join-Path $ToolRoot 'Playbooks';if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force};$path=Join-Path $folder "$id.json";[IO.File]::WriteAllText($path,($playbook|ConvertTo-Json -Depth 6),(New-Object Text.UTF8Encoding($true)));return $path
}

function Invoke-PCMPlaybook {
    [CmdletBinding()]param([Parameter(Mandatory=$true)]$Playbook,[ValidateSet('Full','Lite')][string]$Edition='Lite',[switch]$OfflineMode,[string]$TopologyEnginePath='',[string]$ExtendedAuditPath='')
    if($TopologyEnginePath -and (Test-Path -LiteralPath $TopologyEnginePath)){. $TopologyEnginePath};if($ExtendedAuditPath -and (Test-Path -LiteralPath $ExtendedAuditPath)){. $ExtendedAuditPath};$validation=Test-PCMPlaybook $Playbook -Edition $Edition -OfflineMode:$OfflineMode;if(-not $validation.Valid){throw $validation.Summary};$results=New-Object 'System.Collections.Generic.List[object]';$findings=New-Object 'System.Collections.Generic.List[object]';$index=0
    foreach($id in @($Playbook.Steps)){$index++;$definition=@(Get-PCMPlaybookStepCatalog|Where-Object Id -eq $id|Select-Object -First 1)[0];$started=Get-Date;if($OfflineMode -and $definition.Online){$results.Add([pscustomobject]@{Pas=$index;Id=$id;Nume=$definition.Nume;Succes=$true;Stare='Omis offline';DuratăSecunde=0;Rezultat='Omis intenționat în modul offline.'})|Out-Null;continue};$success=$true;$summary='';try{switch($id){
        'SystemSnapshot'{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop;$cs=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop;$summary="$($os.Caption) build $($os.BuildNumber); $($cs.Manufacturer) $($cs.Model); RAM $([math]::Round($cs.TotalPhysicalMemory/1GB,1)) GB; uptime $([math]::Round(((Get-Date)-$os.LastBootUpTime).TotalDays,1)) zile."}
        'StorageSnapshot'{$vol=@(Get-Volume -ErrorAction Stop|Where-Object DriveLetter);$low=@($vol|Where-Object{$_.Size -gt 0 -and ($_.SizeRemaining/$_.Size*100) -lt 15});$summary="$($vol.Count) volume; $($low.Count) sub 15% liber.";if($low.Count){$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='Playbook';Constatare='Volume cu spațiu redus';Detalii=($low.DriveLetter -join ', ');Recomandare='Analizează spațiul înainte de operații.'})|Out-Null}}
        'SecuritySnapshot'{$def=Get-MpComputerStatus -ErrorAction Stop;$fw=@(Get-NetFirewallProfile -ErrorAction Stop|Where-Object Enabled);$summary="Defender RT=$($def.RealTimeProtectionEnabled), semnături $($def.AntivirusSignatureLastUpdated); firewall $($fw.Count)/3 profile active."}
        'RecentErrors'{$events=@(Get-WinEvent -FilterHashtable @{LogName=@('System','Application');StartTime=(Get-Date).AddHours(-24);Level=@(1,2)} -MaxEvents 100 -ErrorAction Stop);$summary="$($events.Count) evenimente critice/eroare în ultimele 24 ore.";if($events.Count -gt 20){$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='Playbook';Constatare='Multe erori Windows recente';Detalii="$($events.Count) evenimente în 24h.";Recomandare='Grupează după provider și Event ID.'})|Out-Null}}
        'VssWriters'{$vss=Test-PCMVssWriters;$summary="$($vss.VssFailures) probleme, $($vss.VssTransient) tranzitorii VSS.";if($vss.VssFailures){$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='Playbook';Constatare='VSS writers cu probleme';Detalii=$vss.Details;Recomandare='Reverifică VSS și serviciile writerelor.'})|Out-Null}}
        'AppUpdates'{$winget=Get-Command winget.exe -ErrorAction Stop;$text=& $winget.Source list --upgrade-available --accept-source-agreements --disable-interactivity 2>&1|Out-String;$count=@($text -split "`r?`n"|Where-Object{$_ -match '^\s*\d+\s+upgrades?\s+available'}|ForEach-Object{[int]([regex]::Match($_,'\d+').Value)}|Select-Object -First 1)[0];$summary="$count actualizări WinGet raportate."}
        'TopologySnapshot'{$topology=Invoke-PCMTopologyDiscovery;$summary=$topology.Summary;foreach($finding in @($topology.TopologyFindings|Where-Object Severitate -ne 'OK')){$findings.Add($finding)|Out-Null}}
        'GatewayProbe'{$gateway=@(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop|Sort-Object RouteMetric|Select-Object -ExpandProperty NextHop -First 1)[0];$probe=Get-PCMPingMeasurement $gateway;$success=$probe.Succes;$summary=if($success){"Gateway ${gateway}: $($probe.Ms) ms."}else{"Gateway $gateway nu a răspuns: $($probe.Eroare)"}}
        'DnsProbe'{$resolved=@(Resolve-DnsName www.microsoft.com -Type A -ErrorAction Stop);$summary="DNS: $(@($resolved|Where-Object IPAddress).Count) adrese A returnate."}
    }}catch{$success=$false;$summary=$_.Exception.Message;$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='Playbook';Constatare="Pas eșuat: $($definition.Nume)";Detalii=$summary;Recomandare='Verifică drepturile, modul offline și disponibilitatea componentei.'})|Out-Null};$results.Add([pscustomobject]@{Pas=$index;Id=$id;Nume=$definition.Nume;Succes=$success;Stare=if($success){'Finalizat'}else{'Eșuat'};DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1);Rezultat=$summary})|Out-Null}
    $failed=@($results|Where-Object{-not $_.Succes}).Count;[pscustomobject]@{Success=($failed -eq 0);Summary="Playbook «$($Playbook.Nume)»: $($results.Count-$failed)/$($results.Count) pași finalizați.";Details=(@($results|ForEach-Object{"[$($_.Stare)] $($_.Nume): $($_.Rezultat)"})-join [Environment]::NewLine);ExitCode=if($failed){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;PlaybookSummary=[pscustomobject]@{Nume=$Playbook.Nume;Modul=$Playbook.Modul;Pași=$results.Count;Finalizați=$results.Count-$failed;Eșuați=$failed;Offline=[bool]$OfflineMode};PlaybookSteps=$results.ToArray();PlaybookFindings=$findings.ToArray()}
}

function Get-PCMOfflineVaultRoot {param([string]$ToolRoot)return Join-Path $ToolRoot 'Vault'}
function Get-PCMOfflineVaultIndexPath {param([string]$ToolRoot)return Join-Path (Get-PCMOfflineVaultRoot $ToolRoot) 'vault-index.json'}

function Get-PCMOfflineVaultPackages {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $path=Get-PCMOfflineVaultIndexPath $ToolRoot;if(-not(Test-Path -LiteralPath $path)){return @()};try{$index=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json;return @($index.Packages)}catch{return @()}
}

function Save-PCMOfflineVaultIndex {
    param([string]$ToolRoot,[object[]]$Packages)
    $root=Get-PCMOfflineVaultRoot $ToolRoot;if(-not(Test-Path -LiteralPath $root)){$null=New-Item -ItemType Directory -Path $root -Force};$path=Get-PCMOfflineVaultIndexPath $ToolRoot;$index=[pscustomobject][ordered]@{SchemaVersion=1;UpdatedAt=Get-Date;OperatorManaged=$true;Packages=@($Packages)};[IO.File]::WriteAllText($path,($index|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($true)));return $path
}

function Import-PCMOfflineVaultPackage {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$SourcePath,[Parameter(Mandatory=$true)][string]$UtilityId,[Parameter(Mandatory=$true)][string]$Version,[string]$LicenseNote='Pachet furnizat de operator')
    if(-not(Test-Path -LiteralPath $SourcePath -PathType Leaf)){throw 'Pachetul selectat nu există.'};$safeId=($UtilityId -replace '[^A-Za-z0-9._-]','_');$safeVersion=($Version -replace '[^A-Za-z0-9._-]','_');if(-not $safeId -or -not $safeVersion){throw 'ID-ul utilitarului și versiunea sunt obligatorii.'};$folder=Join-Path (Get-PCMOfflineVaultRoot $ToolRoot) (Join-Path 'Packages' (Join-Path $safeId $safeVersion));if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force};$destination=Join-Path $folder (Split-Path $SourcePath -Leaf);[IO.File]::Copy([IO.Path]::GetFullPath($SourcePath),[IO.Path]::GetFullPath($destination),$true);$file=Get-Item -LiteralPath $destination;$row=[pscustomobject][ordered]@{UtilityId=$UtilityId;Versiune=$Version;Fișier=$file.Name;CaleRelativă=$destination.Substring($ToolRoot.TrimEnd('\').Length).TrimStart('\');SHA256=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash;DimensiuneMB=[math]::Round($file.Length/1MB,2);Licență=$LicenseNote;ImportatLa=Get-Date;Sursă='Import explicit operator'};$packages=New-Object 'System.Collections.Generic.List[object]';foreach($item in @(Get-PCMOfflineVaultPackages $ToolRoot|Where-Object{[string]$_.UtilityId -ne $UtilityId -or [string]$_.Versiune -ne $Version})){$packages.Add($item)|Out-Null};$packages.Add($row)|Out-Null;$null=Save-PCMOfflineVaultIndex $ToolRoot $packages.ToArray();return $row
}

function Test-PCMOfflineVaultIntegrity {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $rows=@(foreach($item in @(Get-PCMOfflineVaultPackages $ToolRoot)){$path=Join-Path $ToolRoot ([string]$item.CaleRelativă);$exists=Test-Path -LiteralPath $path -PathType Leaf;$actual=if($exists){(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash}else{''};[pscustomobject]@{UtilityId=$item.UtilityId;Versiune=$item.Versiune;Fișier=$item.Fișier;DimensiuneMB=$item.DimensiuneMB;Stare=if(-not $exists){'Lipsește'}elseif($actual -eq [string]$item.SHA256){'Valid'}else{'Modificat'};SHA256=$item.SHA256;Cale=$path;Licență=$item.Licență}});$bad=@($rows|Where-Object Stare -ne 'Valid').Count;[pscustomobject]@{Success=($bad -eq 0);Summary="Offline Vault: $($rows.Count) pachete, $bad neconforme.";Details='Pachetele sunt furnizate și gestionate explicit de operator; aplicația nu descarcă și nu redistribuie automat conținut licențiat.';ExitCode=if($bad){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;VaultSummary=[pscustomobject]@{Pachete=$rows.Count;Valide=$rows.Count-$bad;Neconforme=$bad;Locație=Get-PCMOfflineVaultRoot $ToolRoot};VaultPackages=$rows}
}

function Compare-PCMInterventionFiles {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$BeforePath,[Parameter(Mandatory=$true)][string]$AfterPath,[string]$HistoryEnginePath='')
    if($HistoryEnginePath -and (Test-Path -LiteralPath $HistoryEnginePath)){. $HistoryEnginePath};foreach($path in @($BeforePath,$AfterPath)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw "Raportul nu există: $path"}};$before=Get-Content -LiteralPath $BeforePath -Raw -Encoding UTF8|ConvertFrom-Json;$after=Get-Content -LiteralPath $AfterPath -Raw -Encoding UTF8|ConvertFrom-Json;if(-not $before.Metrics -or -not $after.Metrics){throw 'Fișierele selectate nu conțin rapoarte tehnice Corevia comparabile.'};$changes=@(Compare-PCMAuditReports -Current $after -Previous $before);$positive=@($changes|Where-Object Impact -eq 'Pozitiv').Count;$negative=@($changes|Where-Object Impact -eq 'Negativ').Count;$info=$changes.Count-$positive-$negative;$beforeScore=if($before.Metrics.PSObject.Properties['HealthScore']){$before.Metrics.HealthScore}else{'n/a'};$afterScore=if($after.Metrics.PSObject.Properties['HealthScore']){$after.Metrics.HealthScore}else{'n/a'}
    [pscustomobject]@{Success=($negative -eq 0);Summary="Comparație intervenții: $positive îmbunătățiri, $negative degradări, $info schimbări informative.";Details="Scor: $beforeScore -> $afterScore. Înainte: $(Split-Path $BeforePath -Leaf). După: $(Split-Path $AfterPath -Leaf).";ExitCode=if($negative){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;ComparisonSummary=[pscustomobject]@{RaportÎnainte=Split-Path $BeforePath -Leaf;RaportDupă=Split-Path $AfterPath -Leaf;PCÎnainte=$before.ComputerName;PCDupă=$after.ComputerName;ScorÎnainte=$beforeScore;ScorDupă=$afterScore;Pozitive=$positive;Negative=$negative;Informative=$info};ComparisonRows=$changes}
}
