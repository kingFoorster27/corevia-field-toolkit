param(
    [string]$Appearance='',[string]$DeskTool='',
    [ValidateSet('Lite')][string]$Edition='Lite',
    [switch]$SafeMode,
    [switch]$SmokeTest,
    [switch]$LayoutSmokeTest,
    [ValidateRange(0,172800)][int]$SoakSeconds=0,
    [string]$UiSnapshotPath='',
    [switch]$DiscoverySmokeTest,
    [switch]$IntegratedWebViewSmokeTest,
    [ValidateSet('Edge','IE')][string]$IntegratedWebViewSmokeEngine='Edge',
    [string]$IntegratedWebViewSmokeAddress='http://192.168.1.108/'
)

if($SafeMode){$SafeMode=$true;$Edition='Lite'}
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'Core/Appearance.ps1')
if(![Corevia.Look]::Start($Appearance,($SmokeTest -or $LayoutSmokeTest -or $DiscoverySmokeTest -or $IntegratedWebViewSmokeTest -or [bool]$UiSnapshotPath))){return}

$script:Root = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $script:Root 'Core\DiscoveryEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\CameraApi.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\ProfilesEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\OnvifEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\InventoryEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\ProvisioningEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\ProjectEngine.ps1') -Force
Import-Module (Join-Path $script:Root 'Core\ReportEngine.ps1') -Force
if([Windows.Input.Keyboard]::Modifiers -eq 'Shift'){$SafeMode=$true;$Edition='Lite'}
if($SafeMode){[Windows.Media.RenderOptions]::ProcessRenderMode='SoftwareOnly'}
$script:DisableCoreviaTransitions=$LayoutSmokeTest -or $Edition -eq 'Lite'
. (Join-Path $script:Root 'Core\DarkWindow.ps1')
. (Join-Path $script:Root 'Core\FieldCCTV.ps1')
$script:InstallChecks=@{}
. (Join-Path $script:Root 'Core\FieldStation.ps1')
. (Join-Path $script:Root 'Core\CameraDesk.ps1')
$script:FieldAlias=$null
$script:Parked=@{}
$script:Reservations=@{}
. (Join-Path $script:Root 'Core\Optics.ps1')
. (Join-Path $script:Root 'Core\Capacity.ps1')

$template=[IO.File]::ReadAllText((Join-Path $script:Root 'Views\Main.xaml'))
$theme=[IO.File]::ReadAllText((Join-Path $script:Root 'Views\Theme.xaml'))
$controls=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Core\Controls.xaml')) -replace '(?s)^.*?<ResourceDictionary[^>]*>|</ResourceDictionary>\s*$',''
$theme=$theme.Replace('<!--CONTROLS-->',$controls)
[xml]$xaml=$template.Replace('<!--THEME-->',$theme)
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$window.Title+="   /   $Edition"
$names = @('AdapterText','QuickScanButton','FullScanButton','DevicesGrid','MainWorkspace','ConfigPanel','SelectedText','EmptyStatePanel','NewDevicePanel','ConfiguredDevicePanel','DetailsText','CapabilitiesText','UserBox','PasswordBox','DhcpCheck','IpBox','MaskBox','GatewayBox','ApplyNetworkButton','ApplyProfileV2Button','OpenWebButton','NewDeviceWebButton','ContinueConfiguredButton','ReadDetailsButton','InitializeButton','ProjectButton','InventoryButton','CapabilityButton','BackupButton','CompareButton','ValidateButton','ProfileButton','BatchButton','SnapshotButton','RecorderButton','AuditButton','ReportButton','StatusText','ScanProgress','WebConsolePanel','WebCloseButton','WebBackButton','WebForwardButton','WebReloadButton','WebAddressBox','WebEngineBox','WebDeviceBadge','WebProgress','IntegratedBrowserHost','WebStatusText','WebSessionBox','WebCloseSessionButton')
$names+=@('FieldDesk','WebTabs','LiveButton','UpsButton','InstallButton','CapacityButton','BrandRow','StatusRow','SearchBox','SearchHint','ManualWebButton','DeviceCount','GridHint','InventoryPanel','PaneSwitch','ListTab','ConfigTab','ToolsTab','ToolsCard','DeviceListCard','DeviceCard','ConfigScroll','SideColumn','ToolsScroll','ToolsExpander')
foreach ($name in $names) { if(-not $window.FindName($name)){throw "Control absent: $name"};Set-Variable -Name $name -Value $window.FindName($name) -Scope Script }
$script:CurrentProject = New-CoreviaProject -Client '' -Site '' -Technician $(if($env:COREVIA_SUITE_OPERATOR){$env:COREVIA_SUITE_OPERATOR}else{$env:USERNAME})
$script:LastInventory = @()
$script:WebState = @{Control=$null;Engine='';Device=$null;Switching=$false;SwitchingSession=$false;LastNavigationComplete=$false;LastNavigationSuccess=$false;Sessions=(New-Object Collections.ArrayList);CurrentSession=$null}
$script:ConfigurationSnapshots=@{}
$runtimeState=if($SafeMode -or $SmokeTest -or $LayoutSmokeTest -or $IntegratedWebViewSmokeTest){[pscustomobject]@{WebSessions=@()}}else{Get-CoreviaRuntimeState}
$savedSessions=if($runtimeState -and $runtimeState.PSObject.Properties['WebSessions']){@($runtimeState.WebSessions)}else{@()}
foreach($saved in $savedSessions){
    if(-not $saved -or -not $saved.PSObject.Properties['IP'] -or -not $saved.PSObject.Properties['Url']){continue}
    if(@('Vendor','MAC','Engine','Label','Key' | Where-Object {-not $saved.PSObject.Properties[$_]}).Count){continue}
    $safeUri=$null
    if(-not [Uri]::TryCreate([string]$saved.Url,[UriKind]::Absolute,[ref]$safeUri) -or $safeUri.Scheme -notin 'http','https' -or $safeUri.UserInfo -or $safeUri.Host -ne $saved.IP){continue}
    $saved.Url=$safeUri.GetLeftPart([UriPartial]::Authority)+'/'
    if(-not$saved.IP){continue};$device=[pscustomobject]@{Producator=$saved.Vendor;IP=$saved.IP;MAC=$saved.MAC;Stare='Sesiune restaurată';HTTP=$true;HTTPS=$false;RTSP=$false;PortVendor=0;Adaptor='';TipDetectat='Echipament CCTV';WebUrl=$saved.Url}
    [void]$script:WebState.Sessions.Add([pscustomobject]@{Key=$saved.Key;Label=$saved.Label;Device=$device;Url=$saved.Url;Engine=if($saved.Engine-eq'IE'){'IE'}else{'Edge'}})
}

$window.Dispatcher.Add_UnhandledException({
    param($sender,$eventArgs)
    try{
        $message=$eventArgs.Exception.Message
        Write-CoreviaAuditLog -Root $script:Root -Action 'Eroare interfață recuperată' -Device $(if($script:WebState.Device){$script:WebState.Device.IP}else{'aplicație'}) -Outcome 'Eșuat' -Details $message|Out-Null
        $script:StatusText.Text="Eroare recuperată: $message"
        if($script:WebConsolePanel.Visibility-eq'Visible'){$script:WebStatusText.Text="Eroare recuperată: $message";$script:WebProgress.Visibility='Collapsed'}
    }catch{}
    if($LayoutSmokeTest -or $IntegratedWebViewSmokeTest){$eventArgs.Handled=$false;return}
    $eventArgs.Handled=$true
})

function Set-Status([string]$Text) {
    $script:StatusText.Text = $Text
    if($script:DisableCoreviaTransitions){return}
    try {
        $fade = New-Object Windows.Media.Animation.DoubleAnimation(0.35,1,[TimeSpan]::FromMilliseconds(160))
        $script:StatusText.BeginAnimation([Windows.UIElement]::OpacityProperty,$fade)
        # Actualizarea se face în ciclul normal WPF, fără re-intrare în handler.
    } catch {}
}
function Get-SelectedDevice { return $script:DevicesGrid.SelectedItem }
function Set-CoreviaWindowIcon([Windows.Window]$Target){try{$iconPath=Join-Path $script:Root 'Launcher\CoreviaCamera.ico';if(Test-Path $iconPath){$Target.Icon=[Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri($iconPath)))}}catch{}}
function Enable-CoreviaMotion([Windows.Window]$Target){
    $area=[Windows.SystemParameters]::WorkArea
    $Target.MinWidth=[Math]::Min($Target.MinWidth,$area.Width-12)
    $Target.MinHeight=[Math]::Min($Target.MinHeight,$area.Height-12)
    if($Target -ne $window -and ($Target.Width -gt $area.Width-12 -or $Target.Height -gt $area.Height-12)){
        $content=$Target.Content
        $Target.Content=$null
        $wrapper=[Windows.Controls.ScrollViewer]::new()
        $wrapper.HorizontalScrollBarVisibility='Auto'
        $wrapper.VerticalScrollBarVisibility='Auto'
        $content.MinWidth=$Target.Width-52
        $content.MinHeight=$Target.Height-68
        $wrapper.Content=$content
        $Target.Content=$wrapper
    }
    $Target.Width=[Math]::Min($Target.Width,$area.Width-12)
    $Target.Height=[Math]::Min($Target.Height,$area.Height-12)
}

function Update-CameraLayout {
    $narrow=[Corevia.Skin]::Narrow($window.ActualWidth/$window.Content.LayoutTransform.Value.M11,1050)
    $showConfig=$narrow -and $script:ShowConfig
    $showTools=$narrow -and $script:ShowTools
    $script:ToolsCard.Visibility=if($narrow -and -not $showTools){'Collapsed'}else{'Visible'}
    $script:DeviceListCard.Visibility=if($showTools){'Collapsed'}else{'Visible'}
    $script:DeviceListCard.Padding=if($window.ActualHeight -lt 550){8}else{18}
    [Windows.Controls.Grid]::SetRow($script:ToolsCard,$(if($narrow){0}else{1}))
    $script:ToolsTab.Style=if($showTools){$window.FindResource('Primary')}else{$window.FindResource([Windows.Controls.Button])}
    if($showTools){$script:ToolsExpander.IsExpanded=$true}
    $script:PaneSwitch.Visibility=if($narrow){'Visible'}else{'Collapsed'}
    $script:InventoryPanel.Visibility=if($showConfig){'Collapsed'}else{'Visible'}
    $script:DeviceCard.Visibility=if($narrow -and -not $showConfig){'Collapsed'}else{'Visible'}
    $script:SideColumn.Width=if($narrow){0}else{398}
    [Windows.Controls.Grid]::SetColumn($script:DeviceCard,$(if($narrow){0}else{1}))
    $script:DeviceCard.Margin=if($narrow){'0'}else{'14,0,0,0'}
    $script:ConfigTab.Style=if($showConfig){$window.FindResource('Primary')}else{$window.FindResource([Windows.Controls.Button])}
    $script:ListTab.Style=if(-not $showConfig -and -not $showTools){$window.FindResource('Primary')}else{$window.FindResource([Windows.Controls.Button])}
    $script:ToolsScroll.MaxHeight=if($narrow){[double]::PositiveInfinity}else{[Math]::Max(72.0,$window.ActualHeight-435)}
    $script:BrandRow.Height=if($window.ActualHeight -lt 550){48}else{68}
    $script:StatusRow.Height=if($window.ActualHeight -lt 550){26}else{34}
    $compact=-not $narrow -and $window.ActualHeight -lt 645
    if($script:ShortLayout -ne $compact){$script:ShortLayout=$compact;$script:ToolsExpander.IsExpanded=-not $compact}
}

function Update-DeviceList {
    $query=$script:SearchBox.Text.Trim()
    $script:SearchHint.Visibility=if($query){'Collapsed'}else{'Visible'}
    $selected=Get-SelectedDevice
    $items=@(foreach($d in $script:AllDevices){
        $inv=$script:InventoryCache[(Get-WebSessionKey $d)]
        $terms=@($d.IP,$d.Producator,$d.MAC,$d.Adaptor,$d.Stare)
        if($inv){$terms+=$inv.Model}
        if($d.PSObject.Properties['Model']){$terms+=$d.Model}
        if(-not $query -or [Globalization.CultureInfo]::CurrentCulture.CompareInfo.IndexOf(($terms -join ' '),$query,([Globalization.CompareOptions]::IgnoreCase -bor [Globalization.CompareOptions]::IgnoreNonSpace)) -ge 0){$d}
    })
    $script:ChangingList=$true
    try{
        $script:DevicesGrid.ItemsSource=$items
        if($selected -and $items -contains $selected){$script:DevicesGrid.SelectedItem=$selected}
        elseif($items.Count){$script:DevicesGrid.SelectedIndex=0}
    }finally{$script:ChangingList=$false}
    $script:DeviceCount.Text="$($items.Count) / $($script:AllDevices.Count)"
    $script:GridHint.Visibility=if($items.Count){'Collapsed'}else{'Visible'}
    $script:GridHint.Text=if($query){'Niciun rezultat. Pentru un IP introdus manual, apasă Enter.'}else{'Nu sunt dispozitive în listă. Verifică adaptorul sau introdu IP-ul.'}
    if($selected -ne (Get-SelectedDevice)){Update-SelectedDeviceState}
}

