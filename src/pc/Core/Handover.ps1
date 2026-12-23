function ConvertTo-CoreviaInk($Canvas){
    if(!$Canvas.Strokes.Count){throw 'Lipsesc semnături.'}
    $Canvas.UpdateLayout()
    $bmp=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$Canvas.ActualWidth,[int]$Canvas.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($Canvas)
    $png=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $stream=[IO.MemoryStream]::new()
    try{$png.Save($stream);[Convert]::ToBase64String($stream.ToArray())}finally{$stream.Dispose()}
}
function New-CoreviaHandoverHtml($Report,$Company,$Tech,$Client,$Notes,$LeftInk,$RightInk,$Logo){
    function enc($Value){[Net.WebUtility]::HtmlEncode([string]$Value)}
    $findings=foreach($f in $Report.Findings){
        if($f.Severitate -in 'Critic','Avertizare'){"<li>$(enc $f.Severitate) · $(enc $f.Constatare) — $(enc $f.Recomandare)</li>"}
    }
    $checks=foreach($row in $Report.Inventory['Intervenție - predare']){"<li>$(enc $row.Stare) · $(enc $row.Verificare)</li>"}
    $compare=foreach($row in $Report.Inventory['Intervenție - măsurători']){"<li>$(enc $row.Indicator) · $(enc $row.Înainte) → $(enc $row.După)</li>"}
    $changes=foreach($row in $Report.Inventory['Intervenție - evoluția alertelor']){
        "<li>$(enc $row.Evoluție) · $(enc $row.Categorie) · $(enc $row.Constatare) · $(enc $row.Inițial) → $(enc $row.Final)</li>"
    }
    $brand=if($Logo){"<img alt='Corevia' height='52' src='data:image/png;base64,$Logo'>"}
    $signatures=foreach($pair in @(@('Tehnician',$Tech,$LeftInk),@('Client',$Client,$RightInk))){
        "<div><b>$($pair[0])</b> · $(enc $pair[1])<br><img width='260' src='data:image/png;base64,$($pair[2])' alt='Semnătură'></div>"
    }
    @"
<!doctype html><html lang="ro"><meta charset="utf-8"><title>Raport de predare · $(enc $Report.ComputerName)</title>
<style>body{font:15px/1.5 Segoe UI,sans-serif;color:#10273d;max-width:900px;margin:32px auto;padding:16px;overflow-wrap:anywhere}header{border-bottom:4px solid #007979}h2{font-size:17px;color:#007070;break-after:avoid}
section{display:flex;gap:4%;break-inside:avoid}div{width:48%;border-top:1px solid #789;padding-top:10px}img{max-width:100%}li{break-inside:avoid}p{white-space:pre-wrap}@media print{body{font-size:11pt;margin:0}}</style>
<header>$brand <strong>$(enc $Company)   /   SERVICE PC</strong><h1>Raport de predare</h1></header>
<p>Stație: $(enc $Report.ComputerName) · Audit: $(enc $Report.Profile) · $(enc $Report.CompletedAt)
Stare: $(enc $Report.OverallStatus) · Limitări audit: $(@($Report.AuditErrors|Where-Object {$_}).Count)</p>
<h2>Alerte și recomandări</h2><ul>$(if($findings){$findings -join ''}else{'<li>Nu au fost raportate alerte în profilul ales.</li>'})</ul>
<h2>Înainte și după</h2><ul>$(if($compare){$compare -join ''}else{'<li>Fără măsurători comparative.</li>'})</ul>
$(if($changes){"<h2>Evoluția alertelor</h2><ul>$($changes -join '')</ul><small>O alertă nereobservată nu confirmă remedierea.</small>"})
<h2>Verificări la predare</h2><ul>$(if($checks){$checks -join ''}else{'<li>Checklist necompletat.</li>'})</ul>
<h2>Lucrări și pași rămași</h2><p>$(enc $Notes)</p>
<section>$($signatures -join '')</section>
<small>Predare · $(Get-Date -Format 'dd.MM.yyyy HH:mm') · Semnături desenate, fără certificare digitală.</small></html>
"@
}
function Show-CoreviaHandover([switch]$Check){
    if(!$Check -and (!$script:CurrentReport -or $script:Worker)){return}
    $dialog=[Windows.Window]::new();Set-PCMDialogControls $dialog;$dialog.Title='COREVIA    /    PREDARE';$dialog.Width=844;$dialog.Height=620
    $dialog.Owner=$script:Window;$dialog.WindowStartupLocation='CenterOwner'
    $dialog.Background=Brush '#EBF3FA';$dialog.Foreground=Brush '#071D36'
    $form=[Windows.Controls.StackPanel]::new();$form.Margin='20,10'
    function field($label,$parent=$form){
        $el=[Windows.Controls.TextBlock]::new();$el.Text=$label;$el.TextWrapping='Wrap';$el.Margin='0,7';$el.FontWeight='SemiBold'
        $null=$parent.Children.Add($el)
        return $el
    }
    $report=$script:CurrentReport
    $null=field "$($script:OperatorIdentity.CompanyName)   /   $($report.ComputerName)   •   $($report.OverallStatus)   /   Audit: $($report.CompletedAt)"
    $null=field 'Lucrări efectuate, observații și pași rămași'
    $notes=[Windows.Controls.TextBox]::new();$notes.Height=70;$notes.AcceptsReturn=$true;$notes.TextWrapping='Wrap';$notes.Padding=7;$notes.VerticalScrollBarVisibility='Auto'
    $null=$form.Children.Add($notes)
    $cols=[Windows.Controls.Primitives.UniformGrid]::new();$cols.Columns=2
    $null=$form.Children.Add($cols)
    $names=@();$pads=@()
    foreach($label in 'Tehnician','Client'){
        $group=[Windows.Controls.StackPanel]::new();$group.Margin=6;$null=$cols.Children.Add($group)
        $null=field "$label   /   Nume și semnătură" $group
        $box=[Windows.Controls.TextBox]::new();$box.Padding=6;$box.MaxLength=110;$null=$group.Children.Add($box);$names+=$box
        $pad=[Windows.Controls.InkCanvas]::new();$pad.Height=128;$pad.Margin='0,8';$pad.Background=Brush '#FFFFFF'
        $null=$group.Children.Add($pad);$pads+=$pad
        $clear=[Windows.Controls.Button]::new();$clear.Tag=$pad;$clear.Content='Șterge semnătura';$clear.Height=32
        $clear.Add_Click({param($source,$e)$source.Tag.Strokes.Clear()})
        $null=$group.Children.Add($clear)
    }
    $names[0].Text=[string]$script:OperatorIdentity.OperatorName
    $hint=field 'HTML imprimabil cu alerte și checklist. Semnăturile desenate nu sunt certificate digital și apar doar în fișierul exportat.'
    $save=[Windows.Controls.Button]::new();$save.Content='Salvează predarea HTML';$save.Height=40;$save.Style=$script:Window.FindResource('PrimaryButton')
    $null=$form.Children.Add($save)
    $dialog.Content=$form;Set-PCMWindowBounds $dialog -Dialog
    $save.Add_Click({
        try{
            if(!$names[0].Text.Trim() -or !$names[1].Text.Trim()){throw 'Completează ambele nume.'}
            $left=ConvertTo-CoreviaInk $pads[0];$right=ConvertTo-CoreviaInk $pads[1]
            $logoPath=Join-Path $script:ToolRoot 'logoalbmic.png'
            $logo=if(Test-Path $logoPath){[Convert]::ToBase64String([IO.File]::ReadAllBytes($logoPath))}
            $html=New-CoreviaHandoverHtml $report $script:OperatorIdentity.CompanyName $names[0].Text $names[1].Text $notes.Text $left $right $logo
            $dest=[Microsoft.Win32.SaveFileDialog]::new();$dest.FileName="Predare-$($report.ComputerName)-$(Get-Date -Format yyyyMMdd-HHmmss).html";$dest.Filter='Predare HTML|*.html'
            if($dest.ShowDialog($dialog)){if("Corevia.FieldLanguage" -as [type]){$html=[Corevia.FieldLanguage]::Html($html)};[IO.File]::WriteAllText($dest.FileName,$html,[Text.Encoding]::UTF8);$dialog.Close()}
        }catch{$hint.Text=$_.Exception.Message;$hint.Foreground=Brush '#981938'}
    })
    if(!$Check){$null=$dialog.ShowDialog();return}
    $dialog.Opacity=0;$dialog.ShowActivated=$false;$dialog.ShowInTaskbar=$false;$dialog.Show()
    try{
        $dialog.UpdateLayout()
        $points=[Windows.Input.StylusPointCollection]::new()
        $points.Add([Windows.Input.StylusPoint]::new(12,40));$points.Add([Windows.Input.StylusPoint]::new(145,85))
        foreach($pad in $pads){$pad.Strokes.Add([Windows.Ink.Stroke]::new($points))}
        $html=New-CoreviaHandoverHtml ([pscustomobject]@{Inventory=@{}}) 'QA' 'test' '<client>' '<script>' (ConvertTo-CoreviaInk $pads[0]) (ConvertTo-CoreviaInk $pads[1]) ''
        if($html.Contains('<script>') -or !$html.Contains('&lt;client&gt;') -or [regex]::Matches($html,'base64,iVBOR').Count -ne 2){throw 'Predare: export invalid.'}
    }finally{$dialog.Close()}
}
