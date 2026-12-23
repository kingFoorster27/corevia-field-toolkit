$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$WarningPreference='SilentlyContinue'
$root=Split-Path $PSScriptRoot -Parent
try{
    $line=[Console]::ReadLine()
    $req=([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)))|ConvertFrom-Json
    $data=$req.Data
    $value=switch($req.Task){
        'Frame' {
            Add-Type -AssemblyName PresentationCore,WindowsBase
            $stream=[IO.MemoryStream]::new([Convert]::FromBase64String($data.Jpeg))
            try{
                $decoder=[Windows.Media.Imaging.JpegBitmapDecoder]::new($stream,'DelayCreation','OnDemand')
                $frame=$decoder.Frames[0]
                if($frame.PixelWidth -lt 1 -or $frame.PixelHeight -lt 1 -or [long]$frame.PixelWidth*$frame.PixelHeight -gt 64000000){throw 'Dimensiuni invalide.'}
                $stream.Position=0
                $img=[Windows.Media.Imaging.BitmapImage]::new()
                $img.BeginInit();$img.CacheOption='OnLoad';$img.StreamSource=$stream
                if($frame.PixelHeight -gt $frame.PixelWidth){$img.DecodePixelHeight=960}else{$img.DecodePixelWidth=960}
                $img.EndInit()
                $bgr=[Windows.Media.Imaging.FormatConvertedBitmap]::new($img,[Windows.Media.PixelFormats]::Bgr32,$null,0)
                $stride=4*$bgr.PixelWidth
                $buf=[byte[]]::new($stride*$bgr.PixelHeight)
                $bgr.CopyPixels($buf,$stride,0)
                @{W=$bgr.PixelWidth;H=$bgr.PixelHeight;Pixels=[Convert]::ToBase64String($buf)}
            }finally{$stream.Dispose()}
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
