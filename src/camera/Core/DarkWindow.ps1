function New-CoreviaDarkWindow($Parent,$Folder,[string]$Title,[string]$Content,[int]$Width=920,[int]$Height=720){
    $theme=[IO.File]::ReadAllText((Join-Path $Folder 'Core\CoreviaDark.xaml'))
    $controls=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Controls.xaml')) -replace '(?s)^.*?<ResourceDictionary[^>]*>|</ResourceDictionary>\s*$',''
    $theme=$theme.Replace('<!--CONTROLS-->',$controls)
    $layout=@"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="" WindowStartupLocation="CenterOwner" Background="#070E18" Foreground="#DBEEFC" FontFamily="Segoe UI" FontSize="13" UseLayoutRounding="True">
 <Window.Resources>$theme</Window.Resources>
 <DockPanel Background="#070E18"><Border DockPanel.Dock="Top" Background="#101E2E" Padding="16,0,0,0" Height="46"><DockPanel>
 <Button Name="Done" DockPanel.Dock="Right" Content="✕" ToolTip="Închide" IsCancel="True" Padding="12,3"/>
 <TextBlock Name="CoreviaCaption" FontFamily="Bahnschrift" Foreground="#37E6C1" VerticalAlignment="Center" FontSize="16" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
 </DockPanel></Border>
 <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel Margin="15,12">$Content</StackPanel></ScrollViewer>
 </DockPanel>
</Window>
"@
    $w=[Windows.Markup.XamlReader]::Parse($layout)
    $w.Title=$Title
    $w.FindName('CoreviaCaption').Text="COREVIA    /    $Title"
    $w.FindName('CoreviaCaption').ToolTip=$Title
    $area=[Windows.SystemParameters]::WorkArea
    $w.Owner=$Parent;$w.Width=[math]::Min([double]$Width,$area.Width-16);$w.Height=[math]::Min([double]$Height,$area.Height-16)
    $w.MinWidth=[math]::Min(430.0,$w.Width);$w.MinHeight=[math]::Min(320.0,$w.Height)
    $chrome=[Windows.Shell.WindowChrome]::new()
    $chrome.CaptionHeight=39;$chrome.ResizeBorderThickness='5';$chrome.GlassFrameThickness='0';$chrome.UseAeroCaptionButtons=$false
    [Windows.Shell.WindowChrome]::SetWindowChrome($w,$chrome)
    [Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($w.FindName('Done'),$true)
    $w.FindName('Done').Add_Click({param($source,$evt)[Windows.Window]::GetWindow($source).Close()})
    if([Windows.SystemParameters]::ClientAreaAnimation -and !(Get-Variable DisableCoreviaTransitions -Scope Script -ValueOnly -ErrorAction SilentlyContinue)){
        $w.Content.BeginAnimation([Windows.UIElement]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new(0.55,1.0,[Windows.Duration]::new([timespan]::FromMilliseconds(155))))
    }
    if(('Corevia.Skin' -as [type]) -and [Corevia.Skin]::Active){[Corevia.Skin]::StyleChild($w)}
    return $w
}
