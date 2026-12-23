Set-StrictMode -Version 2.0

function Get-CameraInventory {
    param([object]$Device, [string]$User = '', [string]$Password = '')
    $result = [ordered]@{
        Producător=$Device.Producator; IP=$Device.IP; MAC=$Device.MAC; Stare=$Device.Stare
        Model='Necunoscut'; Serie='Necunoscut'; Firmware='Necunoscut'; HTTP=$Device.HTTP; HTTPS=$false
        RTSP=$Device.RTSP; PortVendor=$Device.PortVendor; Autentificat=$false; Tip='Cameră / recorder'; ProtocolInventar='Detectare'; ONVIF=$false; Observații=''
    }
    if($Device.PSObject.Properties['HTTPS']){$result.HTTPS=[bool]$Device.HTTPS}
    if($Device.PSObject.Properties['TipDetectat']){$result.Tip=$Device.TipDetectat}
    if($Device.PSObject.Properties['Model'] -and $Device.Model){$result.Model=$Device.Model}
    if ([string]::IsNullOrWhiteSpace($Password)) { return [pscustomobject]$result }
    try {
        $result.Model='Necunoscut'
        if ($Device.Producator -eq 'Dahua') {
            $response = Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/cgi-bin/magicBox.cgi?action=getSystemInfo" -User $User -Password $Password
            foreach ($line in @($response.Body -split "`n")) {
                if ($line -match '^deviceType=(.+)') { $result.Model=$Matches[1].Trim() }
                elseif ($line -match '^serialNumber=(.+)') { $result.Serie=$Matches[1].Trim() }
                elseif ($line -match '^softwareVersion=(.+)') { $result.Firmware=$Matches[1].Trim() }
            }
            $result.ProtocolInventar='Dahua CGI'
        } elseif ($Device.Producator -eq 'Hikvision') {
            $response = Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/ISAPI/System/deviceInfo" -User $User -Password $Password
            [xml]$xml=$response.Body
            $model=$xml.SelectSingleNode("//*[local-name()='model']"); if($model){$result.Model=$model.InnerText}
            $serial=$xml.SelectSingleNode("//*[local-name()='serialNumber']"); if($serial){$result.Serie=$serial.InnerText}
            $firmware=$xml.SelectSingleNode("//*[local-name()='firmwareVersion']"); if($firmware){$result.Firmware=$firmware.InnerText}
            $type=$xml.SelectSingleNode("//*[local-name()='deviceType']"); if($type){$result.Tip=$type.InnerText}
            $result.ProtocolInventar='Hikvision ISAPI'
        } else { throw 'Nu există adaptor nativ pentru acest producător; încerc ONVIF.' }
        if(($result.Model -eq 'Necunoscut' -or -not $result.Model) -and ($result.Serie -eq 'Necunoscut' -or -not $result.Serie)){throw 'Răspunsul nu conține modelul sau seria dispozitivului.'}
        $result.Autentificat=$true
    } catch { $result.Observații=$_.Exception.Message }
    if(-not$result.Autentificat-and-not[string]::IsNullOrWhiteSpace($Password)){
        try{
            $info=Get-OnvifDeviceInformation -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password
            if(( -not $info.Model -or $info.Model -eq 'Necunoscut') -and ( -not $info.Serie -or $info.Serie -eq 'Necunoscut')){throw 'ONVIF nu a returnat identificatori.'}
            $result.Producător=$info.Producător;$result.Model=$info.Model;$result.Serie=$info.Serie;$result.Firmware=$info.Firmware;$result.Autentificat=$true;$result.ONVIF=$true;$result.ProtocolInventar='ONVIF';$result.Observații=''
        }catch{if(-not$result.Observații){$result.Observații=$_.Exception.Message}else{$result.Observații+=" | ONVIF: $($_.Exception.Message)"}}
    }
    return [pscustomobject]$result
}

function Get-DeviceSecurityAudit {
    param([object]$Inventory)
    $findings=@()
    if ($Inventory.IP -in @('192.168.1.108','192.168.1.64')) { $findings += 'Dispozitivul folosește adresa IP implicită a producătorului.' }
    if ($Inventory.HTTP -and -not $Inventory.HTTPS) { $findings += 'Administrarea este disponibilă prin HTTP fără HTTPS detectat.' }
    if (-not $Inventory.Autentificat) { $findings += 'Inventarul autentificat și versiunea firmware nu au putut fi verificate.' }
    if ($Inventory.RTSP) { $findings += 'Serviciul RTSP este expus în segmentul local; limitați accesul prin VLAN/firewall.' }
    if (-not $findings.Count) { $findings += 'Nu au fost detectate avertizări de bază.' }
    return $findings
}

