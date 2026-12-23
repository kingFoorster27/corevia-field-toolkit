#requires -Version 5.1

function Get-PCMUtilityIntegrityState {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    . (Join-Path $ToolRoot 'Core\UtilityManager.ps1')
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($utility in @(Get-PCMUtilityStatus $ToolRoot|Where-Object{$_.Executabil -and $_.Tip -notin @('Builtin','BuiltinUri')})){
        $metadataPath=Join-Path $utility.Definition.Folder 'pcm-installation.json';$expected='';$installed='';$downloaded='';$metadata=$null
        if(Test-Path -LiteralPath $metadataPath){try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json;$expected=[string]$metadata.ExecutableSHA256;$downloaded=[string]$metadata.SHA256;$installed=[string]$metadata.Version}catch{}}
        $actual='';try{$actual=(Get-FileHash -LiteralPath $utility.Executabil -Algorithm SHA256 -ErrorAction Stop).Hash}catch{}
        $state=if(-not $metadata){'Fără metadate'}elseif(-not $expected){'Baseline lipsă'}elseif($actual -eq $expected){'Valid'}else{'Modificat'}
        $rows.Add([pscustomobject][ordered]@{Id=$utility.Id;Utilitar=$utility.Nume;Stare=$state;Versiune=$installed;Executabil=$utility.Executabil;SHA256Așteptat=$expected;SHA256Actual=$actual;SHA256Pachet=$downloaded;Metadate=$metadataPath})|Out-Null
    }
    return $rows.ToArray()
}

function Set-PCMUtilityIntegrityBaselines {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    . (Join-Path $ToolRoot 'Core\UtilityManager.ps1')
    $updated=0;$skipped=0
    foreach($utility in @(Get-PCMUtilityStatus $ToolRoot|Where-Object{$_.Executabil -and $_.Tip -notin @('Builtin','BuiltinUri')})){
        $metadataPath=Join-Path $utility.Definition.Folder 'pcm-installation.json';if(-not(Test-Path -LiteralPath $metadataPath)){$skipped++;continue}
        try{$metadata=Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json;$hash=(Get-FileHash -LiteralPath $utility.Executabil -Algorithm SHA256).Hash;$metadata|Add-Member -NotePropertyName ExecutableSHA256 -NotePropertyValue $hash -Force;$metadata|Add-Member -NotePropertyName BaselineUpdatedAt -NotePropertyValue (Get-Date) -Force;[IO.File]::WriteAllText($metadataPath,($metadata|ConvertTo-Json -Depth 6),(New-Object Text.UTF8Encoding($true)));$updated++}catch{$skipped++}
    }
    return [pscustomobject]@{Success=($updated -gt 0);Summary="$updated baseline-uri de integritate au fost actualizate.";Details="Actualizate: $updated; omise: $skipped. Baseline-ul validează executabilul extras, separat de hash-ul pachetului descărcat.";ExitCode=if($updated){0}else{1};RebootRecommended=$false;CompletedAt=Get-Date;Updated=$updated;Skipped=$skipped}
}

function Test-PCMUtilityUpdates {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[switch]$OfflineMode)
    if($OfflineMode){return [pscustomobject]@{Success=$false;Summary='Verificarea update-urilor este dezactivată în modul offline.';Details='Dezactivează modul offline numai când ai o conexiune autorizată.';ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date;UpdateRows=@()}}
    . (Join-Path $ToolRoot 'Core\UtilityManager.ps1')
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($utility in @(Get-PCMUtilityCatalog $ToolRoot|Where-Object{$_.Kind -in @('GitHubZip','GitHubExe','OfficialZip','OfficialExe','SourceForgeZip','WebPageZip','BootableExe','PortablePackage','AssistedInstaller','GitHubInstallerExtract')})){
        $metadataPath=Join-Path $utility.Folder 'pcm-installation.json';$installed='';if(Test-Path -LiteralPath $metadataPath){try{$installed=[string](Get-Content -LiteralPath $metadataPath -Raw -Encoding UTF8|ConvertFrom-Json).Version}catch{}}
        try{$latest=Resolve-PCMUtilityDownload $utility;$genericChannel=($installed -in @('direct','curent') -and [string]$latest.Version -in @('direct','curent'));$state=if(-not $installed){'Neinstalat'}elseif($genericChannel){'La zi (canal direct)'}elseif($installed.TrimStart('v') -eq ([string]$latest.Version).TrimStart('v')){'La zi'}else{'Actualizare posibilă'};$rows.Add([pscustomobject]@{Id=$utility.Id;Utilitar=$utility.Name;Instalat=$installed;Disponibil=$latest.Version;Stare=$state;Sursă=$latest.Url})|Out-Null}
        catch{$rows.Add([pscustomobject]@{Id=$utility.Id;Utilitar=$utility.Name;Instalat=$installed;Disponibil='Necunoscut';Stare='Verificare eșuată';Sursă=$_.Exception.Message})|Out-Null}
    }
    $updates=@($rows|Where-Object Stare -eq 'Actualizare posibilă')
    return [pscustomobject]@{Success=$true;Summary="$($updates.Count) actualizări posibile din $($rows.Count) componente verificate.";Details=@($rows|ForEach-Object{"$($_.Utilitar): $($_.Instalat) -> $($_.Disponibil) [$($_.Stare)]"}) -join "`r`n";ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date;UpdateRows=$rows.ToArray()}
}

function Repair-PCMUtilityIntegration {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[Parameter(Mandatory=$true)][string]$UtilityId,[switch]$OfflineMode)
    if($OfflineMode){return [pscustomobject]@{Success=$false;Summary='Repararea prin descărcare este blocată în modul offline.';Details='Fișierele locale nu au fost modificate.';ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date;UtilityId=$UtilityId}}
    . (Join-Path $ToolRoot 'Core\UtilityManager.ps1')
    $result=Install-PCMUtility -ToolRoot $ToolRoot -UtilityId $UtilityId
    if($result.Success){$null=Set-PCMUtilityIntegrityBaselines -ToolRoot $ToolRoot}
    return $result
}

function Get-PCMHardeningSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ToolRoot,[switch]$OfflineMode,[object[]]$VerifiedUtilities)
    . (Join-Path $ToolRoot 'Core\SessionEngine.ps1')
    $tool=Test-PCMToolIntegrity $ToolRoot;$signatures=Get-PCMToolSignatureStatus $ToolRoot
    $utilities=@(if($PSBoundParameters.ContainsKey('VerifiedUtilities')){$VerifiedUtilities}else{Get-PCMUtilityIntegrityState $ToolRoot})
    $modified=@($utilities|Where-Object Stare -eq 'Modificat').Count;$missing=@($utilities|Where-Object Stare -in @('Fără metadate','Baseline lipsă')).Count
    return [pscustomobject][ordered]@{IntegritateAplicație=$tool.Status;DetaliiIntegritate=$tool.Details;SemnăturiScripturi=$signatures.Summary;UtilitareVerificate=$utilities.Count;UtilitareModificate=$modified;BaselineLipsă=$missing;ModOffline=[bool]$OfflineMode;Evaluare=if($tool.Status -eq 'Valid' -and $modified -eq 0){'Pregătit'}else{'Necesită atenție'}}
}
