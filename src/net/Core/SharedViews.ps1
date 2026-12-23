# Common WPF controls and styling; no cross-application navigation.
$script:ViewResources=@'
  <SolidColorBrush x:Key="Ink" Color="#07162D"/><SolidColorBrush x:Key="Muted" Color="#52708B"/><SolidColorBrush x:Key="Line" Color="#AFC9DB"/>
  <LinearGradientBrush x:Key="HeaderGradient" StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#04102A" Offset="0"/><GradientStop Color="#082B5C" Offset="0.58"/><GradientStop Color="#086B88" Offset="1"/></LinearGradientBrush>
  <DrawingBrush x:Key="FieldGridLight" TileMode="Tile" Viewport="0,0,32,32" ViewportUnits="Absolute"><DrawingBrush.Drawing><DrawingGroup><GeometryDrawing Brush="#EAF1F7"><GeometryDrawing.Geometry><RectangleGeometry Rect="0,0,32,32"/></GeometryDrawing.Geometry></GeometryDrawing><GeometryDrawing><GeometryDrawing.Pen><Pen Brush="#CFE2EE" Thickness="0.45"/></GeometryDrawing.Pen><GeometryDrawing.Geometry><GeometryGroup><LineGeometry StartPoint="0,0" EndPoint="32,0"/><LineGeometry StartPoint="0,0" EndPoint="0,32"/></GeometryGroup></GeometryDrawing.Geometry></GeometryDrawing></DrawingGroup></DrawingBrush.Drawing></DrawingBrush>
  <DrawingBrush x:Key="FieldGridDark" TileMode="Tile" Viewport="0,0,32,32" ViewportUnits="Absolute"><DrawingBrush.Drawing><DrawingGroup><GeometryDrawing Brush="#061223"><GeometryDrawing.Geometry><RectangleGeometry Rect="0,0,32,32"/></GeometryDrawing.Geometry></GeometryDrawing><GeometryDrawing><GeometryDrawing.Pen><Pen Brush="#10273B" Thickness="0.45"/></GeometryDrawing.Pen><GeometryDrawing.Geometry><GeometryGroup><LineGeometry StartPoint="0,0" EndPoint="32,0"/><LineGeometry StartPoint="0,0" EndPoint="0,32"/></GeometryGroup></GeometryDrawing.Geometry></GeometryDrawing></DrawingGroup></DrawingBrush.Drawing></DrawingBrush>
  <Style TargetType="Button"><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="15,9"/><Setter Property="Margin" Value="2,2,10,9"/><Setter Property="MinHeight" Value="38"/><Setter Property="Cursor" Value="Hand"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Background" Value="#153C56"/><Setter Property="Foreground" Value="#DBEEFC"/><Setter Property="BorderBrush" Value="#336383"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="ButtonChrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" SnapsToDevicePixels="True"><Grid><Border x:Name="PressShade" Background="#24001225" CornerRadius="5" Opacity="0" IsHitTestVisible="False"/><Border x:Name="TechLine" Height="2" Margin="6,0" CornerRadius="1" Background="#13B9F1" VerticalAlignment="Bottom" Opacity="0" IsHitTestVisible="False"/><Border x:Name="FocusRing" Margin="2" BorderThickness="1" BorderBrush="#F9C552" CornerRadius="4" Opacity="0" IsHitTestVisible="False"/><ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" RecognizesAccessKey="True"/></Grid></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="ButtonChrome" Property="BorderBrush" Value="#13B9F1"/><Setter TargetName="TechLine" Property="Opacity" Value="1"/></Trigger><Trigger Property="IsPressed" Value="True"><Setter TargetName="PressShade" Property="Opacity" Value="1"/><Setter TargetName="ButtonChrome" Property="BorderBrush" Value="#30DBC0"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="ButtonChrome" Property="BorderBrush" Value="#92651D"/><Setter TargetName="FocusRing" Property="Opacity" Value="1"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="ButtonChrome" Property="Opacity" Value="0.58"/><Setter Property="Cursor" Value="Arrow"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="Background" Value="#087FCA"/><Setter Property="Foreground" Value="White"/><Setter Property="BorderBrush" Value="#13B9F1"/><Setter Property="Padding" Value="20,11"/></Style>
  <Style x:Key="ModuleButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="MinHeight" Value="34"/><Setter Property="Padding" Value="8,6"/><Setter Property="Margin" Value="0"/><Setter Property="Background" Value="#071A35"/><Setter Property="Foreground" Value="#BFEAFF"/><Setter Property="BorderBrush" Value="#174A70"/></Style>
  <Style x:Key="HeaderToggle" TargetType="ToggleButton"><Setter Property="Foreground" Value="#DDF6FF"/><Setter Property="Background" Value="#071A35"/><Setter Property="BorderBrush" Value="#1689BC"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Padding" Value="11,7"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="FontFamily" Value="Cascadia Mono, Consolas"/><Setter Property="FontSize" Value="10"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToggleButton"><Border x:Name="HeaderToggleChrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="3"><ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="HeaderToggleChrome" Property="BorderBrush" Value="#13B9F1"/><Setter TargetName="HeaderToggleChrome" Property="Background" Value="#0B3154"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="HeaderToggleChrome" Property="Background" Value="#7A4A05"/><Setter TargetName="HeaderToggleChrome" Property="BorderBrush" Value="#F4B740"/><Setter Property="Foreground" Value="#FFF4C2"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="HeaderToggleChrome" Property="Opacity" Value="0.42"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style x:Key="HeaderIconButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}"><Setter Property="Width" Value="38"/><Setter Property="MinWidth" Value="38"/><Setter Property="Height" Value="34"/><Setter Property="MinHeight" Value="34"/><Setter Property="Padding" Value="5"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="FontSize" Value="17"/><Setter Property="Background" Value="#071A35"/><Setter Property="Foreground" Value="#DDF6FF"/><Setter Property="BorderBrush" Value="#1689BC"/></Style>
  <Style x:Key="NavButton" TargetType="Button"><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="13,9"/><Setter Property="Margin" Value="0,0,0,4"/><Setter Property="Cursor" Value="Hand"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Background" Value="#091C36"/><Setter Property="Foreground" Value="#CDEBFA"/><Setter Property="BorderBrush" Value="#153B5C"/><Setter Property="HorizontalContentAlignment" Value="Left"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="NavChrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="2" SnapsToDevicePixels="True"><Grid><Border x:Name="NavSignal" Width="3" HorizontalAlignment="Left" Background="#13B9F1" Opacity="0"/><ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center" RecognizesAccessKey="True"/></Grid></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="NavChrome" Property="Background" Value="#0C3155"/><Setter TargetName="NavChrome" Property="BorderBrush" Value="#13B9F1"/><Setter TargetName="NavSignal" Property="Opacity" Value="1"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger><Trigger Property="IsPressed" Value="True"><Setter TargetName="NavChrome" Property="Background" Value="#087FCA"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="NavChrome" Property="BorderBrush" Value="#13B9F1"/><Setter TargetName="NavSignal" Property="Opacity" Value="1"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.38"/><Setter Property="Cursor" Value="Arrow"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="TabItem"><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Foreground" Value="#DBEEFC"/><Setter Property="Background" Value="#15344D"/><Setter Property="BorderBrush" Value="#336383"/><Setter Property="Padding" Value="14,9"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem"><Border x:Name="TabChrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1,1,1,0" CornerRadius="3,3,0,0" SnapsToDevicePixels="True"><ContentPresenter ContentSource="Header" Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsSelected" Value="True"><Setter TargetName="TabChrome" Property="Background" Value="#10263B"/><Setter TargetName="TabChrome" Property="BorderBrush" Value="#13B9F1"/><Setter Property="Foreground" Value="#DBEEFC"/></Trigger><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="TabChrome" Property="Background" Value="#195575"/><Setter TargetName="TabChrome" Property="BorderBrush" Value="#1689BC"/><Setter Property="Foreground" Value="#DBEEFC"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="TabChrome" Property="Opacity" Value="0.42"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style x:Key="DarkTabItem" TargetType="TabItem"><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Foreground" Value="#CDEBFA"/><Setter Property="Background" Value="#0B1728"/><Setter Property="BorderBrush" Value="#1F4E70"/><Setter Property="Padding" Value="14,9"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem"><Border x:Name="TabChrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1,1,1,0" CornerRadius="3,3,0,0" SnapsToDevicePixels="True"><ContentPresenter ContentSource="Header" Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsSelected" Value="True"><Setter TargetName="TabChrome" Property="Background" Value="#0A315E"/><Setter TargetName="TabChrome" Property="BorderBrush" Value="#13B9F1"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="TabChrome" Property="Background" Value="#0E2944"/><Setter TargetName="TabChrome" Property="BorderBrush" Value="#1689BC"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter TargetName="TabChrome" Property="Opacity" Value="0.42"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  <Style x:Key="HiddenMainTabItem" TargetType="TabItem"><Setter Property="Visibility" Value="Collapsed"/></Style>
  <Style TargetType="DataGrid"><Setter Property="Background" Value="#10263B"/><Setter Property="Foreground" Value="#DBEEFC"/><Setter Property="BorderBrush" Value="#336383"/><Setter Property="BorderThickness" Value="1"/><Setter Property="GridLinesVisibility" Value="Horizontal"/><Setter Property="HorizontalGridLinesBrush" Value="#336383"/><Setter Property="HeadersVisibility" Value="Column"/><Setter Property="RowHeaderWidth" Value="0"/><Setter Property="CanUserAddRows" Value="False"/><Setter Property="IsReadOnly" Value="True"/><Setter Property="AutoGenerateColumns" Value="False"/><Setter Property="AlternatingRowBackground" Value="#15344D"/><Setter Property="RowBackground" Value="#10263B"/><Setter Property="RowHeight" Value="29"/><Setter Property="SelectionUnit" Value="FullRow"/></Style>
  <Style TargetType="DataGridColumnHeader"><Setter Property="Background" Value="#0A315E"/><Setter Property="Foreground" Value="#EAF8FF"/><Setter Property="BorderBrush" Value="#1689BC"/><Setter Property="BorderThickness" Value="0,0,1,2"/><Setter Property="Padding" Value="8,7"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style x:Key="FindingText" TargetType="TextBlock"><Setter Property="Margin" Value="7,0"/><Setter Property="VerticalAlignment" Value="Center"/><Setter Property="TextTrimming" Value="CharacterEllipsis"/><Setter Property="ToolTip" Value="{Binding Text, RelativeSource={RelativeSource Self}}"/></Style>
  <Style TargetType="DataGridCell"><Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="4,2"/><Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="#BCEEFF"/><Setter Property="Foreground" Value="#041D3A"/></Trigger></Style.Triggers></Style>
  <Style x:Key="FindingRowStyle" TargetType="DataGridRow"><Style.Triggers><DataTrigger Binding="{Binding Severitate}" Value="Critic"><Setter Property="Background" Value="#FEE2E2"/><Setter Property="Foreground" Value="#7F1D1D"/></DataTrigger><DataTrigger Binding="{Binding Severitate}" Value="Avertizare"><Setter Property="Background" Value="#FEF3C7"/><Setter Property="Foreground" Value="#713F12"/></DataTrigger><DataTrigger Binding="{Binding Severitate}" Value="Informare"><Setter Property="Background" Value="#E0F2FE"/><Setter Property="Foreground" Value="#0C4A6E"/></DataTrigger><DataTrigger Binding="{Binding Severitate}" Value="OK"><Setter Property="Background" Value="#DCFCE7"/><Setter Property="Foreground" Value="#14532D"/></DataTrigger></Style.Triggers></Style>
  <Style x:Key="ChangeRowStyle" TargetType="DataGridRow"><Style.Triggers><DataTrigger Binding="{Binding Impact}" Value="Negativ"><Setter Property="Background" Value="#FEE2E2"/><Setter Property="Foreground" Value="#7F1D1D"/></DataTrigger><DataTrigger Binding="{Binding Impact}" Value="Pozitiv"><Setter Property="Background" Value="#DCFCE7"/><Setter Property="Foreground" Value="#14532D"/></DataTrigger></Style.Triggers></Style>
  <Style x:Key="AppUpdateRowStyle" TargetType="DataGridRow"><Setter Property="Background" Value="#FEF3C7"/><Setter Property="Foreground" Value="#713F12"/><Style.Triggers><DataTrigger Binding="{Binding Stare}" Value="Eroare"><Setter Property="Background" Value="#FEE2E2"/><Setter Property="Foreground" Value="#7F1D1D"/></DataTrigger><DataTrigger Binding="{Binding Stare}" Value="Critic"><Setter Property="Background" Value="#FEE2E2"/><Setter Property="Foreground" Value="#7F1D1D"/></DataTrigger><DataTrigger Binding="{Binding Stare}" Value="Actualizată"><Setter Property="Background" Value="#DCFCE7"/><Setter Property="Foreground" Value="#14532D"/></DataTrigger><DataTrigger Binding="{Binding Stare}" Value="OK"><Setter Property="Background" Value="#DCFCE7"/><Setter Property="Foreground" Value="#14532D"/></DataTrigger></Style.Triggers></Style>
  <Style x:Key="Card" TargetType="Border"><Setter Property="Background" Value="#10263B"/><Setter Property="BorderBrush" Value="#336383"/><Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="4"/><Setter Property="Padding" Value="16"/><Setter Property="Margin" Value="0,0,12,0"/></Style>
  <Style TargetType="TextBox"><Setter Property="Padding" Value="8"/><Setter Property="Background" Value="#10263B"/><Setter Property="Foreground" Value="#DBEEFC"/><Setter Property="BorderBrush" Value="#336383"/><Setter Property="Margin" Value="0,4,14,10"/></Style>
  <Style TargetType="ComboBox"><Setter Property="Padding" Value="7"/><Setter Property="Background" Value="#F9FCFE"/><Setter Property="Foreground" Value="#07162D"/><Setter Property="BorderBrush" Value="#91B8CE"/><Setter Property="Margin" Value="0,4,14,10"/></Style>
  <Style TargetType="ProgressBar"><Setter Property="Height" Value="7"/><Setter Property="Foreground" Value="#13B9F1"/><Setter Property="Background" Value="#102A48"/><Setter Property="BorderBrush" Value="#21638B"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar"><Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="1"><Grid x:Name="PART_Track"><Rectangle x:Name="PART_Indicator" HorizontalAlignment="Left"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#078ACB" Offset="0"/><GradientStop Color="#13B9F1" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle></Grid></Border></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="ScrollBar"><Setter Property="Opacity" Value="0.16"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid Background="Transparent"><Track Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Margin="2" CornerRadius="3" Background="#538DAC"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid><ControlTemplate.Triggers><Trigger Property="Orientation" Value="Horizontal"><Setter TargetName="PART_Track" Property="IsDirectionReversed" Value="False"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter><Style.Triggers><Trigger Property="Orientation" Value="Vertical"><Setter Property="Width" Value="11"/></Trigger><Trigger Property="Orientation" Value="Horizontal"><Setter Property="Height" Value="12"/></Trigger><Trigger Property="IsMouseOver" Value="True"><Setter Property="Opacity" Value="0.84"/></Trigger></Style.Triggers></Style>
