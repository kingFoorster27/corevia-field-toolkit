# UI-owned jobs. Background pipelines receive paths and scalars only.
$script:PanelJobs=@{}
$script:NextSample=[datetime]::MinValue
$script:Samples=@{Cpu=@();Ram=@();Disk=@()}

function Start-PCMPanelJob([string]$Name){
    if($script:PanelJobs.ContainsKey($Name)){return}
    $ps=[PowerShell]::Create()
    $null=$ps.AddScript({
        param($name,$root,$paths,$offline,$model)
        $ErrorActionPreference='Stop'
        switch($name){
            'Integrity'{
                . $paths.Session
                [pscustomobject]@{Files=Test-PCMToolIntegrity $root;Signatures=Get-PCMToolSignatureStatus $root}
            }
            'Utilities'{
                . $paths.Utility
                [pscustomobject]@{Rows=@(Get-PCMUtilityStatus $root)}
            }
            'Hardening'{
                . $paths.Utility
                . $paths.Hardening
                $rows=@(Get-PCMUtilityIntegrityState $root)
                [pscustomobject]@{Rows=$rows;Summary=Get-PCMHardeningSummary -ToolRoot $root -OfflineMode:$offline -VerifiedUtilities $rows}
            }
            'Metrics'{
                $cpu=$ram=$disk=$null
                try{
                    $os=Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 3
                    if($os.TotalVisibleMemorySize){$ram=100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize)}
                    if(!$model){
                        $hardware=Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 3
                        $model="$($hardware.Model)  /  $($os.Caption)"
                    }
                }catch{}
                try{$cpu=(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -OperationTimeoutSec 3).PercentProcessorTime}catch{}
                try{$d=[IO.DriveInfo]::new($env:SystemDrive);$disk=100*(1-$d.TotalFreeSpace/$d.TotalSize)}catch{}
                [pscustomobject]@{Cpu=$cpu;Ram=$ram;Disk=$disk;Model=$model}
            }
        }
    }).AddArgument($Name).AddArgument($script:ToolRoot).AddArgument($script:Paths).AddArgument([bool]$script:OfflineMode).AddArgument($script:ModelCaption)
    try{$script:PanelJobs[$Name]=@{PS=$ps;Handle=$ps.BeginInvoke();Started=[datetime]::UtcNow}}
    catch{$ps.Dispose();throw}
}

function Receive-PCMPanelJobs {
    foreach($name in @($script:PanelJobs.Keys)){
        $job=$script:PanelJobs[$name]
        if(!$job.Handle.IsCompleted){
            if(!$job.Stop -and ([datetime]::UtcNow-$job.Started).TotalSeconds -gt 120){$job.Stop=$job.PS.BeginStop($null,$null)}
            continue
        }
        $script:PanelJobs.Remove($name)
        try{
            $result=$job.PS.EndInvoke($job.Handle)[-1]
            if(!$result){throw "Nu există date pentru $name."}
            switch($name){
                'Integrity'{
                    $script:IntegrityStatus=$result.Files
                    $script:SignatureStatus=$result.Signatures
                    Update-PCMTrustLabel
                }
                'Utilities'{Refresh-PCMUtilities -Rows $result.Rows}
                'Hardening'{Refresh-PCMHardeningView -Result $result}
                'Metrics'{if($script:Settings.LiveMetrics){Update-PCMSamples $result}}
            }
        }catch{
            $message="Verificare indisponibilă: $name. $($_.Exception.Message)"
            switch($name){
                'Integrity'{$script:IntegrityStatus.Status='Indisponibil';$script:IntegrityStatus.Details=$message;Update-PCMTrustLabel}
                'Utilities'{$script:UtilitiesUi.Stats.Text=$message}
                'Hardening'{$script:HardeningUi.Status.Text=$message}
            }
            $null=Write-PCMCrashLog $script:LogsRoot $_ "Panel-$name" $script:OperatorIdentity $script:ToolVersion
            Show-PCMToast $message 'Warning'
        }finally{$job.PS.Dispose()}
    }
}

function Update-PCMSamples($result){
    if($result.Model){$script:ModelCaption=$result.Model;(C 'HostModel').Text=$result.Model}
    foreach($key in 'Cpu','Ram','Disk'){
        $label=C ($key+'Value')
        if($null -eq $result.$key){$label.Text='—';continue}
        $value=[math]::Round([math]::Min(100.0,[math]::Max(0.0,[double]$result.$key)))
        $label.Text="$value%"
        $series=@($script:Samples[$key]) + $value
        if($series.Count -gt 30){$series=$series[-30..-1]}
        $script:Samples[$key]=$series
        $points=[Windows.Media.PointCollection]::new()
        $x=30-$series.Count
        foreach($sample in $series){
            $points.Add([Windows.Point]::new($x*4,24-0.22*$sample))
            $x++
        }
        (C ($key+'Trend')).Points=$points
    }
}

