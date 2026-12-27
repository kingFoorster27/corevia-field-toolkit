function Get-FieldAdvice($Ram,$Load,$Disk,$Free){
    if($null -ne $Ram -and $Ram -ge 85){'Memorie ocupată: verifică procesele cu consum mare și memoria disponibilă.'}
    if($null -ne $Disk -and $Disk -ge 90){'Disc foarte activ: verifică monitorul de resurse și starea SSD.'}
    if($null -ne $Load -and $Load -ge 85){'Procesor ocupat: urmărește procesele din primele rânduri.'}
    if($null -ne $Free -and $Free -lt 10){'Spațiu limitat: analizează directoarele de pe volumul Windows.'}
}
function Get-FieldDirectory($Folder){
    $base=Get-Item -LiteralPath $Folder -Force -ErrorAction Stop
    if(!$base.PSIsContainer -or $base.PSProvider.Name -ne 'FileSystem' -or $base.FullName.StartsWith('\\') -or $base.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Selectează un director local, fără legături.'}
    $todo=[Collections.Generic.Queue[object]]::new()
    $todo.Enqueue(@($base.FullName,''));$groups=@{};$count=0;$skips=0
    while($todo.Count -and $count -lt 65000){
        $node=$todo.Dequeue()
        try{
            foreach($obj in [IO.DirectoryInfo]::new($node[0]).EnumerateFileSystemInfos()){
                if($obj.Attributes -band [IO.FileAttributes]::ReparsePoint){$skips++;continue}
                $key=if($node[1]){$node[1]}else{$obj.Name}
                if(!$groups.ContainsKey($key)){$groups[$key]=0L}
                if($obj -is [IO.DirectoryInfo]){$todo.Enqueue(@($obj.FullName,$key))}
                else{$groups[$key]+=$obj.Length}
                $count++;if($count -ge 65000){break}
            }
        }catch{$skips++}
    }
    $largest=[math]::Max(1.0,[double](($groups.Values|Measure-Object -Maximum).Maximum))
    $rows=foreach($g in ($groups.GetEnumerator()|Sort-Object Value -Descending|Select-Object -First 80)){
        [pscustomobject]@{Nume=$g.Key;MiB=[math]::Round($g.Value/1MB,1);Relativ='▮'*[int](22*$g.Value/$largest)}
    }
    @{Message="$count elemente analizate. Omise: $skips. Primele 80 rezultate, dimensiuni logice. $(if($count -ge 65000){'Citire parțială: limita de 65.000.'})";Rows=@($rows)}
}
function Read-FieldPC($mode,$value,$row,$level,$root){
    $rows=@();$msg='Citire locală.'
    switch($mode){
        Timeline {
            $from=(Get-Date).AddDays(-14)
            $rows=@(foreach($log in 'System','Application'){
                $events=Get-WinEvent -FilterHashtable @{LogName=$log;StartTime=$from;Id=@(41,1000,1001,6008,19,20,1074,1002,4101)} -MaxEvents 150 -ErrorAction SilentlyContinue
                foreach($event in $events){
                    if($event.ProviderName -notin 'Microsoft-Windows-Kernel-Power','Application Error','Application Hang','Windows Error Reporting','Microsoft-Windows-WER-SystemErrorReporting','EventLog','Microsoft-Windows-WindowsUpdateClient','Display','User32'){continue}
                    [pscustomobject]@{Time=$event.TimeCreated;Source=$event.ProviderName;ID=$event.Id;Type=$event.LevelDisplayName;Event=([string]$event.Message -split '[\r\n]')[0]}
                }
            })
            $rows=@($rows|Sort-Object Time -Descending|Select-Object -First 120)
            $msg="14 days / 14 zile  ·  $($rows.Count) events / evenimente"
        }
        DisplayInfo {
            $monitors=@(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorID -Filter 'Active=True' -OperationTimeoutSec 7)
            $physical=@(Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBasicDisplayParams -OperationTimeoutSec 7 -ErrorAction SilentlyContinue)
            $rows=foreach($m in $monitors){
                $size=$physical|Where-Object InstanceName -eq $m.InstanceName|Select-Object -First 1
                [pscustomobject]@{Vendor=(-join [char[]]$m.ManufacturerName).Trim([char]0);Model=(-join [char[]]$m.UserFriendlyName).Trim([char]0);Year=$m.YearOfManufacture;WidthCm=$size.MaxHorizontalImageSize;HeightCm=$size.MaxVerticalImageSize}
            }
            $msg='EDID  /  '+@($monitors).Count
        }
        Slow {
            $os=Get-CimInstance Win32_OperatingSystem
            $ram=[math]::Round(100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize))
            $vol=[IO.DriveInfo]::new($env:SystemDrive)
            $free=[math]::Round(100*$vol.AvailableFreeSpace/$vol.TotalSize,1)
            $cpu=(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue).PercentProcessorTime
            $disk=(Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction SilentlyContinue).PercentDiskTime
            $hints=@(Get-FieldAdvice $ram $cpu $disk $free)
            $msg="CPU $(if($null -ne $cpu){"$cpu%"}else{'—'})   /   RAM $ram%   /   activitate disc $(if($null -ne $disk){"$disk%"}else{'—'})   /   liber $free%   •   "
            if($hints.Count){$msg+=$hints -join ' '}else{$msg+='Fără prag depășit în eșantionul curent. Repetă în timpul încetinirii.'}
            $cores=[Environment]::ProcessorCount
            $rows=Get-CimInstance Win32_PerfFormattedData_PerfProc_Process|Where-Object {$_.IDProcess -gt 0 -and $_.Name -ne '_Total'}|Sort-Object PercentProcessorTime,WorkingSetPrivate -Descending|Select-Object -First 25 Name,IDProcess,@{n='CPU %';e={[math]::Round($_.PercentProcessorTime/$cores,1)}},@{n='RAM MiB';e={[math]::Round($_.WorkingSetPrivate/1MB)}}
        }
        Space {return Get-FieldDirectory $value}
        Startup {
            $rows=Get-CimInstance Win32_StartupCommand|Select-Object Name,Location,User
            $msg='Elemente înregistrate, inclusiv unele dezactivate. Pentru impact și dezactivare reversibilă folosește „Aplicații la pornire”.'
        }
        Drivers {
            $rows=Get-CimInstance Win32_PnPSignedDriver|Where-Object {$_.InfName -match '^oem\d+\.inf$'}|Select-Object DeviceName,InfName,DriverVersion,Manufacturer,IsSigned
            $missing=@(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0'|Select-Object Name,ConfigManagerErrorCode)
            $msg=if($missing.Count){'Dispozitive cu probleme: '+(($missing|ForEach-Object {"$($_.Name) [cod $($_.ConfigManagerErrorCode)]"}) -join ', ')}else{'Nu au fost găsite dispozitive cu cod de eroare PnP.'}
        }
        Gpu {
            if($level -ne 'Full'){throw 'Test disponibil în FULL.'}
            return Invoke-GpuExercise $root $value
        }
        CheckBackup {
            if($level -ne 'Full'){throw 'Disponibil în FULL.'}
            $rows=@(Read-DriverBackup $value)
            $msg='Fișiere și catalog verificate. Confirmă că sursa este de încredere și selectează rândul pentru instalare.'
        }
        RestoreDriver {
            if($level -ne 'Full' -or !$row.Director){throw 'Verifică întâi copia în FULL.'}
            $verified=Read-DriverBackup $row.Director
            if($row.Manifest -ne $verified.Manifest){throw 'Copia s-a schimbat după verificare.'}
            $path=Join-Path $verified.Director $verified.INF
            $output=& "$env:SystemRoot\System32\pnputil.exe" /add-driver $path /install
            $code=$LASTEXITCODE
            if($code -notin 0,3010){throw "Instalare nereușită ($code). Verifică semnătura și compatibilitatea."}
            $msg="PnPUtil: $($output -join ' ') $(if($code -eq 3010){'Este necesară repornirea.'})"
            $rows=@(Get-CimInstance Win32_PnPSignedDriver|Where-Object DeviceName -eq $verified.Dispozitiv|Select-Object DeviceName,DriverVersion,InfName,IsSigned)
            if(!@($rows|Where-Object DriverVersion -eq $verified.Versiune).Count){$msg+=' Versiunea cerută nu este confirmată ca activă. Nu s-a forțat retrogradarea.'}
        }
        ExportDriver {
            if($level -ne 'Full' -or $row.InfName -notmatch '^oem\d+\.inf$'){throw 'Selectează un driver în FULL.'}
            $dir=Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('Corevia-Driver-'+[guid]::NewGuid().ToString('N'))
            [void][IO.Directory]::CreateDirectory($dir)
            $null=& "$env:SystemRoot\System32\pnputil.exe" /export-driver $row.InfName $dir
            if($LASTEXITCODE){throw "Export nereușit: $LASTEXITCODE"}
            $pkg=Get-FieldDriverPackage $dir
            $manifest=@{Device=$row.DeviceName;Version=$row.DriverVersion;Inf=$pkg.Inf;Files=$pkg.Files}
            [IO.File]::WriteAllText((Join-Path $dir 'corevia-driver.json'),($manifest|ConvertTo-Json -Depth 5))
            $rows=@(Read-DriverBackup $dir)
            $msg="Backup verificat: $dir. Folosește Verifică backup pentru restaurare."
        }
        Recovery {
            $rows=Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3'|Select-Object DeviceID,VolumeName,FileSystem,@{n='Liber GiB';e={[math]::Round($_.FreeSpace/1GB,1)}}
            $msg='Verifică separat accesul la cheia de recuperare. '
            if($level -eq 'Full'){
                $points=@(Get-ComputerRestorePoint -ErrorAction SilentlyContinue)
                $winre=(& "$env:SystemRoot\System32\reagentc.exe" /info | Select-Object -First 4) -join ' '
                $lock=Get-CimInstance -Namespace root\CIMV2\Security\MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -ErrorAction SilentlyContinue
                $msg+="Puncte Windows găsite: $($points.Count)   /   $winre   /   BitLocker: "+(($lock|ForEach-Object {"$($_.DriveLetter) $(switch($_.ProtectionStatus){1{'activ'}0{'inactiv'}default{'—'}})"}) -join ' ')
            }else{$msg+='WinRE, protecția volumelor și punctele de restaurare se consultă în FULL.'}
        }
        Hardware {
            $rows=Get-CimInstance Win32_VideoController|Select-Object Name,DriverVersion,Status,CurrentHorizontalResolution,CurrentVerticalResolution
            $msg=((Get-PCMDiskBrief) -join ' ')+'   /   '+(Test-PCMBuffer)
            $msg+='   /   GPU: verifică afișarea cu testul de culori. Nu este un test de stres.'
        }
        Sensors {
            if($value -notmatch '^\d{2}$' -or [int]$value -lt 50){throw 'Introdu o limită între 50 și 99 °C.'}
            if($level -ne 'Full'){throw 'Senzorii avansați necesită FULL.'}
            $hw=Initialize-PCMSensorComputer $root
            if(!$hw){throw 'Integrarea Libre Hardware Monitor nu este disponibilă.'}
            $stats=@{};$msg='Fereastră de 15 secunde. Test SHA-256 cu un singur fir, numai dacă există temperatură CPU.'
            $sha=[Security.Cryptography.SHA256]::Create();$buffer=[byte[]]::new(1MB)
            try{
                for($i=0;$i -lt 15;$i++){
                    $snapshot=@(Get-PCMSensorSnapshot $hw)
                    $temps=@($snapshot|Where-Object {$_.Tip -eq 'Temperature' -and $_.Valoare -gt 0})
                    foreach($s in $snapshot){
                        $key="$($s.Hardware) / $($s.Senzor) / $($s.Tip)"
                        if(!$stats.ContainsKey($key)){$stats[$key]=[pscustomobject]@{Senzor=$key;Min=$s.Valoare;Acum=$s.Valoare;Max=$s.Valoare}}
                        $r=$stats[$key];$r.Acum=$s.Valoare
                        if($r.Min -gt $r.Acum){$r.Min=$r.Acum};if($r.Max -lt $r.Acum){$r.Max=$r.Acum}
                    }
                    if(@($temps|Where-Object Valoare -ge ([double]$value)).Count){$msg="Oprit la pragul de $value °C.";break}
                    if(@($temps|Where-Object Senzor -match 'CPU|Core|Package').Count){
                        $watch=[diagnostics.stopwatch]::StartNew()
                        while($watch.ElapsedMilliseconds -lt 350){$null=$sha.ComputeHash($buffer)}
                    }else{$msg='Doar monitorizare: temperatura CPU nu este identificată.'}
                    Start-Sleep -Milliseconds 650
                }
                $rows=@($stats.Values|Sort-Object Senzor)
            }finally{$hw.Close();$sha.Dispose()}
        }
        default{throw 'Comandă necunoscută.'}
    }
    @{Message=$msg;Rows=@($rows)}
}
function Show-PeripheralLab([switch]$Check){
    $body=@'
<TextBlock Text="Apasă tastele, mișcă mouse-ul, rotește rotița sau fă clic în zona de test."/>
<Border Name="Area" Style="{StaticResource Block}" Height="138"><TextBlock Name="Pointer" Text="Zonă de test" FontSize="18"/></Border>
<TextBlock Name="Keys" Text="Taste apăsate în această fereastră (nu se salvează)"/>
<WrapPanel><Button Name="Colors" Content="Monitor • culori"/><Button Name="Sound" Content="Sunet"/><Button Name="Mic" Content="Microfon și ieșiri"/><Button Name="Camera" Content="Cameră Windows"/></WrapPanel>
<TextBlock Text="Monitor: clic pentru a schimba culoarea. Esc pentru revenire. Pentru microfon și cameră folosește previzualizarea Windows."/>
'@
    $w=New-CoreviaDarkWindow $script:Window $script:ToolRoot 'Periferice' $body 760 490
    $w.Add_PreviewKeyDown({param($source,$evt)$w.FindName('Keys').Text="Ultima tastă: $($evt.Key)   •   $($evt.KeyboardDevice.Modifiers)"})
    $w.FindName('Area').Add_MouseMove({param($src,$e)$w.FindName('Pointer').Text="Poziție: $($e.GetPosition($src))"})
    $w.FindName('Area').Add_MouseDown({param($src,$e)$w.FindName('Pointer').Text="Buton: $($e.ChangedButton)"})
    $w.FindName('Area').Add_MouseWheel({param($src,$e)$w.FindName('Pointer').Text="Rotiță: $($e.Delta)";$e.Handled=$true})
    $w.FindName('Sound').Add_Click({[Media.SystemSounds]::Asterisk.Play()})
    $w.FindName('Mic').Add_Click({Start-Process 'ms-settings:sound'})
    $w.FindName('Camera').Add_Click({try{Start-Process 'microsoft.windows.camera:'}catch{$w.FindName('Keys').Text='Aplicația Cameră nu este disponibilă.'}})
    $w.FindName('Colors').Add_Click({
        $screen=[Windows.Window]::new();$screen.Owner=$w;$screen.WindowStyle='None';$screen.WindowState='Maximized';$screen.Background='White';$screen.Tag=0
        $screen.Add_MouseDown({param($source,$evt)$source.Tag=($source.Tag+1)%5;$source.Background=@('White','Red','Lime','Blue','Black')[$source.Tag]})
        $screen.Add_KeyDown({param($source,$evt)if($evt.Key -eq 'Escape'){$source.Close()}})
        [void]$screen.ShowDialog()
    })
    if($Check){$w.Show();$w.Close()}else{[void]$w.ShowDialog()}
}

function Show-FieldPC([switch]$Check){
    $commands=@(
        New-FieldCommand Timeline 'Cronologie Windows' 'Blocări, erori de aplicații, reporniri și actualizări din ultimele 14 zile.'
        New-FieldCommand DisplayInfo 'Monitor · EDID' 'Model, producător și dimensiuni raportate de monitoarele active.'
        New-FieldCommand RecordPC 'Black Box · PC' 'Înregistrează local CPU, RAM, disc și numele proceselor la circa 10 s. FULL: și senzorii disponibili. Oprește pentru a păstra seria parțială.' 'Minute: 5 / 15 / 30 / 60 / 120 / 480 / 1440 / 2880' '15'
        New-FieldCommand Boot 'Analiză pornire' 'Pornirile recente și întârzierile asociate aplicațiilor, serviciilor sau driverelor.'
        New-FieldCommand StoragePro 'SSD Health Pro' 'Stare, temperaturi, uzură, erori și scrieri NVMe unde există smartctl în FULL.'
        New-FieldCommand Laptop 'Laptop · autonomie' 'Uzură, cicluri, minute rămase și limitări raportate de firmware.'
        New-FieldCommand Usb 'USB Inspector' 'Dispozitive, viteza raportată și evenimente PnP din ultimele 7 zile.'
        New-FieldCommand UpdateCheck 'Windows Update · stare' 'Verifică serviciile de actualizare și reparare, fără modificare.'
        New-FieldCommand BackupUser 'Copie înainte de reinstalare' 'Copiază în clar în folder nou, pe un suport propriu. Opțiuni: Desktop, Documente, Downloads, Favorite, Terminal (settings.json). Omite legături, fișiere offline și criptate. Nu copia pe discul ce va fi șters.' 'Director existent | selecție' 'E:\Copii | Desktop,Documente'
        New-FieldCommand Slow 'De ce merge greu?' 'Verifică CPU, RAM, activitatea discului, spațiul liber și procesele în momentul încetinirii.'
        New-FieldCommand Health 'Temperaturi live' 'Grafic, baterie, SSD și BSOD.' -Local {Show-PCMHealthDesk}
        New-FieldCommand Hardware 'RAM · SSD · inventar GPU' 'Verifică 32 MiB de memorie, starea discurilor și a adaptorului grafic.'
        New-FieldCommand Peripheral 'Periferice' 'Tastatură, mouse, monitor, audio și cameră.' -Local {Show-PeripheralLab}
        New-FieldCommand Space 'Spațiu pe disc' 'Compară directoare locale, fără ștergere. Maxim 65.000 de elemente.' 'Director local' ([Environment]::GetFolderPath('UserProfile'))
        New-FieldCommand Drivers 'Drivere' 'Inventar PnP, erori de dispozitiv și pachete OEM.'
        if($script:Edition -eq 'Full'){
            New-FieldCommand Folder 'Alege backup' 'Selectează copia din Documente și completează automat calea de verificare.' -Local {
                Add-Type -AssemblyName System.Windows.Forms
                $dlg=[Windows.Forms.FolderBrowserDialog]::new()
                try{
                    $dlg.SelectedPath=[Environment]::GetFolderPath('MyDocuments')
                    if($dlg.ShowDialog() -eq 'OK'){
                        $w.FindName('Query').Clear()
                        & $select ($Commands|Where-Object Id -eq 'CheckBackup')
                        $w.FindName('Input').Text=$dlg.SelectedPath
                    }
                }finally{$dlg.Dispose()}
            }
            New-FieldCommand Gpu 'GPU · randare 15 s' 'Pornește manual o sarcină OpenGL pe placa implicită. Necesită senzor GPU unic. Se oprește la prag sau la pierderea citirii.' 'Prag termic °C (50–80)' '75'
            New-FieldCommand CheckBackup 'Verifică backup' 'Introdu folderul Corevia-Driver din Documente. Folosește numai copii de încredere.' 'Calea completă a copiei'
            New-FieldCommand RestoreDriver 'Restaurează driver' 'Selectează copia verificată. Windows va instala pachetul pe toate dispozitivele compatibile eligibile. Conexiunile pot fi întrerupte. Nu repornește automat.' -Write -Source CheckBackup
            New-FieldCommand ExportDriver 'Backup driver' 'Selectează un rând din Drivere. Exportă pachetul în Documente.' -Write -Source Drivers
            New-FieldCommand Sensors 'Test CPU · senzori' '15 secunde. Sarcină CPU intermitentă, temperaturi, ventilatoare, frecvențe și consum, dacă sunt disponibile.' 'Prag de oprire °C' '80'
            New-FieldCommand Device 'Manager dispozitive' 'Selectează dispozitivul → Actualizare driver → Răsfoire → folderul copiei.' -Local {Start-Process "$env:SystemRoot\System32\devmgmt.msc"}
            New-FieldCommand Repair 'Reparare Windows' 'SFC, DISM și CHKDSK. Repetă verificarea după intervenție.' -Local {$w.Close();Invoke-PCMNavigateToTab $script:NavigationButtons['Acțiuni'].DataContext}
        }
        New-FieldCommand Startup 'Inventar startup' 'Verifică ce programe sunt înregistrate pentru pornire.'
        New-FieldCommand StartupSettings 'Aplicații la pornire' 'Activează sau dezactivează individual în Windows.' -Local {Start-Process 'ms-settings:startupapps'}
        New-FieldCommand Recovery 'Recuperare' 'Verifică volumele, spațiul disponibil și opțiunile de recuperare.'
        New-FieldCommand Rescue 'Opțiuni Windows' 'Deschide opțiunile Windows fără repornire automată.' -Local {Start-Process 'ms-settings:recovery'}
        New-FieldCommand Triage 'Diagnostic după simptom' 'Alege simptomul în Intervenție.' -Local {$w.Close();Invoke-PCMNavigateToTab $script:NavigationButtons['Intervenție'].DataContext}
    )
    $runner={
        param($root,$id,$value,$row,$level,$progress)
        $ErrorActionPreference='Stop'
        foreach($file in 'DiagnosticEngine','HealthDesk','HardwareLab','FieldPC','FieldStation','Workstation'){. (Join-Path $root "Core\$file.ps1")}
        if($id -in 'RecordPC','Boot','StoragePro','Laptop','Usb','BackupUser','UpdateCheck'){return Read-ExtendedPC $id $value $level $root $progress}
        if($id -in 'Sensors','Gpu'){
            if($level -ne 'Full'){throw 'Test disponibil numai în FULL.'}
            . (Join-Path $root 'Core\Guard.ps1')
            return Invoke-CoreviaModule $id @{Value=$value} 45
        }
        Read-FieldPC $id $value $row $level $root
    }
    Show-CoreviaStation $script:Window $script:ToolRoot "PC   /   $script:Edition" $commands $runner $script:Edition -Check:$Check
    if($Check){Show-PeripheralLab -Check}
}