'@
function C([string]$n){return $script:Window.FindName($n)}
$script:BrushCache=@{}
function Brush([string]$hex){
    if(-not $script:BrushCache.ContainsKey($hex)){
        $paint=[Windows.Media.SolidColorBrush]::new([Windows.Media.ColorConverter]::ConvertFromString($hex))
        $paint.Freeze()
        $script:BrushCache[$hex]=$paint
    }
    return $script:BrushCache[$hex]
}

function Set-PCMDialogButtonStyle {
    param([Windows.Controls.Button]$Button,[int]$MinWidth=112,[string]$Margin='0,0,10,0')
    if(-not $Button){return}
    $style=$script:Window.TryFindResource([Windows.Controls.Button])
    if($style){$Button.Style=$style}
    $Button.MinWidth=$MinWidth;$Button.MinHeight=40;$Button.Margin=$Margin
}

function Get-PCMLogoImageSource {
    $logoPath=Join-Path $script:ToolRoot 'logoalbmic.png'
    if(-not(Test-Path -LiteralPath $logoPath -PathType Leaf)){return $null}
    try{
        $bitmap=New-Object Windows.Media.Imaging.BitmapImage
        $bitmap.BeginInit();$bitmap.CacheOption=[Windows.Media.Imaging.BitmapCacheOption]::OnLoad;$bitmap.CreateOptions=[Windows.Media.Imaging.BitmapCreateOptions]::IgnoreImageCache;$bitmap.DecodePixelWidth=256;$bitmap.UriSource=New-Object Uri($logoPath);$bitmap.EndInit();$bitmap.Freeze()
        return $bitmap
    }catch{return $null}
}
function New-PCMTriageTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Triere rapidă'
    $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $hero=New-Object Windows.Controls.Border;$hero.Background=Brush '#1E3A8A';$hero.CornerRadius=12;$hero.Padding=18;$hero.Margin='0,0,0,12';$heroStack=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text='Diagnostic ghidat după simptom';$title.Foreground=Brush '#FFFFFF';$title.FontSize=21;$title.FontWeight='Bold';$hint=New-Object Windows.Controls.TextBlock;$hint.Text='Alege problema observată. Toolkit-ul construiește dovezi, corelează evenimentele și propune ordinea verificărilor și a remedierilor.';$hint.Foreground=Brush '#DBEAFE';$hint.Margin='0,5,0,0';$hint.TextWrapping='Wrap';$heroStack.Children.Add($title)|Out-Null;$heroStack.Children.Add($hint)|Out-Null;$hero.Child=$heroStack;$root.Children.Add($hero)|Out-Null
    $controlsCard=New-Object Windows.Controls.Border;$controlsCard.Style=$script:Window.FindResource('Card');$controlsCard.Margin='0,0,0,12';[Windows.Controls.Grid]::SetRow($controlsCard,1);$controls=New-Object Windows.Controls.WrapPanel
    $profile=New-Object Windows.Controls.ComboBox;$profile.Width=285;$profile.DisplayMemberPath='Nume';$profile.ToolTip='Profilul de incident care determină verificările executate'
    $target=New-Object Windows.Controls.TextBox;$target.Width=190;$target.Text='1.1.1.1';$target.ToolTip='Țintă opțională pentru incidentele de rețea'
    $duration=New-Object Windows.Controls.ComboBox;$duration.Width=120;foreach($item in @('30 sec','60 sec','180 sec','300 sec')){$duration.Items.Add($item)|Out-Null};$duration.SelectedIndex=1
    $run=New-Object Windows.Controls.Button;$run.Content='▶ Rulează trierea';$run.Tag='Triage:Run';$run.Background=Brush '#2563EB';$run.Foreground=Brush '#FFFFFF';$run.BorderBrush=Brush '#2563EB'
    foreach($control in @($profile,$target,$duration,$run)){$controls.Children.Add($control)|Out-Null};$controlsStack=New-Object Windows.Controls.StackPanel;$controlsStack.Children.Add($controls)|Out-Null;$printQuick=New-Object Windows.Controls.WrapPanel;$printQuick.Visibility='Collapsed';$printQuick.Margin='0,6,0,0';$printHint=New-Object Windows.Controls.TextBlock;$printHint.Text='REMEDIERE RAPIDĂ // Rulează întâi trierea. Restartul Spooler nu șterge joburile; golirea cozii le elimină și cere confirmare separată.';$printHint.TextWrapping='Wrap';$printHint.Foreground=Brush '#9A3412';$printHint.VerticalAlignment='Center';$printHint.Margin='0,0,12,8';$restartPrint=New-Object Windows.Controls.Button;$restartPrint.Content='↻ Restartează Spooler';$restartPrint.Tag='FieldFix:Print:RestartSpooler';$clearPrint=New-Object Windows.Controls.Button;$clearPrint.Content='✕ Golește coada blocată';$clearPrint.Tag='FieldFix:Print:ClearQueue';$clearPrint.Background=Brush '#FEE2E2';$clearPrint.Foreground=Brush '#991B1B';foreach($control in @($printHint,$restartPrint,$clearPrint)){$printQuick.Children.Add($control)|Out-Null};if($script:ActiveModule -ne 'Network'){$controlsStack.Children.Add($printQuick)|Out-Null};$controlsCard.Child=$controlsStack;$root.Children.Add($controlsCard)|Out-Null
    $content=New-Object Windows.Controls.Grid;$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='1.15*'}));$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='12'}));$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));[Windows.Controls.Grid]::SetRow($content,2)
    $findingCard=New-Object Windows.Controls.Border;$findingCard.Style=$script:Window.FindResource('Card');$findingCard.Margin='0';$findingStack=New-Object Windows.Controls.StackPanel;$status=New-Object Windows.Controls.TextBlock;$status.Text='Alege un profil și pornește trierea.';$status.FontSize=15;$status.FontWeight='SemiBold';$status.TextWrapping='Wrap';$status.Margin='0,0,0,10';$findingGrid=New-Object Windows.Controls.DataGrid;$findingGrid.Tag='FindingGrid';$findingGrid.AutoGenerateColumns=$false;$findingGrid.IsReadOnly=$true;$findingGrid.RowStyle=$script:Window.FindResource('FindingRowStyle');foreach($info in @(@('Severitate','Severitate','90'),@('Constatare','Constatare','*'),@('Detalii','Detalii','1.4*'),@('Recomandare','Recomandare','1.2*'))){$col=New-Object Windows.Controls.DataGridTextColumn;$col.Header=$info[0];$col.Binding=New-Object Windows.Data.Binding($info[1]);$col.Width=$info[2];$findingGrid.Columns.Add($col)|Out-Null};$findingStack.Children.Add($status)|Out-Null;$findingStack.Children.Add($findingGrid)|Out-Null;$findingCard.Child=$findingStack;$content.Children.Add($findingCard)|Out-Null
    $evidenceCard=New-Object Windows.Controls.Border;$evidenceCard.Style=$script:Window.FindResource('Card');$evidenceCard.Margin='0';[Windows.Controls.Grid]::SetColumn($evidenceCard,2);$evidenceTabs=New-Object Windows.Controls.TabControl;$evidenceTab=New-Object Windows.Controls.TabItem;$evidenceTab.Header='Dovezi';$evidenceGrid=New-Object Windows.Controls.DataGrid;$evidenceGrid.AutoGenerateColumns=$false;$evidenceGrid.IsReadOnly=$true;foreach($info in @(@('Semnal','Semnal','*'),@('Stare','Stare','90'),@('Valoare','Valoare','120'),@('Sursă','Sursă','120'))){$col=New-Object Windows.Controls.DataGridTextColumn;$col.Header=$info[0];$col.Binding=New-Object Windows.Data.Binding($info[1]);$col.Width=$info[2];$evidenceGrid.Columns.Add($col)|Out-Null};$evidenceTab.Content=$evidenceGrid;$timelineTab=New-Object Windows.Controls.TabItem;$timelineTab.Header='Timeline';$timelineGrid=New-Object Windows.Controls.DataGrid;$timelineGrid.AutoGenerateColumns=$true;$timelineGrid.IsReadOnly=$true;$timelineTab.Content=$timelineGrid;$planTab=New-Object Windows.Controls.TabItem;$planTab.Header='Plan';$planGrid=New-Object Windows.Controls.DataGrid;$planGrid.AutoGenerateColumns=$true;$planGrid.IsReadOnly=$true;$planTab.Content=$planGrid;foreach($page in @($evidenceTab,$timelineTab,$planTab)){$evidenceTabs.Items.Add($page)|Out-Null};$evidenceCard.Child=$evidenceTabs;$content.Children.Add($evidenceCard)|Out-Null;$root.Children.Add($content)|Out-Null
    Register-PCMAdaptivePanels $content $evidenceCard
    $tab.Content=$root;(C 'MainTabs').Items.Add($tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Profile=$profile;Target=$target;Duration=$duration;RunButton=$run;Status=$status;FindingsGrid=$findingGrid;EvidenceGrid=$evidenceGrid;TimelineGrid=$timelineGrid;PlanGrid=$planGrid;PrintQuickPanel=$printQuick;PrintRestartButton=$restartPrint;PrintClearButton=$clearPrint}
}
function New-PCMGuideTab {
    param([ValidateSet('PC','Network')][string]$Module,[string]$Header)
    $entries=@(Get-PCMUserGuide|Where-Object Modul -eq $Module);$tab=New-Object Windows.Controls.TabItem;$tab.Header=$Header
    $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $toolbar=New-Object Windows.Controls.Border;$toolbar.Background=Brush '#EFF6FF';$toolbar.BorderBrush=Brush '#BFDBFE';$toolbar.BorderThickness=1;$toolbar.CornerRadius=10;$toolbar.Padding=12;$toolbar.Margin='0,0,0,12';$toolPanel=New-Object Windows.Controls.WrapPanel
    $search=New-Object Windows.Controls.TextBox;$search.Width=290;$search.ToolTip='Caută după funcție, categorie sau descriere';$search.Text=''
    $category=New-Object Windows.Controls.ComboBox;$category.Width=190;$category.Items.Add('Toate categoriile')|Out-Null;foreach($name in @($entries.Categorie|Sort-Object -Unique)){$category.Items.Add($name)|Out-Null};$category.SelectedIndex=0
    $counter=New-Object Windows.Controls.TextBlock;$counter.VerticalAlignment='Center';$counter.Foreground=Brush '#475569';$counter.Margin='4,0,0,8';foreach($control in @($search,$category,$counter)){$toolPanel.Children.Add($control)|Out-Null};$toolbar.Child=$toolPanel;$root.Children.Add($toolbar)|Out-Null
    $content=New-Object Windows.Controls.Grid;$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='0.9*'}));$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='12'}));$content.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='1.25*'}));[Windows.Controls.Grid]::SetRow($content,1)
    $listCard=New-Object Windows.Controls.Border;$listCard.Style=$script:Window.FindResource('Card');$listCard.Margin='0';$listGrid=New-Object Windows.Controls.Grid;$listGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$listGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$listTitle=New-Object Windows.Controls.TextBlock;$listTitle.Text="Funcțiile modulului $Header";$listTitle.FontSize=17;$listTitle.FontWeight='Bold';$listTitle.Margin='0,0,0,10';$guideList=New-Object Windows.Controls.DataGrid;$guideList.AutoGenerateColumns=$false;$guideList.IsReadOnly=$true;$guideList.SelectionMode='Single';[Windows.Controls.Grid]::SetRow($guideList,1)
    foreach($columnInfo in @(@('Funcție','Funcție','1.2*'),@('Categorie','Categorie','*'),@('Ediție','Ediție','105'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$columnInfo[0];$column.Binding=New-Object Windows.Data.Binding($columnInfo[1]);$column.Width=$columnInfo[2];$guideList.Columns.Add($column)|Out-Null};$listGrid.Children.Add($listTitle)|Out-Null;$listGrid.Children.Add($guideList)|Out-Null;$listCard.Child=$listGrid;$content.Children.Add($listCard)|Out-Null
    $detailCard=New-Object Windows.Controls.Border;$detailCard.Style=$script:Window.FindResource('Card');$detailCard.Margin='0';[Windows.Controls.Grid]::SetColumn($detailCard,2);$detailScroll=New-Object Windows.Controls.ScrollViewer;$detailScroll.VerticalScrollBarVisibility='Hidden';$detailStack=New-Object Windows.Controls.StackPanel
    $detailTitle=New-Object Windows.Controls.TextBlock;$detailTitle.Text='Selectează o funcție';$detailTitle.FontSize=22;$detailTitle.FontWeight='Bold';$detailTitle.TextWrapping='Wrap';$badges=New-Object Windows.Controls.TextBlock;$badges.Foreground=Brush '#1D4ED8';$badges.FontWeight='SemiBold';$badges.Margin='0,7,0,16'
    $addGuideSection={param([string]$Caption)$sectionLabel=New-Object Windows.Controls.TextBlock;$sectionLabel.Text=$Caption;$sectionLabel.FontSize=11;$sectionLabel.FontWeight='Bold';$sectionLabel.Foreground=Brush '#64748B';$sectionLabel.Margin='0,10,0,5';$value=New-Object Windows.Controls.TextBlock;$value.TextWrapping='Wrap';$value.FontSize=14;$value.LineHeight=21;$detailStack.Children.Add($sectionLabel)|Out-Null;$detailStack.Children.Add($value)|Out-Null;return $value}
    $detailStack.Children.Add($detailTitle)|Out-Null;$detailStack.Children.Add($badges)|Out-Null;$what=& $addGuideSection 'CE FACE';$how=& $addGuideSection 'CUM SE FOLOSEȘTE';$result=& $addGuideSection 'CE REZULTAT OBȚII';$notes=& $addGuideSection 'OBSERVAȚII ȘI LIMITE';$detailScroll.Content=$detailStack;$detailCard.Child=$detailScroll;$content.Children.Add($detailCard)|Out-Null;$root.Children.Add($content)|Out-Null;$tab.Content=$root;(C 'MainTabs').Items.Add($tab)|Out-Null
    Register-PCMAdaptivePanels $content $detailCard
    $showDetail={param($sender,$eventArgs)$entry=$guideList.SelectedItem;if(-not $entry){return};$detailTitle.Text=[string]$entry.Funcție;$badges.Text="$($entry.Categorie)  •  $($entry.Ediție)  •  risc: $($entry.Risc)";$what.Text=[string]$entry.CeFace;$how.Text=[string]$entry.CumSeFolosește;$result.Text=[string]$entry.Rezultat;$notes.Text=if($entry.Observații){[string]$entry.Observații}else{'—'}}.GetNewClosure()
    $applyFilter={param($sender,$eventArgs)$needle=[Management.Automation.WildcardPattern]::Escape([string]$search.Text);$selected=[string]$category.SelectedItem;$filtered=@($entries|Where-Object{($selected -eq 'Toate categoriile' -or $_.Categorie -eq $selected) -and (-not $needle -or $_.Funcție -like "*$needle*" -or $_.Categorie -like "*$needle*" -or $_.CeFace -like "*$needle*")});$guideList.ItemsSource=$filtered;$counter.Text="$($filtered.Count) funcții";if($filtered.Count){$guideList.SelectedIndex=0}}.GetNewClosure()
    $guideList.Add_SelectionChanged($showDetail);$search.Add_TextChanged($applyFilter);$category.Add_SelectionChanged($applyFilter);& $applyFilter $null $null
    return [pscustomobject]@{Tab=$tab;Entries=$entries;List=$guideList;Search=$search;Category=$category;Counter=$counter}
}

function Show-PCMConfirmDialog {
    param([string]$Title,[string]$Message,[string]$ConfirmText='Continuă',[string]$Accent='#B45309')
    $dark=[bool]$script:DarkTheme;$surface=if($dark){'#0F172A'}else{'#F3F6FB'};$footerColor=if($dark){'#172033'}else{'#FFFFFF'};$textColor=if($dark){'#F8FAFC'}else{'#172033'};$lineColor=if($dark){'#475569'}else{'#DCE4F0'}
    $dialog=New-Object Windows.Window;$dialog.Title='Corevia PC Toolkit';$dialog.Owner=$script:Window;$dialog.Width=590;$dialog.Height=330;$dialog.WindowStartupLocation='CenterOwner';$dialog.ResizeMode='NoResize';$dialog.Background=Brush $surface;$dialog.Tag=$false
    $grid=New-Object Windows.Controls.Grid;$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='72'}));$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='70'}))
    $head=New-Object Windows.Controls.Border;$head.Background=Brush $Accent;$head.Padding='22,0';$headText=New-Object Windows.Controls.TextBlock;$headText.Text=$Title;$headText.Foreground=Brush '#FFFFFF';$headText.FontSize=20;$headText.FontWeight='Bold';$headText.VerticalAlignment='Center';$head.Child=$headText;$grid.Children.Add($head)|Out-Null
    $messageBlock=New-Object Windows.Controls.TextBlock;$messageBlock.Text=$Message;$messageBlock.TextWrapping='Wrap';$messageBlock.FontSize=14;$messageBlock.Margin=22;$messageBlock.Foreground=Brush $textColor;[Windows.Controls.Grid]::SetRow($messageBlock,1);$grid.Children.Add($messageBlock)|Out-Null
    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $footerColor;$footer.BorderBrush=Brush $lineColor;$footer.BorderThickness='0,1,0,0';[Windows.Controls.Grid]::SetRow($footer,2)
    $buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.HorizontalAlignment='Right';$buttons.VerticalAlignment='Center';$buttons.Margin='0,0,20,0'
    $no=New-Object Windows.Controls.Button;$no.Content='Anulează';Set-PCMDialogButtonStyle $no 112 '0,0,12,0';$no.Background=Brush $(if($dark){'#1E293B'}else{'#FFFFFF'});$no.Foreground=Brush $textColor;$no.BorderBrush=Brush $lineColor
    $yes=New-Object Windows.Controls.Button;$yes.Content=$ConfirmText;Set-PCMDialogButtonStyle $yes 150 '0';$yes.Background=Brush $Accent;$yes.Foreground=Brush '#FFFFFF';$yes.BorderBrush=Brush $Accent
    $no.Add_Click({$dialog.Close()});$yes.Add_Click({$dialog.Tag=$true;$dialog.Close()});$buttons.Children.Add($no)|Out-Null;$buttons.Children.Add($yes)|Out-Null;$footer.Child=$buttons;$grid.Children.Add($footer)|Out-Null;$dialog.Content=$grid;Set-PCMWindowBounds $dialog -Dialog;$null=$dialog.ShowDialog();return [bool]$dialog.Tag
}
function Get-PCMFindingDetailText {
    param($Finding)
    if(-not $Finding){return ''}
    $severity=if([string]::IsNullOrWhiteSpace([string]$Finding.Severitate)){'Nespecificată'}else{[string]$Finding.Severitate}
    $category=if([string]::IsNullOrWhiteSpace([string]$Finding.Categorie)){'General'}else{[string]$Finding.Categorie}
    $title=if([string]::IsNullOrWhiteSpace([string]$Finding.Constatare)){'Constatare fără titlu'}else{[string]$Finding.Constatare}
    $details=if([string]::IsNullOrWhiteSpace([string]$Finding.Detalii)){'Nu au fost furnizate detalii suplimentare.'}else{[string]$Finding.Detalii}
    $recommendation=if([string]::IsNullOrWhiteSpace([string]$Finding.Recomandare)){'Nu există o recomandare automată; investighează manual.'}else{[string]$Finding.Recomandare}
    $actionId=[string]$Finding.ActionId;$actionText='Nu există o acțiune automată asociată.'
    if($actionId){
        $definition=$script:ActionMap[$actionId]
        if($definition){
            $changeType=if($definition.PSObject.Properties['Changes'] -and [bool]$definition.Changes){'poate modifica sistemul'}else{'doar citire / lansare controlată'}
            $duration=if($definition.PSObject.Properties['Duration'] -and $definition.Duration){" • durată estimată: $($definition.Duration)"}else{''}
            $command=if($definition.PSObject.Properties['Command'] -and $definition.Command){"`r`nComandă / motor: $($definition.Command)"}else{''}
            $actionText="$($definition.Title) [$actionId] • risc $($definition.Risk) • $changeType$duration$command"
        }else{$actionText="Acțiune sugerată: $actionId (nu este disponibilă în această ediție)."}
    }
    $context=if(Get-Command Get-PCMReportFindingContext -ErrorAction SilentlyContinue){Get-PCMReportFindingContext $Finding}else{[pscustomobject]@{Semnificație='Constatare tehnică ce trebuie corelată cu dovezile disponibile.';Impact='Impactul depinde de contextul stației și de repetabilitatea simptomului.'}}
    return "CONSTATARE: $title`r`nSEVERITATE: $severity`r`nCATEGORIE: $category`r`n`r`nCE S-A GĂSIT EXACT:`r`n$details`r`n`r`nCE ÎNSEAMNĂ:`r`n$($context.Semnificație)`r`n`r`nIMPACT POSIBIL:`r`n$($context.Impact)`r`n`r`nVERIFICARE / REMEDIERE:`r`n$recommendation`r`n`r`nACȚIUNE ASOCIATĂ:`r`n$actionText"
}

