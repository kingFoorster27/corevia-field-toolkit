Set-StrictMode -Version 2.0

$script:AdapterCache=@()
$script:AdapterCacheTime=[datetime]::MinValue
$script:OnvifEndpointCache=@{}

function Get-CameraNetworkAdapters {
    param([switch]$Refresh)
    if(-not$Refresh -and $script:AdapterCache -and ((Get-Date)-$script:AdapterCacheTime).TotalSeconds-lt20){return @($script:AdapterCache)}
    $items = @()
    Get-NetIPConfiguration -ErrorAction SilentlyContinue | ForEach-Object {
        $cfg = $_
        $netAdapter=Get-NetAdapter -InterfaceIndex $cfg.InterfaceIndex -ErrorAction SilentlyContinue
        if($netAdapter -and -not $netAdapter.HardwareInterface){return}
        if($cfg.InterfaceAlias -match '(?i)npcap|openvpn|loopback|virtualbox|vmware|hyper-v|tunnel'){return}
        foreach ($addr in @($cfg.IPv4Address)) {
            if (-not $addr -or $addr.IPAddress -like '169.254.*' -or $addr.IPAddress -eq '127.0.0.1') { continue }
            $items += [pscustomobject]@{
                Name        = $cfg.InterfaceAlias
                Index       = $cfg.InterfaceIndex
                Address     = $addr.IPAddress
                PrefixLength = [int]$addr.PrefixLength
                Gateway     = if ($cfg.IPv4DefaultGateway) { $cfg.IPv4DefaultGateway.NextHop } else { '' }
            }
        }
    }
    $script:AdapterCache=@($items);$script:AdapterCacheTime=Get-Date
    return $items
}

function Get-CameraPortMap {
    param([string]$Address,[int]$TimeoutMs=320)
    $ports=80,443,554,8000,37777;$entries=@()
    foreach($port in $ports){$client=New-Object Net.Sockets.TcpClient;try{$task=$client.ConnectAsync($Address,$port);$entries+=[pscustomobject]@{Port=$port;Client=$client;Task=$task}}catch{$client.Close()}}
    $deadline=(Get-Date).AddMilliseconds($TimeoutMs)
    while((Get-Date)-lt$deadline -and @($entries|Where-Object{-not$_.Task.IsCompleted}).Count){Start-Sleep -Milliseconds 15}
    $map=@{};foreach($entry in $entries){$map[$entry.Port]=[bool]($entry.Task.IsCompleted-and-not$entry.Task.IsFaulted-and-not$entry.Task.IsCanceled-and$entry.Client.Connected);$entry.Client.Close()}
    return $map
}

function Test-TcpPort {
    param([string]$Address, [int]$Port, [int]$TimeoutMs = 220)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $ar = $client.BeginConnect($Address, $Port, $null, $null)
        if (-not $ar.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($ar)
        return $client.Connected
    } catch { return $false } finally { $client.Close() }
}

function Get-HttpFingerprint {
    param([string]$Address)
    try {
        $request = [System.Net.HttpWebRequest]::Create("http://$Address/")
        $request.Timeout = 900
        $request.ReadWriteTimeout = 900
        $request.AllowAutoRedirect = $false
        $request.UserAgent = 'Corevia-Camera-Configurator/2.1'
        $response = $request.GetResponse()
        try {
            $reader = New-Object System.IO.StreamReader($response.GetResponseStream())
            $text = $reader.ReadToEnd()
            return $text.Substring(0, [Math]::Min($text.Length, 120000))
        } finally { $response.Close() }
    } catch [System.Net.WebException] {
        if ($_.Exception.Response) { $_.Exception.Response.Close() }
        return ''
    } catch { return '' }
}