function Open-ManualCamera {
    try{
        $entry=$script:SearchBox.Text.Trim()
        if($entry -notmatch '^(?:https?://)?(?<ip>[0-9.]+)(?::[0-9]{1,5})?/?$' -or -not (Test-IPv4Value $Matches.ip)){throw 'Introdu o adresă IPv4, de exemplu 192.168.1.20:8080.'}
        if($entry -notmatch '^https?://'){$entry='http://'+$entry}
        $uri=[Uri]$entry
        if($uri.Port -lt 1){throw 'Port invalid.'}
        $device=[pscustomobject]@{IP=$uri.Host;MAC='—';Producator='Web';WebUrl=$uri.AbsoluteUri;Stare='Manual'}
        Open-IntegratedWebConsole $device
    }catch{Set-Status $_.Exception.Message}
}

$script:AllDevices=@()
$script:InventoryCache=@{}
$script:ChangingList=$false
$script:ShowConfig=$false
$script:ShowTools=$false
$script:ShortLayout=$null
$script:DetailState=$null
$window.Add_SizeChanged({Update-CameraLayout})
$script:ListTab.Add_Click({$script:ShowTools=$false;$script:ShowConfig=$false;Update-CameraLayout})
$script:ConfigTab.Add_Click({$script:ShowTools=$false;$script:ShowConfig=$true;Update-CameraLayout})
$script:ToolsTab.Add_Click({$script:ShowTools=$true;$script:ShowConfig=$false;Update-CameraLayout})
$script:DevicesGrid.Add_MouseDoubleClick({if(Get-SelectedDevice){$script:ShowConfig=$true;Update-CameraLayout}})
$script:SearchBox.Add_TextChanged({Update-DeviceList})
$window.Add_PreviewKeyDown({
    param($source,$evt)
    if($script:MainWorkspace.Visibility -ne 'Visible'){return}
    if($evt.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control'){
        $script:ShowConfig=$false;$script:ShowTools=$false;Update-CameraLayout
        [void]$script:SearchBox.Focus();$script:SearchBox.SelectAll();$evt.Handled=$true
    }elseif($evt.Key -eq 'Escape' -and $script:SearchBox.IsKeyboardFocused -and $script:SearchBox.Text.Length){
        $script:SearchBox.Clear();$evt.Handled=$true
    }
})
$script:SearchBox.Add_KeyDown({param($source,$e)if($e.Key -eq 'Enter'){Open-ManualCamera;$e.Handled=$true}})
$script:ManualWebButton.Add_Click({Open-ManualCamera})
function Invoke-CoreviaPanelTransition([Windows.UIElement]$Target){
    if($script:DisableCoreviaTransitions -or ![Windows.SystemParameters]::ClientAreaAnimation){return}
    $move=[Windows.Media.TranslateTransform]::new(0,0)
    $Target.RenderTransform=$move
    $duration=[Windows.Duration]::new([timespan]::FromMilliseconds(180))
    $slide=[Windows.Media.Animation.DoubleAnimation]::new(10,0,$duration)
    $fade=[Windows.Media.Animation.DoubleAnimation]::new(0.55,1,$duration)
    $slide.FillBehavior=$fade.FillBehavior=[Windows.Media.Animation.FillBehavior]::Stop
    $move.BeginAnimation([Windows.Media.TranslateTransform]::XProperty,$slide)
    $Target.BeginAnimation([Windows.UIElement]::OpacityProperty,$fade)
}
Set-CoreviaWindowIcon $window
Enable-CoreviaMotion $window

# Consola rulează exclusiv în fereastra principală.
function Show-IntegratedWebError {
    param([string]$Message)
    $script:IntegratedBrowserHost.Children.Clear();$script:WebState.LastNavigationComplete=$true;$script:WebState.LastNavigationSuccess=$false
    $border=New-Object Windows.Controls.Border;$border.Background='#101C2A';$border.BorderBrush='#7B4050';$border.BorderThickness=1;$border.Padding=28;$border.Margin=24;$border.CornerRadius=6
    $stack=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text='WEB CONSOLE NU A PUTUT PORNI';$title.Foreground='#FF8A9D';$title.FontWeight='Bold';$title.FontSize=17
    $body=New-Object Windows.Controls.TextBlock;$body.Text=$Message;$body.Foreground='#C9D7E4';$body.TextWrapping='Wrap';$body.Margin='0,10,0,0'
    if(!$SafeMode -and $script:WebState.Device){
        $retry=[Windows.Controls.Button]::new()
        $retry.Content=DeskText 'Reopen this tab in Edge' 'Redeschide fila în Edge'
        $retry.HorizontalAlignment='Left';$retry.Margin='0,16,0,0'
        $retry.Add_Click({Initialize-IntegratedBrowser -Engine Edge})
        [void]$stack.Children.Add($retry)
    }
    [void]$stack.Children.Add($title);[void]$stack.Children.Add($body);$border.Child=$stack;[void]$script:IntegratedBrowserHost.Children.Add($border)
    $script:WebProgress.Visibility='Collapsed';$script:WebStatusText.Text=$Message
}

function Remove-IntegratedBrowser {
    try{if($script:WebState.Control){$script:IntegratedBrowserHost.Children.Remove($script:WebState.Control)|Out-Null;if($script:WebState.Control-is[IDisposable]){$script:WebState.Control.Dispose()}}}catch{}
    $script:WebState.Control=$null;$script:WebState.Engine='';$script:IntegratedBrowserHost.Children.Clear()
}

function Navigate-IntegratedWebConsole {
    $target=$script:WebAddressBox.Text.Trim()
    if($target -notmatch '^https?://'){$target="http://$target"}
    try{
        $parsed=$null
        if(-not[Uri]::TryCreate($target,[UriKind]::Absolute,[ref]$parsed) -or $parsed.UserInfo -or $parsed.Scheme -notin 'http','https' -or $parsed.Host -ne $script:WebState.Device.IP){throw 'Folosește HTTP/HTTPS fără credențiale. Pentru alt IP, deschide o sesiune nouă din listă.'}
        if(-not$script:WebState.Control){throw 'Motorul consolei web nu este inițializat.'}
        if($script:WebState.CurrentSession){$script:WebState.CurrentSession.Url=$parsed.GetLeftPart([UriPartial]::Authority)+'/';$script:WebState.CurrentSession.Engine=$script:WebState.Engine}
        $script:WebProgress.Visibility='Visible';$script:WebStatusText.Text="Se încarcă $($parsed.Authority)"
        if($script:WebState.Engine-eq'Edge'){$script:WebState.Control.Source=$parsed}elseif($script:WebState.Engine-eq'IE'){$script:WebState.Control.Navigate($parsed)}else{throw 'Motorul consolei web nu este inițializat.'}
    }catch{$script:WebProgress.Visibility='Collapsed';$script:WebStatusText.Text=$_.Exception.Message;$script:WebState.LastNavigationComplete=$true;$script:WebState.LastNavigationSuccess=$false}
}

function Get-DeviceWebUrl {
    param([object]$Device)
    $property=$Device.PSObject.Properties['WebUrl']
    if($property-and-not[string]::IsNullOrWhiteSpace([string]$property.Value)){return [string]$property.Value}
    if($Device.PSObject.Properties['HTTPS'] -and $Device.HTTPS -and -not $Device.HTTP){return "https://$($Device.IP)/"}
    return "http://$($Device.IP)/"
}

function Get-WebSessionKey {
    param([object]$Device)
    $mac=[string]$Device.MAC
    if($mac-and$mac-ne'—'){return $mac.ToUpperInvariant()}
    if($Device.Producator -eq 'Web'){return "WEB:$($Device.WebUrl)"}
    return "IP:$($Device.IP)"
}

function Refresh-WebSessionSelector {
    param([object]$SelectedSession=$null)
    $script:WebTabs.Children.Clear()
    foreach($tab in @($script:WebState.Sessions|Select-Object -First 4)){
        $btn=[Windows.Controls.Button]::new();$btn.Tag=$tab;$btn.Content="$($tab.Device.IP)  ·  $($tab.Engine)";if($tab -eq $SelectedSession){$btn.Background='#087767'};$btn.Margin='0,0,8,4'
        $btn.Add_Click({param($s,$e)$script:WebSessionBox.SelectedItem=$s.Tag})
        [void]$script:WebTabs.Children.Add($btn)
    }
    $script:WebState.SwitchingSession=$true
    try{$script:WebSessionBox.ItemsSource=$null;$script:WebSessionBox.ItemsSource=$script:WebState.Sessions;if($SelectedSession){$script:WebSessionBox.SelectedItem=$SelectedSession}elseif($script:WebState.Sessions.Count){$script:WebSessionBox.SelectedIndex=0}}finally{$script:WebState.SwitchingSession=$false}
}

function Save-CurrentWebSession {
    if($script:WebState.CurrentSession){
        $uri=$null
        if([Uri]::TryCreate($script:WebAddressBox.Text.Trim(),[UriKind]::Absolute,[ref]$uri) -and $uri.Scheme -in 'https','http' -and -not $uri.UserInfo -and $uri.Host -eq $script:WebState.CurrentSession.Device.IP){
            $script:WebState.CurrentSession.Url=$uri.GetLeftPart([UriPartial]::Authority)+'/'
        }
        if($script:WebState.Engine){$script:WebState.CurrentSession.Engine=$script:WebState.Engine}
    }
}

function Suspend-EdgeTab {
    $old=$script:WebState.CurrentSession
    $control=$script:WebState.Control
    if($Edition -eq "Lite" -or !$old -or $script:WebState.Engine -ne 'Edge' -or !$control -or !$script:WebState.LastNavigationSuccess){Remove-IntegratedBrowser;return}
    if($script:Parked.Count -ge 3){
        $key=@($script:Parked.Keys)[0]
        $script:Parked[$key].Dispose();$script:Parked.Remove($key)
    }
    $script:IntegratedBrowserHost.Children.Remove($control)
    $script:Parked[$old.Key]=$control
    $script:WebState.Control=$null;$script:WebState.Engine=''
}
function Activate-WebSession {
    param([object]$Session)
    if(-not$Session){return}
    Save-CurrentWebSession
    Suspend-EdgeTab
    $script:WebState.CurrentSession=$Session;$script:WebState.Device=$Session.Device;$script:WebAddressBox.Text=$Session.Url;$script:WebDeviceBadge.Text=$Session.Label
    Refresh-WebSessionSelector $Session
    $engine=if($Session.Engine-eq'IE'){'IE'}else{'Edge'}
    $script:WebState.Switching=$true;$script:WebEngineBox.SelectedIndex=if($engine-eq'IE'){1}else{0};$script:WebState.Switching=$false
    if($script:Parked.ContainsKey($Session.Key)){
        $edge=$script:Parked[$Session.Key];$script:Parked.Remove($Session.Key)
        if($engine -eq 'Edge' -and $edge.Source.Host -eq $Session.Device.IP){
            $script:WebState.Control=$edge;$script:WebState.Engine='Edge'
            [void]$script:IntegratedBrowserHost.Children.Add($edge)
            $script:WebState.LastNavigationSuccess=$true;$script:WebProgress.Visibility='Collapsed'
            $script:WebStatusText.Text='Sesiune reluată';return
        }
        $edge.Dispose()
    }
    Initialize-IntegratedBrowser -Engine $engine;Set-Status "Sesiune activă · $($Session.Label)"
}

