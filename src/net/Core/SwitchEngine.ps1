#requires -Version 5.1

function Get-PCMSwitchTemplates {
    [CmdletBinding()]
    param()
    @(
        [pscustomobject]@{Id='CiscoIOS';Nume='Cisco IOS / IOS-XE';Comenzi=@('terminal length 0','show version','show interfaces status','show interfaces counters errors','show spanning-tree detail','show mac address-table','show vlan brief','show power inline','show logging | include SPANTREE|MACFLAP|LOOP|LINK|CRC')},
        [pscustomobject]@{Id='ArubaCX';Nume='Aruba CX';Comenzi=@('no page','show version','show interface brief','show interface statistics','show spanning-tree detail','show mac-address-table','show vlan','show power-over-ethernet brief','show logging -r | include STP|MAC|loop|CRC|error')},
        [pscustomobject]@{Id='MikroTik';Nume='MikroTik RouterOS';Comenzi=@('/system resource print','/interface ethernet print stats','/interface bridge port print detail','/interface bridge host print','/interface bridge vlan print','/interface ethernet poe print','/log print where topics~"interface|bridge|warning|error"')},
        [pscustomobject]@{Id='TPLinkJetStream';Nume='TP-Link Omada / JetStream';Comenzi=@('show system-info','show interface status','show interface counters','show loopback-detection global','show loopback-detection interface','show spanning-tree active','show mac address-table','show vlan brief','show power inline','show lldp neighbor-information interface','show logging buffer')},
        [pscustomobject]@{Id='Generic';Nume='Generic CLI';Comenzi=@('show version','show interfaces status','show interfaces counters errors','show spanning-tree detail','show mac address-table','show vlan','show power inline','show logging')}
    )
}

function Find-PCMSwitchPlink {
    param([Parameter(Mandatory=$true)][string]$ToolRoot)
    foreach($path in @((Join-Path $ToolRoot 'Integrations\PuTTY\PLINK.EXE'),(Join-Path $ToolRoot 'Integrations\PuTTY\plink.exe'))){if(Test-Path -LiteralPath $path){return $path}}
    try{return (Get-Command plink.exe -ErrorAction Stop).Source}catch{return ''}
}

function New-PCMSwitchFinding {
    param([ValidateSet('OK','Informare','Avertizare','Critic')][string]$Severity,[string]$Title,[string]$Details,[string]$Recommendation,[int]$Confidence=80)
    [pscustomobject][ordered]@{Severitate=$Severity;Categorie='Switch Inspector';Constatare=$Title;Detalii=$Details;Recomandare=$Recommendation;ÎncredereProcente=$Confidence;ActionId=''}
}

