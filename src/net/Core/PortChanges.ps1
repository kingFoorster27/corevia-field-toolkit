# Store only the visible port fields needed for comparison, never the connection.
function New-PortReference($Data,$View=$null){
    $rows=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    if(!$View){$View=Get-RouterView $Data}
    foreach($row in $view.Ports){
        if(!$row.Port){continue}
        $rows[[string]$row.Port]=$row
    }
    [pscustomobject]@{
        Rows=$rows;Time=$Data.Stamp;Device=$Data.Device;Label=$view.Name
        Partial=[bool]$Data.Missing
    }
}
function Compare-PortReference($Reference,$Current){
    if(!$Reference -or !$Current -or $Reference.Device -ne $Current.Device -or $Reference.Label -ne $Current.Label){throw 'Identitatea echipamentului s-a schimbat. Fixează o referință nouă.'}
    if(!$Reference.Rows.Count -or !$Current.Rows.Count){throw 'Interfețe indisponibile. Comparația este suspendată.'}
    $list=[Collections.Generic.List[object]]::new()
    function Record($Field,$Before,$After,$Difference){
        $list.Add([pscustomobject][ordered]@{Port=$name;Indicator=$Field;Referință=$Before;Acum=$After;Diferență=$Difference})
    }
    foreach($name in $Reference.Rows.Keys){
        if(!$Current.Rows.ContainsKey($name)){Record 'Interfață' 'Prezentă' 'Absentă' 'Nereobservată';continue}
        $a=$Reference.Rows[$name];$b=$Current.Rows[$name]
        foreach($key in 'Stare','Viteză','Duplex','PoE','MAC'){
            if($a.$key -ne $b.$key -and $a.$key -ne '—' -and $b.$key -ne '—'){
                Record $key $a.$key $b.$key 'Schimbare'
            }
        }
        $old=@($a.'Erori RX/TX' -split ' / ')+@($a.Deconectări)
        $new=@($b.'Erori RX/TX' -split ' / ')+@($b.Deconectări)
        foreach($j in 0..2){
            if($old[$j] -notmatch '^\d+$' -or $new[$j] -notmatch '^\d+$'){continue}
            $delta=[decimal]$new[$j]-[decimal]$old[$j]
            if($delta -eq 0){continue}
            $description=if($delta -lt 0){'Contor redus / resetat'}else{"+$delta"}
            Record @('Erori RX','Erori TX','Deconectări')[$j] $old[$j] $new[$j] $description
        }
    }
    foreach($name in $Current.Rows.Keys){
        if(!$Reference.Rows.ContainsKey($name)){Record 'Interfață' 'Absentă' 'Prezentă' 'Nouă'}
    }
    return $list.ToArray()
}
function Update-PortChanges {
    $grid=C 'PortChanges';$hint=C 'ChangeHint'
    $grid.Visibility='Collapsed';$grid.ItemsSource=$null
    (C 'PinPorts').IsEnabled=(!$script:Worker -and $script:PortCurrent -and $script:PortCurrent.Rows.Count -gt 0)
    (C 'ResetPorts').IsEnabled=[bool]$script:PortReference
    (C 'DemoChanges').Visibility=if(!$script:RouterLogin -and $script:PortCurrent -and $script:PortCurrent.Device -eq 'DEMO'){'Visible'}else{'Collapsed'}
    if(!$script:PortReference){
        $hint.Text='Fixează citirea de acum, apoi actualizează pentru a compara starea, viteza și contoarele.'
        return
    }
    try{
        $changes=@(Compare-PortReference $script:PortReference $script:PortCurrent)
        $hint.Text="Referință: $($script:PortReference.Time.ToLocalTime().ToString('HH:mm:ss'))   /   $($changes.Count) diferențe"
        if($script:PortReference.Partial -or $script:PortCurrent.Partial){$hint.Text+='   •   Date parțiale. Se compară doar valorile disponibile.'}
        if($changes.Count){$grid.ItemsSource=$changes;$grid.Visibility='Visible'}
    }catch{$hint.Text=$_.Exception.Message}
}
function Initialize-PortChanges {
    (C 'PinPorts').Add_Click({$script:PortReference=$script:PortCurrent;Update-PortChanges})
    (C 'ResetPorts').Add_Click({$script:PortReference=$null;Update-PortChanges})
    (C 'DemoChanges').Add_Click({
        if($script:RouterLogin -or $script:PortCurrent.Device -ne 'DEMO'){return}
        if(!$script:PortReference){$script:PortReference=$script:PortCurrent}
        $demo=Get-RouterExample
        $demo.Traffic[2].'rx-bits-per-second'=24000000
        $demo.Links[0].rate='100Mbps'
        $demo.Interfaces[1].running='false'
        $demo.Interfaces[1].'link-downs'=2
        $demo.Interfaces[5].'rx-error'=6
        $demo.Links=@($demo.Links|Where-Object name -ne 'ether2')
        $demo.Traffic=@($demo.Traffic|Where-Object name -ne 'ether2')
        Show-RouterData $demo -Example
    })
    Update-PortChanges
}
