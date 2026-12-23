#requires -Version 5.1

function Convert-PCMHtmlText {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) { return '' }
    if ($Value -is [datetime]) { $Value = $Value.ToString('yyyy-MM-dd HH:mm:ss') }
    if ($Value -is [array]) { $Value = ($Value -join ', ') }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function Convert-PCMDateTimeValue {
    param($Value)
    if ($Value -is [datetime]) { return [datetime]$Value }
    if ($Value -and $Value.PSObject.Properties['DateTime']) { $Value=$Value.DateTime }
    elseif ($Value -and $Value.PSObject.Properties['value']) { $Value=$Value.value }
    $parsed=[datetime]::MinValue
    if ([datetime]::TryParse([string]$Value,[ref]$parsed)) { return $parsed }
    return Get-Date
}

function Save-PCMAuditJson {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report,[Parameter(Mandatory=$true)][string]$ReportsRoot)
    $completedAt=Convert-PCMDateTimeValue $Report.CompletedAt
    $folder=Join-Path $ReportsRoot $Report.ComputerName
    if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force}
    $path=Join-Path $folder ("Audit-{0}-{1}.json" -f $Report.ComputerName,$completedAt.ToString('yyyyMMdd-HHmmss'))
    [IO.File]::WriteAllText($path,($Report|ConvertTo-Json -Depth 12),(New-Object Text.UTF8Encoding($true)))
    return $path
}

function Find-PCMPdfBrowser {
    $candidates=@(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe')
    )
    foreach($candidate in $candidates){if($candidate -and (Test-Path -LiteralPath $candidate)){return $candidate}}
    return ''
}

function Get-PCMPdfInventoryView {
    param([Parameter(Mandatory=$true)][string]$SectionName,[AllowNull()][object[]]$Rows,[bool]$Compact=$true)

    # PDF-ul final este compact; exportul HTML folosește -Compact:$false și păstrează
    # toate rândurile secțiunilor tehnice. JSON-ul local rămâne istoricul structurat.
    if($SectionName -in @('WinGet - rezultat brut','Scor sănătate explicat','Comparație înainte / după','Degradare față de istoricul anterior','Audit rețea - rezumat','Audit rețea - constatări','Monitorizare rețea - rezumat','Monitorizare rețea - constatări','Triere după simptom - rezumat','Triere după simptom - constatări','Monitorizare lungă - rezumat','Monitorizare lungă - constatări','Switch Inspector - rezumat','Switch Inspector - constatări')){
        return [pscustomobject]@{Skip=$true;Rows=@();Properties=@();OriginalCount=@($Rows).Count;Truncated=$false}
    }
    if($Compact -and $SectionName -in @('Switch Inspector - CLI read-only','Power și baterie - date native','Identity Domain Entra - date native','Wi-Fi avansat - date native')){return [pscustomobject]@{Skip=$true;Rows=@();Properties=@();OriginalCount=@($Rows).Count;Truncated=$false}}

    $allRows=@($Rows)
    $limit=if(-not $Compact){[int]::MaxValue}else{switch($SectionName){
        'Timeline stabilitate - Reliability Monitor' {20;break}
        'Software instalat' {80;break}
        'Pornire automată' {40;break}
        'Backup - evenimente recente' {20;break}
        'Actualizări aplicații - WinGet' {50;break}
        'Scheduled Tasks cu rezultate problematice' {50;break}
        'Audit rețea - evenimente' {30;break}
        'Audit rețea - vecini ARP' {80;break}
        'Audit rețea - rute' {80;break}
        'Monitorizare rețea - eșantioane' {120;break}
        default {100}
    }}
    $visibleRows=@($allRows|Select-Object -First $limit)
    $properties=@()
    if($visibleRows.Count -gt 0 -and $null -ne $visibleRows[0]){
        $properties=@($visibleRows[0].PSObject.Properties.Name|Where-Object{$_ -notin @('SizeBytes','FreeBytes')})
        $preferred=switch($SectionName){
            'Suport producător' {@('Producător','Model','Serie','VersiuneBIOS','DataBIOS','VechimeBIOSAni','UtilitarLocal','Observație');break}
            'Timeline stabilitate - Reliability Monitor' {@('Data','Sursă','Produs','Id');break}
            'Backup - evenimente recente' {@('Jurnal','Data','Nivel','Id','Sursă');break}
            'Scheduled Tasks cu rezultate problematice' {@('Cale','Nume','UltimaRulare','CodRezultat');break}
            'Discuri fizice' {@('Nume','Serie','TipMedia','Magistrală','Capacitate','Sănătate');break}
            'Audit rețea - adaptoare' {@('Interfață','Stare','Viteză','AdresăMAC','IPv4','Gateway','DNS','EroriPrimire','EroriTrimitere','DiscardPrimire','DiscardTrimitere');break}
            'Audit rețea - DNS' {@('Server','Nume','Succes','TimpMs','Răspuns','Eroare');break}
            'Audit rețea - dispozitive' {@('Stare','Adrese','Nume','PorturiDeschise','SistemProbabil');break}
            'Monitorizare rețea - eșantioane' {@('Timp','GatewayMs','InternetMs','RxMbps','TxMbps','GatewayMAC');break}
            'Următoarea acțiune recomandată' {@('Prioritate','Titlu','Motivație','ActionId','Target');break}
            'Corelări automate' {@('Încredere','Corelare','Dovezi','UrmătorulPas');break}
            'Timeline unificat sesiune' {@('Timp','Tip','Titlu','Stare','Sursă','Detalii');break}
            default {@()}
        }
        if($preferred.Count -gt 0){
            $properties=@($preferred|Where-Object{$visibleRows[0].PSObject.Properties[$_]})
        }
    }
    return [pscustomobject]@{
        Skip=$false;Rows=$visibleRows;Properties=$properties;OriginalCount=$allRows.Count
        Truncated=($allRows.Count -gt $visibleRows.Count)
    }
}

