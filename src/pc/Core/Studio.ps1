# Local connected workspace. Read-only unless the user explicitly saves a snapshot.
$script:StudioRoot=$PSScriptRoot
$script:ProjectFolder=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Corevia\Field-Toolkit\9'
$script:Studio=@{Grid=@{};Clients=@();Clocks=@{};Video=$null;Job=$null;Topic=0;Preset="";Input=$null;Pad=$null;Sizes=@();Project='';Source='';Port='';History=@();Frame=$null;High=$false;Window=$null;Data=$null;Plan=@{};Live=$false;Points=@();Page='';Last='';LastSave=[datetime]::MinValue}
. "$PSScriptRoot/Session93.ps1"
. "$PSScriptRoot/Quality96.ps1"
$script:Studio+=@{DbTask=$null;Paused=@();Incidents=@();Technical=$false;Checks=$null;ClickAt=[datetime]::MinValue;ClickId=''}
$script:Studio+=@{LastCpuTime=$null;CpuTime=0;Duration=0;Gaps=0;Errors=0;Detail='';MaxDelay=0;PreviousTick=$null;Poll=$null;Cursor=0L;Counters=@{};Profile='Balanced';MotionLevel='Full';Ages=@();LastNet='';LastWait='';Retry=0;Due=[datetime]::MinValue;Health=$null}
$script:Studio+=@{TotalsTask=$null;TotalsName='';TotalsView=$null}
function Initialize-ProjectStore {
    if('Corevia.ProjectStore' -as [type]){return}
    $refs=if($PSVersionTable.PSVersion.Major -ge 7){'System.Security.Cryptography.ProtectedData','System.Security.Cryptography','System.Collections','System.Runtime.InteropServices'}else{'System.Security','System.Core','System'}
    Add-Type -Path "$script:StudioRoot/ProjectStore.cs" -ReferencedAssemblies $refs -ErrorAction Stop
}
function Read-StudioEvents($name){
    Initialize-ProjectStore
    foreach($row in [Corevia.ProjectStore]::Read($script:ProjectFolder,$name)){
        $row|ConvertFrom-Json -ErrorAction Stop
    }
}
function Save-StudioEvent($name,$entry){
    Initialize-ProjectStore
    if([string]::IsNullOrWhiteSpace($name)){throw (DeskText 'Enter a project name.' 'Introdu numele proiectului.')}
    $json=$entry|ConvertTo-Json -Depth 7 -Compress
    if($entry.App -eq 'Camera' -and $entry.Device -ne $entry.Data.Address){
        $null=[Corevia.ProjectStore]::Camera($script:ProjectFolder,$name,$entry.Device,$json)
    }else{$null=[Corevia.ProjectStore]::Access($script:ProjectFolder,$name,$json)}
}
function Get-SymptomRoutes($app,$query){
    $s=ConvertTo-DeskQuery $query
    switch($app){
        PC {
            if($s -match '(porn|boot|start)'){return 'Boot','Startup','Studio'}
            if($s -match 'incalz|overheat|temperat|fierbinte|hot'){return 'Studio','Health','StoragePro'}
            if($s -match 'slow|lent|greu|bloche|crash|restart|freez'){return 'Studio','Slow','Timeline','RecordPC'}
            if($s -match 'spatiu|space|full disk|disc plin'){return 'Space','Studio','StoragePro'}
        }
        Net {
            if($s -match 'pierde|drop|switch|port|flap|cade'){return 'Studio','Diagnose','@history','Watch'}
            if($s -match 'internet|wifi|wi-fi|offline|dns'){return 'Studio','RecordNet','Wan','@dash'}
        }
        Camera {
            if($s -match 'noapt|night|intuneric|infrared|offline|raspunde|drop|camera|discon'){return 'Studio','@list','HealthCam','@capacity'}
            if($s -match 'blur|clar|focus|imagine|image'){return '@live','Studio','Imaging'}
        }
    }
}
function Measure-StudioPC($sample){
    $score=0;$possible=0;$count=0
    $rows=foreach($rule in @(@('Free',10,25,'Space'),@('Memory',90,15,'Slow'),@('Load',90,10,'Slow'),@('Drivers',1,15,'Drivers'),@('Crashes',1,15,'Timeline'),@('Reboot',1,5,'UpdateCheck'),@('Battery',65,15,'Laptop'))){
        $key,$limit,$cost,$action=$rule
        $value=$sample.$key
        $flag=$false
        if($null -ne $value){
            $count++;$possible+=$cost
            $flag=if($key -in 'Free','Battery'){$value -lt $limit}else{$value -ge $limit}
            if($flag){$score+=$cost}
        }
        [pscustomobject]@{Metric=$key;Value=$value;Penalty=if($flag){$cost}else{0};Limit=$limit;Route=$action}
    }
    [pscustomobject]@{Rows=@($rows);Coverage=$count;Score=if($count -ge 3){[math]::Round(100*(1-$score/$possible))}}
}
function Get-StudioSample{
    switch($script:LookApp){
        PC {
            if(!$script:Studio.Data){throw (DeskText 'Run the local check first.' 'Rulează întâi verificarea locală.')}
            $data=$script:Studio.Data
            $result=Measure-StudioPC $data
            $summary="CPU $($data.Load)%   RAM $($data.Memory)%   SSD/HDD $($data.Free)%   /   $($result.Score) pts"
            $id=[Environment]::MachineName
        }
        Net {
            if(!$script:RouterView -or $script:RouterExample -or $script:Failures -or ! $script:RouterSampleUtc -or ([datetime]::UtcNow-$script:RouterSampleUtc).TotalSeconds -gt 90){throw (DeskText 'A fresh, non-demo reading is required.' 'Este necesară o citire recentă, fără simulare.')}
            $id=Get-Asset96 $script:RouterView Net
            $data=@(foreach($row in $script:RouterView.Ports){[pscustomobject]@{Uptime=(Read-Field96 $script:RouterView 'Uptime');Name=$row.Port;State=$row.Stare;Speed=$row.Viteză;Errors=$row.'Erori RX/TX';Downs=$row.Deconectări;Power=$row.Putere;Rx=$row.'RX Mbps';Tx=$row.'TX Mbps'}})
            $summary="$($script:RouterView.Activity)   /   $($script:RouterView.Sensors)"
        }
        Camera {
            $device=Get-SelectedDevice
            if(!$device){throw (DeskText 'Select a camera first.' 'Selectează întâi o cameră.')}
            $id=Get-Asset96 $device Camera
            $data=[pscustomobject]@{Address=$device.IP;Vendor=$device.Producator;Mac=$device.MAC;State=$device.Stare;Switch=$script:Studio.Source;Port=$script:Studio.Port}
            $summary="$($device.Producator)   $($device.IP)   /   $($device.Stare)"
        }
    }
    [pscustomobject]@{Utc=[datetime]::UtcNow.ToString('o');App=$script:LookApp;Device=$id;Summary=$summary;Data=$data}
}
function Get-LinkStats($history,$source,$port){
    $samples=@(foreach($e in $history){
        if($e.App -eq 'Net' -and $e.Device -eq $source){
            $r=$e.Data|Where-Object Name -eq $port|Select-Object -First 1
            if($r){[pscustomobject]@{Stamp=$e.Utc;Row=$r}}
        }
    })
    $edges=0;$drops=0;$speed=0;$errors=0;$restarts=0;$resets=0
    for($i=1;$i -lt $samples.Count;$i++){
        $a=$samples[$i-1].Row;$b=$samples[$i].Row
        $up=Get-UpSeconds96 (Read-Field96 $a Uptime)
        $prior=Get-UpSeconds96 (Read-Field96 $b Uptime)
        if($null -ne $up -and $null -ne $prior -and $up -lt $prior){$restarts++;continue}
        if("$($a.Downs)" -match '^\d+$' -and "$($b.Downs)" -match '^\d+$' -and [double]$a.Downs -lt [double]$b.Downs){$resets++}
        if($a.State -in 'Activ','Inactiv' -and $b.State -in 'Activ','Inactiv' -and $a.State -ne $b.State){$edges++}
        if($a.Speed -match '\d' -and $b.Speed -match '\d' -and $a.Speed -ne $b.Speed){$speed++}
        if("$($a.Downs)" -match '^\d+$' -and "$($b.Downs)" -match '^\d+$'){$drops+=[math]::Max(0.0,([double]$a.Downs-[double]$b.Downs))}
        $x=$a.Errors -split '/';$y=$b.Errors -split '/'
        if($x.Count -eq 2 -and $y.Count -eq 2){foreach($k in 0,1){if($x[$k].Trim() -match '^\d+$' -and $y[$k].Trim() -match '^\d+$'){$errors+=[math]::Max(0.0,([double]$x[$k]-[double]$y[$k]))}}}
    }
    [pscustomobject]@{Restarts=$restarts;Resets=$resets;Samples=$samples;Edges=$edges;Drops=$drops;Changes=$speed;Errors=$errors;Flag=($edges -ge 3 -or $drops -ge 2 -or $errors -gt 0)}
}
function Add-StationLabel($text,$kind=0,$parent=$script:Studio.Body){
    $s=$script:Studio
    $size=if($kind -eq 1){21}elseif($kind -eq 2){16}else{14}
    $color=if($kind -eq 1){[Corevia.Skin]::Highlight}elseif($kind -eq 3){'#FFC675'}else{[Corevia.Skin]::Ink}
    $tb=New-DeskLabel ([string]$text) ($size+$(if($s.High){3}else{0})) $color
    if($kind){$tb.FontWeight='SemiBold'}
    $tb.Margin='8,8,8,4'
    [void]$parent.Children.Add($tb)
}
function New-StationRow {
    $panel=[Windows.Controls.WrapPanel]::new()
    $panel.Margin='2,5'
    [void]$script:Studio.Body.Children.Add($panel)
    return $panel
}
function Add-StationAction($parent,$text,$id,$tip=''){
    $b=[Windows.Controls.Button]::new()
    $b.Template=$script:Desk.Template;$b.Uid=$id;$b.Content=$text
    $b.FontSize=if($script:Studio.High){17}else{[math]::Min(20,14*[Corevia.Look]::Current.Zoom/100.0)}
    $b.Padding=if($script:Studio.High){'18,15'}else{[Windows.Thickness]::new(14,(10+[Corevia.Look]::Current.Gap),14,(10+[Corevia.Look]::Current.Gap))}
    $b.Background=[Corevia.Skin]::Elevated;$b.BorderBrush=[Corevia.Skin]::LineColor
    $b.Foreground=[Corevia.Skin]::Ink;$b.Margin=4;$b.FontWeight='SemiBold'
    if($tip){$b.ToolTip=$tip}
    $b.Add_Click({param($source,$evt)
        $s=$script:Studio
        if($source.Uid -eq $s.ClickId -and ([datetime]::UtcNow-$s.ClickAt).TotalMilliseconds -lt 500){return}
        $s.ClickAt=[datetime]::UtcNow;$s.ClickId=$source.Uid
        try{Invoke-Station $source.Uid}catch{Set-StudioFailure $_}
    })
    [void]$parent.Children.Add($b)
}
function Add-StationMeter($text,$value,$max=100){
    Add-StationLabel $text 2
    $bar=[Windows.Controls.ProgressBar]::new();$bar.Maximum=[math]::Max(.01,$max)
    $bar.Value=[math]::Max(0,[double]$value);$bar.Height=6;$bar.Margin='8,1,8,8'
    $bar.Foreground=[Corevia.Skin]::Highlight;$bar.Background=[Corevia.Skin]::Elevated
    [void]$script:Studio.Body.Children.Add($bar)
}
function New-StationInput($parent,$label,$value){
    $tb=[Windows.Controls.TextBox]::new()
    $tb.Text=$value;$tb.Margin=4;$tb.Padding='10,8';$tb.Width=190;$tb.FontSize=15
    $tb.ToolTip=$label;$tb.MaxLength=64;$tb.Background=[Corevia.Skin]::Tile;$tb.Foreground=[Corevia.Skin]::Ink
    $tb.BorderBrush=[Corevia.Skin]::Highlight;$tb.CaretBrush=[Corevia.Skin]::Ink
    [Windows.Automation.AutomationProperties]::SetName($tb,$label)
    [void]$parent.Children.Add($tb)
    return $tb
}
function Add-StationShortcuts($ids){
    $row=New-StationRow
    foreach($id in $ids){
        $item=$script:Desk.Items[$id]
        if($item){Add-StationAction $row (DeskText $item.En $item.Ro) "go:$id"}
    }
}
function Start-StationCheck($mode,$path=''){
    $s=$script:Studio
    if($s.Job){return}
    $s.Mode=$mode
    $ps=[powershell]::Create()
    try{
        [void]$ps.AddCommand("$script:StudioRoot/StudioPC.ps1").AddArgument($script:StudioRoot).AddArgument($Edition).AddArgument($mode).AddArgument($path)
        $s.Handle=$ps.BeginInvoke();$s.Job=$ps;$s.Start=[datetime]::UtcNow
        $s.Busy.Visibility='Visible'
        $s.Notice.Text=DeskText 'Reading local data…' 'Se citesc datele locale…'
    }catch{$ps.Dispose();throw}
}
function Stop-StationCheck{
    $s=$script:Studio
    if($s.Job){
        if(!$s.Handle.IsCompleted){[void]$s.Job.BeginStop($null,$null)}
        $s.Job.Dispose();$s.Job=$null
    }
    $s.Busy.Visibility='Collapsed'
}
function Show-StationPC {
    $s=$script:Studio
    Add-StationLabel (DeskText 'Workstation health' 'Starea calculatorului') 1
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Run local check' 'Verifică acest PC') 'Audit'
    Add-StationAction $bar (DeskText 'Before / After' 'Înainte / După') 'Compare'
    Add-StationAction $bar (DeskText 'Thermal center' 'Temperaturi') 'Sensors'
    Add-StationAction $bar 'BSOD   /   USB   /   GPU' 'Evidence'
    Add-StationAction $bar (DeskText 'Folder sizes' 'Spațiu pe foldere') 'Sizes'
    Add-StationAction $bar (DeskText 'Screen & keys' 'Ecran și taste') 'InputTest'
    Add-StationAction $bar 'WinUtil' 'go:@win'
    if(!$s.Data){
        Add-StationLabel (DeskText 'Read-only snapshot. Results stay in memory until you save them to a project.' 'Verificare fără modificări. Rezultatele rămân în memorie până când le salvezi într-un proiect.')
        Add-StationShortcuts 'Boot','StartupSettings','Drivers','StoragePro','Laptop','Peripheral','Usb','Timeline','UpdateCheck'
        return
    }
    $x=$s.Data;$health=Measure-StudioPC $x
    $score=if($null -eq $health.Score){'—'}else{$health.Score}
    Add-StationLabel "$score / 100     ·     $($health.Coverage) / 7     ·     $($x.Stamp)" 1
    Add-StationLabel (DeskText 'Indicator, not a hardware verdict. Only known checks count. Normalize deductions by available points. One CPU sample is not a trend.' 'Indicator orientativ. Punctele se raportează doar la verificările disponibile. Un singur eșantion CPU nu indică o tendință.')
    $labels=@{Free=(DeskText 'Free space %' 'Spațiu liber %');Memory='RAM %';Load='CPU %';Drivers=(DeskText 'Device errors' 'Erori dispozitive');Crashes=(DeskText 'System events • 7 days' 'Evenimente sistem • 7 zile');Reboot=(DeskText 'Restart pending' 'Repornire necesară');Battery=(DeskText 'Battery capacity %' 'Capacitate baterie %')}
    foreach($r in $health.Rows|Sort-Object Penalty -Descending){
        $v=if($null -eq $r.Value){'—'}else{$r.Value}
        $op=if($r.Metric -in 'Free','Battery'){'<'}else{'≥'}
        $detail="$($labels[$r.Metric])    $v    /    $op $($r.Limit)"
        if($r.Penalty){$detail+="     −$($r.Penalty)"}
        $item=$script:Desk.Items[$r.Route]
        $row=New-StationRow
        Add-StationLabel $detail $(if($r.Penalty){3}else{0}) $row
        $row.Children[0].Width=288
        Add-StationAction $row (DeskText $item.En $item.Ro) "go:$($r.Route)"
    }
    Add-StationLabel (DeskText 'Top CPU processes • current sample' 'Procese CPU • eșantion curent') 2
    Add-StationLabel ($x.Top -join '    /    ')
    foreach($line in @($x.Events)+@($x.Devices)+@($x.Updates)){if($line){Add-StationLabel $line 3}}
    if($x.BootSeconds){Add-StationLabel "Boot   /   $($x.BootSeconds) s" 2}
}
function Show-StationNet {
    $s=$script:Studio
    Add-StationLabel 'Virtual Switch    /    NET OPS' 1
    $opts=New-StationRow
    Add-StationAction $opts (DeskText 'Wi-Fi heatmap' 'Hartă Wi-Fi') 'Heatmap'
    Add-StationAction $opts (DeskText 'Link quality & incidents' 'Calitate și incidente') 'Quality'
    if($script:RouterView){Add-StationAction $opts (DeskText 'Traffic & PoE history' 'Istoric trafic și PoE') 'Traffic'}
    if(!$script:RouterView){
        Add-StationLabel (DeskText 'Connect an authorized device or try eight simulated ports.' 'Conectează un echipament autorizat sau încearcă cele opt porturi simulate.')
        Add-StationShortcuts '@dash','@demo','@other','RecordNet','Watch'
        return
    }
    $v=$script:RouterView
    $stale=(!$script:RouterSampleUtc -or $script:Failures -or ([datetime]::UtcNow-$script:RouterSampleUtc).TotalSeconds -gt 90)
    $prefix=if($script:RouterExample){'DEMO'}elseif($stale){DeskText 'STALE' 'DATE VECHI'}else{'LIVE'}
    $title=if($script:RouterExample){'MikroTik / RouterOS 7'}else{$v.Name}
    Add-StationLabel "$prefix   /   $title   ·   $($v.Activity)   ·   $($v.Sensors)" $(if($stale){3}else{2})
    $ports=[Windows.Controls.Primitives.UniformGrid]::new()
    $ports.Columns=if($s.Window.Width -gt 790){4}else{2}
    $ports.Add_SizeChanged({param($source,$evt)
        $cols=if($source.ActualWidth -gt 1640){8}elseif($source.ActualWidth -gt 768){4}elseif($source.ActualWidth -gt 412){2}else{1}
        if($source.Columns -ne $cols){$source.Columns=$cols}
    })
    [void]$s.Body.Children.Add($ports)
    $i=0
    foreach($p in $v.Ports){
        $events=@($script:Signals|Where-Object {$_.Port -eq $p.Port -and $_.Indicator -eq 'Stare'}).Count
        $warn=$events -ge 3
        $paint=if($warn){'#FFBD59'}elseif($p.Stare -ne 'Activ'){'#A3ADBE'}elseif($p.Viteză -match '^(10|100)\s*M'){'#FFCB77'}elseif($p.Viteză -match '^(2[.,]5|5|10|25|40|100)\s*G'){'#CBADFF'}else{'#60E5AE'}
        $extra=if($warn){"FLAP ×$events"}else{$p.Putere}
        $stateText=if([Corevia.FieldLanguage]::English){switch($p.Stare){Activ{'UP'} Inactiv{'DOWN'} Dezactivat{'DISABLED'} default{$p.Stare}}}else{$p.Stare}
        Add-StationAction $ports "$($p.Port)   •   $stateText`n$($p.Viteză)    $extra" "port:$i" (DeskText 'Inspect this port' 'Inspectează portul')
        $b=$ports.Children[$i];$b.BorderBrush=$paint;$b.Foreground=$paint;$b.MinWidth=145;$b.MinHeight=72
        if($p.Port -eq $s.Port){$b.BorderThickness=3;$b.Background=[Corevia.Skin]::Tile}
        $i++
    }
    $sel=$v.Ports|Where-Object Port -eq $s.Port|Select-Object -First 1
    if($sel){
        Add-StationLabel "$($sel.Port)    /    $($sel.Viteză)   •   PoE $($sel.PoE)  $($sel.Putere)   •   MAC (interface) $($sel.MAC)" 2
        Add-StationLabel "RX / TX   $($sel.'RX Mbps') / $($sel.'TX Mbps') Mbps   •   $(DeskText 'Errors' 'Erori') RX/TX   $($sel.'Erori RX/TX')   •   $(DeskText 'Link down' 'Deconectări')   $($sel.Deconectări)"
        foreach($client in $s.Clients|Where-Object Port -eq $sel.Port|Select-Object -First 12){Add-StationLabel "VLAN $($client.VLAN)    •    $($client.IP)    /    $($client.MAC)    $($client.Nume)"}
        if(!$s.Clients.Count){Add-StationLabel (DeskText 'Read Port topology to show observed clients. An uplink can have multiple clients.' 'Citește Topologie pe porturi pentru clienți observați. Pe un uplink pot exista mai mulți clienți.')}
        foreach($ev in @($script:Signals|Where-Object Port -eq $sel.Port|Select-Object -Last 8)){Add-StationLabel "$($ev.Ora)   $($ev.Indicator)    $($ev.Anterior)  →  $($ev.Acum)"}
    }
    Add-StationLabel (DeskText 'FLAP = at least three observed state changes in the current event buffer. Interface MAC is not the client address.' 'FLAP = cel puțin trei schimbări de stare în istoricul curent. MAC-ul interfeței nu este adresa clientului.')
    Add-StationShortcuts 'Power','Map','Matrix','@history','@timeline','Bandwidth','Watch','RecordNet'
}

