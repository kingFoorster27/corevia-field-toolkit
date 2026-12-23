#requires -Version 5.1

function New-PCMTopologyNode {
    param([string]$Id,[string]$Tip,[string]$Nume,[string]$Adresă,[string]$MAC='',[string]$Sursă='',[int]$Încredere=60,[string]$Detalii='',[System.Collections.IDictionary]$Atribute=$null,[string]$Stare='Detectat')
    $rows=New-Object 'System.Collections.Generic.List[object]'
    if($Atribute){
        foreach($key in $Atribute.Keys){
            $value=$Atribute[$key]
            if($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)){continue}
            if($value -is [array]){$value=@($value|Where-Object{$null-ne$_})-join ', '}
            $rows.Add([pscustomobject][ordered]@{Câmp=[string]$key;Valoare=[string]$value;Sursă=$Sursă})|Out-Null
        }
    }
    [pscustomobject][ordered]@{
        Id=$Id;Tip=$Tip;Nume=$Nume;Adresă=$Adresă;MAC=([string]$MAC).ToUpperInvariant();Stare=$Stare
        Sursă=$Sursă;Surse=@($Sursă|Where-Object{$_});Încredere=$Încredere;UltimaObservare=Get-Date
        Detalii=$Detalii;Observații=@($Detalii|Where-Object{$_});Atribute=$rows.ToArray();DetaliiComplete=''
        TipIdentificat=$Tip;ProducătorProbabil='';ModelProbabil='';SistemProbabil='';IdentificareÎncredere='';IdentificareDovezi=''
    }
}

function New-PCMTopologyLink {
    param([string]$DeLa,[string]$Către,[string]$Tip,[string]$Sursă,[int]$Încredere=60,[string]$Detalii='')
    [pscustomobject][ordered]@{DeLa=$DeLa;Către=$Către;Tip=$Tip;Sursă=$Sursă;Încredere=$Încredere;Detalii=$Detalii}
}

function Get-PCMTopologyMacVendor {
    param([string]$MAC,[string]$ToolRoot='')
    $prefix=(($MAC -replace '[^0-9A-Fa-f]','').ToUpperInvariant());if($prefix.Length -lt 6){return ''};$prefix=$prefix.Substring(0,6)
    if(-not $script:PCMTopologyOuiCache){$script:PCMTopologyOuiCache=@{Root='';Map=@{}}}
    if([string]$script:PCMTopologyOuiCache.Root -ne [string]$ToolRoot){
        $map=@{};$candidates=@()
        if($ToolRoot){$candidates+=@((Join-Path $ToolRoot 'Integrations\Nmap\nmap-mac-prefixes'),(Join-Path $ToolRoot 'Integrations\Nmap\nmap-mac-prefixes.txt'),(Join-Path $ToolRoot 'Integrations\Wireshark\WiresharkPortable64\App\Wireshark\manuf'))}
        if($env:ProgramFiles){$candidates+=Join-Path $env:ProgramFiles 'Nmap\nmap-mac-prefixes'}
        foreach($path in @($candidates|Where-Object{$_ -and (Test-Path -LiteralPath $_)}|Select-Object -Unique)){
            try{foreach($line in [IO.File]::ReadLines($path)){if($line -match '^\s*(?<prefix>[0-9A-Fa-f]{6})\s+(?<vendor>[^#]+)'){$key=$matches.prefix.ToUpperInvariant();if(-not $map.ContainsKey($key)){$map[$key]=$matches.vendor.Trim()}}elseif($line -match '^\s*(?<prefix>[0-9A-Fa-f]{2}(?:[:-][0-9A-Fa-f]{2}){2})\s+(?<vendor>[^#]+)'){$key=($matches.prefix-replace'[^0-9A-Fa-f]','').ToUpperInvariant();if(-not $map.ContainsKey($key)){$map[$key]=$matches.vendor.Trim()}}}}catch{}
        }
        $script:PCMTopologyOuiCache=@{Root=$ToolRoot;Map=$map}
    }
    if($script:PCMTopologyOuiCache.Map.ContainsKey($prefix)){return [string]$script:PCMTopologyOuiCache.Map[$prefix]};return ''
}

function ConvertTo-PCMTopologyIPv4Number {
    param([Parameter(Mandatory=$true)][string]$Address)
    $bytes=[Net.IPAddress]::Parse($Address).GetAddressBytes()
    if($bytes.Length -ne 4){throw "Adresa nu este IPv4: $Address"}
    return ([uint64]$bytes[0]*16777216)+([uint64]$bytes[1]*65536)+([uint64]$bytes[2]*256)+[uint64]$bytes[3]
}

function ConvertFrom-PCMTopologyIPv4Number {
    param([Parameter(Mandatory=$true)][uint64]$Number)
    return ('{0}.{1}.{2}.{3}' -f (($Number -shr 24)-band 255),(($Number -shr 16)-band 255),(($Number -shr 8)-band 255),($Number-band 255))
}

