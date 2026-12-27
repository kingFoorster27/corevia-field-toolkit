Add-Type -AssemblyName System.Windows.Forms,System.Drawing,PresentationFramework,PresentationCore,WindowsBase,System.Xaml
$lookRefs=@('System','System.Core','System.Windows.Forms','System.Drawing','PresentationFramework','PresentationCore','WindowsBase','System.Xaml')
if($PSVersionTable.PSEdition -eq 'Core'){
    $lookRefs+=@('System.Runtime','System.Collections','System.Windows.Forms.Primitives','System.Drawing.Common','System.Drawing.Primitives','System.ObjectModel','System.ComponentModel','System.ComponentModel.Primitives','System.ComponentModel.TypeConverter','System.Windows.Extensions','System.Runtime.Extensions','System.Threading','Microsoft.Win32.SystemEvents','System.IO.FileSystem','System.Text.RegularExpressions','System.Numerics.Vectors','System.Runtime.InteropServices','System.Drawing.Common','System.Diagnostics.Process','System.Linq','System.Memory','System.Runtime.CompilerServices.Unsafe')
    $lookRefs+=@(Get-ChildItem "$PSHOME/System.Private.Windows*.dll"|ForEach-Object BaseName)
    $lookRefs=@($lookRefs | Select-Object -Unique | ForEach-Object {if(($_ -notlike "System.*" -or $_ -match "Windows|Drawing") -and (Test-Path "$PSHOME/$_.dll")){"$PSHOME/$_.dll"}else{$_}})
}
if(!('Corevia.Skin' -as [type])){Add-Type -ErrorAction Stop -ReferencedAssemblies $lookRefs -Path @("$PSScriptRoot/Appearance.cs","$PSScriptRoot/Skin.cs")}

$deskParent=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if(Test-Path (Join-Path $deskParent 'Corevia.portable') -PathType Leaf){
    [AppDomain]::CurrentDomain.SetData("CoreviaPortable",(Join-Path $deskParent 'CoreviaPreferences'))
}
. (Join-Path $PSScriptRoot 'Workspace.ps1')
function Set-WorkspaceLook {
    $pref=[Corevia.Look]::Current
    $script:DisableCoreviaTransitions= !$pref.Motion -or $SafeMode
    [Corevia.Skin]::Apply($window)
    Update-DeskView
    switch($script:LookApp){
        PC {
            $script:Settings.ReducedMotion=$script:DisableCoreviaTransitions
            $script:NarrowLayout=$null
            Update-PCMShell
            foreach($key in $script:NavigationButtons.Keys){[Corevia.Skin]::Navigation($script:NavigationButtons[$key],($key -eq $script:LookSelection))}
        }
        Camera {Update-CameraLayout}
        Net {
            $script:Settings.ReducedMotion=$script:DisableCoreviaTransitions
            foreach($key in $script:NavButtons.Keys){[Corevia.Skin]::Navigation($script:NavButtons[$key],($key -eq $script:LookSelection))}
            Set-FieldRail ([Corevia.Skin]::Narrow($window.ActualWidth/$window.Content.LayoutTransform.Value.M11,1090))}
    }
}
function Show-WorkspaceLook {
    if([Corevia.Skin]::Edit($window)){Set-WorkspaceLook}
}
function Connect-WorkspaceLook($app,$preview){
    $script:LookApp=$app
    Initialize-Desk $preview
    $buttonName=if($app -eq 'PC'){'BtnTheme'}else{'AppearanceButton'}
    $button=$window.FindName($buttonName)
    $button.ToolTip=if([Corevia.Look]::Romanian){'Aspect  ·  Ctrl + Shift + T'}else{'Appearance  ·  Ctrl + Shift + T'}
    [Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome($button,$true)
    $button.Add_Click({Show-WorkspaceLook})
    $window.Add_PreviewKeyDown({param($source,$evt)
        if($evt.Key -eq 'T' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control, Shift'){
            $evt.Handled=$true
            if(!$evt.IsRepeat){Show-WorkspaceLook}
        }
    })
    if(!$preview -or $Appearance){
        Set-WorkspaceLook
        $window.Add_Loaded({Set-WorkspaceLook})
    }
}
function Test-WorkspaceLook {
    $count=0
    foreach($name in [Corevia.Look]::Names){
        $options=switch($name){
            Dark {'Auto-100-Normal-1-Auto'}
            Vanguard {'Auto-110-Normal-0-Expanded'}
            Relay {'Auto-90-Compact-0-Compact'}
            Pulse {'Auto-120-Roomy-1-Auto'}
        }
        [Corevia.Look]::Current=[Corevia.Look]::Parse("$name-$options")
        Set-WorkspaceLook
        foreach($size in @(@(3840,2160),@(2560,1440),@(1920,1080),@(1536,864),@(1280,720),@(1097,617),@(960,540),@(1366,768),@(1024,768),@(1024,600),@(800,480),@(640,420))){
            $window.Width=$size[0];$window.Height=$size[1]
            $window.UpdateLayout()
            [void]$window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            $window.UpdateLayout()
            $nameBtn=if($script:LookApp -eq 'PC'){'BtnTheme'}else{'AppearanceButton'}
            $b=$window.FindName($nameBtn)
            $loc=$b.TranslatePoint([Windows.Point]::new(0,0),$window)
            if(!$b.IsVisible -or $b.ActualWidth -lt 18 -or $loc.X -lt -2 -or $loc.X+$b.ActualWidth*$window.Content.LayoutTransform.Value.M11 -gt $window.ActualWidth+3){throw "Theme button clipped: $name $size $loc / $($b.ActualWidth)"}
            if($window.Content.LayoutTransform.Value.M11 -gt [Corevia.Look]::Current.Zoom/100.0+.01){throw 'Unexpected zoom'}
            $table=switch($script:LookApp){PC {C 'DgDashboard'} Camera {$script:DevicesGrid} Net {C 'RouterTable'}}
            if(!$table -or $table.Background -ne [Corevia.Skin]::Surface -or $table.RowBackground -ne [Corevia.Skin]::Surface -or $table.AlternatingRowBackground -ne [Corevia.Skin]::Tile){throw "Table palette $name / $script:LookApp"}
            $fill=$table.ColumnHeaderStyle.Setters|Where-Object Property -eq ([Windows.Controls.Control]::BackgroundProperty)
            if($fill.Value -ne [Corevia.Skin]::Elevated){throw "Header palette $name / $script:LookApp"}
            Test-DeskView
            $count++
        }
    }
    "APPEARANCE_OK $script:LookApp $Edition cases=$count"
}
