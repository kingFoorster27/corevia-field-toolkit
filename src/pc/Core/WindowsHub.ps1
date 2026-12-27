function HubControl([string]$Name){$script:WinHub.View.FindName($Name)}
function Test-HubEnglish {[Corevia.FieldLanguage]::Translate('Rezumat') -ne 'Rezumat'}
function Convert-HubUpdates($lines,$packages){
    $matchesByApp=@{}
    foreach($line in $lines){
        $parts=@($line.Trim() -split '\s+')
        if($parts.Count -lt 4){continue}
        for($i=1;$i -lt $parts.Count-2;$i++){
            $id=$parts[$i]
            if($packages.ContainsKey($id) -and $parts[$i+1] -match '^[vV]?\d' -and $parts[$i+2] -match '^[vV]?\d'){
                $matchesByApp[$packages[$id]]="$($parts[$i+1])   →   $($parts[$i+2])"
            }
        }
    }
    return $matchesByApp
}
function Start-HubUpdates {
    $hub=$script:WinHub
    if($SmokeTest -or $SafeMode -or $script:OfflineMode -or $hub.Checker -or $hub.Process){return}
    $hub.Newer=@{}
    if($hub.Section -eq 1){Update-HubCatalog}
    try{
        if(!(Test-HubFiles $hub)){throw 'WinUtil manifest'}
        $source=[IO.File]::ReadLines($hub.Workspace)|Where-Object {$_.StartsWith('{"WPFInstall')}|Select-Object -First 1
        $data=$source|ConvertFrom-Json
        $hub.Packages=@{}
        foreach($app in $hub.Apps){
            $entry=$data.PSObject.Properties['WPFInstall'+$app.id]
            if($entry -and $entry.Value.PSObject.Properties['winget'] -and $entry.Value.winget -match '^[A-Za-z0-9._+-]+$'){$hub.Packages[$entry.Value.winget]=$app.id}
        }
        $hub.Checker=[PowerShell]::Create()
        [void]$hub.Checker.AddScript({
            $ErrorActionPreference='Stop'
            $path=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Microsoft\WindowsApps\winget.exe'
            if(!(Test-Path -LiteralPath $path)){throw 'WinGet'}
            $psi=[Diagnostics.ProcessStartInfo]::new($path,'list --upgrade-available --source winget --disable-interactivity')
            $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.RedirectStandardOutput=$true
            $psi.StandardOutputEncoding=[Text.Encoding]::UTF8
            $pr=[Diagnostics.Process]::Start($psi)
            try{
                $read=$pr.StandardOutput.ReadToEndAsync()
                if(!$pr.WaitForExit(45000)){$pr.Kill();throw 'WinGet timeout'}
                if($pr.ExitCode -ne 0){throw 'WinGet unavailable'}
                $read.GetAwaiter().GetResult() -split '\r?\n'
            }finally{$pr.Dispose()}
        })
        $hub.Probe=$hub.Checker.BeginInvoke()
        (HubControl Updates93).IsEnabled=$false
        (HubControl WinStatus).Text=DeskText 'Checking WinGet versions…' 'Verific versiuni WinGet…'
        $hub.Poll.Start()
    }catch{if($hub.Checker){$hub.Checker.Dispose();$hub.Checker=$null};(HubControl WinStatus).Text=DeskText 'Cannot check versions.' 'Nu pot verifica versiunile.'}
}
function Complete-HubUpdates {
    $hub=$script:WinHub
    if(!$hub.Checker -or !$hub.Probe.IsCompleted){return}
    try{
        $lines=@($hub.Checker.EndInvoke($hub.Probe))
        if($hub.Checker.HadErrors){throw 'WinGet'}
        $hub.Newer=Convert-HubUpdates $lines $hub.Packages
        if($hub.ReviewPending){
            Read-InstallInventory
            $hub.Picked.Clear()
            foreach($id in $hub.LastBatch){if(!$hub.Local.ContainsKey($id) -or $hub.Newer.ContainsKey($id)){[void]$hub.Picked.Add($id)}}
            Set-HubSection 1
            (HubControl Filter9).SelectedIndex=0
            (HubControl OnlySelected).IsChecked=$true;Update-HubCatalog
            (HubControl WinStatus).Text=DeskText 'Review missing or outdated apps. Local matches are estimates. Nothing was run.' 'Verifică aplicațiile lipsă sau neactualizate. Detecția e estimativă. Nu s-a executat nimic.'
            return
        }
        (HubControl Filter9).IsEnabled=$true
        if($hub.Section -eq 1){(HubControl Filter9).SelectedIndex=3;Update-HubCatalog}
        (HubControl WinStatus).Text="$(DeskText 'Matched updates' 'Actualizări identificate'): $($hub.Newer.Count)  •  WinGet"
    }catch{(HubControl WinStatus).Text=DeskText 'No version data. Check WinGet and its source.' 'Fără date. Verifică WinGet și sursa sa.'}
    finally{$hub.ReviewPending=$false;$hub.Checker.Dispose();$hub.Checker=$null;(HubControl Updates93).IsEnabled=$true}
}
function Get-HubIcon($App){
    $cache=$script:WinHub.Icons
    if(!$cache.ContainsKey($App.id)){
        $stream=[IO.MemoryStream]::new([Convert]::FromBase64String($App.icon))
        try{
            $img=[Windows.Media.Imaging.BitmapImage]::new()
            $img.BeginInit()
            $img.CacheOption='OnLoad'
            $img.StreamSource=$stream
            $img.DecodePixelWidth=32
            $img.EndInit()
            $img.Freeze()
            $cache[$App.id]=$img
        }finally{$stream.Dispose()}
    }
    $cache[$App.id]
}
function Set-HubCardState($Card,[bool]$Selected){
    $Card.Background=if($Selected){[Corevia.Skin]::Elevated}else{[Corevia.Skin]::Tile}
    $Card.BorderBrush=if($Selected){[Corevia.Skin]::Highlight}else{[Corevia.Skin]::LineColor}
}
function New-HubCard($App){
    $card=[Windows.Controls.Border]::new()
    $card.Width=246;$card.Margin='0,0,9,8';$card.Padding='8,7';$card.CornerRadius=[Corevia.Look]::Current.Corners
    $card.BorderThickness=1
    $box=[Windows.Controls.CheckBox]::new()
    $box.Foreground='White';$box.Uid=$App.id
    $box.ToolTip="$($App.title)  /  $($App.group)  ·  $($App.description)"
    [Windows.Automation.AutomationProperties]::SetName($box,$App.title)
    $row=[Windows.Controls.DockPanel]::new()
    if($App.section -eq 1){
        $icon=[Windows.Controls.Image]::new()
        $icon.Width=30;$icon.Height=30;$icon.Margin='0,0,10,0'
        $icon.Source=Get-HubIcon $App
        [Windows.Media.RenderOptions]::SetBitmapScalingMode($icon,'HighQuality')
        [void]$row.Children.Add($icon)
    }
    $caption=[Windows.Controls.TextBlock]::new()
    $caption.Text=$App.title;$caption.TextWrapping='Wrap';$caption.VerticalAlignment='Center'
    $caption.Foreground='White';$caption.FontSize=13
    [void]$row.Children.Add($caption)
    $box.Content=$row
    $box.Add_Click({
        param($sender,$eventArgs)
        $picked=$script:WinHub.Picked
        if($sender.IsChecked){[void]$picked.Add($sender.Uid)}else{[void]$picked.Remove($sender.Uid)}
        Set-HubCardState $sender.Parent $sender.IsChecked
        if((HubControl OnlySelected).IsChecked){Update-HubCatalog}else{Update-HubSummary}
    })
    $card.Child=$box
    $card
}
function Update-HubSummary {
    $hub=$script:WinHub
    $picked=$hub.Picked
    (HubControl Clear).IsEnabled=$picked.Count -gt 0
    (HubControl Picked).Text=if($picked.Count){
        $names=@($hub.Apps|Where-Object {$picked.Contains($_.id)}|ForEach-Object {$_.title})
        "$($picked.Count)   /   "+(($names|Select-Object -First 7) -join '   ·   ')+$(if($names.Count -gt 7){'   …'}else{''})
    }else{'Bifează opțiunile, apoi deschide WinUtil pentru a le revizui.'}
}
function Set-InstallPreset($id){
    $hub=$script:WinHub
    if($hub.Section -ne 1){return}
    $file=Join-Path ([Corevia.Look]::SettingsDirectory) 'apps-9.txt'
    $ids=switch($id){
        0 {'7zip','libreoffice','firefox','vlc'}
        1 {'steam','discord','obs','7zip'}
        2 {'7zip','notepadplus','hwinfo','cpuz','sharex'}
        3 {'7zip','chrome','vlc','notepadplus'}
        4 {'gimp','obs','vlc','sharex'}
        5 {if([IO.File]::Exists($file) -and [IO.FileInfo]::new($file).Length -lt 16384){[IO.File]::ReadAllLines($file)}}
    }
    foreach($a in $hub.Apps){if($a.id -in $ids){[void]$hub.Picked.Add($a.id)}}
    Update-HubCatalog
}
function Read-InstallInventory{
    $hub=$script:WinHub
    $hub.Local=@{}
    $paths='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    $apps=@(Get-ItemProperty $paths -ErrorAction SilentlyContinue|Where-Object DisplayName)
    foreach($a in $hub.Apps){
        $name=($a.title -replace ' \(.+$','').Trim()
        $pattern='^'+[regex]::Escape($name)+'(?:$|\s+[\d(])'
        $found=$apps|Where-Object {$_.DisplayName -match $pattern}|Select-Object -First 1
        if($found){$hub.Local[$a.id]="$($found.DisplayName)   $(if($found.PSObject.Properties['DisplayVersion']){$found.DisplayVersion})"}
    }
    (HubControl Filter9).IsEnabled=$true
    (HubControl Filter9).SelectedIndex=1
    Update-HubCatalog
}
function Update-HubCatalog {
    $hub=$script:WinHub
    $query=(HubControl Query).Text.Trim()
    $group=(HubControl Group).SelectedItem
    $all=(HubControl Group).SelectedIndex -lt 1
    $only=(HubControl OnlySelected).IsChecked
    $filter9=(HubControl Filter9).SelectedIndex
    $items=@($hub.Apps|Where-Object{
        ($hub.Section -ne 1 -or $filter9 -le 0 -or ($filter9 -eq 3 -and $hub.Newer.ContainsKey($_.id)) -or ($filter9 -in 1,2 -and ($hub.Local.ContainsKey($_.id) -eq ($filter9 -eq 1)))) -and
        ($all -or $_.group -eq $group) -and (!$only -or $hub.Picked.Contains($_.id)) -and
        ("$($_.title) $($_.description)".IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0)
    })
    (HubControl Count).Text="$($items.Count) / $($hub.Apps.Count)"
    (HubControl NoMatches).Visibility=if($items.Count){'Collapsed'}else{'Visible'}
    Update-HubSummary
    $list=HubControl Catalog
    foreach($panel in $list.Children){if($panel -is [Windows.Controls.WrapPanel]){$panel.Children.Clear()}}
    $list.Children.Clear()
    $grouped=(HubControl OrderBy).SelectedIndex -eq 0
    if($grouped){$items=@($items|Sort-Object group,title)}
    $prev=$null
    $panel=$null
    foreach($app in $items){
        if(!$panel -or ($grouped -and $prev -ne $app.group)){
            $prev=$app.group
            if($grouped){
                $header=[Windows.Controls.TextBlock]::new()
                $header.Text=([string]$prev -replace '^z__','')
                $header.Foreground=if($prev -like 'z__*'){'#FFD078'}else{[Corevia.Skin]::Highlight}
                $header.FontSize=15;$header.FontWeight='SemiBold';$header.Margin='0,8,0,10'
                [void]$list.Children.Add($header)
            }
            $panel=[Windows.Controls.WrapPanel]::new()
            [void]$list.Children.Add($panel)
        }
        $key="$($hub.Section)/$($app.id)"
        if(!$hub.Cards.ContainsKey($key)){$hub.Cards[$key]=New-HubCard $app}
        $card=$hub.Cards[$key]
        if($hub.Section -eq 1){
            $caption=$card.Child.Content.Children[1]
            $caption.Text=if($hub.Newer.ContainsKey($app.id)){"$($app.title)   $($hub.Newer[$app.id])"}elseif($hub.Local.ContainsKey($app.id)){"✓  "+$hub.Local[$app.id]}else{$app.title}
        }
        $selected=$hub.Picked.Contains($app.id)
        if($card.Child.IsChecked -ne $selected -or !$card.Background){
            $card.Child.IsChecked=$selected
            Set-HubCardState $card $selected
        }
        [void]$panel.Children.Add($card)
    }
}
function Set-HubSection([int]$Number){
    $hub=$script:WinHub
    $hub.Section=$Number
    (HubControl PresetBar).Visibility=if($Number -eq 1){'Visible'}else{'Collapsed'}
    (HubControl Filter9).SelectedIndex=0
    $hub.Apps=@($hub.Entries | Where-Object section -eq $Number)
    if(!$hub.Sets.ContainsKey($Number)){$hub.Sets[$Number]=[Collections.Generic.HashSet[string]]::new()}
    $hub.Picked=$hub.Sets[$Number]
    $hub.Switching=$true
    $group=HubControl Group
    $group.Items.Clear()
    [void]$group.Items.Add('Toate categoriile')
    foreach($name in $hub.Apps.group|Where-Object {$_}|Sort-Object -Unique){[void]$group.Items.Add($name)}
    $group.SelectedIndex=0
    (HubControl Query).Text=''
    (HubControl OnlySelected).IsChecked=$false
    $hub.Switching=$false
    Update-HubCatalog
    foreach($button in (HubControl Sections).Children){
        $button.Background=Brush $(if([int]$button.Uid -eq $Number){'#087FCA'}else{'#173B58'})
        $button.BorderBrush=Brush $(if([int]$button.Uid -eq $Number){'#54DBFF'}else{'#345D79'})
    }
    $entry=$hub.Sections[$Number-1]
    (HubControl SectionInfo).Text=$entry[1]
    (HubControl AppPanel).Visibility=if($hub.Apps.Count){'Visible'}else{'Collapsed'}
    (HubControl Details).Visibility=if($Number -eq 1){'Collapsed'}else{'Visible'}
    (HubControl DetailTitle).Text=$entry[0]
    (HubControl DetailBody).Text=$entry[2]
    (HubControl Launch).Content="WinUtil    /    $($entry[0])    →"
}
function Get-HubArguments($Hub,[bool]$Offline,[bool]$Ro){
    if($Hub.Section -notin 1..6){throw 'Invalid section'}
    if($Offline -and $Hub.Section -eq 1){throw 'Mod offline. Dezactivează modul offline pentru instalări.'}
    $line='-NoLogo -NoProfile -STA -File "'+$Hub.Workspace+'" -Section '+$Hub.Section
    if($Offline){$line+=' -Offline'}
    if($Ro){$line+=' -Romanian'}
    if($Hub.Section -in 1,2,3,6 -and $Hub.Picked.Count){
        $ids=($Hub.Picked|Sort-Object) -join ','
        if($ids -notmatch '^[a-zA-Z0-9._,-]{1,4096}$'){throw 'Invalid selection'}
        $line+=' -Selection "'+$ids+'"'
    }
    $line
}
function Start-HubWorkspace {
    $hub=$script:WinHub
    if($SmokeTest -or $SafeMode -or $hub.Process -or $hub.Checker -or $script:Worker){
        (HubControl WinStatus).Text='Pornirea este blocată în modul sigur sau în timpul unei operații.'
        return
    }
    try{
        $ro=!(Test-HubEnglish)
        $line=Get-HubArguments $hub $script:OfflineMode $ro
        $ps=Join-Path $PSHOME 'pwsh.exe'
        if(!(Test-Path $ps)){$ps=Join-Path $PSHOME 'powershell.exe'}
        if(!$hub.Valid -or !(Test-HubFiles $hub)){throw 'Fișiere WinUtil lipsă sau modificate. Extrage din nou pachetul complet.'}
        $prompt=if($ro){'WinUtil poate modifica Windows ca administrator. Unele comutatoare au efect imediat. Deschizi spațiul de lucru?'}else{'WinUtil can change Windows as administrator. Some switches take effect immediately. Open the workspace?'}
        if($hub.Section -eq 1 -and $hub.Picked.Count){
            $list=@($hub.Apps|Where-Object {$hub.Picked.Contains($_.id)}|ForEach-Object {"• "+$_.title})
            $prompt+="`n`n"+(($list|Select-Object -First 16) -join "`n") + $(if($list.Count -gt 16){"`n… +"+($list.Count-16)})
        }
        if([Windows.MessageBox]::Show($script:Window,$prompt,'Corevia  /  WinUtil','YesNo','Warning','No') -ne 'Yes'){return}
        $launch=@{FilePath=$ps;ArgumentList=$line;WorkingDirectory=(Split-Path $hub.Workspace);PassThru=$true;WindowStyle='Hidden';ErrorAction='Stop'}
        if(!$script:IsAdministrator){$launch.Verb='RunAs'}
        $hub.Process=Start-Process @launch
        if($hub.Section -eq 1){$hub.LastBatch=@($hub.Picked)}
        (HubControl Launch).IsEnabled=$false
        (HubControl WinStatus).Text='WinUtil este deschis. Închide-l pentru a reveni.'
        $hub.Poll.Start()
    }catch{(HubControl WinStatus).Text=[string]$_.Exception.Message}
}
function Test-HubFiles($Hub){
    $manifest=Join-Path $script:ToolRoot 'manifest.sha256'
    if(!(Test-Path $manifest)){return $false}
    $rows=Get-Content -LiteralPath $manifest
    foreach($file in 'Workspace.ps1','Apps.json','LICENSE.txt'){
        $rel="WinUtil\$file"
        $match=@($rows|Where-Object {$_.Length -gt 66 -and $_.Substring(66).Replace('/','\') -eq $rel})
        if($match.Count -ne 1 -or !(Test-Path -LiteralPath "$script:ToolRoot\$rel") -or (Get-FileHash -LiteralPath "$script:ToolRoot\$rel").Hash -ne $match[0].Substring(0,64)){return $false}
    }
    $true
}
function Set-HubResults($Info){
    $en=Test-HubEnglish
    (HubControl SystemLine).Text=$Info.System
    foreach($name in 'Windows','Office'){
        $rows=@(foreach($row in $Info.$name){
            $status=$row.Status
            if(!$en){
                $status=switch($status){
                    'Licensed'{'Activat'} 'Unlicensed'{'Neactivat'} 'Unknown'{'Stare necunoscută'} 'Notification'{'Notificare'}
                    'Initial grace'{'Perioadă de grație'} 'Extended grace'{'Grație extinsă'} 'Validation grace'{'Validare în curs'} default{$status}
                }
            }
            "$($row.Product)   /   $status   /   $($row.Channel)   $($row.Code)".Trim()
        })
        $field=if($name -eq 'Windows'){'WinLine'}else{'OfficeLine'}
        (HubControl $field).Text=if($rows.Count){$rows -join [Environment]::NewLine}elseif($en){"$name   /   No readable status. Check activation in Settings or Office → File → Account."}else{"$name   /   Stare indisponibilă. Verifică în Setări sau în Office → Fișier → Cont."}
    }
    (HubControl Targets).Text=switch($Info.Inventory){
        'Ready'{"$($Info.Edition)    →    "+($Info.Targets -join '   /   ')}
        'Admin'{'Verifică licențele în FULL pentru a vedea edițiile raportate de Windows.'}
        'None'{'Windows nu raportează nicio ediție țintă.'}
        default{'Lista edițiilor nu este disponibilă. Consultă documentația Microsoft.'}
    }
    (HubControl ScanState).Text='Verificare finalizată. Starea necunoscută nu înseamnă că produsul nu este activat.'
}
function Start-HubLicenseCheck {
    $hub=$script:WinHub
    if($hub.Reader -or $SmokeTest){return}
    try{
        $hub.Reader=[PowerShell]::Create()
        [void]$hub.Reader.AddScript('param($Path) . $Path; Get-CoreviaLicenseInfo').AddArgument((Join-Path $script:CoreRoot 'Licensing.ps1'))
        $hub.Handle=$hub.Reader.BeginInvoke()
        $hub.Started=[datetime]::UtcNow
        (HubControl ReadLicense).IsEnabled=$false
        foreach($key in 'SystemLine','WinLine','OfficeLine','Targets'){(HubControl $key).Text=''}
        (HubControl ScanState).Text='Se verifică licențele…'
        $hub.Poll.Start()
    }catch{
        if($hub.Reader){$hub.Reader.Dispose();$hub.Reader=$null}
        (HubControl ScanState).Text='Verificarea nu este disponibilă.'
    }
}
function Start-HubMediaQuery([switch]$Launch){
    $hub=$script:WinHub
    if($SmokeTest -or $SafeMode -or $hub.MediaReader -or !$script:IsAdministrator -or $script:Edition -ne 'Full'){return}
    if($Launch){
        $hub.PendingImage=(HubControl Images).SelectedItem
        if(!$hub.PendingImage){return}
        $note=if(Test-HubEnglish){'Use a verified Microsoft ISO. A clean install may erase files and applications. Back up your PC first. Open interactive Windows Setup?'}else{'Folosește un ISO Microsoft verificat. O instalare curată poate șterge datele și aplicațiile. Fă backup înainte. Deschizi Windows Setup?'}
        if([Windows.MessageBox]::Show($script:Window,($hub.PendingImage.Label+[Environment]::NewLine+$note),'Corevia / Windows Setup','YesNo','Warning','No') -ne 'Yes'){$hub.PendingImage=$null;return}
    }else{
        $hub.PendingImage=$null
        (HubControl Images).ItemsSource=$null
    }
    (HubControl ScanMedia).IsEnabled=$false
    (HubControl StartSetup).IsEnabled=$false
    (HubControl Images).IsEnabled=$false
    (HubControl MediaState).Text='Se verifică imaginea…'
    try{
        $hub.MediaReader=[PowerShell]::Create()
        [void]$hub.MediaReader.AddScript('param($Path,$Choice) . $Path; $images=@(Get-CoreviaMedia); if($Choice){Get-CoreviaSetupPlan $Choice $images}else{$images}').AddArgument((Join-Path $script:CoreRoot 'Licensing.ps1')).AddArgument($hub.PendingImage)
        $hub.MediaHandle=$hub.MediaReader.BeginInvoke()
        $hub.MediaStarted=[datetime]::UtcNow
        $hub.Poll.Start()
    }catch{Reset-HubMedia}
}
function Reset-HubMedia {
    $hub=$script:WinHub
    if($hub.MediaReader){$hub.MediaReader.Dispose();$hub.MediaReader=$null}
    (HubControl ScanMedia).IsEnabled=$true
    (HubControl Images).IsEnabled=$true
    (HubControl Images).ItemsSource=$null
    (HubControl StartSetup).IsEnabled=$false
    (HubControl MediaState).Text='Nu s-a găsit nicio imagine compatibilă. Verifică ISO-ul și semnătura Windows Setup.'
}
function Complete-HubMedia {
    $hub=$script:WinHub
    if(!$hub.MediaReader){return}
    if(!$hub.MediaHandle.IsCompleted){
        if(([datetime]::UtcNow-$hub.MediaStarted).TotalSeconds -gt 60 -and $hub.MediaReader.InvocationStateInfo.State -eq 'Running'){$null=$hub.MediaReader.BeginStop($null,$null)}
        return
    }
    try{
        $data=@($hub.MediaReader.EndInvoke($hub.MediaHandle))
        $target=$hub.PendingImage
        Reset-HubMedia
        if($target){
            if($data.Count -ne 1 -or $data[0].FilePath -ne $target.Setup -or $data[0].ArgumentList -ne "/ImageIndex $($target.Index)"){return}
            Start-Process -FilePath $data[0].FilePath -ArgumentList $data[0].ArgumentList -WorkingDirectory (Split-Path $target.Setup) -ErrorAction Stop
            (HubControl MediaState).Text='Continuă în Windows Setup.'
        }elseif($data.Count){
            (HubControl Images).ItemsSource=$data
            (HubControl MediaState).Text='Alege ediția. Nu se pornește nimic automat.'
        }
    }catch{Reset-HubMedia}
}
function Invoke-HubTick {
    Complete-HubMedia
    Complete-HubUpdates
    $hub=$script:WinHub
    if($hub.Process -and $hub.Process.HasExited){
        (HubControl WinStatus).Text=if($hub.Process.ExitCode -eq 0){'WinUtil a fost închis.'}else{'WinUtil s-a oprit. Verifică politica PowerShell și jurnalul WinUtil.'}
        $hub.Process.Dispose();$hub.Process=$null
        $hub.Newer=@{};$hub.Local=@{};$hub.Picked.Clear()
        if($hub.Section -eq 1){Update-HubCatalog}
        (HubControl Launch).IsEnabled=$true
    }
    if($hub.Reader -and $hub.Handle.IsCompleted){
        try{
            $info=@($hub.Reader.EndInvoke($hub.Handle))
            if(!$info.Count -or !$info[-1].System){throw 'No result'}
            Set-HubResults $info[-1]
        }catch{(HubControl ScanState).Text='Verificarea nu este disponibilă.'}
        finally{
            $hub.Reader.Dispose();$hub.Reader=$null
            (HubControl ReadLicense).IsEnabled=$true
        }
    }elseif($hub.Reader -and ([datetime]::UtcNow-$hub.Started).TotalSeconds -gt 40 -and $hub.Reader.InvocationStateInfo.State -eq 'Running'){
        $null=$hub.Reader.BeginStop($null,$null)
        (HubControl ScanState).Text='Verificarea nu este disponibilă.'
    }
    if(!$hub.Checker -and !$hub.MediaReader -and !$hub.Reader -and !$hub.Process){$hub.Poll.Stop()}
}
function Test-HubLayout {
    $hub=$script:WinHub
    if(!$hub.Valid -or $hub.Apps.Count -ne 237 -or $hub.Entries.Count -ne 318 -or !(HubControl Mit).Text.Contains('CT Tech Group LLC')){throw 'Missing WinUtil assets'}
    $click=[Windows.Controls.Button]::ClickEvent
    (HubControl Query).Text='7-Zip'
    Set-InstallPreset 2
    if($hub.Picked.Count -ne 5 -or !$hub.Picked.Contains('hwinfo')){throw 'Technician preset'}
    $hub.Picked.Clear();Update-HubCatalog
    $entry=$hub.Cards['1/7zip'].Child
    if($hub.Icons.Count -ne 237 -or (HubControl Count).Text -notmatch '^[1-9]'){throw 'Invalid icons or search'}
    if(!$entry){throw 'Search result missing'}
    $entry.IsChecked=$true
    $entry.RaiseEvent([Windows.RoutedEventArgs]::new($click))
    (HubControl Query).Text=''
    (HubControl Group).SelectedIndex=1
    if(!$hub.Picked.Contains('7zip')){throw 'Selection lost'}
    (HubControl OrderBy).SelectedIndex=1
    (HubControl Query).Text='no-match-qa-9876'
    if((HubControl NoMatches).Visibility -ne 'Visible'){throw 'Missing empty state'}
    (HubControl ResetFilters).RaiseEvent([Windows.RoutedEventArgs]::new($click))
    (HubControl OnlySelected).IsChecked=$true
    (HubControl OnlySelected).RaiseEvent([Windows.RoutedEventArgs]::new($click))
    if((HubControl Catalog).Children[0].Children.Count -ne 1 -or !$entry.IsChecked){throw 'Selection filter'}
    (HubControl OnlySelected).IsChecked=$false
    (HubControl OrderBy).SelectedIndex=0
    (HubControl Group).SelectedIndex=0
    if((Get-HubArguments $hub $false $false) -notmatch ' -Selection "7zip"'){throw 'Selection handoff failed'}
    $blocked=$false
    try{$null=Get-HubArguments $hub $true $false}catch{$blocked=$true}
    if(!$blocked){throw 'Offline installation allowed'}
    foreach($btn in (HubControl Sections).Children){
        $btn.RaiseEvent([Windows.RoutedEventArgs]::new($click))
        if($hub.Section -ne 1 -and $hub.Apps.Count){
            $sample=$hub.Apps[0].id
            [void]$hub.Picked.Add($sample)
            if(!(Get-HubArguments $hub $true $true).Contains($sample)){throw 'Missing selection'}
            $hub.Picked.Clear()
        }
        if($hub.Section -ne $btn.Uid){throw 'Incorrect workspace'}
        if($hub.Section -ne 1 -and (Get-HubArguments $hub $true $true) -match 'Selection'){throw 'Selection leaked'}
    }
    (HubControl Iso).RaiseEvent([Windows.RoutedEventArgs]::new($click))
    if($hub.Section -ne 5 -or (C 'MainTabs').SelectedItem.Header -ne 'WinUtil'){throw 'ISO navigation'}
    (HubControl WinCredits).RaiseEvent([Windows.RoutedEventArgs]::new($click))
    if((C 'MainTabs').SelectedItem.Header -ne 'Autori și licențe'){throw 'Credits navigation'}
    Set-HubSection 1
    (HubControl Clear).RaiseEvent([Windows.RoutedEventArgs]::new($click))
    if($hub.Picked.Count){throw 'Clear failed'}
    (C 'MainTabs').SelectedIndex=0
    'HUB_OK routes=6 apps=237 search selection offline licensing credits'
}
function Save-HubDemo($Root,$Directory) {
    $hub=$script:WinHub
    $tabs=C 'MainTabs'
    $Root.Width=1680;$Root.Height=1240
    try{
        foreach($id in '7zip','firefox','vlc'){[void]$hub.Picked.Add($id)}
        Update-HubCatalog
        Set-HubResults ([pscustomobject]@{
            System='Windows 11 Home  /  24H2  /  26100  /  x64    ·    DEMO'
            Windows=@([pscustomobject]@{Product='Windows 11 Home';Status='Licensed';Channel='RETAIL';Code=''})
            Office=@([pscustomobject]@{Product='Microsoft 365 Apps';Status='Licensed';Channel='Click-to-Run';Code=''})
            Edition='Core';Targets=@('Professional','Education');Inventory='Ready'
        })
        foreach($name in 'pc-toolkit','winutil','licensing','credits'){
            $key=@{'pc-toolkit'='Rezumat';winutil='WinUtil';licensing='Licențiere';credits='Autori și licențe'}[$name]
            $tabs.SelectedItem=$tabs.Items|Where-Object Header -eq $key|Select-Object -First 1
            Set-PCMNavigationSelection $key
            $Root.UpdateLayout()
            [Corevia.FieldLanguage]::Refresh()
            $Root.UpdateLayout()
            $Root.Measure([Windows.Size]::new(1680,1240))
            $Root.Arrange([Windows.Rect]::new(0,0,1680,1240))
            if((C 'NavScrollViewer').ScrollableHeight -gt 1){throw 'Menu cropped'}
            $img=[Windows.Media.Imaging.RenderTargetBitmap]::new(1680,1240,96,96,[Windows.Media.PixelFormats]::Pbgra32)
            $img.Render($Root)
            $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
            $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
            $s=[IO.File]::Create((Join-Path $Directory "$name-en-9.7.0.png"))
            try{$encoder.Save($s)}finally{$s.Dispose()}
        }
    }finally{
        $Root.Width=[double]::NaN;$Root.Height=[double]::NaN
        $tabs.SelectedIndex=0
        $Root.UpdateLayout()
        $hub.Picked.Clear()
        Update-HubCatalog
    }
}
function Initialize-PCMWindowsHub {
    $view=[Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $script:CoreRoot 'WindowsHub.xaml')))
    $script:WinHub=$hub=@{ReviewPending=$false;Local=@{};Newer=@{};Checker=$null;LastBatch=@();View=$view;Section=1;Cards=@{};Icons=@{};Sets=@{};Entries=@();Apps=@()
        Workspace=Join-Path $script:ToolRoot 'WinUtil\Workspace.ps1'
        Poll=[Windows.Threading.DispatcherTimer]::new()
        Sections=@(
            @('Install','Caută în catalog sau selectează aplicații pentru instalare.',''),
            @('Tweaks','Personalizează Windows și aplică profiluri.','Verifică opțiunile înainte de aplicare. Comutatoarele pot avea efect imediat. Creează un punct de restaurare.'),
            @('Config','Funcții opționale și instrumente de reparare.','Gestionează componentele Windows, repară fișierele de sistem sau deschide panourile clasice.'),
            @('Updates','Alege politica de actualizare.','Verifică regulile organizației. Dezactivarea actualizărilor poate opri remedierile de securitate.'),
            @('Win11ISO','Pregătește o imagine Windows 11.','Folosește o imagine oficială Microsoft. Scrierea pe USB poate șterge toate datele de pe unitatea aleasă.'),
            @('AppX','Aplicații integrate în Windows.','Verifică lista de pachete înainte de eliminare. Unele aplicații depind de componente comune.')
        )
    }
    foreach($page in @($view.Children)){
        $view.Children.Remove($page)
        [void](C 'MainTabs').Items.Add($page)
    }
    foreach($label in 'Office PC','Gaming PC','Technician PC','Fresh Windows','Media & Design','Custom'){[void](HubControl Preset9).Items.Add($label)}
    (HubControl Preset9).SelectedIndex=0
    $labels=if($(if($SmokeTest){$env:COREVIA_TEST_LANG -ne 'ro'}else{![Corevia.Look]::Romanian})){'All','Installed','Not detected','Updates found'}else{'Toate','Instalate','Neidentificate','Actualizări'}
    foreach($label in $labels){[void](HubControl Filter9).Items.Add($label)}
    (HubControl Updates93).Add_Click({Start-HubUpdates})
    (HubControl Review93).Add_Click({
        $hub=$script:WinHub
        if(!$hub.LastBatch.Count){(HubControl WinStatus).Text=DeskText 'No prior selection.' 'Nu există o selecție anterioară.';return}
        if($hub.Checker -or $hub.Process -or $SafeMode -or $script:OfflineMode -or $SmokeTest){
            (HubControl WinStatus).Text=DeskText 'Wait for WinUtil and connect to check versions.' 'Așteaptă WinUtil și conectează-te pentru verificarea versiunilor.'
            return
        }
        $hub.Picked.Clear();$hub.ReviewPending=$true
        Start-HubUpdates
        if(!$hub.Checker){$hub.ReviewPending=$false}
    })
    (HubControl Filter9).IsEnabled=$false
    (HubControl AddPack9).Add_Click({Set-InstallPreset (HubControl Preset9).SelectedIndex})
    (HubControl SavePack9).Add_Click({
        try{
            if(!$script:WinHub.Picked.Count){return}
            $dir=[Corevia.Look]::SettingsDirectory
            [void][IO.Directory]::CreateDirectory($dir)
            [IO.File]::WriteAllLines((Join-Path $dir 'apps-9.txt'),[string[]]@($script:WinHub.Picked))
            (HubControl WinStatus).Text=DeskText 'Saved as Custom.' 'Salvat ca profil Custom.'
        }catch{(HubControl WinStatus).Text=$_.Exception.Message}
    })
    (HubControl ReadPack9).Add_Click({try{Read-InstallInventory}catch{(HubControl WinStatus).Text=$_.Exception.Message}})
    $hub.Poll.Interval=[timespan]::FromMilliseconds(400)
    $hub.Poll.Add_Tick({Invoke-HubTick})
    $script:Window.Add_Closed({
        $script:WinHub.Poll.Stop()
        if($script:WinHub.Checker){[void]$script:WinHub.Checker.BeginStop($null,$null)}
        if($script:WinHub.MediaReader){$null=$script:WinHub.MediaReader.BeginStop($null,$null)}
        if($script:WinHub.Reader){$null=$script:WinHub.Reader.BeginStop($null,$null)}
        if($script:WinHub.Process){$script:WinHub.Process.Dispose()}
    })
    for($i=1;$i -le 6;$i++){
        $b=[Windows.Controls.Button]::new()
        $b.Uid=[string]$i;$b.Foreground='White';$b.Content=$hub.Sections[$i-1][0]
        $b.Add_Click({param($source,$evt) Set-HubSection ([int]$source.Uid)})
        [void](HubControl Sections).Children.Add($b)
    }
    try{
        $hub.Valid=Test-HubFiles $hub
        if($hub.Valid){
            $hub.Entries=@([IO.File]::ReadAllText("$script:ToolRoot\WinUtil\Apps.json")|ConvertFrom-Json|Sort-Object title)
            (HubControl Mit).Text=[IO.File]::ReadAllText("$script:ToolRoot\WinUtil\LICENSE.txt")
        }
    }catch{$hub.Valid=$false}
    if(!$hub.Valid){
        (HubControl WinStatus).Text='Fișiere WinUtil lipsă sau modificate. Extrage din nou pachetul complet.'
        (HubControl Launch).IsEnabled=$false
        (HubControl Mit).Text='WinUtil  /  MIT  /  Copyright (c) 2022 CT Tech Group LLC'
    }
    $group=HubControl Group
    [void]$group.Items.Add('Toate categoriile')

    $group.SelectedIndex=0
    $refresh={if(!$script:WinHub.Switching){Update-HubCatalog}}
    $group.Add_SelectionChanged($refresh)
    (HubControl Filter9).Add_SelectionChanged($refresh)
    (HubControl OrderBy).Add_SelectionChanged($refresh)
    (HubControl ResetFilters).Add_Click({Set-HubSection $script:WinHub.Section})
    (HubControl Query).Add_TextChanged($refresh)
    (HubControl OnlySelected).Add_Click($refresh)
    (HubControl Clear).Add_Click({$script:WinHub.Picked.Clear();Update-HubCatalog})
    (HubControl Launch).Add_Click({Start-HubWorkspace})
    (HubControl WinCredits).Add_Click({Invoke-PCMNavigateToTab (HubControl CreditsPage)})
    (HubControl ReadLicense).Add_Click({Start-HubLicenseCheck})
    (HubControl Iso).Add_Click({Set-HubSection 5;Invoke-PCMNavigateToTab (HubControl WinPage)})
    (HubControl ScanMedia).IsEnabled=$script:IsAdministrator -and $script:Edition -eq 'Full' -and !$SafeMode
    (HubControl ScanMedia).Add_Click({Start-HubMediaQuery})
    (HubControl Images).Add_SelectionChanged({(HubControl StartSetup).IsEnabled=$null -ne (HubControl Images).SelectedItem})
    (HubControl StartSetup).Add_Click({Start-HubMediaQuery -Launch})
    $hub.Urls=@{
        Repo='https://github.com/ChrisTitusTech/winutil/tree/26.12.13';Docs='https://winutil.christitus.com/';Corevia='https://corevia.ro/en/tools/toolkit/'
        Activation='ms-settings:activation';Change='ms-settings:activation';Update='ms-settings:windowsupdate'
        Office='https://support.microsoft.com/en-us/office/activate-office-5bd38f38-db92-448b-a982-ad170b1e187e'
        Trouble='https://support.microsoft.com/en-us/windows/get-help-with-windows-activation-errors-09d8fb64-6768-4815-0c30-159fa7d89d85'
        Paths='https://learn.microsoft.com/windows/deployment/upgrade/windows-edition-upgrades'
        Media='https://www.microsoft.com/software-download/windows11'
    }
    foreach($id in $hub.Urls.Keys){
        (HubControl $id).Add_Click({
            param($source,$evt)
            $url=$script:WinHub.Urls[$source.Name]
            if($SmokeTest -or !$url){return}
            try{Start-Process -FilePath $url -ErrorAction Stop}catch{[void][Windows.MessageBox]::Show($script:Window,[string]$_.Exception.Message,'Corevia')}
        })
    }
    Set-HubSection 1
}
