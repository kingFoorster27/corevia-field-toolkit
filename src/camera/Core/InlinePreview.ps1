function Initialize-InventoryPreview {
    $script:Peek=@{Timer=[Windows.Threading.DispatcherTimer]::new();Job=$null;Next=[datetime]::MinValue;Active=$false;Serial=0;Host=$window.FindName('InlinePreview');Image=$window.FindName('InlineFrame');Label=$window.FindName('InlineLabel')}
    $script:Peek.Timer.Interval=[timespan]::FromMilliseconds(300)
    $script:Peek.Timer.Add_Tick({
        $s=$script:Peek
        try{
            if($s.Job){
                if(!$s.Handle.IsCompleted){return}
                try{
                    if(!$s.Active -or $s.Serial -ne $s.Ticket){return}
                    $pic=$s.Job.EndInvoke($s.Handle)[0]
                    if(!$pic -or $s.Job.HadErrors){throw 'Preview'}
                    $img=Convert-PreviewFrame $pic
                    $s.Image.Source=$img
                    $frameKey=Get-WebSessionKey $s.Device
                    $oldFrame=$script:Studio.Frame
                    $script:Studio.Frame=@{Key=$frameKey;Now=$img;Before=$(if($oldFrame -and $oldFrame.Key -eq $frameKey -and $oldFrame.Channel -eq $s.Channel){$oldFrame.Before});Channel=$s.Channel}
                    $s.Label.Text="JPEG  /  $(Get-Date -Format HH:mm:ss)  •  "+(DeskText 'Focus' 'Claritate')+" $(Get-Sharpness $img)"
                    $s.Next=[datetime]::UtcNow.AddSeconds(5)
                }finally{$s.Job.Dispose();$s.Job=$null}
            }
            if(!$s.Active){$s.Timer.Stop();return}
            $sel=Get-SelectedDevice
            if(!$sel -or $sel.IP -ne $s.Device.IP -or !$s.Host.IsVisible -or $script:Desk.Cover.IsVisible){Stop-InventoryPreview;return}
            if($window.WindowState -eq 'Minimized' -or [datetime]::UtcNow -lt $s.Next){return}
            if(!$script:UserBox.Text.Trim() -or !$script:PasswordBox.SecurePassword.Length){throw 'Credentials'}
            $ps=[powershell]::Create()
            try{
                [void]$ps.AddScript({
                    param($folder,$target,$name,$secret,$channel)
                    $ErrorActionPreference='Stop'
                    try{
                        foreach($file in 'OnvifEngine','InventoryEngine','FieldCCTV','Guard'){. (Join-Path $folder "Core\$file.ps1")}
                        $frame=Get-FieldFrame $target $name ([Net.NetworkCredential]::new('',$secret).Password) $channel
                        if($frame.Bytes.Length -gt 16MB){throw 'JPEG'}
                        Invoke-CoreviaModule Frame @{Jpeg=[Convert]::ToBase64String($frame.Bytes)} 12
                    }finally{$secret.Dispose()}
                }).AddArgument($script:Root).AddArgument($s.Device).AddArgument($script:UserBox.Text.Trim()).AddArgument($script:PasswordBox.SecurePassword).AddArgument($s.Channel)
                $s.Ticket=$s.Serial;$s.Handle=$ps.BeginInvoke();$s.Job=$ps
            }catch{$ps.Dispose();throw}
        }catch{
            Stop-InventoryPreview
            Set-Status (DeskText 'Preview stopped. Check credentials and JPEG support.' 'Previzualizare oprită. Verifică autentificarea și suportul JPEG.')
        }
    })
    $window.FindName('InlinePrev').Add_Click({Set-PreviewChannel ($script:Peek.Channel-1)})
    $window.FindName('InlineNext').Add_Click({Set-PreviewChannel ($script:Peek.Channel+1)})
    $window.FindName('InlineStop').Add_Click({Stop-InventoryPreview})
    $window.FindName('InlineStart').Add_Click({
        $device=Get-SelectedDevice
        if(!$device -or !$script:UserBox.Text.Trim() -or !$script:PasswordBox.SecurePassword.Length){
            Set-Status (DeskText 'Select a camera and fill in the credentials first.' 'Selectează o cameră și completează datele de conectare.')
            return
        }
        if($script:Peek.Active){Stop-InventoryPreview;return}
        $script:Peek.Device=$device
        Set-PreviewChannel 1
        $script:Peek.Host.Visibility='Visible';$script:Peek.Active=$true
        $script:Peek.Label.Text='JPEG  /  …'
        $script:Peek.Next=[datetime]::MinValue;$script:Peek.Timer.Start()
    })
    $script:DevicesGrid.Add_SelectionChanged({Stop-InventoryPreview})
    $script:PasswordBox.Add_PasswordChanged({Stop-InventoryPreview})
    $script:UserBox.Add_TextChanged({Stop-InventoryPreview})
    $window.Add_Closed({Stop-InventoryPreview;$script:Peek.Timer.Stop();if($script:Peek.Job){try{[void]$script:Peek.Job.BeginStop($null,$null)}catch{}}})
}
function Set-PreviewChannel([int]$channel){
    $s=$script:Peek
    $max=if($s.Device.Producator -in 'Dahua','Hikvision'){256}else{1}
    $s.Channel=[math]::Max(1,[math]::Min($channel,$max))
    $s.Serial++;$s.Next=[datetime]::MinValue
    $s.Image.Source=$null;$s.Label.Text='JPEG  /  …'
    $window.FindName('InlineChannel').Text='CH {0:00}' -f $s.Channel
    $window.FindName('InlinePrev').IsEnabled=$s.Channel -gt 1
    $window.FindName('InlineNext').IsEnabled=$s.Channel -lt $max
}
function Stop-InventoryPreview {
    $s=$script:Peek
    if(!$s){return}
    $s.Active=$false;$s.Serial++;$s.Image.Source=$null;$s.Host.Visibility='Collapsed'
    if(!$s.Job){$s.Timer.Stop()}
}
function Convert-PreviewFrame($pic){
    $width=[int]$pic.W;$height=[int]$pic.H
    if($width -lt 1 -or $height -lt 1 -or $width -gt 960 -or $height -gt 960){throw 'Frame dimensions'}
    $pixels=[Convert]::FromBase64String($pic.Pixels)
    if($pixels.Length -ne $width*$height*4){throw 'Frame length'}
    $img=[Windows.Media.Imaging.BitmapSource]::Create($width,$height,96,96,[Windows.Media.PixelFormats]::Bgr32,$null,$pixels,$width*4)
    $img.Freeze();$img
}