function Show-PCMFindingDetails {
    param($Finding)
    if(-not $Finding){return}
    $severity=if([string]::IsNullOrWhiteSpace([string]$Finding.Severitate)){'Informare'}else{[string]$Finding.Severitate}
    $category=if([string]::IsNullOrWhiteSpace([string]$Finding.Categorie)){'General'}else{[string]$Finding.Categorie}
    $title=if([string]::IsNullOrWhiteSpace([string]$Finding.Constatare)){'Constatare fără titlu'}else{[string]$Finding.Constatare}
    $details=if([string]::IsNullOrWhiteSpace([string]$Finding.Detalii)){'Nu au fost furnizate detalii suplimentare.'}else{[string]$Finding.Detalii}
    $recommendation=if([string]::IsNullOrWhiteSpace([string]$Finding.Recomandare)){'Nu există o recomandare automată; investighează manual.'}else{[string]$Finding.Recomandare}
    $context=if(Get-Command Get-PCMReportFindingContext -ErrorAction SilentlyContinue){Get-PCMReportFindingContext $Finding}else{[pscustomobject]@{Semnificație='Constatare tehnică ce trebuie corelată cu dovezile disponibile.';Impact='Impactul depinde de contextul stației și de repetabilitatea simptomului.'}}
    $actionId=[string]$Finding.ActionId;$definition=if($actionId){$script:ActionMap[$actionId]}else{$null}
    $accent=switch($severity){'Critic'{'#B91C1C'}'Avertizare'{'#B45309'}'OK'{'#15803D'}default{'#0369A1'}}
    $dark=[bool]$script:DarkTheme;$windowBackground=if($dark){'#0F172A'}else{'#F3F6FB'};$cardBackground=if($dark){'#172033'}else{'#FFFFFF'};$foreground=if($dark){'#F8FAFC'}else{'#172033'};$muted=if($dark){'#CBD5E1'}else{'#64748B'};$line=if($dark){'#475569'}else{'#DCE4F0'}

    $dialog=New-Object Windows.Window;$dialog.Title='Corevia PC Toolkit • Detalii constatare';$dialog.Owner=$script:Window;$dialog.Width=790;$dialog.Height=680;$dialog.MinWidth=680;$dialog.MinHeight=560;$dialog.WindowStartupLocation='CenterOwner';$dialog.ResizeMode='CanResizeWithGrip';$dialog.Background=Brush $windowBackground;$dialog.Foreground=Brush $foreground;$dialog.Tag='';$dialog.Opacity=0
    $root=New-Object Windows.Controls.Grid;$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='92'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='76'}))
    $header=New-Object Windows.Controls.Border;$header.Background=Brush $accent;$header.Padding='20,0';$headerGrid=New-Object Windows.Controls.Grid;$headerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$headerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}))
    if($script:LogoImageSource){$logoPanel=New-Object Windows.Controls.Border;$logoPanel.Width=58;$logoPanel.Height=58;$logoPanel.Background=Brush '#FFFFFF';$logoPanel.BorderBrush=Brush '#D7E5FF';$logoPanel.BorderThickness=1;$logoPanel.CornerRadius=9;$logoPanel.Padding=3;$logoPanel.Margin='0,0,15,0';$logoPanel.VerticalAlignment='Center';$logo=New-Object Windows.Controls.Image;$logo.Source=$script:LogoImageSource;$logo.Stretch='Uniform';$logoPanel.Child=$logo;$headerGrid.Children.Add($logoPanel)|Out-Null}
    $headerStack=New-Object Windows.Controls.StackPanel;$headerStack.VerticalAlignment='Center';$headerTitle=New-Object Windows.Controls.TextBlock;$headerTitle.Text=$title;$headerTitle.Foreground=Brush '#FFFFFF';$headerTitle.FontSize=21;$headerTitle.FontWeight='Bold';$headerTitle.TextTrimming='CharacterEllipsis';$headerMeta=New-Object Windows.Controls.TextBlock;$headerMeta.Text="$severity • $category";$headerMeta.Foreground=Brush '#F8FAFC';$headerMeta.FontSize=12;$headerMeta.Margin='0,5,0,0';$headerStack.Children.Add($headerTitle)|Out-Null;$headerStack.Children.Add($headerMeta)|Out-Null;[Windows.Controls.Grid]::SetColumn($headerStack,1);$headerGrid.Children.Add($headerStack)|Out-Null;$header.Child=$headerGrid;$root.Children.Add($header)|Out-Null

    $scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Hidden';$scroll.HorizontalScrollBarVisibility='Disabled';$scroll.PanningMode='VerticalOnly';$scroll.Margin=20;[Windows.Controls.Grid]::SetRow($scroll,1);$content=New-Object Windows.Controls.StackPanel
    $intro=New-Object Windows.Controls.TextBlock;$intro.Text='Rezultatul de mai jos provine din ultimul audit aflat în memorie.';$intro.Foreground=Brush $muted;$intro.TextWrapping='Wrap';$intro.Margin='2,0,0,12';$content.Children.Add($intro)|Out-Null
    $addField={param([string]$Label,[string]$Value,[string]$Color)
        $card=New-Object Windows.Controls.Border;$card.Background=Brush $cardBackground;$card.BorderBrush=Brush $line;$card.BorderThickness=1;$card.CornerRadius=9;$card.Padding=15;$card.Margin='0,0,0,12'
        $stack=New-Object Windows.Controls.StackPanel;$labelBlock=New-Object Windows.Controls.TextBlock;$labelBlock.Text=$Label;$labelBlock.Foreground=Brush $Color;$labelBlock.FontWeight='Bold';$labelBlock.FontSize=11;$labelBlock.Margin='0,0,0,7';$valueBlock=New-Object Windows.Controls.TextBlock;$valueBlock.Text=$Value;$valueBlock.Foreground=Brush $foreground;$valueBlock.TextWrapping='Wrap';$valueBlock.FontSize=14;$valueBlock.LineHeight=21;$stack.Children.Add($labelBlock)|Out-Null;$stack.Children.Add($valueBlock)|Out-Null;$card.Child=$stack;$content.Children.Add($card)|Out-Null
    }
    & $addField 'CE S-A GĂSIT EXACT' $details $(if($dark){'#93C5FD'}else{'#1D4ED8'})
    & $addField 'CE ÎNSEAMNĂ' ([string]$context.Semnificație) $(if($dark){'#A9E7FF'}else{'#0369A1'})
    & $addField 'IMPACT POSIBIL' ([string]$context.Impact) $(if($dark){'#FCD34D'}else{'#B45309'})
    & $addField 'VERIFICARE / REMEDIERE' $recommendation $(if($dark){'#86EFAC'}else{'#0F766E'})
    if($definition){
        $changeType=if($definition.PSObject.Properties['Changes'] -and [bool]$definition.Changes){'Poate modifica sistemul'}else{'Doar citire / lansare controlată'}
        $duration=if($definition.PSObject.Properties['Duration'] -and $definition.Duration){"`r`nDurată estimată: $($definition.Duration)"}else{''};$command=if($definition.PSObject.Properties['Command'] -and $definition.Command){"`r`nComandă / motor: $($definition.Command)"}else{''}
        $actionDetails="$($definition.Title)`r`nID: $actionId • Risc: $($definition.Risk) • $changeType$duration$command"
    }elseif($actionId){$actionDetails="Acțiunea $actionId nu este disponibilă în ediția $($script:Edition.ToUpperInvariant())."}else{$actionDetails='Nu există o acțiune automată asociată. Urmează recomandarea și investighează manual.'}
    & $addField 'ACȚIUNE ASOCIATĂ' $actionDetails $(if($dark){'#FCD34D'}else{'#B45309'})
    $scroll.Content=$content;$root.Children.Add($scroll)|Out-Null

    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $cardBackground;$footer.BorderBrush=Brush $line;$footer.BorderThickness='0,1,0,0';[Windows.Controls.Grid]::SetRow($footer,2);$buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.HorizontalAlignment='Right';$buttons.VerticalAlignment='Center';$buttons.Margin='0,0,18,0'
    $copy=New-Object Windows.Controls.Button;$copy.Content='Copiază detaliile';Set-PCMDialogButtonStyle $copy 142 '0,0,10,0';$copy.Background=Brush $(if($dark){'#1E293B'}else{'#FFFFFF'});$copy.Foreground=Brush $(if($dark){'#F8FAFC'}else{'#1E3A8A'});$copy.BorderBrush=Brush $line
    $action=New-Object Windows.Controls.Button;$action.Content='Deschide acțiunea asociată';Set-PCMDialogButtonStyle $action 190 '0,0,10,0';$action.Background=Brush $accent;$action.Foreground=Brush '#FFFFFF';$action.BorderBrush=Brush $accent;$action.Visibility=if($actionId){'Visible'}else{'Collapsed'};$action.IsEnabled=[bool]($definition -and -not $script:Worker);if($script:Worker){$action.ToolTip='Acțiunea devine disponibilă după încheierea operației curente.'}elseif($actionId -and -not $definition){$action.ToolTip='Acțiunea nu este disponibilă în această ediție.'}
    $close=New-Object Windows.Controls.Button;$close.Content='Închide';Set-PCMDialogButtonStyle $close 105 '0';$close.Background=Brush $(if($dark){'#1E293B'}else{'#FFFFFF'});$close.Foreground=Brush $(if($dark){'#F8FAFC'}else{'#1E3A8A'});$close.BorderBrush=Brush $line
    $copy.Add_Click({try{[Windows.Clipboard]::SetText((Get-PCMFindingDetailText $Finding));$copy.Content='Copiat ✓'}catch{$copy.Content='Copiere eșuată'}});$action.Add_Click({$dialog.Tag='Action';$dialog.Close()});$close.Add_Click({$dialog.Close()});$buttons.Children.Add($copy)|Out-Null;$buttons.Children.Add($action)|Out-Null;$buttons.Children.Add($close)|Out-Null;$footer.Child=$buttons;$root.Children.Add($footer)|Out-Null
    $dialog.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Escape){$dialog.Close()}});$dialog.Opacity=1;$dialog.Add_ContentRendered({param($sender,$eventArgs) Start-PCMElementAnimation $sender 160})
    $dialog.Content=$root;Set-PCMWindowBounds $dialog -Dialog;$null=$dialog.ShowDialog();if([string]$dialog.Tag -eq 'Action' -and $actionId){Start-PCMAction $actionId}
}

