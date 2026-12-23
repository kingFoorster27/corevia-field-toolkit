#requires -Version 5.1

function Get-PCMPropertyValue {
    param($Object, [string]$Property)
    if ($null -eq $Object) { return $null }
    $item = $Object.PSObject.Properties[$Property]
    if ($item) { return $item.Value }
    return $null
}

function Convert-PCMStoredDate {
    param($Value,[datetime]$Fallback=(Get-Date))
    if($Value -is [datetime]){return [datetime]$Value}
    if($Value -and $Value.PSObject.Properties['DateTime']){$Value=$Value.DateTime}
    elseif($Value -and $Value.PSObject.Properties['value']){$Value=$Value.value}
    $parsed=[datetime]::MinValue
    if([datetime]::TryParse([string]$Value,[ref]$parsed)){return $parsed}
    return $Fallback
}

function Find-PCMPreviousReport {
    param([string]$ReportsRoot, [string]$ComputerName, [string]$ExcludePath = '')
    $folder = Join-Path $ReportsRoot $ComputerName
    if (-not (Test-Path -LiteralPath $folder)) { return $null }
    $candidate = Get-ChildItem -LiteralPath $folder -Filter 'Audit-*.json' -File -ErrorAction SilentlyContinue |
        Where-Object { -not $ExcludePath -or $_.FullName -ne $ExcludePath } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $candidate) { return $null }
    try {
        $data = Get-Content -LiteralPath $candidate.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        return [pscustomobject]@{ Path = $candidate.FullName; Report = $data }
    } catch { return $null }
}

function Add-PCMChange {
    param([System.Collections.Generic.List[object]]$List, [string]$Category, [string]$Item, $Before, $After, [string]$Impact = 'Informare')
    if ([string]$Before -eq [string]$After) { return }
    $null = $List.Add([pscustomobject][ordered]@{ Categorie = $Category; Element = $Item; Înainte = [string]$Before; Acum = [string]$After; Impact = $Impact })
}

function Get-PCMInventoryRows {
    param($Inventory,[string]$Section)
    if ($null -eq $Inventory) { return @() }
    if ($Inventory -is [System.Collections.IDictionary]) { return @($Inventory[$Section]) }
    $property=$Inventory.PSObject.Properties[$Section]
    if ($property) { return @($property.Value) }
    return @()
}

function Get-PCMRowKey {
    param($Row,[string[]]$KeyProperties)
    $parts=@()
    foreach($name in $KeyProperties){$parts += [string](Get-PCMPropertyValue $Row $name)}
    return ($parts -join '|').Trim('|')
}

function Convert-PCMRowSummary {
    param($Row,[string[]]$Properties)
    $parts=@()
    foreach($name in $Properties){$value=Get-PCMPropertyValue $Row $name;if($null -ne $value -and [string]$value){$parts += "$name=$value"}}
    return $parts -join '; '
}

function Compare-PCMInventorySection {
    param(
        [System.Collections.Generic.List[object]]$Changes,$PreviousInventory,$CurrentInventory,
        [string]$Section,[string[]]$Keys,[string[]]$Fields,[string]$Category,
        [string]$AddedImpact='Informare',[string]$RemovedImpact='Informare'
    )
    $beforeRows=@(Get-PCMInventoryRows $PreviousInventory $Section);$afterRows=@(Get-PCMInventoryRows $CurrentInventory $Section)
    $beforeMap=@{};$afterMap=@{}
    foreach($row in $beforeRows){$key=Get-PCMRowKey $row $Keys;if($key){$beforeMap[$key]=$row}}
    foreach($row in $afterRows){$key=Get-PCMRowKey $row $Keys;if($key){$afterMap[$key]=$row}}
    foreach($key in $afterMap.Keys){
        $afterSummary=Convert-PCMRowSummary $afterMap[$key] $Fields
        if(-not $beforeMap.ContainsKey($key)){Add-PCMChange $Changes $Category $key 'Absent' $afterSummary $AddedImpact;continue}
        $beforeSummary=Convert-PCMRowSummary $beforeMap[$key] $Fields
        if($beforeSummary -ne $afterSummary){Add-PCMChange $Changes $Category $key $beforeSummary $afterSummary 'Informare'}
    }
    foreach($key in $beforeMap.Keys){if(-not $afterMap.ContainsKey($key)){Add-PCMChange $Changes $Category $key (Convert-PCMRowSummary $beforeMap[$key] $Fields) 'Absent' $RemovedImpact}}
}

