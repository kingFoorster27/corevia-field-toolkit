function Get-VideoUrl($Device,[int]$Channel,$Custom){
    if($Channel -notin 1..256){throw 'Canal invalid.'}
    $ip=$Device.IP
    if($Custom){
        if($Custom -notmatch '^/[-a-zA-Z0-9_./?&=%]+$' -or $Custom -match 'password|user=|token='){throw 'Introdu numai calea fluxului, fără date de autentificare.'}
        return "rtsp://${ip}:554$Custom"
    }
    switch($Device.Producator){
        Dahua {"rtsp://${ip}:554/cam/realmonitor?channel=$Channel&subtype=1"}
        Hikvision {"rtsp://${ip}:554/Streaming/Channels/$($Channel)02"}
        default {throw 'Completează calea RTSP pentru acest model.'}
    }
}
function Get-ArchiveSegments([xml]$Document,[int]$Track,[datetime]$Start,[datetime]$End){
    $status=Get-OnvifNodeText $Document 'responseStatusStrg' ''
    $nodes=@($Document.SelectNodes("//*[local-name()='searchMatchItem']"))
    if($Document.DocumentElement.LocalName -ne 'CMSearchResult' -or $status -notin 'OK','MORE','NO MATCHES'){throw 'Răspuns de arhivă neacceptat.'}
    if($status -eq 'NO MATCHES' -and !$nodes.Count){return @{Rows=@();Message='Niciun segment găsit pentru canalul și intervalul cerute.'}}
    $partial=$status -eq 'MORE' -or $nodes.Count -ge 100
    $segments=@(foreach($node in $nodes){
        $id=$node.SelectSingleNode("./*[local-name()='trackID']")
        if(!$id -or $id.InnerText -ne "$Track"){continue}
        $span=$node.SelectSingleNode("./*[local-name()='timeSpan']")
        $a=$span.SelectSingleNode("./*[local-name()='startTime']").InnerText
        $b=$span.SelectSingleNode("./*[local-name()='endTime']").InnerText
        if($a -notmatch '(Z|[+-]\d\d:\d\d)$' -or $b -notmatch '(Z|[+-]\d\d:\d\d)$'){throw 'Interval fără fus orar.'}
        $from=[Xml.XmlConvert]::ToDateTimeOffset($a).UtcDateTime
        $until=[Xml.XmlConvert]::ToDateTimeOffset($b).UtcDateTime
        if($from -ge $until){throw 'Interval invalid.'}
        if($until -le $Start -or $from -ge $End){continue}
        [pscustomobject]@{A=$from;B=$until}
    })
    if(!$segments.Count){throw 'Răspuns fără segmente valide pentru canalul cerut.'}
    $cursor=$Start
    $rows=@(foreach($seg in $segments|Sort-Object A){
        $gap=if($partial){'—'}elseif($seg.A -gt $cursor){[math]::Round(($seg.A-$cursor).TotalSeconds)}else{0}
        if($seg.B -gt $cursor){$cursor=$seg.B}
        [pscustomobject]@{Pistă=$Track;Început=$seg.A.ToLocalTime().ToString('dd.MM HH:mm:ss');Sfârșit=$seg.B.ToLocalTime().ToString('dd.MM HH:mm:ss');'Pauză înainte (s)'=$gap}
    })
    $notice=if($partial){'Răspuns parțial. Redu intervalul pentru a vedea pauzele.'}else{"Secunde fără segment la final: $([math]::Max(0.0,[math]::Round(($End-$cursor).TotalSeconds)))."}
    @{Rows=$rows;Message="Ore locale. Ultimul segment se termină la $($cursor.ToLocalTime().ToString("dd.MM HH:mm:ss")). $notice Pauzele pot fi normale la înregistrarea pe eveniment. Nu confirmă redarea."}
}
function Read-HikArchive($Device,$User,$Password,$Entry){
    if($Device.Producator -ne 'Hikvision'){throw 'Căutarea pe canal necesită Hikvision ISAPI. Pentru alte modele folosește Live și arhivă.'}
    if($Entry -notmatch '^(\d{1,3}) +(\d{1,2})$' -or [int]$Matches[1] -notin 1..256 -or [int]$Matches[2] -notin 1..24){throw 'Introdu canalul (1–256) și numărul de ore (1–24).'}
    $track=100*[int]$Matches[1]+1
    $end=[datetime]::UtcNow;$start=$end.AddHours(-[int]$Matches[2])
    $body="<CMSearchDescription><searchID>$([guid]::NewGuid())</searchID><trackList><trackID>$track</trackID></trackList><timeSpanList><timeSpan><startTime>$($start.ToString('yyyy-MM-ddTHH:mm:ssZ'))</startTime><endTime>$($end.ToString('yyyy-MM-ddTHH:mm:ssZ'))</endTime></timeSpan></timeSpanList><maxResults>100</maxResults><searchResultPostion>0</searchResultPostion></CMSearchDescription>"
    $resp=Invoke-CameraRequest POST "http://$($Device.IP)/ISAPI/ContentMgmt/search" $User $Password $body
    Get-ArchiveSegments ([xml]$resp.Body) $track $start $end
}