function Show-StationCamera {
    $s=$script:Studio
    $d=Get-SelectedDevice
    Add-StationLabel (DeskText 'Camera · installation desk' 'Cameră · instalare') 1
    if(!$d){
        Add-StationLabel (DeskText 'Select a device first. An address alone does not prove a camera is new.' 'Selectează întâi dispozitivul. IP-ul implicit nu confirmă că aparatul este nou.')
        Add-StationShortcuts '@list','@capacity','@profile'
        return
    }
    $key=Get-WebSessionKey $d
    $inv=$script:InventoryCache[$key]
    Add-StationLabel "$($d.Producator)   •   $($d.IP)   /   $($d.MAC)" 2
    if($inv){Add-StationLabel "$($inv.Model)    /    Firmware   $($inv.Firmware)"}
    else{Add-StationLabel (DeskText 'Read device info from the inventory for model and firmware.' 'Citește datele dispozitivului în inventar pentru model și firmware.')}
    if($s.Video -and $s.Video.Key -eq $key){
        Add-StationLabel (DeskText 'ONVIF • last configured values, not measured throughput' 'ONVIF • ultimele valori configurate, nu trafic măsurat') 2
        foreach($prof in $s.Video.Rows){Add-StationLabel "$($prof.Nume)    $($prof.Codec)    $($prof.Resolution)   $($prof.FPS) FPS    $($prof.Kbps) kbps"}
    }
    foreach($clock in $s.Clocks.Values){Add-StationLabel "$($clock.IP)   /   UTC  $($clock.OraUTC)    Δ $($clock.DiferențăSecunde) s" $(if([math]::Abs($clock.DiferențăSecunde) -gt 30){3}else{0})}
    $native=$d.Producator -in 'Dahua','Hikvision'
    Add-StationLabel (DeskText 'Compatibility • driver availability, not a successful handshake' 'Compatibilitate • drivere disponibile, nu conectare confirmată') 2
    Add-StationLabel ("WebView2   /   ONVIF   •   "+(DeskText 'Verify on device' 'Verifică pe dispozitiv')+"     |     API   /   "+$(if($native){$d.Producator}else{'—'}))
    Add-StationShortcuts '@web','HealthCam','VideoProfiles','Health','Archive','Clock'
    Add-StationLabel (DeskText 'Image & focus' 'Imagine și claritate') 2
    $frame=$s.Frame
    if($frame -and $frame.Now -and $frame.Key -eq $key -and $frame.Channel -eq $script:Peek.Channel){
        Add-StationLabel ("CH {0:00}   /   {1}   ·   {2}" -f $frame.Channel,(DeskText 'Last frame' 'Ultimul cadru'),$frame.Time) 2
        $images=New-StationRow
        foreach($pic in $frame.Before,$frame.Now){
            if($pic){
                $image=[Windows.Controls.Image]::new();$image.Width=275;$image.MaxHeight=185;$image.Margin=6;$image.Source=$pic
                $image.ToolTip="Focus   /   $(Get-Sharpness $pic)"
                $tile=[Windows.Controls.StackPanel]::new()
                $image.Cursor='Hand';$image.Add_MouseLeftButtonUp({param($source,$evt)Show-FrameZoom $source.Source})
                [void]$tile.Children.Add($image)
                Add-StationLabel (Get-FrameLight $pic) 0 $tile
                [void]$images.Children.Add($tile)
            }
        }
        Add-StationAction (New-StationRow) (DeskText 'Keep as reference' 'Păstrează ca referință') 'Freeze'
    }else{Add-StationLabel (DeskText 'Start JPEG in the inventory, then return to compare the last frame. Frames stay in memory.' 'Pornește JPEG în inventar, apoi revino pentru a compara ultimul cadru. Imaginile rămân în memorie.')}
    Add-StationShortcuts '@live','Imaging','Encoding','BackupVideo','CompareVideo','Wall'
    Add-StationLabel (DeskText 'Installation presets • starting values, review manually' 'Profiluri de instalare • valori orientative, verifică manual') 2
    $bar=New-StationRow
    foreach($pair in @(@('Indoor','Interior'),@('Outdoor','Exterior'),@('Parking','Parcare'),@('Shop','Magazin'),@('Warehouse','Depozit'))){Add-StationAction $bar (DeskText $pair[0] $pair[1]) ('template:'+$pair[0])}
    if($s.Preset){
        $values=@{Indoor='1080p / 15 FPS / 2048 kbps';Outdoor='4 MP / 20 FPS / 4096 kbps';Parking='4 MP / 25 FPS / 6144 kbps';Shop='1080p / 20 FPS / 3072 kbps';Warehouse='4 MP / 15 FPS / 4096 kbps'}
        Add-StationLabel $values[$s.Preset] 2
    }
    Add-StationShortcuts '@install','AddressGrid','@profile','@capacity','PlanHdd','@recorder'
}
function Show-ProjectPage{
    $s=$script:Studio
    Add-StationLabel (DeskText 'Project workspace' 'Spațiu de proiect') 1
    Add-StationLabel (DeskText 'Encrypted on this Windows account. Recent view: up to 500. Adjust retention in Diagnostics. Never enter credentials.' 'Criptat pe acest cont Windows. Vizualizare recentă: maximum 500. Configurează istoricul din Diagnostic. Nu introduce parole.')
    $row=New-StationRow
    $s.Input=New-StationInput $row 'Project / Proiect' $s.Project
    Add-StationAction $row (DeskText 'Use shared project' 'Preia proiectul comun') 'Shared'
    Add-StationAction $row (DeskText 'Open / create' 'Deschide / creează') 'Open'
    if(!$s.Project){return}
    Add-StationLabel "$($s.Project)     /     $(DeskText "Recent" "Recente") $($s.History.Count)" 2
    $share=New-StationRow
    Add-StationAction $share (DeskText 'Share with suite' 'Folosește în suită') 'Share'
    Add-StationAction $share (DeskText 'Forget shared selection' 'Uită selecția comună') 'Forget'
    if($script:LookApp -eq 'Camera'){
        $dev=Get-SelectedDevice
        if($dev){
            Add-StationLabel (DeskText 'Link selected camera to a port • manual association' 'Asociază camera cu un port • selecție manuală') 2
            $s.Choices=@()
            foreach($g in @($s.History|Where-Object App -eq Net|Group-Object Device)){
                Add-StationLabel $g.Name 2
                $bar=New-StationRow
                foreach($r in $g.Group[0].Data){
                    $s.Choices+=@{Source=$g.Name;Port=$r.Name}
                    Add-StationAction $bar $r.Name ('bind:'+($s.Choices.Count-1))
                }
            }
            if(!$s.Choices.Count){Add-StationLabel (DeskText 'Save a live reading from NET OPS in this project first.' 'Salvează întâi o citire reală din NET OPS în acest proiect.')}
            if($s.Port){
                Add-StationLabel "$($dev.IP)    →    $($s.Source)    /    $($s.Port)" 2
                Show-LinkDetails $s.Source $s.Port
            }
        }
    }
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Save current reading' 'Salvează citirea actuală') 'Save'
    Add-StationAction $bar (DeskText 'Monitor' 'Monitorizare') 'Monitor'
    if($script:LookApp -eq 'PC'){Add-StationAction $bar (DeskText 'Compare' 'Compară') 'Compare'}
    foreach($e in $s.History|Select-Object -First 18){
        Add-StationLabel "$($e.App)    /    $($e.Device)   ·   $(([datetime]$e.Utc).ToLocalTime().ToString('g'))   ·   $($e.Summary)"
    }
}
function Show-LinkDetails($source,$port){
    $stat=Get-LinkStats $script:Studio.History $source $port
    if($stat.Restarts -or $stat.Resets){Add-StationLabel ((DeskText 'Uptime decreases / counter resets' 'Scăderi uptime / resetări contoare')+"   $($stat.Restarts) / $($stat.Resets)") 3}
    Add-StationLabel ("$($stat.Samples.Count)   /   "+(DeskText 'samples • link transitions / drops / new errors / speed changes' 'citiri • tranziții / căderi / erori noi / schimbări de viteză')+"     $($stat.Edges) / $($stat.Drops) / $($stat.Errors) / $($stat.Changes)")
    if($stat.Samples.Count -lt 2){Add-StationLabel (DeskText 'Two readings required to compare.' 'Sunt necesare două citiri pentru comparație.') 3}
    elseif($stat.Flag){Add-StationLabel (DeskText 'Check the patch cable, connectors and PoE supply. This does not establish a cause.' 'Verifică patch-ul, mufele și alimentarea PoE. Datele nu confirmă singure cauza.') 3}
    foreach($r in $stat.Samples|Select-Object -First 5){
        Add-StationLabel "$(([datetime]$r.Stamp).ToLocalTime().ToString('g'))  •  $($r.Row.State)   $($r.Row.Speed)    $($r.Row.Power)    RX / TX   $($r.Row.Rx) / $($r.Row.Tx) Mbps"
    }
}
function Show-StationMonitor{
    $s=$script:Studio
    Add-StationLabel (DeskText 'Monitoring center' 'Centru de monitorizare') 1
    $s.Ages=@()
    if(!$s.Project){Add-StationLabel (DeskText 'Open a project first.' 'Deschide întâi un proiect.');return}
    Add-StationLabel (DeskText 'Refreshes saved readings every 5–20 s. Enable recording separately in each tool while this monitor is open. Camera shows inventory status, not a connectivity test.' 'Recitește datele salvate la 5–20 s. Pornește înregistrarea separat în fiecare aplicație cât timp acest monitor e deschis. Camera indică inventarul, nu un test de conectivitate.')
    if($script:LookApp -ne 'Camera'){
        Add-StationAction (New-StationRow) $(if($s.Live){DeskText 'Stop recording' 'Oprește înregistrarea'}else{DeskText 'Record every 60 s' 'Înregistrează la 60 s'}) 'Live'
        if($script:LookApp -eq 'Net'){
            Add-StationLabel (DeskText 'Records fresh readings only. Set automatic refresh on the router dashboard first.' 'Se salvează doar citiri noi. Activează mai întâi reîmprospătarea automată în panoul routerului.')
        }
    }
    foreach($g in $s.History|Group-Object App,Device){
        $e=$g.Group[0]
        $age=[math]::Max(0,[int]([datetime]::UtcNow-([datetime]$e.Utc).ToUniversalTime()).TotalSeconds)
        Add-StationLabel "$($e.App)     /     $($e.Device)    ·    $age s" $(if($age -gt 120){3}else{2})
        $s.Ages+=@{Label=$s.Body.Children[$s.Body.Children.Count-1];Stamp=$e.Utc;Prefix="$($e.App)   /   $($e.Device)"}
        Add-StationLabel $e.Summary
        if($e.App -eq 'Camera' -and $e.Data.Port){Show-LinkDetails $e.Data.Switch $e.Data.Port}
        if($e.App -eq 'Net'){
            $row=New-StationRow
            foreach($r in $e.Data){Add-StationLabel "$($r.Name)   $($r.Speed)   $($r.Power)" 0 $row}
        }
    }
}
function Show-StationCompare{
    $s=$script:Studio
    Add-StationLabel (DeskText 'Before / After • this PC' 'Înainte / După • acest PC') 1
    $rows=@($s.History|Where-Object {$_.App -eq 'PC' -and $_.Device -eq [Environment]::MachineName})
    if($rows.Count -lt 2){Add-StationLabel (DeskText 'Run a check and save it under Project. Repeat after maintenance, under comparable load.' 'Rulează verificarea și salvează în Proiect. Repetă după mentenanță, în condiții similare.');return}
    Add-StationLabel "$($rows[1].Utc)    →    $($rows[0].Utc)"
    foreach($k in 'Load','Memory','Free','BootSeconds','Battery','Drivers','Crashes','Reboot'){
        $before=$rows[1].Data.$k;$after=$rows[0].Data.$k
        if($null -ne $before -and $null -ne $after){Add-StationLabel "$k     $before    →    $after     /    Δ   $([math]::Round($after-$before,2))" 2}
    }
    foreach($r in $rows|Where-Object {$null -ne $_.Data.Battery}|Select-Object -First 10){Add-StationMeter "$($r.Utc)    /    $($r.Data.Battery)%" $r.Data.Battery}
}

