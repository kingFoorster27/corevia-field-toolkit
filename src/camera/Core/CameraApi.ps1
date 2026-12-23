Set-StrictMode -Version 2.0

function Invoke-CameraRequest {
    param(
        [ValidateSet('GET','PUT','POST')][string]$Method,
        [string]$Uri,
        [string]$User,
        [string]$Password,
        [string]$Body = '',
        [string]$ContentType = 'application/xml'
    )
    $request = [System.Net.HttpWebRequest]::Create($Uri)
    $request.Method = $Method
    $request.AllowAutoRedirect=$false
    $request.Timeout = 7000
    $request.ReadWriteTimeout = 7000
    $request.Credentials = New-Object System.Net.NetworkCredential($User, $Password)
    $request.PreAuthenticate = $false
    $request.UserAgent = 'Corevia-Camera-Configurator/3.5'
    if ($Body) {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Body)
        $request.ContentType = $ContentType
        $request.ContentLength = $bytes.Length
        $stream = $request.GetRequestStream()
        try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Close() }
    }
    try {
        $response = $request.GetResponse()
        try {
            if([int]$response.StatusCode -ge 300){throw 'Redirecționare API refuzată. Verifică protocolul în consola web.'}
            $reader = New-Object IO.StreamReader($response.GetResponseStream())
            [pscustomobject]@{ Status = [int]$response.StatusCode; Body = $reader.ReadToEnd() }
        } finally { $response.Close() }
    } catch [Net.WebException] {
        $status = 0; $detail = $_.Exception.Message
        if ($_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
            try { $reader = New-Object IO.StreamReader($_.Exception.Response.GetResponseStream()); $detail = $reader.ReadToEnd() } catch {}
            $_.Exception.Response.Close()
        }
        throw "Camera a răspuns cu HTTP $status. $detail"
    }
}

function Test-IPv4Value {
    param([string]$Value)
    $parsed = $null
    return [Net.IPAddress]::TryParse($Value, [ref]$parsed) -and $parsed.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork -and $parsed.ToString() -ceq $Value
}

function Assert-NetworkSettings {
    param([string]$Address, [string]$Mask, [string]$Gateway)
    foreach ($entry in @(@('IP', $Address), @('mască', $Mask), @('gateway', $Gateway))) {
        if (-not (Test-IPv4Value $entry[1])) { throw "Valoare IPv4 invalidă pentru $($entry[0]): $($entry[1])" }
    }
    if ($Address -eq $Gateway) { throw 'IP-ul și gateway-ul trebuie să fie diferite.' }
    $m=[Net.IPAddress]::Parse($Mask).GetAddressBytes()
    $bits=($m|ForEach-Object{[Convert]::ToString($_,2).PadLeft(8,'0')})-join ''
    if($bits -notmatch '^1{1,30}0{2,31}$'){throw "Mască nevalidă pentru o rețea locală: $Mask"}
    $a=[Net.IPAddress]::Parse($Address).GetAddressBytes()
    foreach($ip in @($Address,$Gateway)){
        $octets=[Net.IPAddress]::Parse($ip).GetAddressBytes()
        if($octets[0] -in 0,127 -or $octets[0] -ge 224){throw "Adresa nu este unicast: $ip"}
        $network=$true
        $broadcast=$true
        for($i=0;$i -lt 4;$i++){
            if(($a[$i] -band $m[$i]) -ne ($octets[$i] -band $m[$i])){throw 'Gateway-ul trebuie să fie în aceeași subrețea cu adresa IP.'}
            $hostBits=255 -bxor $m[$i]
            $part=$octets[$i] -band $hostBits
            if($part -ne 0){$network=$false}
            if($part -ne $hostBits){$broadcast=$false}
        }
        if($network -or $broadcast){throw "Adresă de rețea sau broadcast: $ip"}
    }
}

function Set-DahuaNetwork {
    param([string]$CurrentIP, [string]$User, [string]$Password, [string]$NewIP, [string]$Mask, [string]$Gateway, [bool]$Dhcp)
    if(-not $Dhcp){Assert-NetworkSettings -Address $NewIP -Mask $Mask -Gateway $Gateway}
    $pairs = if ($Dhcp) {
        @('Network.eth0.DhcpEnable=true')
    } else {
        @('Network.eth0.DhcpEnable=false', "Network.eth0.IPAddress=$NewIP", "Network.eth0.SubnetMask=$Mask", "Network.eth0.DefaultGateway=$Gateway")
    }
    $uri = "http://$CurrentIP/cgi-bin/configManager.cgi?action=setConfig&" + ($pairs -join '&')
    $result = Invoke-CameraRequest -Method GET -Uri $uri -User $User -Password $Password
    if ($result.Body -notmatch '(?i)OK|true') { throw "Dahua nu a confirmat modificarea: $($result.Body)" }
    return $result
}

