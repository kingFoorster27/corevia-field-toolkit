function Get-FieldSizeMatrix {
    foreach($size in @(@(1024,600),@(1024,768),@(1366,768),@(1280,720),@(1920,1080),@(2560,1440),@(3840,2160))){
        foreach($scale in 1,1.25,1.5,1.75,2){
            ,@([math]::Max(610,[int]($size[0]/$scale)),[math]::Max(395,[int]($size[1]/$scale)))
        }
    }
}
function Save-DemoPanel($View,$Name){
    [Corevia.FieldLanguage]::Refresh();$View.UpdateLayout()
    $visual=$View.Content
    $visual.Background=$View.Background
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$visual.ActualWidth,[int]$visual.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $path=Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($script:UiSnapshotPath))) "$Name.png"
    if(![IO.File]::Exists($path)){
        $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew)
        try{$encoder.Save($stream)}finally{$stream.Dispose()}
    }
}
function Show-CoreviaStation($Owner,$Root,$Heading,$Commands,$Runner,$Context,[switch]$Check){
    $body=@'
<DockPanel Margin="0,0,0,10">
<Button DockPanel.Dock="Left" Name="Drawer" ToolTip="Ascunde sau arată meniul" Padding="12,10"><StackPanel Orientation="Horizontal"><Path VerticalAlignment="Center" Data="M0,0 H16 M0,6 H12 M0,12 H16" Stroke="White" StrokeThickness="2"/><TextBlock Name="MenuHint" FontSize="13" Foreground="White" Margin="10,0,0,0" Text="Meniu"/></StackPanel></Button>
<WrapPanel DockPanel.Dock="Right"><Button Name="Sun" Content="Dark" ToolTip="Dark / Vanguard / Relay / Pulse"/><Button Name="Density" Content="Normal" ToolTip="Compact / Normal / Touch"/><Button Name="Motion" Content="Eco" ToolTip="Economisește bateria: suspendă animațiile și reduce ritmul interfeței."/></WrapPanel>
<TextBlock Name="Intro" Style="{StaticResource Section}" Text="FIELD MODE   /   03" VerticalAlignment="Center"/></DockPanel>
<Grid Name="Shell"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
<StackPanel Name="Rail" Width="268" Margin="0,0,12,0">
<Grid><TextBox Name="Query" ToolTip="Ctrl+F pentru căutare. Enter pentru selecție. Esc șterge căutarea." VerticalContentAlignment="Center"/><TextBlock Name="Watermark" Margin="12,0,0,3" VerticalAlignment="Center" Foreground="#A1BFD1" IsHitTestVisible="False" Text="Caută o comandă…"/></Grid>
<WrapPanel><Button Name="Filter" Content="Toate" ToolTip="Toate / favorite / recente"/><TextBlock Name="Found" VerticalAlignment="Center" Foreground="#A2BBD2"/></WrapPanel>
<ScrollViewer Name="NavScroll" VerticalScrollBarVisibility="Hidden" MaxHeight="480" PanningMode="VerticalOnly"><WrapPanel Name="Menu"/></ScrollViewer>
<DockPanel><Button Name="PgUp" DockPanel.Dock="Right" Content="↑" ToolTip="Pagina anterioară"/><Button Name="PgDown" DockPanel.Dock="Right" Content="↓" ToolTip="Pagina următoare"/><TextBlock Name="Position" VerticalAlignment="Center"/></DockPanel>
</StackPanel>
<StackPanel Name="Work" Grid.Column="1">
<WrapPanel><Button Name="Pin" Content="☆" ToolTip="Adaugă sau scoate din favorite"/><Button Name="Prior" Content="←" ToolTip="Mută favorita spre început"/><Button Name="Next" Content="→" ToolTip="Mută favorita spre final"/><TextBlock Name="Breadcrumb" FontFamily="Consolas" Text="COREVIA    /    9.7" Foreground="#9EC3DD" VerticalAlignment="Center"/></WrapPanel>
<Border Style="{StaticResource Block}"><StackPanel>
<DockPanel><Border Name="TypeBadge" CornerRadius="5" DockPanel.Dock="Right" Padding="9,3" VerticalAlignment="Center"><TextBlock Name="ActionType" Margin="0" FontFamily="Consolas" FontSize="12"/></Border><TextBlock Name="Choice" FontSize="18" FontWeight="SemiBold"/></DockPanel>
<TextBlock Name="Guide"/>
<WrapPanel><StackPanel Name="Entry"><TextBlock Name="Label"/><TextBox Name="Input" Width="285"/></StackPanel>
<Button Name="Run" Content="Rulează" Background="#087767" VerticalAlignment="Bottom"/>
<Button Name="StopJob" Content="Oprește" IsEnabled="False" VerticalAlignment="Bottom"/></WrapPanel>
<ProgressBar Name="Busy" Height="4" BorderThickness="0" Background="#203D56" Foreground="#37E6C1"/>
<TextBlock Name="Status" Foreground="#65EAD2" Text="Pregătit"/>
</StackPanel></Border>
<Border Name="Trace" Visibility="Collapsed" Style="{StaticResource Block}"><StackPanel>
<DockPanel><Button Name="Zoom" DockPanel.Dock="Right" Content="Zoom 1×"/><TextBlock Name="TraceCaption" VerticalAlignment="Center"/></DockPanel>
<Viewbox Stretch="Uniform" MaxHeight="155"><Canvas Name="Series" Width="600" Height="96" Background="#061421"/></Viewbox>
</StackPanel></Border>
<TextBlock Name="ResultTitle" Style="{StaticResource Section}" Visibility="Collapsed"/><TextBlock Name="Summary" FontSize="15"/>
<DataGrid Name="Rows" MaxHeight="330" MinHeight="90" SelectionMode="Single" AutoGenerateColumns="True" CanUserReorderColumns="True" HorizontalScrollBarVisibility="Auto" Visibility="Collapsed"/>
<TextBlock Name="Foot" Text="Rezultatele rămân în această fereastră. Selectează un rând înaintea unei acțiuni care îl folosește."/>
</StackPanel></Grid>
'@
    $w=New-CoreviaDarkWindow $Owner $Root $Heading $body 1120 810
    $state=@{job=$null;active=$null;last='';pins=@();contrast=$false;motion=$true;closing=$false;stopping=$false;source=$null}
    $pref=Join-Path $Root 'Config\field-ui.json'
    if(!$Check -and (Test-Path -LiteralPath $pref)){
        try{
            $saved=[IO.File]::ReadAllText($pref)|ConvertFrom-Json
            $state.pins=@($saved.Pins|Where-Object {$_ -in $Commands.Id})
            if($saved.Last -in $Commands.Id){$state.last=$saved.Last}
            $state.contrast=[bool]$saved.Contrast;$state.motion=[bool]$saved.Motion
        }catch{}
    }
    $state.progress=@{};$state.zoom=120;$state.plotTime=-1
    $w.FindName('Zoom').Add_Click({
        $state.zoom=if($state.zoom -eq 120){30}else{120}
        $w.FindName('Zoom').Content=if($state.zoom -eq 120){'Zoom 1×'}else{'Zoom 4×'}
        Show-TracePlot $w $state.progress.Samples $state.zoom
    })
    $state.theme=0;$state.size=1;$state.filter=0;$state.recent=@();$state.hidden=$false
    $state.narrow=$null;$state.pending='';$state.timeout=$false
    if(!$Check -and (Test-Path -LiteralPath $pref)){
        try{
            $history=ConvertFrom-Json ([IO.File]::ReadAllText($pref))
            if($history.PSObject.Properties['Theme'] -and $history.Theme -in 0,1,2){
                $state.theme=0 # Appearance is shared with the host.
                if($history.Size -in 0,1,2){$state.size=[int]$history.Size}
                $state.recent=@($history.Recent|Where-Object {$_ -in $Commands.Id}|Select-Object -Unique -First 8)
                if($history.Pending -in $Commands.Id){$w.FindName('Status').Text="Sesiune întreruptă: $($history.Pending). Verifică rezultatul înainte să reiei."}
            }
        }catch{}
    }
    $save={
        if($Check){return}
        try{
            $null=[IO.Directory]::CreateDirectory((Split-Path $pref))
            $json=@{Pins=$state.pins;Last=$state.last;Motion=$state.motion;Contrast=$state.contrast;Theme=$state.theme;Size=$state.size;Recent=$state.recent;Pending=$state.pending}|ConvertTo-Json -Compress
            $temp=$pref+'.'+[guid]::NewGuid().ToString('N')
            [IO.File]::WriteAllText($temp,$json)
            if([IO.File]::Exists($pref)){[IO.File]::Replace($temp,$pref,$temp+'.old');[IO.File]::Delete($temp+'.old')}else{[IO.File]::Move($temp,$pref)}
        }catch{$w.FindName('Foot').Text='Preferințele nu au putut fi salvate pe acest suport.'}
    }
    $place={
        $narrow=$w.ActualWidth -lt 860
        $rail=$w.FindName('Rail');$work=$w.FindName('Work')
        $w.FindName('MenuHint').Visibility=if($state.hidden){'Visible'}else{'Collapsed'}
        $w.FindName('Intro').Visibility=if($w.ActualWidth -lt 640){'Collapsed'}else{'Visible'}
        $rail.Visibility=if($state.hidden){'Collapsed'}else{'Visible'}
        $rail.Width=if($narrow){[double]::NaN}else{268}
        [Windows.Controls.Grid]::SetRow($work,[int]$narrow)
        [Windows.Controls.Grid]::SetColumn($work,[int](!$narrow))
        [Windows.Controls.Grid]::SetColumnSpan($rail,1+[int]$narrow)
        [Windows.Controls.Grid]::SetColumnSpan($work,1+[int]$narrow)
        $w.FindName('NavScroll').MaxHeight=if($narrow){if($state.size -eq 2){130}elseif($state.size -eq 0){88}else{102}}else{[math]::Max(145.0,$w.ActualHeight-305)}
        $state.narrow=$narrow
    }
    $w.Add_SizeChanged($place)
    $apply={
        $light=$state.theme -eq 2
        $w.Background=@('#070E18','#020304','#EAF2F6')[$state.theme]
        $w.FontSize=@(12,13,16)[$state.size]
        $w.FindName('Sun').Content=[Corevia.Look]::Current.DisplayName
        $w.FindName('Density').Content=@('Compact','Normal','Touch')[$state.size]
        $w.FindName('Motion').Content=if($state.motion){'Eco ○'}else{'Eco ●'}
        foreach($key in 'Intro','Found','Breadcrumb','Position','Summary','ResultTitle','Foot'){
            $w.FindName($key).Foreground=if($light){'#123249'}elseif($state.theme -eq 1){'#FFFFFF'}else{'#A1DEDE'}
        }
        $w.FindName('Intro').Foreground=if($light){'#06514D'}else{'#37E6C1'}
        foreach($button in $w.FindName('Menu').Children){
            $button.Padding=@('8,6','10,10','8,14')[$state.size]
            $button.Width=242;$button.FontSize=@(12,13,15)[$state.size]
        }
        if([Corevia.Skin]::Active){
            [Corevia.Skin]::StyleChild($w)
            $w.FindName('Sun').Content=[Corevia.Look]::Current.DisplayName
            foreach($b in $w.FindName('Menu').Children){
                if($state.active -and $b.Tag.Id -eq $state.active.Id){
                    $b.Background=[Corevia.Skin]::Elevated;$b.BorderBrush=[Corevia.Skin]::Highlight
                    $b.Content.Foreground=[Corevia.Skin]::Highlight
                }
            }
        }
        $w.FindName('Rows').RowHeight=@(25,32,42)[$state.size]
        & $place
    }
    $syncPins={
        $idx=if($state.active){[array]::IndexOf($state.pins,$state.active.Id)}else{-1}
        $w.FindName('Prior').IsEnabled=$idx -gt 0
        $w.FindName('Next').IsEnabled=$idx -ge 0 -and $idx -lt ($state.pins.Count-1)
        $w.FindName('Pin').ToolTip=if($idx -ge 0){'Scoate din favorite'}else{'Adaugă la favorite'}
    }
    $movePin={
        param($delta)
        if(!$state.active -or $state.job){return}
        $index=[array]::IndexOf($state.pins,$state.active.Id);$dest=$index+$delta
        if($index -lt 0 -or $dest -lt 0 -or $dest -ge $state.pins.Count){return}
        $item=$state.active
        $state.pins[$dest],$state.pins[$index]=$state.pins[$index],$state.pins[$dest]
        & $build;& $select $item;& $save
    }
    $select={
        param($item)
        if(!$item){return}
        $state.active=$item
        & $syncPins
        $w.FindName('TypeBadge').Background=if($item.Write -or $item.Id -in 'Gpu','Sensors'){'#71391B'}else{[Corevia.Skin]::Elevated}
        $w.FindName('ActionType').Text=if($item.Id -in 'RecordPC','RecordNet','Wan'){'MONITORIZARE'}elseif($item.Id -eq 'BackupUser'){'COPIERE'}elseif($item.Write){'CONFIRMARE'}elseif($item.Id -in 'Gpu','Sensors'){'SARCINĂ  •  15 s'}elseif($item.Local){'DESCHIDE'}else{'CITIRE'}
        $w.FindName('Choice').Text=$item.Name
        $w.FindName('Guide').Text=$item.Hint
        $w.FindName('Label').Text=$item.Label
        $w.FindName('Input').Text=$item.Default
        $w.FindName('Entry').Visibility=if($item.Label){'Visible'}else{'Collapsed'}
        $w.FindName('Run').Content=if($item.Write -or $item.Id -in 'RecordPC','RecordNet','Wan','BackupUser'){'Verifică și confirmă'}elseif($item.Id -in 'Gpu','Sensors'){'Confirmă testul'}elseif($item.Local){'Deschide'}else{'Rulează'}
        $w.FindName('Pin').Content=if($state.pins -contains $item.Id){'★'}else{'☆'}
        foreach($b in $w.FindName('Menu').Children){
            $chosen=$b.Tag.Id -eq $item.Id
            $b.Background=if($chosen){[Corevia.Skin]::Elevated}else{[Corevia.Skin]::Tile}
            $b.BorderBrush=if($chosen){[Corevia.Skin]::Highlight}else{[Corevia.Skin]::LineColor}
            $b.Content.Foreground=if($chosen){[Corevia.Skin]::Highlight}else{[Corevia.Skin]::Ink}
        }
        if($state.motion -and [Corevia.Look]::Current.Motion -and !$Check -and [Windows.SystemParameters]::ClientAreaAnimation){
            $w.FindName('Choice').BeginAnimation([Windows.UIElement]::OpacityProperty,[Windows.Media.Animation.DoubleAnimation]::new(.45,1.0,[Windows.Duration]::new([timespan]::FromMilliseconds(140))))
        }
    }
    $build={
        $menu=$w.FindName('Menu');$menu.Children.Clear();$w.FindName('NavScroll').ScrollToHome()
        $query=$w.FindName('Query').Text.Trim()
        $w.FindName('Watermark').Visibility=if($w.FindName('Query').Text.Length){'Collapsed'}else{'Visible'}
        foreach($item in @($Commands|Sort-Object @{Expression={if($state.filter -eq 2){[array]::IndexOf($state.recent,$_.Id)}elseif($_.Id -in $state.pins){[array]::IndexOf($state.pins,$_.Id)}elseif($_.Id -eq $state.last){500}else{501}}},@{Expression={[array]::IndexOf($Commands,$_)}})){
            if(($state.filter -eq 1 -and $item.Id -notin $state.pins) -or ($state.filter -eq 2 -and $item.Id -notin $state.recent)){continue}
            if([Globalization.CultureInfo]::CurrentCulture.CompareInfo.IndexOf(($item.Name+' '+[Corevia.FieldLanguage]::Translate($item.Name)),$query,([Globalization.CompareOptions]::IgnoreCase -bor [Globalization.CompareOptions]::IgnoreNonSpace)) -lt 0){continue}
            $b=[Windows.Controls.Button]::new();$b.Tag=$item;$b.ToolTip=$item.Hint
            $prefix=if($item.Id -in $state.pins){'★  '}elseif($item.Id -eq $state.last){'↻  '}else{''}
            $title=[Windows.Controls.TextBlock]::new();$title.Text=$prefix+$item.Name;$title.Margin=0;$title.TextWrapping='Wrap';$title.Foreground='White';$b.Content=$title
            $b.Add_Click({param($source,$evt)& $select $source.Tag;if($state.narrow){$state.hidden=$true;& $place;$w.FindName('Run').Focus()|Out-Null;$w.FindName('Choice').BringIntoView()}})
            [void]$menu.Children.Add($b)
        }
        & $apply
        $w.FindName('Run').IsEnabled=$menu.Children.Count -gt 0
        $w.FindName('Found').Text="$($menu.Children.Count) / $($Commands.Count)"
        $w.FindName('Pin').IsEnabled=$menu.Children.Count -gt 0
        if($menu.Children.Count){& $select $menu.Children[0].Tag}
        else{
            $state.active=$null
            & $syncPins
            $w.FindName('Pin').Content='☆'
            $w.FindName('Input').Clear()
            $w.FindName('Run').Content='Rulează'
            $w.FindName('Choice').Text='Nicio comandă găsită'
            $w.FindName('Guide').Text=if($query){'Șterge căutarea pentru a reveni.'}elseif($state.filter -eq 1){'Adaugă comenzi la favorite cu ☆ sau schimbă filtrul.'}else{'Comenzile folosite vor apărea aici. Schimbă filtrul pentru a vedea toate comenzile.'}
            $w.FindName('Entry').Visibility='Collapsed';$w.FindName('ActionType').Text='—'}
    }
    & $apply;& $build
    $w.FindName('Query').Add_TextChanged($build)
    $w.Add_PreviewKeyDown({
        param($sender,$eventArgs)
        if($state.job){return}
        $search=$w.FindName('Query')
        if($eventArgs.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control'){
            $state.hidden=$false;& $place
            $search.BringIntoView();[void]$search.Focus();$search.SelectAll()
            $eventArgs.Handled=$true
        }elseif($eventArgs.Key -eq 'Escape' -and $search.IsKeyboardFocused -and $search.Text.Length){
            $search.Clear();$eventArgs.Handled=$true
        }
    })
    $w.FindName('Query').Add_KeyDown({param($src,$e)if($e.Key -eq 'Return' -and $w.FindName('Run').IsEnabled){if($state.narrow){$state.hidden=$true;& $place};$w.FindName('Run').Focus()|Out-Null}})
    $w.FindName('Pin').Add_Click({
        $item=$state.active
        if($item.Id -in $state.pins){$state.pins=@($state.pins|Where-Object {$_ -ne $item.Id})}else{$state.pins+=@($item.Id)}
        & $build;if($w.FindName('Menu').Children.Count -and $state.filter -ne 1){& $select $item};& $save
    })
    $w.FindName('Sun').Add_Click({
        if($Check){return}
        if([Corevia.Skin]::Edit($w)){
            Set-WorkspaceLook
            & $apply
        }
    })
    $w.FindName('Density').Add_Click({$state.size=($state.size+1)%3;& $apply;& $save})
    $w.FindName('Drawer').Add_Click({$state.hidden=!$state.hidden;& $place;if(!$state.hidden){$w.FindName('Query').BringIntoView();[void]$w.FindName('Query').Focus()}})
    $w.FindName('Prior').Add_Click({& $movePin -1})
    $w.FindName('Next').Add_Click({& $movePin 1})
    $w.FindName('Filter').Add_Click({
        $state.filter=($state.filter+1)%3
        $w.FindName('Filter').Content=@('Toate','Favorite','Recente')[$state.filter]
        & $build
    })
    $w.FindName('PgUp').Add_Click({$w.FindName('NavScroll').PageUp()})
    $w.FindName('PgDown').Add_Click({$w.FindName('NavScroll').PageDown()})
    $w.FindName('NavScroll').Add_ScrollChanged({param($sc,$evt)
        $w.FindName('Position').Text=if($sc.ScrollableHeight -gt 0){"$([int](100*$sc.VerticalOffset/$sc.ScrollableHeight)) %"}else{''}
    })
    $w.FindName('Motion').Add_Click({$state.motion=!$state.motion;& $apply;& $save})
    $timer=[Windows.Threading.DispatcherTimer]::new();$timer.Interval=[timespan]::FromMilliseconds(230)
    $stop={
        if($state.job -and !$state.job.InvocationStateInfo.State.Equals([Management.Automation.PSInvocationState]::Completed) -and !$state.stopping -and !$state.active.Write){
            try{$state.stopHandle=$state.job.BeginStop($null,$null);$state.stopping=$true}catch{}
        }
    }
    $w.FindName('StopJob').Add_Click($stop)
    $lock={
        param($running)
        foreach($key in 'Run','Input','Menu','Pin','Query','Filter','Prior','Next'){$w.FindName($key).IsEnabled=!$running}
        if(!$running){& $syncPins}
        $w.FindName('StopJob').IsEnabled=$running -and !$state.active.Write
        $w.FindName('Busy').Value=0
        $w.FindName('Busy').IsIndeterminate=$running
    }
    $w.FindName('Run').Add_Click({
        $cmd=$state.active;$status=$w.FindName('Status')
        try{
            if($state.job -or !$cmd){return}
            if(!$Check -and (Get-Variable Studio -Scope Script -ErrorAction Ignore) -and $script:Studio.Paused -contains $cmd.Id){
                $status.Text=DeskText 'Paused in Recovery Center' 'Suspendat în Recuperare'
                return
            }
            $ps=$null
            $entry=$w.FindName('Input').Text.Trim();$selected=$w.FindName('Rows').SelectedItem
            $state.last=$cmd.Id
            if($cmd.Write -or $cmd.Id -in 'Gpu','Sensors','RecordPC','BackupUser'){
                if($cmd.Source -and ($cmd.Source -ne $state.source -or !$selected)){throw 'Citește mai întâi lista indicată și selectează un rând.'}
                $detail=if($cmd.Source){($selected|Format-List|Out-String -Width 140)}else{''}
                if([Corevia.FieldLanguage]::Show($w,"$($cmd.Hint)`n$($cmd.Label) $entry`n$detail`nContinui?",$cmd.Name,'YesNo','Warning','No') -ne 'Yes'){return}
            }
            $state.recent=@($cmd.Id)+@($state.recent|Where-Object {$_ -ne $cmd.Id}|Select-Object -First 7)
            $state.timeout=$false;$state.pending=$cmd.Id;& $save
            if($cmd.Local){$state.pending=''; & $save;& $cmd.Local $entry $selected;return}
            $state.progress=[hashtable]::Synchronized(@{Total=0;Heartbeat=-1;Hint='';Samples=@()})
            $state.plotTime=-1;$w.FindName('Trace').Visibility='Collapsed'
            $ps=[powershell]::Create()
            [void]$ps.AddScript($Runner.ToString()).AddArgument($Root).AddArgument($cmd.Id).AddArgument($entry).AddArgument($selected).AddArgument($Context).AddArgument($state.progress)
            $state.handle=$ps.BeginInvoke();$state.job=$ps;$state.stopping=$false
            $state.watch=[diagnostics.stopwatch]::StartNew()
            $status.Text='Pornire…';& $lock $true;$timer.Start()
        }catch{if($ps -and !$state.job){$ps.Dispose()};$status.Text=$_.Exception.Message}
    })
    $timer.Add_Tick({
        $status=$w.FindName('Status');$elapsed=[int]$state.watch.Elapsed.TotalSeconds
        $status.Text="$($state.active.Name)   /   $elapsed s"
        $timer.Interval=[timespan]::FromMilliseconds($(if($state.motion){260}else{850}))
        $p=$state.progress
        if($p.Total){
            $w.FindName('Busy').IsIndeterminate=$false
            $w.FindName('Busy').Value=[math]::Min(100.0,100*$elapsed/$p.Total)
            $status.Text+=" / $($p.Total) s    $($p.Hint)"
            if($state.plotTime -ne $p.Heartbeat){
                Show-TracePlot $w $p.Samples $state.zoom
                $state.plotTime=$p.Heartbeat
            }
            if($elapsed-$p.Heartbeat -gt 120){& $stop}
        }elseif($p.Hint){$status.Text+='   /   '+$p.Hint}
        if($elapsed -gt 100 -and $state.active.Id -notin 'BackupUser','RecordPC','RecordNet'){$state.timeout=$true;& $stop;$status.Text='Durata estimată depășită. Se așteaptă închiderea sigură…'}
        if(!$state.handle.IsCompleted -or ($state.stopping -and !$state.stopHandle.IsCompleted)){return}
        $timer.Stop()
        try{
            if($state.stopping){$state.job.EndStop($state.stopHandle);$status.Text='Oprit. Rezultatele anterioare nu au fost modificate.'}
            else{
                $res=$state.job.EndInvoke($state.handle)
                if(!$res.Count){throw 'Verificarea nu a returnat date.'}
                $result=$res[-1]
                $state.source=$state.active.Id
                $w.FindName('ResultTitle').Visibility='Visible'
                $w.FindName('ResultTitle').Text="REZULTAT   /   $($state.active.Name)    •    $(Get-Date -Format HH:mm:ss)"
                $rows=@($result.Rows|Where-Object {$null -ne $_})
                $w.FindName('Rows').ItemsSource=$rows
                $w.FindName('Rows').Visibility=if($rows.Count){'Visible'}else{'Collapsed'}
                $w.FindName('Summary').Text=$result.Message
                $status.Text="Terminat   /   $elapsed s   •   $($rows.Count) rezultate"
            }
        }catch{
            if(!$Check){
                try{
                    if(Get-Command Register-DeskError96 -ErrorAction Ignore){Register-DeskError96 $_}
                    $log=Join-Path $Root 'Logs'
                    [void][IO.Directory]::CreateDirectory($log)
                    $file=Join-Path $log 'field-errors.log'
                    $safe="{0:o} {1} {2}" -f (Get-Date),$state.active.Id,$_.Exception.GetBaseException().GetType().Name
                    if([IO.File]::Exists($file) -and (Get-Item $file).Length -gt 256KB){[IO.File]::WriteAllText($file,'')}
                    [IO.File]::AppendAllText($file,$safe+[Environment]::NewLine)
                }catch{}
            }
            $status.Text="Operație nereușită: $($_.Exception.GetBaseException().Message)"}
        finally{$state.job.Dispose();$state.job=$null;$state.pending=''; & $save;& $lock $false}
        if($state.closing){$w.Close()}
    })
    $w.Add_Closing({param($source,$evt)
        if($state.job){$evt.Cancel=$true;$state.closing=$true;$w.FindName('Status').Text='Se închide după terminarea operației…';& $stop}
    })
    if($Check){
        $catalog=Get-Variable Desk -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        if($catalog){
            foreach($key in $catalog.Items.Keys){
                if($key -notlike '@*' -and $key -notin $Commands.Id -and $key -notin 'Studio','Matrix','Bandwidth','PlanSave','PlanDiff','Wan'){throw "Missing dashboard tool: $key"}
            }
        }
        foreach($key in 'Sun','Density','Motion','Drawer','Drawer','Sun','Density','Sun','Density','Filter','Filter','Filter'){
            $w.FindName($key).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        }
        Show-TracePlot $w @(@{Valoare=3;Indicator='QA'},@{Valoare=6;Indicator='QA'}) 120
        if($w.FindName('Series').Children.Count -ne 3){throw 'Grafic invalid.'}
        $w.Opacity=0;$w.ShowInTaskbar=$false;$w.Show()
        if($script:UiSnapshotPath -and $Heading -like 'PC *'){
            $w.Width=1150;$w.Height=805;$w.UpdateLayout()
            $cmd=$w.FindName('Menu').Children|Where-Object {$_.Tag.Id -eq 'RecordPC'}|Select-Object -First 1
            $cmd.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
            $sample=@(foreach($v in 15,21,24,17,14,25,63,46,26,38,19,21,39,58,79,43,32,28,21,27,19,23,17,46,38,35,20,22,18,16){@{Valoare=$v;Indicator='CPU %'}})
            Show-TracePlot $w $sample 120
            $w.FindName('Status').Text='Exemplu demonstrativ  /  CPU'
            $w.UpdateLayout()
            Save-DemoPanel $w 'field-mode'
        }
        $queryBox=$w.FindName('Query')
        $queryBox.Text='__QA_NO_MATCH__'
        if($state.active -or $w.FindName('Run').IsEnabled -or $w.FindName('Prior').IsEnabled -or $w.FindName('Next').IsEnabled){throw 'Selecție rămasă după filtrare.'}
        $queryBox.Clear()
        $entries=@($w.FindName('Menu').Children)
        $savedPins=$state.pins
        $state.pins=@($entries[0].Tag.Id,$entries[1].Tag.Id)
        & $select $entries[0].Tag
        if($w.FindName('Prior').IsEnabled -or !$w.FindName('Next').IsEnabled){throw 'Ordine favorite invalidă.'}
        & $movePin 1
        if(!$w.FindName('Prior').IsEnabled -or $w.FindName('Next').IsEnabled){throw 'Reordonare invalidă.'}
        $state.pins=$savedPins;& $build
        $entries=@($w.FindName('Menu').Children)
        if(!$entries.Count -or $entries.Count -ne $Commands.Count){throw 'Meniu incomplet.'}
        foreach($pair in @(@(610,395),@(1150,760))){
            $w.Width=$pair[0];$w.Height=$pair[1];$w.UpdateLayout()
            foreach($entryButton in $entries){
                $state.hidden=$false;& $place
                $entryButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
                $w.UpdateLayout()
                $expected=$entryButton.Tag
                if($state.active.Id -ne $expected.Id -or $w.FindName('Choice').Text -ne $expected.Name -or ($w.FindName('Entry').Visibility -eq 'Visible') -ne [bool]$expected.Label -or $w.FindName('Run').ActualWidth -lt 30){throw "Panou incomplet: $($expected.Id) / $pair"}
            }
        }
        $state.hidden=$false;& $place
        Write-Host "Field Mode: $($entries.Count) comenzi / compact + desktop"
        foreach($size in Get-FieldSizeMatrix){
            $w.Width=$size[0];$w.Height=$size[1];$w.UpdateLayout()
            foreach($b in $w.FindName('Menu').Children){
                if($b.ActualWidth -le 0 -or $b.TranslatePoint([Windows.Point]::new(0,0),$w).X+$b.ActualWidth -gt $w.ActualWidth+1){throw "Buton tăiat: $($b.Content)"}
            }
        }
        $w.Width=610;$w.Height=395;$w.UpdateLayout()
        $probe=if($Heading -like 'PC *'){'Space'}elseif($Heading -like 'CCTV *'){'Estimate'}else{'Find'}
        $button=$w.FindName('Menu').Children|Where-Object {$_.Tag.Id -eq $probe}|Select-Object -First 1
        if(!$button){throw "Comandă absentă: $probe"}
        $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        if($probe -eq 'Space'){$w.FindName('Input').Text=Join-Path $Root 'Core'}
        if($probe -eq 'Find' -and !$Context.Demo){throw 'Se testează doar pe date simulate.'}
        $w.FindName('Run').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $wait=[diagnostics.stopwatch]::StartNew()
        while($state.job -and $wait.Elapsed.TotalSeconds -lt 12){
            $null=$w.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            Start-Sleep -Milliseconds 25
        }
        if($state.narrow -and $w.FindName('Rail').Visibility -ne 'Collapsed'){throw 'Meniul nu s-a restrâns.'}
        if($state.job -or $state.source -ne $probe -or !$w.FindName('Rows').Items.Count){throw "$probe / $($w.FindName('Status').Text)"}
        $w.Close();return
    }
    $request=Get-Variable DeskRequest -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    if($request){
        $wanted=$Commands|Where-Object Id -eq $request|Select-Object -First 1
        if(!$wanted){[void][Corevia.FieldLanguage]::Show('Indisponibil în modul actual.');return}
        & $select $wanted
        $w.FindName('Choice').BringIntoView()
    }
    $w.FindName('Query').Focus()|Out-Null
    [void]$w.ShowDialog()
    & $save
}

