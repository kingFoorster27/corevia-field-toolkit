Set-StrictMode -Version 2.0

function ConvertTo-SubnetPrefixLength {
    param([string]$Mask)
    if(-not(Test-IPv4Value $Mask)){throw "Mască IPv4 invalidă: $Mask"}
    $binary=([Net.IPAddress]::Parse($Mask).GetAddressBytes()|ForEach-Object{[Convert]::ToString($_,2).PadLeft(8,'0')})-join''
    if($binary-notmatch'^1*0*$'){throw "Masca nu este continuă: $Mask"}
    return ($binary.ToCharArray()|Where-Object{$_-eq'1'}).Count
}

function ConvertFrom-SubnetPrefixLength {
    param([ValidateRange(0,32)][int]$PrefixLength)
    $bits=('1'*$PrefixLength).PadRight(32,'0');$parts=@();for($i=0;$i-lt4;$i++){$parts+=[Convert]::ToInt32($bits.Substring($i*8,8),2)}
    return $parts -join '.'
}

function Test-IPv4SameSubnet {
    param([string]$Address,[string]$Other,[string]$Mask)
    $a=ConvertTo-IPv4Number $Address;$b=ConvertTo-IPv4Number $Other;$m=ConvertTo-IPv4Number $Mask
    return (($a-band$m)-eq($b-band$m))
}

function Get-DeviceCapabilityMatrix {
    param([object]$Device,[string]$User='',[string]$Password='')
    $native=$Device.Producator-in@('Dahua','Hikvision');$onvif=$false;$onvifDetail='Nu a fost testat'
    if(-not[string]::IsNullOrWhiteSpace($Password)){$probe=Test-OnvifDeviceService -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password;$onvif=$probe.Authenticated;$onvifDetail=$probe.Detail}
    return [pscustomobject]@{
        Producător=$Device.Producator;IP=$Device.IP;Web=$true;MotorModern=$true;MotorLegacy=$true;ONVIF=$onvif;DetaliuONVIF=$onvifDetail
        InventarNativ=$native;RețeaNativă=$native;ProfilNativ=$native;RețeaONVIF=$onvif;SnapshotConfig=$true;BackupBinar=$false
    }
}

function Invoke-DeviceNetworkChange {
    param([object]$Device,[string]$User,[string]$Password,[string]$NewIP,[string]$Mask,[string]$Gateway,[bool]$Dhcp)
    if($Device.Producator-eq'Dahua'){Set-DahuaNetwork -CurrentIP $Device.IP -User $User -Password $Password -NewIP $NewIP -Mask $Mask -Gateway $Gateway -Dhcp $Dhcp|Out-Null;return [pscustomobject]@{Protocol='Dahua CGI';NewIP=if($Dhcp){'DHCP'}else{$NewIP};RebootNeeded=$true}}
    if($Device.Producator-eq'Hikvision'){Set-HikvisionNetwork -CurrentIP $Device.IP -User $User -Password $Password -NewIP $NewIP -Mask $Mask -Gateway $Gateway -Dhcp $Dhcp|Out-Null;return [pscustomobject]@{Protocol='Hikvision ISAPI';NewIP=if($Dhcp){'DHCP'}else{$NewIP};RebootNeeded=$true}}
    return Set-OnvifNetworkConfiguration -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password -NewIP $NewIP -Mask $Mask -Gateway $Gateway -Dhcp $Dhcp
}

function Invoke-DeviceOperationalProfile {
    param([object]$Device,[string]$User,[string]$Password,[object]$Profile,[string]$DeviceName='')
    if($Device.Producator-in@('Dahua','Hikvision')){return @(Set-CameraOperationalProfile -Device $Device -User $User -Password $Password -Profile $Profile -DeviceName $DeviceName)}
    return @(Set-OnvifOperationalProfile -Device $Device -User $User -Password $Password -Profile $Profile -DeviceName $DeviceName)
}