function Initialize-IntegratedBrowser {
    param([ValidateSet('Edge','IE')][string]$Engine)
    if($SafeMode){Show-IntegratedWebError -Message 'WebView oprit în modul sigur.';return}
    Remove-IntegratedBrowser
    try{
        $script:WebState.LastNavigationComplete=$false;$script:WebState.LastNavigationSuccess=$false
        if($Engine-eq'IE'){
            $legacy=New-Object Windows.Controls.WebBrowser;$legacy.HorizontalAlignment='Stretch';$legacy.VerticalAlignment='Stretch'
            $legacy.Add_Navigating({param($source,$e)if($source -ne $script:WebState.Control){return};if($e.Uri -and ($e.Uri.Scheme -notin 'http','https' -or $e.Uri.UserInfo -or $e.Uri.Host -ne $script:WebState.Device.IP)){$e.Cancel=$true;$script:WebProgress.Visibility='Collapsed';$script:WebStatusText.Text='Navigare în afara dispozitivului blocată.';return};$script:WebProgress.Visibility='Visible';$script:WebStatusText.Text='Motor Legacy IE/ActiveX: se încarcă pagina…'})
            $legacy.Add_LoadCompleted({param($source,$e)if($source -ne $script:WebState.Control){return};$script:WebProgress.Visibility='Collapsed';$script:WebState.LastNavigationComplete=$true;$script:WebState.LastNavigationSuccess=$true;$script:WebStatusText.Text='Motor Legacy IE/ActiveX activ · compatibilitate HTTP locală'})
            $script:WebState.Control=$legacy;$script:WebState.Engine='IE';[void]$script:IntegratedBrowserHost.Children.Add($legacy);Navigate-IntegratedWebConsole;return
        }
        $deps=Join-Path $script:Root 'Dependencies\WebView2';$native=Join-Path $deps $(if([Environment]::Is64BitProcess){'x64'}else{'x86'})
        if($env:PATH -notlike "*$native*"){$env:PATH="$native;$env:PATH"}
        Add-Type -Path (Join-Path $deps 'Microsoft.Web.WebView2.Core.dll') -ErrorAction SilentlyContinue
        Add-Type -Path (Join-Path $deps 'Microsoft.Web.WebView2.Wpf.dll') -ErrorAction SilentlyContinue
        $edge=New-Object Microsoft.Web.WebView2.Wpf.WebView2;$creation=New-Object Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties;$creation.UserDataFolder=Join-Path $env:LOCALAPPDATA 'Corevia\CameraConfigurator\WebView2';$edge.CreationProperties=$creation
        $edge.HorizontalAlignment='Stretch';$edge.VerticalAlignment='Stretch'
        $edge.Add_NavigationStarting({param($sender,$eventArgs);if($sender -ne $script:WebState.Control){$eventArgs.Cancel=$true;return};$destination=[Uri]$eventArgs.Uri;if($destination.Scheme -notin 'http','https' -or $destination.UserInfo -or $destination.Host -ne $script:WebState.Device.IP){$eventArgs.Cancel=$true;$script:WebProgress.Visibility='Collapsed';$script:WebStatusText.Text='Navigare în afara dispozitivului blocată.';return};$script:WebProgress.Visibility='Visible';$script:WebStatusText.Text='Motor Edge: conectare la dispozitiv…'})
        $edge.Add_NavigationCompleted({param($sender,$eventArgs);if($sender -ne $script:WebState.Control){return};$script:WebProgress.Visibility='Collapsed';$script:WebState.LastNavigationComplete=$true;$script:WebState.LastNavigationSuccess=[bool]$eventArgs.IsSuccess;if($eventArgs.IsSuccess){$script:WebStatusText.Text='Consola web este conectată prin Edge/WebView2'}else{$script:WebStatusText.Text="Eroare WebView2: $($eventArgs.WebErrorStatus). Încearcă motorul Legacy IE/ActiveX."}})
        $edge.Add_CoreWebView2InitializationCompleted({param($sender,$eventArgs);if($sender -ne $script:WebState.Control){return};if(-not$eventArgs.IsSuccess){Show-IntegratedWebError "Inițializare WebView2 eșuată: $($eventArgs.InitializationException.Message)";return};try{
            $sender.CoreWebView2.Settings.IsPasswordAutosaveEnabled=$false
            $sender.CoreWebView2.Settings.IsGeneralAutofillEnabled=$false
        }catch{}
        try{
            $sender.CoreWebView2.add_ProcessFailed({
                param($core,$failure)
                if($failure.ProcessFailedKind -notin 'BrowserProcessExited','RenderProcessExited','RenderProcessUnresponsive'){return}
                if($script:WebState.Control -and $script:WebState.Engine -eq 'Edge' -and $script:WebState.Control.CoreWebView2 -eq $core){
                    Show-IntegratedWebError (DeskText 'The browser process stopped responding. No request has been replayed.' 'Procesul web nu răspunde. Cererea nu a fost repetată.')
                }
            })
            $sender.CoreWebView2.add_NewWindowRequested({
                param($core,$request)
                $request.Handled=$true
                if(-not $script:WebState.Control -or $core -ne $script:WebState.Control.CoreWebView2){return}
                $destination=[Uri]$request.Uri
                if($destination.Host -eq $script:WebState.Device.IP -and $destination.Scheme -in 'http','https' -and -not $destination.UserInfo){
                    $script:WebAddressBox.Text=$destination.AbsoluteUri
                    Navigate-IntegratedWebConsole
                }else{$script:WebStatusText.Text='Fereastră externă blocată.'}
            })
            $sender.CoreWebView2.add_ProcessFailed({param($core,$failure);$kind=[string]$failure.ProcessFailedKind;$script:WebStatusText.Text="Proces WebView2 afectat: $kind. Folosește Reîncarcă sau motorul Legacy.";Write-CoreviaAuditLog -Root $script:Root -Action 'WebView2 ProcessFailed' -Device $script:WebState.Device.IP -Outcome 'Avertizare' -Details $kind|Out-Null})}catch{}})
        $script:WebState.Control=$edge;$script:WebState.Engine='Edge';[void]$script:IntegratedBrowserHost.Children.Add($edge);Navigate-IntegratedWebConsole
    }catch{
        Write-CoreviaAuditLog -Root $script:Root -Action 'Inițializare consolă web' -Device $script:WebState.Device.IP -Outcome 'Eșuat' -Details $_.Exception.Message|Out-Null
        if($Engine-eq'Edge'){$script:WebStatusText.Text='WebView2 indisponibil. Trec automat pe motorul Legacy IE/ActiveX.';$script:WebState.Switching=$true;$script:WebEngineBox.SelectedIndex=1;$script:WebState.Switching=$false;Initialize-IntegratedBrowser -Engine IE}else{Show-IntegratedWebError -Message $_.Exception.Message}
    }
}

function Open-IntegratedWebConsole {
    param([object]$Device,[switch]$PreferLegacy)
    if(-not$Device){return}
    try{
        Save-CurrentWebSession
        $key=Get-WebSessionKey $Device;$session=$script:WebState.Sessions|Where-Object{$_.Key-eq$key}|Select-Object -First 1
        if(-not$session){$session=[pscustomobject]@{Key=$key;Label="$($Device.Producator) · $($Device.IP)";Device=$Device;Url=Get-DeviceWebUrl $Device;Engine=if($PreferLegacy){'IE'}else{'Edge'}};[void]$script:WebState.Sessions.Add($session)}else{$session.Device=$Device;if(([uri]$session.Url).Host -ne $Device.IP){$session.Url=Get-DeviceWebUrl $Device};$session.Label="$($Device.Producator) · $($Device.IP)";if($PreferLegacy){$session.Engine='IE'}}
        $script:MainWorkspace.Visibility='Collapsed';$script:WebConsolePanel.Visibility='Visible';Refresh-WebSessionSelector -SelectedSession $session
        Invoke-CoreviaPanelTransition $script:WebConsolePanel
        Activate-WebSession $session
    }catch{Show-IntegratedWebError -Message $_.Exception.Message;Set-Status "Consola web a eșuat: $($_.Exception.Message)"}
}

function Close-IntegratedWebConsole {
    Save-CurrentWebSession;Suspend-EdgeTab;$script:WebConsolePanel.Visibility='Collapsed';$script:MainWorkspace.Visibility='Visible';Invoke-CoreviaPanelTransition $script:MainWorkspace;Set-Status 'Consola web a fost închisă. Sesiunile rămân disponibile.'
}

function Close-CurrentWebSession {
    $session=$script:WebState.CurrentSession;if(-not$session){return}
    [void]$script:WebState.Sessions.Remove($session);$script:WebState.CurrentSession=$null;Remove-IntegratedBrowser
    if($script:WebState.Sessions.Count){$next=$script:WebState.Sessions[0];Refresh-WebSessionSelector -SelectedSession $next;Activate-WebSession $next}else{Refresh-WebSessionSelector;Close-IntegratedWebConsole}
}

function Test-IsFactoryDefaultDevice {
    param([object]$Device)
    if(-not$Device){return $false}
    return (($Device.Producator -eq 'Dahua' -and $Device.IP -eq '192.168.1.108') -or ($Device.Producator -eq 'Hikvision' -and $Device.IP -eq '192.168.1.64'))
}

function Format-DeviceDetails {
    param([object]$Device,[object]$Inventory=$null)
    if(-not$Device){return 'Nu există un dispozitiv selectat.'}
    $services=@()
    if($Device.HTTP){$services+='HTTP'}
    if($Device.PSObject.Properties['HTTPS'] -and $Device.HTTPS){$services+='HTTPS'}
    if($Device.RTSP){$services+='RTSP'}
    if($Device.PortVendor){$services+="vendor:$($Device.PortVendor)"}
    $lines=@("Producător: $($Device.Producator)","Adresă IP: $($Device.IP)","Adresă MAC: $($Device.MAC)","Servicii detectate: $(if($services.Count){$services -join ' · '}else{'nedeterminate'})")
    if($Inventory){
        $lines+="Tip: $($Inventory.Tip)"; $lines+="Model: $($Inventory.Model)"; $lines+="Serie: $($Inventory.Serie)"; $lines+="Firmware: $($Inventory.Firmware)";$lines+="Protocol inventar: $($Inventory.ProtocolInventar)"
        if($Inventory.Autentificat){$lines+='Autentificare API: reușită'}elseif($Inventory.Observații){$lines+="Date autentificate: $($Inventory.Observații)"}else{$lines+='Date autentificate: introdu parola și apasă din nou «Citește datele».'}
    }else{$lines+='Model / serie / firmware: introdu parola și apasă «Citește datele».'}
    return $lines -join "`n"
}

function Update-SelectedDeviceState {
    $d=Get-SelectedDevice
    $script:PasswordBox.Clear()
    $script:UserBox.Text='admin'
    $script:DhcpCheck.IsChecked=$false
    $script:MaskBox.Text='255.255.255.0'
    $script:GatewayBox.Clear()
    $script:IpBox.Clear()
    $script:ConfigScroll.ScrollToTop()
    if(-not$d){
        $script:SelectedText.Text='Selectează un dispozitiv din listă';$script:EmptyStatePanel.Visibility='Visible';$script:NewDevicePanel.Visibility='Collapsed';$script:ConfiguredDevicePanel.Visibility='Collapsed';return
    }
    $script:SelectedText.Text="$($d.Producator)  ·  $($d.IP)  ·  $($d.Stare)"
    $script:EmptyStatePanel.Visibility='Collapsed'
    $script:CapabilitiesText.Text='Capabilități: autentifică-te și folosește «Capabilități» pentru testarea ONVIF.'
    if(Test-IsFactoryDefaultDevice $d){
        $script:NewDevicePanel.Visibility='Visible';$script:ConfiguredDevicePanel.Visibility='Collapsed';Set-Status "IP implicit detectat: $($d.Producator) $($d.IP) · inițializarea este acțiunea recomandată."
    }else{
        $script:NewDevicePanel.Visibility='Collapsed';$script:ConfiguredDevicePanel.Visibility='Visible';$script:DetailsText.Text=Format-DeviceDetails -Device $d -Inventory $script:InventoryCache[(Get-WebSessionKey $d)];Set-Status "Dispozitiv selectat: $($d.Producator) $($d.IP)"
    }
    Invoke-CoreviaPanelTransition $script:ConfigPanel
    $script:IpBox.Text=$d.IP
    $adapter=$script:adapters | Where-Object {
        $_.PrefixLength -gt 0 -and (Test-IPv4SameSubnet $d.IP $_.Address (ConvertFrom-SubnetPrefixLength $_.PrefixLength))
    } | Sort-Object PrefixLength -Descending | Select-Object -First 1
    if($adapter -and $adapter.Gateway){$script:GatewayBox.Text=$adapter.Gateway}
    if($adapter -and $adapter.PrefixLength){$script:MaskBox.Text=ConvertFrom-SubnetPrefixLength $adapter.PrefixLength}
}

function Show-TacticalListWindow {
    param([string]$Title,[object[]]$Items,[string]$Subtitle='')
    [xml]$listXaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Title="Corevia" Width="980" Height="610" MinWidth="720" MinHeight="420" WindowStartupLocation="CenterOwner" Background="#09111D" Foreground="#E8F0FA" FontFamily="Segoe UI">
 <Grid><Grid.RowDefinitions><RowDefinition Height="70"/><RowDefinition Height="*"/><RowDefinition Height="48"/></Grid.RowDefinitions>
  <Border Background="#0D1928" BorderBrush="#1D4E58" BorderThickness="0,0,0,1" Padding="18,10"><StackPanel><TextBlock Name="TitleText" Foreground="#1FD2B3" FontWeight="Bold" FontSize="17"/><TextBlock Name="SubtitleText" Foreground="#91A7BC" Margin="0,4,0,0"/></StackPanel></Border>
  <DataGrid Name="ListGrid" Grid.Row="1" Margin="16" AutoGenerateColumns="True" IsReadOnly="True" Background="#0D1725" Foreground="#101820" AlternatingRowBackground="#DCE8EF" RowBackground="#F4F8FA" GridLinesVisibility="Horizontal"/>
  <Border Grid.Row="2" Background="#0D1928" BorderBrush="#263A51" BorderThickness="0,1,0,0" Padding="14,8"><Button Name="CloseButton" Content="Închide" HorizontalAlignment="Right" Width="100" Background="#17354A" Foreground="White" BorderBrush="#2B6176"/></Border>
 </Grid>
</Window>
'@
    $w=[Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $listXaml));Set-CoreviaWindowIcon $w;Enable-CoreviaMotion $w;if($window.IsVisible){$w.Owner=$window}
    $w.FindName('TitleText').Text=$Title;$w.FindName('SubtitleText').Text=$Subtitle;$w.FindName('ListGrid').ItemsSource=@($Items)
    $w.FindName('CloseButton').Add_Click({$w.Close()});[void]$w.ShowDialog()
}

