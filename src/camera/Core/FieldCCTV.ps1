function Get-ArchiveRange($Device,$User,$Password){
    $auth=@{Address=$Device.IP;User=$User;Password=$Password}
    $ns='http://www.onvif.org/ver10/search/wsdl'
    $list=Invoke-OnvifSoap @auth -Endpoint (Get-OnvifEndpointForDevice $Device) -Action 'http://www.onvif.org/ver10/device/wsdl/GetServices' -Body '<tds:GetServices><tds:IncludeCapability>false</tds:IncludeCapability></tds:GetServices>'
    $address=$list.Xml.SelectSingleNode("//*[local-name()='Service'][*[local-name()='Namespace']='$ns']/*[local-name()='XAddr']")
    if(!$address){return 'Serviciul ONVIF Search nu este publicat. Verifică arhiva în interfața web.'}
    Assert-CameraEndpoint -Address $Device.IP -Endpoint $address.InnerText
    $r=Invoke-OnvifSoap @auth -Endpoint $address.InnerText -Action "$ns/GetRecordingSummary" -Body '<tse:GetRecordingSummary xmlns:tse="http://www.onvif.org/ver10/search/wsdl"/>'
    $num=Get-OnvifNodeText $r.Xml 'NumberRecordings' ''
    if($num -notmatch '^\d+$'){throw 'Sumar incomplet.'}
    if([long]$num -eq 0){return 'Dispozitivul raportează 0 înregistrări ONVIF.'}
    $from=[Xml.XmlConvert]::ToDateTimeOffset((Get-OnvifNodeText $r.Xml 'DataFrom' ''))
    $until=[Xml.XmlConvert]::ToDateTimeOffset((Get-OnvifNodeText $r.Xml 'DataUntil' ''))
    if($until -lt $from){throw 'Interval invalid.'}
    return ('{0} înregistrări   /   {1:dd.MM.yyyy HH:mm} → {2:dd.MM.yyyy HH:mm} (ora PC)   /   {3:N1} zile' -f $num,$from.LocalDateTime,$until.LocalDateTime,($until-$from).TotalDays)
}

function Get-FieldFrame($Device,$User,$Password,[ValidateRange(1,256)][int]$Channel){
    $uri=switch($Device.Producator){
        Dahua {"http://$($Device.IP)/cgi-bin/snapshot.cgi?channel=$Channel"}
        Hikvision {"http://$($Device.IP)/ISAPI/Streaming/channels/$($Channel)01/picture"}
        default {
            if($Channel -ne 1){throw 'Disponibil doar primul profil ONVIF.'}
            Get-OnvifSnapshotUri -Address $Device.IP -Endpoint (Get-OnvifEndpointForDevice $Device) -User $User -Password $Password
        }
    }
    Assert-CameraEndpoint -Address $Device.IP -Endpoint $uri
    $bytes=Invoke-CameraBinaryRequest -Uri $uri -User $User -Password $Password
    if($bytes.Length -lt 4 -or $bytes[0] -ne 255 -or $bytes[1] -ne 216){throw 'JPEG indisponibil.'}
    return [pscustomobject]@{Bytes=$bytes}
}