function Set-HikvisionNetwork {
    param([string]$CurrentIP, [string]$User, [string]$Password, [string]$NewIP, [string]$Mask, [string]$Gateway, [bool]$Dhcp)
    if(-not $Dhcp){Assert-NetworkSettings -Address $NewIP -Mask $Mask -Gateway $Gateway}
    $list = Invoke-CameraRequest -Method GET -Uri "http://$CurrentIP/ISAPI/System/Network/interfaces" -User $User -Password $Password
    [xml]$xml = $list.Body
    $node = $xml.SelectSingleNode("//*[local-name()='NetworkInterface']")
    if (-not $node) { throw 'Camera Hikvision nu a returnat nicio interfață de rețea.' }
    $idNode = $node.SelectSingleNode("./*[local-name()='id']")
    $id = $idNode.InnerText
    $ipNode = $node.SelectSingleNode(".//*[local-name()='IPAddress']")
    $modeNode = $ipNode.SelectSingleNode("./*[local-name()='addressingType']")
    $addrNode = $ipNode.SelectSingleNode("./*[local-name()='ipAddress']")
    $maskNode = $ipNode.SelectSingleNode("./*[local-name()='subnetMask']")
    $gatewayNode = $ipNode.SelectSingleNode("./*[local-name()='DefaultGateway']/*[local-name()='ipAddress']")
    if(-not $modeNode -or (-not $Dhcp -and (-not $addrNode -or -not $maskNode -or -not $gatewayNode))){throw 'Interfața nu include toate câmpurile necesare. Folosește consola web.'}
    if ($modeNode) { $modeNode.InnerText = if ($Dhcp) { 'dynamic' } else { 'static' } }
    if (-not $Dhcp) {
        if ($addrNode) { $addrNode.InnerText = $NewIP }
        if ($maskNode) { $maskNode.InnerText = $Mask }
        if ($gatewayNode) { $gatewayNode.InnerText = $Gateway }
    }
    Invoke-CameraRequest -Method PUT -Uri "http://$CurrentIP/ISAPI/System/Network/interfaces/$id" -User $User -Password $Password -Body $node.OuterXml
}

function Set-CameraOperationalProfile {
    param([object]$Device,[string]$User,[string]$Password,[object]$Profile,[string]$DeviceName='')
    $results=@()
    if($Device.Producator -eq 'Dahua'){
        if($DeviceName){
            try{$encoded=[Uri]::EscapeDataString($DeviceName);Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/cgi-bin/configManager.cgi?action=setConfig&General.MachineName=$encoded" -User $User -Password $Password|Out-Null;$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Aplicat';Detaliu=$DeviceName}}catch{$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}
        }
        try{$ntp=[Uri]::EscapeDataString([string]$Profile.ntpServer);$uri="http://$($Device.IP)/cgi-bin/configManager.cgi?action=setConfig&NTP.Enable=true&NTP.Address=$ntp&NTP.Port=123";Invoke-CameraRequest -Method GET -Uri $uri -User $User -Password $Password|Out-Null;$results+=[pscustomobject]@{Setare='NTP';Stare='Aplicat';Detaliu=$Profile.ntpServer}}catch{$results+=[pscustomobject]@{Setare='NTP';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}
        foreach($setting in @(@('UPnP','UPnP.Enable=false'),@('P2P','Easy4ip.Enable=false'))){
            $desired=if($setting[0]-eq'UPnP'){$Profile.disableUPnP}else{$Profile.disableP2P};if(-not$desired){continue}
            try{Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/cgi-bin/configManager.cgi?action=setConfig&$($setting[1])" -User $User -Password $Password|Out-Null;$results+=[pscustomobject]@{Setare=$setting[0];Stare='Dezactivat';Detaliu='Conform profilului'}}catch{$results+=[pscustomobject]@{Setare=$setting[0];Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}
        }
    }elseif($Device.Producator -eq 'Hikvision'){
        if($DeviceName){
            try{$info=Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/ISAPI/System/deviceInfo" -User $User -Password $Password;[xml]$xml=$info.Body;$node=$xml.SelectSingleNode("//*[local-name()='deviceName']");if(-not$node){throw 'Firmware-ul nu a returnat deviceName.'};$node.InnerText=$DeviceName;Invoke-CameraRequest -Method PUT -Uri "http://$($Device.IP)/ISAPI/System/deviceInfo" -User $User -Password $Password -Body $xml.OuterXml|Out-Null;$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Aplicat';Detaliu=$DeviceName}}catch{$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}
        }
        try{
            $server=Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/ISAPI/System/time/ntpServers/1" -User $User -Password $Password;[xml]$ntpXml=$server.Body;$hostNode=$ntpXml.SelectSingleNode("//*[local-name()='hostName']");if(-not$hostNode){$hostNode=$ntpXml.SelectSingleNode("//*[local-name()='ipAddress']")};if(-not$hostNode){throw 'Firmware-ul nu a returnat serverul NTP.'};$hostNode.InnerText=[string]$Profile.ntpServer;Invoke-CameraRequest -Method PUT -Uri "http://$($Device.IP)/ISAPI/System/time/ntpServers/1" -User $User -Password $Password -Body $ntpXml.OuterXml|Out-Null;$results+=[pscustomobject]@{Setare='NTP';Stare='Aplicat';Detaliu=$Profile.ntpServer}
        }catch{$results+=[pscustomobject]@{Setare='NTP';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}
        $results+=[pscustomobject]@{Setare='P2P / UPnP';Stare='Verificare manuală';Detaliu='ISAPI diferă între generațiile de firmware.'}
    }else{throw 'Profilurile operaționale sunt disponibile pentru Dahua și Hikvision.'}
    $results+=[pscustomobject]@{Setare='Regiune / PAL / fus orar';Stare='Asistent firmware';Detaliu='Se configurează în consola web pentru compatibilitate între generații.'}
    return $results
}
