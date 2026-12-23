#requires -Version 5.1

function Invoke-PCMNetworkProcess {
    param([Parameter(Mandatory=$true)][string]$FilePath,[string[]]$Arguments,[int]$TimeoutSeconds=300)
    $stdout=Join-Path $env:TEMP ("PCM-Network-{0}.out" -f [guid]::NewGuid().ToString('N'));$stderr=Join-Path $env:TEMP ("PCM-Network-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try{
        $process=Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr;$handle=$process.Handle
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){try{$process.Kill()}catch{};return [pscustomobject]@{ExitCode=1460;Output='Testul a depășit timpul permis.';TimedOut=$true}}
        $process.Refresh();$output=@();if(Test-Path -LiteralPath $stdout){$output+=Get-Content -LiteralPath $stdout -Raw -ErrorAction SilentlyContinue};if(Test-Path -LiteralPath $stderr){$output+=Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue}
        return [pscustomobject]@{ExitCode=$process.ExitCode;Output=(@($output|Where-Object{$_}) -join [Environment]::NewLine).Trim();TimedOut=$false}
    }finally{Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue}
}

function Get-PCMDefaultGateway {
    try{$route=Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop|Where-Object NextHop -ne '0.0.0.0'|Sort-Object RouteMetric,InterfaceMetric|Select-Object -First 1;if($route){return [string]$route.NextHop}}catch{}
    try{$adapter=Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' -ErrorAction Stop|Where-Object DefaultIPGateway|Select-Object -First 1;if($adapter){return [string]@($adapter.DefaultIPGateway)[0]}}catch{}
    return ''
}

function Measure-PCMPingSeries {
    param([Parameter(Mandatory=$true)][string]$Target,[ValidateRange(1,900)][int]$Samples=60)
    $values=New-Object 'System.Collections.Generic.List[double]';$sent=0;$received=0;$ping=New-Object Net.NetworkInformation.Ping
    try{
        for($i=0;$i -lt $Samples;$i++){
            $iteration=[Diagnostics.Stopwatch]::StartNew();$sent++
            try{$reply=$ping.Send($Target,800);if($reply.Status -eq [Net.NetworkInformation.IPStatus]::Success){$received++;$values.Add([double]$reply.RoundtripTime)|Out-Null}}catch{}
            $iteration.Stop();$remaining=1000-[int]$iteration.ElapsedMilliseconds;if($remaining -gt 0 -and $i -lt $Samples-1){Start-Sleep -Milliseconds $remaining}
        }
    }finally{$ping.Dispose()}
    $average=if($values.Count){($values|Measure-Object -Average).Average}else{0};$minimum=if($values.Count){($values|Measure-Object -Minimum).Minimum}else{0};$maximum=if($values.Count){($values|Measure-Object -Maximum).Maximum}else{0}
    $jitterValues=New-Object 'System.Collections.Generic.List[double]';for($i=1;$i -lt $values.Count;$i++){$jitterValues.Add([math]::Abs($values[$i]-$values[$i-1]))|Out-Null};$jitter=if($jitterValues.Count){($jitterValues|Measure-Object -Average).Average}else{0}
    return [pscustomobject][ordered]@{Țintă=$Target;Trimise=$sent;Primite=$received;PierderiProcente=if($sent){[math]::Round((($sent-$received)/$sent)*100,1)}else{100};MinMs=[math]::Round($minimum,1);MedieMs=[math]::Round($average,1);MaxMs=[math]::Round($maximum,1);JitterMs=[math]::Round($jitter,1)}
}

function Measure-PCMDnsLatency {
    param([string]$Name='www.microsoft.com',[int]$Samples=5)
    $values=New-Object 'System.Collections.Generic.List[double]';$failures=0
    for($i=0;$i -lt $Samples;$i++){$watch=[Diagnostics.Stopwatch]::StartNew();try{$null=Resolve-DnsName -Name $Name -Type A -DnsOnly -ErrorAction Stop;$watch.Stop();$values.Add($watch.Elapsed.TotalMilliseconds)|Out-Null}catch{$watch.Stop();$failures++}}
    return [pscustomobject]@{Nume=$Name;Încercări=$Samples;Eșecuri=$failures;MedieMs=if($values.Count){[math]::Round(($values|Measure-Object -Average).Average,1)}else{0};MaxMs=if($values.Count){[math]::Round(($values|Measure-Object -Maximum).Maximum,1)}else{0}}
}

function Invoke-PCMNetworkQualityTest {
    [CmdletBinding()]
    param([ValidateRange(5,900)][int]$DurationSeconds=60,[string]$InternetTarget='1.1.1.1')
    $gateway=Get-PCMDefaultGateway;$targets=New-Object 'System.Collections.Generic.List[string]';if($gateway){$targets.Add($gateway)|Out-Null};if($InternetTarget -and $InternetTarget -ne $gateway){$targets.Add($InternetTarget)|Out-Null}
    $rows=New-Object 'System.Collections.Generic.List[object]';foreach($target in $targets){$rows.Add((Measure-PCMPingSeries -Target $target -Samples $DurationSeconds))|Out-Null}
    $dns=Measure-PCMDnsLatency;$warnings=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in $rows){if($row.PierderiProcente -gt 2){$warnings.Add("pierderi $($row.PierderiProcente)% către $($row.Țintă)")|Out-Null};if($row.JitterMs -gt 30){$warnings.Add("jitter $($row.JitterMs) ms către $($row.Țintă)")|Out-Null};if($row.MedieMs -gt 150){$warnings.Add("latență medie $($row.MedieMs) ms către $($row.Țintă)")|Out-Null}}
    if($dns.Eșecuri -gt 0){$warnings.Add("$($dns.Eșecuri) eșecuri DNS")|Out-Null}
    $details=@($rows|ForEach-Object{"$($_.Țintă): loss $($_.PierderiProcente)%, min/avg/max $($_.MinMs)/$($_.MedieMs)/$($_.MaxMs) ms, jitter $($_.JitterMs) ms"}) -join "`r`n";$details+="`r`nDNS $($dns.Nume): medie $($dns.MedieMs) ms, maxim $($dns.MaxMs) ms, eșecuri $($dns.Eșecuri)/$($dns.Încercări).";if($warnings.Count){$details+="`r`nObservații: $($warnings -join '; ')."}
    return [pscustomobject]@{Success=$true;Summary="Test rețea de $DurationSeconds secunde: $($warnings.Count) observații.";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;NetworkQuality=$rows.ToArray();DnsQuality=$dns;Gateway=$gateway}
}

function Test-PCMNetworkTarget {
    param([string]$Target)
    if(-not $Target -or $Target.Length -gt 255 -or $Target -match '\s|[;&|<>`$]'){return $false}
    return $Target -match '^[A-Za-z0-9._:/-]+$'
}

function Find-PCMNmap {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    foreach($candidate in @((Join-Path $env:ProgramFiles 'Nmap\nmap.exe'),(Join-Path ${env:ProgramFiles(x86)} 'Nmap\nmap.exe'),(Join-Path $ToolRoot 'Integrations\Nmap\nmap.exe'))){if($candidate -and (Test-Path -LiteralPath $candidate)){return $candidate}}
    return ''
}

function ConvertFrom-PCMNmapXml {
    param([string]$XmlText)
    try{[xml]$xml=$XmlText}catch{return @()}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($nmapHost in @($xml.nmaprun.host)){
        $addresses=@($nmapHost.address|ForEach-Object{"$($_.addrtype):$($_.addr)"}) -join ', ';$names=@($nmapHost.hostnames.hostname|ForEach-Object{$_.name}) -join ', ';$macAddress=@($nmapHost.address|Where-Object addrtype -eq 'mac'|Select-Object -ExpandProperty addr -First 1);$manufacturer=@($nmapHost.address|Where-Object addrtype -eq 'mac'|Select-Object -ExpandProperty vendor -First 1)
        $ports=@($nmapHost.ports.port|Where-Object{$_.state.state -eq 'open'}|ForEach-Object{"$($_.protocol)/$($_.portid) $($_.service.name) $($_.service.product) $($_.service.version)".Trim()}) -join '; '
        $os=@($nmapHost.os.osmatch|Select-Object -First 1|ForEach-Object{$_.name}) -join ''
        $rows.Add([pscustomobject][ordered]@{Stare=[string]$nmapHost.status.state;Adrese=$addresses;Nume=$names;MAC=[string]$macAddress;Producător=[string]$manufacturer;PorturiDeschise=$ports;SistemProbabil=$os})|Out-Null
    }
    return $rows.ToArray()
}

