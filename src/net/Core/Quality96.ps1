# Local readiness, recovery and incident handling.
function Test-Layout96($path){
    try{
        if(![IO.File]::Exists($path) -or [IO.FileInfo]::new($path).Length -ge 8192){return $false}
        $layout=[IO.File]::ReadAllText($path)|ConvertFrom-Json -ErrorAction Stop
        return ($layout.Basic -is [bool] -and $layout.Privacy -is [bool] -and $layout.Pins -is [array] -and $layout.Recent -is [array] -and "$($layout.Group)" -match '^\d$')
    }catch{return $false}
}
function Get-Check96 {
    param([switch]$Background)
    $folder=$script:ProjectFolder
    $checks=[ordered]@{}
    $checks['PowerShell '+$PSVersionTable.PSVersion.ToString()]=if($PSVersionTable.PSVersion -ge [version]'5.1'){'OK'}else{'FAIL'}
    $checks['WPF']=if('Windows.Window' -as [type]){'OK'}else{'FAIL'}
    $checks['WinGet']=if(Test-Path (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe')){'OK'}else{'N/A'}
    $checks['WebView2']=if(@(foreach($base in ${env:ProgramFiles(x86)},$env:ProgramFiles,$env:LOCALAPPDATA){
        if($base -and (Test-Path "$base\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe")){$true}
    }).Count){'OK'}else{'N/A'}
    $checks[(DeskText 'Network interface' 'Interfață de rețea')]=if([Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()){'OK'}else{'OFFLINE'}
    $checks[(DeskText 'System restart' 'Repornire sistem')]=if((Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')){'RESTART'}else{'—'}
    $checks[(DeskText 'Layout' 'Aspect')]=if(![IO.File]::Exists($script:Desk.Pref)){'—'}elseif(Test-Layout96 $script:Desk.Pref){'OK'}else{'FAIL'}
    $pref=[Corevia.Look]::FileName
    $checks[(DeskText 'Theme' 'Temă')]=if(![IO.File]::Exists($pref)){'—'}elseif([Corevia.Look]::ReadValid($pref)){'OK'}else{'FAIL'}
    $checks[(DeskText 'Free space · 128 MiB' 'Spațiu liber · 128 MiB')]=try{if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($folder)).AvailableFreeSpace -ge 128MB){'OK'}else{'LOW'}}catch{'N/A'}
    $checks['SQLite · quick_check']=try{
        if($Background -and $script:Desk.Test){'—'}
        elseif($Background){
            Initialize-ProjectStore
            if(!$script:Studio.DbTask){$script:Studio.DbTask=[Corevia.ProjectStore]::CheckAsync($folder)}
            DeskText 'Checking…' 'Verific…'
        }elseif([IO.File]::Exists((Join-Path $folder 'projects.db'))){
            Initialize-ProjectStore
            if([Corevia.ProjectStore]::CheckFile($folder)){'OK'}else{'FAIL'}
        }else{'—'}
    }catch{'FAIL'}
    return $checks
}
function Register-DeskError96($err){
    if(!(Get-Variable Studio -Scope Script -ErrorAction Ignore)){return}
    $item=Get-Incident96 $err
    $s=$script:Studio
    $s.Incidents=@(@($item)+$s.Incidents|Select-Object -First 30)
    $s.Errors++
    if((Get-Variable Desk -Scope Script -ErrorAction Ignore) -and $script:Desk.Msg){
        Set-DeskMessage ($item.Code+'   /   '+(DeskText 'Open Diagnostics → Errors for details.' 'Deschide Diagnostic → Erori pentru detalii.'))
    }
}
function Get-Incident96($err){
    $ex=$err.Exception.GetBaseException()
    $category=switch -Regex ($ex.GetType().Name+' '+$ex.Message){
        'Unauthorized|access denied|acces refuzat' {'ACCESS';break}
        'SQLite|DPAPI|cryptographic|IOException|DirectoryNotFound|disk|drive' {'STORAGE';break}
        'Timeout|time limit|limita de timp|SocketException' {'TIMEOUT';break}
        'OperationCanceled|cancelled' {'CANCEL';break}
        default {'ACTION'}
    }
    # Never export free-form exception text, paths, command arguments or stack traces.
    [pscustomobject]@{Utc=[datetime]::UtcNow.ToString('s');App=$script:LookApp;Code=$category;Type=$ex.GetType().Name;HResult=$ex.HResult;Build='9.7.0'}
}
function Get-OldPreferences96 {
    $dir=[Corevia.Look]::SettingsDirectory
    if(![IO.Directory]::Exists($dir)){return}
    foreach($file in Get-ChildItem -LiteralPath $dir -File){
        if($file.Name -match '^(appearance-v7\.txt\.[a-f0-9]{32}\.tmp|desk-(Net|Camera|PC)\.json\.[a-f0-9]{32})$' -and
           $file.LastWriteTimeUtc -lt [datetime]::UtcNow.AddDays(-7) -and !($file.Attributes -band [IO.FileAttributes]::ReparsePoint)){$file}
    }
}
function Show-Recovery96 {
    $s=$script:Studio
    Add-StationLabel (DeskText 'Recovery Center' 'Centru de recuperare') 1
    Add-StationLabel (DeskText 'Projects stay intact. Layout changes apply next launch. Use Safe in the launcher to start LITE with restrictions.' 'Proiectele rămân intacte. Modificările de aspect se aplică la repornire. Opțiunea Sigur din launcher pornește LITE cu restricții.')
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Reset dashboard' 'Resetează panoul') 'Repair96:reset'
    if(Test-Layout96 ($script:Desk.Pref+'.bak')){Add-StationAction $bar (DeskText 'Restore dashboard' 'Restaurează panoul') 'Repair96:layout'}
    if([Corevia.Look]::ReadValid([Corevia.Look]::FileName+'.bak')){Add-StationAction $bar (DeskText 'Restore theme' 'Restaurează tema') 'Repair96:theme'}
    $count=@(Get-OldPreferences96).Count
    if($count){Add-StationAction $bar ((DeskText 'Clean old preference files' 'Curăță preferințe temporare')+" · $count") 'Repair96:clean'}
    Add-StationLabel (DeskText 'Pause dashboard shortcuts until app exit. This does not cancel running jobs.' 'Suspendă scurtături din panou până la închiderea aplicației. Nu oprește operațiile active.') 2
    $bar=New-StationRow
    foreach($key in $script:Desk.Items.Keys){
        if($key -eq 'Studio'){continue}
        $row=$script:Desk.Items[$key]
        $title=DeskText $row.En $row.Ro
        Add-StationAction $bar ($(if($s.Paused -contains $key){'Ⅱ  '}else{'✓  '})+$title) "Pause96:$key"
    }
}
function Restore-Layout97($action){
    $d=$script:Desk
    $saved=@{}
    foreach($key in 'Hidden','Order','Recent','Pins','Basic','Group','Previous'){$saved[$key]=$d[$key]}
    try{
        if($action -eq 'reset'){
            $d.Hidden=@();$d.Order=@();$d.Pins=@();$d.Recent=@();$d.Group=0;$d.Basic=$true
        }else{
            $backup=$d.Pref+'.bak'
            if(!(Test-Layout96 $backup)){throw [IO.InvalidDataException]::new()}
            $layout=[IO.File]::ReadAllText($backup)|ConvertFrom-Json -ErrorAction Stop
            $parsed=Restore-DeskLayout $layout
            foreach($key in 'Hidden','Order','Pins','Group','Basic'){$d[$key]=$parsed[$key]}
            $d.Recent=@($layout.Recent|Where-Object {$_ -is [string] -and $d.Items.Contains($_)})
        }
        $d.Previous=$null
        Save-DeskState -RequireSave
    }catch{
        foreach($key in $saved.Keys){$d[$key]=$saved[$key]}
        throw
    }
    Update-DeskView
}
function Invoke-Repair96($action){
    if($script:Desk.Test){return}
    $prompt=DeskText 'Apply this local change? Projects and device settings will not be modified.' 'Aplici modificarea locală? Proiectele și setările echipamentelor nu sunt afectate.'
    if([Windows.MessageBox]::Show($script:Studio.Window,$prompt,"Corevia / $action",'YesNo','Question','No') -ne 'Yes'){return}
    $d=$script:Desk
    switch($action){
        reset {Restore-Layout97 reset}
        layout {Restore-Layout97 layout}
        theme {
            $pref=[Corevia.Look]::FileName
            $backup=[Corevia.Look]::ReadValid($pref+'.bak')
            if(!$backup){throw [IO.InvalidDataException]::new()}
            $backup.Save($pref)
        }
        clean {foreach($file in Get-OldPreferences96){[IO.File]::Delete($file.FullName)}}
        default {return}
    }
    $script:Studio.Notice.Text=DeskText 'Done. Reopen to refresh.' 'Gata. Redeschide pentru actualizare.'
}
function Show-Quality96 {
    $s=$script:Studio
    Add-StationLabel (DeskText 'System check' 'Verificare sistem') 1
    Add-StationLabel (DeskText 'Local checks only. N/A = optional or unavailable. — = not configured or no signal. Use Verify files in the launcher for all three manifests.' 'Verificări locale. N/A = opțional sau indisponibil. — = neconfigurat sau fără semnal. Pentru toate manifestele folosește Verifică fișierele în launcher.')
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Run checks' 'Rulează verificările') 'Check96'
    Add-StationAction $bar (DeskText 'Recovery' 'Recuperare') 'Recovery96'
    Add-StationAction $bar ((DeskText 'Errors' 'Erori')+"  ·  $($s.Incidents.Count)") 'Errors96'
    if($s.Checks){
        foreach($row in $s.Checks.GetEnumerator()){
            Add-StationLabel ("{0}   /   {1}" -f $row.Value,$row.Key) $(if($row.Value -in 'FAIL','LOW','RESTART'){3}else{0})
        }
    }
}
function Show-Incidents96 {
    $s=$script:Studio
    Add-StationLabel (DeskText 'Error Center · this session' 'Centru erori · sesiunea curentă') 1
    if(!$s.Incidents.Count){Add-StationLabel (DeskText 'No workspace errors recorded.' 'Nu s-au înregistrat erori în spațiul de lucru.');return}
    $bar=New-StationRow
    Add-StationAction $bar (DeskText 'Copy anonymous details' 'Copiază detalii anonime') Copy96
    Add-StationAction $bar (DeskText 'Technical details' 'Detalii tehnice') Detail96
    Add-StationAction $bar (DeskText 'Repeat system check' 'Repetă verificarea sistemului') Check96
    foreach($e in $s.Incidents){
        $hint=switch($e.Code){
            ACCESS {DeskText 'Access denied. Check folder permissions or use LITE.' 'Acces refuzat. Verifică permisiunile sau folosește LITE.'}
            STORAGE {DeskText 'Storage unavailable. Check disk, free space and Windows account.' 'Stocare indisponibilă. Verifică discul, spațiul și contul Windows.'}
            TIMEOUT {DeskText 'No response. Check connection and verify the previous result before retrying.' 'Fără răspuns. Verifică legătura și rezultatul anterior înainte să reîncerci.'}
            CANCEL {DeskText 'Operation cancelled. No automatic retry.' 'Operație anulată. Nu se reia automat.'}
            default {DeskText 'Operation incomplete. Check your selection and dependencies. No action was replayed.' 'Operație incompletă. Verifică selecția și componentele necesare. Nu s-a reluat nicio acțiune.'}
        }
        Add-StationLabel "$($e.Utc) UTC   /   $($e.Code)" 2
        Add-StationLabel $hint
        if($s.Technical){Add-StationLabel "$($e.Type)   ·   HRESULT $($e.HResult)"}
    }
}
function Read-Field96($value,$key){
    if($value -is [Collections.IDictionary]){return $value[$key]}
    if($null -ne $value -and $value.PSObject.Properties[$key]){return $value.$key}
}
function Get-Asset96($dev,$kind){
    if($kind -eq 'Net'){
        $serial=([string](Read-Field96 $dev Chassis)).Trim().ToUpperInvariant()
        if($serial -match '^[A-Z0-9._-]{5,60}$' -and $serial -notmatch '^(UNKNOWN|NONE|DEFAULT|0+|F+|NOT-SPECIFIED)$'){return "SN $serial"}
        $mac=Read-Field96 $dev AssetMac
        if($mac){return "MAC $mac"}
        $target=Read-Field96 $dev Device
        if($target){return "$target"}
        if(@($dev.Ports).Count){throw (DeskText 'No equipment identifier. Refresh the connection.' 'Identificator lipsă. Reîmprospătează conexiunea.')}
        return $dev.Name
    }
    $mac=[string](Read-Field96 $dev MAC)
    if($mac -match '^(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}$' -and ($mac -replace '[:-]') -notin '000000000000','FFFFFFFFFFFF'){return $mac.ToUpperInvariant().Replace('-',':')}
    foreach($key in 'Serie','SerialNumber','Serial'){
        $serial=Read-Field96 $dev $key
        if($serial -match '^[a-z0-9._-]{4,60}$' -and $serial -notin 'Unknown','Necunoscut','None','Null'){return "SN $serial"}
    }
    return $dev.IP
}
function Get-UpSeconds96([string]$text){
    if($text -match '^\d+\.\d\d:\d\d:\d\d$'){return [timespan]::Parse($text,[Globalization.CultureInfo]::InvariantCulture).TotalSeconds}
    if($text -match '^(?=\d)(?:(\d+)w)?(?:(\d+)d)?(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$'){
        return 604800.0*[double]$Matches[1]+86400.0*[double]$Matches[2]+3600.0*[double]$Matches[3]+60.0*[double]$Matches[4]+[double]$Matches[5]
    }
}