function New-DeviceConfigurationSnapshot {
    param([object]$Device,[string]$User='',[string]$Password='')
    $inventory=Get-CameraInventory -Device $Device -User $User -Password $Password;$onvif=$null;$errors=@()
    if(-not[string]::IsNullOrWhiteSpace($Password)){
        $information=$null;$capabilities=$null;$network=$null
        $endpoint=Get-OnvifEndpointForDevice $Device
        try{$information=Get-OnvifDeviceInformation -Address $Device.IP -Endpoint $endpoint -User $User -Password $Password}catch{$errors+="Informații: $($_.Exception.Message)"}
        if($information){
            try{$capabilities=Get-OnvifCapabilities -Address $Device.IP -Endpoint $endpoint -User $User -Password $Password}catch{$errors+="Capabilități: $($_.Exception.Message)"}
            try{$network=Get-OnvifNetworkConfiguration -Address $Device.IP -Endpoint $endpoint -User $User -Password $Password}catch{$errors+="Rețea: $($_.Exception.Message)"}
        }
        if($information-or$capabilities-or$network){$onvif=[pscustomobject]@{Information=$information;Capabilities=$capabilities;Network=$network}}
    }
    return [pscustomobject]@{SchemaVersion=2;Captured=(Get-Date).ToString('o');Device=[pscustomobject]@{Producător=$Device.Producator;IP=$Device.IP;MAC=$Device.MAC;Stare=$Device.Stare};Inventory=$inventory;ONVIF=$onvif;ONVIFError=($errors-join' | ')}
}

function Save-DeviceConfigurationSnapshot {
    param([object]$Snapshot,[string]$Root)
    $folder=Join-Path $Root 'Backups\ConfigurationSnapshots';if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)}
    $ip=([string]$Snapshot.Device.IP)-replace'[^0-9.]','_'
    $path=Join-Path $folder "Config-$($ip.Replace('.','-'))-$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N')).json"
    $json=$Snapshot|ConvertTo-Json -Depth 14 -ErrorAction Stop -WarningAction Stop
    $tmp=$path+'.tmp'
    try{
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($true))
        if([IO.File]::ReadAllText($tmp) -cne $json){throw [IO.InvalidDataException]::new()}
        [IO.File]::Move($tmp,$path)
        return $path
    }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}

function ConvertTo-CoreviaFlatMap {
    param([object]$InputObject,[string]$Prefix='')
    $map=@{}
    if($null-eq$InputObject){$map[$Prefix]='';return $map}
    foreach($property in @($InputObject.PSObject.Properties)){
        $key=if($Prefix){"$Prefix.$($property.Name)"}else{$property.Name};$value=$property.Value
        if($value-is[Array]){$map[$key]=($value|ForEach-Object{[string]$_})-join', '}
        elseif($null-ne$value-and$value-isnot[string]-and@($value.PSObject.Properties).Count-gt0-and$value-isnot[ValueType]){foreach($item in (ConvertTo-CoreviaFlatMap -InputObject $value -Prefix $key).GetEnumerator()){$map[$item.Key]=$item.Value}}
        else{$map[$key]=[string]$value}
    }
    return $map
}

function Compare-DeviceConfigurationSnapshot {
    param([object]$Before,[object]$After)
    $left=ConvertTo-CoreviaFlatMap $Before;$right=ConvertTo-CoreviaFlatMap $After;$keys=@($left.Keys+$right.Keys|Sort-Object -Unique);$changes=@()
    foreach($key in $keys){if($key-match'^(Captured|Device.Stare)$'){continue};$a=[string]$left[$key];$b=[string]$right[$key];if($a-ne$b){$changes+=[pscustomobject]@{Câmp=$key;Înainte=$a;După=$b;Stare='Modificat'}}}
    if(-not$changes.Count){$changes+=[pscustomobject]@{Câmp='—';Înainte='—';După='—';Stare='Nicio diferență detectată'}}
    return $changes
}

