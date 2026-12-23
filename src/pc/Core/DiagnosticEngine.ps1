#requires -Version 5.1

function Invoke-PCMDiagnosticProcess {
    param([Parameter(Mandatory=$true)][string]$FilePath,[string[]]$Arguments,[int]$TimeoutSeconds=180,[switch]$Visible)
    $stdout=Join-Path $env:TEMP ("PCM-Diagnostic-{0}.out" -f [guid]::NewGuid().ToString('N'))
    $stderr=Join-Path $env:TEMP ("PCM-Diagnostic-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try{
        $parameters=@{FilePath=$FilePath;ArgumentList=$Arguments;PassThru=$true;RedirectStandardOutput=$stdout;RedirectStandardError=$stderr}
        if(-not $Visible){$parameters.WindowStyle='Hidden'}
        $process=Start-Process @parameters;$handle=$process.Handle
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){try{$process.Kill()}catch{};return [pscustomobject]@{ExitCode=1460;Output='Operația a depășit timpul permis.';TimedOut=$true}}
        $process.Refresh()
        $output=@(
            if(Test-Path -LiteralPath $stdout){Get-Content -LiteralPath $stdout -Raw -ErrorAction SilentlyContinue}
            if(Test-Path -LiteralPath $stderr){Get-Content -LiteralPath $stderr -Raw -ErrorAction SilentlyContinue}
        )|Where-Object{$_}
        return [pscustomobject]@{ExitCode=$process.ExitCode;Output=($output -join [Environment]::NewLine).Trim();TimedOut=$false}
    }finally{Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue}
}

function Find-PCMSmartctl {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $candidates=@(
        (Join-Path $ToolRoot 'Integrations\Smartmontools\smartctl.exe'),
        (Join-Path $ToolRoot 'Integrations\Smartmontools\bin\smartctl.exe'),
        (Join-Path $env:ProgramFiles 'smartmontools\bin\smartctl.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'smartmontools\bin\smartctl.exe')
    )
    foreach($candidate in $candidates){if($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)){return $candidate}}
    return ''
}

function Get-PCMSmartValue {
    param($Object,[string]$Path,$Default=$null)
    $current=$Object
    foreach($segment in $Path -split '\.'){
        if($null -eq $current){return $Default}
        $property=$current.PSObject.Properties[$segment]
        if(-not $property){return $Default}
        $current=$property.Value
    }
    if($null -eq $current){return $Default}
    return $current
}

function ConvertFrom-PCMSmartJson {
    param([Parameter(Mandatory=$true)]$Data,[string]$Device='')
    $passed=Get-PCMSmartValue $Data 'smart_status.passed' $null
    $temperature=Get-PCMSmartValue $Data 'temperature.current' $null
    if($null -eq $temperature){$temperature=Get-PCMSmartValue $Data 'nvme_smart_health_information_log.temperature' $null}
    $hours=Get-PCMSmartValue $Data 'power_on_time.hours' $null
    if($null -eq $hours){$hours=Get-PCMSmartValue $Data 'nvme_smart_health_information_log.power_on_hours' $null}
    $percentageUsed=Get-PCMSmartValue $Data 'nvme_smart_health_information_log.percentage_used' $null
    $spare=Get-PCMSmartValue $Data 'nvme_smart_health_information_log.available_spare' $null
    $errors=Get-PCMSmartValue $Data 'ata_smart_error_log.summary.count' 0
    $critical=Get-PCMSmartValue $Data 'nvme_smart_health_information_log.critical_warning' 0
    return [pscustomobject][ordered]@{
        Dispozitiv=if($Device){$Device}else{Get-PCMSmartValue $Data 'device.name' ''}
        Model=Get-PCMSmartValue $Data 'model_name' (Get-PCMSmartValue $Data 'product' '')
        Serie=Get-PCMSmartValue $Data 'serial_number' ''
        Protocol=Get-PCMSmartValue $Data 'device.protocol' ''
        Capacitate=[int64](Get-PCMSmartValue $Data 'user_capacity.bytes' 0)
        SMART=if($null -eq $passed){'Necunoscut'}elseif([bool]$passed){'PASSED'}else{'FAILED'}
        TemperaturăC=$temperature
        OreFuncționare=$hours
        Porniri=Get-PCMSmartValue $Data 'power_cycle_count' (Get-PCMSmartValue $Data 'nvme_smart_health_information_log.power_cycles' $null)
        UzurăProcente=$percentageUsed
        RezervăDisponibilăProcente=$spare
        EroriSMART=$errors
        AvertizareCriticăNVMe=$critical
        ScrieriNVMeTB=if($null -ne (Get-PCMSmartValue $Data 'nvme_smart_health_information_log.data_units_written' $null)){[math]::Round([double](Get-PCMSmartValue $Data 'nvme_smart_health_information_log.data_units_written' $null)*512000/1e12,3)}else{$null}
        Firmware=Get-PCMSmartValue $Data 'firmware_version' ''
    }
}