function Show-StationPlan{
    $s=$script:Studio
    $items=switch($script:LookApp){
        PC {'Health','Drivers','UpdateCheck','@win','@license','@audit'}
        Camera {'@list','AddressGrid','@install','Clock','VideoProfiles','Health','Archive','@capacity'}
        Net {'@dash','Diagnose','Power','Map','Matrix','@history','PlanDiff'}
    }
    Add-StationLabel (DeskText 'Guided workflow • manual checkpoints' 'Flux ghidat • verificări manuale') 1
    Add-StationLabel (DeskText 'Review each step in its own tool. Mark it done yourself. Nothing runs unattended.' 'Verifică fiecare etapă în instrumentul ei. Confirmă manual ce ai terminat. Nu se execută operațiuni nesupravegheate.')
    $total=@($items|Where-Object {$s.Plan[$_]}).Count
    Add-StationMeter "$total / $($items.Count)" $total $items.Count
    foreach($key in $items){
        $r=New-StationRow
        $a=$script:Desk.Items[$key]
        Add-StationAction $r $(if($s.Plan[$key]){'✓  OK'}else{'○  —'}) "done:$key"
        Add-StationAction $r (DeskText $a.En $a.Ro) "go:$key"
    }
}
function Show-StationHelp{
    Add-StationLabel (DeskText 'Offline assistant • choose a symptom' 'Asistent offline • alege simptomul') 1
    $topics=@(
        @('Camera drops at night','Camera cade noaptea','Compare PoE when IR starts. Check the power budget, port events and cable before replacing the camera.','Compară consumul PoE la pornirea IR. Verifică bugetul, portul și cablul înainte de a înlocui camera.'),
        @('Connection drops','Conexiune instabilă','Compare the gateway, Internet and DNS measurements over the same period. Check port errors and WAN changes.','Compară valorile gateway, internet și DNS în același interval. Verifică erorile pe porturi și schimbările WAN.'),
        @('Slow startup','Pornire lentă','Check the latest boot duration, free space and startup inventory. Change one item at a time and measure again.','Verifică durata pornirii, spațiul liber și programele din startup. Schimbă un singur element și repetă măsurătoarea.'),
        @('Heat or freezing','Încălzire sau blocări','Compare the temperature trend with CPU usage and disk pressure. Inspect the event timeline before changing drivers.','Compară temperatura cu utilizarea procesorului și a discului. Verifică evenimentele înainte să schimbi drivere.'),
        @('Gaps in recordings','Pauze de înregistrare','Check clock drift, recording schedule, disk status and retention. Compare the affected channel with the others.','Verifică diferențele de oră, programul, stocarea și retenția. Compară respectivul canal cu celelalte.')
    )
    $panel=New-StationRow
    for($i=0;$i -lt $topics.Count;$i++){Add-StationAction $panel (DeskText $topics[$i][0] $topics[$i][1]) "topic:$i"}
    $current=$topics[[int]$script:Studio.Topic]
    Add-StationLabel (DeskText $current[0] $current[1]) 2
    Add-StationLabel (DeskText $current[2] $current[3])
    $ids=switch($script:LookApp){
        PC {if($script:Studio.Topic -eq 3){'Health','RecordPC','Timeline'}else{'Boot','Startup','Space','@audit'}}
        Camera {if($script:Studio.Topic -eq 4){'Clock','Health','Archive'}else{'@list','@capacity','HealthCam','@live'}}
        Net {if(!$script:RouterView){'@dash','@demo','RecordNet'}else{'Power','Diagnose','@history','RecordNet','Wan'}}
    }
    Add-StationShortcuts $ids
}
function Show-SignalMap{
    $s=$script:Studio
    Add-StationLabel (DeskText 'Wi-Fi • manual floor grid' 'Wi-Fi • grilă manuală') 1
    Add-StationLabel (DeskText 'Enter the signal measured at a location (0–100%), then select that square. Leave blank to clear it. Session only. Green ≥ 70%, amber ≥ 40%, red below 40%.' 'Introdu semnalul măsurat într-un punct (0–100%), apoi selectează pătratul. Lasă gol pentru ștergere. Doar sesiunea curentă. Verde ≥ 70%, galben ≥ 40%, roșu sub 40%.')
    $bar=New-StationRow
    $s.Signal=New-StationInput $bar 'Signal %' ''
    Add-StationAction $bar 'Wi-Fi Analyzer' 'go:Air'
    $map=[Windows.Controls.Primitives.UniformGrid]::new();$map.Columns=6
    [void]$s.Body.Children.Add($map)
    foreach($letter in 'A','B','C','D','E'){
        foreach($index in 1..6){
            $pos="$letter$index"
            $entry=$s.Grid[$pos]
            $label=if($null -eq $entry){$pos}else{"$pos   $entry%"}
            Add-StationAction $map $label "grid:$pos"
            $button=$map.Children[$map.Children.Count-1];$button.MinHeight=56
            if($null -ne $entry){
                $button.Background=if($entry -ge 70){'#115843'}elseif($entry -ge 40){'#80530D'}else{'#80324A'}
            }
        }
    }
}
function Show-TrafficLog{
    $s=$script:Studio
    Add-StationLabel (DeskText 'Port history • current session' 'Istoric port • sesiunea curentă') 1
    $ports=New-StationRow
    foreach($p in $script:RouterView.Ports){Add-StationAction $ports $p.Port ('log:'+($ports.Children.Count))}
    if(!$s.Port){return}
    $list=@(foreach($a in $script:Samples){
        $r=$a.Ports.Rows[$s.Port]
        if($r){
            $rx=$r.'RX Mbps';$tx=$r.'TX Mbps'
            $rate=if("$rx" -match '\d' -and "$tx" -match '\d'){[double]::Parse("$rx",[cultureinfo]::CurrentCulture)+[double]::Parse("$tx",[cultureinfo]::CurrentCulture)}
            [pscustomobject]@{Time=$a.Time;Rate=$rate;Power=$r.Putere;Speed=$r.Viteză}
        }
    })
    if(!$list.Count){Add-StationLabel (DeskText 'No readings for this port.' 'Nu există citiri pentru acest port.');return}
    $max=($list|Measure-Object -Property Rate -Maximum).Maximum
    foreach($r in ($list|Sort-Object Time -Descending)){
        $legend="$($r.Time)    /    $($s.Port)    /    $($r.Speed)    /    $($r.Power)"
        if($null -eq $r.Rate){Add-StationLabel $legend}else{Add-StationMeter "$legend   /   $($r.Rate) Mbps" $r.Rate $max}
    }
}
function Update-Station{
    $s=$script:Studio
    $s.TotalsView=$null
    $s.Body.Children.Clear()
    if($s.MotionLevel -ne 'Off' -and $s.Profile -ne 'Eco' -and $s.Page -eq 'Home' -and !$s.High -and [Corevia.Look]::Current.Motion -and !$script:Desk.Test -and $s.Tick -eq 0){
        $s.Body.BeginAnimation([Windows.UIElement]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new(.7,1,[timespan]::FromMilliseconds($(if($s.MotionLevel -eq 'Full'){150}else{80}))))
    }
    switch($s.Page){
        Heatmap {Show-SignalMap}
        Traffic {Show-TrafficLog}
        Diagnostics {Show-Quality96;Show-SessionHealth}
        Recovery96 {Show-Recovery96}
        Errors96 {Show-Incidents96}
        Evidence {Show-FieldEvidence}
        Quality {Show-FieldQuality}
        Project {Show-ProjectPage}
        Compare {Show-StationCompare}
        Monitor {Show-StationMonitor}
        Assistant {Show-StationHelp}
        Workflow {Show-StationPlan}
        Sensors {
            Add-StationLabel (DeskText 'Temperature samples • last 60 readings' 'Temperaturi • ultimele 60 de citiri') 1
            Add-StationShortcuts 'Health','RecordPC'
            Add-StationLabel (DeskText 'Sensor access depends on hardware and edition. Refresh every 5–20 seconds.' 'Accesul la senzori depinde de hardware și ediție. Actualizare la 5–20 secunde.')
            if(!$s.Points.Count){Add-StationLabel (DeskText 'No current sensor data. Check hardware support and permissions.' 'Nu există date actuale. Verifică suportul hardware și permisiunile.')}
            foreach($g in ($s.Points|Group-Object Senzor)){
                $m=$g.Group|Measure-Object -Property Celsius -Average -Minimum -Maximum
                Add-StationMeter "$($g.Name)   $($g.Group[-1].Celsius) °C    /    min $($m.Minimum)    avg $([math]::Round($m.Average,1))    max $($m.Maximum)" $g.Group[-1].Celsius 120
                $spark=($g.Group|Select-Object -Last 60|ForEach-Object {'▁▂▃▄▅▆▇█'[[math]::Max(0,[math]::Min(7,[int]($_.Celsius/14)))]}) -join ''
                Add-StationLabel $spark 1
            }
        }
        Sizes {
            Add-StationLabel (DeskText 'Largest subfolders • MiB' 'Cele mai mari subfoldere • MiB') 1
            Add-StationLabel (DeskText 'Read-only • top 30. Excludes files at the root and junctions. Partial results after 35 seconds.' 'Doar citire • top 30. Exclude fișierele din rădăcină și legăturile. Rezultate parțiale după 35 s.')
            foreach($r in $s.Sizes){Add-StationMeter "$($r.Folder)    $($r.MiB) MiB     /    $(DeskText 'skipped' 'omise'): $($r.Skipped)" $r.MiB $s.Sizes[0].MiB}
        }
        InputTest {
            Add-StationLabel (DeskText 'Keyboard & mouse • click the test area, then press keys' 'Tastatură și mouse • apasă în zona de test, apoi testează tastele') 2
            $pad=[Windows.Controls.Button]::new();$pad.Height=180;$pad.Margin=8;$pad.FontSize=22;$pad.Content='L  /  R  /  Scroll';$pad.Template=$script:Desk.Template
            $pad.Background=[Corevia.Skin]::Tile;$pad.Foreground=[Corevia.Skin]::Highlight
            $pad.Add_PreviewKeyDown({param($source,$evt)if($evt.Key -notin 'Tab','Escape'){$source.Content=$evt.Key.ToString();$evt.Handled=$true}})
            $pad.Add_PreviewMouseDown({param($source,$evt)$source.Content=$evt.ChangedButton.ToString()})
            $pad.Add_PreviewMouseWheel({param($source,$evt)$source.Content="Δ $($evt.Delta)";$evt.Handled=$true})
            [void]$s.Body.Children.Add($pad)
            $s.Pad=$pad
            $row=New-StationRow
            foreach($col in 'Red','Lime','Blue','Black','White'){Add-StationAction $row $col "color:$col"}
            Add-StationAction $row (DeskText 'Full screen' 'Ecran complet') 'Pixels'
            Add-StationLabel (DeskText 'Full screen: left click changes color. Esc or right click closes the test.' 'Ecran complet: clic stânga schimbă culoarea. Esc sau clic dreapta închide testul.')
            Add-StationShortcuts 'Peripheral','DisplayInfo','Usb'
        }
        default {switch($script:LookApp){PC{Show-StationPC} Camera{Show-StationCamera} Net{Show-StationNet}}}
    }
}

