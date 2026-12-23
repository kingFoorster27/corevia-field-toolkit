#requires -Version 5.1

function Get-PCMRedactionProfiles {
    return @(
        [pscustomobject]@{Id='None';Nume='Fără anonimizare';Descriere='Exportul păstrează toate datele tehnice.';Serial=$false;User=$false;Network=$false;Host=$false;Strict=$false},
        [pscustomobject]@{Id='Standard';Nume='Standard';Descriere='Ascunde serii, UUID-uri, utilizatori, e-mailuri și căi de profil; păstrează IP/MAC pentru depanare.';Serial=$true;User=$true;Network=$false;Host=$false;Strict=$false},
        [pscustomobject]@{Id='NetworkSafe';Nume='Rețea anonimizată';Descriere='Standard plus IP-uri, MAC-uri, hostname-uri și nume de dispozitive.';Serial=$true;User=$true;Network=$true;Host=$true;Strict=$false},
        [pscustomobject]@{Id='Strict';Nume='Strict';Descriere='Anonimizare maximă a identificatorilor dispozitivului și rețelei; păstrează identitatea operatorului Corevia.';Serial=$true;User=$true;Network=$true;Host=$true;Strict=$true}
    )
}

function Copy-PCMObjectGraph {
    param($Value)
    if($null -eq $Value -or $Value -is [string] -or $Value -is [ValueType]){return $Value}
    if($Value -is [Collections.IDictionary]){$copy=[ordered]@{};foreach($key in $Value.Keys){$copy[$key]=Copy-PCMObjectGraph $Value[$key]};return $copy}
    if($Value -is [Collections.IEnumerable]){return @($Value|ForEach-Object{Copy-PCMObjectGraph $_})}
    $properties=[ordered]@{};foreach($property in @($Value.PSObject.Properties|Where-Object MemberType -in @('NoteProperty','Property','AliasProperty'))){try{$properties[$property.Name]=Copy-PCMObjectGraph $property.Value}catch{}};return [pscustomobject]$properties
}