function New-FieldCommand($Id,$Name,$Hint,$Label='',$Default='',[switch]$Write,$Source='',[scriptblock]$Local=$null){
    [pscustomobject]@{Id=$Id;Name=$Name;Hint=$Hint;Label=$Label;Default=$Default;Write=[bool]$Write;Source=$Source;Local=$Local}
}

function Invoke-FieldEndurance($View,[string]$Label,[scriptblock]$Cycle,[int]$Seconds){
    if(!$Seconds){return}
    $process=[Diagnostics.Process]::GetCurrentProcess()
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $sizes=@(Get-FieldSizeMatrix)
    $iteration=0;$sampleAt=0;$maxDelay=0;$peak=0;$handlePeak=0
    $cpuStart=$process.TotalProcessorTime.TotalSeconds
    try{
        while($watch.Elapsed.TotalSeconds -lt $Seconds){
            $before=$watch.ElapsedMilliseconds
            if($iteration%6 -eq 0){
                $size=$sizes[([int]($iteration/6)%$sizes.Count)]
                $View.Width=$size[0];$View.Height=$size[1]
            }
            & $Cycle $iteration
            if($script:Desk -and $script:Desk.Test){
                switch($iteration%36){
                    0 {Set-DeskVisible $true}
                    1 {$script:Desk.Search.Text='a';Move-DeskCursor 1}
                    2 {
                        $script:Desk.Search.Clear();Invoke-DeskRoute 'shield'
                        if(!$script:Desk.Private -or $script:Desk.Back.IsEnabled -or $script:Desk.Search.IsEnabled){throw 'Presentation guard'}
                    }
                    3 {Invoke-DeskRoute 'shield';Set-DeskVisible $false}
                }
            }
            $View.UpdateLayout()
            [void]$View.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            $delay=$watch.ElapsedMilliseconds-$before
            if($delay -gt $maxDelay){$maxDelay=$delay}
            if($delay -gt 10000){throw "UI blocat: $delay ms"}
            $iteration++
            if($watch.Elapsed.TotalSeconds -ge $sampleAt){
                $process.Refresh()
                $mb=[math]::Round($process.PrivateMemorySize64/1MB)
                $peak=[math]::Max([double]$peak,$mb)
                $handlePeak=[math]::Max($handlePeak,$process.HandleCount)
                "$Label t=$([int]$watch.Elapsed.TotalSeconds) cycles=$iteration privateMB=$mb handles=$($process.HandleCount)"
                $sampleAt+=if($Seconds -le 600){10}else{30}
            }
            Start-Sleep -Milliseconds 220
        }
        $process.Refresh()
        $peak=[math]::Max([double]$peak,[math]::Round($process.PrivateMemorySize64/1MB))
        $handlePeak=[math]::Max($handlePeak,$process.HandleCount)
        # A timed run can end on any frame, including the private preview.
        if($script:Desk -and $script:Desk.Test){
            if($script:Desk.Private){
                if($script:Desk.Back.IsEnabled -or $script:Desk.Tools.Children[0].Children[1].IsEnabled){throw 'Presentation guard at shutdown'}
                Invoke-DeskRoute 'shield'
            }
            $script:Desk.Search.Clear()
            Set-DeskVisible $false
            if($script:Desk.Private -or $script:Desk.Cover.IsVisible){throw 'Endurance teardown'}
        }
        $avgCpu=[int](1000*($process.TotalProcessorTime.TotalSeconds-$cpuStart)/[Environment]::ProcessorCount/$watch.Elapsed.TotalSeconds)
        "SOAK_OK $Label seconds=$([int]$watch.Elapsed.TotalSeconds) cycles=$iteration peakMB=$peak peakHandles=$handlePeak finalMB=$([math]::Round($process.PrivateMemorySize64/1MB)) finalHandles=$($process.HandleCount) maxCycleMs=$maxDelay cpuPermille=$avgCpu"
    }finally{$process.Dispose()}
}

