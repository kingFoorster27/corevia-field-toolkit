#requires -Version 5.1

function New-PCMActionResult {
    param(
        [bool]$Success,
        [string]$Summary,
        [string]$Details = '',
        [int]$ExitCode = 0,
        [bool]$RebootRecommended = $false
    )

    return [pscustomobject][ordered]@{
        Success = $Success
        Summary = $Summary
        Details = $Details
        ExitCode = $ExitCode
        RebootRecommended = $RebootRecommended
        CompletedAt = Get-Date
    }
}

function Resolve-PCMRepair96($Mode,$Native){
    # Unknown or localized output must not turn a completed process into a verified repair.
    $code=$Native.ExitCode
    $output=([string]$Native.Output).Replace([string][char]0,'')
    $bad=$output -match 'unable to fix|could not perform|cannot repair|cannot be repaired|repair failed|nu a putut|nu se poate repara|neputând'
    $sfcClean=$output -match 'did not find any integrity violations|nu a găsit (nicio )?(încălcare|violări)'
    $repaired=$output -match 'successfully repaired|reparat cu succes'
    $positive=switch($Mode){
        SFC {$sfcClean -or $repaired}
        ScanHealth {$output -match 'No component store corruption detected'}
        RestoreHealth {$output -match 'restore operation completed successfully'}
    }
    $ok=($code -in 0,3010 -and $positive -and !$bad)
    $label=if($ok){'Confirmed / Confirmat'}elseif($bad -or $code -notin 0,3010){'Failed / Eșuat'}else{'Not verified — check log / Neconfirmat — verifică jurnalul'}
    New-PCMActionResult -Success $ok -Summary "$Mode · $label ($code)" -Details $output -ExitCode $code -RebootRecommended ($code -eq 3010 -or $repaired -or $output -match 'restart required|reboot required|repornire necesară')
}

function Invoke-PCMNativeCommand {
    param([string]$FilePath, [string[]]$Arguments)

    $outputFile = Join-Path $env:TEMP ("PCM-{0}.out" -f ([guid]::NewGuid().ToString('N')))
    $errorFile = Join-Path $env:TEMP ("PCM-{0}.err" -f ([guid]::NewGuid().ToString('N')))
    try {
        $startParameters = @{
            FilePath = $FilePath; Wait = $true; PassThru = $true; WindowStyle = 'Hidden'
            RedirectStandardOutput = $outputFile; RedirectStandardError = $errorFile
        }
        if ($Arguments -and $Arguments.Count -gt 0) { $startParameters['ArgumentList'] = $Arguments }
        $process = Start-Process @startParameters
        $output = if (Test-Path -LiteralPath $outputFile) { Get-Content -LiteralPath $outputFile -Raw -ErrorAction SilentlyContinue } else { '' }
        $errorOutput = if (Test-Path -LiteralPath $errorFile) { Get-Content -LiteralPath $errorFile -Raw -ErrorAction SilentlyContinue } else { '' }
        return [pscustomobject]@{ ExitCode = $process.ExitCode; Output = (($output, $errorOutput | Where-Object { $_ }) -join [Environment]::NewLine).Trim() }
    } finally {
        Remove-Item -LiteralPath $outputFile, $errorFile -Force -ErrorAction SilentlyContinue
    }
}

