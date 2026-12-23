#requires -Version 5.1

function Get-PCMHealthMetric {
    param($Report,[string]$Name,[double]$Default=0)
    if(-not $Report -or -not $Report.Metrics){return $Default}
    $property=$Report.Metrics.PSObject.Properties[$Name]
    if(-not $property -or $null -eq $property.Value){return $Default}
    try{return [double]$property.Value}catch{return $Default}
}

function Get-PCMHealthCategoryFindings {
    param($Report,[string[]]$Categories)
    if(-not $Report){return @()}
    return @($Report.Findings|Where-Object{$_.Categorie -in $Categories -and $_.Severitate -in @('Critic','Avertizare')})
}

function New-PCMHealthCategory {
    param([string]$Name,[double]$Score,[string[]]$Reasons)
    $score=[math]::Max(0,[math]::Min(100,[math]::Round($Score)))
    $state=if($score -ge 85){'Bun'}elseif($score -ge 65){'Atenție'}else{'Critic'}
    $explanation=if(@($Reasons).Count){@($Reasons|Select-Object -Unique) -join '; '}else{'Nu au fost detectate penalizări relevante.'}
    return [pscustomobject][ordered]@{Categorie=$Name;Scor=$score;Stare=$state;Explicație=$explanation}
}

function Get-PCMHealthScore {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report)

    $rows=New-Object 'System.Collections.Generic.List[object]'

    $storage=100.0;$storageReasons=New-Object 'System.Collections.Generic.List[string]'
    $free=Get-PCMHealthMetric $Report 'SystemDriveFreePct'
    if($free -lt 10){$storage-=55;$storageReasons.Add("spațiu critic pe discul de sistem: $free%")|Out-Null}
    elseif($free -lt 15){$storage-=35;$storageReasons.Add("spațiu liber sub 15%: $free%")|Out-Null}
    elseif($free -lt 20){$storage-=20;$storageReasons.Add("spațiu liber sub 20%: $free%")|Out-Null}
    foreach($finding in @(Get-PCMHealthCategoryFindings $Report @('Stocare','Sistem de fișiere'))){$storage-=if($finding.Severitate -eq 'Critic'){18}else{8};$storageReasons.Add([string]$finding.Constatare)|Out-Null}
    $rows.Add((New-PCMHealthCategory 'Stocare' $storage $storageReasons.ToArray()))|Out-Null

    $security=100.0;$securityReasons=New-Object 'System.Collections.Generic.List[string]'
    foreach($finding in @(Get-PCMHealthCategoryFindings $Report @('Securitate','Domeniu','Backup'))){$security-=if($finding.Severitate -eq 'Critic'){25}else{9};$securityReasons.Add([string]$finding.Constatare)|Out-Null}
    $unsigned=Get-PCMHealthMetric $Report 'UnsignedDrivers'
    if($unsigned -gt 0){$security-=[math]::Min(15,$unsigned*3);$securityReasons.Add("$unsigned drivere fără semnătură confirmată")|Out-Null}
    $rows.Add((New-PCMHealthCategory 'Securitate' $security $securityReasons.ToArray()))|Out-Null

    $stability=100.0;$stabilityReasons=New-Object 'System.Collections.Generic.List[string]'
    $failures=Get-PCMHealthMetric $Report 'ReliabilityFailures30Days'
    if($failures -gt 0){$stability-=[math]::Min(35,$failures*3);$stabilityReasons.Add("$failures incidente Reliability în 30 de zile")|Out-Null}
    foreach($finding in @(Get-PCMHealthCategoryFindings $Report @('Stabilitate','Servicii','Scheduled Tasks','Drivere'))){$stability-=if($finding.Severitate -eq 'Critic'){18}else{7};$stabilityReasons.Add([string]$finding.Constatare)|Out-Null}
    $rows.Add((New-PCMHealthCategory 'Stabilitate' $stability $stabilityReasons.ToArray()))|Out-Null

    $performance=100.0;$performanceReasons=New-Object 'System.Collections.Generic.List[string]'
    $ram=Get-PCMHealthMetric $Report 'MemoryUsedPct';$cpu=Get-PCMHealthMetric $Report 'CpuLoadPct'
    if($ram -ge 90){$performance-=30;$performanceReasons.Add("RAM utilizat $ram%")|Out-Null}elseif($ram -ge 80){$performance-=15;$performanceReasons.Add("RAM utilizat $ram%")|Out-Null}
    if($cpu -ge 90){$performance-=25;$performanceReasons.Add("CPU utilizat $cpu% la audit")|Out-Null}elseif($cpu -ge 75){$performance-=10;$performanceReasons.Add("CPU utilizat $cpu% la audit")|Out-Null}
    foreach($finding in @(Get-PCMHealthCategoryFindings $Report @('Resurse','Performanță','Baterie'))){$performance-=if($finding.Severitate -eq 'Critic'){18}else{7};$performanceReasons.Add([string]$finding.Constatare)|Out-Null}
    $rows.Add((New-PCMHealthCategory 'Performanță' $performance $performanceReasons.ToArray()))|Out-Null

    $updates=100.0;$updateReasons=New-Object 'System.Collections.Generic.List[string]'
    $windowsUpdates=Get-PCMHealthMetric $Report 'PendingUpdates';$appUpdates=Get-PCMHealthMetric $Report 'AppUpdates'
    if($windowsUpdates -gt 0){$updates-=[math]::Min(45,10+($windowsUpdates*3));$updateReasons.Add("$windowsUpdates actualizări Windows disponibile")|Out-Null}
    if($appUpdates -gt 0){$updates-=[math]::Min(30,$appUpdates*2);$updateReasons.Add("$appUpdates actualizări de aplicații disponibile")|Out-Null}
    $pendingReboot=$Report.Metrics.PSObject.Properties['PendingReboot']
    if($pendingReboot -and [bool]$pendingReboot.Value){$updates-=12;$updateReasons.Add('repornire în așteptare')|Out-Null}
    $rows.Add((New-PCMHealthCategory 'Actualizări' $updates $updateReasons.ToArray()))|Out-Null

    $weights=@{Stocare=.25;Securitate=.25;Stabilitate=.20;Performanță=.15;Actualizări=.15}
    $overall=0.0
    foreach($row in $rows){$overall+=[double]$row.Scor*[double]$weights[$row.Categorie]}
    $overall=[math]::Round($overall)
    $state=if($overall -ge 85){'Bun'}elseif($overall -ge 65){'Necesită atenție'}else{'Critic'}
    return [pscustomobject][ordered]@{ScorGeneral=$overall;Stare=$state;Categorii=$rows.ToArray();Metodă='Scor explicabil 0-100; fiecare penalizare este listată, fără remediere automată.'}
}

