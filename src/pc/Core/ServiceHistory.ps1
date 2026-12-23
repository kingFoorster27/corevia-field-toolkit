function Get-CoreviaHistory($Report,[string]$Root){
    $keys=@{}
    $station=[string]$Report.ComputerName
    $serial=[string](@($Report.Inventory.'BIOS / firmware')[0].Serie)
    $used=0
    if($station -match '^[\w-][\w.-]*$'){
        $dir=Join-Path $Root $station
        $seen=@{}
        foreach($file in @(Get-ChildItem -LiteralPath $dir -File -Filter 'Audit-*.json' -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 24)){
            if($file.Length -gt 16MB -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
            try{
                $old=[IO.File]::ReadAllText($file.FullName)|ConvertFrom-Json -ErrorAction Stop
                if($old.ComputerName -ne $station -or !$old.CompletedAt -or !$old.Findings){continue}
                $date=([datetime]$old.CompletedAt).ToUniversalTime()
                if($date -ge ([datetime]$Report.CompletedAt).ToUniversalTime() -or $seen[$date.Ticks]){continue}
                $previous=[string](@($old.Inventory.'BIOS / firmware')[0].Serie)
                if($serial -and $previous -ne $serial){continue}
                $seen[$date.Ticks]=$true
                foreach($key in @($old.Findings|Where-Object Severitate -in 'Critic','Avertizare'|ForEach-Object{"$($_.Categorie)|$($_.Constatare)"}|Sort-Object -Unique)){
                    $keys[$key]=1+[int]$keys[$key]
                }
                $used++
                if($used -eq 5){break}
            }catch{continue}
        }
    }
    foreach($f in $Report.Findings){
        if($f.Severitate -notin 'Critic','Avertizare'){continue}
        $hits=[int]$keys["$($f.Categorie)|$($f.Constatare)"]
        [pscustomobject]@{Categorie=$f.Categorie;Constatare=$f.Constatare;Severitate=$f.Severitate;Repetări=$hits;Audituri=$used;Recomandare=$f.Recomandare}
    }
}
function Get-CoreviaHypothesis($Report,$Id){
    $patterns=@{
        SlowPC='procesor|cpu|ram|memorie|disc|stocare|spațiu|performan';AppCrash='crash|aplicați|memorie|blocare'
        SlowBoot='pornire|startup|boot|disc|servicii';Bsod='bsod|bugcheck|critic|memorie|driver|restart|kernel'
        UpdateFailure='actualiz|update|restart|spațiu|component';Printing='imprima|spool|print'
        DomainLogon='login|gpo|domeniu|autentific|entra';FreezeStutter='memorie|procesor|disc|driver|ram|temperatur'
        StorageIssue='disc|stocare|smart|nvme|spațiu|volum|ssd';UsbIssue='usb|dispozitiv|plug and play'
        DriverIssue='driver|dispozitiv|pnp';AudioIssue='sunet|audio|microfon';DisplayIssue='gpu|afișaj|display|video|grafic'
        BatteryThermal='baterie|alimentare|temperatur|termic|energie';BrowserIssue='browser|extensii|proxy|certificat'
    }
    if(!$Report -or !$patterns[$Id]){return 'CORELARE LOCALĂ   /   Rulează un audit pentru a compara alertele cu istoricul stației.'}
    $rows=@($Report.Inventory['Corelare locală']|Where-Object{ "$($_.Categorie) $($_.Constatare)" -match $patterns[$Id]}|Sort-Object @{Expression={$_.Severitate -eq 'Critic'};Descending=$true},@{Expression='Repetări';Descending=$true}|Select-Object -First 3)
    if(!$rows.Count){return 'CORELARE LOCALĂ   /   Nicio alertă asociată în acest audit. Verifică simptomul separat.'}
    $lines=foreach($r in $rows){
        $frequency=if($r.Audituri){"repetată în $($r.Repetări) din $($r.Audituri) audituri locale"}else{'fără istoric comparabil'}
        "• $($r.Constatare) ($frequency). $($r.Recomandare)"
    }
    "CORELARE LOCALĂ   /   Ipoteze de verificat, nu cauze confirmate`n"+($lines -join "`n")
}
