#requires -Version 5.1

function Invoke-PCMFieldProcess {
    param([Parameter(Mandatory=$true)][string]$FilePath,[string[]]$Arguments,[int]$TimeoutSeconds=300)
    $stdout=Join-Path $env:TEMP ("PCM-Field-{0}.out" -f [guid]::NewGuid().ToString('N'));$stderr=Join-Path $env:TEMP ("PCM-Field-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try{
        $process=Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr;$null=$process.Handle
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){try{$process.Kill()}catch{};return [pscustomobject]@{ExitCode=1460;Output='Operația a depășit timpul permis.';TimedOut=$true}}
        $process.Refresh();$parts=@();if(Test-Path -LiteralPath $stdout){$parts+=Get-Content -LiteralPath $stdout -Raw -ErrorAction SilentlyContinue};if(Test-Path -LiteralPath $stderr){$parts+=Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue}
        return [pscustomobject]@{ExitCode=$process.ExitCode;Output=(@($parts|Where-Object{$_}) -join [Environment]::NewLine).Trim();TimedOut=$false}
    }finally{Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue}
}

function New-PCMFieldEvidence {
    param([string]$Signal,[ValidateSet('OK','Informare','Avertizare','Critic','Indisponibil')][string]$Status,[object]$Value,[string]$Details,[string]$Source,[int]$Confidence=100)
    [pscustomobject][ordered]@{Moment=Get-Date;Semnal=$Signal;Stare=$Status;Valoare=$Value;Detalii=$Details;Sursă=$Source;ÎncredereProcente=$Confidence}
}

