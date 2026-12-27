# Session measurements, never credentials. Each sample has an independent port map.
function Get-RateMbps($Now,$Before,[double]$Seconds){
    if($Seconds -le 0 -or "$Now" -notmatch '^\d+$' -or "$Before" -notmatch '^\d+$' -or [decimal]$Now -lt [decimal]$Before){return '—'}
    return '{0:N2}' -f (([decimal]$Now-[decimal]$Before)*8/1000000/[decimal]$Seconds)
}
function Get-SensorCelsius($S){
    if($S.Tip -ne 8 -or $S.Status -ne 1 -or $S.Scale -notin 1..17 -or "$($S.Precision)" -notmatch '^\d+$' -or $S.Precision -gt 9 -or "$($S.Valoare)" -notmatch '^-?\d+$' -or [math]::Abs([double]$S.Valoare) -gt 1000000000){return}
    $temp=[double]$S.Valoare*[math]::Pow(10,(3*([int]$S.Scale-9)-[int]$S.Precision))
    if($temp -ge -273.15 -and $temp -lt 1000){return ('{0} {1:N1} °C' -f $S.Senzor,$temp)}
}
function ConvertTo-SnmpDashboard($Item,$Previous){
    $s=$Item.SnmpSummary
    $identity="SNMP $($s.Țintă):$($s.Port)"
    $stamp=$Item.CompletedAt.ToUniversalTime()
    $uptime=($Item.SnmpSystem|Where-Object Câmp -eq SysUpTime|Select-Object -First 1).Valoare
    $name="$($s.Nume)   /   $identity"
    $matchesDevice=$Previous -and $Previous.Device -eq $identity -and $Previous.View.Name -eq $name
    $elapsed=if($matchesDevice -and ($null -eq $uptime -or [double]$uptime -ge [double]$Previous.Uptime)){($stamp-$Previous.Stamp).TotalSeconds}else{0}
    $bytes=@{}
    $ports=@(foreach($row in $Item.SnmpInterfaces){
        $label="$($row.Index) · $($row.Interfață)"
        $bytes[$label]=@{Rx=$row.RxBytes;Tx=$row.TxBytes}
        $old=if($elapsed -gt 0){$Previous.Counters[$label]}
        $err=foreach($v in $row.EroriIntrare,$row.EroriIeșire){if("$v" -match '^\d+$'){$v}else{'—'}}
        [pscustomobject][ordered]@{
            Port=$label;Tip='SNMP';Stare=if($row.PSObject.Properties['AdminState'] -and $row.AdminState -eq 2){'Dezactivat'}else{switch($row.Stare){'Up'{'Activ'}'Down'{'Inactiv'}default{'—'}}}
            Viteză=if($row.VitezăMbps -gt 0){"$($row.VitezăMbps) Mbps"}else{'—'}
            'RX Mbps'=Get-RateMbps $row.RxBytes $old.Rx $elapsed
            'TX Mbps'=Get-RateMbps $row.TxBytes $old.Tx $elapsed
            'Erori RX/TX'=$err -join ' / ';PoE='—';Putere='—';Duplex='—';MAC='—';Deconectări='—'
        }
    })
    $temps=@(foreach($sensor in $Item.SnmpSensors){Get-SensorCelsius $sensor})
    $hw=$Item.SnmpPhysicalInventory|Where-Object Model|Select-Object -First 1
    $desc=($Item.SnmpSystem|Where-Object Câmp -eq SysDescr|Select-Object -First 1).Valoare
    $view=[pscustomobject]@{
        Device=$identity;Name=$name;Specs="$($hw.Producător) $($hw.Model)   $desc";Cpu='—';Memory='—';Missing=''
        Uptime=if("$uptime" -match '^\d+(\.\d+)?$'){[timespan]::FromSeconds($uptime).ToString('d\.hh\:mm\:ss')}else{'—'}
        Activity="$(@($ports|Where-Object Stare -eq 'Activ').Count) / $($ports.Count)"
        Sensors=if($temps.Count){$temps -join '    •    '}else{'Temperaturi indisponibile'}
        Ports=$ports;Note='SNMP   /   Selectează un rând. Pentru Mbps repetă citirea Extended în OPS LAB. PoE are index separat modul.port.'
    }
    [pscustomobject]@{View=$view;Device=$identity;Stamp=$stamp;Missing=@();Counters=$bytes;Uptime=$uptime;Sources=@($Item.SnmpPoe)}
}
function Get-PowerSummary($Data,$View){
    if($Data.View){
        $known=@($Data.Sources|Where-Object {"$($_.Detectare)" -match '^[1-6]$'})
        if(!$known.Count){return 'PoE   /   stare indisponibilă'}
        $feeding=@($known|Where-Object Detectare -eq 3)
        $faults=@($known|Where-Object {$_.Detectare -in 4,6})
        return "PoE   /   $($feeding.Count) din $($known.Count) alimentează   •   $($faults.Count) defecte   •   putere în W indisponibilă"
    }
    $watts=0.0;$count=0;$states=0
    foreach($p in $View.Ports){
        if($p.PoE -eq 'powered-on'){$states++}
        if($p.Putere -match '^\s*(\d+(?:[.,]\d+)?)\s*(m?W)\s*$'){
            $power=[double]$Matches[1].Replace(',','.')
            if($Matches[2] -eq 'mW'){$power/=1000}
            $watts+=$power;$count++
        }
    }
    if(!$count -and !$states){return 'PoE   /   date indisponibile'}
    if(!$count){return "PoE   /   $states alimentate   •   consum indisponibil"}
    return ('PoE   /   porturi alimentate: {0}   •   consum raportat: {1:N1} W   •   porturi măsurate: {2}' -f $states,$watts,$count)
}

