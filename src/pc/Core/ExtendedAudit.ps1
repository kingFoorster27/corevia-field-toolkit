#requires -Version 5.1

function Add-PCMExtendedFinding {
    param(
        [Parameter(Mandatory = $true)]$Report,
        [ValidateSet('Critic', 'Avertizare', 'Informare', 'OK')][string]$Severity,
        [string]$Category,
        [string]$Title,
        [string]$Details,
        [string]$Recommendation = '',
        [string]$ActionId = ''
    )

    $finding = [pscustomobject][ordered]@{
        Severitate = $Severity; Categorie = $Category; Constatare = $Title
        Detalii = $Details; Recomandare = $Recommendation; ActionId = $ActionId
    }
    $Report.Findings = @($Report.Findings) + $finding
}

function Set-PCMInventorySection {
    param($Report, [string]$Name, [object[]]$Rows)
    $Report.Inventory[$Name] = @($Rows)
}

function ConvertTo-PCMProcessArgument {
    param([AllowEmptyString()][string]$Value)

    if ($null -eq $Value -or $Value.Length -eq 0) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }

    $builder = New-Object Text.StringBuilder
    [void]$builder.Append('"')
    $backslashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq [char]92) { $backslashes++; continue }
        if ($character -eq [char]34) {
            if ($backslashes -gt 0) { [void]$builder.Append((('\\' * ($backslashes * 2)) -join '')) }
            [void]$builder.Append('\"')
            $backslashes = 0
            continue
        }
        if ($backslashes -gt 0) { [void]$builder.Append((('\\' * $backslashes) -join '')); $backslashes = 0 }
        [void]$builder.Append($character)
    }
    if ($backslashes -gt 0) { [void]$builder.Append((('\\' * ($backslashes * 2)) -join '')) }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Invoke-PCMReadOnlyProcess {
    param([string]$FilePath, [string[]]$Arguments = @(), [int]$TimeoutSeconds = 90)

    $process = $null
    try {
        $startInfo = New-Object Diagnostics.ProcessStartInfo
        $startInfo.FileName = $FilePath
        $startInfo.Arguments = (@($Arguments | ForEach-Object { ConvertTo-PCMProcessArgument ([string]$_) }) -join ' ')
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true

        $process = New-Object Diagnostics.Process
        $process.StartInfo = $startInfo
        if (-not $process.Start()) { throw "Procesul $FilePath nu a putut fi pornit." }
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill(); $process.WaitForExit() } catch { }
            return [pscustomobject]@{ ExitCode = 1460; TimedOut = $true; Output = 'Operația de citire a depășit timpul permis.' }
        }
        [void]$process.WaitForExit()
        $outText = $outTask.GetAwaiter().GetResult()
        $errText = $errTask.GetAwaiter().GetResult()
        $exitCode = [int]$process.ExitCode
        return [pscustomobject]@{ ExitCode = $exitCode; TimedOut = $false; Output = (($outText, $errText | Where-Object { $_ }) -join [Environment]::NewLine).Trim() }
    } catch {
        return [pscustomobject]@{ ExitCode = 1; TimedOut = $false; Output = $_.Exception.Message }
    } finally {
        if ($process) { $process.Dispose() }
    }
}

function ConvertFrom-PCMVssWriterOutput {
    param([string]$Output)
    if(-not $Output){return @()}
    $header='(?:Writer name|Nume(?:le)? (?:scriitorului|writerului|writer))'
    $blocks=[regex]::Matches($Output,"(?ims)$header\s*:\s*.*?(?=^\s*$header\s*:|\z)")
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($block in $blocks){
        $text=[string]$block.Value
        $namePattern='(?im)^\s*'+$header+'\s*:\s*[''"]?(?<name>[^''"\r\n]+)'
        $nameMatch=[regex]::Match($text,$namePattern)
        $stateMatch=[regex]::Match($text,'(?im)^\s*(?:State|Stare)\s*:\s*\[(?<code>\d+)\]\s*(?<state>[^\r\n]*)')
        $errorMatch=[regex]::Match($text,'(?im)^\s*(?:Last error|Ultima eroare)\s*:\s*(?<error>[^\r\n]*)')
        if(-not $stateMatch.Success){continue}
        $code=[int]$stateMatch.Groups['code'].Value
        $errorText=$errorMatch.Groups['error'].Value.Trim()
        $noError=(-not $errorText -or $errorText -match '^(?i:No error|Fără erori?|Nicio eroare|0x0+)[\.]?$')
        $failed=($code -ge 6 -or -not $noError)
        $transient=($code -ge 2 -and $code -le 5 -and $noError)
        $status=if($failed){'Problemă'}elseif($transient){'Tranzitoriu'}elseif($code -eq 1){'Stabil'}else{'Necunoscut'}
        $null=$rows.Add([pscustomobject][ordered]@{
            Writer=if($nameMatch.Success){$nameMatch.Groups['name'].Value.Trim()}else{'Nume nedetectat'}
            CodStare=$code;Stare=$stateMatch.Groups['state'].Value.Trim();UltimaEroare=$errorText;Clasificare=$status
        })
    }
    return $rows.ToArray()
}

function Test-PCMVssWriters {
    $vss=Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\vssadmin.exe') -Arguments @('list','writers') -TimeoutSeconds 60
    $writers=@(ConvertFrom-PCMVssWriterOutput $vss.Output)
    $failures=@($writers|Where-Object Clasificare -eq 'Problemă').Count
    $transient=@($writers|Where-Object Clasificare -eq 'Tranzitoriu').Count
    $exitCode=if($null -eq $vss.ExitCode -and $writers.Count -gt 0){0}else{$vss.ExitCode}
    $summary=if($failures){"VSS: $failures writer(i) cu problemă reală."}elseif($transient){"VSS: $transient writer(i) în stare tranzitorie, fără eroare."}elseif($writers.Count){"VSS: toți cei $($writers.Count) writeri sunt stabili."}else{'VSS: starea writerilor nu a putut fi interpretată.'}
    return [pscustomobject][ordered]@{
        Success=($failures -eq 0 -and $writers.Count -gt 0);Summary=$summary
        Details="Cod: $exitCode; stabili: $(@($writers|Where-Object Clasificare -eq 'Stabil').Count); tranzitorii: $transient; probleme: $failures."
        ExitCode=if($null -eq $exitCode){1}else{[int]$exitCode};RebootRecommended=$false;CompletedAt=Get-Date
        VssWriters=$writers;VssFailures=$failures;VssTransient=$transient;RawOutput=$vss.Output
    }
}