function Open-PCMSelectedFinding {
    param([Windows.Controls.DataGrid]$Grid)
    if($Grid -and $Grid.SelectedItem){Show-PCMFindingDetails $Grid.SelectedItem}
}

function Test-PCMDataGridRowEvent {
    param($EventArgs)
    $source=$EventArgs.OriginalSource
    while($source -is [Windows.DependencyObject] -and $source -isnot [Windows.Controls.DataGridRow]){$source=[Windows.Media.VisualTreeHelper]::GetParent($source)}
    return ($source -is [Windows.Controls.DataGridRow])
}
function Start-PCMElementAnimation {
    param([Windows.UIElement]$Element,[int]$Milliseconds=180)
    if($SmokeTest -or $script:Settings.ReducedMotion -or -not $Element -or $Element.Dispatcher.HasShutdownStarted){return}
    try{
        $duration=New-Object Windows.Duration([TimeSpan]::FromMilliseconds($Milliseconds))
        $fade=New-Object Windows.Media.Animation.DoubleAnimation;$fade.From=0.35;$fade.To=1;$fade.Duration=$duration
        $moveTransform=New-Object Windows.Media.TranslateTransform;$moveTransform.Y=8;$Element.RenderTransform=$moveTransform
        $move=New-Object Windows.Media.Animation.DoubleAnimation;$move.From=8;$move.To=0;$move.Duration=$duration
        $Element.BeginAnimation([Windows.UIElement]::OpacityProperty,$fade)
        $moveTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$move)
    }catch{
        try{$null=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'UI-Animation' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}catch{}
        try{$Element.Opacity=1;$Element.RenderTransform=[Windows.Media.Transform]::Identity}catch{}
    }
}
function New-PCMDarkFindingRowStyle {
    $style=New-Object Windows.Style([Windows.Controls.DataGridRow])
    foreach($rule in @(
        @('Critic','#4A111B','#FFD7DD'),
        @('Avertizare','#493006','#FFE4A3'),
        @('Informare','#07334D','#C9F0FF'),
        @('OK','#0A382B','#C7FFE9')
    )){$trigger=New-Object Windows.DataTrigger;$trigger.Binding=New-Object Windows.Data.Binding('Severitate');$trigger.Value=$rule[0];$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::BackgroundProperty,(Brush $rule[1]))));$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::ForegroundProperty,(Brush $rule[2]))));$style.Triggers.Add($trigger)}
    return $style
}

