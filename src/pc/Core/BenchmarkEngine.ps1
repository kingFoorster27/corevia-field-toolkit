#requires -Version 5.1

function Invoke-PCMBenchmarkProcess {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$Arguments,
        [ValidateRange(5,900)][int]$TimeoutSeconds=180,
        $SensorComputer=$null
    )

    $stdout = Join-Path $env:TEMP ("PCM-Benchmark-{0}.out" -f [guid]::NewGuid().ToString('N'))
    $stderr = Join-Path $env:TEMP ("PCM-Benchmark-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try {
        $process = Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $processHandle = $process.Handle
        $sensorSamples=New-Object 'System.Collections.Generic.List[object]';$watch=[Diagnostics.Stopwatch]::StartNew()
        while(-not $process.HasExited -and $watch.Elapsed.TotalSeconds -lt $TimeoutSeconds){if($SensorComputer -and (Get-Command Get-PCMSensorSnapshot -ErrorAction SilentlyContinue)){foreach($sample in @(Get-PCMSensorSnapshot $SensorComputer)){$sensorSamples.Add($sample)|Out-Null}};Start-Sleep -Milliseconds 1000}
        if (-not $process.HasExited) {
            try { $process.Kill() } catch {}
            return [pscustomobject]@{ExitCode=1460;Output='Testul a depășit timpul permis și a fost oprit.';TimedOut=$true;SensorSamples=$sensorSamples.ToArray()}
        }
        [void]$process.WaitForExit()
        $process.Refresh()
        $outText = if (Test-Path -LiteralPath $stdout) { Get-Content -LiteralPath $stdout -Raw -ErrorAction SilentlyContinue } else { '' }
        $errText = if (Test-Path -LiteralPath $stderr) { Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue } else { '' }
        return [pscustomobject]@{ExitCode=$process.ExitCode;Output=(($outText,$errText | Where-Object { $_ }) -join [Environment]::NewLine).Trim();TimedOut=$false;SensorSamples=$sensorSamples.ToArray()}
    } finally {
        Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue
    }
}

function Convert-PCMDiskSpdOutput {
    param([string]$Output)

    $matches = [regex]::Matches($Output,'(?im)^\s*total:\s+(?<bytes>[0-9]+)\s+\|\s+(?<ios>[0-9]+)\s+\|\s+(?<mib>[0-9.,]+)\s+\|\s+(?<iops>[0-9.,]+)\s+\|\s+(?<lat>[0-9.,]+)')
    if ($matches.Count -eq 0) { return [pscustomobject]@{MiBs=0;Iops=0;LatencyMs=0;Parsed=$false} }
    # Prima linie „total” aparține secțiunii Total IO. Liniile următoare sunt
    # subtotaluri Read/Write și pot fi zero într-un test exclusiv de citire.
    $match = $matches[0]
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $parse = {
        param([string]$Value)
        $number = 0.0
        if ([double]::TryParse(($Value -replace ',','.'),[Globalization.NumberStyles]::Float,$culture,[ref]$number)) { return $number }
        return 0.0
    }
    return [pscustomobject]@{
        MiBs=[math]::Round((&$parse $match.Groups['mib'].Value),2)
        Iops=[math]::Round((&$parse $match.Groups['iops'].Value),2)
        LatencyMs=[math]::Round((&$parse $match.Groups['lat'].Value),3)
        Parsed=$true
    }
}

function Convert-PCM7ZipBenchmarkOutput {
    param([string]$Output)

    $line = @($Output -split "`r?`n" | Where-Object { $_ -match '^\s*(Tot|Total):' } | Select-Object -Last 1)
    if (-not $line) { return [pscustomobject]@{ScoreMips=0;Parsed=$false;Line=''} }
    $numbers = @([regex]::Matches($line[0],'[0-9]+') | ForEach-Object { [int64]$_.Value })
    $score = if ($numbers.Count) { $numbers[$numbers.Count-1] } else { 0 }
    return [pscustomobject]@{ScoreMips=$score;Parsed=($score -gt 0);Line=$line[0].Trim()}
}

