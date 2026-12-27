#requires -Version 7.0
param([string]$Root=(Join-Path $PSScriptRoot "../src/pc"))
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
. "$Root/Core/Appearance.ps1"
. "$Root/Core/WindowsHub.ps1"
function DeskText($en,$ro){$en}
$script:ProjectFolder=Join-Path ([IO.Path]::GetTempPath()) ('Corevia fault 96 ș-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($script:ProjectFolder)
[AppDomain]::CurrentDomain.SetData('CoreviaPortable',$script:ProjectFolder)
$script:LookApp='PC'
$script:Desk=@{Pref=Join-Path $script:ProjectFolder 'desk-PC.json';Test=$false;Basic=$true;Private=$false;Previous=$null;Hidden=@();Order=@();Pins=@();Recent=@();Group=0;Items=[ordered]@{Health=@{En='Health';Ro='Sănătate'}};Msg=@{Text=''}}
$d=$script:Desk
Save-DeskState
if(!(Test-Layout96 $d.Pref)){throw 'Invalid saved dashboard'}
$d.Pins=@('Health')
Save-DeskState
if(!(Test-Layout96 ($d.Pref+'.bak'))){throw 'Backup'}
$stream=[IO.File]::Open($d.Pref,'Open','Read','None')
try{
    $d.Group=1;Save-DeskState
    if(!$d.Msg.Text){throw 'No visible warning about locked layout'}
    foreach($action in 'reset','layout'){
        $failed=$false
        try{Restore-Layout97 $action}catch{$failed=$true}
        if(!$failed -or $d.Group -ne 1 -or $d.Pins[0] -ne 'Health'){throw 'Recovery failed to roll back on locked preferences'}
    }
}finally{$stream.Dispose()}
if(([IO.File]::ReadAllText($d.Pref)|ConvertFrom-Json).Group -ne 0){throw 'Failed write replaced preferences'}
[IO.File]::WriteAllText($d.Pref,'{')
Save-DeskState
if(!(Test-Layout96 ($d.Pref+'.bak'))){throw 'Invalid data replaced backup'}
'PASS dashboard / locked file / corrupt primary / previous settings'
$d.Test=$true
$s=$script:Studio
$s.Notice=@{Text=''}
$s.Live=$true
foreach($i in 1..36){try{throw [IO.IOException]::new('PRIVATE-MARKER')}catch{Set-StudioFailure $_}}
if($s.Live -or $s.Incidents.Count -ne 30 -or ($s.Incidents|ConvertTo-Json) -match 'PRIVATE-MARKER'){throw 'Incident retention'}
function Update-Station {}
Invoke-Station 'Pause96:Health'
if('Health' -notin $s.Paused){throw 'Did not pause'}
Invoke-Station 'Pause96:Health'
if($s.Paused.Count){throw 'Did not resume'}
Invoke-Station 'Pause96:NotRegistered'
if($s.Paused.Count){throw 'Unknown pause'}
'PASS pause / resume / bounded anonymous errors / stop recording on storage failure'
$s.Project='A';$s.Cursor=12
$s.Poll=[Threading.Tasks.Task]::FromResult([string[]]@('14:{"App":"Net"}','13:{'))
$caught=$false
try{Finish-FieldPoll}catch{$caught=$true}
if(!$caught -or $s.Cursor -ne 12){throw 'Cursor advanced on corrupt data'}
Initialize-ProjectStore
$db=Join-Path $script:ProjectFolder 'projects.db'
[IO.File]::WriteAllText($db,('corrupt'*150))
if((Get-Check96)['SQLite · quick_check'] -ne 'FAIL'){throw 'Broken database reported healthy'}
$d.Test=$false
$check=Get-Check96 -Background
if(!$s.DbTask.Wait(5000) -or $s.DbTask.Result -ne 'FAIL'){throw 'Async check did not detect corruption'}
$s.DbTask=$null
if([IO.File]::ReadAllText($db) -ne ('corrupt'*150)){throw 'Database modified by preflight'}
'PASS malformed batch / corrupt database / read-only check'
$parallel=Join-Path $script:ProjectFolder 'concurrent'
[void][Corevia.ProjectStore]::Read($parallel,'Lab')
$tasks=@(1..3|ForEach-Object {
    $job=[powershell]::Create()
    [void]$job.AddScript({
        param($dir,$seq)
        $ErrorActionPreference='Stop'
        foreach($num in 1..20){[void][Corevia.ProjectStore]::Access($dir,'Lab',"$seq-$num")}
    }).AddArgument($parallel).AddArgument($_)
    @{Job=$job;Handle=$job.BeginInvoke()}
})
foreach($task in $tasks){try{[void]$task.Job.EndInvoke($task.Handle)}finally{$task.Job.Dispose()}}
if(@([Corevia.ProjectStore]::Read($parallel,'Lab')|Sort-Object -Unique).Count -ne 60){throw 'Concurrent project data lost'}
'PASS three concurrent writers / 60 unique records'
$script:ProjectFolder=$parallel
$s.Page='Diagnostics';$s.Project='Lab';$s.TotalsView=@{Text='pending'}
Start-SessionTotals97
if(!$s.TotalsTask.Wait(5000)){throw 'Totals timeout'}
$s.Project='Other'
Finish-SessionTotals97
if($s.TotalsView.Text -ne 'pending' -or !$s.TotalsTask.Wait(5000)){throw 'Cross-project data'}
Finish-SessionTotals97
if($s.TotalsView.Text -ne '—'){throw 'Expected empty project'}
$s.Project='Lab'
Start-SessionTotals97
if(!$s.TotalsTask.Wait(5000)){throw 'Totals timeout'}
Finish-SessionTotals97
if($s.TotalsView.Text -notmatch 'UTC'){throw 'Missing readings'}
'PASS asynchronous project totals / stale result discarded'
$script:controls=@{Filter9=@{SelectedIndex=3};OnlySelected=@{IsChecked=$false};WinStatus=@{Text=''};Updates93=@{IsEnabled=$false}}
function HubControl($name){return $script:controls[$name]}
function Set-HubSection($index){}
function Update-HubCatalog {}
function Read-InstallInventory {$script:WinHub.Local=@{current='1';outdated='1'}}
foreach($fail in $true,$false){
    $checker=[pscustomobject]@{HadErrors=$fail}
    $checker|Add-Member ScriptMethod EndInvoke {param($op) 'Test   Sample.App  1.0  2.0  winget'}
    $checker|Add-Member ScriptMethod Dispose {}
    $script:WinHub=$hub=@{Newer=@{};Checker=$checker;Probe=@{IsCompleted=$true};ReviewPending=$true;Picked=[Collections.Generic.HashSet[string]]::new();LastBatch=@('current','missing','outdated');Packages=@{'Sample.App'='outdated'}}
    Complete-HubUpdates
    if($hub.Checker -or $hub.ReviewPending -or !$script:controls.Updates93.IsEnabled){throw 'WinGet not released'}
    if($fail -and $hub.Picked.Count){throw 'Selected on failed check'}
    if(!$fail -and (@($hub.Picked|Sort-Object) -join ',') -ne 'missing,outdated'){throw 'WinGet retry selection'}
}
'PASS WinGet unavailable / partial batch / no selection of confirmed current version'
'FAULTS96_OK'
