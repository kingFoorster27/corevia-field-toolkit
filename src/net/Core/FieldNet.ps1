function Get-FieldConnections($Fabric,$Query=''){
    $ipByMac=@{};$nameByMac=@{}
    foreach($a in @($Fabric.Arp)+@($Fabric.Leases)){
        if(!$a.'mac-address'){continue}
        $mac=[string]$a.'mac-address'
        if($a.address){$ipByMac[$mac]=$a.address}
        if($a.'host-name'){$nameByMac[$mac]=$a.'host-name'}
    }
    foreach($item in $Fabric.Hosts){
        if($item.local -eq 'true'){continue}
        $mac=[string]$item.'mac-address'
        if(!$mac){continue}
        $ip=$ipByMac[$mac];$label=$nameByMac[$mac]
        $port=$item.'on-interface'
        $needle=$Query.Trim().Replace('-',':')
        if($needle -and "$port $ip $mac $label".IndexOf($needle,[StringComparison]::OrdinalIgnoreCase) -lt 0){continue}
        [pscustomobject]@{Port=$port;VLAN=$item.vid;IP=$ip;MAC=$mac;Nume=$label;Bridge=$item.bridge}
    }
}
function ConvertTo-AirRows($Lines){
    $items=@();$ssid='';$node=$null
    foreach($line in $Lines){
        if($line -match '^\s*SSID\s+\d+\s*:\s*(.*)'){$ssid=$Matches[1];$node=$null}
        elseif($line -match '^\s*BSSID\s+\d+\s*:\s*(\S+)'){
            $node=[pscustomobject]@{SSID=$ssid;BSSID=$Matches[1];Canal='';Semnal='';Bandă='';PeCanal=0}
            $items+=$node
        }elseif($node){
            if($line -match '^\s*(Channel|Canal)\s*:\s*(\d+)'){$node.Canal=$Matches[2]}
            if($line -match '^\s*(Signal|Semnal)\s*:\s*(\d+%)'){$node.Semnal=$Matches[2]}
            if($line -match '^\s*(Band|Bandă)\s*:\s*(.+)'){$node.Bandă=$Matches[2].Trim()}
        }
    }
    foreach($item in $items){
        if($item.Canal){$item.PeCanal=@($items|Where-Object {$_.Canal -eq $item.Canal -and $_.Bandă -eq $item.Bandă}).Count}
        $item
    }
}
function Get-FieldPower($Ports,$Limit){
    $total=0.0;$count=0
    $rows=@(foreach($p in $Ports){
        if($p.PoE -eq '—' -and $p.Putere -eq '—'){continue}
        if($p.Putere -match '^\s*(\d+(?:[.,]\d+)?)\s*(m?W)\s*$'){
            $v=[double]$Matches[1].Replace(',','.')
            if($Matches[2] -eq 'mW'){$v/=1000}
            $total+=$v;$count++
        }
        [pscustomobject]@{Port=$p.Port;Stare=$p.PoE;Consum=$p.Putere;Link=$p.Stare}
    })
    $notice='Bugetul nu este introdus.'
    if($Limit){
        if($Limit -notmatch '^\d{1,5}([.,]\d+)?$' -or [double]$Limit.Replace(',','.') -le 0){throw 'Introdu puterea în W.'}
        $budget=[double]$Limit.Replace(',','.')
        $notice=if($count -and $count -eq $rows.Count){'Rezervă pe porturile raportate: {0:N1} W. {1}' -f ($budget-$total),$(if($total -ge $budget*.85){'Atenție, cel puțin 85% din buget utilizat.'})}else{'Rezervă necunoscută: lipsesc citiri.'}
    }
    @{Message="$(if($count){"Consum măsurat: $total W ($count porturi)."}else{'Consum indisponibil.'}) $notice";Rows=$rows}
}
function Read-FieldNet($mode,$entry,$ctx){
    $rows=@();$msg='Instantaneu local.'
    switch($mode){
        Air {
            $lines=& "$env:SystemRoot\System32\netsh.exe" wlan show networks mode=bssid
            $rows=@(ConvertTo-AirRows $lines)
            $msg=if($rows.Count){'PeCanal = număr de puncte observate pe același canal și bandă. Nu măsoară interferența.'}else{'Nu există rezultate. Verifică adaptorul, serviciul WLAN și accesul Windows la locație.'}
            if($rows.Count){$msg+=' '+(Get-ChannelAdvice $rows)}
        }
        Cable {
            if(!$ctx.Login -or !$entry){throw 'Conectează un router compatibil și specifică portul.'}
            $reply=Read-RouterSnapshot $ctx.Device $ctx.Port $ctx.Login -CablePort $entry
            $rows=@(ConvertTo-CableResult $reply.'cable-pairs')
            if(!$rows.Count){throw 'Perechi nepublicate.'}
            $msg="Port $entry. Distanțele sunt estimări. O pereche deschisă poate indica și capătul deconectat."
        }
        Power {return Get-FieldPower $ctx.Ports $entry}
        Diagnose {
            $rows=@(foreach($p in $ctx.Ports){
                $reasons=@()
                if($p.Stare -eq 'Inactiv'){$reasons+='Fără link: verifică alimentarea și cablul dacă portul trebuie să fie activ.'}
                if($p.PoE -match 'overload|short|fault|denied'){$reasons+='Eroare PoE: verifică bugetul și consumatorul.'}
                if($p.'Erori RX/TX' -match '[1-9]'){$reasons+='Erori cumulative: compară două citiri, apoi verifică mufele și cablul.'}
                if($p.Viteză -match '^100M'){$reasons+='100 Mbps: compară cu viteza nominală a dispozitivului.'}
                if($reasons){[pscustomobject]@{Port=$p.Port;Stare=$p.Stare;Verificări=$reasons -join ' '}}
            })
            $msg='Indicii, nu măsurători TDR. Verifică portul la ambele capete.'
        }
        {$_ -in 'Find','Vlans','Leases','Map'} {
            if($ctx.Demo){$data=Get-FabricDemo}
            else{
                if(!$ctx.Login){throw 'Conectează RouterOS sau deschide exemplul offline.'}
                $data=Read-RouterSnapshot $ctx.Device $ctx.Port $ctx.Login -FabricOnly
            }
            if($mode -eq 'Vlans'){
                $rows=@(foreach($v in $data.Vlans){[pscustomobject]@{Bridge=$v.bridge;VLAN=$v.'vlan-ids';Tagged=$v.'current-tagged';Untagged=$v.'current-untagged'}})
                $msg='PVID: '+(($data.BridgePorts|ForEach-Object {"$($_.interface) → $($_.pvid)"}) -join '   •   ')
            }elseif($mode -eq 'Leases'){
                $rows=@($data.Leases|Select-Object address,'host-name','mac-address',status,dynamic,'expires-after')
                $msg="Adrese repetate în tabel: $(@($rows|Group-Object address|Where-Object Count -gt 1).Count). Verifică manual rezervările."
            }else{
                $rows=@(Get-FieldConnections $data $entry)
                $msg='Bridge → port → dispozitiv. Mai multe MAC-uri pot indica un switch sau AP intermediar; nu confirmă o legătură directă.'
            }
            if($data.Missing){$msg+=' Indisponibil: '+($data.Missing -join ', ')}
        }
        default{throw 'Operație necunoscută.'}
    }
    @{Message=$msg;Rows=$rows}
}
function Get-FabricDemo{
    $mac='02:00:00:00:00:03'
    @{Hosts=@(@{'mac-address'=$mac;'on-interface'='ether3';vid=20;bridge='bridge-demo'})
      Leases=@(@{'mac-address'=$mac;address='192.0.2.3';'host-name'='CCTV DEMO';status='bound';dynamic='true'})
      Vlans=@(@{bridge='bridge-demo';'vlan-ids'=20;'current-tagged'='ether1';'current-untagged'='ether3'})
      BridgePorts=@(@{interface='ether3';pvid=20});Arp=@();Missing=@()}
}

