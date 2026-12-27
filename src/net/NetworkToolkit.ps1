#requires -Version 5.1
[CmdletBinding()]
param([string]$Appearance='',[string]$DeskTool='',[ValidateSet('Lite')]$Edition='Lite',[switch]$SafeMode,[switch]$SmokeTest,[ValidateRange(0,172800)][int]$SoakSeconds=0,[string]$UiSnapshotPath='')
$ErrorActionPreference='Stop'
    Add-Type -AssemblyName PresentationFramework;Add-Type -AssemblyName PresentationCore;Add-Type -AssemblyName WindowsBase;Add-Type -AssemblyName System.Windows.Forms
. (Join-Path $PSScriptRoot 'Core/Appearance.ps1')
if(![Corevia.Look]::Start($Appearance,($SmokeTest -or [bool]$UiSnapshotPath))){return}
$script:ToolRoot=$PSScriptRoot
if($SafeMode -or [Windows.Input.Keyboard]::Modifiers -eq 'Shift'){$SafeMode=$true;$Edition='Lite';[Windows.Media.RenderOptions]::ProcessRenderMode='SoftwareOnly'}
$script:Edition=$Edition
$script:ToolVersion='9.7.0'
$script:ReportsRoot=Join-Path $ToolRoot 'Reports\NET'
$script:LogsRoot=Join-Path $ToolRoot 'Logs\NET'
$script:CoreRoot=Join-Path $ToolRoot 'Core'
$script:Paths=@{}
foreach($key in 'Network','Topology','Switch','Snmp','Triage','OpsLab','Diagnostic','History','Report','Configuration','Intelligence','Guide'){
    $script:Paths[$key]=Join-Path $CoreRoot ($key+'Engine.ps1')
}
$script:Paths.Field=Join-Path $CoreRoot 'FieldDiagnosticsEngine.ps1'
$script:Paths.Extended=Join-Path $CoreRoot 'ExtendedAudit.ps1'
foreach($name in 'ConfigurationEngine','HistoryEngine','ReportEngine','NetworkEngine','TriageEngine','OpsLabEngine','TopologyEngine','SwitchEngine','IntelligenceEngine','GuideEngine','ResponsiveLayout','SharedViews','NetworkViews','ServiceTools','UtilityManager','OfflineDesk','RouterOS','PortChanges','DarkWindow','FieldStation','FieldNet','Telemetry','Dashboard'){
    . (Join-Path $CoreRoot ($name+'.ps1'))
}
$script:Settings=Import-PCMOperatorSettings $ToolRoot
$script:OperatorIdentity=Get-PCMOperatorIdentity $script:Settings
$script:SessionId=[guid]::NewGuid().ToString('N')
$script:ActionMap=@{}
$script:ActiveModule='Network'
$script:OfflineMode=$true
$script:DarkTheme=$false
$script:SessionEvents=[Collections.Generic.List[object]]::new()
$script:UtilitiesUi=@{AllItems=@()}
$script:Worker=$null
$script:LogoImageSource=Get-PCMLogoImageSource
$markup=@"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="Corevia NET OPS 9.7" Width="1330" Height="860" MinWidth="580" MinHeight="395" WindowStartupLocation="CenterScreen" Background="#070E18" Foreground="#DBEEFC" FontFamily="Segoe UI" UseLayoutRounding="True">
 <Window.Resources>$script:ViewResources
 <Style TargetType="TabControl"><Setter Property="Background" Value="#071321"/><Setter Property="Foreground" Value="#DBEEFC"/><Setter Property="BorderBrush" Value="#27506D"/></Style>
 </Window.Resources>
 <Grid Background="#071321"><Grid.RowDefinitions><RowDefinition Height="61"/><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="50"/></Grid.RowDefinitions>
 <Border x:Name="Header" Background="{StaticResource HeaderGradient}" Padding="16,0,9,0">
  <DockPanel>
   <Button x:Name="DeskKey" Content="▦" DockPanel.Dock="Right" Width="38" Height="36" Padding="0" Margin="2,0" FontSize="19"/><Button x:Name="AppearanceButton" DockPanel.Dock="Right" Content="◐" Width="42" Height="36" Padding="0" Margin="4,0" FontSize="20"/>
   <CheckBox x:Name="LocalOnly" DockPanel.Dock="Right" Foreground="#D5FAFF" Content="Fără internet" ToolTip="Omite testele externe automate. Testele manuale pot contacta ținta aleasă." Margin="8,0,18,0" IsChecked="True" VerticalAlignment="Center"/>
   <Border Width="39" Height="39" Padding="3" Margin="0,0,12,0" CornerRadius="5" Background="White"><Image x:Name="Logo"/></Border>
   <StackPanel VerticalAlignment="Center"><TextBlock x:Name="Title" FontSize="18" FontWeight="Bold" Foreground="White" TextTrimming="CharacterEllipsis"/><TextBlock x:Name="Operator" Foreground="#79DFCF" FontFamily="Consolas" TextTrimming="CharacterEllipsis"/></StackPanel>
  </DockPanel>
 </Border>
 <Grid Grid.Row="2"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
 <ScrollViewer Width="174" Name="Rail" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel Margin="8,10,0,6">
 <Button Name="Fold" Content="☰    Meniu" ToolTip="Restrânge sau extinde meniul"/>
 <StackPanel x:Name="Nav"/>
 <Button Name="FieldNet" Background="#076B75" Content="Field Mode" ToolTip="Field Mode"/>
 </StackPanel></ScrollViewer>
 <ScrollViewer Grid.Column="1" x:Name="Viewport" Margin="10,0" CanContentScroll="False">
   <TabControl x:Name="MainTabs" Width="{Binding ViewportWidth,ElementName=Viewport}" Height="{Binding ViewportHeight,ElementName=Viewport}" Foreground="#DBEEFC" ItemContainerStyle="{StaticResource HiddenMainTabItem}" Background="Transparent" BorderThickness="0">
    <TabItem Header="Dashboard">
     <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
      <StackPanel Margin="5,8,7,18">
       <Border Background="#091F36" CornerRadius="7" Padding="18,14">
        <StackPanel>
         <DockPanel><TextBlock DockPanel.Dock="Right" FontFamily="Consolas" Foreground="#75EBD7" Name="RouterState" VerticalAlignment="Center" Text="DECONECTAT"/>
          <TextBlock Text="MikroTik   /   RouterOS 7" Foreground="White" FontWeight="SemiBold" FontSize="20"/></DockPanel>
         <TextBlock Foreground="#BED5ED" Margin="0,6,0,9" TextWrapping="Wrap" Text="Acces doar pentru citire  •  REST prin HTTPS, cu certificat de încredere. Se contactează numai adresa introdusă."/>
         <WrapPanel>
          <StackPanel Width="207" Margin="0,2,12,8"><TextBlock Text="IP sau DNS" Foreground="#8AE3DD" Margin="0,0,0,5"/><TextBox Name="RouterAddress"  Background="#102D46" Foreground="#F1FAFF" CaretBrush="#55E5C5" BorderBrush="#396484" Height="36" Padding="8,4" VerticalContentAlignment="Center"/></StackPanel>
          <StackPanel Width="74" Margin="0,2,12,8"><TextBlock Text="HTTPS" Foreground="#8AE3DD" Margin="0,0,0,5"/><TextBox Name="RouterPort" Text="443" Background="#102D46" Foreground="#F1FAFF" CaretBrush="#55E5C5" BorderBrush="#396484" Height="36" Padding="8,4" VerticalContentAlignment="Center"/></StackPanel>
          <StackPanel Width="155" Margin="0,2,12,8"><TextBlock Text="Utilizator" Foreground="#8AE3DD" Margin="0,0,0,5"/><TextBox Name="RouterUser"  Background="#102D46" Foreground="#F1FAFF" CaretBrush="#55E5C5" BorderBrush="#396484" Height="36" Padding="8,4" VerticalContentAlignment="Center"/></StackPanel>
          <StackPanel Width="183" Margin="0,2,12,8"><TextBlock Text="Parolă" Foreground="#8AE3DD" Margin="0,0,0,5"/><PasswordBox Name="RouterSecret"  Background="#102D46" Foreground="#F1FAFF" CaretBrush="#55E5C5" BorderBrush="#396484" Height="36" Padding="8,4" VerticalContentAlignment="Center"/></StackPanel>
          <Button Name="RouterConnect" Content="Conectare" Margin="0,23,10,8" Style="{StaticResource PrimaryButton}"/>
          <Button Name="RouterClear" Content="Deconectare" Margin="0,23,8,8"/>
         </WrapPanel>
         <WrapPanel><Button Name="UseGateway" Content="Preia gateway-ul local"/><Button Name="RouterRefresh" Content="Actualizează"/><TextBlock Foreground="#B4D1E4" Margin="5,0,10,6" VerticalAlignment="Center" Text="Reîmprospătare"/>
          <ComboBox Name="RouterInterval" Width="115" Margin="0,0,12,6" SelectedIndex="0"><ComboBoxItem Content="Manual"/><ComboBoxItem Content="10 secunde"/><ComboBoxItem Content="30 secunde"/><ComboBoxItem Content="60 secunde"/></ComboBox>
          <Button Name="EditBoard" Content="▦  Personalizează" Background="#125264"/><Button Name="Timeline" Content="Evoluție 8 h"/><CheckBox Name="Chime" Content="Sunet" VerticalAlignment="Center" Margin="3,0,14,7"/>
          <Button Name="RouterDemo" Content="Exemplu offline"/><Button Name="OtherDevices" Content="Alte mărci  /  SNMP"/>
         </WrapPanel>
         <TextBlock Name="RouterHint" TextWrapping="Wrap" Foreground="#B7EAE7" Text="Introdu datele unui cont cu acces de citire. Parola nu se salvează pe disc."/>
        </StackPanel>
       </Border>
       <Border Margin="0,12,0,10" Padding="16,12" Background="#10263B" CornerRadius="6" BorderBrush="#27506D" BorderThickness="1">
        <StackPanel><TextBlock Foreground="#DBEEFC" Name="RouterModel" Text="Echipament neconectat" FontSize="19" FontWeight="SemiBold" TextWrapping="Wrap"/>
         <TextBlock Name="RouterSpecs" TextWrapping="Wrap" Margin="0,4,0,10" Foreground="#B6D3E5" Text="Identitatea, resursele și porturile vor apărea aici după conectare."/>
         <UniformGrid Name="RouterCards" Columns="4">
          <Border Background="#11324B" CornerRadius="5" Margin="0,0,7,7" Padding="12,9"><StackPanel><TextBlock Text="CPU" FontSize="11" Foreground="#80E7D7" FontFamily="Consolas"/><TextBlock Name="RouterCpu" FontSize="17" Foreground="White" FontWeight="SemiBold" Text="—" TextWrapping="Wrap"/></StackPanel></Border>
          <Border Background="#11324B" CornerRadius="5" Margin="0,0,7,7" Padding="12,9"><StackPanel><TextBlock Text="RAM FOLOSITĂ / TOTAL" FontSize="11" Foreground="#80E7D7" FontFamily="Consolas"/><TextBlock Name="RouterMemory" FontSize="17" Foreground="White" FontWeight="SemiBold" Text="—" TextWrapping="Wrap"/></StackPanel></Border>
          <Border Background="#11324B" CornerRadius="5" Margin="0,0,7,7" Padding="12,9"><StackPanel><TextBlock Text="TIMP DE FUNCȚIONARE" FontSize="11" Foreground="#80E7D7" FontFamily="Consolas"/><TextBlock Name="RouterUptime" FontSize="17" Foreground="White" FontWeight="SemiBold" Text="—" TextWrapping="Wrap"/></StackPanel></Border>
          <Border Background="#11324B" CornerRadius="5" Margin="0,0,7,7" Padding="12,9"><StackPanel><TextBlock Text="INTERFEȚE ACTIVE" FontSize="11" Foreground="#80E7D7" FontFamily="Consolas"/><TextBlock Name="RouterActivity" FontSize="17" Foreground="White" FontWeight="SemiBold" Text="—" TextWrapping="Wrap"/></StackPanel></Border>
         </UniformGrid>
         <UniformGrid Name="DetailsBoard" Columns="1">
         <TextBlock Name="Power" TextWrapping="Wrap" Foreground="#55E5C5" Margin="0,6"/>
         <TextBlock Name="Alarm" TextWrapping="Wrap" Foreground="#FFD389"/>
         <TextBlock Foreground="#DBEEFC" Name="RouterSensors" TextWrapping="Wrap" Text="Senzori   /   —" Margin="0,4,0,2"/>
         </UniformGrid>
        </StackPanel>
       </Border>
       <Border Background="#10263B" BorderThickness="1" BorderBrush="#27506D" CornerRadius="6" Padding="16,12">
        <StackPanel>
         <DockPanel><Button Name="RouterReport" DockPanel.Dock="Right" Content="Adaugă în raport"/><TextBlock Foreground="#DBEEFC" Text="Porturi și interfețe" FontSize="18" FontWeight="SemiBold" VerticalAlignment="Center"/></DockPanel>
         <TextBlock Foreground="#DBEEFC" Name="RouterNote" TextWrapping="Wrap" Margin="0,3,0,10" Text="Selectează un port pentru detalii. Viteza linkului este distinctă de traficul RX / TX."/>
         <WrapPanel Name="RouterPorts"/>
         <WrapPanel Margin="0,6,0,0"><Button Name="SignalHistory" Content="Istoric și alerte"/><Button Name="PinPorts" Content="Fixează referința"/><Button Name="ResetPorts" Content="Șterge referința"/><Button Name="DemoChanges" Content="Simulează modificări" Visibility="Collapsed"/></WrapPanel>
         <TextBlock Name="ChangeHint" Foreground="#B6D3E5" Margin="0,2,0,9" TextWrapping="Wrap"/>
         <DataGrid Name="PortChanges" Visibility="Collapsed" IsReadOnly="True" CanUserAddRows="False" AutoGenerateColumns="True" ColumnWidth="*" MinColumnWidth="96" MaxHeight="178" Margin="0,0,0,10"/>
         <TextBlock Name="RouterDetails" TextWrapping="Wrap" FontWeight="SemiBold" Foreground="#55E5C5" Margin="0,3,0,10"/>
         <Border Name="Telemetry" Visibility="Collapsed" Background="#07192D" CornerRadius="6" Padding="12" Margin="0,0,0,12">
          <StackPanel><WrapPanel><TextBlock Text="● RX     " Foreground="#55E5C5"/><TextBlock Text="● TX     " Foreground="#6DB5FF"/><TextBlock Name="ScaleLabel" Foreground="#DDEEFF" TextWrapping="Wrap"/></WrapPanel>
          <Viewbox MaxHeight="128" Margin="0,8,0,0" Stretch="Fill"><Canvas Name="ChartArea" Width="800" Height="96" Background="#0B2237"/></Viewbox></StackPanel>
         </Border>
         <DataGrid Name="RouterTable" Visibility="Collapsed" IsReadOnly="True" CanUserAddRows="False" AutoGenerateColumns="True" SelectionMode="Single" ColumnWidth="Auto" MinColumnWidth="76" MaxHeight="310" HorizontalScrollBarVisibility="Auto"/>
        </StackPanel>
       </Border>
      </StackPanel>
     </ScrollViewer>
    </TabItem>
    <TabItem Header="Stație locală"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="5,9">
      <Border Background="#0C263F" CornerRadius="7" Padding="18,14" Margin="0,0,0,12"><StackPanel>
       <TextBlock Text="01    /    CONFIGURAȚIE LOCALĂ" FontFamily="Consolas" Foreground="#66E3CC"/>
       <TextBlock Text="Adaptoare și conectivitate" FontSize="22" FontWeight="Bold" Foreground="White" Margin="0,7"/>
       <TextBlock Text="Citește configurația locală. După reconectare, compară adresele, gateway-ul și DNS-ul." TextWrapping="Wrap" Foreground="#C5E6F7"/>
      </StackPanel></Border>
      <WrapPanel><Button x:Name="Baseline" Content="Citește adaptoarele" Style="{StaticResource PrimaryButton}"/><Button x:Name="Compare" Content="Compară cu prima citire" IsEnabled="False"/><Button x:Name="Copy" Content="Copiază diferențele" IsEnabled="False"/></WrapPanel>
      <DataGrid x:Name="Adapters" Visibility="Collapsed" IsReadOnly="True" AutoGenerateColumns="True" Height="147" ColumnWidth="SizeToCells"/>
      <TextBlock Foreground="#DBEEFC" x:Name="Delta" TextWrapping="Wrap" Margin="3,9,3,14" Text="Nicio citire. Nu se trimit pachete de test."/>
      <Border Style="{StaticResource Card}"><StackPanel>
        <TextBlock Text="02    /    CALCULATOR IPv4" Foreground="#55E5C5" FontFamily="Consolas" FontWeight="Bold"/>
        <TextBlock Foreground="#DBEEFC" Text="Adresă și prefix CIDR" Margin="2,10,0,5"/>
        <WrapPanel><TextBox Name="Address" Text="192.168.1.10/24" Width="194" Margin="0,0,10,7" VerticalContentAlignment="Center"/><Button Name="Calculate" Content="Calculează"/><Button Name="CopySubnet" Content="Copiază rezultatul"/></WrapPanel>
        <TextBlock Foreground="#DBEEFC" Name="Subnet" TextWrapping="Wrap" FontSize="15" LineHeight="24" FontFamily="Consolas"/>
      </StackPanel></Border>
      <Button Name="Tools" Margin="2,12,12,10" Content="Utilitare locale de rețea   →" HorizontalAlignment="Left"/>
    </StackPanel></ScrollViewer></TabItem>
    <TabItem Header="Rezultate"><Grid Margin="6"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
       <WrapPanel><Button Name="Export" Content="Exportă sesiunea HTML"/><Button Name="CopyText" Content="Copiază rezultatul"/><Button Name="OpenFolder" Content="Folder rapoarte"/></WrapPanel>
       <TextBox Grid.Row="1" x:Name="Details" Text="Rezultatele verificărilor vor apărea aici." IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" FontFamily="Consolas"/>
       <Viewbox Name="ChartBox" Grid.Row="2" MaxHeight="175" Visibility="Collapsed"><Canvas Name="Chart" Width="790" Height="310"/></Viewbox>
    </Grid></TabItem>
   </TabControl>
 </ScrollViewer></Grid>
 <Border Grid.Row="3" Background="#07192D" Padding="15,4"><DockPanel>
   <Button x:Name="Stop" Content="Oprește" DockPanel.Dock="Right" Margin="12,0,0,0" MinHeight="30" IsEnabled="False"/>
   <ProgressBar x:Name="Progress" Width="112" Margin="8,0" DockPanel.Dock="Right" VerticalAlignment="Center"/>
   <TextBlock x:Name="Status" Foreground="White" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Text="Pregătit   /   Nicio verificare pornită"/>
 </DockPanel></Border>
 </Grid>
