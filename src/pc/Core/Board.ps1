# Local layout only: references to the original controls stay in memory.
function New-BoardGroup($Panel,$Title,[string[]]$Labels,[int[]]$Compact,[string[]]$Exclude=@()){
    $tiles=@()
    $i=0
    foreach($child in @($Panel.Children)){
        if($child.Name -in $Exclude){continue}
        if($i -ge $Labels.Count){throw "Structură neașteptată: $Title"}
        $tiles+=[pscustomobject]@{Id=$i;Label=$Labels[$i];Control=$child;On=$true}
        $i++
    }
    if($tiles.Count -ne $Labels.Count){throw "Număr incorect de carduri: $Title"}
    @{Panel=$Panel;Title=$Title;Tiles=$tiles;Compact=$Compact;Columns=$Panel.Columns}
}
function Get-BoardLayout($Groups,$Preset='Default'){
    $result=@()
    foreach($g in $Groups){
        $indices=if($Preset -eq 'Compact'){@($g.Compact)+@(0..($g.Tiles.Count-1)|Where-Object {$_ -notin $g.Compact})}else{0..($g.Tiles.Count-1)}
        $result+=@{Items=@(foreach($i in $indices){[pscustomobject]@{Id=$i;On=($Preset -ne 'Compact' -or $i -in $g.Compact)}})}
    }
    return $result
}
function ConvertTo-BoardLayout($Groups,$Plan){
    if($Plan.Count -ne $Groups.Count){throw 'Profil incompatibil.'}
    $list=@()
    for($i=0;$i -lt $Groups.Count;$i++){
        $seen=@{};$group=$Groups[$i]
        $items=@(foreach($tile in $Plan[$i].Items){
            if($tile.Id -isnot [int] -and $tile.Id -isnot [long]){throw 'Identificator invalid.'}
            $id=[int]$tile.Id
            if($id -lt 0 -or $id -ge $group.Tiles.Count -or $seen.ContainsKey($id) -or $tile.On -isnot [bool]){throw 'Card invalid sau repetat.'}
            $seen[$id]=$true
            [pscustomobject]@{Id=$id;On=$tile.On}
        })
        if($seen.Count -ne $group.Tiles.Count -or !@($items|Where-Object On).Count){throw "Păstrează cel puțin un card în $($group.Title)."}
        $list+=@{Items=$items}
    }
    return $list
}
function Update-BoardColumns($Panel){
    $limit=[int]$Panel.Uid
    $width=if($Panel.Name -eq 'RouterCards'){190}else{120}
    if($Panel.ActualWidth -gt 0){$limit=[math]::Min($limit,[math]::Max(1,[int][math]::Floor($Panel.ActualWidth/$width)))}
    $Panel.Columns=[math]::Max(1,[math]::Min($limit,[int]$Panel.Tag))
}
function Set-BoardLayout($Groups,$Plan){
    $valid=@(ConvertTo-BoardLayout $Groups $Plan)
    for($i=0;$i -lt $Groups.Count;$i++){
        $g=$Groups[$i]
        foreach($row in $g.Tiles){$g.Panel.Children.Remove($row.Control)}
        foreach($item in $valid[$i].Items){
            $tile=$g.Tiles[$item.Id]
            $tile.On=$item.On
            $tile.Control.Visibility=if($tile.On){'Visible'}else{'Collapsed'}
            [void]$g.Panel.Children.Add($tile.Control)
        }
        $g.Panel.Tag=@($valid[$i].Items|Where-Object On).Count
        Update-BoardColumns $g.Panel
    }
}
function Save-BoardLayout($Board,$Draft){
    $valid=@(ConvertTo-BoardLayout $Board.Groups $Draft)
    if(!$Board.Check){
        $json=@{Version=1;Groups=$valid}|ConvertTo-Json -Depth 6 -Compress
        $file=$Board.File
        [void][IO.Directory]::CreateDirectory((Split-Path $file))
        $temp=$file+'.'+[guid]::NewGuid().ToString('N')
        try{
            [IO.File]::WriteAllText($temp,$json)
            if([IO.File]::Exists($file)){[IO.File]::Replace($temp,$file,($file+'.bak'))}else{[IO.File]::Move($temp,$file)}
        }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
    }
    Set-BoardLayout $Board.Groups $valid
    $Board.Plan=$valid
}
function Initialize-Board($Owner,$Root,$Edition,$Groups,[switch]$Check,[switch]$Safe){
    $board=@{Owner=$Owner;Root=$Root;Groups=$Groups;File=Join-Path $Root "Config\dashboard-$Edition.json";Check=[bool]($Check -or $Safe)}
    $board.Plan=@(Get-BoardLayout $Groups)
    if(!$Check -and !$Safe){
        foreach($file in $board.File,($board.File+'.bak')){
            if(![IO.File]::Exists($file)){continue}
            try{
                if([IO.FileInfo]::new($file).Length -gt 65536){throw 'Profil prea mare.'}
                $obj=[IO.File]::ReadAllText($file)|ConvertFrom-Json -ErrorAction Stop
                if($obj.Version -ne 1){throw 'Versiune necunoscută.'}
                $board.Plan=@(ConvertTo-BoardLayout $Groups $obj.Groups)
                if($file -ne $board.File){$Owner.FindName('EditBoard').ToolTip='Am recuperat profilul precedent.'}
                break
            }catch{$Owner.FindName('EditBoard').ToolTip='Profil invalid. Am încărcat configurația inițială.'}
        }
    }
    foreach($group in $Groups){
        $group.Panel.Uid=[string]$group.Columns
        $group.Panel.Add_SizeChanged({param($source,$evt) Update-BoardColumns $source})
    }
    Set-BoardLayout $Groups $board.Plan
    $trigger=$Owner.FindName('EditBoard')
    $trigger.Tag=$board
    $trigger.Add_Click({param($source,$evt)Show-BoardEditor $source.Tag})

}
function Show-BoardEditor($Board,[switch]$Check){
    $content=@'
<TextBlock Text="Personalizează dashboardul" FontSize="21" FontWeight="SemiBold"/>
<TextBlock Text="Bifează ce vrei să vezi și mută elementele cu săgețile. Modificările se aplică numai după salvare."/>
<WrapPanel><Button Name="Normal" Content="Implicit"/><Button Name="Compact" Content="Compact"/><Button Name="Commit" Background="#087767" Content="Salvează"/><Button Name="Discard" Content="Anulează"/></WrapPanel>
<TextBlock Name="Feedback" TextWrapping="Wrap" Foreground="#F6C470"/>
<StackPanel Name="Tiles"/>
'@
    $dlg=New-CoreviaDarkWindow $Board.Owner $Board.Root 'Dashboard' $content 690 725
    if($Board.Check -and !$Check){$dlg.FindName('Feedback').Text='Mod sigur: modificările se aplică numai în sesiunea curentă.'}
    $draft=@{Plan=@(ConvertTo-BoardLayout $Board.Groups $Board.Plan)}
    $render={
        $hostPanel=$dlg.FindName('Tiles')
        $hostPanel.Children.Clear()
        for($g=0;$g -lt $Board.Groups.Count;$g++){
            $group=$Board.Groups[$g]
            $head=[Windows.Controls.TextBlock]::new()
            $head.Text=$group.Title.ToUpperInvariant()
            $head.Style=$dlg.FindResource('Section')
            [void]$hostPanel.Children.Add($head)
            $items=$draft.Plan[$g].Items
            for($i=0;$i -lt $items.Count;$i++){
                $tile=$items[$i]
                $line=[Windows.Controls.DockPanel]::new()
                $line.Background=if($i%2){'#0D2134'}else{'#132C43'}
                $line.Margin='0,0,0,3'
                foreach($delta in 1,-1){
                    $btn=[Windows.Controls.Button]::new()
                    $btn.Content=if($delta -eq 1){'↓'}else{'↑'}
                    $btn.ToolTip=if($delta -eq 1){'Mută mai jos'}else{'Mută mai sus'}
                    $btn.IsEnabled=($i+$delta -ge 0 -and $i+$delta -lt $items.Count)
                    $btn.Tag=@{Group=$g;From=$i;To=$i+$delta}
                    $btn.Padding='13,4';$btn.Margin='2,4,8,4'
                    $btn.Add_Click({param($source,$evt)
                        $t=$source.Tag;$order=$draft.Plan[$t.Group].Items
                        $order[$t.From],$order[$t.To]=$order[$t.To],$order[$t.From]
                        & $render
                    })
                    [Windows.Controls.DockPanel]::SetDock($btn,'Right')
                    [void]$line.Children.Add($btn)
                }
                $box=[Windows.Controls.CheckBox]::new()
                $box.Content=$group.Tiles[$tile.Id].Label
                $box.Foreground='White';$box.Margin='14,7,4,7';$box.VerticalAlignment='Center'
                $box.Tag=$tile;$box.IsChecked=$tile.On
                $box.Add_Click({param($source,$evt)$source.Tag.On=[bool]$source.IsChecked})
                [void]$line.Children.Add($box)
                [void]$hostPanel.Children.Add($line)
            }
        }
    }
    $dlg.FindName('Normal').Add_Click({$draft.Plan=@(Get-BoardLayout $Board.Groups);& $render})
    $dlg.FindName('Compact').Add_Click({$draft.Plan=@(Get-BoardLayout $Board.Groups Compact);& $render})
    $dlg.FindName('Discard').Add_Click({$dlg.Close()})
    $dlg.FindName('Commit').Add_Click({
        try{Save-BoardLayout $Board $draft.Plan;$dlg.Close()}
        catch{$dlg.FindName('Feedback').Text="Nu s-a salvat. $($_.Exception.Message)"}
    })
    & $render
    if($Check){
        $dlg.Opacity=0;$dlg.ShowInTaskbar=$false;$dlg.Width=545;$dlg.Height=375;$dlg.Show()
        try{
            $click=[Windows.Controls.Button]::ClickEvent
            $dlg.FindName('Compact').RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $line=$dlg.FindName('Tiles').Children[1]
            if($script:UiSnapshotPath){
                $dlg.Width=735;$dlg.Height=692;$dlg.UpdateLayout()
                Save-DemoPanel $dlg 'personalizare'
            }
            $first=$draft.Plan[0].Items[0].Id
            $line.Children[0].RaiseEvent([Windows.RoutedEventArgs]::new($click))
            if($draft.Plan[0].Items[1].Id -ne $first){throw 'Mutare eșuată.'}
            Save-BoardLayout $Board $draft.Plan
            $dlg.FindName('Normal').RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Save-BoardLayout $Board $draft.Plan
            $dlg.UpdateLayout()
        }finally{$dlg.Close()}
        return
    }
    [void]$dlg.ShowDialog()
}
