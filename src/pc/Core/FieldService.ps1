# Comparisons use snapshots, never a reference to a mutable audit.
function Measure-PCMFieldThroughput {
    # Fixed workload: median of three in-memory checks, no disk or network.
    $data=[byte[]]::new(1MB)
    $hash=[Security.Cryptography.SHA256]::Create()
    try{
        $null=$hash.ComputeHash($data)
        $values=foreach($pass in 1..3){
            $watch=[Diagnostics.Stopwatch]::StartNew()
            for($i=0;$i -lt 8;$i++){$null=$hash.ComputeHash($data)}
            $watch.Stop()
            8.0/$watch.Elapsed.TotalSeconds
        }
        [math]::Round(($values|Sort-Object)[1],2)
    }finally{$hash.Dispose()}
}

function New-PCMFieldSnapshot($Report){
    $volume=@($Report.Inventory['Volume locale']|Where-Object Unitate -eq $env:SystemDrive|Select-Object -First 1)
    [pscustomobject]@{
        Computer=$Report.ComputerName;Time=$Report.CompletedAt;Drive=$env:SystemDrive
        Free=$(if($volume.Count){$volume[0].FreeBytes})
        Throughput=$Report.FieldMiBps
        Cpu=$Report.Metrics.CpuLoadPct;Ram=$Report.Metrics.MemoryUsedPct
        Critical=$Report.Metrics.Critical;Warnings=$Report.Metrics.Warnings
        Restart=$Report.Metrics.PendingReboot;Errors=@($Report.AuditErrors|Where-Object {$_}).Count
        Profile=[string]$Report.Profile
        Alerts=@(foreach($f in $Report.Findings){
            if($f.Severitate -in 'Critic','Avertizare' -and $f.Constatare){
                [pscustomobject]@{Category=[string]$f.Categorie;Title=[string]$f.Constatare;Level=[string]$f.Severitate}
            }
        })
    }
}

function Compare-PCMFieldAlerts($Before,$After){
    if(!$Before -or !$After -or !$Before.Computer -or $Before.Computer -ne $After.Computer -or $Before.Profile -ne $After.Profile -or $Before.Drive -ne $After.Drive){return}
    $left=@{};$right=@{}
    foreach($side in 'left','right'){
        $map=if($side -eq 'left'){$left}else{$right}
        $rows=if($side -eq 'left'){$Before.Alerts}else{$After.Alerts}
        foreach($row in $rows){
            $key="$($row.Category)|$($row.Title)"
            if(!$map.ContainsKey($key) -or $row.Level -eq 'Critic'){$map[$key]=$row}
        }
    }
    foreach($key in @(($left.Keys+$right.Keys)|Sort-Object -Unique)){
        $a=$left[$key];$b=$right[$key]
        $item=if($b){$b}else{$a}
        $state=if(!$a){'Nouă'}elseif(!$b){'Nereobservată'}elseif($a.Level -eq $b.Level){'Persistă'}elseif($b.Level -eq 'Critic'){'Agravată'}else{'Atenuată'}
        [pscustomobject][ordered]@{
            Evoluție=$state;Categorie=$item.Category;Constatare=$item.Title
            Inițial=if($a){$a.Level}else{'—'};Final=if($b){$b.Level}else{'—'}
        }
    }
}

function Compare-PCMFieldSnapshot($Before,$After){
    if(!$Before -or !$After -or !$Before.Computer -or $Before.Computer -ne $After.Computer -or $Before.Drive -ne $After.Drive){return}
    foreach($row in @(@('Free',"Spațiu liber $($Before.Drive)",1MB,'MiB'),@('Throughput','SHA-256',1,'MiB/s'),@('Cpu','CPU',1,'%'),@('Ram','RAM',1,'%'),@('Critical','Critice',1,''),@('Warnings','Avertizări',1,''))){
        $key=$row[0]
        if($null -eq $Before.$key -or $null -eq $After.$key){continue}
        $a=[double]$Before.$key/$row[2];$b=[double]$After.$key/$row[2]
        $unit=if($row[3] -eq '%'){'pp'}else{$row[3]}
        [pscustomobject][ordered]@{
            Indicator=$row[1];Înainte=('{0:0.##} {1}' -f $a,$row[3]);După=('{0:0.##} {1}' -f $b,$row[3])
            Diferență=('{0:+0.##;-0.##;0} {1}' -f ($b-$a),$unit)
        }
    }
}

