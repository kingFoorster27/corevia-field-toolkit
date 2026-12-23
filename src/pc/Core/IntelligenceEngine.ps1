#requires -Version 5.1

function New-PCMSessionEvent {
    param([string]$Type,[string]$Title,[string]$Details='',[string]$Status='Informare',[string]$Source='Corevia PC Toolkit',[datetime]$Time=(Get-Date))
    return [pscustomobject][ordered]@{Timp=$Time;Tip=$Type;Titlu=$Title;Stare=$Status;Sursă=$Source;Detalii=$Details}
}

function Get-PCMNextBestAction {
    param([object[]]$Findings,[ValidateSet('Full','Lite')][string]$Edition='Lite',[string[]]$AvailableActionIds=@())
    $ordered=@($Findings|Where-Object{$_.Severitate -in @('Critic','Avertizare')}|Sort-Object @{Expression={if($_.Severitate -eq 'Critic'){0}elseif($_.Severitate -eq 'Avertizare'){1}else{2}}},Categorie,Constatare)
    if(-not $ordered.Count){return [pscustomobject]@{Prioritate='Normal';Titlu='Nu există o acțiune prioritară';Motivație='Continuă cu verificarea funcțională și exportă raportul numai dacă este necesar.';ActionId='';CommandType='None';Target=''}}
    $finding=$ordered[0];$action=[string]$finding.ActionId
    if($action -and $AvailableActionIds.Count -and $action -notin $AvailableActionIds){$action=''}
    $commandType=if($action){'Action'}else{'Navigate'};$target='Constatări'
    if(-not $action){
        $text="$($finding.Categorie) $($finding.Constatare) $($finding.Detalii)"
        if($text -match 'spațiu|stocare|disc'){$action='AnalyzeStorage';$commandType='Action'}
        elseif($text -match 'Defender|antivirus|malware|Securitate|protecție'){$action=if($Edition -eq 'Full' -and (-not $AvailableActionIds.Count -or 'DefenderQuickScan' -in $AvailableActionIds)){'DefenderQuickScan'}else{''};$target='Securitate';$commandType=if($action){'Action'}else{'Navigate'}}
        elseif($text -match 'VSS|writer|backup'){$target='Diagnostice'}
        elseif($text -match 'DNS|gateway|rețea|network|ARP|Wi-Fi'){$target='Rețea'}
        elseif($text -match 'aplicaț|WinGet|software'){$target='Aplicații'}
        elseif($text -match 'SMART|temperatur|hardware|bater'){$target='Diagnostic avansat'}
    }
    return [pscustomobject][ordered]@{Prioritate=$finding.Severitate;Titlu=[string]$finding.Constatare;Motivație=[string]$finding.Recomandare;ActionId=$action;CommandType=$commandType;Target=$target;Categorie=[string]$finding.Categorie}
}

function Get-PCMReportCorrelations {
    param($Report,$LastTriage=$null,$LastNetworkMonitor=$null,$LastPerformance=$null)
    $rows=New-Object 'System.Collections.Generic.List[object]'
    if(-not $Report){return @()}
    $findings=@($Report.Findings);$inventory=$Report.Inventory
    $storage=@($findings|Where-Object{"$($_.Categorie) $($_.Constatare)" -match 'Stocare|spațiu|disc'})
    $stability=@($findings|Where-Object{"$($_.Categorie) $($_.Constatare)" -match 'Stabilitate|crash|hang|BugCheck'})
    if($storage.Count -and $stability.Count){$rows.Add([pscustomobject]@{Încredere='Probabil';Corelare='Presiune stocare și instabilitate';Dovezi="$($storage.Count) constatări de stocare + $($stability.Count) de stabilitate";UrmătorulPas='Rulează analiza stocării și monitorizarea disk queue înainte de reparații.'})|Out-Null}
    $network=@($findings|Where-Object{"$($_.Categorie) $($_.Constatare)" -match 'Rețea|DNS|ARP|Gateway|Wi-Fi'})
    $networkSamples=if($LastNetworkMonitor -and $LastNetworkMonitor.PSObject.Properties['NetworkSamples']){@($LastNetworkMonitor.NetworkSamples)}else{@($inventory['Monitorizare rețea - eșantioane'])}
    if($network.Count -and @($networkSamples).Count){$rows.Add([pscustomobject]@{Încredere='Ridicat';Corelare='Configurație și comportament de rețea';Dovezi="$($network.Count) constatări + $(@($networkSamples).Count) eșantioane";UrmătorulPas='Compară loss/latency cu gateway, DNS și schimbările ARP.'})|Out-Null}
    $triageFindings=if($LastTriage -and $LastTriage.PSObject.Properties['TriageFindings']){@($LastTriage.TriageFindings)}else{@($inventory['Triere după simptom - constatări'])}
    if(@($triageFindings).Count){$confirmed=@($triageFindings|Where-Object Încredere -eq 'Confirmat');$rows.Add([pscustomobject]@{Încredere=if($confirmed.Count){'Confirmat'}else{'Probabil'};Corelare='Triere după simptom';Dovezi="$(@($triageFindings).Count) constatări, $($confirmed.Count) confirmate";UrmătorulPas=if($confirmed.Count){[string]$confirmed[0].Recomandare}else{'Continuă planul în trepte din triere.'}})|Out-Null}
    return $rows.ToArray()
}