function Get-PCMBeforeAfterComparison {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Before,[Parameter(Mandatory=$true)]$After)

    $definitions=@(
        @{Name='HealthScore';Label='Scor general';Inverse=$false;Suffix=' puncte'},
        @{Name='Critical';Label='Constatări critice';Inverse=$true;Suffix=''},
        @{Name='Warnings';Label='Avertizări';Inverse=$true;Suffix=''},
        @{Name='PendingUpdates';Label='Actualizări Windows';Inverse=$true;Suffix=''},
        @{Name='AppUpdates';Label='Actualizări aplicații';Inverse=$true;Suffix=''},
        @{Name='SystemDriveFreePct';Label='Spațiu liber sistem';Inverse=$false;Suffix='%'},
        @{Name='MemoryUsedPct';Label='RAM utilizat la audit';Inverse=$true;Suffix='%'},
        @{Name='ReliabilityFailures30Days';Label='Incidente Reliability';Inverse=$true;Suffix=''},
        @{Name='UnsignedDrivers';Label='Drivere nesemnate';Inverse=$true;Suffix=''}
    )
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($definition in $definitions){
        $beforeProperty=$Before.Metrics.PSObject.Properties[$definition.Name]
        $afterProperty=$After.Metrics.PSObject.Properties[$definition.Name]
        if(-not $beforeProperty -or -not $afterProperty){continue}
        $beforeValue=0.0;$afterValue=0.0
        if(-not [double]::TryParse([string]$beforeProperty.Value,[ref]$beforeValue)){continue}
        if(-not [double]::TryParse([string]$afterProperty.Value,[ref]$afterValue)){continue}
        $difference=[math]::Round($afterValue-$beforeValue,1)
        $impact=if([math]::Abs($difference) -lt .01){'Neschimbat'}elseif($definition.Inverse){if($difference -lt 0){'Pozitiv'}else{'Negativ'}}else{if($difference -gt 0){'Pozitiv'}else{'Negativ'}}
        $differenceText=if($difference -gt 0){"+$difference$($definition.Suffix)"}else{"$difference$($definition.Suffix)"}
        $rows.Add([pscustomobject][ordered]@{Indicator=$definition.Label;Înainte="$beforeValue$($definition.Suffix)";După="$afterValue$($definition.Suffix)";Diferență=$differenceText;Impact=$impact})|Out-Null
    }
    return $rows.ToArray()
}