function Show-FieldNet([switch]$Check){
    $commands=@(
        New-FieldCommand RecordNet 'Black Box · Internet' 'Compară două adrese autorizate și rezoluția DNS opțională. Păstrează înregistrarea locală. ICMP poate fi filtrat.' 'Minute (5/15/30/60/120/480/1440/2880) • IP gateway • IP extern • domeniu opțional' '15 '
        if($script:RouterLogin -or $script:PortCurrent.Device -eq 'DEMO'){
            New-FieldCommand Wan 'Dual WAN · monitor' 'Înregistrează schimbările rutelor IPv4 implicite din tabela main. Nu forțează failover.' 'Minute (5/15/30/60/120/480/1440/2880)' '15'
            New-FieldCommand Matrix 'Hartă VLAN' 'Compară vizual porturile pe fiecare VLAN și PVID.'
            New-FieldCommand Bandwidth 'Top trafic' 'Ordonează porturile după viteza RX+TX și corelează clienții vizibili.'
            New-FieldCommand PlanSave 'Salvează configurația' 'Salvează în clar interfețe, bridge, VLAN, IP și rute statice în Backups. Nu include secrete sau alte secțiuni.' -Write
            New-FieldCommand PlanDiff 'Compară configurația' 'Diferențe față de ultima copie locală pentru acest router.'
        }
        New-FieldCommand Find 'Găsește dispozitiv' 'Corelează tabelele MAC, ARP și DHCP ale routerului conectat. Nu scanează subrețeaua.' 'IP, MAC, nume sau port'
        New-FieldCommand Map 'Topologie pe porturi' 'Recitește legăturile bridge și clienții observați de RouterOS.'
        New-FieldCommand Vlans 'VLAN Inspector' 'Consultă configurarea bridge-ului, porturile tagged și untagged și PVID.'
        New-FieldCommand Leases 'DHCP Center' 'Verifică lease-urile și rezervările de pe routerul conectat.'
        New-FieldCommand Power 'PoE Center' 'Calculează rezerva pentru un buget introdus manual, folosind ultima citire.' 'Buget total PoE (W)'
        New-FieldCommand Diagnose 'Unde e problema?' 'Verifică semnalele de pe porturi, erorile și alimentarea.'
        if($script:RouterLogin){
            New-FieldCommand Cable 'Test cablu · MikroTik' 'Deconectează celălalt capăt. Test fizic doar pe porturi etherN fără link și doar pe echipamente compatibile. Poate perturba legătura.' 'Port fizic (exemplu: ether3)' '' -Write
        }
        New-FieldCommand Air 'Wi-Fi Analyzer' 'Rețele vizibile prin adaptorul local, canal și semnal.'
        New-FieldCommand Watch 'Monitor multiplu' 'Compară disponibilitatea și pierderile ICMP pe 1–8 adrese explicite.' -Local {Show-FieldWatch}
        New-FieldCommand Monitor 'Calitate conexiune' 'Alege ținta și durata monitorizării gateway / internet.' -Local {$w.Close();Select-NetPage 'Rețea';$script:NetworkUi.Pages.SelectedIndex=1}
        New-FieldCommand Triage 'Diagnostic ghidat' 'Alege simptomul și verificările potrivite.' -Local {$w.Close();Select-NetPage 'Triere rapidă'}
        New-FieldCommand Topology 'Hartă grafică' 'Deschide harta și inventarul din OPS LAB.' -Local {$w.Close();Select-NetPage 'OPS LAB';$script:OpsLabUi.Pages.SelectedIndex=0}
    )
    $ctx=@{Ports=@($script:RouterView.Ports|Where-Object {$_});Device=(C 'RouterAddress').Text.Trim();Port=(C 'RouterPort').Text;Denied=$false;Demo=$script:PortCurrent.Device -eq 'DEMO';Login=$script:RouterLogin}
    $label=if($ctx.Demo){'SIMULARE'}elseif($ctx.Login){$ctx.Device}else{'LOCAL'}
    $runner={
        param($root,$id,$entry,$row,$ctx,$progress)
        $ErrorActionPreference='Stop'
        . (Join-Path $root 'Core\FieldNet.ps1')
        . (Join-Path $root 'Core\RouterOS.ps1')
        if($ctx.Denied){throw 'Acces refuzat. Reconectează sesiunea.'}
        . (Join-Path $root 'Core\FieldStation.ps1')
        . (Join-Path $root 'Core\Links.ps1')
        try{
            if($id -in 'RecordNet','Wan','Matrix','Bandwidth','PlanSave','PlanDiff'){return Read-NetPlus $id $entry $ctx $root $progress}
            Read-FieldNet $id $entry $ctx}catch{
            if($_.Exception.Message -match 'Acces refuzat'){$ctx.Denied=$true}
            throw
        }
    }
    $script:RouterClock.Stop()
    try{Show-CoreviaStation $script:Window $script:ToolRoot "NET OPS   /   $label" $commands $runner $ctx -Check:$Check}
    finally{
        if($ctx.Denied){Set-FieldFailure 'Acces refuzat';Set-RouterButtons}
        elseif($script:Failures -lt 4){Set-RouterInterval}
    }
}
function Set-FieldFailure($Reason){
    $script:RouterClock.Stop()
    $script:Failures++
    if($Reason -match 'Acces refuzat'){
        if($script:RouterLogin){$script:RouterLogin.Password.Dispose()}
        $script:RouterLogin=$null
        $notice='Acces refuzat. Autentificarea nu se repetă. Datele anterioare nu sunt actuale.'
    }else{
        $notice='Conexiune eșuată. Verifică HTTPS, certificatul și adresa. Datele anterioare nu sunt actuale.'
        if($script:RouterLogin -and $script:RouterView -and $script:Failures -le 3 -and (C 'RouterInterval').SelectedIndex -gt 0){
            $seconds=10*[math]::Pow(2,$script:Failures-1)
            $script:RouterClock.Interval=[timespan]::FromSeconds($seconds)
            $script:RouterClock.Start()
            $notice+=" Reîncercare în $seconds s."
        }elseif(!$script:RouterView -and $script:RouterLogin){$script:RouterLogin.Password.Dispose();$script:RouterLogin=$null}
    }
    if($null -ne $script:Signals){
        $script:Signals.Add([pscustomobject]@{Ora=Get-Date -Format HH:mm:ss;Port='—';Indicator='Conexiune';Anterior='Citire';Acum='Offline'})
        if($script:Signals.Count -gt 100){$script:Signals.RemoveAt(0)}
    }
    (C 'RouterState').Text='OFFLINE';(C 'Alarm').Text=$notice;(C 'RouterHint').Text=$notice;Set-NetStatus $notice
    if($script:Failures -eq 1 -and (C 'Chime').IsChecked){[Media.SystemSounds]::Exclamation.Play()}
}
function Add-NetTimeline($Data,$View){
    if($script:LongLog.Count -and $script:LongLog[-1].Device -ne $Data.Device){$script:LongLog.Clear()}
    if($script:LongLog.Count -and $script:LongLog[-1].At -gt $Data.Stamp){$script:LongLog.Clear()}
    $script:LongLog.Add([pscustomobject]@{Device=$Data.Device;At=$Data.Stamp;Cpu=$View.Cpu;Ram=$View.Memory;Activity=$View.Activity;Sensors=$View.Sensors})
    $limit=$Data.Stamp.AddHours(-48)
    while($script:LongLog.Count -gt 17281 -or $script:LongLog[0].At -lt $limit){$script:LongLog.RemoveAt(0)}
}
function Show-NetTimeline([switch]$Check){
    $body=@'
<WrapPanel><Button Name="M5" Content="5 min"/><Button Name="M30" Content="30 min"/><Button Name="M60" Content="1 oră"/><Button Name="M480" Content="8 ore"/><Button Name="M1440" Content="24 h"/><Button Name="M2880" Content="48 h"/></WrapPanel>
<TextBlock Name="Span" Style="{StaticResource Section}"/>
<Viewbox MaxHeight="190" Stretch="Fill"><Canvas Background="#10263B" Width="820" Height="155"><Polyline Name="CpuLine" Stroke="#37E6C1" StrokeThickness="2"/><Polyline Name="RamLine" Stroke="#459EFF" StrokeThickness="2"/></Canvas></Viewbox>
<DataGrid Name="Log" Height="305" Margin="0,10"/>
'@
    $w=New-CoreviaDarkWindow $script:Window $script:ToolRoot 'Evoluție resurse' $body 940 690
    $draw={
        param($minutes)
        $now=[datetime]::UtcNow
        $items=@($script:LongLog|Where-Object At -ge $now.AddMinutes(-$minutes))
        foreach($key in 'Cpu','Ram'){
            $line=$w.FindName($key+'Line');$line.Points.Clear()
            foreach($r in $items){
                if($r.$key -match '(\d+(?:[.,]\d+)?)\s*%'){
                    $v=[double]$Matches[1].Replace(',','.')
                    $line.Points.Add([Windows.Point]::new(815-810*($now-$r.At).TotalMinutes/$minutes,150-1.45*$v))
                }
            }
        }
        $w.FindName('Span').Text="$minutes minute   •   $($items.Count) citiri   /   CPU turcoaz · RAM albastru   /   0–100%"
        $w.FindName('Log').ItemsSource=@($items|Sort-Object At -Descending|Select-Object @{n='Ora';e={$_.At.ToLocalTime().ToString('HH:mm:ss')}},Cpu,Ram,Activity,Sensors)
    }
    foreach($span in 5,30,60,480,1440,2880){$w.FindName("M$span").Add_Click({param($source,$evt)& $draw ([int]$source.Name.Substring(1))})}
    & $draw 5
    if($Check){$w.Show();$w.UpdateLayout();$w.Close()}else{[void]$w.ShowDialog()}
}

