# Single-device read-only adapter for RouterOS 7. No redirects, probes or credential persistence.
function Test-RouterEndpoint([string]$Device,[int]$Port){
    if($Port -lt 1 -or $Port -gt 65535 -or $Device.Length -gt 253){return $false}
    if($Device -match '^[\d.]+$'){
        if($Device -notmatch '^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){3}$'){return $false}
        $ip=$null
        if(![Net.IPAddress]::TryParse($Device,[ref]$ip)){return $false}
        $octet=$ip.GetAddressBytes()[0]
        return ($octet -gt 0 -and $octet -lt 224)
    }
    return $Device -match '^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$'
}

function Send-RouterRequest($Client,$Request){
    $Client.SendAsync($Request).GetAwaiter().GetResult()
}
function Read-RouterSnapshot([string]$Device,[int]$Port,[pscredential]$Credential,[switch]$FabricOnly,[string]$CablePort='',[switch]$PlanOnly,[switch]$RoutesOnly){
    $ErrorActionPreference='Stop'
    if(!(Test-RouterEndpoint $Device $Port)){throw 'Adresă sau port nevalid.'}
    Add-Type -AssemblyName System.Net.Http
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect=$false
    $handler.UseProxy=$false
    $handler.UseCookies=$false
    $client=[Net.Http.HttpClient]::new($handler)
    $client.Timeout=[TimeSpan]::FromSeconds(7)
    $client.MaxResponseContentBufferSize=4194304
    $warnings=[Collections.Generic.List[string]]::new()
    function Read-Ros([string]$Menu,[string]$Fields,[string]$Numbers=''){
        $url="https://$($Device):$Port/rest/$Menu"
        $request=$null;$reply=$null
        try{
            if($Numbers){
                $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post,$url)
                $params=@{numbers=$Numbers;once=''}
                if($Menu -eq 'interface/monitor-traffic'){$params=@{interface=$Numbers;once=''}}
                $payload=$params|ConvertTo-Json -Compress
                $request.Content=[Net.Http.StringContent]::new($payload,[Text.Encoding]::UTF8,'application/json')
            }else{
                $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get,"$($url)?.proplist=$Fields")
            }
            $reply=Send-RouterRequest $client $request
            if(!$reply.IsSuccessStatusCode){throw "HTTP $([int]$reply.StatusCode)"}
            $raw=$reply.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            if($raw){$raw|ConvertFrom-Json -ErrorAction Stop}
        }catch{
            if($Menu -eq 'system/routerboard' -and $_.Exception.Message -eq 'HTTP 403'){
                $warnings.Add($Menu)
                return
            }
            if($_.Exception.Message -match '^HTTP (401|403)$'){throw 'Acces refuzat. Verifică utilizatorul, parola și drepturile REST de citire.'}
            if($Menu -eq 'system/resource'){
                if($_.Exception.Message -match '^HTTP \d+$'){throw "RouterOS 7 REST: $($_.Exception.Message). Verifică serviciul www-ssl."}
                throw 'Conexiune HTTPS eșuată. Verifică adresa, portul, serviciul www-ssl și certificatul de încredere pentru adresă.'
            }
            $warnings.Add($Menu)
        }finally{
            if($reply){$reply.Dispose()}
            if($request){$request.Dispose()}
        }
    }
    try{
        $pair=[Text.Encoding]::UTF8.GetBytes($Credential.UserName+':'+$Credential.GetNetworkCredential().Password)
        try{$client.DefaultRequestHeaders.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Basic',[Convert]::ToBase64String($pair))}
        finally{[Array]::Clear($pair,0,$pair.Length)}
        $resource=@(Read-Ros 'system/resource' 'board-name,version,uptime,architecture-name,cpu,cpu-count,cpu-frequency,cpu-load,free-memory,total-memory,free-hdd-space,total-hdd-space')[0]
        if(!$resource.version){throw 'Răspuns incompatibil cu RouterOS 7 REST.'}
        if($CablePort){
            if($CablePort -notmatch '^ether[1-9]\d{0,2}$'){throw 'Folosește numele fizic etherN.'}
            $interfaces=@(Read-Ros 'interface/ethernet' 'name,default-name,running,disabled')
            $copper=@($interfaces|Where-Object {$_.'default-name' -ceq $CablePort -and $_.name -ceq $CablePort})
            if($copper.Count -ne 1 -or $copper[0].running -ne 'false' -or $copper[0].disabled -ne 'false'){throw 'Test refuzat. Este necesar un port Ethernet activat, fără link, cu numele original.'}
            $result=@(Read-Ros 'interface/ethernet/cable-test' '' $CablePort)
            if(!$result.Count -or $result[0].status -ne 'no-link' -or !$result[0].'cable-pairs'){throw 'Lipsă rezultat TDR. Verifică modelul, linkul și suportul REST.'}
            return $result[0]
        }
        if($RoutesOnly){
            $routes=@(Read-Ros 'ip/route' 'dst-address,gateway,active,distance,routing-table,disabled')
            return [pscustomobject]@{Routes=$routes;Missing=$warnings.ToArray()}
        }
        if($PlanOnly){
            return [pscustomobject]@{
                Routes=@(Read-Ros 'ip/route' 'dst-address,gateway,active,distance,routing-table,disabled,dynamic')
                Interfaces=@(Read-Ros 'interface' 'name,type,disabled,mtu')
                Addresses=@(Read-Ros 'ip/address' 'interface,address,dynamic')
                Hosts=@(Read-Ros 'interface/bridge/host' 'bridge,vid,mac-address,on-interface,local')
                Arp=@(Read-Ros 'ip/arp' 'address,mac-address,interface')
                Leases=@(Read-Ros 'ip/dhcp-server/lease' 'address,mac-address,host-name')
                Vlans=@(Read-Ros 'interface/bridge/vlan' 'bridge,vlan-ids,tagged,untagged,current-tagged,current-untagged')
                BridgePorts=@(Read-Ros 'interface/bridge/port' 'bridge,interface,pvid')
                Missing=$warnings.ToArray()
            }
        }
        if($FabricOnly){
            return [pscustomobject]@{
                Hosts=@(Read-Ros 'interface/bridge/host' 'bridge,vid,mac-address,on-interface,local')
                Arp=@(Read-Ros 'ip/arp' 'address,mac-address,interface')
                Leases=@(Read-Ros 'ip/dhcp-server/lease' 'address,mac-address,host-name,status,dynamic,expires-after')
                Vlans=@(Read-Ros 'interface/bridge/vlan' 'bridge,vlan-ids,current-tagged,current-untagged')
                BridgePorts=@(Read-Ros 'interface/bridge/port' 'interface,pvid')
                Missing=$warnings.ToArray()
            }
        }
        $identity=@(Read-Ros 'system/identity' 'name')[0]
        $board=@(Read-Ros 'system/routerboard' 'serial-number')|Select-Object -First 1
        $serial=if($board -and $board.PSObject.Properties['serial-number']){[string]$board.'serial-number'}
        $health=@(Read-Ros 'system/health' 'name,value,type')
        $interfaces=@(Read-Ros 'interface' 'name,type,running,disabled,mac-address,rx-byte,tx-byte,rx-error,tx-error,link-downs')
        $stamp=[datetime]::UtcNow
        $eth=@($interfaces|Where-Object type -eq 'ether')
        $link=@()
        if($eth.Count){
            $link=@(Read-Ros 'interface/ethernet/monitor' '' 'all')
        }
        $traffic=@()
        if($interfaces.Count){
            $traffic=@(Read-Ros 'interface/monitor-traffic' '' 'all')
        }
        $poe=@()
        if($eth.Count -and @($link|Where-Object {$_.'poe-out-status'}).Count -eq 0){
            $poe=@(Read-Ros 'interface/ethernet/poe/monitor' '' 'all')
        }
        [pscustomobject]@{Device=$Device;Chassis=$serial;Stamp=$stamp;Resource=$resource;Identity=$identity.name;Health=$health;Interfaces=$interfaces;Links=$link;PoE=$poe;Traffic=$traffic;Missing=$warnings.ToArray()}
    }finally{$client.Dispose()}
}

