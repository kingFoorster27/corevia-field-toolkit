#requires -Version 7.0
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$base=Join-Path $PSScriptRoot "../src/pc"
. "$base/Core/Studio.ps1"
. "$base/Core/WindowsHub.ps1"
function DeskText($en,$ro){$en}
$script:ProjectFolder=Join-Path ([IO.Path]::GetTempPath()) ('cv93-'+[guid]::NewGuid().ToString('N'))
$script:LookApp='PC'
function Update-Station {}
$script:Desk=@{Test=$true}
Initialize-SessionStyle
$script:Studio.Window=@{IsVisible=$true}
$script:Studio.Notice=@{Text=''}
$script:Studio.Tick=0
$script:Studio.Page='Monitor'
Set-SharedProject 'Sample-93'
if((Get-SharedProject) -ne 'Sample-93'){throw 'Shared'}
Set-SharedProject 'Demo'
Open-FieldProject (Get-SharedProject)
$sample=@{Device='lab';App='PC';Summary='test';Utc=[datetime]::UtcNow.ToString('o');Data=@{Free=77}}
Save-StudioEvent 'Demo' $sample
Start-FieldPoll
if(!$script:Studio.Poll.Wait(5000)){throw 'Task'}
Finish-FieldPoll
if($script:Studio.History.Count -ne 1 -or $script:Studio.History[0].Device -ne 'lab'){throw 'First snapshot'}
Start-FieldPoll
$script:Studio.Poll.Wait()
Finish-FieldPoll
if($script:Studio.History.Count -ne 1){throw 'Duplicate'}
$script:LookApp='Net'
$script:RouterView=@{Name='switch';Ports=@();Sensors='';Activity=''}
$script:RouterExample=$false;$script:Failures=0;$script:RouterSampleUtc=[datetime]::UtcNow
$script:Studio.Live=$true
$script:Studio.Tick=9
Invoke-StationTick
if(!$script:Studio.Poll){throw "No pending read: $($script:Studio.Detail)"}
$script:Studio.Poll.Wait()
Invoke-StationTick
if($script:Studio.History.Count -ne 2){throw 'Save'}
$script:Studio.LastSave=[datetime]::MinValue
$script:Studio.Tick=19
Invoke-StationTick
if(!$script:Studio.Live -or !$script:Studio.Gaps -or $script:Studio.Errors){throw 'Stale handling'}
$script:RouterSampleUtc=[datetime]::UtcNow.AddSeconds(1)
$script:Studio.Tick=29
Invoke-StationTick
$script:Studio.Poll.Wait()
Invoke-StationTick
if($script:Studio.History.Count -ne 3){throw 'Resume'}
$stats=Get-FieldDiagnostics
if(($stats|ConvertTo-Json) -match 'Demo|switch|lab|\\'){throw 'Export disclosure'}
Set-SharedProject ''
if(Get-SharedProject){throw 'Forget'}
$rows=[Corevia.ProjectStore]::Aggregate($script:ProjectFolder,'Demo')
if(($rows -join ',') -notmatch ' /   3'){throw "Totals: $rows"}
$updates=Convert-HubUpdates @('7-Zip   7zip.7zip   24.00    25.01 winget','Ignore.Test   1.0   2.0') @{'7zip.7zip'='7zip'}
if($updates['7zip'] -notmatch '25.01' -or $updates.Count -ne 1){throw 'Update data'}
'PASS polling, duplicate prevention, stale/recovery, anonymous export, shared project, retention totals, version matches'