function Compare-PCMAuditReports {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Current, [Parameter(Mandatory = $true)]$Previous)

    $changes = New-Object 'System.Collections.Generic.List[object]'
    $metricMap = @(
        @{ Name='Critical'; Label='Constatări critice'; Inverse=$true },
        @{ Name='Warnings'; Label='Avertizări'; Inverse=$true },
        @{ Name='PendingUpdates'; Label='Actualizări Windows'; Inverse=$true },
        @{ Name='AppUpdates'; Label='Actualizări aplicații'; Inverse=$true },
        @{ Name='SystemDriveFreePct'; Label='Spațiu liber disc sistem %'; Inverse=$false },
        @{ Name='MemoryUsedPct'; Label='RAM utilizat %'; Inverse=$true },
        @{ Name='ReliabilityFailures30Days'; Label='Incidente Reliability'; Inverse=$true },
        @{ Name='UnsignedDrivers'; Label='Drivere nesemnate'; Inverse=$true },
        @{ Name='UptimeDays'; Label='Uptime zile'; Inverse=$true }
    )
    foreach ($entry in $metricMap) {
        $before = Get-PCMPropertyValue $Previous.Metrics $entry.Name
        $after = Get-PCMPropertyValue $Current.Metrics $entry.Name
        if ($null -eq $before -or $null -eq $after -or [string]$before -eq [string]$after) { continue }
        $impact = 'Informare'
        if ($before -as [double] -ne $null -and $after -as [double] -ne $null) {
            if ($entry.Inverse) { $impact = if ([double]$after -gt [double]$before) { 'Negativ' } else { 'Pozitiv' } }
            else { $impact = if ([double]$after -gt [double]$before) { 'Pozitiv' } else { 'Negativ' } }
        }
        Add-PCMChange $changes 'Metrici' $entry.Label $before $after $impact
    }

    $previousSoftware = @($Previous.Inventory.'Software instalat' | ForEach-Object { "$(Get-PCMPropertyValue $_ 'Nume')|$(Get-PCMPropertyValue $_ 'Versiune')" })
    $currentSoftware = @($Current.Inventory['Software instalat'] | ForEach-Object { "$($_.Nume)|$($_.Versiune)" })
    foreach ($added in @($currentSoftware | Where-Object { $_ -and $_ -notin $previousSoftware } | Select-Object -First 100)) { Add-PCMChange $changes 'Software' ($added -split '\|')[0] 'Absent/altă versiune' $added 'Informare' }
    foreach ($removed in @($previousSoftware | Where-Object { $_ -and $_ -notin $currentSoftware } | Select-Object -First 100)) { Add-PCMChange $changes 'Software' ($removed -split '\|')[0] $removed 'Eliminat/altă versiune' 'Informare' }

    $previousFindings = @($Previous.Findings | ForEach-Object { "$(Get-PCMPropertyValue $_ 'Severitate')|$(Get-PCMPropertyValue $_ 'Constatare')" })
    $currentFindings = @($Current.Findings | ForEach-Object { "$($_.Severitate)|$($_.Constatare)" })
    foreach ($newFinding in @($currentFindings | Where-Object { $_ -notin $previousFindings })) {
        $parts = $newFinding -split '\|', 2
        $impact = if ($parts[0] -in @('Critic','Avertizare')) { 'Negativ' } elseif ($parts[0] -eq 'OK') { 'Pozitiv' } else { 'Informare' }
        Add-PCMChange $changes 'Constatări' $parts[1] 'Nu exista' $parts[0] $impact
    }
    foreach ($resolved in @($previousFindings | Where-Object { $_ -notin $currentFindings })) {
        $parts = $resolved -split '\|', 2
        if ($parts[0] -in @('Critic','Avertizare')) { Add-PCMChange $changes 'Constatări rezolvate' $parts[1] $parts[0] 'Nu mai este detectată' 'Pozitiv' }
    }

    $sectionComparisons=@(
        @{Section='Windows';Keys=@('Ediție');Fields=@('Versiune','Build','Data instalării');Category='Windows'},
        @{Section='BIOS / firmware';Keys=@('Producător');Fields=@('Versiune','Data lansării','Serie');Category='Firmware'},
        @{Section='Discuri fizice';Keys=@('Serie','Nume');Fields=@('TipMedia','Capacitate','Sănătate','Stare');Category='Hardware'},
        @{Section='Memorie RAM';Keys=@('Serie','Slot');Fields=@('Capacitate','VitezăMHz','Producător');Category='Hardware'},
        @{Section='Rețea activă';Keys=@('MAC','Adaptor');Fields=@('AdreseIP','Gateway','DNS','DHCP');Category='Rețea'},
        @{Section='Pornire automată';Keys=@('Nume','Locație');Fields=@('Comandă','Utilizator');Category='Pornire automată'},
        @{Section='Servicii automate oprite';Keys=@('Nume');Fields=@('Stare','CodIeșire','Cont');Category='Servicii';AddedImpact='Negativ';RemovedImpact='Pozitiv'},
        @{Section='Dispozitive cu probleme';Keys=@('InstanceId','Dispozitiv');Fields=@('Stare','Clasă');Category='Hardware';AddedImpact='Negativ';RemovedImpact='Pozitiv'},
        @{Section='Scheduled Tasks cu rezultate problematice';Keys=@('Cale','Nume');Fields=@('CodRezultat','UltimaRulare');Category='Scheduled Tasks';AddedImpact='Negativ';RemovedImpact='Pozitiv'},
        @{Section='Drivere nesemnate';Keys=@('Inf','Dispozitiv');Fields=@('Driver','Versiune');Category='Drivere';AddedImpact='Negativ';RemovedImpact='Pozitiv'}
    )
    foreach($definition in $sectionComparisons){
        Compare-PCMInventorySection -Changes $changes -PreviousInventory $Previous.Inventory -CurrentInventory $Current.Inventory -Section $definition.Section -Keys $definition.Keys -Fields $definition.Fields -Category $definition.Category -AddedImpact $(if($definition.AddedImpact){$definition.AddedImpact}else{'Informare'}) -RemovedImpact $(if($definition.RemovedImpact){$definition.RemovedImpact}else{'Informare'})
    }
    return $changes.ToArray()
}

