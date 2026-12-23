$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
$root=Split-Path $PSScriptRoot -Parent
try{
    $line=[Console]::ReadLine()
    $req=([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)))|ConvertFrom-Json
    $data=$req.Data
    $value=switch($req.Task){
        {$_ -in 'Gpu','Sensors','Temp'} {
            foreach($file in 'DiagnosticEngine','HealthDesk','HardwareLab','FieldPC'){. (Join-Path $PSScriptRoot "$file.ps1")}
            if($req.Task -eq 'Temp'){Read-PCMTemperatures $root Full}
            else{Read-FieldPC $req.Task $data.Value $null Full $root}
        }
        default {throw 'Modul necunoscut.'}
    }
    $reply=@{Ok=$true;Value=$value}
}catch{
    $msg=$_.Exception.Message
    if($req.Task -eq 'Router' -and $msg -notmatch '^(Acces refuzat|Conexiune HTTPS|RouterOS 7 REST: HTTP|Răspuns incompatibil|Adresă sau port nevalid)'){$msg='Citirea RouterOS nu a reușit.'}
    if($req.Task -eq 'Frame'){$msg='Imagine JPEG nevalidă sau prea mare.'}
    $reply=@{Ok=$false;Message=$msg}
}
$json=ConvertTo-Json -InputObject $reply -Depth 10 -Compress
[Console]::WriteLine([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
