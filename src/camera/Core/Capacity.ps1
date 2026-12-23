function Measure-CameraCapacity([hashtable]$Values){
    $v=@{}
    foreach($key in 'Cameras','Rate','Days','Hours','Capacity','Reserve','Watts','Budget','Link'){
        $str=([string]$Values[$key]).Trim().Replace(',','.')
        if($str -notmatch '^[0-9]{1,6}(\.[0-9]{1,4})?$'){throw 'Introdu numere pozitive, cu punct sau virgulă pentru zecimale.'}
        $v[$key]=[double]::Parse($str,[Globalization.CultureInfo]::InvariantCulture)
        if(!$v[$key] -and $key -notin 'Reserve','Watts','Budget'){throw 'Numărul de camere, bitrate-ul, perioada și capacitățile trebuie să fie pozitive.'}
    }
    if($v.Cameras -ne [Math]::Floor($v.Cameras) -or $v.Cameras -gt 4096){throw 'Introdu un număr întreg între 1 și 4096 de camere.'}
    if($v.Hours -gt 24 -or $v.Reserve -gt 100){throw 'Maximum 24 ore pe zi și 100% marjă suplimentară.'}
    $factor=1+$v.Reserve/100
    $rate=$v.Cameras*$v.Rate
    $daily=$rate*$v.Hours*3600/8/1000000
    $need=$daily*$factor*$v.Days
    $poe=$v.Watts*$v.Cameras*$factor
    $alerts=@(
        if($need -gt $v.Capacity){"Stocare insuficientă: mai trebuie {0:N3} TB." -f ($need-$v.Capacity)}
        if($poe -gt $v.Budget){"Buget PoE depășit cu {0:N1} W." -f ($poe-$v.Budget)}
        if($rate*$factor -gt $v.Link){"Capacitatea NVR este depășită cu {0:N1} Mbps." -f ($rate*$factor-$v.Link)}
    )
    [pscustomobject]@{
        TB=$need;Retention=$v.Capacity/($daily*$factor);Power=$poe;Mbps=$rate*$factor;Alerts=$alerts
        Summary=(@(
            "$($v.Cameras) camere × $($v.Rate) Mbps   /   $($v.Hours) h pe zi   /   marjă $($v.Reserve)%"
            ('Stocare: {0:N3} TB pentru {1} zile   •   {2:N2} GB/zi fără marjă' -f $need,$v.Days,($daily*1000))
            ('Retenție estimată: {0:N1} zile pe {1} TB utili' -f ($v.Capacity/($daily*$factor)),$v.Capacity)
            ('Intrare NVR: {0:N1} / {1} Mbps   •   PoE: {2:N1} / {3} W' -f ($rate*$factor),$v.Link,$poe,$v.Budget)
            if($alerts.Count){$alerts}else{'În limitele bugetelor introduse.'}
        ) -join [Environment]::NewLine)
    }
}
function Show-CameraCapacity([switch]$Check){
    $xml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Corevia / Dimensionare CCTV" WindowStartupLocation="CenterOwner" Width="770" Height="625" MinWidth="400" MinHeight="320" Background="#08111B" Foreground="#EAF5FF" FontFamily="Segoe UI" FontSize="13">
<Window.Resources><!--THEME--></Window.Resources>
<ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="20">
<TextBlock Text="COREVIA    /    DIMENSIONARE NVR" FontFamily="Bahnschrift" FontSize="20" Foreground="#47E4C0"/>
<TextBlock Text="Estimare locală pentru camere cu aceleași setări. Folosește bitrate-ul mediu total și consumul maxim cu IR. Marja se adaugă la stocare, trafic și consum." TextWrapping="Wrap" Foreground="#A9C6D9" Margin="0,8,0,14"/>
<WrapPanel Name="Fields">
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Camere" Margin="0,0,0,5"/><TextBox Name="Cameras" Text="1" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Mbps / cameră" Margin="0,0,0,5"/><TextBox Name="Rate" Text="4" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Zile dorite" Margin="0,0,0,5"/><TextBox Name="Days" Text="30" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Ore înregistrate / zi" Margin="0,0,0,5"/><TextBox Name="Hours" Text="24" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Stocare utilă (TB)" Margin="0,0,0,5"/><TextBox Name="Capacity" Text="8" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Marjă suplimentară (%)" Margin="0,0,0,5"/><TextBox Name="Reserve" Text="15" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Consum maxim / cameră (W)" Margin="0,0,0,5"/><TextBox Name="Watts" Text="10" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Buget PoE disponibil (W)" Margin="0,0,0,5"/><TextBox Name="Budget" Text="120" MaxLength="11"/></StackPanel>
<StackPanel Margin="0,0,12,10" Width="219"><TextBlock Text="Capacitate intrare NVR (Mbps)" Margin="0,0,0,5"/><TextBox Name="Link" Text="80" MaxLength="11"/></StackPanel>
</WrapPanel>
<Border CornerRadius="5" Background="#102A3D" Padding="14" Margin="0,4,0,14"><TextBlock Name="Preview" TextWrapping="Wrap" LineHeight="22"/></Border>
<WrapPanel><Button Name="CopyPlan" Content="Copiază estimarea" Style="{StaticResource Primary}" Margin="0,0,12,6"/><Button Name="ClosePlan" Content="Închide" IsCancel="True" Margin="0,0,12,6"/></WrapPanel>
<TextBlock Text="TB și GB zecimali. Orele afectează stocarea, nu consumul ori traficul simultan. Verifică separat puterea maximă pe port și variațiile bitrate-ului." TextWrapping="Wrap" Foreground="#A9C6D9"/>
</StackPanel></ScrollViewer></Window>
'@
    $dialog=[Windows.Markup.XamlReader]::Parse($xml.Replace('<!--THEME-->',$theme))
    $dialog.Owner=$window;Set-CoreviaWindowIcon $dialog
    $dialog.Width=[math]::Min($dialog.Width,[Windows.SystemParameters]::WorkArea.Width-12)
    $dialog.Height=[math]::Min($dialog.Height,[Windows.SystemParameters]::WorkArea.Height-12)
    $dialog.FindName('Cameras').Text=[string][math]::Max(1,$script:DevicesGrid.SelectedItems.Count)
    $preview=$dialog.FindName('Preview');$copy=$dialog.FindName('CopyPlan')
    $update={
        $params=@{}
        foreach($stack in $dialog.FindName('Fields').Children){$box=$stack.Children[1];$params[$box.Name]=$box.Text}
        try{
            $result=Measure-CameraCapacity $params
            $preview.Text=$result.Summary
            $preview.Foreground=if($result.Alerts.Count){'#FFD287'}else{'#90EFDC'}
            $copy.IsEnabled=$true
        }catch{$copy.IsEnabled=$false;$preview.Foreground='#FFC1A4';$preview.Text=$_.Exception.Message}
    }
    foreach($stack in $dialog.FindName('Fields').Children){$stack.Children[1].Add_TextChanged($update)}
    $copy.Add_Click({try{[Windows.Clipboard]::SetText($preview.Text);$copy.Content='Copiat'}catch{$copy.Content='Reîncearcă'}})
    $dialog.FindName('ClosePlan').Add_Click({$dialog.Close()})
    & $update
    if(!$Check){$null=$dialog.ShowDialog();return}
    $dialog.Opacity=0;$dialog.ShowActivated=$false;$dialog.ShowInTaskbar=$false;$dialog.Show()
    try{
        $dialog.Width=500;$dialog.Height=360;$dialog.UpdateLayout()
        $dialog.FindName('Hours').Text='25'
        if($copy.IsEnabled){throw 'Ore invalide acceptate.'}
        $dialog.FindName('Hours').Text='12,5'
        $dialog.FindName('Cameras').Text='64'
        if(!$copy.IsEnabled -or $preview.Text -notmatch 'PoE depășit'){throw "Calculator CCTV: $($preview.Text)"}
    }finally{$dialog.Close()}
}
