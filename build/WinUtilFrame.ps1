# Native frame in the separate admin process. Never parent an elevated HWND to a LITE window.
function Show-CoreviaWinUtilFrame {
    $form=$sync.Form
    $form.Title="Corevia PC Toolkit 6.0  /  WinUtil $($sync.version)"
    $form.MinWidth=580
    $form.MinHeight=390
    $area=[Windows.SystemParameters]::WorkArea
    $form.Width=[Math]::Min(1480.0,$area.Width)
    $form.Height=[Math]::Min(930.0,$area.Height)
    $view=$form.Content
    $form.Content=$null
    $shell=[Windows.Markup.XamlReader]::Parse(@'
<DockPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Background="#071423">
  <Border DockPanel.Dock="Top" Background="#092441" BorderBrush="#16877F" BorderThickness="0,0,0,1" Padding="12,7">
    <DockPanel>
      <Button Name="ReturnPC" DockPanel.Dock="Right" Cursor="Hand" Foreground="#69F4D3" Background="#103C4A" BorderBrush="#278277" Padding="13,6" Content="Back to PC Toolkit">
        <Button.Template><ControlTemplate TargetType="Button"><Border Name="Surface" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#115F69"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Button.Template>
      </Button>
      <StackPanel VerticalAlignment="Center">
        <TextBlock Foreground="White" FontSize="14" FontWeight="SemiBold" Text="COREVIA    /    PC TOOLKIT    /    WinUtil"/>
        <TextBlock Foreground="#94CEDA" Text="Chris Titus Tech  ·  26.12.13  ·  MIT" FontSize="11"/>
      </StackPanel>
    </DockPanel>
  </Border>
  <ScrollViewer Name="Workspace" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" CanContentScroll="False"/>
</DockPanel>
'@)
    $back=$shell.FindName('ReturnPC')
    if($sync.CoreviaRo){$back.Content='Înapoi la PC Toolkit'}
    $back.Add_Click({$sync.Form.Close()})
    $viewport=$shell.FindName('Workspace')
    $view.MinWidth=1150
    $view.MinHeight=580
    foreach($axis in 'Width','Height'){
        $binding=[Windows.Data.Binding]::new("Viewport$axis")
        $binding.Source=$viewport
        $null=$view.SetBinding([Windows.FrameworkElement]::("${axis}Property"),$binding)
    }
    $viewport.Content=$view
    $form.Content=$shell
    if($sync.CoreviaTest){
        $form.ShowInTaskbar=$false
        $form.ShowActivated=$false
        $form.Opacity=0
        $shell.IsHitTestVisible=$false
        $shell.IsEnabled=$false
        $form.Add_ContentRendered({
            try{
                $ids=if($PARAM_OFFLINE){2..6}else{1..6}
                foreach($i in $ids){
                    Invoke-WPFTab "WPFTab${i}BT"
                    $sync.Form.UpdateLayout()
                    if($sync.WPFTabNav.SelectedIndex -ne ($i-1) -or !$sync.InitializedTabs[$sync.currentTab]){throw "Route $i"}
                    Write-WinUtilLog -Message "COREVIA_TAB_OK $($sync.currentTab)"
                }
                foreach($id in $sync.CoreviaKeys){if(!$sync[$id].IsChecked){throw "Missing selected card: $id"}}
                if($sync.ActiveJob -or $sync.JobQueue.Count){throw 'Unexpected action'}
                $sync.CoreviaPassed=$true
            }catch{
                Write-WinUtilLog -Level ERROR -Message "COREVIA_UI_FAIL $_ $($_.ScriptStackTrace)"
            }finally{$sync.Form.Close()}
        })
    }
    $null=$form.ShowDialog()
    if($sync.CoreviaTest -and !$sync.CoreviaPassed){throw 'WinUtil UI test failed'}
}
