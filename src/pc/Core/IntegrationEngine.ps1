#requires -Version 5.1

function Initialize-PCMIntegrationFolders {
    param([string]$ToolRoot)
    $root = Join-Path $ToolRoot 'Integrations'
    $sysinternals = Join-Path $root 'Sysinternals'
    $hwinfo = Join-Path $root 'HWiNFO'
    $securityToolkit = Join-Path $root 'SecurityComplianceToolkit'
    foreach ($folder in @($root, $sysinternals, $hwinfo, $securityToolkit)) { if (-not (Test-Path -LiteralPath $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force } }
    return [pscustomobject]@{ Root = $root; Sysinternals = $sysinternals; HWiNFO = $hwinfo; SecurityToolkit = $securityToolkit }
}

function Find-PCMIntegrationExecutable {
    param([string]$Folder, [string[]]$Names)
    foreach ($name in $Names) {
        $candidate = Join-Path $Folder $name
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Get-PCMIntegrationStatus {
    param([string]$ToolRoot)
    $folders = Initialize-PCMIntegrationFolders $ToolRoot
    return [pscustomobject][ordered]@{
        Folders = $folders
        Autoruns = Find-PCMIntegrationExecutable $folders.Sysinternals @('autorunsc64.exe','autorunsc.exe')
        Sigcheck = Find-PCMIntegrationExecutable $folders.Sysinternals @('sigcheck64.exe','sigcheck.exe')
        TCPView = Find-PCMIntegrationExecutable $folders.Sysinternals @('Tcpview64.exe','Tcpview.exe')
        RAMMap = Find-PCMIntegrationExecutable $folders.Sysinternals @('RAMMap64.exe','RAMMap.exe')
        BlueScreen = Find-PCMIntegrationExecutable $folders.Sysinternals @('BlueScreen.exe','BlueScreen64.exe')
        HWiNFO = Find-PCMIntegrationExecutable $folders.HWiNFO @('HWiNFO64.exe','HWiNFO.exe')
        PolicyAnalyzer = Find-PCMIntegrationExecutable $folders.SecurityToolkit @('PolicyAnalyzer.exe')
        LGPO = Find-PCMIntegrationExecutable $folders.SecurityToolkit @('LGPO.exe')
    }
}

function Invoke-PCMIntegrationProcess {
    param([string]$FilePath, [string[]]$Arguments, [int]$TimeoutSeconds = 300)
    $out = Join-Path $env:TEMP ("PCM-Integration-{0}.out" -f [guid]::NewGuid().ToString('N'))
    $err = Join-Path $env:TEMP ("PCM-Integration-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try {
        $p = Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err
        $processHandle = $p.Handle
        if (-not $p.WaitForExit($TimeoutSeconds * 1000)) { try { $p.Kill() } catch { }; return [pscustomobject]@{ ExitCode = 1460; Output = 'Operația a depășit timpul permis.' } }
        $text = if (Test-Path $out) { Get-Content $out -Raw -ErrorAction SilentlyContinue } else { '' }
        $errorText = if (Test-Path $err) { Get-Content $err -Raw -ErrorAction SilentlyContinue } else { '' }
        return [pscustomobject]@{ ExitCode = $p.ExitCode; Output = (($text,$errorText | Where-Object { $_ }) -join [Environment]::NewLine).Trim() }
    } finally { Remove-Item -LiteralPath $out,$err -Force -ErrorAction SilentlyContinue }
}

function Invoke-PCMSysinternalsAudit {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][ValidateSet('Autoruns','Sigcheck')][string]$Mode, [Parameter(Mandatory = $true)][string]$ToolRoot, [string]$ReportsRoot='', [switch]$Persist)
    $status = Get-PCMIntegrationStatus $ToolRoot
    $executable = $status.$Mode
    if (-not $executable) { return [pscustomobject]@{ Success=$false;Summary="$Mode nu este disponibil în folderul Integrations.";Details="Copiază executabilul oficial în $($status.Folders.Sysinternals).";ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date } }
    $arguments = if ($Mode -eq 'Autoruns') { @('-accepteula','-a','*','-c','-h','-s','-nobanner') } else { @('-accepteula','-nobanner','-u','-e',(Join-Path $env:windir 'System32')) }
    $result = Invoke-PCMIntegrationProcess -FilePath $executable -Arguments $arguments -TimeoutSeconds 600
    $path=''
    if($Persist){
        if(-not $ReportsRoot){throw 'ReportsRoot este necesar când se solicită salvarea rezultatului Sysinternals.'}
        $folder = Join-Path $ReportsRoot $env:COMPUTERNAME
        if (-not (Test-Path $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
        $path = Join-Path $folder ("{0}-{1}-{2}.txt" -f $Mode,$env:COMPUTERNAME,(Get-Date -Format 'yyyyMMdd-HHmmss'))
        [IO.File]::WriteAllText($path,$result.Output,(New-Object Text.UTF8Encoding($true)))
    }
    $details=if($Persist){"Rezultatul a fost salvat în $path."}else{"Rezultatul nu a fost salvat automat.`r`n`r`n$($result.Output)"}
    $details+="`r`nScanarea nu a folosit VirusTotal și nu a modificat setările Windows."
    return [pscustomobject]@{ Success=($result.ExitCode -eq 0);Summary="$Mode s-a încheiat cu codul $($result.ExitCode).";Details=$details;ExitCode=$result.ExitCode;RebootRecommended=$false;CompletedAt=Get-Date;ReportPath=$path }
}

function Import-PCMHWiNFOCsv {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path, [string]$ReportsRoot='', [switch]$Persist)
    if (-not (Test-Path -LiteralPath $Path)) { throw 'Fișierul HWiNFO nu există.' }
    $data = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
    if ($data.Count -eq 0) { throw 'Fișierul CSV nu conține eșantioane.' }
    $last = $data[-1]
    $sensorRows = @()
    foreach ($property in $last.PSObject.Properties) {
        if ($property.Name -match '(?i)temp|temperature|thermal|fan|rpm|power|clock|usage|wear|health') {
            $sensorRows += [pscustomobject]@{ Senzor = $property.Name; UltimaValoare = $property.Value }
        }
    }
    $jsonPath=''
    $payload = [pscustomobject]@{ ComputerName=$env:COMPUTERNAME;ImportedAt=Get-Date;Source=$Path;Samples=$data.Count;Sensors=$sensorRows }
    if($Persist){
        if(-not $ReportsRoot){throw 'ReportsRoot este necesar când se solicită salvarea importului HWiNFO.'}
        $folder = Join-Path $ReportsRoot $env:COMPUTERNAME
        if (-not (Test-Path $folder)) { $null = New-Item -ItemType Directory -Path $folder -Force }
        $jsonPath = Join-Path $folder ("HWiNFO-Summary-{0}-{1}.json" -f $env:COMPUTERNAME,(Get-Date -Format 'yyyyMMdd-HHmmss'))
        [IO.File]::WriteAllText($jsonPath,($payload|ConvertTo-Json -Depth 5),(New-Object Text.UTF8Encoding($true)))
    }
    $detail="$($sensorRows.Count) coloane relevante identificate. Rezultatul rămâne în memorie și va intra în raport numai dacă îl salvezi."
    if($Persist){$detail="Rezumat salvat: $jsonPath"}
    return [pscustomobject]@{ Success=$true;Summary="Au fost importate $($data.Count) eșantioane HWiNFO.";Details=$detail;ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;Sensors=$sensorRows;ReportPath=$jsonPath }
}
