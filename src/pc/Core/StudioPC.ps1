param($root,$level,$mode,$path)
$ErrorActionPreference='Stop'
function TryRead($code){try{& $code}catch{$null}}
if($mode -eq 'Evidence'){
    $since=(Get-Date).AddDays(-30)
    $dumps=@(Get-ChildItem -LiteralPath "$env:SystemRoot/Minidump" -Filter '*.dmp' -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 12)
    $codes=@{'0000000A'='IRQL_NOT_LESS_OR_EQUAL';'0000001A'='MEMORY_MANAGEMENT';'0000003B'='SYSTEM_SERVICE_EXCEPTION';'00000050'='PAGE_FAULT_IN_NONPAGED_AREA';'0000007E'='SYSTEM_THREAD_EXCEPTION_NOT_HANDLED';'0000009F'='DRIVER_POWER_STATE_FAILURE';'00000116'='VIDEO_TDR_FAILURE';'00000124'='WHEA_UNCORRECTABLE_ERROR';'00000133'='DPC_WATCHDOG_VIOLATION'}
    foreach($d in $dumps){
        $header=TryRead {
            $fh=[IO.File]::OpenRead($d.FullName)
            try{
                $buf=[byte[]]::new(64)
                if($fh.Read($buf,0,64) -ne 64){return}
                $magic=[Text.Encoding]::ASCII.GetString($buf,0,8)
                if($magic -in 'PAGEDU64','PAGEDUMP'){
                    $offset=if($magic -eq 'PAGEDU64'){56}else{40}
                    [BitConverter]::ToUInt32($buf,$offset).ToString('X8')
                }
            }finally{$fh.Dispose()}
        }
        if($header){"DMP    $($d.LastWriteTime)   /   0x$header    $($codes[$header])"}else{"DMP    $($d.LastWriteTime)   /   —"}
    }
    TryRead {Get-WinEvent -FilterHashtable @{LogName='System';Id=1001;StartTime=$since;ProviderName='Microsoft-Windows-WER-SystemErrorReporting'} -MaxEvents 10 |ForEach-Object {
        if($_.Message -match '0x([0-9a-f]{8})'){"BSOD    $($_.TimeCreated)   /   $($matches[0])    $($codes[$matches[1]])"}
    }}
    TryRead {Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational';Id=101;StartTime=$since} -MaxEvents 15|ForEach-Object {
        $xml=[xml]$_.ToXml();$values=@{}
        foreach($d in $xml.Event.EventData.Data){$values[$d.Name]=$d.InnerText}
        if($values.Name){"Startup   /   $($values.Name)    +$($values.DegradationTime) ms   •   $($_.TimeCreated)"}
    }}
    TryRead {Get-CimInstance Win32_VideoController -OperationTimeoutSec 4|ForEach-Object {"GPU   /   $($_.Name)    $($_.CurrentHorizontalResolution) × $($_.CurrentVerticalResolution)    $($_.CurrentRefreshRate) Hz   •   $($_.DriverVersion)"}}
    TryRead {Get-CimInstance Win32_Processor -OperationTimeoutSec 4|ForEach-Object {"CPU   /   $($_.CurrentClockSpeed) MHz    •    Max $($_.MaxClockSpeed) MHz    •   $($_.LoadPercentage)%"}}
    TryRead {Get-CimInstance Win32_USBController -OperationTimeoutSec 4|ForEach-Object {"USB    /    $($_.Name)    •   $($_.Status)"}}
    TryRead {Get-CimInstance Win32_USBControllerDevice -OperationTimeoutSec 4|Where-Object NegotiatedSpeed -gt 0|Select-Object -First 30|ForEach-Object {"USB    /    $($_.Dependent.Name)    •    $([math]::Round($_.NegotiatedSpeed/1e6,1)) Mbps"}}
    return
}
if($mode -eq 'Sizes'){
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $rows=foreach($dir in Get-ChildItem -LiteralPath $path -Directory -Force -ErrorAction SilentlyContinue){
        if($dir.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
        $bytes=0L;$skipped=0
        $queue=[Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($dir.FullName)
        while($queue.Count -and $watch.Elapsed.TotalSeconds -lt 35){
            try{
                foreach($item in [IO.DirectoryInfo]::new($queue.Dequeue()).EnumerateFileSystemInfos()){
                    if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){$skipped++;continue}
                    if($item -is [IO.DirectoryInfo]){$queue.Enqueue($item.FullName)}else{$bytes+=$item.Length}
                    if($watch.Elapsed.TotalSeconds -ge 35){$skipped++;break}
                }
            }catch{$skipped++}
        }
        [pscustomobject]@{Folder=$dir.Name;MiB=[math]::Round($bytes/1MB,1);Skipped=$skipped+$queue.Count}
        if($watch.Elapsed.TotalSeconds -ge 35){break}
    }
    return @($rows|Sort-Object MiB -Descending|Select-Object -First 30)
}
if($mode -eq 'Thermal'){
    . "$root/DiagnosticEngine.ps1"
    . "$root/HealthDesk.ps1"
    Read-PCMTemperatures (Split-Path $root -Parent) $level
    return
}
$os=TryRead {Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 5}
$disk=TryRead {[IO.DriveInfo]::new($env:SystemDrive)}
$load=TryRead {(Get-CimInstance Win32_Processor -OperationTimeoutSec 5|Measure-Object -Property LoadPercentage -Average).Average}
$driverOk=$true
try{$drivers=@(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0 AND ConfigManagerErrorCode <> 22' -OperationTimeoutSec 5|Select-Object -First 40 -ExpandProperty Name)}catch{$driverOk=$false}
$crashOk=$true
try{$crashes=@(Get-WinEvent -FilterHashtable @{LogName='System';Id=41,6008,1001;StartTime=(Get-Date).AddDays(-7)} -MaxEvents 100)}catch{$crashOk=$_.FullyQualifiedErrorId -like "NoMatchingEventsFound*"}
$reboot=TryRead {[int]((Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'))}
$design=TryRead {Get-CimInstance BatteryStaticData -Namespace root\wmi -OperationTimeoutSec 4|Select-Object -First 1}
$full=TryRead {Get-CimInstance BatteryFullChargedCapacity -Namespace root\wmi -OperationTimeoutSec 4|Where-Object InstanceName -eq $design.InstanceName|Select-Object -First 1}
$boots=TryRead {Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational';Id=100} -MaxEvents 1}
$updates=TryRead {Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-WindowsUpdateClient';Id=20;StartTime=(Get-Date).AddDays(-14)} -MaxEvents 8}
[pscustomobject]@{
    Stamp=[datetime]::UtcNow.ToString('o')
    Load=$load;Free=$(if($disk -and $disk.TotalSize){[math]::Round(100*$disk.AvailableFreeSpace/$disk.TotalSize,1)})
    Memory=$(if($os -and $os.TotalVisibleMemorySize){[math]::Round(100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize),1)})
    Drivers=$(if($driverOk){@($drivers).Count})
    Crashes=$(if($crashOk){@($crashes).Count})
    Reboot=$reboot
    Battery=$(if($design.DesignedCapacity -gt 0 -and $design.DesignedCapacity -lt 4294967295 -and $full.FullChargedCapacity -gt 0 -and $full.FullChargedCapacity -lt 4294967295){[math]::Round(100*$full.FullChargedCapacity/$design.DesignedCapacity,1)})
    BootSeconds=$(if($boots -and $boots.Properties.Count -gt 5){[math]::Round($boots.Properties[5].Value/1000,1)})
    Devices=@($drivers|Where-Object {$_})
    Events=@($crashes|Where-Object {$_}|Group-Object Id |ForEach-Object {"$($_.Count) × $($_.Name)  /  $($_.Group[0].TimeCreated)"})
    Updates=@($updates|Where-Object {$_}|ForEach-Object {"$($_.TimeCreated)  /  #20  $($_.Properties[0].Value)"})
    Top=@(TryRead {Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -OperationTimeoutSec 4|Where-Object Name -notin 'Idle','_Total'|Sort-Object PercentProcessorTime -Descending|Select-Object -First 5|ForEach-Object {"$($_.Name)   $([math]::Round($_.PercentProcessorTime/[Environment]::ProcessorCount,1))%"}})
}
