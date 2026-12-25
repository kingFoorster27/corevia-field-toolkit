# WPF measures the work area in device-independent units, including DPI scaling.
function Set-PCMWindowBounds {
    param([Windows.Window]$Window,[switch]$Dialog,[switch]$Picker)
    $area=[Windows.SystemParameters]::WorkArea
    if($Window.Owner -and $Window.Owner.IsVisible){
        $handle=([Windows.Interop.WindowInteropHelper]::new($Window.Owner)).Handle
        $monitor=[Windows.Forms.Screen]::FromHandle($handle).WorkingArea
        $transform=[Windows.PresentationSource]::FromVisual($Window.Owner).CompositionTarget.TransformFromDevice
        $area=[Windows.Size]::new($monitor.Width*$transform.M11,$monitor.Height*$transform.M22)
    }
    $w=[Math]::Max(1.0,$area.Width-12)
    $h=[Math]::Max(1.0,$area.Height-12)
    if($Dialog){
        $minW=if($Picker){600}else{[Math]::Max($Window.MinWidth,$Window.Width-24)}
        $minH=if($Picker){390}else{[Math]::Max($Window.MinHeight,$Window.Height-44)}
        $Window.MinWidth=520
        $Window.MinHeight=350
        $view=[Windows.Controls.ScrollViewer]::new()
        $view.VerticalScrollBarVisibility='Auto'
        $view.HorizontalScrollBarVisibility='Auto'
        $content=$Window.Content
        $Window.Content=$null
        $inner=$content
        $content=[Windows.Controls.Grid]::new()
        $null=$content.Children.Add($inner)
        $view.Content=$content
        $view.Add_SizeChanged({param($v,$e) Set-PCMScrollAxes $v $v.Content.MinWidth $v.Content.MinHeight})
        $content.MinWidth=$minW
        $content.MinHeight=$minH
        foreach($axis in 'Width','Height'){
            $binding=[Windows.Data.Binding]::new("Viewport$axis")
            $binding.Source=$view
            $binding.Mode='OneWay'
            $null=$content.SetBinding([Windows.FrameworkElement]::($axis+'Property'),$binding)
        }
        $Window.Content=$view
        if(Get-Command Enable-CoreviaChrome -ErrorAction SilentlyContinue){
            $Window.Content=$null
            $wrapper=[Windows.Controls.DockPanel]::new()
            $header=[Windows.Controls.Border]::new()
            $header.Background=Brush '#071D36';$header.Height=37;$header.Padding='12,0,4,0'
            $title=[Windows.Controls.TextBlock]::new()
            $title.Text=$Window.Title;$title.Foreground=Brush '#D6F6FF'
            $title.VerticalAlignment='Center';$title.TextTrimming='CharacterEllipsis'
            $header.Child=$title
            [Windows.Controls.DockPanel]::SetDock($header,'Top')
            $null=$wrapper.Children.Add($header);$null=$wrapper.Children.Add($view)
            $Window.Content=$wrapper
            Enable-CoreviaChrome $Window $header -Dialog
        }
    }
    $Window.MinWidth=[Math]::Min($Window.MinWidth,$w)
    $Window.MinHeight=[Math]::Min($Window.MinHeight,$h)
    $Window.Width=[Math]::Min($Window.Width,$w)
    $Window.Height=[Math]::Min($Window.Height,$h)
}

# Resolve both axes from the outside dimensions, never the previous viewport.
function Set-PCMScrollAxes($view,$minW,$minH){
    $x=$view.ActualWidth -lt $minW
    $height=$view.ActualHeight
    if($x){$height-=[Windows.SystemParameters]::HorizontalScrollBarHeight+1}
    $y=$height -lt $minH
    if($y){$x=$view.ActualWidth -lt ($minW+[Windows.SystemParameters]::VerticalScrollBarWidth+1)}
    $view.HorizontalScrollBarVisibility=if($x){'Visible'}else{'Disabled'}
    $view.VerticalScrollBarVisibility=if($y){'Visible'}else{'Disabled'}
}

function Register-PCMAdaptivePanels($body,$right,$banner,$buttons){
    $body.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
    $body.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
    if($banner){
        $banner.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
        $banner.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
    }
    $body.Add_SizeChanged({
        $stacked=$body.ActualWidth -lt 860
        $row=[int]$stacked
        $body.RowDefinitions[1].Height=if($stacked){'1.35*'}else{'0'}
        [Windows.Controls.Grid]::SetRow($right,$row)
        [Windows.Controls.Grid]::SetColumn($right,2-2*$row)
        [Windows.Controls.Grid]::SetColumnSpan($right,1+2*$row)
        [Windows.Controls.Grid]::SetColumnSpan($body.Children[0],1+2*$row)
        $right.Margin=if($stacked){'0,12,0,0'}else{'0'}
        if(!$buttons){return}
        [Windows.Controls.Grid]::SetRow($buttons,$row)
        [Windows.Controls.Grid]::SetColumn($buttons,1-$row)
        $buttons.Margin=if($stacked){'0,10,0,0'}else{'12,0,0,0'}
    }.GetNewClosure())
}