function Invoke-Station($id){
    $s=$script:Studio
    $s.Notice.Text=''
    $verb,$val=$id -split ':',2
    switch($verb){
        Check96 {$s.Page='Diagnostics';$s.Checks=Get-Check96 -Background}
        Recovery96 {$s.Page='Recovery96';$s.Scroll.ScrollToHome()}
        Errors96 {$s.Page='Errors96';$s.Scroll.ScrollToHome()}
        Repair96 {Invoke-Repair96 $val}
        Pause96 {
            if($s.Paused -contains $val){$s.Paused=@($s.Paused|Where-Object {$_ -ne $val})}
            elseif($script:Desk.Items.Contains($val)){$s.Paused+=@($val)}
        }
        Copy96 {[Windows.Clipboard]::SetText((ConvertTo-Json -InputObject $s.Incidents));$s.Notice.Text=DeskText 'Copied.' 'Copiat.'}
        Detail96 {$s.Technical=!$s.Technical}
        ExportSafe {Save-AnonymousHealth;return}
        Evidence {$s.Page='Evidence';Start-StationCheck Evidence}
        Quality {$s.Page='Quality'}
        Shared {
            $name=Get-SharedProject
            if(!$name){throw (DeskText 'No shared project.' 'Nu există proiect comun.')}
            Open-FieldProject $name
        }
        Share {
            if($s.Project -ne $s.Input.Text.Trim()){throw (DeskText 'Open the project first.' 'Deschide mai întâi proiectul.')}
            Set-SharedProject $s.Project
            $s.Notice.Text=DeskText 'Shared with this Windows account. Existing sessions stay on their project.' 'Comun pentru acest cont Windows. Sesiunile active rămân pe proiectul lor.'
        }
        Forget {Set-SharedProject ''; $s.Notice.Text=DeskText 'Selection cleared. History retained.' 'Selecție uitată. Istoricul s-a păstrat.'}
        keep {
            if($val -notin '6000','12000','24000'){return}
            $null=[IO.Directory]::CreateDirectory($script:ProjectFolder)
            [IO.File]::WriteAllText((Get-SessionPath 'retention.txt'),$val)
        }
        Profile {$s.Profile=@{Balanced='Performance';Performance='Eco';Eco='Balanced'}[$s.Profile];Save-SessionStyle}
        MotionLevel {$s.MotionLevel=@{Full='Reduced';Reduced='Off';Off='Full'}[$s.MotionLevel];Save-SessionStyle}
        close {$s.Window.Close();return}
        go {$s.Next=$val;$s.Window.Close();return}
        port {$s.Port=$script:RouterView.Ports[[int]$val].Port}
        Heatmap {$s.Page='Heatmap'}
        Traffic {$s.Page='Traffic'}
        log {$s.Port=$script:RouterView.Ports[[int]$val].Port}
        grid {
            if(!$s.Signal.Text.Trim()){$s.Grid.Remove($val)}
            elseif($s.Signal.Text.Trim() -match '^(100|[1-9]?[0-9])$'){$s.Grid[$val]=[int]$s.Signal.Text}
            else{throw '0–100%'}
        }
        template {$s.Preset=$val}
        topic {$s.Topic=[int]$val}
        done {$s.Plan[$val]=!$s.Plan[$val]}
        bind {$item=$s.Choices[[int]$val];$s.Source=$item.Source;$s.Port=$item.Port}
        Freeze {$s.Frame.Before=$s.Frame.Now}
        Pixels {
            $test=[Windows.Window]::new();$test.Owner=$s.Window;$test.WindowStyle='None';$test.WindowState='Maximized';$test.Background='Red';$test.Tag=0
            $test.Add_MouseLeftButtonUp({param($source,$evt)$source.Tag=([int]$source.Tag+1)%5;$source.Background=@('Red','Lime','Blue','Black','White')[$source.Tag]})
            $test.Add_KeyDown({param($source,$evt)if($evt.Key -eq 'Escape'){$source.Close()}})
            $test.Add_MouseRightButtonUp({param($source,$evt)$source.Close()})
            [void]$test.ShowDialog();return
        }
        color {$s.Pad.Background=$val;$s.Pad.Content='';return}
        Audit {Start-StationCheck Audit;return}
        Sizes {
            $dialog=[Windows.Forms.FolderBrowserDialog]::new()
            try{if($dialog.ShowDialog() -ne 'OK'){return};$s.Sizes=@();$s.Page='Sizes';Start-StationCheck Sizes $dialog.SelectedPath}finally{$dialog.Dispose()}
        }
        Sensors {$s.Page='Sensors';Start-StationCheck Thermal}
        Cancel {Stop-StationCheck;$s.Live=$false;$s.Page='Home'}
        contrast {$s.High=!$s.High;$s.Window.Background=if($s.High){'#020405'}else{[Corevia.Skin]::Surface}}
        Open {
            $name=$s.Input.Text.Trim()
            Open-FieldProject $name
        }
        Save {
            if(!$s.Live -and $s.Input.Text.Trim() -ne $s.Project){throw (DeskText 'Open the project first.' 'Deschide întâi proiectul.')}
            $sample=Get-StudioSample
            if($sample.App -eq 'PC'){$sample.Utc=$sample.Data.Stamp}
            if($sample.App -eq 'Net'){$sample.Utc=$script:RouterSampleUtc.ToString('o')}
            if($sample.App -ne 'Camera' -and @($s.History|Where-Object {$_.App -eq $sample.App -and $_.Device -eq $sample.Device -and ([datetime]$_.Utc) -eq ([datetime]$sample.Utc)}).Count){throw (DeskText 'Already saved. Collect a new sample.' 'Citire deja salvată. Repetă măsurătoarea.')}
            Save-StudioEvent $s.Project $sample
            if($s.Live){$s.Notice.Text=DeskText 'Reading saved locally.' 'Citire salvată local.';Start-FieldPoll;return}else{$s.History=@(Read-StudioEvents $s.Project)}
            $s.Notice.Text=DeskText 'Reading saved locally.' 'Citire salvată local.'
        }
        Live {$s.Live=!$s.Live;$s.Due=[datetime]::MinValue;$s.LastSave=[datetime]::MinValue}
        default {
            if($verb -notin 'Diagnostics','Home','Project','Monitor','Assistant','Compare','InputTest','Workflow'){return}
            if($s.Page -eq 'Monitor' -and $verb -ne 'Monitor'){$s.Live=$false}
            $s.Page=$verb
            if($verb -eq 'Monitor'){$s.Cursor=0L;$s.Poll=$null;Start-FieldPoll}
            elseif($verb -in 'Project','Compare' -and $s.Project){$s.History=@(Read-StudioEvents $s.Project)}
            if($verb -ne 'Monitor'){$s.Live=$false}
            $s.Scroll.ScrollToHome()
        }
    }
    Update-Station
}
function Invoke-StationTick {
    $s=$script:Studio
    if(!$s.Window -or !$s.Window.IsVisible){return}
    $s.Tick++
    try{
    $now=[datetime]::UtcNow
    if($s.PreviousTick){$s.MaxDelay=[math]::Max([double]$s.MaxDelay,[math]::Min(86400000,($now-$s.PreviousTick).TotalMilliseconds-1000))}
    $s.PreviousTick=$now
    if($s.DbTask -and $s.DbTask.IsCompleted){
        $task=$s.DbTask;$s.DbTask=$null
        if($s.Checks){
            $s.Checks['SQLite · quick_check']=$task.GetAwaiter().GetResult()
            if($s.Page -eq 'Diagnostics'){Update-Station}
        }
    }
    Finish-SessionTotals97
    if($s.Page -eq 'Diagnostics' -and !($s.Tick%3)){
        $d=Get-FieldDiagnostics
        foreach($key in $s.Counters.Keys){$s.Counters[$key].Text="$($d[$key])"}
    }
    if($s.Page -eq 'Monitor'){
        Finish-FieldPoll
        foreach($a in $s.Ages){
            $age=[math]::Max(0,[int]($now-([datetime]$a.Stamp).ToUniversalTime()).TotalSeconds)
            $a.Label.Text="$($a.Prefix)    ·    $age s"
            $a.Label.Foreground=if($age -gt 120){'#FFC675'}else{[Corevia.Skin]::Ink}
        }
    }
        if($s.Job){
            if(!$s.Handle.IsCompleted){
                if(([datetime]::UtcNow-$s.Start).TotalSeconds -gt 55){Stop-StationCheck;throw (DeskText 'Time limit reached.' 'Limita de timp a fost atinsă.')}
                return
            }
            try{
                $results=@($s.Job.EndInvoke($s.Handle))
                $s.Duration=([datetime]::UtcNow-$s.Start).TotalMilliseconds
                if($s.Job.HadErrors -and !$results.Count){throw $s.Job.Streams.Error[0]}
                $s.Notice.Text=''
                switch($s.Mode){
                    Audit {
                        if(!$results.Count){throw 'No data / Date indisponibile'}
                        $s.Data=$results[-1]
                        if($s.Live -and $s.Page -eq 'Monitor'){Invoke-Station Save;return}
                    }
                    Evidence { $s.Health=$results }
                    Thermal {
                        $currentNames=@($results|ForEach-Object {$_.Senzor})
                        $s.Points=@(@($s.Points+$results)|Group-Object Senzor|Where-Object {$_.Name -in $currentNames}|ForEach-Object {$_.Group|Select-Object -Last 60})
                        if(!$results.Count){$s.Notice.Text=DeskText 'No sensor reported a value.' 'Niciun senzor nu raportează valori.'}
                    }
                    Sizes {$s.Sizes=$results}
                }
            }finally{Stop-StationCheck}
            if($s.Page -notin 'Project','InputTest'){Update-Station}
        }
        $interval=if($s.Profile -eq 'Eco'){20}elseif($s.Profile -eq 'Performance'){5}else{10}
        if($s.Tick%$interval){return}
        if($s.Page -eq 'Sensors'){Start-StationCheck Thermal}
        if($s.Page -eq 'Monitor' -and $s.Project){
            if($s.Live -and ([datetime]::UtcNow-$s.LastSave).TotalSeconds -ge 60){
                if($script:LookApp -eq 'Net' -and (!$script:RouterView -or $script:RouterExample -or $script:Failures -or !$script:RouterSampleUtc -or ($now-$script:RouterSampleUtc).TotalSeconds -gt 90 -or @($s.History|Where-Object {$_.App -eq 'Net' -and $_.Device -eq (Get-Asset96 $script:RouterView Net) -and ([datetime]$_.Utc) -eq $script:RouterSampleUtc}).Count)){
                    if(($now-$s.Due).TotalSeconds -ge 60){$s.Gaps++;$s.Due=$now}
                    $s.Notice.Text=DeskText 'Waiting for a fresh reading. Check router refresh or reconnect.' 'În așteptarea unei citiri noi. Verifică actualizarea sau reconectează routerul.'
                    Start-FieldPoll;return
                }
                $s.LastSave=[datetime]::UtcNow
                if($script:LookApp -eq 'PC'){Start-StationCheck Audit}else{Invoke-Station Save}
            }
            Start-FieldPoll
        }
        if($script:LookApp -eq 'Net' -and $s.Page -eq 'Home'){
            $ver="$script:RouterSampleUtc/$script:Failures/$([bool]($script:RouterSampleUtc -and ($now-$script:RouterSampleUtc).TotalSeconds -gt 90))"
            if($s.LastNet -ne $ver){$s.LastNet=$ver;Update-Station}
        }
    }catch{Set-StudioFailure $_;if($s.Live){$s.Gaps++;$s.LastSave=$now}}
}
function Show-Station($page='Home',[switch]$Check){
    $s=$script:Studio
    if($s.Window -or $script:Desk.Private){return}
    if($Check -and $script:LookApp -eq 'Net' -and !$script:RouterView){Show-RouterData (Get-RouterExample) -Example}
    $s.Page=$page;$s.High=$false;$s.Next='';$s.Live=$false;$s.Tick=0
    $s.PreviousTick=$null;$s.LastNet='';$s.Poll=$null;$s.Cursor=0L;$s.Detail=''
    Initialize-SessionStyle
    if($page -eq 'Diagnostics' -and !$Check){
        try{$s.Checks=Get-Check96 -Background}catch{Register-DeskError96 $_}
    }
    if(!$Check -and !$s.Project -and !$script:Desk.Test){
        try{$shared=Get-SharedProject;if($shared){Open-FieldProject $shared}}catch{$s.Errors++}
    }
    if($script:LookApp -eq 'Camera'){
        $dev=Get-SelectedDevice
        $current=if($dev){Get-WebSessionKey $dev}else{''}
        if($s.Last -ne $current){$s.Source='';$s.Port='';$s.Last=$current;$s.Plan=@{};if($s.Project){Open-FieldProject $s.Project}}
    }
    $w=[Windows.Window]::new()
    $w.Owner=$window;$w.Title='Corevia   /   Connected Workspace 9.7'
    $chrome=[Windows.Shell.WindowChrome]::new()
    $chrome.CaptionHeight=30;$chrome.ResizeBorderThickness=6;$chrome.GlassFrameThickness=0
    [Windows.Shell.WindowChrome]::SetWindowChrome($w,$chrome)
    $w.Width=[math]::Min(1180,[math]::Max(480,$window.ActualWidth-32));$w.Height=[math]::Min(840,[math]::Max(345,$window.ActualHeight-36))
    $w.MinWidth=440;$w.MinHeight=325;$w.WindowStartupLocation='CenterOwner'
    $w.Background=[Corevia.Skin]::Surface;$w.FontFamily=[Corevia.Look]::Current.Face
    $s.Window=$w
    $grid=[Windows.Controls.DockPanel]::new();$grid.Margin=10;$w.Content=$grid
    $header=New-DeskLabel ("COREVIA   /   "+$script:LookApp+"     •     9.7") 13 ([Corevia.Skin]::Highlight)
    $header.Height=26
    [Windows.Controls.DockPanel]::SetDock($header,'Top');[void]$grid.Children.Add($header)
    $tools=[Windows.Controls.WrapPanel]::new()
    [Windows.Controls.DockPanel]::SetDock($tools,'Top');[void]$grid.Children.Add($tools)
    $homeTitle=switch($script:LookApp){PC{DeskText 'Smart Diagnosis' 'Diagnostic inteligent'} Camera{'CCTV'} Net{DeskText 'Virtual switch' 'Switch virtual'}}
    foreach($pair in @(@('Home',$homeTitle),@('Project',(DeskText 'Project' 'Proiect')),@('Monitor','Monitor'),@('Assistant',(DeskText 'Assistant' 'Asistent')),@('Workflow',(DeskText 'Workflow' 'Pași')),@('Diagnostics',(DeskText 'Diagnostics' 'Diagnostic')), @('contrast','A+'),@('Cancel','Stop'),@('close','×'))){Add-StationAction $tools $pair[1] $pair[0]}
    $s.Notice=New-DeskLabel '' 14 '#FFCD87'
    $s.Notice.MaxHeight=54
    $s.Notice.Cursor='Hand';$s.Notice.Add_MouseLeftButtonUp({if($script:Studio.Detail){$script:Studio.Live=$false;Invoke-Station Errors96}})
    $s.Busy=[Windows.Controls.ProgressBar]::new();$s.Busy.Height=4;$s.Busy.IsIndeterminate=$true;$s.Busy.Visibility='Collapsed'
    foreach($x in $s.Notice,$s.Busy){[Windows.Controls.DockPanel]::SetDock($x,'Bottom');[void]$grid.Children.Add($x)}
    $s.Scroll=[Windows.Controls.ScrollViewer]::new();$s.Scroll.VerticalScrollBarVisibility='Hidden'
    $s.Scroll.PanningMode='VerticalOnly'
    [void]$grid.Children.Add($s.Scroll)
    $s.Body=[Windows.Controls.StackPanel]::new();$s.Scroll.Content=$s.Body
    foreach($kv in @{'CvAccent'=[Corevia.Skin]::Highlight;'CvEdge'=[Corevia.Skin]::LineColor}.GetEnumerator()){$w.Resources[$kv.Key]=$kv.Value}
    $w.Add_PreviewKeyDown({param($source,$evt)if($evt.Key -eq 'Escape'){$evt.Handled=$true;$source.Close()}})
    $timer=[Windows.Threading.DispatcherTimer]::new();$timer.Interval=[timespan]::FromSeconds(1);$timer.Add_Tick({Invoke-StationTick})
    try{
        Update-Station
        if($Check){
            $w.Opacity=0;$w.ShowInTaskbar=$false;$w.Show()
            $s.Page='Diagnostics'
            Invoke-Station Check96
            if(!$s.Checks -or !$s.Checks.Contains('SQLite · quick_check')){throw 'Missing readiness result'}
            $s.Page='Recovery96'
            $probe=@($script:Desk.Items.Keys|Where-Object {$_ -ne 'Studio'})[0]
            Invoke-Station "Pause96:$probe"
            if($s.Paused -notcontains $probe){throw 'Pause action failed'}
            Invoke-Station "Pause96:$probe"
            if($s.Paused -contains $probe){throw 'Resume action failed'}
            foreach($testPage in 'Diagnostics','Recovery96','Errors96','Project','Assistant','Workflow','Monitor','Home'){
                $s.Page=$testPage;Update-Station;$w.UpdateLayout()
                if(!$s.Body.Children.Count -or $s.Scroll.ViewportHeight -lt 55){throw "Studio $testPage"}
            }
            if($script:LookApp -eq 'PC'){
                $s.Page='Evidence';$s.Health=@('CPU   /   1000 MHz');Update-Station
                Invoke-Station InputTest;Invoke-Station 'color:Blue'
                $s.Data=[pscustomobject]@{Free=5;Memory=20;Load=99;Battery=$null;Drivers=0;Crashes=0;Reboot=0;Top=@();Devices=@();Events=@();Updates=@();Stamp='DEMO';BootSeconds=23}
                Invoke-Station Home;$w.UpdateLayout()
            }
            if($script:LookApp -eq 'Net'){Invoke-Station Quality;Invoke-Station Home;Invoke-Station 'port:2';Invoke-Station Traffic;Invoke-Station Heatmap;$s.Signal.Text='73';Invoke-Station 'grid:A1';Invoke-Station Home;$w.UpdateLayout()}
            if($env:COREVIA_DESK_PREVIEW -and [Corevia.Look]::Current.Index -eq 0){
                $outFile=Join-Path $env:COREVIA_DESK_PREVIEW ("Studio-"+$script:LookApp+".png")
                $grid.Background=$w.Background
                $grid.Measure([Windows.Size]::new(1080,795));$grid.Arrange([Windows.Rect]::new(0,0,1080,795));$grid.UpdateLayout()
                $img=[Windows.Media.Imaging.RenderTargetBitmap]::new(1080,795,96,96,[Windows.Media.PixelFormats]::Pbgra32)
                $img.Render($grid)
                $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
                $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
                $file=[IO.File]::Create($outFile)
                try{$encoder.Save($file)}finally{$file.Dispose()}
            }
            $w.Close()
        }else{$timer.Start();[void]$w.ShowDialog()}
    }finally{
        $timer.Stop();Stop-StationCheck;$s.Live=$false
        if($Check -and $script:LookApp -eq 'Net'){Clear-Router}
        if($w.IsVisible){$w.Close()}
        foreach($key in 'Window','Counters','Ages','Poll','Scroll','Pad','Busy','Notice','Body','Input'){$s[$key]=$null}
    }
    if($s.Next){Invoke-DeskRoute $s.Next}
}

