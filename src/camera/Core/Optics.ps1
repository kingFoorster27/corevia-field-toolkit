function Get-VideoCapacity($Entry){
    if($Entry -notmatch '^(\d{1,3}) +(\d{1,2}(?:[.,]\d)?) +(\d{1,3}) +(H264|H265) +(\d{1,4}(?:[.,]\d{1,2})?)(?: +(\d{1,6}))?$'){throw 'Exemplu: 8 4 20 H265 6 4096'}
    $cams=[int]$Matches[1];$mp=[double]$Matches[2].Replace(',','.');$fps=[int]$Matches[3];$codec=$Matches[4];$tb=[double]$Matches[5].Replace(',','.');$rate=[int]$Matches[6]
    if(!$cams -or !$mp -or !$fps -or !$tb){throw 'Introdu valori pozitive.'}
    if(!$rate){$rate=[math]::Round($mp*$fps*$(if($codec -eq 'H265'){38}else{65}))}
    $rows=foreach($factor in .7,1,1.3){
        $kb=[math]::Max(1.0,[math]::Round($rate*$factor))
        [pscustomobject]@{MP=$mp;FPS=$fps;Codec=$codec;Kbps=$kb;TotalMbps=[math]::Round($kb*$cams/1000,1);Zile=[math]::Round($tb*.90*8e9/($kb*$cams*86400.0),1)}
    }
    @{Rows=$rows;Message='Continuu, fără audio, 10% rezervă, bitrate ±30%. Fără Kbps măsurat folosim o ipoteză de 38/65 Kbps per MP și FPS, nu o valoare garantată.'}
}
function Get-PlanAddresses($Base,$Inventory,$Reservations){
    if($Base -notmatch '^(\d{1,3}\.\d{1,3}\.\d{1,3})\.\d{1,3}$'){throw 'Adresă IPv4 necesară.'}
    $prefix=$Matches[1]
    $groups=@{}
    foreach($d in $Inventory){
        if($d.IP -like "$prefix.*"){$groups[$d.IP]=@($groups[$d.IP])+@($d)}
    }
    foreach($n in 1..254){
        $ip="$prefix.$n"
        $units=@($groups[$ip]|Where-Object {$_})
        $macs=@($units|Where-Object {$_.MAC -match '^[\da-f]{2}[:-]'}|ForEach-Object {$_.MAC.Replace('-',':')}|Select-Object -Unique)
        $state=if($macs.Count -gt 1){'Conflict'}elseif($units.Count){'Ocupată'}elseif($ip -in $Reservations){'Rezervată'}else{'Neobservată'}
        [pscustomobject]@{IP=$ip;Stare=$state;Nr=$n}
    }
}
function Show-AddressGrid($device,[switch]$Check){
    $body=@'
<TextBlock Text="PLAN /24   ·   Verde: neobservată, nu înseamnă liberă. Albastru: detectată. Roșu: MAC-uri diferite. Auriu: rezervată manual în sesiune."/>
<TextBlock Text="Clic pe o adresă neobservată pentru rezervare. Repetă pentru eliberare. Nicio comandă nu este trimisă."/>
<WrapPanel Name="Tiles"/>
'@
    $dialog=New-CoreviaDarkWindow $window $script:Root 'Plan IP' $body 1030 730
    $colors=@{Conflict='#A52349';Ocupată='#23559A';Rezervată='#875817';Neobservată='#116454'}
    $addresses=@(Get-PlanAddresses $device.IP $script:AllDevices @($script:Reservations.Keys))
    foreach($a in $addresses){
        $tile=[Windows.Controls.Button]::new()
        $tile.Tag=$a;$tile.Content=[string]$a.Nr;$tile.Width=49;$tile.Padding='3,6';$tile.Margin=3
        $tile.Background=$colors[$a.Stare];$tile.ToolTip="$($a.IP) • $($a.Stare)"
        $tile.Add_Click({param($source,$evt)
            $item=$source.Tag
            if($item.Stare -eq 'Rezervată'){$script:Reservations.Remove($item.IP);$item.Stare='Neobservată'}
            elseif($item.Stare -eq 'Neobservată'){$script:Reservations[$item.IP]=$true;$item.Stare='Rezervată'}
            $source.Background=$colors[$item.Stare];$source.ToolTip="$($item.IP) • $($item.Stare)"
        })
        [void]$dialog.FindName('Tiles').Children.Add($tile)
    }
    if($Check){$dialog.Width=610;$dialog.Height=395;$dialog.Show();$dialog.UpdateLayout();$dialog.Close();return}
    [void]$dialog.ShowDialog()
}
function Get-Sharpness($Image){
    $imageGray=[Windows.Media.Imaging.FormatConvertedBitmap]::new($Image,[Windows.Media.PixelFormats]::Gray8,$null,0)
    $dx=[math]::Min(96,$Image.PixelWidth);$dy=[math]::Min(64,$Image.PixelHeight)
    if($dx -lt 3 -or $dy -lt 3){return '—'}
    $rect=[Windows.Int32Rect]::new([int](($Image.PixelWidth-$dx)/2),[int](($Image.PixelHeight-$dy)/2),$dx,$dy)
    $bytes=[byte[]]::new($dx*$dy)
    $imageGray.CopyPixels($rect,$bytes,$dx,0)
    $sum=0;$count=0
    for($y=1;$y -lt $dy-1;$y+=2){
        for($x=1;$x -lt $dx-1;$x+=2){
            $i=$y*$dx+$x
            $sum+=[math]::Abs(4*[int]$bytes[$i]-$bytes[$i-1]-$bytes[$i+1]-$bytes[$i-$dx]-$bytes[$i+$dx])
            $count++
        }
    }
    [math]::Round($sum/$count,2)
}
function Get-VideoIdentity($Device,$User,$Password){
    $info=Get-OnvifDeviceInformation -Address $Device.IP -User $User -Password $Password -Endpoint (Get-OnvifEndpointForDevice $Device)
    if(!$info.Serie -or $info.Serie -in 'Necunoscut','—','0'){throw 'Lipsește seria pentru identificarea echipamentului.'}
    "$($info.Producător) / $($info.Model) / $($info.Serie)"
}
function Read-VideoCopy($D,$User,$Pass,$Selected,$Root){
    $name=Get-VideoIdentity $D $User $Pass
    $video=@()
    foreach($group in 'Imaging','Encoding'){
        try{$video+=@( (Invoke-VideoTuning $D $User $Pass $group '' $Selected).Rows )}
        catch{if($_.Exception.Message -notmatch 'indisponibil|nu publică|neacceptat|nu sunt publicați'){throw}}
    }
    if(!$video.Count){throw 'Profil fără valori exportabile.'}
    $dir=Join-Path $Root 'Backups\Video'
    [void][IO.Directory]::CreateDirectory($dir)
    $path=Join-Path $dir ((Get-Date -Format yyyyMMdd-HHmmssfff)+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.json')
    [IO.File]::WriteAllText($path,(@{Identity=$name;Values=$video}|ConvertTo-Json -Depth 5))
    @{Rows=$video;Message="Copie parametri video, fără parole: $path"}
}
function Compare-VideoCopy($D,$User,$Pass,$Selected,$Root,$Entry){
    if($Entry -notmatch '^\d{8}-\d{9}-[0-9a-f]{6}\.json$'){throw 'Introdu numai numele fișierului din Backups\Video.'}
    $path=Join-Path $Root "Backups\Video\$Entry"
    $backup=[IO.File]::ReadAllText($path)|ConvertFrom-Json
    $name=Get-VideoIdentity $D $User $Pass
    if($name -cne $backup.Identity){throw 'Seria sau modelul nu corespund copiei.'}
    $rows=@(foreach($group in 'Imaging','Encoding'){
        $set=if($group -eq 'Imaging'){'Imagine'}else{'Flux'}
        $values=@($backup.Values|Where-Object Grup -eq $set)
        if(!$values.Count){continue}
        $current=(Invoke-VideoTuning $D $User $Pass $group '' $Selected).Rows
        foreach($row in $current){
            $old=@($values|Where-Object {$_.Cheie -ceq $row.Cheie -and $_.Profil -ceq $row.Profil -and $_.Codor -ceq $row.Codor -and $_.Sursă -ceq $row.Sursă})
            if($old.Count -eq 1 -and $old[0].Acum -ne $row.Acum){
                $row|Add-Member NoteProperty Copie ([double]$old[0].Acum)
                $row|Add-Member NoteProperty Identitate $name
                $row
            }
        }
    })
    @{Rows=$rows;Message='Diferențe compatibile pentru profilul selectat. Selectează un rând pentru restaurare.'}
}
function Read-ClonePlan($Ctx,$Selected,$User,$Pass){
    $targets=@($Ctx.Targets|Where-Object {$_.IP -ne $Ctx.Device.IP})
    if(!$targets.Count -or $targets.Count -gt 12){throw 'Selectează în inventar sursa și 1–12 destinații autorizate cu același cont.'}
    $rows=@(foreach($d in $targets){
        $identity=Get-VideoIdentity $d $User $Pass
        $profiles=(Invoke-VideoTuning $d $User $Pass VideoProfiles '' $null).Rows
        foreach($p in $profiles){
            $group=if($Selected.Grup -eq 'Imagine'){'Imaging'}else{'Encoding'}
            $current=(Invoke-VideoTuning $d $User $Pass $group '' $p).Rows
            $match=$current|Where-Object Cheie -ceq $Selected.Cheie|Select-Object -First 1
            if(!$match -or $Selected.Acum -lt $match.Min -or $Selected.Acum -gt $match.Max -or $match.Acum -eq $Selected.Acum){continue}
            $match|Add-Member NoteProperty Destinație $d.IP
            $match|Add-Member NoteProperty Identitate $identity
            $match|Add-Member NoteProperty Copie $Selected.Acum
            $match
        }
    })
    @{Rows=$rows;Message='Doar destinații compatibile cu diferențe. Confirmă individual profilul și parametrul, nu se copiază parole sau adrese.'}
}
function Invoke-VideoTransfer($Ctx,$Selected,$User,$Pass,$Clone){
    $device=$Ctx.Device
    if($Clone){
        $targets=@($Ctx.Targets|Where-Object {$_.IP -eq $Selected.Destinație -and $_.IP -ne $device.IP})
        if($targets.Count -ne 1){throw 'Destinație ambiguă.'}
        $device=$targets[0]
    }
    if((Get-VideoIdentity $device $User $Pass) -cne $Selected.Identitate){throw 'Dispozitiv schimbat.'}
    Invoke-VideoTuning $device $User $Pass SetVideo ([string]$Selected.Copie) $Selected
}

function Get-HealthFields($Vendor,[string]$Content){
    if($Vendor -eq 'Hikvision'){
        $xml=[xml]$Content
        foreach($node in $xml.SelectNodes('//*[not(*)]')){
            if($node.LocalName -in 'deviceUpTime','uptime','temperature','temperatureUnit','cpuTemperature','hddStatus','sdCardStatus','capacity','freeSpace','status'){
                "$($node.LocalName): $($node.InnerText)"
            }
        }
    }else{
        foreach($line in $Content -split '\r?\n'){
            if($line -match '(?:^|\.)(uptime|runTime|deviceUpTime|cpuTemperature|temperature|sdCardStatus|Health|State|TotalBytes|UsedBytes)=([^=]{1,60})$'){
                "$($Matches[1]): $($Matches[2])"
            }
        }
    }
}
function Get-CctvVitals($D,$User,$Pass){
    $proto=if($D.PSObject.Properties['HTTPS'] -and $D.HTTPS){'https'}else{'http'}
    $paths=switch($D.Producator){
        'Hikvision'{'/ISAPI/System/status';'/ISAPI/ContentMgmt/Storage'}
        'Dahua'{'/cgi-bin/magicBox.cgi?action=getSystemInfo';'/cgi-bin/storageDevice.cgi?action=getDeviceAllInfo'}
        default{return}
    }
    foreach($path in $paths){
        try{
            $response=Invoke-CameraRequest GET ("{0}://{1}{2}" -f $proto,$D.IP,$path) $User $Pass
            Get-HealthFields $D.Producator $response.Body|Select-Object -First 12
        }catch{
            if($_.Exception.Message -match 'HTTP (401|403)'){throw 'Acces refuzat la starea dispozitivului.'}
        }
    }
}