function Get-RecorderChannels {
    param([object]$Device, [string]$User, [string]$Password)
    $channels=@();$nativeError=''
    try{
        if ($Device.Producator -eq 'Hikvision') {
            $response=Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/ISAPI/ContentMgmt/InputProxy/channels" -User $User -Password $Password;[xml]$xml=$response.Body
            foreach($node in @($xml.SelectNodes("//*[local-name()='InputProxyChannel']"))){$id=$node.SelectSingleNode("./*[local-name()='id']");$name=$node.SelectSingleNode("./*[local-name()='name']");$addr=$node.SelectSingleNode(".//*[local-name()='ipAddress']");$enabled=$node.SelectSingleNode(".//*[local-name()='enabled']");$channels+=[pscustomobject]@{Canal=if($id){$id.InnerText}else{'?'};Nume=if($name){$name.InnerText}else{''};IP=if($addr){$addr.InnerText}else{''};Activ=if($enabled){$enabled.InnerText}else{''};Protocol='Hikvision ISAPI'}}
        } elseif ($Device.Producator -eq 'Dahua') {
            $response=Invoke-CameraRequest -Method GET -Uri "http://$($Device.IP)/cgi-bin/configManager.cgi?action=getConfig&name=ChannelTitle" -User $User -Password $Password
            foreach($line in @($response.Body -split "`n")){if($line -match 'table\.ChannelTitle\[(\d+)\]\.Name=(.*)'){$channels+=[pscustomobject]@{Canal=([int]$Matches[1]+1);Nume=$Matches[2].Trim();IP='';Activ='';Protocol='Dahua CGI'}}}
        }
    }catch{$nativeError=$_.Exception.Message}
    if(-not$channels.Count){
        try{foreach($profile in @(Get-OnvifMediaProfiles -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password)){$channels+=[pscustomobject]@{Canal=$profile.Canal;Nume=$profile.Nume;IP=$Device.IP;Activ='Da';Protocol="ONVIF · $($profile.Encoding) $($profile.Rezoluție)"}}}catch{if($nativeError){throw "$nativeError | ONVIF: $($_.Exception.Message)"}else{throw}}
    }
    return $channels
}

function Invoke-CameraBinaryRequest {
    param([string]$Uri,[string]$User,[string]$Password)
    $request=[Net.HttpWebRequest]::Create($Uri); $request.Method='GET'; $request.Timeout=8000; $request.ReadWriteTimeout=8000; $request.AllowAutoRedirect=$false
    $request.Credentials=New-Object Net.NetworkCredential($User,$Password); $request.PreAuthenticate=$false
    $response=$request.GetResponse()
    try{
        $memory=New-Object IO.MemoryStream; $stream=$response.GetResponseStream()
        $buffer=[byte[]]::new(32768)
        while(($read=$stream.Read($buffer,0,$buffer.Length)) -gt 0){
            if($memory.Length+$read -gt 8MB){throw 'Imaginea depășește 8 MiB.'}
            $memory.Write($buffer,0,$read)
        }
        return ,$memory.ToArray()
    }finally{$response.Close()}
}

function Save-CameraSnapshot {
    param([object]$Device,[string]$User,[string]$Password,[string]$OutputPath)
    $uri=if($Device.Producator-eq'Dahua'){"http://$($Device.IP)/cgi-bin/snapshot.cgi?channel=1"}elseif($Device.Producator-eq'Hikvision'){"http://$($Device.IP)/ISAPI/Streaming/channels/101/picture"}else{''}
    try{if(-not$uri){throw 'Folosește ONVIF.'};$bytes=Invoke-CameraBinaryRequest -Uri $uri -User $User -Password $Password}catch{$uri=Get-OnvifSnapshotUri -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password;Assert-CameraEndpoint -Address $Device.IP -Endpoint $uri;$bytes=Invoke-CameraBinaryRequest -Uri $uri -User $User -Password $Password}
    if($bytes.Length -lt 512){throw 'Răspunsul primit nu pare să fie o imagine validă.'}
    [IO.File]::WriteAllBytes($OutputPath,$bytes)
    return $OutputPath
}