function Get-PCMDetectedProfile {
    param($Report, [string]$RequestedProfile = 'Automat')

    $windows = @($Report.Inventory['Windows']) | Select-Object -First 1
    $system = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $isServer = $windows.'Ediție' -match 'Server'
    $roles = New-Object 'System.Collections.Generic.List[string]'

    if ($isServer) {
        $null = $roles.Add('Server')
        if ($system -and [int]$system.DomainRole -ge 4) { $null = $roles.Add('Domain Controller') }
        if (Get-Command Get-WindowsFeature -ErrorAction SilentlyContinue) {
            try {
                $installed = @(Get-WindowsFeature -ErrorAction Stop | Where-Object Installed | Select-Object -ExpandProperty Name)
                if ($installed -contains 'FS-FileServer') { $null = $roles.Add('File Server') }
                if ($installed -contains 'Hyper-V') { $null = $roles.Add('Hyper-V') }
                if (@($installed | Where-Object { $_ -like 'RDS-*' }).Count -gt 0) { $null = $roles.Add('RDS') }
            } catch { }
        }
        if (@(Get-Service -Name 'MSSQL*' -ErrorAction SilentlyContinue).Count -gt 0) { $null = $roles.Add('SQL Server') }
    } else {
        if (@(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue).Count -gt 0) { $null = $roles.Add('Laptop') } else { $null = $roles.Add('Workstation') }
    }

    $effective = if ($RequestedProfile -and $RequestedProfile -ne 'Automat') { $RequestedProfile } elseif ($roles.Count -gt 0) { $roles[0] } else { 'Workstation' }
    return [pscustomobject]@{ Effective = $effective; DetectedRoles = @($roles | Select-Object -Unique); IsServer = $isServer; DomainRole = if ($system) { [int]$system.DomainRole } else { -1 } }
}

function Get-PCMWingetUpdates {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        return [pscustomobject]@{ Available = $false; ExitCode = -1; Packages = @(); Raw = 'WinGet nu este instalat sau nu este disponibil în PATH.' }
    }

    $result = Invoke-PCMReadOnlyProcess -FilePath $winget.Source -Arguments @('list', '--upgrade-available', '--accept-source-agreements', '--disable-interactivity') -TimeoutSeconds 120
    $packages = @()
    if ($result.ExitCode -eq 0 -and $result.Output) {
        $lines = @($result.Output -split "`r?`n")
        $separator = -1
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^\s*-{3,}') { $separator = $i; break }
        }
        if ($separator -ge 0) {
            foreach ($line in @($lines | Select-Object -Skip ($separator + 1))) {
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\s*\d+\s+upgrades?\s+available') { continue }
                $columns = @($line.Trim() -split '\s{2,}')
                if ($columns.Count -ge 4) {
                    $packages += [pscustomobject][ordered]@{
                        Nume = $columns[0]; Id = $columns[1]; VersiuneInstalată = $columns[2]
                        VersiuneDisponibilă = $columns[3]; Sursă = if ($columns.Count -ge 5) { $columns[4] } else { '' }
                        Stare = 'Actualizare disponibilă'
                    }
                }
            }
        }
    }
    return [pscustomobject]@{ Available = $true; ExitCode = $result.ExitCode; Packages = $packages; Raw = $result.Output }
}

function Get-PCMStorageReliability {
    $rows = @()
    if (-not (Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue) -or -not (Get-Command Get-StorageReliabilityCounter -ErrorAction SilentlyContinue)) { return @() }

    foreach ($disk in @(Get-PhysicalDisk -ErrorAction SilentlyContinue)) {
        try {
            $counter = Get-StorageReliabilityCounter -PhysicalDisk $disk -ErrorAction Stop
            $rows += [pscustomobject][ordered]@{
                Disc = $disk.FriendlyName; Serie = $disk.SerialNumber; Tip = $disk.MediaType
                TemperaturăC = $counter.Temperature; UzurăProcente = $counter.Wear
                OreFuncționare = $counter.PowerOnHours; EroriCitireTotal = $counter.ReadErrorsTotal
                EroriScriereTotal = $counter.WriteErrorsTotal; EroriMedia = $counter.MediaErrors
                LatențăCitireMaxMs = $counter.ReadLatencyMax; LatențăScriereMaxMs = $counter.WriteLatencyMax
            }
        } catch {
        }
    }
    return $rows
}

function Get-PCMBackupStatus {
    param($Report, $Metadata)

    $products = @($Report.Inventory['Software instalat'] | Where-Object { $_.Nume -match '(?i)backup|veeam|acronis|macrium|urbackup|cobian|nakivo|commvault|veritas|shadowprotect|altaro' } | Select-Object Nume, Versiune, Producator)
    $backupEvents = @()
    foreach ($logName in @('Microsoft-Windows-Backup/Operational', 'Microsoft-Windows-FileHistory-Engine/BackupLog')) {
        try {
            $backupEvents += @(Get-WinEvent -FilterHashtable @{ LogName = $logName; StartTime = (Get-Date).AddDays(-45) } -MaxEvents 30 -ErrorAction Stop | ForEach-Object {
                [pscustomobject][ordered]@{ Jurnal = $logName; Data = $_.TimeCreated; Nivel = $_.LevelDisplayName; Id = $_.Id; Mesaj = ([string]$_.Message -replace "`r|`n", ' ') }
            })
        } catch { }
    }

    $restorePoints = @()
    try {
        if (Get-Command Get-ComputerRestorePoint -ErrorAction SilentlyContinue) {
            $restorePoints = @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object CreationTime -Descending | Select-Object -First 10 | ForEach-Object {
                [pscustomobject]@{ Secvență = $_.SequenceNumber; Descriere = $_.Description; Tip = $_.RestorePointType; Data = $_.ConvertToDateTime($_.CreationTime) }
            })
        }
    } catch { }

    $shadowCopies = @()
    try {
        $shadowCopies = @(Get-CimInstance Win32_ShadowCopy -ErrorAction Stop | Sort-Object InstallDate -Descending | Select-Object -First 20 | ForEach-Object {
            [pscustomobject]@{ Id = $_.ID; Volum = $_.VolumeName; Data = $_.InstallDate; Persistent = $_.Persistent; ClientAccessible = $_.ClientAccessible }
        })
    } catch { }

    $vss=Test-PCMVssWriters

    return [pscustomobject]@{
        Products = $products; Events = $backupEvents; RestorePoints = $restorePoints; ShadowCopies = $shadowCopies
        VssExitCode = $vss.ExitCode; VssFailures = $vss.VssFailures; VssTransient = $vss.VssTransient; VssWriters = $vss.VssWriters; VssSummary = $vss.RawOutput
        ManuallyVerified = [bool]$Metadata.BackupVerified
    }
}

