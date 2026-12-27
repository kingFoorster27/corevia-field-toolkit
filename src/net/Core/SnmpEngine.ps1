#requires -Version 5.1

function Join-PCMSnmpBytes {
    param([object[]]$Parts)
    $list=New-Object 'System.Collections.Generic.List[byte]';foreach($part in $Parts){if($null -eq $part){continue};foreach($value in @($part)){$list.Add([byte]$value)|Out-Null}};return ,$list.ToArray()
}

function ConvertTo-PCMSnmpBerLength {
    param([int]$Length)
    if($Length -lt 128){return ,([byte[]]@([byte]$Length))};$bytes=New-Object 'System.Collections.Generic.List[byte]';$value=$Length;while($value -gt 0){$bytes.Insert(0,[byte]($value -band 255));$value=[math]::Floor($value/256)};return ,([byte[]](@([byte](128+$bytes.Count))+$bytes.ToArray()))
}

function New-PCMSnmpTlv {
    param([byte]$Tag,[byte[]]$Value=@())
    return ,([byte[]](Join-PCMSnmpBytes @([byte[]]@($Tag),(ConvertTo-PCMSnmpBerLength $Value.Length),$Value)))
}

function ConvertTo-PCMSnmpIntegerBytes {
    param([int]$Value)
    $bytes=[BitConverter]::GetBytes($Value);[Array]::Reverse($bytes);$start=0;while($start -lt 3 -and $bytes[$start] -eq 0 -and ($bytes[$start+1] -band 128) -eq 0){$start++};$result=[byte[]]$bytes[$start..3];if(($result[0] -band 128) -ne 0){$result=[byte[]](@(0)+$result)};return ,$result
}

function ConvertTo-PCMSnmpOidBytes {
    param([Parameter(Mandatory=$true)][string]$Oid)
    $parts=@($Oid.Trim('.').Split('.')|ForEach-Object{[uint64]$_});if($parts.Count -lt 2){throw "OID invalid: $Oid"};$bytes=New-Object 'System.Collections.Generic.List[byte]';$bytes.Add([byte](40*$parts[0]+$parts[1]))|Out-Null
    foreach($number in @($parts|Select-Object -Skip 2)){$encoded=New-Object 'System.Collections.Generic.List[byte]';$encoded.Insert(0,[byte]($number -band 127));$value=[math]::Floor($number/128);while($value -gt 0){$encoded.Insert(0,[byte](128+($value -band 127)));$value=[math]::Floor($value/128)};foreach($b in $encoded){$bytes.Add($b)|Out-Null}}
    return ,$bytes.ToArray()
}

function New-PCMSnmpRequestPacket {
    param([Parameter(Mandatory=$true)][string]$Community,[Parameter(Mandatory=$true)][string[]]$Oids,[ValidateSet('Get','GetNext')][string]$Operation='Get',[int]$RequestId=(Get-Random -Minimum 10000 -Maximum 2000000000))
    $varBindBytes=New-Object 'System.Collections.Generic.List[byte]'
    foreach($oid in $Oids){$oidTlv=New-PCMSnmpTlv 0x06 (ConvertTo-PCMSnmpOidBytes $oid);$nullTlv=New-PCMSnmpTlv 0x05 ([byte[]]@());$binding=New-PCMSnmpTlv 0x30 (Join-PCMSnmpBytes @($oidTlv,$nullTlv));foreach($b in $binding){$varBindBytes.Add($b)|Out-Null}}
    $list=New-PCMSnmpTlv 0x30 $varBindBytes.ToArray();$request=New-PCMSnmpTlv 0x02 (ConvertTo-PCMSnmpIntegerBytes $RequestId);$zero=New-PCMSnmpTlv 0x02 ([byte[]]@(0));$pdu=New-PCMSnmpTlv $(if($Operation -eq 'GetNext'){0xA1}else{0xA0}) (Join-PCMSnmpBytes @($request,$zero,$zero,$list));$version=New-PCMSnmpTlv 0x02 ([byte[]]@(1));$communityBytes=[Text.Encoding]::ASCII.GetBytes($Community);$communityTlv=New-PCMSnmpTlv 0x04 $communityBytes
    return ,([byte[]](New-PCMSnmpTlv 0x30 (Join-PCMSnmpBytes @($version,$communityTlv,$pdu))))
}