function ConvertTo-CableResult($Pairs){
    $index=0
    foreach($part in ($Pairs -split ',')){
        $index++
        if($part.Trim() -match '^(open|short|normal|ok|unknown)(?::(\d+(?:\.\d+)?))?$'){
            [pscustomobject]@{Pereche=$index;Stare=switch($Matches[1]){'open'{'Deschisă'}'short'{'Scurtcircuit'}default{$Matches[1]}};'Distanță (m)'=if($Matches[2]){$Matches[2]}else{'—'}}
        }else{[pscustomobject]@{Pereche=$index;Stare=$part;'Distanță (m)'='—'}}
    }
}
function Get-WatchTargets([string]$Text){
    $targets=@($Text -split '[,;\s]+'|Where-Object {$_}|Select-Object -Unique)
    if($targets.Count -lt 1 -or $targets.Count -gt 8){throw 'Introdu 1–8 adrese IPv4 individuale.'}
    foreach($address in $targets){
        $ip=$null
        if(![ipaddress]::TryParse($address,[ref]$ip) -or $ip.AddressFamily -ne 'InterNetwork' -or $ip.ToString() -ne $address -or $ip.GetAddressBytes()[0] -notin 1..223 -or $ip.GetAddressBytes()[3] -eq 255){throw 'Adresă neacceptată. Nu folosi intervale sau adrese broadcast.'}
    }
    $targets
}
function Show-FieldWatch([switch]$Check){
    $body=@'
<TextBlock Style="{StaticResource Section}" Text="Disponibilitate ICMP   /   1–8 echipamente"/>
<TextBlock Text="Introdu doar adrese autorizate, separate prin virgulă. Citire la 10 s. Un răspuns absent poate indica filtrare ICMP."/>
<TextBox Name="Addresses"/>
<WrapPanel><Button Name="Go" Content="Pornește"/><Button Name="Halt" Content="Oprește"/><Button Name="Clear" Content="Resetează"/></WrapPanel>
<TextBlock Name="Info" Text="Fără citiri"/>
<DataGrid Name="Devices" MaxHeight="330" ColumnWidth="Auto"/>
'@
    $w=New-CoreviaDarkWindow $script:Window $script:ToolRoot 'Monitor multiplu' $body 850 540
    $state=@{tasks=@();stats=@{};next=[datetime]::MinValue;active=$false}
    $timer=[Windows.Threading.DispatcherTimer]::new()
    $timer.Interval=[timespan]::FromMilliseconds(250)
    $stop={
        $state.active=$false
        $w.FindName('Addresses').IsEnabled=$true;$w.FindName('Go').IsEnabled=$true
        $w.FindName('Info').Text='Monitorizare oprită.'
        if(!$state.tasks.Count){$timer.Stop()}
    }
    $w.FindName('Go').Add_Click({
        try{
            if($state.tasks.Count){throw 'Se finalizează citirea precedentă.'}
            $state.targets=@(Get-WatchTargets $w.FindName('Addresses').Text)
            $state.active=$true;$state.next=[datetime]::MinValue;$state.stats=@{}
            $w.FindName('Addresses').IsEnabled=$false;$w.FindName('Go').IsEnabled=$false
            $w.FindName('Info').Text='Se citesc adresele selectate…';$timer.Start()
        }catch{$w.FindName('Info').Text=$_.Exception.Message}
    })
    $w.FindName('Halt').Add_Click($stop)
    $w.FindName('Clear').Add_Click({& $stop;$state.stats=@{};$w.FindName('Devices').ItemsSource=$null})
    $timer.Add_Tick({
        if($state.tasks.Count){
            if(@($state.tasks|Where-Object {!$_.Task.IsCompleted}).Count){return}
            foreach($item in $state.tasks){
                $item.Ping.Dispose()
                if(!$state.active){continue}
                $key=$item.Address
                if(!$state.stats.ContainsKey($key)){$state.stats[$key]=[pscustomobject]@{IP=$key;Stare='';Ms='';Trimise=0;Lipsă=0;Pierderi='';JitterMs='—';Since=$null;LastGapSec=0;UltimulRăspuns='—'}}
                $r=$state.stats[$key];$r.Trimise++
                try{
                    $reply=$item.Task.GetAwaiter().GetResult()
                    if($reply.Status -ne 'Success'){throw 'ICMP'}
                    if($r.Ms -match '^\d+$'){$r.JitterMs=[math]::Abs($reply.RoundtripTime-[long]$r.Ms)}
                    if($r.Since){$r.LastGapSec=[int]([datetime]::UtcNow-$r.Since).TotalSeconds;$r.Since=$null}
                    $r.Stare='Răspunde';$r.Ms=[string]$reply.RoundtripTime;$r.UltimulRăspuns=Get-Date -Format HH:mm:ss
                }catch{if(!$r.Since){$r.Since=[datetime]::UtcNow};$r.JitterMs='—';$r.Lipsă++;$r.Stare='Fără răspuns';$r.Ms='—'}
                $r.Pierderi='{0:N1}%' -f (100*$r.Lipsă/$r.Trimise)
            }
            $state.tasks=@()
            if(!$state.active){$timer.Stop();return}
            $w.FindName('Devices').ItemsSource=@($state.stats.Values|Sort-Object IP)
            $w.FindName('Info').Text="Ultima citire: $(Get-Date -Format HH:mm:ss)"
        }
        if($state.active -and [datetime]::UtcNow -ge $state.next){
            $state.next=[datetime]::UtcNow.AddSeconds(10)
            try{
                foreach($address in $state.targets){
                    $ping=[Net.NetworkInformation.Ping]::new()
                    $state.tasks+=@{Address=$address;Ping=$ping;Task=$ping.SendPingAsync([ipaddress]$address,1250)}
                }
            }catch{& $stop;$w.FindName('Info').Text='ICMP indisponibil.'}
        }
    })
    try{
        if($Check){$w.Show();$w.UpdateLayout();$w.Close()}else{[void]$w.ShowDialog()}
    }finally{$timer.Stop();foreach($job in $state.tasks){$job.Ping.Dispose()}}
}