function Test-DeviceDeployment {
    param([object]$Device,[object]$Inventory,[string]$Mask='255.255.255.0',[string]$Gateway='')
    $rows=New-Object Collections.ArrayList
    [void]$rows.Add([pscustomobject]@{Severitate=$(if($Device.IP-in@('192.168.1.108','192.168.1.64')){'Avertizare'}else{'OK'});Verificare='Adresare implicită';Stare=$(if($Device.IP-in@('192.168.1.108','192.168.1.64')){'NECONFORM'}else{'OK'});Detaliu=$Device.IP})
    [void]$rows.Add([pscustomobject]@{Severitate=$(if($Device.HTTP-and-not$Inventory.HTTPS){'Avertizare'}else{'OK'});Verificare='Administrare HTTPS';Stare=$(if($Inventory.HTTPS){'OK'}else{'ATENȚIE'});Detaliu=$(if($Inventory.HTTPS){'Portul 443 răspunde'}else{'Administrarea HTTPS nu a fost detectată'})})
    [void]$rows.Add([pscustomobject]@{Severitate=$(if($Inventory.Autentificat){'OK'}else{'Critic'});Verificare='Inventar autentificat';Stare=$(if($Inventory.Autentificat){'OK'}else{'EȘUAT'});Detaliu=$(if($Inventory.Autentificat){"$($Inventory.Model) · $($Inventory.Firmware)"}else{$Inventory.Observații})})
    if($Gateway-and(Test-IPv4Value $Gateway)){$same=Test-IPv4SameSubnet -Address $Device.IP -Other $Gateway -Mask $Mask;[void]$rows.Add([pscustomobject]@{Severitate=$(if($same){'OK'}else{'Critic'});Verificare='Gateway în aceeași subrețea';Stare=$(if($same){'OK'}else{'EȘUAT'});Detaliu="$Gateway / $Mask"})}
    [void]$rows.Add([pscustomobject]@{Severitate=$(if($Device.RTSP){'OK'}else{'Avertizare'});Verificare='Serviciu RTSP';Stare=$(if($Device.RTSP){'OK'}else{'NEDETECTAT'});Detaliu='Port standard 554'})
    return @($rows)
}

function Compare-Network96($expected,$actual){
    if(!$actual -or !$actual.PSObject.Properties['Reported'] -or !$actual.Reported){return 'Unknown'}
    if($actual.IP -ne $expected.IP -or $actual.PrefixLength -ne $expected.Prefix -or $actual.DHCP){return 'Mismatch'}
    if(!$actual.Gateway -and $expected.Gateway){return 'Unknown'}
    if($actual.Gateway -ne $expected.Gateway){return 'Mismatch'}
    return 'Verified'
}
function Test-NetworkOwner96($expected,$observed){
    $a=([string]$expected).Replace('-',':')
    $b=([string]$observed).Replace('-',':')
    if($a -notmatch '^(?:[a-f0-9]{2}:){5}[a-f0-9]{2}$' -or $a -in '00:00:00:00:00:00','FF:FF:FF:FF:FF:FF' -or !$b){return 'Unknown'}
    if($a -ne $b){return 'Mismatch'}
    return 'Match'
}
function Wait-DeviceReachable {
    param([string]$Address,[int]$TimeoutSeconds=45,[int[]]$Ports=@(80,443,8000,37777))
    $deadline=(Get-Date).AddSeconds($TimeoutSeconds)
    do{foreach($port in $Ports){if(Test-TcpPort -Address $Address -Port $port -TimeoutMs 300){return [pscustomobject]@{Reachable=$true;Address=$Address;Port=$port;ElapsedSeconds=[Math]::Round(($TimeoutSeconds-($deadline-(Get-Date)).TotalSeconds),1)}}};Start-Sleep -Milliseconds 700}while((Get-Date)-lt$deadline)
    return [pscustomobject]@{Reachable=$false;Address=$Address;Port=0;ElapsedSeconds=$TimeoutSeconds}
}