function Show-ProjectDialog {
    [xml]$projectXaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Title="Proiect Corevia" Width="560" Height="430" WindowStartupLocation="CenterOwner" ResizeMode="NoResize" Background="#09111D" Foreground="White" FontFamily="Segoe UI">
 <Grid Margin="22"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <StackPanel><TextBlock Text="COREVIA / DATE PROIECT" Foreground="#1FD2B3" FontWeight="Bold" FontSize="17"/><TextBlock Text="Datele apar în raportul de predare. Nu se salvează parole." Foreground="#91A7BC" Margin="0,5,0,16"/></StackPanel>
  <StackPanel Grid.Row="1"><TextBlock Text="Client"/><TextBox Name="ClientBox" Margin="0,4,0,10" Padding="8"/><TextBlock Text="Locație / obiectiv"/><TextBox Name="SiteBox" Margin="0,4,0,10" Padding="8"/><TextBlock Text="Tehnician"/><TextBox Name="TechBox" Margin="0,4,0,10" Padding="8"/><TextBlock Text="Observații"/><TextBox Name="NotesBox" Height="55" Margin="0,4,0,10" Padding="8" AcceptsReturn="True"/></StackPanel>
  <StackPanel Grid.Row="2" Orientation="Horizontal" HorizontalAlignment="Right"><Button Name="OpenButton" Content="Deschide proiect" Padding="16,9"/><Button Name="SaveButton" Content="Salvează proiectul" Margin="12,0,0,0" Padding="16,9" Background="#11705F" Foreground="White"/><Button Name="CancelButton" Content="Renunță" Margin="12,0,0,0" Padding="16,9"/></StackPanel>
 </Grid>
</Window>
'@
    $w=[Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $projectXaml));Set-CoreviaWindowIcon $w;Enable-CoreviaMotion $w;$w.Owner=$window
    $client=$w.FindName('ClientBox');$site=$w.FindName('SiteBox');$tech=$w.FindName('TechBox');$notes=$w.FindName('NotesBox')
    $client.Text=$script:CurrentProject.Client;$site.Text=$script:CurrentProject.Site;$tech.Text=$script:CurrentProject.Technician;$notes.Text=$script:CurrentProject.Notes
    $w.FindName('CancelButton').Add_Click({$w.Close()})
    $w.FindName('OpenButton').Add_Click({
        $dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Title='Deschide proiect Corevia';$dialog.Filter='Proiect Corevia (*.json)|*.json';$dialog.InitialDirectory=Join-Path $script:Root 'Projects'
        if($dialog.ShowDialog()){$script:CurrentProject=Open-CoreviaProject -Path $dialog.FileName;$client.Text=$script:CurrentProject.Client;$site.Text=$script:CurrentProject.Site;$tech.Text=$script:CurrentProject.Technician;$notes.Text=$script:CurrentProject.Notes;Set-Status "Proiect deschis: $($dialog.FileName)"}
    })
    $w.FindName('SaveButton').Add_Click({
        if([string]::IsNullOrWhiteSpace($client.Text)-or[string]::IsNullOrWhiteSpace($site.Text)){[Corevia.FieldLanguage]::Show('Completează clientul și locația.','Corevia','OK','Warning')|Out-Null;return}
        $script:CurrentProject.Client=$client.Text.Trim();$script:CurrentProject.Site=$site.Text.Trim();$script:CurrentProject.Technician=$tech.Text.Trim();$script:CurrentProject.Notes=$notes.Text.Trim()
        $path=Save-CoreviaProject -Project $script:CurrentProject -Root $script:Root;Set-Status "Proiect salvat: $path";$w.DialogResult=$true;$w.Close()
    });[void]$w.ShowDialog()
}

function Get-CurrentInventory {
    $items=@(foreach($device in $script:AllDevices){
        $key=Get-WebSessionKey $device
        if($script:InventoryCache.ContainsKey($key)){$script:InventoryCache[$key]}else{Get-CameraInventory -Device $device}
    })
    $script:LastInventory=$items
    $script:CurrentProject.Devices=@($items|ForEach-Object{[pscustomobject]@{Producător=$_.Producător;IP=$_.IP;MAC=$_.MAC;Tip=$_.Tip;Model=$_.Model;Serie=$_.Serie;Firmware=$_.Firmware;Protocol=$_.ProtocolInventar;ONVIF=$_.ONVIF;Stare=$_.Stare}})
    return $items
}

function Show-InitializationWizard {
    param([object]$Device,[switch]$CheckOnly)
    $profiles=@(Get-CoreviaProfiles -Root $script:Root)
    [xml]$wizardXaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Title="Corevia 3.6 · Instalare" Width="760" Height="700" WindowStartupLocation="CenterOwner" Background="#09111D" Foreground="White" FontFamily="Segoe UI">
 <Grid Margin="22"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <StackPanel><TextBlock Text="COREVIA / INIȚIALIZARE DISPOZITIV" Foreground="#1FD2B3" FontWeight="Bold" FontSize="18"/><TextBlock Name="DeviceText" Foreground="#91A7BC" Margin="0,5,0,5"/><TextBlock Text="Activare în firmware  →  Profil și oră  →  Video  →  IP și reconectare" Foreground="#5CDA9D" Margin="0,0,0,18"/></StackPanel>
  <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto"><Grid><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="18"/><ColumnDefinition/></Grid.ColumnDefinitions>
   <StackPanel><TextBlock Text="Profil"/><ComboBox Name="ProfileBox" Margin="0,4,0,10" Padding="7" DisplayMemberPath="name"/><TextBlock Text="Email recuperare"/><TextBox Name="EmailBox" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Regiune"/><TextBox Name="RegionBox" Text="România" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Standard video"/><TextBox Name="VideoBox" Text="PAL" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Fus orar"/><TextBox Name="ZoneBox" Text="Europe/Bucharest" Margin="0,4,0,10" Padding="7"/></StackPanel>
    <StackPanel Grid.Column="2"><TextBlock Text="Utilizator după activare"/><TextBox Name="WizardUserBox" Text="admin" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Parolă după activare"/><PasswordBox Name="WizardPasswordBox" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Server NTP"/><TextBox Name="NtpBox" Text="pool.ntp.org" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Adresă IP finală"/><TextBox Name="IpBox" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Mască"/><TextBox Name="MaskBox" Text="255.255.255.0" Margin="0,4,0,10" Padding="7"/><TextBlock Text="Gateway"/><TextBox Name="GatewayBox" Margin="0,4,0,10" Padding="7"/><Border Background="#122436" BorderBrush="#24465A" BorderThickness="1" Padding="10" Margin="0,8,0,0"><TextBlock TextWrapping="Wrap" Foreground="#BFD1E5">Parola rămâne numai în memorie pe durata aplicației și nu este scrisă în proiect, log sau raport.</TextBlock></Border></StackPanel>
  </Grid></ScrollViewer>
  <WrapPanel Name="WizardSteps" Grid.Row="2" Margin="0,10,0,0"><WrapPanel.Resources><Style TargetType="Button"><Setter Property="Margin" Value="0,0,7,5"/><Setter Property="Padding" Value="14,10"/><Setter Property="Background" Value="#114864"/><Setter Property="Foreground" Value="White"/></Style></WrapPanel.Resources>
  <Button Name="OpenButton" Content="1 · Activare web"/><Button Name="ApplyProfileButton" Content="2 · Profil și NTP"/><Button Name="VideoStep" Content="3 · Video ONVIF"/><Button Name="NetworkStep" Content="4 · Verifică IP"/><Button Name="CloseButton" Content="Închide"/>
  </WrapPanel>
 </Grid>
</Window>
'@
    $w=[Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $wizardXaml));Set-CoreviaWindowIcon $w;Enable-CoreviaMotion $w;$w.Owner=$window;$w.MaxWidth=[Windows.SystemParameters]::WorkArea.Width;$w.MaxHeight=[Windows.SystemParameters]::WorkArea.Height;$w.FindName('DeviceText').Text="$($Device.Producator) · $($Device.IP) · $($Device.MAC)"
    $profileBox=$w.FindName('ProfileBox');$profileBox.ItemsSource=$profiles;if($profiles.Count){$profileBox.SelectedIndex=0};$wizardUser=$w.FindName('WizardUserBox');$wizardPassword=$w.FindName('WizardPasswordBox')
    $ip=$w.FindName('IpBox');$ip.Text=$script:IpBox.Text;$w.FindName('MaskBox').Text=$script:MaskBox.Text;$w.FindName('GatewayBox').Text=$script:GatewayBox.Text
    $profileBox.Add_SelectionChanged({$p=$profileBox.SelectedItem;if($p){$w.FindName('RegionBox').Text=$p.region;$w.FindName('VideoBox').Text=$p.videoStandard;$w.FindName('ZoneBox').Text=$p.timeZone;$w.FindName('NtpBox').Text=$p.ntpServer;$w.FindName('MaskBox').Text=$p.mask}})
    $w.FindName('CloseButton').Add_Click({$w.Close()})
    $launchStep={
        param($sender,$eventArgs)
        if(!$wizardPassword.Password){[void][Corevia.FieldLanguage]::Show('Completează parola după activare.');return}
        $script:PasswordBox.Password=$wizardPassword.Password;$script:UserBox.Text=$wizardUser.Text
        if($sender.Name -eq 'VideoStep'){$w.Close();Show-CameraDesk;return}
        $script:IpBox.Text=$ip.Text;$script:MaskBox.Text=$w.FindName('MaskBox').Text;$script:GatewayBox.Text=$w.FindName('GatewayBox').Text
        $script:DhcpCheck.IsChecked=$false
        $w.Close()
        $script:ApplyNetworkButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    }
    $w.FindName('VideoStep').Add_Click($launchStep)
    $w.FindName('NetworkStep').Add_Click($launchStep)
    $run=@{Worker=$null;Handle=$null;Secret=$null;Clock=[diagnostics.stopwatch]::new()}
    $tick=[Windows.Threading.DispatcherTimer]::new();$tick.Interval=[timespan]::FromMilliseconds(300)
    $w.Add_Closing({param($source,$evt)if($run.Worker){$evt.Cancel=$true}})
    $tick.Add_Tick({
        $w.FindName('DeviceText').Text="Aplic profilul pe $($Device.IP) • $([int]$run.Clock.Elapsed.TotalSeconds) s"
        if(!$run.Handle.IsCompleted){return}
        $tick.Stop()
        try{
            $results=@($run.Worker.EndInvoke($run.Handle))
            if(!$results.Count){throw 'Niciun rezultat. Recitește starea dispozitivului.'}
            $w.FindName('DeviceText').Text="Profil procesat • $($Device.IP) • verifică fiecare rezultat."
            [void][Corevia.FieldLanguage]::Show($w,(($results|ForEach-Object {"$($_.Setare): $($_.Stare)"}) -join [environment]::NewLine),'Rezultat profil')
        }catch{$w.FindName('DeviceText').Text='Rezultat incert. Verifică dispozitivul înainte de a repeta.'}
        finally{
            $run.Worker.Dispose();$run.Secret.Dispose();$run.Worker=$null
            $w.FindName('WizardSteps').IsEnabled=$true
        }
    })
    $w.FindName('ApplyProfileButton').Add_Click({
        if(!$wizardPassword.Password -or !$wizardUser.Text.Trim()){[void][Corevia.FieldLanguage]::Show('Introdu utilizatorul și parola după activare.');return}
        $p=$profileBox.SelectedItem
        if(!$p){return}
        $ntp=$w.FindName('NtpBox').Text.Trim()
        if([uri]::CheckHostName($ntp) -notin 'Dns','IPv4'){[void][Corevia.FieldLanguage]::Show('Server NTP invalid.');return}
        $profile=$p|ConvertTo-Json -Depth 6|ConvertFrom-Json
        $profile.ntpServer=$ntp
        $name="CAM-$($Device.IP.Split('.')[-1])"
        $notice="Aplici $($p.name) pe $($Device.IP)? Nume: $name. NTP: $ntp. Dezactivare UPnP: $($p.disableUPnP), P2P: $($p.disableP2P), unde sunt acceptate. Regiunea și emailul se configurează în firmware. IP-ul se confirmă separat."
        if([Corevia.FieldLanguage]::Show($w,$notice,'Confirmă profilul','YesNo','Warning','No') -ne 'Yes'){return}
        $script:UserBox.Text=$wizardUser.Text.Trim();$script:PasswordBox.Password=$wizardPassword.Password
        try{
            $run.Secret=$wizardPassword.SecurePassword
            $run.Worker=[powershell]::Create()
            $null=$run.Worker.AddScript({
                param($folder,$unit,$user,$secret,$profile,$name)
                $ErrorActionPreference='Stop'
                foreach($file in 'CameraApi','OnvifEngine','ProvisioningEngine'){. (Join-Path $folder "Core\$file.ps1")}
                Invoke-DeviceOperationalProfile $unit $user ([Net.NetworkCredential]::new('',$secret).Password) $profile $name
            }).AddArgument($script:Root).AddArgument($Device).AddArgument($script:UserBox.Text).AddArgument($run.Secret).AddArgument($profile).AddArgument($name)
            $run.Handle=$run.Worker.BeginInvoke()
            $w.FindName('WizardSteps').IsEnabled=$false
            $run.Clock.Restart();$tick.Start()
        }catch{
            if($run.Worker){$run.Worker.Dispose();$run.Worker=$null}
            if($run.Secret){$run.Secret.Dispose()}
            $w.FindName('DeviceText').Text='Profilul nu a putut fi pornit.'
        }
    })
    $w.FindName('OpenButton').Add_Click({
        $mail=$w.FindName('EmailBox').Text.Trim();if($mail -and $mail -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$'){[Corevia.FieldLanguage]::Show('Adresa de email nu este validă.','Corevia','OK','Warning')|Out-Null;return}
        $script:IpBox.Text=$w.FindName('IpBox').Text;$script:MaskBox.Text=$w.FindName('MaskBox').Text;$script:GatewayBox.Text=$w.FindName('GatewayBox').Text;if($wizardUser.Text){$script:UserBox.Text=$wizardUser.Text};if($wizardPassword.Password){$script:PasswordBox.Password=$wizardPassword.Password}
        $check="În firmware configurează:`n• email: $(if($mail){$mail}else{'necompletat'})`n• regiune: $($w.FindName('RegionBox').Text)`n• standard: $($w.FindName('VideoBox').Text)`n• fus orar: $($w.FindName('ZoneBox').Text)`n• NTP: $($w.FindName('NtpBox').Text)"
        [Corevia.FieldLanguage]::Show($check,'Checklist inițializare','OK','Information')|Out-Null
        $w.Close();Open-IntegratedWebConsole -Device $Device
    })
    if($CheckOnly){$w.Width=610;$w.Height=395;$w.Show();$w.UpdateLayout();$w.Close();return}
    [void]$w.ShowDialog()
}