function Get-PCMMultiComputerSummary {
    param([string]$ReportsRoot)
    $rows = @()
    if (-not (Test-Path -LiteralPath $ReportsRoot)) { return @() }
    foreach ($folder in @(Get-ChildItem -LiteralPath $ReportsRoot -Directory -ErrorAction SilentlyContinue)) {
        $latest = Get-ChildItem -LiteralPath $folder.FullName -Filter 'Audit-*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if (-not $latest) { continue }
        try {
            $report = Get-Content -LiteralPath $latest.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $pdfPath=if($report.PSObject.Properties['FinalPdfPath'] -and (Test-Path -LiteralPath ([string]$report.FinalPdfPath))){[string]$report.FinalPdfPath}else{@(Get-ChildItem -LiteralPath $folder.FullName -Filter '*.pdf' -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 1|ForEach-Object FullName)[0]}
            $rows += [pscustomobject][ordered]@{
                PC = $report.ComputerName; Ediție = Get-PCMPropertyValue $report 'ToolEdition'; Profil = $report.Profile
                UltimulAudit = Convert-PCMStoredDate $report.CompletedAt $latest.LastWriteTime; Stare = $report.OverallStatus
                Critice = $report.Metrics.Critical; Avertizări = $report.Metrics.Warnings
                UpdateWindows = $report.Metrics.PendingUpdates; UpdateAplicații = Get-PCMPropertyValue $report.Metrics 'AppUpdates'
                UpdateRezumat = "$($report.Metrics.PendingUpdates) / $(Get-PCMPropertyValue $report.Metrics 'AppUpdates')"
                SpațiuLiberProcente = $report.Metrics.SystemDriveFreePct; RaportJson = $latest.FullName
                RaportPdf = $pdfPath
            }
        } catch { }
    }
    return @($rows | Sort-Object @{Expression='Critice';Descending=$true}, @{Expression='Avertizări';Descending=$true}, PC)
}