function Get-CameraCandidateAddresses {
    param([switch]$FullSubnet)
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($ip in @('192.168.1.108', '192.168.1.64')) { [void]$set.Add($ip) }
    foreach ($ip in @(Find-OnvifAddresses)) { [void]$set.Add($ip) }
    foreach ($ip in @(Find-HikvisionSadpAddresses)) { [void]$set.Add($ip) }
    $allowedIndexes=@(Get-CameraNetworkAdapters|ForEach-Object{$_.Index})
    Get-NetNeighbor -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $allowedIndexes -contains $_.InterfaceIndex -and $_.State -notin @('Permanent','Unreachable','Incomplete') -and $_.IPAddress -match '^\d+\.\d+\.\d+\.\d+$' -and $_.IPAddress -notmatch '^(224|239|255)\.' -and $_.IPAddress -notmatch '\.(0|255)$' } |
        ForEach-Object { [void]$set.Add($_.IPAddress) }

    if ($FullSubnet) {
        foreach ($adapter in @(Get-CameraNetworkAdapters)) {
            if ($adapter.PrefixLength -ne 24) { continue }
            $parts = $adapter.Address.Split('.')
            $base = "$($parts[0]).$($parts[1]).$($parts[2])"
            $pings = @()
            for ($i = 1; $i -le 254; $i++) {
                $ip = "$base.$i"
                $ping = New-Object System.Net.NetworkInformation.Ping
                $pings += [pscustomobject]@{ Ip = $ip; Ping = $ping; Task = $ping.SendPingAsync($ip, 300) }
            }
            [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($pings.Task), 1500) | Out-Null
            foreach ($entry in $pings) {
                try { if ($entry.Task.IsCompleted -and $entry.Task.Result.Status -eq 'Success') { [void]$set.Add($entry.Ip) } } catch {}
                $entry.Ping.Dispose()
            }
        }
    }
    return @($set)
}

function Find-OnvifAddresses {
    $addresses = New-Object 'System.Collections.Generic.HashSet[string]'
    $messageId = [Guid]::NewGuid().ToString()
    $probe = @"
<?xml version="1.0" encoding="UTF-8"?><e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope" xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" xmlns:dn="http://www.onvif.org/ver10/network/wsdl"><e:Header><w:MessageID>uuid:$messageId</w:MessageID><w:To e:mustUnderstand="true">urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To><w:Action e:mustUnderstand="true">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action></e:Header><e:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></e:Body></e:Envelope>
"@
    $bytes = [Text.Encoding]::UTF8.GetBytes($probe.Trim())
    foreach($adapter in @(Get-CameraNetworkAdapters)){
        $udp=$null
        try{
            $udp=New-Object Net.Sockets.UdpClient((New-Object Net.IPEndPoint([Net.IPAddress]::Parse($adapter.Address),0)))
            $udp.Client.ReceiveTimeout=450
            $target=New-Object Net.IPEndPoint([Net.IPAddress]::Parse('239.255.255.250'),3702)
            [void]$udp.Send($bytes,$bytes.Length,$target)
            $until=(Get-Date).AddMilliseconds(500)
            while((Get-Date)-lt $until){
                try{$remote=New-Object Net.IPEndPoint([Net.IPAddress]::Any,0);$data=$udp.Receive([ref]$remote);$text=[Text.Encoding]::UTF8.GetString($data);foreach($match in [regex]::Matches($text,'https?://(\d+\.\d+\.\d+\.\d+)[^\s<]*')){$address=$match.Groups[1].Value;[void]$addresses.Add($address);$script:OnvifEndpointCache[$address]=$match.Value-replace'&amp;','&'}}catch{break}
            }
        }catch{}finally{if($udp){$udp.Close()}}
    }
    return @($addresses)
}