function Show-BatchDialog([switch]$Check) {
    if($script:DiscoveryState -or $script:ReconnectState -or $script:DetailState){Set-Status 'Așteaptă terminarea operației înainte să deschizi planul.';return}
    $devices=@($script:DevicesGrid.SelectedItems)
    if(!$devices.Count){[void][Corevia.FieldLanguage]::Show('Selectează dispozitive pentru planul IP.');return}
    $markup=@'
<TextBlock Style="{StaticResource Section}" Name="CountText"/>
<WrapPanel>
<StackPanel Width="195"><TextBlock Text="Primul IP"/><TextBox Name="StartBox" Text="192.168.1.101"/></StackPanel>
<StackPanel Width="195"><TextBlock Text="Mască"/><TextBox Name="MaskBox" Text="255.255.255.0"/></StackPanel>
<StackPanel Width="195"><TextBlock Text="Gateway"/><TextBox Name="GatewayBox" Text="192.168.1.1"/></StackPanel>
<StackPanel Width="195"><TextBlock Text="Nume în plan"/><TextBox Name="PatternBox" Text="CAM-{0:D2}"/></StackPanel>
</WrapPanel>
<TextBlock Text="Păstrează același cont numai pentru aparatele selectate. Se aplică doar rețeaua. Numele este o referință locală."/>
<WrapPanel><Button Name="PlanButton" Content="Generează plan"/><Button Name="ApplyButton" Content="Aplică planul"/><Button Name="Stop" Content="Oprește după dispozitiv" IsEnabled="False"/></WrapPanel>
<ProgressBar Name="Meter" Height="6" Foreground="#37E6C1" Background="#203D56" BorderThickness="0"/>
<TextBlock Name="Info"/>
<DataGrid Name="PlanGrid" Height="270" AutoGenerateColumns="True" CanUserAddRows="False" IsReadOnly="True"/>
'@
    $w=New-CoreviaDarkWindow $window $script:Root 'Plan IP în serie' $markup 990 640
    $w.FindName('CountText').Text="$($devices.Count) dispozitive selectate"
    $planGrid=$w.FindName('PlanGrid')
    $batchState=@{Plan=@();Pending=@();Index=0;Busy=$false;Stop=$false;Worker=$null;Handle=$null}
    $fields='StartBox','MaskBox','GatewayBox','PatternBox'
    $invalidate={
        $batchState.Plan=@();$planGrid.ItemsSource=$null;$w.FindName('ApplyButton').IsEnabled=$false
        $w.FindName('Info').Text='Generează un plan după modificări.'
    }
    foreach($field in $fields){$w.FindName($field).Add_TextChanged($invalidate)}
    $makePlan={
        & $invalidate
        try{
            $batchState.Plan=@(New-BatchNetworkPlan -Devices $devices -StartAddress $w.FindName('StartBox').Text.Trim() -Mask $w.FindName('MaskBox').Text.Trim() -Gateway $w.FindName('GatewayBox').Text.Trim() -NamePattern $w.FindName('PatternBox').Text.Trim())
            $planGrid.ItemsSource=$batchState.Plan;$w.FindName('ApplyButton').IsEnabled=$true
            $w.FindName('Info').Text='Verifică adresele înainte de aplicare.'
        }catch{$w.FindName('Info').Text=$_.Exception.Message}
    }
    $tick=[Windows.Threading.DispatcherTimer]::new()
    $tick.Interval=[timespan]::FromMilliseconds(250)
    $tick.Add_Tick({
        if($batchState.Worker){
            if(!$batchState.Handle.IsCompleted){return}
            $item=$batchState.Pending[$batchState.Index]
            try{
                $res=$batchState.Worker.EndInvoke($batchState.Handle)
                if(!$res.Count){throw 'Rezultat absent.'}
                $item.Status=$res[-1].Status;$item.Detail=$res[-1].Detail
            }catch{$item.Status='Eșuat';$item.Detail='Verifică IP-ul înainte de reluare.'}
            finally{$batchState.Worker.Dispose();$batchState.Worker=$null}
            $batchState.Index++;$w.FindName('Meter').Value=$batchState.Index;$planGrid.Items.Refresh()
        }
        if($batchState.Stop -or $batchState.Index -ge $batchState.Pending.Count){
            $tick.Stop();$batchState.Busy=$false
            $left=@($batchState.Plan|Where-Object Status -ne 'Trimis').Count
            $w.FindName('Info').Text="Rămase sau eșuate: $left. Redetectează aparatele pentru confirmarea adreselor."
            $w.FindName('ApplyButton').Content='Reia rămase';$w.FindName('ApplyButton').IsEnabled=$left -gt 0;$w.FindName('Stop').IsEnabled=$false
            Write-CoreviaAuditLog -Root $script:Root -Action 'Configurare batch IP' -Device "$($batchState.Plan.Count) dispozitive" -Details (($batchState.Plan|ForEach-Object{"$($_.CurrentIP)→$($_.NewIP):$($_.Status)"}) -join '; ')|Out-Null
            return
        }
        $item=$batchState.Pending[$batchState.Index]
        $w.FindName('Info').Text="Se aplică: $($item.CurrentIP) → $($item.NewIP)"
        $worker=[powershell]::Create()
        try{
            [void]$worker.AddScript({
                param($root,$record,$user,$secret)
                $ErrorActionPreference='Stop'
                foreach($module in 'CameraApi','ProfilesEngine','OnvifEngine','ProvisioningEngine'){. (Join-Path $root "Core\$module.ps1")}
                Invoke-BatchNetworkPlan -Plan @($record) -User $user -Password ([Net.NetworkCredential]::new('',$secret).Password)
            }).AddArgument($script:Root).AddArgument($item.PSObject.Copy()).AddArgument($script:UserBox.Text).AddArgument($script:PasswordBox.SecurePassword)
            $batchState.Handle=$worker.BeginInvoke();$batchState.Worker=$worker
        }catch{$worker.Dispose();$item.Status='Eșuat';$batchState.Stop=$true}
    })
    $w.FindName('PlanButton').Add_Click($makePlan)
    $w.FindName('Stop').Add_Click({$batchState.Stop=$true})
    $w.Add_Closing({param($source,$evt)if($batchState.Busy){$evt.Cancel=$true;$batchState.Stop=$true;$w.FindName('Info').Text='Așteaptă finalizarea dispozitivului curent.'}})
    $w.FindName('ApplyButton').Add_Click({
        if(!$script:PasswordBox.SecurePassword.Length){$w.FindName('Info').Text='Introdu parola comună în Configurare.';return}
        $pending=@($batchState.Plan|Where-Object Status -ne 'Trimis')
        if(!$pending.Count){return}
        $summary=($pending|ForEach-Object {"$($_.CurrentIP) → $($_.NewIP)"}) -join ', '
        if([Corevia.FieldLanguage]::Show("Aplici planul pe $($pending.Count) dispozitive? Conexiunile se vor întrerupe. $summary",'Confirmare IP','YesNo','Warning','No') -ne 'Yes'){return}
        $batchState.Pending=$pending;$batchState.Index=0;$batchState.Busy=$true;$batchState.Stop=$false
        foreach($key in $fields+@('PlanButton','ApplyButton')){$w.FindName($key).IsEnabled=$false}
        $w.FindName('Stop').IsEnabled=$true;$w.FindName('Meter').Maximum=$pending.Count;$w.FindName('Meter').Value=0
        $tick.Start()
    })
    & $makePlan
    if($Check){$w.Width=610;$w.Height=395;$w.Show();$w.UpdateLayout();$w.Close();return}
    [void]$w.ShowDialog()
}


function Invoke-Discovery([bool]$Full) {
    if($script:DiscoveryState -or $script:DetailState -or $script:ReconnectState){Set-Status 'O operație este deja în curs.';return}
    Set-Status $(if ($Full) { 'Scanare activă a adaptoarelor Ethernet și Wi‑Fi…' } else { 'Detectare rapidă pe Ethernet și Wi‑Fi…' })
    $script:QuickScanButton.IsEnabled=$false;$script:FullScanButton.IsEnabled=$false;$script:ScanProgress.Visibility='Visible'
    $enginePath=Join-Path $script:Root 'Core\DiscoveryEngine.ps1';$worker=[PowerShell]::Create()
    try{
    [void]$worker.AddScript('param($path,$full) $ErrorActionPreference="Stop";Import-Module $path -Force; [pscustomobject]@{Adapters=@(Get-CameraNetworkAdapters);Devices=@(Find-NetworkCameras -FullSubnet:$full)}').AddArgument($enginePath).AddArgument($Full)
    $async=$worker.BeginInvoke();$timer=New-Object Windows.Threading.DispatcherTimer;$timer.Interval=[TimeSpan]::FromMilliseconds(180)
    $script:DiscoveryState=@{Worker=$worker;Async=$async;Timer=$timer}
    }catch{$worker.Dispose();$script:QuickScanButton.IsEnabled=$true;$script:FullScanButton.IsEnabled=$true;$script:ScanProgress.Visibility='Collapsed';Set-Status $_.Exception.Message;return}
    $timer.Add_Tick({
        if(-not$script:DiscoveryState.Async.IsCompleted){return}
        $script:DiscoveryState.Timer.Stop();try{
            $result=($script:DiscoveryState.Worker.EndInvoke($script:DiscoveryState.Async)) | Select-Object -Last 1
            if($script:DiscoveryState.Worker.Streams.Error.Count){throw [Exception]::new(($script:DiscoveryState.Worker.Streams.Error|ForEach-Object{$_.ToString()})-join'; ')}
            $script:adapters=@($result.Adapters)
            $script:AdapterText.Text=if($script:adapters.Count){($script:adapters|ForEach-Object{"$($_.Name)  $($_.Address)/$($_.PrefixLength)"}) -join '   ·   '}else{'Niciun adaptor IPv4 activ'}
            $script:AllDevices=@($result.Devices)
            $script:InventoryCache=@{}
            $script:SearchBox.Clear()
            Update-DeviceList
            Set-Status "Detectare încheiată · $($script:AllDevices.Count) dispozitive pe Ethernet / Wi-Fi."
        }catch{Set-Status "Eroare la detectare: $($_.Exception.Message)"}finally{$script:DiscoveryState.Worker.Dispose();$script:DiscoveryState=$null;$script:QuickScanButton.IsEnabled=$true;$script:FullScanButton.IsEnabled=$true;$script:ScanProgress.Visibility='Collapsed'}
    });$timer.Start()
}

