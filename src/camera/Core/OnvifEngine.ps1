Set-StrictMode -Version 2.0

function ConvertTo-XmlSafeText {
    param([string]$Value)
    return [Security.SecurityElement]::Escape([string]$Value)
}

function Get-OnvifEndpointForDevice {
    param([object]$Device)
    $property=$Device.PSObject.Properties['OnvifEndpoint'];if($property-and$property.Value){return [string]$property.Value};return "http://$($Device.IP)/onvif/device_service"
}

function ConvertTo-OnvifPasswordDigest {
    param([byte[]]$Nonce,[string]$Created,[string]$Password)
    $createdBytes=[Text.Encoding]::UTF8.GetBytes($Created)
    $passwordBytes=[Text.Encoding]::UTF8.GetBytes($Password)
    $buffer=New-Object byte[] ($Nonce.Length+$createdBytes.Length+$passwordBytes.Length)
    [Array]::Copy($Nonce,0,$buffer,0,$Nonce.Length)
    [Array]::Copy($createdBytes,0,$buffer,$Nonce.Length,$createdBytes.Length)
    [Array]::Copy($passwordBytes,0,$buffer,$Nonce.Length+$createdBytes.Length,$passwordBytes.Length)
    $sha1=[Security.Cryptography.SHA1]::Create()
    try{return [Convert]::ToBase64String($sha1.ComputeHash($buffer))}finally{$sha1.Dispose()}
}