function Show-FieldMonitor([switch]$Check){
    $device=Get-SelectedDevice
    if(!$Check -and !$device){[void][Corevia.FieldLanguage]::Show('Selectează dispozitivul și completează datele de conectare în Configurare.');return}
    $content=@'
<TextBlock Name="Target" Style="{StaticResource Section}"/>
<TextBlock Text="Cadre JPEG periodice, fără salvare. Dahua și Hikvision: canal selectabil. Alte modele: primul profil ONVIF."/>
<WrapPanel><TextBlock Text="Canal" VerticalAlignment="Center"/><TextBox Name="Channel" Text="1" Width="65"/>
<TextBlock Text="Interval (2–60 s)" VerticalAlignment="Center"/><TextBox Name="Period" Text="5" Width="65"/>
<Button Name="Live" Content="Pornește"/><Button Name="Halt" Content="Oprește"/><Button Name="Search" Content="Verifică arhiva"/></WrapPanel>
<TextBlock Name="FocusMetric" Text="Claritate centrală · compară aceeași scenă la lumină constantă."/>
<TextBlock Name="Feedback" Foreground="#55E5C5"/>
<WrapPanel><Button Name="GridMode" Content="Grilă"/><Button Name="Wide" Content="Extinde"/><TextBlock Text="Zoom" VerticalAlignment="Center"/><Slider Width="180" Minimum="1" Maximum="4" Value="1" Name="Magnify" VerticalAlignment="Center"/></WrapPanel>
<Grid Name="StageVideo" Height="330" ClipToBounds="True" Background="#030B14"><Image Name="Preview" Stretch="Uniform" RenderTransformOrigin=".5,.5"><Image.RenderTransform><ScaleTransform ScaleX="{Binding Value,ElementName=Magnify}" ScaleY="{Binding Value,ElementName=Magnify}"/></Image.RenderTransform></Image>
<Viewbox Name="Lines" Stretch="Fill" IsHitTestVisible="False" Visibility="Collapsed"><Canvas Width="900" Height="600"><Path Stroke="#B8FFFFFF" StrokeThickness="1.5" Data="M300,0V600 M600,0V600 M0,200H900 M0,400H900"/></Canvas></Viewbox></Grid>
<Border Style="{StaticResource Block}"><StackPanel><TextBlock Text="ARHIVĂ    /    ONVIF SEARCH" Style="{StaticResource Section}"/>
<TextBlock Name="Range" Text="Intervalul este global. Nu confirmă continuitatea sau redarea pe fiecare canal."/></StackPanel></Border>
'@
    $w=New-CoreviaDarkWindow $window $script:Root 'Monitor CCTV' $content
    if($Check){$w.Width=600;$w.Height=380;$w.Show();$w.UpdateLayout();$w.Close();return}
    $w.FindName('GridMode').Add_Click({$g=$w.FindName('Lines');$g.Visibility=if($g.IsVisible){'Collapsed'}else{'Visible'}})
    $w.FindName('Wide').Add_Click({
        if($w.WindowState -eq 'Maximized'){$w.WindowState='Normal';$w.FindName('StageVideo').Height=330}
        else{$w.WindowState='Maximized';$w.FindName('StageVideo').Height=[math]::Max(300.0,[Windows.SystemParameters]::WorkArea.Height-300)}
    })
    $w.FindName('Target').Text="$($device.Producator)   /   $($device.IP)"
    $state=@{mode='';job=$null;next=[datetime]::MinValue;closing=$false;channel=1;period=5}
    $pool=[RunspaceFactory]::CreateRunspacePool(1,1)
    $pool.Open()
    $timer=[Windows.Threading.DispatcherTimer]::new()
    $timer.Interval=[timespan]::FromMilliseconds(180)
    $start={
        param($sender,$eventArgs)
        $feedback=$w.FindName('Feedback')
        if($state.job){return}
        if(!$script:UserBox.Text.Trim() -or !$script:PasswordBox.SecurePassword.Length){$feedback.Text='Completează utilizatorul și parola în Configurare.';return}
        if($sender.Name -eq 'Live'){
            $ch=0;$sec=0
            if(![int]::TryParse($w.FindName('Channel').Text,[ref]$ch) -or $ch -notin 1..256 -or ![int]::TryParse($w.FindName('Period').Text,[ref]$sec) -or $sec -notin 2..60){$feedback.Text='Canal 1–256 și interval 2–60 secunde.';return}
            $state.channel=$ch;$state.period=$sec
            $w.FindName('Preview').Source=$null
        }
        $state.mode=$sender.Name;$state.next=[datetime]::MinValue
        foreach($key in 'Live','Search','Channel','Period'){$w.FindName($key).IsEnabled=$false}
        $feedback.Text='Se conectează…';$timer.Start()
    }
    $w.FindName('Live').Add_Click($start);$w.FindName('Search').Add_Click($start)
    $w.FindName('Halt').Add_Click({$state.mode='';$w.FindName('Feedback').Text='Monitor oprit.';$w.FindName('Preview').Source=$null})
    $w.Add_Closing({param($sender,$evt)
        $state.mode=''
        if($state.job){
            $evt.Cancel=$true;$state.closing=$true
            $w.FindName('Feedback').Text='Se închide conexiunea…'
        }else{$timer.Stop()}
    })
    $timer.Add_Tick({
        $feedback=$w.FindName('Feedback')
        try{
            if($state.job){
                if(!$state.handle.IsCompleted){return}
                try{
                    $result=$state.job.EndInvoke($state.handle)[0]
                    if($state.mode -eq 'Search'){
                        $w.FindName('Range').Text="$result   •   Sumar global, fără verificare pe canal."
                        $feedback.Text='Verificare terminată.';$state.mode=''
                    }elseif($state.mode){
                        $width=[int]$result.W;$height=[int]$result.H
                        if($width -lt 1 -or $height -lt 1 -or $width -gt 960 -or $height -gt 960){throw 'Dimensiuni invalide.'}
                        $pixels=[Convert]::FromBase64String($result.Pixels)
                        if($pixels.Length -ne $width*$height*4){throw 'Cadru incomplet.'}
                        $img=[Windows.Media.Imaging.BitmapSource]::Create($width,$height,96,96,[Windows.Media.PixelFormats]::Bgr32,$null,$pixels,$width*4)
                        $img.Freeze();$w.FindName('Preview').Source=$img
                        $w.FindName('FocusMetric').Text="Claritate centrală: $(Get-Sharpness $img)   •   mai mare = contururi mai pronunțate, inclusiv zgomot"
                        $state.next=[datetime]::Now.AddSeconds($state.period)
                        $feedback.Text="Ultimul cadru: $(Get-Date -Format HH:mm:ss)   /   canal $($state.channel)"
                    }
                }finally{$state.job.Dispose();$state.job=$null;$state.handle=$null}
            }
            if($state.mode -and [datetime]::Now -ge $state.next){
                $ps=[powershell]::Create();$ps.RunspacePool=$pool
                try{
                    [void]$ps.AddScript({
                        param($root,$target,$mode,$ch,$user,$secret)
                        $ErrorActionPreference='Stop'
                        foreach($file in 'OnvifEngine','InventoryEngine','FieldCCTV'){. (Join-Path $root "Core\$file.ps1")}
                        try{
                            $pass=[Net.NetworkCredential]::new('',$secret).Password
                            if($mode -eq 'Search'){Get-ArchiveRange $target $user $pass}else{
                                . (Join-Path $root 'Core\Guard.ps1')
                                $frame=Get-FieldFrame $target $user $pass $ch
                                if($frame.Bytes.Length -gt 16MB){throw 'JPEG prea mare.'}
                                Invoke-CoreviaModule Frame @{Jpeg=[Convert]::ToBase64String($frame.Bytes)} 12
                            }
                        }finally{$secret.Dispose();$pass=$null}
                    },$true).AddArgument($script:Root).AddArgument($device).AddArgument($state.mode).AddArgument($state.channel).AddArgument($script:UserBox.Text.Trim()).AddArgument($script:PasswordBox.SecurePassword)
                    $state.handle=$ps.BeginInvoke();$state.job=$ps
                }catch{$ps.Dispose();throw}
            }
        }catch{
            if($state.mode -eq 'Search'){$w.FindName('Range').Text='Sumar indisponibil sau invalid. Verifică serviciile ONVIF și ora dispozitivului.'}
            if($state.mode){$feedback.Text='Citire oprită. Verifică accesul, canalul și compatibilitatea.'}
            $state.mode=''
        }
        if(!$state.mode -and !$state.job){
            $timer.Stop()
            foreach($key in 'Live','Search','Channel','Period'){$w.FindName($key).IsEnabled=$true}
            if($state.closing){$w.Close()}
        }
    })
    try{[void]$w.ShowDialog()}finally{$timer.Stop();$pool.Dispose()}
}