function Get-PCMReportFindingContext {
    param([Parameter(Mandatory=$true)]$Finding)
    $category=[string]$Finding.Categorie;$severity=[string]$Finding.Severitate;$title=[string]$Finding.Constatare
    $meaning=switch -Regex ("$category $title"){
        'VSS|Backup|Restore' {'Mecanismul de recuperare nu oferă în acest moment toate garanțiile așteptate; o reparație trebuie precedată de verificarea copiei de siguranță.';break}
        'DNS|DHCP|Gateway|ARP|Wi-?Fi|Rețea|TCP|VPN|SMB|Rut' {'Simptomul indică o problemă de configurare, rezoluție, traseu sau calitate a conexiunii. Dovezile arată punctul observat, nu presupun automat că infrastructura este cauza.';break}
        'Disc|Storage|SMART|NVMe|NTFS|Spațiu' {'Constatarea privește capacitatea, sănătatea sau performanța stocării. Valorile trebuie corelate cu evenimentele și cu starea fizică a unității.';break}
        'Defender|Firewall|Securitate|BitLocker|UAC|SMBv1|Persisten' {'Controlul de securitate este absent, degradat sau necesită verificare. Remedierea trebuie adaptată politicilor companiei.';break}
        'Update|Actualiz|Component store|DISM|CBS' {'Windows sau o aplicație are o stare de actualizare incompletă, veche ori blocată, cu posibil impact asupra securității și stabilității.';break}
        'CPU|RAM|Memor|Performan|Temperatur|Thermal' {'Resursa măsurată a depășit pragul folosit de audit sau prezintă un tipar care poate explica încetinirea și instabilitatea.';break}
        'Driver|PnP|Hardware|Bater|USB|Audio|Display|WHEA' {'Windows a raportat o stare hardware/driver neobișnuită. Confirmă dispozitivul și codul exact înainte de update, rollback sau înlocuire.';break}
        'Imprim|Spool' {'Subsistemul de imprimare are un serviciu, job sau dispozitiv într-o stare care poate bloca tipărirea. Restartul Spooler se încearcă înaintea golirii cozii.';break}
        default {'Auditul a observat o abatere sau o stare relevantă pentru intervenție. Detaliile de mai jos reprezintă dovada exactă colectată în această sesiune.'}
    }
    $impact=switch($severity){'Critic'{'Funcția poate fi indisponibilă sau există risc imediat pentru stabilitate, securitate ori recuperarea datelor.'}'Avertizare'{'PC-ul poate funcționa, dar există degradare, risc sau o condiție care merită confirmată și remediată.'}'Informare'{'Context util pentru diagnostic; nu reprezintă singur o defecțiune.'}'OK'{'Verificarea a trecut în limitele observabile ale auditului.'}default{'Necesită interpretare împreună cu celelalte dovezi.'}}
    [pscustomobject]@{Semnificație=$meaning;Impact=$impact}
}

function Get-PCMReportSectionExplanation {
    param([string]$SectionName)
    switch -Regex ($SectionName){
        'constatări|Finding' {'Probleme și abateri rezultate din corelarea verificărilor; fiecare rând trebuie interpretat împreună cu sursa și recomandarea.';break}
        'rezumat|Summary' {'Indicatorii sintetici ai verificării executate în sesiunea curentă.';break}
        'evenimente|Timeline|Reliability' {'Evenimente observate în intervalul verificat; sunt dovezi temporale, nu confirmă singure cauza.';break}
        'adaptoare|configurație IP|DNS|rute|vecini|Wi-Fi|firewall|SMB|TCP|VPN' {'Datele efective ale conectivității stației și ale segmentului vizibil din endpoint.';break}
        'Software|WinGet|aplica' {'Aplicații și versiuni identificate local; disponibilitatea unei versiuni noi nu înseamnă că instalarea este obligatorie.';break}
        'discuri|volume|SMART|NVMe|stocare' {'Valori de capacitate, sănătate și stare raportate de Windows sau de utilitarul de diagnostic.';break}
        'topologie|SNMP|Switch' {'Date despre dispozitive și infrastructură corelate din sursele autorizate disponibile.';break}
        'remedier|operați|acțiun' {'Schimbări executate explicit și rezultatul verificării după operație.';break}
        default {'Date concrete colectate în timpul auditului sau al operațiilor alese explicit.'}
    }
}

function Add-PCMHtmlFindingCards {
    param([Parameter(Mandatory=$true)][Text.StringBuilder]$Builder,[object[]]$Findings)
    foreach($finding in @($Findings)){
        if(-not $finding){continue};$severity=Convert-PCMHtmlText $finding.Severitate;$context=Get-PCMReportFindingContext $finding
        $null=$Builder.AppendLine("<article class=`"findingcard`"><h3><span class=`"badge $severity`">$severity</span> $(Convert-PCMHtmlText $finding.Constatare)</h3><table class=`"keyvalue`"><tbody>")
        $null=$Builder.AppendLine("<tr><th>Categorie</th><td>$(Convert-PCMHtmlText $finding.Categorie)</td></tr>")
        $null=$Builder.AppendLine("<tr><th>Ce s-a găsit exact</th><td>$(Convert-PCMHtmlText $finding.Detalii)</td></tr>")
        $null=$Builder.AppendLine("<tr><th>Ce înseamnă</th><td>$(Convert-PCMHtmlText $context.Semnificație)</td></tr>")
        $null=$Builder.AppendLine("<tr><th>Impact posibil</th><td>$(Convert-PCMHtmlText $context.Impact)</td></tr>")
        $null=$Builder.AppendLine("<tr><th>Verificare / remediere</th><td>$(Convert-PCMHtmlText $finding.Recomandare)</td></tr>")
        if($finding.PSObject.Properties['Încredere'] -and $finding.Încredere){$null=$Builder.AppendLine("<tr><th>Nivel de încredere</th><td>$(Convert-PCMHtmlText $finding.Încredere)</td></tr>")}
        $null=$Builder.AppendLine('</tbody></table></article>')
    }
}