function Read-PCMSnmpTlv {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes,[Parameter(Mandatory=$true)][ref]$Offset)
    if($Offset.Value -ge $Bytes.Length){throw 'Răspuns SNMP trunchiat.'};$tag=$Bytes[$Offset.Value];$Offset.Value++;$first=$Bytes[$Offset.Value];$Offset.Value++
    if(($first -band 128) -eq 0){$length=[int]$first}else{$count=$first -band 127;if($count -lt 1 -or $count -gt 4 -or $Offset.Value+$count -gt $Bytes.Length){throw 'Lungime BER invalidă.'};$length=0;for($i=0;$i -lt $count;$i++){$length=($length*256)+$Bytes[$Offset.Value];$Offset.Value++}}
    if($length -lt 0 -or $Offset.Value+$length -gt $Bytes.Length){throw 'Valoare BER în afara răspunsului.'};$value=if($length){[byte[]]$Bytes[$Offset.Value..($Offset.Value+$length-1)]}else{[byte[]]@()};$Offset.Value+=$length;[pscustomobject]@{Tag=[byte]$tag;Length=$length;Value=$value}
}

function ConvertFrom-PCMSnmpUnsignedInteger {
    param([byte[]]$Bytes)
    [uint64]$value=0;foreach($b in $Bytes){$value=($value*256)+$b};return $value
}

function ConvertFrom-PCMSnmpOidBytes {
    param([byte[]]$Bytes)
    if(-not $Bytes.Length){return ''};$parts=New-Object 'System.Collections.Generic.List[uint64]';$first=[uint64]$Bytes[0];$parts.Add([math]::Min(2,[math]::Floor($first/40)))|Out-Null;$parts.Add($first-(40*$parts[0]))|Out-Null;[uint64]$value=0
    for($i=1;$i -lt $Bytes.Length;$i++){$value=($value*128)+($Bytes[$i]-band 127);if(($Bytes[$i]-band 128) -eq 0){$parts.Add($value)|Out-Null;$value=0}}
    return ($parts -join '.')
}

function ConvertFrom-PCMSnmpValue {
    param([byte]$Tag,[byte[]]$Value)
    switch($Tag){
        0x02 {
            $number=[int64](ConvertFrom-PCMSnmpUnsignedInteger $Value)
            if($Value.Length -in 1..4 -and ($Value[0] -band 128)){$number-=[int64]1 -shl (8*$Value.Length)}
            return $number
        }
        0x04 {try{return [Text.Encoding]::UTF8.GetString($Value).Trim([char]0)}catch{return [Text.Encoding]::ASCII.GetString($Value)}}
        0x05 {return $null}
        0x06 {return ConvertFrom-PCMSnmpOidBytes $Value}
        0x40 {return ($Value -join '.')}
        0x41 {return [uint64](ConvertFrom-PCMSnmpUnsignedInteger $Value)}
        0x42 {return [uint64](ConvertFrom-PCMSnmpUnsignedInteger $Value)}
        0x43 {return [math]::Round(([double](ConvertFrom-PCMSnmpUnsignedInteger $Value))/100,2)}
        0x46 {return [uint64](ConvertFrom-PCMSnmpUnsignedInteger $Value)}
        0x80 {return 'noSuchObject'}
        0x81 {return 'noSuchInstance'}
        0x82 {return 'endOfMibView'}
        default {return [BitConverter]::ToString($Value)}
    }
}