function Invoke-PCMNmapProfile {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[ValidateSet('Discovery','Services','FullInventory','LocalAudit')][string]$Profile='Discovery',[string]$Target='127.0.0.1')
    if(-not(Test-PCMNetworkTarget $Target)){return [pscustomobject]@{Success=$false;Summary='Ținta Nmap nu este validă.';Details='Folosește o adresă IP, un hostname sau un CIDR, fără spații ori operatori de shell.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $nmap=Find-PCMNmap $ToolRoot;if(-not $nmap){return [pscustomobject]@{Success=$false;Summary='Nmap nu este instalat.';Details='Pregătește installerul Nmap din Utilitare și finalizează instalarea interactivă.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $arguments=switch($Profile){'Discovery'{@('-sn','-T3','--max-retries','1','-oX','-',$Target)}'Services'{@('-sT','-sV','--version-light','--top-ports','100','-T3','--max-retries','1','-oX','-',$Target)}'FullInventory'{@('-sT','-sV','-O','--osscan-limit','--version-light','--top-ports','200','--script','"default and safe"','-T3','--max-retries','1','-oX','-',$Target)}default{@('-sT','-sV','--version-light','--top-ports','100','-T3','-oX','-',$Target)}}
    $result=Invoke-PCMNetworkProcess -FilePath $nmap -Arguments $arguments -TimeoutSeconds 900;$rows=@(ConvertFrom-PCMNmapXml $result.Output);$open=@($rows|Where-Object PorturiDeschise).Count
    $details=if($rows.Count){@($rows|ForEach-Object{"$($_.Adrese) $($_.Nume) - $($_.Stare) - $($_.PorturiDeschise)"}) -join "`r`n"}else{$result.Output}
    return [pscustomobject]@{Success=($result.ExitCode -eq 0);Summary="Nmap ${Profile}: $($rows.Count) gazde, $open cu porturi deschise listate.";Details=$details;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;NmapHosts=$rows;NmapProfile=$Profile;NmapTarget=$Target;RawOutput=$result.Output}
}

function Find-PCMIperf3 {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $candidate=Get-ChildItem -LiteralPath (Join-Path $ToolRoot 'Integrations\Iperf3') -Recurse -File -Filter 'iperf3.exe' -ErrorAction SilentlyContinue|Select-Object -First 1
    if($candidate){return $candidate.FullName};return ''
}

function Invoke-PCMIperf3Test {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$Server,[ValidateRange(1,65535)][int]$Port=5201,[ValidateRange(1,120)][int]$DurationSeconds=10,[switch]$Reverse,[switch]$Udp)
    if(-not(Test-PCMNetworkTarget $Server)){return [pscustomobject]@{Success=$false;Summary='Serverul iPerf3 nu este valid.';Details=$Server;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $iperf=Find-PCMIperf3 $ToolRoot;if(-not $iperf){return [pscustomobject]@{Success=$false;Summary='iPerf3 pentru Windows nu este configurat.';Details="ESnet nu publică binare Windows. Pregătește din catalog build-ul comunitar etichetat ar51an; aplicația păstrează URL-ul și SHA-256 și îl lansează numai la cerere.";ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $arguments=@('-c',$Server,'-p',[string]$Port,'-t',[string]$DurationSeconds,'-J');if($Reverse){$arguments+='-R'};if($Udp){$arguments+='-u'}
    $result=Invoke-PCMNetworkProcess -FilePath $iperf -Arguments $arguments -TimeoutSeconds ($DurationSeconds+60)
    try{$data=$result.Output|ConvertFrom-Json -ErrorAction Stop;$bps=if($Reverse){$data.end.sum_received.bits_per_second}else{$data.end.sum_sent.bits_per_second};if(-not $bps){$bps=$data.end.sum.bits_per_second};$mbps=[math]::Round([double]$bps/1000000,1);$lost=if($data.end.sum.lost_percent){[math]::Round([double]$data.end.sum.lost_percent,2)}else{0};$details="Server: $Server`:$Port; sens: $(if($Reverse){'download'}else{'upload'}); protocol: $(if($Udp){'UDP'}else{'TCP'}); debit: $mbps Mbit/s; pierderi: $lost%.";return [pscustomobject]@{Success=($result.ExitCode -eq 0);Summary="iPerf3: $mbps Mbit/s.";Details=$details;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;IperfSummary=[pscustomobject]@{Server=$Server;Port=$Port;DuratăSecunde=$DurationSeconds;Sens=if($Reverse){'Download'}else{'Upload'};Protocol=if($Udp){'UDP'}else{'TCP'};Mbps=$mbps;PierderiProcente=$lost};RawOutput=$result.Output}}
    catch{return [pscustomobject]@{Success=$false;Summary='Rezultatul iPerf3 nu a putut fi interpretat.';Details=$result.Output;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date}}
}

function New-PCMNetworkFinding {
    param([ValidateSet('Critic','Avertizare','Informare','OK')][string]$Severity,[string]$Category,[string]$Title,[string]$Details,[string]$Recommendation,[string]$ActionId='')
    [pscustomobject][ordered]@{Severitate=$Severity;Categorie=$Category;Constatare=$Title;Detalii=$Details;Recomandare=$Recommendation;ActionId=$ActionId}
}

function Get-PCMNetworkAdapterDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{
        $allIpRows=@(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop);$allGatewayRows=@(Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop);$allDnsRows=@(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop)
        foreach($adapter in @(Get-NetAdapter -IncludeHidden:$false -ErrorAction Stop|Sort-Object ifIndex)){
            $stats=$null;$ipRows=@();$gatewayRows=@();$dnsRows=@()
            try{$stats=Get-NetAdapterStatistics -Name $adapter.Name -ErrorAction Stop}catch{}
            $ipRows=@($allIpRows|Where-Object InterfaceIndex -eq $adapter.ifIndex)
            $gatewayRows=@($allGatewayRows|Where-Object InterfaceIndex -eq $adapter.ifIndex)
            $dnsRows=@($allDnsRows|Where-Object InterfaceIndex -eq $adapter.ifIndex)
            $ipv4=@($ipRows|ForEach-Object{"$($_.IPAddress)/$($_.PrefixLength)"}) -join ', '
            $gateway=@($gatewayRows|Where-Object NextHop -ne '0.0.0.0'|ForEach-Object{$_.NextHop}) -join ', '
            $dns=@($dnsRows.ServerAddresses|Where-Object{$_ -match '^\d{1,3}(\.\d{1,3}){3}$'}) -join ', '
            $rows.Add([pscustomobject][ordered]@{
                Interfață=$adapter.Name;Index=[int]$adapter.ifIndex;Stare=[string]$adapter.Status;Descriere=[string]$adapter.InterfaceDescription;Hardware=[bool]$adapter.HardwareInterface;Virtual=[bool]$adapter.Virtual
                Viteză=[string]$adapter.LinkSpeed;AdresăMAC=[string]$adapter.MacAddress;IPv4=$ipv4;Gateway=$gateway;DNS=$dns
                EroriPrimire=if($stats){[long]$stats.ReceivedPacketErrors}else{0};EroriTrimitere=if($stats){[long]$stats.OutboundPacketErrors}else{0}
                DiscardPrimire=if($stats){[long]$stats.ReceivedDiscardedPackets}else{0};DiscardTrimitere=if($stats){[long]$stats.OutboundDiscardedPackets}else{0}
                BroadcastPrimire=if($stats){[long]$stats.ReceivedBroadcastPackets}else{0};BroadcastTrimitere=if($stats){[long]$stats.SentBroadcastPackets}else{0}
                MulticastPrimire=if($stats){[long]$stats.ReceivedMulticastPackets}else{0};MulticastTrimitere=if($stats){[long]$stats.SentMulticastPackets}else{0}
                BytesPrimire=if($stats){[long]$stats.ReceivedBytes}else{0};BytesTrimitere=if($stats){[long]$stats.SentBytes}else{0}
            })|Out-Null
        }
    }catch{
        foreach($adapter in @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' -ErrorAction SilentlyContinue)){
            $rows.Add([pscustomobject][ordered]@{Interfață=$adapter.Description;Index=[int]$adapter.InterfaceIndex;Stare='Activ';Descriere=$adapter.Description;Hardware=$true;Virtual=$false;Viteză='—';AdresăMAC=$adapter.MACAddress;IPv4=(@($adapter.IPAddress|Where-Object{$_ -match '^\d+\.'}) -join ', ');Gateway=(@($adapter.DefaultIPGateway)-join ', ');DNS=(@($adapter.DNSServerSearchOrder)-join ', ');EroriPrimire=0;EroriTrimitere=0;DiscardPrimire=0;DiscardTrimitere=0;BroadcastPrimire=0;BroadcastTrimitere=0;MulticastPrimire=0;MulticastTrimitere=0;BytesPrimire=0;BytesTrimitere=0})|Out-Null
        }
    }
    return $rows.ToArray()
}

function Get-PCMRouteDiagnostics {
    try{
        return @(Get-NetRoute -ErrorAction Stop|Sort-Object AddressFamily,DestinationPrefix,RouteMetric|ForEach-Object{
            [pscustomobject][ordered]@{Familie=[string]$_.AddressFamily;Destinație=$_.DestinationPrefix;NextHop=$_.NextHop;Interfață=$_.InterfaceAlias;Metrică=[int]($_.RouteMetric+$_.InterfaceMetric);Protocol=$_.Protocol;Stare=$_.State}
        })
    }catch{return @()}
}

function Get-PCMNeighborSnapshot {
    try{
        return @(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop|Where-Object{$_.IPAddress -and $_.IPAddress -notlike '224.*' -and $_.IPAddress -ne '255.255.255.255'}|ForEach-Object{
            [pscustomobject][ordered]@{Interfață=$_.InterfaceAlias;Index=[int]$_.ifIndex;AdresăIP=[string]$_.IPAddress;AdresăMAC=([string]$_.LinkLayerAddress).ToUpperInvariant();Stare=[string]$_.State}
        })
    }catch{return @()}
}

function Compare-PCMNeighborSnapshots {
    param([object[]]$Before,[object[]]$After)
    $changes=New-Object 'System.Collections.Generic.List[object]'
    $all=@($Before)+@($After)
    foreach($group in @($all|Where-Object{$_.AdresăIP -and $_.AdresăMAC -and $_.AdresăMAC -notmatch '^00([-:]00){5}$'}|Group-Object AdresăIP)){
        $macs=@($group.Group.AdresăMAC|Where-Object{$_}|Sort-Object -Unique)
        if($macs.Count -gt 1){$changes.Add([pscustomobject]@{Tip='IP cu adrese MAC multiple';AdresăIP=$group.Name;Înainte=(@($Before|Where-Object AdresăIP -eq $group.Name|Select-Object -ExpandProperty AdresăMAC -Unique)-join ', ');După=(@($After|Where-Object AdresăIP -eq $group.Name|Select-Object -ExpandProperty AdresăMAC -Unique)-join ', ');Detalii="Adresa $($group.Name) a fost asociată cu $($macs -join ', ')."})|Out-Null}
    }
    foreach($group in @($After|Where-Object{$_.AdresăMAC -and $_.AdresăMAC -notmatch '^00([-:]00){5}$'}|Group-Object AdresăMAC)){
        $ips=@($group.Group.AdresăIP|Sort-Object -Unique)
        if($ips.Count -gt 8){$changes.Add([pscustomobject]@{Tip='MAC asociat cu multe IP-uri';AdresăIP=($ips -join ', ');Înainte='';După=$group.Name;Detalii="MAC $($group.Name) apare pentru $($ips.Count) adrese; poate fi router/proxy ARP sau anomalie."})|Out-Null}
    }
    return $changes.ToArray()
}

function Get-PCMAutoNetworkScope {
    try{
        $route=Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop|Where-Object NextHop -ne '0.0.0.0'|Sort-Object RouteMetric,InterfaceMetric|Select-Object -First 1
        if(-not $route){return ''};$entry=Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $route.InterfaceIndex -ErrorAction Stop|Where-Object{$_.IPAddress -notlike '169.254.*'}|Select-Object -First 1;if(-not $entry){return ''}
        $prefix=[math]::Max(24,[int]$entry.PrefixLength);$bytes=[Net.IPAddress]::Parse([string]$entry.IPAddress).GetAddressBytes();$mask=[uint32]0;if($prefix -gt 0){$mask=[uint32]::MaxValue -shl (32-$prefix)}
        $value=(([uint32]$bytes[0] -shl 24)-bor([uint32]$bytes[1] -shl 16)-bor([uint32]$bytes[2] -shl 8)-bor[uint32]$bytes[3]);$network=$value -band $mask
        return ('{0}.{1}.{2}.{3}/{4}' -f (($network -shr 24)-band 255),(($network -shr 16)-band 255),(($network -shr 8)-band 255),($network -band 255),$prefix)
    }catch{return ''}
}

function Get-PCMDnsServerDiagnostics {
    param([string]$Name='www.microsoft.com')
    $servers=@()
    try{$servers=@(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop|Select-Object -ExpandProperty ServerAddresses|Where-Object{$_}|Sort-Object -Unique)}catch{}
    if(-not $servers){$servers=@('implicit Windows')}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($server in $servers){$watch=[Diagnostics.Stopwatch]::StartNew();$answer='';$errorText='';try{$params=@{Name=$Name;Type='A';DnsOnly=$true;ErrorAction='Stop'};if($server -ne 'implicit Windows'){$params.Server=$server};$result=Resolve-DnsName @params;$answer=@($result|Where-Object IPAddress|Select-Object -ExpandProperty IPAddress -Unique) -join ', ';$ok=$true}catch{$ok=$false;$errorText=$_.Exception.Message};$watch.Stop();$rows.Add([pscustomobject][ordered]@{Server=$server;Nume=$Name;Succes=$ok;TimpMs=[math]::Round($watch.Elapsed.TotalMilliseconds,1);Răspuns=$answer;Eroare=$errorText})|Out-Null}
    return $rows.ToArray()
}

function Get-PCMWifiDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{
        $output=& netsh.exe wlan show interfaces 2>$null|Out-String
        if($output.Trim()){
            $map=@{};foreach($line in ($output -split "`r?`n")){if($line -match '^\s*([^:]+)\s*:\s*(.+)$'){$map[$matches[1].Trim()]=$matches[2].Trim()}}
            $value={param([string[]]$Names)foreach($name in $Names){if($map.ContainsKey($name) -and $map[$name]){return [string]$map[$name]}};return ''}
            $rows.Add([pscustomobject][ordered]@{Nume=& $value @('Name','Nume');SSID=& $value @('SSID');BSSID=& $value @('BSSID','AP BSSID','BSSID punct de acces');Stare=& $value @('State','Stare');Bandă=& $value @('Band','Bandă','Banda');Semnal=& $value @('Signal','Semnal');RSSI=& $value @('Rssi','RSSI');Canal=& $value @('Channel','Canal');Radio=& $value @('Radio type','Tip radio');Primire=& $value @('Receive rate (Mbps)','Rata de recepție (Mbps)','Rata de receptie (Mbps)');Trimitere=& $value @('Transmit rate (Mbps)','Rata de transmisie (Mbps)');Autentificare=& $value @('Authentication','Autentificare')})|Out-Null
        }
    }catch{}
    return $rows.ToArray()
}

function Get-PCMNetworkEventDiagnostics {
    param([int]$Days=7)
    $providers=@('Microsoft-Windows-NetworkProfile','Microsoft-Windows-DNS-Client','Microsoft-Windows-WLAN-AutoConfig','Microsoft-Windows-TCPIP','Tcpip','e1rexpress','Netwtw10','Netwtw12');$start=(Get-Date).AddDays(-$Days);$events=New-Object 'System.Collections.Generic.List[object]';$seen=@{}
    $addEvent={param($Event)$key="$($Event.TimeCreated.Ticks)|$($Event.ProviderName)|$($Event.Id)";if($seen.ContainsKey($key)){return};$seen[$key]=$true;$events.Add([pscustomobject][ordered]@{Data=$Event.TimeCreated;Nivel=$Event.LevelDisplayName;Sursă=$Event.ProviderName;Id=$Event.Id;Mesaj=([string]$Event.Message -replace '\s+',' ').Trim()})|Out-Null}
    try{foreach($event in @(Get-WinEvent -FilterHashtable @{LogName='System';Id=4199;StartTime=$start} -MaxEvents 25 -ErrorAction Stop)){& $addEvent $event}}catch{}
    try{foreach($event in @(Get-WinEvent -FilterHashtable @{LogName='System';StartTime=$start;Level=1,2,3} -ErrorAction Stop|Where-Object{$_.ProviderName -in $providers}|Select-Object -First 75)){& $addEvent $event}}catch{}
    return @($events|Sort-Object Data -Descending|Select-Object -First 75)
}

function Get-PCMNetworkConfigurationDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{
        $profiles=@(Get-NetConnectionProfile -ErrorAction Ignore);$interfaces=@(Get-NetIPInterface -ErrorAction Ignore);$addresses=@(Get-NetIPAddress -ErrorAction Ignore);$routes=@(Get-NetRoute -ErrorAction Ignore);$dnsRows=@(Get-DnsClientServerAddress -ErrorAction Ignore)
        $cimRows=@(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' -ErrorAction Ignore)
        foreach($adapter in @(Get-NetAdapter -ErrorAction Stop|Where-Object Status -eq 'Up')){
            $index=[int]$adapter.ifIndex;$profile=@($profiles|Where-Object InterfaceIndex -eq $index|Select-Object -First 1)[0]
            $ipv4Interface=@($interfaces|Where-Object{$_.InterfaceIndex -eq $index -and $_.AddressFamily -eq 'IPv4'}|Select-Object -First 1)[0]
            $ipv6Interface=@($interfaces|Where-Object{$_.InterfaceIndex -eq $index -and $_.AddressFamily -eq 'IPv6'}|Select-Object -First 1)[0]
            $cim=@($cimRows|Where-Object InterfaceIndex -eq $index|Select-Object -First 1)[0]
            $ipv4=@($addresses|Where-Object{$_.InterfaceIndex -eq $index -and $_.AddressFamily -eq 'IPv4'});$ipv6=@($addresses|Where-Object{$_.InterfaceIndex -eq $index -and $_.AddressFamily -eq 'IPv6' -and $_.IPAddress -notlike 'fe80:*'})
            $gateway4=@($routes|Where-Object{$_.InterfaceIndex -eq $index -and $_.DestinationPrefix -eq '0.0.0.0/0' -and $_.NextHop -ne '0.0.0.0'}|Sort-Object RouteMetric|Select-Object -ExpandProperty NextHop -Unique);$gateway6=@($routes|Where-Object{$_.InterfaceIndex -eq $index -and $_.DestinationPrefix -eq '::/0' -and $_.NextHop -ne '::'}|Sort-Object RouteMetric|Select-Object -ExpandProperty NextHop -Unique);$dns=@($dnsRows|Where-Object InterfaceIndex -eq $index|Select-Object -ExpandProperty ServerAddresses)
            $rows.Add([pscustomobject][ordered]@{
                Interfață=$adapter.Name;Index=$index;Profil=if($profile){[string]$profile.NetworkCategory}else{'Necunoscut'}
                NumeRețea=if($profile){[string]$profile.Name}else{''};ConectivitateIPv4=if($profile){[string]$profile.IPv4Connectivity}else{''};ConectivitateIPv6=if($profile){[string]$profile.IPv6Connectivity}else{''}
                DHCP=if($cim){[bool]$cim.DHCPEnabled}else{$null};ServerDHCP=if($cim){[string]$cim.DHCPServer}else{''}
                LeaseObținut=if($cim){$cim.DHCPLeaseObtained}else{$null};LeaseExpiră=if($cim){$cim.DHCPLeaseExpires}else{$null}
                IPv4=(@($ipv4|ForEach-Object{"$($_.IPAddress)/$($_.PrefixLength)"}) -join ', ')
                IPv6=(@($ipv6|ForEach-Object{"$($_.IPAddress)/$($_.PrefixLength)"}) -join ', ')
                GatewayIPv4=($gateway4 -join ', ');GatewayIPv6=($gateway6 -join ', ')
                DNS=(@($dns|Where-Object{$_}) -join ', ');SufixDNS=if($cim){[string]$cim.DNSDomain}else{''}
                MTUIPv4=if($ipv4Interface){[int]$ipv4Interface.NlMtu}else{0};MetricăIPv4=if($ipv4Interface){[int]$ipv4Interface.InterfaceMetric}else{0}
                MTUIPv6=if($ipv6Interface){[int]$ipv6Interface.NlMtu}else{0};MetricăAutomată=if($ipv4Interface){[string]$ipv4Interface.AutomaticMetric}else{''}
            })|Out-Null
        }
    }catch{}
    return $rows.ToArray()
}

function Get-PCMNetworkDriverDiagnostics {
    try{
        return @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop|Where-Object{$_.DeviceClass -eq 'NET'}|Sort-Object DeviceName|ForEach-Object{
            [pscustomobject][ordered]@{Dispozitiv=$_.DeviceName;Producător=$_.Manufacturer;FurnizorDriver=$_.DriverProviderName;Versiune=$_.DriverVersion;DatăDriver=$_.DriverDate;Semnat=[bool]$_.IsSigned;Semnatar=$_.Signer;Inf=$_.InfName;Stare=$_.Status}
        })
    }catch{return @()}
}

function Get-PCMNetworkServiceDiagnostics {
    $names=@('Dhcp','Dnscache','NlaSvc','netprofm','WlanSvc','iphlpsvc','LanmanWorkstation','BFE','MpsSvc')
    try{
        return @(Get-CimInstance Win32_Service -ErrorAction Stop|Where-Object{$_.Name -in $names}|Sort-Object Name|ForEach-Object{
            [pscustomobject][ordered]@{Serviciu=$_.Name;Nume=$_.DisplayName;Stare=$_.State;Pornire=$_.StartMode;Cont=$_.StartName;ExitCode=[int]$_.ExitCode}
        })
    }catch{return @()}
}

function Get-PCMProxyDiagnostics {
    $proxyEnable=$false;$proxyServer='';$autoConfig='';$autoDetect=$false
    try{$settings=Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop;$proxyEnable=[bool]$settings.ProxyEnable;$proxyServer=[string]$settings.ProxyServer;$autoConfig=[string]$settings.AutoConfigURL;$autoDetect=[bool]$settings.AutoDetect}catch{}
    $winHttp='';try{$winHttp=(& netsh.exe winhttp show proxy 2>$null|Out-String).Trim()}catch{}
    return @([pscustomobject][ordered]@{ProxyUtilizatorActiv=$proxyEnable;ProxyUtilizator=$proxyServer;PAC=$autoConfig;DetectareAutomată=$autoDetect;WinHTTP=($winHttp -replace '\s+',' ').Trim()})
}

function Get-PCMHostsFileDiagnostics {
    $path=Join-Path $env:SystemRoot 'System32\drivers\etc\hosts';if(-not(Test-Path -LiteralPath $path)){return @()}
    $rows=New-Object 'System.Collections.Generic.List[object]';$lineNumber=0
    foreach($line in @(Get-Content -LiteralPath $path -ErrorAction SilentlyContinue)){$lineNumber++;$clean=($line -replace '#.*$','').Trim();if(-not $clean){continue};$parts=@($clean -split '\s+'|Where-Object{$_});if($parts.Count -ge 2){$rows.Add([pscustomobject][ordered]@{Linie=$lineNumber;Adresă=$parts[0];Nume=(@($parts[1..($parts.Count-1)]) -join ', ');Text=$clean})|Out-Null}}
    return $rows.ToArray()
}

function Get-PCMNrptDiagnostics {
    try{return @(Get-DnsClientNrptPolicy -Effective -ErrorAction Stop|ForEach-Object{[pscustomobject][ordered]@{Namespace=(@($_.Namespace)-join ', ');ServereDNS=(@($_.NameServers)-join ', ');DNSSEC=[string]$_.DnsSecValidationRequired;DirectAccess=[string]$_.DirectAccessEnabled;Comentariu=$_.Comment}})}catch{return @()}
}

function Get-PCMFirewallDiagnostics {
    try{return @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop|Sort-Object Name|ForEach-Object{[pscustomobject][ordered]@{Profil=$_.Name;Activ=[bool]$_.Enabled;IntrareImplicită=$_.DefaultInboundAction;IeșireImplicită=$_.DefaultOutboundAction;Notificări=$_.NotifyOnListen;JurnalFișier=$_.LogFileName;JurnalDrop=[bool]$_.LogBlocked;JurnalPermis=[bool]$_.LogAllowed}})}catch{return @()}
}