function Invoke-TraceSeries($Progress,$Folder,[int]$Minutes,[scriptblock]$Read,[switch]$Test){
    if($Minutes -notin 5,15,30,60,120,480,1440,2880){throw 'Durată permisă: 5, 15, 30, 60, 120, 480, 1440 sau 2880 minute.'}
    $dir=Join-Path $Folder 'BlackBox'
    [void][IO.Directory]::CreateDirectory($dir)
    $path=Join-Path $dir ("{0:yyyyMMdd-HHmmss}-{1}.jsonl" -f (Get-Date),[guid]::NewGuid().ToString('N').Substring(0,8))
    $writer=[IO.StreamWriter]::new($path,$false,[Text.UTF8Encoding]::new($false))
    $rows=[Collections.Generic.Queue[object]]::new()
    $timer=[diagnostics.stopwatch]::StartNew()
    $Progress.Total=$Minutes*60
    try{
        $writer.AutoFlush=$true
        do{
            $sample=& $Read
            if(!$sample -or $sample -is [array]){throw 'Citire invalidă.'}
            $writer.WriteLine(($sample|ConvertTo-Json -Compress -Depth 4))
            $rows.Enqueue($sample)
            if($rows.Count -gt 120){[void]$rows.Dequeue()}
            $Progress.Samples=$rows.ToArray()
            $Progress.Hint="Înregistrare locală • $([IO.Path]::GetFileName($path))"
            $Progress.Heartbeat=$timer.Elapsed.TotalSeconds
            if($Test){break}
            Start-Sleep -Seconds 10
        }while($timer.Elapsed.TotalSeconds -lt $Minutes*60)
        @{Rows=$rows.ToArray();Message="Ultimele 120 de citiri. Seria completă: $path"}
    }finally{$writer.Dispose()}
}
function Show-TracePlot($Window,$Series,$Count){
    $canvas=$Window.FindName('Series')
    $canvas.Children.Clear()
    $data=@($Series|Select-Object -Last $Count)
    if(!$data.Count){return}
    $peak=1.0
    foreach($row in $data){if($null -ne $row.Valoare){$peak=[math]::Max($peak,[double]$row.Valoare)}}
    $prev=$null
    for($i=0;$i -lt $data.Count;$i++){
        $row=$data[$i]
        $x=8+584*$i/[math]::Max(1,($data.Count-1))
        $y=86-74*[double]$row.Valoare/$peak
        if($null -eq $row.Valoare){$prev=$null}
        if($prev){
            $line=[Windows.Shapes.Line]::new();$line.X1=$prev.X;$line.X2=$x;$line.Y1=$prev.Y;$line.Y2=$y
            $line.Stroke=[Corevia.Skin]::Highlight;$line.StrokeThickness=2
            [void]$canvas.Children.Add($line)
        }
        $dot=[Windows.Shapes.Ellipse]::new();$dot.Width=8;$dot.Height=8
        $dot.Fill=if($null -ne $row.Valoare){[Corevia.Skin]::Highlight}else{'#FF617E'}
        $dot.ToolTip=($row|Format-List|Out-String).Trim()
        [Windows.Controls.Canvas]::SetLeft($dot,$x-4);[Windows.Controls.Canvas]::SetTop($dot,$y-4)
        [void]$canvas.Children.Add($dot)
        if($null -ne $row.Valoare){$prev=@{X=$x;Y=$y}}
    }
    $Window.FindName('TraceCaption').Text="$($data[-1].Indicator)    /    $($data.Count) citiri    •    maxim $peak"
    $Window.FindName('Trace').Visibility='Visible'
}
