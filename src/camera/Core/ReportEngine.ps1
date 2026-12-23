Set-StrictMode -Version 2.0

function ConvertTo-HtmlSafe([object]$Value){return [Net.WebUtility]::HtmlEncode([string]$Value)}
function Get-CoreviaReportValue([object]$Object,[string]$Name,[object]$Default=''){if($Object-and$Object.PSObject.Properties[$Name]){return $Object.$Name};return $Default}

function Export-CoreviaInstallationReport {
    param([object]$Project,[object[]]$Inventory,[string]$Root,[switch]$SkipPdf)
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'; $folder=Join-Path $Root 'Reports'
    if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)}
    $base="Corevia-CCTV-$stamp"; $htmlPath=Join-Path $folder "$base.html"; $jsonPath=Join-Path $folder "$base.json"; $csvPath=Join-Path $folder "$base.csv"; $pdfPath=Join-Path $folder "$base.pdf"
    $rows=''
    foreach($d in @($Inventory)){
        $rows += "<tr><td>$(ConvertTo-HtmlSafe $d.Producător)</td><td>$(ConvertTo-HtmlSafe (Get-CoreviaReportValue $d 'Tip' 'CCTV'))</td><td>$(ConvertTo-HtmlSafe $d.IP)</td><td>$(ConvertTo-HtmlSafe $d.MAC)</td><td>$(ConvertTo-HtmlSafe $d.Model)</td><td>$(ConvertTo-HtmlSafe $d.Serie)</td><td>$(ConvertTo-HtmlSafe $d.Firmware)</td><td>$(ConvertTo-HtmlSafe (Get-CoreviaReportValue $d 'ProtocolInventar' (Get-CoreviaReportValue $d 'Protocol' 'Detectare')))</td><td>$(ConvertTo-HtmlSafe $d.Stare)</td></tr>"
    }
    $validationRows='';$validations=if($Project.PSObject.Properties['Validations']){@($Project.Validations)}else{@()}
    foreach($validation in $validations){foreach($item in @($validation.Results)){$validationRows+="<tr><td>$(ConvertTo-HtmlSafe $validation.IP)</td><td>$(ConvertTo-HtmlSafe $item.Verificare)</td><td>$(ConvertTo-HtmlSafe $item.Stare)</td><td>$(ConvertTo-HtmlSafe $item.Detaliu)</td></tr>"}}
    if(-not$validationRows){$validationRows='<tr><td colspan="4">Nu a fost salvată încă o validare finală în proiect.</td></tr>'}
    $snapshotCount=if($Project.PSObject.Properties['ConfigurationSnapshots']){@($Project.ConfigurationSnapshots).Count}else{0}
    $html=@"
<!doctype html><html lang="ro"><head><meta charset="utf-8"><title>Raport Corevia CCTV v2</title><style>
body{font-family:Segoe UI,Arial;color:#122033;margin:28px}header{border-bottom:4px solid #16a98f;padding-bottom:14px}h1{margin:0;color:#0b2940}h2{margin:22px 0 8px;color:#0b2940;font-size:17px}small{color:#527084}.meta{display:grid;grid-template-columns:1fr 1fr 1fr;gap:10px;margin:18px 0}.box{background:#eef4f7;padding:10px;border-left:4px solid #16a98f}table{width:100%;border-collapse:collapse;font-size:9px;table-layout:fixed}th{background:#10273a;color:white;text-align:left}th,td{padding:6px;border:1px solid #c5d2db;overflow-wrap:anywhere;vertical-align:top}.validation{font-size:10px}.foot{margin-top:20px;color:#607989;font-size:10px}@page{size:A4 landscape;margin:10mm}@media print{body{margin:0}}
</style></head><body><header><small>COREVIA / CCTV DEPLOYMENT REPORT V2</small><h1>Raport instalare, configurare și validare</h1></header>
<section class="meta"><div class="box"><b>Client</b><br>$(ConvertTo-HtmlSafe $Project.Client)</div><div class="box"><b>Locație</b><br>$(ConvertTo-HtmlSafe $Project.Site)</div><div class="box"><b>Tehnician</b><br>$(ConvertTo-HtmlSafe $Project.Technician)</div></section>
<p>Generat: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss') · Dispozitive: $(@($Inventory).Count) · Snapshot-uri configurație: $snapshotCount</p>
<table><thead><tr><th>Producător</th><th>Tip</th><th>IP</th><th>MAC</th><th>Model</th><th>Serie</th><th>Firmware</th><th>Protocol</th><th>Stare</th></tr></thead><tbody>$rows</tbody></table>
<h2>Validare finală</h2><table class="validation"><thead><tr><th>IP</th><th>Verificare</th><th>Stare</th><th>Detaliu</th></tr></thead><tbody>$validationRows</tbody></table>
<div class="foot">Raport generat local de Corevia Camera Configurator v2. Parolele și secretele nu sunt incluse. Snapshot-urile de configurație sunt păstrate separat.</div></body></html>
"@
    if("Corevia.FieldLanguage" -as [type]){$html=[Corevia.FieldLanguage]::Html($html)};[IO.File]::WriteAllText($htmlPath,$html,(New-Object Text.UTF8Encoding($true)))
    [IO.File]::WriteAllText($jsonPath,([pscustomobject]@{Project=$Project;Inventory=$Inventory}|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($true)))
    @($Inventory)|Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
    $edge=@("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe","$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")|Where-Object{Test-Path $_}|Select-Object -First 1
    $pdfCreated=$false
    if($edge -and -not $SkipPdf){
        try{
            $htmlFull=[IO.Path]::GetFullPath($htmlPath);$pdfFull=[IO.Path]::GetFullPath($pdfPath);$edgeProfile=Join-Path $env:LOCALAPPDATA 'Corevia\CameraConfigurator\PdfEngine'
            [void](Start-Process -FilePath $edge -ArgumentList @('--headless','--disable-gpu','--no-pdf-header-footer',"--user-data-dir=$edgeProfile","--print-to-pdf=$pdfFull",([Uri]$htmlFull).AbsoluteUri) -PassThru -WindowStyle Hidden)
            $deadline=(Get-Date).AddSeconds(20);while((Get-Date)-lt$deadline -and -not(Test-Path $pdfFull)){Start-Sleep -Milliseconds 200};$pdfCreated=Test-Path $pdfFull;if($pdfCreated){$pdfPath=$pdfFull}
        }catch{}
    }
    return [pscustomobject]@{Html=$htmlPath;Json=$jsonPath;Csv=$csvPath;Pdf=if($pdfCreated){$pdfPath}else{''}}
}