function Get-PCMLocalEndpointDiagnostics {
    $processes=@{};try{foreach($process in @(Get-Process -ErrorAction SilentlyContinue)){$processes[[int]$process.Id]=[string]$process.ProcessName}}catch{}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{foreach($endpoint in @(Get-NetTCPConnection -ErrorAction Stop|Sort-Object State,LocalPort,LocalAddress)){$rows.Add([pscustomobject][ordered]@{Protocol='TCP';AdresăLocală=$endpoint.LocalAddress;PortLocal=[int]$endpoint.LocalPort;AdresăRemote=$endpoint.RemoteAddress;PortRemote=[int]$endpoint.RemotePort;Stare=[string]$endpoint.State;PID=[int]$endpoint.OwningProcess;Proces=$processes[[int]$endpoint.OwningProcess]})|Out-Null}}catch{}
    try{foreach($endpoint in @(Get-NetUDPEndpoint -ErrorAction Stop|Sort-Object LocalPort,LocalAddress)){$rows.Add([pscustomobject][ordered]@{Protocol='UDP';AdresăLocală=$endpoint.LocalAddress;PortLocal=[int]$endpoint.LocalPort;AdresăRemote='';PortRemote=0;Stare='Bound';PID=[int]$endpoint.OwningProcess;Proces=$processes[[int]$endpoint.OwningProcess]})|Out-Null}}catch{}
    return $rows.ToArray()
}

function Get-PCMNetworkAdapterPropertyDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{
        foreach($binding in @(Get-NetAdapterBinding -Name '*' -AllBindings -ErrorAction Stop|Sort-Object Name,DisplayName)){
            $rows.Add([pscustomobject][ordered]@{Tip='Binding';Interfață=$binding.Name;Proprietate=$binding.DisplayName;Valoare=[string]$binding.Enabled;Componentă=$binding.ComponentID;Registru=''})|Out-Null
        }
    }catch{}
    try{
        foreach($adapter in @(Get-NetAdapter -ErrorAction Stop|Where-Object Status -eq 'Up')){
            foreach($property in @(Get-NetAdapterAdvancedProperty -Name $adapter.Name -AllProperties -ErrorAction SilentlyContinue|Sort-Object DisplayName)){
                $value=if($property.DisplayValue){[string]$property.DisplayValue}else{(@($property.RegistryValue)-join ', ')}
                $rows.Add([pscustomobject][ordered]@{Tip='Proprietate avansată';Interfață=$adapter.Name;Proprietate=if($property.DisplayName){$property.DisplayName}else{$property.RegistryKeyword};Valoare=$value;Componentă='';Registru=$property.RegistryKeyword})|Out-Null
            }
        }
    }catch{}
    return $rows.ToArray()
}

function Get-PCMNetworkVpnNatDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($allUsers in @($false,$true)){
        try{
            $connections=if($allUsers){@(Get-VpnConnection -AllUserConnection -ErrorAction Stop)}else{@(Get-VpnConnection -ErrorAction Stop)}
            foreach($vpn in $connections){$rows.Add([pscustomobject][ordered]@{Tip='VPN';Nume=$vpn.Name;Stare=[string]$vpn.ConnectionStatus;Țintă=(@($vpn.ServerAddress)-join ', ');Protocol=[string]$vpn.TunnelType;Detalii="AllUsers=$allUsers; SplitTunneling=$($vpn.SplitTunneling); Encryption=$($vpn.EncryptionLevel); Authentication=$(@($vpn.AuthenticationMethod)-join ', ')"})|Out-Null}
        }catch{}
    }
    try{foreach($nat in @(Get-NetNat -ErrorAction Stop)){$rows.Add([pscustomobject][ordered]@{Tip='NAT';Nume=$nat.Name;Stare=[string]$nat.Active;Țintă=$nat.InternalIPInterfaceAddressPrefix;Protocol='';Detalii="External=$($nat.ExternalIPInterfaceAddressPrefix); Store=$($nat.Store)"})|Out-Null}}catch{}
    return @($rows.ToArray()|Sort-Object Tip,Nume -Unique)
}

function Get-PCMSmbDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{foreach($share in @(Get-SmbShare -ErrorAction Stop|Where-Object{$_.Name -notin @('IPC$','ADMIN$') -and $_.Special -ne $true})){$rows.Add([pscustomobject][ordered]@{Tip='Share local';Nume=$share.Name;Țintă=$share.Path;Utilizator='';Dialect='';Criptat='';Semnat='';Detalii=$share.Description})|Out-Null}}catch{}
    try{foreach($connection in @(Get-SmbConnection -ErrorAction Ignore)){$rows.Add([pscustomobject][ordered]@{Tip='Conexiune';Nume=$connection.ShareName;Țintă=$connection.ServerName;Utilizator=$connection.UserName;Dialect=$connection.Dialect;Criptat=[bool]$connection.Encrypted;Semnat=[bool]$connection.Signed;Detalii="$($connection.NumOpens) deschideri"})|Out-Null}}catch{}
    return $rows.ToArray()
}

function Get-PCMTcpStackDiagnostics {
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{$tcp=Get-CimInstance Win32_PerfFormattedData_Tcpip_TCPv4 -ErrorAction Stop;$rows.Add([pscustomobject][ordered]@{Protocol='TCPv4';SegmentePeSec=[long]$tcp.SegmentsPersec;RetransmisiiPeSec=[long]$tcp.SegmentsRetransmittedPersec;EșecuriConexiune=[long]$tcp.ConnectionFailures;ConexiuniActive=[long]$tcp.ConnectionsActive;ConexiuniPasive=[long]$tcp.ConnectionsPassive;ConexiuniStabilite=[long]$tcp.ConnectionsEstablished;EroriPrimire=0;FărăPortPeSec=0})|Out-Null}catch{}
    try{$udp=Get-CimInstance Win32_PerfFormattedData_Tcpip_UDPv4 -ErrorAction Stop;$rows.Add([pscustomobject][ordered]@{Protocol='UDPv4';SegmentePeSec=[long]$udp.DatagramsPersec;RetransmisiiPeSec=0;EșecuriConexiune=0;ConexiuniActive=0;ConexiuniPasive=0;ConexiuniStabilite=0;EroriPrimire=[long]$udp.DatagramsReceivedErrors;FărăPortPeSec=[long]$udp.DatagramsNoPortPersec})|Out-Null}catch{}
    return $rows.ToArray()
}