function ConvertFrom-PCMSwitchOutput {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Text,[ValidateSet('CiscoIOS','ArubaCX','MikroTik','TPLinkJetStream','Generic')][string]$Vendor='Generic')
    $findings=New-Object 'System.Collections.Generic.List[object]'
    $evidence=New-Object 'System.Collections.Generic.List[object]'
    $ports=New-Object 'System.Collections.Generic.List[object]'
    $macRows=New-Object 'System.Collections.Generic.List[object]'
    $vlans=New-Object 'System.Collections.Generic.List[object]'
    $poe=New-Object 'System.Collections.Generic.List[object]'
    $lines=@($Text -split "`r?`n")

    $topologyChanges=0
    foreach($match in [regex]::Matches($Text,'(?im)(?:number of topology changes|topology changes|topology-change-count)\D{0,24}(\d+)')){$value=0;if([int]::TryParse($match.Groups[1].Value,[ref]$value)){$topologyChanges=[math]::Max($topologyChanges,$value)}}
    $macFlaps=@($lines|Where-Object{$_ -match '(?i)MACFLAP|MAC[- ]?FLAP|MAC move|moved from.+to|host moved'})
    $loopSignals=@($lines|Where-Object{$_ -match '(?i)loop[- ]?(?:guard|detect|protect|inconsistent)|BPDU.*(?:blocked|guard|error)|STP.*(?:inconsistent|blocking)'})
    $linkSignals=@($lines|Where-Object{$_ -match '(?i)(?:link|interface).*(?:up|down)|changed state to (?:up|down)'})

    $currentInterface=''
    foreach($line in $lines){
        if($line -match '(?i)^\s*((?:Gi|GigabitEthernet|Te|TenGigabitEthernet|Fa|FastEthernet|Eth|Ethernet|xe-|ge-|ether)\S*)\s+is\s+(up|down|administratively down)'){$currentInterface=$matches[1];$ports.Add([pscustomobject]@{Port=$currentInterface;Stare=$matches[2];InputErrors=0;CRC=0;OutputErrors=0;Discards=0;Sursă='interface detail'})|Out-Null;continue}
        if($line -match '(?i)^\s*((?:Gi|Te|Fa|Eth|xe-|ge-|ether)\S*)\s+(connected|notconnect|disabled|up|down)\s+'){$ports.Add([pscustomobject]@{Port=$matches[1];Stare=$matches[2];InputErrors=0;CRC=0;OutputErrors=0;Discards=0;Sursă='interface status'})|Out-Null;continue}
        if($currentInterface -and $line -match '(?i)(\d+)\s+input errors?,\s*(\d+)\s+CRC'){$row=$ports|Where-Object Port -eq $currentInterface|Select-Object -Last 1;if($row){$row.InputErrors=[long]$matches[1];$row.CRC=[long]$matches[2]};continue}
        if($currentInterface -and $line -match '(?i)(\d+)\s+output errors?'){$row=$ports|Where-Object Port -eq $currentInterface|Select-Object -Last 1;if($row){$row.OutputErrors=[long]$matches[1]};continue}
        if($line -match '(?i)^\s*((?:Gi|Te|Fa|Eth|xe-|ge-|ether)\S*)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*$'){$ports.Add([pscustomobject]@{Port=$matches[1];Stare='';InputErrors=[long]$matches[2];CRC=[long]$matches[3];OutputErrors=[long]$matches[4];Discards=[long]$matches[5];Sursă='error counters'})|Out-Null;continue}
        if($line -match '(?i)^\s*(\d{1,4})\s+([0-9a-f]{4}[.:-][0-9a-f]{4}[.:-][0-9a-f]{4}|[0-9a-f]{2}(?:[:-][0-9a-f]{2}){5})\s+\S+\s+(\S+)'){$macRows.Add([pscustomobject]@{VLAN=[int]$matches[1];MAC=$matches[2];Port=$matches[3]})|Out-Null;continue}
        if($line -match '(?i)^\s*(\d{1,4})\s+([A-Za-z][\w ._-]{1,40})\s+(active|up|down)'){$vlans.Add([pscustomobject]@{VLAN=[int]$matches[1];Nume=$matches[2].Trim();Stare=$matches[3]})|Out-Null;continue}
        if($line -match '(?i)^\s*((?:Gi|Te|Fa|Eth)\S*)\s+(auto|on|off|static)\s+(on|off|fault|denied|searching|delivering)\s+([0-9.]+)'){$poe.Add([pscustomobject]@{Port=$matches[1];Admin=$matches[2];Stare=$matches[3];PutereW=$matches[4]})|Out-Null}
    }

    $errorPorts=@($ports|Group-Object Port|ForEach-Object{$group=$_.Group;$latest=$group|Select-Object -Last 1;$input=($group|Measure-Object InputErrors -Maximum).Maximum;$crc=($group|Measure-Object CRC -Maximum).Maximum;$output=($group|Measure-Object OutputErrors -Maximum).Maximum;$discard=($group|Measure-Object Discards -Maximum).Maximum;if(([long]$input+[long]$crc+[long]$output+[long]$discard)-gt 0){[pscustomobject]@{Port=$_.Name;Stare=$latest.Stare;InputErrors=[long]$input;CRC=[long]$crc;OutputErrors=[long]$output;Discards=[long]$discard;Sursă=$latest.Sursă}}})
    if($macFlaps.Count){$findings.Add((New-PCMSwitchFinding Critic 'MAC flapping detectat' "$($macFlaps.Count) mesaje indică mutarea repetată a unei adrese MAC între porturi." 'Verifică traseul fizic, porturile implicate, LAG-urile și STP înainte de modificări.' 92))|Out-Null}
    if($loopSignals.Count){$findings.Add((New-PCMSwitchFinding Critic 'Semnale de buclă sau protecție STP' "$($loopSignals.Count) linii conțin loop/BPDU/STP blocking ori inconsistent." 'Identifică portul și vecinul, verifică redundanța și root bridge; nu dezactiva STP.' 90))|Out-Null}
    if($topologyChanges -gt 20){$findings.Add((New-PCMSwitchFinding Avertizare 'Schimbări STP numeroase' "$topologyChanges schimbări de topologie au fost raportate." 'Corelează ultima schimbare cu logurile și porturile care oscilează.' 82))|Out-Null}
    if($errorPorts.Count){$findings.Add((New-PCMSwitchFinding Avertizare 'Erori fizice sau discard pe porturi' "$($errorPorts.Count) porturi au contoare nenule; CRC sugerează cablu/SFP/duplex, iar discard poate indica aglomerare." 'Compară ratele în timp, schimbă cablul/SFP-ul suspect și verifică speed/duplex.' 88))|Out-Null}
    if($linkSignals.Count -gt 20){$findings.Add((New-PCMSwitchFinding Avertizare 'Instabilitate link posibilă' "$($linkSignals.Count) tranziții/mesaje de link apar în ieșirea colectată." 'Filtrează după port și timp; verifică alimentarea, cablul, NIC-ul și negocierea.' 72))|Out-Null}
    if(-not $findings.Count){$findings.Add((New-PCMSwitchFinding OK 'Nu au fost identificate semnale critice' 'Parserul nu a găsit MAC flapping, bucle sau contoare de eroare nenule în datele primite.' 'Pentru probleme intermitente repetă captura și compară contoarele.' 70))|Out-Null}

    $evidence.Add([pscustomobject]@{Semnal='Topologie STP';Valoare=$topologyChanges;Detalii='Numărul maxim identificat în output.';Sursă='CLI switch';ÎncredereProcente=80})|Out-Null
    $evidence.Add([pscustomobject]@{Semnal='MAC flapping';Valoare=$macFlaps.Count;Detalii=(@($macFlaps|Select-Object -First 10)-join ' | ');Sursă='log CLI';ÎncredereProcente=92})|Out-Null
    $evidence.Add([pscustomobject]@{Semnal='Porturi cu erori';Valoare=$errorPorts.Count;Detalii=(@($errorPorts|ForEach-Object{"$($_.Port): in=$($_.InputErrors), crc=$($_.CRC), out=$($_.OutputErrors), discard=$($_.Discards)"})-join '; ');Sursă='interface counters';ÎncredereProcente=88})|Out-Null
    [pscustomobject]@{Findings=$findings.ToArray();Evidence=$evidence.ToArray();Ports=$errorPorts;MacTable=$macRows.ToArray();Vlans=$vlans.ToArray();Poe=$poe.ToArray();TopologyChanges=$topologyChanges;MacFlapLines=$macFlaps;LoopLines=$loopSignals;LinkLines=$linkSignals}
}

