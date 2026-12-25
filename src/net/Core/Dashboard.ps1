function Get-RouterExample {
    [pscustomobject]@{
        Device='DEMO';Stamp=[datetime]::UtcNow;Identity='EXEMPLU OFFLINE';Missing=@()
        Resource=@{'board-name'='MikroTik virtual';version='7.x';uptime='2d 03:24:15';'architecture-name'='arm64';cpu='ARM';'cpu-count'=4;'cpu-frequency'=1400;'cpu-load'=17;'total-memory'=1GB;'free-memory'=610MB}
        Health=@(@{name='cpu-temperature';value='44';type='°C'},@{name='voltage';value='24.1';type='V'})
        Interfaces=@(1..8|ForEach-Object{@{name="ether$_";type='ether';running=[string]($_ -ne 4);disabled='false';'rx-error'=[int]($_ -eq 6);'tx-error'=0;'link-downs'=1}})
        Links=@(1..8|Where-Object {$_ -ne 4}|ForEach-Object{@{name="ether$_";rate=if($_ -eq 3){'100Mbps'}else{'1Gbps'};'full-duplex'='true'}})
        Traffic=@(1..8|Where-Object {$_ -ne 4}|ForEach-Object{@{name="ether$_";'rx-bits-per-second'=3600000*$_;'tx-bits-per-second'=2100000*$_}})
        PoE=@(@{name='ether3';'poe-out-status'='powered-on';'poe-out-power'='6.4 W'})
    }
}
function Set-RouterButtons {
    $busy=[bool]$script:Worker
    $linked=[bool]$script:RouterLogin
    Update-PortChanges
    foreach($key in 'RouterConnect','UseGateway','RouterDemo','RouterAddress','RouterUser','RouterSecret','RouterPort'){
        (C $key).IsEnabled=(!$busy -and !$linked)
    }
    (C 'FieldNet').IsEnabled=!$busy
    (C 'RouterRefresh').IsEnabled=(!$busy -and $linked)
    (C 'RouterClear').IsEnabled=!$busy
    (C 'RouterReport').IsEnabled=(!$busy -and $linked -and $null -ne $script:RouterView)
}
function Clear-Router([string]$Reason='Introdu datele unui cont cu acces de citire. Parola nu se salvează pe disc.'){
    $script:Failures=0;$script:LongLog=[Collections.Generic.List[object]]::new()
    Reset-Telemetry
    $script:RouterClock.Stop()
    if($script:RouterLogin){$script:RouterLogin.Password.Dispose()}
    $script:RouterLogin=$null;$script:RouterView=$null;$script:RouterSampleUtc=$null;$script:RouterExample=$false
    $script:PortReference=$null;$script:PortCurrent=$null
    (C 'RouterSecret').Clear()
    (C 'RouterPorts').Children.Clear()
    (C 'RouterTable').ItemsSource=$null;(C 'RouterTable').Visibility='Collapsed'
    (C 'RouterModel').Text='Echipament neconectat'
    (C 'RouterState').Text='DECONECTAT'
    (C 'RouterSpecs').Text='Identitatea, resursele și porturile vor apărea aici după conectare.'
    foreach($key in 'Cpu','Memory','Uptime','Activity','Sensors'){(C "Router$key").Text='—'}
    (C 'RouterNote').Text='Viteza linkului este distinctă de traficul RX / TX.'
    (C 'RouterHint').Text=$Reason;(C 'RouterDetails').Text=''
    Set-RouterButtons
}
function Show-RouterData($Data,[switch]$Example){
    $v=if($Data.View){$Data.View}else{Get-RouterView $Data}
    $script:Failures=0
    Add-NetTimeline $Data $v
    $script:RouterView=$v
    $script:RouterSampleUtc=([datetime]$Data.Stamp).ToUniversalTime()
    $script:RouterExample=[bool]$Example
    $script:PortCurrent=New-PortReference $Data $v
    $priorSignal=$script:Signals.Count
    Add-Telemetry $Data $v $script:PortCurrent
    if($script:Signals.Count -gt $priorSignal -and (C 'Chime').IsChecked){[Media.SystemSounds]::Exclamation.Play()}
    if($Example){Set-NetStatus 'Exemplu offline   /   Date simulate, fără conexiune la router.'}
    (C 'RouterState').Text=if($Data.View){'SNMP   /   MANUAL'}elseif($Example){'SIMULARE'}else{'CONECTAT'}
    (C 'RouterHint').Text="$(if($Example){'Date simulate. Nicio conexiune.'}else{$Data.Device})   /   $($Data.Stamp.ToLocalTime().ToString('HH:mm:ss'))    $($v.Missing)"
    (C 'RouterModel').Text=$v.Name
    foreach($key in 'Specs','Cpu','Memory','Uptime','Activity','Note','Sensors'){(C "Router$key").Text=$v.$key}
    $list=C 'RouterPorts'
    $existing=@{}
    foreach($tile in $list.Children){$existing[$tile.Uid]=$tile}
    $list.Children.Clear()
    $table=C 'RouterTable'
    $selected=$table.SelectedItem.Port
    $table.ItemsSource=@($v.Ports)
    $table.Visibility=if($v.Ports.Count){'Visible'}else{'Collapsed'}
    (C 'RouterDetails').Text=''
    foreach($p in $v.Ports){
        if($p.Tip -eq 'ether'){
            $b=$existing[$p.Port]
            $fresh=$null -eq $b
            if($fresh){$b=[Windows.Controls.Button]::new()}
            $b.Content="$($p.Port)`n$($p.Viteză)"
            $b.Content+="`n↓ $($p.'RX Mbps')   ↑ $($p.'TX Mbps')"
            $b.Uid=$p.Port;$b.ToolTip="$($p.Port)   /   $($p.Stare)   /   $($p.Alertă)"
            $b.Width=126;$b.Height=88;
            if($p.Putere -ne '—'){$b.Content+=[Environment]::NewLine+[string]$p.Putere}
            $b.ToolTip+=[Environment]::NewLine+[string]$b.Content
            $b.Margin='0,1,8,7';$b.Padding=3
            $b.Foreground=Brush '#FFFFFF'
            $b.Background=Brush $(if($p.Alertă -ne '—'){'#A22C4A'}elseif($p.Stare -ne 'Activ'){'#52677C'}elseif($p.Port -like 'sfp*'){'#2256A2'}elseif($p.Viteză -match '^(10|100)\s*M'){'#88501C'}else{'#006E74'})
            $label=[Windows.Controls.TextBlock]::new()
            $label.Text=[string]$b.Content;$label.FontSize=12;$label.TextAlignment='Center';$label.Foreground='White'
            $chip=[Windows.Shapes.Path]::new()
            $chip.Data=[Windows.Media.Geometry]::Parse('M0 0 H42 V15 H30 V20 H12 V15 H0 Z M5 1 V8 M10 1 V8 M15 1 V8 M20 1 V8 M25 1 V8 M30 1 V8 M35 1 V8')
            $chip.Stroke='#E5F6F9';$chip.StrokeThickness=1.5;$chip.Fill='#0A1822';$chip.HorizontalAlignment='Center'
            $chip.Margin='0,2,0,3'
            $stack=[Windows.Controls.StackPanel]::new()
            $null=$stack.Children.Add($chip);$null=$stack.Children.Add($label)
            $b.Content=$stack;$b.Height=106
            [Windows.Automation.AutomationProperties]::SetName($b,$label.Text)
            if($fresh){$b.Add_Click({
                param($button,$e)
                $t=C 'RouterTable'
                $t.SelectedItem=$t.ItemsSource|Where-Object Port -eq $button.Uid|Select-Object -First 1
                $t.ScrollIntoView($t.SelectedItem)
            })}
            $null=$list.Children.Add($b)
        }
        if($p.Port -eq $selected){$table.SelectedItem=$p}
    }
    Update-PortLayout
    if($table.SelectedIndex -lt 0 -and $v.Ports.Count){$table.SelectedIndex=0}
    if(!$v.Ports.Count){Update-TrafficChart}
    Set-RouterButtons
    Set-RouterInterval
}
function Set-RouterInterval {
    $script:RouterClock.Stop()
    $index=(C 'RouterInterval').SelectedIndex
    if($index -gt 0 -and $script:RouterLogin -and $script:Failures -lt 4){
        $script:RouterClock.Interval=[timespan]::FromSeconds(@(0,10,30,60)[$index])
        $script:RouterClock.Start()
    }
}
function Start-RouterRead {
    if($script:Worker -or !$script:RouterLogin){return}
    $script:RouterClock.Stop()
    $ctx=[pscustomobject]@{Mode='Router';Label='RouterOS 7';Message='Citire prin HTTPS…'}
    (C 'RouterState').Text='CITIRE…'
    Start-PCMWorker Router $ctx {
        param($Engine,$Device,$Port,$Credential)
        . (Join-Path (Split-Path $Engine) 'Guard.ps1')
        $data=Invoke-CoreviaModule Router @{Device=$Device;Port=$Port;User=$Credential.UserName;Password=$Credential.GetNetworkCredential().Password} 65
        $data.Stamp=([datetime]$data.Stamp).ToUniversalTime()
        $data
    } @((Join-Path $script:CoreRoot 'RouterOS.ps1'),(C 'RouterAddress').Text.Trim(),[int](C 'RouterPort').Text,$script:RouterLogin)
    if(!$script:Worker){Clear-Router 'Citirea nu a putut porni.'}
}
function Update-PortLayout {
    $panel=C 'RouterPorts'
    if($panel.ActualWidth -le 0 -or !$panel.Children.Count){return}
    $columns=[math]::Max(1,[int][math]::Floor($panel.ActualWidth/130))
    $columns=[math]::Min($columns,$panel.Children.Count)
    $rows=[int][math]::Ceiling($panel.Children.Count/$columns)
    $columns=[int][math]::Ceiling($panel.Children.Count/$rows)
    $tileWidth=[math]::Min(176.0,[math]::Floor($panel.ActualWidth/$columns)-9)
    foreach($tile in $panel.Children){$tile.Width=[math]::Max(120.0,$tileWidth)}
}
function Initialize-RouterPanel {
    (C 'RouterPorts').Add_SizeChanged({param($source,$evt)if($evt.WidthChanged){Update-PortLayout}})
    (C 'ChartArea').ToolTip='Clic: zoom 15 / 60 citiri'
    (C 'ChartArea').Add_MouseLeftButtonUp({$script:FieldZoom=!$script:FieldZoom;Update-TrafficChart})
    $script:Failures=0;$script:LongLog=[Collections.Generic.List[object]]::new()
    Reset-Telemetry
    (C 'FieldNet').Add_Click({Show-FieldNet})
    (C 'Timeline').Add_Click({Show-NetTimeline})
    (C 'SignalHistory').Add_Click({Show-SignalHistory})
    $script:RouterClock=[Windows.Threading.DispatcherTimer]::new()
    $script:RouterClock.Add_Tick({if(!$script:Worker){Start-RouterRead}})
    (C 'RouterInterval').Add_SelectionChanged({Set-RouterInterval})
    (C 'RouterTable').Add_SelectionChanged({
        $p=(C 'RouterTable').SelectedItem
        foreach($tile in (C 'RouterPorts').Children){
            $tile.BorderThickness=if($tile.Uid -eq $p.Port){'2'}else{'1'}
            $tile.BorderBrush=Brush $(if($tile.Uid -eq $p.Port){'#7AFFF1'}else{'#35536D'})
        }
        Update-TrafficChart
        if($p){(C 'RouterDetails').Text="$($p.Port)   •   $($p.Stare)   /   $($p.Viteză)   /   Duplex: $($p.Duplex)   /   RX: $($p.'RX Mbps') Mbps   /   TX: $($p.'TX Mbps') Mbps   /   Erori: $($p.'Erori RX/TX')   /   PoE: $($p.PoE) $($p.Putere)"}
    })
    (C 'RouterClear').Add_Click({Clear-Router;Set-NetStatus 'Deconectat.'})
    (C 'RouterRefresh').Add_Click({Start-RouterRead})
    (C 'RouterDemo').Add_Click({Clear-Router;Show-RouterData (Get-RouterExample) -Example})
    (C 'OtherDevices').Add_Click({Select-NetPage 'OPS LAB';$script:OpsLabUi.Pages.SelectedIndex=1})
    (C 'UseGateway').Add_Click({
        $addresses=@(Get-CoreviaInterfaces|Where-Object Stare -eq Up|ForEach-Object{$_.Gateway -split ', '}|Where-Object{$_ -match '^\d+\.'}|Select-Object -Unique)
        (C 'RouterSecret').Clear()
        if($addresses.Count -eq 1){(C 'RouterAddress').Text=$addresses[0];(C 'RouterHint').Text='Confirmă că gateway-ul este echipamentul dorit înainte de conectare.'}
        elseif($addresses.Count){(C 'RouterHint').Text="Mai multe gateway-uri. Introdu manual unul dintre: $($addresses -join ', ')"}
        else{(C 'RouterHint').Text='Nu am găsit un gateway IPv4. Introdu adresa manual.'}
    })
    (C 'RouterConnect').Add_Click({
        $port=0;$device=(C 'RouterAddress').Text.Trim();$user=(C 'RouterUser').Text.Trim()
        if(![int]::TryParse((C 'RouterPort').Text,[ref]$port) -or !(Test-RouterEndpoint $device $port)){
            (C 'RouterHint').Text='Introdu un IPv4 sau un nume DNS fără https:// și un port între 1 și 65535.';return
        }
        if(!$user -or $user.Contains(':') -or !(C 'RouterSecret').SecurePassword.Length){
            (C 'RouterHint').Text='Completează utilizatorul și parola contului de citire.';return
        }
        $secret=(C 'RouterSecret').SecurePassword
        Clear-Router 'Citire RouterOS prin HTTPS…'
        $script:RouterLogin=[pscredential]::new($user,$secret)
        Start-RouterRead
    })
    (C 'RouterReport').Add_Click({
        if(!$script:RouterLogin -or !$script:RouterView){return}
        $v=$script:RouterView
        $summary=@((C 'RouterHint').Text,$v.Name,$v.Specs,"CPU: $($v.Cpu)   RAM: $($v.Memory)   Uptime: $($v.Uptime)",$v.Sensors,($v.Ports|Format-List|Out-String -Width 280)) -join "`n"
        if($script:PortReference){
            $summary+=[Environment]::NewLine+(C 'ChangeHint').Text
            if((C 'PortChanges').Items.Count){$summary+=[Environment]::NewLine+((C 'PortChanges').ItemsSource|Format-Table -AutoSize|Out-String -Width 280)}
        }
        $script:History.Add($summary);$script:Unsaved=$true
        Set-NetStatus 'Citire adăugată în Rezultate. Selectează Exportă sesiunea HTML pentru salvare.'
    })
    $script:Window.Add_Closed({$script:RouterClock.Stop();if($script:RouterLogin){$script:RouterLogin.Password.Dispose();$script:RouterLogin=$null}})
    Set-RouterButtons
}