function Invoke-PCMPowerAudit {
    [CmdletBinding()]
    param()
    $evidence=New-Object 'System.Collections.Generic.List[object]';$batteryRows=New-Object 'System.Collections.Generic.List[object]';$raw=New-Object 'System.Collections.Generic.List[object]'
    try{
        foreach($battery in @(Get-CimInstance Win32_Battery -ErrorAction Stop)){
            $row=[pscustomobject][ordered]@{Nume=$battery.Name;Producător=$battery.Manufacturer;Stare=$battery.Status;ÎncărcareProcente=$battery.EstimatedChargeRemaining;MinuteRămase=$battery.EstimatedRunTime;StatusBaterie=$battery.BatteryStatus;DesignVoltage=$battery.DesignVoltage;Chimie=$battery.Chemistry};$batteryRows.Add($row)|Out-Null
            $status=if([int]$battery.EstimatedChargeRemaining -lt 10 -and [int]$battery.BatteryStatus -ne 2){'Avertizare'}else{'Informare'};$evidence.Add((New-PCMFieldEvidence 'Baterie' $status "$($battery.EstimatedChargeRemaining)%" "$($battery.Name), status $($battery.Status), runtime estimat $($battery.EstimatedRunTime) minute." 'Win32_Battery' 80))|Out-Null
        }
    }catch{$evidence.Add((New-PCMFieldEvidence 'Baterie' Indisponibil '' $_.Exception.Message 'Win32_Battery' 0))|Out-Null}
    foreach($probe in @(@('Stări sleep','/a'),@('Power requests','/requests'),@('Ultima trezire','/lastwake'),@('Wake timers','/waketimers'),@('Dispozitive wake','/devicequery','wake_armed'))){
        try{$arguments=@($probe[1..($probe.Count-1)]);$result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\powercfg.exe') -Arguments $arguments -TimeoutSeconds 45;$raw.Add([pscustomobject]@{Secțiune=$probe[0];Succes=($result.ExitCode -eq 0);Rezultat=$result.Output})|Out-Null;$status=if($result.ExitCode -eq 0){'Informare'}else{'Indisponibil'};$evidence.Add((New-PCMFieldEvidence $probe[0] $status $(if($result.ExitCode -eq 0){'capturat'}else{'eșuat'}) $result.Output 'powercfg' 85))|Out-Null}catch{}
    }
    try{$scheme=(Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\powercfg.exe') -Arguments @('/getactivescheme') -TimeoutSeconds 30);$raw.Add([pscustomobject]@{Secțiune='Plan activ';Succes=($scheme.ExitCode -eq 0);Rezultat=$scheme.Output})|Out-Null;$evidence.Add((New-PCMFieldEvidence 'Plan de alimentare' Informare $scheme.Output 'Planul activ influențează performanța, sleep și consumul.' 'powercfg' 90))|Out-Null}catch{}
    $warnings=@($evidence|Where-Object Stare -in @('Critic','Avertizare')).Count
    return [pscustomobject]@{Success=$true;Summary="Audit Power/Battery: $($batteryRows.Count) baterii și $warnings observații.";Details=(@($raw|ForEach-Object{"$($_.Secțiune)`r`n$($_.Rezultat)"}) -join "`r`n`r`n");ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;PowerSummary=[pscustomobject]@{Baterii=$batteryRows.Count;Observații=$warnings;PlanActiv=(@($raw|Where-Object Secțiune -eq 'Plan activ'|Select-Object -First 1).Rezultat)};PowerEvidence=$evidence.ToArray();PowerBatteries=$batteryRows.ToArray();PowerRaw=$raw.ToArray()}
}

function Invoke-PCMPowerHtmlReport {
    [CmdletBinding()]
    param([ValidateSet('Battery','Energy','SleepStudy','SystemSleep','SystemPower')][string]$Mode,[Parameter(Mandatory=$true)][string]$LogsRoot,[ValidateSet('Full','Lite')][string]$Edition='Lite')
    $adminOnly=$Mode -in @('Energy','SleepStudy','SystemSleep','SystemPower');if($adminOnly -and $Edition -ne 'Full'){return [pscustomobject]@{Success=$false;Summary='Raportul Power selectat necesită FULL.';Details=$Mode;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    if(-not(Test-Path -LiteralPath $LogsRoot)){New-Item -ItemType Directory -Path $LogsRoot -Force|Out-Null};$path=Join-Path $LogsRoot ("Power-{0}-{1}.html" -f $Mode,(Get-Date -Format 'yyyyMMdd-HHmmss'))
    $arguments=switch($Mode){'Battery'{@('/batteryreport','/output',('"'+$path+'"'))}'Energy'{@('/energy','/duration','60','/output',('"'+$path+'"'))}'SleepStudy'{@('/sleepstudy','/duration','7','/output',('"'+$path+'"'))}'SystemSleep'{@('/systemsleepdiagnostics','/duration','7','/output',('"'+$path+'"'))}default{@('/systempowerreport','/duration','7','/output',('"'+$path+'"'))}}
    $result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\powercfg.exe') -Arguments $arguments -TimeoutSeconds $(if($Mode -eq 'Energy'){120}else{60});$exists=Test-Path -LiteralPath $path
    return [pscustomobject]@{Success=($result.ExitCode -eq 0 -and $exists);Summary="Raport Power $Mode $(if($exists){'generat'}else{'negenerat'}).";Details="$($result.Output)`r`nFișier: $path";ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;PowerReport=[pscustomobject]@{Tip=$Mode;Fișier=if($exists){$path}else{''};Data=Get-Date}}
}

function ConvertFrom-PCMDsregStatus {
    param([string]$Text)
    $map=[ordered]@{};foreach($line in ($Text -split "`r?`n")){if($line -match '^\s*([^:|]+?)\s*:\s*(.*?)\s*$'){$key=$matches[1].Trim();$value=$matches[2].Trim();if($key -and -not $map.Contains($key)){$map[$key]=$value}}};return [pscustomobject]$map
}

function Invoke-PCMIdentityAudit {
    [CmdletBinding()]
    param([ValidateSet('Full','Lite')][string]$Edition='Lite',[switch]$OfflineMode)
    $evidence=New-Object 'System.Collections.Generic.List[object]';$raw=New-Object 'System.Collections.Generic.List[object]';$computer=Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue;$domain=if($computer){[string]$computer.Domain}else{''};$domainJoined=[bool]($computer -and $computer.PartOfDomain)
    $evidence.Add((New-PCMFieldEvidence 'Apartenență domeniu' Informare $domainJoined "Workgroup/domain: $domain" 'Win32_ComputerSystem' 100))|Out-Null
    $dsregPath=Join-Path $env:SystemRoot 'System32\dsregcmd.exe';if(Test-Path -LiteralPath $dsregPath){$dsreg=Invoke-PCMFieldProcess -FilePath $dsregPath -Arguments @('/status') -TimeoutSeconds 60;$state=ConvertFrom-PCMDsregStatus $dsreg.Output;$raw.Add([pscustomobject]@{Secțiune='dsregcmd';Rezultat=$dsreg.Output})|Out-Null;foreach($name in @('AzureAdJoined','DomainJoined','DeviceAuthStatus','AzureAdPrt','WamDefaultSet')){if($state.PSObject.Properties[$name]){$value=[string]$state.$name;$status=if($name -eq 'DeviceAuthStatus' -and $value -match 'FAILED'){'Avertizare'}elseif($name -eq 'AzureAdPrt' -and $value -eq 'NO' -and [string]$state.AzureAdJoined -eq 'YES'){'Avertizare'}else{'Informare'};$evidence.Add((New-PCMFieldEvidence "Entra $name" $status $value 'Stare raportată de dsregcmd /status.' 'dsregcmd' 95))|Out-Null}}}
    if($domainJoined){
        try{$secure=Test-ComputerSecureChannel -ErrorAction Stop;$evidence.Add((New-PCMFieldEvidence 'Secure channel' $(if($secure){'OK'}else{'Critic'}) $secure "Relația de încredere cu domeniul $domain." 'Test-ComputerSecureChannel' 98))|Out-Null}catch{$evidence.Add((New-PCMFieldEvidence 'Secure channel' Indisponibil '' $_.Exception.Message 'Test-ComputerSecureChannel' 0))|Out-Null}
        $nltest=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\nltest.exe') -Arguments @("/dsgetdc:$domain") -TimeoutSeconds 60;$raw.Add([pscustomobject]@{Secțiune='DC locator';Rezultat=$nltest.Output})|Out-Null;$evidence.Add((New-PCMFieldEvidence 'DC locator' $(if($nltest.ExitCode -eq 0){'OK'}else{'Critic'}) $(if($nltest.ExitCode -eq 0){'DC găsit'}else{'eșuat'}) $nltest.Output 'nltest' 95))|Out-Null
        if(-not $OfflineMode){try{$srv=Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$domain" -Type SRV -DnsOnly -ErrorAction Stop;$targets=@($srv|Where-Object NameTarget|Select-Object -ExpandProperty NameTarget -Unique);$evidence.Add((New-PCMFieldEvidence 'DNS SRV domeniu' $(if($targets.Count){'OK'}else{'Critic'}) "$($targets.Count) DC-uri" ($targets -join ', ') 'Resolve-DnsName' 98))|Out-Null}catch{$evidence.Add((New-PCMFieldEvidence 'DNS SRV domeniu' Critic 'eșuat' $_.Exception.Message 'Resolve-DnsName' 95))|Out-Null}}
        $gp=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\gpresult.exe') -Arguments @('/R','/SCOPE','COMPUTER') -TimeoutSeconds 90;$raw.Add([pscustomobject]@{Secțiune='Group Policy';Rezultat=$gp.Output})|Out-Null;$evidence.Add((New-PCMFieldEvidence 'Group Policy' $(if($gp.ExitCode -eq 0){'Informare'}else{'Avertizare'}) $(if($gp.ExitCode -eq 0){'capturat'}else{'eșuat'}) $gp.Output 'gpresult' 85))|Out-Null
    }
    $time=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\w32tm.exe') -Arguments @('/query','/status') -TimeoutSeconds 45;$raw.Add([pscustomobject]@{Secțiune='Windows Time';Rezultat=$time.Output})|Out-Null;$evidence.Add((New-PCMFieldEvidence 'Sincronizare timp' $(if($time.ExitCode -eq 0){'Informare'}else{'Avertizare'}) $(if($time.ExitCode -eq 0){'capturat'}else{'eșuat'}) $time.Output 'w32tm' 90))|Out-Null
    $critical=@($evidence|Where-Object Stare -eq 'Critic').Count;$warning=@($evidence|Where-Object Stare -eq 'Avertizare').Count
    return [pscustomobject]@{Success=($critical -eq 0);Summary="Identity/Domain: $critical critice și $warning avertizări.";Details=(@($evidence|ForEach-Object{"[$($_.Stare)] $($_.Semnal): $($_.Valoare) — $($_.Detalii)"}) -join [Environment]::NewLine);ExitCode=if($critical){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;IdentitySummary=[pscustomobject]@{Domeniu=$domain;DomainJoined=$domainJoined;Critice=$critical;Avertizări=$warning};IdentityEvidence=$evidence.ToArray();IdentityRaw=$raw.ToArray()}
}

function Invoke-PCMIdentityRepair {
    [CmdletBinding()]
    param([ValidateSet('ResyncTime','RefreshPolicy','RepairSecureChannel')][string]$Mode,[ValidateSet('Full','Lite')][string]$Edition='Lite')
    if($Edition -ne 'Full'){return [pscustomobject]@{Success=$false;Summary='Remedierea Identity necesită FULL.';Details=$Mode;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    try{
        switch($Mode){
            'ResyncTime'{$result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\w32tm.exe') -Arguments @('/resync','/rediscover') -TimeoutSeconds 90;$success=$result.ExitCode -eq 0;$details=$result.Output;$command='w32tm /resync /rediscover'}
            'RefreshPolicy'{$result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\gpupdate.exe') -Arguments @('/target:computer','/force') -TimeoutSeconds 300;$success=$result.ExitCode -eq 0;$details=$result.Output;$command='gpupdate /target:computer /force'}
            'RepairSecureChannel'{$success=[bool](Test-ComputerSecureChannel -Repair -ErrorAction Stop);$details="Test-ComputerSecureChannel -Repair a returnat $success.";$command='Test-ComputerSecureChannel -Repair'}
        }
    }catch{$success=$false;$details=$_.Exception.Message}
    return [pscustomobject]@{Success=$success;Summary="Remediere Identity ${Mode}: $(if($success){'reușită'}else{'eșuată'}).";Details=$details;ExitCode=if($success){0}else{1};RebootRecommended=($Mode -eq 'RepairSecureChannel');CompletedAt=Get-Date;IdentityRemediation=[pscustomobject]@{Remediere=$Mode;Comandă=$command;Succes=$success;Data=Get-Date}}
}

function Invoke-PCMWifiExtendedAudit {
    [CmdletBinding()]
    param()
    $evidence=New-Object 'System.Collections.Generic.List[object]';$networks=New-Object 'System.Collections.Generic.List[object]';$raw=New-Object 'System.Collections.Generic.List[object]'
    foreach($probe in @(@('Interfețe',@('wlan','show','interfaces')),@('Drivere',@('wlan','show','drivers')),@('Setări',@('wlan','show','settings')),@('Profile',@('wlan','show','profiles')),@('Rețele',@('wlan','show','networks','mode=bssid')))){
        $result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments $probe[1] -TimeoutSeconds 60;$raw.Add([pscustomobject]@{Secțiune=$probe[0];Succes=($result.ExitCode -eq 0);Rezultat=$result.Output})|Out-Null
        if($probe[0] -eq 'Interfețe'){$signal=[regex]::Match($result.Output,'(?im)^\s*(?:Signal|Semnal)\s*:\s*(\d+)%').Groups[1].Value;$channel=[regex]::Match($result.Output,'(?im)^\s*(?:Channel|Canal)\s*:\s*(\d+)').Groups[1].Value;$bssid=[regex]::Match($result.Output,'(?im)^\s*BSSID\s*:\s*([^\r\n]+)').Groups[1].Value;if($signal){$value=[int]$signal;$evidence.Add((New-PCMFieldEvidence 'Semnal Wi-Fi' $(if($value -lt 30){'Critic'}elseif($value -lt 55){'Avertizare'}else{'OK'}) "$value%" "Canal $channel; BSSID $bssid." 'netsh wlan' 90))|Out-Null}}
        if($probe[0] -eq 'Rețele'){
            $currentSsid='';$currentBssid='';foreach($line in ($result.Output -split "`r?`n")){if($line -match '^\s*SSID\s+\d+\s*:\s*(.*)$'){$currentSsid=$matches[1].Trim()}elseif($line -match '^\s*BSSID\s+\d+\s*:\s*(.*)$'){$currentBssid=$matches[1].Trim()}elseif($line -match '^\s*(?:Signal|Semnal)\s*:\s*(\d+)%'){$networks.Add([pscustomobject]@{SSID=$currentSsid;BSSID=$currentBssid;SemnalProcente=[int]$matches[1];Canal='';Radio='';Autentificare=''})|Out-Null}elseif($line -match '^\s*(?:Channel|Canal)\s*:\s*(\d+)'){if($networks.Count){$networks[$networks.Count-1].Canal=$matches[1]}}elseif($line -match '^\s*(?:Radio type|Tip radio)\s*:\s*(.+)$'){if($networks.Count){$networks[$networks.Count-1].Radio=$matches[1].Trim()}}}
        }
    }
    $channelGroups=@($networks|Where-Object Canal|Group-Object Canal|Sort-Object Count -Descending);foreach($group in $channelGroups|Where-Object Count -ge 4){$evidence.Add((New-PCMFieldEvidence "Canal Wi-Fi $($group.Name)" Avertizare "$($group.Count) BSSID-uri" 'Canal aglomerat în scanarea punctuală; confirmă în mai multe poziții și momente.' 'netsh wlan networks' 70))|Out-Null}
    try{$events=@(Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-WLAN-AutoConfig/Operational';StartTime=(Get-Date).AddDays(-7);Level=1,2,3} -MaxEvents 100 -ErrorAction Stop|ForEach-Object{[pscustomobject]@{Data=$_.TimeCreated;Id=$_.Id;Nivel=$_.LevelDisplayName;Mesaj=(([string]$_.Message -replace '\s+',' ').Trim())}})}catch{$events=@()}
    if($events.Count){$evidence.Add((New-PCMFieldEvidence 'Evenimente WLAN' Avertizare $events.Count 'Erori și avertizări WLAN AutoConfig în ultimele 7 zile.' 'WLAN-AutoConfig' 85))|Out-Null}
    $warnings=@($evidence|Where-Object Stare -in @('Critic','Avertizare')).Count
    return [pscustomobject]@{Success=$true;Summary="Audit Wi-Fi: $($networks.Count) BSSID-uri, $warnings observații.";Details=(@($evidence|ForEach-Object{"[$($_.Stare)] $($_.Semnal): $($_.Valoare) — $($_.Detalii)"}) -join [Environment]::NewLine);ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;WifiSummary=[pscustomobject]@{BSSIDuri=$networks.Count;Canale=$channelGroups.Count;Observații=$warnings;Evenimente=$events.Count};WifiEvidence=$evidence.ToArray();WifiNetworks=$networks.ToArray();WifiEvents=$events;WifiRaw=$raw.ToArray()}
}

function Invoke-PCMWlanReport {
    [CmdletBinding()]
    param()
    $result=Invoke-PCMFieldProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('wlan','show','wlanreport') -TimeoutSeconds 120;$candidate=Join-Path $env:ProgramData 'Microsoft\Windows\WlanReport\wlan-report-latest.html';$exists=Test-Path -LiteralPath $candidate
    return [pscustomobject]@{Success=($result.ExitCode -eq 0 -and $exists);Summary="WLAN Report $(if($exists){'generat'}else{'indisponibil'}).";Details="$($result.Output)`r`nFișier: $candidate";ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;WlanReport=[pscustomobject]@{Fișier=if($exists){$candidate}else{''};Data=Get-Date}}
}

function New-PCMLongMonitorFinding {
    param([string]$Severity,[string]$Title,[string]$Details,[string]$Recommendation)
    [pscustomobject]@{Severitate=$Severity;Categorie='Monitorizare lungă';Constatare=$Title;Detalii=$Details;Recomandare=$Recommendation;ActionId=''}
}

function Invoke-PCMLongMonitor {
    [CmdletBinding()]
    param([ValidateRange(1,480)][int]$DurationMinutes=15,[ValidateRange(2,60)][int]$IntervalSeconds=5,[string[]]$Targets=@('1.1.1.1'),[int]$DurationSeconds=0)
    $totalSeconds=if($DurationSeconds -gt 0){[math]::Min(28800,$DurationSeconds)}else{$DurationMinutes*60};$started=Get-Date;$samples=New-Object 'System.Collections.Generic.List[object]';$topProcesses=New-Object 'System.Collections.Generic.List[object]';$pings=@{};$iteration=0;$topName='';$topCpu=0;$processEvery=[math]::Max(1,[math]::Ceiling(10/$IntervalSeconds));foreach($target in @($Targets|Where-Object{$_})){try{$pings[$target]=New-Object Net.NetworkInformation.Ping}catch{}}
    try{
        while(((Get-Date)-$started).TotalSeconds -lt $totalSeconds){$iteration++;$at=Get-Date;$cpu=0;$memory=0;$queue=0;$diskBusy=0;$retrans=0
            try{$cpu=[math]::Round((Get-CimInstance Win32_Processor -ErrorAction Stop|Measure-Object LoadPercentage -Average).Average,1)}catch{};try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop;$memory=[math]::Round((1-([double]$os.FreePhysicalMemory/[double]$os.TotalVisibleMemorySize))*100,1)}catch{};try{$disk=Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction Stop;$queue=[math]::Round([double]$disk.CurrentDiskQueueLength,2);$diskBusy=[math]::Round([double]$disk.PercentDiskTime,1)}catch{};try{$tcp=Get-CimInstance Win32_PerfFormattedData_Tcpip_TCPv4 -ErrorAction Stop;$retrans=[long]$tcp.SegmentsRetransmittedPersec}catch{}
            $latencies=[ordered]@{};foreach($target in $pings.Keys){try{$reply=$pings[$target].Send($target,700);$latencies[$target]=if($reply.Status -eq 'Success'){[double]$reply.RoundtripTime}else{-1}}catch{$latencies[$target]=-1}}
            $networkErrors=0;$networkDiscards=0;try{$stats=@(Get-NetAdapterStatistics -ErrorAction Stop);$networkErrors=[long](($stats|Measure-Object ReceivedPacketErrors -Sum).Sum)+[long](($stats|Measure-Object OutboundPacketErrors -Sum).Sum);$networkDiscards=[long](($stats|Measure-Object ReceivedDiscardedPackets -Sum).Sum)+[long](($stats|Measure-Object OutboundDiscardedPackets -Sum).Sum)}catch{}
            if($iteration -eq 1 -or ($iteration % $processEvery) -eq 0){try{$top=@(Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction Stop|Where-Object{$_.Name -notin @('_Total','Idle') -and $_.IDProcess -gt 0}|Sort-Object PercentProcessorTime -Descending|Select-Object -First 5);foreach($proc in $top){$topProcesses.Add([pscustomobject]@{Moment=$at;Proces=$proc.Name;PID=$proc.IDProcess;CPUProcente=[double]$proc.PercentProcessorTime;RamMB=[math]::Round([double]$proc.WorkingSetPrivate/1MB);Handles=$proc.HandleCount})|Out-Null};$topName=if($top.Count){$top[0].Name}else{''};$topCpu=if($top.Count){[double]$top[0].PercentProcessorTime}else{0}}catch{$topName='';$topCpu=0}}
            $samples.Add([pscustomobject][ordered]@{Moment=$at;Secunde=[math]::Round(($at-$started).TotalSeconds,1);CPUProcente=$cpu;RAMProcente=$memory;DiscBusyProcente=$diskBusy;CoadăDisc=$queue;RetransmisiiTCPPeSec=$retrans;EroriAdaptor=$networkErrors;DiscardAdaptor=$networkDiscards;ProcesDominant=$topName;ProcesDominantCPU=$topCpu;Ținte=($latencies|ConvertTo-Json -Compress)})|Out-Null
            $remaining=$totalSeconds-((Get-Date)-$started).TotalSeconds;if($remaining -gt 0){Start-Sleep -Milliseconds ([int]([math]::Min($IntervalSeconds,$remaining)*1000))}
        }
    }finally{foreach($ping in $pings.Values){try{$ping.Dispose()}catch{}}}
    $findings=New-Object 'System.Collections.Generic.List[object]';$cpuHigh=@($samples|Where-Object CPUProcente -ge 90).Count;$ramHigh=@($samples|Where-Object RAMProcente -ge 90).Count;$diskHigh=@($samples|Where-Object{$_.DiscBusyProcente -ge 95 -or $_.CoadăDisc -ge 5}).Count;$retransHigh=@($samples|Where-Object RetransmisiiTCPPeSec -gt 5).Count
    if($cpuHigh -ge [math]::Max(2,[math]::Ceiling($samples.Count*.2))){$findings.Add((New-PCMLongMonitorFinding Avertizare 'CPU ridicat susținut' "$cpuHigh/$($samples.Count) eșantioane peste 90%." 'Verifică procesele dominante și capturează WPR CPU.'))|Out-Null};if($ramHigh -ge [math]::Max(2,[math]::Ceiling($samples.Count*.2))){$findings.Add((New-PCMLongMonitorFinding Avertizare 'Presiune de memorie' "$ramHigh/$($samples.Count) eșantioane peste 90%." 'Urmărește Private Bytes/handles și folosește VMMap/ProcDump.'))|Out-Null};if($diskHigh -ge [math]::Max(2,[math]::Ceiling($samples.Count*.2))){$findings.Add((New-PCMLongMonitorFinding Avertizare 'Stocare saturată' "$diskHigh/$($samples.Count) eșantioane cu busy/queue ridicat." 'Corelează procesul, latența, SMART și WPR DiskIO.'))|Out-Null};if($retransHigh){$findings.Add((New-PCMLongMonitorFinding Avertizare 'Retransmisii TCP recurente' "$retransHigh eșantioane peste prag." 'Compară gateway/WAN și rulează captură în interval.'))|Out-Null};if(-not $findings.Count){$findings.Add((New-PCMLongMonitorFinding OK 'Nu au fost observate praguri susținute' 'Eșantioanele nu au depășit pragurile definite suficient de mult.' 'Pentru probleme rare crește durata.'))|Out-Null}
    $processSummary=@($topProcesses|Group-Object Proces|ForEach-Object{$rows=@($_.Group);[pscustomobject]@{Proces=$_.Name;Eșantioane=$rows.Count;CPUMax=[math]::Round(($rows|Measure-Object CPUProcente -Maximum).Maximum,1);CPUMedie=[math]::Round(($rows|Measure-Object CPUProcente -Average).Average,1);RAMMaxMB=[math]::Round(($rows|Measure-Object RamMB -Maximum).Maximum,1);HandlesMax=($rows|Measure-Object Handles -Maximum).Maximum}}|Sort-Object CPUMax,RAMMaxMB -Descending|Select-Object -First 50)
    $timeline=if(Get-Command Get-PCMIncidentTimeline -ErrorAction SilentlyContinue){@(Get-PCMIncidentTimeline -Minutes ([math]::Max(5,[math]::Ceiling($totalSeconds/60))) -MaxEvents 300)}else{@()};$summary=[pscustomobject]@{DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1);IntervalSecunde=$IntervalSeconds;Eșantioane=$samples.Count;CPUMax=if($samples.Count){[math]::Round(($samples|Measure-Object CPUProcente -Maximum).Maximum,1)}else{0};RAMMax=if($samples.Count){[math]::Round(($samples|Measure-Object RAMProcente -Maximum).Maximum,1)}else{0};DiscBusyMax=if($samples.Count){[math]::Round(($samples|Measure-Object DiscBusyProcente -Maximum).Maximum,1)}else{0};CoadăDiscMax=if($samples.Count){[math]::Round(($samples|Measure-Object CoadăDisc -Maximum).Maximum,2)}else{0};RetransmisiiMax=if($samples.Count){($samples|Measure-Object RetransmisiiTCPPeSec -Maximum).Maximum}else{0};Evenimente=$timeline.Count}
    return [pscustomobject]@{Success=$true;Summary="Monitorizare lungă: $($samples.Count) eșantioane, $(@($findings|Where-Object Severitate -ne 'OK').Count) observații.";Details=($summary|Format-List|Out-String)+(@($findings|ForEach-Object{"[$($_.Severitate)] $($_.Constatare): $($_.Detalii)"}) -join [Environment]::NewLine);ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;LongMonitorSummary=$summary;LongMonitorSamples=$samples.ToArray();LongMonitorTopProcesses=$processSummary;LongMonitorFindings=$findings.ToArray();LongMonitorTimeline=$timeline}
}

function Find-PCMFieldUtility {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string[]]$Names)
    foreach($root in @((Join-Path $ToolRoot 'Integrations\Sysinternals'),(Join-Path $ToolRoot 'Integrations'))){if(-not(Test-Path -LiteralPath $root)){continue};foreach($name in $Names){try{$match=Get-ChildItem -LiteralPath $root -Recurse -File -Filter $name -ErrorAction Stop|Select-Object -First 1;if($match){return $match.FullName}}catch{}}};return ''
}

function Invoke-PCMProcmonCapture {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$LogsRoot,[ValidateRange(10,300)][int]$DurationSeconds=30)
    $procmon=Find-PCMFieldUtility -ToolRoot $ToolRoot -Names @('Procmon64.exe','Procmon.exe');if(-not $procmon){return [pscustomobject]@{Success=$false;Summary='Procmon nu este disponibil.';Details='Pregătește Sysinternals Suite.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    if(-not(Test-Path -LiteralPath $LogsRoot)){New-Item -ItemType Directory -Path $LogsRoot -Force|Out-Null};$stamp=Get-Date -Format 'yyyyMMdd-HHmmss';$pml=Join-Path $LogsRoot "Procmon-$stamp.pml";$csv=Join-Path $LogsRoot "Procmon-$stamp.csv"
    try{$start=Start-Process -FilePath $procmon -ArgumentList @('/AcceptEula','/Quiet','/Minimized','/BackingFile',('"'+$pml+'"')) -PassThru -WindowStyle Hidden;Start-Sleep -Seconds $DurationSeconds;$null=Invoke-PCMFieldProcess -FilePath $procmon -Arguments @('/Terminate') -TimeoutSeconds 60;Start-Sleep -Seconds 2;$convert=Invoke-PCMFieldProcess -FilePath $procmon -Arguments @('/AcceptEula','/Quiet','/OpenLog',('"'+$pml+'"'),'/SaveAs',('"'+$csv+'"')) -TimeoutSeconds 300}catch{return [pscustomobject]@{Success=$false;Summary='Captura Procmon a eșuat.';Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}
    $denied=0;$notFound=0;$events=0;if(Test-Path -LiteralPath $csv){try{$rows=@(Get-Content -LiteralPath $csv -TotalCount 50001 -ErrorAction Stop|ConvertFrom-Csv);$events=$rows.Count;$denied=@($rows|Where-Object Result -match 'ACCESS DENIED').Count;$notFound=@($rows|Where-Object Result -match 'NAME NOT FOUND|PATH NOT FOUND').Count}catch{}}
    $ok=Test-Path -LiteralPath $pml;return [pscustomobject]@{Success=$ok;Summary="Procmon $DurationSeconds sec: $events evenimente analizate, $denied ACCESS DENIED, $notFound NOT FOUND.";Details="PML: $pml`r`nCSV: $csv`r`nConversie: $($convert.Output)";ExitCode=if($ok){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;ProcmonSummary=[pscustomobject]@{DuratăSecunde=$DurationSeconds;EvenimenteAnalizate=$events;AccessDenied=$denied;NotFound=$notFound;PML=if($ok){$pml}else{''};CSV=if(Test-Path -LiteralPath $csv){$csv}else{''}}}
}

function Invoke-PCMProcDumpTrigger {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$LogsRoot,[Parameter(Mandatory=$true)][string]$ProcessName,[ValidateSet('Hang','Exception','Cpu','Memory')][string]$Trigger='Hang',[ValidateRange(1,100000)][int]$Threshold=80,[ValidateRange(30,1800)][int]$TimeoutSeconds=600)
    if($ProcessName -notmatch '^[A-Za-z0-9_. -]{1,100}$'){return [pscustomobject]@{Success=$false;Summary='Numele procesului nu este valid.';Details=$ProcessName;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}};$procDump=Find-PCMFieldUtility -ToolRoot $ToolRoot -Names @('procdump64.exe','procdump.exe');if(-not $procDump){return [pscustomobject]@{Success=$false;Summary='ProcDump nu este disponibil.';Details='Pregătește Sysinternals Suite.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    if(-not(Test-Path -LiteralPath $LogsRoot)){New-Item -ItemType Directory -Path $LogsRoot -Force|Out-Null};$folder=Join-Path $LogsRoot ("ProcDump-{0}-{1}" -f ($ProcessName -replace '[^A-Za-z0-9_.-]','_'),(Get-Date -Format 'yyyyMMdd-HHmmss'));New-Item -ItemType Directory -Path $folder -Force|Out-Null
    $arguments=@('-accepteula','-ma','-n','1');switch($Trigger){'Hang'{$arguments+=@('-h')};'Exception'{$arguments+=@('-e','1')};'Cpu'{$arguments+=@('-c',[string]$Threshold,'-s','10')};'Memory'{$arguments+=@('-m',[string]$Threshold)}};$arguments+=@($ProcessName,('"'+$folder+'"'));$result=Invoke-PCMFieldProcess -FilePath $procDump -Arguments $arguments -TimeoutSeconds $TimeoutSeconds;$dumps=@(Get-ChildItem -LiteralPath $folder -File -Filter '*.dmp' -ErrorAction SilentlyContinue);$ok=$dumps.Count -gt 0
    return [pscustomobject]@{Success=$ok;Summary="ProcDump $Trigger pentru ${ProcessName}: $(if($ok){"$($dumps.Count) dump-uri"}elseif($result.TimedOut){'pragul nu s-a declanșat în interval'}else{'eșuat'}).";Details="$($result.Output)`r`nFolder: $folder";ExitCode=if($ok){0}elseif($result.TimedOut){1460}else{$result.ExitCode};RebootRecommended=$false;CompletedAt=Get-Date;ProcDumpSummary=[pscustomobject]@{Proces=$ProcessName;Trigger=$Trigger;Prag=$Threshold;Dumpuri=$dumps.Count;Folder=$folder;Fișiere=(@($dumps.FullName)-join '; ')}}
}

function Test-PCMTlsEndpoint {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Target,[ValidateRange(1,65535)][int]$Port=443,[ValidateRange(1,30)][int]$TimeoutSeconds=8)
    $client=New-Object Net.Sockets.TcpClient
    try{$async=$client.BeginConnect($Target,$Port,$null,$null);if(-not $async.AsyncWaitHandle.WaitOne($TimeoutSeconds*1000)){throw 'Timeout TCP'};$client.EndConnect($async);$ssl=New-Object Net.Security.SslStream($client.GetStream(),$false,({$true}));$ssl.ReadTimeout=$TimeoutSeconds*1000;$ssl.WriteTimeout=$TimeoutSeconds*1000;$ssl.AuthenticateAsClient($Target);$protocol=[string]$ssl.SslProtocol;$cert=New-Object Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate);$days=[math]::Floor(($cert.NotAfter-(Get-Date)).TotalDays);$row=[pscustomobject][ordered]@{Țintă=$Target;Port=$Port;Protocol=$protocol;Cipher=$ssl.CipherAlgorithm;CipherStrength=$ssl.CipherStrength;Subiect=$cert.Subject;Emitent=$cert.Issuer;ValidDeLa=$cert.NotBefore;Expiră=$cert.NotAfter;ZilePânăLaExpirare=$days;Thumbprint=$cert.Thumbprint};$ssl.Dispose();return [pscustomobject]@{Success=($days -ge 0);Summary="TLS $Target`:$Port — $protocol, certificat expiră în $days zile.";Details=($row|Format-List|Out-String);ExitCode=if($days -ge 0){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;TlsEndpoint=$row}}catch{return [pscustomobject]@{Success=$false;Summary="TLS $Target`:$Port a eșuat.";Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}finally{$client.Close()}
}

function Get-PCMInstalledApplicationInventory {
    $rows=New-Object 'System.Collections.Generic.List[object]';foreach($path in @('HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*')){try{foreach($app in @(Get-ItemProperty $path -ErrorAction Stop|Where-Object DisplayName)){$rows.Add([pscustomobject]@{Nume=[string]$app.DisplayName;Versiune=[string]$app.DisplayVersion;Producător=[string]$app.Publisher})|Out-Null}}catch{}};return @($rows.ToArray()|Sort-Object Nume,Versiune -Unique)
}

function Invoke-PCMExposureReview {
    [CmdletBinding()]
    param([switch]$OfflineMode)
    if($OfflineMode){return [pscustomobject]@{Success=$false;Summary='Revizuirea KEV este omisă în modul offline.';Details='Catalogul CISA nu este descărcat.';ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    $url='https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json';try{$feed=Invoke-RestMethod -Uri $url -UseBasicParsing -Headers @{'User-Agent'='Corevia-PC-Toolkit/1.3'} -TimeoutSec 45 -ErrorAction Stop}catch{return [pscustomobject]@{Success=$false;Summary='Catalogul CISA KEV nu a putut fi citit.';Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}
    $apps=@(Get-PCMInstalledApplicationInventory);$matches=New-Object 'System.Collections.Generic.List[object]';$normalize={param([string]$Text)(($Text.ToLowerInvariant() -replace '[^a-z0-9]+',' ').Trim())}
    foreach($kev in @($feed.vulnerabilities)){$vendor=& $normalize ([string]$kev.vendorProject);$product=& $normalize ([string]$kev.product);if($product.Length -lt 5){continue};foreach($app in $apps){$appName=& $normalize "$($app.Producător) $($app.Nume)";$vendorOk=(-not $vendor -or $appName -match [regex]::Escape($vendor));$productOk=$appName -match [regex]::Escape($product);if($vendorOk -and $productOk){$matches.Add([pscustomobject][ordered]@{Evaluare='Potențială — versiunea nu este confirmată automat';Aplicație=$app.Nume;VersiuneInstalată=$app.Versiune;Producător=$app.Producător;CVE=$kev.cveID;ProdusKEV="$($kev.vendorProject) $($kev.product)";Titlu=$kev.vulnerabilityName;DataAdăugării=$kev.dateAdded;Ransomware=$kev.knownRansomwareCampaignUse;AcțiuneCerută=$kev.requiredAction;TermenCISA=$kev.dueDate})|Out-Null;break}}}
    $ransom=@($matches|Where-Object Ransomware -match 'Known').Count;return [pscustomobject]@{Success=$true;Summary="CISA KEV: $($matches.Count) potriviri potențiale, dintre care $ransom marcate ransomware.";Details='Potrivirea este orientativă după numele produsului. Catalogul KEV nu oferă întotdeauna intervale de versiuni suficiente; verifică advisory-ul producătorului înainte de concluzie.';ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;ExposureSummary=[pscustomobject]@{CatalogVersion=$feed.catalogVersion;DataCatalog=$feed.dateReleased;Aplicații=$apps.Count;Potriviri=$matches.Count;Ransomware=$ransom;Sursă=$url};ExposureMatches=$matches.ToArray()}
}

function Invoke-PCMPrintRepair {
    [CmdletBinding()]
    param([ValidateSet('RestartSpooler','ClearQueue')][string]$Mode,[ValidateSet('Full','Lite')][string]$Edition='Lite')
    if($Edition -ne 'Full'){return [pscustomobject]@{Success=$false;Summary='Remedierea imprimării necesită FULL.';Details=$Mode;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    $removed=0;$beforeStatus='Necunoscut';$afterStatus='Necunoscut';$beforeFiles=0;$afterFiles=0
    try{
        try{$beforeStatus=[string](Get-Service Spooler -ErrorAction Stop).Status}catch{}
        $spool=Join-Path $env:SystemRoot 'System32\spool\PRINTERS';$beforeFiles=@(Get-ChildItem -LiteralPath $spool -File -Force -ErrorAction SilentlyContinue).Count
        if($Mode -eq 'RestartSpooler'){
            Restart-Service Spooler -Force -ErrorAction Stop
            (Get-Service Spooler -ErrorAction Stop).WaitForStatus([ServiceProcess.ServiceControllerStatus]::Running,[TimeSpan]::FromSeconds(20))
            $details='Serviciul Spooler a fost restartat. Niciun fișier de job nu a fost șters.'
        }else{
            Stop-Service Spooler -Force -ErrorAction Stop
            try{$root=(Resolve-Path -LiteralPath $spool -ErrorAction Stop).Path.TrimEnd('\')+'\';foreach($file in @(Get-ChildItem -LiteralPath $spool -File -Force -ErrorAction SilentlyContinue)){if(([IO.Path]::GetFullPath($file.FullName)).StartsWith($root,[StringComparison]::OrdinalIgnoreCase)){Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop;$removed++}}}finally{Start-Service Spooler -ErrorAction Stop}
            (Get-Service Spooler -ErrorAction Stop).WaitForStatus([ServiceProcess.ServiceControllerStatus]::Running,[TimeSpan]::FromSeconds(20))
            $details="$removed fișiere de job au fost eliminate definitiv din coada locală."
        }
        $afterStatus=[string](Get-Service Spooler -ErrorAction Stop).Status;$afterFiles=@(Get-ChildItem -LiteralPath $spool -File -Force -ErrorAction SilentlyContinue).Count;$success=($afterStatus -eq 'Running')
        $details+=" Înainte: Spooler $beforeStatus, $beforeFiles fișiere. După: Spooler $afterStatus, $afterFiles fișiere."
    }catch{$success=$false;$details=$_.Exception.Message;try{$afterStatus=[string](Get-Service Spooler -ErrorAction SilentlyContinue).Status}catch{}}
    return [pscustomobject]@{Success=$success;Summary="Remediere imprimare ${Mode}: $(if($success){'reușită'}else{'eșuată'}).";Details=$details;ExitCode=if($success){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;PrintRemediation=[pscustomobject]@{Remediere=$Mode;StareÎnainte=$beforeStatus;StareDupă=$afterStatus;FișiereÎnainte=$beforeFiles;FișiereEliminate=$removed;FișiereDupă=$afterFiles;Succes=$success;Data=Get-Date}}
}

function Invoke-PCMRemoteEndpointAudit {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ComputerName,[switch]$Authorized)
    if($ComputerName -notmatch '^[A-Za-z0-9._-]{1,255}$'){return [pscustomobject]@{Success=$false;Summary='Numele țintei remote nu este valid.';Details=$ComputerName;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}};if(-not $Authorized){return [pscustomobject]@{Success=$false;Summary='Auditul remote necesită confirmarea autorizării.';Details=$ComputerName;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    $ports=New-Object 'System.Collections.Generic.List[object]';foreach($port in @(135,445,3389,5985,5986)){try{$client=New-Object Net.Sockets.TcpClient;$async=$client.BeginConnect($ComputerName,$port,$null,$null);$open=$async.AsyncWaitHandle.WaitOne(1200);if($open){try{$client.EndConnect($async)}catch{$open=$false}};$client.Close();$ports.Add([pscustomobject]@{Țintă=$ComputerName;Port=$port;Deschis=[bool]$open})|Out-Null}catch{$ports.Add([pscustomobject]@{Țintă=$ComputerName;Port=$port;Deschis=$false})|Out-Null}}
    $remote=@();if(@($ports|Where-Object{$_.Port -in @(5985,5986) -and $_.Deschis}).Count){try{$sessionOptions=New-PSSessionOption -OpenTimeout 5000 -OperationTimeout 15000;$remote=@(Invoke-Command -ComputerName $ComputerName -SessionOption $sessionOptions -ErrorAction Stop -ScriptBlock {$os=Get-CimInstance Win32_OperatingSystem;$disk=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'";[pscustomobject]@{Computer=$env:COMPUTERNAME;Windows=$os.Caption;Build=$os.BuildNumber;UptimeDays=[math]::Round(((Get-Date)-$os.LastBootUpTime).TotalDays,1);SystemDriveFreePct=[math]::Round(($disk.FreeSpace/$disk.Size)*100,1);PendingReboot=(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')}})}catch{$remote=@([pscustomobject]@{Computer=$ComputerName;Eroare=$_.Exception.Message})}}
    return [pscustomobject]@{Success=$true;Summary="Audit remote ${ComputerName}: $(@($ports|Where-Object Deschis).Count)/$($ports.Count) porturi uzuale accesibile.";Details=($ports|Format-Table|Out-String)+($remote|Format-List|Out-String);ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;RemoteEndpointSummary=[pscustomobject]@{Țintă=$ComputerName;PorturiDeschise=@($ports|Where-Object Deschis).Count;WinRMDate=$remote.Count};RemoteEndpointPorts=$ports.ToArray();RemoteEndpointInventory=$remote}
}
