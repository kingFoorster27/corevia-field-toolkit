function Get-CoreviaSubnet([string]$InputText){
    if($InputText.Trim() -notmatch '^(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})/([0-9]{1,2})$'){throw 'CIDR'}
    $prefix=[int]$Matches[2]
    if($prefix -gt 32){throw 'Prefix'}
    $address=[int64]0
    foreach($part in $Matches[1].Split('.')){
        if([int]$part -gt 255 -or $part -match '^0\d'){throw 'IPv4'}
        $address=$address*256+[int]$part
    }
    function Format-Octets([long]$number){(@(24,16,8,0|ForEach-Object {($number -shr $_) -band 255}) -join '.')}
    $size=[long][math]::Pow(2,32-$prefix)
    $start=$address-($address%$size)
    $end=$start+$size-1
    $offset=[int]($prefix -lt 31)
    $broadcast=if($offset){Format-Octets $end}else{'—'}
    "Rețea: $(Format-Octets $start)/$prefix    •    Mască: $(Format-Octets (4294967296L-$size))`nInterval: $(Format-Octets ($start+$offset)) – $(Format-Octets ($end-$offset))    •    Adrese: $($size-2*$offset)`nBroadcast: $broadcast"
}

function Get-CoreviaInterfaces {
    foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
        if($nic.NetworkInterfaceType -eq 'Loopback'){continue}
        $ips=$nic.GetIPProperties()
        [pscustomobject][ordered]@{
            Adaptor=$nic.Name
            Stare=[string]$nic.OperationalStatus
            IPv4=(@($ips.UnicastAddresses|Where-Object {$_.Address.AddressFamily -eq 'InterNetwork'}|ForEach-Object {"$($_.Address) / $($_.IPv4Mask)"}) -join ', ')
            Gateway=(@($ips.GatewayAddresses|ForEach-Object {$_.Address.ToString()}) -join ', ')
            DNS=($ips.DnsAddresses -join ', ')
            MAC=$nic.GetPhysicalAddress().ToString()
            Id=$nic.Id
        }
    }
}

function Compare-CoreviaInterfaces($Before,$After){
    $changes=@(
        foreach($old in $Before){
            $new=$After|Where-Object Id -eq $old.Id|Select-Object -First 1
            if(!$new){"$($old.Adaptor) • deconectat";continue}
            foreach($key in 'Adaptor','Stare','IPv4','Gateway','DNS','MAC'){
                if($old.$key -ne $new.$key){"$($old.Adaptor) • $key : $($old.$key) → $($new.$key)"}
            }
        }
        foreach($new in $After){if($new.Id -notin $Before.Id){"$($new.Adaptor) • nou"}}
    )
    if(!$changes.Count){return 'Configurație neschimbată.'}
    $changes -join [Environment]::NewLine
}
function Save-CoreviaView($Window,$Path){
    $root=$Window.Content
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$root.ActualWidth,[int]$root.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($root)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream=[IO.File]::Open($Path,[IO.FileMode]::Create)
    try{$encoder.Save($stream)}finally{$stream.Dispose()}
}
