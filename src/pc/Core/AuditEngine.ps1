#requires -Version 5.1

function Convert-PCMBytes {
    param([double]$Bytes)

    if ($Bytes -ge 1TB) { return ('{0:N2} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
    return ('{0:N0} B' -f $Bytes)
}

function Add-PCMFinding {
    param(
        [System.Collections.Generic.List[object]]$Findings,
        [ValidateSet('Critic', 'Avertizare', 'Informare', 'OK')]
        [string]$Severity,
        [string]$Category,
        [string]$Title,
        [string]$Details,
        [string]$Recommendation = '',
        [string]$ActionId = ''
    )

    $null = $Findings.Add([pscustomobject][ordered]@{
        Severitate    = $Severity
        Categorie     = $Category
        Constatare    = $Title
        Detalii       = $Details
        Recomandare   = $Recommendation
        ActionId      = $ActionId
    })
}

function Get-PCMFolderStatistics {
    param(
        [string]$Path,
        [datetime]$OlderThan,
        [int]$MaximumItems = 200000
    )

    $totalBytes = [int64]0
    $oldBytes = [int64]0
    $fileCount = 0
    $oldFileCount = 0
    $truncated = $false

    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{
            Path = $Path; TotalBytes = 0; OldBytes = 0; FileCount = 0
            OldFileCount = 0; Truncated = $false; Accessible = $false
        }
    }

    try {
        foreach ($item in @(Get-ChildItem -LiteralPath $Path -File -Force -Recurse -ErrorAction SilentlyContinue)) {
            $fileCount++
            $totalBytes += [int64]$item.Length
            if ($item.LastWriteTime -lt $OlderThan) {
                $oldFileCount++
                $oldBytes += [int64]$item.Length
            }
            if ($fileCount -ge $MaximumItems) {
                $truncated = $true
                break
            }
        }
    } catch {
        # Unele directoare temporare sunt blocate de procese active; sunt ignorate.
    }

    return [pscustomobject]@{
        Path         = $Path
        TotalBytes   = $totalBytes
        OldBytes     = $oldBytes
        FileCount    = $fileCount
        OldFileCount = $oldFileCount
        Truncated    = $truncated
        Accessible   = $true
    }
}

function Get-PCMInstalledSoftware {
    $registryPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $programs = @()

    foreach ($registryPath in $registryPaths) {
        try {
            $programs += @(Get-ItemProperty -Path $registryPath -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayName -and -not $_.SystemComponent } |
                ForEach-Object {
                    [pscustomobject]@{
                        Nume         = [string]$_.DisplayName
                        Versiune     = [string]$_.DisplayVersion
                        Producator   = [string]$_.Publisher
                        DataInstalare = [string]$_.InstallDate
                    }
                })
        } catch {
        }
    }

    return @($programs | Sort-Object Nume, Versiune -Unique)
}

function Test-PCMPendingReboot {
    $reasons = New-Object 'System.Collections.Generic.List[string]'
    $keys = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; Name = 'Component Based Servicing' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Name = 'Windows Update' }
    )

    foreach ($key in $keys) {
        if (Test-Path -LiteralPath $key.Path) { $null = $reasons.Add($key.Name) }
    }

    try {
        $sessionManager = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop
        if ($sessionManager.PendingFileRenameOperations) { $null = $reasons.Add('Operații de fișiere în așteptare') }
    } catch {
    }

    return [pscustomobject]@{ Pending = ($reasons.Count -gt 0); Reasons = @($reasons) }
}

