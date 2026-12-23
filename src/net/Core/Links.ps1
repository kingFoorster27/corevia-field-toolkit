function Get-ChannelAdvice($Rows){
    $stations=@($Rows|Where-Object {$_.Bandă -match '2[.,]4' -and [int]$_.Canal -in 1..13})
    if(!$stations.Count){return 'Fără date explicite pentru banda de 2,4 GHz.'}
    $scores=foreach($ch in 1,6,11){
        $score=0
        foreach($ap in $stations){
            $signal=if($ap.Semnal -match '^(\d{1,3})%$'){[int]$Matches[1]}else{50}
            $score+=[math]::Max(0,5-[math]::Abs($ch-[int]$ap.Canal))*$signal
        }
        [pscustomobject]@{Canal=$ch;Scor=$score}
    }
    $best=($scores|Sort-Object Scor,Canal|Select-Object -First 1).Canal
    "2,4 GHz / 20 MHz: încearcă $best. Scor orientativ pe baza suprapunerii și semnalului, nu a timpului de emisie."
}
function Get-WanOverview($Routes){
    $default=@($Routes|Where-Object {$_.'dst-address' -eq '0.0.0.0/0' -and (!$_.('routing-table') -or $_.'routing-table' -eq 'main')})
    $live=@($default|Where-Object {([string]$_.active) -eq 'true' -and ([string]$_.disabled) -ne 'true'}|ForEach-Object {$_.gateway}|Sort-Object -Unique)
    [pscustomobject]@{Activ=$live -join ', ';Rute=$default.Count;Detalii=($default|ForEach-Object {"$($_.gateway) [$($_.distance)]"}) -join ' • '}
}
function Get-RouterPlan($Ctx,[switch]$RoutesOnly){
    if($Ctx.Demo){
        $fabric=Get-FabricDemo
        $fabric.Vlans[0].tagged='ether1';$fabric.Vlans[0].untagged='ether3'
        $fabric.Interfaces=@(@{name='ether3';type='ether';disabled='false'})
        $fabric.Routes=@(@{'dst-address'='0.0.0.0/0';gateway='192.0.2.1';active='true';distance=1})
        return $fabric
    }
    if(!$Ctx.Login){throw 'Conectează întâi un router sau pornește exemplul offline.'}
    Read-RouterSnapshot $Ctx.Device $Ctx.Port $Ctx.Login -PlanOnly -RoutesOnly:$RoutesOnly
}
function Convert-RouterPlan($Fabric){
    foreach($p in $Fabric.Interfaces){"Interfață | $($p.name) | $($p.type) | disabled=$($p.disabled) | MTU=$($p.mtu)"}
    foreach($p in $Fabric.BridgePorts){"Bridge | $($p.bridge) | $($p.interface) | PVID $($p.pvid)"}
    foreach($v in $Fabric.Vlans){"VLAN | $($v.bridge) | $($v.'vlan-ids') | T=$($v.tagged) U=$($v.untagged)"}
    foreach($r in $Fabric.Routes|Where-Object {([string]$_.dynamic) -ne 'true'}){"Rută | $($r.'routing-table') | $($r.'dst-address') | $($r.gateway) | $($r.distance) | disabled=$($r.disabled)"}
    foreach($ip in $Fabric.Addresses|Where-Object {([string]$_.dynamic) -ne 'true'}){"IP | $($ip.interface) | $($ip.address)"}
}
function Save-RouterPlan($Root,$Ctx,$Fabric,$Compare){
    $lines=@(Convert-RouterPlan $Fabric|Sort-Object)
    if(!$lines.Count -or $Fabric.Missing.Count){throw 'Configurație incompletă. Verifică drepturile de citire.'}
    $base=Join-Path $Root 'Backups\Plans'
    $device=if($Ctx.Demo){'DEMO'}else{"$($Ctx.Device)-$($Ctx.Port)"}
    if($device -notmatch '^[a-zA-Z0-9._-]{1,253}$'){throw 'Identificator invalid.'}
    $folder=Join-Path $base $device
    if($Compare){
        $last=Get-ChildItem -LiteralPath $folder -Filter '*.json' -File -ErrorAction SilentlyContinue|Sort-Object Name -Descending|Select-Object -First 1
        if(!$last){throw 'Salvează întâi o referință.'}
        $ref=[IO.File]::ReadAllText($last.FullName)|ConvertFrom-Json
        if($ref.Device -ne $device -or !$ref.Lines){throw 'Referință invalidă.'}
        $rows=@(Compare-Object @($ref.Lines) $lines -CaseSensitive|ForEach-Object {
            [pscustomobject]@{Stare=if($_.SideIndicator -eq '=>'){'Nou'}else{'Eliminat'};Configurație=$_.InputObject}
        })
        return @{Rows=$rows;Message="Diferențe față de $($last.Name): $($rows.Count). Doar secțiunile salvate."}
    }
    [void][IO.Directory]::CreateDirectory($folder)
    $path=Join-Path $folder ((Get-Date -Format yyyyMMdd-HHmmssfff)+'.json')
    [IO.File]::WriteAllText($path,(@{Device=$device;Lines=$lines}|ConvertTo-Json -Depth 3))
    @{Rows=@($lines|ForEach-Object {[pscustomobject]@{Configurație=$_}});Message="Copie parțială fără parole. Nu este un backup binar RouterOS. $path"}
}
function Read-LinkQuality($Targets,$Domain,$History){
    $rtts=foreach($target in $Targets){
        $ping=[Net.NetworkInformation.Ping]::new()
        try{
            $result=$ping.Send([ipaddress]$target,1200)
            if($result.Status -eq 'Success'){[int]$result.RoundtripTime}else{-1}
        }catch{-1}finally{$ping.Dispose()}
    }
    $ms=$rtts[1]
    $History.Count++
    if($ms -lt 0){$History.Lost++}
    if($ms -ge 0 -and $History.Last -ge 0){$History.Deltas++;$History.Sum+=[math]::Abs($ms-$History.Last)}
    $History.Last=$ms
    $dns='—'
    if($Domain){
        $watch=[diagnostics.stopwatch]::StartNew()
        try{
            $probe=[Net.Dns]::GetHostAddressesAsync($Domain)
            if(!$probe.Wait(2500) -or !$probe.Result.Count){throw 'DNS'}
            $dns="$($watch.ElapsedMilliseconds) ms"
        }catch{$dns='Eroare'}
    }
    [pscustomobject]@{
        Ora=(Get-Date).ToString('o');Indicator='Exterior / ms';Valoare=if($ms -ge 0){$ms}else{$null}
        GatewayMs=if($rtts[0] -ge 0){$rtts[0]}else{$null}
        PierderiProcent=[math]::Round(100*$History.Lost/$History.Count,2)
        JitterMs=if($History.Deltas){[math]::Round($History.Sum/$History.Deltas,1)}else{$null}
        DNS=$dns;Indiciu=if($rtts[0] -lt 0 -and $ms -lt 0){'Local sau ICMP filtrat'}elseif($ms -lt 0){'Exterior sau filtrare'}elseif($dns -eq 'Eroare'){'DNS'}else{'Răspuns extern'}
    }
}
function Read-NetPlus($Mode,$Entry,$Ctx,$Root,$Progress){
    switch($Mode){
        PlanSave {return Save-RouterPlan $Root $Ctx (Get-RouterPlan $Ctx) $false}
        PlanDiff {return Save-RouterPlan $Root $Ctx (Get-RouterPlan $Ctx) $true}
        RecordNet {
            if($Entry -notmatch '^(\d+) +([\d.]+) +([\d.]+)(?: +([\w.-]+))?$'){throw 'Exemplu: 15 192.0.2.1 198.51.100.1 domeniu.ro'}
            $duration=$Matches[1];$gateway=$Matches[2];$external=$Matches[3];$domain=$Matches[4]
            $targets=@(Get-WatchTargets "$gateway,$external")
            if($targets.Count -ne 2 -or ($domain -and [uri]::CheckHostName($domain) -ne 'Dns')){throw 'Introdu două IP-uri distincte și, opțional, un nume DNS.'}
            $history=@{Count=0;Lost=0;Sum=0;Deltas=0;Last=-1}
            return Invoke-TraceSeries $Progress $Root $duration {Read-LinkQuality $targets $domain $history}
        }
        Wan {
            $history=@{Last=''}
            return Invoke-TraceSeries $Progress $Root $Entry {
                $active=$null;$event='';$change=$null
                try{
                    $plan=Get-RouterPlan $Ctx -RoutesOnly
                    if($plan.Missing -contains 'ip/route'){throw 'Fără rute'}
                    $overview=Get-WanOverview $plan.Routes
                    $active=$overview.Activ
                    if(!$active){$active='Fără rută activă'}
                    $change=[int]($history.Last -and $history.Last -ne $active)
                    if($change){$event="$($history.Last) → $active"}
                    $history.Last=$active
                }catch{
                    if($_.Exception.Message -like '*Acces refuzat*'){throw}
                    $event='Citire indisponibilă'
                }
                [pscustomobject]@{Ora=(Get-Date).ToString('o');Indicator='Schimbare WAN';Valoare=$change;Activ=$active;Eveniment=$event;Simulare=$Ctx.Demo}
            }
        }
        Bandwidth {
            $fabric=Get-RouterPlan $Ctx
            $rows=@(foreach($p in $Ctx.Ports){
                $clients=@(Get-FieldConnections $fabric|Where-Object Port -eq $p.Port)
                $rx=0.0;$tx=0.0
                $a=[double]::TryParse([string]$p.'RX Mbps',[ref]$rx);$b=[double]::TryParse([string]$p.'TX Mbps',[ref]$tx)
                [pscustomobject]@{Port=$p.Port;Mbps=if($a -and $b){[math]::Round($rx+$tx,2)};RX=$p.'RX Mbps';TX=$p.'TX Mbps';Clienți=$clients.Count;IP=($clients|ForEach-Object {$_.IP}) -join ', '}
            })
            return @{Message='RX + TX din ultima citire, per interfață, nu per client. Mai multe dispozitive pot împărți un port.';Rows=@($rows|Sort-Object Mbps -Descending)}
        }
        Matrix {
            $fabric=Get-RouterPlan $Ctx
            $members=@($fabric.BridgePorts|ForEach-Object {$_.interface})
            foreach($v in $fabric.Vlans){$members+=@($v.'current-tagged' -split ',')+@($v.'current-untagged' -split ',')}
            $ports=@($members|Where-Object {$_}|Sort-Object -Unique)
            $rows=@(foreach($v in $fabric.Vlans){
                $out=[ordered]@{VLAN=$v.'vlan-ids';Bridge=$v.bridge}
                foreach($port in $ports){
                    $mark=if($port -in ($v.'current-tagged' -split ',')){'◆ T'}elseif($port -in ($v.'current-untagged' -split ',')){'● U'}else{'·'}
                    $pvid=($fabric.BridgePorts|Where-Object {$_.'interface' -eq $port -and (!$_.bridge -or $_.bridge -eq $v.bridge)}|Select-Object -First 1).pvid
                    $out["Port $port"]="$mark  $pvid"
                }
                [pscustomobject]$out
            })
            return @{Rows=$rows;Message='◆ T = tagged (posibil trunk)   /   ● U = untagged   /   număr = PVID. Stare efectivă, conform bridge-ului.'}
        }
    }
}