function Save-PCMAuditReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Report,
        [Parameter(Mandatory = $true)][string]$ReportsRoot,
        [switch]$CompleteInventory
    )

    $completedAt = Convert-PCMDateTimeValue $Report.CompletedAt
    $timestamp = $completedAt.ToString('yyyyMMdd-HHmmss')
    $computerFolder = Join-Path $ReportsRoot $Report.ComputerName
    if (-not (Test-Path -LiteralPath $computerFolder)) {
        $null = New-Item -ItemType Directory -Path $computerFolder -Force
    }

    $baseName = "Audit-$($Report.ComputerName)-$timestamp"
    $jsonPath = Join-Path $computerFolder "$baseName.json"
    $htmlPath = Join-Path $computerFolder "$baseName.html"
    $utf8 = New-Object System.Text.UTF8Encoding($true)

    $json = $Report | ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($jsonPath, $json, $utf8)

    $statusClass = switch ($Report.OverallStatus) {
        'Critic' { 'critical' }
        'Necesită atenție' { 'warning' }
        default { 'healthy' }
    }
    $operatorIdentity=if($Report.PSObject.Properties['OperatorIdentity'] -and $Report.OperatorIdentity){$Report.OperatorIdentity}else{[pscustomobject]@{CompanyName='Corevia Tech Solutions';OperatorName='';DisplayName='Corevia Tech Solutions'}}

    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine('<!doctype html><html lang="ro"><head><meta charset="utf-8">')
    $null = $sb.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $null = $sb.AppendLine("<title>Raport de intervenție - $(Convert-PCMHtmlText $Report.ComputerName)</title>")
    $null = $sb.AppendLine(@'
<style>
:root{--ink:#172033;--muted:#64748b;--line:#dbe3ef;--surface:#fff;--page:#f4f7fb;--blue:#2563eb;--critical:#b91c1c;--warning:#b45309;--ok:#15803d;--info:#0369a1}
 *{box-sizing:border-box}body{margin:0;background:var(--page);color:var(--ink);font-family:Segoe UI,Arial,sans-serif;font-size:14px}.page{max-width:1200px;margin:28px auto;padding:0 22px 48px}.hero{background:linear-gradient(135deg,#172554,#1d4ed8);color:#fff;border-radius:18px;padding:28px 30px;box-shadow:0 14px 34px rgba(30,64,175,.18)}h1{margin:0 0 7px;font-size:28px}.subtitle{opacity:.82}.status{display:inline-block;margin-top:18px;padding:8px 13px;border-radius:999px;font-weight:700;background:#fff;color:#172554}.status.critical{color:var(--critical)}.status.warning{color:var(--warning)}.status.healthy{color:var(--ok)}.metrics,.scoregrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:12px;margin:18px 0}.metric,.score{background:var(--surface);border:1px solid var(--line);border-radius:13px;padding:15px;box-shadow:0 4px 14px rgba(15,23,42,.04)}.metric b,.score b{font-size:22px;display:block}.metric span,.score span{color:var(--muted);font-size:12px}.score small{display:block;color:var(--muted);margin-top:7px;line-height:1.35}.score.good{border-top:4px solid var(--ok)}.score.attention{border-top:4px solid var(--warning)}.status.healthy{color:var(--ok)}section{background:var(--surface);border:1px solid var(--line);border-radius:14px;padding:20px;margin-top:16px;overflow:hidden}h2{margin:0 0 15px;font-size:19px}h3{margin:24px 0 10px;font-size:16px;color:#1e3a8a}h4{color:#1e3a8a}table{width:100%;border-collapse:collapse;font-size:13px;table-layout:auto}th{text-align:left;background:#eef3fa;color:#334155}th,td{padding:9px 10px;border-bottom:1px solid var(--line);vertical-align:top;overflow-wrap:anywhere}tr:last-child td{border-bottom:0}.findings th:nth-child(1){width:11%}.findings th:nth-child(2){width:13%}.findings th:nth-child(3){width:22%}.findings th:nth-child(4){width:27%}.findings th:nth-child(5){width:27%}.actions th:nth-child(1){width:13%}.actions th:nth-child(2){width:18%}.actions th:nth-child(3){width:8%}.actions th:nth-child(4){width:25%}.actions th:nth-child(5){width:36%}.keyvalue th{width:28%;white-space:nowrap}.keyvalue td{width:72%}.adaptercard,.diaggroup,.topologycard{break-inside:avoid}.topologycard{margin:0 0 12px}.adapterkv{table-layout:fixed;margin-bottom:10px}.adapterkv th{width:18%;white-space:nowrap}.adapterkv td{width:32%}.badge{font-weight:700;white-space:nowrap}.badge.Critic,.badge.Negativ{color:var(--critical)}.badge.Avertizare{color:var(--warning)}.badge.OK,.badge.Pozitiv{color:var(--ok)}.badge.Informare,.badge.Neschimbat{color:var(--info)}.empty{color:var(--muted);font-style:italic}.footer{color:var(--muted);font-size:12px;margin-top:20px;text-align:center}.note{padding:12px 14px;background:#eff6ff;border-left:4px solid var(--blue);border-radius:8px;color:#1e3a8a}.printpage{display:none}@media(max-width:900px){.metrics,.scoregrid{grid-template-columns:repeat(2,1fr)}}@page{size:A4;margin:11mm 11mm 15mm}@media print{body{background:#fff;font-size:10px}.page{max-width:none;margin:0;padding:0}.hero,.metric,.score,.keyvalue,.adapterkv,.diaggroup,.topologycard{box-shadow:none;break-inside:avoid}.hero{border-radius:8px;padding:18px 20px}.metrics,.scoregrid{grid-template-columns:repeat(4,1fr);gap:7px}.metric,.score{padding:9px}.metric b,.score b{font-size:16px}section{border-radius:6px;padding:12px;margin-top:10px;overflow:visible}h2,h3,h4{break-after:avoid}thead{display:table-header-group}tr{break-inside:avoid}th,td{padding:5px 6px}.footer{margin-top:12px}.printpage{display:block;position:fixed;left:0;right:0;bottom:-10mm;text-align:center;font-family:Segoe UI,Arial,sans-serif;font-size:8px;color:#64748b}.printpage:after{content:"Pagina " counter(page) " / " counter(pages)}}
 .findingcard{break-inside:avoid;margin:0 0 14px;border:1px solid var(--line);border-left:4px solid var(--blue);border-radius:8px;padding:0 12px 10px}.findingcard h3{margin:12px 0 8px}.findingcard .keyvalue{table-layout:fixed}.sectionintro{color:var(--muted);margin:-7px 0 11px;line-height:1.45}@media print{.findingcard{break-inside:avoid}.evidence{border:0;padding:0;overflow:visible}}
 .score.critical{border-top:4px solid var(--critical)}
 .printpage{display:none!important}th+th,td+td{border-left:1px solid #edf2f7}
 </style></head><body><main class="page">
'@)

    $null = $sb.AppendLine('<div class="printpage"></div><header class="hero">')
    $null = $sb.AppendLine('<h1>Raport de intervenție — probleme, dovezi și acțiuni</h1>')
    $null = $sb.AppendLine("<div class=""subtitle""><b>$(Convert-PCMHtmlText $operatorIdentity.DisplayName)</b> &nbsp;•&nbsp; Corevia PC Toolkit v$(Convert-PCMHtmlText $Report.ToolVersion)</div>")
    $profileText = if ($Report.PSObject.Properties['Profile']) { $Report.Profile } else { 'Standard' }
    $null = $sb.AppendLine("<div class=""subtitle"">PC: <b>$(Convert-PCMHtmlText $Report.ComputerName)</b> &nbsp;•&nbsp; Profil: $(Convert-PCMHtmlText $profileText) &nbsp;•&nbsp; Audit: $(Convert-PCMHtmlText $completedAt) &nbsp;•&nbsp; Durată: $(Convert-PCMHtmlText $Report.DurationSeconds) sec.</div>")
    $null = $sb.AppendLine("<div class=""status $statusClass"">Stare generală: $(Convert-PCMHtmlText $Report.OverallStatus)</div></header>")

    $null = $sb.AppendLine('<div class="metrics">')
    $metrics = @(
        @{ Value = $(if($Report.Metrics.PSObject.Properties['HealthScore']){$Report.Metrics.HealthScore}else{'n/a'}); Label = 'Scor general / 100' },
        @{ Value = $Report.Metrics.Critical; Label = 'Constatări critice' },
        @{ Value = $Report.Metrics.Warnings; Label = 'Avertizări' },
        @{ Value = "$($Report.Metrics.PendingUpdates) / $(if($Report.Metrics.PSObject.Properties['AppUpdates']){$Report.Metrics.AppUpdates}else{0})"; Label = 'Update Windows / aplicații' },
        @{ Value = "$($Report.Metrics.SystemDriveFreePct)%"; Label = 'Liber pe discul de sistem' },
        @{ Value = "$($Report.Metrics.MemoryUsedPct)%"; Label = 'RAM utilizat acum' },
        @{ Value = "$($Report.Metrics.UptimeDays) zile"; Label = 'Uptime' },
        @{ Value = $(if($Report.Metrics.PSObject.Properties['MonthlyChecklist']){$Report.Metrics.MonthlyChecklist}else{'n/a'}); Label = 'Checklist lunar OK' }
    )
    foreach ($metric in $metrics) {
        $null = $sb.AppendLine("<div class=""metric""><b>$(Convert-PCMHtmlText $metric.Value)</b><span>$(Convert-PCMHtmlText $metric.Label)</span></div>")
    }
    $null = $sb.AppendLine('</div>')

    if($Report.PSObject.Properties['HealthAnalysis'] -and @($Report.HealthAnalysis.Categorii).Count -gt 0){
        $null=$sb.AppendLine('<section><h2>Scor explicabil pe categorii</h2><div class="scoregrid">')
        foreach($category in @($Report.HealthAnalysis.Categorii)){
            $class=if([double]$category.Scor -ge 85){'good'}elseif([double]$category.Scor -ge 65){'attention'}else{'critical'}
            $null=$sb.AppendLine("<div class=""score $class""><b>$(Convert-PCMHtmlText $category.Scor)/100</b><span>$(Convert-PCMHtmlText $category.Categorie) - $(Convert-PCMHtmlText $category.Stare)</span><small>$(Convert-PCMHtmlText $category.Explicație)</small></div>")
        }
        $null=$sb.AppendLine('</div><p class="empty">Scorul este orientativ și transparent: penalizările sunt enumerate, iar decizia de remediere rămâne la operator.</p></section>')
    }

    if($Report.PSObject.Properties['BeforeAfter'] -and @($Report.BeforeAfter.Rows).Count -gt 0){
        $null=$sb.AppendLine("<section><h2>Comparație înainte / după mentenanță</h2><p class=""note"">Scor: $(Convert-PCMHtmlText $Report.BeforeAfter.BeforeScore) -> $(Convert-PCMHtmlText $Report.BeforeAfter.AfterScore). Datele au rămas în memorie până la exportul explicit al raportului.</p><table><thead><tr><th>Indicator</th><th>Înainte</th><th>După</th><th>Diferență</th><th>Impact</th></tr></thead><tbody>")
        foreach($row in @($Report.BeforeAfter.Rows)){$impact=Convert-PCMHtmlText $row.Impact;$null=$sb.AppendLine("<tr><td><b>$(Convert-PCMHtmlText $row.Indicator)</b></td><td>$(Convert-PCMHtmlText $row.Înainte)</td><td>$(Convert-PCMHtmlText $row.După)</td><td>$(Convert-PCMHtmlText $row.Diferență)</td><td><span class=""badge $impact"">$impact</span></td></tr>")}
        $null=$sb.AppendLine('</tbody></table></section>')
    }

    if($Report.PSObject.Properties['DegradationAnalysis'] -and @($Report.DegradationAnalysis).Count -gt 0){
        $null=$sb.AppendLine('<section><h2>Degradări relevante față de istoricul anterior</h2><table><thead><tr><th>Indicator</th><th>Anterior</th><th>Acum</th><th>Schimbare</th><th>Evaluare</th></tr></thead><tbody>')
        foreach($row in @($Report.DegradationAnalysis)){$null=$sb.AppendLine("<tr><td>$(Convert-PCMHtmlText $row.Indicator)</td><td>$(Convert-PCMHtmlText $row.Anterior)</td><td>$(Convert-PCMHtmlText $row.Acum)</td><td>$(Convert-PCMHtmlText $row.Schimbare)</td><td><span class=""badge Negativ"">$(Convert-PCMHtmlText $row.Evaluare)</span></td></tr>")}
        $null=$sb.AppendLine('</tbody></table></section>')
    }

    $null = $sb.AppendLine('<section><h2>Probleme și constatări explicate</h2><p class="sectionintro">Sunt afișate numai stările identificate în verificările executate. Pentru fiecare constatare raportul separă dovada, semnificația, impactul posibil și pasul recomandat.</p>')
    if (@($Report.Findings).Count -eq 0) {
        $null = $sb.AppendLine('<p class="empty">Auditul executat nu a identificat probleme sau abateri care să genereze constatări.</p>')
    } else {
        Add-PCMHtmlFindingCards -Builder $sb -Findings @($Report.Findings)
    }
    $null = $sb.AppendLine('</section>')

    $networkSummary=@($Report.Inventory['Audit rețea - rezumat']|Where-Object{$null -ne $_})
    $networkFindings=@($Report.Inventory['Audit rețea - constatări']|Where-Object{$null -ne $_})
    $networkMonitor=@($Report.Inventory['Monitorizare rețea - rezumat']|Where-Object{$null -ne $_})
    $networkMonitorFindings=@($Report.Inventory['Monitorizare rețea - constatări']|Where-Object{$null -ne $_})
    if($networkSummary.Count -gt 0 -or $networkMonitor.Count -gt 0){
        $null=$sb.AppendLine('<section><h2>Diagnostic și monitorizare rețea</h2>')
        if($networkSummary.Count -gt 0 -and $networkSummary[0]){
            $null=$sb.AppendLine('<h3>Rezumat audit rețea</h3><table class="keyvalue"><tbody>')
            $labels=@{AdaptoareActive='Adaptoare active';DuratăSecunde='Durată (secunde)'};foreach($property in @($networkSummary[0].PSObject.Properties)){$label=if($labels[$property.Name]){$labels[$property.Name]}else{$property.Name};$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $label)</th><td>$(Convert-PCMHtmlText $property.Value)</td></tr>")}
            $null=$sb.AppendLine('</tbody></table>')
        }
        if($networkFindings.Count -gt 0){
            $null=$sb.AppendLine('<h3>Constatări rețea explicate</h3>')
            Add-PCMHtmlFindingCards -Builder $sb -Findings $networkFindings
        }
        if($networkMonitor.Count -gt 0 -and $networkMonitor[0]){
            $null=$sb.AppendLine('<h3>Rezumat monitorizare</h3><table class="keyvalue"><tbody>')
            $monitorLabels=@{DuratăSecunde='Durată (secunde)';IntervalSecunde='Interval (secunde)';ȚintăInternet='Țintă internet';PierderiGatewayProcente='Pierderi gateway (%)';PierderiInternetProcente='Pierderi internet (%)';LatențăMedieGatewayMs='Latență medie gateway (ms)';LatențăMedieInternetMs='Latență medie internet (ms)';MACGatewayDistincte='MAC-uri gateway distincte';RxMaxMbps='Rx maxim (Mbps)';TxMaxMbps='Tx maxim (Mbps)'};foreach($property in @($networkMonitor[0].PSObject.Properties)){$label=if($monitorLabels[$property.Name]){$monitorLabels[$property.Name]}else{$property.Name};$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $label)</th><td>$(Convert-PCMHtmlText $property.Value)</td></tr>")}
            $null=$sb.AppendLine('</tbody></table>')
        }
        if($networkMonitorFindings.Count -gt 0){$null=$sb.AppendLine('<p class="note"><b>Observații monitorizare:</b> '+(Convert-PCMHtmlText (@($networkMonitorFindings|ForEach-Object{"[$($_.Severitate)] $($_.Constatare): $($_.Detalii)"}) -join ' • '))+'</p>')}
        $null=$sb.AppendLine('<p class="empty">O suspiciune de buclă L2 din perspectiva stației trebuie confirmată prin STP, MAC-flap, broadcast rate și contoarele porturilor de pe switch.</p></section>')
    }

    $diagnosticGroups=@(
        [pscustomobject]@{Titlu='Triere după simptom';Summary=@($Report.Inventory['Triere după simptom - rezumat']|Where-Object{$null -ne $_});Findings=@($Report.Inventory['Triere după simptom - constatări']|Where-Object{$null -ne $_})},
        [pscustomobject]@{Titlu='Monitorizare lungă';Summary=@($Report.Inventory['Monitorizare lungă - rezumat']|Where-Object{$null -ne $_});Findings=@($Report.Inventory['Monitorizare lungă - constatări']|Where-Object{$null -ne $_})},
        [pscustomobject]@{Titlu='Switch Inspector';Summary=@($Report.Inventory['Switch Inspector - rezumat']|Where-Object{$null -ne $_});Findings=@($Report.Inventory['Switch Inspector - constatări']|Where-Object{$null -ne $_})}
    )
    if(@($diagnosticGroups|Where-Object{$_.Summary.Count -or $_.Findings.Count}).Count){
        $null=$sb.AppendLine('<section><h2>Diagnostic de intervenție și corelare</h2><p class="note">Aceste rezultate provin din operațiile alese explicit în sesiunea curentă și sunt păstrate în raport numai la export.</p>')
        foreach($group in $diagnosticGroups){
            if(-not $group.Summary.Count -and -not $group.Findings.Count){continue};$null=$sb.AppendLine("<div class=""diaggroup""><h3>$(Convert-PCMHtmlText $group.Titlu)</h3>")
            if($group.Summary.Count){$null=$sb.AppendLine('<table class="keyvalue"><tbody>');foreach($property in @($group.Summary[-1].PSObject.Properties)){$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $property.Name)</th><td>$(Convert-PCMHtmlText $property.Value)</td></tr>")};$null=$sb.AppendLine('</tbody></table>')}
            if($group.Findings.Count){Add-PCMHtmlFindingCards -Builder $sb -Findings $group.Findings};$null=$sb.AppendLine('</div>')
        }
        $null=$sb.AppendLine('</section>')
    }

    if ($Report.PSObject.Properties['Changes'] -and @($Report.Changes).Count -gt 0) {
        $null = $sb.AppendLine('<section><h2>Schimbări față de auditul precedent</h2>')
        if ($Report.PreviousReport) { $null = $sb.AppendLine("<p class=""empty"">Raport anterior: $(Convert-PCMHtmlText $Report.PreviousReport)</p>") }
        $null = $sb.AppendLine('<table><thead><tr><th>Impact</th><th>Categorie</th><th>Element</th><th>Înainte</th><th>Acum</th></tr></thead><tbody>')
        foreach ($change in @($Report.Changes)) {
            $impactColor = if ($change.Impact -eq 'Negativ') { 'Critic' } elseif ($change.Impact -eq 'Pozitiv') { 'OK' } else { 'Informare' }
            $null = $sb.AppendLine("<tr><td><span class=""badge $impactColor"">$(Convert-PCMHtmlText $change.Impact)</span></td><td>$(Convert-PCMHtmlText $change.Categorie)</td><td><b>$(Convert-PCMHtmlText $change.Element)</b></td><td>$(Convert-PCMHtmlText $change.Înainte)</td><td>$(Convert-PCMHtmlText $change.Acum)</td></tr>")
        }
        $null = $sb.AppendLine('</tbody></table></section>')
    }

    if ($Report.PSObject.Properties['SessionActions'] -and @($Report.SessionActions).Count -gt 0) {
        $null = $sb.AppendLine('<section><h2>Operații efectuate în sesiune</h2><table class="actions"><thead><tr><th>Data</th><th>Operație</th><th>Succes</th><th>Rezumat</th><th>Detalii</th></tr></thead><tbody>')
        foreach($action in @($Report.SessionActions)){
            $null=$sb.AppendLine("<tr><td>$(Convert-PCMHtmlText $action.Data)</td><td>$(Convert-PCMHtmlText $action.Operație)</td><td>$(Convert-PCMHtmlText $action.Succes)</td><td>$(Convert-PCMHtmlText $action.Rezumat)</td><td>$(Convert-PCMHtmlText $action.Detalii)</td></tr>")
        }
        $null=$sb.AppendLine('</tbody></table></section>')
    }

    $null = $sb.AppendLine('<section><h2>Date găsite și dovezi tehnice</h2><p class="sectionintro">Secțiunile de mai jos conțin numai date colectate efectiv. Tabelele goale și componentele indisponibile sunt omise.</p></section>')
    foreach ($sectionName in $Report.Inventory.Keys) {
        $view=Get-PCMPdfInventoryView -SectionName $sectionName -Rows @($Report.Inventory[$sectionName]) -Compact:(-not $CompleteInventory)
        if($view.Skip){continue}
        $rows=@($view.Rows)
        if ($rows.Count -eq 0 -or $null -eq $rows[0]) {
            continue
        }
        $null = $sb.AppendLine('<section class="evidence">')
        if($sectionName -notin @('OPS LAB - topologie noduri','OPS LAB - SNMP componente ENTITY-MIB')){$null = $sb.AppendLine("<h3>$(Convert-PCMHtmlText $sectionName)</h3><p class=""sectionintro"">$(Convert-PCMHtmlText (Get-PCMReportSectionExplanation $sectionName))</p>")}

        $properties=@($view.Properties)
        if($sectionName -eq 'Audit rețea - adaptoare'){
            foreach($row in $rows){
                $errors="$($row.EroriPrimire) / $($row.EroriTrimitere)";$discards="$($row.DiscardPrimire) / $($row.DiscardTrimitere)"
                $adapterLabel=if($row.Descriere){"$($row.Interfață) - $($row.Descriere)"}else{[string]$row.Interfață};$null=$sb.AppendLine("<div class=""adaptercard""><p><b>$(Convert-PCMHtmlText $adapterLabel)</b></p><table class=""adapterkv""><tbody>")
                foreach($pair in @(@('Stare',$row.Stare,'Viteză',$row.Viteză),@('Adresă MAC',$row.AdresăMAC,'IPv4',$row.IPv4),@('Gateway',$row.Gateway,'DNS',$row.DNS),@('Erori Rx / Tx',$errors,'Discard Rx / Tx',$discards))){$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $pair[0])</th><td>$(Convert-PCMHtmlText $pair[1])</td><th>$(Convert-PCMHtmlText $pair[2])</th><td>$(Convert-PCMHtmlText $pair[3])</td></tr>")}
                $null=$sb.AppendLine('</tbody></table></div>')
            }
            $null=$sb.AppendLine('</section>');continue
        }
        if($sectionName -eq 'Suport producător'){
            $null=$sb.AppendLine('<table class="keyvalue"><tbody>')
            foreach($property in $properties){$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $property)</th><td>$(Convert-PCMHtmlText $rows[0].PSObject.Properties[$property].Value)</td></tr>")}
            $null=$sb.AppendLine('</tbody></table>')
            $null=$sb.AppendLine('</section>');continue
        }
        if($sectionName -eq 'OPS LAB - topologie noduri'){
            $firstTopologyRow=$true
            foreach($row in $rows){
                $label=@($row.Tip,$row.Nume,$row.Adresă|Where-Object{$_}) -join ' // '
                $heading=if($firstTopologyRow){"<h3>$(Convert-PCMHtmlText $sectionName)</h3>"}else{''};$firstTopologyRow=$false
                $null=$sb.AppendLine("<div class=""topologycard"">$heading<h4>$(Convert-PCMHtmlText $label)</h4><table class=""keyvalue""><tbody>")
                foreach($pair in @(
                    @('Tip identificat',$row.TipIdentificat),@('Stare',$row.Stare),@('Adresă IP',$row.Adresă),@('Adresă MAC',$row.MAC),
                    @('Producător probabil',$row.ProducătorProbabil),@('Model probabil',$row.ModelProbabil),@('Sistem probabil',$row.SistemProbabil),
                    @('Încredere identificare',$row.IdentificareÎncredere),@('Dovezi identificare',$row.IdentificareDovezi),
                    @('Încredere surse',$(if($row.Încredere){"$($row.Încredere)%"}else{''})),@('Surse',@($row.Surse)-join ', ')
                )){if($null-ne$pair[1] -and -not[string]::IsNullOrWhiteSpace([string]$pair[1])){$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $pair[0])</th><td>$(Convert-PCMHtmlText $pair[1])</td></tr>")}}
                foreach($attribute in @($row.Atribute)){if($attribute -and $attribute.Câmp){$source=if($attribute.Sursă){" [$($attribute.Sursă)]"}else{''};$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $attribute.Câmp)</th><td>$(Convert-PCMHtmlText ("$($attribute.Valoare)$source"))</td></tr>")}}
                foreach($note in @($row.Observații|Where-Object{$_})){$null=$sb.AppendLine("<tr><th>Observație</th><td>$(Convert-PCMHtmlText $note)</td></tr>")}
                $null=$sb.AppendLine('</tbody></table></div>')
            }
            $null=$sb.AppendLine('</section>');continue
        }
        if($sectionName -eq 'OPS LAB - SNMP componente ENTITY-MIB'){
            $firstSnmpComponent=$true
            foreach($row in $rows){
                $label=if($row.Nume){[string]$row.Nume}elseif($row.Model){[string]$row.Model}else{"Componentă $($row.Index)"};$heading=if($firstSnmpComponent){"<h3>$(Convert-PCMHtmlText $sectionName)</h3>"}else{''};$firstSnmpComponent=$false;$null=$sb.AppendLine("<div class=""topologycard"">$heading<h4>$(Convert-PCMHtmlText $label)</h4><table class=""keyvalue""><tbody>")
                foreach($property in @($row.PSObject.Properties|Where-Object{$null-ne$_.Value -and -not[string]::IsNullOrWhiteSpace([string]$_.Value)})){$null=$sb.AppendLine("<tr><th>$(Convert-PCMHtmlText $property.Name)</th><td>$(Convert-PCMHtmlText $property.Value)</td></tr>")};$null=$sb.AppendLine('</tbody></table></div>')
            }
            $null=$sb.AppendLine('</section>');continue
        }
        $null = $sb.AppendLine('<table><thead><tr>')
        foreach ($property in $properties) { $null = $sb.AppendLine("<th>$(Convert-PCMHtmlText $property)</th>") }
        $null = $sb.AppendLine('</tr></thead><tbody>')
        foreach ($row in $rows) {
            $null = $sb.AppendLine('<tr>')
            foreach ($property in $properties) {
                $value = $row.PSObject.Properties[$property].Value
                $null = $sb.AppendLine("<td>$(Convert-PCMHtmlText $value)</td>")
            }
            $null = $sb.AppendLine('</tr>')
        }
        $null = $sb.AppendLine('</tbody></table>')
        if($view.Truncated){
            $null=$sb.AppendLine("<p class=""empty"">Afișate primele $($rows.Count) din $($view.OriginalCount) înregistrări. Istoricul tehnic local păstrează setul complet.</p>")
        }
        $null=$sb.AppendLine('</section>')
    }

    if (@($Report.AuditErrors).Count -gt 0) {
        $null = $sb.AppendLine('<section><h2>Limitări întâlnite la scanare</h2><div class="note">')
        $null = $sb.AppendLine((Convert-PCMHtmlText (@($Report.AuditErrors) -join ' • ')))
        $null = $sb.AppendLine('</div></section>')
    }
    $editionText=if($Report.PSObject.Properties['ToolEdition']){$Report.ToolEdition}else{'Full'}
    $null = $sb.AppendLine("<div class=""footer"">Generat local de <b>$(Convert-PCMHtmlText $operatorIdentity.DisplayName)</b> cu Corevia PC Toolkit $(Convert-PCMHtmlText $editionText) v$(Convert-PCMHtmlText $Report.ToolVersion). Raportul sesiunii este construit în memorie, iar acest fișier a fost salvat explicit de operator. Nu înlocuiește backup-ul și procedurile organizației.</div>")
    $null = $sb.AppendLine('</main></body></html>')

    $reportHtml=$sb.ToString()
    if("Corevia.FieldLanguage" -as [type]){$reportHtml=[Corevia.FieldLanguage]::Html($reportHtml)}
    [System.IO.File]::WriteAllText($htmlPath, $reportHtml, $utf8)
    return [pscustomobject]@{ HtmlPath = $htmlPath; JsonPath = $jsonPath; Folder = $computerFolder }
}

function Export-PCMAuditHtml {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report,[Parameter(Mandatory=$true)][string]$DestinationPath)
    $destination=[IO.Path]::GetFullPath($DestinationPath);$folder=Split-Path -Parent $destination
    if(-not $folder){throw 'Destinația HTML nu este validă.'};if(-not(Test-Path -LiteralPath $folder)){New-Item -ItemType Directory -Path $folder -Force|Out-Null}
    $tempRoot=[IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')+'\';$staging=Join-Path $env:TEMP ("PCM-HTML-{0}" -f [guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $staging -Force|Out-Null
    try{
        $saved=Save-PCMAuditReport -Report $Report -ReportsRoot $staging -CompleteInventory
        Copy-Item -LiteralPath $saved.HtmlPath -Destination $destination -Force
        $bytes=[IO.File]::ReadAllBytes($destination);if($bytes.Length -lt 32){throw 'Fișierul HTML generat este gol sau incomplet.'}
        return [pscustomobject]@{Path=$destination;Bytes=$bytes.Length}
    }finally{
        if(Test-Path -LiteralPath $staging){$resolved=(Resolve-Path -LiteralPath $staging).Path;if(($resolved+'\').StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase)){Remove-Item -LiteralPath $resolved -Recurse -Force}}
    }
}

function Export-PCMAuditPdf {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report,[Parameter(Mandatory=$true)][string]$DestinationPath)
    $browser=Find-PCMPdfBrowser
    if(-not $browser){throw 'Microsoft Edge sau Google Chrome nu a fost găsit. Exportul PDF necesită un browser Chromium instalat.'}
    $destination=[IO.Path]::GetFullPath($DestinationPath)
    $destinationFolder=Split-Path -Parent $destination
    if(-not $destinationFolder){throw 'Destinația PDF nu este validă.'}
    if(-not(Test-Path -LiteralPath $destinationFolder)){$null=New-Item -ItemType Directory -Path $destinationFolder -Force}

    # Chromium este mult mai fiabil când scrie mai întâi într-un folder local scurt.
    # Copierea pe destinația aleasă (inclusiv SSD extern / UNC) se face numai după
    # validarea semnăturii PDF, astfel încât un export eșuat nu lasă un fișier fals.
    $tempRoot=[IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')+'\'
    $staging=Join-Path $env:TEMP ("PCM-PDF-{0}" -f [guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $staging -Force
    try{
        $saved=Save-PCMAuditReport -Report $Report -ReportsRoot $staging
        $uri=(New-Object Uri($saved.HtmlPath)).AbsoluteUri
        $attemptErrors=New-Object 'System.Collections.Generic.List[string]'
        $generatedPdf='';$exitCode=-1;$usedMode=''
        foreach($mode in @('new','legacy')){
            $attemptRoot=Join-Path $staging $mode
            $profile=Join-Path $attemptRoot 'profile'
            $candidate=Join-Path $attemptRoot 'report.pdf'
            $null=New-Item -ItemType Directory -Path $profile -Force
            $stdout=Join-Path $attemptRoot 'browser.stdout.log';$stderr=Join-Path $attemptRoot 'browser.stderr.log'
            $headless=if($mode -eq 'new'){'--headless=new'}else{'--headless'}
            $arguments=@(
                $headless,'--disable-gpu','--disable-extensions','--disable-background-networking','--no-first-run',
                '--allow-file-access-from-files','--run-all-compositor-stages-before-draw','--no-pdf-header-footer',
                '--print-to-pdf-no-header',"--user-data-dir=`"$profile`"","--print-to-pdf=`"$candidate`"","`"$uri`""
            )
            try{
                $process=Start-Process -FilePath $browser -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
                if(-not $process.WaitForExit(120000)){try{$process.Kill()}catch{};$attemptErrors.Add("${mode}: timeout după 120 secunde")|Out-Null;continue}
                [void]$process.WaitForExit();$process.Refresh();$exitCode=if($process.HasExited){[int]$process.ExitCode}else{-1}

                # Edge poate închide procesul părinte înainte ca procesul headless copil
                # să termine scrierea. Așteptăm un fișier PDF stabil, nu doar ExitCode 0.
                $deadline=(Get-Date).AddSeconds(30);$lastLength=-1L;$stableReads=0
                while((Get-Date) -lt $deadline){
                    if(Test-Path -LiteralPath $candidate){
                        try{
                            $length=(Get-Item -LiteralPath $candidate -ErrorAction Stop).Length
                            if($length -gt 5 -and $length -eq $lastLength){$stableReads++}else{$stableReads=0;$lastLength=$length}
                            if($stableReads -ge 2){
                                $header=[IO.File]::ReadAllBytes($candidate)
                                if($header.Length -ge 5 -and [Text.Encoding]::ASCII.GetString($header,0,4) -eq '%PDF'){$generatedPdf=$candidate;$usedMode=$mode;break}
                            }
                        }catch{}
                    }
                    Start-Sleep -Milliseconds 250
                }
                if($generatedPdf){break}
                $browserError='';if(Test-Path -LiteralPath $stderr){$browserError=([IO.File]::ReadAllText($stderr)-replace "`r|`n",' ').Trim()}
                if($browserError.Length -gt 280){$browserError=$browserError.Substring(0,280)+'…'}
                $attemptErrors.Add("${mode}: browser code $exitCode$(if($browserError){"; $browserError"})")|Out-Null
            }catch{$attemptErrors.Add("${mode}: $($_.Exception.Message)")|Out-Null}
        }
        if(-not $generatedPdf){throw "Browserul nu a creat un PDF valid după cele două încercări. $($attemptErrors -join ' | ')"}

        try{[IO.File]::Copy($generatedPdf,$destination,$true)}catch{throw "PDF-ul a fost generat, dar nu a putut fi copiat la destinație. Verifică dacă fișierul este deschis sau locația este protejată. $($_.Exception.Message)"}
        $bytes=[IO.File]::ReadAllBytes($destination)
        if($bytes.Length -lt 5 -or [Text.Encoding]::ASCII.GetString($bytes,0,4) -ne '%PDF'){throw 'Fișierul copiat la destinație nu are o semnătură PDF validă.'}
        return [pscustomobject]@{Path=$destination;Browser=$browser;Bytes=$bytes.Length;ExitCode=$exitCode;Mode=$usedMode}
    }finally{
        if(Test-Path -LiteralPath $staging){
            $resolved=(Resolve-Path -LiteralPath $staging).Path
            if(($resolved+'\').StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase)){Remove-Item -LiteralPath $resolved -Recurse -Force}
        }
    }
}

function Write-PCMActionLog {
    param(
        [Parameter(Mandatory = $true)][string]$LogsRoot,
        [Parameter(Mandatory = $true)][string]$ActionId,
        [Parameter(Mandatory = $true)]$Result,
        [string]$Risk = '',
        $Intervention = $null,
        [string]$Command = '',
        [string]$BeforeReport = ''
    )

    if (-not (Test-Path -LiteralPath $LogsRoot)) { $null = New-Item -ItemType Directory -Path $LogsRoot -Force }
    $logPath = Join-Path $LogsRoot ("Actions-{0}-{1}.log" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyy-MM'))
    $lines = @(
        ('=' * 78),
        'COREVIA TECH SOLUTIONS // EXECUTION LOG',
        "Operator: $(if($Intervention -and $Intervention.PSObject.Properties['OperatorIdentity']){$Intervention.OperatorIdentity}else{'Corevia Tech Solutions'})",
        "Session ID: $(if($Intervention -and $Intervention.PSObject.Properties['SessionId']){$Intervention.SessionId}else{'n/a'})",
        "Data: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
        "PC: $env:COMPUTERNAME",
        "Acțiune: $ActionId",
        "Nivel risc: $Risk",
        "Comandă/motor: $Command",
        "Raport înainte: $BeforeReport",
        "Succes: $($Result.Success)",
        "Rezumat: $($Result.Summary)",
        "Cod ieșire: $($Result.ExitCode)",
        "Restart recomandat: $($Result.RebootRecommended)",
        'Detalii:',
        [string]$Result.Details,
        ''
    )
    $logText = ($lines -join [Environment]::NewLine) + [Environment]::NewLine
    [System.IO.File]::AppendAllText($logPath, $logText, (New-Object System.Text.UTF8Encoding($true)))
    return $logPath
}
