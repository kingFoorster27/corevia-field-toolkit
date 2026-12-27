#requires -Version 7.0
$ErrorActionPreference='Stop'
$root=Join-Path $PSScriptRoot "../src/pc"
$cam="$root/../camera"
. "$root/Core/Studio.ps1"
. "$cam/Core/OnvifEngine.ps1"
. "$cam/Core/InlinePreview.ps1"
function DeskText($en,$ro){$en}
$failures=[Collections.Generic.List[string]]::new()
function Check97($title,[scriptblock]$test){
    try{if(!(& $test)){throw 'Mismatch'};"PASS $title"}
    catch{$failures.Add($title);"FAIL $title : $($_.Exception.Message)"}
}
function Invoke-OnvifSoap {
    param($Address,$Endpoint,$Action,$Body,$User,$Password)
    if($Action -match '/Set'){throw 'Unexpected write'}
    @{Xml=[xml]"<Envelope>$script:interfaces</Envelope>";Endpoint='lab'}
}
function Nic97($key,$ip,$dhcp){
    "<NetworkInterfaces token='$key'><IPv4><Config><Manual><Address>$ip</Address><PrefixLength>24</PrefixLength></Manual><DHCP>$dhcp</DHCP></Config></IPv4></NetworkInterfaces>"
}
$addr='192.0.2.31'
$wifi=Nic97 wifi '192.0.2.21' 0
$lan=Nic97 lan $addr false
$script:interfaces=$wifi+$lan
Check97 'Ethernet after Wi-Fi' {(Get-OnvifNetworkConfiguration $addr).Token -eq 'lan'}
Check97 'reverse order' {(Get-OnvifNetworkConfiguration '192.0.2.21').Token -eq 'wifi'}
foreach($invalid in ($lan+$lan),$wifi,(Nic97 lan $addr invalid),(Nic97 '' $addr 0)){
    $script:interfaces=$invalid
    Check97 'refuse ambiguous, unmatched or malformed interface' {
        try{$null=Get-OnvifNetworkConfiguration $addr;return $false}catch{return $true}
    }
}
$script:interfaces=(Nic97 nic $addr 1).Replace('<DHCP>',"<FromDHCP><Address>$addr</Address><PrefixLength>24</PrefixLength></FromDHCP><DHCP>")
Check97 'numeric DHCP' {(Get-OnvifNetworkConfiguration $addr).DHCP}
$script:interfaces=$script:interfaces.Replace("<Manual><Address>$addr","<Manual><Address>192.0.2.98")
Check97 'ignore stale static address' {(Get-OnvifNetworkConfiguration $addr).IP -eq $addr}
function Get-WebSessionKey($dev){$dev.MAC}
$window=[pscustomobject]@{}
$window|Add-Member ScriptMethod FindName {param($key) @{Text='';IsEnabled=$false}}
$script:Peek=@{Image=@{Source=''};Label=@{Text=''};Serial=1;Channel=1;Device=@{Producator='Dahua';MAC='lab'}}
$script:Studio.Frame=@{Key='lab';Now='A';Before='A';Channel=1}
Set-PreviewChannel 1
Check97 'keep reference not stale frame' {$script:Studio.Frame.Before -eq 'A' -and !$script:Studio.Frame.Now}
Set-PreviewChannel 2
Check97 'channel isolation' {!$script:Studio.Frame}
$script:Studio.Frame=@{Key='other';Now='A';Before='A';Channel=2}
Set-PreviewChannel 2
Check97 'device isolation' {!$script:Studio.Frame}
$view=@{Device='lab';AssetMac='00:11:22:33:44:55';Chassis='ABC12345'}
Check97 'chassis survives port changes' {
    $first=Get-Asset96 $view Net
    $view.AssetMac='00:11:22:33:44:66'
    $first -eq (Get-Asset96 $view Net)
}
Check97 'same endpoint replacement' {
    $a=Get-Asset96 $view Net
    $view.Chassis='DEF12345'
    $a -ne (Get-Asset96 $view Net)
}
if($failures.Count){throw "$($failures.Count) review failures"}
'REVIEW97_OK'