function Get-PCMBenchmarkProfile {
    param([ValidateSet('Rapid','Standard','Extins')][string]$Profile)
    switch ($Profile) {
        'Rapid' { return [pscustomobject]@{DiskSeconds=5;DiskSizeMB=128;CpuDictionary='16m';TimeoutSeconds=150;EstimatedSeconds=45} }
        'Extins' { return [pscustomobject]@{DiskSeconds=30;DiskSizeMB=1024;CpuDictionary='64m';TimeoutSeconds=480;EstimatedSeconds=180} }
        default { return [pscustomobject]@{DiskSeconds=10;DiskSizeMB=512;CpuDictionary='32m';TimeoutSeconds=240;EstimatedSeconds=90} }
    }
}

function Invoke-PCMBenchmarkSuite {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ToolRoot,
        [ValidateSet('Rapid','Standard','Extins')][string]$Profile='Rapid',
        [string]$TargetFolder=$env:TEMP
    )

    $started = Get-Date
    $profileDefinition = Get-PCMBenchmarkProfile $Profile
    if (-not (Test-Path -LiteralPath $TargetFolder -PathType Container)) { throw 'Folderul ales pentru testul de disc nu există.' }
    $target = [IO.Path]::GetFullPath($TargetFolder)
    $drive = Get-PSDrive -Name ([IO.Path]::GetPathRoot($target).TrimEnd('\').TrimEnd(':')) -ErrorAction SilentlyContinue
    $required = ($profileDefinition.DiskSizeMB * 1MB) + 1GB
    if ($drive -and $drive.Free -lt $required) { throw "Spațiu insuficient pentru profilul $Profile. Sunt necesari cel puțin $([math]::Round($required/1GB,1)) GB liberi." }

    . (Join-Path $ToolRoot 'Core\UtilityManager.ps1')
    . (Join-Path $ToolRoot 'Core\DiagnosticEngine.ps1')
    $catalog = @(Get-PCMUtilityCatalog $ToolRoot)
    $diskDefinition = $catalog | Where-Object Id -eq 'DiskSpd' | Select-Object -First 1
    $cpuDefinition = $catalog | Where-Object Id -eq 'SevenZip' | Select-Object -First 1
    $diskSpd = Find-PCMUtilityExecutable $diskDefinition
    $sevenZip = Find-PCMUtilityExecutable $cpuDefinition
    if (-not $diskSpd) { throw 'Microsoft DiskSpd nu este disponibil. Instalează utilitarele recomandate din fila Utilitare.' }

    $testFile = Join-Path $target ("PCM-Benchmark-{0}.dat" -f [guid]::NewGuid().ToString('N'))
    $readResult = $null
    $mixedResult = $null
    $cpuResult = $null
    $sensorComputer=Initialize-PCMSensorComputer $ToolRoot
    try {
        $common = @("-c$($profileDefinition.DiskSizeMB)M","-d$($profileDefinition.DiskSeconds)",'-W2','-C2','-r','-t2','-o4','-b64K','-Sh','-L')
        $readResult = Invoke-PCMBenchmarkProcess -FilePath $diskSpd -Arguments ($common + '-w0' + ("`"{0}`"" -f $testFile)) -TimeoutSeconds $profileDefinition.TimeoutSeconds -SensorComputer $sensorComputer
        if ($readResult.ExitCode -ne 0) { throw "DiskSpd read a eșuat cu codul $($readResult.ExitCode): $($readResult.Output)" }
        $mixedArgs = @("-d$($profileDefinition.DiskSeconds)",'-W2','-C2','-r','-t2','-o4','-b64K','-Sh','-L','-w30',("`"{0}`"" -f $testFile))
        $mixedResult = Invoke-PCMBenchmarkProcess -FilePath $diskSpd -Arguments $mixedArgs -TimeoutSeconds $profileDefinition.TimeoutSeconds -SensorComputer $sensorComputer
        if ($mixedResult.ExitCode -ne 0) { throw "DiskSpd mixed a eșuat cu codul $($mixedResult.ExitCode): $($mixedResult.Output)" }

        if ($sevenZip) {
            $cpuResult = Invoke-PCMBenchmarkProcess -FilePath $sevenZip -Arguments @('b',"-md=$($profileDefinition.CpuDictionary)",'-mmt=on') -TimeoutSeconds $profileDefinition.TimeoutSeconds -SensorComputer $sensorComputer
        }
    } finally {
        if($sensorComputer){try{$sensorComputer.Close()}catch{}}
        $testFullPath = [IO.Path]::GetFullPath($testFile)
        $targetRoot = $target.TrimEnd('\') + '\'
        if ($testFullPath.StartsWith($targetRoot,[StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $testFullPath -Force -ErrorAction SilentlyContinue }
    }

    $read = Convert-PCMDiskSpdOutput $readResult.Output
    $mixed = Convert-PCMDiskSpdOutput $mixedResult.Output
    $cpu = if ($cpuResult) { Convert-PCM7ZipBenchmarkOutput $cpuResult.Output } else { [pscustomobject]@{ScoreMips=0;Parsed=$false;Line='7-Zip nu este disponibil.'} }
    $sensorSamples=@($readResult.SensorSamples)+@($mixedResult.SensorSamples)+@($cpuResult.SensorSamples)
    $sensorSummary=Get-PCMSensorSummary $sensorSamples
    $summary = [pscustomobject][ordered]@{
        Profil=$Profile;Pornit=$started;Finalizat=Get-Date;FolderTest=$target
        CPUScorMIPS=$cpu.ScoreMips
        DiscCitireMiBs=$read.MiBs;DiscCitireIOPS=$read.Iops;DiscCitireLatențăMs=$read.LatencyMs
        DiscMixtMiBs=$mixed.MiBs;DiscMixtIOPS=$mixed.Iops;DiscMixtLatențăMs=$mixed.LatencyMs
        FișierTestMB=$profileDefinition.DiskSizeMB;DuratăFazăSecunde=$profileDefinition.DiskSeconds
        CPU_MaxC=$sensorSummary.CPU_MaxC;GPU_MaxC=$sensorSummary.GPU_MaxC;Stocare_MaxC=$sensorSummary.Stocare_MaxC
    }

    $warnings = @()
    if (-not $read.Parsed -or -not $mixed.Parsed) { $warnings += 'unele valori DiskSpd nu au putut fi interpretate automat' }
    if (-not $sevenZip) { $warnings += '7-Zip lipsește; benchmark-ul CPU a fost omis' }
    elseif ($cpuResult.ExitCode -ne 0) { $warnings += "benchmark-ul 7-Zip s-a încheiat cu codul $($cpuResult.ExitCode)" }
    elseif (-not $cpu.Parsed) { $warnings += 'scorul 7-Zip nu a putut fi interpretat automat' }

    $details = "Profil: $Profile`r`nCPU: $(if($cpu.ScoreMips){"$($cpu.ScoreMips) MIPS"}else{'n/a'})`r`nDisc citire: $($read.MiBs) MiB/s, $($read.Iops) IOPS, $($read.LatencyMs) ms`r`nDisc mixt 70/30: $($mixed.MiBs) MiB/s, $($mixed.Iops) IOPS, $($mixed.LatencyMs) ms`r`nFișier temporar: $($profileDefinition.DiskSizeMB) MB în $target (șters la final)."
    if($sensorSummary.Temperatură_MaxC){$details+="`r`nTemperaturi maxime în timpul testului: CPU $($sensorSummary.CPU_MaxC)°C, GPU $($sensorSummary.GPU_MaxC)°C, stocare $($sensorSummary.Stocare_MaxC)°C."}
    if ($warnings.Count) { $details += "`r`nObservații: $($warnings -join '; ')." }

    return [pscustomobject][ordered]@{
        Success=$true;Summary="Benchmark-ul $Profile s-a încheiat.";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date
        BenchmarkSummary=$summary;SensorSummary=$sensorSummary;SensorSamples=$sensorSamples;ReadOutput=$readResult.Output;MixedOutput=$mixedResult.Output;CpuOutput=if($cpuResult){$cpuResult.Output}else{''}
    }
}