function Get-PCMUnifiedTimeline {
    param([object[]]$SessionEvents,$Report=$null,$LastTriage=$null)
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($event in @($SessionEvents)){if($event){$rows.Add($event)|Out-Null}}
    if($Report){
        $rows.Add((New-PCMSessionEvent -Type 'Audit' -Title "Audit $($Report.Profile) finalizat" -Details "$($Report.OverallStatus); $($Report.DurationSeconds) secunde" -Status $Report.OverallStatus -Time ([datetime]$Report.CompletedAt)))|Out-Null
        foreach($action in @($Report.SessionActions)){$rows.Add((New-PCMSessionEvent -Type 'Operație' -Title ([string]$action.Operație) -Details ([string]$action.Rezumat) -Status $(if($action.Succes){'OK'}else{'Avertizare'}) -Time ([datetime]$action.Data)))|Out-Null}
    }
    if($LastTriage -and $LastTriage.PSObject.Properties['TriageTimeline']){
        foreach($event in @($LastTriage.TriageTimeline|Select-Object -First 80)){$time=if($event.PSObject.Properties['Timp']){[datetime]$event.Timp}elseif($event.PSObject.Properties['Data']){[datetime]$event.Data}else{Get-Date};$rows.Add((New-PCMSessionEvent -Type 'Eveniment Windows' -Title "$($event.Sursă) / $($event.Id)" -Details ([string]$event.Mesaj) -Status 'Informare' -Source 'Event Viewer' -Time $time))|Out-Null}
    }
    return @($rows|Sort-Object Timp -Descending|Select-Object -First 300)
}

function Update-PCMReportIntelligence {
    param([Parameter(Mandatory=$true)]$Report,[object[]]$SessionEvents,$OperatorIdentity,[string]$SessionId,[ValidateSet('Full','Lite')][string]$Edition='Lite',[string[]]$AvailableActionIds=@(),$LastTriage=$null,$LastNetworkMonitor=$null,$LastPerformance=$null)
    $next=Get-PCMNextBestAction -Findings @($Report.Findings) -Edition $Edition -AvailableActionIds $AvailableActionIds
    $correlations=@(Get-PCMReportCorrelations -Report $Report -LastTriage $LastTriage -LastNetworkMonitor $LastNetworkMonitor -LastPerformance $LastPerformance)
    $timeline=@(Get-PCMUnifiedTimeline -SessionEvents $SessionEvents -Report $Report -LastTriage $LastTriage)
    $Report|Add-Member -NotePropertyName OperatorIdentity -NotePropertyValue $OperatorIdentity -Force
    $Report|Add-Member -NotePropertyName SessionId -NotePropertyValue $SessionId -Force
    $Report|Add-Member -NotePropertyName NextBestAction -NotePropertyValue $next -Force
    $Report|Add-Member -NotePropertyName Correlations -NotePropertyValue $correlations -Force
    $Report|Add-Member -NotePropertyName SessionTimeline -NotePropertyValue $timeline -Force
    $Report.Inventory['Identitate operator']=@($OperatorIdentity)
    $Report.Inventory['Următoarea acțiune recomandată']=@($next)
    $Report.Inventory['Corelări automate']=$correlations
    $Report.Inventory['Timeline unificat sesiune']=$timeline
    return $Report
}