function Get-PCMSecurityBaseline {
    $rows = @()
    $uac = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
    $rdp = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -ErrorAction SilentlyContinue
    $nla = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -ErrorAction SilentlyContinue
    $lsa = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -ErrorAction SilentlyContinue
    $msv = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0' -ErrorAction SilentlyContinue

    $rows += [pscustomobject]@{ Control = 'UAC'; Stare = if ($uac.EnableLUA -eq 1) { 'Activ' } else { 'Dezactivat' }; Valoare = $uac.EnableLUA; Observație = 'EnableLUA' }
    $rows += [pscustomobject]@{ Control = 'Remote Desktop'; Stare = if ($rdp.fDenyTSConnections -eq 0) { 'Permis' } else { 'Dezactivat' }; Valoare = $rdp.fDenyTSConnections; Observație = 'Nu se modifică automat' }
    $rows += [pscustomobject]@{ Control = 'RDP Network Level Authentication'; Stare = if ($nla.UserAuthentication -eq 1) { 'Activ' } else { 'Inactiv/necunoscut' }; Valoare = $nla.UserAuthentication; Observație = 'Relevant dacă RDP este permis' }
    $rows += [pscustomobject]@{ Control = 'LSA protection'; Stare = if ($lsa.RunAsPPL -in @(1,2)) { 'Configurat' } else { 'Neconfigurat/administrat prin altă politică' }; Valoare = $lsa.RunAsPPL; Observație = 'Read-only' }
    $rows += [pscustomobject]@{ Control = 'NTLM compatibility level'; Stare = if ($null -eq $lsa.LmCompatibilityLevel) { 'Implicit/politică' } else { "Nivel $($lsa.LmCompatibilityLevel)" }; Valoare = $lsa.LmCompatibilityLevel; Observație = 'Nu se modifică automat; compatibilitatea aplicațiilor trebuie verificată' }
    $rows += [pscustomobject]@{ Control = 'Restricționare NTLM outbound/inbound'; Stare = "Outbound=$($msv.RestrictSendingNTLMTraffic); Inbound=$($msv.RestrictReceivingNTLMTraffic)"; Valoare = "$($msv.RestrictSendingNTLMTraffic)/$($msv.RestrictReceivingNTLMTraffic)"; Observație = 'Valorile pot fi administrate prin GPO' }

    try {
        $deviceGuard = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
        $rows += [pscustomobject]@{ Control = 'Credential Guard / VBS'; Stare = if (@($deviceGuard.SecurityServicesRunning).Count -gt 0) { "Servicii active: $($deviceGuard.SecurityServicesRunning -join ',')" } else { 'Neraportat activ' }; Valoare = ($deviceGuard.VirtualizationBasedSecurityStatus); Observație = 'Disponibilitatea depinde de ediție și hardware' }
    } catch { }

    try {
        if(Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue){
            $mp=Get-MpComputerStatus -ErrorAction Stop
            $rows += [pscustomobject]@{Control='Defender Tamper Protection';Stare=if($mp.IsTamperProtected){'Activ'}else{'Inactiv/gestionat de alt produs'};Valoare=$mp.IsTamperProtected;Observație='Read-only'}
            $rows += [pscustomobject]@{Control='Defender Network/Behavior/IOAV';Stare="NIS=$($mp.NISEnabled); Behavior=$($mp.BehaviorMonitorEnabled); IOAV=$($mp.IoavProtectionEnabled)";Valoare='';Observație='Read-only'}
        }
        if(Get-Command Get-MpPreference -ErrorAction SilentlyContinue){
            $preference=Get-MpPreference -ErrorAction Stop
            $rows += [pscustomobject]@{Control='Defender PUA Protection';Stare="Valoare $($preference.PUAProtection)";Valoare=$preference.PUAProtection;Observație='0=dezactivat, 1=blocat, 2=audit; politica poate suprascrie'}
            $rows += [pscustomobject]@{Control='Controlled Folder Access';Stare="Valoare $($preference.EnableControlledFolderAccess)";Valoare=$preference.EnableControlledFolderAccess;Observație='0=dezactivat, 1=activ, 2=audit; nu se modifică automat'}
        }
    } catch { }

    try {
        if(([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -and (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)){$bitlocker=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop;$rows += [pscustomobject]@{Control='BitLocker volum sistem';Stare="$($bitlocker.VolumeStatus); protecție $($bitlocker.ProtectionStatus)";Valoare=$bitlocker.ProtectionStatus;Observație=$bitlocker.EncryptionMethod}}
    } catch { }

    try {
        if(Get-Command Get-LocalGroup -ErrorAction SilentlyContinue){$adminGroup=Get-LocalGroup -SID 'S-1-5-32-544' -ErrorAction Stop;$members=@(Get-LocalGroupMember -Group $adminGroup.Name -ErrorAction Stop);$rows += [pscustomobject]@{Control='Administratori locali';Stare="$($members.Count) membri";Valoare=$members.Count;Observație=(($members|ForEach-Object Name)-join', ')}}
    } catch { }

    $accounts = Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\net.exe') -Arguments @('accounts') -TimeoutSeconds 30
    $rows += [pscustomobject]@{ Control = 'Parole și lockout local'; Stare = if($accounts.ExitCode -eq 0){'Citit'}else{"Eroare $($accounts.ExitCode)"}; Valoare = ''; Observație = ($accounts.Output -replace "`r|`n", ' | ') }
    $auditPolicy = Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\auditpol.exe') -Arguments @('/get','/category:*','/r') -TimeoutSeconds 45
    $configuredAuditRows = if($auditPolicy.Output){@($auditPolicy.Output -split "`r?`n" | Where-Object { $_ -match '(?i)Success|Failure|Reușită|Eșec' }).Count}else{0}
    $rows += [pscustomobject]@{ Control = 'Advanced Audit Policy'; Stare = if($auditPolicy.ExitCode -eq 0){"$configuredAuditRows subcategorii configurate/raportate"}else{"Eroare $($auditPolicy.ExitCode)"}; Valoare = $configuredAuditRows; Observație = ($auditPolicy.Output -replace "`r|`n", ' | ') }

    foreach ($protocol in @('TLS 1.0', 'TLS 1.1')) {
        $key = "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\$protocol\Server"
        $value = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        $rows += [pscustomobject]@{ Control = "$protocol Server"; Stare = if ($value.Enabled -eq 1) { 'Activ explicit' } elseif ($value.Enabled -eq 0) { 'Dezactivat explicit' } else { 'Implicit/politică' }; Valoare = $value.Enabled; Observație = 'Nu se aplică automat modificări' }
    }

    try {
        if (Get-Command Get-SmbServerConfiguration -ErrorAction SilentlyContinue) {
            $smb = Get-SmbServerConfiguration -ErrorAction Stop
            $rows += [pscustomobject]@{ Control = 'SMB signing'; Stare = "Enable=$($smb.EnableSecuritySignature); Require=$($smb.RequireSecuritySignature)"; Valoare = $smb.RequireSecuritySignature; Observație = 'Cerința exactă depinde de rol și domeniu' }
            $rows += [pscustomobject]@{ Control = 'SMB encryption'; Stare = "EncryptData=$($smb.EncryptData); RejectUnencrypted=$($smb.RejectUnencryptedAccess)"; Valoare = $smb.EncryptData; Observație = 'Read-only' }
        }
    } catch { }

    try {
        $guest = Get-CimInstance Win32_UserAccount -Filter "LocalAccount=True" -ErrorAction Stop | Where-Object { $_.SID -match '-501$' } | Select-Object -First 1
        if ($guest) { $rows += [pscustomobject]@{ Control = 'Cont Guest local'; Stare = if ($guest.Disabled) { 'Dezactivat' } else { 'Activ' }; Valoare = -not $guest.Disabled; Observație = $guest.Name } }
    } catch { }

    return $rows
}

function Get-PCMDriverStatus {
    $allDrivers = @()
    try { $allDrivers = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop | Where-Object DeviceName) } catch { return [pscustomobject]@{ Unsigned = @(); Old = @(); Total = 0 } }
    $unsigned = @($allDrivers | Where-Object { $_.IsSigned -eq $false } | ForEach-Object { [pscustomobject]@{ Dispozitiv = $_.DeviceName; Driver = $_.DriverProviderName; Versiune = $_.DriverVersion; Inf = $_.InfName } })
    $oldDate = (Get-Date).AddYears(-8)
    $old = @($allDrivers | Where-Object { $_.DriverDate -and ([datetime]$_.DriverDate) -lt $oldDate } | Sort-Object DriverDate | Select-Object -First 40 | ForEach-Object { [pscustomobject]@{ Dispozitiv = $_.DeviceName; Producător = $_.DriverProviderName; Versiune = $_.DriverVersion; Data = ([datetime]$_.DriverDate).ToString('yyyy-MM-dd') } })
    return [pscustomobject]@{ Unsigned = $unsigned; Old = $old; Total = $allDrivers.Count }
}

function Get-PCMScheduledTaskProblems {
    $rows = @()
    if (-not (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue)) { return @() }
    try {
        foreach ($task in @(Get-ScheduledTask -ErrorAction Stop | Where-Object State -ne 'Disabled')) {
            try {
                $info = Get-ScheduledTaskInfo -InputObject $task -ErrorAction Stop
                if ($info.LastRunTime -lt (Get-Date).AddDays(-30)) { continue }
                if ($info.LastTaskResult -in @(0, 267009, 267011, 267014)) { continue }
                $rows += [pscustomobject]@{ Cale = $task.TaskPath; Nume = $task.TaskName; UltimaRulare = $info.LastRunTime; CodRezultat = ('0x{0:X8}' -f [uint32]$info.LastTaskResult); Stare = $task.State }
            } catch { }
            if ($rows.Count -ge 100) { break }
        }
    } catch { }
    return $rows
}

function Get-PCMIdentityAndTimeStatus {
    param($ProfileInfo)
    $rows = @()
    $time = Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\w32tm.exe') -Arguments @('/query', '/status') -TimeoutSeconds 30
    $proxy = Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\netsh.exe') -Arguments @('winhttp', 'show', 'proxy') -TimeoutSeconds 30
    $rows += [pscustomobject]@{ Verificare = 'Windows Time'; Stare = if ($time.ExitCode -eq 0) { 'Răspunde' } else { "Eroare $($time.ExitCode)" }; Detalii = ($time.Output -replace "`r|`n", ' | ') }
    $rows += [pscustomobject]@{ Verificare = 'WinHTTP Proxy'; Stare = if ($proxy.ExitCode -eq 0) { 'Citit' } else { "Eroare $($proxy.ExitCode)" }; Detalii = ($proxy.Output -replace "`r|`n", ' | ') }

    try {
        $windowsAppId = '55c92734-d682-4d71-983e-d6ec3f16059f'
        $license = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$windowsAppId' AND PartialProductKey IS NOT NULL" -ErrorAction Stop | Sort-Object LicenseStatus -Descending | Select-Object -First 1
        if ($license) { $rows += [pscustomobject]@{ Verificare = 'Activare Windows'; Stare = if ($license.LicenseStatus -eq 1) { 'Licențiat' } else { "Status $($license.LicenseStatus)" }; Detalii = "$($license.Name); cheie parțială $($license.PartialProductKey)" } }
    } catch { }

    if ($ProfileInfo.DomainRole -in @(1,3) -and (Get-Command Test-ComputerSecureChannel -ErrorAction SilentlyContinue)) {
        try { $secure = Test-ComputerSecureChannel -ErrorAction Stop; $rows += [pscustomobject]@{ Verificare = 'Domain secure channel'; Stare = if ($secure) { 'Valid' } else { 'Problemă detectată' }; Detalii = 'Test read-only' } } catch { $rows += [pscustomobject]@{ Verificare = 'Domain secure channel'; Stare = 'Nu a putut fi verificat'; Detalii = $_.Exception.Message } }
    }
    return $rows
}

function Get-PCMBatteryHealth {
    $rows = @()
    try {
        $static = @(Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop)
        $full = @(Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop)
        $cycles = @(Get-CimInstance -Namespace root\wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue)
        for ($i = 0; $i -lt $static.Count; $i++) {
            $fullCapacity = if ($i -lt $full.Count) { [double]$full[$i].FullChargedCapacity } else { 0 }
            $design = [double]$static[$i].DesignedCapacity
            $health = if ($design -gt 0) { [math]::Round(($fullCapacity / $design) * 100, 1) } else { 0 }
            $cycleCount = if($i -lt $cycles.Count){$cycles[$i].CycleCount}else{$null}
            $rows += [pscustomobject]@{ Dispozitiv = $static[$i].DeviceName; Producător = $static[$i].ManufactureName; CapacitateProiectatămWh = $design; CapacitateActualămWh = $fullCapacity; SănătateProcente = $health; Cicluri = $cycleCount; Serie = $static[$i].SerialNumber }
        }
    } catch { }
    return $rows
}

function Get-PCMRoleSpecificInventory {
    param($ProfileInfo)
    $sections = [ordered]@{}
    $roles = @($ProfileInfo.DetectedRoles)

    if ($roles -contains 'Hyper-V' -and (Get-Command Get-VM -ErrorAction SilentlyContinue)) {
        try { $sections['Hyper-V - mașini virtuale'] = @(Get-VM -ErrorAction Stop | ForEach-Object { [pscustomobject]@{ Nume = $_.Name; Stare = $_.State; CPU = $_.ProcessorCount; MemorieAlocatăMB = [math]::Round($_.MemoryAssigned / 1MB); Uptime = $_.Uptime; Status = $_.Status } }) } catch { }
    }
    if ($roles -contains 'File Server' -and (Get-Command Get-SmbShare -ErrorAction SilentlyContinue)) {
        try { $sections['File Server - share-uri'] = @(Get-SmbShare -ErrorAction Stop | Where-Object Special -eq $false | ForEach-Object { [pscustomobject]@{ Nume = $_.Name; Cale = $_.Path; Descriere = $_.Description; Criptare = $_.EncryptData; ContinuuDisponibil = $_.ContinuouslyAvailable } }) } catch { }
    }
    if ($roles -contains 'RDS') {
        $quser = Invoke-PCMReadOnlyProcess -FilePath (Join-Path $env:windir 'System32\quser.exe') -Arguments @() -TimeoutSeconds 30
        $sections['RDS - sesiuni'] = @([pscustomobject]@{ Rezultat = ($quser.Output -replace "`r|`n", ' | '); Cod = $quser.ExitCode })
    }
    if ($roles -contains 'SQL Server') {
        $sections['SQL Server - servicii'] = @(Get-Service -Name 'MSSQL*', 'SQLAgent*', 'SQLBrowser' -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Nume = $_.Name; Afișare = $_.DisplayName; Stare = $_.Status; Pornire = $_.StartType } })
    }
    if ($roles -contains 'Domain Controller') {
        $sections['Domain Controller - servicii esențiale'] = @(Get-Service -Name NTDS, DNS, Netlogon, Kdc, W32Time -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Serviciu = $_.Name; Stare = $_.Status; Pornire = $_.StartType } })
    }
    return $sections
}

