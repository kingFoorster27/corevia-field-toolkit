function Get-PCMCrashPattern($Events,$Related){
    foreach($group in @($Events|Group-Object Interpretare|Sort-Object Count -Descending)){
        $last=$group.Group|Sort-Object Data -Descending|Select-Object -First 1
        $matchesNear=@($Related|Where-Object{[math]::Abs(($_.TimeCreated-$last.Data).TotalMinutes) -le 10}|ForEach-Object{"$($_.ProviderName) #$($_.Id)"}|Sort-Object -Unique)
        "$($group.Count) × $($group.Name)   /   Ultima dată: $($last.Data.ToString('dd.MM.yyyy HH:mm'))   /   ±10 min: $(if($matchesNear){$matchesNear -join ', '}else{'fără evenimente asociate'})"
    }
}
function Get-PCMCellStatus($Design,$Full,$Cycles){
    if($Design -le 0 -or $Full -le 0 -or $Design -ge 4294967295 -or $Full -ge 4294967295){return 'Capacitate indisponibilă.'}
    $ratio=[math]::Round(100*$Full/$Design,1)
    "$Full / $Design mWh   •   $ratio% din capacitatea inițială   •   uzură estimată: $([math]::Max(0.0,100.0-$ratio))%   •   cicluri: $(if($null -eq $Cycles -or $Cycles -eq 4294967295){'—'}else{$Cycles})"
}
function Get-PCMBatteryBrief {
    $design=@(Get-CimInstance BatteryStaticData -Namespace root\wmi -OperationTimeoutSec 5 -ErrorAction SilentlyContinue)
    $full=@(Get-CimInstance BatteryFullChargedCapacity -Namespace root\wmi -OperationTimeoutSec 5 -ErrorAction SilentlyContinue)
    $cycles=@(Get-CimInstance BatteryCycleCount -Namespace root\wmi -OperationTimeoutSec 5 -ErrorAction SilentlyContinue)
    foreach($cell in $design){
        $capacity=$full|Where-Object InstanceName -eq $cell.InstanceName|Select-Object -First 1
        $count=$cycles|Where-Object InstanceName -eq $cell.InstanceName|Select-Object -First 1
        "$($cell.DeviceName)   /   $(Get-PCMCellStatus $cell.DesignedCapacity $capacity.FullChargedCapacity $count.CycleCount)"
    }
    if(!$design){'Windows nu raportează capacitatea bateriei. Pe desktop este normal.'}
}
function Read-PCMTemperatures($Root,$Level){
    $items=@()
    if($Level -eq 'Full'){
        $hw=Initialize-PCMSensorComputer $Root
        if($hw){
            try{$items=@(Get-PCMSensorSnapshot $hw|Where-Object {$_.Tip -eq 'Temperature' -and $_.Valoare -gt -30 -and $_.Valoare -lt 150}|ForEach-Object{
                [pscustomobject]@{Senzor="$($_.Hardware) · $($_.Senzor)";Celsius=$_.Valoare}
            })}finally{$hw.Close()}
        }
    }
    if(!$items.Count){
        foreach($disk in Get-PhysicalDisk -ErrorAction SilentlyContinue){
            try{
                $d=$disk|Get-StorageReliabilityCounter -ErrorAction Stop
                if($d.Temperature -gt 0 -and $d.Temperature -lt 150){$items+=[pscustomobject]@{Senzor="$($disk.FriendlyName) · disc $($disk.DeviceId)";Celsius=$d.Temperature}}
            }catch{}
        }
    }
    $items
}
function Test-PCMBuffer {
    $rng=[Random]::new(947)
    $source=[byte[]]::new(1MB);$buffer=[byte[]]::new(32MB)
    $rng.NextBytes($source)
    $hash=[Security.Cryptography.SHA256]::Create()
    try{
        $expected=[Convert]::ToBase64String($hash.ComputeHash($source))
        for($offset=0;$offset -lt $buffer.Length;$offset+=$source.Length){[Buffer]::BlockCopy($source,0,$buffer,$offset,$source.Length)}
        for($offset=0;$offset -lt $buffer.Length;$offset+=$source.Length){
            if($expected -ne [Convert]::ToBase64String($hash.ComputeHash($buffer,$offset,$source.Length))){throw 'Date diferite la recitirea bufferului. Repetă testul cu Windows Memory Diagnostic.'}
        }
        '32 MiB scriși și verificați în memoria procesului. Fără diferențe. Acest test nu exclude un defect RAM.'
    }finally{$hash.Dispose()}
}
function Get-PCMDiskBrief {
    $disks=@(Get-PhysicalDisk -ErrorAction Stop)
    if(!$disks.Count){return 'Nu au fost raportate discuri fizice.'}
    foreach($disk in $disks){
        $c=$null
        try{$c=$disk|Get-StorageReliabilityCounter -ErrorAction Stop}catch{}
        $wear=if($null -ne $c.Wear -and $c.Wear -le 100){"$($c.Wear)%"}else{'—'}
        $fail=if($null -ne $c.ReadErrorsUncorrected){$c.ReadErrorsUncorrected}else{'—'}
        "$($disk.FriendlyName)   /   $($disk.MediaType)   •   stare: $($disk.HealthStatus)   •   uzură: $wear   •   erori de citire necorectate: $fail"
    }
    $last=Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-MemoryDiagnostics-Results'} -MaxEvents 1 -ErrorAction SilentlyContinue
    if($last){"RAM • ultimul test Windows ($($last.TimeCreated)): $($last.Message)"}
}
function Get-PCMIncidentBrief {
    $since=(Get-Date).AddDays(-60)
    $events=@(Get-WinEvent -FilterHashtable @{LogName='System';Id=1001;StartTime=$since} -MaxEvents 200 -ErrorAction SilentlyContinue|Where-Object ProviderName -match 'BugCheck|WER-SystemErrorReporting'|ForEach-Object{
        [pscustomobject]@{Data=$_.TimeCreated;Interpretare=Resolve-PCMStopCode ([string]$_.Message)}
    })
    $related=@(Get-WinEvent -FilterHashtable @{LogName='System';Id=@(7,17,18,19,41,51,129,153,4101);StartTime=$since} -MaxEvents 500 -ErrorAction SilentlyContinue|Where-Object ProviderName -match 'WHEA|^disk$|Kernel-Power|storahci|stornvme|Display')
    if(!$events){'Niciun BugCheck disponibil în jurnalul System în ultimele 60 zile.'}
    else{Get-PCMCrashPattern $events $related}
}
function Show-PCMHealthDesk([switch]$Check){
    if($script:Worker){Show-PCMToast 'Așteaptă finalizarea operației active.' Warning;return}
    $script:DisableCoreviaTransitions=$script:Settings.ReducedMotion
    $content=@'
<Border Style="{StaticResource Block}"><StackPanel>
<TextBlock Name="Overview" Style="{StaticResource Section}"/>
<TextBlock Text="Citire locală • Fără modificări de sistem. Alege verificarea potrivită sau rulează rezumatul."/>
<WrapPanel><Button Name="All" Content="Verifică stația" Background="#087767"/><Button Name="Battery" Content="Baterie"/><Button Name="Incidents" Content="BSOD · 60 zile"/><Button Name="Temp" Content="Monitorizează °C"/><Button Name="StopWatch" Content="Oprește"/></WrapPanel>
<TextBlock Name="Feedback" Text="Pregătit" Foreground="#A0D1F2"/>
</StackPanel></Border>
<Border Style="{StaticResource Block}"><StackPanel>
<TextBlock Text="Temperaturi   /   senzori disponibili" Style="{StaticResource Section}"/>
<TextBlock Name="Thermals" Text="Senzori Windows pentru discuri. FULL poate folosi și Libre Hardware Monitor local pentru CPU și GPU."/>
<Canvas Name="Spark" Height="56" Background="#091C2D" ClipToBounds="True"/>
<DataGrid Name="Sensors" Visibility="Collapsed" MaxHeight="148" ColumnWidth="*"/>
</StackPanel></Border>
<Border Style="{StaticResource Block}"><StackPanel>
<TextBlock Text="1   /   Verifică SSD și RAM" Style="{StaticResource Section}"/>
<TextBlock Text="Salvează lucrul. Citește mai întâi starea discurilor. Dacă există erori, verifică backupul înainte de teste suplimentare."/>
<WrapPanel><Button Name="Disk" Content="1. Stare SSD și HDD"/><Button Name="Buffer" Content="2. Test rapid RAM"/><Button Name="Deep" Content="SMART detaliat · FULL"/><Button Name="Memory" Content="Diagnostic Windows…"/></WrapPanel>
<TextBlock Name="DiskInfo" Text="Datele de uzură nu sunt disponibile pe toate controllerele."/>
<TextBlock Name="RamInfo" Text="Testul rapid verifică doar bufferul aplicației. Testul Windows implică restart și se programează separat."/>
</StackPanel></Border>
<Border Style="{StaticResource Block}"><StackPanel><TextBlock Text="2   /   Baterie laptop" Style="{StaticResource Section}"/><TextBlock Name="CellInfo" Text="Compară energia la încărcare completă cu cea proiectată."/></StackPanel></Border>
<Border Style="{StaticResource Block}"><StackPanel><TextBlock Text="3   /   Incidente BSOD" Style="{StaticResource Section}"/><TextBlock Text="Grupare după cod și corelare temporală cu evenimente disc, alimentare, video și WHEA. Coincidența nu dovedește cauza."/><TextBlock Name="IncidentInfo" Text="Alege BSOD pentru verificare."/><Button Name="Dumps" HorizontalAlignment="Left" Content="Analizează și dumpurile"/></StackPanel></Border>
'@
    $w=New-CoreviaDarkWindow $script:Window $script:ToolRoot 'Sănătate PC' $content
    $w.FindName('Overview').Text="$env:COMPUTERNAME    /    $Edition    •    $(if($script:CurrentReport){$script:CurrentReport.OverallStatus}else{'Fără audit'})"
    $state=@{Job=$null;Stream=$false;Samples=@();Peak=@{};Next=Get-Date;Start=Get-Date;Closing=$false}
    $timer=[Windows.Threading.DispatcherTimer]::new();$timer.Interval=[timespan]::FromMilliseconds(300)
    $info=$w.FindName('Feedback')
    $actions='All','Battery','Incidents','Temp','Disk','Buffer','Deep','Memory','Dumps'
    $busy={
        param($running)
        foreach($key in $actions){$w.FindName($key).IsEnabled=(!$running -and ($key -ne 'Deep' -or $script:Edition -eq 'Full'))}
        $w.FindName('StopWatch').IsEnabled=$running
    }
    $start={
        param($mode)
        if($state.Job){return}
        $ps=[PowerShell]::Create()
        try{
            $null=$ps.AddScript({
                param($root,$mode,$level)
                . (Join-Path $root 'Core\DiagnosticEngine.ps1')
                . (Join-Path $root 'Core\HealthDesk.ps1')
                $response=@{}
                foreach($task in $(if($mode -eq 'All'){'Disk','Battery','Incidents'}else{$mode})){
                    try{
                        switch($task){
                            'Disk'{$response.DiskInfo=@(Get-PCMDiskBrief) -join "`n"}
                            'Battery'{$response.CellInfo=@(Get-PCMBatteryBrief) -join "`n"}
                            'Incidents'{$response.IncidentInfo=@(Get-PCMIncidentBrief) -join "`n"}
                            'Buffer'{$response.RamInfo=Test-PCMBuffer}
                            'Temp'{
                                if($level -eq 'Full'){
                                    . (Join-Path $root 'Core\Guard.ps1')
                                    $response.Temps=@(Invoke-CoreviaModule Temp @{} 35 | Where-Object {$_})
                                }else{$response.Temps=@(Read-PCMTemperatures $root $level)}
                            }
                        }
                    }catch{$response.Failure="Verificare indisponibilă: $task • $($_.Exception.Message)"}
                }
                $response
            }).AddArgument($script:ToolRoot).AddArgument($mode).AddArgument($script:Edition)
            $state.Job=@{Handle=$ps.BeginInvoke();PS=$ps;Start=Get-Date;Stop=$null}
            $info.Text='Citire în curs…';& $busy $true;$timer.Start()
        }catch{$ps.Dispose();$info.Text=$_.Exception.Message;$state.Stream=$false;& $busy $false}
    }
    $cancel={
        $state.Stream=$false
        if($state.Job -and !$state.Job.Stop -and !$state.Job.Handle.IsCompleted){$state.Job.Stop=$state.Job.PS.BeginStop($null,$null)}
    }
    $timer.Add_Tick({
        $j=$state.Job
        if(!$j){
            if($state.Stream -and (Get-Date) -ge $state.Next){& $start 'Temp'}
            elseif(!$state.Stream){$timer.Stop();& $busy $false;$info.Text='Oprit.'}
            return
        }
        if(!$j.Handle.IsCompleted -or ($j.Stop -and !$j.Stop.IsCompleted)){
            if(((Get-Date)-$j.Start).TotalSeconds -gt 50){& $cancel}
            return
        }
        try{
            if($j.Stop){$j.PS.EndStop($j.Stop);$info.Text='Oprit.';return}
            $result=$j.PS.EndInvoke($j.Handle)[-1]
            foreach($key in 'DiskInfo','RamInfo','CellInfo','IncidentInfo'){if($result.ContainsKey($key)){$w.FindName($key).Text=$result[$key]}}
            $info.Text="Ultima citire: $(Get-Date -Format HH:mm:ss)"
            if($result.Failure){$info.Text=$result.Failure;$state.Stream=$false}
            if($result.ContainsKey('Temps')){
                $rows=@(foreach($row in $result.Temps){
                    $key=$row.Senzor
                    if(!$state.Peak.ContainsKey($key) -or $state.Peak[$key] -lt $row.Celsius){$state.Peak[$key]=$row.Celsius}
                    [pscustomobject]@{Senzor=$key;'Acum °C'=$row.Celsius;'Maxim °C'=$state.Peak[$key]}
                })
                $w.FindName('Sensors').ItemsSource=$rows
                if(!$rows.Count){
                    $state.Stream=$false;$state.Samples=@()
                    $w.FindName('Spark').Children.Clear()
                    $w.FindName('Sensors').Visibility='Collapsed'
                    $w.FindName('Thermals').Text='Nu există senzori accesibili. Verifică drepturile și integrarea locală.'
                }
                else{
                    $w.FindName('Sensors').Visibility='Visible'
                    $max=($result.Temps|Measure-Object Celsius -Maximum).Maximum
                    $state.Samples=@(($state.Samples+@($max))|Select-Object -Last 60)
                    $w.FindName('Thermals').Text="Maxim curent: $max °C   •   ultimele $($state.Samples.Count) citiri   •   scală 0–120 °C"
                    $chart=$w.FindName('Spark');$chart.Children.Clear()
                    $line=[Windows.Shapes.Polyline]::new();$line.Stroke=Brush '#55E5C5';$line.StrokeThickness=2
                    $i=0;foreach($value in $state.Samples){$line.Points.Add([Windows.Point]::new(($chart.ActualWidth-4)*$i/59,54-52*$value/120));$i++}
                    $null=$chart.Children.Add($line)
                    $state.Next=(Get-Date).AddSeconds(5)
                }
            }
        }catch{$state.Stream=$false;$info.Text=$_.Exception.Message}
        finally{
            $j.PS.Dispose();$state.Job=$null
            if(!$state.Stream){$timer.Stop();& $busy $false}
            if($state.Closing){$w.Close()}
        }
    })
    & $busy $false
    foreach($key in 'All','Disk','Incidents','Battery','Temp','Buffer'){
        $w.FindName($key).Add_Click({param($source,$evt)$state.Stream=($source.Name -eq 'Temp');& $start $source.Name})
    }
    $w.FindName('StopWatch').Add_Click($cancel)
    $w.FindName('Deep').Add_Click({$w.Tag='Smart';$w.Close()})
    $w.FindName('Dumps').Add_Click({$w.Tag='Crash';$w.Close()})
    $w.FindName('Memory').Add_Click({$w.Tag='Memory';$w.Close()})
    $w.Add_Closing({param($source,$evt)& $cancel;if($state.Job){$state.Closing=$true;$evt.Cancel=$true;$info.Text='Oprire…'}else{$timer.Stop()}})
    if($Check){
        $w.ShowInTaskbar=$false;$w.Opacity=0;$w.ShowActivated=$false;$w.Show()
        try{
            $w.Width=590;$w.Height=395;$w.UpdateLayout()
            if($w.FindName('Deep').IsEnabled -ne ($script:Edition -eq 'Full')){throw 'Acces SMART incorect.'}
            & $start Buffer
            $watch=[Diagnostics.Stopwatch]::StartNew()
            while($state.Job -and $watch.Elapsed.TotalSeconds -lt 12){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 30}
            if($w.FindName('RamInfo').Text -notmatch '32 MiB'){throw "Test buffer: $($info.Text)"}
        }finally{$w.Close()}
        return
    }
    $null=$w.ShowDialog()
    if($w.Tag -eq 'Memory'){
        if(Show-PCMConfirmDialog 'Diagnostic memorie Windows' 'Salvează lucrul. Windows va cere să alegi între restart imediat și test la următoarea pornire.' 'Deschide opțiunile'){
            try{Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'mdsched.exe')}catch{Show-PCMToast $_.Exception.Message Warning}
        }
    }elseif($w.Tag){Start-PCMAdvancedDiagnostic $w.Tag}
}