function Get-PCMRemainingTime($Context,$Steps,$Index,$Elapsed,$Percent=-1){
    $future=0
    if($Context.Workflow){
        for($i=$Index+1;$i -lt $Steps.Count;$i++){$future+=$Steps[$i].DuratăEstimatăSecunde}
    }
    $left=if($Percent -gt 0 -and $Elapsed -ge 2){$Elapsed*(100-$Percent)/$Percent}else{[double]$Context.ExpectedSeconds-$Elapsed}
    if($left -le 0 -and !$future){return 'În finalizare…'}
    $total=[math]::Ceiling([math]::Max(0.0,[double]$left)+$future)
    if($total -lt 60){return "≈ $total s"}
    "≈ $([math]::Ceiling($total/60)) min"
}

function New-PCMFieldTab {
    $tab=[Windows.Markup.XamlReader]::Parse(@'
<TabItem xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Header="Intervenție">
 <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="6">
    <Border Background="#0A2139" CornerRadius="7" Padding="18,14" Margin="0,0,0,10">
      <StackPanel><TextBlock Foreground="#52DBC8" FontFamily="Consolas" Text="FIELD SERVICE   /   01    DIAGNOSTIC"/>
        <TextBlock Name="FieldHeading" TextWrapping="Wrap" Foreground="#F3FAFF" FontSize="20" FontWeight="SemiBold" Margin="0,6"/>
        <WrapPanel><ComboBox Name="Symptom" DisplayMemberPath="Nume" Width="305" Margin="0,0,10,8" Padding="6" VerticalContentAlignment="Center"/>
          <Button Name="RunSymptom" Content="Verifică simptomul" Background="#087FCA" Foreground="White"/>
          <Button Name="Evidence" Content="Vezi dovezile"/></WrapPanel>
        <TextBlock Name="Guide" Foreground="#BDD6EA" TextWrapping="Wrap" LineHeight="19"/>
        <TextBlock Name="Result" Foreground="#80E9DD" TextWrapping="Wrap" Margin="0,8,0,0"/>
        <TextBlock Name="Insight" Foreground="#F6D194" TextWrapping="Wrap" LineHeight="20" Margin="0,10,0,0"/>
      </StackPanel>
    </Border>
    <Border Background="White" CornerRadius="6" Padding="16" Margin="0,0,0,10"><StackPanel>
      <TextBlock Text="02   /   Măsurători înainte și după" FontSize="17" FontWeight="Bold"/>
      <TextBlock Name="CompareState" TextWrapping="Wrap" Margin="0,6,0,10"/>
      <WrapPanel><Button Name="Before" Content="Audit inițial"/><Button Name="After" Content="Audit final"/><Button Name="Workflow" Content="Mentenanță ghidată"/></WrapPanel>
      <DataGrid Name="Comparison" AutoGenerateColumns="True" IsReadOnly="True" CanUserAddRows="False" HeadersVisibility="Column" ColumnWidth="*" MinColumnWidth="96" MaxHeight="229"/>
      <TextBlock Name="AlertStatus" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,10,0,6"/>
      <DataGrid Name="AlertChanges" IsReadOnly="True" CanUserAddRows="False" AutoGenerateColumns="False" HeadersVisibility="Column" MaxHeight="205" Visibility="Collapsed">
        <DataGrid.Columns>
          <DataGridTextColumn Header="Evoluție" Binding="{Binding Evoluție}" Width="121"/>
          <DataGridTextColumn Header="Categorie" Binding="{Binding Categorie}" Width="110"/>
          <DataGridTextColumn Header="Constatare" Binding="{Binding Constatare}" Width="*" MinWidth="155"/>
          <DataGridTextColumn Header="Inițial" Binding="{Binding Inițial}" Width="98"/>
          <DataGridTextColumn Header="Final" Binding="{Binding Final}" Width="98"/>
        </DataGrid.Columns>
      </DataGrid>
      <TextBlock Text="SHA-256: mediană din 3 teste în memorie, nu viteza discului. CPU și RAM: citiri de moment. Compară în aceleași condiții. pp = puncte procentuale." TextWrapping="Wrap" Margin="0,8,0,0" Foreground="#52708B"/>
    </StackPanel></Border>
    <Border Background="White" CornerRadius="6" Padding="16"><StackPanel>
      <TextBlock Text="03   /   Verificare înainte de predare" FontSize="17" FontWeight="Bold"/>
      <TextBlock Name="Readiness" Margin="0,8" TextWrapping="Wrap"/>
      <StackPanel Name="Checks"/>
      <TextBlock Name="CheckStatus" Margin="0,8" FontWeight="SemiBold" TextWrapping="Wrap"/>
      <WrapPanel><Button Name="Handover" Content="Predare cu semnături"/><Button Name="Reports" Content="Deschide rapoartele"/><Button Name="RestartCase" Content="Intervenție nouă"/></WrapPanel>
    </StackPanel></Border>
 </StackPanel></ScrollViewer>
</TabItem>
'@)
    $script:FieldDesk=@{Tab=$tab;BeforeData=$null;AfterData=$null}
    $u=$script:FieldDesk
    foreach($id in 'Handover','Insight','AlertStatus','AlertChanges','FieldHeading','Symptom','RunSymptom','Evidence','Guide','Result','CompareState','Before','After','Workflow','Comparison','Readiness','Checks','CheckStatus','Reports','RestartCase'){
        $u[$id]=$tab.FindName($id)
    }
    $u.FieldHeading.Text="$env:COMPUTERNAME  /  Intervenție rapidă"
    foreach($label in 'Simptom retestat cu utilizatorul','Alerte și verificări indisponibile explicate','Pornire, conectivitate și periferice verificate','Date și copii de siguranță confirmate','Restart necesar și pași rămași comunicați'){
        $check=[Windows.Controls.CheckBox]::new()
        $check.Content=$label;$check.Margin='0,5'
        $check.Add_Click({Update-PCMFieldDesk -Record})
        $null=$u.Checks.Children.Add($check)
    }
    $u.Symptom.ItemsSource=@(Get-PCMTriageProfiles|Where-Object Modul -eq 'PC')
    $u.Symptom.Add_SelectionChanged({Update-PCMFieldDesk})
    $u.Symptom.SelectedIndex=0
    $u.RunSymptom.Add_Click({
        $id=$script:FieldDesk.Symptom.SelectedItem.Id
        $selected=$script:TriageUi.Profile.Items|Where-Object Id -eq $id|Select-Object -First 1
        if(!$selected -or $script:Worker){return}
        $script:TriageUi.Profile.SelectedItem=$selected
        Start-PCMTriageOperation
    })
    $u.Evidence.Add_Click({Invoke-PCMNavigateToTab $script:TriageUi.Tab})
    $u.Before.Add_Click({Start-PCMAudit -AuditMode Rapid -FieldPhase Before})
    $u.After.Add_Click({Start-PCMAudit -AuditMode Rapid -FieldPhase After})
    $u.Workflow.Add_Click({Invoke-PCMNavigateToTab $script:WorkflowUi.Tab})
    $u.Reports.Add_Click({$script:BtnGlobalReport.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))})
    $u.Handover.Add_Click({Show-CoreviaHandover})
    $u.RestartCase.Add_Click({
        if($script:Worker){return}
        if(Show-PCMConfirmDialog 'Intervenție nouă' 'Resetezi măsurătorile și bifele? Raportul curent rămâne disponibil până la următorul audit.' 'Resetează'){
            Reset-PCMFieldDesk
            Update-PCMFieldDesk
        }
    })
    $null=(C 'MainTabs').Items.Add($tab)
}

