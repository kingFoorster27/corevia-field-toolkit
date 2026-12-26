#requires -Version 5.1

function Add-PCMScopedFinding {
    param(
        [System.Collections.Generic.List[object]]$Findings,
        [ValidateSet('Critic','Avertizare','Informare','OK')][string]$Severity,
        [string]$Category,[string]$Title,[string]$Details,[string]$Recommendation='',[string]$ActionId=''
    )
    $Findings.Add([pscustomobject][ordered]@{
        Severitate=$Severity;Categorie=$Category;Constatare=$Title;Detalii=$Details;Recomandare=$Recommendation;ActionId=$ActionId
    })|Out-Null
}

function ConvertTo-PCMScopedSize {
    param([double]$Bytes)
    if(Get-Command Convert-PCMBytes -ErrorAction SilentlyContinue){return Convert-PCMBytes $Bytes}
    if($Bytes -ge 1TB){return '{0:N2} TB' -f ($Bytes/1TB)}
    if($Bytes -ge 1GB){return '{0:N2} GB' -f ($Bytes/1GB)}
    if($Bytes -ge 1MB){return '{0:N1} MB' -f ($Bytes/1MB)}
    return '{0:N0} B' -f $Bytes
}

function Invoke-PCMStartupAuditReport {
    [CmdletBinding()]
    param(
        [ValidateSet('Rapid','Apps','Hardware','Security','Network')][string]$Mode='Rapid',
        [Parameter(Mandatory=$true)][string]$ToolRoot,
        [ValidateSet('Full','Lite')][string]$Edition='Lite',
        $Metadata=$null,
        [switch]$OfflineMode
    )

    $started=Get-Date
    $findings=New-Object 'System.Collections.Generic.List[object]'
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $inventory=[ordered]@{}
    $profileNames=@{Rapid='Audit rapid';Apps='Aplicații și actualizări';Hardware='Hardware și sănătate';Security='Securitate și stabilitate';Network='Rețea'}
    $coverage=@{
        Rapid='Sistem, resurse, spațiu, discuri, Defender, Firewall, restart în așteptare și conectivitatea locală a PC-ului.'
        Apps='Aplicații instalate și actualizări WinGet; nu verifică sănătatea completă a PC-ului.'
        Hardware='CPU, RAM, volume, discuri fizice și baterie; nu execută benchmark sau stress test.'
        Security='Defender, Firewall, BitLocker, UAC, SMBv1 și restart în așteptare.'
        Network='Configurație, adaptoare, rute, DNS, ARP, Wi-Fi, servicii și calitate externă când modul online este permis.'
    }

    $os=$null;$computer=$null;$bios=$null;$processors=@();$memory=@();$logicalDisks=@()
    # Progress counts completed stages, not elapsed seconds.
    $stages=3+[int]($Mode -in 'Rapid','Hardware')+[int]($Mode -in 'Rapid','Security')
    $done=0
    Write-Progress -Activity $profileNames[$Mode] -Status 'Sistem și volume' -PercentComplete 0
    try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop}catch{$errors.Add("Sistem de operare: $($_.Exception.Message)")|Out-Null}
    try{$computer=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop}catch{$errors.Add("Sistem: $($_.Exception.Message)")|Out-Null}
    try{$bios=Get-CimInstance Win32_BIOS -ErrorAction Stop}catch{$errors.Add("BIOS: $($_.Exception.Message)")|Out-Null}
    if($bios){$inventory['BIOS / firmware']=@([pscustomobject]@{Serie=$bios.SerialNumber;Versiune=$bios.SMBIOSBIOSVersion})}
    try{$processors=@(Get-CimInstance Win32_Processor -ErrorAction Stop)}catch{$errors.Add("Procesor: $($_.Exception.Message)")|Out-Null}
    try{$memory=@(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop)}catch{$errors.Add("Memorie: $($_.Exception.Message)")|Out-Null}
    try{
        $logicalDisks=@(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop|ForEach-Object{
            $freePct=if([double]$_.Size -gt 0){[math]::Round(([double]$_.FreeSpace/[double]$_.Size)*100,1)}else{0}
            [pscustomobject][ordered]@{Unitate=$_.DeviceID;'Etichetă'=$_.VolumeName;'SistemFișiere'=$_.FileSystem;Capacitate=$(ConvertTo-PCMScopedSize $_.Size);Liber=$(ConvertTo-PCMScopedSize $_.FreeSpace);'Liber %'=$freePct;SizeBytes=([int64]$_.Size);FreeBytes=([int64]$_.FreeSpace)}
        })
    }catch{$errors.Add("Volume locale: $($_.Exception.Message)")|Out-Null}

    $lastBoot=if($os){[datetime]$os.LastBootUpTime}else{Get-Date}
    $uptime=[math]::Round(((Get-Date)-$lastBoot).TotalDays,1)
    $totalMemory=if($computer){[double]$computer.TotalPhysicalMemory}elseif($os){[double]$os.TotalVisibleMemorySize*1KB}else{0}
    $freeMemory=if($os){[double]$os.FreePhysicalMemory*1KB}else{0}
    $memoryUsed=if($totalMemory -gt 0){[math]::Round((1-($freeMemory/$totalMemory))*100,1)}else{0}
    $cpuLoad=if($processors.Count){[math]::Round((($processors|Measure-Object LoadPercentage -Average).Average),1)}else{0}
    $systemDrive=[string]$env:SystemDrive
    $systemDisk=@($logicalDisks|Where-Object Unitate -eq $systemDrive|Select-Object -First 1)
    $freePct=if($systemDisk.Count){[double]$systemDisk[0].'Liber %'}else{0}
    $pendingReboot=if(Get-Command Test-PCMPendingReboot -ErrorAction SilentlyContinue){Test-PCMPendingReboot}else{[pscustomobject]@{Pending=$false;Reasons=@()}}

    $inventory['Profil audit']=@([pscustomobject]@{Profil=$profileNames[$Mode];Acoperire=$coverage[$Mode];ModOffline=([bool]$OfflineMode);'Ediție'=$Edition})
    $inventory['Sistem']=@([pscustomobject][ordered]@{'Nume PC'=$env:COMPUTERNAME;'Producător'=$(if($computer){$computer.Manufacturer}else{''});Model=$(if($computer){$computer.Model}else{''});'Domeniu / grup'=$(if($computer){$computer.Domain}else{''});'Ultima pornire'=$lastBoot;'Uptime (zile)'=$uptime})
    $inventory['Windows']=@([pscustomobject][ordered]@{'Ediție'=$(if($os){$os.Caption}else{''});Versiune=$(if($os){$os.Version}else{''});Build=$(if($os){$os.BuildNumber}else{''});'Arhitectură'=$(if($os){$os.OSArchitecture}else{''})})
    $inventory['Procesoare']=@($processors|ForEach-Object{[pscustomobject]@{Nume=$_.Name;Nuclee=$_.NumberOfCores;FireLogice=$_.NumberOfLogicalProcessors;'ÎncărcareCurentă'="$($_.LoadPercentage)%"}})
    $inventory['Volume locale']=$logicalDisks

    if($uptime -ge 30){Add-PCMScopedFinding $findings Avertizare Sistem 'PC-ul nu a fost repornit de mult timp' "Uptime: $uptime zile." 'Planifică o repornire după salvarea activității utilizatorului.'}
    if($memoryUsed -ge 90){Add-PCMScopedFinding $findings Avertizare Resurse 'Utilizare RAM ridicată' "$memoryUsed% RAM utilizat la momentul auditului." 'Verifică procesele și repetă măsurarea într-un moment reprezentativ.'}
    foreach($disk in $logicalDisks){
        if([double]$disk.'Liber %' -lt 10){Add-PCMScopedFinding $findings Critic Stocare "Spațiu critic pe $($disk.Unitate)" "$($disk.Liber) liber ($($disk.'Liber %')%)." 'Eliberează controlat spațiu și verifică backup-ul.' 'ClearTemporaryFiles'}
        elseif([double]$disk.'Liber %' -lt 20){Add-PCMScopedFinding $findings Avertizare Stocare "Spațiu redus pe $($disk.Unitate)" "$($disk.Liber) liber ($($disk.'Liber %')%)." 'Analizează consumul și curăță numai datele aprobate.' 'AnalyzeStorage'}
    }

    $done++
    Write-Progress -Activity $profileNames[$Mode] -Status 'Inventar de bază finalizat' -PercentComplete ([int](100*$done/$stages))
    if($Mode -in @('Rapid','Hardware')){
        $physical=@()
        try{if(Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue){$physical=@(Get-PhysicalDisk -ErrorAction Stop|ForEach-Object{[pscustomobject]@{Nume=$_.FriendlyName;Serie=$_.SerialNumber;TipMedia=$_.MediaType;'Magistrală'=$_.BusType;Capacitate=$(ConvertTo-PCMScopedSize $_.Size);'Sănătate'=$_.HealthStatus;Stare=($_.OperationalStatus -join ', ')}})}}catch{$errors.Add("Discuri fizice: $($_.Exception.Message)")|Out-Null}
        $inventory['Discuri fizice']=$physical
        foreach($disk in $physical){if($disk.Sănătate -and $disk.Sănătate -ne 'Healthy'){Add-PCMScopedFinding $findings Critic Stocare "Disc cu stare $($disk.Sănătate)" "$($disk.Nume): $($disk.Stare)." 'Confirmă backup-ul și rulează diagnosticul SMART aprofundat.'}}
        $inventory['Memorie RAM']=@($memory|ForEach-Object{[pscustomobject]@{'Producător'=$_.Manufacturer;Capacitate=$(ConvertTo-PCMScopedSize $_.Capacity);'VitezăMHz'=$_.ConfiguredClockSpeed;Serie=$_.SerialNumber;Slot=$_.DeviceLocator}})
        $batteries=@();try{$batteries=@(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue|ForEach-Object{[pscustomobject]@{Nume=$_.Name;'Încărcare'="$($_.EstimatedChargeRemaining)%";Stare=$_.Status;TimpRămasMinute=$_.EstimatedRunTime}})}catch{}
        if($batteries.Count){$inventory['Baterie']=$batteries}
    }

    if($Mode -in 'Rapid','Hardware'){
        $done++
        Write-Progress -Activity $profileNames[$Mode] -Status 'Verificări hardware încheiate' -PercentComplete ([int](100*$done/$stages))
    }
    if($Mode -in @('Rapid','Security')){
        $defender=@()
        try{if(Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue){$mp=Get-MpComputerStatus -ErrorAction Stop;$defender=@([pscustomobject]@{AntivirusActiv=([bool]$mp.AntivirusEnabled);'ProtecțieTimpReal'=([bool]$mp.RealTimeProtectionEnabled);'SemnăturiVechi'=([bool]$mp.DefenderSignaturesOutOfDate);UltimaActualizare=$mp.AntivirusSignatureLastUpdated});if(-not $mp.AntivirusEnabled -or -not $mp.RealTimeProtectionEnabled){Add-PCMScopedFinding $findings Critic Securitate 'Microsoft Defender nu raportează protecție activă completă' "Antivirus: $($mp.AntivirusEnabled); real-time: $($mp.RealTimeProtectionEnabled)." 'Verifică separat starea antivirusului aprobat. Această citire nu evaluează alte produse antivirus.'}elseif($mp.DefenderSignaturesOutOfDate){Add-PCMScopedFinding $findings Avertizare Securitate 'Semnăturile Defender sunt vechi' "Ultima actualizare: $($mp.AntivirusSignatureLastUpdated)." 'Actualizează semnăturile când politica permite.' 'UpdateDefenderSignatures'}}}catch{$errors.Add("Defender: $($_.Exception.Message)")|Out-Null}
        $inventory['Microsoft Defender']=$defender
        $firewall=@();try{if(Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue){$firewall=@(Get-NetFirewallProfile -ErrorAction Stop|ForEach-Object{[pscustomobject]@{Profil=$_.Name;Activ=([bool]$_.Enabled);Intrare=$_.DefaultInboundAction;'Ieșire'=$_.DefaultOutboundAction}});$disabled=@($firewall|Where-Object{-not $_.Activ});if($disabled.Count){Add-PCMScopedFinding $findings Avertizare Securitate 'Un profil Firewall este dezactivat' ($disabled.Profil -join ', ') 'Verifică politica și produsul de securitate instalat.'}}}catch{$errors.Add("Firewall: $($_.Exception.Message)")|Out-Null}
        $inventory['Windows Firewall']=$firewall
        $inventory['Restart în așteptare']=@([pscustomobject]@{'ÎnAșteptare'=([bool]$pendingReboot.Pending);Motive=(@($pendingReboot.Reasons)-join ', ')})
        if($pendingReboot.Pending){Add-PCMScopedFinding $findings Avertizare Windows 'Există un restart în așteptare' (@($pendingReboot.Reasons)-join ', ') 'Planifică repornirea înaintea reparațiilor sau update-urilor importante.'}
    }

    if($Mode -in 'Rapid','Security'){
        $done++
        Write-Progress -Activity $profileNames[$Mode] -Status 'Verificări de securitate încheiate' -PercentComplete ([int](100*$done/$stages))
    }
    if($Mode -eq 'Rapid'){
        $adapters=@();$ipConfigurations=@();$connectivity=@()
        try{
            if(Get-Command Get-NetAdapter -ErrorAction SilentlyContinue){
                $adapters=@(Get-NetAdapter -ErrorAction Stop|ForEach-Object{[pscustomobject][ordered]@{Nume=$_.Name;Descriere=$_.InterfaceDescription;Stare=$_.Status;Viteză=$_.LinkSpeed;MAC=$_.MacAddress;Index=$_.ifIndex}})
                if(-not @($adapters|Where-Object Stare -eq 'Up').Count){Add-PCMScopedFinding $findings Avertizare 'Conectivitate PC' 'Niciun adaptor de rețea nu este conectat' 'Windows nu raportează niciun adaptor în starea Up.' 'Verifică legătura fizică, Wi-Fi-ul, driverul și starea adaptorului în Windows.'}
            }
        }catch{$errors.Add("Adaptoare rețea PC: $($_.Exception.Message)")|Out-Null}
        try{
            if(Get-Command Get-NetIPConfiguration -ErrorAction SilentlyContinue){
                $ipConfigurations=@(Get-NetIPConfiguration -ErrorAction Stop|Where-Object{$_.NetAdapter.Status -eq 'Up'}|ForEach-Object{
                    $ipv4=@($_.IPv4Address|ForEach-Object IPAddress);$gateway=@($_.IPv4DefaultGateway|ForEach-Object NextHop);$dns=@($_.DNSServer.ServerAddresses)
                    [pscustomobject][ordered]@{Interfață=$_.InterfaceAlias;IPv4=($ipv4 -join ', ');Gateway=($gateway -join ', ');DNS=($dns -join ', ');Profil=$_.NetProfile.Name}
                })
                foreach($config in $ipConfigurations){
                    if([string]$config.IPv4 -match '(^|,\s*)169\.254\.'){Add-PCMScopedFinding $findings Critic 'Conectivitate PC' "Adresă APIPA pe $($config.Interfață)" "IPv4: $($config.IPv4). Stația nu a primit o adresă IPv4 utilizabilă de la DHCP." 'Verifică DHCP-ul, VLAN-ul, cablul/Wi-Fi și reînnoiește lease-ul numai după confirmarea cauzei.' 'RenewDhcp'}
                    if(-not [string]$config.Gateway){Add-PCMScopedFinding $findings Avertizare 'Conectivitate PC' "Gateway implicit lipsă pe $($config.Interfață)" "IPv4: $($config.IPv4); nu a fost identificat un gateway IPv4." 'Confirmă dacă segmentul este izolat intenționat; altfel verifică DHCP sau configurația statică.'}
                    if(-not [string]$config.DNS){Add-PCMScopedFinding $findings Avertizare 'Conectivitate PC' "Server DNS lipsă pe $($config.Interfață)" 'Windows nu raportează servere DNS pentru interfața activă.' 'Verifică opțiunile DHCP sau configurația statică DNS.'}
                }
                $gateways=@($ipConfigurations|ForEach-Object{([string]$_.Gateway -split ',\s*')}|Where-Object{$_}|Select-Object -Unique)
                foreach($gateway in $gateways){
                    $reachable=$false;try{$reachable=[bool](Test-Connection -ComputerName $gateway -Count 1 -Quiet -ErrorAction Stop)}catch{}
                    $connectivity+= [pscustomobject]@{Test='Gateway local';Țintă=$gateway;Rezultat=$(if($reachable){'Răspunde'}else{'Fără răspuns ICMP'});Observație='Lipsa răspunsului poate însemna filtrare ICMP; se corelează cu configurația IP.'}
                    if(-not $reachable){Add-PCMScopedFinding $findings Avertizare 'Conectivitate PC' "Gateway-ul $gateway nu răspunde la verificarea rapidă" 'S-a trimis un singur echo ICMP fără răspuns.' 'Corelează cu accesul real la resurse, ARP și politica ICMP; nu concluziona singur că gateway-ul este oprit.'}
                }
                if(-not $OfflineMode){
                    $dnsResolved=$false;try{$dnsResolved=@(Resolve-DnsName 'www.microsoft.com' -Type A -QuickTimeout -ErrorAction Stop).Count -gt 0}catch{}
                    $connectivity+= [pscustomobject]@{Test='Rezoluție DNS externă';Țintă='www.microsoft.com';Rezultat=$(if($dnsResolved){'Reușită'}else{'Eșuată'});Observație='Test read-only; este omis complet în modul offline.'}
                    if(-not $dnsResolved){Add-PCMScopedFinding $findings Avertizare 'Conectivitate PC' 'Rezoluția DNS externă a eșuat' 'Numele www.microsoft.com nu a putut fi rezolvat în timpul auditului.' 'Verifică serverele DNS, sufixele, proxy-ul/VPN-ul și accesul către resolver.' 'FlushDns'}
                }
            }
        }catch{$errors.Add("Configurație IP PC: $($_.Exception.Message)")|Out-Null}
        $inventory['Conectivitate PC - adaptoare']=$adapters
        $inventory['Conectivitate PC - IP, gateway și DNS']=$ipConfigurations
        if($connectivity.Count){$inventory['Conectivitate PC - verificări']=$connectivity}
    }

    if($Mode -eq 'Security'){
        $canInspectWindows=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if(!$canInspectWindows){Add-PCMScopedFinding $findings 'Informare' 'Securitate' 'Verificări limitate: BitLocker și SMBv1' 'Starea acestor componente nu a fost verificată.' 'Rulează PC Toolkit FULL ca administrator pentru aceste verificări.'}
        $bitlocker=@();try{if($canInspectWindows -and (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)){$bitlocker=@(Get-BitLockerVolume -ErrorAction Stop|ForEach-Object{[pscustomobject]@{Unitate=$_.MountPoint;StareVolum=$_.VolumeStatus;'Protecție'=$_.ProtectionStatus;'Metodă'=($_.EncryptionMethod -join ', ')}})}}catch{$errors.Add("BitLocker: $($_.Exception.Message)")|Out-Null};$inventory['BitLocker']=$bitlocker
        $uac=try{[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name EnableLUA -ErrorAction Stop).EnableLUA}catch{-1};$inventory['UAC']=@([pscustomobject]@{EnableLUA=$uac;Stare=$(if($uac -eq 1){'Activ'}elseif($uac -eq 0){'Dezactivat'}else{'Indisponibil'})});if($uac -eq 0){Add-PCMScopedFinding $findings Critic Securitate 'UAC este dezactivat' 'EnableLUA=0.' 'Verifică politica înainte de reactivare; poate necesita restart.'}
        try{if($canInspectWindows -and (Get-Command Get-WindowsOptionalFeature -ErrorAction SilentlyContinue)){$smb1=Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -ErrorAction Stop;$inventory['SMBv1']=@([pscustomobject]@{Caracteristică='SMB1Protocol';Stare=$smb1.State});if($smb1.State -eq 'Enabled'){Add-PCMScopedFinding $findings Avertizare Securitate 'SMBv1 este activ' 'Protocolul vechi SMBv1 este activ în Windows.' 'Verifică dependențele înainte de dezactivare.'}}}catch{$errors.Add("SMBv1: $($_.Exception.Message)")|Out-Null}
    }

    if($Mode -eq 'Apps'){
        $installed=if(Get-Command Get-PCMInstalledSoftware -ErrorAction SilentlyContinue){@(Get-PCMInstalledSoftware)}else{@()};$inventory['Aplicații instalate']=$installed
        $winget=if($OfflineMode){[pscustomobject]@{Available=$false;Packages=@();Raw='Verificare omisă în modul offline.';ExitCode=5}}elseif(Get-Command Get-PCMWingetUpdates -ErrorAction SilentlyContinue){Get-PCMWingetUpdates}else{[pscustomobject]@{Available=$false;Packages=@();Raw='Motorul WinGet nu este disponibil.';ExitCode=4}}
        $inventory['Actualizări aplicații - WinGet']=@($winget.Packages);$inventory['WinGet - rezultat brut']=@([pscustomobject]@{Disponibil=$winget.Available;Cod=$winget.ExitCode;Rezultat=($winget.Raw -replace "`r|`n",' | ')})
        if(@($winget.Packages).Count){Add-PCMScopedFinding $findings Avertizare Aplicații "$(@($winget.Packages).Count) aplicații au versiuni noi" 'Lista WinGet a fost colectată read-only.' 'Actualizează individual numai aplicațiile aprobate.' 'ReviewAppUpdates'}elseif($OfflineMode){Add-PCMScopedFinding $findings Informare Aplicații 'WinGet a fost omis în modul offline' 'Nu a fost contactată sursa WinGet.' 'Dezactivează modul offline numai într-o rețea autorizată.'}
    }

    $networkResult=$null
    if($Mode -eq 'Network'){
        if(Get-Command Invoke-PCMDeepNetworkAudit -ErrorAction SilentlyContinue){
            $networkResult=Invoke-PCMDeepNetworkAudit -ToolRoot $ToolRoot -Profile Rapid -Scope auto -InternetTarget $(if($OfflineMode){''}else{'1.1.1.1'})
            foreach($mapping in @(@('NetworkAuditSummary','Audit rețea - rezumat'),@('NetworkAdapters','Audit rețea - adaptoare'),@('NetworkConfiguration','Audit rețea - configurație IP și DHCP'),@('NetworkDrivers','Audit rețea - drivere'),@('NetworkAdapterProperties','Audit rețea - bindings și proprietăți adaptor'),@('NetworkServices','Audit rețea - servicii'),@('NetworkProxy','Audit rețea - proxy'),@('NetworkHostsFile','Audit rețea - hosts'),@('NetworkNrpt','Audit rețea - NRPT'),@('NetworkFirewall','Audit rețea - firewall'),@('NetworkEndpoints','Audit rețea - conexiuni și porturi locale'),@('NetworkVpnNat','Audit rețea - VPN și NAT'),@('NetworkSmb','Audit rețea - SMB'),@('NetworkTcpStack','Audit rețea - stack TCP UDP'),@('NetworkPathMtu','Audit rețea - Path MTU'),@('NetworkRoutes','Audit rețea - rute IPv4 IPv6'),@('NetworkNeighbors','Audit rețea - vecini ARP'),@('NetworkNeighborChanges','Audit rețea - schimbări IP-MAC'),@('NetworkDns','Audit rețea - DNS'),@('NetworkWifi','Audit rețea - Wi-Fi'),@('NetworkEvents','Audit rețea - evenimente'),@('NetworkQuality','Audit rețea - calitate'),@('NmapHosts','Audit rețea - dispozitive'))){if($networkResult.PSObject.Properties[$mapping[0]]){$inventory[$mapping[1]]=@($networkResult.($mapping[0]))}}
            $inventory['Audit rețea - constatări']=@($networkResult.NetworkFindings)
            foreach($row in @($networkResult.NetworkFindings)){Add-PCMScopedFinding $findings ([string]$row.Severitate) ([string]$row.Categorie) ([string]$row.Constatare) ([string]$row.Detalii) ([string]$row.Recomandare) ([string]$row.ActionId)}
        }else{$errors.Add('Motorul NetworkEngine nu este disponibil.')|Out-Null}
    }

    Write-Progress -Activity $profileNames[$Mode] -Status 'Pregătirea raportului' -PercentComplete ([int](100*($stages-1)/$stages))
    Add-PCMScopedFinding $findings Informare Audit "Profil selectat: $($profileNames[$Mode])" $coverage[$Mode] 'Pentru evaluarea globală și scorul complet rulează Audit complet.'
    if($errors.Count){Add-PCMScopedFinding $findings Informare Audit 'Unele verificări nu au putut fi citite' (($errors|Select-Object -First 8)-join '; ') 'Datele disponibile rămân valide; verifică drepturile și politica sistemului.'}
    $order=@{Critic=0;Avertizare=1;Informare=2;OK=3};$sorted=@($findings|Sort-Object @{Expression={$order[$_.Severitate]}},Categorie,Constatare)
    $critical=@($sorted|Where-Object Severitate -eq Critic).Count;$warnings=@($sorted|Where-Object Severitate -eq Avertizare).Count
    $metrics=[pscustomobject][ordered]@{Critical=$critical;Warnings=$warnings;PendingUpdates=0;AppUpdates=$(if($Mode -eq 'Apps'){@($inventory['Actualizări aplicații - WinGet']).Count}else{0});CpuLoadPct=$cpuLoad;MemoryUsedPct=$memoryUsed;SystemDriveFreePct=$freePct;TempOldBytes=0;SystemErrors30Days=0;ApplicationErrors30Days=0;PendingReboot=([bool]$pendingReboot.Pending);UptimeDays=$uptime}
    $report=[pscustomobject][ordered]@{SchemaVersion='3.0';ToolVersion='8.0.0';ComputerName=$env:COMPUTERNAME;StartedAt=$started;CompletedAt=$(Get-Date);DurationSeconds=([math]::Round(((Get-Date)-$started).TotalSeconds,1));OverallStatus=$(if($critical){'Critic'}elseif($warnings){'Necesită atenție'}else{'Sănătos'});Metrics=$metrics;Findings=$sorted;Inventory=$inventory;AuditErrors=$errors.ToArray();Profile=$profileNames[$Mode];DetectedRoles=@();Intervention=$Metadata;Changes=@();PreviousReport='';ScopedAudit=$true;AuditCoverage=$coverage[$Mode];SessionActions=@();ToolEdition=$Edition}
    if($networkResult){$report|Add-Member -NotePropertyName StartupNetworkResult -NotePropertyValue $networkResult -Force}
    Write-Progress -Activity $profileNames[$Mode] -Completed
    return $report
}