function Format-RosValue($Value,[string]$Unit=''){
    if([string]::IsNullOrWhiteSpace([string]$Value)){return '—'}
    return "$Value$Unit"
}
function Get-RouterView($Data){
    $r=$Data.Resource
    $ram='—'
    if([double]$r.'total-memory' -gt 0 -and $null -ne $r.'free-memory'){
        $ram='{0:N0}%  /  {1:N0} MiB' -f (100-100*[double]$r.'free-memory'/[double]$r.'total-memory'),([double]$r.'total-memory'/1MB)
    }
    $sensors=@($Data.Health|Where-Object {$_.name -and $null -ne $_.value}|ForEach-Object{"$($_.name): $($_.value) $($_.type)"})
    $ports=@(foreach($i in $Data.Interfaces){
        $l=$Data.Links|Where-Object name -eq $i.name|Select-Object -First 1
        $meter=$Data.Traffic|Where-Object name -eq $i.name|Select-Object -First 1
        $power=$Data.PoE|Where-Object name -eq $i.name|Select-Object -First 1
        if(!$power){$power=$l}
        $state=if($i.disabled -eq 'true'){'Dezactivat'}elseif($i.running -eq 'true'){'Activ'}elseif($i.running -eq 'false'){'Inactiv'}else{'—'}
        $rx=$meter.'rx-bits-per-second';$tx=$meter.'tx-bits-per-second'
        $alert=([double]$i.'rx-error' -gt 0 -or [double]$i.'tx-error' -gt 0)
        [pscustomobject][ordered]@{
            Port=$i.name;Tip=$i.type;Stare=$state;Viteză=(Format-RosValue $l.rate)
            Duplex=switch([string]$l.'full-duplex'){'true'{'Full'}'false'{'Half'}default{'—'}}
            'RX Mbps'=if("$rx" -match '^\d+$'){'{0:N2}' -f ([double]$rx/1000000)}else{'—'}
            'TX Mbps'=if("$tx" -match '^\d+$'){'{0:N2}' -f ([double]$tx/1000000)}else{'—'}
            'Erori RX/TX'="$(Format-RosValue $i.'rx-error') / $(Format-RosValue $i.'tx-error')"
            'PoE'=(Format-RosValue $power.'poe-out-status')
            'Putere'=(Format-RosValue $power.'poe-out-power')
            MAC=(Format-RosValue $i.'mac-address');Deconectări=(Format-RosValue $i.'link-downs')
            'Temperatură SFP'=(Format-RosValue $l.'sfp-temperature');Alertă=if($alert){'Erori cumulative'}else{'—'}
        }
    })
    $up=@($ports|Where-Object Stare -eq 'Activ').Count
    $warn=@($ports|Where-Object Alertă -ne '—').Count
    $disk=if([double]$r.'total-hdd-space' -gt 0 -and $null -ne $r.'free-hdd-space'){'{0:N0} / {1:N0} MiB liberi' -f ([double]$r.'free-hdd-space'/1MB),([double]$r.'total-hdd-space'/1MB)}else{'—'}
    [pscustomobject]@{
        Name="$(Format-RosValue $Data.Identity)   •   $(Format-RosValue $r.'board-name')"
        Device=$Data.Device
        Chassis=$(if($Data.PSObject.Properties['Chassis']){$Data.Chassis})
        AssetMac=($Data.Interfaces|Where-Object {$_.type -eq 'ether' -and $_.'mac-address' -match '^[0-9A-F:]{17}$' -and $_.'mac-address' -ne '00:00:00:00:00:00'}|Sort-Object 'mac-address'|Select-Object -First 1 -ExpandProperty 'mac-address')
        Specs="RouterOS $($r.version)   /   $(Format-RosValue $r.'architecture-name')   /   CPU: $(Format-RosValue $r.cpu) × $(Format-RosValue $r.'cpu-count')   /   $(Format-RosValue $r.'cpu-frequency' ' MHz')   /   Stocare: $disk"
        Cpu=(Format-RosValue $r.'cpu-load' '%');Memory=$ram;Uptime=(Format-RosValue $r.uptime)
        Sensors=if($sensors.Count){$sensors -join '    •    '}else{'Fără valori de la senzori.'}
        Ports=$ports;Activity="$up / $($ports.Count)"
        Note=if($warn -eq 1){'O interfață are erori cumulative. Verifică evoluția contoarelor.'}elseif($warn){"$warn interfețe cu erori cumulative. Verifică evoluția contoarelor."}else{'— = valoare necomunicată de echipament.'}
        Missing=if($Data.Missing){"Date parțiale: $($Data.Missing -join ', ')"}else{''}
    }
}