function Reset-PCMFieldDesk {
    $u=$script:FieldDesk
    $u.BeforeData=$null;$u.AfterData=$null;$u.LastResult=$null
    foreach($check in $u.Checks.Children){$check.IsChecked=$false}
}

function Set-PCMFieldMeasurement($Report,$Phase){
    if($Phase -in 'Before','Baseline'){
        $script:FieldDesk.BeforeData=New-PCMFieldSnapshot $Report
        $script:FieldDesk.AfterData=$null
    }elseif($Phase -in 'After','Final' -and $script:FieldDesk.BeforeData){
        $script:FieldDesk.AfterData=New-PCMFieldSnapshot $Report
    }else{return}
    foreach($check in $script:FieldDesk.Checks.Children){$check.IsChecked=$false}
    Update-PCMFieldDesk -Record
}

function Update-PCMFieldDesk([switch]$Record){
    $u=$script:FieldDesk
    if(!$u){return}
    $profile=$u.Symptom.SelectedItem
    $u.Guide.Text="$($profile.Descriere)  •  Durată orientativă: $($profile.Durată) s`nPași sugerați: $($profile.Remedieri -join '  →  ')"
    $u.Insight.Text=Get-CoreviaHypothesis $script:CurrentReport $profile.Id
    $u.Handover.IsEnabled=(!$script:Worker -and [bool]$script:CurrentReport)
    $matching=$u.LastResult -and $profile.Id -eq $u.LastResult.TriageSummary.Id
    $u.Result.Text=if($matching){$u.LastResult.Summary}else{'Alege simptomul și pornește verificarea. Remedierile se aleg separat.'}
    $u.Evidence.IsEnabled=[bool]$matching
    foreach($id in 'RunSymptom','Before','RestartCase','Symptom'){$u[$id].IsEnabled=!$script:Worker -and !$script:WorkflowActive}
    $u.After.IsEnabled=$u.Before.IsEnabled -and [bool]$u.BeforeData
    if(!$script:Worker -and !$script:WorkflowActive -and $u.BeforeData -and !$u.AfterData -and $script:CurrentReport -and !$script:CurrentReportSaved){$u.After.ToolTip='Salvează auditul inițial dacă vrei să păstrezi toate datele. Măsurătorile rămân în comparație.'}
    $u.Checks.IsEnabled=$u.Before.IsEnabled -and [bool]$u.AfterData
    $u.CompareState.Text=if(!$u.BeforeData){'Începe cu un audit rapid, apoi repetă-l după intervenție.'}else{
        "Inițial: $($u.BeforeData.Time.ToString('HH:mm:ss'))    /    Final: $(if($u.AfterData){$u.AfterData.Time.ToString('HH:mm:ss')}else{'în așteptare'})"
    }
    $comparison=@(Compare-PCMFieldSnapshot $u.BeforeData $u.AfterData)
    $u.Comparison.ItemsSource=$comparison
    $u.Comparison.Visibility=if($comparison.Count){'Visible'}else{'Collapsed'}
    $changes=@(Compare-PCMFieldAlerts $u.BeforeData $u.AfterData)
    $u.AlertChanges.ItemsSource=$changes
    $u.AlertChanges.Visibility=if($changes.Count){'Visible'}else{'Collapsed'}
    $u.AlertStatus.Text=if(!$u.AfterData){''}elseif($u.BeforeData.Profile -ne $u.AfterData.Profile){'Profiluri diferite: alertele nu sunt comparabile.'}elseif(!$changes.Count){'Nicio alertă critică sau avertizare în cele două audituri.'}else{
        $summary=($changes|Group-Object Evoluție|ForEach-Object{"$($_.Name): $($_.Count)"}) -join '   •   '
        "$summary   /   O alertă nereobservată nu confirmă remedierea."
    }
    $a=$u.AfterData
    $u.Readiness.Text=if(!$a){'Checklistul devine activ după auditul final.'}else{
        "Critice: $($a.Critical)   •   Avertizări: $($a.Warnings)   •   Verificări indisponibile: $($a.Errors)   •   Restart: $(if($a.Restart){'necesar'}else{'nesemnalat'})"
    }
    $checks=@(foreach($box in $u.Checks.Children){[pscustomobject]@{Verificare=$box.Content;Stare=if($box.IsChecked){'Confirmat'}else{'De verificat'}}})
    $count=@($checks|Where-Object Stare -eq 'Confirmat').Count
    $u.CheckStatus.Text="$count / $($checks.Count) confirmate"
    if($count -eq $checks.Count){$u.CheckStatus.Text+=if($a.Critical -or $a.Errors -or $a.Restart){'  •  Atenție: există puncte de revizuit.'}else{'  •  Checklist complet.'}}
    if($Record -and $script:CurrentReport -and $a -and $a.Time -eq $script:CurrentReport.CompletedAt){
        $script:CurrentReport.Inventory['Intervenție - măsurători']=$comparison
        $script:CurrentReport.Inventory['Intervenție - evoluția alertelor']=$changes
        $script:CurrentReport.Inventory['Intervenție - predare']=$checks
        $script:CurrentReportSaved=$false
    }
}