function Start-DeviceReconnectMonitor {
    param([object]$Device,[string]$OldIP,[string]$TargetIP,[string]$Mask,[string]$Gateway)
    if($script:ReconnectState){try{$script:ReconnectState.Timer.Stop();$script:ReconnectState.Worker.Dispose()}catch{};$script:ReconnectState=$null}
    $discoveryPath=Join-Path $script:Root 'Core\DiscoveryEngine.ps1';$provisionPath=Join-Path $script:Root 'Core\ProvisioningEngine.ps1';$worker=[PowerShell]::Create()
    $expected=@{IP=$TargetIP;Prefix=ConvertTo-SubnetPrefixLength $Mask;Gateway=$Gateway;Mac=$Device.MAC}
    $endpoint=[UriBuilder]::new((Get-OnvifEndpointForDevice $Device))
    $endpoint.Host=$TargetIP
    [void]$worker.AddScript({
        param($discovery,$provision,$expected,$endpoint,$user,$secret)
        $ErrorActionPreference='Stop'
        try{
            Import-Module $discovery -Force
            Import-Module $provision -Force
            $r=Wait-DeviceReachable -Address $expected.IP -TimeoutSeconds 45
            $r|Add-Member NoteProperty Owner 'Unknown'
            $r|Add-Member NoteProperty Verification 'Unknown'
            if($r.Reachable){
                try{
                    $macs=@(Get-NetNeighbor -IPAddress $expected.IP -ErrorAction Stop|Where-Object State -in 'Reachable','Permanent'|Select-Object -ExpandProperty LinkLayerAddress -Unique)
                    if($macs.Count -eq 1){$r.Owner=Test-NetworkOwner96 $expected.Mac $macs[0]}
                    if($r.Owner -eq 'Match'){
                        Import-Module (Join-Path (Split-Path $provision) 'OnvifEngine.ps1') -Force
                        $cred=[pscredential]::new($user,$secret)
                        $actual=Get-OnvifNetworkConfiguration -Address $expected.IP -Endpoint $endpoint -User $user -Password $cred.GetNetworkCredential().Password
                        $r.Verification=Compare-Network96 $expected $actual
                    }
                }catch{$r.Verification='Unknown'}
            }
            $r
        }finally{$secret.Dispose()}
    }).AddArgument($discoveryPath).AddArgument($provisionPath).AddArgument($expected).AddArgument($endpoint.Uri.AbsoluteUri).AddArgument($script:UserBox.Text).AddArgument($script:PasswordBox.SecurePassword)
    $async=$worker.BeginInvoke();$timer=New-Object Windows.Threading.DispatcherTimer;$timer.Interval=[TimeSpan]::FromMilliseconds(300)
    $script:ReconnectState=@{Worker=$worker;Async=$async;Timer=$timer;Device=$Device;OldIP=$OldIP;TargetIP=$TargetIP;Started=Get-Date}
    $script:ScanProgress.Visibility='Visible';$script:ApplyNetworkButton.IsEnabled=$false
    $timer.Add_Tick({
        if(-not$script:ReconnectState.Async.IsCompleted){$elapsed=[int]((Get-Date)-$script:ReconnectState.Started).TotalSeconds;Set-Status "Reconfigurare trimisă · aștept $($script:ReconnectState.TargetIP) · ${elapsed}s / 45s";return}
        $state=$script:ReconnectState;$state.Timer.Stop()
        try{
            $result=$state.Worker.EndInvoke($state.Async)
            if($state.Worker.Streams.Error.Count){throw [Exception]::new(($state.Worker.Streams.Error|ForEach-Object{$_.ToString()})-join'; ')}
            if($result.Reachable -and $result.Owner -ne 'Match'){
                Set-Status (DeskText 'Address responded, but identity is unconfirmed. Rediscover before connecting.' 'Adresa răspunde, dar identitatea nu este confirmată. Repetă detectarea înainte de conectare.')
                return
            }
            if($result.Reachable){
                $state.Device.IP=$state.TargetIP
                foreach($property in 'WebUrl','OnvifEndpoint'){
                    if($state.Device.PSObject.Properties[$property] -and $state.Device.$property){
                        $endpoint=[UriBuilder]::new($state.Device.$property)
                        $endpoint.Host=$state.TargetIP
                        $state.Device.$property=$endpoint.Uri.AbsoluteUri
                    }
                }
                foreach($session in @($script:WebState.Sessions)){
                    $url=[UriBuilder]::new($session.Url)
                    if($url.Host -eq $state.OldIP -and $session.Device.MAC -eq $state.Device.MAC){
                        $url.Host=$state.TargetIP
                        $session.Device=$state.Device
                        $session.Url=$url.Uri.GetLeftPart([UriPartial]::Authority)+'/'
                        $session.Key=Get-WebSessionKey $state.Device
                        $session.Label="$($state.Device.Producator) · $($state.TargetIP)"
                    }
                }
                $script:InventoryCache=@{}
                $script:SearchBox.Clear();Update-DeviceList;Update-SelectedDeviceState;Set-Status "Reconectat la $($state.TargetIP) pe portul $($result.Port)."
                Write-CoreviaAuditLog -Root $script:Root -Action 'Reconectare după configurare' -Device $state.TargetIP -Details "Port=$($result.Port); Timp=$($result.ElapsedSeconds)s"|Out-Null
                $message=switch($result.Verification){
                    Verified {DeskText 'IP, subnet and gateway verified.' 'IP, mască și gateway confirmate.'}
                    Mismatch {DeskText 'Device reconnected, but settings differ. Check the network tab.' 'Dispozitiv reconectat, dar setările diferă. Verifică rețeaua.'}
                    default {DeskText 'Device reconnected. Settings could not be verified via ONVIF.' 'Dispozitiv reconectat. Setările nu au putut fi verificate prin ONVIF.'}
                }
                Set-Status $message
                [Corevia.FieldLanguage]::Show($message,'Corevia','OK',$(if($result.Verification -eq 'Verified'){'Information'}else{'Warning'}))|Out-Null
            }else{Set-Status "Setările au fost trimise, dar $($state.TargetIP) nu a reapărut în 45 de secunde.";[Corevia.FieldLanguage]::Show('Setările au fost trimise, însă dispozitivul nu a reapărut în intervalul de verificare. Verifică alimentarea, VLAN-ul și rulează Detectare rapidă.','Reconectare neconfirmată','OK','Warning')|Out-Null}
        }catch{Set-Status "Monitorizarea reconectării a eșuat: $($_.Exception.Message)"}finally{$state.Worker.Dispose();$script:ReconnectState=$null;$script:ScanProgress.Visibility='Collapsed';$script:ApplyNetworkButton.IsEnabled=$true}
    });$timer.Start()
}

$script:adapters=@()
$script:DiscoveryState=$null
$script:ReconnectState=$null
$script:AdapterText.Text="Ethernet  /  Wi-Fi"
$script:QuickScanButton.Add_Click({ Invoke-Discovery $false })
$script:FullScanButton.Add_Click({ Invoke-Discovery $true })
$script:DevicesGrid.Add_SelectionChanged({
    if($script:ChangingList){return}
    try{Update-SelectedDeviceState}catch{Set-Status "Nu am putut actualiza selecția: $($_.Exception.Message)"}
})
$script:DhcpCheck.Add_Checked({ $script:IpBox.IsEnabled=$false; $script:MaskBox.IsEnabled=$false; $script:GatewayBox.IsEnabled=$false })
$script:DhcpCheck.Add_Unchecked({ $script:IpBox.IsEnabled=$true; $script:MaskBox.IsEnabled=$true; $script:GatewayBox.IsEnabled=$true })

$script:OpenWebButton.Add_Click({
    $d = Get-SelectedDevice
    if (-not $d) { [Corevia.FieldLanguage]::Show('Selectează mai întâi un dispozitiv.','Corevia') | Out-Null; return }
    Open-IntegratedWebConsole -Device $d
})
$script:NewDeviceWebButton.Add_Click({$d=Get-SelectedDevice;if($d){Open-IntegratedWebConsole -Device $d}})
$script:ContinueConfiguredButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){return}
    $script:NewDevicePanel.Visibility='Collapsed';$script:ConfiguredDevicePanel.Visibility='Visible';$script:DetailsText.Text=Format-DeviceDetails -Device $d;Invoke-CoreviaPanelTransition $script:ConfiguredDevicePanel;Set-Status 'Mod dispozitiv activat · poți citi datele și configura rețeaua.'
})
$script:ReadDetailsButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){return}
    if($script:DetailState -or $script:DiscoveryState -or $script:ReconnectState){Set-Status 'Așteaptă finalizarea operației curente.';return}
    $worker=[PowerShell]::Create()
    try{
        $null=$worker.AddScript({
            param($root,$device,$user,$password)
            $ErrorActionPreference='Stop'
            foreach($module in 'CameraApi','OnvifEngine','InventoryEngine'){
                Import-Module (Join-Path $root "Core\$module.ps1") -Force
            }
            Get-CameraInventory -Device $device -User $user -Password $password
        }).AddArgument($script:Root).AddArgument($d).AddArgument($script:UserBox.Text).AddArgument($script:PasswordBox.Password)
        $timer=[Windows.Threading.DispatcherTimer]::new()
        $timer.Interval=[TimeSpan]::FromMilliseconds(200)
        $script:DetailState=@{Worker=$worker;Timer=$timer;Device=$d;Handle=$worker.BeginInvoke()}
        $script:ReadDetailsButton.IsEnabled=$false
        $script:ScanProgress.Visibility='Visible'
        Set-Status "Citesc datele dispozitivului $($d.IP)…"
        $timer.Add_Tick({
            $job=$script:DetailState
            if(-not $job -or -not $job.Handle.IsCompleted){return}
            $job.Timer.Stop()
            try{
                $inventory=$job.Worker.EndInvoke($job.Handle) | Select-Object -Last 1
                if(-not $inventory){throw 'Răspuns gol.'}
                $script:InventoryCache[(Get-WebSessionKey $job.Device)]=$inventory
                if((Get-SelectedDevice) -eq $job.Device){
                    $script:DetailsText.Text=Format-DeviceDetails -Device $job.Device -Inventory $inventory
                    $script:CapabilitiesText.Text="Protocol: $($inventory.ProtocolInventar)"
                    Set-Status $(if($inventory.Autentificat){"Date citite: $($inventory.Model)"}else{'Date de bază. Verifică autentificarea și compatibilitatea.'})
                }
            }catch{Set-Status "Citirea a eșuat: $($_.Exception.Message)"}
            finally{
                $job.Worker.Dispose()
                $script:DetailState=$null
                $script:ReadDetailsButton.IsEnabled=$true
                $script:ScanProgress.Visibility='Collapsed'
            }
        })
        $timer.Start()
    }catch{$worker.Dispose();Set-Status $_.Exception.Message}
})
$script:WebCloseButton.Add_Click({try{Close-IntegratedWebConsole}catch{Set-Status "Închiderea consolei web a eșuat: $($_.Exception.Message)"}})
$script:WebBackButton.Add_Click({try{if($script:WebState.Control -and $script:WebState.Control.CanGoBack){$script:WebState.Control.GoBack()}}catch{$script:WebStatusText.Text=$_.Exception.Message}})
$script:WebForwardButton.Add_Click({try{if($script:WebState.Control -and $script:WebState.Control.CanGoForward){$script:WebState.Control.GoForward()}}catch{$script:WebStatusText.Text=$_.Exception.Message}})
$window.FindName('ReconnectTab').Add_Click({try{if($script:WebState.CurrentSession){Initialize-IntegratedBrowser -Engine $script:WebState.CurrentSession.Engine}}catch{Show-IntegratedWebError -Message $_.Exception.Message}})
$script:WebReloadButton.Add_Click({try{if($script:WebState.Engine-eq'Edge'){$script:WebState.Control.Reload()}elseif($script:WebState.Engine-eq'IE'){$script:WebState.Control.Refresh()}}catch{Initialize-IntegratedBrowser -Engine $script:WebState.Engine}})
$script:WebAddressBox.Add_KeyDown({param($sender,$eventArgs);if($eventArgs.Key-eq'Enter'){Navigate-IntegratedWebConsole}})
$script:WebEngineBox.Add_SelectionChanged({
    if($script:WebState.Switching -or $script:WebConsolePanel.Visibility-ne'Visible'){return}
    try{$engine=$(if($script:WebEngineBox.SelectedIndex-eq 1){'IE'}else{'Edge'});if($script:WebState.CurrentSession){$script:WebState.CurrentSession.Engine=$engine;Refresh-WebSessionSelector $script:WebState.CurrentSession};Initialize-IntegratedBrowser -Engine $engine}catch{Show-IntegratedWebError -Message $_.Exception.Message}
})
$script:WebSessionBox.Add_SelectionChanged({if(-not$script:WebState.SwitchingSession-and$script:WebConsolePanel.Visibility-eq'Visible' -and $script:WebSessionBox.SelectedItem){try{Activate-WebSession $script:WebSessionBox.SelectedItem}catch{Show-IntegratedWebError -Message $_.Exception.Message}}})
$script:WebCloseSessionButton.Add_Click({try{Close-CurrentWebSession}catch{Set-Status "Sesiunea nu a putut fi închisă: $($_.Exception.Message)"}})
$script:InitializeButton.Add_Click({
    $d = Get-SelectedDevice
    if (-not $d) { [Corevia.FieldLanguage]::Show('Selectează mai întâi o cameră.','Corevia') | Out-Null; return }
    Show-InitializationWizard -Device $d
})
$script:ApplyNetworkButton.Add_Click({
    if($script:DetailState -or $script:DiscoveryState -or $script:ReconnectState){Set-Status 'Așteaptă finalizarea operației curente.';return}
    $d = Get-SelectedDevice
    if (-not $d) { [Corevia.FieldLanguage]::Show('Selectează mai întâi o cameră.','Corevia') | Out-Null; return }
    if ([string]::IsNullOrWhiteSpace($script:PasswordBox.Password)) { [Corevia.FieldLanguage]::Show('Introdu parola camerei.','Corevia') | Out-Null; return }
    $newIp=$script:IpBox.Text.Trim(); $mask=$script:MaskBox.Text.Trim(); $gateway=$script:GatewayBox.Text.Trim(); $dhcp=[bool]$script:DhcpCheck.IsChecked
    try { if(-not $dhcp){Assert-NetworkSettings -Address $newIp -Mask $mask -Gateway $gateway;[void](ConvertTo-SubnetPrefixLength $mask)} } catch { [Corevia.FieldLanguage]::Show($_.Exception.Message,'Date invalide','OK','Warning') | Out-Null; return }
    if(-not $dhcp -and $newIp -ne $d.IP -and (Test-AddressConflict $newIp)){[Corevia.FieldLanguage]::Show("IP-ul $newIp răspunde deja în rețea. Alege altă adresă.",'Conflict IP','OK','Error')|Out-Null;return}
    $mode = if ($dhcp) { 'DHCP' } else { "$newIp / $mask, gateway $gateway" }
    $warning=DeskText 'A snapshot will be saved. The connection may drop. A silent IP is not proof that it is free.' 'Se salvează un snapshot. Conexiunea se poate întrerupe. Un IP care nu răspunde poate fi ocupat.'
    $confirm = [Corevia.FieldLanguage]::Show("$($d.Producator)   /   $($d.MAC)`n$($d.IP)   →   $mode`n`n$warning", (DeskText 'Configuration preview' 'Previzualizare configurare'), 'YesNo', 'Warning')
    if ($confirm -ne 'Yes') { return }
    try {
        Set-Status "Creez snapshot și aplic setările pe $($d.IP)…";$before=New-DeviceConfigurationSnapshot -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password;$backupPath=Save-DeviceConfigurationSnapshot -Snapshot $before -Root $script:Root;$script:ConfigurationSnapshots[(Get-WebSessionKey $d)]=$before;$script:CurrentProject.ConfigurationSnapshots+=@($backupPath)
        $oldIP=$d.IP;$result=Invoke-DeviceNetworkChange -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password -NewIP $newIp -Mask $mask -Gateway $gateway -Dhcp $dhcp
        Write-CoreviaAuditLog -Root $script:Root -Action 'Configurare rețea v2' -Device $oldIP -Details "$mode; Protocol=$($result.Protocol); Backup=$backupPath"|Out-Null
        if($dhcp){Set-Status 'Rețeaua DHCP a fost trimisă. Rulează Detectare rapidă pentru noua adresă atribuită.';[Corevia.FieldLanguage]::Show("Configurarea DHCP a fost trimisă.`nSnapshot: $backupPath`nRulează Detectare rapidă după 10–30 secunde.",'Configurare trimisă','OK','Information')|Out-Null}else{Start-DeviceReconnectMonitor -Device $d -OldIP $oldIP -TargetIP $newIp -Mask $mask -Gateway $gateway}
    } catch {
        Register-DeskError96 $_
        $incident=Get-Incident96 $_
        try{Write-CoreviaAuditLog -Root $script:Root -Action 'Configurare rețea' -Device $d.IP -Outcome 'Eșuat' -Details $incident.Code|Out-Null}catch{}
        $message=DeskText 'Network settings unconfirmed. Verify the device and backup before retrying. Diagnostics → Errors.' 'Setări de rețea neconfirmate. Verifică dispozitivul și copia înainte de reîncercare. Diagnostic → Erori.'
        Set-Status $message
        [Corevia.FieldLanguage]::Show($message,'Corevia','OK','Error')|Out-Null
    }
})

