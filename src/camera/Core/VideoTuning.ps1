# ONVIF Imaging 2 + Media 1. Only editable fields with advertised ranges.
function Invoke-VideoTuning($Device,$User,$Password,$Mode,$Entry,$Selected){
    $auth=@{Address=$Device.IP;User=$User;Password=$Password}
    $media='http://www.onvif.org/ver10/media/wsdl'
    $imaging='http://www.onvif.org/ver20/imaging/wsdl'
    $schema='http://www.onvif.org/ver10/schema'
    $services=Invoke-OnvifSoap @auth -Endpoint (Get-OnvifEndpointForDevice $Device) -Action 'http://www.onvif.org/ver10/device/wsdl/GetServices' -Body '<tds:GetServices><tds:IncludeCapability>false</tds:IncludeCapability></tds:GetServices>'
    function Call-Video($ns,$op,$payload){
        $node=$services.Xml.SelectSingleNode("//*[local-name()='Service'][*[local-name()='Namespace']='$ns']/*[local-name()='XAddr']")
        if(!$node){throw "Serviciu indisponibil: $op. Deschide consola producătorului."}
        $endpoint=$node.InnerText.Trim()
        Assert-CameraEndpoint -Address $Device.IP -Endpoint $endpoint
        $body="<v:$op xmlns:v='$ns' xmlns:tt='$schema'>$payload</v:$op>"
        $response=Invoke-OnvifSoap @auth -Endpoint $endpoint -Action "$ns/$op" -Body $body
        $answer=$response.Xml.SelectSingleNode("//*[local-name()='${op}Response']")
        if(!$answer){throw "Răspuns invalid la $op."}
        return $answer
    }
    function Child-Value($Node,$Name){
        $child=$Node.SelectSingleNode("./*[local-name()='$Name']")
        if($child){return $child.InnerText.Trim()}
        return ''
    }
    $list=Call-Video $media 'GetProfiles' ''
    $profiles=@($list.SelectNodes("./*[local-name()='Profiles']"))
    if(!$profiles.Count){throw 'Nu există profiluri Media 1.'}
    if($Mode -eq 'VideoProfiles'){
        $rows=@(foreach($profile in $profiles){
            $encoder=$profile.SelectSingleNode("./*[local-name()='VideoEncoderConfiguration']")
            $video=$profile.SelectSingleNode("./*[local-name()='VideoSourceConfiguration']")
            if(!$video){continue}
            $resolution=if($encoder){$encoder.SelectSingleNode("./*[local-name()='Resolution']")}
            $rate=if($encoder){$encoder.SelectSingleNode("./*[local-name()='RateControl']")}
            [pscustomobject]@{Nume=Child-Value $profile Name;Profil=$profile.GetAttribute('token');Sursă=Child-Value $video SourceToken;Codor=if($encoder){$encoder.GetAttribute('token')}else{''};Codec=if($encoder){Child-Value $encoder Encoding}else{''};Resolution=if($resolution){"$(Child-Value $resolution Width) × $(Child-Value $resolution Height)"}else{'—'};FPS=if($rate){Child-Value $rate FrameRateLimit}else{'—'};Kbps=if($rate){Child-Value $rate BitrateLimit}else{'—'}}
        })
        return @{Message='Selectează un profil. Pentru reglaje, alege apoi Imagine ONVIF sau Flux ONVIF.';Rows=$rows}
    }
    if(!$Selected -or !$Selected.PSObject.Properties['Profil']){throw 'Selectează un profil din lista Profiluri video.'}
    $profile=$profiles|Where-Object {$_.GetAttribute('token') -ceq $Selected.Profil}|Select-Object -First 1
    if(!$profile){throw 'Profil schimbat. Recitește lista.'}
    $sourceNode=$profile.SelectSingleNode("./*[local-name()='VideoSourceConfiguration']")
    $encoder=$profile.SelectSingleNode("./*[local-name()='VideoEncoderConfiguration']")
    $source=Child-Value $sourceNode SourceToken
    $enc=if($encoder){$encoder.GetAttribute('token')}else{''}
    if($source -cne $Selected.Sursă -or $enc -cne $Selected.Codor){throw 'Configurație schimbată. Recitește profilurile.'}
    $apply=$Mode -eq 'SetVideo'
    $isImage=if($apply){$Selected.Grup -eq 'Imagine'}else{$Mode -eq 'Imaging'}
    if($isImage){
        if(!$source){throw 'Sursă video necunoscută.'}
        $token="<v:VideoSourceToken>$(ConvertTo-XmlSafeText $source)</v:VideoSourceToken>"
        $options=Call-Video $imaging GetOptions $token
        $read=Call-Video $imaging GetImagingSettings $token
        $values=$read.SelectSingleNode("./*[local-name()='ImagingSettings']")
        $fields=[ordered]@{Brightness='Luminozitate';Contrast='Contrast';ColorSaturation='Saturație';Sharpness='Claritate'}
    }else{
        if(!$enc){throw 'Codor indisponibil.'}
        $token="<v:ConfigurationToken>$(ConvertTo-XmlSafeText $enc)</v:ConfigurationToken>"
        $options=Call-Video $media GetVideoEncoderConfigurationOptions ($token+"<v:ProfileToken>$(ConvertTo-XmlSafeText $Selected.Profil)</v:ProfileToken>")
        $read=Call-Video $media GetVideoEncoderConfiguration $token
        $config=$read.SelectSingleNode("./*[local-name()='Configuration']")
        if(!$config -or $config.GetAttribute('token') -cne $enc){throw 'Identitatea codorului nu corespunde.'}
        $codec=Child-Value $config Encoding
        if($codec -notin 'H264','JPEG','MPEG4'){throw 'Codec neacceptat de Media 1. Folosește interfața nativă.'}
        $values=$config.SelectSingleNode("./*[local-name()='RateControl']")
        $fields=[ordered]@{FrameRateLimit='FPS';BitrateLimit='Kbps'}
    }
    if(!$values){throw 'Parametrii nu sunt publicați.'}
    $rows=@(foreach($key in $fields.Keys){
        $current=Child-Value $values $key
        $range=if($isImage){$options.SelectSingleNode(".//*[local-name()='ImagingOptions']/*[local-name()='$key']")}else{
            $name=if($key -eq 'FrameRateLimit'){'FrameRateRange'}else{'BitrateRange'}
            $options.SelectSingleNode(".//*[local-name()='$codec']/*[local-name()='$name']")
        }
        if(!$range -or !$current){continue}
        $min=Child-Value $range Min;$max=Child-Value $range Max
        if(!$min -or !$max -or @($current,$min,$max|Where-Object {$_ -notmatch '^-?\d+(\.\d+)?$'}).Count){continue}
        [pscustomobject]@{Parametru=$fields[$key];Acum=[double]$current;Min=[double]$min;Max=[double]$max;Grup=if($isImage){'Imagine'}else{'Flux'};Profil=$Selected.Profil;Sursă=$source;Codor=$enc;Cheie=$key}
    })
    if(!$rows.Count){throw 'Dispozitivul nu publică intervale modificabile pentru acest profil.'}
    if(!$apply){return @{Rows=$rows;Message='Selectează o valoare, apoi Modifică parametrul. Profilurile pot folosi aceeași sursă sau același codor.'}}
    $row=$rows|Where-Object Cheie -ceq $Selected.Cheie|Select-Object -First 1
    if(!$row -or $row.Acum -ne $Selected.Acum){throw 'Valoarea s-a schimbat. Recitește înainte de modificare.'}
    $entry=$Entry.Trim().Replace(',','.')
    if($entry -notmatch '^-?\d{1,8}(\.\d{1,4})?$' -or (!$isImage -and $entry.Contains('.')) -or [double]$entry -lt $row.Min -or [double]$entry -gt $row.Max){throw "Valoare în afara intervalului $($row.Min) – $($row.Max)."}
    $field=$row.Cheie
    if([double]$entry -eq $row.Acum){return @{Message='Valoare neschimbată. Nicio comandă trimisă.';Rows=$rows}}
    if($isImage){
        $null=Call-Video $imaging SetImagingSettings ($token+"<v:ImagingSettings><tt:$field>$entry</tt:$field></v:ImagingSettings><v:ForcePersistence>true</v:ForcePersistence>")
    }else{
        $values.SelectSingleNode("./*[local-name()='$field']").InnerText=$entry
        $doc=[xml]"<v:Configuration xmlns:v='$media' xmlns:tt='$schema'/>"
        foreach($attr in $config.Attributes){
            if($attr.NamespaceURI -ne 'http://www.w3.org/2000/xmlns/'){[void]$doc.DocumentElement.Attributes.Append($doc.ImportNode($attr,$true))}
        }
        foreach($child in $config.ChildNodes){[void]$doc.DocumentElement.AppendChild($doc.ImportNode($child,$true))}
        $null=Call-Video $media SetVideoEncoderConfiguration ($doc.OuterXml+'<v:ForcePersistence>true</v:ForcePersistence>')
    }
    try{
        $after=if($isImage){Call-Video $imaging GetImagingSettings $token}else{Call-Video $media GetVideoEncoderConfiguration $token}
        $check=$after.SelectSingleNode(".//*[local-name()='$field']")
        if(!$check -or [double]$check.InnerText -ne [double]$entry){throw 'Verificare nereușită.'}
    }catch{throw 'Comandă trimisă, dar rezultatul nu poate fi confirmat. Recitește înainte de a repeta.'}
    $before=$row.Acum;$row.Acum=[double]$entry
    @{Message="Confirmat pe $($Device.IP): $($row.Parametru) $before → $entry. Recitește înainte de altă modificare.";Rows=$rows}
}