function Get-PCMDegradationAnalysis {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Current,[Parameter(Mandatory=$true)]$Previous)

    $rows=New-Object 'System.Collections.Generic.List[object]'
    $checks=@(
        @{Name='HealthScore';Label='Scor general';Threshold=8;Inverse=$false},
        @{Name='SystemDriveFreePct';Label='Spațiu liber sistem';Threshold=8;Inverse=$false},
        @{Name='ReliabilityFailures30Days';Label='Incidente Reliability';Threshold=3;Inverse=$true},
        @{Name='Warnings';Label='Avertizări';Threshold=3;Inverse=$true},
        @{Name='UnsignedDrivers';Label='Drivere nesemnate';Threshold=1;Inverse=$true}
    )
    foreach($check in $checks){
        $before=Get-PCMHealthMetric $Previous $check.Name ([double]::NaN);$after=Get-PCMHealthMetric $Current $check.Name ([double]::NaN)
        if([double]::IsNaN($before) -or [double]::IsNaN($after)){continue}
        $delta=$after-$before
        $degraded=if($check.Inverse){$delta -ge $check.Threshold}else{$delta -le -$check.Threshold}
        if($degraded){$rows.Add([pscustomobject][ordered]@{Indicator=$check.Label;Anterior=$before;Acum=$after;Schimbare=[math]::Round($delta,1);Evaluare='Degradare relevantă'})|Out-Null}
    }

    $previousBattery=@($Previous.Inventory.'Sănătate baterie'|Select-Object -First 1)
    $currentBattery=@($Current.Inventory['Sănătate baterie']|Select-Object -First 1)
    if($previousBattery -and $currentBattery){
        $before=[double]$previousBattery.SănătateProcente;$after=[double]$currentBattery.SănătateProcente
        if(($before-$after) -ge 5){$rows.Add([pscustomobject][ordered]@{Indicator='Sănătate baterie';Anterior="$before%";Acum="$after%";Schimbare="-$([math]::Round($before-$after,1)) puncte";Evaluare='Degradare relevantă'})|Out-Null}
    }
    return $rows.ToArray()
}

function Update-PCMHealthAnalysis {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report,$PreviousReport=$null,$BeforeReport=$null)

    $health=Get-PCMHealthScore $Report
    $Report.Metrics|Add-Member -NotePropertyName HealthScore -NotePropertyValue $health.ScorGeneral -Force
    $Report|Add-Member -NotePropertyName HealthAnalysis -NotePropertyValue $health -Force
    $Report.Inventory['Scor sănătate explicat']=@($health.Categorii)
    if($PreviousReport){
        $degradation=@(Get-PCMDegradationAnalysis -Current $Report -Previous $PreviousReport)
        $Report.Inventory['Degradare față de istoricul anterior']=$degradation
        $Report|Add-Member -NotePropertyName DegradationAnalysis -NotePropertyValue $degradation -Force
    }
    if($BeforeReport){
        if(-not $BeforeReport.Metrics.PSObject.Properties['HealthScore']){$null=Update-PCMHealthAnalysis -Report $BeforeReport}
        $comparison=@(Get-PCMBeforeAfterComparison -Before $BeforeReport -After $Report)
        $Report.Inventory['Comparație înainte / după']=$comparison
        $Report|Add-Member -NotePropertyName BeforeAfter -NotePropertyValue ([pscustomobject]@{StartedAt=$BeforeReport.CompletedAt;CompletedAt=$Report.CompletedAt;Rows=$comparison;BeforeScore=$BeforeReport.Metrics.HealthScore;AfterScore=$Report.Metrics.HealthScore}) -Force
    }
    return $Report
}
