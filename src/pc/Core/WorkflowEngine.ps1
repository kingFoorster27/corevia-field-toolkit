#requires -Version 5.1

function New-PCMWorkflowStep {
    param([string]$Id,[string]$Label,[string]$Mode,[string]$Risk='Verde',[int]$ExpectedSeconds=30,[string]$Phase='',[string]$Description='')
    return [pscustomobject][ordered]@{Id=$Id;Pas=$Label;Mode=$Mode;Risc=$Risk;DuratăEstimatăSecunde=$ExpectedSeconds;Fază=$Phase;Descriere=$Description;Stare='În așteptare';Rezultat=''}
}

function Get-PCMWorkflowProfiles {
    @(
        [pscustomobject]@{Id='Rapid';Nume='Triere sigură';Descriere='Baseline, stocare, performanță și calitatea conexiunii; potrivit pentru o intervenție scurtă.'},
        [pscustomobject]@{Id='Complet';Nume='Mentenanță lunară';Descriere='Fluxul recomandat lunar: verificări Windows, securitate, stocare, temperaturi și comparație înainte/după.'},
        [pscustomobject]@{Id='Stabilitate';Nume='Stabilitate și blocări';Descriere='Pune accent pe filesystem, SMART, temperaturi, persistență și resurse.'},
        [pscustomobject]@{Id='Stocare';Nume='Stocare și spațiu';Descriere='Analizează volumele, curăță TEMP controlat și verifică discurile fără reparații automate.'},
        [pscustomobject]@{Id='Securitate';Nume='Securitate Windows';Descriere='Verifică protecția, persistența și rulează scanarea Defender aleasă.'},
        [pscustomobject]@{Id='Performanta';Nume='Performanță și temperaturi';Descriere='Colectează resurse și temperaturi pentru încetiniri, spike-uri sau throttling.'}
    )
}

function Get-PCMWorkflowDefinition {
    [CmdletBinding()]
    param([ValidateSet('Rapid','Complet','Stabilitate','Stocare','Securitate','Performanta')][string]$Profile='Rapid',[ValidateSet('Full','Lite')][string]$Edition='Full',[string[]]$OptionalActionIds=@(),[switch]$OfflineMode)
    $steps=New-Object 'System.Collections.Generic.List[object]'
    $seen=@{}
    $add={param($Step)if($Step -and -not $seen.ContainsKey([string]$Step.Id)){$seen[[string]$Step.Id]=$true;$steps.Add($Step)|Out-Null}}
    & $add (New-PCMWorkflowStep 'AuditBaseline' 'Audit inițial și scor explicat' 'Audit' 'Verde' 70 'Baseline' 'Creează starea inițială și dovezile cu care va fi comparat rezultatul final.')
    if($Profile -in @('Rapid','Complet','Stabilitate','Stocare')){& $add (New-PCMWorkflowStep 'AnalyzeStorage' 'Analiză stocare și spațiu' 'Action' 'Verde' 30 '' 'Verifică volumul de sistem, tipul discurilor și TRIM fără a modifica volumul.')}
    if($Profile -in @('Complet','Stocare')){& $add (New-PCMWorkflowStep 'ClearTemporaryFiles' 'Curățare TEMP sigură' 'Action' 'Portocaliu' 120 '' 'Șterge numai fișiere temporare eligibile; fișierele blocate sunt omise și rezultatul este jurnalizat.')}
    if($Edition -eq 'Full' -and $Profile -in @('Complet','Stabilitate','Stocare')){
        & $add (New-PCMWorkflowStep 'CheckDiskOnline' 'CHKDSK online read-only' 'Action' 'Verde' 600 '' 'Scanează filesystem-ul online; nu programează reparații și nu repornește PC-ul.')
        & $add (New-PCMWorkflowStep 'SmartDiagnostics' 'Diagnostic SMART/NVMe aprofundat' 'Diagnostic' 'Verde' 120 '' 'Citește sănătatea, uzura, temperatura și erorile raportate de unități.')
    }
    if($Edition -eq 'Full' -and $Profile -eq 'Complet'){
        & $add (New-PCMWorkflowStep 'DismScanHealth' 'DISM ScanHealth' 'Action' 'Verde' 900 '' 'Verifică read-only component store-ul Windows.')
    }
    if($Edition -eq 'Full' -and $Profile -in @('Complet','Securitate')){
        & $add (New-PCMWorkflowStep 'DefenderQuickScan' 'Microsoft Defender - scanare rapidă' 'Action' 'Verde' 600 '' 'Rulează scanarea rapidă Microsoft Defender și păstrează rezultatul în raport.')
        & $add (New-PCMWorkflowStep 'PersistenceAudit' 'Audit persistență și semnături' 'Security' 'Verde' 180 '' 'Verifică mecanismele uzuale de pornire automată și semnăturile observabile.')
    }
    if($Profile -in @('Complet','Stabilitate','Performanta')){& $add (New-PCMWorkflowStep 'ThermalMonitor' 'Monitorizare termică 60 secunde' 'Diagnostic' 'Verde' 65 '' 'Corelează temperaturile disponibile cu sarcina sistemului.')}

    if($Profile -in @('Rapid','Complet','Stabilitate','Performanta')){& $add (New-PCMWorkflowStep 'PerformanceCapture' 'Monitorizare performanță 1 minut' 'Performance' 'Verde' 65 '' 'Eșantionează CPU, RAM, disc, rețea și procese dominante.')}
    if($Edition -eq 'Full'){
        $known=@{
            SfcScan=@('System File Checker','Roșu',3600)
            DismRestoreHealth=@('DISM RestoreHealth','Roșu',5400)
            ComponentCleanup=@('Curățare componente Windows','Roșu',3600)
            DefenderFullScan=@('Microsoft Defender - scanare completă','Portocaliu',7200)
            OptimizeSystemDrive=@('Optimizare disc sistem','Portocaliu',3600)
        }
        foreach($id in $OptionalActionIds){if($known.ContainsKey($id)){$definition=$known[$id];& $add (New-PCMWorkflowStep $id $definition[0] 'Action' $definition[1] $definition[2] '' 'Operație opțională selectată explicit de operator.')}}
    }
    & $add (New-PCMWorkflowStep 'AuditFinal' 'Audit final și comparație înainte / după' 'Audit' 'Verde' 70 'Final' 'Repetă auditul, calculează schimbările și încheie raportul sesiunii.')
    return $steps.ToArray()
}

function Get-PCMWorkflowEstimate {
    param([object[]]$Steps)
    $seconds=(@($Steps)|Measure-Object DuratăEstimatăSecunde -Sum).Sum
    if(-not $seconds){$seconds=0}
    return [pscustomobject]@{Pași=@($Steps).Count;Secunde=[int]$seconds;Minute=[math]::Ceiling($seconds/60)}
}