$script:ApplyProfileV2Button.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){return};if([string]::IsNullOrWhiteSpace($script:PasswordBox.Password)){[Corevia.FieldLanguage]::Show('Introdu parola dispozitivului.','Corevia')|Out-Null;return}
    try{$profile=Get-CoreviaProfiles -Root $script:Root | Select-Object -First 1;if(-not$profile){throw 'Nu există profil Corevia.'};$name="$(if($d.PSObject.Properties['TipDetectat']-and$d.TipDetectat-eq'Recorder'){'REC'}else{'CAM'})-$($d.IP.Split('.')[-1])";if([Corevia.FieldLanguage]::Show("Aplici profilul $($profile.name) pe $($d.IP)? Nume propus: $name.","Confirmare profil","YesNo","Warning") -ne "Yes"){return};Set-Status 'Aplic profilul Corevia…';$rows=@(Invoke-DeviceOperationalProfile -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password -Profile $profile -DeviceName $name);Write-CoreviaAuditLog -Root $script:Root -Action 'Profil operațional v2' -Device $d.IP -Details (($rows|ForEach-Object{"$($_.Setare):$($_.Stare)"})-join'; ')|Out-Null;Show-TacticalListWindow -Title "COREVIA / PROFIL APLICAT · $($d.IP)" -Subtitle 'Rezultatele sunt raportate separat; setările neuniforme continuă în consola web.' -Items $rows;Set-Status 'Aplicarea profilului s-a încheiat.'}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Profil eșuat','OK','Error')|Out-Null}
})

$script:ProjectButton.Add_Click({Show-ProjectDialog})
$script:FieldDesk.Content="Field Mode · $Edition · Ctrl+K"
if($Edition -eq 'Lite'){$script:BatchButton.Visibility='Collapsed'}
$script:FieldDesk.Add_Click({Show-CameraDesk})
$script:CapacityButton.Add_Click({Show-CameraCapacity})
$script:LiveButton.Add_Click({Show-FieldMonitor})
$script:UpsButton.Add_Click({Show-FieldUps})
$script:InstallButton.Add_Click({Show-FieldInstall})
$script:ProfileButton.Add_Click({
    $profiles=@(Get-CoreviaProfiles -Root $script:Root)
    $rows=@($profiles|ForEach-Object{[pscustomobject]@{Profil=$_.name;Regiune=$_.region;Video=$_.videoStandard;'Fus orar'=$_.timeZone;NTP=$_.ntpServer;DHCP=$_.dhcp;'Dezactivează P2P'=$_.disableP2P;'Dezactivează UPnP'=$_.disableUPnP}})
    Show-TacticalListWindow -Title 'COREVIA / PROFILURI DE INSTALARE' -Subtitle 'Profilurile nu conțin parole sau date de autentificare.' -Items $rows
})
$script:InventoryButton.Add_Click({
    if(-not @($script:DevicesGrid.ItemsSource).Count){[Corevia.FieldLanguage]::Show('Rulează mai întâi detectarea.','Corevia')|Out-Null;return}
    Set-Status 'Colectez inventarul dispozitivelor…';$items=@(Get-CurrentInventory);Set-Status "Inventar actualizat: $($items.Count) dispozitive."
    Show-TacticalListWindow -Title 'COREVIA / INVENTAR CCTV' -Subtitle 'Modelul, seria și firmware-ul necesită autentificare.' -Items $items
})
$script:CapabilityButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un dispozitiv.','Corevia')|Out-Null;return}
    try{Set-Status "Testez capabilitățile $($d.IP)…";$script:ScanProgress.Visibility='Visible';$c=Get-DeviceCapabilityMatrix -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password;$script:CapabilitiesText.Text="Capabilități: nativ=$(if($c.InventarNativ){'da'}else{'nu'}) · ONVIF=$(if($c.ONVIF){'autentificat'}else{'indisponibil/neautentificat'}) · web modern + legacy";Show-TacticalListWindow -Title "COREVIA / MATRICE CAPABILITĂȚI · $($d.IP)" -Subtitle 'V2 selectează automat adaptorul nativ, apoi ONVIF, apoi consola web.' -Items @($c);Set-Status 'Testul de capabilități s-a încheiat.'}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Test capabilități eșuat','OK','Error')|Out-Null}finally{$script:ScanProgress.Visibility='Collapsed'}
})
$script:BackupButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un dispozitiv.','Corevia')|Out-Null;return}
    try{Set-Status "Creez snapshot de configurare pentru $($d.IP)…";$script:ScanProgress.Visibility='Visible';$snapshot=New-DeviceConfigurationSnapshot -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password;$path=Save-DeviceConfigurationSnapshot -Snapshot $snapshot -Root $script:Root;$script:ConfigurationSnapshots[(Get-WebSessionKey $d)]=$snapshot;$script:CurrentProject.ConfigurationSnapshots+=@($path);Write-CoreviaAuditLog -Root $script:Root -Action 'Backup configurație v2' -Device $d.IP -Details $path|Out-Null;Set-Status "Snapshot salvat: $path";[Corevia.FieldLanguage]::Show("Snapshot-ul de configurație a fost salvat.`n`n$path`n`nParola nu este inclusă.",'Backup configurație','OK','Information')|Out-Null}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Backup eșuat','OK','Error')|Out-Null}finally{$script:ScanProgress.Visibility='Collapsed'}
})
$script:CompareButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un dispozitiv.','Corevia')|Out-Null;return}
    try{
        $key=Get-WebSessionKey $d;$before=$script:ConfigurationSnapshots[$key]
        if(-not$before){$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Title='Alege snapshot-ul de bază';$dialog.Filter='Snapshot configurație (*.json)|*.json';$folder=Join-Path $script:Root 'Backups\ConfigurationSnapshots';if(Test-Path $folder){$dialog.InitialDirectory=$folder};if(-not$dialog.ShowDialog()){return};$before=Get-Content -Raw -LiteralPath $dialog.FileName -Encoding UTF8|ConvertFrom-Json}
        Set-Status 'Citesc starea curentă pentru comparație…';$script:ScanProgress.Visibility='Visible';$after=New-DeviceConfigurationSnapshot -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password;$changes=@(Compare-DeviceConfigurationSnapshot -Before $before -After $after);Show-TacticalListWindow -Title "COREVIA / DIFERENȚE CONFIGURAȚIE · $($d.IP)" -Subtitle 'Comparație read-only între snapshot-ul de bază și starea curentă.' -Items $changes;Set-Status "$($changes.Count) rezultat(e) în comparația configurației."
    }catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Comparație eșuată','OK','Error')|Out-Null}finally{$script:ScanProgress.Visibility='Collapsed'}
})
$script:ValidateButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un dispozitiv.','Corevia')|Out-Null;return}
    try{Set-Status "Validez instalarea $($d.IP)…";$script:ScanProgress.Visibility='Visible';$inventory=Get-CameraInventory -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password;$rows=@(Test-DeviceDeployment -Device $d -Inventory $inventory -Mask $script:MaskBox.Text.Trim() -Gateway $script:GatewayBox.Text.Trim());$script:CurrentProject.Validations+=@([pscustomobject]@{Timestamp=(Get-Date).ToString('o');IP=$d.IP;Results=$rows});Show-TacticalListWindow -Title "COREVIA / VALIDARE FINALĂ · $($d.IP)" -Subtitle 'Verificări read-only înainte de predarea instalației.' -Items $rows;Write-CoreviaAuditLog -Root $script:Root -Action 'Validare finală v2' -Device $d.IP -Details (($rows|ForEach-Object{"$($_.Verificare):$($_.Stare)"})-join'; ')|Out-Null;Set-Status 'Validarea finală s-a încheiat.'}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Validare eșuată','OK','Error')|Out-Null}finally{$script:ScanProgress.Visibility='Collapsed'}
})
$script:BatchButton.Add_Click({if($Edition -eq 'Full'){Show-BatchDialog}})
$script:SnapshotButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un dispozitiv.','Corevia')|Out-Null;return}
    if([string]::IsNullOrWhiteSpace($script:PasswordBox.Password)){[Corevia.FieldLanguage]::Show('Introdu parola pentru snapshot.','Corevia')|Out-Null;return}
    try{
        $folder=Join-Path $script:Root 'Reports\Snapshots';if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)}
        $path=Join-Path $folder ("Snapshot-$($d.IP.Replace('.','-'))-$(Get-Date -Format 'yyyyMMdd-HHmmss').jpg")
        Save-CameraSnapshot -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password -OutputPath $path|Out-Null
        $view=New-Object Windows.Window;Set-CoreviaWindowIcon $view;$view.Title="Corevia Snapshot · $($d.IP)";$view.Width=1000;$view.Height=680;$view.Background='#09111D';$view.Owner=$window
        $grid=New-Object Windows.Controls.Grid;$image=New-Object Windows.Controls.Image;$bitmap=New-Object Windows.Media.Imaging.BitmapImage;$bitmap.BeginInit();$bitmap.CacheOption='OnLoad';$bitmap.UriSource=New-Object Uri($path);$bitmap.EndInit();$image.Source=$bitmap;$image.Stretch='Uniform';$image.Margin=12;$grid.Children.Add($image)|Out-Null;$view.Content=$grid;Enable-CoreviaMotion $view;[void]$view.ShowDialog();Set-Status "Snapshot salvat: $path"
    }catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Snapshot eșuat','OK','Error')|Out-Null}
})
$script:RecorderButton.Add_Click({
    $d=Get-SelectedDevice;if(-not$d){[Corevia.FieldLanguage]::Show('Selectează un DVR/XVR/NVR.','Corevia')|Out-Null;return}
    if([string]::IsNullOrWhiteSpace($script:PasswordBox.Password)){[Corevia.FieldLanguage]::Show('Introdu parola recorderului.','Corevia')|Out-Null;return}
    try{$channels=@(Get-RecorderChannels -Device $d -User $script:UserBox.Text -Password $script:PasswordBox.Password);if(-not$channels.Count){[Corevia.FieldLanguage]::Show('Nu au fost găsite canale sau dispozitivul este o cameră.','Corevia')|Out-Null;return};Show-TacticalListWindow -Title "COREVIA / TOPOLOGIE CANALE · $($d.IP)" -Subtitle 'Recorder → canal → cameră / protocol' -Items $channels}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Citire canale eșuată','OK','Error')|Out-Null}
})
$script:AuditButton.Add_Click({
    if(-not @($script:DevicesGrid.ItemsSource).Count){[Corevia.FieldLanguage]::Show('Rulează mai întâi detectarea.','Corevia')|Out-Null;return}
    $inventory=@(Get-CurrentInventory);$rows=@();foreach($item in $inventory){foreach($finding in @(Get-DeviceSecurityAudit $item)){$rows+=[pscustomobject]@{IP=$item.IP;Producător=$item.Producător;Constatare=$finding}}};Show-TacticalListWindow -Title 'COREVIA / AUDIT SECURITATE CCTV' -Subtitle 'Audit read-only: transport, adresare implicită, inventar autentificat și expunere RTSP.' -Items $rows
})
$script:ReportButton.Add_Click({
    if([string]::IsNullOrWhiteSpace($script:CurrentProject.Client)){Show-ProjectDialog;if([string]::IsNullOrWhiteSpace($script:CurrentProject.Client)){return}}
    if(-not @($script:DevicesGrid.ItemsSource).Count){[Corevia.FieldLanguage]::Show('Nu există dispozitive în inventar.','Corevia')|Out-Null;return}
    try{Set-Status 'Generez raportul de predare…';$inventory=@(Get-CurrentInventory);$projectPath=Save-CoreviaProject -Project $script:CurrentProject -Root $script:Root;$result=Export-CoreviaInstallationReport -Project $script:CurrentProject -Inventory $inventory -Root $script:Root;Write-CoreviaAuditLog -Root $script:Root -Action 'Raport predare' -Device "$($inventory.Count) dispozitive" -Details $result.Html|Out-Null;$message="Raport generat local, fără deschiderea browserului extern:`nHTML: $($result.Html)`nCSV: $($result.Csv)`nJSON: $($result.Json)`nPDF: $(if($result.Pdf){$result.Pdf}else{'indisponibil; folosește Print din raportul HTML'})`nProiect: $projectPath";Set-Status 'Raportul de predare a fost generat.';[Corevia.FieldLanguage]::Show($message,'Corevia · Raport predare','OK','Information')|Out-Null}catch{[Corevia.FieldLanguage]::Show($_.Exception.Message,'Raport eșuat','OK','Error')|Out-Null}
})