function Remove-PCMOldTemporaryFiles {
    param([int]$OlderThanDays = 7,[switch]$UserOnly)

    $cutoff = (Get-Date).AddDays(-1 * [math]::Abs($OlderThanDays))
    $paths = if($UserOnly){@($env:TEMP)}else{@($env:TEMP,(Join-Path $env:windir 'Temp'))}
    $paths = @($paths | Where-Object { $_ } | Select-Object -Unique)
    $removedFiles = 0
    $removedBytes = [int64]0
    $skipped = 0

    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        try {
            $rootDirectory = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if (($rootDirectory.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                $skipped++
                continue
            }

            $rootFullPath = [System.IO.Path]::GetFullPath($rootDirectory.FullName).TrimEnd('\') + '\'
            $pendingDirectories = New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
            $visitedDirectories = New-Object 'System.Collections.Generic.List[System.IO.DirectoryInfo]'
            $pendingDirectories.Push($rootDirectory)

            while ($pendingDirectories.Count -gt 0) {
                $currentDirectory = $pendingDirectories.Pop()
                foreach ($file in @(Get-ChildItem -LiteralPath $currentDirectory.FullName -File -Force -ErrorAction SilentlyContinue)) {
                    try {
                        # Link-urile/reparse points sunt omise pentru a nu ieși din directoarele TEMP aprobate.
                        if (($file.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $skipped++; continue }
                        $fileFullPath = [System.IO.Path]::GetFullPath($file.FullName)
                        if (-not $fileFullPath.StartsWith($rootFullPath, [System.StringComparison]::OrdinalIgnoreCase)) { $skipped++; continue }
                        if ($file.LastWriteTime -ge $cutoff) { continue }

                        $length = [int64]$file.Length
                        Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                        $removedFiles++
                        $removedBytes += $length
                    } catch {
                        $skipped++
                    }
                }

                foreach ($directory in @(Get-ChildItem -LiteralPath $currentDirectory.FullName -Directory -Force -ErrorAction SilentlyContinue)) {
                    try {
                        if (($directory.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $skipped++; continue }
                        $directoryFullPath = [System.IO.Path]::GetFullPath($directory.FullName)
                        if (-not ($directoryFullPath + '\').StartsWith($rootFullPath, [System.StringComparison]::OrdinalIgnoreCase)) { $skipped++; continue }
                        $pendingDirectories.Push($directory)
                        $null = $visitedDirectories.Add($directory)
                    } catch {
                        $skipped++
                    }
                }
            }

            # Se elimină doar directoarele rămase goale și vechi, niciodată rădăcina TEMP.
            foreach ($directory in @($visitedDirectories | Sort-Object { $_.FullName.Length } -Descending)) {
                try {
                    if ($directory.LastWriteTime -lt $cutoff -and @(Get-ChildItem -LiteralPath $directory.FullName -Force -ErrorAction Stop).Count -eq 0) {
                        Remove-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
                    }
                } catch {
                }
            }
        } catch {
            $skipped++
        }
    }

    return [pscustomobject]@{ RemovedFiles = $removedFiles; RemovedBytes = $removedBytes; Skipped = $skipped; Paths = $paths }
}

function Get-PCMStorageOptimizationReview {
    $details=New-Object 'System.Collections.Generic.List[string]'
    $drive=$env:SystemDrive
    try{
        $disk=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$drive'" -ErrorAction Stop
        $freePct=if($disk.Size){[math]::Round(($disk.FreeSpace/$disk.Size)*100,1)}else{0}
        $null=$details.Add("Volum sistem: $drive; liber: $freePct% ($([math]::Round($disk.FreeSpace/1GB,1)) GB din $([math]::Round($disk.Size/1GB,1)) GB).")
        if($freePct -lt 15){$null=$details.Add('Recomandare: eliberează spațiu; sub 15% poate afecta update-urile și performanța.')}
    }catch{$null=$details.Add("Spațiul liber nu a putut fi citit: $($_.Exception.Message)")}
    try{
        $physical=@(Get-PhysicalDisk -ErrorAction Stop|ForEach-Object{"$($_.FriendlyName): MediaType=$($_.MediaType), Health=$($_.HealthStatus), Operational=$($_.OperationalStatus -join ',')"})
        if($physical.Count){$null=$details.Add("Discuri: $($physical -join '; ')")}
    }catch{$null=$details.Add('Tipul și sănătatea discului necesită acces suplimentar sau nu sunt expuse de controler.')}
    try{
        $trim=@(& (Join-Path $env:windir 'System32\fsutil.exe') behavior query DisableDeleteNotify 2>&1)
        if($trim){$null=$details.Add("TRIM: $($trim -join ' | ')")}
    }catch{$null=$details.Add('Starea TRIM nu a putut fi citită în contextul curent.')}
    try{
        $task=Get-ScheduledTask -TaskPath '\Microsoft\Windows\Defrag\' -TaskName 'ScheduledDefrag' -ErrorAction Stop
        $info=$task|Get-ScheduledTaskInfo -ErrorAction Stop
        $null=$details.Add("Optimizare programată: stare=$($task.State), ultima rulare=$($info.LastRunTime), rezultat=$('0x{0:X8}' -f [uint32]$info.LastTaskResult).")
    }catch{$null=$details.Add('Programarea Optimize Drives nu a putut fi citită în contextul curent.')}
    $null=$details.Add('Analiza nu a modificat volumul. Optimizarea efectivă a HDD/SSD necesită ediția FULL și drepturi de administrator.')
    return New-PCMActionResult -Success $true -Summary 'Analiza pentru optimizare s-a încheiat fără modificări.' -Details ($details -join "`r`n")
}

function Invoke-PCMSelectedAppUpgrade {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$PackageId)
    if($PackageId -notmatch '^[A-Za-z0-9._+\-]+$'){return New-PCMActionResult -Success $false -Summary 'ID-ul pachetului WinGet conține caractere neașteptate și a fost refuzat.' -Details $PackageId -ExitCode 2}
    $winget=Get-Command winget.exe -ErrorAction SilentlyContinue
    if(-not $winget){return New-PCMActionResult -Success $false -Summary 'WinGet nu este disponibil pe acest sistem.' -ExitCode 2}
    try{
        $native=Invoke-PCMNativeCommand -FilePath $winget.Source -Arguments @('upgrade','--id',$PackageId,'--exact','--accept-source-agreements','--accept-package-agreements','--disable-interactivity')
        $restart=$native.Output -match '(?i)restart|reboot|reporn'
        return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary "Actualizarea selectată pentru $PackageId s-a încheiat cu codul $($native.ExitCode)." -Details $native.Output -ExitCode $native.ExitCode -RebootRecommended $restart
    }catch{return New-PCMActionResult -Success $false -Summary "Actualizarea $PackageId a eșuat." -Details $_.Exception.Message -ExitCode 1}
}

function Invoke-PCMAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('ClearTemporaryFiles', 'OptimizeSystemDrive', 'AnalyzeStorage', 'CheckDiskOnline', 'SfcScan', 'DismScanHealth', 'DismRestoreHealth', 'ComponentCleanup', 'DefenderQuickScan', 'DefenderFullScan', 'DefenderOfflineScan', 'UpdateDefenderSignatures', 'CreateRestorePoint', 'FlushDns', 'NetworkDiagnostics', 'ReviewAppUpdates', 'ServerDeepDiagnostics')]
        [string]$ActionId,
        [ValidateSet('Full','Lite')][string]$Edition='Full'
    )

    try {
        $liteAllowed=@('ClearTemporaryFiles','AnalyzeStorage','NetworkDiagnostics','ReviewAppUpdates')
        if($Edition -eq 'Lite' -and $ActionId -notin $liteAllowed){return New-PCMActionResult -Success $false -Summary "Acțiunea $ActionId este blocată în ediția LITE." -Details 'LITE nu solicită elevare și permite numai monitorizare, analiză și curățarea TEMP a utilizatorului.' -ExitCode 5}
        switch ($ActionId) {
            'ClearTemporaryFiles' {
                $result = Remove-PCMOldTemporaryFiles -OlderThanDays 7 -UserOnly:($Edition -eq 'Lite')
                $size = if ($result.RemovedBytes -ge 1GB) { '{0:N2} GB' -f ($result.RemovedBytes / 1GB) } else { '{0:N1} MB' -f ($result.RemovedBytes / 1MB) }
                $scope=if($Edition -eq 'Lite'){'numai TEMP-ul contului curent'}else{'TEMP-ul contului curent și Windows\Temp'}
                return New-PCMActionResult -Success $true -Summary "Curățare finalizată: $($result.RemovedFiles) fișiere, $size eliberați." -Details "$($result.Skipped) fișiere active/blocate au fost omise. A fost verificat $scope."
            }
            'AnalyzeStorage' { return Get-PCMStorageOptimizationReview }
            'OptimizeSystemDrive' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\defrag.exe') -Arguments @($env:SystemDrive, '/O', '/H', '/U', '/V')
                return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary "Optimizarea volumului $env:SystemDrive s-a încheiat cu codul $($native.ExitCode)." -Details $native.Output -ExitCode $native.ExitCode
            }
            'CheckDiskOnline' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\chkdsk.exe') -Arguments @($env:SystemDrive, '/scan')
                return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary "Verificarea online a volumului $env:SystemDrive s-a încheiat cu codul $($native.ExitCode)." -Details $native.Output -ExitCode $native.ExitCode -RebootRecommended ($native.ExitCode -ne 0)
            }
            'SfcScan' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\sfc.exe') -Arguments @('/scannow')
                return Resolve-PCMRepair96 SFC $native
            }
            'DismScanHealth' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\Dism.exe') -Arguments @('/Online', '/Cleanup-Image', '/English', '/ScanHealth')
                return Resolve-PCMRepair96 ScanHealth $native
            }
            'DismRestoreHealth' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\Dism.exe') -Arguments @('/Online', '/Cleanup-Image', '/English', '/RestoreHealth')
                return Resolve-PCMRepair96 RestoreHealth $native
            }
            'ComponentCleanup' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\Dism.exe') -Arguments @('/Online', '/Cleanup-Image', '/StartComponentCleanup')
                return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary "Curățarea componentelor Windows s-a încheiat cu codul $($native.ExitCode)." -Details $native.Output -ExitCode $native.ExitCode
            }
            'DefenderQuickScan' {
                if (-not (Get-Command Start-MpScan -ErrorAction SilentlyContinue)) { return New-PCMActionResult -Success $false -Summary 'Microsoft Defender PowerShell nu este disponibil pe acest sistem.' -ExitCode 1 }
                Start-MpScan -ScanType QuickScan -ErrorAction Stop
                return New-PCMActionResult -Success $true -Summary 'Scanarea rapidă Microsoft Defender s-a încheiat.'
            }
            'DefenderFullScan' {
                if (-not (Get-Command Start-MpScan -ErrorAction SilentlyContinue)) { return New-PCMActionResult -Success $false -Summary 'Microsoft Defender PowerShell nu este disponibil pe acest sistem.' -ExitCode 1 }
                Start-MpScan -ScanType FullScan -ErrorAction Stop
                return New-PCMActionResult -Success $true -Summary 'Scanarea completă Microsoft Defender s-a încheiat.'
            }
            'DefenderOfflineScan' {
                if (-not (Get-Command Start-MpWDOScan -ErrorAction SilentlyContinue)) { return New-PCMActionResult -Success $false -Summary 'Microsoft Defender Offline nu este disponibil pe acest sistem.' -ExitCode 1 }
                Start-MpWDOScan -ErrorAction Stop
                return New-PCMActionResult -Success $true -Summary 'Microsoft Defender Offline a fost programat; Windows va reporni pentru scanare.' -RebootRecommended $true
            }
            'UpdateDefenderSignatures' {
                if (-not (Get-Command Update-MpSignature -ErrorAction SilentlyContinue)) { return New-PCMActionResult -Success $false -Summary 'Microsoft Defender PowerShell nu este disponibil pe acest sistem.' -ExitCode 1 }
                Update-MpSignature -ErrorAction Stop
                return New-PCMActionResult -Success $true -Summary 'Actualizarea semnăturilor Microsoft Defender s-a încheiat.'
            }
            'CreateRestorePoint' {
                if (-not (Get-Command Checkpoint-Computer -ErrorAction SilentlyContinue)) { return New-PCMActionResult -Success $false -Summary 'Punctele de restaurare nu sunt disponibile pe această ediție/configurație Windows.' -ExitCode 1 }
                Checkpoint-Computer -Description ("Înainte de mentenanță lunară - {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm')) -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
                return New-PCMActionResult -Success $true -Summary 'Punctul de restaurare a fost creat.'
            }
            'FlushDns' {
                $native = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\ipconfig.exe') -Arguments @('/flushdns')
                return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary 'Cache-ul DNS a fost golit.' -Details $native.Output -ExitCode $native.ExitCode
            }
            'NetworkDiagnostics' {
                $details = New-Object 'System.Collections.Generic.List[string]'
                $adapters = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' -ErrorAction SilentlyContinue)
                foreach ($adapter in $adapters) {
                    $null = $details.Add("Adaptor: $($adapter.Description)")
                    $null = $details.Add("  IP: $($adapter.IPAddress -join ', ')")
                    $null = $details.Add("  Gateway: $($adapter.DefaultIPGateway -join ', ')")
                    $null = $details.Add("  DNS: $($adapter.DNSServerSearchOrder -join ', ')")
                    foreach ($gateway in @($adapter.DefaultIPGateway | Select-Object -First 1)) {
                        try { $reachable = Test-Connection -ComputerName $gateway -Count 1 -Quiet -ErrorAction Stop; $null = $details.Add("  Gateway răspunde: $reachable") } catch { $null = $details.Add("  Gateway nu a putut fi testat: $($_.Exception.Message)") }
                    }
                }
                try {
                    $dnsResult = [System.Net.Dns]::GetHostAddresses('www.microsoft.com') | Select-Object -First 3
                    $null = $details.Add("Rezoluție DNS www.microsoft.com: $($dnsResult.IPAddressToString -join ', ')")
                } catch { $null = $details.Add("Rezoluția DNS externă a eșuat: $($_.Exception.Message)") }
                $proxy = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\netsh.exe') -Arguments @('winhttp','show','proxy')
                $time = Invoke-PCMNativeCommand -FilePath (Join-Path $env:windir 'System32\w32tm.exe') -Arguments @('/query','/status')
                $null = $details.Add("`r`nWinHTTP proxy:`r`n$($proxy.Output)")
                $null = $details.Add("`r`nWindows Time:`r`n$($time.Output)")
                return New-PCMActionResult -Success $true -Summary 'Diagnosticul de rețea read-only s-a încheiat.' -Details ($details -join "`r`n")
            }
            'ReviewAppUpdates' {
                $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
                if (-not $winget) { return New-PCMActionResult -Success $false -Summary 'WinGet nu este disponibil pe acest sistem.' -ExitCode 2 }
                $native = Invoke-PCMNativeCommand -FilePath $winget.Source -Arguments @('list','--upgrade-available','--accept-source-agreements','--disable-interactivity')
                return New-PCMActionResult -Success ($native.ExitCode -eq 0) -Summary 'Lista read-only a actualizărilor pentru aplicații a fost generată.' -Details $native.Output -ExitCode $native.ExitCode
            }
            'ServerDeepDiagnostics' {
                $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
                if (-not $os -or $os.Caption -notmatch 'Server') { return New-PCMActionResult -Success $false -Summary 'Diagnosticul aprofundat este disponibil numai pe Windows Server.' -ExitCode 2 }
                $details = New-Object 'System.Collections.Generic.List[string]'
                $issues = 0
                if (Get-Command Get-BpaModel -ErrorAction SilentlyContinue) {
                    foreach ($model in @(Get-BpaModel -ErrorAction SilentlyContinue)) {
                        try {
                            $null = $details.Add("BPA: $($model.Name) [$($model.Id)]")
                            $null = Invoke-BpaModel -ModelId $model.Id -ErrorAction Stop
                            $results = @(Get-BpaResult -ModelId $model.Id -ErrorAction Stop | Where-Object Severity -in @('Error','Warning'))
                            $issues += $results.Count
                            foreach ($item in $results | Select-Object -First 30) { $null = $details.Add("  [$($item.Severity)] $($item.Title): $($item.Problem)") }
                        } catch { $null = $details.Add("  BPA nu a putut rula: $($_.Exception.Message)") }
                    }
                } else { $null = $details.Add('Best Practices Analyzer nu este disponibil pentru rolurile instalate.') }

                $computer = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
                if ($computer -and [int]$computer.DomainRole -ge 4 -and (Get-Command dcdiag.exe -ErrorAction SilentlyContinue)) {
                    $dcdiag = Invoke-PCMNativeCommand -FilePath (Get-Command dcdiag.exe).Source -Arguments @('/q')
                    $null = $details.Add("`r`nDCDIAG /q (cod $($dcdiag.ExitCode)):`r`n$($dcdiag.Output)")
                    if ($dcdiag.ExitCode -ne 0 -or $dcdiag.Output) { $issues++ }
                }
                $exitCode = if ($issues -eq 0) { 0 } else { 1 }
                return New-PCMActionResult -Success ($issues -eq 0) -Summary "Diagnosticul rolurilor Server s-a încheiat; $issues problemă/probleme necesită revizuire." -Details ($details -join "`r`n") -ExitCode $exitCode
            }
        }
    } catch {
        return New-PCMActionResult -Success $false -Summary "Acțiunea $ActionId a eșuat." -Details $_.Exception.Message -ExitCode 1
    }
}