function Get-PCMLogicalChildren {
    param([Windows.DependencyObject]$Parent)
    if ($null -eq $Parent) { return @() }
    $all=New-Object 'System.Collections.Generic.List[object]'
    $pending=New-Object 'System.Collections.Generic.Stack[Windows.DependencyObject]'
    $pending.Push($Parent)
    while($pending.Count){
        $current=$pending.Pop()
        foreach($child in [Windows.LogicalTreeHelper]::GetChildren($current)){
            if($child -isnot [Windows.DependencyObject]){continue}
            $all.Add($child)|Out-Null;$pending.Push($child)
        }
    }
    return $all.ToArray()
}
function Get-PCMUiControls {
    if($script:UiControls){return $script:UiControls}
    return @(Get-PCMLogicalChildren $script:Window)
}

function Enable-CoreviaChrome([Windows.Window]$Window,[Windows.Controls.Border]$Header,[switch]$Dialog){
    $chrome=[Windows.Shell.WindowChrome]::new()
    $chrome.CaptionHeight=if($Dialog){31}else{45}
    $chrome.ResizeBorderThickness=if($Window.ResizeMode -eq 'NoResize'){'0'}else{'6'}
    $chrome.CornerRadius='0'
    $chrome.GlassFrameThickness='0'
    $chrome.UseAeroCaptionButtons=$false
    [Windows.Shell.WindowChrome]::SetWindowChrome($Window,$chrome)
    $strip=[Windows.Controls.StackPanel]::new()
    $strip.Orientation='Horizontal'
    $strip.VerticalAlignment='Center'
    [Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($strip,$true)
    $items=if($Dialog){@('Închide')}else{@('Minimizează','Maximizează','Închide')}
    foreach($name in $items){
        $b=[Windows.Controls.Button]::new()
        $b.ToolTip=$name;$b.Uid=$name
        [Windows.Automation.AutomationProperties]::SetName($b,$name)
        $b.FontFamily='Segoe MDL2 Assets';$b.FontSize=12
        $b.Content=[string][char]$(switch($name){'Minimizează'{0xE921}'Maximizează'{0xE922}default{0xE8BB}})
        $b.Width=36;$b.Height=29;$b.MinHeight=0;$b.Padding='0';$b.Margin='2,0'
        $b.Background=Brush '#0C2D49';$b.Foreground=Brush '#ECF8FF';$b.BorderThickness='0'
        $b.Add_MouseEnter({param($source,$e)$source.Background=Brush $(if($source.Uid -eq 'Închide'){'#B52646'}else{'#165683'})})
        $b.Add_MouseLeave({param($source,$e)$source.Background=Brush '#0C2D49'})
        $b.Add_Click({
            param($source,$e)
            $win=[Windows.Window]::GetWindow($source)
            switch($source.Uid){
                'Închide'{$win.Close()}
                'Minimizează'{$win.WindowState='Minimized'}
                default{$win.WindowState=if($win.WindowState -eq 'Maximized'){'Normal'}else{'Maximized'}}
            }
        })
        if($name -eq 'Maximizează'){
            $max=$b
            $Window.Add_StateChanged({
                param($win,$e)
                $max.Content=if($win.WindowState -eq 'Maximized'){[string][char]0xE923}else{[string][char]0xE922}
                $max.ToolTip=if($win.WindowState -eq 'Maximized'){'Restaurează'}else{'Maximizează'}
                $win.Content.Margin=if($win.WindowState -eq 'Maximized'){'8'}else{'0'}
            }.GetNewClosure())
        }
        $null=$strip.Children.Add($b)
    }
    $title=$Header.Child;$Header.Child=$null
    $title.IsHitTestVisible=$true
    $dock=[Windows.Controls.DockPanel]::new()
    [Windows.Controls.DockPanel]::SetDock($strip,'Right')
    $null=$dock.Children.Add($strip);$null=$dock.Children.Add($title)
    $Header.Child=$dock
}
