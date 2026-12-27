Set-StrictMode -Version 2.0

function Get-CoreviaProfiles {
    param([string]$Root)
    $path = Join-Path $Root 'Config\profiles.json'
    if (-not (Test-Path $path)) { return @() }
    return @((Get-Content -Raw -LiteralPath $path -Encoding UTF8 | ConvertFrom-Json))
}

function ConvertTo-IPv4Number {
    param([string]$Address)
    $bytes = [Net.IPAddress]::Parse($Address).GetAddressBytes()
    return ([uint64]$bytes[0] -shl 24) -bor ([uint64]$bytes[1] -shl 16) -bor ([uint64]$bytes[2] -shl 8) -bor [uint64]$bytes[3]
}

function ConvertFrom-IPv4Number {
    param([uint64]$Value)
    return '{0}.{1}.{2}.{3}' -f (($Value -shr 24) -band 255), (($Value -shr 16) -band 255), (($Value -shr 8) -band 255), ($Value -band 255)
}

function New-BatchNetworkPlan {
    param([object[]]$Devices, [string]$StartAddress, [string]$Mask, [string]$Gateway, [string]$NamePattern = 'CAM-{0:D2}')
    Assert-NetworkSettings -Address $StartAddress -Mask $Mask -Gateway $Gateway
    $start = ConvertTo-IPv4Number $StartAddress
    $items = @(); $index = 1
    if(@($Devices.IP | Sort-Object -Unique).Count -ne $Devices.Count){throw 'Adrese IP curente duplicate. Izolează echipamentele înainte de configurare.'}
    foreach ($device in @($Devices)) {
        $next = ConvertFrom-IPv4Number ($start + $index - 1)
        Assert-NetworkSettings -Address $next -Mask $Mask -Gateway $Gateway
        if($next -ne $device.IP -and $next -in $Devices.IP){throw "Adresa $next este folosită de un alt dispozitiv din selecție."}
        $items += [pscustomobject]@{
            Order = $index; Vendor = $device.Producator; CurrentIP = $device.IP; NewIP = $next
            OnvifEndpoint = if($device.PSObject.Properties['OnvifEndpoint']){$device.OnvifEndpoint}else{''}
            Mask = $Mask; Gateway = $Gateway; DeviceName = ($NamePattern -f $index); Status = 'Planificat'; Detail = ''
        }
        $index++
    }
    return $items
}

function Test-AddressConflict {
    param([string]$Address, [int]$TimeoutMs = 350)
    foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()){
        foreach($local in $nic.GetIPProperties().UnicastAddresses){if($local.Address.IPAddressToString -eq $Address){return $true}}
    }
    $ping = New-Object Net.NetworkInformation.Ping
    try {
        $reply = $ping.Send($Address, $TimeoutMs)
        if ($reply.Status -eq 'Success') { return $true }
    } catch {} finally { $ping.Dispose() }
    $neighbor = Get-NetNeighbor -IPAddress $Address -ErrorAction SilentlyContinue | Where-Object { $_.State -notin @('Unreachable','Incomplete') } | Select-Object -First 1
    return [bool]$neighbor
}

function Invoke-BatchNetworkPlan {
    param([object[]]$Plan, [string]$User, [string]$Password)
    foreach ($item in @($Plan)) {
        try {
            Assert-NetworkSettings -Address $item.NewIP -Mask $item.Mask -Gateway $item.Gateway
            if ($item.NewIP -ne $item.CurrentIP -and (Test-AddressConflict $item.NewIP)) { throw "IP-ul țintă $($item.NewIP) răspunde deja în rețea." }
            $item.Status = 'În lucru'
            $device=[pscustomobject]@{Producator=$item.Vendor;IP=$item.CurrentIP;OnvifEndpoint=$item.OnvifEndpoint}
            $result=Invoke-DeviceNetworkChange -Device $device -User $User -Password $Password -NewIP $item.NewIP -Mask $item.Mask -Gateway $item.Gateway -Dhcp $false
            $item.Status = 'Trimis'; $item.Detail = "Protocol $($result.Protocol) · se așteaptă reapariția dispozitivului."
        } catch { $item.Status = 'Eșuat'; $item.Detail = $_.Exception.Message }
    }
    return $Plan
}