. (Join-Path $script:Root 'Core\Board.ps1')
$camLabels=@('Proiect','Inventar','Profiluri')
if($Edition -eq 'Full'){$camLabels+='IP în lot'}
$camLabels+=@('Captură','Canale NVR','Capabilități','Backup','Comparație','Validare','Audit','Raport')
$excluded=if($Edition -eq 'Lite'){'BatchButton'}else{'None'}
$camGroups=@(
    New-BoardGroup ($window.FindName('QuickBoard')) 'Acces rapid' @('Asistent instalare','Live și arhivă','Autonomie UPS') @(1,0)
    New-BoardGroup ($window.FindName('ToolsGrid')) 'Instrumente CCTV' $camLabels @(1,3,4,5) @($excluded)
)
Initialize-Board $window $script:Root $Edition $camGroups -Check:($LayoutSmokeTest -or $SmokeTest -or $IntegratedWebViewSmokeTest) -Safe:$SafeMode
. (Join-Path $PSScriptRoot 'Core\Language.ps1')
Initialize-FieldLanguage $window -Preview:($SmokeTest -or [bool]$UiSnapshotPath -or $LayoutSmokeTest -or $IntegratedWebViewSmokeTest)
Connect-WorkspaceLook Camera ($SmokeTest -or $LayoutSmokeTest -or $DiscoverySmokeTest -or $IntegratedWebViewSmokeTest -or [bool]$UiSnapshotPath)
. (Join-Path $script:Root 'Core/InlinePreview.ps1')
Initialize-InventoryPreview
if($LayoutSmokeTest){
    $window.ShowActivated=$false
    $window.ShowInTaskbar=$false
    $window.Opacity=0
    $window.Show()
    try {
        $script:AllDevices=@(foreach($row in @('Dahua,192.168.1.108,Adresă implicită','Hikvision,192.168.1.64,Adresă implicită','ONVIF,192.168.1.24,Detectat')){
            $fields=$row.Split(',')
            [pscustomobject]@{IP=$fields[1];Producator=$fields[0];MAC='—';Adaptor='Ethernet';Stare=$fields[2];HTTP=$true;RTSP=$true;HTTPS=$false;PortVendor=0}
        })
        Update-DeviceList
        Show-BoardEditor ($window.FindName('EditBoard').Tag) -Check
        Show-CameraCapacity -Check
        Show-FieldMonitor -Check
        Show-FieldUps -Check
        Show-FieldInstall -Check
        Show-BatchDialog -Check
        Show-CameraDesk -Check
        Show-AddressGrid (Get-SelectedDevice) -Check
        Show-InitializationWizard (Get-SelectedDevice) -CheckOnly
        Show-AliasDialog -Check
        if($script:ConfigPanel.Opacity -ne 1 -or $script:ConfigPanel.RenderTransform.Value.OffsetX -ne 0){throw 'Tranziție activă în modul de test.'}
        if($script:NewDevicePanel.Visibility -ne 'Visible'){throw 'Lipsește acțiunea de inițializare.'}
        $script:PasswordBox.Password='test-only'
        $script:DhcpCheck.IsChecked=$true
        $script:DevicesGrid.SelectedIndex=1
        if($script:PasswordBox.Password -or $script:DhcpCheck.IsChecked -or $script:NewDevicePanel.Visibility -ne 'Visible'){throw 'Schimbarea echipamentului nu a resetat formularul.'}
        $script:SearchBox.Text='adresa implicita'
        if($script:DevicesGrid.Items.Count -ne 2){throw 'Filtru fără diacritice incorect.'}
        $script:SearchBox.Text='onvif'
        if($script:DevicesGrid.Items.Count -ne 1 -or $script:ConfiguredDevicePanel.Visibility -ne 'Visible'){throw 'Filtru incorect.'}
        $script:SearchBox.Clear()
        if(@(Get-CurrentInventory).Count -ne 3){throw 'Inventar incorect.'}
        foreach($size in @(Get-FieldSizeMatrix)+@(@(610,395),@(800,510),@(1024,680),@(1300,810))){
            $window.Width=$size[0]
            $window.Height=$size[1]
            $window.UpdateLayout()
            $null=$window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            if($script:DevicesGrid.ActualHeight -lt 70 -or $script:QuickScanButton.ActualWidth -lt 100){throw "Lista nu încape la $size / $($script:DevicesGrid.ActualHeight)"}
            $script:ShowConfig=$true
            Update-CameraLayout
            $window.UpdateLayout()
            if($script:DeviceCard.ActualWidth -lt 340 -or $script:ConfigScroll.ViewportHeight -lt 130){throw "Panoul nu încape la $size"}
            $script:ShowConfig=$false
            $script:ShowTools=$true
            Update-CameraLayout
            $window.UpdateLayout()
            if($size[0] -lt 1050 -and $script:ToolsCard.ActualHeight -lt 145){throw "Instrumentele nu încap la $size"}
            $script:ShowTools=$false
            Update-CameraLayout
        }
        if($UiSnapshotPath){
            if($env:COREVIA_DEMO_NEW -eq '1'){$script:DevicesGrid.SelectedIndex=0}
            $script:PasswordBox.Clear()
            $script:UserBox.Clear()
            $demoIndex=10
            foreach($demoDevice in $script:AllDevices){$demoDevice.IP="192.0.2.$demoIndex";$demoIndex++}
            $script:DevicesGrid.Items.Refresh()
            $script:DevicesGrid.SelectedIndex=2
            Update-SelectedDeviceState
            $script:GatewayBox.Clear()
            $script:MaskBox.Clear()
            $script:UserBox.Clear()
            $script:PasswordBox.Clear()
            if($env:COREVIA_DEMO_NEW -eq '1'){
                $script:DevicesGrid.SelectedIndex=0
                $script:UserBox.Clear();$script:PasswordBox.Clear()
                $script:GatewayBox.Clear();$script:MaskBox.Clear()
                $script:NewDevicePanel.Visibility='Visible'
                $script:ConfiguredDevicePanel.Visibility='Collapsed'
            }
            $script:AdapterText.Text='Ethernet  /  Wi-Fi'
            $script:StatusText.Text='Demonstrație  /  inventar simulat'
            $null=$window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            $window.UpdateLayout()
            [Corevia.FieldLanguage]::Refresh();$window.UpdateLayout()
            $root=$window.Content
            $root.Background=$window.Background
            $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$root.ActualWidth,[int]$root.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
            $bitmap.Render($root)
            $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
            $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
            $stream=[IO.File]::Open($UiSnapshotPath,[IO.FileMode]::Create)
            try{$encoder.Save($stream)}finally{$stream.Dispose()}
        }
        Invoke-FieldEndurance $window 'CCTV' {
            param($seq)
            $script:SearchBox.Text=@('Dahua','Hikvision','ONVIF','')[$seq%4]
            $script:ShowConfig=$seq%3 -eq 1;$script:ShowTools=$seq%3 -eq 2
            Update-CameraLayout
            if(!$script:DevicesGrid.Items.Count){throw 'Selecție pierdută.'}
        } $SoakSeconds
        Test-WorkspaceLook
        'CAMERA_LAYOUT_OK'
    }finally{$window.Close()}
    return
}
if ($SmokeTest) { Write-Output 'SMOKE_OK'; $window.Close(); exit 0 }
if($IntegratedWebViewSmokeTest){
    $script:IntegratedSmokePassed=$false;$script:IntegratedSmokeDeadline=(Get-Date).AddSeconds(18)
    $script:IntegratedSmokeTimer=New-Object Windows.Threading.DispatcherTimer;$script:IntegratedSmokeTimer.Interval=[TimeSpan]::FromMilliseconds(250)
    $script:IntegratedSmokeTimer.Add_Tick({
        if($script:WebState.LastNavigationComplete){$script:IntegratedSmokePassed=[bool]$script:WebState.Control -and $script:WebState.LastNavigationSuccess -and $script:WebState.Engine -eq $IntegratedWebViewSmokeEngine;$script:IntegratedSmokeTimer.Stop();$window.Close()}
        elseif((Get-Date)-gt$script:IntegratedSmokeDeadline){$script:IntegratedSmokeTimer.Stop();$window.Close()}
    })
    $window.Add_ContentRendered({
        $hostPart=([Uri]$IntegratedWebViewSmokeAddress).Host
        $device=[pscustomobject]@{Producator='Smoke test';IP=$hostPart;MAC='—';Stare='Test';HTTP=$true;RTSP=$false;PortVendor=0;WebUrl=$IntegratedWebViewSmokeAddress}
        Open-IntegratedWebConsole -Device $device -PreferLegacy:($IntegratedWebViewSmokeEngine-eq'IE')
        $script:IntegratedSmokeTimer.Start()
    })
    [void]$window.ShowDialog()
    if($script:IntegratedSmokePassed){Write-Output "INTEGRATED_WEBVIEW_SMOKE_OK:$IntegratedWebViewSmokeEngine";exit 0}else{Write-Error 'Integrated WebView smoke test failed or timed out.';exit 1}
}
if($DiscoverySmokeTest){
    $script:DiscoverySmokePassed=$false;$script:DiscoverySmokeDeadline=(Get-Date).AddSeconds(35);$script:DiscoverySmokeTimer=New-Object Windows.Threading.DispatcherTimer;$script:DiscoverySmokeTimer.Interval=[TimeSpan]::FromMilliseconds(250)
    $script:DiscoverySmokeTimer.Add_Tick({if(-not$script:DiscoveryState -and $script:DevicesGrid.ItemsSource){$script:DiscoverySmokePassed=@($script:DevicesGrid.ItemsSource).Count-gt0;$script:DiscoverySmokeTimer.Stop();$window.Close()}elseif((Get-Date)-gt$script:DiscoverySmokeDeadline){$script:DiscoverySmokeTimer.Stop();$window.Close()}})
    $window.Add_ContentRendered({Invoke-Discovery $false;$script:DiscoverySmokeTimer.Start()});[void]$window.ShowDialog();if($script:DiscoverySmokePassed){Write-Output 'DISCOVERY_SMOKE_OK';exit 0}else{Write-Error 'Discovery smoke test failed or timed out.';exit 1}
}
$window.Add_Closing({
    param($source,$evt)
    try{Remove-FieldAlias}catch{
        if([Corevia.FieldLanguage]::Show("Nu pot elimina adresa temporară: $($_.Exception.Message) Închizi oricum?",'Verifică adaptorul','YesNo','Warning','No') -ne 'Yes'){$evt.Cancel=$true;return}
    }
    foreach($edge in $script:Parked.Values){try{$edge.Dispose()}catch{}}
    $script:Parked.Clear()
    $script:PasswordBox.Clear()
    foreach($state in @($script:DetailState,$script:DiscoveryState,$script:ReconnectState)){
        if($state){$state.Timer.Stop();try{$null=$state.Worker.BeginStop($null,$null)}catch{}}
    }
})
$window.Add_ContentRendered({
    if($SafeMode){Set-Status 'Mod sigur · căutarea automată și consola web sunt oprite.'}
    else{Invoke-Discovery $false}
})
$window.Add_Closed({try{if(!$SafeMode){Save-CurrentWebSession;Save-CoreviaRuntimeState -WebSessions @($script:WebState.Sessions)|Out-Null};Remove-IntegratedBrowser}catch{}})
[void]$window.ShowDialog()