function Get-UpsEstimate([double]$Volts,[double]$Ah,[int]$Count,[double]$LoadW,[double]$LimitW,[double]$Efficiency,[double]$Usable){
    foreach($v in $Volts,$Ah,$Count,$LoadW,$LimitW,$Efficiency,$Usable){
        if(!($v -gt 0 -and $v -le 100000)){throw 'Introdu numere pozitive valide.'}
    }
    if($Efficiency -gt 100 -or $Usable -gt 100){throw 'Procentele nu pot depăși 100%.'}
    if($LoadW -gt $LimitW){throw 'Suprasarcină: consumul depășește puterea activă a UPS-ului.'}
    $wh=$Volts*$Ah*$Count*$Efficiency*$Usable/10000
    [pscustomobject]@{Wh=$wh;Minutes=60*$wh/$LoadW;Percent=100*$LoadW/$LimitW}
}

function Show-FieldUps([switch]$Check){
    $fields='Tensiune / baterie (V)','Capacitate / baterie (Ah)','Baterii identice (buc.)','Consum total (W)','Putere maximă UPS (W)','Randament (%)','Capacitate utilizabilă (%)'
    $defaults=12,9,2,80,600,85,75
    $content='<TextBlock Text="Dimensionare orientativă" Style="{StaticResource Section}"/><TextBlock Text="Include NVR, switch, camere PoE și router. Nu aduna camerele de două ori dacă ai măsurat consumul total la priză. Valorile inițiale sunt exemple."/><WrapPanel>'
    for($i=0;$i -lt $fields.Count;$i++){
        $content+='<StackPanel Width="206" Margin="4,7"><TextBlock Text="'+$fields[$i]+'"/><TextBox Name="U'+$i+'" Text="'+$defaults[$i]+'"/></StackPanel>'
    }
    $content+='</WrapPanel><Button Name="Calculate" Content="Calculează autonomia" HorizontalAlignment="Left"/><Border Style="{StaticResource Block}"><TextBlock Name="Estimate" FontSize="18"/></Border><TextBlock Text="Estimare liniară în Wh. Pentru autonomie garantată verifică graficul de descărcare al producătorului la sarcina reală. Folosește W, nu VA."/>'
    $w=New-CoreviaDarkWindow $window $script:Root 'Autonomie UPS' $content 740 550
    $calculate={
        try{
            $values=foreach($i in 0..6){
                $v=$w.FindName("U$i").Text.Trim().Replace(',','.')
                if($v -notmatch '^\d{1,6}(\.\d{1,3})?$' -or ($i -eq 2 -and $v.Contains('.'))){throw "Verifică: $($fields[$i])"}
                [double]$v
            }
            $data=Get-UpsEstimate @values
            $w.FindName('Estimate').Text='≈ {0:N0} min   /   {1:N1} Wh   /   sarcină {2:N0}%' -f $data.Minutes,$data.Wh,$data.Percent
        }catch{$w.FindName('Estimate').Text=$_.Exception.Message}
    }
    $w.FindName('Calculate').Add_Click($calculate)
    & $calculate
    if($Check){if($w.FindName('Estimate').Text -notmatch '103 min'){throw $w.FindName('Estimate').Text};$w.Show();$w.Close();return}
    [void]$w.ShowDialog()
}

