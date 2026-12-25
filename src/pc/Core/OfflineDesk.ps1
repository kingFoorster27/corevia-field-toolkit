function Get-CoreviaOfflineReason($Row,$Level){
    if(!$Row.Executabil){if($Row.Pachet){return 'Pachet local • necesită instalare'};return 'Lipsește local'}
    if($Row.DependențeLipsă){return "Lipsește: $($Row.DependențeLipsă)"}
    if(!$Row.Lansabil){return 'Componentă internă'}
    if($Level -eq 'Lite' -and $Row.Administrator -eq 'Da'){return 'Necesită FULL'}
    if($Row.Tip -notin 'Builtin','BuiltinUri' -and !(Test-Path -LiteralPath $Row.Executabil -PathType Leaf)){return 'Fișier indisponibil'}
    return 'Disponibil'
}
function Show-CoreviaOfflineDesk([switch]$NetworkOnly,[switch]$Check){
    $xml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Width="974" Height="662" MinWidth="490" MinHeight="390" WindowStartupLocation="CenterScreen" Background="#EBF3FA" FontFamily="Segoe UI" Foreground="#09223B">
<Window.Resources>@@RESOURCES@@</Window.Resources>
<DockPanel Background="#EBF3FA">
<Border Name="Top" DockPanel.Dock="Top" Background="#071D36" Height="56" Padding="16,0,8,0"><TextBlock Name="Brand" VerticalAlignment="Center" FontSize="17" Foreground="White" FontWeight="Bold"/></Border>
<StackPanel DockPanel.Dock="Top" Margin="16,12,16,0">
<TextBlock Name="Stats" FontWeight="Bold" FontSize="15" TextWrapping="Wrap"/>
<TextBlock Text="Doar fișiere locale. Fără instalare sau descărcare. Programele externe au propriile setări de rețea." TextWrapping="Wrap" Margin="0,5,0,9"/>
<WrapPanel><TextBlock VerticalAlignment="Center" Text="Caută" Margin="0,0,10,5"/><TextBox Name="Query" Width="178" Margin="0,0,16,6" Padding="6"/><CheckBox Name="Ready" Content="Doar disponibile" VerticalAlignment="Center" Margin="0,0,16,5"/><Button Name="Refresh" Content="Reverifică"/></WrapPanel>
</StackPanel>
<StackPanel DockPanel.Dock="Bottom" Margin="16,0,16,9"><TextBlock Name="Info" TextWrapping="Wrap" MaxHeight="55" Margin="0,0,0,6"/>
<WrapPanel><Button Name="Open" Content="Pornește local" Style="{StaticResource PrimaryButton}" IsEnabled="False"/><Button Name="Save" Content="Exportă inventarul CSV"/></WrapPanel></StackPanel>
<DataGrid Name="List" Margin="16,8,16,12" AutoGenerateColumns="False" IsReadOnly="True" SelectionMode="Single" CanUserAddRows="False">
<DataGrid.Columns><DataGridTextColumn Header="Instrument" Binding="{Binding Nume}" Width="1.25*" MinWidth="146"/><DataGridTextColumn Header="Disponibilitate" Binding="{Binding Local}" Width="1.35*" MinWidth="168"/><DataGridTextColumn Header="Categorie" Binding="{Binding Categorie}" Width="*" MinWidth="110"/><DataGridTextColumn Header="Portabil" Binding="{Binding Portabil}" Width="86"/><DataGridTextColumn Header="Spațiu" Binding="{Binding Dimensiune}" Width="90"/></DataGrid.Columns></DataGrid>
</DockPanel></Window>
'@
    $desk=[Windows.Markup.XamlReader]::Parse($xml.Replace('@@RESOURCES@@',$script:ViewResources))
    $desk.Title=if($NetworkOnly){"NET OPS   /   Utilitare locale"}else{"COREVIA    /    SSD SERVICE"}
    $desk.FindName('Brand').Text="$($desk.Title)    •    $Edition"
    Enable-CoreviaChrome $desk $desk.FindName('Top')
    if($NetworkOnly){$desk.Owner=$script:Window}
    Set-PCMWindowBounds $desk
    $grid=$desk.FindName('List');$info=$desk.FindName('Info');$open=$desk.FindName('Open')
    $query=$desk.FindName('Query');$ready=$desk.FindName('Ready')
    $filter={
        $grid.ItemsSource=@($desk.Tag|Where-Object{(!$ready.IsChecked -or $_.Local -eq 'Disponibil') -and "$($_.Nume) $($_.Categorie) $($_.Local)".IndexOf($query.Text,[StringComparison]::OrdinalIgnoreCase) -ge 0})
        $grid.SelectedIndex=0
    }
    $reload={
        $desk.Tag=@(Get-PCMUtilityStatus $script:ToolRoot|Where-Object{!$NetworkOnly -or $_.Categorie -eq 'Rețea și acces'}|ForEach-Object{
            $_|Add-Member Local (Get-CoreviaOfflineReason $_ $Edition) -PassThru
        })
        $desk.FindName('Stats').Text="$(@($desk.Tag|Where-Object Local -eq 'Disponibil').Count) din $($desk.Tag.Count) disponibile local   /   $Edition"
        & $filter
    }
    $grid.Add_SelectionChanged({
        $row=$grid.SelectedItem;$open.IsEnabled=($row -and $row.Local -eq 'Disponibil')
        $info.Text=if($row){"$($row.Stare)   •   $($row.Descriere)   /   $($row.Definition.Folder)"}else{'Niciun rezultat'}
        $info.ToolTip=$info.Text
    })
    $query.Add_TextChanged($filter);$ready.Add_Click($filter)
    $desk.FindName('Refresh').Add_Click($reload)
    $open.Add_Click({
        try{$row=$grid.SelectedItem;if((Get-CoreviaOfflineReason $row $Edition) -ne 'Disponibil'){throw 'Reverifică disponibilitatea.'}
            $null=Start-PCMUtility $row;$info.Text="Pornit: $($row.Nume)"
        }catch{$info.Text=$_.Exception.Message}
    })
    $desk.FindName('Save').Add_Click({
        $save=[Microsoft.Win32.SaveFileDialog]::new();$save.FileName='Corevia-SSD.csv';$save.Filter='Inventar CSV|*.csv'
        if($save.ShowDialog($desk)){try{$desk.Tag|Select-Object Nume,Categorie,Local,Stare,Portabil,Administrator,Dimensiune,Licență|Export-Csv -LiteralPath $save.FileName -Encoding UTF8 -NoTypeInformation;$info.Text='Inventar exportat.'}catch{$info.Text=$_.Exception.Message}}
    })
    & $reload
    if($Check){
        $desk.Opacity=0;$desk.ShowInTaskbar=$false;$desk.ShowActivated=$false;$desk.Show()
        try{
            $ready.IsChecked=$true;& $filter
            if(!$desk.Tag.Count -or @($grid.ItemsSource|Where-Object Local -ne 'Disponibil').Count){throw 'Filtru offline incorect.'}
            $query.Text='__QA_no_result__'
            if($grid.Items.Count -or $open.IsEnabled){throw 'Selecție offline invalidă'}
            "SSD_OK $Edition Catalog=$($desk.Tag.Count)"
        }finally{$desk.Close()}
    }else{
        [Corevia.Skin]::Apply($desk)
        $desk.Add_PreviewKeyDown({param($source,$evt)
            if($evt.Key -eq 'T' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control, Shift'){
                $evt.Handled=$true
                if([Corevia.Skin]::Edit($source)){[Corevia.Skin]::Apply($source)}
            }
        })
        $null=$desk.ShowDialog()
    }
}