function Find-HikvisionSadpAddresses {
    $addresses = New-Object 'System.Collections.Generic.HashSet[string]'
    $payload = "<?xml version=`"1.0`" encoding=`"utf-8`"?><Probe><Uuid>$([Guid]::NewGuid())</Uuid><Types>inquiry</Types></Probe>"
    $bytes=[Text.Encoding]::UTF8.GetBytes($payload)
    foreach($adapter in @(Get-CameraNetworkAdapters)){
        $udp=$null
        try{
            $udp=New-Object Net.Sockets.UdpClient((New-Object Net.IPEndPoint([Net.IPAddress]::Parse($adapter.Address),0)))
            $udp.Client.ReceiveTimeout=350
            $target=New-Object Net.IPEndPoint([Net.IPAddress]::Parse('239.255.255.250'),37020)
            [void]$udp.Send($bytes,$bytes.Length,$target)
            try{$remote=New-Object Net.IPEndPoint([Net.IPAddress]::Any,0);$data=$udp.Receive([ref]$remote);$text=[Text.Encoding]::UTF8.GetString($data);foreach($match in [regex]::Matches($text,'<IPv4Address>(\d+\.\d+\.\d+\.\d+)</IPv4Address>')){[void]$addresses.Add($match.Groups[1].Value)}}catch{}
        }catch{}finally{if($udp){$udp.Close()}}
    }
    return @($addresses)
}

function Find-NetworkCameras {
    param([switch]$FullSubnet)
    $found = @()
    foreach ($ip in @(Get-CameraCandidateAddresses -FullSubnet:$FullSubnet)) {
        $portMap=Get-CameraPortMap -Address $ip
        $p80=$portMap[80];$p443=$portMap[443];$p37777=$portMap[37777];$p8000=$portMap[8000];$p554=$portMap[554]
        if (-not ($p37777 -or $p8000 -or (($p80-or$p443) -and $p554))) { continue }

        $html = if ($p80 -and -not($p37777 -or $p8000)) { Get-HttpFingerprint -Address $ip } else { '' }
        $vendor = 'ONVIF / necunoscut'
        if ($p37777 -or $html -match '(?i)dahua|dhvideo|jsBase') { $vendor = 'Dahua' }
        elseif ($p8000 -or $html -match '(?i)hikvision|doc/page/login') { $vendor = 'Hikvision' }
        $mac = (Get-NetNeighbor -IPAddress $ip -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty LinkLayerAddress)
        $adapterName=''
        foreach($candidateAdapter in @(Get-CameraNetworkAdapters)){
            $left=(($candidateAdapter.Address -split '\.')[0..2] -join '.')
            $right=(($ip -split '\.')[0..2] -join '.')
            if($left -eq $right){$adapterName=$candidateAdapter.Name;break}
        }
        $isDefault=$ip-in@('192.168.1.108','192.168.1.64');$needsInit=$html-match'(?i)device_init|DevInit|activate|initiali[sz]e'
        $kind=if($html-match'(?i)\b(NVR|XVR|DVR|recorder)\b'){'Recorder'}elseif($html-match'(?i)camera|ipc'){'Cameră'}else{'Echipament CCTV'}
        $found += [pscustomobject]@{
            Selectat = $false
            Producator = $vendor
            IP = $ip
            MAC = if ($mac) { $mac } else { '—' }
            Stare = if ($needsInit) { 'Online · necesită inițializare' } elseif($isDefault){'Online · IP implicit · stare de verificat'}else{'Online · configurat probabil'}
            TipDetectat = $kind
            IPImplicit = $isDefault
            NecesităInițializare = $needsInit
            HTTP = $p80
            HTTPS = $p443
            RTSP = $p554
            PortVendor = if ($p37777) { 37777 } elseif ($p8000) { 8000 } else { 0 }
            Adaptor = $adapterName
            WebUrl = "$(if($p80){'http'}else{'https'})://$ip/"
            OnvifEndpoint = if($script:OnvifEndpointCache.ContainsKey($ip)){$script:OnvifEndpointCache[$ip]}else{"http://$ip/onvif/device_service"}
        }
    }
    return @($found | Sort-Object Producator, IP -Unique)
}