function Update-PCMExtendedFindingOrder {
    param($Report)
    $order = @{ Critic = 0; Avertizare = 1; Informare = 2; OK = 3 }
    $Report.Findings = @($Report.Findings | Sort-Object @{ Expression = { $order[$_.Severitate] } }, Categorie, Constatare)
    $critical = @($Report.Findings | Where-Object Severitate -eq 'Critic').Count
    $warning = @($Report.Findings | Where-Object Severitate -eq 'Avertizare').Count
    $Report.Metrics.Critical = $critical
    $Report.Metrics.Warnings = $warning
    $Report.OverallStatus = if ($critical -gt 0) { 'Critic' } elseif ($warning -gt 0) { 'Necesită atenție' } else { 'Sănătos' }
}

function Add-PCMMonthlyChecklist {
    param($Report,$Backup)
    $rows=New-Object 'System.Collections.Generic.List[object]'
    function Add-PCMChecklistRow([string]$Control,[string]$Status,[string]$Details){
        $null=$rows.Add([pscustomobject][ordered]@{Control=$Control;Stare=$Status;Detalii=$Details})
    }
    Add-PCMChecklistRow 'Backup verificat manual' $(if($Backup.ManuallyVerified){'OK'}else{'Atenție'}) $(if($Backup.ManuallyVerified){'Confirmat în sesiunea curentă.'}else{'Necesită verificare în consola soluției de backup.'})
    $critical=[int]$Report.Metrics.Critical
    Add-PCMChecklistRow 'Constatări critice' $(if($critical -eq 0){'OK'}else{'Atenție'}) "$critical constatare/constatări critice."
    $reboot=[bool]$Report.Metrics.PendingReboot
    Add-PCMChecklistRow 'Restart în așteptare' $(if($reboot){'Atenție'}else{'OK'}) $(if($reboot){'Planifică repornirea.'}else{'Nu a fost detectat un restart în așteptare.'})
    $windowsUpdates=[int]$Report.Metrics.PendingUpdates
    Add-PCMChecklistRow 'Actualizări Windows' $(if($windowsUpdates -eq 0){'OK'}else{'Atenție'}) "$windowsUpdates actualizare/actualizări detectate."
    $appUpdates=if($Report.Metrics.PSObject.Properties['AppUpdates']){[int]$Report.Metrics.AppUpdates}else{0}
    Add-PCMChecklistRow 'Actualizări aplicații' $(if($appUpdates -eq 0){'OK'}else{'Atenție'}) "$appUpdates actualizare/actualizări WinGet detectate."
    $free=[double]$Report.Metrics.SystemDriveFreePct
    Add-PCMChecklistRow 'Spațiu liber disc sistem' $(if($free -ge 15){'OK'}else{'Atenție'}) "$free% liber; prag recomandat pentru checklist: 15%."
    $vssStatus=if($Backup.VssFailures -gt 0){'Atenție'}elseif($Backup.VssTransient -gt 0){'Reverifică'}elseif(@($Backup.VssWriters).Count -gt 0){'OK'}else{'Reverifică'}
    Add-PCMChecklistRow 'VSS writers' $vssStatus "$($Backup.VssFailures) cu eroare, $($Backup.VssTransient) tranzitorii, $(@($Backup.VssWriters).Count) interpretați."
    $reliability=if($Report.Metrics.PSObject.Properties['ReliabilityFailures30Days']){[int]$Report.Metrics.ReliabilityFailures30Days}else{0}
    Add-PCMChecklistRow 'Stabilitate 30 zile' $(if($reliability -lt 5){'OK'}else{'Atenție'}) "$reliability incidente relevante în Reliability Monitor."
    $unsigned=if($Report.Metrics.PSObject.Properties['UnsignedDrivers']){[int]$Report.Metrics.UnsignedDrivers}else{0}
    Add-PCMChecklistRow 'Drivere nesemnate' $(if($unsigned -eq 0){'OK'}else{'Atenție'}) "$unsigned driver(e) necesită verificare."
    Set-PCMInventorySection $Report 'Checklist mentenanță lunară' $rows.ToArray()
    $ok=@($rows|Where-Object Stare -eq 'OK').Count
    $Report.Metrics|Add-Member -NotePropertyName MonthlyChecklist -NotePropertyValue "$ok/$($rows.Count)" -Force
}