function Get-PCMRedactionToken {
    param([string]$Prefix,[string]$Value,[string]$Salt,[hashtable]$Map)
    $key="$Prefix|$Value";if($Map.ContainsKey($key)){return $Map[$key]};$sha=[Security.Cryptography.SHA256]::Create();try{$hash=$sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$Salt|$key"));$token="$Prefix-$(($hash[0..3]|ForEach-Object{$_.ToString('X2')})-join '')";$Map[$key]=$token;return $token}finally{$sha.Dispose()}
}

function Protect-PCMRedactedString {
    param([string]$Value,[string]$PropertyName,$Profile,[string]$Salt,[hashtable]$Map)
    if([string]::IsNullOrEmpty($Value)){return $Value};$name=$PropertyName.ToLowerInvariant();$result=$Value
    if($Profile.Serial -and $name -match 'serie|serial|uuid|asset.?tag|product.?id|machine.?id'){$result=Get-PCMRedactionToken 'SER' $Value $Salt $Map}
    if($Profile.User){$result=[regex]::Replace($result,'(?i)([A-Z]:\\Users\\)([^\\\s]+)',{param($m)$m.Groups[1].Value+(Get-PCMRedactionToken 'USER' $m.Groups[2].Value $Salt $Map)});$result=[regex]::Replace($result,'(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b',{param($m)(Get-PCMRedactionToken 'MAIL' $m.Value $Salt $Map)+'@redacted.local'});if($name -match 'utilizator|username|user(name)?|account|cont' -and $result -eq $Value){$result=Get-PCMRedactionToken 'USER' $Value $Salt $Map}}
    if($Profile.Network){$result=[regex]::Replace($result,'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])',{param($m)Get-PCMRedactionToken 'IP' $m.Value $Salt $Map});$result=[regex]::Replace($result,'(?i)(?<![0-9A-F])(?:[0-9A-F]{2}[:-]){5}[0-9A-F]{2}(?![0-9A-F])',{param($m)Get-PCMRedactionToken 'MAC' $m.Value.ToUpperInvariant() $Salt $Map})}
    if($Profile.Host){foreach($entry in @($Map.GetEnumerator()|Where-Object{[string]$_.Key -like 'HOST|*'})){$raw=[string]$entry.Key.Substring(5);if($raw){$result=[regex]::Replace($result,[regex]::Escape($raw),[string]$entry.Value,[Text.RegularExpressions.RegexOptions]::IgnoreCase)}};if(($name -match 'computer|hostname|host|nume.?pc|dispozitiv|device|țintă|target' -or $name -eq 'pc') -and $result -eq $Value){$result=Get-PCMRedactionToken 'HOST' $Value $Salt $Map}}
    if($Profile.Strict){if($name -match 'domain|domeniu|tenant|ssid|locație|location'){$result=Get-PCMRedactionToken 'ORG' $Value $Salt $Map};$result=[regex]::Replace($result,'(?i)\\\\[A-Z0-9._-]+\\',{param($m)'\\'+(Get-PCMRedactionToken 'HOST' $m.Value.Trim('\') $Salt $Map)+'\'})}
    return $result
}

function Protect-PCMObjectForExport {
    param($Value,[string]$PropertyName,$Profile,[string]$Salt,[hashtable]$Map,[switch]$OperatorIdentity)
    if($null -eq $Value){return $null};if($Value -is [string]){if($OperatorIdentity){return $Value};return Protect-PCMRedactedString $Value $PropertyName $Profile $Salt $Map};if($Value -is [ValueType]){return $Value}
    if($Value -is [Collections.IDictionary]){$copy=[ordered]@{};foreach($key in $Value.Keys){$isOperator=$OperatorIdentity -or ([string]$key -eq 'Identitate operator');$copy[$key]=Protect-PCMObjectForExport $Value[$key] ([string]$key) $Profile $Salt $Map -OperatorIdentity:$isOperator};return $copy}
    if($Value -is [Collections.IEnumerable]){return @($Value|ForEach-Object{Protect-PCMObjectForExport $_ $PropertyName $Profile $Salt $Map -OperatorIdentity:$OperatorIdentity})}
    $properties=[ordered]@{};foreach($property in @($Value.PSObject.Properties|Where-Object MemberType -in @('NoteProperty','Property','AliasProperty'))){$isOperator=$OperatorIdentity -or $PropertyName -eq 'OperatorIdentity' -or $property.Name -eq 'OperatorIdentity';try{$properties[$property.Name]=Protect-PCMObjectForExport $property.Value $property.Name $Profile $Salt $Map -OperatorIdentity:$isOperator}catch{$properties[$property.Name]=$property.Value}};return [pscustomobject]$properties
}

function Protect-PCMReportForExport {
    [CmdletBinding()]param([Parameter(Mandatory=$true)]$Report,[ValidateSet('None','Standard','NetworkSafe','Strict')][string]$ProfileId='None')
    $profile=@(Get-PCMRedactionProfiles|Where-Object Id -eq $ProfileId|Select-Object -First 1)[0];if(-not $profile){throw "Profil de anonimizare necunoscut: $ProfileId"};if($ProfileId -eq 'None'){return Copy-PCMObjectGraph $Report};$salt=[string]$(if($Report.PSObject.Properties['SessionId'] -and $Report.SessionId){$Report.SessionId}else{$Report.ComputerName});$map=@{};if($profile.Host -and $Report.PSObject.Properties['ComputerName'] -and $Report.ComputerName){$null=Get-PCMRedactionToken 'HOST' ([string]$Report.ComputerName) $salt $map};$protected=Protect-PCMObjectForExport $Report 'Report' $profile $salt $map;$metadata=[pscustomobject][ordered]@{Profil=$profile.Nume;ProfileId=$profile.Id;AplicatLa=Get-Date;IdentificatoriÎnlocuiți=$map.Count;IstoricJsonLocal='Date complete pentru comparație; profilul se aplică fișierului HTML/PDF exportat.'};$protected|Add-Member -NotePropertyName Redaction -NotePropertyValue $metadata -Force;if($protected.Inventory -is [Collections.IDictionary]){$protected.Inventory['Anonimizare export']=@($metadata)};return $protected
}
