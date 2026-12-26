#requires -Version 7.0
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$base=Split-Path $PSScriptRoot -Parent
$local=if(Test-Path "$base/src/pc"){"$base/src/pc"}else{$base}
. "$local/Core/Workspace.ps1"
function DeskText($en,$ro){$en}
$script:ProjectFolder=Join-Path ([IO.Path]::GetTempPath()) ('cv9-'+[guid]::NewGuid().ToString('N'))
$m=Measure-StudioPC @{Free=5;Memory=20;Load=90;Crashes=0;Battery=$null;Drivers=0;Reboot=0}
if($m.Coverage -ne 6 -or $m.Score -ne 59){throw "Score: $($m.Score)"}
if(@(Get-SymptomRoutes Camera 'Nu merge noaptea') -notcontains 'Studio'){throw 'Language'}
$raw='offline-demo-9'
foreach($n in 0..3){
    Save-StudioEvent 'Test' @{App='Net';Device=$raw;Utc=[datetime]::UtcNow.ToString('o');Data=@(@{Name='ether1';Speed='100Mbps';Downs=$n;State=('Activ','Inactiv')[$n%2];Errors="$n / 3";Rx=1;Tx=5;Power='3 W'})}
}
$hist=@(Read-StudioEvents 'test')
if($hist.Count -ne 4 -or @(Read-StudioEvents 'second').Count){throw 'Project separation'}
$stats=Get-LinkStats $hist $raw 'ether1'
if(!$stats.Flag -or $stats.Drops -ne 3 -or $stats.Edges -ne 3 -or $stats.Errors -ne 3){throw 'Counters'}
if((Get-LinkStats $hist $raw 'ether2').Samples.Count -ne 0){throw 'wrong port'}
if([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$script:ProjectFolder/projects.db")).Contains($raw)){throw 'plaintext'}
"PASS / project isolation, protected storage, counters, flapping, score, search"

