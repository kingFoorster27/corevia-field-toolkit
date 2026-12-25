#requires -Version 5.1

function Get-PCMConfigurationPath {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    return Join-Path (Join-Path $ToolRoot 'Config') 'operator-settings.json'
}

function New-PCMDefaultOperatorSettings {
    param([string]$ToolRoot='')
    return [pscustomobject][ordered]@{
        SchemaVersion=2
        CompanyName='Corevia Tech Solutions'
        OperatorName=''
        DefaultAudit='Rapid'
        ShowStartupAudit=$true
        StartDashboard=$true
        RememberTheme=$true
        DarkTheme=$true
        ReducedMotion=$false
        CompactMode=$false
        LiveMetrics=$true
        FavoriteCommands=@()
        RecentCommands=@()
        RememberOfflineMode=$true
        OfflineMode=$false
        LastModule='PC'
        LastToolRoot=$ToolRoot
        PreviousToolRoot=''
        PortableRootChanged=$false
        CompletedFieldSessions=0
        FieldSessionIds=@()
        OperationTimeoutFactor=4.0
        EnableReadOnlyWatchdog=$true
        EnableRetry=$true
        KeepCrashLogs=$true
        UpdatedAt=Get-Date
    }
}

function Import-PCMOperatorSettings {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $defaults=New-PCMDefaultOperatorSettings -ToolRoot $ToolRoot
    $path=Get-PCMConfigurationPath $ToolRoot
    if(Test-Path -LiteralPath $path){
        try{
            $loaded=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
            foreach($property in @($defaults.PSObject.Properties)){
                $candidate=$loaded.PSObject.Properties[$property.Name]
                if($candidate -and $null -ne $candidate.Value){$defaults.($property.Name)=$candidate.Value}
            }
        }catch{
            $defaults|Add-Member -NotePropertyName LoadWarning -NotePropertyValue "Configurarea existentă nu a putut fi citită: $($_.Exception.Message)" -Force
        }
    }
    if([string]::IsNullOrWhiteSpace([string]$defaults.CompanyName)){$defaults.CompanyName='Corevia Tech Solutions'}
    if([string]$defaults.DefaultAudit -notin @('Rapid','Complet','Apps','Hardware','Security','Network','None')){$defaults.DefaultAudit='Rapid'}
    if([string]$defaults.LastModule -notin @('PC','Network')){$defaults.LastModule='PC'}
    $oldRoot=[string]$defaults.LastToolRoot
    $defaults.PreviousToolRoot=if($oldRoot -and -not $oldRoot.Equals($ToolRoot,[StringComparison]::OrdinalIgnoreCase)){$oldRoot}else{[string]$defaults.PreviousToolRoot}
    $defaults.PortableRootChanged=[bool]($oldRoot -and -not $oldRoot.Equals($ToolRoot,[StringComparison]::OrdinalIgnoreCase))
    $defaults.LastToolRoot=$ToolRoot
    $defaults.SchemaVersion=2
    return $defaults
}

function Save-PCMOperatorSettings {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)]$Settings)
    $path=Get-PCMConfigurationPath $ToolRoot
    $folder=Split-Path -Parent $path
    if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force}
    $Settings.SchemaVersion=2;$Settings.LastToolRoot=$ToolRoot;$Settings.PortableRootChanged=$false;$Settings.UpdatedAt=Get-Date
    [IO.File]::WriteAllText($path,($Settings|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($true)))
    return $path
}

function Export-PCMOperatorSettings {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)]$Settings,[Parameter(Mandatory=$true)][string]$DestinationPath)
    $Settings.UpdatedAt=Get-Date
    [IO.File]::WriteAllText($DestinationPath,($Settings|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($true)))
    return $DestinationPath
}

