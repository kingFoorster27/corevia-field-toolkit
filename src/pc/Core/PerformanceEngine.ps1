#requires -Version 5.1

function Convert-PCMPerformanceNumber {
    param($Value)
    if ($null -eq $Value) { return 0 }
    try { return [double]$Value } catch { return 0 }
}

function Get-PCMPerformanceSnapshot {
    $cpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $memory = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction SilentlyContinue
    $disk = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $network = @(Get-CimInstance Win32_PerfFormattedData_Tcpip_NetworkInterface -ErrorAction SilentlyContinue)
    $processes = @(Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notin @('_Total', 'Idle') } | Sort-Object PercentProcessorTime -Descending | Select-Object -First 5)
    $networkBytes = [double](($network | Measure-Object BytesTotalPersec -Sum).Sum)

    return [pscustomobject][ordered]@{
        Timestamp = Get-Date
        CpuPct = Convert-PCMPerformanceNumber $cpu.PercentProcessorTime
        MemoryCommittedPct = Convert-PCMPerformanceNumber $memory.PercentCommittedBytesInUse
        MemoryAvailableMB = Convert-PCMPerformanceNumber $memory.AvailableMBytes
        DiskActivePct = Convert-PCMPerformanceNumber $disk.PercentDiskTime
        DiskQueue = [math]::Round((Convert-PCMPerformanceNumber $disk.AvgDiskQueueLength), 2)
        DiskReadsPerSec = Convert-PCMPerformanceNumber $disk.DiskReadsPersec
        DiskWritesPerSec = Convert-PCMPerformanceNumber $disk.DiskWritesPersec
        DiskReadLatencyMs = [math]::Round((Convert-PCMPerformanceNumber $disk.AvgDisksecPerRead) * 1000, 2)
        DiskWriteLatencyMs = [math]::Round((Convert-PCMPerformanceNumber $disk.AvgDisksecPerWrite) * 1000, 2)
        NetworkKBPerSec = [math]::Round($networkBytes / 1KB, 1)
        TopProcesses = (($processes | ForEach-Object { "$($_.Name)=$($_.PercentProcessorTime)%" }) -join '; ')
    }
}

