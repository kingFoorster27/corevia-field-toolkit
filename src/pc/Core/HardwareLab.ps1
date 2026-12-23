function Get-FieldVendor([string]$name){
    switch -Regex ($name){
        'NVIDIA|GeForce|Quadro' {return 'NVIDIA'}
        'AMD|ATI Technologies|Radeon' {return 'AMD'}
        'Intel' {return 'Intel'}
        default {return ''}
    }
}
function Get-GpuReading($Computer,$Vendor,[int]$Limit){
    $cards=@($Computer.Hardware|Where-Object {([string]$_.HardwareType) -like 'Gpu*' -and (Get-FieldVendor $_.Name) -eq $Vendor})
    if(!$Vendor -or $cards.Count -ne 1){throw 'Adaptorul de randare nu poate fi asociat unic cu un senzor.'}
    $cards[0].Update()
    $values=@($cards[0].Sensors|Where-Object {([string]$_.SensorType) -eq 'Temperature' -and $null -ne $_.Value -and $_.Value -gt 0}|ForEach-Object {[double]$_.Value})
    if(!$values.Count){throw 'Senzor GPU absent. Test oprit.'}
    $max=($values|Measure-Object -Maximum).Maximum
    if($max -ge $Limit){throw "Prag termic atins ($max °C). Test oprit."}
    $loadSensor=($cards[0].Sensors|Where-Object {([string]$_.SensorType) -eq 'Load' -and $_.Name -match 'Core|3D'}|Select-Object -First 1)
    $usage=if($loadSensor){$loadSensor.Value}else{$null}
    [pscustomobject]@{Grade=[math]::Round($max,1);Load=$usage}
}
function Invoke-GpuExercise($Root,$Value){
    if($Value -notmatch '^(5[0-9]|6[0-9]|7[0-9]|80)$'){throw 'Prag permis: 50–80 °C.'}
    $hw=Initialize-PCMSensorComputer $Root
    if(!$hw){throw 'Este necesară integrarea locală Libre Hardware Monitor.'}
    $renderer=$null
    try{
        Add-Type -AssemblyName System.Windows.Forms
        if(!('Corevia.Renderer' -as [type])){
            if($PSVersionTable.PSEdition -eq 'Desktop'){Add-Type -Path (Join-Path $Root 'Core\Renderer.cs') -ReferencedAssemblies 'System.Windows.Forms','System.Drawing','System'}
            else{Add-Type -Path (Join-Path $Root 'Core\Renderer.cs') -ReferencedAssemblies 'System.Windows.Forms','System.Drawing','System.Drawing.Primitives','System.ComponentModel.Primitives','System.Private.Windows.Core','System.Windows.Forms.Primitives' -ErrorAction Stop}
        }
        $renderer=[Corevia.Renderer]::new()
        $vendor=Get-FieldVendor $renderer.Vendor
        $samples=[Collections.Generic.List[object]]::new()
        $watch=[diagnostics.stopwatch]::StartNew()
        while($watch.Elapsed.TotalSeconds -lt 15){
            $reading=Get-GpuReading $hw $vendor ([int]$Value)
            $frames=$renderer.Pulse()
            $samples.Add([pscustomobject]@{Secunde=[math]::Round($watch.Elapsed.TotalSeconds,1);'Max °C'=$reading.Grade;'GPU %'=$reading.Load;Randări=$frames})
            Start-Sleep -Milliseconds 320
        }
        $null=Get-GpuReading $hw $vendor ([int]$Value)
        @{Message="$($renderer.Name) • randare OpenGL intermitentă, 800×480. Nu este un benchmark sau o certificare de stabilitate.";Rows=$samples.ToArray()}
    }finally{if($renderer){$renderer.Dispose()};$hw.Close()}
}
function Get-FieldDriverPackage([string]$Folder){
    if($Folder -notmatch '^[A-Za-z]:\\' -or $Folder -match '\.\.|[\r\n]'){throw 'Alege un director local de backup Corevia.'}
    $dir=Get-Item -LiteralPath $Folder -Force -ErrorAction Stop
    if(!$dir.PSIsContainer -or $dir.Name -notmatch '^Corevia-Driver-[a-f0-9]{32}$'){throw 'Director de backup Corevia invalid.'}
    for($parent=$dir;$parent;$parent=$parent.Parent){
        if($parent.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Nu sunt acceptate directoare redirecționate.'}
    }
    $queue=[Collections.Generic.Queue[object]]::new();$queue.Enqueue($dir)
    $files=@(while($queue.Count){
        foreach($file in $queue.Dequeue().EnumerateFileSystemInfos()){
            if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Legătură în pachetul de driver.'}
            if($file -is [IO.DirectoryInfo]){$queue.Enqueue($file);continue}
            if($file.Name -eq 'corevia-driver.json'){continue}
            [pscustomobject]@{Name=$file.FullName.Substring($dir.FullName.Length+1);Hash=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash}
        }
    })
    $inf=@($files|Where-Object Name -like '*.inf')
    $cats=@($files|Where-Object Name -like '*.cat')
    if($inf.Count -ne 1 -or !$cats.Count){throw 'Este necesar exact un INF și cel puțin un catalog.'}
    foreach($cat in $cats){
        if((Get-AuthenticodeSignature -LiteralPath (Join-Path $dir.FullName $cat.Name)).Status -ne 'Valid'){throw 'Catalog fără semnătură validă.'}
    }
    [pscustomobject]@{Inf=$inf[0].Name;Files=$files}
}
function Assert-DriverFiles($Saved,$Current){
    if(!$Saved.Files.Count -or $Saved.Inf -ne $Current.Inf -or $Saved.Files.Count -ne $Current.Files.Count){throw 'Structura copiei nu corespunde.'}
    if(Compare-Object @($Saved.Files) @($Current.Files) -Property Name,Hash){throw 'Pachet modificat după export.'}
}
function Read-DriverBackup($Folder){
    $current=Get-FieldDriverPackage $Folder
    $path=Join-Path $Folder 'corevia-driver.json'
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Backup fără manifest. Exportă din nou în versiunea 5.1.'}
    $saved=[IO.File]::ReadAllText($path)|ConvertFrom-Json
    Assert-DriverFiles $saved $current
    [pscustomobject]@{Dispozitiv=$saved.Device;Versiune=$saved.Version;INF=$current.Inf;Director=$Folder;Manifest=(Get-FileHash -LiteralPath $path).Hash}
}
