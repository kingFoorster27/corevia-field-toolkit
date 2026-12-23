Set-StrictMode -Version 2.0

function New-CoreviaProject {
    param([string]$Client,[string]$Site,[string]$Technician)
    return [pscustomobject]@{SchemaVersion=2;Client=$Client;Site=$Site;Technician=$Technician;Created=(Get-Date).ToString('o');Updated=(Get-Date).ToString('o');Devices=@();Validations=@();ConfigurationSnapshots=@();Notes=''}
}

function Save-CoreviaProject {
    param([object]$Project,[string]$Root)
    $folder=Join-Path $Root 'Projects'; if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)}
    $Project.Updated=(Get-Date).ToString('o')
    $safe=("$($Project.Client)-$($Project.Site)" -replace '[^\p{L}\p{Nd}._-]','_').Trim('_')
    if([string]::IsNullOrWhiteSpace($safe)){$safe='Proiect-Corevia'}
    $path=Join-Path $folder "$safe.json"
    $json=$Project|ConvertTo-Json -Depth 8
    $temporary="$path.$([Guid]::NewGuid().ToString('N')).tmp";[IO.File]::WriteAllText($temporary,$json,(New-Object Text.UTF8Encoding($true)))
    if(Test-Path $path){$backup="$path.previous";[IO.File]::Replace($temporary,$path,$backup,$true)}else{[IO.File]::Move($temporary,$path)}
    return $path
}

function Open-CoreviaProject {
    param([string]$Path)
    $project=Get-Content -Raw -LiteralPath $Path -Encoding UTF8|ConvertFrom-Json
    if(-not$project.PSObject.Properties['SchemaVersion']){$project|Add-Member NoteProperty SchemaVersion 1}
    if(-not$project.PSObject.Properties['Validations']){$project|Add-Member NoteProperty Validations @()}
    if(-not$project.PSObject.Properties['ConfigurationSnapshots']){$project|Add-Member NoteProperty ConfigurationSnapshots @()}
    $project.SchemaVersion=2;return $project
}

function Write-CoreviaAuditLog {
    param([string]$Root,[string]$Action,[string]$Device='',[string]$Outcome='OK',[string]$Details='')
    $folder=Join-Path $Root 'Logs';if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)}
    $path=Join-Path $folder ("Actions-$(Get-Date -Format 'yyyy-MM').jsonl")
    $safeDetails=([string]$Details)-replace'(?i)(password|parolă|authorization|token)\s*[=:]\s*[^;,\s]+','$1=[REDACTAT]'
    $entry=[ordered]@{schemaVersion=2;timestamp=(Get-Date).ToString('o');operator=$env:USERNAME;computer=$env:COMPUTERNAME;action=$Action;device=$Device;outcome=$Outcome;details=$safeDetails}
    [IO.File]::AppendAllText($path,(($entry|ConvertTo-Json -Compress)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
    return $path
}

function Get-CoreviaRuntimeState {
    $folder=Join-Path $env:LOCALAPPDATA 'Corevia\CameraConfigurator';$path=Join-Path $folder 'runtime-state.json'
    if(-not(Test-Path $path)){return [pscustomobject]@{SchemaVersion=2;WebSessions=@()}}
    try{return Get-Content -Raw -LiteralPath $path -Encoding UTF8|ConvertFrom-Json}catch{return [pscustomobject]@{SchemaVersion=2;WebSessions=@()}}
}

function Save-CoreviaRuntimeState {
    param([object[]]$WebSessions)
    $folder=Join-Path $env:LOCALAPPDATA 'Corevia\CameraConfigurator';if(-not(Test-Path $folder)){[void](New-Item -ItemType Directory -Path $folder)};$path=Join-Path $folder 'runtime-state.json'
    $safe=@($WebSessions|ForEach-Object{[pscustomobject]@{Key=$_.Key;Label=$_.Label;Url=$_.Url;Engine=$_.Engine;Vendor=$_.Device.Producator;IP=$_.Device.IP;MAC=$_.Device.MAC}})
    $json=[pscustomobject]@{SchemaVersion=2;Updated=(Get-Date).ToString('o');WebSessions=$safe}|ConvertTo-Json -Depth 5;$temporary="$path.tmp";[IO.File]::WriteAllText($temporary,$json,(New-Object Text.UTF8Encoding($true)))
    if(Test-Path $path){[IO.File]::Replace($temporary,$path,"$path.previous",$true)}else{[IO.File]::Move($temporary,$path)};return $path
}