function Invoke-PCMSwitchInspector {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ToolRoot,
        [Parameter(Mandatory=$true)][string]$HostName,
        [ValidateRange(1,65535)][int]$Port=22,
        [Parameter(Mandatory=$true)][string]$UserName,
        [ValidateSet('CiscoIOS','ArubaCX','MikroTik','TPLinkJetStream','Generic')][string]$Vendor='Generic',
        [string]$HostKeyFingerprint='',
        [switch]$Authorized,
        [ValidateRange(10,300)][int]$TimeoutSeconds=90
    )
    if(-not $Authorized){return [pscustomobject]@{Success=$false;Summary='Switch Inspector necesită confirmarea autorizării.';Details=$HostName;ExitCode=5;RebootRecommended=$false;CompletedAt=Get-Date}}
    if($HostName -notmatch '^[A-Za-z0-9._:-]{1,255}$' -or $UserName -notmatch '^[A-Za-z0-9._@\\-]{1,128}$'){return [pscustomobject]@{Success=$false;Summary='Hostul sau utilizatorul SSH nu este valid.';Details="$UserName@$HostName";ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    if($HostKeyFingerprint -and $HostKeyFingerprint -notmatch '(?i)^(?:(?:ssh-(?:rsa|dss|ed25519)|ecdsa-\S+)\s+\d+\s+)?(?:(?:SHA256:)?[A-Za-z0-9+/_=-]{20,160}|(?:[0-9A-F]{2}:){15,63}[0-9A-F]{2})$'){return [pscustomobject]@{Success=$false;Summary='Amprenta host key nu are un format acceptat.';Details='Folosește valoarea afișată/verificată separat pentru server.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $plink=Find-PCMSwitchPlink -ToolRoot $ToolRoot;if(-not $plink){return [pscustomobject]@{Success=$false;Summary='PLINK.EXE nu este disponibil.';Details='Pregătește integrarea PuTTY.';ExitCode=2;RebootRecommended=$false;CompletedAt=Get-Date}}
    $template=Get-PCMSwitchTemplates|Where-Object Id -eq $Vendor|Select-Object -First 1
    $commandFile=Join-Path $env:TEMP ("PCM-Switch-{0}.txt" -f [guid]::NewGuid().ToString('N'))
    $stdout=Join-Path $env:TEMP ("PCM-Switch-{0}.out" -f [guid]::NewGuid().ToString('N'))
    $stderr=Join-Path $env:TEMP ("PCM-Switch-{0}.err" -f [guid]::NewGuid().ToString('N'))
    try{
        [IO.File]::WriteAllLines($commandFile,[string[]]$template.Comenzi,(New-Object Text.UTF8Encoding($false)))
        $arguments=@('-batch','-ssh','-P',[string]$Port,'-agent','-l',$UserName);if($HostKeyFingerprint){$arguments+=@('-hostkey',('"'+$HostKeyFingerprint+'"'))};$arguments+=@('-m',('"'+$commandFile+'"'),$HostName)
        $process=Start-Process -FilePath $plink -ArgumentList $arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr;$null=$process.Handle
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){try{$process.Kill()}catch{};$exitCode=1460}else{$process.Refresh();$exitCode=$process.ExitCode}
        $output=if(Test-Path -LiteralPath $stdout){[IO.File]::ReadAllText($stdout)}else{''};$errorText=if(Test-Path -LiteralPath $stderr){[IO.File]::ReadAllText($stderr)}else{''}
        if($exitCode -ne 0){$help=if($errorText -match '(?i)host key is not cached|host key.*fingerprint'){'Verifică amprenta host key pe o cale independentă și completeaz-o explicit; nu este acceptată automat.'}elseif($errorText -match '(?i)no supported authentication|access denied|authentication'){'Pornește Pageant, încarcă cheia autorizată și verifică utilizatorul read-only.'}else{'Verifică accesul SSH, ACL-ul de management și profilul de vendor.'};return [pscustomobject]@{Success=$false;Summary="Conectarea SSH la $HostName a eșuat.";Details="$errorText`r`n$help";ExitCode=$exitCode;RebootRecommended=$false;CompletedAt=Get-Date;SwitchSummary=[pscustomobject]@{Țintă=$HostName;Vendor=$template.Nume;Succes=$false;Autentificare='Pageant/cheie';Comenzi=$template.Comenzi.Count}}}
        $parsed=ConvertFrom-PCMSwitchOutput -Text $output -Vendor $Vendor;$critical=@($parsed.Findings|Where-Object Severitate -eq 'Critic').Count;$warning=@($parsed.Findings|Where-Object Severitate -eq 'Avertizare').Count
        return [pscustomobject]@{Success=($critical -eq 0);Summary="Switch ${HostName}: $critical critice, $warning avertizări, $($parsed.Ports.Count) porturi cu erori.";Details=(@($parsed.Findings|ForEach-Object{"[$($_.Severitate)] $($_.Constatare): $($_.Detalii)"})-join [Environment]::NewLine);ExitCode=if($critical){1}else{0};RebootRecommended=$false;CompletedAt=Get-Date;SwitchSummary=[pscustomobject]@{Țintă=$HostName;PortSSH=$Port;Vendor=$template.Nume;Autentificare='Pageant/cheie';Comenzi=$template.Comenzi.Count;Critice=$critical;Avertizări=$warning;SchimbăriSTP=$parsed.TopologyChanges;PorturiCuErori=$parsed.Ports.Count;MACuri=$parsed.MacTable.Count;VLANuri=$parsed.Vlans.Count};SwitchFindings=$parsed.Findings;SwitchEvidence=$parsed.Evidence;SwitchPortCounters=$parsed.Ports;SwitchMacTable=$parsed.MacTable;SwitchVlans=$parsed.Vlans;SwitchPoe=$parsed.Poe;SwitchRaw=@([pscustomobject]@{Secțiune='CLI read-only';Țintă=$HostName;Vendor=$template.Nume;Rezultat=$output})}
    }catch{return [pscustomobject]@{Success=$false;Summary='Switch Inspector a eșuat.';Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false;CompletedAt=Get-Date}}
    finally{Remove-Item -LiteralPath $commandFile,$stdout,$stderr -Force -ErrorAction SilentlyContinue}
}
