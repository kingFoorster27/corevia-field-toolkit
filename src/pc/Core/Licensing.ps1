# Windows / Office inventory. Project only non-identifying status fields; never retrieve keys.
function Get-CoreviaMedia {
    # Only local read-only optical media (including mounted ISOs); no UNC, removable disks or typed paths.
    foreach($drive in [IO.DriveInfo]::GetDrives()){
        if($drive.DriveType -ne 'CDRom' -or !$drive.IsReady){continue}
        $root=$drive.RootDirectory.FullName
        if($root -notmatch '^[A-Za-z]:\\$'){continue}
        $setup=Join-Path $root 'setup.exe'
        if(!(Test-Path -LiteralPath $setup -PathType Leaf)){continue}
        if((Test-Path -LiteralPath "$root\autounattend.xml") -or (Test-Path -LiteralPath "$root\sources\unattend.xml")){continue}
        $signature=Get-AuthenticodeSignature -LiteralPath $setup -ErrorAction SilentlyContinue
        if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation(,|$)'){continue}
        $digest=(Get-FileHash -LiteralPath $setup).Hash
        foreach($file in 'install.wim','install.esd'){
            $image=Join-Path $root "sources\$file"
            if(!(Test-Path -LiteralPath $image -PathType Leaf)){continue}
            $size=(Get-Item -LiteralPath $image).Length
            foreach($item in Get-WindowsImage -ImagePath $image -ErrorAction Stop -WarningAction SilentlyContinue){
                if([string]$item.ImageIndex -notmatch '^[1-9][0-9]{0,3}$'){continue}
                [pscustomobject]@{Label="$root  $($item.ImageName)  ·  #$($item.ImageIndex)";Index=[int]$item.ImageIndex;Setup=$setup;Image=$image;Size=$size;Digest=$digest}
            }
            break
        }
    }
}
function Get-CoreviaSetupPlan($Selection,$Available){
    if(!$Selection -or [string]$Selection.Index -notmatch '^[1-9][0-9]{0,3}$'){throw 'No image selected'}
    $same=@($Available|Where-Object {$_.Setup -eq $Selection.Setup -and $_.Image -eq $Selection.Image -and $_.Size -eq $Selection.Size -and $_.Digest -eq $Selection.Digest -and $_.Label -eq $Selection.Label -and $_.Index -eq $Selection.Index})
    if($same.Count -ne 1 -or $same[0].Setup -notmatch '^[A-Za-z]:\\setup\.exe$'){throw 'Recheck the installation media.'}
    [pscustomobject]@{FilePath=$same[0].Setup;ArgumentList="/ImageIndex $([int]$same[0].Index)"}
}
function Format-CoreviaStatus($Status){
    $labels=@('Unlicensed','Licensed','Initial grace','Extended grace','Validation grace','Notification','Extended grace')
    if($null -eq $Status -or [string]$Status -notmatch '^[0-6]$'){return 'Unknown'}
    $labels[[int]$Status]
}
function Get-CoreviaLicenseRow($Row){
    $channel=if($Row.Description -match '(?i)\b(VOLUME_KMSCLIENT|VOLUME_MAK|OEM_DM|OEM_SLP|OEM_COA|RETAIL|OEM|VOLUME)\b'){$Matches[1].ToUpperInvariant()}else{'Unknown'}
    $reason=if($Row.LicenseStatus -ne 1 -and $Row.LicenseStatusReason){'0x{0:X8}' -f [uint32]$Row.LicenseStatusReason}else{''}
    [pscustomobject]@{Product=[string]$Row.Name;Status=(Format-CoreviaStatus $Row.LicenseStatus);Channel=$channel;Code=$reason}
}
function Get-CoreviaSubscriptionState([string[]]$Lines){
    $states=@(foreach($line in $Lines){
        if($line -match '^\s*(?:License\s*)?State\s*[:=]\s*(Licensed|Unlicensed|Grace|Notification|ReducedFunctionality|RFM)\s*$'){$Matches[1]}
    })
    if(!$states.Count){return 'Unknown'}
    ($states|Sort-Object -Unique) -join ', '
}
function Get-CoreviaLicenseInfo {
    $os=Get-CimInstance Win32_OperatingSystem -Property Caption,BuildNumber,OSArchitecture -OperationTimeoutSec 6 -ErrorAction Stop
    $cv=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name EditionID,DisplayVersion -ErrorAction SilentlyContinue
    $admin=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $windows=@()
    $office=@()
    $props=@('Name','Description','LicenseStatus','LicenseStatusReason','ApplicationID')
    try{
        $products=Get-CimInstance SoftwareLicensingProduct -Property $props -Filter 'PartialProductKey IS NOT NULL' -OperationTimeoutSec 8 -ErrorAction Stop
        foreach($row in $products){
            if($row.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f'){$windows+=Get-CoreviaLicenseRow $row}
            elseif($row.ApplicationID -in '0ff1ce15-a989-479d-af46-f275c6370663','59a52881-a989-479d-af46-f275c6370663' -or $row.Name -match 'Office'){$office+=Get-CoreviaLicenseRow $row}
        }
    }catch{}
    if(!$office.Count){
        try{
            $old=Get-CimInstance OfficeSoftwareProtectionProduct -Property Name,Description,LicenseStatus -Filter 'PartialProductKey IS NOT NULL' -OperationTimeoutSec 5 -ErrorAction Stop
            foreach($row in $old){$office+=Get-CoreviaLicenseRow $row}
        }catch{}
    }
    $c2r=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -Name ProductReleaseIds -ErrorAction SilentlyContinue
    if($c2r.ProductReleaseIds){
        $status='Unknown'
        foreach($pf in @([Environment]::GetFolderPath('ProgramFiles'),[Environment]::GetFolderPath('ProgramFilesX86'))){
            if(!$pf){continue}
            $diagnostic=Join-Path $pf 'Microsoft Office\Office16\vnextdiag.ps1'
            if(!(Test-Path -LiteralPath $diagnostic)){continue}
            try{
                $signature=Get-AuthenticodeSignature -LiteralPath $diagnostic -ErrorAction Stop
                if($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation(,|$)'){continue}
                # Discard account and device fields inside this isolated query.
                $status=Get-CoreviaSubscriptionState @(& $diagnostic -action list *>&1 | ForEach-Object {[string]$_})
                if($status -ne 'Unknown'){break}
            }catch{}
        }
        $office+=[pscustomobject]@{Product=[string]$c2r.ProductReleaseIds;Status=$status;Channel='Click-to-Run';Code=''}
    }
    $targets=@()
    $inventory=if($admin){'Unavailable'}else{'Admin'}
    if($admin){
        try{
            $targets=@(Get-WindowsEdition -Online -Target -ErrorAction Stop -WarningAction SilentlyContinue | ForEach-Object {$_.Edition} | Where-Object {$_ -match '^[a-zA-Z0-9._-]+$'})
            $inventory=if($targets.Count){'Ready'}else{'None'}
        }catch{}
    }
    [pscustomobject]@{System="$($os.Caption)  /  $($cv.DisplayVersion)  /  $($os.BuildNumber)  /  $($os.OSArchitecture)";Edition=$cv.EditionID;Windows=$windows;Office=$office;Targets=$targets;Inventory=$inventory}
}
