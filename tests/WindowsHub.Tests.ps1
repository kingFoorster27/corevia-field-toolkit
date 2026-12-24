# Offline tests: no keys, real licenses or Windows Setup required.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../src/pc/Core/Licensing.ps1"
function Assert-Rejected([scriptblock]$Action){
    try{& $Action|Out-Null}catch{return}
    throw 'Unsafe or stale selection accepted.'
}
$media=[pscustomobject]@{Label='Pro';Index=4;Setup='Z:\setup.exe';Image='Z:\sources\install.wim';Size=100;Digest='demo'}
$plan=Get-CoreviaSetupPlan $media @($media)
if($plan.ArgumentList -cne '/ImageIndex 4' -or $plan.FilePath -ne $media.Setup){throw 'Setup plan'}
Assert-Rejected { Get-CoreviaSetupPlan $media @() }
Assert-Rejected { Get-CoreviaSetupPlan $media @($media,$media) }
$changed=$media.PSObject.Copy()
$changed.Digest='changed'
Assert-Rejected { Get-CoreviaSetupPlan $media @($changed) }
$changed.Index='2 /quiet'
Assert-Rejected { Get-CoreviaSetupPlan $changed @($changed) }
$changed.Index=2;$changed.Setup='Z:\other.exe'
Assert-Rejected { Get-CoreviaSetupPlan $changed @($changed) }
foreach($case in @(@(0,'Unlicensed'),@(1,'Licensed'),@(5,'Notification'),@(99,'Unknown'),@($null,'Unknown'))){
    if((Format-CoreviaStatus $case[0]) -ne $case[1]){throw 'Status mapping'}
}
$sample=[pscustomobject]@{Name='Demo';LicenseStatus=5;LicenseStatusReason=0x1234;Description='Windows RETAIL channel';PartialProductKey='DEMO1';Email='user@example.invalid'}
$row=Get-CoreviaLicenseRow $sample
if($row.Code -ne '0x00001234' -or $row.Channel -ne 'RETAIL' -or ($row|ConvertTo-Json) -match 'DEMO1|@'){throw 'Status projection'}
if((Get-CoreviaSubscriptionState @('Email: user@example.invalid','State: Licensed')) -ne 'Licensed'){throw 'Subscription'}
if((Get-CoreviaSubscriptionState @('Email: user@example.invalid')) -ne 'Unknown'){throw 'Unknown state'}
'PASS licensing, privacy, Setup routing and stale media'
