#requires -Version 5.1

function Find-PCMVendorExecutable {
    param([string[]]$Candidates)
    foreach($candidate in $Candidates){
        if($candidate -and (Test-Path -LiteralPath $candidate)){return $candidate}
    }
    return ''
}

function Get-PCMVendorSupportInfo {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Report)

    $system=@($Report.Inventory['Sistem'])|Select-Object -First 1
    $bios=@($Report.Inventory['BIOS / firmware'])|Select-Object -First 1
    $manufacturer=[string]$system.'Producător'
    $model=[string]$system.Model
    $serial=[string]$bios.Serie
    $vendor='Generic'
    $driverUrl='https://support.microsoft.com/windows/update-drivers-manually-in-windows-ec62f46c-ff14-c91d-eead-d7126dc1f7b6'
    $warrantyUrl=''
    $toolName='Nedetectat'
    $toolPath=''

    if($manufacturer -match '(?i)Lenovo'){
        $vendor='Lenovo'
        $driverUrl='https://pcsupport.lenovo.com/ro/en/'
        $warrantyUrl='https://pcsupport.lenovo.com/ro/en/warranty-lookup'
        $toolPath=Find-PCMVendorExecutable @(
            (Join-Path ${env:ProgramFiles(x86)} 'Lenovo\System Update\tvsu.exe'),
            (Join-Path $env:ProgramFiles 'Lenovo\System Update\tvsu.exe')
        )
        if($toolPath){$toolName='Lenovo System Update'}elseif(@($Report.Inventory['Software instalat']|Where-Object Nume -match '(?i)Lenovo (Commercial )?Vantage').Count){$toolName='Lenovo Vantage'}
    }elseif($manufacturer -match '(?i)Dell'){
        $vendor='Dell'
        $driverUrl='https://www.dell.com/support/home/en-us?app=drivers'
        $warrantyUrl='https://www.dell.com/support/home/en-us?app=warranty'
        $toolPath=Find-PCMVendorExecutable @(
            (Join-Path $env:ProgramFiles 'Dell\CommandUpdate\dcu-cli.exe'),
            (Join-Path ${env:ProgramFiles(x86)} 'Dell\CommandUpdate\dcu-cli.exe')
        )
        if($toolPath){$toolName='Dell Command Update'}elseif(@($Report.Inventory['Software instalat']|Where-Object Nume -match '(?i)Dell SupportAssist').Count){$toolName='Dell SupportAssist'}
    }elseif($manufacturer -match '(?i)HP|Hewlett-Packard'){
        $vendor='HP'
        $driverUrl='https://support.hp.com/us-en/drivers'
        $warrantyUrl='https://support.hp.com/us-en/check-warranty'
        $toolPath=Find-PCMVendorExecutable @(
            (Join-Path $env:ProgramFiles 'HP\HPIA\HPImageAssistant.exe'),
            (Join-Path ${env:ProgramFiles(x86)} 'HP\HPIA\HPImageAssistant.exe')
        )
        if($toolPath){$toolName='HP Image Assistant'}elseif(Get-Module -ListAvailable HPCMSL -ErrorAction SilentlyContinue){$toolName='HP Client Management Script Library'}elseif(@($Report.Inventory['Software instalat']|Where-Object Nume -match '(?i)HP Support Assistant').Count){$toolName='HP Support Assistant'}
    }

    $biosDate=[datetime]::MinValue
    $biosAge='Necunoscut'
    if([datetime]::TryParse([string]$bios.'Data lansării',[ref]$biosDate)){
        $biosAge=[math]::Max(0,[math]::Round(((Get-Date)-$biosDate).TotalDays/365.25,1))
    }
    return [pscustomobject][ordered]@{
        Producător=$vendor;ProducătorRaportat=$manufacturer;Model=$model;Serie=$serial
        VersiuneBIOS=[string]$bios.Versiune;DataBIOS=[string]$bios.'Data lansării';VechimeBIOSAni=$biosAge
        UtilitarLocal=$toolName;CaleUtilitar=$toolPath
        DrivereȘiBIOS=$driverUrl;Garanție=$warrantyUrl
        Observație=if($vendor -eq 'Generic'){'Producătorul nu este Lenovo, Dell sau HP; folosește suportul oficial al producătorului detectat.'}else{'Seria este copiată manual în pagina oficială; aplicația nu transmite automat identificatori către producător.'}
    }
}