function Show-FieldInstall([switch]$Check){
    $device=Get-SelectedDevice
    $key=if($device){Get-WebSessionKey $device}else{'Planificare'}
    $steps='Verifică alimentarea, bugetul PoE și legătura fizică.','Identifică dispozitivul după MAC. Izolează echipamentele cu IP implicit identic.','Activează echipamentul și configurează parola unică și recuperarea.','Verifică IP-ul liber, masca, gateway-ul și DNS. Aplică din Configurare.','Setează regiunea, fusul orar, ora de vară și sincronizarea NTP.','Verifică imaginea, focalizarea și iluminarea IR.','Confirmă stocarea, programul și redarea pe fiecare canal.'
    if(!$script:InstallChecks.ContainsKey($key)){$script:InstallChecks[$key]=[bool[]]::new($steps.Count)}
    $flags=$script:InstallChecks[$key]
    $content=@'
<TextBlock Name="Stage" Style="{StaticResource Section}"/>
<ProgressBar Name="Percent" Height="6" Foreground="#55E5C5" Background="#203D56" BorderThickness="0"/>
<StackPanel Name="Steps" Margin="0,10"/>
<TextBlock Text="Simulare rețea   /   nu modifică echipamentul" Style="{StaticResource Section}"/>
<WrapPanel><StackPanel><TextBlock Text="Adresă IP"/><TextBox Name="Address" Width="155"/></StackPanel><StackPanel><TextBlock Text="Mască"/><TextBox Name="Mask" Width="155"/></StackPanel><StackPanel><TextBlock Text="Gateway"/><TextBox Name="Gateway" Width="155"/></StackPanel><Button Name="Validate" Content="Verifică" VerticalAlignment="Bottom"/></WrapPanel>
<TextBlock Name="Result"/>
<WrapPanel><Button Name="Capacity" Content="Dimensionare NVR"/><Button Name="Ups" Content="Autonomie UPS"/><Button Name="OpenLive" Content="Live și arhivă"/></WrapPanel>
<TextBlock Text="Bifele sunt manuale și se păstrează doar în sesiunea curentă, pe adresa IP selectată."/>
'@
    $w=New-CoreviaDarkWindow $window $script:Root 'Asistent instalare' $content 800 685
    $refresh={
        $count=@($flags | Where-Object {$_}).Count
        $w.FindName('Percent').Value=100*$count/$steps.Count
        $w.FindName('Stage').Text="$key    /    $count din $($steps.Count) pași confirmați"
    }
    for($i=0;$i -lt $steps.Count;$i++){
        $box=[Windows.Controls.CheckBox]::new();$box.Margin='4,7';$box.Tag=$i;$box.IsChecked=$flags[$i]
        $label=[Windows.Controls.TextBlock]::new();$label.Text=$steps[$i];$label.TextWrapping='Wrap';$label.Foreground='#DBEEFC'
        $box.Content=$label
        $box.Add_Click({param($source,$evt)$flags[$source.Tag]=$source.IsChecked;& $refresh})
        [void]$w.FindName('Steps').Children.Add($box)
    }
    & $refresh
    $w.FindName('Address').Text=$script:IpBox.Text;$w.FindName('Mask').Text=$script:MaskBox.Text;$w.FindName('Gateway').Text=$script:GatewayBox.Text
    $w.FindName('Validate').Add_Click({
        try{
            Assert-NetworkSettings -Address $w.FindName('Address').Text -Mask $w.FindName('Mask').Text -Gateway $w.FindName('Gateway').Text
            $w.FindName('Result').Text='Parametri valizi. Disponibilitatea IP-ului nu a fost verificată.'
        }catch{$w.FindName('Result').Text=$_.Exception.Message}
    })
    $w.FindName('Capacity').Add_Click({Show-CameraCapacity})
    $w.FindName('Ups').Add_Click({Show-FieldUps})
    $w.FindName('OpenLive').Add_Click({Show-FieldMonitor})
    if($Check){$w.Width=600;$w.Height=380;$w.Show();$w.UpdateLayout();$w.Close();return}
    [void]$w.ShowDialog()
}