function Invoke-PCMSmartDiagnostics {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $smartctl=Find-PCMSmartctl $ToolRoot
    if(-not $smartctl){return [pscustomobject]@{Success=$false;Summary='smartctl nu este disponibil.';Details='Instalează Smartmontools din fila Utilitare.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $scan=Invoke-PCMDiagnosticProcess -FilePath $smartctl -Arguments @('--scan-open','-j') -TimeoutSeconds 90
    try{$scanData=$scan.Output|ConvertFrom-Json -ErrorAction Stop}catch{return [pscustomobject]@{Success=$false;Summary='Lista SMART nu a putut fi interpretată.';Details=$scan.Output;ExitCode=$scan.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date}}
    $devices=@($scanData.devices)
    $rows=New-Object 'System.Collections.Generic.List[object]';$raw=New-Object 'System.Collections.Generic.List[string]'
    foreach($device in $devices){
        $arguments=@('-a','-j')
        if($device.type){$arguments+=@('-d',[string]$device.type)}
        $arguments+=[string]$device.name
        $result=Invoke-PCMDiagnosticProcess -FilePath $smartctl -Arguments $arguments -TimeoutSeconds 120
        $raw.Add("$($device.name): cod $($result.ExitCode)`r`n$($result.Output)")|Out-Null
        try{$data=$result.Output|ConvertFrom-Json -ErrorAction Stop;$rows.Add((ConvertFrom-PCMSmartJson -Data $data -Device $device.name))|Out-Null}catch{}
    }
    $failed=@($rows|Where-Object{$_.'SMART' -eq 'FAILED' -or [int]$_.AvertizareCriticăNVMe -gt 0})
    $hot=@($rows|Where-Object{$null -ne $_.TemperaturăC -and [double]$_.TemperaturăC -ge 60})
    $details=@($rows|ForEach-Object{"$($_.Dispozitiv): $($_.Model), SMART $($_.SMART), $($_.TemperaturăC)°C, $($_.OreFuncționare) ore, uzură $($_.UzurăProcente)%"}) -join "`r`n"
    if(-not $details){$details='Nu au fost returnate unități accesibile. Unele controlere USB/RAID nu expun SMART către Windows.'}
    return [pscustomobject][ordered]@{
        Success=($rows.Count -gt 0 -and $failed.Count -eq 0);Summary="Diagnostic SMART: $($rows.Count) unități, $($failed.Count) probleme critice, $($hot.Count) temperaturi ridicate.";Details=$details
        ExitCode=if($failed.Count){1}elseif(-not $rows.Count){2}else{0};RebootRecommended=$false;CompletedAt=Get-Date;SmartRows=$rows.ToArray();RawOutput=$raw.ToArray()
    }
}

function Invoke-PCMSmartSelfTest {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$Device,[ValidateSet('short','long')][string]$TestType='short',[string]$DeviceType='')
    $smartctl=Find-PCMSmartctl $ToolRoot
    if(-not $smartctl){return [pscustomobject]@{Success=$false;Summary='smartctl nu este disponibil.';Details='Instalează Smartmontools.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $arguments=@('-t',$TestType);if($DeviceType){$arguments+=@('-d',$DeviceType)};$arguments+=$Device
    $result=Invoke-PCMDiagnosticProcess -FilePath $smartctl -Arguments $arguments -TimeoutSeconds 90
    return [pscustomobject]@{Success=($result.ExitCode -lt 4);Summary="Self-test SMART $TestType inițiat pentru $Device.";Details=$result.Output;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date}
}

function Initialize-PCMSensorComputer {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $dll=Get-ChildItem -LiteralPath (Join-Path $ToolRoot 'Integrations\LibreHardwareMonitor') -Recurse -File -Filter 'LibreHardwareMonitorLib.dll' -ErrorAction SilentlyContinue|Select-Object -First 1
    if(-not $dll){return $null}
    try{if(-not ('LibreHardwareMonitor.Hardware.Computer' -as [type])){Add-Type -Path $dll.FullName -ErrorAction Stop}}
    catch{return $null}
    try{
        $computer=New-Object LibreHardwareMonitor.Hardware.Computer
        $computer.IsCpuEnabled=$true;$computer.IsGpuEnabled=$true;$computer.IsMemoryEnabled=$true;$computer.IsMotherboardEnabled=$true;$computer.IsStorageEnabled=$true;$computer.IsControllerEnabled=$true
        $computer.Open();return $computer
    }catch{return $null}
}

function Get-PCMSensorSnapshot {
    param($Computer)
    if(-not $Computer){return @()}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($hardware in @($Computer.Hardware)){
        try{$hardware.Update()}catch{}
        $all=@($hardware)+@($hardware.SubHardware)
        foreach($item in $all){
            if($item -ne $hardware){try{$item.Update()}catch{}}
            foreach($sensor in @($item.Sensors)){
                if($null -eq $sensor.Value){continue}
                if([string]$sensor.SensorType -notin @('Temperature','Load','Clock','Power','Fan')){continue}
                $rows.Add([pscustomobject][ordered]@{Timestamp=Get-Date;Hardware=[string]$item.Name;Senzor=[string]$sensor.Name;Tip=[string]$sensor.SensorType;Valoare=[math]::Round([double]$sensor.Value,2)})|Out-Null
            }
        }
    }
    return $rows.ToArray()
}

function Get-PCMSensorSummary {
    param([object[]]$Samples)
    $temperatures=@($Samples|Where-Object Tip -eq 'Temperature')
    $cpu=@($temperatures|Where-Object{"$($_.Hardware) $($_.Senzor)" -match '(?i)cpu|package|core'})
    $gpu=@($temperatures|Where-Object{"$($_.Hardware) $($_.Senzor)" -match '(?i)gpu|graphics'})
    $drive=@($temperatures|Where-Object{"$($_.Hardware) $($_.Senzor)" -match '(?i)ssd|nvme|hdd|drive|storage'})
    $loads=@($Samples|Where-Object Tip -eq 'Load')
    return [pscustomobject][ordered]@{
        Eșantioane=@($Samples|Select-Object Timestamp -Unique).Count
        CPU_MaxC=if($cpu){[math]::Round(($cpu|Measure-Object Valoare -Maximum).Maximum,1)}else{$null}
        GPU_MaxC=if($gpu){[math]::Round(($gpu|Measure-Object Valoare -Maximum).Maximum,1)}else{$null}
        Stocare_MaxC=if($drive){[math]::Round(($drive|Measure-Object Valoare -Maximum).Maximum,1)}else{$null}
        Temperatură_MaxC=if($temperatures){[math]::Round(($temperatures|Measure-Object Valoare -Maximum).Maximum,1)}else{$null}
        Sarcină_MaxPct=if($loads){[math]::Round(($loads|Measure-Object Valoare -Maximum).Maximum,1)}else{$null}
    }
}

function Invoke-PCMThermalMonitor {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[ValidateRange(5,900)][int]$DurationSeconds=60,[ValidateRange(1,30)][int]$IntervalSeconds=2)
    $computer=Initialize-PCMSensorComputer $ToolRoot
    if(-not $computer){return [pscustomobject]@{Success=$false;Summary='Senzorii Libre Hardware Monitor nu sunt disponibili.';Details='Verifică integrarea Libre Hardware Monitor și drepturile contului.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $samples=New-Object 'System.Collections.Generic.List[object]'
    try{
        $count=[math]::Max(1,[math]::Ceiling($DurationSeconds/$IntervalSeconds))
        for($i=0;$i -lt $count;$i++){foreach($sample in @(Get-PCMSensorSnapshot $computer)){$samples.Add($sample)|Out-Null};if($i -lt $count-1){Start-Sleep -Seconds $IntervalSeconds}}
    }finally{try{$computer.Close()}catch{}}
    $summary=Get-PCMSensorSummary $samples.ToArray()
    $warnings=@();if($summary.CPU_MaxC -ge 95){$warnings+='CPU la cel puțin 95°C'}elseif($summary.CPU_MaxC -ge 85){$warnings+='CPU la cel puțin 85°C'};if($summary.GPU_MaxC -ge 90){$warnings+='GPU la cel puțin 90°C'};if($summary.Stocare_MaxC -ge 70){$warnings+='stocare la cel puțin 70°C'}
    $details="CPU max: $($summary.CPU_MaxC)°C; GPU max: $($summary.GPU_MaxC)°C; stocare max: $($summary.Stocare_MaxC)°C; temperatură maximă observată: $($summary.Temperatură_MaxC)°C; sarcină maximă: $($summary.Sarcină_MaxPct)%."
    if($warnings){$details+=" Observații: $($warnings -join ', ')."}
    return [pscustomobject]@{Success=$true;Summary="Monitorizarea termică de $DurationSeconds secunde s-a încheiat.";Details=$details;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;SensorSummary=$summary;SensorSamples=$samples.ToArray()}
}

function Invoke-PCMWprCapture {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$LogsRoot,[ValidateRange(15,300)][int]$DurationSeconds=60,[ValidateSet('GeneralProfile','CPU','DiskIO','FileIO','Network')][string]$Profile='GeneralProfile')
    $wpr=Get-Command wpr.exe -ErrorAction SilentlyContinue
    if(-not $wpr){return [pscustomobject]@{Success=$false;Summary='Windows Performance Recorder nu este disponibil.';Details='wpr.exe nu a fost găsit în Windows.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    if(-not(Test-Path -LiteralPath $LogsRoot)){$null=New-Item -ItemType Directory -Path $LogsRoot -Force}
    $trace=Join-Path $LogsRoot ("WPR-$env:COMPUTERNAME-$(Get-Date -Format 'yyyyMMdd-HHmmss').etl")
    $start=Invoke-PCMDiagnosticProcess -FilePath $wpr.Source -Arguments @('-start',$Profile,'-filemode') -TimeoutSeconds 60
    if($start.ExitCode -ne 0){return [pscustomobject]@{Success=$false;Summary='Captura WPR nu a putut porni.';Details=$start.Output;ExitCode=$start.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date}}
    try{Start-Sleep -Seconds $DurationSeconds;$stop=Invoke-PCMDiagnosticProcess -FilePath $wpr.Source -Arguments @('-stop',("`"{0}`"" -f $trace)) -TimeoutSeconds 180}
    catch{& $wpr.Source -cancel 2>$null|Out-Null;throw}
    $exists=Test-Path -LiteralPath $trace
    return [pscustomobject]@{Success=($stop.ExitCode -eq 0 -and $exists);Summary="Captura WPR de $DurationSeconds secunde s-a încheiat.";Details="Profil: $Profile`r`nFișier ETL: $trace`r`n$($stop.Output)";ExitCode=$stop.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;TracePath=if($exists){$trace}else{''}}
}

function Find-PCMDumpAnalyzer {
    $roots=@((Join-Path $env:ProgramFiles 'Windows Kits\10\Debuggers'),(Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Debuggers'))
    foreach($root in $roots){foreach($relative in @('x64\dumpchk.exe','arm64\dumpchk.exe','x86\dumpchk.exe')){$candidate=Join-Path $root $relative;if(Test-Path -LiteralPath $candidate){return $candidate}}}
    return ''
}

# Windows Bug Check Code Reference: https://learn.microsoft.com/windows-hardware/drivers/debugger/bug-check-code-reference2
function Resolve-PCMStopCode([string]$Text,[switch]$Dump){
    $pattern=if($Dump){'(?i)^\s*(?:0x)?([0-9a-f]{1,8})\b'}else{'(?i)\b0x([0-9a-f]{1,8})\b'}
    if($Text -notmatch $pattern){return 'Cod indisponibil'}
    $code=$Matches[1].PadLeft(8,'0').ToUpperInvariant()
    $hint=switch($code){
        '0000000A'{'IRQL_NOT_LESS_OR_EQUAL • verifică driverele recente'}
        '0000001A'{'MEMORY_MANAGEMENT • verifică memoria și driverele'}
        '0000003B'{'SYSTEM_SERVICE_EXCEPTION • verifică modulul și stiva'}
        '00000050'{'PAGE_FAULT_IN_NONPAGED_AREA • verifică memoria și driverele'}
        '0000009F'{'DRIVER_POWER_STATE_FAILURE • corelează cu repausul și revenirea'}
        '000000EF'{'CRITICAL_PROCESS_DIED • caută erorile anterioare de sistem'}
        '00000116'{'VIDEO_TDR_FAILURE • verifică jurnalul video și driverul GPU'}
        '00000124'{'WHEA_UNCORRECTABLE_ERROR • consultă evenimentele WHEA'}
        '00000133'{'DPC_WATCHDOG_VIOLATION • verifică latențele și driverele'}
        default{'Consultă referința Bug Check Microsoft'}
    }
    "0x$code • $hint"
}

function Get-PCMDumpSignature([string]$Path){
    $stream=[IO.File]::Open($Path,'Open','Read','ReadWrite')
    try{
        $header=[byte[]]::new(8)
        if($stream.Read($header,0,8) -lt 8){return 'Incomplet'}
        switch -Wildcard ([Text.Encoding]::ASCII.GetString($header)){
            'MDMP*'{return 'MDMP'}
            'PAGEDU64'{return 'PAGEDU64'}
            'PAGEDUMP'{return 'PAGEDUMP'}
            default{return 'Necunoscut'}
        }
    }finally{$stream.Dispose()}
}

function Invoke-PCMCrashDumpAnalysis {
    [CmdletBinding()]
    param([int]$Days=60)
    $since=(Get-Date).AddDays(-[math]::Abs($Days));$files=@()
    foreach($folder in @((Join-Path $env:windir 'Minidump'),(Join-Path $env:LOCALAPPDATA 'CrashDumps'))){if(Test-Path -LiteralPath $folder){$files+=@(Get-ChildItem -LiteralPath $folder -File -Filter '*.dmp' -ErrorAction SilentlyContinue|Where-Object LastWriteTime -ge $since)}}
    $memory=Get-Item -LiteralPath (Join-Path $env:windir 'MEMORY.DMP') -ErrorAction SilentlyContinue
    if($memory -and $memory.LastWriteTime -ge $since){$files+=$memory}
    $analyzer=Find-PCMDumpAnalyzer;$rows=New-Object 'System.Collections.Generic.List[object]';$details=New-Object 'System.Collections.Generic.List[string]'
    foreach($file in @($files|Sort-Object LastWriteTime -Descending|Select-Object -First 20)){
        try{$signature=Get-PCMDumpSignature $file.FullName}catch{$signature='Inaccesibil'}
        $bugcheck='';$module='';$analysis=''
        if($analyzer -and $signature -in 'MDMP','PAGEDU64','PAGEDUMP'){$result=Invoke-PCMDiagnosticProcess -FilePath $analyzer -Arguments @(("`"{0}`"" -f $file.FullName)) -TimeoutSeconds 120;$analysis=[string]$result.Output;if($analysis.Length -gt 32768){$analysis=$analysis.Substring(0,32768)};$match=[regex]::Match($analysis,'(?im)^BugCheck\s+([^\r\n]+)');if($match.Success){$bugcheck=$match.Groups[1].Value.Trim()};$match=[regex]::Match($analysis,'(?im)^(?:Probably caused by|MODULE_NAME)\s*[:=]\s*([^\r\n]+)');if($match.Success){$module=$match.Groups[1].Value.Trim()}}
        $rows.Add([pscustomobject][ordered]@{Fișier=$file.FullName;Data=$file.LastWriteTime;MB=[math]::Round($file.Length/1MB,2);Semnătură=$signature;Interpretare=Resolve-PCMStopCode $bugcheck -Dump;Bugcheck=$bugcheck;ModulSuspect=$module;Analizor=if($analysis){'dumpchk'}else{'Doar metadate'}})|Out-Null
        $details.Add("$($file.Name)  •  $signature  •  $(Resolve-PCMStopCode $bugcheck -Dump)  •  Modul indicat: $module")|Out-Null
        if($analysis){$details.Add($analysis)|Out-Null}
    }
    $events=@(Get-WinEvent -FilterHashtable @{LogName='System';Id=1001;ProviderName=@('Microsoft-Windows-WER-SystemErrorReporting','BugCheck');StartTime=$since} -MaxEvents 50 -ErrorAction SilentlyContinue|ForEach-Object{[pscustomobject]@{Data=$_.TimeCreated;Id=$_.Id;Sursă=$_.ProviderName;Interpretare=Resolve-PCMStopCode ([string]$_.Message);Mesaj=([string]$_.Message -replace "`r|`n",' ')}})
    $summary="Au fost găsite $($rows.Count) dump-uri și $($events.Count) evenimente BugCheck în ultimele $Days zile."
    if(-not $analyzer){$summary+=' Windows Debugging Tools nu este instalat; sunt afișate metadatele și evenimentele.'}
    foreach($evt in $events){$details.Insert(0,"$($evt.Data)  •  $($evt.Interpretare)")}
    $details.Insert(0,"$summary Un cod sau un modul suspect nu confirmă singur cauza.")
    return [pscustomobject]@{Success=$true;Summary=$summary;Details=if($details.Count){$details -join "`r`n`r`n"}else{$summary};ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;CrashDumps=$rows.ToArray();BugCheckEvents=$events;RawAnalysis=$details.ToArray()}
}
