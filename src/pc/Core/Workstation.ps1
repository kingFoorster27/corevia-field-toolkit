function Read-PCSample($Computer){
    $os=Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 6
    $cpu=Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'" -OperationTimeoutSec 5 -ErrorAction SilentlyContinue
    if(!$cpu){$cpu=Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -OperationTimeoutSec 5 -ErrorAction SilentlyContinue}
    $disk=Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -OperationTimeoutSec 5 -ErrorAction SilentlyContinue
    $top=Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -OperationTimeoutSec 5 -ErrorAction SilentlyContinue|Where-Object {$_.IDProcess -gt 0 -and $_.Name -ne '_Total'}|Sort-Object PercentProcessorTime,WorkingSetPrivate -Descending|Select-Object -First 4
    $sensors=if($Computer){Get-PCMSensorSnapshot $Computer|Where-Object {$_.Tip -in 'Temperature','Power'}|Select-Object -First 40}
    $temp=if($sensors){($sensors|Where-Object Tip -eq Temperature|Measure-Object Valoare -Maximum).Maximum}
    [pscustomobject]@{
        Ora=(Get-Date).ToString('o');Indicator='CPU %';Valoare=$cpu.PercentProcessorTime;MHz=$cpu.ProcessorFrequency
        RAM=[math]::Round(100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize),1);Disc=$disk.PercentDiskTime
        MaxC=$temp;Procese=($top|ForEach-Object {"$($_.Name): $([math]::Round($_.PercentProcessorTime/[environment]::ProcessorCount,1))%"}) -join ', '
        Senzori=($sensors|ForEach-Object {"$($_.Hardware) / $($_.Senzor) $($_.Valoare) $(if($_.Tip -eq 'Power'){'W'}else{'°C'})"}) -join ' • '
    }
}
function Convert-BootRecord($Event){
    $xml=[xml]$Event.ToXml()
    $fields=@{}
    foreach($part in $xml.Event.EventData.Data){$fields[$part.GetAttribute('Name')]=$part.InnerText}
    $what=switch($Event.Id){100{'Sistem'}101{'Aplicație'}102{'Driver'}103{'Serviciu'}default{'Altul'}}
    [pscustomobject]@{Ora=$Event.TimeCreated;Tip=$what;Nume=$fields.Name;DuratăMs=if($Event.Id -eq 100){$fields.BootTime}else{$fields.TotalTime};ÎntârziereMs=$fields.DegradationTime;PostBootMs=$fields.BootPostBootTime}
}
function Read-ExtendedPC($Mode,$Entry,$Level,$Root,$Progress){
    $rows=@();$msg=''
    switch($Mode){
        RecordPC {
            $hw=$null
            try{
                if($Level -eq 'Full'){$hw=Initialize-PCMSensorComputer $Root}
                return Invoke-TraceSeries $Progress $Root $Entry {Read-PCSample $hw}
            }finally{if($hw){$hw.Close()}}
        }
        Boot {
            $rows=@(Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational';Id=100,101,102,103} -MaxEvents 150 -ErrorAction SilentlyContinue|ForEach-Object {Convert-BootRecord $_}|Sort-Object {[long]$_.ÎntârziereMs} -Descending)
            $msg=if($rows.Count){'Întârzieri raportate de Windows, cele mai mari primele. Compară cu pornirile recente.'}else{'Jurnalul de pornire lipsește, este gol sau accesul este restricționat.'}
        }
        Usb {
            $rows=@(Get-CimInstance Win32_USBControllerDevice -ErrorAction SilentlyContinue|ForEach-Object {
                $id=$_.Dependent.DeviceID
                [pscustomobject]@{Dispozitiv=$id;Mbps=if($_.NegotiatedSpeed){[math]::Round($_.NegotiatedSpeed/1e6,1)}else{'—'};Stare='Conectat';Ora=''}
            })
            $events=@(Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Kernel-PnP/Configuration';StartTime=(Get-Date).AddDays(-7);Id=400,410,411,420,430,442} -MaxEvents 500 -ErrorAction SilentlyContinue|Where-Object {$_.Properties.Count -and $_.Properties[0].Value -like 'USB\*'})
            foreach($ev in $events){
                $rows+=[pscustomobject]@{Dispozitiv=$ev.Properties[0].Value;Mbps='—';Stare="PnP #$($ev.Id)";Ora=$ev.TimeCreated}
            }
            $msg="Evenimente USB în ultimele 7 zile: $($events.Count). #411: problemă la pornire; #420: eliminare. Repetările nu confirmă o defecțiune fizică. — = viteză nepublicată."
        }
        StoragePro {
            if($Level -eq 'Full'){
                $probe=Invoke-PCMSmartDiagnostics $Root
                if($probe.SmartRows){return @{Rows=$probe.SmartRows;Message=$probe.Summary}}
            }
            $rows=@(foreach($d in Get-PhysicalDisk){
                $r=$null
                try{$r=$d|Get-StorageReliabilityCounter -ErrorAction Stop}catch{}
                [pscustomobject]@{Model=$d.FriendlyName;Tip=[string]$d.MediaType;Stare=[string]$d.HealthStatus;Grade=$r.Temperature;UzurăProcent=$r.Wear;Ore=$r.PowerOnHours;EroriCitire=$r.ReadErrorsUncorrected;EroriScriere=$r.WriteErrorsUncorrected}
            })
            $msg='Contoare Windows. Valorile lipsă nu sunt zero. Pentru scrieri totale NVMe folosește FULL cu smartctl local.'
        }
        Laptop {
            $msg=@(Get-PCMBatteryBrief) -join ' • '
            $caps=@(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-Kernel-Processor-Power';Id=37;StartTime=(Get-Date).AddDays(-7)} -ErrorAction SilentlyContinue -MaxEvents 200)
            $rows=@(foreach($b in Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue){
                [pscustomobject]@{Baterie=$b.Name;Procent=$b.EstimatedChargeRemaining;Minute=if($b.EstimatedRunTime -gt 0 -and $b.EstimatedRunTime -lt 71582788){$b.EstimatedRunTime}else{'—'}}
            })
            $msg+=" Limitări CPU raportate de firmware (7 zile): $($caps.Count). Nu confirmă cauza termică. Verifică temperatura în Black Box."
        }
        UpdateCheck {
            $rows=@(Get-Service -Name wuauserv,bits,cryptsvc,trustedinstaller -ErrorAction SilentlyContinue|Select-Object Name,Status,StartType)
            $msg='Serviciile la cerere pot fi oprite normal. Pentru DISM, SFC și verificarea discului deschide Reparare Windows în FULL.'
        }
        BackupUser {return Copy-UserSelection $Entry $Progress}
        default{throw 'Mod invalid.'}
    }
    @{Message=$msg;Rows=$rows}
}
function Assert-PlainDirectory($Path){
    if($Path -notmatch '^[A-Za-z]:\\'){throw 'Alege un director local existent.'}
    $dir=Get-Item -LiteralPath $Path -Force
    if(!$dir.PSIsContainer -or [IO.DriveInfo]::new($dir.Root.Name).DriveType -notin 'Removable','Fixed'){throw 'Alege un director local pe disc sau USB.'}
    for($p=$dir;$p;$p=$p.Parent){
        if($p.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Legătură sau director redirecționat.'}
    }
    return $dir.FullName
}
function Copy-UserSelection($Entry,$Progress,$Sources=$null){
    $parts=$Entry -split '\|'
    if($parts.Count -ne 2){throw 'Exemplu: E:\Copii | Desktop,Documente'}
    $to=Assert-PlainDirectory $parts[0].Trim()
    if(!$Sources){
        $Sources=@{Desktop=[environment]::GetFolderPath('DesktopDirectory');Documente=[environment]::GetFolderPath('MyDocuments');Favorite=[environment]::GetFolderPath('Favorites');Downloads=(Join-Path $env:USERPROFILE 'Downloads');Terminal=(Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState')}
    }
    $list=@($parts[1].Split(',')|ForEach-Object {$_.Trim()}|Select-Object -Unique)
    $plan=foreach($name in $list){
        if(!$Sources.ContainsKey($name)){throw "Selecție necunoscută: $name"}
        $path=Assert-PlainDirectory $Sources[$name]
        if($path.Length -le 3 -or ($to+'\').StartsWith(($path.TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)){throw 'Destinația nu poate fi în sursă.'}
        @{Name=$name;Path=$path}
    }
    $folder=Join-Path $to ('Corevia-Copie-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $folder
    $log=Join-Path $folder 'SHA256.jsonl'
    $rows=foreach($item in $plan){
        $count=0;$skips=0;$fail=0
        $queue=[Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($item.Path)
        while($queue.Count){
            $dir=$queue.Dequeue()
            try{$entries=[IO.DirectoryInfo]::new($dir).GetFileSystemInfos()}catch{$fail++;continue}
            foreach($f in $entries){
                if($item.Name -eq 'Terminal' -and $f.Name -ne 'settings.json'){continue}
                if($f.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline -bor [IO.FileAttributes]::Encrypted)){$skips++;continue}
                if($f -is [IO.DirectoryInfo]){$queue.Enqueue($f.FullName);continue}
                $rel=$item.Name+'\'+$f.FullName.Substring($item.Path.Length+1)
                $dest=Join-Path $folder $rel
                try{
                    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                    [IO.File]::Copy($f.FullName,$dest,$false)
                    $hash=(Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
                    if(!$hash -or $hash -ne (Get-FileHash -LiteralPath $dest -Algorithm SHA256 -ErrorAction Stop).Hash){throw 'SHA-256 diferit'}
                    [IO.File]::AppendAllText($log,((@{Name=$rel;SHA256=$hash}|ConvertTo-Json -Compress)+[Environment]::NewLine))
                    $count++
                }catch{$fail++}
                $Progress.Hint="$($item.Name) • $count verificate • $fail erori"
            }
        }
        [pscustomobject]@{Sursă=$item.Name;Verificate=$count;Omise=$skips;Erori=$fail}
    }
    $partial=@($rows|Where-Object {$_.Omise -or $_.Erori -or !$_.Verificate}).Count
    @{Rows=@($rows);Message="$(if($partial){'COPIE PARȚIALĂ. Nu reinstala încă.'}else{'Verificare SHA-256 terminată.'}) Director: $folder. Verifică și manual conținutul."}
}