function Import-PCMOperatorSettingsBackup {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$SourcePath,[switch]$PreviewOnly)
    $candidate=Get-Content -LiteralPath $SourcePath -Raw -Encoding UTF8|ConvertFrom-Json
    if(-not $candidate.PSObject.Properties['SchemaVersion']){throw 'Fișierul nu este o configurare Corevia validă.'}
    if($PreviewOnly){
        $draft=New-PCMDefaultOperatorSettings -ToolRoot $ToolRoot
        foreach($key in @($draft.PSObject.Properties.Name)){
            if($null -ne $candidate.$key){$draft.$key=$candidate.$key}
        }
        return $draft
    }
    $target=Get-PCMConfigurationPath $ToolRoot;$folder=Split-Path -Parent $target
    if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force}
    Copy-Item -LiteralPath $SourcePath -Destination $target -Force
    return Import-PCMOperatorSettings -ToolRoot $ToolRoot
}

function Get-PCMOperatorIdentity {
    param([Parameter(Mandatory=$true)]$Settings)
    $company=([string]$Settings.CompanyName).Trim();$operator=([string]$Settings.OperatorName).Trim()
    if([string]::IsNullOrWhiteSpace($company)){$company='Corevia Tech Solutions'}
    $displayName=if([string]::IsNullOrWhiteSpace($operator) -or $operator.Equals($company,[StringComparison]::OrdinalIgnoreCase)){$company}else{"$company - $operator"}
    return [pscustomobject][ordered]@{
        CompanyName=$company
        OperatorName=$operator
        DisplayName=$displayName
        ProductName='Corevia PC Toolkit'
    }
}

function Get-PCMInterventionPresets {
    return @(
        [pscustomobject]@{Id='DailyTriage';Nume='Triere zilnică PC';Module='PC';AuditMode='Rapid';Offline=$false;Destination='Rezumat';Descriere='Audit rapid și acces la triere, fără operații automate.'},
        [pscustomobject]@{Id='MonthlyFull';Nume='Mentenanță lunară completă';Module='PC';AuditMode='Complet';Offline=$false;Destination='Mentenanță ghidată';Descriere='Audit complet pentru baseline, acțiuni controlate și raport final.'},
        [pscustomobject]@{Id='AppsOnly';Nume='Aplicații și update-uri';Module='PC';AuditMode='Apps';Offline=$false;Destination='Aplicații';Descriere='Inventar software și actualizări WinGet.'},
        [pscustomobject]@{Id='NoAdminPc';Nume='PC fără administrator';Module='PC';AuditMode='Rapid';Offline=$false;Destination='Diagnostic zilnic';Descriere='Verificări LITE și monitorizare fără elevare.'},
        [pscustomobject]@{Id='NetworkIncident';Nume='Incident de rețea';Module='Network';AuditMode='Network';Offline=$false;Destination='Rețea';Descriere='Audit rețea urmat de triere și monitorizare.'},
        [pscustomobject]@{Id='OfflineSite';Nume='Intervenție complet offline';Module='PC';AuditMode='Rapid';Offline=$true;Destination='Rezumat';Descriere='Audit local fără WinGet, descărcări sau ținte externe.'},
        [pscustomobject]@{Id='ToolsOnly';Nume='Doar utilitare';Module='PC';AuditMode='None';Offline=$false;Destination='Utilitare';Descriere='Intrare directă în catalog, fără audit.'},
        [pscustomobject]@{Id='SwitchReadOnly';Nume='Switch Inspector read-only';Module='Network';AuditMode='None';Offline=$true;Destination='Switch Inspector';Descriere='Intrare directă în inspecția SSH autorizată.'}
    )
}

function Register-PCMFieldSession {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)]$Settings,[Parameter(Mandatory=$true)][string]$SessionId)
    $ids=New-Object 'System.Collections.Generic.List[string]'
    foreach($id in @($Settings.FieldSessionIds)){if($id -and -not $ids.Contains([string]$id)){$ids.Add([string]$id)|Out-Null}}
    if(-not $ids.Contains($SessionId)){$ids.Add($SessionId)|Out-Null}
    while($ids.Count -gt 500){$ids.RemoveAt(0)}
    $Settings.FieldSessionIds=$ids.ToArray();$Settings.CompletedFieldSessions=$ids.Count
    $null=Save-PCMOperatorSettings -ToolRoot $ToolRoot -Settings $Settings
    return $Settings.CompletedFieldSessions
}
