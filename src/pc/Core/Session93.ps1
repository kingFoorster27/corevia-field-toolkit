# Session controls for the three workspaces. No raw device data in diagnostic exports.
function Show-FieldEvidence {
    $s=$script:Studio
    Add-StationLabel (DeskText 'Crash evidence & hardware' 'Blocări și hardware') 1
    Add-StationLabel (DeskText 'Last 30 days of Windows events and up to 12 crash headers. A stop code is not proof of a faulty driver. Unsupported dump formats show —.' 'Evenimente Windows din ultimele 30 de zile și maximum 12 anteturi de sistem. Codul nu confirmă cauza. Format necunoscut: —.')
    Add-StationShortcuts 'Timeline','Boot','Drivers','Usb','DisplayInfo','UpdateCheck','Health'
    if($s.Job -and !$s.Handle.IsCompleted){Add-StationLabel (DeskText 'Reading local events…' 'Se citesc evenimentele…') 2;return}
    foreach($title in 'BSOD|DMP','Startup','USB','CPU|GPU'){
        $rows=@($s.Health|Where-Object {$_ -match "^($title)"})
        Add-StationLabel ($title.Replace('|','   /   ')+"     ·     $($rows.Count)") 2
        foreach($line in $rows){Add-StationLabel $line}
    }
    Add-StationLabel (DeskText 'Zero results can also mean the log or sensor is unavailable. USB speeds are listed only when Windows reports them.' 'Lipsa rezultatelor poate însemna și jurnal sau senzor indisponibil. Vitezele USB apar numai dacă Windows le raportează.')
}
function Show-FieldQuality {
    Add-StationLabel (DeskText 'Link quality & incidents' 'Calitate și incidente') 1
    Add-StationShortcuts 'Watch','Wan','@timeline','Map','Bandwidth','Power','@dash'
    if(!$script:RouterView){return}
    $v=$script:RouterView
    if($script:RouterExample){Add-StationLabel 'DEMO' 3}
    $events=@($script:Signals|Where-Object {$_ -and $_.Indicator -in 'Stare','Conexiune','Viteză'})
    $slow=@($v.Ports|Where-Object {$_.Stare -eq 'Activ' -and $_.Viteză -match '^(10|100)\s*M'})
    Add-StationLabel (DeskText 'Active links at 100 Mbps or below · check expected speed before changing wiring.' 'Legături active la maximum 100 Mbps · verifică viteza așteptată înainte de a schimba cablul.') 2
    foreach($r in $slow){Add-StationLabel "$($r.Port)    /    $($r.Viteză)" 3}
    Add-StationLabel (DeskText 'Recent changes • this session' 'Modificări recente • sesiunea curentă') 2
    foreach($e in $events|Select-Object -Last 25|Sort-Object Ora -Descending){Add-StationLabel "$($e.Ora)   /   $($e.Port)    $($e.Anterior)  →  $($e.Acum)"}
    if(!$events.Count){Add-StationLabel (DeskText 'No changes in the current event buffer.' 'Nu există modificări în istoricul curent.')}
}
function Get-FrameLight($image){
    $gray=[Windows.Media.Imaging.FormatConvertedBitmap]::new($image,[Windows.Media.PixelFormats]::Gray8,$null,0)
    $n=$gray.PixelWidth*$gray.PixelHeight
    $pixels=[byte[]]::new($n)
    $gray.CopyPixels($pixels,$gray.PixelWidth,0)
    $sum=0.0;$sq=0.0;$count=0
    for($i=0;$i -lt $n;$i+=[math]::Max(1,[int]($n/4096))){
        $x=[double]$pixels[$i];$sum+=$x;$sq+=($x*$x);$count++
    }
    $mean=$sum/$count
    "$(DeskText 'Brightness' 'Luminozitate') $([math]::Round($mean/2.55))%   •   RMS $([math]::Round([math]::Sqrt([math]::Max(0.0,$sq/$count-$mean*$mean)),1))"
}
function Show-FrameZoom($image){
    if(!$image){return}
    $w=[Windows.Window]::new();$w.Owner=$script:Studio.Window;$w.WindowStyle='None';$w.Background='#050912';$w.WindowState='Maximized'
    $panel=[Windows.Controls.DockPanel]::new();$w.Content=$panel
    $hint=New-DeskLabel (DeskText 'Scroll to zoom   /   Esc or double-click to close' 'Rotiță pentru zoom   /   Esc sau dublu clic pentru închidere') 16 '#FFFFFF'
    [Windows.Controls.DockPanel]::SetDock($hint,'Top');[void]$panel.Children.Add($hint)
    $view=[Windows.Controls.ScrollViewer]::new();$view.HorizontalScrollBarVisibility='Auto';$view.VerticalScrollBarVisibility='Auto'
    [void]$panel.Children.Add($view)
    $pic=[Windows.Controls.Image]::new();$pic.Source=$image;$pic.Stretch='Uniform';$view.Content=$pic
    $pic.Width=[math]::Min([Windows.SystemParameters]::WorkArea.Width,($image.PixelWidth*1.6))
    $view.Add_PreviewMouseWheel({param($source,$evt)
        $pic.Width=[math]::Max(220,[math]::Min(5000,$pic.Width*$(if($evt.Delta -gt 0){1.2}else{.83333})))
        $evt.Handled=$true
    })
    $w.Add_KeyDown({param($source,$evt)if($evt.Key -eq 'Escape'){$source.Close()}})
    $w.Add_MouseDoubleClick({$w.Close()})
    [void]$w.ShowDialog()
}
function Get-SessionPath($leaf){Join-Path $script:ProjectFolder $leaf}
function Get-SharedProject {
    $file=Get-SessionPath 'active.bin'
    if(Test-Path -LiteralPath $file){
        $value=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($file),$null,'CurrentUser')
        [Text.Encoding]::UTF8.GetString($value)
    }
}
function Set-SharedProject($name){
    $file=Get-SessionPath 'active.bin'
    if(!$name){if(Test-Path -LiteralPath $file){[IO.File]::Delete($file)};return}
    $null=[IO.Directory]::CreateDirectory($script:ProjectFolder)
    $tmp=$file+[guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllBytes($tmp,[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($name),$null,'CurrentUser'))
    if(Test-Path -LiteralPath $file){[IO.File]::Replace($tmp,$file,[NullString]::Value)}else{[IO.File]::Move($tmp,$file)}
}
function Open-FieldProject($name){
    $s=$script:Studio
    $rows=@(Read-StudioEvents $name)
    if($s.Project -ne $name){
        $s.Source='';$s.Port='';$s.Plan=@{};$s.Frame=$null;$s.LastNet='';$s.Choices=@()
        if($s.Project){$s.Data=$null;$s.Points=@()}
    }
    $s.Project=$name;$s.History=$rows;$s.Cursor=0L;$s.Poll=$null;$s.Live=$false
    if($script:LookApp -eq 'Camera'){
        $dev=Get-SelectedDevice
        if($dev){
            $id=Get-Asset96 $dev Camera
            $s.Source='';$s.Port=''
            $old=$null
            if($id -ne $dev.IP){
                $stored=[Corevia.ProjectStore]::Camera($script:ProjectFolder,$name,$id,$null)
                if($stored.Count){$old=$stored[0]|ConvertFrom-Json -ErrorAction Stop}
                else{$old=$rows|Where-Object {$_.App -eq 'Camera' -and $_.Device -eq $id}|Select-Object -First 1}
            }
            if($old){$s.Source=$old.Data.Switch;$s.Port=$old.Data.Port}
        }
    }
}
function Start-FieldPoll {
    $s=$script:Studio
    if(!$s.Poll -and $s.Project){
        Initialize-ProjectStore
        $s.Poll=[Corevia.ProjectStore]::Poll($script:ProjectFolder,$s.Project,[long]$s.Cursor)
    }
}
function Finish-FieldPoll {
    $s=$script:Studio
    if(!$s.Poll -or !$s.Poll.IsCompleted){return}
    $task=$s.Poll;$s.Poll=$null
    $result=$task.GetAwaiter().GetResult()
    if(!$result.Count){return}
    $next=$s.Cursor
    $batch=@(foreach($row in $result){
        $id,$json=$row -split ':',2
        if([long]$id -gt $next){$next=[long]$id}
        $json|ConvertFrom-Json -ErrorAction Stop
    })
    # Group-Object sorts keys. Keep insertion order, newest first, even across a backlog.
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $s.History=@($batch+$s.History|Where-Object {
        $seen.Add(($_.App,$_.Device,([datetime]$_.Utc).ToUniversalTime().Ticks -join [char]0))
    }|Select-Object -First 500)
    $s.Cursor=$next
    if($result.Count -eq 120){Start-FieldPoll}
    Update-Station
}
function Get-FieldDiagnostics {
    $s=$script:Studio
    $proc=[Diagnostics.Process]::GetCurrentProcess()
    try{
        $now=[datetime]::UtcNow
        $used=$proc.TotalProcessorTime.TotalSeconds
        $cpu=if($s.LastCpuTime -and ($now-$s.LastCpuTime).TotalSeconds -gt .15){[math]::Round(($used-$s.CpuTime)*100/[Environment]::ProcessorCount/($now-$s.LastCpuTime).TotalSeconds,1)}
        $s.LastCpuTime=$now;$s.CpuTime=$used
        $db=Get-SessionPath 'projects.db'
        $dir=Join-Path (Split-Path $script:StudioRoot -Parent) 'Logs'
        $bytes=0L
        if(Test-Path $dir){foreach($log in Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue){$bytes+=$log.Length}}
        $gdi=if('Corevia.GuiStats' -as [type]){[Corevia.GuiStats]::GetGuiResources($proc.Handle,0)}
        [ordered]@{
            Tool=$script:LookApp;Build='9.7.0';Utc=$now.ToString('s')
            UptimeSeconds=[int]($now-$proc.StartTime.ToUniversalTime()).TotalSeconds
            PrivateMiB=[math]::Round($proc.PrivateMemorySize64/1MB,1);CPUPercent=$cpu;Handles=$proc.HandleCount
            Threads=$proc.Threads.Count;GDI=$gdi;WorkspaceJobs=([int][bool]$s.Job+[int][bool]$s.Poll)
            LastJobMs=[int]$s.Duration;MaxTickDelayMs=[int]$s.MaxDelay;Errors=[int]$s.Errors
            MissedSamples=[int]$s.Gaps;DatabaseMiB=if(Test-Path $db){[math]::Round((Get-Item $db).Length/1MB,2)}else{0}
            LogsMiB=[math]::Round($bytes/1MB,2)
        }
    }finally{$proc.Dispose()}
}
function Start-SessionTotals97 {
    $s=$script:Studio
    if(!$s.TotalsTask -and $s.Project){
        Initialize-ProjectStore
        $s.TotalsName=$s.Project
        $s.TotalsTask=[Corevia.ProjectStore]::AggregateAsync($script:ProjectFolder,$s.Project)
    }
}
function Finish-SessionTotals97 {
    $s=$script:Studio
    if(!$s.TotalsTask -or !$s.TotalsTask.IsCompleted){return}
    $task=$s.TotalsTask;$s.TotalsTask=$null
    $visible=$s.Page -eq 'Diagnostics' -and $s.Project -and $s.TotalsView
    if(!$visible -or $s.TotalsName -ne $s.Project){
        $null=$task.Exception
        if($visible){Start-SessionTotals97}
        return
    }
    try{
        $rows=$task.GetAwaiter().GetResult()
        $s.TotalsView.Text=if($rows.Count){$rows -join [Environment]::NewLine}else{'—'}
    }catch{
        $s.TotalsView.Text=DeskText 'Readings unavailable.' 'Citiri indisponibile.'
        Register-DeskError96 $_
    }
}
function Show-SessionHealth {
    $s=$script:Studio
    Add-StationLabel 'Corevia Diagnostics   /   9.7' 1
    Add-StationLabel (DeskText 'Current process only. CPU and delay are sampled while this workspace is open.' 'Procesul curent. CPU și întârzierile sunt măsurate cât timp spațiul este deschis.')
    if(!('Corevia.GuiStats' -as [type])){Add-Type -TypeDefinition 'namespace Corevia { public static class GuiStats { [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern int GetGuiResources(System.IntPtr h,int flag); } }'}
    $s.Counters=@{};$row=New-StationRow
    $info=Get-FieldDiagnostics
    foreach($key in $info.Keys){
        if($key -in 'Tool','Build','Utc'){continue}
        $card=[Windows.Controls.Border]::new()
        $card.CornerRadius=[Corevia.Look]::Current.Corners;$card.Margin=5;$card.Padding=12;$card.Width=191
        $card.Background=[Corevia.Skin]::Tile;$card.BorderBrush=[Corevia.Skin]::LineColor;$card.BorderThickness=1
        $box=[Windows.Controls.StackPanel]::new();$card.Child=$box
        Add-StationLabel ($key -creplace '([a-z])([A-Z])','$1 $2') 0 $box
        $s.Counters[$key]=New-DeskLabel "$($info[$key])" 19 ([Corevia.Skin]::Highlight)
        [void]$box.Children.Add($s.Counters[$key]);[void]$row.Children.Add($card)
    }
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Export anonymous JSON' 'Export JSON anonim') 'ExportSafe'
    Add-StationAction $bar ((DeskText "Mode" "Mod")+"   /   "+$s.Profile) 'Profile'
    Add-StationAction $bar ((DeskText "Motion" "Animații")+"   /   "+$s.MotionLevel) 'MotionLevel'
    Add-StationLabel (DeskText 'Project retention · maximum readings per project across all tools. Older readings expire on the next save. Hourly counts last 90 days.' 'Istoric comun pe proiect. Citirile peste limită expiră la următoarea salvare. Totalurile orare rămân 90 de zile.')
    $row=New-StationRow
    $keep=6000
    if(Test-Path (Get-SessionPath 'retention.txt')){$keep=[IO.File]::ReadAllText((Get-SessionPath 'retention.txt'))}
    foreach($k in 6000,12000,24000){Add-StationAction $row "$(if($keep -eq $k){'✓ '})$k" "keep:$k"}
    if($s.Project){
        Add-StationLabel (DeskText 'Readings saved per hour / last 48 active hours' 'Salvări pe oră / ultimele 48 de ore active') 2
        $s.TotalsView=New-DeskLabel '…' 14 ([Corevia.Skin]::Ink)
        $s.TotalsView.Margin=8
        [void]$s.Body.Children.Add($s.TotalsView)
        Start-SessionTotals97
    }
}
function Save-AnonymousHealth {
    $dlg=[Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter='JSON|*.json';$dlg.FileName='Corevia-diagnostics-'+(Get-Date -Format yyyyMMdd-HHmmss)+'.json'
    if($dlg.ShowDialog($script:Studio.Window)){
        [IO.File]::WriteAllText($dlg.FileName,((Get-FieldDiagnostics)|ConvertTo-Json))
        $script:Studio.Notice.Text=DeskText 'Anonymous counters saved.' 'Indicatori anonimi salvați.'
    }
}
function Set-StudioFailure($err){
    $s=$script:Studio;$s.Errors++;$item=Get-Incident96 $err
    $s.Incidents=@(@($item)+$s.Incidents|Select-Object -First 30)
    $s.Detail=$item.Code
    $s.Notice.Text=$item.Code+'   /   '+(DeskText 'Operation incomplete. Click here for details.' 'Operație incompletă. Clic aici pentru detalii.')
    if($item.Code -eq 'STORAGE'){$s.Live=$false}
}
function Save-SessionStyle {
    $s=$script:Studio
    $null=[IO.Directory]::CreateDirectory($script:ProjectFolder)
    $file=Get-SessionPath 'session-style.txt'
    $tmp=$file+'.'+[guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllLines($tmp,[string[]]@($s.Profile,$s.MotionLevel))
        if([IO.File]::Exists($file)){[IO.File]::Replace($tmp,$file,[NullString]::Value)}else{[IO.File]::Move($tmp,$file)}
    }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}
function Initialize-SessionStyle {
    $s=$script:Studio
    $s.Profile='Balanced';$s.MotionLevel='Full'
    $file=Get-SessionPath 'session-style.txt'
    if(!$script:Desk.Test -and (Test-Path $file)){
        try{
            if([IO.FileInfo]::new($file).Length -gt 128){return}
            $a,$b=[IO.File]::ReadAllLines($file)
        }catch{return}
        if($a -in 'Eco','Performance','Balanced'){$s.Profile=$a}
        if($b -in 'Off','Reduced','Full'){$s.MotionLevel=$b}
    }
}