function Invoke-PCMAudit {
    [CmdletBinding()]
    param([switch]$OfflineMode)

    $started = Get-Date
    $findings = New-Object 'System.Collections.Generic.List[object]'
    $inventory = [ordered]@{}
    $errors = New-Object 'System.Collections.Generic.List[string]'

    $os = $null
    $computer = $null
    $bios = $null
    $processors = @()
    $memoryModules = @()
    try { $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop } catch { $null = $errors.Add("Sistem de operare: $($_.Exception.Message)") }
    try { $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop } catch { $null = $errors.Add("Sistem: $($_.Exception.Message)") }
    try { $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop } catch { $null = $errors.Add("BIOS: $($_.Exception.Message)") }
    try { $processors = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop) } catch { $null = $errors.Add("Procesor: $($_.Exception.Message)") }
    try { $memoryModules = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction Stop) } catch { $null = $errors.Add("Memorie: $($_.Exception.Message)") }

    $lastBoot = if ($os) { [datetime]$os.LastBootUpTime } else { Get-Date }
    $uptimeDays = [math]::Round(((Get-Date) - $lastBoot).TotalDays, 1)
    $totalMemory = if ($computer) { [double]$computer.TotalPhysicalMemory } elseif ($os) { [double]$os.TotalVisibleMemorySize * 1KB } else { 0 }
    $freeMemory = if ($os) { [double]$os.FreePhysicalMemory * 1KB } else { 0 }
    $memoryUsedPct = if ($totalMemory -gt 0) { [math]::Round((1 - ($freeMemory / $totalMemory)) * 100, 1) } else { 0 }
    $cpuLoad = if ($processors.Count -gt 0) { [math]::Round((($processors | Measure-Object -Property LoadPercentage -Average).Average), 1) } else { 0 }

    $inventory['Sistem'] = @([pscustomobject][ordered]@{
        'Nume PC'          = $env:COMPUTERNAME
        'Producător'       = if ($computer) { $computer.Manufacturer } else { '' }
        'Model'            = if ($computer) { $computer.Model } else { '' }
        'Domeniu / grup'   = if ($computer) { $computer.Domain } else { '' }
        'Membru domeniu'   = if ($computer) { [bool]$computer.PartOfDomain } else { $false }
        'Ultima pornire'   = $lastBoot.ToString('yyyy-MM-dd HH:mm:ss')
        'Uptime (zile)'    = $uptimeDays
    })

    $inventory['Windows'] = @([pscustomobject][ordered]@{
        'Ediție'           = if ($os) { $os.Caption } else { '' }
        'Versiune'         = if ($os) { $os.Version } else { '' }
        'Build'            = if ($os) { $os.BuildNumber } else { '' }
        'Arhitectură'      = if ($os) { $os.OSArchitecture } else { '' }
        'Data instalării'  = if ($os) { ([datetime]$os.InstallDate).ToString('yyyy-MM-dd') } else { '' }
        'Director Windows' = $env:windir
    })

    $inventory['BIOS / firmware'] = @([pscustomobject][ordered]@{
        'Producător'     = if ($bios) { $bios.Manufacturer } else { '' }
        'Versiune'       = if ($bios) { $bios.SMBIOSBIOSVersion } else { '' }
        'Data lansării'  = if ($bios -and $bios.ReleaseDate) { ([datetime]$bios.ReleaseDate).ToString('yyyy-MM-dd') } else { '' }
        'Serie'          = if ($bios) { $bios.SerialNumber } else { '' }
    })

    $inventory['Procesoare'] = @($processors | ForEach-Object {
        [pscustomobject][ordered]@{
            Nume = $_.Name.Trim(); Nuclee = $_.NumberOfCores; FireLogice = $_.NumberOfLogicalProcessors
            FrecvențăMaxMHz = $_.MaxClockSpeed; ÎncărcareCurentă = "$($_.LoadPercentage)%"
        }
    })
    $inventory['Memorie RAM'] = @($memoryModules | ForEach-Object {
        [pscustomobject][ordered]@{
            Producător = $_.Manufacturer; Capacitate = Convert-PCMBytes $_.Capacity
            VitezăMHz = $_.ConfiguredClockSpeed; Serie = $_.SerialNumber; Slot = $_.DeviceLocator
        }
    })

    if ($uptimeDays -ge 30) {
        Add-PCMFinding $findings 'Avertizare' 'Sistem' 'PC-ul nu a fost repornit de mult timp' "Uptime: $uptimeDays zile." 'Planifică o repornire după salvarea activității utilizatorilor.'
    } else {
        Add-PCMFinding $findings 'OK' 'Sistem' 'Uptime în limite normale' "Ultima pornire: $($lastBoot.ToString('yyyy-MM-dd HH:mm'))."
    }

    if ($memoryUsedPct -ge 90) {
        Add-PCMFinding $findings 'Avertizare' 'Resurse' 'Utilizare RAM ridicată la momentul verificării' "$memoryUsedPct% din memoria fizică este utilizată." 'Verifică procesele active și repetă măsurarea într-un moment reprezentativ.'
    }

    # Stocare logică și fizică
    $logicalDisks = @()
    try {
        $logicalDisks = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop | ForEach-Object {
            $freePct = if ($_.Size -gt 0) { [math]::Round(($_.FreeSpace / $_.Size) * 100, 1) } else { 0 }
            [pscustomobject][ordered]@{
                Unitate = $_.DeviceID; Etichetă = $_.VolumeName; SistemFișiere = $_.FileSystem
                Capacitate = Convert-PCMBytes $_.Size; Liber = Convert-PCMBytes $_.FreeSpace; 'Liber %' = $freePct
                SizeBytes = [int64]$_.Size; FreeBytes = [int64]$_.FreeSpace
            }
        })
    } catch { $null = $errors.Add("Discuri logice: $($_.Exception.Message)") }
    $inventory['Volume locale'] = $logicalDisks

    foreach ($disk in $logicalDisks) {
        if ($disk.'Liber %' -lt 10) {
            Add-PCMFinding $findings 'Critic' 'Stocare' "Spațiu critic pe $($disk.Unitate)" "Au rămas $($disk.Liber), adică $($disk.'Liber %')%." 'Eliberează spațiu după verificarea manuală a datelor; nu șterge automat fișierele utilizatorului.' 'ClearTemporaryFiles'
        } elseif ($disk.'Liber %' -lt 20) {
            Add-PCMFinding $findings 'Avertizare' 'Stocare' "Spațiu redus pe $($disk.Unitate)" "Au rămas $($disk.Liber), adică $($disk.'Liber %')%." 'Curăță doar fișiere temporare sigure și investighează manual consumul de spațiu.' 'ClearTemporaryFiles'
        }
    }

    $physicalDisks = @()
    try {
        if (Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue) {
            $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
                [pscustomobject][ordered]@{
                    Nume = $_.FriendlyName; Serie = $_.SerialNumber; TipMedia = $_.MediaType
                    Magistrală = $_.BusType; Capacitate = Convert-PCMBytes $_.Size
                    Sănătate = $_.HealthStatus; Stare = ($_.OperationalStatus -join ', ')
                }
            })
            foreach ($disk in $physicalDisks) {
                if ($disk.Sănătate -and $disk.Sănătate -ne 'Healthy') {
                    Add-PCMFinding $findings 'Critic' 'Stocare' "Sănătate disc: $($disk.Sănătate)" "$($disk.Nume), stare operațională: $($disk.Stare)." 'Oprește operațiile intensive, verifică backup-ul și diagnostichează/înlocuiește discul.'
                }
            }
            if ($physicalDisks.Count -gt 0 -and -not ($physicalDisks | Where-Object { $_.Sănătate -ne 'Healthy' })) {
                Add-PCMFinding $findings 'OK' 'Stocare' 'Discurile raportează stare sănătoasă' "$($physicalDisks.Count) disc(uri) fizic(e) verificate."
            }
        }
    } catch { $null = $errors.Add("Sănătate disc: $($_.Exception.Message)") }
    $inventory['Discuri fizice'] = $physicalDisks

    $systemDrive = $env:SystemDrive
    $fragmentation = @()
    try {
        $volume = Get-CimInstance -ClassName Win32_Volume -Filter "DriveLetter='$systemDrive'" -ErrorAction Stop
        if ($volume -and $volume.FileSystem -eq 'NTFS') {
            $defragResult = Invoke-CimMethod -InputObject $volume -MethodName DefragAnalysis -ErrorAction Stop
            if ($defragResult.DefragAnalysis) {
                $analysis = $defragResult.DefragAnalysis
                $fragmentation = @([pscustomobject][ordered]@{
                    Unitate = $systemDrive
                    'Fragmentare totală %' = $analysis.TotalPercentFragmentation
                    'Fragmentare fișiere %' = $analysis.FilePercentFragmentation
                    'Optimizare recomandată' = [bool]$defragResult.DefragRecommended
                })
                if ($defragResult.DefragRecommended) {
                    Add-PCMFinding $findings 'Avertizare' 'Stocare' 'Windows recomandă optimizarea volumului de sistem' "Volum: $systemDrive; fragmentare totală: $($analysis.TotalPercentFragmentation)%." 'Folosește acțiunea de optimizare; Windows aplică automat metoda potrivită pentru HDD sau SSD.' 'OptimizeSystemDrive'
                }
            }
        }
    } catch { $null = $errors.Add("Analiză fragmentare: $($_.Exception.Message)") }
    $inventory['Analiză fragmentare'] = $fragmentation

    try {
        $trimOutput = @(& fsutil.exe behavior query DisableDeleteNotify 2>&1)
        $inventory['TRIM / ReFS trim'] = @([pscustomobject]@{ Rezultat = ($trimOutput -join ' | ') })
    } catch {
        $inventory['TRIM / ReFS trim'] = @()
    }

    # Temperaturare (fișiere temporare) - doar directoare de sistem/cont curent.
    $cutoff = (Get-Date).AddDays(-7)
    $tempPaths = @($env:TEMP, (Join-Path $env:windir 'Temp')) | Where-Object { $_ } | Select-Object -Unique
    $tempStats = @()
    foreach ($tempPath in $tempPaths) {
        $tempStats += Get-PCMFolderStatistics -Path $tempPath -OlderThan $cutoff
    }
    $tempOldBytes = [int64](($tempStats | Measure-Object -Property OldBytes -Sum).Sum)
    $inventory['Fișiere temporare'] = @($tempStats | ForEach-Object {
        [pscustomobject][ordered]@{
            Cale = $_.Path; Total = Convert-PCMBytes $_.TotalBytes; 'Mai vechi de 7 zile' = Convert-PCMBytes $_.OldBytes
            Fișiere = $_.FileCount; 'Fișiere vechi' = $_.OldFileCount; ScanareLimitată = $_.Truncated
        }
    })
    if ($tempOldBytes -ge 2GB) {
        Add-PCMFinding $findings 'Avertizare' 'Curățare' 'Volum mare de fișiere temporare vechi' "Aproximativ $(Convert-PCMBytes $tempOldBytes) au peste 7 zile." 'Poți șterge fișierele temporare vechi; elementele blocate vor fi omise.' 'ClearTemporaryFiles'
    } elseif ($tempOldBytes -gt 250MB) {
        Add-PCMFinding $findings 'Informare' 'Curățare' 'Există fișiere temporare vechi care pot fi curățate' "Aproximativ $(Convert-PCMBytes $tempOldBytes) au peste 7 zile." 'Curățarea este opțională.' 'ClearTemporaryFiles'
    }

    # Windows Update și restart în așteptare
    $pendingUpdates = @()
    $updateScanError = ''
    if(-not $OfflineMode){
        try {
            $updateSession = New-Object -ComObject Microsoft.Update.Session
            $updateSearcher = $updateSession.CreateUpdateSearcher()
            $searchResult = $updateSearcher.Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
            for ($i = 0; $i -lt $searchResult.Updates.Count; $i++) {
                $update = $searchResult.Updates.Item($i)
                $pendingUpdates += [pscustomobject][ordered]@{
                    Titlu = $update.Title
                    Severitate = [string]$update.MsrcSeverity
                    NecesităRestart = [bool]$update.RebootRequired
                }
            }
        } catch {
            $updateScanError = $_.Exception.Message
            $null = $errors.Add("Windows Update: $updateScanError")
        }
    }else{
        $updateScanError='Omisa intenționat în modul offline.'
    }
    $inventory['Actualizări disponibile'] = $pendingUpdates

    $hotfixes = @()
    try {
        $hotfixes = @(Get-HotFix -ErrorAction Stop | Sort-Object InstalledOn -Descending | Select-Object -First 20 |
            ForEach-Object { [pscustomobject]@{ KB = $_.HotFixID; Descriere = $_.Description; InstalatLa = if ($_.InstalledOn) { $_.InstalledOn.ToString('yyyy-MM-dd') } else { '' } } })
    } catch { $null = $errors.Add("Istoric actualizări: $($_.Exception.Message)") }
    $inventory['Ultimele actualizări instalate'] = $hotfixes

    if ($pendingUpdates.Count -gt 0) {
        $important = @($pendingUpdates | Where-Object { $_.Severitate -match 'Critical|Important' }).Count
        Add-PCMFinding $findings 'Avertizare' 'Actualizări' "$($pendingUpdates.Count) actualizare/actualizări disponibile" "$important sunt marcate Critical/Important de Microsoft." 'Revizuiește actualizările, fereastra de mentenanță și politica organizației înainte de instalare.' 'OpenWindowsUpdate'
    } elseif (-not $updateScanError) {
        Add-PCMFinding $findings 'OK' 'Actualizări' 'Nu sunt detectate actualizări software în așteptare' 'Scanarea Windows Update s-a finalizat cu succes.'
    } elseif($OfflineMode) {
        Add-PCMFinding $findings 'Informare' 'Actualizări' 'Scanarea Windows Update a fost omisă în modul offline' 'Nu a fost inițiată nicio căutare online/WSUS.' 'Dezactivează modul offline numai într-o rețea autorizată pentru a verifica actualizările.' 'OpenWindowsUpdate'
    } else {
        Add-PCMFinding $findings 'Informare' 'Actualizări' 'Scanarea Windows Update nu a putut fi finalizată' $updateScanError 'Verifică serviciile Windows Update, accesul la WSUS/Internet și politica organizației.' 'OpenWindowsUpdate'
    }

    $pendingReboot = Test-PCMPendingReboot
    if ($pendingReboot.Pending) {
        Add-PCMFinding $findings 'Avertizare' 'Actualizări' 'Este necesară o repornire' ($pendingReboot.Reasons -join '; ') 'Salvează activitatea utilizatorilor și programează repornirea.'
    }

    # Securitate de bază
    $defenderInfo = @()
    try {
        if (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue) {
            $mp = Get-MpComputerStatus -ErrorAction Stop
            $defenderInfo = @([pscustomobject][ordered]@{
                AntivirusActiv = [bool]$mp.AntivirusEnabled
                ProtecțieTimpReal = [bool]$mp.RealTimeProtectionEnabled
                SemnăturiVechi = [bool]$mp.DefenderSignaturesOutOfDate
                UltimaActualizareSemnături = $mp.AntivirusSignatureLastUpdated
                UltimaScanareRapidă = $mp.QuickScanEndTime
                UltimaScanareCompletă = $mp.FullScanEndTime
            })
            if (-not $mp.AntivirusEnabled -or -not $mp.RealTimeProtectionEnabled) {
                Add-PCMFinding $findings 'Critic' 'Securitate' 'Microsoft Defender nu raportează protecție activă completă' "Antivirus activ: $($mp.AntivirusEnabled); protecție în timp real: $($mp.RealTimeProtectionEnabled)." 'Confirmă dacă există un antivirus terț aprobat; altfel reactivează protecția conform politicii.'
            } elseif ($mp.DefenderSignaturesOutOfDate) {
                Add-PCMFinding $findings 'Avertizare' 'Securitate' 'Semnăturile Microsoft Defender sunt vechi' "Ultima actualizare: $($mp.AntivirusSignatureLastUpdated)." 'Actualizează semnăturile când conexiunea și politica permit.' 'UpdateDefenderSignatures'
            } else {
                Add-PCMFinding $findings 'OK' 'Securitate' 'Microsoft Defender raportează protecție activă' "Semnături actualizate la $($mp.AntivirusSignatureLastUpdated)."
            }
        }
    } catch { $null = $errors.Add("Microsoft Defender: $($_.Exception.Message)") }
    $inventory['Microsoft Defender'] = $defenderInfo

    $firewallInfo = @()
    try {
        if (Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue) {
            $firewallInfo = @(Get-NetFirewallProfile -ErrorAction Stop | ForEach-Object {
                [pscustomobject][ordered]@{ Profil = $_.Name; Activ = [bool]$_.Enabled; Intrare = $_.DefaultInboundAction; Ieșire = $_.DefaultOutboundAction }
            })
            $disabledFirewall = @($firewallInfo | Where-Object { -not $_.Activ })
            if ($disabledFirewall.Count -gt 0) {
                Add-PCMFinding $findings 'Avertizare' 'Securitate' 'Unul sau mai multe profiluri Firewall sunt dezactivate' (($disabledFirewall | ForEach-Object { $_.Profil }) -join ', ') 'Verifică politica de securitate înainte de modificare; unele organizații folosesc o soluție terță.'
            } else {
                Add-PCMFinding $findings 'OK' 'Securitate' 'Windows Firewall este activ pe toate profilurile' 'Domain, Private și Public au fost verificate.'
            }
        }
    } catch { $null = $errors.Add("Firewall: $($_.Exception.Message)") }
    $inventory['Windows Firewall'] = $firewallInfo

    $canInspectWindows=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if(!$canInspectWindows){Add-PCMFinding $findings 'Informare' 'Securitate' 'Verificări limitate: BitLocker și SMBv1' 'Starea acestor componente nu a fost verificată.' 'Rulează PC Toolkit FULL ca administrator pentru aceste verificări.'}
    $bitLockerInfo = @()
    try {
        if ($canInspectWindows -and (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)) {
            $bitLockerInfo = @(Get-BitLockerVolume -ErrorAction Stop | ForEach-Object {
                [pscustomobject][ordered]@{ Unitate = $_.MountPoint; StareVolum = $_.VolumeStatus; Protecție = $_.ProtectionStatus; Metodă = ($_.EncryptionMethod -join ', ') }
            })
        }
    } catch { $null = $errors.Add("BitLocker: $($_.Exception.Message)") }
    $inventory['BitLocker'] = $bitLockerInfo

    $smbInfo = @()
    try {
        if ($canInspectWindows -and (Get-Command Get-WindowsOptionalFeature -ErrorAction SilentlyContinue)) {
            $smb1 = Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -ErrorAction Stop
            $smbInfo = @([pscustomobject]@{ Caracteristică = 'SMB1Protocol'; Stare = $smb1.State })
            if ($smb1.State -eq 'Enabled') {
                Add-PCMFinding $findings 'Avertizare' 'Securitate' 'Protocolul vechi SMBv1 este activ' 'SMBv1 are limitări serioase de securitate.' 'Confirmă dependențele echipamentelor vechi și dezactivează-l numai după aprobarea necesară.'
            }
        }
    } catch { $null = $errors.Add("SMBv1: $($_.Exception.Message)") }
    $inventory['Protocoale Windows'] = $smbInfo

    # Dispozitive, servicii și stabilitate
    $deviceProblems = @()
    try {
        if (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue) {
            $deviceProblems = @(Get-PnpDevice -PresentOnly -ErrorAction Stop | Where-Object { $_.Status -ne 'OK' } | ForEach-Object {
                [pscustomobject][ordered]@{ Clasă = $_.Class; Dispozitiv = $_.FriendlyName; Stare = $_.Status; InstanceId = $_.InstanceId }
            })
        } else {
            $deviceProblems = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop | ForEach-Object {
                [pscustomobject][ordered]@{ Clasă = $_.PNPClass; Dispozitiv = $_.Name; Stare = "Cod $($_.ConfigManagerErrorCode)"; InstanceId = $_.PNPDeviceID }
            })
        }
        if ($deviceProblems.Count -gt 0) {
            Add-PCMFinding $findings 'Avertizare' 'Hardware' "$($deviceProblems.Count) dispozitiv(e) cu stare problematică" (($deviceProblems | Select-Object -First 5 | ForEach-Object { "$($_.Dispozitiv) [$($_.Stare)]" }) -join '; ') 'Verifică Device Manager, cablurile și driverele aprobate de producător.'
        }
    } catch { $null = $errors.Add("Dispozitive: $($_.Exception.Message)") }
    $inventory['Dispozitive cu probleme'] = $deviceProblems

    $stoppedAutomatic = @()
    try {
        $stoppedAutomatic = @(Get-CimInstance Win32_Service -Filter "StartMode='Auto' AND State<>'Running'" -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{ Nume = $_.Name; Afișare = $_.DisplayName; Stare = $_.State; Cont = $_.StartName; CodIeșire = $_.ExitCode }
        })
        if ($stoppedAutomatic.Count -gt 5) {
            Add-PCMFinding $findings 'Informare' 'Servicii' "$($stoppedAutomatic.Count) servicii automate nu rulează" (($stoppedAutomatic | Select-Object -First 8 | ForEach-Object { $_.Nume }) -join ', ') 'Nu porni serviciile în masă; verifică individual rolul, trigger-ele și Event Viewer.'
        }
    } catch { $null = $errors.Add("Servicii: $($_.Exception.Message)") }
    $inventory['Servicii automate oprite'] = $stoppedAutomatic

    $since = (Get-Date).AddDays(-30)
    $systemEvents = @()
    $applicationEvents = @()
    try { $systemEvents = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = $since } -MaxEvents 1000 -ErrorAction SilentlyContinue) } catch { }
    try { $applicationEvents = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 1, 2; StartTime = $since } -MaxEvents 1000 -ErrorAction SilentlyContinue) } catch { }

    $eventSummary = @()
    foreach ($entry in @(@{ Log = 'System'; Events = $systemEvents }, @{ Log = 'Application'; Events = $applicationEvents })) {
        $topProviders = @($entry.Events | Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 10)
        foreach ($provider in $topProviders) {
            $eventSummary += [pscustomobject][ordered]@{ Jurnal = $entry.Log; Sursă = $provider.Name; Evenimente = $provider.Count; Interval = 'ultimele 30 zile (max. 1000/jurnal)' }
        }
    }
    $inventory['Evenimente critice și erori - surse principale'] = $eventSummary

    $diskEventIds = @(7, 11, 51, 55, 129, 153)
    $diskEvents = @($systemEvents | Where-Object { $diskEventIds -contains $_.Id })
    if ($diskEvents.Count -gt 0) {
        $eventDetails = @($diskEvents | Select-Object -First 6 | ForEach-Object { "ID $($_.Id) / $($_.ProviderName) / $($_.TimeCreated.ToString('yyyy-MM-dd HH:mm'))" }) -join '; '
        Add-PCMFinding $findings 'Critic' 'Stabilitate' 'Evenimente recente asociate stocării sau sistemului de fișiere' $eventDetails 'Verifică imediat backup-ul, cablurile/controlerul, SMART și rulează diagnosticele producătorului.' 'CheckDiskOnline'
    }

    if (($systemEvents.Count + $applicationEvents.Count) -gt 0) {
        Add-PCMFinding $findings 'Informare' 'Stabilitate' 'Au fost centralizate erorile din Event Viewer' "System: $($systemEvents.Count), Application: $($applicationEvents.Count); maximum 1000 pe jurnal." 'Folosește sursele principale din inventar pentru investigație; numărul singur nu indică defect.'
    }

    $dumpFiles = @()
    try {
        $dumpFolder = Join-Path $env:windir 'Minidump'
        if (Test-Path -LiteralPath $dumpFolder) {
            $dumpFiles = @(Get-ChildItem -LiteralPath $dumpFolder -Filter '*.dmp' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $since } | ForEach-Object {
                [pscustomobject]@{ Fișier = $_.Name; Dată = $_.LastWriteTime; Dimensiune = Convert-PCMBytes $_.Length }
            })
        }
        if ($dumpFiles.Count -gt 0) {
            Add-PCMFinding $findings 'Avertizare' 'Stabilitate' "$($dumpFiles.Count) minidump-uri recente" 'Au fost găsite crash dump-uri în ultimele 30 de zile.' 'Analizează dump-urile și corelează data cu Event Viewer și modificările recente.'
        }
    } catch { }
    $inventory['Crash dump-uri recente'] = $dumpFiles

    # Rețea, aplicații și pornire
    $networkInfo = @()
    try {
        $networkInfo = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{
                Adaptor = $_.Description; AdreseIP = ($_.IPAddress -join ', '); Gateway = ($_.DefaultIPGateway -join ', ')
                DNS = ($_.DNSServerSearchOrder -join ', '); DHCP = [bool]$_.DHCPEnabled; MAC = $_.MACAddress
            }
        })
    } catch { $null = $errors.Add("Rețea: $($_.Exception.Message)") }
    $inventory['Rețea activă'] = $networkInfo

    $startupItems = @()
    try {
        $startupItems = @(Get-CimInstance Win32_StartupCommand -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{ Nume = $_.Name; Comandă = $_.Command; Locație = $_.Location; Utilizator = $_.User }
        })
    } catch { $null = $errors.Add("Pornire automată: $($_.Exception.Message)") }
    $inventory['Pornire automată'] = $startupItems

    $installedSoftware = Get-PCMInstalledSoftware
    $inventory['Software instalat'] = $installedSoftware

    $serverFeatures = @()
    if ($os -and $os.Caption -match 'Server') {
        try {
            if (Get-Command Get-WindowsFeature -ErrorAction SilentlyContinue) {
                $serverFeatures = @(Get-WindowsFeature -ErrorAction Stop | Where-Object Installed | ForEach-Object {
                    [pscustomobject]@{ Nume = $_.Name; Afișare = $_.DisplayName; Tip = $_.FeatureType }
                })
            }
        } catch { $null = $errors.Add("Roluri server: $($_.Exception.Message)") }
    }
    if ($serverFeatures.Count -gt 0) { $inventory['Roluri și caracteristici Server'] = $serverFeatures }

    $batteryInfo = @()
    try {
        $batteryInfo = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | ForEach-Object {
            [pscustomobject][ordered]@{ Nume = $_.Name; Încărcare = "$($_.EstimatedChargeRemaining)%"; Stare = $_.Status; TimpRămasMinute = $_.EstimatedRunTime }
        })
    } catch { }
    if ($batteryInfo.Count -gt 0) { $inventory['Baterie'] = $batteryInfo }

    if ($errors.Count -gt 0) {
        Add-PCMFinding $findings 'Informare' 'Audit' 'Unele verificări nu au putut fi finalizate' (($errors | Select-Object -First 8) -join '; ') 'Consultă raportul și drepturile/politicile sistemului. Restul auditului rămâne valid.'
    }

    # Cele mai importante constatări apar primele.
    $severityOrder = @{ 'Critic' = 0; 'Avertizare' = 1; 'Informare' = 2; 'OK' = 3 }
    $sortedFindings = @($findings | Sort-Object @{ Expression = { $severityOrder[$_.Severitate] } }, Categorie, Constatare)
    $criticalCount = @($sortedFindings | Where-Object Severitate -eq 'Critic').Count
    $warningCount = @($sortedFindings | Where-Object Severitate -eq 'Avertizare').Count
    $overallStatus = if ($criticalCount -gt 0) { 'Critic' } elseif ($warningCount -gt 0) { 'Necesită atenție' } else { 'Sănătos' }
    $systemDisk = @($logicalDisks | Where-Object { $_.Unitate -eq $systemDrive } | Select-Object -First 1)

    return [pscustomobject][ordered]@{
        SchemaVersion = '3.0'
        ToolVersion   = '9.0.0'
        ComputerName  = $env:COMPUTERNAME
        StartedAt     = $started
        CompletedAt   = Get-Date
        DurationSeconds = [math]::Round(((Get-Date) - $started).TotalSeconds, 1)
        OverallStatus = $overallStatus
        Metrics       = [pscustomobject][ordered]@{
            Critical = $criticalCount
            Warnings = $warningCount
            PendingUpdates = $pendingUpdates.Count
            CpuLoadPct = $cpuLoad
            MemoryUsedPct = $memoryUsedPct
            SystemDriveFreePct = if ($systemDisk.Count -gt 0) { $systemDisk[0].'Liber %' } else { 0 }
            TempOldBytes = $tempOldBytes
            SystemErrors30Days = $systemEvents.Count
            ApplicationErrors30Days = $applicationEvents.Count
            PendingReboot = $pendingReboot.Pending
            UptimeDays = $uptimeDays
        }
        Findings      = $sortedFindings
        Inventory     = $inventory
        AuditErrors   = @($errors)
    }
}