function New-OnvifSecurityHeader {
    param([string]$User,[string]$Password)
    if([string]::IsNullOrWhiteSpace($User)){return ''}
    $nonce=New-Object byte[] 16
    $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
    try{$rng.GetBytes($nonce)}finally{$rng.Dispose()}
    $created=[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ',[Globalization.CultureInfo]::InvariantCulture)
    $digest=ConvertTo-OnvifPasswordDigest -Nonce $nonce -Created $created -Password $Password
    $nonce64=[Convert]::ToBase64String($nonce);$safeUser=ConvertTo-XmlSafeText $User
    return "<wsse:Security s:mustUnderstand=`"1`"><wsse:UsernameToken><wsse:Username>$safeUser</wsse:Username><wsse:Password Type=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest`">$digest</wsse:Password><wsse:Nonce EncodingType=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary`">$nonce64</wsse:Nonce><wsu:Created>$created</wsu:Created></wsse:UsernameToken></wsse:Security>"
}

function Assert-CameraEndpoint {
    param([string]$Address,[string]$Endpoint)
    $parsed=$null
    if(-not [Uri]::TryCreate($Endpoint,[UriKind]::Absolute,[ref]$parsed) -or $parsed.Host -ne $Address -or $parsed.UserInfo -or $parsed.Scheme -notin 'http','https'){
        throw 'Serviciul indicat nu aparține dispozitivului selectat.'
    }
}

function Invoke-OnvifSoap {
    param(
        [string]$Address,[string]$Action,[string]$Body,[string]$User='',[string]$Password='',
        [string]$Endpoint='',[int]$TimeoutMs=8000
    )
    if([string]::IsNullOrWhiteSpace($Endpoint)){$Endpoint="http://$Address/onvif/device_service"}
    Assert-CameraEndpoint -Address $Address -Endpoint $Endpoint
    $security=New-OnvifSecurityHeader -User $User -Password $Password
    $envelope="<?xml version=`"1.0`" encoding=`"UTF-8`"?><s:Envelope xmlns:s=`"http://www.w3.org/2003/05/soap-envelope`" xmlns:tds=`"http://www.onvif.org/ver10/device/wsdl`" xmlns:tt=`"http://www.onvif.org/ver10/schema`" xmlns:wsse=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd`" xmlns:wsu=`"http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd`"><s:Header>$security</s:Header><s:Body>$Body</s:Body></s:Envelope>"
    $request=[Net.HttpWebRequest]::Create($Endpoint);$request.Method='POST';$request.Timeout=$TimeoutMs;$request.ReadWriteTimeout=$TimeoutMs;$request.AllowAutoRedirect=$false
    $request.ContentType="application/soap+xml; charset=utf-8; action=`"$Action`"";$request.Accept='application/soap+xml, application/xml, text/xml'
    $request.UserAgent='Corevia-Camera-Configurator/2.1';$request.Credentials=New-Object Net.NetworkCredential($User,$Password);$request.PreAuthenticate=$false
    $bytes=[Text.Encoding]::UTF8.GetBytes($envelope);$request.ContentLength=$bytes.Length
    try{$stream=$request.GetRequestStream();try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Close()}
        $response=$request.GetResponse()
        try{$reader=New-Object IO.StreamReader($response.GetResponseStream());$raw=$reader.ReadToEnd()}finally{$response.Close()}
    } catch [Net.WebException] {
        $status=0;$raw='';$detail=$_.Exception.Message
        if($_.Exception.Response){try{$status=[int]$_.Exception.Response.StatusCode;$reader=New-Object IO.StreamReader($_.Exception.Response.GetResponseStream());$raw=$reader.ReadToEnd()}catch{}finally{$_.Exception.Response.Close()}}
        if($raw){try{[xml]$faultXml=$raw;$reason=$faultXml.SelectSingleNode("//*[local-name()='Reason']/*[local-name()='Text']");if(-not$reason){$reason=$faultXml.SelectSingleNode("//*[local-name()='faultstring']")};if($reason){$detail=$reason.InnerText}}catch{}}
        throw "ONVIF a răspuns cu HTTP $status. $detail"
    }
    try{[xml]$xml=$raw}catch{throw 'Răspunsul ONVIF nu este XML valid.'}
    $fault=$xml.SelectSingleNode("//*[local-name()='Fault']")
    if($fault){$reason=$fault.SelectSingleNode(".//*[local-name()='Text']");if(-not$reason){$reason=$fault.SelectSingleNode(".//*[local-name()='faultstring']")};throw "ONVIF Fault: $(if($reason){$reason.InnerText}else{'răspuns necunoscut'})"}
    return [pscustomobject]@{Xml=$xml;Raw=$raw;Endpoint=$Endpoint}
}

function Get-OnvifNodeText {
    param([xml]$Xml,[string]$LocalName,[string]$Default='')
    $node=$Xml.SelectSingleNode("//*[local-name()='$LocalName']")
    return $(if($node){$node.InnerText.Trim()}else{$Default})
}

function Get-OnvifDeviceInformation {
    param([string]$Address,[string]$User='',[string]$Password='',[string]$Endpoint='')
    $r=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetDeviceInformation' -Body '<tds:GetDeviceInformation/>' -User $User -Password $Password
    return [pscustomobject]@{
        Producător=Get-OnvifNodeText $r.Xml 'Manufacturer' 'Necunoscut';Model=Get-OnvifNodeText $r.Xml 'Model' 'Necunoscut'
        Firmware=Get-OnvifNodeText $r.Xml 'FirmwareVersion' 'Necunoscut';Serie=Get-OnvifNodeText $r.Xml 'SerialNumber' 'Necunoscut'
        HardwareId=Get-OnvifNodeText $r.Xml 'HardwareId' '';Endpoint=$r.Endpoint
    }
}

function Get-OnvifCapabilities {
    param([string]$Address,[string]$User='',[string]$Password='',[string]$Endpoint='')
    $r=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetCapabilities' -Body '<tds:GetCapabilities><tds:Category>All</tds:Category></tds:GetCapabilities>' -User $User -Password $Password
    $xaddrs=@($r.Xml.SelectNodes("//*[local-name()='XAddr']")|ForEach-Object{$_.InnerText.Trim()}|Select-Object -Unique)
    return [pscustomobject]@{Endpoint=$r.Endpoint;Services=$xaddrs;Media=[bool]@($xaddrs|Where-Object{$_-match '/media'}).Count;Events=[bool]@($xaddrs|Where-Object{$_-match '/events'}).Count;PTZ=[bool]@($xaddrs|Where-Object{$_-match '/ptz'}).Count;Imaging=[bool]@($xaddrs|Where-Object{$_-match '/imaging'}).Count}
}

function Get-OnvifNetworkConfiguration {
    param([string]$Address,[string]$User='',[string]$Password='',[string]$Endpoint='')
    $interfaces=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetNetworkInterfaces' -Body '<tds:GetNetworkInterfaces/>' -User $User -Password $Password
    # Never infer the write target from response order or a stale manual lease.
    $nodes=@($interfaces.Xml.SelectNodes("//*[local-name()='NetworkInterfaces']"))
    $candidates=@(foreach($nic in $nodes){
        $token=$nic.GetAttribute('token')
        if([string]::IsNullOrWhiteSpace($token)){continue}
        $cfg=$nic.SelectSingleNode("./*[local-name()='IPv4']/*[local-name()='Config']")
        if(!$cfg){continue}
        $flag=$cfg.SelectSingleNode("./*[local-name()='DHCP']")
        if(!$flag -or $flag.InnerText.Trim() -cnotin 'true','false','1','0'){continue}
        $dhcp=[Xml.XmlConvert]::ToBoolean($flag.InnerText.Trim())
        $source=if($dhcp){'FromDHCP'}else{'Manual'}
        foreach($row in $cfg.SelectNodes("./*[local-name()='$source']")){
            $ip=$row.SelectSingleNode("./*[local-name()='Address']")
            $bits=$row.SelectSingleNode("./*[local-name()='PrefixLength']")
            if(!$ip -or $ip.InnerText.Trim() -ne $Address -or !$bits -or $bits.InnerText.Trim() -notmatch '^(\d|[12]\d|3[0-2])$'){continue}
            [pscustomobject]@{Token=$token;DHCP=$dhcp;Prefix=[int]$bits.InnerText;Nic=$nic}
        }
    })
    if($candidates.Count -ne 1 -or @($nodes|Where-Object {$_.GetAttribute('token') -ceq $candidates[0].Token}).Count -ne 1){
        throw 'ONVIF: no unique interface for this IP / Interfața IP nu poate fi identificată univoc.'
    }
    $selected=$candidates[0]
    $enabled=$selected.Nic.SelectSingleNode("./*[local-name()='Enabled']")
    $gateway='';$dns=@();$ntp=@()
    try{$g=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetNetworkDefaultGateway' -Body '<tds:GetNetworkDefaultGateway/>' -User $User -Password $Password;$gateway=Get-OnvifNodeText $g.Xml 'IPv4Address' ''}catch{}
    try{$d=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetDNS' -Body '<tds:GetDNS/>' -User $User -Password $Password;$dns=@($d.Xml.SelectNodes("//*[local-name()='DNSManual']//*[local-name()='IPv4Address']")|ForEach-Object{$_.InnerText.Trim()})}catch{}
    try{$n=Invoke-OnvifSoap -Address $Address -Endpoint $Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/GetNTP' -Body '<tds:GetNTP/>' -User $User -Password $Password;$ntp=@($n.Xml.SelectNodes("//*[local-name()='NTPManual']//*[local-name()='IPv4Address' or local-name()='DNSname']")|ForEach-Object{$_.InnerText.Trim()})}catch{}
    return [pscustomobject]@{Reported=$true;Token=$selected.Token;Enabled=(!$enabled -or [Xml.XmlConvert]::ToBoolean($enabled.InnerText.Trim()));DHCP=$selected.DHCP;IP=$Address;PrefixLength=$selected.Prefix;Gateway=$gateway;DNS=$dns;NTP=$ntp;Endpoint=$interfaces.Endpoint}
}

function Set-OnvifNetworkConfiguration {
    param([string]$Address,[string]$User,[string]$Password,[string]$NewIP,[string]$Mask,[string]$Gateway,[bool]$Dhcp,[string]$Endpoint='')
    $current=Get-OnvifNetworkConfiguration -Address $Address -User $User -Password $Password -Endpoint $Endpoint
    if(-not$Dhcp){Assert-NetworkSettings -Address $NewIP -Mask $Mask -Gateway $Gateway}
    $prefix=if($Dhcp){24}else{ConvertTo-SubnetPrefixLength $Mask};$token=ConvertTo-XmlSafeText $current.Token
    if(-not$Dhcp-and$Gateway){$safeGateway=ConvertTo-XmlSafeText $Gateway;Invoke-OnvifSoap -Address $Address -Endpoint $current.Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/SetNetworkDefaultGateway' -Body "<tds:SetNetworkDefaultGateway><tds:IPv4Address>$safeGateway</tds:IPv4Address></tds:SetNetworkDefaultGateway>" -User $User -Password $Password|Out-Null}
    $ipv4=if($Dhcp){'<tt:Enabled>true</tt:Enabled><tt:Config><tt:DHCP>true</tt:DHCP></tt:Config>'}else{"<tt:Enabled>true</tt:Enabled><tt:Config><tt:Manual><tt:Address>$(ConvertTo-XmlSafeText $NewIP)</tt:Address><tt:PrefixLength>$prefix</tt:PrefixLength></tt:Manual><tt:DHCP>false</tt:DHCP></tt:Config>"}
    $body="<tds:SetNetworkInterfaces><tds:InterfaceToken>$token</tds:InterfaceToken><tds:NetworkInterface><tt:Enabled>true</tt:Enabled><tt:IPv4>$ipv4</tt:IPv4></tds:NetworkInterface></tds:SetNetworkInterfaces>"
    $r=Invoke-OnvifSoap -Address $Address -Endpoint $current.Endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/SetNetworkInterfaces' -Body $body -User $User -Password $Password
    return [pscustomobject]@{Protocol='ONVIF';CurrentIP=$Address;NewIP=if($Dhcp){'DHCP'}else{$NewIP};RebootNeeded=((Get-OnvifNodeText $r.Xml 'RebootNeeded' 'false')-eq'true')}
}

function Set-OnvifOperationalProfile {
    param([object]$Device,[string]$User,[string]$Password,[object]$Profile,[string]$DeviceName='')
    $results=@();$address=$Device.IP;$endpoint=Get-OnvifEndpointForDevice $Device
    if($DeviceName){try{$safe=ConvertTo-XmlSafeText $DeviceName;Invoke-OnvifSoap -Address $address -Endpoint $endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/SetHostname' -Body "<tds:SetHostname><tds:Name>$safe</tds:Name></tds:SetHostname>" -User $User -Password $Password|Out-Null;$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Aplicat';Detaliu=$DeviceName}}catch{$results+=[pscustomobject]@{Setare='Nume dispozitiv';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}}
    if($Profile.ntpServer){try{$safe=ConvertTo-XmlSafeText ([string]$Profile.ntpServer);$body="<tds:SetNTP><tds:FromDHCP>false</tds:FromDHCP><tds:NTPManual><tt:Type>DNS</tt:Type><tt:DNSname>$safe</tt:DNSname></tds:NTPManual></tds:SetNTP>";Invoke-OnvifSoap -Address $address -Endpoint $endpoint -Action 'http://www.onvif.org/ver10/device/wsdl/SetNTP' -Body $body -User $User -Password $Password|Out-Null;$results+=[pscustomobject]@{Setare='NTP';Stare='Aplicat';Detaliu=$Profile.ntpServer}}catch{$results+=[pscustomobject]@{Setare='NTP';Stare='Nesuportat/Eșuat';Detaliu=$_.Exception.Message}}}
    $results+=[pscustomobject]@{Setare='Regiune / PAL / P2P / UPnP';Stare='Consolă web';Detaliu='Nu există un comportament ONVIF uniform pentru aceste setări.'}
    return $results
}

function Test-OnvifDeviceService {
    param([string]$Address,[string]$User='',[string]$Password='',[string]$Endpoint='')
    try{$info=Get-OnvifDeviceInformation -Address $Address -Endpoint $Endpoint -User $User -Password $Password;return [pscustomobject]@{Available=$true;Authenticated=$true;Detail="$($info.Producător) $($info.Model)";Information=$info}}catch{$detail=$_.Exception.Message;$available=$detail-match'HTTP (401|403|500)|ONVIF Fault';return [pscustomobject]@{Available=$available;Authenticated=$false;Detail=$detail;Information=$null}}
}

function Get-OnvifMediaProfiles {
    param([string]$Address,[string]$User='',[string]$Password='',[string]$Endpoint='')
    $cap=Get-OnvifCapabilities -Address $Address -Endpoint $Endpoint -User $User -Password $Password
    $mediaEndpoint=$cap.Services|Where-Object{$_-match'/media'}|Select-Object -First 1
    if(-not$mediaEndpoint){throw 'Dispozitivul ONVIF nu a publicat serviciul Media.'}
    $body='<trt:GetProfiles xmlns:trt="http://www.onvif.org/ver10/media/wsdl"/>'
    $r=Invoke-OnvifSoap -Address $Address -Endpoint $mediaEndpoint -Action 'http://www.onvif.org/ver10/media/wsdl/GetProfiles' -Body $body -User $User -Password $Password
    $items=@();$index=1
    foreach($profile in @($r.Xml.SelectNodes("//*[local-name()='Profiles']"))){
        $name=$profile.SelectSingleNode("./*[local-name()='Name']");$encoder=$profile.SelectSingleNode("./*[local-name()='VideoEncoderConfiguration']");$encoding=$profile.SelectSingleNode(".//*[local-name()='Encoding']");$width=$profile.SelectSingleNode(".//*[local-name()='Resolution']/*[local-name()='Width']");$height=$profile.SelectSingleNode(".//*[local-name()='Resolution']/*[local-name()='Height']")
        $items+=[pscustomobject]@{Canal=$index;Nume=if($name){$name.InnerText}else{"Profil $index"};Token=$profile.GetAttribute('token');Encoding=if($encoding){$encoding.InnerText}else{''};Rezoluție=if($width-and$height){"$($width.InnerText)x$($height.InnerText)"}else{''};Protocol='ONVIF';MediaEndpoint=$mediaEndpoint};$index++
    }
    return $items
}

function Get-OnvifSnapshotUri {
    param([string]$Address,[string]$User,[string]$Password,[string]$Endpoint='')
    $profiles=@(Get-OnvifMediaProfiles -Address $Address -Endpoint $Endpoint -User $User -Password $Password)
    if(-not$profiles.Count){throw 'Dispozitivul ONVIF nu a returnat profiluri media.'}
    $token=ConvertTo-XmlSafeText $profiles[0].Token;$body="<trt:GetSnapshotUri xmlns:trt=`"http://www.onvif.org/ver10/media/wsdl`"><trt:ProfileToken>$token</trt:ProfileToken></trt:GetSnapshotUri>"
    $r=Invoke-OnvifSoap -Address $Address -Endpoint $profiles[0].MediaEndpoint -Action 'http://www.onvif.org/ver10/media/wsdl/GetSnapshotUri' -Body $body -User $User -Password $Password
    $uri=Get-OnvifNodeText $r.Xml 'Uri' ''
    if(-not$uri){throw 'Dispozitivul ONVIF nu a returnat URI-ul pentru snapshot.'};return $uri
}