function ConvertFrom-PCMSnmpResponse {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $offset=0;$outer=Read-PCMSnmpTlv $Bytes ([ref]$offset);if($outer.Tag -ne 0x30){throw 'Răspunsul nu este un mesaj SNMP BER.'};$cursor=0;$version=Read-PCMSnmpTlv $outer.Value ([ref]$cursor);$community=Read-PCMSnmpTlv $outer.Value ([ref]$cursor);$pdu=Read-PCMSnmpTlv $outer.Value ([ref]$cursor);if($pdu.Tag -ne 0xA2){throw "PDU SNMP neașteptat: 0x$($pdu.Tag.ToString('X2'))"}
    $pduCursor=0;$request=Read-PCMSnmpTlv $pdu.Value ([ref]$pduCursor);$error=Read-PCMSnmpTlv $pdu.Value ([ref]$pduCursor);$errorIndex=Read-PCMSnmpTlv $pdu.Value ([ref]$pduCursor);$list=Read-PCMSnmpTlv $pdu.Value ([ref]$pduCursor);$variables=New-Object 'System.Collections.Generic.List[object]';$listCursor=0
    while($listCursor -lt $list.Value.Length){$binding=Read-PCMSnmpTlv $list.Value ([ref]$listCursor);$bindingCursor=0;$oid=Read-PCMSnmpTlv $binding.Value ([ref]$bindingCursor);$value=Read-PCMSnmpTlv $binding.Value ([ref]$bindingCursor);$variables.Add([pscustomobject]@{OID=ConvertFrom-PCMSnmpOidBytes $oid.Value;Tag=('0x{0:X2}' -f $value.Tag);Value=ConvertFrom-PCMSnmpValue $value.Tag $value.Value})|Out-Null}
    [pscustomobject]@{Version=ConvertFrom-PCMSnmpUnsignedInteger $version.Value;RequestId=ConvertFrom-PCMSnmpUnsignedInteger $request.Value;ErrorStatus=ConvertFrom-PCMSnmpUnsignedInteger $error.Value;ErrorIndex=ConvertFrom-PCMSnmpUnsignedInteger $errorIndex.Value;Variables=$variables.ToArray()}
}

function Invoke-PCMSnmpRequest {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$Target,[Parameter(Mandatory=$true)][string]$Community,[Parameter(Mandatory=$true)][string[]]$Oids,[ValidateSet('Get','GetNext')][string]$Operation='Get',[int]$Port=161,[int]$TimeoutMs=1800)
    if([string]::IsNullOrWhiteSpace($Community)){throw 'Community-ul SNMP este necesar și nu va fi salvat.'};$addresses=@([Net.Dns]::GetHostAddresses($Target)|Where-Object AddressFamily -eq ([Net.Sockets.AddressFamily]::InterNetwork));if(-not $addresses.Count){throw "Ținta SNMP nu are adresă IPv4: $Target"};$packet=New-PCMSnmpRequestPacket -Community $Community -Oids $Oids -Operation $Operation;$client=New-Object Net.Sockets.UdpClient
    try{$client.Client.ReceiveTimeout=$TimeoutMs;$client.Connect($addresses[0],$Port);$null=$client.Send($packet,$packet.Length);$remote=New-Object Net.IPEndPoint([Net.IPAddress]::Any,0);$response=$client.Receive([ref]$remote);return ConvertFrom-PCMSnmpResponse $response}catch{throw "SNMP $Operation către ${Target}:$Port a eșuat: $($_.Exception.Message)"}finally{$client.Dispose()}
}

function Invoke-PCMSnmpWalk {
    [CmdletBinding()]param([string]$Target,[string]$Community,[string]$BaseOid,[int]$Port=161,[int]$TimeoutMs=1800,[int]$MaxRows=96)
    $rows=New-Object 'System.Collections.Generic.List[object]';$current=$BaseOid.Trim('.');for($i=0;$i -lt $MaxRows;$i++){$response=Invoke-PCMSnmpRequest -Target $Target -Community $Community -Oids @($current) -Operation GetNext -Port $Port -TimeoutMs $TimeoutMs;if($response.ErrorStatus -ne 0 -or -not @($response.Variables).Count){break};$variable=@($response.Variables)[0];if(-not([string]$variable.OID).StartsWith($BaseOid.Trim('.')+'.',[StringComparison]::Ordinal) -or $variable.Value -eq 'endOfMibView' -or $variable.OID -eq $current){break};$rows.Add($variable)|Out-Null;$current=$variable.OID};return $rows.ToArray()
}

function Get-PCMSnmpIndexMap {
    param([object[]]$Rows,[switch]$Pair)
    $map=@{};foreach($row in @($Rows)){if(!$row){continue};$parts=[string]$row.OID -split '\.';$index=if($Pair){$parts[-2,-1] -join '.'}else{$parts[-1]};$map[$index]=$row.Value};return $map
}

