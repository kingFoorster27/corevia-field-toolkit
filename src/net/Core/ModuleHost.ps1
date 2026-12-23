$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
$root=Split-Path $PSScriptRoot -Parent
try{
    $line=[Console]::ReadLine()
    $req=([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)))|ConvertFrom-Json
    $data=$req.Data
    $value=switch($req.Task){
        'Router' {
            . (Join-Path $PSScriptRoot 'RouterOS.ps1')
            $secret=ConvertTo-SecureString $data.Password -AsPlainText -Force
            try{
                $login=[pscredential]::new($data.User,$secret)
                $snapshot=Read-RouterSnapshot $data.Device $data.Port $login
                $snapshot.Stamp=$snapshot.Stamp.ToString('o')
                $snapshot
            }finally{$secret.Dispose()}
        }
        'Example' {
            . (Join-Path $PSScriptRoot 'Dashboard.ps1')
            $sample=Get-RouterExample
            $sample.Stamp=$sample.Stamp.ToString('o')
            $sample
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