function Invoke-PCMExtendedAudit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Report,
        [string]$Profile = 'Automat',
        $Metadata = $null,
        [switch]$OfflineMode
    )

    if ($null -eq $Metadata) { $Metadata = [pscustomobject]@{} }
    $profileInfo = Get-PCMDetectedProfile -Report $Report -RequestedProfile $Profile
    $Report.ToolVersion = '7.5.1'
    $Report | Add-Member -NotePropertyName Profile -NotePropertyValue $profileInfo.Effective -Force
    $Report | Add-Member -NotePropertyName DetectedRoles -NotePropertyValue @($profileInfo.DetectedRoles) -Force
    $Report | Add-Member -NotePropertyName Intervention -NotePropertyValue $Metadata -Force
    $Report | Add-Member -NotePropertyName Changes -NotePropertyValue @() -Force
    $Report | Add-Member -NotePropertyName PreviousReport -NotePropertyValue '' -Force

    Set-PCMInventorySection $Report 'Profil audit' @([pscustomobject]@{ ProfilSelectat = $Profile; ProfilEfectiv = $profileInfo.Effective; RoluriDetectate = ($profileInfo.DetectedRoles -join ', '); Server = $profileInfo.IsServer })
    Set-PCMInventorySection $Report 'Sesiune mentenanță' @($Metadata)

    $winget = if($OfflineMode){[pscustomobject]@{Available=$false;Packages=@();Raw='Verificare omisă intenționat în modul offline.';ExitCode=5}}else{Get-PCMWingetUpdates}
    Set-PCMInventorySection $Report 'Actualizări aplicații - WinGet' @($winget.Packages)
    Set-PCMInventorySection $Report 'WinGet - rezultat brut' @([pscustomobject]@{ Disponibil = $winget.Available; Cod = $winget.ExitCode; Rezultat = ($winget.Raw -replace "`r|`n", ' | ') })
    $Report.Metrics | Add-Member -NotePropertyName AppUpdates -NotePropertyValue @($winget.Packages).Count -Force
    if (@($winget.Packages).Count -gt 0) {
        Add-PCMExtendedFinding $Report 'Avertizare' 'Aplicații' "$(@($winget.Packages).Count) aplicații au versiuni noi disponibile" 'Scanarea WinGet a fost read-only.' 'Revizuiește și actualizează individual numai aplicațiile aprobate; evită upgrade all pe sisteme business.' 'ReviewAppUpdates'
    } elseif($OfflineMode){
        Add-PCMExtendedFinding $Report 'Informare' 'Aplicații' 'Verificarea WinGet a fost omisă în modul offline' 'Nu a fost contactată nicio sursă WinGet.' 'Dezactivează modul offline numai într-o rețea autorizată pentru a verifica versiunile.'
    } elseif (-not $winget.Available) {
        Add-PCMExtendedFinding $Report 'Informare' 'Aplicații' 'WinGet nu este disponibil' $winget.Raw 'Pe sistemele compatibile poate fi instalat separat; nu este necesar pentru restul auditului.'
    }

    $reliability = @(Get-PCMStorageReliability)
    Set-PCMInventorySection $Report 'Sănătate avansată SSD/HDD' $reliability
    foreach ($disk in $reliability) {
        if ($disk.EroriMedia -gt 0 -or $disk.EroriCitireTotal -gt 0 -or $disk.EroriScriereTotal -gt 0) {
            Add-PCMExtendedFinding $Report 'Critic' 'Stocare' "Contoare de fiabilitate indică erori pe $($disk.Disc)" "Media=$($disk.EroriMedia), citire=$($disk.EroriCitireTotal), scriere=$($disk.EroriScriereTotal)." 'Verifică backup-ul și diagnosticul producătorului înainte de operații intensive.'
        }
        if ($disk.TemperaturăC -ge 55) { Add-PCMExtendedFinding $Report 'Avertizare' 'Stocare' "Temperatură ridicată pe $($disk.Disc)" "$($disk.TemperaturăC)°C raportat de Storage Reliability Counter." 'Verifică răcirea, praful, fluxul de aer și sarcina.' }
        if ($disk.UzurăProcente -ge 80) { Add-PCMExtendedFinding $Report 'Avertizare' 'Stocare' "Uzură SSD ridicată pe $($disk.Disc)" "$($disk.UzurăProcente)% raportat de dispozitiv." 'Planifică înlocuirea și confirmă backup-ul.' }
    }

    $backup = Get-PCMBackupStatus -Report $Report -Metadata $Metadata
    Set-PCMInventorySection $Report 'Backup - produse detectate' $backup.Products
    Set-PCMInventorySection $Report 'Backup - evenimente recente' $backup.Events
    Set-PCMInventorySection $Report 'Restore points' $backup.RestorePoints
    Set-PCMInventorySection $Report 'Volume Shadow Copies' $backup.ShadowCopies
    $vssRows=if(@($backup.VssWriters).Count){@($backup.VssWriters)}else{@([pscustomobject]@{ Writer='Nedetectat';CodStare='';Stare='';UltimaEroare='';Clasificare="vssadmin cod $($backup.VssExitCode)" })}
    Set-PCMInventorySection $Report 'VSS writers' $vssRows
    if ($backup.VssFailures -gt 0) {
        $failedNames=@($backup.VssWriters|Where-Object Clasificare -eq 'Problemă'|ForEach-Object Writer) -join ', '
        Add-PCMExtendedFinding $Report 'Critic' 'Backup' "$($backup.VssFailures) VSS writer(s) raportează o eroare reală" "Writeri: $failedNames. Stările 6–14 sau «Last error» diferit de «No error» sunt tratate ca eșec." 'Investighează writer-ul și produsul de backup înainte de a declara backup-ul valid.'
    } elseif ($backup.VssTransient -gt 0) {
        Add-PCMExtendedFinding $Report 'Informare' 'Backup' "$($backup.VssTransient) VSS writer(s) sunt temporar ocupați" 'Stările 2–5 cu «Last error: No error» sunt tranzitorii și nu sunt clasificate drept eșec.' 'Repetă verificarea VSS după finalizarea operației active, mai ales înaintea unui backup.'
    } elseif($backup.VssExitCode -ne 0 -or @($backup.VssWriters).Count -eq 0){
        Add-PCMExtendedFinding $Report 'Avertizare' 'Backup' 'Starea VSS writers nu a putut fi confirmată' "vssadmin cod $($backup.VssExitCode); writeri interpretați: $(@($backup.VssWriters).Count)." 'Rulează din nou verificarea în FULL sau validează manual cu vssadmin list writers.'
    }
    if (-not $backup.ManuallyVerified) { Add-PCMExtendedFinding $Report 'Avertizare' 'Backup' 'Backup-ul nu a fost confirmat manual în sesiunea curentă' "Produse detectate: $(@($backup.Products).Count); evenimente: $(@($backup.Events).Count)." 'Verifică în consola produsului ultima execuție și posibilitatea de restaurare; apoi marchează confirmarea în aplicație.' }
    else { Add-PCMExtendedFinding $Report 'OK' 'Backup' 'Tehnicianul a confirmat verificarea backup-ului' 'Confirmarea este înregistrată în sesiunea curentă.' }

    $reliabilityRecords = @()
    try {
        $reliabilityRecords = @(Get-CimInstance Win32_ReliabilityRecords -ErrorAction Stop | Where-Object { $_.TimeGenerated -ge (Get-Date).AddDays(-30) } | Sort-Object TimeGenerated -Descending | Select-Object -First 200 | ForEach-Object {
            [pscustomobject]@{ Data = $_.TimeGenerated; Sursă = $_.SourceName; Produs = $_.ProductName; Id = $_.EventIdentifier; Mesaj = ([string]$_.Message -replace "`r|`n", ' ') }
        })
    } catch { }
    Set-PCMInventorySection $Report 'Timeline stabilitate - Reliability Monitor' $reliabilityRecords
    $reliabilityFailures = @($reliabilityRecords | Where-Object { $_.Id -in @(41,1000,1001,1002,6008) -or $_.Sursă -match '(?i)Application Error|WER-SystemError|Windows Error Reporting|AppHang' })
    $Report.Metrics | Add-Member -NotePropertyName ReliabilityEvents30Days -NotePropertyValue $reliabilityRecords.Count -Force
    $Report.Metrics | Add-Member -NotePropertyName ReliabilityFailures30Days -NotePropertyValue $reliabilityFailures.Count -Force
    if ($reliabilityFailures.Count -ge 5) { Add-PCMExtendedFinding $Report 'Avertizare' 'Stabilitate' 'Reliability Monitor indică incidente repetate' "$($reliabilityFailures.Count) incidente potențiale din $($reliabilityRecords.Count) evenimente în ultimele 30 de zile." 'Corelează timeline-ul cu update-uri, drivere, aplicații și reclamația utilizatorului.' }

    $security = @(Get-PCMSecurityBaseline)
    Set-PCMInventorySection $Report 'Baseline securitate read-only' $security
    $uacRow = $security | Where-Object Control -eq 'UAC' | Select-Object -First 1
    if ($uacRow -and $uacRow.Stare -eq 'Dezactivat') { Add-PCMExtendedFinding $Report 'Critic' 'Securitate' 'UAC este dezactivat' 'EnableLUA=0.' 'Verifică politicile organizației și aprobarea necesară înainte de remediere; poate necesita restart.' }
    $nlaRow = $security | Where-Object Control -eq 'RDP Network Level Authentication' | Select-Object -First 1
    $rdpRow = $security | Where-Object Control -eq 'Remote Desktop' | Select-Object -First 1
    if ($rdpRow.Stare -eq 'Permis' -and $nlaRow.Stare -ne 'Activ') { Add-PCMExtendedFinding $Report 'Avertizare' 'Securitate' 'RDP este permis fără NLA confirmat' 'Remote Desktop este activ, iar UserAuthentication nu este 1.' 'Validează cerințele aplicațiilor și politica înainte de modificare.' }
    $guestRow=$security|Where-Object Control -eq 'Cont Guest local'|Select-Object -First 1
    if($guestRow -and $guestRow.Stare -eq 'Activ'){Add-PCMExtendedFinding $Report 'Avertizare' 'Securitate' 'Contul Guest local este activ' "Cont: $($guestRow.Observație)." 'Confirmă necesitatea și politica organizației înainte de dezactivare.'}
    foreach ($tlsRow in @($security | Where-Object { $_.Control -match '^TLS 1\.[01]' -and $_.Stare -eq 'Activ explicit' })) { Add-PCMExtendedFinding $Report 'Avertizare' 'Securitate' "$($tlsRow.Control) este activ explicit" 'Protocol vechi detectat în configurația SCHANNEL.' 'Identifică dependențele și planifică dezactivarea controlată; nu modifica direct pe servere de producție.' }

    $drivers = Get-PCMDriverStatus
    Set-PCMInventorySection $Report 'Drivere nesemnate' $drivers.Unsigned
    Set-PCMInventorySection $Report 'Drivere vechi - investigație' $drivers.Old
    $Report.Metrics | Add-Member -NotePropertyName UnsignedDrivers -NotePropertyValue @($drivers.Unsigned).Count -Force
    if (@($drivers.Unsigned).Count -gt 0) { Add-PCMExtendedFinding $Report 'Avertizare' 'Drivere' "$(@($drivers.Unsigned).Count) drivere nu raportează semnătură validă" (($drivers.Unsigned | Select-Object -First 8 | ForEach-Object Dispozitiv) -join ', ') 'Verifică manual producătorul și compatibilitatea; nu instala driver packs automat.' }

    $taskProblems = @(Get-PCMScheduledTaskProblems)
    Set-PCMInventorySection $Report 'Scheduled Tasks cu rezultate problematice' $taskProblems
    if ($taskProblems.Count -gt 0) { Add-PCMExtendedFinding $Report 'Informare' 'Scheduled Tasks' "$($taskProblems.Count) task-uri recente au coduri diferite de succes" 'Unele coduri pot fi normale pentru task-uri condiționate.' 'Investighează individual task-urile relevante; nu le porni sau dezactiva în masă.' }

    $identity = @(Get-PCMIdentityAndTimeStatus -ProfileInfo $profileInfo)
    Set-PCMInventorySection $Report 'Identitate, activare, timp și proxy' $identity
    $channel = $identity | Where-Object Verificare -eq 'Domain secure channel' | Select-Object -First 1
    if ($channel -and $channel.Stare -eq 'Problemă detectată') { Add-PCMExtendedFinding $Report 'Critic' 'Domeniu' 'Secure channel cu domeniul este invalid' $channel.Detalii 'Investighează DNS, timpul, conectivitatea și contul computerului; nu rejoin automat domeniul.' }
    $activation = $identity | Where-Object Verificare -eq 'Activare Windows' | Select-Object -First 1
    if ($activation -and $activation.Stare -ne 'Licențiat') { Add-PCMExtendedFinding $Report 'Avertizare' 'Windows' 'Windows nu raportează stare licențiată' $activation.Detalii 'Verifică licențierea organizației/KMS/abonamentul.' }

    $battery = @(Get-PCMBatteryHealth)
    if ($battery.Count -gt 0) {
        Set-PCMInventorySection $Report 'Sănătate baterie' $battery
        foreach ($item in $battery | Where-Object SănătateProcente -lt 70) { Add-PCMExtendedFinding $Report 'Avertizare' 'Baterie' 'Capacitatea bateriei este degradată' "$($item.Dispozitiv): $($item.SănătateProcente)% din capacitatea proiectată." 'Recomandă evaluarea/înlocuirea bateriei și verifică eventuale umflături fizice.' }
    }

    $roleSections = Get-PCMRoleSpecificInventory -ProfileInfo $profileInfo
    foreach ($key in $roleSections.Keys) { Set-PCMInventorySection $Report $key @($roleSections[$key]) }
    if (@($profileInfo.DetectedRoles | Where-Object { $_ -in @('Server','Domain Controller','File Server','Hyper-V','RDS') }).Count -gt 0) {
        Add-PCMExtendedFinding $Report 'Informare' 'Server' 'Sunt disponibile diagnostice aprofundate pentru rolurile detectate' ($profileInfo.DetectedRoles -join ', ') 'Rulează Server BPA/diagnosticul de rol numai într-o fereastră aprobată.' 'ServerDeepDiagnostics'
    }

    if(Get-Command Get-PCMVendorSupportInfo -ErrorAction SilentlyContinue){
        $vendor=Get-PCMVendorSupportInfo -Report $Report
        Set-PCMInventorySection $Report 'Suport producător' @($vendor)
        $Report|Add-Member -NotePropertyName VendorSupport -NotePropertyValue $vendor -Force
        if($vendor.Producător -in @('Lenovo','Dell','HP')){
            Add-PCMExtendedFinding $Report 'Informare' 'Producător' "Suport oficial $($vendor.Producător) disponibil" "Model $($vendor.Model), BIOS $($vendor.VersiuneBIOS) din $($vendor.DataBIOS), utilitar local: $($vendor.UtilitarLocal)." 'Folosește butoanele Drivere și BIOS / Garanție; aplicația nu transmite automat seria.'
            if($vendor.VechimeBIOSAni -is [double] -and $vendor.VechimeBIOSAni -ge 3){
                Add-PCMExtendedFinding $Report 'Informare' 'Firmware' 'BIOS-ul are o vechime de cel puțin trei ani' "$($vendor.VechimeBIOSAni) ani de la data raportată de firmware." 'Verifică manual pagina producătorului; nu instala BIOS automat și confirmă alimentarea/BitLocker înainte de update.'
            }
        }
    }

    Update-PCMExtendedFindingOrder $Report
    Add-PCMMonthlyChecklist -Report $Report -Backup $backup
    return $Report
}