function Start-VideoWall($Devices,$Entry){
    $parts=$Entry -split ' ',2
    $path=if($parts.Count -gt 1){$parts[1].Trim()}else{''}
    $urls=@(foreach($d in $Devices){
        foreach($channel in ($parts[0] -split ',')){Get-VideoUrl $d ([int]$channel) $path}
    })
    if(!$urls.Count -or $urls.Count -gt 16){throw 'Selectează între 1 și 16 fluxuri.'}
    $user=$script:UserBox.Text;$secret=$script:PasswordBox.Password
    if(!$secret -or !$user -or ($secret+$user) -match '[\r\n\x00]'){throw 'Completează contul în Configurare.'}
    if([Corevia.FieldLanguage]::Show("Folosești același cont pe aceste fluxuri?`n$($urls -join [Environment]::NewLine)",'RTSP • Confirmă destinațiile','YesNo','Question','No') -ne 'Yes'){return}
    $start=[Diagnostics.ProcessStartInfo]::new((Join-Path $script:Root 'Core\VideoWall.exe'))
    $start.UseShellExecute=$false;$start.RedirectStandardInput=$true
    $process=[Diagnostics.Process]::Start($start)
    try{
        $data=[Text.Encoding]::UTF8.GetBytes("$user`n$secret`n$($urls -join "`n")`n")
        $process.StandardInput.BaseStream.Write($data,0,$data.Length)
    }finally{$process.StandardInput.Close();$process.Dispose()}
}

function Get-TimeDelta($Device,$User,$Password,[switch]$Apply){
    $argsCam=@{Address=$Device.IP;User=$User;Password=$Password;Endpoint=Get-OnvifEndpointForDevice $Device}
    $ns='http://www.onvif.org/ver10/device/wsdl'
    $r=Invoke-OnvifSoap @argsCam -Action "$ns/GetSystemDateAndTime" -Body '<tds:GetSystemDateAndTime/>'
    $utc=$r.Xml.SelectSingleNode("//*[local-name()='UTCDateTime']")
    if(!$utc){throw 'Ora UTC nu este publicată.'}
    $nums=foreach($key in 'Year','Month','Day','Hour','Minute','Second'){
        $field=$utc.SelectSingleNode(".//*[local-name()='$key']")
        if(!$field){throw 'Oră incompletă.'}
        [int]$field.InnerText
    }
    $dt=[datetime]::new($nums[0],$nums[1],$nums[2],$nums[3],$nums[4],$nums[5],[DateTimeKind]::Utc)
    $type=Get-OnvifNodeText $r.Xml 'DateTimeType'
    if($Apply){
        if($type -ne 'Manual'){throw 'Dispozitivul nu este pe ora manuală. Nu se dezactivează NTP.'}
        $dst=Get-OnvifNodeText $r.Xml 'DaylightSavings'
        if($dst -notin 'true','false','1','0'){throw 'Setarea orei de vară nu este disponibilă.'}
        $t=[datetime]::UtcNow
        $body="<tds:SetSystemDateAndTime><tds:DateTimeType>Manual</tds:DateTimeType><tds:DaylightSavings>$dst</tds:DaylightSavings><tds:UTCDateTime><tt:Time><tt:Hour>$($t.Hour)</tt:Hour><tt:Minute>$($t.Minute)</tt:Minute><tt:Second>$($t.Second)</tt:Second></tt:Time><tt:Date><tt:Year>$($t.Year)</tt:Year><tt:Month>$($t.Month)</tt:Month><tt:Day>$($t.Day)</tt:Day></tt:Date></tds:UTCDateTime></tds:SetSystemDateAndTime>"
        $null=Invoke-OnvifSoap @argsCam -Action "$ns/SetSystemDateAndTime" -Body $body
        return Get-TimeDelta $Device $User $Password
    }
    [pscustomobject]@{IP=$Device.IP;OraUTC=$dt.ToString('u');Mod=$type;DiferențăSecunde=[math]::Round(($dt-[datetime]::UtcNow).TotalSeconds)}
}
function Read-CameraDesk($mode,$entry,$ctx,$selected=$null){
    $d=$ctx.Device;$user=$ctx.User
    $pass=[Net.NetworkCredential]::new('',$ctx.Password).Password
    $rows=@();$msg="Dispozitiv: $($d.IP)"
    if($mode -notin 'Estimate','PlanHdd' -and (!$pass -or !$user)){throw 'Completează utilizatorul și parola în Configurare.'}
    switch($mode){
        {$_ -in 'VideoProfiles','Imaging','Encoding','SetVideo'} {return Invoke-VideoTuning $d $user $pass $mode $entry $selected}
        PlanHdd {return Get-VideoCapacity $entry}
        BackupVideo {return Read-VideoCopy $d $user $pass $selected $ctx.Root}
        CompareVideo {return Compare-VideoCopy $d $user $pass $selected $ctx.Root $entry}
        RestoreVideo {return Invoke-VideoTransfer $ctx $selected $user $pass $false}
        ClonePlan {return Read-ClonePlan $ctx $selected $user $pass}
        CloneOne {return Invoke-VideoTransfer $ctx $selected $user $pass $true}
        HealthCam {
            $info=Get-OnvifDeviceInformation -Address $d.IP -User $user -Password $pass -Endpoint (Get-OnvifEndpointForDevice $d)
            $msg="$($info.Producător) · $($info.Model) · firmware $($info.Firmware). "
            try{$clock=Get-TimeDelta $d $user $pass;$msg+="Abatere $($clock.DiferențăSecunde) s. "}catch{if($_.Exception.Message -match '401|403'){throw};$msg+='Oră indisponibilă. '}
            try{$rows=@((Invoke-VideoTuning $d $user $pass VideoProfiles '' $null).Rows);$msg+='Selectează un profil → Flux ONVIF pentru bitrate. '}catch{if($_.Exception.Message -match '401|403'){throw};$msg+='Media 1 indisponibil. '}
            $vitals=@(Get-CctvVitals $d $user $pass)
            $msg+=if($vitals.Count){$vitals -join ' • '}else{'Stocare, temperatură și uptime nepublicate.'}
        }
        Archive {return Read-HikArchive $d $user $pass $entry}
        Clock {$rows=@(Get-TimeDelta $d $user $pass)}
        Sync {$rows=@(Get-TimeDelta $d $user $pass -Apply)}
        Estimate {
            if($entry -notmatch '^(\d{1,3})[ ]+(\d{1,6})[ ]+(\d{1,3})$'){throw 'Exemplu: 8 4096 30'}
            $count=[int]$Matches[1];$kbps=[int]$Matches[2];$days=[int]$Matches[3]
            if(!$count -or !$kbps -or !$days){throw 'Valorile trebuie să fie pozitive.'}
            $rows=foreach($factor in .5,.75,1,1.25){
                $rate=$kbps*$factor
                [pscustomobject]@{'Kbps / cameră'=$rate;'Total Mbps'=$count*$rate/1000;'TB video'=[math]::Round($count*$rate*86400.0*$days/8e9,2)}
            }
            $msg="Estimare pentru $count camere și $days zile, fără audio sau rezervă. Configurează codec, rezoluție și FPS în consola web."
        }
        Health {
            $rows=@(Get-RecorderChannels $d $user $pass)
            $msg='Canale și profiluri media raportate. Prezența lor nu confirmă funcționarea. '
            try{
                if($d.Producator -eq 'Hikvision'){
                    $resp=Invoke-CameraRequest GET "http://$($d.IP)/ISAPI/ContentMgmt/Storage" $user $pass
                    $disks=@(([xml]$resp.Body).SelectNodes("//*[local-name()='hdd']"))
                    if(!$disks.Count){throw 'HDD'}
                    foreach($disk in $disks){$msg+="HDD $($disk.id): $($disk.status) • liber $($disk.freeSpace) / $($disk.capacity) MB. "}
                }elseif($d.Producator -eq 'Dahua'){
                    $resp=Invoke-CameraRequest GET "http://$($d.IP)/cgi-bin/storageDevice.cgi?action=getDeviceAllInfo" $user $pass
                    $info=@($resp.Body -split "\r?\n"|Where-Object {$_ -match '(?:TotalBytes|UsedBytes|State|Health|Temperature)='}|Select-Object -First 16)
                    if(!$info.Count){throw 'HDD'}
                    $msg+=$info -join '  '
                }else{throw 'HDD'}
            }catch{$msg+='Stocare indisponibilă prin API. Verifică în consola web.'}
        }
        default{throw 'Comandă necunoscută.'}
    }
    @{Message=$msg;Rows=$rows}
}

function Show-CameraDesk([switch]$Check){
    $device=Get-SelectedDevice
    if(!$device -and !$Check){[void][Corevia.FieldLanguage]::Show('Selectează dispozitivul în listă.');return}
    $list=@($script:DevicesGrid.SelectedItems)
    if(!$list.Count){$list=@($device)}
    $commands=@(
        New-FieldCommand AddressGrid 'Plan IP · /24' 'Adrese observate, rezervări manuale și conflicte MAC.' -Local {Show-AddressGrid $device}
        New-FieldCommand Wizard 'Inițializare ghidată' 'Activare, profil, NTP, video și configurare IP cu confirmări separate.' -Local {$w.Close();Show-InitializationWizard $device}
        New-FieldCommand PlanHdd 'Autonomie HDD' 'Rezoluție în megapixeli. Introdu Kbps măsurat la final pentru precizie.' 'Camere • MP • FPS • H264/H265 • TB • [Kbps]' '8 4 20 H265 6'
        New-FieldCommand HealthCam 'Sănătate cameră' 'Identificare, firmware, sincronizare și profiluri media ONVIF.'
        New-FieldCommand BackupVideo 'Backup video' 'Selectează un profil ONVIF. Salvează numai parametrii de imagine și flux disponibili, fără parole.' -Source VideoProfiles -Write
        New-FieldCommand CompareVideo 'Compară video' 'Selectează un profil video și introdu numele copiei locale.' 'Fișier JSON din Backups\Video'
        New-FieldCommand RestoreVideo 'Restaurează parametru' 'Aplică valoarea din Copie pe profilul selectat. Poate întrerupe înregistrarea.' -Write -Source CompareVideo
        if($Edition -eq 'Full' -and $list.Count -gt 1){
            $destinations=($list|Where-Object IP -ne $device.IP|ForEach-Object {$_.IP}) -join ', '
            New-FieldCommand ClonePlan 'Pregătește clonare' "Sursă $($device.IP). Verifică parametrul selectat pe $destinations cu același cont. Confirmă că administrezi toate destinațiile. Nu scrie pe camere." -Source 'Imaging|Encoding' -Write
            New-FieldCommand CloneOne 'Aplică pe destinație' 'Copiază numai parametrul selectat. Verifică IP-ul și profilul. Poate întrerupe înregistrarea.' -Source ClonePlan -Write
        }
        New-FieldCommand Align 'Încadrare · JPEG' 'Imagine, grilă, zoom și arhivă globală ONVIF.' -Local {Show-FieldMonitor}
        if($Edition -eq "Full"){
        New-FieldCommand Wall 'RTSP · Video Wall' 'Folosește selecția din listă. Canalele separate prin virgulă. Implicit subflux Dahua/Hikvision. Pentru alte modele: 1 /cale. Necesită VLC 3 x64.' 'Canal(e) și cale opțională' '1' -Local {param($arg)Start-VideoWall $list $arg}
        }
        New-FieldCommand Setup 'Instalare' 'Păstrează progresul pe MAC când acesta există.' -Local {Show-FieldInstall}
        New-FieldCommand Health 'NVR · HDD și canale' 'Citește inventarul de canale și starea stocării, dacă este publicată de recorder.'
        New-FieldCommand Archive 'Arhivă pe canal' 'Hikvision ISAPI • până la 100 de segmente pe fluxul principal. Orele sunt relative la ceasul PC.' 'Canal   •   ultimele ore' '1 6'
        New-FieldCommand Clock 'Verifică ora' 'Compară ora UTC ONVIF cu ora laptopului.'
        New-FieldCommand Sync 'Sincronizare UTC' "Schimbă ora la $($device.IP) numai în modul Manual. Verifică ora PC-ului și impactul asupra înregistrării înainte de a continua." -Write
        New-FieldCommand Estimate 'Optimizare bitrate' 'Compară consumul la patru rate de codare, pentru înregistrare continuă.' 'Camere   •   Kbps per cameră   •   zile' '8 4096 30'
        New-FieldCommand VideoProfiles 'Profiluri video' 'Identifică sursele și codoarele ONVIF Media 1.'
        New-FieldCommand Imaging 'Imagine ONVIF' 'Selectează un profil video pentru a citi luminozitatea, contrastul, saturația și claritatea.'
        New-FieldCommand Encoding 'Flux ONVIF' 'Selectează un profil video pentru a verifica limitele FPS și bitrate.'
        New-FieldCommand SetVideo 'Modifică parametrul' "Selectează o valoare din Imagine sau Flux ONVIF. Aplicarea pe $($device.IP) poate afecta mai multe profiluri și poate întrerupe înregistrarea." 'Valoare nouă' '' -Write -Source 'Imaging|Encoding'
        New-FieldCommand Image 'Imagine · codare' 'Deschide configurarea nativă pentru IR, WDR, expunere, rezoluție și codec.' -Local {$w.Close();Open-IntegratedWebConsole $device}
        New-FieldCommand Power 'Buget PoE și stocare' 'Calculează necesarul sistemului.' -Local {Show-CameraCapacity}
        if($Edition -eq "Full"){
        New-FieldCommand Network 'Rețea temporară' 'IP secundar pe adaptor static. Nu dezactivează DHCP.' -Local {Show-AliasDialog}
        }
    )
    $ctx=@{Root=$script:Root;Targets=$list;Device=$device;User=$script:UserBox.Text.Trim();Password=$script:PasswordBox.SecurePassword}
    $runner={
        param($root,$id,$entry,$row,$ctx)
        $ErrorActionPreference='Stop'
        foreach($file in 'CameraApi','OnvifEngine','InventoryEngine','VideoTuning','Optics','CameraDesk'){. (Join-Path $root "Core\$file.ps1")}
        Read-CameraDesk $id $entry $ctx $row
    }
    try{Show-CoreviaStation $window $script:Root "CCTV   /   $($device.IP)" $commands $runner $ctx -Check:$Check}finally{$ctx.Password.Dispose()}
}
function Remove-FieldAlias {
    if(!$script:FieldAlias){return}
    $a=$script:FieldAlias
    $current=Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $a.Index -PolicyStore ActiveStore -ErrorAction Stop|Where-Object {$_.IPAddress -eq $a.Address -and $_.PrefixLength -eq $a.Prefix -and $_.PrefixOrigin -eq 'Manual'}
    if($current){
        $nic=Get-NetAdapter -InterfaceIndex $a.Index -ErrorAction Stop
        if($nic.InterfaceGuid -ne $a.Guid){throw 'Adaptor schimbat. Verifică manual adresa secundară.'}
        $current|Remove-NetIPAddress -Confirm:$false -ErrorAction Stop
    }
    $script:FieldAlias=$null
}
function Show-AliasDialog([switch]$Check){
    $body=@'
<TextBlock Text="IP secundar temporar" Style="{StaticResource Section}"/>
<TextBlock Text="Alege un adaptor static. Nu se modifică gateway-ul, DNS-ul sau DHCP. Folosește o adresă rezervată laptopului, diferită de cea a camerei. Necesită administrator."/>
<DataGrid Name="Adapters" SelectionMode="Single" Height="155"/>
<TextBlock Text="IPv4 privat / prefix (exemplu: 192.168.1.250/24)"/>
<TextBox Name="Address"/>
<WrapPanel><Button Name="Add" Content="Adaugă temporar"/><Button Name="Remove" Content="Restabilește"/></WrapPanel>
<TextBlock Name="Info" Text="Eliminare la închiderea aplicației. După o oprire forțată verifică manual sau repornește Windows."/>
'@
    $w=New-CoreviaDarkWindow $window $script:Root 'Adaptor laptop' $body 680 570
    if($Check){$w.Show();$w.Close();return}
    $w.FindName('Adapters').ItemsSource=@(Get-NetAdapter -Physical|Where-Object Status -eq Up|Select-Object Name,ifIndex,MacAddress)
    if($script:FieldAlias){$w.FindName('Info').Text="Adresă adăugată: $($script:FieldAlias.Address)"}
    $w.FindName('Remove').Add_Click({try{Remove-FieldAlias;$w.FindName('Info').Text='Nu există adresă temporară activă.'}catch{$w.FindName('Info').Text=$_.Exception.Message}})
    $w.FindName('Add').Add_Click({
        try{
            if($script:FieldAlias){throw 'Restabilește mai întâi adresa precedentă.'}
            $sel=$w.FindName('Adapters').SelectedItem
            if(!$sel){throw 'Selectează adaptorul.'}
            $idx=$sel.ifIndex
            $nic=Get-NetAdapter -InterfaceIndex $idx -ErrorAction Stop
            $settings=Get-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction Stop
            if($settings.Dhcp -ne 'Disabled' -or $nic.MacAddress -ne $sel.MacAddress){throw 'Adaptor DHCP sau schimbat. Operație oprită.'}
            if($w.FindName('Address').Text.Trim() -notmatch '^((?:10\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)[0-9.]+)/(1[6-9]|2\d|30)$'){throw 'Adresă privată /16–/30 necesară.'}
            $addr=$Matches[1];$len=[int]$Matches[2]
            if(([ipaddress]$addr).ToString() -ne $addr -or !(Test-IPv4Value $addr) -or $addr -eq (Get-SelectedDevice).IP){throw 'Adresă invalidă sau identică dispozitivului.'}
            $num=ConvertTo-IPv4Number $addr
            $block=[math]::Pow(2,32-$len)
            if($num%$block -in 0,($block-1)){throw 'Adresă de rețea sau broadcast.'}
            if(@(Get-NetIPAddress -AddressFamily IPv4|Where-Object IPAddress -eq $addr).Count -or (Test-AddressConflict $addr)){throw 'Adresă deja utilizată.'}
            if([Corevia.FieldLanguage]::Show("Adaugi $addr/$len pe $($nic.Name)? Confirmă că IP-ul este liber.",'IP temporar','YesNo','Warning','No') -ne 'Yes'){return}
            $null=New-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4 -IPAddress $addr -PrefixLength $len -PolicyStore ActiveStore -ErrorAction Stop
            $script:FieldAlias=@{Index=$idx;Address=$addr;Prefix=$len;Guid=$nic.InterfaceGuid}
            $w.FindName('Info').Text="Adăugat $addr. Revino aici pentru eliminare."
        }catch{$w.FindName('Info').Text=$_.Exception.Message}
    })
    [void]$w.ShowDialog()
}