function Invoke-PCMSnmpInventory {
    [CmdletBinding()]param([Parameter(Mandatory=$true)][string]$Target,[Parameter(Mandatory=$true)][string]$Community,[int]$Port=161,[ValidateSet('System','Interfaces','Extended')][string]$Profile='Interfaces',[int]$TimeoutMs=1800)
    $started=Get-Date;$systemOids=[ordered]@{SysDescr='1.3.6.1.2.1.1.1.0';SysObjectId='1.3.6.1.2.1.1.2.0';SysUpTime='1.3.6.1.2.1.1.3.0';SysContact='1.3.6.1.2.1.1.4.0';SysName='1.3.6.1.2.1.1.5.0';SysLocation='1.3.6.1.2.1.1.6.0';IfNumber='1.3.6.1.2.1.2.1.0'};$response=Invoke-PCMSnmpRequest -Target $Target -Community $Community -Oids @($systemOids.Values) -Port $Port -TimeoutMs $TimeoutMs;if($response.ErrorStatus -ne 0){throw "Agentul SNMP a răspuns cu eroarea $($response.ErrorStatus), index $($response.ErrorIndex)."};$system=New-Object 'System.Collections.Generic.List[object]';$position=0;foreach($entry in $systemOids.GetEnumerator()){$variable=@($response.Variables)[$position];$system.Add([pscustomobject]@{Câmp=$entry.Key;Valoare=$variable.Value;OID=$entry.Value})|Out-Null;$position++}
    $interfaces=@();$sensors=@();$poe=@();$physical=@();$findings=New-Object 'System.Collections.Generic.List[object]'
    if($Profile -in @('Interfaces','Extended')){
        $walks=@{};foreach($entry in ([ordered]@{Descr='1.3.6.1.2.1.2.2.1.2';Admin='1.3.6.1.2.1.2.2.1.7';Oper='1.3.6.1.2.1.2.2.1.8';InDiscards='1.3.6.1.2.1.2.2.1.13';InErrors='1.3.6.1.2.1.2.2.1.14';OutDiscards='1.3.6.1.2.1.2.2.1.19';OutErrors='1.3.6.1.2.1.2.2.1.20';SpeedMbps='1.3.6.1.2.1.31.1.1.1.15'}).GetEnumerator()){$walks[$entry.Key]=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid $entry.Value -Port $Port -TimeoutMs $TimeoutMs)}
        $walks.Rx=@{};$walks.Tx=@{}
        if($Profile -eq 'Extended'){
            foreach($metric in 'Rx','Tx'){
                $suffix=if($metric -eq 'Rx'){6}else{10}
                try{$walks[$metric]=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid "1.3.6.1.2.1.31.1.1.1.$suffix" -Port $Port -TimeoutMs $TimeoutMs)}catch{}
            }
        }
        $indices=@($walks.Descr.Keys|Sort-Object{[int]$_});$interfaces=@(foreach($index in $indices){$row=[pscustomobject][ordered]@{Index=$index;Interfață=$walks.Descr[$index];AdminState=$walks.Admin[$index];Stare=$(switch([int]$walks.Oper[$index]){1{'Up'}2{'Down'}3{'Testing'}default{"$($walks.Oper[$index])"}});VitezăMbps=$walks.SpeedMbps[$index];RxBytes=$walks.Rx[$index];TxBytes=$walks.Tx[$index];EroriIntrare=$walks.InErrors[$index];EroriIeșire=$walks.OutErrors[$index];DiscardIntrare=[uint64]$walks.InDiscards[$index];DiscardIeșire=[uint64]$walks.OutDiscards[$index]};if(($row.EroriIntrare+$row.EroriIeșire+$row.DiscardIntrare+$row.DiscardIeșire)-gt 0){$findings.Add([pscustomobject]@{Severitate='Avertizare';Categorie='SNMP';Constatare="Contoare nenule pe $($row.Interfață)";Detalii="InErr $($row.EroriIntrare), OutErr $($row.EroriIeșire), InDiscard $($row.DiscardIntrare), OutDiscard $($row.DiscardIeșire)";Recomandare='Compară rata în timp și verifică duplexul, cablul, SFP-ul și congestia.'})|Out-Null};$row})
    }
    if($Profile -eq 'Extended'){
        try{$names=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid '1.3.6.1.2.1.47.1.1.1.1.7' -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128);$types=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid '1.3.6.1.2.1.99.1.1.1.1' -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128);$values=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid '1.3.6.1.2.1.99.1.1.1.4' -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128);$meta=@{}
            foreach($suffix in 2,3,5){
                $meta[$suffix]=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid "1.3.6.1.2.1.99.1.1.1.$suffix" -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128)
            }
            $sensors=@(foreach($index in $values.Keys){[pscustomobject]@{Index=$index;Senzor=$names[$index];Tip=$types[$index];Scale=$meta[2][$index];Precision=$meta[3][$index];Status=$meta[5][$index];Valoare=$values[$index];Sursă='ENTITY-SENSOR-MIB'}})}catch{}
        try{$admin=Get-PCMSnmpIndexMap -Pair -Rows (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid '1.3.6.1.2.1.105.1.1.1.3' -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128);$detect=Get-PCMSnmpIndexMap -Pair -Rows (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid '1.3.6.1.2.1.105.1.1.1.6' -Port $Port -TimeoutMs $TimeoutMs -MaxRows 128);$poe=@(foreach($index in $admin.Keys){[pscustomobject]@{Index=$index;Administrare=$admin[$index];Detectare=$detect[$index];Sursă='POWER-ETHERNET-MIB'}})}catch{}
        try{
            $entityMaps=@{};foreach($entry in ([ordered]@{Descriere='1.3.6.1.2.1.47.1.1.1.1.2';Nume='1.3.6.1.2.1.47.1.1.1.1.7';RevizieHardware='1.3.6.1.2.1.47.1.1.1.1.8';Firmware='1.3.6.1.2.1.47.1.1.1.1.9';Serie='1.3.6.1.2.1.47.1.1.1.1.11';Producător='1.3.6.1.2.1.47.1.1.1.1.12';Model='1.3.6.1.2.1.47.1.1.1.1.13';AssetId='1.3.6.1.2.1.47.1.1.1.1.15'}).GetEnumerator()){$entityMaps[$entry.Key]=Get-PCMSnmpIndexMap (Invoke-PCMSnmpWalk -Target $Target -Community $Community -BaseOid $entry.Value -Port $Port -TimeoutMs $TimeoutMs -MaxRows 96)}
            $indices=@($entityMaps.Values|ForEach-Object{$_.Keys}|Select-Object -Unique|Sort-Object{if($_ -match '^\d+$'){[int]$_}else{[int]::MaxValue}});$physical=@(foreach($index in $indices){$row=[pscustomobject][ordered]@{Index=$index;Nume=$entityMaps.Nume[$index];Descriere=$entityMaps.Descriere[$index];Producător=$entityMaps.Producător[$index];Model=$entityMaps.Model[$index];Serie=$entityMaps.Serie[$index];Firmware=$entityMaps.Firmware[$index];RevizieHardware=$entityMaps.RevizieHardware[$index];AssetId=$entityMaps.AssetId[$index];Sursă='ENTITY-MIB'};if(@($row.Nume,$row.Descriere,$row.Producător,$row.Model,$row.Serie,$row.Firmware|Where-Object{$_ -and [string]$_}).Count){$row}})
        }catch{}
    }
    if(-not $findings.Count){$findings.Add([pscustomobject]@{Severitate='OK';Categorie='SNMP';Constatare='Nu au fost observate contoare de eroare nenule';Detalii="Au fost citite $(@($interfaces).Count) interfețe prin SNMP read-only.";Recomandare='Păstrează un baseline și compară diferențele, nu doar valorile cumulative.'})|Out-Null}
    $name=@($system|Where-Object Câmp -eq 'SysName'|Select-Object -ExpandProperty Valoare -First 1);[pscustomobject]@{Success=$true;Summary="SNMP ${Target}: $(@($interfaces).Count) interfețe, $(@($physical).Count) componente, $(@($sensors).Count) senzori, $(@($findings|Where-Object Severitate -eq 'Avertizare').Count) avertizări.";Details='Community-ul a fost folosit numai în memorie și nu este inclus în rezultat, jurnal sau raport.';ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;SnmpSummary=[pscustomobject]@{Țintă=$Target;Port=$Port;Profil=$Profile;Nume=$name;Interfețe=@($interfaces).Count;Componente=@($physical).Count;Senzori=@($sensors).Count;PoE=@($poe).Count;DuratăSecunde=[math]::Round(((Get-Date)-$started).TotalSeconds,1);CommunitySalvată='Nu'};SnmpSystem=$system.ToArray();SnmpInterfaces=$interfaces;SnmpPhysicalInventory=$physical;SnmpSensors=$sensors;SnmpPoe=$poe;SnmpFindings=$findings.ToArray()}
}
