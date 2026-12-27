#requires -Version 5.1

function Test-PCMToolIntegrity {
    param([string]$ToolRoot)
    $manifestPath = Join-Path $ToolRoot 'manifest.sha256'
    if (-not (Test-Path -LiteralPath $manifestPath)) { return [pscustomobject]@{ Status='Neinițializat';Valid=$false;Details='Manifestul SHA-256 lipsește.';Checked=0;Failed=@() } }
    $failed = New-Object 'System.Collections.Generic.List[string]'
    $checked = 0
    foreach ($line in Get-Content -LiteralPath $manifestPath -Encoding UTF8) {
        if ($line -notmatch '^([A-Fa-f0-9]{64})\s+(.+)$') { $failed.Add('Invalid SHA-256 entry');continue }
        $expected = $matches[1].ToUpperInvariant(); $relative = $matches[2]
        $base=[IO.Path]::GetFullPath($ToolRoot).TrimEnd('\')+'\'
        if([IO.Path]::IsPathRooted($relative) -or $relative.Contains(':')){$failed.Add('Invalid path');continue}
        $path = [IO.Path]::GetFullPath((Join-Path $ToolRoot $relative))
        if(!$path.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)){$failed.Add('Invalid path');continue}
        $checked++
        if (-not (Test-Path -LiteralPath $path)) { $null=$failed.Add("Lipsește: $relative");continue }
        $actual=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        if ($actual -ne $expected) { $null=$failed.Add("Modificat: $relative") }
    }
    if(!$checked){$failed.Add('Empty manifest')}
    return [pscustomobject]@{ Status=if($failed.Count -eq 0){'Valid'}else{'Diferențe detectate'};Valid=($failed.Count -eq 0);Details=if($failed.Count){$failed -join '; '}else{"$checked fișiere verificate."};Checked=$checked;Failed=$failed.ToArray() }
}

function Get-PCMToolSignatureStatus {
    param([string]$ToolRoot)
    $rows=@()
    foreach($file in @(Get-ChildItem -LiteralPath $ToolRoot -Recurse -File -Filter '*.ps1' -ErrorAction SilentlyContinue|Where-Object{$_.FullName -notmatch '[\\/](Reports|Logs|tmp|output|SuiteData)[\\/]'})){
        $signature=Get-AuthenticodeSignature -LiteralPath $file.FullName
        $rows+=[pscustomobject]@{Fișier=$file.FullName.Substring($ToolRoot.Length).TrimStart('\');Stare=[string]$signature.Status;Semnatar=if($signature.SignerCertificate){$signature.SignerCertificate.Subject}else{''}}
    }
    $valid=@($rows|Where-Object Stare -eq 'Valid').Count
    $unsigned=@($rows|Where-Object Stare -eq 'NotSigned').Count
    $invalid=@($rows|Where-Object Stare -notin @('Valid','NotSigned')).Count
    return [pscustomobject]@{Valid=$valid;Unsigned=$unsigned;Invalid=$invalid;Total=$rows.Count;Rows=$rows;Summary="$valid valide, $unsigned nesemnate, $invalid invalide din $($rows.Count) scripturi"}
}