function Update-PCMPageBounds {
    param([switch]$Resize)
    $tabs=C 'MainTabs'
    $page=$tabs.SelectedItem
    if(-not $page){return}
    $name=[string]$page.Header
    $tabs.MinWidth=switch($name){
        'WinUtil' {410}
        'Licențiere' {410}
        'Autori și licențe' {410}
        'Rezumat' {430}
        'Intervenție' {460}
        'Diagnostice' {438}
        'Inventar' {360}
        'Centru operații' {454}
        'Acțiuni' {500}
        'Utilitare' {466}
        'Rapoarte' {466}
        'Ghid PC' {466}
        'Ghid Rețea' {466}
        'Triere rapidă' {480}
        'Switch Inspector' {480}
        'Benchmark' {466}
        'Diagnostic avansat' {460}
        'Securitate' {460}
        'Integritate' {460}
        'Diagnostic zilnic' {460}
        'Aplicații' {454}
        'Mentenanță ghidată' {466}
        'Constatări' {460}
        'Istoric și schimbări' {460}
        default {if($page.Content -is [Windows.Controls.ScrollViewer]){620}else{880}}
    }
    $tabs.MinHeight=if($page.Content -is [Windows.Controls.ScrollViewer]){130}elseif($name -in 'Inventar','Constatări'){230}else{520}
    if($name -eq 'Centru operații'){$tabs.MinHeight=450}
    $view=C 'PageViewport'
    if($name -in 'Utilitare','Mentenanță ghidată'){
        $tabs.MinHeight=if($view.ActualWidth -lt 900){1070}else{720}
    }
    if($name -in 'Triere rapidă','Switch Inspector','Ghid PC','Ghid Rețea','Rapoarte'){
        $tabs.MinHeight=if($view.ActualWidth -lt 900){950}else{610}
    }
    if($name -eq 'Aplicații'){$tabs.MinHeight=430}
    Set-PCMScrollAxes $view $tabs.MinWidth $tabs.MinHeight
    if(-not $Resize){$view.ScrollToHome()}
}

function Update-PCMShell {
    $width=(C 'WorkspaceGrid').ActualWidth
    $height=$script:Window.ActualHeight
    if($width -lt 1 -or $height -lt 1){return}
    $small=([Corevia.Skin]::Narrow($width,1110) -or ([Corevia.Look]::Current.Nav -eq "Auto" -and $script:Settings.CompactMode))
    if($script:NarrowLayout -ne $small){
        $script:NarrowLayout=$small
        if($script:NavigationCompact -ne $small){Set-PCMCompactNavigation}
    }
    $layoutKey="$small/$($height -lt 490)/$($height -lt 640)/$($width -lt 790)/$($width -lt 820)/$($width -lt 840)"
    if($layoutKey -eq $script:AppliedLayoutKey){return}
    $script:AppliedLayoutKey=$layoutKey
    $short=$height -lt 640
    $tiny=$height -lt 490
    (C 'MenuBorder').Padding=if($tiny){'8,3'}else{'12,14'}
    (C 'TrustBadge').Visibility=if($width -lt 820){'Collapsed'}else{'Visible'}
    (C 'HeaderRow').Height=if($short -or $small){56}else{76}
    (C 'FooterRow').Height=if($short){40}else{50}
    (C 'LogoPanel').Width=if($short -or $small){38}else{50}
    (C 'LogoPanel').Height=(C 'LogoPanel').Width
    (C 'ProductTitle').FontSize=if($width -lt 790){15}elseif($small){18}else{22}
    (C 'TxtProductSubtitle').Visibility=if($short -or $small){'Collapsed'}else{'Visible'}
    (C 'AdminPanel').Visibility=if($width -lt 1100){'Collapsed'}else{'Visible'}
    (C 'ProgressColumn').Width=if($width -lt 840){94}elseif($small){144}else{240}
    (C 'TxtGlobalEta').MaxWidth=if($width -lt 840){110}else{230}
    (C 'TxtFooterHint').Visibility=if($short -or $small){'Collapsed'}else{'Visible'}
    (C 'PageViewport').Margin=if($small){'6,3,6,3'}else{'14,6,12,8'}
    foreach($button in @($script:BtnGlobalUtilities,$script:BtnGlobalReport,$script:BtnCommandPalette)){
        $button.Margin=if($tiny){'0,2,0,1'}else{'0,0,0,5'}
        $button.MinHeight=if($tiny){24}elseif($short){28}else{36}
        $button.Padding=if($tiny){'4,1'}elseif($short){'4,3'}else{'8,7'}
    }
}

function Initialize-PCMLayout {
    Set-PCMWindowBounds $script:Window
    (C 'WorkspaceGrid').Add_SizeChanged({Update-PCMShell})
    (C 'MainTabs').Add_SelectionChanged({
        param($sender,$eventArgs)
        if($eventArgs.OriginalSource -eq $sender){Update-PCMPageBounds}
    })
    (C 'PageViewport').Add_SizeChanged({
        param($sender,$eventArgs)
        $width=$sender.ActualWidth
        Update-PCMPageBounds -Resize
        (C 'DgDashboard').Columns[4].Visibility=if($width -lt 810){'Collapsed'}else{'Visible'}
        (C 'DgDashboard').Columns[3].Visibility=if($width -lt 640){'Collapsed'}else{'Visible'}
        (C 'DgDashboard').Columns[2].Width=if($width -lt 640){'*'}else{'235'}
        (C 'SummaryHint').Visibility=if($width -lt 500){'Collapsed'}else{'Visible'}
    })
    Update-PCMPageBounds
}