function Reset-Telemetry{
    $script:PointPool=$null
    if($script:Studio){$script:Studio.Clients=@();$script:Studio.Port=''}
    (C 'ChartArea').Children.Clear()
    $script:Samples=[Collections.Generic.List[object]]::new()
    $script:Signals=[Collections.Generic.List[object]]::new()
    $script:SnmpReading=$null
    (C 'Telemetry').Visibility='Collapsed'
    (C 'Alarm').Text=''
    (C 'Power').Text=''
    (C 'SignalHistory').IsEnabled=$false
}
function Add-Telemetry($Data,$View,$Current){
    $power=Get-PowerSummary $Data $View
    (C 'Power').Text=$power
    $time=$Data.Stamp.ToLocalTime().ToString('HH:mm:ss')
    if($script:Samples.Count){
        $prior=$script:Samples[-1].Ports
        if($prior.Device -ne $Current.Device -or $prior.Label -ne $Current.Label){
            $script:Samples.Clear();$script:Signals.Clear();$script:PortReference=$null
        }elseif($prior.Rows.Count -and $Current.Rows.Count){
            foreach($change in (Compare-PortReference $prior $Current)){
                if($change.Indicator -in 'Stare','Viteză','PoE' -or $change.Diferență -like '+*'){
                    $script:Signals.Add([pscustomobject]@{Ora=$time;Port=$change.Port;Indicator=$change.Indicator;Anterior=$change.Referință;Acum=$change.Acum})
                    if($script:Signals.Count -gt 100){$script:Signals.RemoveAt(0)}
                }
            }
        }
    }
    $script:Samples.Add([pscustomobject]@{Time=$time;Ports=$Current;Cpu=$View.Cpu;Ram=$View.Memory;Temp=$View.Sensors;PoE=$power})
    if($script:Samples.Count -gt 60){$script:Samples.RemoveAt(0)}
    (C 'SignalHistory').IsEnabled=$true
    (C 'Alarm').Text=if($script:Signals.Count){
        $last=$script:Signals[-1]
        "$($script:Signals.Count) evenimente   /   Ultimul la $($last.Ora)   •   $($last.Port)   •   $($last.Indicator): $($last.Anterior) → $($last.Acum)"
    }else{'Fără schimbări detectate între citiri.'}
}
function Update-TrafficChart{
    $p=(C 'RouterTable').SelectedItem
    $canvas=C 'ChartArea'
    if(!$script:PointPool){$script:PointPool=[Collections.Generic.List[object]]::new()}
    $dotIndex=0
    $canvas.Children.Clear()
    if(!$p){(C 'Telemetry').Visibility='Collapsed';return}
    (C 'Telemetry').Visibility='Visible'
    $max=0.1
    $series=@{}
    foreach($key in 'RX Mbps','TX Mbps'){
        $series[$key]=@{}
        for($i=0;$i -lt $script:Samples.Count;$i++){
            $port=$script:Samples[$i].Ports.Rows[[string]$p.Port]
            $value=0.0
            if($port -and [double]::TryParse([string]$port.$key,[ref]$value)){
                $series[$key][$i]=$value;$max=[math]::Max($max,$value)
            }
        }
    }
    $n=$script:Samples.Count
    $start=if($script:FieldZoom){[math]::Max(0,$n-15)}else{0}
    foreach($key in $series.Keys){
        $paint=Brush $(if($key -eq 'RX Mbps'){'#55E5C5'}else{'#6DB5FF'})
        $line=$null
        for($i=$start;$i -lt $n;$i++){
            if(!$series[$key].ContainsKey($i)){$line=$null;continue}
            if(!$line){
                $line=[Windows.Shapes.Polyline]::new();$line.Stroke=$paint;$line.StrokeThickness=2.8
                $null=$canvas.Children.Add($line)
            }
            $x=6+788*($i-$start)/[math]::Max(1,($n-$start-1));$y=88-80*$series[$key][$i]/$max
            $line.Points.Add([Windows.Point]::new($x,$y))
            if($dotIndex -ge $script:PointPool.Count){
                $newDot=[Windows.Shapes.Ellipse]::new();$newDot.Width=6;$newDot.Height=6
                $script:PointPool.Add($newDot)
            }
            $dot=$script:PointPool[$dotIndex];$dotIndex++;$dot.Fill=$paint
            [Windows.Controls.Canvas]::SetLeft($dot,$x-3);[Windows.Controls.Canvas]::SetTop($dot,$y-3)
            $dot.ToolTip="$($script:Samples[$i].Time)   /   $key   $($series[$key][$i])"
            $null=$canvas.Children.Add($dot)
        }
    }
    $canvas.Parent.Visibility=if($canvas.Children.Count){'Visible'}else{'Collapsed'}
    (C 'ScaleLabel').Text=if($canvas.Children.Count){"$($p.Port)    /    $($n-$start) din 60 citiri · clic pentru zoom    •    scară 0 – $max Mbps    •    axă: citiri succesive"}else{'Trafic indisponibil pentru acest port.'}
}
function Show-SignalHistory([switch]$Check){
    $body=@'
<TextBlock Name="Source" Style="{StaticResource Section}"/>
<DataGrid Name="Measurements" Height="218"/>
<TextBlock Text="Schimbări de stare, viteză, PoE și creșteri ale contoarelor   /   ultimele 100" Style="{StaticResource Section}"/>
<DataGrid Name="Events" Height="146"/>
<TextBlock Name="PoEHeading" Style="{StaticResource Section}" Text="PoE SNMP   /   modul.port"/>
<DataGrid Name="Modules" Height="130"/>
'@
    $w=New-CoreviaDarkWindow $script:Window $script:ToolRoot 'Istoric sesiune' $body 990 750
    $port=(C 'RouterTable').SelectedItem.Port
    $w.FindName('Source').Text="$($script:RouterView.Name)    /    $port    •    la deschidere"
    $w.FindName('Measurements').ItemsSource=@(foreach($sample in $script:Samples){
        $row=if($port){$sample.Ports.Rows[[string]$port]}
        [pscustomobject]@{Ora=$sample.Time;Stare=$row.Stare;'RX Mbps'=$row.'RX Mbps';'TX Mbps'=$row.'TX Mbps';CPU=$sample.Cpu;RAM=$sample.Ram;Senzori=$sample.Temp;PoE=$sample.PoE}
    })
    $w.FindName('Events').ItemsSource=$script:Signals.ToArray()
    if($script:SnmpReading.Sources.Count){
        $w.FindName('Modules').ItemsSource=@(foreach($item in $script:SnmpReading.Sources){
            [pscustomobject]@{Index=$item.Index;Stare=switch($item.Detectare){1{'Oprit'}2{'Caută'}3{'Alimentează'}4{'Defect'}5{'Test'}6{'Alt defect'}default{'—'}}}
        })
    }else{$w.FindName('Modules').Visibility='Collapsed';$w.FindName('PoEHeading').Visibility='Collapsed'}
    if($Check){$w.Show();$w.UpdateLayout();$w.Close();return}
    [void]$w.ShowDialog()
}
