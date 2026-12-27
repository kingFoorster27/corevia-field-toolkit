#requires -Version 7.0
# SPDX-License-Identifier: GPL-3.0-only
# Run in a new PowerShell process. No window, network or real user profile required.
$ErrorActionPreference='Stop'
$root=Join-Path $PSScriptRoot '../src'
foreach($app in 'pc','camera','net'){
    . "$root/$app/Core/Workspace.ps1"
    function DeskText($en,$ro){$en}
    function Set-DeskMessage($message){throw $message}
    $temp=[IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ('CoreviaDesk-'+[guid]::NewGuid().ToString('N'))))
    $pref=Join-Path $temp.FullName 'desk.json'
    try{
        $script:Desk=@{Pref=$pref;Pins=@('demo');Recent=@('demo');Private=$false;Group=1;Basic=$true;Test=$false;Items=@{demo=1}}
        if((ConvertTo-DeskQuery '  REȚEA  ') -ne 'retea'){throw 'Search normalization'}
        Save-DeskState
        $script:Desk.Previous=Restore-DeskLayout $script:Desk
        $script:Desk.Pins=@()
        foreach($idx in 1..100){
            $script:Desk.Private=$idx%2 -eq 1
            Save-DeskState
            $config=[IO.File]::ReadAllText($pref)|ConvertFrom-Json
            $saved=Restore-DeskLayout $config.Previous
            if($config.Privacy -ne $script:Desk.Private -or $config.Pins.Count -or $saved.Pins[0] -ne 'demo'){throw "Persistence failed: $app $idx"}
        }
        $bad=Restore-DeskLayout @{Pins=@('missing','demo','demo');Basic=$true;Group=99}
        if($bad.Group -ne 0 -or $bad.Pins.Count -ne 1 -or $bad.Pins[0] -ne 'demo'){throw 'Invalid preference filtering'}
        $files=@(Get-ChildItem -LiteralPath $temp.FullName -File -Force|Sort-Object Name)
        if(($files.Name -join ',') -ne 'desk.json,desk.json.bak'){throw 'Missing backup or leftover temporary files'}
        $backup=[IO.File]::ReadAllText($pref+'.bak')|ConvertFrom-Json
        if(!$backup.Privacy -or $backup.Privacy -eq $config.Privacy){throw 'Backup does not contain the previous layout'}
        "PASS $app / 100 updates, restore, input validation, search"
    }finally{
        if([IO.File]::Exists($pref)){[IO.File]::Delete($pref)}
        if([IO.File]::Exists($pref+'.bak')){[IO.File]::Delete($pref+'.bak')}
        if(!$temp.GetFileSystemInfos().Length){$temp.Delete()}
    }
}