function New-PCMPerformanceHtml {
    param($Summary, [object[]]$Samples, [string]$Path)
    $encode = { param($v) [System.Net.WebUtility]::HtmlEncode([string]$v) }
    $rows = New-Object Text.StringBuilder
    foreach ($sample in $Samples) {
        $null = $rows.AppendLine("<tr><td>$(&$encode $sample.Timestamp)</td><td>$($sample.CpuPct)%</td><td>$($sample.MemoryCommittedPct)%</td><td>$($sample.DiskActivePct)%</td><td>$($sample.DiskQueue)</td><td>$($sample.DiskReadLatencyMs) ms</td><td>$($sample.DiskWriteLatencyMs) ms</td><td>$($sample.NetworkKBPerSec) KB/s</td><td>$(&$encode $sample.TopProcesses)</td></tr>")
    }
    $html = @"
<!doctype html><html lang="ro"><head><meta charset="utf-8"><title>Monitorizare performanță</title><style>
body{font-family:Segoe UI,Arial;margin:28px;color:#172033;background:#f4f7fb}h1{color:#1e3a8a}.cards{display:flex;gap:12px;flex-wrap:wrap}.card{background:#fff;border:1px solid #dbe3ef;border-radius:12px;padding:14px;min-width:150px}.card b{font-size:22px;display:block}table{width:100%;border-collapse:collapse;background:#fff;margin-top:18px;font-size:12px}th,td{padding:8px;border-bottom:1px solid #e2e8f0;text-align:left}th{background:#eaf0f8}</style></head><body>
<h1>Monitorizare performanță - $(&$encode $env:COMPUTERNAME)</h1><p>Interval $($Summary.DurationMinutes) minute, $($Samples.Count) eșantioane.</p>
<div class="cards"><div class="card"><b>$($Summary.CpuAverage)%</b>CPU mediu</div><div class="card"><b>$($Summary.CpuMaximum)%</b>CPU maxim</div><div class="card"><b>$($Summary.MemoryMaximum)%</b>RAM maxim</div><div class="card"><b>$($Summary.DiskQueueMaximum)</b>Queue disc maxim</div><div class="card"><b>$($Summary.DiskLatencyMaximumMs) ms</b>Latență disc maximă</div></div>
<table><thead><tr><th>Data</th><th>CPU</th><th>RAM</th><th>Disc activ</th><th>Queue</th><th>Read latency</th><th>Write latency</th><th>Rețea</th><th>Procese principale</th></tr></thead><tbody>$($rows.ToString())</tbody></table></body></html>
"@
    if("Corevia.FieldLanguage" -as [type]){$html=[Corevia.FieldLanguage]::Html($html)};[IO.File]::WriteAllText($Path, $html, (New-Object Text.UTF8Encoding($true)))
}

function Invoke-PCMPerformanceCapture {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 10)][int]$DurationMinutes = 5,
        [ValidateRange(2, 30)][int]$IntervalSeconds = 5,
        [string]$ReportsRoot = '',
        [switch]$Persist,
        [string]$ToolRoot = ''
    )

    $started = Get-Date
    $sampleCount = [math]::Max(1, [math]::Floor(($DurationMinutes * 60) / $IntervalSeconds))
    $samples = New-Object 'System.Collections.Generic.List[object]'
    $sensorSamples=New-Object 'System.Collections.Generic.List[object]';$sensorComputer=$null
    if($ToolRoot -and (Test-Path -LiteralPath (Join-Path $ToolRoot 'Core\DiagnosticEngine.ps1'))){. (Join-Path $ToolRoot 'Core\DiagnosticEngine.ps1');$sensorComputer=Initialize-PCMSensorComputer $ToolRoot}
    try{
        for ($i = 0; $i -lt $sampleCount; $i++) {
            $null = $samples.Add((Get-PCMPerformanceSnapshot))
            if($sensorComputer){foreach($sensor in @(Get-PCMSensorSnapshot $sensorComputer)){$sensorSamples.Add($sensor)|Out-Null}}
            if ($i -lt ($sampleCount - 1)) { Start-Sleep -Seconds $IntervalSeconds }
        }
    }finally{if($sensorComputer){try{$sensorComputer.Close()}catch{}}}

    $sampleArray = $samples.ToArray()
    $cpuMeasure = $sampleArray | Measure-Object CpuPct -Average -Maximum
    $memoryMeasure = $sampleArray | Measure-Object MemoryCommittedPct -Average -Maximum
    $diskMeasure = $sampleArray | Measure-Object DiskActivePct -Average -Maximum
    $queueMeasure = $sampleArray | Measure-Object DiskQueue -Average -Maximum
    $readLatency = $sampleArray | Measure-Object DiskReadLatencyMs -Maximum
    $writeLatency = $sampleArray | Measure-Object DiskWriteLatencyMs -Maximum
    $summary = [pscustomobject][ordered]@{
        ComputerName = $env:COMPUTERNAME; StartedAt = $started; CompletedAt = Get-Date; DurationMinutes = $DurationMinutes
        CpuAverage = [math]::Round($cpuMeasure.Average, 1); CpuMaximum = [math]::Round($cpuMeasure.Maximum, 1)
        MemoryAverage = [math]::Round($memoryMeasure.Average, 1); MemoryMaximum = [math]::Round($memoryMeasure.Maximum, 1)
        DiskAverage = [math]::Round($diskMeasure.Average, 1); DiskMaximum = [math]::Round($diskMeasure.Maximum, 1)
        DiskQueueAverage = [math]::Round($queueMeasure.Average, 2); DiskQueueMaximum = [math]::Round($queueMeasure.Maximum, 2)
        DiskLatencyMaximumMs = [math]::Round([math]::Max($readLatency.Maximum, $writeLatency.Maximum), 2)
        Samples = $samples.Count
    }
    $sensorSummary=if(Get-Command Get-PCMSensorSummary -ErrorAction SilentlyContinue){Get-PCMSensorSummary $sensorSamples.ToArray()}else{$null}
    if($sensorSummary){$summary|Add-Member -NotePropertyName CPU_MaxC -NotePropertyValue $sensorSummary.CPU_MaxC -Force;$summary|Add-Member -NotePropertyName GPU_MaxC -NotePropertyValue $sensorSummary.GPU_MaxC -Force;$summary|Add-Member -NotePropertyName Stocare_MaxC -NotePropertyValue $sensorSummary.Stocare_MaxC -Force}

    $csvPath='';$htmlPath=''
    if($Persist){
        if(-not $ReportsRoot){throw 'ReportsRoot este necesar când se solicită salvarea monitorizării.'}
        $folder = Join-Path $ReportsRoot $env:COMPUTERNAME
        if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $csvPath = Join-Path $folder "Performance-$env:COMPUTERNAME-$stamp.csv"
        $htmlPath = Join-Path $folder "Performance-$env:COMPUTERNAME-$stamp.html"
        $sampleArray | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
        New-PCMPerformanceHtml -Summary $summary -Samples $sampleArray -Path $htmlPath
    }

    $warnings = @()
    if ($summary.CpuAverage -ge 80) { $warnings += 'CPU mediu peste 80%' }
    if ($summary.MemoryMaximum -ge 90) { $warnings += 'RAM peste 90%' }
    if ($summary.DiskQueueMaximum -ge 2) { $warnings += 'disk queue ridicat' }
    if ($summary.DiskLatencyMaximumMs -ge 50) { $warnings += 'latență disc peste 50 ms' }
    $details = "CPU mediu/max: $($summary.CpuAverage)%/$($summary.CpuMaximum)%; RAM max: $($summary.MemoryMaximum)%; disc max: $($summary.DiskMaximum)%; queue max: $($summary.DiskQueueMaximum); latență max: $($summary.DiskLatencyMaximumMs) ms."
    if($sensorSummary){$details+=" Temperatură max observată: CPU $($sensorSummary.CPU_MaxC)°C, GPU $($sensorSummary.GPU_MaxC)°C, stocare $($sensorSummary.Stocare_MaxC)°C."}
    if ($warnings.Count -gt 0) { $details += " Observații: $($warnings -join ', ')." }

    return [pscustomobject][ordered]@{
        Success = $true; Summary = "Monitorizarea de $DurationMinutes minute s-a încheiat; rezultatul este în memorie."; Details = $details
        ExitCode = 0; RebootRecommended = $false; CompletedAt = Get-Date
        PerformanceSummary = $summary; Samples = $sampleArray; SensorSummary=$sensorSummary; SensorSamples=$sensorSamples.ToArray(); CsvPath = $csvPath; HtmlPath = $htmlPath
    }
}
