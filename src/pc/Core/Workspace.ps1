# Corevia 8: in-window launchpad. Only static IDs, never user-supplied commands.
function DeskText($en,$ro){if([Corevia.FieldLanguage]::English){$en}else{$ro}}
. "$PSScriptRoot/Studio.ps1"
function Get-DeskData {
    switch($script:LookApp){
        PC {return @'
Studio|Smart Diagnosis|Diagnostic inteligent|1
Slow|My PC is slow|PC-ul merge greu|1
Boot|Startup is slow|Pornirea durează mult|1
Health|Live temperatures|Temperaturi live|1
Space|Storage analyzer|Analiză spațiu|1
Timeline|Crashes & updates|Blocări și actualizări|1
Laptop|Battery health|Starea bateriei|1
Startup|Startup inventory|Inventar pornire|2
StartupSettings|Enable / disable startup apps|Gestionare aplicații de pornire|2
Drivers|Driver center|Centru drivere|2
Usb|USB inspector|Dispozitive USB|2
Peripheral|Display, audio & webcam|Monitor, audio și cameră|2
DisplayInfo|Monitor & EDID|Monitor și EDID|2
UpdateCheck|Windows Update|Windows Update|2
RecordPC|Record performance|Înregistrare performanță|2
StoragePro|SSD health|Sănătate SSD|2
@audit|Choose an audit|Alege un audit|3
@win|WinUtil|WinUtil|3
@license|Licensing|Licențiere|3
@commands|All PC commands|Toate comenzile PC|3
@health|Stability & logs|Stabilitate și jurnale|3
@rollback|System restore|Restaurare sistem|3
'@}
        Camera {return @'
Studio|Device dashboard|Panou dispozitiv|1
@list|Select a device|Alege dispozitivul|1
@install|Installation wizard|Instalare ghidată|1
@live|Live view & focus|Imagine live și claritate|1
@web|Device console|Interfața dispozitivului|1
@profile|Network profiles|Profiluri de rețea|1
@capacity|PoE, bandwidth & storage|PoE, trafic și stocare|1
AddressGrid|IP conflicts|Conflicte IP|2
HealthCam|Camera health|Sănătatea camerei|2
VideoProfiles|ONVIF video profiles|Profiluri video ONVIF|2
Imaging|Image settings|Setări imagine|2
Encoding|FPS and bitrate|FPS și bitrate|2
Clock|Clock and NTP|Ceas și NTP|2
@recorder|Recorder channels|Canale înregistrator|3
Wall|Video wall|Perete video|3
Health|NVR storage|Stocare NVR|3
Archive|Hikvision archive|Arhivă Hikvision|3
PlanHdd|Recording retention|Durată înregistrări|3
BackupVideo|Configuration snapshot|Copie configurare|3
CompareVideo|Compare configuration|Compară configurația|3
'@}
        Net {return @'
Studio|Virtual switch|Switch virtual|1
@dash|Connect router / switch|Conectează router / switch|1
@demo|Offline switch demo|Exemplu switch offline|1
RecordNet|Internet stability|Stabilitate internet|1
Watch|Multi-device monitor|Monitor dispozitive|1
Power|PoE budget|Buget PoE|1
Diagnose|Check port alerts|Verifică alerte porturi|1
@ports|Physical ports|Porturi fizice|2
@history|Signal history|Istoric semnale|2
Map|Port topology|Topologie pe porturi|2
Vlans|VLAN inspector|Inspector VLAN|2
Leases|DHCP leases|Alocări DHCP|2
Bandwidth|Top traffic|Clasament trafic|2
Matrix|VLAN matrix|Matrice VLAN|2
PlanSave|RouterOS snapshot|Copie parțială RouterOS|3
PlanDiff|Compare snapshots|Compară configurații|3
Wan|WAN monitoring|Monitorizare WAN|3
@other|Other devices / SNMP|Alte dispozitive / SNMP|3
Air|Wi-Fi analyzer|Analiză Wi-Fi|2
@guide|Network guide|Ghid de rețea|3
@timeline|Network timeline|Cronologie rețea|3
'@}
    }
}
function New-DeskTemplate {
    $template=@'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
 <Grid SnapsToDevicePixels="True">
  <Border Name="Plate" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8" Padding="{TemplateBinding Padding}">
    <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" RecognizesAccessKey="True"/>
  </Border>
  <Border Name="Focus" Margin="3" BorderThickness="1" CornerRadius="6" IsHitTestVisible="False"/>
 </Grid>
 <ControlTemplate.Triggers>
  <Trigger Property="IsMouseOver" Value="True">
    <Setter TargetName="Plate" Property="BorderBrush" Value="{DynamicResource CvAccent}"/>
    <Setter TargetName="Focus" Property="Background" Value="#0FFFFFFF"/>
  </Trigger>
  <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="Focus" Property="BorderBrush" Value="#FFCA76"/></Trigger>
  <Trigger Property="IsPressed" Value="True"><Setter TargetName="Focus" Property="Background" Value="#20000000"/></Trigger>
  <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Plate" Property="Opacity" Value=".55"/></Trigger>
 </ControlTemplate.Triggers>
</ControlTemplate>
'@
    return [Windows.Markup.XamlReader]::Parse($template.Replace('CornerRadius="8"',('CornerRadius="'+[Corevia.Look]::Current.Corners+'"')).Replace('CornerRadius="6"',('CornerRadius="'+[math]::Max(0,[Corevia.Look]::Current.Corners-2)+'"')))
}
function New-DeskButton($label,$route,[int]$width=0){
    $b=[Windows.Controls.Button]::new()
    $b.Content=$label;$b.Uid=$route
    $b.Template=$script:Desk.Template
    $b.FontSize=14;$b.FontWeight='SemiBold'
    $b.FontFamily=[Corevia.Look]::Current.Face
    $b.Background=[Corevia.Skin]::Tile
    $b.Foreground=[Corevia.Skin]::Ink
    $b.BorderBrush=[Corevia.Skin]::LineColor
    $b.MinHeight=35;$b.Padding='11,6';$b.Margin=4
    $b.HorizontalContentAlignment='Left'
    if($width){$b.Width=$width}
    $b.Add_Click({param($source,$evt)Invoke-DeskRoute $source.Uid})
    return $b
}
function Set-DeskMessage($message){
    $script:Desk.Msg.Text=$message
}
function ConvertTo-DeskQuery([string]$text){
    return ($text.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}','').ToLowerInvariant().Trim()
}
function Restore-DeskLayout($data){
    $d=$script:Desk
    $group=0
    if([int]::TryParse([string]$data.Group,[ref]$group) -and $group -in 0..5){
        if($data.Basic -and $group -in 2,3){$group=0}
    }else{$group=0}
    $pins=@($data.Pins|Where-Object {$_ -is [string] -and $d.Items.Contains($_)}|Select-Object -Unique)
    $layout=@{Hidden=@();Order=@();Pins=$pins;Group=$group;Basic=[bool]$data.Basic}
    foreach($field in 'Hidden','Order'){
        if($data.PSObject.Properties[$field]){$layout[$field]=@($data.$field|Where-Object {$_ -is [string] -and $d.Items.Contains($_)}|Select-Object -Unique)}
    }
    return $layout
}
function Move-DeskCursor([int]$offset){
    $d=$script:Desk
    $list=$d.Tools.Children
    if(!$list.Count -or $list[0] -isnot [Windows.Controls.DockPanel]){return}
    if($d.Cursor -ge 0 -and $d.Cursor -lt $list.Count){$list[$d.Cursor].Children[1].BorderThickness=1}
    $d.Cursor=($d.Cursor+$offset+$list.Count)%$list.Count
    $active=$list[$d.Cursor].Children[1]
    $active.BorderBrush=[Corevia.Skin]::Highlight;$active.BorderThickness=2
    $active.BringIntoView()
}
function Get-DeskTip($entry){
    if($entry.Id -eq 'Studio'){return (DeskText 'Connected workspace  /  9.7' 'Spațiu conectat  /  9.7')}
    $tip=switch($script:LookApp){
        PC {switch($entry.Id){
            Slow {DeskText 'Find busy processes' 'Procese cu activitate ridicată'}
            Boot {DeskText 'Review startup delays' 'Verifică întârzierile la pornire'}
            Health {DeskText 'Check available sensors' 'Verifică senzorii disponibili'}
            Space {DeskText 'Identify large folders' 'Identifică folderele mari'}
            Timeline {DeskText 'Last 14 days' 'Ultimele 14 zile'}
            Laptop {DeskText 'Capacity and wear' 'Capacitate și uzură'}
        }}
        Camera {switch($entry.Id){
            '@list' {DeskText 'Inventory and manual IP' 'Inventar și IP manual'}
            '@install' {DeskText 'Select a camera first' 'Alege mai întâi o cameră'}
            '@live' {DeskText 'Check framing and focus' 'Verifică încadrarea și focalizarea'}
            '@web' {DeskText 'Open the embedded browser' 'Deschide browserul integrat'}
            '@profile' {DeskText 'Review address settings' 'Verifică setările de adresare'}
            '@capacity' {DeskText 'Plan an installation' 'Planifică o instalare'}
        }}
        Net {switch($entry.Id){
            '@dash' {DeskText 'Open connection settings' 'Deschide setările de conectare'}
            '@demo' {DeskText 'Try eight simulated ports' 'Încearcă opt porturi simulate'}
            RecordNet {DeskText 'Track intermittent outages' 'Urmărește întreruperile'}
            Watch {DeskText 'Check multiple hosts' 'Verifică mai multe dispozitive'}
            Power {DeskText 'Review power usage' 'Verifică puterea consumată'}
            Diagnose {DeskText 'Inspect link warnings' 'Verifică alertele de legătură'}
        }}
    }
    return $tip
}
function Save-DeskState{
    param([switch]$RequireSave)
    $d=$script:Desk
    if($d.Test){return}
    $tmp=$null
    try{
        $data=@{Hidden=$d.Hidden;Order=$d.Order;Pins=@($d.Pins);Recent=@($d.Recent);Basic=$d.Basic;Previous=$d.Previous;Privacy=$d.Private;Group=$d.Group}
        $null=[IO.Directory]::CreateDirectory((Split-Path $d.Pref))
        $tmp=$d.Pref+'.'+[guid]::NewGuid().ToString('N')
        $json=$data|ConvertTo-Json -Compress -Depth 5 -ErrorAction Stop
        [IO.File]::WriteAllText($tmp,$json)
        if(!(Test-Layout96 $tmp)){throw [IO.InvalidDataException]::new('Invalid dashboard')}
        if([IO.File]::Exists($d.Pref)){
            if(Test-Layout96 $d.Pref){[IO.File]::Replace($tmp,$d.Pref,($d.Pref+'.bak'))}
            else{[IO.File]::Replace($tmp,$d.Pref,[NullString]::Value)}
        }else{[IO.File]::Move($tmp,$d.Pref)}
        if($RequireSave -and [IO.File]::ReadAllText($d.Pref) -cne $json){throw [IO.IOException]::new('Preferences changed concurrently')}
    }catch{
        if($RequireSave){throw}
        Set-DeskMessage (DeskText 'Session only. Preferences could not be saved.' 'Preferințele nu pot fi salvate pe acest suport.')
    }finally{if($tmp -and [IO.File]::Exists($tmp)){try{[IO.File]::Delete($tmp)}catch{}}}
}
function Set-DeskVisible([bool]$visible,[bool]$search=$false){
    $d=$script:Desk
    if(!$d){return}
    if(!$visible -and $d.Private){
        Set-DeskMessage (DeskText 'Turn off Presentation to return to the device.' 'Oprește Prezentare pentru a reveni la dispozitiv.')
        return
    }
    $d.Cover.Visibility=if($visible){'Visible'}else{'Collapsed'}
    if($visible){
        $d.Search.Clear()
        Update-DeskView
        if($search){[void]$d.Search.Focus()}
    }
}
function Invoke-DeskRoute($route){
    $d=$script:Desk
    if($route -like 'card:*' -and !$d.Private){
        $action,$id=$route.Substring(5).Split(':')
        if(!$d.Items.Contains($id)){return}
        if($action -eq 'show'){$d.Hidden=@($d.Hidden|Where-Object {$_ -ne $id})}
        if($action -eq 'hide'){$d.Hidden=@($d.Hidden+$id|Select-Object -Unique)}
        if($action -eq 'first'){$d.Order=@($id)+@($d.Order|Where-Object {$_ -ne $id})}
        Save-DeskState;Update-DeskView;return
    }
    if($route -in 'plot:Cpu','plot:Ram','plot:Disk'){$d.Series=$route.Substring(5);Update-DeskView;return}
    if($route -like 'pin:*'){
        $id=$route.Substring(4)
        if($id -in $d.Pins){$d.Pins=@($d.Pins|Where-Object {$_ -ne $id})}
        else{$d.Pins=@($id)+@($d.Pins)}
        Save-DeskState;Update-DeskView;return
    }
    if($route -like 'group:*'){
        $d.Group=[int]$route.Substring(6);$d.Search.Clear();Save-DeskState;Update-DeskView;return
    }
    switch($route){
        'close' {Set-DeskVisible $false;return}
        'mode' {$d.Basic=!$d.Basic;$d.Group=0;Save-DeskState;Update-DeskView;return}
        'shield' {$d.Private=!$d.Private;if($d.Private){$d.Search.Clear();$d.Group=0};Save-DeskState;Update-DeskView;return}
        'help' {$d.Help=!$d.Help;Update-DeskView;return}
        'undo' {
            if($d.Previous){
                $d.Pins=$d.Previous.Pins;$d.Group=$d.Previous.Group;$d.Basic=$d.Previous.Basic
                $d.Hidden=$d.Previous.Hidden;$d.Order=$d.Previous.Order
                $d.Previous=$null;Save-DeskState;Update-DeskView
            }
            return
        }
        'reset' {
            if(!$d.Previous -or $d.Hidden.Count -or $d.Order.Count -or $d.Pins.Count -or $d.Group -or !$d.Basic){$d.Previous=@{Hidden=$d.Hidden;Order=$d.Order;Pins=$d.Pins;Group=$d.Group;Basic=$d.Basic}}
            $d.Hidden=@();$d.Order=@();$d.Pins=@();$d.Group=0;$d.Basic=$true;$d.Search.Clear();Save-DeskState;Update-DeskView;return
        }
    }
    if($route -in 'Diagnostics','Studio','Project','Monitor','Workflow','Assistant'){
        if($d.Private){return}
        try{Show-Station $(if($route -eq 'Studio'){'Home'}else{$route})}catch{Register-DeskError96 $_}
        return
    }
    if(!$d.Items.Contains($route)){return}
    if($script:Studio.Paused -contains $route){Set-DeskMessage (DeskText 'Paused in Recovery Center' 'Suspendat în Recuperare');return}
    if($d.Private){Set-DeskVisible $false;return}
    if($script:LookApp -ne 'Camera' -and $script:Worker){
        Set-DeskMessage (DeskText 'Finish the current operation first.' 'Finalizează operația curentă înainte de a continua.');return
    }
    if($script:LookApp -eq 'Camera' -and $route -notin '@list','@capacity','@profile' -and !(Get-SelectedDevice)){
        Set-DeskMessage (DeskText 'Open Select a device first. Select one row and return here.' 'Intră la Alege dispozitivul. Selectează un rând și revino aici.');return
    }
    if($script:LookApp -eq 'Net' -and $route -in 'Bandwidth','Matrix','PlanSave','PlanDiff','Wan','Map','Vlans','Leases','Power','Diagnose','@history','@ports' -and !$script:RouterView){
        Set-DeskMessage (DeskText 'Connect a device or open the offline demo first.' 'Conectează un dispozitiv sau pornește exemplul offline.');return
    }
    $d.Recent=@(@($route)+@($d.Recent|Where-Object {$_ -ne $route})|Select-Object -First 6)
    Save-DeskState
    Set-DeskVisible $false
    try{
        switch($route){
            '@commands' {Show-PCMCommandPalette;return}
            '@audit' {Show-PCMStartupAuditPicker;return}
            '@health' {Show-PCMHealthDesk;return}
            '@rollback' {Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'rstrui.exe');return}
            '@win' {Invoke-PCMNavigateToTab $script:NavigationButtons['WinUtil'].DataContext;return}
            '@license' {Invoke-PCMNavigateToTab $script:NavigationButtons['Licențiere'].DataContext;return}
            '@list' {$script:ShowConfig=$false;$script:ShowTools=$false;Update-CameraLayout;return}
            '@install' {Show-FieldInstall;return}
            '@live' {Show-FieldMonitor;return}
            '@web' {Open-IntegratedWebConsole -Device (Get-SelectedDevice);return}
            '@capacity' {Show-CameraCapacity;return}
            '@profile' {$button=$script:ProfileButton}
            '@recorder' {$button=$script:RecorderButton}
            '@dash' {Select-NetPage 'Dashboard';return}
            '@demo' {Select-NetPage 'Dashboard';$button=C 'RouterDemo'}
            '@ports' {Select-NetPage 'Dashboard';(C 'RouterPorts').BringIntoView();return}
            '@history' {Show-SignalHistory;return}
            '@other' {$button=C 'OtherDevices'}
            '@guide' {Select-NetPage 'Ghid Rețea';return}
            '@timeline' {Show-NetTimeline;return}
            default {
                $script:DeskRequest=$route
                switch($script:LookApp){PC {Show-FieldPC} Camera {Show-CameraDesk} Net {Show-FieldNet}}
                return
            }
        }
        if(!$button -or !$button.IsEnabled){throw (DeskText 'Unavailable in the current mode.' 'Indisponibil în modul actual.')}
        $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    }catch{
        Set-DeskVisible $true
        Register-DeskError96 $_
    }finally{$script:DeskRequest=''}
}

function New-DeskLabel($text,$size,$color){
    $label=[Windows.Controls.TextBlock]::new()
    $label.Text=$text;$label.FontSize=$size;$label.Foreground=$color
    $label.TextWrapping='Wrap';$label.Margin='6,4';$label.VerticalAlignment='Center'
    return $label
}
function Update-DeskView{
    $d=$script:Desk
    if(!$d -or $d.Cover.Visibility -ne 'Visible'){return}
    foreach($name in @('TxtAdmin','TxtProductSubtitle','TxtFooterHint','Operator','AdapterText','StatusText')){
        $item=$window.FindName($name)
        if($item){$item.Opacity=if($d.Private){0}else{1}}
    }
    $footer=$d.Cover.Parent.Children|Where-Object {([Windows.Controls.Grid]::GetRow($_) -eq $(if($script:LookApp -eq 'Net'){3}else{2})) -and $_ -is [Windows.Controls.Border]}|Select-Object -First 1
    if($footer){$footer.Opacity=if($d.Private){0}else{1}}
    if($footer){$footer.IsHitTestVisible=!$d.Private}
    $d.Undo.IsEnabled=$null -ne $d.Previous
    $d.Search.IsEnabled=!$d.Private
    $d.State=$null
    if($d.Private -and $script:LookApp -eq 'Camera' -and (Get-Command Stop-InventoryPreview -ErrorAction SilentlyContinue)){Stop-InventoryPreview}
    $look=[Corevia.Look]::Current
    $variant=$look.Index
    $d.Cover.Background=[Corevia.Skin]::Surface
    $d.Plot=$null
    $color=[Corevia.Skin]::Highlight
    $d.Title.Text=(@{PC='PC Toolkit';Camera='Camera Configurator';Net='NET OPS'}[$script:LookApp])+'   /   '+[Corevia.Look]::Names[$variant]
    $d.Search.Background=[Corevia.Skin]::Tile;$d.Search.Foreground='#EEF8FF';$d.Search.CaretBrush=$color
    $d.Search.ToolTip=DeskText 'Search • ↑ ↓ select • Enter open • Esc clear' 'Caută • ↑ ↓ selectare • Enter deschide • Esc șterge'
    $d.Search.BorderBrush=[Corevia.Skin]::LineColor
    $d.Title.Foreground=$color
    $d.Title.FontFamily='Consolas';$d.Title.FontSize=16;$d.Title.FontWeight='SemiBold';$d.Title.Margin='6,12,16,12'
    $d.Mode.Content=if($d.Basic){DeskText 'Simple  →  Advanced' 'Simplu  →  Avansat'}else{DeskText 'Advanced  →  Simple' 'Avansat  →  Simplu'}
    $d.Shield.Content=if($d.Private){DeskText 'Stop presentation' 'Oprește prezentarea'}else{DeskText 'Presentation' 'Prezentare'}
    $d.Link.IsEnabled=!$d.Private
    $d.Diagnostics.IsEnabled=!$d.Private
    $d.Link.Content=DeskText 'Project  /  Link' 'Proiect  /  Link'
    $d.Link.Foreground=[Corevia.Skin]::Highlight
    $d.Back.Content=DeskText 'Open workspace  →' 'Deschide aplicația  →'
    $d.Back.IsEnabled=!$d.Private
    $d.Msg.Text=if($d.Private){DeskText 'Presentation: device details and actions are hidden on this screen.' 'Prezentare: datele și acțiunile sunt ascunse în acest ecran.'}
    elseif($d.Help){DeskText 'Ctrl+K: open desk · Esc: return · Star: pin tool. Field Mode shows instructions before you run anything. No action repeats on resume.' 'Ctrl+K: centru · Esc: întoarcere · Stea: fixează. Field Mode afișează instrucțiuni înainte de pornire. Reluarea nu repetă acțiuni.'}
    else{DeskText 'Right-click to arrange cards. Search also finds hidden tools.' 'Clic dreapta pentru aranjare. Căutarea include și instrumentele ascunse.'}
    $d.Menu.Children.Clear();$d.Tools.Children.Clear();$d.Hero.Children.Clear()
    $width=$d.Cover.ActualWidth
    if($width -lt 100){$width=$window.Width}
    $side=($variant -eq 0 -and $width -gt 780)
    $d.Menu.Orientation=if($side){'Vertical'}else{'Horizontal'}
    [Windows.Controls.DockPanel]::SetDock($d.Menu,$(if($side){'Left'}elseif($variant -eq 3 -and $width -gt 740){'Bottom'}else{'Top'}))
    $d.Menu.Width=if($side){171}else{[double]::NaN}
    $d.Tools.Orientation='Horizontal'
    $d.Tools.ItemWidth=[double]::NaN
    $w=$width-50-$(if($side){171}else{0})
    $cols=if($variant -eq 2){
        if($w -ge 1590){6}elseif($w -ge 782){3}elseif($w -ge 510){2}else{1}
    }elseif($variant -eq 3){
        if($w -gt 934){3}elseif($w -gt 625){2}else{1}
    }elseif($w -gt 900){3}elseif($w -gt 526){2}else{1}
    $cardWidth=[math]::Max(165,[math]::Floor($w/$cols)-2)
    $q=$d.Search.Text.Trim()
    $labels=@((DeskText 'Start' 'Start'),(DeskText 'Quick checks' 'Verificări'),(DeskText 'Tools' 'Instrumente'),(DeskText 'Advanced' 'Avansat'),(DeskText '★ Pinned' '★ Favorite'),(DeskText 'Recent' 'Recente'))
    foreach($i in 0..5){
        if($d.Basic -and $i -in 2,3){continue}
        $b=New-DeskButton $labels[$i] "group:$i"
        if($side){$b.Width=155}
        $null=$d.Menu.Children.Add($b)
        [Corevia.Skin]::Navigation($b,(!$q -and $i -eq $d.Group))
    }
    $rows=@($d.Items.Values)
    if($q){
        $needle=ConvertTo-DeskQuery $q
        $rows=@($rows|Where-Object {$_.IndexText.Contains($needle)})
        if(!$rows.Count){$rows=@(foreach($id in Get-SymptomRoutes $script:LookApp $needle){if($d.Items.Contains($id)){$d.Items[$id]}})}
        $d.Msg.Text=(DeskText 'Results' 'Rezultate')+'  '+$rows.Count+'     ↑ ↓   /   Enter   /   Esc'
    }
    elseif($d.Group -in 4,5){
        $ids=if($d.Group -eq 4){$d.Pins}else{$d.Recent}
        $rows=@(foreach($id in $ids){if($id -and $d.Items.Contains($id)){$d.Items[$id]}})
    }elseif($d.Group -or $d.Basic){$rows=@($rows|Where-Object Group -eq ([math]::Max(1,[int]$d.Group)))}
    if(!$q -and !$d.Group){
        $lead=switch($script:LookApp){
            PC {DeskText 'What have you noticed?' 'Ce ai observat?'}
            Camera {DeskText 'Set up or inspect a camera' 'Configurează sau verifică o cameră'}
            Net {DeskText 'Check the connection' 'Verifică legătura'}
        }
        if($variant -ne 2){
            $banner=[Windows.Controls.Border]::new()
            $banner.Margin='4,6,6,6';$banner.Padding='14,4';$banner.CornerRadius=$look.Corners
            $banner.Background=[Corevia.Skin]::Banner
            $banner.BorderBrush=[Corevia.Skin]::LineColor;$banner.BorderThickness=1
            $grid=[Windows.Controls.DockPanel]::new()
            $art=[Windows.Controls.Canvas]::new();$art.Width=190;$art.Height=78
            $artBox=[Windows.Controls.Viewbox]::new();$artBox.Child=$art
            $artBox.Height=if($script:LookApp -ne 'PC'){96}elseif($variant -eq 1){58}else{48}
            [Windows.Controls.DockPanel]::SetDock($artBox,'Right')
            $paths=switch($script:LookApp){
                PC {'M38,57 V9 H142 V57 Z M43,14 H137 V52 H43 Z M90,57 V68 M67,68 H113 M48,34 H69 L75,27 82,42 89,19 98,45 106,33 H131'}
                Camera {'M23,21 L72,5 149,25 105,44 Z M23,21 L28,45 105,67 V44 M149,25 L147,49 105,67 M51,52 L45,66 23,60 26,50 35,53 39,48 M22,50 V70 M36,31 L71,40 M49,40 L68,45 M132,45 A8,10 0 1 1 116,45 A8,10 0 1 1 132,45'}
                Net {'M14,32 L32,13 H152 L169,32 V60 H14 Z M14,32 H169 M30,62 V67 H43 V62 M136,62 V67 H150 V62 M52,21 H96 M48,25 H91 '+((0..7|ForEach-Object {"M$(25+$_*17),41 h12 v10 h-12 z"}) -join ' ')}
            }
            if($variant -eq 1){
                foreach($r in 20,42,63,76){
                    $ring=[Windows.Shapes.Ellipse]::new();$ring.Width=$r;$ring.Height=$r;$ring.Stroke=$color;$ring.Opacity=.5
                    [Windows.Controls.Canvas]::SetLeft($ring,135-$r/2);[Windows.Controls.Canvas]::SetTop($ring,39-$r/2)
                    $null=$art.Children.Add($ring)
                }
                $sweep=[Windows.Shapes.Path]::new();$sweep.Data=[Windows.Media.Geometry]::Parse('M135,39 L128,3 A37,37 0 0 1 170,28 Z')
                $sweep.Fill=$color;$sweep.Opacity=.42;$null=$art.Children.Add($sweep)
                $paths='M135,1 V77 M97,39 H173 M135,39 L164,17 M15,24 H78 M31,32 H82 M52,40 H82 M20,54 H61'
            }elseif($variant -eq 3){
                $paths=(0..12|ForEach-Object {"M0,$(39+$_) C45,$(6-$_*2) 76,$(83+$_*2) 128,$(40-$_) S174,$(15+$_*3) 190,$(31+$_*3)"}) -join ' '
            }
            $shape=[Windows.Shapes.Path]::new()
            $shape.Data=[Windows.Media.Geometry]::Parse($paths)
            $shape.Stroke=$color;$shape.StrokeLineJoin='Round'
            $shape.StrokeThickness=if($variant -eq 0){1.8}else{1.1}
            $shape.Opacity=.83;$null=$art.Children.Add($shape)
            if($width -ge 540){$null=$grid.Children.Add($artBox)}
            $copy=[Windows.Controls.StackPanel]::new();$copy.VerticalAlignment='Center'
            $title=New-DeskLabel $lead 21 ([Corevia.Skin]::Ink)
            $title.FontWeight='SemiBold';$title.Margin='4,2'
            $null=$copy.Children.Add($title)
            $null=$grid.Children.Add($copy)
            $banner.Child=$grid
            $null=$d.Hero.Children.Add($banner)
        }
        if(!$d.Private){
            if($d.Recent.Count){
                $last=$d.Items[$d.Recent[0]]
                if($last){$null=$d.Hero.Children.Add((New-DeskButton ((DeskText '↻  Resume   /   ' '↻  Reia   /   ')+(DeskText $last.En $last.Ro)) $last.Id))}
            }
            $d.State=New-DeskLabel '' 13 $color
            if($script:LookApp -ne 'PC'){
                if($variant -ne 2){$null=$copy.Children.Add($d.State)}else{$null=$d.Hero.Children.Add($d.State)}
            }
            if($script:LookApp -eq 'PC'){
                $box=[Windows.Controls.Border]::new()
                $box.Background=[Corevia.Skin]::Tile;$box.BorderBrush=[Corevia.Skin]::LineColor
                $box.CornerRadius=$look.Corners;$box.BorderThickness=1;$box.Padding='13,10';$box.Margin='4,6,6,12'
                $board=[Windows.Controls.Grid]::new();$box.Child=$board
                $stacked=$width -lt 790
                foreach($span in '1*','1.4*'){
                    $col=[Windows.Controls.ColumnDefinition]::new()
                    $col.Width=if($stacked){if($span -eq '1*'){'1*'}else{'0'}}else{$span}
                    $board.ColumnDefinitions.Add($col)
                }
                $null=$board.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
                $null=$board.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
                $bar=[Windows.Controls.StackPanel]::new()
                $bar.VerticalAlignment='Center'
                $null=$board.Children.Add($bar)
                $d.Metrics=@{}
                $keys=[Windows.Controls.Primitives.UniformGrid]::new();$keys.Rows=1;$keys.Columns=3
                foreach($series in 'Cpu','Ram','Disk'){
                    $metric=New-DeskButton '' ('plot:'+$series)
                    $metric.Padding='6,8';$metric.HorizontalContentAlignment='Center'
                    $selected=$series -eq $d.Series
                    $metric.Background=if($selected){[Corevia.Skin]::Elevated}else{[Corevia.Skin]::Surface}
                    if($selected){$metric.BorderBrush=$color}
                    $metricBlock=[Windows.Controls.StackPanel]::new()
                    $unit=New-DeskLabel (@{Cpu='CPU';Ram='RAM';Disk='SSD / HDD'}[$series]) 11 $color
                    $unit.FontFamily='Consolas';$unit.HorizontalAlignment='Center'
                    $value=New-DeskLabel '—' $(if($variant -eq 2){17}else{22}) ([Corevia.Skin]::Ink)
                    $value.FontWeight='SemiBold';$value.HorizontalAlignment='Center'
                    $d.Metrics[$series]=$value
                    $null=$metricBlock.Children.Add($unit);$null=$metricBlock.Children.Add($value)
                    $metric.Content=$metricBlock
                    [Windows.Automation.AutomationProperties]::SetName($metric,$series)
                    $null=$keys.Children.Add($metric)
                }
                $null=$bar.Children.Add($keys)
                $graph=[Windows.Controls.StackPanel]::new()
                $graph.Margin='15,0,8,2'
                [Windows.Controls.Grid]::SetColumn($graph,[int](!$stacked))
                [Windows.Controls.Grid]::SetRow($graph,[int]$stacked)
                $null=$board.Children.Add($graph)
                $graphTitle=[Windows.Controls.DockPanel]::new()
                $history=New-DeskLabel (DeskText 'Last 30 samples' 'Ultimele 30 de citiri') 12 ([Corevia.Skin]::Secondary)
                [Windows.Controls.DockPanel]::SetDock($history,'Right')
                $null=$graphTitle.Children.Add($history);$null=$graphTitle.Children.Add($d.State)
                $null=$graph.Children.Add($graphTitle)
                $chart=[Windows.Controls.Viewbox]::new();$chart.Stretch='Fill'
                $chart.Height=if($variant -eq 2 -or $stacked){49}elseif($d.Cover.ActualHeight -lt 600){55}else{80}
                $canvas=[Windows.Controls.Canvas]::new();$canvas.Width=120;$canvas.Height=26
                foreach($y in 2,7.5,13,18.5,24){
                    $rule=[Windows.Shapes.Line]::new()
                    $rule.X2=120;$rule.Y1=$y;$rule.Y2=$y
                    $rule.Stroke=[Corevia.Skin]::LineColor;$rule.StrokeThickness=.23
                    $null=$canvas.Children.Add($rule)
                }
                $d.Fill=[Windows.Shapes.Polygon]::new()
                $d.Fill.Fill=$color;$d.Fill.Opacity=.13
                $null=$canvas.Children.Add($d.Fill)
                $d.Plot=[Windows.Shapes.Polyline]::new();$d.Plot.StrokeThickness=.55;$d.Plot.StrokeLineJoin='Round'
                $null=$canvas.Children.Add($d.Plot);$chart.Child=$canvas
                $chart.Add_MouseMove({param($source,$evt)
                    $points=$script:Desk.Plot.Points
                    if($points.Count){
                        $n=[int][math]::Round($evt.GetPosition($source).X/$source.ActualWidth*30)-(30-$points.Count)
                        if($n -ge 0 -and $n -lt $points.Count){
                            $script:Desk.State.Text=$script:Desk.Series.ToUpperInvariant()+'  /  '+[Math]::Round((24-$points[$n].Y)/.22)+'%'
                        }
                    }
                })
                $chart.Add_MouseLeave({Update-DeskStatus})
                $null=$graph.Children.Add($chart);$null=$d.Hero.Children.Add($box)
            }
            Update-DeskStatus
        }
    }
    if(!$q -and !$d.Group){
        $rows=@($rows|Where-Object {$_.Id -notin $d.Hidden})
        $rows=@(foreach($id in $d.Order){$rows|Where-Object Id -eq $id})+@($rows|Where-Object {$_.Id -notin $d.Order})
    }
    $num=0
    foreach($entry in $rows){
        $num++
        $row=[Windows.Controls.DockPanel]::new()
        $row.Width=$cardWidth
        $pin=New-DeskButton $(if($entry.Id -in $d.Pins){'★'}else{'☆'}) ('pin:'+$entry.Id) 36
        $pin.ToolTip=DeskText 'Pin / unpin' 'Fixează / elimină'
        $pin.Padding=0;$pin.Foreground=$color;$pin.HorizontalContentAlignment='Center'
        $pin.Margin='0,4,4,4';$pin.FontSize=17;$pin.IsEnabled=!$d.Private
        [Windows.Controls.DockPanel]::SetDock($pin,'Right')
        $null=$row.Children.Add($pin)
        $title=DeskText $entry.En $entry.Ro
        $b=New-DeskButton $title $entry.Id
        $b.Margin='4,4,2,4'
        $b.MinHeight=if($d.Cover.ActualHeight -lt 590){@(68,64,44,65)[$variant]+$look.Gap}else{@(82,80,54,88)[$variant]+$look.Gap}
        $b.IsEnabled=!$d.Private
        $panel=[Windows.Controls.DockPanel]::new()
        $glyphs=@{PC=@(0xE9D9,0xE7E8,0xE9CA,0xEDA2,0xE81C,0xE83F);Camera=@(0xE722,0xE713,0xE714,0xE774,0xE8B7,0xE945);Net=@(0xE968,0xE7F8,0xE9D9,0xE8CC,0xE945,0xE7BA)}
        $number=New-DeskLabel $(if($variant -eq 2){'{0:00}' -f $num}else{[string][char]$glyphs[$script:LookApp][$entry.Ordinal%6]}) 12 $color
        if($variant -ne 2){$number.FontFamily='Segoe MDL2 Assets';$number.FontSize=18*$look.IconScale/100}else{$number.FontFamily='Consolas'}
        $null=$panel.Children.Add($number)
        $text=New-DeskLabel $title $(if($variant -eq 2){13}else{14}) '#EBF6FF'
        $text.MaxWidth=[math]::Max(72,$cardWidth-134)
        if($variant -eq 2){$text.FontFamily='Consolas'}
        $tip=Get-DeskTip $entry
        if($tip -and $variant -ne 2 -and $cardWidth -gt 285){
            $stack=[Windows.Controls.StackPanel]::new()
            $text.Margin='6,1'
            $sub=New-DeskLabel $tip 12 '#ADC6CE'
            $sub.Foreground=[Corevia.Skin]::Secondary;$sub.FontWeight='Normal';$sub.Margin='6,1';$sub.MaxWidth=$text.MaxWidth
            $null=$stack.Children.Add($text);$null=$stack.Children.Add($sub)
            $null=$panel.Children.Add($stack)
        }else{$null=$panel.Children.Add($text)}
        if($tip){$b.ToolTip=$tip}
        [Windows.Automation.AutomationProperties]::SetName($pin,($pin.ToolTip+' '+$title))
        $b.Content=$panel
        if(!$d.Private){
            $menu=[Windows.Controls.ContextMenu]::new();$menu.Background=[Corevia.Skin]::Tile;$menu.Foreground=[Corevia.Skin]::Ink
            $menu.Padding=5;$menu.BorderBrush=[Corevia.Skin]::LineColor
            foreach($action in @('first',$(if($entry.Id -in $d.Hidden){'show'}else{'hide'}))){
                $opt=[Windows.Controls.MenuItem]::new();$opt.Uid="card:$action`:$($entry.Id)"
                $opt.Header=switch($action){first{DeskText 'Move to top' 'Mută la început'} show{DeskText 'Show on dashboard' 'Arată în panou'} hide{DeskText 'Hide on dashboard' 'Ascunde în panou'}}
                $opt.Padding='12,7';$opt.Add_Click({param($source,$evt)Invoke-DeskRoute $source.Uid})
                [void]$menu.Items.Add($opt)
            }
            $b.ContextMenu=$menu
        }
        if($entry.Id -eq 'Studio'){$b.BorderBrush=[Corevia.Skin]::Highlight;$b.Background=[Corevia.Skin]::Elevated}
        [Windows.Automation.AutomationProperties]::SetName($b,$title)
        $null=$row.Children.Add($b)
        $null=$d.Tools.Children.Add($row)
    }
    $d.Cursor=0
    if($q -and $num){Move-DeskCursor 0}
    if(!$num){
        $msg=if(!$q -and $d.Group -eq 4){DeskText 'Use ☆ on a tool to pin it here.' 'Apasă ☆ pe un instrument pentru a-l fixa aici.'}
        elseif(!$q -and $d.Group -eq 5){DeskText 'Tools you open will appear here.' 'Aici vei găsi instrumentele deschise recent.'}
        else{DeskText 'No matching tools. Esc clears the search.' 'Nu am găsit rezultate. Esc șterge căutarea.'}
        $null=$d.Tools.Children.Add((New-DeskLabel $msg 14 '#D3DFEA'))
    }
    if(!$q){$d.Scroll.ScrollToTop()}
}
function Update-DeskStatus{
    $d=$script:Desk
    if(!$d -or !$d.State -or $d.Private -or $d.Cover.Visibility -ne 'Visible'){return}
    if($script:LookApp -eq 'PC' -and $d.Plot){
        $d.Plot.Points=(C ($d.Series+'Trend')).Points
        $area=[Windows.Media.PointCollection]::new()
        if($d.Plot.Points.Count){
            $area.Add([Windows.Point]::new($d.Plot.Points[0].X,24))
            foreach($pt in $d.Plot.Points){$area.Add($pt)}
            $area.Add([Windows.Point]::new($d.Plot.Points[$d.Plot.Points.Count-1].X,24))
        }
        $d.Fill.Points=$area
        foreach($key in 'Cpu','Ram','Disk'){$d.Metrics[$key].Text=(C ($key+'Value')).Text}
        $d.Plot.Stroke=[Corevia.Skin]::Highlight
        $d.Plot.ToolTip=$d.Series.ToUpperInvariant()+'  /  '+(C ($d.Series+'Value')).Text
    }
    $d.State.Text=switch($script:LookApp){
        PC {$d.Series.ToUpperInvariant()+"    /    "+(C ($d.Series+"Value")).Text}
        Camera {if($script:DevicesGrid.Items.Count -eq 1){DeskText '1 device in inventory' '1 dispozitiv în inventar'}else{"$($script:DevicesGrid.Items.Count)  "+(DeskText 'devices in inventory' 'dispozitive în inventar')}}
        Net {
            if(!$script:RouterView){DeskText 'No router connected' 'Niciun router conectat'}
            else{
                $age=if($script:RouterSampleUtc){[math]::Max(0,[int]([datetime]::UtcNow-$script:RouterSampleUtc).TotalSeconds)}else{0}
                $status=if($script:Failures){DeskText 'Offline · last sample' 'Offline · ultima citire'}
                    elseif($script:RouterExample){DeskText 'Offline demo' 'Exemplu offline'}
                    elseif($age -gt 90){DeskText 'Stale · last sample' 'Date vechi · ultima citire'}
                    else{DeskText 'Last sample' 'Ultima citire'}
                "$status   $age s   /   $(@($script:RouterView.Ports).Count) "+(DeskText 'ports' 'porturi')
            }
        }
    }
}

function Initialize-Desk($test){
    $cover=[Windows.Controls.Border]::new()
    $cover.Padding='14,10';$cover.Visibility='Collapsed'
    [Windows.Controls.Panel]::SetZIndex($cover,40)
    $hostGrid=$window.Content
    $row=1
    if($script:LookApp -eq 'Camera'){$hostGrid=$window.FindName('MainWorkspace').Parent}
    if($script:LookApp -eq 'Net'){$row=2}
    [Windows.Controls.Grid]::SetRow($cover,$row)
    $null=$hostGrid.Children.Add($cover)
    $dock=[Windows.Controls.DockPanel]::new()
    $cover.Child=$dock
    $pref=Join-Path ([Corevia.Look]::SettingsDirectory) ("desk-"+$script:LookApp+".json")
    $script:Desk=$d=@{Hidden=@();Order=@();Pending="";Cover=$cover;Test=$test;Items=[ordered]@{};Private=$false;Pins=@();Recent=@();Group=0;Basic=$true;Help=$false;Pref=$pref;Previous=$null;State=$null;Plot=$null;Series="Cpu"}
    $d.Template=New-DeskTemplate
    $script:DeskRequest=''
    foreach($line in ((Get-DeskData) -split '\r?\n')){
        $id,$en,$ro,$group=$line.Split('|')
        if($id -eq "Wall" -and $Edition -ne "Full"){continue}
        if($id){$d.Items[$id]=@{Id=$id;En=$en;Ro=$ro;Group=[int]$group;IndexText=(ConvertTo-DeskQuery "$en $ro $id");Ordinal=$d.Items.Count}}
    }
    if(!$test -and !(Test-Layout96 $pref) -and (Test-Layout96 ($pref+'.bak'))){$pref+='.bak'}
    if(!$test -and [IO.File]::Exists($pref)){
        try{
            if([IO.FileInfo]::new($pref).Length -lt 8192){
                $data=[IO.File]::ReadAllText($pref)|ConvertFrom-Json
                $d.Basic=[bool]$data.Basic;$d.Private=[bool]$data.Privacy
                foreach($field in 'Hidden','Order'){
                    if($data.PSObject.Properties[$field]){$d[$field]=@($data.$field|Where-Object {$_ -is [string] -and $d.Items.Contains($_)}|Select-Object -Unique)}
                }
                $layoutPref=Restore-DeskLayout $data
                $d.Pins=$layoutPref.Pins;$d.Group=$layoutPref.Group
                if($data.PSObject.Properties['Previous'] -and $data.Previous){$d.Previous=Restore-DeskLayout $data.Previous}
                $d.Recent=@($data.Recent|Where-Object {$_ -is [string] -and $d.Items.Contains($_)}|Select-Object -Unique -First 6)

            }
        }catch{}
    }
    $head=[Windows.Controls.WrapPanel]::new()
    [Windows.Controls.DockPanel]::SetDock($head,'Top')
    $null=$dock.Children.Add($head)
    $d.Title=New-DeskLabel '' 16 '#DEFFFF'
    $d.Back=New-DeskButton '' 'close'
    $d.Mode=New-DeskButton '' 'mode'
    $d.Shield=New-DeskButton '' 'shield'
    $d.Search=[Windows.Controls.TextBox]::new()
    $d.Search.Style=[Windows.Style]::new([Windows.Controls.TextBox])
    $inputStyle=$window.TryFindResource('CoreviaInput')
    if($inputStyle){$d.Search.Template=$inputStyle}
    $d.Search.FontSize=14;$d.Search.BorderThickness=1
    [Windows.Automation.AutomationProperties]::SetName($d.Search,'Search / Caută')
    $d.Search.Width=232;$d.Search.Padding='8,5';$d.Search.Margin='3';$d.Search.MinHeight=31;$d.Search.VerticalContentAlignment='Center'
    $d.Search.ToolTip=DeskText 'Search all tools' 'Caută în toate instrumentele'
    $help=New-DeskButton '?' 'help';$help.ToolTip=DeskText 'Offline help' 'Ajutor offline'
    $reset=New-DeskButton '↺' 'reset';$reset.ToolTip=DeskText 'Reset dashboard' 'Resetează dashboardul'
    $undo=New-DeskButton '↶' 'undo';$undo.ToolTip=DeskText 'Undo dashboard reset' 'Anulează resetarea dashboardului'
    $d.Undo=$undo
    $d.Link=New-DeskButton 'Link' 'Project'
    $d.Diagnostics=New-DeskButton '◈' 'Diagnostics';$d.Diagnostics.ToolTip=DeskText 'App diagnostics' 'Diagnostic intern'
    foreach($v in $d.Back,$d.Mode,$d.Shield,$d.Link,$d.Diagnostics,$help,$reset,$undo){$null=$head.Children.Add($v)}
    $scroll=[Windows.Controls.ScrollViewer]::new()
    $scroll.HorizontalScrollBarVisibility='Disabled';$scroll.VerticalScrollBarVisibility='Hidden'; $scroll.PanningMode='VerticalOnly'
    $d.Scroll=$scroll
    $null=$dock.Children.Add($scroll)
    $layout=[Windows.Controls.StackPanel]::new()
    $scroll.Content=$layout
    $bar=[Windows.Controls.WrapPanel]::new();$null=$layout.Children.Add($bar)
    foreach($v in $d.Title,(New-DeskLabel '⌕   Ctrl+K' 13 '#B5D7DF'),$d.Search){$null=$bar.Children.Add($v)}
    $d.Msg=New-DeskLabel '' 13 '#C1D5E6';$d.Msg.Margin='6,1,6,5';$null=$layout.Children.Add($d.Msg)
    $d.Hero=[Windows.Controls.StackPanel]::new();$null=$layout.Children.Add($d.Hero)
    $area=[Windows.Controls.DockPanel]::new();$null=$layout.Children.Add($area)
    $d.Menu=[Windows.Controls.WrapPanel]::new();$null=$area.Children.Add($d.Menu)
    $d.Tools=[Windows.Controls.WrapPanel]::new();$null=$area.Children.Add($d.Tools)
    $d.Search.Add_TextChanged({Update-DeskView})
    $d.Search.Add_PreviewKeyDown({param($source,$evt)
        if($evt.Key -in 'Up','Down' -and $source.Text.Trim()){
            $evt.Handled=$true;Move-DeskCursor $(if($evt.Key -eq 'Down'){1}else{-1});return
        }
        if($evt.Key -eq 'Return' -and $source.Text.Trim() -and $script:Desk.Tools.Children.Count -and $script:Desk.Tools.Children[0] -is [Windows.Controls.DockPanel]){
            $evt.Handled=$true;Invoke-DeskRoute $script:Desk.Tools.Children[$script:Desk.Cursor].Children[1].Uid
        }
    })
    $d.Language=[Corevia.FieldLanguage]::English
    $d.Refresh=[Windows.Threading.DispatcherTimer]::new()
    $d.Refresh.Interval=[timespan]::FromMilliseconds(150)
    $d.Refresh.Add_Tick({$script:Desk.Refresh.Stop();Update-DeskView})
    $cover.Add_SizeChanged({param($o,$e)if($e.WidthChanged){$script:Desk.Refresh.Stop();$script:Desk.Refresh.Start()}})
    $d.Poll=[Windows.Threading.DispatcherTimer]::new()
    $d.Poll.Interval=[timespan]::FromSeconds(3)
    $d.Poll.Add_Tick({
        if($script:Desk.Language -ne [Corevia.FieldLanguage]::English){$script:Desk.Language=[Corevia.FieldLanguage]::English;Update-DeskView}
        Update-DeskStatus
    })
    $cover.Add_IsVisibleChanged({param($o,$e)if($e.NewValue){$script:Desk.Poll.Start()}else{$script:Desk.Poll.Stop()}})
    $window.Add_Closed({$script:Desk.Poll.Stop();$script:Desk.Refresh.Stop()})
    $key=$window.FindName('DeskKey')
    $key.ToolTip=DeskText 'Dashboard  /  Ctrl+K' 'Centru  /  Ctrl+K'
    [Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($key,$true)
    $key.Add_Click({Set-DeskVisible ($script:Desk.Cover.Visibility -ne 'Visible')})
    $window.Add_PreviewKeyDown({param($sender,$eventArgs)
        if($eventArgs.Key -eq 'K' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control'){
            $eventArgs.Handled=$true;Set-DeskVisible $true $true
        }elseif($eventArgs.Key -eq 'Escape' -and $script:Desk.Cover.IsVisible){
            $eventArgs.Handled=$true
            if($script:Desk.Search.Text.Length){$script:Desk.Search.Clear()}else{Set-DeskVisible $false}
        }
    })
    if(!$test -and !$SafeMode){
        if($DeskTool -eq 'Privacy'){$d.Private=$true;$DeskTool='';$d.Group=0}
        if($DeskTool -in 'Wizard','Align','Power' -and $script:LookApp -eq 'Camera'){$DeskTool=@{Wizard='@install';Align='@live';Power='@capacity'}[$DeskTool]}
        if($DeskTool -and ($d.Items.Contains($DeskTool) -or $DeskTool -in "Diagnostics","Assistant","Monitor","Project","Workflow")){$d.Group=0}
        Set-DeskVisible $true
        if($DeskTool -and ($d.Items.Contains($DeskTool) -or $DeskTool -in "Diagnostics","Assistant","Monitor","Project","Workflow")){
            if($DeskTool -in 'Diagnostics','Studio','Assistant','Monitor','Project','Workflow'){
                $d.Pending=$DeskTool
                $window.Add_ContentRendered({if($script:Desk.Pending){$route=$script:Desk.Pending;$script:Desk.Pending='';Invoke-DeskRoute $route}})
            }else{
                $d.Search.Text=$d.Items[$DeskTool].En
            }
        }
    }
}
function Test-DeskView {
    $d=$script:Desk
    if(!$d.Test){throw 'Not a test instance'}
    Set-DeskVisible $true
    $window.UpdateLayout()
    Update-DeskView
    $window.UpdateLayout()
    if($env:COREVIA_DESK_PREVIEW -and $size[0] -eq 1366){
        $dest=Join-Path $env:COREVIA_DESK_PREVIEW ($script:LookApp+'-'+[Corevia.Look]::Names[[Corevia.Look]::Current.Index]+'.png')
        if(!(Test-Path $dest)){
            $target=$d.Cover
            $image=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$target.ActualWidth,[int]$target.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
            $drawing=[Windows.Media.DrawingVisual]::new()
            $dc=$drawing.RenderOpen()
            $dc.DrawRectangle([Windows.Media.VisualBrush]::new($target),$null,[Windows.Rect]::new(0,0,$target.ActualWidth,$target.ActualHeight))
            $dc.Close();$image.Render($drawing)
            $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
            $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($image))
            $stream=[IO.File]::Open($dest,[IO.FileMode]::CreateNew)
            try{$encoder.Save($stream)}finally{$stream.Dispose()}
        }
    }
    if(!$d.Cover.IsVisible -or !$d.Back.IsVisible -or $d.Scroll.ViewportHeight -lt 30 -or !$d.Tools.Children.Count){throw "Desk layout: $($window.Width) $($window.Height) $($d.Scroll.ViewportHeight)"}
    if($size[0] -eq 1366){Show-Station -Check}
    $first=$d.Items.Values|Select-Object -First 1
    Invoke-DeskRoute ('card:hide:'+$first.Id)
    if($first.Id -notin $d.Hidden){throw 'Card hide'}
    Invoke-DeskRoute ('card:show:'+$first.Id)
    Invoke-DeskRoute ('card:first:'+$first.Id)
    if($first.Id -in $d.Hidden -or $d.Order[0] -ne $first.Id){throw 'Card show/order'}
    Invoke-DeskRoute ('pin:'+$first.Id)
    Invoke-DeskRoute 'group:4'
    if($d.Tools.Children.Count -ne 1){throw 'Pinned route'}
    Invoke-DeskRoute 'reset';Invoke-DeskRoute 'undo'
    if($first.Id -notin $d.Pins -or $first.Id -notin $d.Order){throw 'Restore pins'}
    Invoke-DeskRoute 'shield'
    if($d.Back.IsEnabled -or $d.Tools.Children[0].Children[1].IsEnabled){throw 'Presentation'}
    Invoke-DeskRoute 'shield';Invoke-DeskRoute 'reset'
    $d.Search.Text=$first.En
    if(!$d.Tools.Children.Count){throw 'Search'}
    $d.Search.Text='a'
    Move-DeskCursor 1
    if($d.Cursor -ne 1 -or (ConvertTo-DeskQuery 'REȚEA') -ne 'retea'){throw 'Keyboard search'}
    $d.Search.Text='zzz-no-tool'
    if($d.Tools.Children[0] -is [Windows.Controls.DockPanel]){throw 'Unexpected match'}
    $d.Search.Clear()
    Set-DeskVisible $false
}
