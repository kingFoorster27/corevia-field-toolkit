#requires -Version 5.1

function Write-PCMCrashLog {
    param([Parameter(Mandatory=$true)][string]$LogsRoot,[Parameter(Mandatory=$true)]$ErrorRecord,[string]$Stage='General',$OperatorIdentity=$null,[string]$Version='')
    if($script:Settings -and $script:Settings.KeepCrashLogs -eq $false){return ''}
    try{
    $ErrorActionPreference='Stop'
    if(-not(Test-Path -LiteralPath $LogsRoot)){$null=New-Item -ItemType Directory -Path $LogsRoot -Force}
    $identity=if($OperatorIdentity){[string]$OperatorIdentity.DisplayName}else{'Corevia Tech Solutions'}
    $path=Join-Path $LogsRoot ("Crash-{0}-{1}.log" -f $Stage,(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $exception=if($ErrorRecord -is [Management.Automation.ErrorRecord]){$ErrorRecord.Exception}elseif($ErrorRecord -is [Exception]){$ErrorRecord}else{$null};$details=if($exception){$exception.ToString()}else{$ErrorRecord|Out-String};$invocation=if($ErrorRecord -is [Management.Automation.ErrorRecord] -and $ErrorRecord.InvocationInfo){$ErrorRecord.InvocationInfo.PositionMessage}else{''}
    $lines=@('COREVIA TECH SOLUTIONS // INCIDENT LOG',"Operator: $identity","Produs: Corevia PC Toolkit $Version","Etapă: $Stage","Data: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff')","PC: $env:COMPUTERNAME","PowerShell: $($PSVersionTable.PSVersion)",'',"TIP: $(if($exception){$exception.GetType().FullName}else{$ErrorRecord.GetType().FullName})",$invocation,$details)
    if($ErrorRecord -is [Management.Automation.ErrorRecord] -and $ErrorRecord.ScriptStackTrace){$lines+=@('','STIVĂ POWERSHELL:',$ErrorRecord.ScriptStackTrace)}
    $lines+="Ediție: $script:Edition / Modul: $script:ActiveModule / Operație: $($script:WorkerContext.Mode)"
    $lines+="Durată sesiune: $([int]([datetime]::Now-[Diagnostics.Process]::GetCurrentProcess().StartTime).TotalSeconds) secunde"
    $body=($lines -join [Environment]::NewLine) -replace '(?i)(password|community|parolă|token)\s*[:=]\s*[^\r\n]+','$1: [redactat]'
    [IO.File]::WriteAllText($path,$body,(New-Object Text.UTF8Encoding($true)))
    return $path
    }catch{Write-Warning 'Jurnalul incidentului nu a putut fi scris.';return ''}
}

function Get-PCMWorkerTimeoutSeconds {
    param($Context,$Settings)
    if(-not $Context -or -not $Settings.EnableReadOnlyWatchdog){return 0}
    if($Context.PSObject.Properties['HardTimeoutSeconds']){return [int]$Context.HardTimeoutSeconds}
    $readOnlyModes=@('Audit','Diagnostic','Security','Network','Triage','Hardening','Switch')
    if([string]$Context.Mode -notin $readOnlyModes -or [string]$Context.Risk -ne 'Verde'){return 0}
    $expected=if($Context.PSObject.Properties['ExpectedSeconds']){[double]$Context.ExpectedSeconds}else{120}
    $factor=[math]::Max(2,[double]$Settings.OperationTimeoutFactor)
    return [int][math]::Max(180,[math]::Ceiling($expected*$factor+60))
}

function Test-PCMPortableLayout {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    $checks=New-Object 'System.Collections.Generic.List[object]'
    foreach($relative in @('MaintenanceTool.ps1','Core','Integrations','Scripts','Tests','logoalbmic.png')){
        $path=Join-Path $ToolRoot $relative;$exists=Test-Path -LiteralPath $path
        $checks.Add([pscustomobject]@{Verificare="Cale $relative";Stare=if($exists){'OK'}else{'Lipsește'};Detalii=$path;Blochează=(-not $exists -and $relative -in @('MaintenanceTool.ps1','Core'))})|Out-Null
    }
    $absoluteRefs=@()
    foreach($file in @(Get-ChildItem -LiteralPath (Join-Path $ToolRoot 'Core') -File -Filter '*.ps1' -ErrorAction SilentlyContinue)){
        $matches=[regex]::Matches((Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8),'(?i)(?<![A-Z0-9_])[A-Z]:\\(?!Windows\\|Program Files)')
        if($matches.Count){$absoluteRefs+=$file.Name}
    }
    $checks.Add([pscustomobject]@{Verificare='Referințe absolute în motoare';Stare=if($absoluteRefs.Count){'Atenție'}else{'OK'};Detalii=if($absoluteRefs.Count){$absoluteRefs -join ', '}else{'Căile operaționale sunt relative la ToolRoot.'};Blochează=$false})|Out-Null
    return $checks.ToArray()
}

function Get-PCMReleaseReadiness {
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[string]$Version,$Settings,$IntegrityStatus,$SignatureStatus,[double]$StartupMs=0,[object[]]$UtilityContracts=@())
    $checks=New-Object 'System.Collections.Generic.List[object]'
    $add={param($name,$ok,$detail,$blocking=$false)$checks.Add([pscustomobject]@{Verificare=$name;Stare=if($ok){'OK'}elseif($blocking){'Blocat'}else{'Atenție'};Detalii=$detail;Blochează=([bool]$blocking -and -not [bool]$ok)})|Out-Null}
    & $add 'Versiune produs' ($Version -match '^(?:[3-9]|\d{2,})\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$') "v$Version" $true
    & $add 'Integritate manifest' ([bool]$IntegrityStatus.Valid) ([string]$IntegrityStatus.Details) $true
    & $add 'Pornire interfață sub 5 secunde' ($StartupMs -le 0 -or $StartupMs -lt 5000) $(if($StartupMs -gt 0){"$StartupMs ms"}else{'Se măsoară la smoke test.'}) $false
    $invalid=@($UtilityContracts|Where-Object{-not $_.Valid})
    & $add 'Contracte utilitare' ($UtilityContracts.Count -ge 29 -and $UtilityContracts.Count -eq @(Get-PCMUtilityCatalog $ToolRoot).Count -and $invalid.Count -eq 0) "$($UtilityContracts.Count) verificate; $($invalid.Count) invalide" $true
    & $add 'Semnături Authenticode' ($SignatureStatus.Invalid -eq 0 -and $SignatureStatus.Valid -gt 0) ([string]$SignatureStatus.Summary) $false
    foreach($name in @('Corevia PC Toolkit FULL.exe','Corevia PC Toolkit LITE.exe')){& $add "Launcher $name" (Test-Path -LiteralPath (Join-Path $ToolRoot $name)) $(Join-Path $ToolRoot $name) $false}
    $sessions=if($Settings){[int]$Settings.CompletedFieldSessions}else{0}
    & $add 'Validare în teren' ($sessions -ge 30) "$sessions / 30 sesiuni exportate distinct" $false
    foreach($row in @(Test-PCMPortableLayout -ToolRoot $ToolRoot)){$checks.Add($row)|Out-Null}
    $blocked=@($checks|Where-Object Blochează).Count;$attention=@($checks|Where-Object Stare -eq 'Atenție').Count
    return [pscustomobject]@{Status=if($blocked){'Blocat'}elseif($attention){'Pregătit tehnic / validare recomandată'}else{'Pregătit'};Blocked=$blocked;Warnings=$attention;Checks=$checks.ToArray();Version=$Version;GeneratedAt=Get-Date}
}