function Test-PCMPathMtu {
    param([string]$Target='1.1.1.1')
    if(-not(Test-PCMNetworkTarget $Target)){return [pscustomobject]@{Success=$false;Summary='Ținta MTU nu este validă.';Details=$Target;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $ping=New-Object Net.NetworkInformation.Ping
    try{
        try{$address=@([Net.Dns]::GetHostAddresses($Target)|Where-Object AddressFamily -eq InterNetwork|Select-Object -First 1)[0]}catch{$address=$null}
        if(-not $address){throw 'Nu a fost găsită o adresă IPv4 pentru țintă.'}
        $probe=$ping.Send($address,1200,(New-Object byte[] 32),(New-Object Net.NetworkInformation.PingOptions -ArgumentList 64,$true))
        if($probe.Status -ne 'Success'){return [pscustomobject]@{Success=$false;Summary='Testul Path MTU este neconcludent.';Details="Ținta $Target nu răspunde la ICMP cu DF (status $($probe.Status)).";ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date;PathMtu=[pscustomobject]@{Țintă=$Target;Adresă=$address.IPAddressToString;Concludent=$false;PayloadMaxim=0;MTUEstimat=0;Status=[string]$probe.Status}}}
        $low=32;$high=1472;$best=32;$attempts=0
        while($low -le $high -and $attempts -lt 14){$attempts++;$mid=[int][math]::Floor(($low+$high)/2);$reply=$ping.Send($address,1200,(New-Object byte[] $mid),(New-Object Net.NetworkInformation.PingOptions -ArgumentList 64,$true));if($reply.Status -eq 'Success'){$best=$mid;$low=$mid+1}else{$high=$mid-1}}
        $mtu=$best+28;$row=[pscustomobject][ordered]@{Țintă=$Target;Adresă=$address.IPAddressToString;Concludent=$true;PayloadMaxim=$best;MTUEstimat=$mtu;Încercări=$attempts;Status='Success'}
        return [pscustomobject]@{Success=$true;Summary="Path MTU estimat către ${Target}: $mtu bytes.";Details=($row|Format-List|Out-String);ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;PathMtu=$row}
    }catch{return [pscustomobject]@{Success=$false;Summary='Testul Path MTU a eșuat.';Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}
    finally{$ping.Dispose()}
}

function Find-PCMTshark {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $candidates=@((Join-Path $ToolRoot 'Integrations\Wireshark'),(Join-Path $env:ProgramFiles 'Wireshark'))
    foreach($folder in $candidates){if($folder -and (Test-Path -LiteralPath $folder)){try{$match=Get-ChildItem -LiteralPath $folder -Recurse -File -Filter 'tshark.exe' -ErrorAction Stop|Select-Object -First 1;if($match){return $match.FullName}}catch{}}}
    return ''
}

function Invoke-PCMCaptureAnalysis {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$CapturePath)
    if(-not(Test-Path -LiteralPath $CapturePath -PathType Leaf)){return [pscustomobject]@{Success=$false;Summary='Fișierul de captură nu există.';Details=$CapturePath;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $tshark=Find-PCMTshark $ToolRoot;if(-not $tshark){return [pscustomobject]@{Success=$false;Summary='TShark nu este disponibil.';Details='Pregătește Wireshark Portable din Utilitare; analiza fișierelor nu necesită Npcap.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $quotedPath='"'+$CapturePath+'"';$summary=Invoke-PCMNetworkProcess -FilePath $tshark -Arguments @('-r',$quotedPath,'-q','-z','expert','-z','io,phs','-z','endpoints,ip') -TimeoutSeconds 300
    $countFilter={param([string]$Filter)$quotedFilter='"'+$Filter+'"';$result=Invoke-PCMNetworkProcess -FilePath $tshark -Arguments @('-r',$quotedPath,'-Y',$quotedFilter,'-T','fields','-e','frame.number') -TimeoutSeconds 300;if($result.ExitCode -ne 0){return 0};return @($result.Output -split "`r?`n"|Where-Object{$_.Trim()}).Count}
    $retransmissions=& $countFilter 'tcp.analysis.retransmission || tcp.analysis.fast_retransmission';$dnsErrors=& $countFilter 'dns.flags.rcode != 0';$arpDuplicates=& $countFilter 'arp.duplicate-address-detected';$stpFrames=& $countFilter 'stp';$linkDiscovery=& $countFilter 'lldp || cdp'
    $findings=New-Object 'System.Collections.Generic.List[object]'
    if($arpDuplicates -gt 0){$findings.Add((New-PCMNetworkFinding Critic 'Captură / ARP' 'Conflict IP indicat în captură' "$arpDuplicates cadre au fost marcate de TShark ca duplicate-address-detected." 'Identifică IP-ul și MAC-urile din Wireshark; verifică DHCP/static și porturile de switch.'))|Out-Null}
    if($retransmissions -gt 20){$findings.Add((New-PCMNetworkFinding Avertizare 'Captură / TCP' 'Retransmisii TCP numeroase' "$retransmissions cadre de retransmisie au fost observate." 'Filtrează tcp.analysis.retransmission și corelează sursa/destinația cu loss, MTU și congestionare.'))|Out-Null}
    if($dnsErrors -gt 0){$findings.Add((New-PCMNetworkFinding Avertizare 'Captură / DNS' 'Răspunsuri DNS cu eroare' "$dnsErrors răspunsuri DNS au cod diferit de NOERROR." 'Verifică numele, serverul DNS, NXDOMAIN/SERVFAIL și forwarder-ele.'))|Out-Null}
    if($stpFrames -gt 100){$findings.Add((New-PCMNetworkFinding Avertizare 'Captură / STP' 'Volum ridicat de cadre STP observat' "$stpFrames cadre STP apar în captură." 'Verifică topology changes, root bridge și porturile instabile direct pe switch.'))|Out-Null}
    if(-not $findings.Count){$findings.Add((New-PCMNetworkFinding OK 'Captură' 'Nu au fost găsite anomalii evidente de nivel înalt' 'Filtrele automate nu au detectat conflicte ARP, multe retransmisii, erori DNS sau volum STP ridicat.' 'Examinează și secțiunea Expert Information pentru probleme specifice aplicației.'))|Out-Null}
    $analysis=[pscustomobject][ordered]@{Fișier=$CapturePath;DimensiuneMB=[math]::Round((Get-Item -LiteralPath $CapturePath).Length/1MB,2);RetransmisiiTCP=$retransmissions;EroriDNS=$dnsErrors;ConflictARP=$arpDuplicates;CadreSTP=$stpFrames;CadreLLDPCDP=$linkDiscovery;TShark=$tshark}
    return [pscustomobject]@{Success=($summary.ExitCode -eq 0);Summary="Analiză captură: $retransmissions retransmisii TCP, $dnsErrors erori DNS, $arpDuplicates conflicte ARP.";Details=$summary.Output;ExitCode=$summary.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;CaptureAnalysisSummary=$analysis;CaptureFindings=$findings.ToArray();CaptureExpert=@([pscustomobject]@{Rezumat=$summary.Output})}
}

function Get-PCMNetworkRepairState {
    [CmdletBinding()]
    param([string]$AdapterName='')
    $adapters=@();try{$adapters=@(Get-NetAdapter -ErrorAction Stop|Where-Object{(-not $AdapterName)-or $_.Name -eq $AdapterName}|ForEach-Object{[pscustomobject]@{Nume=$_.Name;Stare=[string]$_.Status;Viteză=[string]$_.LinkSpeed}})}catch{}
    $config=@();try{$config=@(Get-NetIPConfiguration -ErrorAction Stop|Where-Object{(-not $AdapterName)-or $_.InterfaceAlias -eq $AdapterName}|ForEach-Object{[pscustomobject]@{Interfață=$_.InterfaceAlias;IPv4=(@($_.IPv4Address.IPAddress)-join ', ');Gateway=(@($_.IPv4DefaultGateway.NextHop)-join ', ');DNS=(@($_.DNSServer.ServerAddresses)-join ', ')}})}catch{}
    $neighbors=0;try{$neighbors=@(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop|Where-Object State -notin @('Unreachable','Incomplete')).Count}catch{}
    $dnsEntries=0;try{$display=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\ipconfig.exe') -Arguments @('/displaydns') -TimeoutSeconds 30;$dnsEntries=@($display.Output -split "`r?`n"|Where-Object{$_ -match '(?i)Record Name|Nume înregistrare'}).Count}catch{}
    $proxy='';try{$proxyResult=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('winhttp','show','proxy') -TimeoutSeconds 30;$proxy=$proxyResult.Output}catch{}
    [pscustomobject][ordered]@{Moment=Get-Date;Adaptor=$AdapterName;Adaptoare=$adapters;Configurație=$config;Gateway=(Get-PCMDefaultGateway);VeciniIPv4=$neighbors;IntrăriCacheDNS=$dnsEntries;ProxyWinHTTP=$proxy}
}

function Compare-PCMNetworkRepairState {
    param([string]$Mode,[object]$Before,[object]$After,[bool]$CommandSuccess)
    $state='Neconfirmat';$details='Comanda nu a reușit, astfel verificarea nu poate confirma remedierea.'
    if($CommandSuccess){
        switch($Mode){
            'FlushDns'{$state=if([int]$After.IntrăriCacheDNS -le [int]$Before.IntrăriCacheDNS){'Confirmat'}else{'Parțial'};$details="Cache DNS: $($Before.IntrăriCacheDNS) înainte, $($After.IntrăriCacheDNS) după. Cache-ul se poate repopula imediat."}
            'RegisterDns'{$state='Solicitat';$details='Înregistrarea a fost solicitată local; confirmarea finală trebuie făcută în DNS-ul autoritativ.'}
            'RenewDhcp'{$active=@($After.Configurație|Where-Object{$_.IPv4 -and $_.IPv4 -notmatch '169\.254\.'});$state=if($active.Count -and $After.Gateway){'Confirmat'}else{'Parțial'};$details="IPv4 utilizabil: $($active.Count); gateway după: $($After.Gateway)."}
            'ClearArp'{$state=if([int]$After.VeciniIPv4 -le [int]$Before.VeciniIPv4){'Confirmat'}else{'Parțial'};$details="Vecini IPv4: $($Before.VeciniIPv4) înainte, $($After.VeciniIPv4) după; intrările active se recreează automat."}
            'RestartAdapter'{$row=$After.Adaptoare|Where-Object Nume -eq $After.Adaptor|Select-Object -First 1;$state=if($row.Stare -eq 'Up'){'Confirmat'}else{'Parțial'};$details="Stare adaptor după restart: $($row.Stare); viteză: $($row.Viteză)."}
            'ResetWinsock'{$state='Necesită restart';$details='Catalogul a fost resetat, dar verificarea funcțională finală se face după repornirea Windows.'}
            'ResetTcpIp'{$state='Necesită restart';$details='Stack-ul TCP/IP a fost resetat, dar configurația finală se verifică după repornirea Windows.'}
            'ResetWinHttpProxy'{$direct=$After.ProxyWinHTTP -match '(?i)Direct access|Acces direct';$state=if($direct){'Confirmat'}else{'Parțial'};$details="Stare WinHTTP după remediere:`r`n$($After.ProxyWinHTTP)"}
        }
    }
    [pscustomobject][ordered]@{Remediere=$Mode;Stare=$state;Detalii=$details;VerificatLa=Get-Date}
}

function Invoke-PCMNetworkRepair {
    [CmdletBinding()]
    param([ValidateSet('FlushDns','RegisterDns','RenewDhcp','ClearArp','RestartAdapter','ResetWinsock','ResetTcpIp','ResetWinHttpProxy')][string]$Mode,[string]$AdapterName='',[string]$LogsRoot=$env:TEMP)
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent();$principal=New-Object Security.Principal.WindowsPrincipal($identity);$isAdmin=$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $requiresAdmin=$Mode -ne 'FlushDns';if($requiresAdmin -and -not $isAdmin){return [pscustomobject]@{Success=$false;Summary='Remedierea necesită administrator.';Details=$Mode;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    $before=Get-PCMNetworkRepairState -AdapterName $AdapterName
    $output='';$exitCode=0;$reboot=$false;$command=''
    try{
        switch($Mode){
            'FlushDns'{$command='ipconfig /flushdns';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\ipconfig.exe') -Arguments @('/flushdns') -TimeoutSeconds 30;$output=$run.Output;$exitCode=$run.ExitCode}
            'RegisterDns'{$command='ipconfig /registerdns';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\ipconfig.exe') -Arguments @('/registerdns') -TimeoutSeconds 60;$output=$run.Output;$exitCode=$run.ExitCode}
            'RenewDhcp'{$command='ipconfig /renew';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\ipconfig.exe') -Arguments @('/renew') -TimeoutSeconds 180;$output=$run.Output;$exitCode=$run.ExitCode}
            'ClearArp'{$command='netsh interface ip delete arpcache';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('interface','ip','delete','arpcache') -TimeoutSeconds 30;$output=$run.Output;$exitCode=$run.ExitCode}
            'RestartAdapter'{if(-not $AdapterName){throw 'Selectează adaptorul care trebuie restartat.'};$command="Restart-NetAdapter -Name $AdapterName";Restart-NetAdapter -Name $AdapterName -Confirm:$false -ErrorAction Stop;Start-Sleep -Seconds 3;$state=Get-NetAdapter -Name $AdapterName -ErrorAction Stop;$output="Adaptor: $AdapterName; stare: $($state.Status); viteză: $($state.LinkSpeed)."}
            'ResetWinsock'{$command='netsh winsock reset';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('winsock','reset') -TimeoutSeconds 60;$output=$run.Output;$exitCode=$run.ExitCode;$reboot=$true}
            'ResetTcpIp'{if(-not(Test-Path -LiteralPath $LogsRoot)){New-Item -ItemType Directory -Path $LogsRoot -Force|Out-Null};$log=Join-Path $LogsRoot ("Network-TcpIpReset-{0}.log" -f(Get-Date -Format 'yyyyMMdd-HHmmss'));$command="netsh interface ip reset $log";$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('interface','ip','reset',('"'+$log+'"')) -TimeoutSeconds 120;$output="$($run.Output)`r`nJurnal: $log";$exitCode=$run.ExitCode;$reboot=$true}
            'ResetWinHttpProxy'{$command='netsh winhttp reset proxy';$run=Invoke-PCMNetworkProcess -FilePath (Join-Path $env:SystemRoot 'System32\netsh.exe') -Arguments @('winhttp','reset','proxy') -TimeoutSeconds 30;$output=$run.Output;$exitCode=$run.ExitCode}
        }
    }catch{$exitCode=1;$output=$_.Exception.Message}
    $success=$exitCode -eq 0;Start-Sleep -Milliseconds 700;$after=Get-PCMNetworkRepairState -AdapterName $AdapterName;$verification=Compare-PCMNetworkRepairState -Mode $Mode -Before $before -After $after -CommandSuccess $success;$label=@{FlushDns='Cache DNS golit';RegisterDns='Reînregistrare DNS solicitată';RenewDhcp='Lease DHCP reînnoit';ClearArp='Cache ARP golit';RestartAdapter='Adaptor restartat';ResetWinsock='Catalog Winsock resetat';ResetTcpIp='TCP/IP resetat';ResetWinHttpProxy='Proxy WinHTTP resetat'}[$Mode]
    return [pscustomobject]@{Success=$success;Summary="${label}: $(if($success){'reușit'}else{'eșuat'}); verificare: $($verification.Stare).";Details="$output`r`n`r`nVerificare după remediere: $($verification.Detalii)";ExitCode=$exitCode;RebootRecommended=$reboot;CompletedAt=Get-Date;NetworkRemediation=[pscustomobject]@{Remediere=$Mode;Adaptor=$AdapterName;Comandă=$command;Succes=$success;RestartRecomandat=$reboot;Verificare=$verification.Stare;Data=Get-Date};NetworkVerification=$verification;NetworkBeforeAfter=@([pscustomobject]@{Etapă='Înainte';Stare=$before},[pscustomobject]@{Etapă='După';Stare=$after})}
}

function Invoke-PCMDeepNetworkAudit {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[ValidateSet('Rapid','Standard','Extins')][string]$Profile='Standard',[string]$Scope='auto',[switch]$AuthorizedDiscovery,[string]$InternetTarget='1.1.1.1')
    $started=Get-Date;$adapters=@(Get-PCMNetworkAdapterDiagnostics);$configuration=@(Get-PCMNetworkConfigurationDiagnostics);$drivers=@(Get-PCMNetworkDriverDiagnostics);$adapterProperties=@(Get-PCMNetworkAdapterPropertyDiagnostics);$services=@(Get-PCMNetworkServiceDiagnostics);$proxy=@(Get-PCMProxyDiagnostics);$hostsFile=@(Get-PCMHostsFileDiagnostics);$nrpt=@(Get-PCMNrptDiagnostics);$firewall=@(Get-PCMFirewallDiagnostics);$endpoints=@(Get-PCMLocalEndpointDiagnostics);$vpnNat=@(Get-PCMNetworkVpnNatDiagnostics);$smb=@(Get-PCMSmbDiagnostics);$tcpStack=@(Get-PCMTcpStackDiagnostics)
    $routes=@(Get-PCMRouteDiagnostics);$neighborsBefore=@(Get-PCMNeighborSnapshot);$gateway=Get-PCMDefaultGateway;$samples=switch($Profile){'Rapid'{2}'Extins'{8}default{4}}
    $quality=New-Object 'System.Collections.Generic.List[object]';if($gateway){$quality.Add((Measure-PCMPingSeries -Target $gateway -Samples $samples))|Out-Null};if($InternetTarget){$quality.Add((Measure-PCMPingSeries -Target $InternetTarget -Samples $samples))|Out-Null}
    $dns=@(Get-PCMDnsServerDiagnostics);$wifi=@(Get-PCMWifiDiagnostics);$events=@(Get-PCMNetworkEventDiagnostics -Days $(if($Profile -eq 'Extins'){30}else{7}));Start-Sleep -Milliseconds 600;$neighborsAfter=@(Get-PCMNeighborSnapshot);$neighborChanges=@(Compare-PCMNeighborSnapshots $neighborsBefore $neighborsAfter)
    $findings=New-Object 'System.Collections.Generic.List[object]';$up=@($adapters|Where-Object{($_.Stare -eq 'Up' -or $_.Stare -eq 'Activ') -and $_.Descriere -notmatch '(?i)Npcap Loopback|Loopback Pseudo|Teredo|isatap'})
    if(-not $up.Count){$findings.Add((New-PCMNetworkFinding Critic 'Conectivitate' 'Niciun adaptor activ' 'Nu a fost găsit un adaptor de rețea în stare Up.' 'Verifică legătura fizică, Wi-Fi și driverul adaptorului.'))|Out-Null}
    foreach($adapter in $up){if($adapter.Hardware -and $adapter.IPv4 -match '169\.254\.'){ $findings.Add((New-PCMNetworkFinding Critic 'Adresare' 'Adresă APIPA detectată' "$($adapter.Interfață): $($adapter.IPv4)" 'Verifică DHCP, VLAN-ul și accesul la serverul DHCP.' 'NetworkFix:RenewDhcp'))|Out-Null};$errors=[long]$adapter.EroriPrimire+[long]$adapter.EroriTrimitere;$discards=[long]$adapter.DiscardPrimire+[long]$adapter.DiscardTrimitere;if($errors -gt 0 -or $discards -gt 100){$findings.Add((New-PCMNetworkFinding Avertizare 'Adaptor' 'Erori sau pachete eliminate pe adaptor' "$($adapter.Interfață): erori $errors, discard $discards." 'Verifică driverul, cablul, negocierea, duplexul și portul de switch.'))|Out-Null}}
    $defaultRoutes=@($routes|Where-Object Destinație -eq '0.0.0.0/0');if(-not $gateway){$findings.Add((New-PCMNetworkFinding Critic 'Rutare' 'Gateway implicit lipsă' 'Stația nu are o rută implicită IPv4 utilizabilă.' 'Verifică DHCP/configurația statică și VLAN-ul.' 'NetworkFix:RenewDhcp'))|Out-Null}elseif($defaultRoutes.Count -gt 1){$findings.Add((New-PCMNetworkFinding Avertizare 'Rutare' 'Mai multe rute implicite' "$($defaultRoutes.Count) rute implicite pot produce trasee asimetrice." 'Verifică metricile adaptoarelor, VPN-urile și gateway-urile configurate.'))|Out-Null}
    foreach($row in $quality){if($row.PierderiProcente -gt 10){$findings.Add((New-PCMNetworkFinding Critic 'Calitate' 'Pierderi severe de pachete' "$($row.Țintă): $($row.PierderiProcente)% loss." 'Izolează segmentul, cablul/Wi-Fi, gateway-ul și upstream-ul.'))|Out-Null}elseif($row.PierderiProcente -gt 2 -or $row.JitterMs -gt 30){$findings.Add((New-PCMNetworkFinding Avertizare 'Calitate' 'Conexiune instabilă' "$($row.Țintă): loss $($row.PierderiProcente)%, jitter $($row.JitterMs) ms." 'Monitorizează mai mult timp și compară gateway-ul cu ținta externă.'))|Out-Null}}
    foreach($row in $dns|Where-Object{-not $_.Succes -or $_.TimpMs -gt 1000}){$findings.Add((New-PCMNetworkFinding Avertizare 'DNS' 'Server DNS lent sau indisponibil' "$($row.Server): succes=$($row.Succes), $($row.TimpMs) ms, $($row.Eroare)" 'Golește cache-ul local, apoi verifică serverul DNS, firewall-ul și forwarder-ele.' 'NetworkFix:FlushDns'))|Out-Null}
    foreach($change in $neighborChanges){$findings.Add((New-PCMNetworkFinding Avertizare 'ARP / conflicte' 'Asociere IP–MAC instabilă' $change.Detalii 'Verifică un posibil conflict IP, proxy ARP, teaming sau MAC-flap pe switch.'))|Out-Null}
    foreach($row in $configuration){if($row.DHCP -eq $true -and -not $row.ServerDHCP){$findings.Add((New-PCMNetworkFinding Avertizare 'DHCP' 'Server DHCP necunoscut' "$($row.Interfață) folosește DHCP, dar serverul nu a putut fi citit." 'Reînnoiește lease-ul și verifică VLAN-ul/serverul DHCP.' 'NetworkFix:RenewDhcp'))|Out-Null};if($row.DHCP -eq $true -and $row.LeaseObținut -and $row.LeaseExpiră){try{$leaseMinutes=([datetime]$row.LeaseExpiră-[datetime]$row.LeaseObținut).TotalMinutes;$remainingMinutes=([datetime]$row.LeaseExpiră-(Get-Date)).TotalMinutes;if($remainingMinutes -lt 0){$findings.Add((New-PCMNetworkFinding Critic 'DHCP' 'Lease DHCP expirat' "$($row.Interfață): lease-ul a expirat la $($row.LeaseExpiră)." 'Verifică serverul DHCP, VLAN-ul și reînnoiește lease-ul după capturarea stării.' 'NetworkFix:RenewDhcp'))|Out-Null}elseif($leaseMinutes -lt 30){$findings.Add((New-PCMNetworkFinding Avertizare 'DHCP' 'Lease DHCP foarte scurt' "$($row.Interfață): aproximativ $([math]::Round($leaseMinutes,0)) minute." 'Verifică politica DHCP; lease-urile foarte scurte pot amplifica întreruperile pe rețele aglomerate sau IoT.'))|Out-Null}}catch{}};if($row.MTUIPv4 -gt 0 -and $row.MTUIPv4 -lt 1280){$findings.Add((New-PCMNetworkFinding Avertizare 'MTU' 'MTU IPv4 neobișnuit de mic' "$($row.Interfață): MTU $($row.MTUIPv4)." 'Verifică VPN-ul, tunelul și configurația adaptorului.'))|Out-Null}}
    $duplicateIpEvents=@($events|Where-Object Id -eq 4199);if($duplicateIpEvents.Count){$latestDuplicate=$duplicateIpEvents|Select-Object -First 1;$findings.Add((New-PCMNetworkFinding Critic 'Conflict IP' 'Windows a raportat o adresă IP duplicată' "$($duplicateIpEvents.Count) evenimente TCP/IP ID 4199 în intervalul analizat; ultimul: $($latestDuplicate.Data). $($latestDuplicate.Mesaj)" 'Identifică IP-ul și MAC-urile implicate, apoi verifică rezervările DHCP, adresele statice și tabelul MAC al switch-ului.'))|Out-Null}
    foreach($driver in $drivers|Where-Object{-not $_.Semnat -or ($_.Stare -and $_.Stare -ne 'OK')}){$findings.Add((New-PCMNetworkFinding Avertizare 'Driver rețea' 'Driver nesemnat sau cu stare anormală' "$($driver.Dispozitiv): versiune $($driver.Versiune), semnat=$($driver.Semnat), stare=$($driver.Stare)." 'Instalează driverul semnat de pe pagina oficială a producătorului.'))|Out-Null}
    foreach($service in $services|Where-Object{$_.Pornire -eq 'Auto' -and $_.Stare -ne 'Running'}){$severity=if($service.Serviciu -in @('Dhcp','NlaSvc','BFE','MpsSvc')){'Critic'}else{'Avertizare'};$findings.Add((New-PCMNetworkFinding $severity 'Servicii rețea' 'Serviciu automat oprit' "$($service.Serviciu) ($($service.Nume)) este $($service.Stare), exit code $($service.ExitCode)." 'Verifică dependențele, Event Viewer și pornește serviciul numai după identificarea cauzei.'))|Out-Null}
    if($proxy.Count -and $proxy[0].ProxyUtilizatorActiv -and -not $proxy[0].ProxyUtilizator){$findings.Add((New-PCMNetworkFinding Avertizare 'Proxy' 'Proxy activ fără server lizibil' 'ProxyEnable este activ, dar ProxyServer este gol.' 'Verifică politica de proxy, PAC/WPAD și setările utilizatorului.'))|Out-Null}
    if($hostsFile.Count -gt 25){$findings.Add((New-PCMNetworkFinding Informare 'Rezoluție nume' 'Fișier hosts extins' "$($hostsFile.Count) mapări active sunt prezente în hosts." 'Verifică dacă mapările sunt aprobate și încă necesare.'))|Out-Null}
    foreach($profile in $firewall|Where-Object{-not $_.Activ}){$findings.Add((New-PCMNetworkFinding Avertizare 'Firewall' 'Profil Windows Firewall dezactivat' "Profilul $($profile.Profil) este dezactivat în ActiveStore." 'Confirmă politica organizației și produsul firewall terț înainte de modificare.'))|Out-Null}
    $publicProfiles=@($configuration|Where-Object{$_.Profil -eq 'Public' -and $_.GatewayIPv4});if($publicProfiles.Count){$sensitive=@($endpoints|Where-Object{$_.Protocol -eq 'TCP' -and $_.PortLocal -in @(21,23,135,139,445,3389,5900,5985,5986) -and $_.AdresăLocală -in @('0.0.0.0','::')});if($sensitive.Count){$findings.Add((New-PCMNetworkFinding Informare 'Expunere locală' 'Servicii sensibile au socket local pe un profil Public' ((@($sensitive|ForEach-Object{"$($_.Proces):$($_.PortLocal)"}) -join ', ')) 'Ascultarea locală nu dovedește acces extern; verifică regulile efective de firewall și categoria rețelei.'))|Out-Null}}
    foreach($stack in $tcpStack){if($stack.Protocol -eq 'TCPv4' -and $stack.RetransmisiiPeSec -gt 5){$findings.Add((New-PCMNetworkFinding Avertizare 'TCP' 'Retransmisii TCP active' "$($stack.RetransmisiiPeSec) segmente retransmise/sec în momentul auditului." 'Rulează monitorizarea și o captură în timpul incidentului; verifică loss, MTU și congestionarea.'))|Out-Null};if($stack.Protocol -eq 'UDPv4' -and $stack.EroriPrimire -gt 0){$findings.Add((New-PCMNetworkFinding Avertizare 'UDP' 'Erori UDP de primire' "$($stack.EroriPrimire) erori cumulative raportate de stack." 'Corelează cu aplicația, porturile locale și captura de rețea.'))|Out-Null}}
    $severeLoss=@($quality|Where-Object PierderiProcente -gt 10).Count -gt 0;$adapterDrops=@($up|Where-Object{([long]$_.DiscardPrimire+[long]$_.DiscardTrimitere) -gt 100}).Count -gt 0
    if($neighborChanges.Count -gt 0 -and ($severeLoss -or $adapterDrops)){$findings.Add((New-PCMNetworkFinding Critic 'Buclă L2' 'Suspiciune de buclă sau MAC-flap' 'Au fost observate schimbări IP–MAC împreună cu pierderi/discard-uri. Acesta este un indiciu de la endpoint, nu o confirmare.' 'Confirmă pe switch: STP topology changes, MAC flapping, broadcast rate și port counters; folosește o captură scurtă.'))|Out-Null}
    $mtuResult=$null;if($Profile -eq 'Extins' -and $InternetTarget){$mtuResult=Test-PCMPathMtu -Target $InternetTarget;if($mtuResult.PathMtu -and $mtuResult.PathMtu.Concludent -and $mtuResult.PathMtu.MTUEstimat -lt 1400){$findings.Add((New-PCMNetworkFinding Avertizare 'MTU' 'Path MTU redus' "Către $InternetTarget a fost estimat MTU $($mtuResult.PathMtu.MTUEstimat)." 'Verifică tunelurile, PPPoE/VPN și MSS clamping.'))|Out-Null}}
    $resolvedScope=if($Scope -eq 'auto'){Get-PCMAutoNetworkScope}else{$Scope};$hosts=@();$nmapNote='Discovery Nmap omis.'
    if($AuthorizedDiscovery -and $Profile -ne 'Rapid' -and $resolvedScope -and (Test-PCMNetworkTarget $resolvedScope)){$nmap=Invoke-PCMNmapProfile -ToolRoot $ToolRoot -Profile Discovery -Target $resolvedScope;if($nmap.Success){$hosts=@($nmap.NmapHosts);$nmapNote=$nmap.Summary}else{$nmapNote=$nmap.Summary}}
    if(-not $findings.Count){$findings.Add((New-PCMNetworkFinding OK 'Rețea' 'Nu au fost detectate probleme evidente' 'Verificările locale, gateway-ul și DNS-ul nu au produs alerte în fereastra testată.' 'Pentru probleme intermitente rulează monitorizarea pe o durată mai mare.'))|Out-Null}
    $critical=@($findings|Where-Object Severitate -eq 'Critic').Count;$warnings=@($findings|Where-Object Severitate -eq 'Avertizare').Count;$state=if($critical){'CRITICĂ'}elseif($warnings){'ATENȚIE'}else{'BUNĂ'};$details="Stare: $state. Gateway: $gateway. Scope: $resolvedScope. Adaptoare active: $($up.Count). Constatări: $critical critice, $warnings avertizări. $nmapNote"
    return [pscustomobject]@{Success=($critical -eq 0);Summary="Audit rețea ${Profile}: stare $state, $critical critice și $warnings avertizări.";Details=$details;ExitCode=if($critical){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;NetworkAuditSummary=[pscustomobject]@{Profil=$Profile;Stare=$state;Gateway=$gateway;Scope=$resolvedScope;AdaptoareActive=$up.Count;Critice=$critical;Avertizări=$warnings;Verificări=20;DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1)};NetworkFindings=$findings.ToArray();NetworkAdapters=$adapters;NetworkConfiguration=$configuration;NetworkDrivers=$drivers;NetworkAdapterProperties=$adapterProperties;NetworkServices=$services;NetworkProxy=$proxy;NetworkHostsFile=$hostsFile;NetworkNrpt=$nrpt;NetworkFirewall=$firewall;NetworkEndpoints=$endpoints;NetworkVpnNat=$vpnNat;NetworkSmb=$smb;NetworkTcpStack=$tcpStack;NetworkPathMtu=if($mtuResult -and $mtuResult.PathMtu){@($mtuResult.PathMtu)}else{@()};NetworkRoutes=$routes;NetworkNeighbors=$neighborsAfter;NetworkNeighborChanges=$neighborChanges;NetworkDns=$dns;NetworkWifi=$wifi;NetworkEvents=$events;NetworkQuality=$quality.ToArray();NmapHosts=$hosts}
}

function Invoke-PCMNetworkMonitor {
    [CmdletBinding()]
    param([ValidateRange(10,3600)][int]$DurationSeconds=60,[ValidateRange(1,60)][int]$IntervalSeconds=2,[string]$InternetTarget='1.1.1.1')
    if(-not(Test-PCMNetworkTarget $InternetTarget)){return [pscustomobject]@{Success=$false;Summary='Ținta de monitorizare nu este validă.';Details=$InternetTarget;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $gateway=Get-PCMDefaultGateway;$started=Get-Date;$samples=New-Object 'System.Collections.Generic.List[object]';$ping=New-Object Net.NetworkInformation.Ping;$previousStats=@(Get-PCMNetworkAdapterDiagnostics|Where-Object{$_.Stare -eq 'Up' -and $_.Descriere -notmatch '(?i)Npcap Loopback|Loopback Pseudo|Teredo|isatap'});$previousAt=Get-Date
    try{
        while(((Get-Date)-$started).TotalSeconds -lt $DurationSeconds){$sampleAt=Get-Date;$gatewayMs=$null;$internetMs=$null;try{if($gateway){$reply=$ping.Send($gateway,800);if($reply.Status -eq 'Success'){$gatewayMs=[double]$reply.RoundtripTime}}}catch{};try{$reply=$ping.Send($InternetTarget,800);if($reply.Status -eq 'Success'){$internetMs=[double]$reply.RoundtripTime}}catch{}
            $currentStats=@(Get-PCMNetworkAdapterDiagnostics|Where-Object{$_.Stare -eq 'Up' -and $_.Descriere -notmatch '(?i)Npcap Loopback|Loopback Pseudo|Teredo|isatap'});$seconds=[math]::Max(.1,((Get-Date)-$previousAt).TotalSeconds);$currentRx=[double]($currentStats|Measure-Object BytesPrimire -Sum).Sum;$previousRx=[double]($previousStats|Measure-Object BytesPrimire -Sum).Sum;$currentTx=[double]($currentStats|Measure-Object BytesTrimitere -Sum).Sum;$previousTx=[double]($previousStats|Measure-Object BytesTrimitere -Sum).Sum;$rxDelta=$currentRx-$previousRx;$txDelta=$currentTx-$previousTx
            $currentErrors=[long]($currentStats|Measure-Object EroriPrimire -Sum).Sum+[long]($currentStats|Measure-Object EroriTrimitere -Sum).Sum;$previousErrors=[long]($previousStats|Measure-Object EroriPrimire -Sum).Sum+[long]($previousStats|Measure-Object EroriTrimitere -Sum).Sum
            $currentDiscards=[long]($currentStats|Measure-Object DiscardPrimire -Sum).Sum+[long]($currentStats|Measure-Object DiscardTrimitere -Sum).Sum;$previousDiscards=[long]($previousStats|Measure-Object DiscardPrimire -Sum).Sum+[long]($previousStats|Measure-Object DiscardTrimitere -Sum).Sum
            $currentBroadcast=[long]($currentStats|Measure-Object BroadcastPrimire -Sum).Sum+[long]($currentStats|Measure-Object BroadcastTrimitere -Sum).Sum;$previousBroadcast=[long]($previousStats|Measure-Object BroadcastPrimire -Sum).Sum+[long]($previousStats|Measure-Object BroadcastTrimitere -Sum).Sum
            $errorDelta=[math]::Max(0,$currentErrors-$previousErrors);$discardDelta=[math]::Max(0,$currentDiscards-$previousDiscards);$broadcastDelta=[math]::Max(0,$currentBroadcast-$previousBroadcast)
            $gatewayMac='';try{$gatewayMac=[string](Get-NetNeighbor -IPAddress $gateway -ErrorAction Stop|Select-Object -First 1 -ExpandProperty LinkLayerAddress)}catch{}
            $samples.Add([pscustomobject][ordered]@{Timp=$sampleAt;Secunde=[math]::Round(($sampleAt-$started).TotalSeconds,1);GatewayMs=if($null -eq $gatewayMs){-1}else{$gatewayMs};InternetMs=if($null -eq $internetMs){-1}else{$internetMs};GatewayRăspunde=($null -ne $gatewayMs);InternetRăspunde=($null -ne $internetMs);RxMbps=[math]::Round([math]::Max(0,$rxDelta)*8/$seconds/1000000,2);TxMbps=[math]::Round([math]::Max(0,$txDelta)*8/$seconds/1000000,2);EroriDelta=[long]$errorDelta;DiscardDelta=[long]$discardDelta;BroadcastPeSec=[math]::Round($broadcastDelta/$seconds,1);GatewayMAC=$gatewayMac})|Out-Null;$previousStats=$currentStats;$previousAt=Get-Date
            $remaining=$DurationSeconds-((Get-Date)-$started).TotalSeconds;if($remaining -gt 0){Start-Sleep -Milliseconds ([int]([math]::Min($IntervalSeconds,$remaining)*1000))}
        }
    }finally{$ping.Dispose()}
    $count=$samples.Count;$gatewayLoss=if($count){[math]::Round((@($samples|Where-Object{-not $_.GatewayRăspunde}).Count/$count)*100,1)}else{100};$internetLoss=if($count){[math]::Round((@($samples|Where-Object{-not $_.InternetRăspunde}).Count/$count)*100,1)}else{100};$gatewayValues=@($samples|Where-Object GatewayRăspunde|Select-Object -ExpandProperty GatewayMs);$internetValues=@($samples|Where-Object InternetRăspunde|Select-Object -ExpandProperty InternetMs);$macs=@($samples.GatewayMAC|Where-Object{$_}|Sort-Object -Unique);$findings=New-Object 'System.Collections.Generic.List[object]'
    if($gatewayLoss -gt 2){$findings.Add((New-PCMNetworkFinding $(if($gatewayLoss -gt 10){'Critic'}else{'Avertizare'}) 'Monitorizare' 'Pierderi către gateway' "$gatewayLoss% din eșantioane nu au primit răspuns de la $gateway." 'Verifică segmentul local, Wi-Fi/cablul și portul de switch.'))|Out-Null};if($internetLoss -gt 2 -and $gatewayLoss -le 2){$findings.Add((New-PCMNetworkFinding Avertizare 'Monitorizare' 'Pierderi în afara segmentului local' "Gateway stabil, dar $internetLoss% pierderi către $InternetTarget." 'Investighează legătura WAN, upstream-ul și politica ICMP.'))|Out-Null};if($macs.Count -gt 1){$findings.Add((New-PCMNetworkFinding Critic 'ARP / conflicte' 'MAC-ul gateway-ului s-a schimbat' "Au fost observate: $($macs -join ', ')." 'Verifică redundanța gateway, conflictul IP, spoofing-ul sau MAC-flap.'))|Out-Null}
    $totalErrors=[long]($samples|Measure-Object EroriDelta -Sum).Sum;$totalDiscards=[long]($samples|Measure-Object DiscardDelta -Sum).Sum;$maxBroadcast=if($count){[double]($samples|Measure-Object BroadcastPeSec -Maximum).Maximum}else{0}
    if($totalErrors -gt 0 -or $totalDiscards -gt 20){$findings.Add((New-PCMNetworkFinding Avertizare 'Monitorizare adaptor' 'Erori/discard-uri au crescut în timpul monitorizării' "Delta: $totalErrors erori și $totalDiscards discard-uri." 'Verifică fizic cablul/Wi-Fi, driverul, negocierea și portul de switch.'))|Out-Null}
    if($maxBroadcast -gt 1000){$severity=if($gatewayLoss -gt 10 -or $totalDiscards -gt 100){'Critic'}else{'Avertizare'};$findings.Add((New-PCMNetworkFinding $severity 'Broadcast / buclă L2' 'Rată de broadcast neobișnuit de mare' "Vârf $([math]::Round($maxBroadcast,1)) pachete broadcast/sec observat la endpoint." 'Verifică storm-control, STP topology changes și MAC flapping pe switch.'))|Out-Null}
    $summary=[pscustomobject][ordered]@{DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1);IntervalSecunde=$IntervalSeconds;Eșantioane=$count;Gateway=$gateway;ȚintăInternet=$InternetTarget;PierderiGatewayProcente=$gatewayLoss;PierderiInternetProcente=$internetLoss;LatențăMedieGatewayMs=if($gatewayValues.Count){[math]::Round(($gatewayValues|Measure-Object -Average).Average,1)}else{0};LatențăMedieInternetMs=if($internetValues.Count){[math]::Round(($internetValues|Measure-Object -Average).Average,1)}else{0};MACGatewayDistincte=$macs.Count;EroriDelta=$totalErrors;DiscardDelta=$totalDiscards;BroadcastMaxPeSec=[math]::Round($maxBroadcast,1);RxMaxMbps=if($count){[math]::Round(($samples|Measure-Object RxMbps -Maximum).Maximum,2)}else{0};TxMaxMbps=if($count){[math]::Round(($samples|Measure-Object TxMbps -Maximum).Maximum,2)}else{0}}
    $details="Gateway ${gateway}: loss $gatewayLoss%, medie $($summary.LatențăMedieGatewayMs) ms. Internet ${InternetTarget}: loss $internetLoss%, medie $($summary.LatențăMedieInternetMs) ms. MAC-uri gateway distincte: $($macs.Count)."
    return [pscustomobject]@{Success=($gatewayLoss -le 10 -and $macs.Count -le 1);Summary="Monitorizare rețea: $count eșantioane, loss gateway $gatewayLoss%, internet $internetLoss%.";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;NetworkMonitorSummary=$summary;NetworkSamples=$samples.ToArray();NetworkFindings=$findings.ToArray()}
}

function Invoke-PCMDnsAudit {
    param([string]$Name='www.microsoft.com')
    if(-not(Test-PCMNetworkTarget $Name)){return [pscustomobject]@{Success=$false;Summary='Numele DNS nu este valid.';Details=$Name;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $rows=@(Get-PCMDnsServerDiagnostics -Name $Name);$failed=@($rows|Where-Object{-not $_.Succes});$details=@($rows|ForEach-Object{"$($_.Server): succes=$($_.Succes), $($_.TimpMs) ms, răspuns=$($_.Răspuns), eroare=$($_.Eroare)"}) -join "`r`n";return [pscustomobject]@{Success=($failed.Count -eq 0);Summary="Audit DNS: $($rows.Count-$failed.Count)/$($rows.Count) servere au răspuns.";Details=$details;ExitCode=if($failed){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;NetworkDns=$rows}
}

function Invoke-PCMRouteTrace {
    param([string]$Target='1.1.1.1')
    if(-not(Test-PCMNetworkTarget $Target)){return [pscustomobject]@{Success=$false;Summary='Ținta traseului nu este validă.';Details=$Target;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $result=Invoke-PCMNetworkProcess -FilePath "$env:SystemRoot\System32\tracert.exe" -Arguments @('-d','-w','1000','-h','24',$Target) -TimeoutSeconds 90;$hops=@($result.Output -split "`r?`n"|Where-Object{$_ -match '^\s*\d+\s+'});return [pscustomobject]@{Success=($result.ExitCode -eq 0);Summary="Traseu către ${Target}: $($hops.Count) hop-uri listate.";Details=$result.Output;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;NetworkPath=@($hops|ForEach-Object{[pscustomobject]@{Hop=$_.Trim()}})}
}

function Invoke-PCMTcpPortProbe {
    param([string]$Target,[ValidateRange(1,65535)][int]$Port)
    if(-not(Test-PCMNetworkTarget $Target)){return [pscustomobject]@{Success=$false;Summary='Ținta TCP nu este validă.';Details=$Target;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    try{$test=Test-NetConnection -ComputerName $Target -Port $Port -InformationLevel Detailed -WarningAction SilentlyContinue -ErrorAction Stop;$row=[pscustomobject][ordered]@{Țintă=$Target;Port=$Port;Adresă=$test.RemoteAddress;Interfață=$test.InterfaceAlias;Sursă=$test.SourceAddress;SuccesTCP=[bool]$test.TcpTestSucceeded};return [pscustomobject]@{Success=[bool]$test.TcpTestSucceeded;Summary="TCP $Target`:$Port — $(if($test.TcpTestSucceeded){'accesibil'}else{'inaccesibil'}).";Details=($row|Format-List|Out-String);ExitCode=if($test.TcpTestSucceeded){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;TcpPortProbe=$row}}catch{return [pscustomobject]@{Success=$false;Summary="Testul TCP $Target`:$Port a eșuat.";Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}
}

function Invoke-PCMPktmonCapture {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$LogsRoot,[ValidateRange(5,300)][int]$DurationSeconds=30)
    $pktmon=Join-Path $env:SystemRoot 'System32\pktmon.exe';if(-not(Test-Path -LiteralPath $pktmon)){return [pscustomobject]@{Success=$false;Summary='Pktmon nu este disponibil pe acest Windows.';Details=$pktmon;ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    if(-not(Test-Path -LiteralPath $LogsRoot)){New-Item -ItemType Directory -Path $LogsRoot -Force|Out-Null};$stamp=Get-Date -Format 'yyyyMMdd-HHmmss';$etl=Join-Path $LogsRoot "Network-Pktmon-$stamp.etl";$pcap=Join-Path $LogsRoot "Network-Pktmon-$stamp.pcapng"
    try{$null=Invoke-PCMNetworkProcess -FilePath $pktmon -Arguments @('stop') -TimeoutSeconds 15;$start=Invoke-PCMNetworkProcess -FilePath $pktmon -Arguments @('start','--capture','--pkt-size','0','--file-name',$etl) -TimeoutSeconds 20;if($start.ExitCode -ne 0){throw $start.Output};Start-Sleep -Seconds $DurationSeconds}catch{return [pscustomobject]@{Success=$false;Summary='Captura Pktmon nu a putut porni.';Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}finally{$stop=Invoke-PCMNetworkProcess -FilePath $pktmon -Arguments @('stop') -TimeoutSeconds 30}
    $convert=Invoke-PCMNetworkProcess -FilePath $pktmon -Arguments @('etl2pcap',$etl,'--out',$pcap) -TimeoutSeconds 120;$ok=(Test-Path -LiteralPath $etl);$details="ETL: $etl`r`nPCAPNG: $(if(Test-Path -LiteralPath $pcap){$pcap}else{'conversie indisponibilă'})`r`n$($stop.Output)`r`n$($convert.Output)";return [pscustomobject]@{Success=$ok;Summary="Captură Pktmon de $DurationSeconds secunde finalizată.";Details=$details;ExitCode=if($ok){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;NetworkCapture=[pscustomobject]@{DuratăSecunde=$DurationSeconds;ETL=$etl;PCAPNG=if(Test-Path -LiteralPath $pcap){$pcap}else{''}}}
}