function Get-PCMTopologyDiscoveryTargets {
    [CmdletBinding()]
    param([int]$MaximumTargets=254)
    $rows=New-Object 'System.Collections.Generic.List[object]';$seen=@{}
    $preferredIndex=0;try{$route=Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop|Where-Object{$_.NextHop -and $_.NextHop -ne '0.0.0.0'}|Sort-Object @{Expression={[int]$_.RouteMetric+[int]$_.InterfaceMetric}}|Select-Object -First 1;if($route){$preferredIndex=[int]$route.InterfaceIndex}}catch{}
    try{$configs=@(Get-NetIPConfiguration -ErrorAction Stop|Where-Object{$_.NetAdapter.Status -eq 'Up' -and (-not $preferredIndex -or [int]$_.InterfaceIndex -eq $preferredIndex)})}catch{$configs=@()}
    foreach($config in $configs){
        foreach($ipRow in @($config.IPv4Address|Where-Object{$_.IPAddress -and $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*'})){
            $prefix=[int]$ipRow.PrefixLength;if($prefix -lt 1 -or $prefix -gt 30){continue}
            $localNumber=ConvertTo-PCMTopologyIPv4Number ([string]$ipRow.IPAddress)
            if($prefix -lt 24){$block=[uint64]256}else{$block=[uint64][math]::Pow(2,(32-$prefix))}
            $network=[uint64]([math]::Floor($localNumber/$block)*$block);$first=$network+1;$last=$network+$block-2
            for($value=$first;$value -le $last -and $rows.Count -lt $MaximumTargets;$value++){
                $address=ConvertFrom-PCMTopologyIPv4Number $value
                if($address -eq [string]$ipRow.IPAddress -or $seen.ContainsKey($address)){continue}
                $seen[$address]=$true
                $rows.Add([pscustomobject][ordered]@{Adresă=$address;Interfață=[string]$config.InterfaceAlias;IndexInterfață=[int]$config.InterfaceIndex;AdresăLocală=[string]$ipRow.IPAddress;Prefix=$prefix})|Out-Null
            }
        }
    }
    return $rows.ToArray()
}

function Invoke-PCMTopologyPingSweep {
    [CmdletBinding()]
    param([object[]]$Targets=@(),[ValidateRange(100,3000)][int]$TimeoutMs=550)
    $results=New-Object 'System.Collections.Generic.List[object]'
    for($offset=0;$offset -lt @($Targets).Count;$offset+=64){
        $end=[math]::Min($offset+63,@($Targets).Count-1);$batch=@($Targets[$offset..$end]);$items=New-Object 'System.Collections.Generic.List[object]'
        foreach($target in $batch){
            $ping=New-Object Net.NetworkInformation.Ping
            try{$items.Add([pscustomobject]@{Țintă=$target;Ping=$ping;Task=$ping.SendPingAsync([string]$target.Adresă,$TimeoutMs)})|Out-Null}catch{$ping.Dispose()}
        }
        if($items.Count){
            try{[Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($items|ForEach-Object Task),[math]::Max(1800,$TimeoutMs+900))|Out-Null}catch{}
            foreach($item in $items){
                try{if($item.Task.Status -eq 'RanToCompletion' -and $item.Task.Result.Status -eq [Net.NetworkInformation.IPStatus]::Success){$reply=$item.Task.Result;$results.Add([pscustomobject][ordered]@{Adresă=[string]$item.Țintă.Adresă;TimpMs=[int]$reply.RoundtripTime;TTL=if($reply.Options){[int]$reply.Options.Ttl}else{$null};Interfață=[string]$item.Țintă.Interfață;IndexInterfață=[int]$item.Țintă.IndexInterfață})|Out-Null}}catch{}finally{$item.Ping.Dispose()}
            }
        }
    }
    return $results.ToArray()
}

function ConvertFrom-PCMTopologyNetBiosResponse {
    param([byte[]]$Bytes,[string]$Address='')
    if(-not $Bytes -or $Bytes.Length -lt 63){return $null}
    $readUInt16={param([int]$Offset)if($Offset+1 -ge $Bytes.Length){return 0};return ([int]$Bytes[$Offset]*256)+[int]$Bytes[$Offset+1]}
    try{
        $questionCount=& $readUInt16 4;$answerCount=& $readUInt16 6;if($answerCount -lt 1){return $null};$offset=12
        for($question=0;$question -lt $questionCount;$question++){
            while($offset -lt $Bytes.Length -and $Bytes[$offset] -ne 0){$length=[int]$Bytes[$offset];$offset+=$length+1};$offset+=5
        }
        if($offset+11 -ge $Bytes.Length){return $null}
        if(($Bytes[$offset]-band 0xC0) -eq 0xC0){$offset+=2}else{while($offset -lt $Bytes.Length -and $Bytes[$offset] -ne 0){$length=[int]$Bytes[$offset];$offset+=$length+1};$offset++}
        $type=& $readUInt16 $offset;$offset+=8;$dataLength=& $readUInt16 $offset;$offset+=2
        if($type -ne 0x21 -or $dataLength -lt 7 -or $offset+$dataLength -gt $Bytes.Length){return $null}
        $nameCount=[int]$Bytes[$offset];$offset++;$names=New-Object 'System.Collections.Generic.List[object]'
        for($i=0;$i -lt $nameCount;$i++){
            if($offset+17 -ge $Bytes.Length){break};$name=[Text.Encoding]::ASCII.GetString($Bytes,$offset,15).Trim([char]0,' ');$suffix=[int]$Bytes[$offset+15];$flags=([int]$Bytes[$offset+16]*256)+[int]$Bytes[$offset+17];$group=($flags-band 0x8000)-ne 0
            if($name){$names.Add([pscustomobject]@{Nume=$name;Sufix=$suffix;Grup=$group})|Out-Null};$offset+=18
        }
        $mac='';if($offset+5 -lt $Bytes.Length){$mac=(@($Bytes[$offset..($offset+5)])|ForEach-Object{$_.ToString('X2')})-join '-'}
        $computer=@($names|Where-Object{-not $_.Grup -and $_.Sufix -eq 0x00}|Select-Object -First 1);if(-not $computer){$computer=@($names|Where-Object{-not $_.Grup -and $_.Sufix -eq 0x20}|Select-Object -First 1)}
        return [pscustomobject][ordered]@{Adresă=$Address;Nume=if($computer){[string]$computer.Nume}else{''};MAC=$mac;NumeÎnregistrate=@($names|ForEach-Object{"$($_.Nume)<$('{0:X2}' -f $_.Sufix)>"})-join ', '}
    }catch{return $null}
}

function Invoke-PCMTopologyNetBiosDiscovery {
    [CmdletBinding()]
    param([string[]]$Addresses=@(),[ValidateRange(300,5000)][int]$ListenMs=1800)
    $results=New-Object 'System.Collections.Generic.List[object]';$client=$null
    try{
        $client=New-Object Net.Sockets.UdpClient 0;$client.Client.ReceiveTimeout=160;$transaction=[uint16](Get-Random -Minimum 1024 -Maximum 60000)
        foreach($address in @($Addresses|Where-Object{$_}|Select-Object -Unique)){
            $transaction=[uint16](($transaction+1)%65535);$packet=New-Object byte[] 50;$packet[0]=[byte](($transaction-shr 8)-band 255);$packet[1]=[byte]($transaction-band 255);$packet[4]=0;$packet[5]=1;$packet[12]=32
            $encoded=[Text.Encoding]::ASCII.GetBytes('CKAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA');[Array]::Copy($encoded,0,$packet,13,32);$packet[45]=0;$packet[46]=0;$packet[47]=0x21;$packet[48]=0;$packet[49]=1
            try{$endpoint=New-Object Net.IPEndPoint ([Net.IPAddress]::Parse($address)),137;$null=$client.Send($packet,$packet.Length,$endpoint)}catch{}
        }
        $until=(Get-Date).AddMilliseconds($ListenMs);$seen=@{}
        while((Get-Date)-lt $until){
            try{$remote=New-Object Net.IPEndPoint ([Net.IPAddress]::Any),0;$payload=$client.Receive([ref]$remote);$ip=[string]$remote.Address;if($seen.ContainsKey($ip)){continue};$row=ConvertFrom-PCMTopologyNetBiosResponse -Bytes $payload -Address $ip;if($row){$seen[$ip]=$true;$results.Add($row)|Out-Null}}catch [Net.Sockets.SocketException]{}catch{}
        }
    }catch{}finally{if($client){$client.Close()}}
    return $results.ToArray()
}

function ConvertFrom-PCMTopologySsdpResponse {
    param([string]$Text,[string]$Address='')
    if([string]::IsNullOrWhiteSpace($Text)){return $null};$headers=@{}
    foreach($line in ($Text-split "`r?`n")){if($line -match '^([^:]+):\s*(.+)$'){$headers[$matches[1].Trim().ToUpperInvariant()]=$matches[2].Trim()}}
    if(-not $headers.Count){return $null}
    return [pscustomobject][ordered]@{Adresă=$Address;Tip=[string]$headers['ST'];Server=[string]$headers['SERVER'];Locație=[string]$headers['LOCATION'];USN=[string]$headers['USN']}
}

function ConvertFrom-PCMTopologyUpnpDescription {
    param([string]$Content)
    if([string]::IsNullOrWhiteSpace($Content)){return $null}
    try{
        [xml]$xml=$Content;$device=$xml.SelectSingleNode("/*[local-name()='root']/*[local-name()='device']");if(-not $device){return $null}
        $value={param([string]$Name)$node=$device.SelectSingleNode("*[local-name()='$Name']");if($node){return [string]$node.InnerText};return ''}
        return [pscustomobject][ordered]@{Nume=& $value 'friendlyName';Producător=& $value 'manufacturer';Model=& $value 'modelName';NumărModel=& $value 'modelNumber';Descriere=& $value 'modelDescription';Serie=& $value 'serialNumber';TipDispozitiv=& $value 'deviceType';URLProducător=& $value 'manufacturerURL';URLPrezentare=& $value 'presentationURL'}
    }catch{return $null}
}

function Get-PCMTopologyUpnpDescription {
    param([string]$Location,[string]$ResponderAddress)
    if(-not $Location -or -not $ResponderAddress){return $null}
    try{
        $uri=[Uri]$Location;if($uri.Scheme -notin @('http','https')){return $null};$allowed=([string]$uri.Host -eq $ResponderAddress)
        if(-not $allowed){try{$allowed=@([Net.Dns]::GetHostAddresses($uri.DnsSafeHost)|ForEach-Object IPAddressToString) -contains $ResponderAddress}catch{$allowed=$false}}
        if(-not $allowed){return $null}
        $request=[Net.HttpWebRequest]::Create($uri);$request.Method='GET';$request.Timeout=2500;$request.ReadWriteTimeout=2500;$request.AllowAutoRedirect=$false;$request.UserAgent='Corevia-PC-Toolkit/3.0 UPnP-read-only'
        $response=$request.GetResponse();try{$reader=New-Object IO.StreamReader($response.GetResponseStream());try{$content=$reader.ReadToEnd()}finally{$reader.Dispose()}}finally{$response.Dispose()}
        return ConvertFrom-PCMTopologyUpnpDescription $content
    }catch{return $null}
}

function Invoke-PCMTopologySsdpDiscovery {
    [CmdletBinding()]
    param([ValidateRange(1,10)][int]$Seconds=3,[ValidateRange(0,32)][int]$MaximumDescriptions=12)
    $results=New-Object 'System.Collections.Generic.List[object]';$client=$null;$seen=@{}
    try{
        $client=New-Object Net.Sockets.UdpClient;$client.Client.ReceiveTimeout=350;$request="M-SEARCH * HTTP/1.1`r`nHOST: 239.255.255.250:1900`r`nMAN: `"ssdp:discover`"`r`nMX: 2`r`nST: ssdp:all`r`n`r`n";$bytes=[Text.Encoding]::ASCII.GetBytes($request);$destination=New-Object Net.IPEndPoint ([Net.IPAddress]::Parse('239.255.255.250')),1900;$null=$client.Send($bytes,$bytes.Length,$destination);$until=(Get-Date).AddSeconds($Seconds)
        while((Get-Date)-lt $until){
            try{$remote=New-Object Net.IPEndPoint ([Net.IPAddress]::Any),0;$payload=$client.Receive([ref]$remote);$row=ConvertFrom-PCMTopologySsdpResponse -Text ([Text.Encoding]::UTF8.GetString($payload)) -Address ([string]$remote.Address);if(-not $row){continue};$key="$($row.Adresă)|$($row.Locație)|$($row.USN)";if($seen.ContainsKey($key)){continue};$seen[$key]=$true;$results.Add($row)|Out-Null}catch [Net.Sockets.SocketException]{}catch{}
        }
    }catch{}finally{if($client){$client.Close()}}
    $descriptions=0
    foreach($row in $results){
        $description=$null;if($descriptions -lt $MaximumDescriptions -and $row.Locație){$description=Get-PCMTopologyUpnpDescription -Location $row.Locație -ResponderAddress $row.Adresă;if($description){$descriptions++}}
        foreach($property in @('Nume','Producător','Model','NumărModel','Descriere','Serie','TipDispozitiv','URLProducător','URLPrezentare')){$row|Add-Member -NotePropertyName $property -NotePropertyValue $(if($description){$description.$property}else{''}) -Force}
    }
    return $results.ToArray()
}

function Get-PCMTopologyTcpServiceCatalog {
    [ordered]@{
        22='SSH';53='DNS';80='HTTP';443='HTTPS';445='SMB';515='LPD';554='RTSP'
        631='IPP';3389='RDP';8008='Chromecast';8080='HTTP alternativ';8443='HTTPS alternativ';9100='JetDirect'
    }
}

function Get-PCMTopologyServiceRole {
    param([int[]]$Ports=@())
    if(9100 -in $Ports -or 631 -in $Ports -or 515 -in $Ports){return 'Imprimantă / multifuncțională'}
    if(554 -in $Ports){return 'Cameră IP / NVR'}
    if(3389 -in $Ports){return 'Stație / server Windows'}
    if(8008 -in $Ports){return 'Dispozitiv multimedia / IoT'}
    if(53 -in $Ports){return 'Server DNS'}
    if(445 -in $Ports){return 'Stație Windows / dispozitiv SMB'}
    if(22 -in $Ports -and (@(80,443,8080,8443|Where-Object{$_ -in $Ports}).Count)){return 'Echipament de rețea / server'}
    if(@(80,443,8080,8443|Where-Object{$_ -in $Ports}).Count){return 'Appliance / serviciu web'}
    return ''
}

function Get-PCMTopologyHttpFingerprint {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Address,[int[]]$Ports=@(),[ValidateRange(200,3000)][int]$TimeoutMs=850)
    $rows=New-Object 'System.Collections.Generic.List[string]'
    foreach($port in @($Ports|Where-Object{$_ -in @(80,8080)}|Select-Object -First 2)){
        $response=$null
        try{
            $request=[Net.HttpWebRequest]::Create("http://${Address}:$port/");$request.Method='HEAD';$request.Timeout=$TimeoutMs;$request.ReadWriteTimeout=$TimeoutMs;$request.AllowAutoRedirect=$false;$request.Proxy=$null;$request.UserAgent='Corevia-PC-Toolkit/3.0 network-inventory'
            $response=$request.GetResponse()
        }catch [Net.WebException]{if($_.Exception.Response){$response=$_.Exception.Response}}catch{}
        if($response){
            try{$server=[string]$response.Headers['Server'];$realm=[string]$response.Headers['WWW-Authenticate'];$value=@($server,$realm|Where-Object{$_}|Select-Object -Unique)-join ' • ';if($value){$rows.Add("$port/tcp $value")|Out-Null}}finally{try{$response.Dispose()}catch{}}
        }
    }
    return $rows.ToArray()
}

function Invoke-PCMTopologyTcpServiceDiscovery {
    [CmdletBinding()]
    param([string[]]$Addresses=@(),[ValidateRange(150,2000)][int]$TimeoutMs=500,[ValidateRange(1,254)][int]$MaximumAddresses=254)
    $catalog=Get-PCMTopologyTcpServiceCatalog;$targets=@($Addresses|Where-Object{$_ -match '^\d{1,3}(?:\.\d{1,3}){3}$'}|Select-Object -Unique -First $MaximumAddresses);if(-not $targets.Count){return @()}
    $attempts=New-Object 'System.Collections.Generic.List[object]'
    foreach($address in $targets){foreach($entry in $catalog.GetEnumerator()){$client=New-Object Net.Sockets.TcpClient;try{$attempts.Add([pscustomobject]@{Adresă=$address;Port=[int]$entry.Key;Serviciu=[string]$entry.Value;Client=$client;Task=$client.ConnectAsync($address,[int]$entry.Key)})|Out-Null}catch{$client.Dispose()}}}
    for($offset=0;$offset -lt $attempts.Count;$offset+=256){$end=[math]::Min($offset+255,$attempts.Count-1);$batch=@($attempts[$offset..$end]);try{[Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($batch|ForEach-Object Task),$TimeoutMs)|Out-Null}catch{}}
    $open=@();foreach($attempt in $attempts){try{if($attempt.Task.Status -eq 'RanToCompletion' -and $attempt.Client.Connected){$open+=$attempt}}finally{$attempt.Client.Dispose()}}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($group in @($open|Group-Object Adresă)){
        $ports=@($group.Group|Sort-Object Port|Select-Object -ExpandProperty Port -Unique);$services=@($group.Group|Sort-Object Port|ForEach-Object{"$($_.Port)/tcp $($_.Serviciu)"});$http=@(Get-PCMTopologyHttpFingerprint -Address $group.Name -Ports $ports)
        $rows.Add([pscustomobject][ordered]@{Adresă=$group.Name;Porturi=$ports;Servicii=$services;RolProbabil=Get-PCMTopologyServiceRole -Ports $ports;IdentitateHTTP=$http})|Out-Null
    }
    return $rows.ToArray()
}

function Invoke-PCMTopologyLocalDiscovery {
    [CmdletBinding()]
    param([int]$MaximumTargets=254,[switch]$ServiceFingerprint)
    $targets=@(Get-PCMTopologyDiscoveryTargets -MaximumTargets $MaximumTargets);if(-not $targets.Count){return @()}
    $targetMap=@{};foreach($target in $targets){$targetMap[[string]$target.Adresă]=$target}
    $pingRows=@(Invoke-PCMTopologyPingSweep -Targets $targets);Start-Sleep -Milliseconds 250
    try{$neighbors=@(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop|Where-Object{$targetMap.ContainsKey([string]$_.IPAddress) -and $_.LinkLayerAddress -and $_.LinkLayerAddress -notmatch '^(00[-:]00[-:]00|FF[-:]FF[-:]FF|01[-:]00[-:]5E)'})}catch{$neighbors=@()}
    $addresses=@(@($pingRows.Adresă)+@($neighbors.IPAddress)|Where-Object{$_}|Select-Object -Unique);$dnsMap=@{}
    $dnsTasks=New-Object 'System.Collections.Generic.List[object]';foreach($address in $addresses){try{$dnsTasks.Add([pscustomobject]@{Adresă=[string]$address;Task=[Net.Dns]::GetHostEntryAsync([string]$address)})|Out-Null}catch{}}
    if($dnsTasks.Count){try{[Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($dnsTasks|ForEach-Object Task),2200)|Out-Null}catch{};foreach($entry in $dnsTasks){try{if($entry.Task.Status -eq 'RanToCompletion'){$name=[string]$entry.Task.Result.HostName;if($name -and $name -ne $entry.Adresă){$dnsMap[$entry.Adresă]=$name.TrimEnd('.')}}}catch{}}}
    $netbiosRows=@(Invoke-PCMTopologyNetBiosDiscovery -Addresses $addresses);$netbiosMap=@{};foreach($row in $netbiosRows){$netbiosMap[[string]$row.Adresă]=$row}
    $ssdpRows=@(Invoke-PCMTopologySsdpDiscovery);$addresses=@($addresses+@($ssdpRows.Adresă)|Where-Object{$_}|Select-Object -Unique)
    $serviceRows=if($ServiceFingerprint){@(Invoke-PCMTopologyTcpServiceDiscovery -Addresses $addresses -MaximumAddresses $MaximumTargets)}else{@()};$serviceMap=@{};foreach($row in $serviceRows){$serviceMap[[string]$row.Adresă]=$row}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($address in @($addresses|Sort-Object{ConvertTo-PCMTopologyIPv4Number $_})){
        $ping=@($pingRows|Where-Object Adresă -eq $address|Select-Object -First 1)[0];$neighbor=@($neighbors|Where-Object IPAddress -eq $address|Select-Object -First 1)[0];$nb=$netbiosMap[$address];$ssdp=@($ssdpRows|Where-Object Adresă -eq $address);$services=$serviceMap[$address];$sources=New-Object 'System.Collections.Generic.List[string]'
        if($ping){$sources.Add('Ping sweep')|Out-Null};if($neighbor){$sources.Add('ARP / Neighbor')|Out-Null};if($dnsMap.ContainsKey($address)){$sources.Add('Reverse DNS')|Out-Null};if($nb){$sources.Add('NetBIOS NBSTAT')|Out-Null};if($ssdp.Count){$sources.Add('UPnP / SSDP')|Out-Null};if($services){$sources.Add('Servicii TCP limitate')|Out-Null}
        $friendly=@($ssdp.Nume|Where-Object{$_}|Select-Object -Unique)-join ', ';$manufacturer=@($ssdp.Producător|Where-Object{$_}|Select-Object -Unique)-join ', ';$model=@($ssdp|ForEach-Object{@($_.Model,$_.NumărModel|Where-Object{$_})-join ' '}|Where-Object{$_}|Select-Object -Unique)-join ', '
        $rows.Add([pscustomobject][ordered]@{Adresă=[string]$address;MAC=if($neighbor){[string]$neighbor.LinkLayerAddress}elseif($nb){[string]$nb.MAC}else{''};NumeDNS=if($dnsMap.ContainsKey($address)){[string]$dnsMap[$address]}else{''};NumeNetBIOS=if($nb){[string]$nb.Nume}else{''};NumePrietenos=$friendly;Producător=$manufacturer;Model=$model;Descriere=@($ssdp.Descriere|Where-Object{$_}|Select-Object -Unique)-join ', ';TipDispozitiv=@($ssdp.TipDispozitiv|Where-Object{$_}|Select-Object -Unique)-join ', ';TipSSDP=@($ssdp.Tip|Where-Object{$_}|Select-Object -Unique)-join ', ';ServerSSDP=@($ssdp.Server|Where-Object{$_}|Select-Object -Unique)-join ', ';LocațieSSDP=@($ssdp.Locație|Where-Object{$_}|Select-Object -Unique)-join ', ';USN=@($ssdp.USN|Where-Object{$_}|Select-Object -Unique)-join ', ';PorturiTCP=if($services){@($services.Porturi)-join ', '}else{''};ServiciiTCP=if($services){@($services.Servicii)-join '; '}else{''};RolProbabil=if($services){[string]$services.RolProbabil}else{''};IdentitateHTTP=if($services){@($services.IdentitateHTTP)-join '; '}else{''};PingMs=if($ping){$ping.TimpMs}else{$null};TTL=if($ping){$ping.TTL}else{$null};StareVecin=if($neighbor){[string]$neighbor.State}else{''};Interfață=if($neighbor){[string]$neighbor.InterfaceAlias}elseif($ping){[string]$ping.Interfață}else{''};Surse=$sources.ToArray()})|Out-Null
    }
    return $rows.ToArray()
}

function Get-PCMTopologyDeviceIdentity {
    param([Parameter(Mandatory=$true)]$Node)
    $attributes=@($Node.Atribute);$text=(($attributes|ForEach-Object{"$($_.Câmp)=$($_.Valoare)"})+@($Node.Nume,$Node.Detalii,$Node.Adresă)-join ' ').ToLowerInvariant()
    $manufacturer=@($attributes|Where-Object{$_.Câmp -match 'Producător|Manufacturer|Mfg'}|Select-Object -ExpandProperty Valoare -First 1);$model=@($attributes|Where-Object{$_.Câmp -match '^Model|ModelName'}|Select-Object -ExpandProperty Valoare -First 1);$os=@($attributes|Where-Object{$_.Câmp -match 'Sistem probabil|Sistem de operare|SysDescr'}|Select-Object -ExpandProperty Valoare -First 1)
    $type=[string]$Node.Tip;$confidence='Posibil';$evidence='Adresă și prezență în topologie.'
    switch([string]$Node.Tip){
        'Stație'{$type='Stație Windows locală';$confidence='Confirmat';$evidence='Inventar local Windows și adaptoare active.'}
        'Gateway'{$type='Gateway / router';$confidence='Confirmat';$evidence='Rută implicită Windows.'}
        'DNS'{$type='Server DNS';$confidence='Confirmat';$evidence='Configurație DNS Windows.'}
        'Switch'{$type='Switch administrabil';$confidence='Confirmat';$evidence='Switch Inspector read-only.'}
        default{
            if($text -match 'internetgatewaydevice|wanconnectiondevice|wanipconnection|\brouter\b'){$type='Gateway / router';$confidence='Probabil';$evidence='Descriere UPnP/SSDP specifică unui gateway.'}
            elseif($text -match '9100|\bipp\b|\blpd\b|printer|imprimant|jetdirect'){$type='Imprimantă / multifuncțională';$confidence='Probabil';$evidence='Servicii, hostname sau descriere UPnP specifice imprimării.'}
            elseif($text -match '554\s+rtsp|\brtsp\b|camera|onvif|nvr|dvr'){$type='Cameră IP / NVR';$confidence='Probabil';$evidence='RTSP/ONVIF sau identificator video.'}
            elseif($text -match '5060|5061|\bsip\b|voip|phone'){$type='Telefon / gateway VoIP';$confidence='Probabil';$evidence='Servicii SIP/VoIP.'}
            elseif($text -match '8008|8009|chromecast|airplay|roku|smart.?tv|mediarenderer|mediaserver'){$type='Dispozitiv multimedia / IoT';$confidence='Probabil';$evidence='Servicii multimedia, UPnP sau hostname specific.'}
            elseif($text -match '445\s+smb|\bsmb\b|\bnas\b|synology|qnap'){$type='Server de fișiere / NAS';$confidence='Probabil';$evidence='SMB/NAS sau producător specific.'}
            elseif($text -match '3389\s+ms-wbt|microsoft windows|windows server'){$type='Stație / server Windows';$confidence='Probabil';$evidence='RDP, SMB sau identificare OS Windows.'}
            elseif($text -match 'nume pc / netbios|netbios nbstat'){$type='Stație Windows / dispozitiv SMB';$confidence='Probabil';$evidence='Nume de stație răspuns prin NetBIOS NBSTAT.'}
            elseif($text -match '22\s+ssh' -and $text -match '80\s+http|443\s+https|161\s+snmp|switch|router|access point|wireless'){$type='Echipament de rețea';$confidence='Probabil';$evidence='Management SSH/Web/SNMP și descriere de infrastructură.'}
            elseif($text -match '\bap[-_ ]|access point|wireless controller|unifi|aruba|ruckus'){$type='Access point / controller Wi-Fi';$confidence='Probabil';$evidence='Hostname, producător sau descriere wireless.'}
            elseif($text -match '1433|3306|5432|oracle|postgres|mysql|sql server'){$type='Server de baze de date';$confidence='Probabil';$evidence='Port sau serviciu de bază de date.'}
            elseif($text -match '25\s+smtp|587\s+submission|993\s+imap|exchange'){$type='Server de e-mail';$confidence='Probabil';$evidence='Servicii SMTP/IMAP/Exchange.'}
            elseif($text -match '53\s+domain|\bdns\b'){$type='Server DNS';$confidence='Probabil';$evidence='Serviciu DNS observat.'}
            elseif($text -match 'linux|ubuntu|debian|centos|red hat|freebsd'){$type='Stație / server Linux-Unix';$confidence='Probabil';$evidence='Identificare OS din scanare sau SNMP.'}
            elseif($text -match '80\s+http|443\s+https|8080|8443'){$type='Appliance / serviciu web';$confidence='Posibil';$evidence='Interfață sau serviciu web observat.'}
        }
    }
    [pscustomobject]@{Tip=$type;Producător=[string]$manufacturer;Model=[string]$model;Sistem=[string]$os;Încredere=$confidence;Dovezi=$evidence}
}

function Get-PCMTopologySnapshot {
    [CmdletBinding()]
    param([object[]]$NmapHosts=@(),[object[]]$SwitchRows=@(),[object[]]$SwitchMacTable=@(),$SnmpResult=$null,[object[]]$LocalDiscovery=@(),[string]$ToolRoot='')
    $nodes=New-Object 'System.Collections.Generic.List[object]';$links=New-Object 'System.Collections.Generic.List[object]';$findings=New-Object 'System.Collections.Generic.List[object]'
    $nodeMap=@{};$linkMap=@{};$findingKeys=@{}
    $normalizeMac={param([string]$Value)if(-not $Value){return ''};return (($Value -replace '[^0-9A-Fa-f]','').ToUpperInvariant() -replace '(.{2})(?=.)','$1-')}
    $addFinding={param($Finding)$key="$($Finding.Severitate)|$($Finding.Constatare)|$($Finding.Detalii)";if(-not $findingKeys.ContainsKey($key)){$findingKeys[$key]=$true;$findings.Add($Finding)|Out-Null}}
    $addNode={
        param($Node)
        if(-not $nodeMap.ContainsKey($Node.Id)){$nodeMap[$Node.Id]=$Node;$nodes.Add($Node)|Out-Null;return}
        $current=$nodeMap[$Node.Id];$currentMac=& $normalizeMac ([string]$current.MAC);$newMac=& $normalizeMac ([string]$Node.MAC)
        if($currentMac -and $newMac -and $currentMac -ne $newMac){
            & $addFinding ([pscustomobject]@{Severitate='Critic';Categorie='Topologie';Constatare="Conflict IP observat: $($Node.Adresă)";Detalii="Sursele au raportat MAC-uri diferite: $currentMac și $newMac.";Recomandare='Verifică DHCP, adresele statice și tabelul MAC al switch-ului.';NodeId=$Node.Id})
        }
        $allSources=@(@($current.Surse)+@($Node.Surse)|Where-Object{$_}|Select-Object -Unique);$allNotes=@(@($current.Observații)+@($Node.Observații)|Where-Object{$_}|Select-Object -Unique)
        $attributeMap=[ordered]@{};foreach($row in @($current.Atribute)+@($Node.Atribute)){if(-not $row){continue};$key="$($row.Câmp)|$($row.Valoare)|$($row.Sursă)";if(-not $attributeMap.Contains($key)){$attributeMap[$key]=$row}}
        $currentName=[string]$current.Nume;$newName=[string]$Node.Nume;$currentNameGeneric=($currentName -eq [string]$current.Adresă -or $currentName -in @('Gateway','Server DNS','Dispozitiv','Necunoscut'))
        if($Node.Încredere -gt $current.Încredere){foreach($name in @('Tip','Nume','Adresă','MAC','Stare','Sursă','Încredere','UltimaObservare','Detalii')){$value=$Node.$name;if($null-ne$value -and -not [string]::IsNullOrWhiteSpace([string]$value)){$current.$name=$value}}}
        elseif(-not $current.MAC -and $Node.MAC){$current.MAC=$Node.MAC}
        if($currentNameGeneric -and $newName -and $newName -ne [string]$Node.Adresă){$current.Nume=$newName}
        $current.Surse=$allSources;$current.Observații=$allNotes;$current.Atribute=@($attributeMap.Values)
    }
    $addLink={param($Link)$key="$($Link.DeLa)|$($Link.Către)|$($Link.Tip)";if(-not $linkMap.ContainsKey($key)){$linkMap[$key]=$true;$links.Add($Link)|Out-Null}}
    $localId='local';$localAddresses=New-Object 'System.Collections.Generic.List[string]';$gatewayIds=New-Object 'System.Collections.Generic.List[string]'
    $localAttributes=[ordered]@{'Rol topologie'='Stația locală';'Nume Windows'=$env:COMPUTERNAME}
    try{$computer=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop;$localAttributes['Producător']=$computer.Manufacturer;$localAttributes['Model']=$computer.Model;$localAttributes['Memorie RAM totală']="$([math]::Round([double]$computer.TotalPhysicalMemory/1GB,1)) GB";$localAttributes['Domeniu / Workgroup']=$computer.Domain;$localAttributes['Utilizator curent']=$computer.UserName}catch{}
    try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop;$localAttributes['Sistem de operare']="$($os.Caption) $($os.OSArchitecture)";$localAttributes['Build Windows']=$os.BuildNumber;$localAttributes['Ultima pornire']=$os.LastBootUpTime;$localAttributes['Uptime']="$([math]::Round(((Get-Date)-$os.LastBootUpTime).TotalDays,2)) zile"}catch{}
    try{$bios=Get-CimInstance Win32_BIOS -ErrorAction Stop;$localAttributes['Serie BIOS']=$bios.SerialNumber;$localAttributes['Versiune BIOS']=@($bios.SMBIOSBIOSVersion,$bios.Version|Where-Object{$_})-join ' / '}catch{}
    try{$cpu=Get-CimInstance Win32_Processor -ErrorAction Stop|Select-Object -First 1;$localAttributes['Procesor']=$cpu.Name;$localAttributes['Nuclee / procesoare logice']="$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"}catch{}
    & $addNode (New-PCMTopologyNode $localId 'Stație' $env:COMPUTERNAME '' '' 'Windows local' 100 'Stația de pe care rulează Corevia PC Toolkit.' $localAttributes 'Local')
    $configs=@();try{$configs=@(Get-NetIPConfiguration -ErrorAction Stop|Where-Object{$_.NetAdapter.Status -eq 'Up'})}catch{}
    foreach($config in $configs){
        $alias=[string]$config.InterfaceAlias;$ips=@($config.IPv4Address|Where-Object IPAddress);foreach($ipRow in $ips){$ip=[string]$ipRow.IPAddress;if(-not $localAddresses.Contains($ip)){$localAddresses.Add($ip)|Out-Null}}
        $adapterAttributes=[ordered]@{"Adaptor [$alias]"=$config.InterfaceDescription;"Index interfață [$alias]"=$config.InterfaceIndex;"Stare adaptor [$alias]"=$config.NetAdapter.Status;"Viteză legătură [$alias]"=$config.NetAdapter.LinkSpeed;"MAC [$alias]"=$config.NetAdapter.MacAddress;"IPv4 [$alias]"=@($ips|ForEach-Object{"$($_.IPAddress)/$($_.PrefixLength)"})-join ', ';"IPv6 [$alias]"=@($config.IPv6Address|Where-Object{$_.IPAddress -and $_.IPAddress -notlike 'fe80:*'}|ForEach-Object{"$($_.IPAddress)/$($_.PrefixLength)"})-join ', ';"DNS [$alias]"=@($config.DNSServer.ServerAddresses)-join ', ';"Gateway [$alias]"=@($config.IPv4DefaultGateway.NextHop)-join ', '}
        try{$ipIf=Get-NetIPInterface -InterfaceIndex $config.InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop|Select-Object -First 1;$adapterAttributes["DHCP [$alias]"]=$ipIf.Dhcp;$adapterAttributes["Metrică [$alias]"]=$ipIf.InterfaceMetric;$adapterAttributes["MTU [$alias]"]=$ipIf.NlMtu}catch{}
        & $addNode (New-PCMTopologyNode $localId 'Stație' $env:COMPUTERNAME '' ([string]$config.NetAdapter.MacAddress) 'Configurație adaptor' 100 "Adaptor activ: $alias" $adapterAttributes 'Up')
        foreach($gateway in @($config.IPv4DefaultGateway|ForEach-Object NextHop|Where-Object{$_})){
            $id="ip:$gateway";$attributes=[ordered]@{Rol='Gateway implicit';'Adaptor asociat'=$alias;'Index interfață'=$config.InterfaceIndex;'Metrică interfață'=$adapterAttributes["Metrică [$alias]"]}
            & $addNode (New-PCMTopologyNode $id 'Gateway' 'Gateway' $gateway '' 'Configurație IP' 95 "Rută implicită prin $alias" $attributes 'Configurat');if(-not $gatewayIds.Contains($id)){$gatewayIds.Add($id)|Out-Null};& $addLink (New-PCMTopologyLink $localId $id 'Rută implicită' 'Get-NetIPConfiguration' 95 $alias)
        }
        foreach($dns in @($config.DNSServer.ServerAddresses|Where-Object{$_ -match '^\d{1,3}(\.\d{1,3}){3}$'})){$id="ip:$dns";$attributes=[ordered]@{Rol='Server DNS configurat';'Adaptor asociat'=$alias}; & $addNode (New-PCMTopologyNode $id 'DNS' 'Server DNS' $dns '' 'Configurație DNS' 90 $alias $attributes 'Configurat');& $addLink (New-PCMTopologyLink $localId $id 'DNS' 'Get-NetIPConfiguration' 90 $alias)}
    }
    $nodeMap[$localId].Adresă=($localAddresses -join ', ')

    $neighbors=@();try{$neighbors=@(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop|Where-Object{$_.IPAddress -and $_.IPAddress -notlike '224.*' -and $_.IPAddress -ne '255.255.255.255' -and $_.LinkLayerAddress -and $_.LinkLayerAddress -notmatch '^(00[-:]00[-:]00|FF[-:]FF[-:]FF|01[-:]00[-:]5E)'})}catch{}
    foreach($neighbor in $neighbors){$ip=[string]$neighbor.IPAddress;$mac=& $normalizeMac ([string]$neighbor.LinkLayerAddress);$id="ip:$ip";$type=if($gatewayIds -contains $id){'Gateway'}else{'Dispozitiv'};$attributes=[ordered]@{'Stare vecin'=$neighbor.State;'Interfață'=$neighbor.InterfaceAlias;'Index interfață'=$neighbor.InterfaceIndex;'Adresă link-layer'=$mac}; & $addNode (New-PCMTopologyNode $id $type $(if($type -eq 'Gateway'){'Gateway'}else{$ip}) $ip $mac 'ARP / NDP' 72 "$($neighbor.InterfaceAlias) • $($neighbor.State)" $attributes ([string]$neighbor.State));& $addLink (New-PCMTopologyLink $localId $id 'Vecin L2' 'Get-NetNeighbor' 72 $neighbor.InterfaceAlias)}
    foreach($device in @($LocalDiscovery)){
        $address=[string]$device.Adresă;if(-not $address -or $localAddresses.Contains($address)){continue};$id="ip:$address";$mac=& $normalizeMac ([string]$device.MAC)
        $name=@([string]$device.NumePrietenos,[string]$device.NumeDNS,[string]$device.NumeNetBIOS,$address|Where-Object{$_}|Select-Object -First 1)[0]
        $sources=@($device.Surse|Where-Object{$_}|Select-Object -Unique);$sourceText=if($sources.Count){$sources -join ', '}else{'Discovery local'}
        $attributes=[ordered]@{'Nume DNS invers'=$device.NumeDNS;'Nume PC / NetBIOS'=$device.NumeNetBIOS;'Nume echipament UPnP'=$device.NumePrietenos;'Producător UPnP'=$device.Producător;'Model UPnP'=$device.Model;'Descriere echipament'=$device.Descriere;'Tip dispozitiv UPnP'=$device.TipDispozitiv;'Tip serviciu SSDP'=$device.TipSSDP;'Server / agent SSDP'=$device.ServerSSDP;'URL descriere UPnP'=$device.LocațieSSDP;'Identificator UPnP / USN'=$device.USN;'Porturi TCP observate'=$device.PorturiTCP;'Servicii TCP probabile'=$device.ServiciiTCP;'Rol sugerat de servicii'=$device.RolProbabil;'Furnizor / agent HTTP'=$device.IdentitateHTTP;'Răspuns ping (ms)'=$device.PingMs;'TTL răspuns'=$device.TTL;'Stare ARP / Neighbor'=$device.StareVecin;'Interfață discovery'=$device.Interfață;'Surse discovery'=$sourceText}
        $confidence=if($device.NumePrietenos -or $device.Producător -or $device.Model){92}elseif($device.NumeDNS -or $device.NumeNetBIOS){86}elseif($device.ServiciiTCP){82}else{76};$state=if($device.PSObject.Properties['PingMs'] -and $null-ne$device.PingMs){'Răspunde ping'}elseif($device.StareVecin){[string]$device.StareVecin}elseif($device.ServiciiTCP){'Serviciu TCP disponibil'}else{'Anunț SSDP'}
        & $addNode (New-PCMTopologyNode $id 'Dispozitiv' $name $address $mac 'Discovery local autorizat' $confidence "Surse: $sourceText" $attributes $state);& $addLink (New-PCMTopologyLink $localId $id 'Discovery local' 'Ping / DNS / NetBIOS / SSDP / servicii TCP' 80 $sourceText)
    }
    foreach($discoveredHost in @($NmapHosts)){
        $rawAddress=[string]$(if($discoveredHost.PSObject.Properties['Adrese']){$discoveredHost.Adrese}elseif($discoveredHost.PSObject.Properties['Adresă']){$discoveredHost.Adresă}elseif($discoveredHost.PSObject.Properties['Address']){$discoveredHost.Address}else{''});if(-not $rawAddress){continue}
        $address='';$mac='';if($rawAddress -match '(?i)(?:^|[,;]\s*)ipv4:(?<ip>\d{1,3}(?:\.\d{1,3}){3})'){$address=$matches.ip}elseif($rawAddress -match '(?<ip>\d{1,3}(?:\.\d{1,3}){3})'){$address=$matches.ip};if($rawAddress -match '(?i)(?:^|[,;]\s*)mac:(?<mac>[0-9a-f:\-]{11,17})'){$mac=& $normalizeMac $matches.mac};if(-not $address){continue}
        if(-not $mac -and $discoveredHost.PSObject.Properties['MAC']){$mac=& $normalizeMac ([string]$discoveredHost.MAC)}
        $name=[string]$(if($discoveredHost.PSObject.Properties['Nume'] -and $discoveredHost.Nume){$discoveredHost.Nume}else{$address});$ports=[string]$(if($discoveredHost.PSObject.Properties['PorturiDeschise']){$discoveredHost.PorturiDeschise}else{''});$osGuess=[string]$(if($discoveredHost.PSObject.Properties['SistemProbabil']){$discoveredHost.SistemProbabil}else{''});$state=[string]$(if($discoveredHost.PSObject.Properties['Stare']){$discoveredHost.Stare}else{'Detectat'})
        $manufacturer=[string]$(if($discoveredHost.PSObject.Properties['Producător']){$discoveredHost.Producător}else{''});if(-not $manufacturer -and $mac){$manufacturer=Get-PCMTopologyMacVendor -MAC $mac -ToolRoot $ToolRoot};$attributes=[ordered]@{'Stare Nmap'=$state;'Nume DNS raportat'=$name;'Adrese raportate'=$rawAddress;'Producător Nmap / OUI'=$manufacturer;'Sistem probabil'=$osGuess;'Porturi și servicii deschise'=$ports}
        & $addNode (New-PCMTopologyNode "ip:$address" 'Dispozitiv' $name $address $mac 'Nmap autorizat' 86 $(if($ports){"Porturi: $ports"}else{'Gazdă detectată; niciun port deschis listat de profil.'}) $attributes $state);& $addLink (New-PCMTopologyLink $localId "ip:$address" 'Discovery IP' 'Nmap' 82 $ports)
    }
    foreach($switch in @($SwitchRows)){$address=[string]$(if($switch.PSObject.Properties['Țintă']){$switch.Țintă}elseif($switch.PSObject.Properties['Adresă']){$switch.Adresă}else{''});if(-not $address){continue};$attributes=[ordered]@{};foreach($property in $switch.PSObject.Properties){if($null-ne$property.Value -and [string]$property.Value){$attributes[[string]$property.Name]=[string]$property.Value}};$id=if($nodeMap.ContainsKey("ip:$address")){"ip:$address"}else{"switch:$address"};& $addNode (New-PCMTopologyNode $id 'Switch' $(if($switch.PSObject.Properties['Vendor']){$switch.Vendor}else{'Switch'}) $address '' 'Switch Inspector' 96 "Porturi cu erori: $($switch.PorturiCuErori); VLAN-uri: $($switch.VLANuri)" $attributes $(if($switch.PSObject.Properties['Succes'] -and -not $switch.Succes){'Indisponibil'}else{'Inspectat'}));& $addLink (New-PCMTopologyLink $localId $id 'Management' 'Switch Inspector' 85 '')}
    foreach($macRow in @($SwitchMacTable)){if(-not $macRow){continue};$mac=& $normalizeMac ([string]$(if($macRow.PSObject.Properties['MAC']){$macRow.MAC}elseif($macRow.PSObject.Properties['AdresăMAC']){$macRow.AdresăMAC}else{''}));$port=[string]$(if($macRow.PSObject.Properties['Port']){$macRow.Port}else{''});$vlan=[string]$(if($macRow.PSObject.Properties['VLAN']){$macRow.VLAN}else{''});if(-not $mac){continue};$match=@($nodes|Where-Object{(& $normalizeMac ([string]$_.MAC)) -eq $mac}|Select-Object -First 1)[0];if($match){$switchNode=@($nodes|Where-Object Tip -eq 'Switch'|Select-Object -First 1)[0];if($switchNode){& $addLink (New-PCMTopologyLink $switchNode.Id $match.Id 'Port switch' 'Tabel MAC' 94 "Port $port • VLAN $vlan");$extra=New-PCMTopologyNode $match.Id $match.Tip $match.Nume $match.Adresă $match.MAC 'Tabel MAC switch' 94 "Port $port • VLAN $vlan" ([ordered]@{'Port switch'=$port;VLAN=$vlan}) 'Învățat pe switch';& $addNode $extra}}}
    if($SnmpResult -and $SnmpResult.PSObject.Properties['SnmpSummary']){
        $summary=$SnmpResult.SnmpSummary;$target=[string]$summary.Țintă;$address=$target;if($target -notmatch '^\d{1,3}(\.\d{1,3}){3}$'){try{$address=[string](@([Net.Dns]::GetHostAddresses($target)|Where-Object AddressFamily -eq InterNetwork|Select-Object -First 1)[0].IPAddressToString)}catch{}}
        $matchingNode=@($nodes|Where-Object{[string]$_.Adresă -eq $address}|Select-Object -First 1)[0];$id=if($matchingNode){[string]$matchingNode.Id}elseif($address -match '^\d{1,3}(\.\d{1,3}){3}$'){"ip:$address"}else{"snmp:$target"};$attributes=[ordered]@{'Țintă SNMP'=$target;'Port SNMP'=$summary.Port;'Profil SNMP'=$summary.Profil;'Nume SNMP'=$summary.Nume;'Interfețe SNMP'=$summary.Interfețe;'Componente ENTITY-MIB'=$summary.Componente;'Senzori SNMP'=$summary.Senzori;'Înregistrări PoE'=$summary.PoE;'Community salvată'='Nu'}
        foreach($row in @($SnmpResult.SnmpSystem)){if($row.Câmp -and $null-ne$row.Valoare){$attributes["SNMP $($row.Câmp)"]=[string]$row.Valoare}}
        $down=@($SnmpResult.SnmpInterfaces|Where-Object Stare -ne 'Up').Count;$errors=[uint64]0;foreach($row in @($SnmpResult.SnmpInterfaces)){$errors+=[uint64]$row.EroriIntrare+[uint64]$row.EroriIeșire+[uint64]$row.DiscardIntrare+[uint64]$row.DiscardIeșire};$attributes['Interfețe down / cu probleme']="$down / $errors contoare erori+discard"
        foreach($component in @($SnmpResult.SnmpPhysicalInventory|Select-Object -First 32)){$label=if($component.Nume){[string]$component.Nume}elseif($component.Model){[string]$component.Model}else{"index $($component.Index)"};$attributes["Componentă SNMP [$label]"]=@($component.Producător,$component.Model,$component.Descriere,$("S/N " + [string]$component.Serie),$(if($component.Firmware){"FW $($component.Firmware)"}else{''}),$(if($component.RevizieHardware){"HW $($component.RevizieHardware)"}else{''}),$(if($component.AssetId){"Asset $($component.AssetId)"}else{''})|Where-Object{$_ -and [string]$_ -notin @('S/N ')})-join ' • '}
        if(@($SnmpResult.SnmpSensors).Count){$attributes['Senzori raportați']=@($SnmpResult.SnmpSensors|Select-Object -First 12|ForEach-Object{"$($_.Senzor): $($_.Valoare)"})-join '; '}
        & $addNode (New-PCMTopologyNode $id 'Dispozitiv' $(if($summary.Nume){[string]$summary.Nume}else{$target}) $address '' 'SNMP read-only' 98 'Inventar SNMP asociat ultimei interogări din sesiune.' $attributes 'Răspunde SNMP');& $addLink (New-PCMTopologyLink $localId $id 'Management SNMP' 'SNMP v2c read-only' 96 "Port $($summary.Port)")
    }

    $ipGroups=@($nodes|Where-Object{$_.Adresă -match '^\d{1,3}(\.\d{1,3}){3}$' -and $_.MAC}|Group-Object Adresă|Where-Object{@($_.Group.MAC|Select-Object -Unique).Count -gt 1})
    foreach($group in $ipGroups){& $addFinding ([pscustomobject]@{Severitate='Critic';Categorie='Topologie';Constatare="Conflict IP observat: $($group.Name)";Detalii="MAC-uri: $((@($group.Group.MAC|Select-Object -Unique))-join ', ')";Recomandare='Verifică DHCP, adresele statice și tabelul MAC al switch-ului.';NodeId="ip:$($group.Name)"})}
    $macGroups=@($nodes|Where-Object{$_.MAC -and $_.Adresă -match '^\d{1,3}(\.\d{1,3}){3}$'}|Group-Object MAC|Where-Object{@($_.Group.Adresă|Select-Object -Unique).Count -gt 3})
    foreach($group in $macGroups){& $addFinding ([pscustomobject]@{Severitate='Avertizare';Categorie='Topologie';Constatare='Același MAC apare pentru mai multe adrese';Detalii="$($group.Name): $((@($group.Group.Adresă|Select-Object -Unique))-join ', ')";Recomandare='Poate fi proxy ARP, cluster sau anomalie; confirmă pe gateway/switch.';NodeId=''})}
    if(-not $findings.Count){& $addFinding ([pscustomobject]@{Severitate='OK';Categorie='Topologie';Constatare='Nu au fost observate conflicte directe în snapshot';Detalii='Concluzia se bazează pe datele vizibile stației.';Recomandare='Pentru bucle L2 confirmă prin STP, MAC-flap și contoarele switch-ului.';NodeId=''})}
    foreach($node in $nodes){if(-not $node.MAC){$vendor=''}else{$vendor=Get-PCMTopologyMacVendor -MAC $node.MAC -ToolRoot $ToolRoot;if($vendor){$node.Atribute+=([pscustomobject]@{Câmp='Producător MAC/OUI';Valoare=$vendor;Sursă='Bază OUI locală'})}};$identity=Get-PCMTopologyDeviceIdentity $node;$node.TipIdentificat=$identity.Tip;$node.ProducătorProbabil=$identity.Producător;$node.ModelProbabil=$identity.Model;$node.SistemProbabil=$identity.Sistem;$node.IdentificareÎncredere=$identity.Încredere;$node.IdentificareDovezi=$identity.Dovezi;if($node.Tip -eq 'Dispozitiv' -and $identity.Tip -ne 'Dispozitiv'){$node.Tip=$identity.Tip};$node.Atribute+=@([pscustomobject]@{Câmp='Tip identificat';Valoare=$identity.Tip;Sursă='Motor identificare Corevia'},[pscustomobject]@{Câmp='Încredere identificare';Valoare=$identity.Încredere;Sursă='Motor identificare Corevia'},[pscustomobject]@{Câmp='Dovezi identificare';Valoare=$identity.Dovezi;Sursă='Motor identificare Corevia'});$lines=@("Tip: $($node.Tip)","Nume: $($node.Nume)","Adresă: $($node.Adresă)","MAC: $($node.MAC)","Stare: $($node.Stare)","Încredere surse: $($node.Încredere)%","Identificare: $($node.IdentificareÎncredere)","Surse: $(@($node.Surse)-join ', ')")+@($node.Atribute|ForEach-Object{"$($_.Câmp): $($_.Valoare) [$($_.Sursă)]"})+@($node.Observații|ForEach-Object{"Observație: $_"});$node.DetaliiComplete=$lines -join [Environment]::NewLine}
    [pscustomobject][ordered]@{CapturedAt=Get-Date;ComputerName=$env:COMPUTERNAME;Nodes=$nodes.ToArray();Links=$links.ToArray();Findings=$findings.ToArray();LocalAddresses=$localAddresses.ToArray();Sources=@('Windows IP','ARP/NDP')+$(if($LocalDiscovery.Count){'Ping/DNS/NetBIOS/SSDP/servicii TCP autorizat'})+$(if($NmapHosts.Count){'Nmap'})+$(if($SwitchRows.Count){'Switch Inspector'})+$(if($SnmpResult){'SNMP'})}
}

function Compare-PCMTopologySnapshots {
    [CmdletBinding()]param($Before,$After)
    if(-not $Before -or -not $After){return @()};$rows=New-Object 'System.Collections.Generic.List[object]';$before=@{};$afterMap=@{}
    foreach($node in @($Before.Nodes)){$before[[string]$node.Id]=$node};foreach($node in @($After.Nodes)){$afterMap[[string]$node.Id]=$node}
    foreach($id in $afterMap.Keys){if(-not $before.ContainsKey($id)){$n=$afterMap[$id];$rows.Add([pscustomobject]@{Impact='Informare';Schimbare='Dispozitiv apărut';Element=$n.Nume;Înainte='Absent';Acum="$($n.Adresă) $($n.MAC)"})|Out-Null}elseif([string]$before[$id].MAC -ne [string]$afterMap[$id].MAC){$rows.Add([pscustomobject]@{Impact='Negativ';Schimbare='MAC schimbat';Element=$afterMap[$id].Adresă;Înainte=$before[$id].MAC;Acum=$afterMap[$id].MAC})|Out-Null}}
    foreach($id in $before.Keys){if(-not $afterMap.ContainsKey($id)){$n=$before[$id];$rows.Add([pscustomobject]@{Impact='Informare';Schimbare='Dispozitiv dispărut';Element=$n.Nume;Înainte="$($n.Adresă) $($n.MAC)";Acum='Absent'})|Out-Null}}
    return $rows.ToArray()
}

function Invoke-PCMTopologyDiscovery {
    [CmdletBinding()]param([object[]]$NmapHosts=@(),[object[]]$SwitchRows=@(),[object[]]$SwitchMacTable=@(),$SnmpResult=$null,$PreviousSnapshot=$null,[switch]$AuthorizedLocalDiscovery,[string]$ToolRoot='')
    $localDiscovery=if($AuthorizedLocalDiscovery){@(Invoke-PCMTopologyLocalDiscovery -ServiceFingerprint)}else{@()};$snapshot=Get-PCMTopologySnapshot -NmapHosts $NmapHosts -SwitchRows $SwitchRows -SwitchMacTable $SwitchMacTable -SnmpResult $SnmpResult -LocalDiscovery $localDiscovery -ToolRoot $ToolRoot;$changes=@(Compare-PCMTopologySnapshots -Before $PreviousSnapshot -After $snapshot);$critical=@($snapshot.Findings|Where-Object Severitate -eq 'Critic').Count;$warnings=@($snapshot.Findings|Where-Object Severitate -eq 'Avertizare').Count
    [pscustomobject]@{Success=($critical -eq 0);Summary="Hartă rețea: $(@($snapshot.Nodes).Count) noduri, $(@($snapshot.Links).Count) legături, $critical critice, $warnings avertizări.";Details="Surse: $($snapshot.Sources -join ', '). Discovery local: $(if($AuthorizedLocalDiscovery){"$($localDiscovery.Count) dispozitive corelate"}else{'oprit'}). Snapshot-ul rămâne în memorie până la export.";ExitCode=if($critical){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;TopologySummary=[pscustomobject]@{Noduri=@($snapshot.Nodes).Count;Legături=@($snapshot.Links).Count;Critice=$critical;Avertizări=$warnings;DispozitiveDiscovery=@($localDiscovery).Count;Surse=$snapshot.Sources -join ', ';Capturat=$snapshot.CapturedAt};TopologyNodes=$snapshot.Nodes;TopologyLinks=$snapshot.Links;TopologyFindings=$snapshot.Findings;TopologyChanges=$changes;TopologyDiscovery=$localDiscovery;TopologySnapshot=$snapshot}
}