function Initialize-PCMPanels {
    $script:PanelTimer=[Windows.Threading.DispatcherTimer]::new()
    $script:PanelTimer.Interval=[TimeSpan]::FromMilliseconds(320)
    $script:PanelTimer.Add_Tick({
        Receive-PCMPanelJobs
        if(!$SmokeTest -and !$AuditSmokeTest -and $script:Settings.LiveMetrics -and
           $script:Window.IsVisible -and $script:Window.WindowState -ne 'Minimized' -and
           ((C 'LivePanel').IsVisible -or ($script:Desk -and $script:Desk.Cover.IsVisible -and !$script:Desk.Private)) -and [datetime]::UtcNow -ge $script:NextSample){
            $script:NextSample=[datetime]::UtcNow.AddSeconds(4)
            Start-PCMPanelJob Metrics
        }
    })
    $script:Window.Add_Closed({
        $script:PanelTimer.Stop()
        if($script:ToastTimer){$script:ToastTimer.Stop()}
        foreach($job in $script:PanelJobs.Values){
            if($job.Handle.IsCompleted){$job.PS.Dispose()}
            elseif(!$job.Stop){$null=$job.PS.BeginStop($null,$null)}
        }
    })
    $script:PanelTimer.Start()
}

function Show-PCMToast($Message,$Kind='Info'){
    $box=C 'NoticeBox'
    if(!$box){return}
    if(!$script:ToastTimer){
        $script:ToastTimer=[Windows.Threading.DispatcherTimer]::new()
        $script:ToastTimer.Interval=[timespan]::FromSeconds(5)
        $script:ToastTimer.Add_Tick({$script:ToastTimer.Stop();(C 'NoticeBox').Visibility='Collapsed'})
    }
    $script:ToastTimer.Stop()
    $box.BorderBrush=Brush $(switch($Kind){'Error'{'#FF8895'}'Warning'{'#FBD377'}'Success'{'#48EAC3'}default{'#45C9FF'}})
    $box.Child.Text=$Message
    $box.Visibility='Visible'
    Start-PCMElementAnimation $box 130
    $script:ToastTimer.Start()
}

function Show-PCMStartupPanel {
    $script:Splash=[Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Width="410" Height="140" WindowStartupLocation="CenterScreen" WindowStyle="None" ResizeMode="NoResize" ShowInTaskbar="False" ShowActivated="False" Background="#071629" Foreground="#F1F7FE">
    <Border BorderBrush="#27C3F9" BorderThickness="4,0,0,0" Padding="28,20">
        <StackPanel VerticalAlignment="Center">
            <TextBlock Text="COREVIA  //  PC TOOLKIT" FontWeight="Bold" FontSize="23"/>
            <TextBlock Name="Loading" Foreground="#95E1FE" FontFamily="Consolas" Margin="0,10,0,0"/>
        </StackPanel>
    </Border>
</Window>
'@)
    $script:Splash.FindName('Loading').Text="$($script:Edition.ToUpperInvariant())  /  $script:ToolVersion    Se pregătește consola…"
    $script:Splash.Show()
    $script:Splash.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Loaded)
}

function Get-PCMShortcutKey($Entry){
    "$($Entry.Type)|$($Entry.Module)|$($Entry.Value)|$($Entry.Data.NetworkProfile)"
}

function Update-PCMShortcuts {
    $bar=C 'ShortcutBar'
    while($bar.Children.Count -gt 1){$bar.Children.RemoveAt(1)}
    $keys=@($script:Settings.FavoriteCommands)+@($script:Settings.RecentCommands)
    if(!$keys.Count){return}
    $index=@{}
    foreach($item in Get-PCMCommandEntries){$index[(Get-PCMShortcutKey $item)]=$item}
    foreach($key in $keys|Select-Object -Unique){
        if(!$key -or !$index.ContainsKey($key)){continue}
        $button=[Windows.Controls.Button]::new()
        $button.DataContext=$index[$key]
        $prefix=if($key -in $script:Settings.FavoriteCommands){'★'}else{'Recent ·'}
        $button.Content="$prefix  $($button.DataContext.Nume)"
        $button.ToolTip=$button.DataContext.Descriere
        $button.MaxWidth=300
        $button.Add_Click({param($sender,$eventArgs) Invoke-PCMCommandEntry $sender.DataContext})
        $null=$bar.Children.Add($button)
        if($bar.Children.Count -ge 5){break}
    }
}

function Update-PCMPreferences {
    (C 'LivePanel').Visibility=if($script:Settings.LiveMetrics){'Visible'}else{'Collapsed'}
    (C 'HostModel').Text=if($script:ModelCaption){$script:ModelCaption}else{"$env:COMPUTERNAME  /  Windows"}
    $script:NarrowLayout=$null
    $script:AppliedLayoutKey=''
    Update-PCMShell
    Update-PCMShortcuts
}

function Set-PCMNavigationLabel($button,$header){
    $label=[Windows.Controls.TextBlock]::new()
    $icon=[Windows.Documents.Run]::new([string]$script:NavigationIcons[$header])
    $icon.FontFamily='Segoe MDL2 Assets'
    $icon.FontSize=15
    $label.Inlines.Add($icon)
    if(!$script:NavigationCompact){$label.Inlines.Add("   $header")}
    $button.Content=$label
}