</Window>
"@
$script:Window=[Windows.Markup.XamlReader]::Parse($markup)
Set-PCMWindowBounds $script:Window
Enable-CoreviaChrome $script:Window (C 'Header')
[Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome((C 'LocalOnly'),$true)
(C 'Logo').Source=$script:LogoImageSource
(C 'Title').Text="COREVIA   /   NET OPS 9.7   ·   $Edition"
(C 'Operator').Text=$script:OperatorIdentity.DisplayName
$script:OperationsUi=@{Chart=(C 'Chart')}
$script:NetworkUi=New-PCMNetworkLabTab
$script:SwitchUi=New-PCMSwitchInspectorTab
$script:OpsLabUi=New-PCMOpsLabTab
$script:NetworkGuideUi=New-PCMGuideTab -Module Network -Header 'Ghid Rețea'
$script:TriageUi=New-PCMTriageTab
foreach($profile in Get-PCMTriageProfiles|Where-Object Modul -eq Network){$null=$script:TriageUi.Profile.Items.Add($profile)}
$script:TriageUi.Profile.SelectedIndex=0
$script:History=[Collections.Generic.List[string]]::new()
$script:NavButtons=@{}
function Update-NetLayout {
    $view=C 'Viewport'
    $tabs=C 'MainTabs'
    $name=$tabs.SelectedItem.Header
    $tabs.MinWidth=if($name -in 'Rețea','OPS LAB'){902}elseif($name -eq 'Ghid Rețea'){620}else{480}
    $tabs.MinHeight=if($name -in 'Dashboard','Stație locală','Rezultate'){185}elseif($name -in 'Ghid Rețea','Triere rapidă','Switch Inspector' -and $view.ActualWidth -lt 910){960}else{620}
    Set-PCMScrollAxes $view $tabs.MinWidth $tabs.MinHeight
}
function Select-NetPage($name){
    $tabs=C 'MainTabs'
    $tabs.SelectedItem=$tabs.Items|Where-Object Header -eq $name|Select-Object -First 1
    foreach($key in $script:NavButtons.Keys){
        $b=$script:NavButtons[$key]
        $script:LookSelection=$name
        if([Corevia.Skin]::Active){[Corevia.Skin]::Navigation($b,($key -eq $name));continue}
        $b.Background=Brush $(if($key -eq $name){'#056F75'}else{'#15344D'})
        $b.Foreground=Brush $(if($key -eq $name){'#FFFFFF'}else{'#DDF6FF'})
    }
    Update-NetLayout
    (C 'Viewport').ScrollToHome()
}
foreach($name in 'Dashboard','Stație locală','Rețea','Triere rapidă','Switch Inspector','OPS LAB','Rezultate','Ghid Rețea'){
    $b=[Windows.Controls.Button]::new()
    $b.Content=if($name -eq 'Rețea'){'Audit și teste'}else{$name}
    $b.ToolTip=$b.Content
    $b.Padding='8,6';$b.Uid=$name
    $b.Add_Click({param($source,$evt)Select-NetPage $source.Uid})
    $script:NavButtons[$name]=$b
    $null=(C 'Nav').Children.Add($b)
}
function Set-FieldRail([bool]$mini){
    $script:Mini=$mini
    (C 'Rail').Width=if($mini){64}else{174}
    (C 'Fold').Content=if($mini){'☰'}else{'☰    Meniu'}
    (C 'FieldNet').Content=if($mini){'★'}else{'Field Mode'}
    $index=0
    foreach($btn in (C 'Nav').Children){
        $btn.Content=if($mini){@('⌂','PC','↔','⚡','SW','LAB','≡','?')[$index]}else{$btn.ToolTip}
        $index++
    }
}
(C 'Fold').Add_Click({Set-FieldRail (!$script:Mini)})
$script:Window.Add_SizeChanged({param($sender,$eventArgs) $z=$sender.Content.LayoutTransform.Value.M11;if([Corevia.Skin]::Narrow($eventArgs.NewSize.Width/$z,1090) -ne [Corevia.Skin]::Narrow($eventArgs.PreviousSize.Width/$z,1090)){Set-FieldRail ([Corevia.Skin]::Narrow($eventArgs.NewSize.Width/$z,1090))}})
Set-FieldRail ($script:Window.Width -lt 1090)
(C 'Viewport').Add_SizeChanged({Update-NetLayout})
Select-NetPage 'Dashboard'
function Set-NetStatus($text){(C 'Status').Text=$text;(C 'Status').ToolTip=$text}
function Show-PCMOperationNotice($Title,$Message,$Kind,[switch]$NoSwitch){
    Set-NetStatus "$Title • $Message"
    if(!$NoSwitch){(C 'Details').Text="$Title`n`n$Message";Select-NetPage 'Rezultate'}
}
function Start-PCMAction($Id){
    if($Id -like 'NetworkFix:*'){Start-PCMNetworkRepair $Id.Substring(11)}
}
function Add-PCMSessionEventLog {
    param([string]$Type,[string]$Title,[string]$Details='',[string]$Status='Informare',[string]$Source='Corevia NET OPS')
    if(-not $script:SessionEvents){$script:SessionEvents=New-Object 'System.Collections.Generic.List[object]'}
    $script:SessionEvents.Add((New-PCMSessionEvent -Type $Type -Title $Title -Details $Details -Status $Status -Source $Source))|Out-Null
}

function Set-NetBusy([bool]$value){
    Set-RouterButtons
    (C 'Stop').IsEnabled=$value
    (C 'Progress').IsIndeterminate=$value
    foreach($control in $script:JobButtons){$control.IsEnabled=!$value}
    (C 'Compare').IsEnabled=(!$value -and [bool]$script:BaseRows)
}
function Start-PCMWorker($Mode,$Context,[scriptblock]$Block,[object[]]$Arguments){
    if($script:Worker){Set-NetStatus 'Așteaptă finalizarea operației curente.';return}
    $ps=[PowerShell]::Create()
    try{
        $null=$ps.AddScript($Block)
        foreach($argument in $Arguments){$null=$ps.AddArgument($argument)}
        $handle=$ps.BeginInvoke()
        $script:Worker=@{PS=$ps;Handle=$handle;Context=$Context;Watch=[Diagnostics.Stopwatch]::StartNew()}
        Set-NetBusy $true
        Set-NetStatus $Context.Message
        $script:Timer.Start()
    }catch{$ps.Dispose();$script:Worker=$null;Set-NetBusy $false;Set-NetStatus $_.Exception.Message}
}
function Request-NetStop {
    if($script:Worker -and !$script:Worker.Stop -and !$script:Worker.Handle.IsCompleted){
        $script:Worker.Stop=$script:Worker.PS.BeginStop($null,$null)
        (C 'Stop').IsEnabled=$false;Set-NetStatus 'Se oprește…'
    }
}
function Complete-NetTask($ctx,$result){
    if(!$result){throw 'Operația nu a returnat un rezultat.'}
    if($ctx.Mode -eq 'Router'){Show-RouterData $result;Set-NetStatus 'Date RouterOS actualizate.';return}
    if($ctx.Mode -eq 'Local'){
        if(!$ctx.Compare){$script:BaseRows=@($result.Rows)}
        (C 'Adapters').Visibility=if($result.Rows.Count){'Visible'}else{'Collapsed'}
        (C 'Adapters').ItemsSource=@($result.Rows)
        $script:NetworkUi.RepairAdapter.Items.Clear()
        foreach($row in $result.Rows){$null=$script:NetworkUi.RepairAdapter.Items.Add($row.Adaptor)}
        if($result.Rows.Count){$script:NetworkUi.RepairAdapter.SelectedIndex=0}
        (C 'Delta').Text=if($ctx.Compare){Compare-CoreviaInterfaces $script:BaseRows $result.Rows}else{"$($result.Rows.Count) adaptoare citite la $(Get-Date -Format HH:mm:ss)."}
        (C 'Copy').IsEnabled=$true
        $result.Details=(C 'Delta').Text+"`n"+($result.Rows|Format-List|Out-String)
    }else{
        Update-NetResult $result
        if($result.SnmpSummary -and !$script:RouterLogin){
            $reading=ConvertTo-SnmpDashboard $result $script:SnmpReading
            $script:SnmpReading=$reading
            Show-RouterData $reading
            Select-NetPage 'Dashboard'
        }
    }
    $text="$(Get-Date -Format 'dd.MM.yyyy HH:mm')    /    $($ctx.Label)`n$($result.Summary)`n$($result.Details)"
    (C 'ChartBox').Visibility=if($result.NetworkSamples){'Visible'}else{'Collapsed'}
    (C 'Details').Text=$text
    $script:History.Add($text)
    $script:Unsaved=$true
    Set-NetStatus $result.Summary
    if($ctx.Mode -notin 'Local','Triage','Switch','OpsLab' -and !$result.NetworkAuditSummary){Select-NetPage 'Rezultate'}
}
$script:Timer=[Windows.Threading.DispatcherTimer]::new()
$script:Timer.Interval=[timespan]::FromMilliseconds(300)
$script:Timer.Add_Tick({
    $job=$script:Worker
    if(!$job){$script:Timer.Stop();return}
    if(!$job.Handle.IsCompleted -or ($job.Stop -and !$job.Stop.IsCompleted)){
        if(!$job.Stop){Set-NetStatus "$($job.Context.Label)   •   $([int]$job.Watch.Elapsed.TotalSeconds) s"}
        return
    }
    $script:Timer.Stop()
    try{
        if($job.Stop -and $job.Context.Mode -eq 'Router'){Clear-Router 'Citire oprită.'}
        if($job.Stop){$job.PS.EndStop($job.Stop);Set-NetStatus 'Operație oprită.'}
        else{
            $result=$job.PS.EndInvoke($job.Handle)
            if($job.PS.HadErrors -and !$result.Count){throw 'Operație nereușită. Verifică accesul și parametrii.'}
            Complete-NetTask $job.Context $result[-1]
        }
    }catch{
        Register-DeskError96 $_
        $reason=if($job.Context.Label -like 'SNMP*'){'Verifică opțiunile SNMP.'}else{$_.Exception.Message}
        if($job.Context.Mode -eq 'Router'){
            Set-FieldFailure $reason
        }else{Show-PCMOperationNotice 'Operație nereușită' $reason Error}
    }finally{
        $job.PS.Dispose();$script:Worker=$null;Set-NetBusy $false
        if($script:ClosingAfterStop){$script:ClosingAfterStop=$false;$script:Window.Close()}
    }
})
(C 'Stop').Add_Click({Request-NetStop})
$script:Window.Add_Closing({
    param($source,$evt)
    if($script:Worker){
        $evt.Cancel=$true
        $script:Timer.Stop()
        try{
            if(Show-PCMConfirmDialog 'Operație activă' 'Oprești operația și închizi aplicația? Modificările efectuate nu se anulează.' 'Oprește'){
                $script:ClosingAfterStop=$true;Request-NetStop
            }
        }finally{$script:Timer.Start()}
    }elseif($script:Unsaved -and !$SmokeTest){
        $evt.Cancel=!(Show-PCMConfirmDialog 'Rezultate nesalvate' 'Închizi fără a exporta sesiunea NET OPS?' 'Închide')
    }
})
function Show-NetReport {
    if(!$script:History.Count){Set-NetStatus 'Nu există rezultate în această sesiune.';return}
    (C 'Details').Text=$script:History -join "`n`n"
    Select-NetPage 'Rezultate'
}
(C 'Export').Add_Click({
    if(!$script:History.Count){Set-NetStatus 'Nu există rezultate de exportat.';return}
    $save=[Microsoft.Win32.SaveFileDialog]::new();$save.Filter='Raport HTML|*.html';$save.FileName="Corevia-NET-$(Get-Date -Format yyyyMMdd-HHmm).html"
    if($save.ShowDialog($script:Window)){
        try{
            $content=[Net.WebUtility]::HtmlEncode("$($script:OperatorIdentity.DisplayName)`n`n"+($script:History -join "`n`n"))
            [IO.File]::WriteAllText($save.FileName,"<!doctype html><meta charset=utf-8><title>Corevia NET OPS</title><style>body{font:16px Segoe UI;margin:5%;color:#0c243d}pre{white-space:pre-wrap;overflow-wrap:anywhere;border-left:4px solid #067876;padding-left:1em}</style><h1>Corevia / NET OPS</h1><pre>$content</pre>")
            $script:Unsaved=$false;Set-NetStatus 'Sesiune exportată.'
        }catch{Set-NetStatus $_.Exception.Message}
    }
})
(C 'OpenFolder').Add_Click({if(!(Test-Path $ReportsRoot)){$null=New-Item -ItemType Directory -Path $ReportsRoot -Force};Start-Process explorer.exe -ArgumentList ('"{0}"' -f $ReportsRoot)})
$script:NetworkUi.OpenReportButton.Add_Click({Show-NetReport})
function Get-NetSnapshot($compare){
    $ctx=[pscustomobject]@{Mode='Local';Compare=$compare;Label='Adaptoare';Message='Citire locală…'}
    Start-PCMWorker Local $ctx {
        param($service)
        . $service
        [pscustomobject]@{Summary='Configurația locală a fost citită.';Details='';Rows=@(Get-CoreviaInterfaces)}
    } @((Join-Path $script:CoreRoot 'ServiceTools.ps1'))
}
(C 'Baseline').Add_Click({Get-NetSnapshot $false})
(C 'Compare').Add_Click({Get-NetSnapshot $true})
(C 'Calculate').Add_Click({
    try{(C 'Subnet').Text=Get-CoreviaSubnet (C 'Address').Text;(C 'CopySubnet').IsEnabled=$true}
    catch{(C 'Subnet').Text='Folosește forma IPv4/prefix, de exemplu 192.168.10.5/24.';(C 'CopySubnet').IsEnabled=$false}
})
(C 'Calculate').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
foreach($key in 'CopySubnet','CopyText','Copy'){
    (C $key).Uid=@{Copy='Delta';CopySubnet='Subnet';CopyText='Details'}[$key]
    (C $key).Add_Click({param($source,$evt)try{[Windows.Clipboard]::SetText((C $source.Uid).Text);Set-NetStatus 'Copiat.'}catch{Set-NetStatus 'Clipboard indisponibil.'}})
}
(C 'LocalOnly').Add_Click({$script:OfflineMode=[bool](C 'LocalOnly').IsChecked})
(C 'Tools').Add_Click({Show-CoreviaOfflineDesk -NetworkOnly})
$script:TaggedButtons=@(Get-PCMUiControls|Where-Object {$_ -is [Windows.Controls.Button] -and $_.Tag})
foreach($button in $script:TaggedButtons){
    $tag=[string]$button.Tag
    if($Edition -eq 'Lite' -and (($tag -like 'NetworkFix:*' -and $tag -ne 'NetworkFix:FlushDns') -or $tag -in 'Network:Nmap','Network:Pktmon')){
        $button.IsEnabled=$false;$button.ToolTip='Necesită FULL'
        [Windows.Controls.ToolTipService]::SetShowOnDisabled($button,$true)
    }
    $button.Add_Click({
        param($sender,$eventArgs)
        $tag=[string]$sender.Tag
        if($script:Worker){return}
        if($tag -like 'Network:*'){Start-PCMNetworkOperation $tag.Substring(8)}
        elseif ($tag -like 'NetworkFix:*') { Start-PCMNetworkRepair $tag.Substring(11) }
        elseif ($tag -eq 'Triage:Run') { Start-PCMTriageOperation }
        elseif ($tag -like 'Field:*') { Start-PCMFieldOperation $tag.Substring(6) }
        elseif ($tag -eq 'Switch:Inspect') { Start-PCMSwitchOperation }
        elseif ($tag -like 'OpsLab:*') { Start-PCMOpsLabOperation $tag.Substring(7) }
    })
}
$script:JobButtons=@($script:TaggedButtons|Where-Object IsEnabled)+@((C 'Baseline'),(C 'LocalOnly'),$script:OpsLabUi.PlaybookSave,$script:OpsLabUi.VaultImport)
$script:NetworkUi.AuditAuthorized.IsEnabled=$Edition -eq 'Full'
$script:OpsLabUi.StepCatalog.ItemsSource=@(Get-PCMPlaybookStepCatalog);$script:OpsLabUi.StepCatalog.SelectedIndex=0
$script:TopologyZoom=1.0;$script:TopologyPanX=0.0;$script:TopologyPanY=0.0;$script:TopologyPanning=$false;$script:TopologyResultsMode='Normal';Update-PCMTopologyTransform;Set-PCMTopologyResultsPanel Normal
$script:OpsLabUi.TopologyResultsFocus.Add_Click({if($script:TopologyResultsMode -eq 'Extins'){Set-PCMTopologyResultsPanel Normal}else{Set-PCMTopologyResultsPanel Extins}})
$script:OpsLabUi.TopologyResultsToggle.Add_Click({if($script:TopologyResultsMode -eq 'Minimizat'){Set-PCMTopologyResultsPanel Normal}else{Set-PCMTopologyResultsPanel Minimizat}})
$script:OpsLabUi.TopologyZoomOut.Add_Click({$viewport=$script:OpsLabUi.TopologyViewport;$anchor=[Windows.Point]::new($viewport.ActualWidth/2,$viewport.ActualHeight/2);Set-PCMTopologyZoomAt ($script:TopologyZoom/1.2) $anchor})
$script:OpsLabUi.TopologyZoomIn.Add_Click({$viewport=$script:OpsLabUi.TopologyViewport;$anchor=[Windows.Point]::new($viewport.ActualWidth/2,$viewport.ActualHeight/2);Set-PCMTopologyZoomAt ($script:TopologyZoom*1.2) $anchor})
$script:OpsLabUi.TopologyZoomFit.Add_Click({Fit-PCMTopologyView})
$script:OpsLabUi.TopologyZoomReset.Add_Click({Reset-PCMTopologyView})
$script:OpsLabUi.TopologyViewport.Add_Loaded({if($script:TopologyAutoFitPending){Fit-PCMTopologyView}})
$script:OpsLabUi.TopologyViewport.Add_SizeChanged({if($script:TopologyAutoFitPending){Fit-PCMTopologyView}})
$script:OpsLabUi.TopologyViewport.Add_PreviewMouseWheel({param($sender,$eventArgs)$anchor=$eventArgs.GetPosition($sender);$factor=if($eventArgs.Delta -gt 0){1.14}else{1/1.14};Set-PCMTopologyZoomAt ($script:TopologyZoom*$factor) $anchor;$eventArgs.Handled=$true})
$script:OpsLabUi.TopologyViewport.Add_MouseLeftButtonDown({param($sender,$eventArgs)$current=$eventArgs.OriginalSource;$nodeHit=$false;while($current -and $current -ne $sender){if($current -is [Windows.Controls.Border] -and $current.DataContext -and $current.DataContext.PSObject.Properties['Id']){$nodeHit=$true;break};try{$current=[Windows.Media.VisualTreeHelper]::GetParent($current)}catch{break}};if($nodeHit){return};$script:TopologyPanning=$true;$script:TopologyPanStart=$eventArgs.GetPosition($sender);$script:TopologyPanOrigin=[Windows.Point]::new([double]$script:TopologyPanX,[double]$script:TopologyPanY);$sender.Cursor='ScrollAll';$null=$sender.CaptureMouse();$eventArgs.Handled=$true})
$script:OpsLabUi.TopologyViewport.Add_MouseMove({param($sender,$eventArgs)if(-not $script:TopologyPanning -or $eventArgs.LeftButton -ne [Windows.Input.MouseButtonState]::Pressed){return};$point=$eventArgs.GetPosition($sender);Set-PCMTopologyView $script:TopologyZoom ($script:TopologyPanOrigin.X+$point.X-$script:TopologyPanStart.X) ($script:TopologyPanOrigin.Y+$point.Y-$script:TopologyPanStart.Y);$eventArgs.Handled=$true})
$finishTopologyPan={param($sender,$eventArgs)if($script:TopologyPanning){$script:TopologyPanning=$false;$sender.ReleaseMouseCapture();$sender.Cursor='SizeAll';$eventArgs.Handled=$true}};$script:OpsLabUi.TopologyViewport.Add_MouseLeftButtonUp($finishTopologyPan);$script:OpsLabUi.TopologyViewport.Add_LostMouseCapture({$script:TopologyPanning=$false;$script:OpsLabUi.TopologyViewport.Cursor='SizeAll'})
$script:OpsLabUi.PlaybookSelect.Add_SelectionChanged({Update-PCMOpsLabPlaybookEditor})
$script:OpsLabUi.StepAdd.Add_Click({$step=$script:OpsLabUi.StepCatalog.SelectedItem;if(-not $step){return};$rows=New-Object 'System.Collections.Generic.List[object]';foreach($row in @($script:OpsLabUi.PlaybookSteps.ItemsSource)){$rows.Add($row)|Out-Null};$rows.Add([pscustomobject]@{Ordine=$rows.Count+1;Id=$step.Id;Nume=$step.Nume;Modul=$step.Modul;Risc=$step.Risc;Online=if($step.Online){'Da'}else{'Nu'}})|Out-Null;$script:OpsLabUi.PlaybookSteps.ItemsSource=$rows.ToArray();$script:OpsLabUi.PlaybookStatus.Text='Pas adăugat în editor; nimic nu a fost executat.'})
$script:OpsLabUi.StepRemove.Add_Click({$selected=$script:OpsLabUi.PlaybookSteps.SelectedItem;if(-not $selected){return};$rows=New-Object 'System.Collections.Generic.List[object]';$order=0;foreach($row in @($script:OpsLabUi.PlaybookSteps.ItemsSource|Where-Object{$_ -ne $selected})){$order++;$rows.Add([pscustomobject]@{Ordine=$order;Id=$row.Id;Nume=$row.Nume;Modul=$row.Modul;Risc=$row.Risc;Online=$row.Online})|Out-Null};$script:OpsLabUi.PlaybookSteps.ItemsSource=$rows.ToArray()})
$script:OpsLabUi.PlaybookDryRun.Add_Click({$playbook=Get-PCMOpsLabEditorPlaybook;$validation=Test-PCMPlaybook $playbook -Edition $script:Edition -OfflineMode:$script:OfflineMode;$details=@($validation.Steps|ForEach-Object{"[$($_.Stare)] $($_.Pas). $($_.Nume) — $($_.Motiv)"})-join [Environment]::NewLine;Show-PCMOperationNotice 'Playbook dry-run' "$($validation.Summary)`r`n`r`n$details" $(if($validation.Valid){'Success'}else{'Warning'}) -NoSwitch})
$script:OpsLabUi.PlaybookSave.Add_Click({$playbook=Get-PCMOpsLabEditorPlaybook;if(-not $playbook.Nume -or -not @($playbook.Steps).Count){Show-PCMOperationNotice 'Playbook' 'Numele și cel puțin un pas sunt obligatorii.' 'Warning';return};if(-not(Show-PCMConfirmDialog 'Salvezi playbook-ul?' "Se va crea sau actualiza un fișier JSON în folderul Playbooks de pe SSD.`r`n`r`n$($playbook.Nume) • $(@($playbook.Steps).Count) pași read-only" 'Salvează' '#087FCA')){return};try{$path=Save-PCMPlaybook -ToolRoot $script:ToolRoot -Name $playbook.Nume -Module $playbook.Modul -Description $playbook.Descriere -Steps $playbook.Steps;Refresh-PCMOpsLabPlaybooks;Show-PCMOperationNotice 'Playbook salvat' $path 'Success' -NoSwitch}catch{Show-PCMOperationNotice 'Playbook nesalvat' $_.Exception.Message 'Error'}})
$script:OpsLabUi.VaultImport.Add_Click({$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Filter='Pachete și executabile|*.zip;*.7z;*.exe;*.msi;*.iso;*.img|Toate fișierele|*.*';if(-not $dialog.ShowDialog()){return};$id=$script:OpsLabUi.VaultId.Text.Trim();$version=$script:OpsLabUi.VaultVersion.Text.Trim();$license=$script:OpsLabUi.VaultLicense.Text.Trim();if(-not $id-or-not $version){Show-PCMOperationNotice 'Offline Vault' 'Completează ID-ul și versiunea.' 'Warning';return};if(-not(Show-PCMConfirmDialog 'Import explicit în Offline Vault' "Pachet: $($dialog.FileName)`r`nID: $id`r`nVersiune: $version`r`nLicență/notă: $license`r`n`r`nFișierul va fi copiat pe SSD și indexat cu SHA-256." 'Importă' '#087FCA')){return};try{$row=Import-PCMOfflineVaultPackage -ToolRoot $script:ToolRoot -SourcePath $dialog.FileName -UtilityId $id -Version $version -LicenseNote $license;Refresh-PCMOpsLabVault;Add-PCMSessionEventLog 'Offline Vault' "Import $id $version" $row.CaleRelativă 'OK';Show-PCMOperationNotice 'Pachet importat' "$($row.Fișier)`r`nSHA-256: $($row.SHA256)" 'Success' -NoSwitch}catch{Show-PCMOperationNotice 'Import eșuat' $_.Exception.Message 'Error'}})
$script:OpsLabUi.VaultOpen.Add_Click({$root=Get-PCMOfflineVaultRoot $script:ToolRoot;if(-not(Test-Path -LiteralPath $root)){$null=New-Item -ItemType Directory -Path $root -Force};Start-Process explorer.exe -ArgumentList ('"{0}"' -f $root)})
$script:OpsLabUi.CompareBrowseBefore.Add_Click({$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Filter='Raport tehnic JSON (*.json)|*.json';$dialog.InitialDirectory=$script:ReportsRoot;if($dialog.ShowDialog()){$script:OpsLabUi.CompareBefore.Text=$dialog.FileName}})
$script:OpsLabUi.CompareBrowseAfter.Add_Click({$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Filter='Raport tehnic JSON (*.json)|*.json';$dialog.InitialDirectory=$script:ReportsRoot;if($dialog.ShowDialog()){$script:OpsLabUi.CompareAfter.Text=$dialog.FileName}})
Refresh-PCMOpsLabPlaybooks;Refresh-PCMOpsLabVault
foreach($findingGrid in @($script:NetworkUi.FindingsGrid,$script:TriageUi.FindingsGrid,$script:SwitchUi.FindingsGrid,$script:OpsLabUi.TopologyFindings,$script:OpsLabUi.SnmpFindings,$script:OpsLabUi.RecorderFindings)){
    $findingGrid.Add_MouseDoubleClick({param($sender,$eventArgs)if(Test-PCMDataGridRowEvent $eventArgs){Open-PCMSelectedFinding $sender;$eventArgs.Handled=$true}})
    $findingGrid.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Enter -and $sender.SelectedItem){Open-PCMSelectedFinding $sender;$eventArgs.Handled=$true}})
}
Initialize-PortChanges
Initialize-RouterPanel
. (Join-Path $script:CoreRoot 'Board.ps1')
$netGroups=@(
    New-BoardGroup (C 'RouterCards') 'Resurse router' @('Procesor','Memorie RAM','Timp de funcționare','Interfețe active') @(3,0,1)
    New-BoardGroup (C 'DetailsBoard') 'Detalii' @('PoE','Evenimente','Senzori') @(2,0)
)
Initialize-Board $script:Window $script:ToolRoot $Edition $netGroups -Check:$SmokeTest -Safe:$SafeMode
. (Join-Path $PSScriptRoot 'Core\Language.ps1')
Initialize-FieldLanguage $window -Preview:($SmokeTest -or [bool]$UiSnapshotPath)
Connect-WorkspaceLook Net ($SmokeTest -or [bool]$UiSnapshotPath)
if($SmokeTest){
    $script:Window.Opacity=0;$script:Window.ShowInTaskbar=$false;$script:Window.ShowActivated=$false
    $script:Window.Show()
    try{
        Show-BoardEditor (C 'EditBoard').Tag -Check
        $contracts=Test-PCMUiButtonContracts
        Show-CoreviaOfflineDesk -NetworkOnly -Check
        if(!$contracts.Valid -or $contracts.Checked -lt 25){throw "Butoane NET: $($contracts.Checked), $($contracts.Invalid.Tag)"}
        $click=[Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)
        foreach($key in 'Baseline','Compare'){
            (C $key).RaiseEvent($click)
            $watch=[Diagnostics.Stopwatch]::StartNew()
            while($script:Worker -and $watch.Elapsed.TotalSeconds -lt 12){
                [Windows.Forms.Application]::DoEvents()
                Start-Sleep -Milliseconds 35
            }
            if($script:Worker -or !$script:BaseRows -or !(C 'Copy').IsEnabled -or !(C 'Delta').Text){throw "Citire adaptoare eșuată: $key / $((C 'Status').Text)"}
        }
        if($script:History.Count -ne 2){throw 'Comparație nefinalizată.'}
        $script:Unsaved=$false
        (C 'Adapters').ItemsSource=$null;(C 'Adapters').Visibility='Collapsed'
        (C 'Delta').Text='Nicio citire. Nu se trimit pachete de test.'
        (C 'Copy').IsEnabled=$false;(C 'Compare').IsEnabled=$false;Set-NetStatus 'Pregătit'
        if(@($script:TaggedButtons|Where-Object Tag -like 'NetworkFix:*').Count -lt 8){throw 'Remedieri lipsă'}
        $networkSamples=@([pscustomobject]@{GatewayMs=2;InternetMs=18},[pscustomobject]@{GatewayMs=4;InternetMs=25},[pscustomobject]@{GatewayMs=3;InternetMs=20})
  Draw-PCMNetworkChart $networkSamples;$networkChartReady=($script:OperationsUi.Chart.Children.Count -ge 10)
        foreach($size in @(Get-FieldSizeMatrix)+@(@(600,400),@(800,512),@(1024,655),@(1330,851))){
            $width=$size[0];$Window.Width=$width;$Window.Height=$size[1]
            foreach($name in $script:NavButtons.Keys){
                Select-NetPage $name;$Window.UpdateLayout()
                foreach($inner in @($script:NetworkUi.Pages,$script:OpsLabUi.Pages)){
                    if(!$inner.IsVisible){continue}
                    $initial=$inner.SelectedIndex
                    for($i=0;$i -lt $inner.Items.Count;$i++){
                        $inner.SelectedIndex=$i;$Window.UpdateLayout()
                        if(!$inner.SelectedContent.IsVisible -or $inner.SelectedContent.ActualWidth -lt 100){throw "Fila NET $i / $name / $width"}
                    }
                    $inner.SelectedIndex=$initial
                }
                if((C 'MainTabs').SelectedItem.Header -ne $name -or (C 'Viewport').ActualHeight -lt 95){throw "Layout NET: $name / $width"}
            }
        }
        Select-NetPage 'OPS LAB'
 $topologyNode=New-PCMTopologyNode -Id 'ip:192.0.2.45' -Tip 'Dispozitiv' -Nume 'printer-qa' -Adresă '192.0.2.45' -MAC '00-11-22-33-44-55' -Sursă 'Nmap QA' -Încredere 88 -Detalii '9100/tcp open jetdirect' -Atribute ([ordered]@{'Producător'='Corevia QA';'Model'='Field Printer';'Porturi / servicii'='80/tcp http; 443/tcp https; 9100/tcp jetdirect';'Sistem probabil'='Embedded'}) -Stare 'Reachable'
 $topologyIdentity=Get-PCMTopologyDeviceIdentity $topologyNode;$topologyNode.Tip=$topologyIdentity.Tip;$topologyNode.TipIdentificat=$topologyIdentity.Tip;$topologyNode.ProducătorProbabil=$topologyIdentity.Producător;$topologyNode.ModelProbabil=$topologyIdentity.Model;$topologyNode.SistemProbabil=$topologyIdentity.Sistem;$topologyNode.IdentificareÎncredere=$topologyIdentity.Încredere;$topologyNode.IdentificareDovezi=$topologyIdentity.Dovezi;$topologyNode.Atribute+=@([pscustomobject]@{Câmp='Tip identificat';Valoare=$topologyIdentity.Tip;Sursă='Corelare Corevia'},[pscustomobject]@{Câmp='Încredere identificare';Valoare=$topologyIdentity.Încredere;Sursă='Corelare Corevia'},[pscustomobject]@{Câmp='Dovezi identificare';Valoare=$topologyIdentity.Dovezi;Sursă='Corelare Corevia'})
 $topologyLink=New-PCMTopologyLink -DeLa 'local' -Către $topologyNode.Id -Tip 'Vecin L2' -Sursă 'QA' -Încredere 80 -Detalii 'fixture';$topologyFinding=[pscustomobject]@{Severitate='Avertizare';Categorie='Topologie';Constatare='Fixture dispozitiv';Detalii='Constatare asociată imprimantei QA.';Recomandare='Verifică dispozitivul.';NodeId=$topologyNode.Id};$script:LastTopology=[pscustomobject]@{TopologyNodes=@($topologyNode);TopologyLinks=@($topologyLink);TopologyFindings=@($topologyFinding);TopologySnapshot=$null};Draw-PCMTopologyMap @($topologyNode) @($topologyLink);$topologyModel=Show-PCMTopologyNodeDetails $topologyNode -NoShow;Set-PCMTopologyView 1.25 36 24;$mapMatrix=$script:OpsLabUi.TopologyCanvas.RenderTransform.Matrix
 $topologyDetailReady=($topologyIdentity.Tip -eq 'Imprimantă / multifuncțională' -and @($topologyModel.Inventory).Count -ge 10 -and @($topologyModel.Risks).Count -eq 1 -and $topologyModel.Text -match 'Porturi / servicii' -and $script:OpsLabUi.TopologyViewport -and $script:OpsLabUi.TopologyZoomIn -and [math]::Abs($mapMatrix.M11-1.25) -lt 0.01);Fit-PCMTopologyView
 Set-PCMTopologyResultsPanel Minimizat;$topologyPanelMinimized=($script:OpsLabUi.TopologyResultsTabs.Visibility -eq [Windows.Visibility]::Collapsed -and $script:OpsLabUi.TopologyResultsRow.Height.Value -eq 0);Set-PCMTopologyResultsPanel Extins;$topologyPanelExpanded=($script:OpsLabUi.TopologyResultsTabs.Visibility -eq [Windows.Visibility]::Visible -and $script:OpsLabUi.TopologyResultsRow.Height.GridUnitType -eq [Windows.GridUnitType]::Star);Set-PCMTopologyResultsPanel Normal;$topologyPanelReady=($topologyPanelMinimized -and $topologyPanelExpanded -and $script:OpsLabUi.TopologySplitter -and $script:OpsLabUi.TopologyAuthorized -and $script:OpsLabUi.TopologyResultsRow.Height.Value -ge 215)
 $topologyMainWasVisible=$script:Window.IsVisible;if(-not $topologyMainWasVisible){$script:Window.Show();$script:Window.UpdateLayout()};$script:TopologyDialogOpened=$false;$script:TopologyDialogTestTimer=New-Object Windows.Threading.DispatcherTimer;$script:TopologyDialogTestTimer.Interval=[TimeSpan]::FromMilliseconds(120);$script:ExistingTestWindows=@($script:Window.OwnedWindows);$script:TopologyDialogTestTimer.Add_Tick({$owned=@($script:Window.OwnedWindows|Where-Object{$_ -notin $script:ExistingTestWindows});if($owned.Count){$script:TopologyDialogOpened=$owned[0].Title -match 'Detalii dispozitiv|Device details';$script:TopologyDialogTestTimer.Stop();$owned[0].Close()}});$script:TopologyDialogTestTimer.Start();$null=Show-PCMTopologyNodeDetails $topologyNode;$script:TopologyDialogTestTimer.Stop();$topologyDetailReady=($topologyDetailReady -and $script:TopologyDialogOpened);if(-not $topologyMainWasVisible){$script:Window.Hide()}
        if(!$topologyPanelReady -or !$topologyDetailReady -or !$networkChartReady){throw 'Topologie sau grafice indisponibile.'}
        if($script:TriageUi.Profile.Items.Count -ne 12 -or $script:NetworkUi.Pages.Items.Count -ne 4 -or $script:OpsLabUi.Pages.Items.Count -ne 6 -or $script:SwitchUi.Vendor.Items.Count -ne 5 -or $script:NetworkGuideUi.Entries.Count -lt 53){throw 'Pagină incompletă.'}
        if($Edition -eq 'Lite' -and @($script:JobButtons|Where-Object {$_.Tag -in 'Network:Nmap','Network:Pktmon','NetworkFix:ResetTcpIp'}).Count){throw 'Ediție incorectă.'}
        Select-NetPage 'Dashboard'
        (C 'RouterDemo').RaiseEvent($click)
        $Window.UpdateLayout()
        if((C 'RouterPorts').Children.Count -ne 8 -or (C 'RouterReport').IsEnabled -or (C 'RouterTable').Items.Count -ne 8){throw 'Dashboard incomplet'}
        foreach($width in 800,1330){
            $Window.Width=$width;$Window.UpdateLayout()
            $panel=C 'RouterPorts'
            foreach($tile in $panel.Children){
                if($tile.TranslatePoint([Windows.Point]::new(0,0),$panel).X+$tile.ActualWidth -gt $panel.ActualWidth+1){throw "Port tăiat: $width"}
            }
        }
        (C 'RouterPorts').Children[2].RaiseEvent($click)
        if((C 'RouterTable').SelectedItem.Port -ne 'ether3' -or (C 'RouterDetails').Text -notmatch '6.4 W'){throw 'Selecție port invalidă.'}
        (C 'PinPorts').RaiseEvent($click)
        (C 'DemoChanges').RaiseEvent($click)
        if($script:Samples.Count -ne 2 -or $script:Signals.Count -lt 3 -or (C 'ChartArea').Children.Count -lt 6 -or (C 'Power').Text -notmatch '6[.,]4 W'){throw 'Istoric, grafice sau PoE incorecte.'}
        Show-SignalHistory -Check
        Show-NetTimeline -Check
        Show-FieldNet -Check
        Show-FieldWatch -Check
        $countBefore=$script:LongLog.Count
        Set-FieldFailure 'Transport'
        if($script:LongLog.Count -ne $countBefore -or (C 'RouterState').Text -ne 'OFFLINE'){throw 'Istoric pierdut la întrerupere'}
        Set-FieldFailure 'Acces refuzat'
        if($script:RouterLogin -or $script:RouterClock.IsEnabled){throw 'Autentificare repetată'}
        if((C 'PortChanges').Items.Count -ne 4 -or (C 'PortChanges').ItemsSource.Diferență -notcontains '+5'){throw 'Diferențe incorecte.'}
        (C 'RouterClear').RaiseEvent($click)
        if($script:PortReference -or (C 'PortChanges').Items.Count){throw 'Referință rămasă în memorie.'}
        if((C 'RouterTable').Items.Count -or (C 'RouterSecret').SecurePassword.Length){throw 'Sesiune neștearsă'}
        (C 'RouterDemo').RaiseEvent($click);$Window.UpdateLayout()
        foreach($key in 'RouterModel','RouterSensors','RouterNote'){
            if((C $key).Foreground.Color.G -lt 150){throw "Contrast insuficient: $key"}
        }
        if($UiSnapshotPath){[Corevia.FieldLanguage]::Refresh();$Window.UpdateLayout();Save-CoreviaView $Window $UiSnapshotPath}
        $testSample=[pscustomobject]@{SnmpSummary=@{Țintă='192.0.2.1';Port=161;Nume='Laborator'};CompletedAt=Get-Date;SnmpInterfaces=@(@{Index=1;Interfață='LAN';Stare='Up';RxBytes=100;TxBytes=200});SnmpPoe=@(@{Index='2.1';Detectare=3})}
        $script:SnmpReading=ConvertTo-SnmpDashboard $testSample $null
        Show-RouterData $script:SnmpReading
        if($script:Samples.Count -ne 1 -or (C 'RouterTable').Items.Count -ne 1 -or (C 'RouterState').Text -notmatch 'SNMP'){throw 'Comutare SNMP'}
        Show-SignalHistory -Check
        Clear-Router
        Invoke-FieldEndurance $Window "NET-$Edition" {
            param($seq)
            $sample=Get-RouterExample
            $sample.Traffic[2].'rx-bits-per-second'=100000*$seq
            $sample.Interfaces[0].'rx-error'=$seq
            Show-RouterData $sample -Example
            (C 'RouterTable').SelectedIndex=$seq%8
            if($seq%35 -eq 0){Set-FieldFailure 'Simulare'}
            if($script:Samples.Count -gt 60 -or $script:Signals.Count -gt 100 -or (C 'RouterPorts').Children.Count -ne 8){throw 'Limite dashboard.'}
        } $SoakSeconds
        Test-WorkspaceLook
        "NET_OK $Edition BUTTONS=$($contracts.Checked) PAGES=8 TOPOLOGY_OK DASHBOARD_OK PORT_DIFF_OK TELEMETRY_OK"
    }finally{$Window.Close()}
}else{
    $script:Window.Dispatcher.Add_UnhandledException({
        param($sender,$evt)
        if($evt.Exception -is [System.Management.Automation.RuntimeException] -or $evt.Exception -is [InvalidOperationException]){
            Set-NetStatus "Comanda nu a putut fi finalizată: $($evt.Exception.Message)"
            $evt.Handled=$true
        }
    })
    $null=$script:Window.ShowDialog()
}
