#requires -Version 5.1
[CmdletBinding()]
param([string]$Appearance='',[string]$DeskTool='',
    [ValidateSet('Lite')][string]$Edition='Lite',
    [switch]$SafeMode,
    [switch]$SkipElevation,
    [switch]$SsdMode,
    [switch]$SuiteIdentity,
    [switch]$SmokeTest,
    [switch]$LayoutSmokeTest,
    [ValidateRange(0,172800)][int]$SoakSeconds=0,
    [switch]$AuditSmokeTest,
    [ValidateSet('Pair','Rapid','Apps','Hardware','Security','Complet')][string]$AuditTestProfile='Pair',
    [ValidateSet('Default','PC')][string]$StartupModule='Default',
    [string]$UiSnapshotPath='',
    [ValidateSet('Rezumat','Intervenție','Acțiuni','Utilitare','Aplicații','Centru operații','Triere rapidă','Diagnostic zilnic')][string]$UiSnapshotPage='Rezumat',
    [switch]$UiSnapshotCompact,
    [switch]$UiSnapshotLight
)

if($LayoutSmokeTest){$SmokeTest=$true}
Add-Type -AssemblyName PresentationCore
if($SafeMode -or [Windows.Input.Keyboard]::Modifiers -eq 'Shift'){$SafeMode=$true;$Edition='Lite';[Windows.Media.RenderOptions]::ProcessRenderMode='SoftwareOnly'}
$script:StartupStopwatch=[Diagnostics.Stopwatch]::StartNew()
$script:Edition=$Edition
$script:ToolVersion='9.7.0'

$script:RequestedStartupModule='PC'
$env:COREVIA_COMPANY='Corevia Tech Solutions';$env:COREVIA_OPERATOR='';$env:COREVIA_EXECUTION_IDENTITY='Corevia Tech Solutions'
try{$host.UI.RawUI.WindowTitle=$env:COREVIA_EXECUTION_IDENTITY}catch{}
$script:ToolRoot=Split-Path -Parent $MyInvocation.MyCommand.Path
$script:ReportsRoot=Join-Path $script:ToolRoot 'Reports'
$script:LogsRoot=Join-Path $script:ToolRoot 'Logs'
$script:CoreRoot=Join-Path $script:ToolRoot 'Core'
$script:Paths=@{
    Audit=Join-Path $script:CoreRoot 'AuditEngine.ps1';Extended=Join-Path $script:CoreRoot 'ExtendedAudit.ps1'
    Actions=Join-Path $script:CoreRoot 'MaintenanceActions.ps1';Report=Join-Path $script:CoreRoot 'ReportEngine.ps1'
    History=Join-Path $script:CoreRoot 'HistoryEngine.ps1';Performance=Join-Path $script:CoreRoot 'PerformanceEngine.ps1'
    Integration=Join-Path $script:CoreRoot 'IntegrationEngine.ps1';Session=Join-Path $script:CoreRoot 'SessionEngine.ps1'
    Vendor=Join-Path $script:CoreRoot 'VendorEngine.ps1';Utility=Join-Path $script:CoreRoot 'UtilityManager.ps1'
    Benchmark=Join-Path $script:CoreRoot 'BenchmarkEngine.ps1';Health=Join-Path $script:CoreRoot 'HealthEngine.ps1'
    Diagnostic=Join-Path $script:CoreRoot 'DiagnosticEngine.ps1';Security=Join-Path $script:CoreRoot 'SecurityEngine.ps1'
    Hardening=Join-Path $script:CoreRoot 'HardeningEngine.ps1'
    Workflow=Join-Path $script:CoreRoot 'WorkflowEngine.ps1';Guide=Join-Path $script:CoreRoot 'GuideEngine.ps1'
    Triage=Join-Path $script:CoreRoot 'TriageEngine.ps1';Field=Join-Path $script:CoreRoot 'FieldDiagnosticsEngine.ps1'
    Startup=Join-Path $script:CoreRoot 'StartupAuditEngine.ps1'
    Privacy=Join-Path $script:CoreRoot 'PrivacyEngine.ps1'
    Configuration=Join-Path $script:CoreRoot 'ConfigurationEngine.ps1';Intelligence=Join-Path $script:CoreRoot 'IntelligenceEngine.ps1';Reliability=Join-Path $script:CoreRoot 'ReliabilityEngine.ps1'
}
foreach($folder in @($script:ReportsRoot,$script:LogsRoot)){if(-not(Test-Path -LiteralPath $folder)){$null=New-Item -ItemType Directory -Path $folder -Force}}

function Test-PCMAdministrator{$id=[Security.Principal.WindowsIdentity]::GetCurrent();$p=New-Object Security.Principal.WindowsPrincipal($id);return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)}
$script:IsAdministrator=Test-PCMAdministrator

try{
    Add-Type -AssemblyName PresentationFramework;Add-Type -AssemblyName PresentationCore;Add-Type -AssemblyName WindowsBase;Add-Type -AssemblyName System.Windows.Forms
. (Join-Path $PSScriptRoot 'Core/Appearance.ps1')
if(![Corevia.Look]::Start($Appearance,($SmokeTest -or $AuditSmokeTest -or [bool]$UiSnapshotPath))){return}
    . $script:Paths.Configuration;. $script:Paths.Intelligence;. $script:Paths.Reliability
    . (Join-Path $script:CoreRoot 'ResponsiveLayout.ps1')
    . (Join-Path $script:CoreRoot 'SharedViews.ps1')

    . (Join-Path $script:CoreRoot 'ServiceHistory.ps1')
    . (Join-Path $script:CoreRoot 'DarkWindow.ps1')
    . (Join-Path $script:CoreRoot 'HealthDesk.ps1')
    . (Join-Path $script:CoreRoot 'FieldStation.ps1')
    . (Join-Path $script:CoreRoot 'FieldPC.ps1')
    . (Join-Path $script:CoreRoot 'Handover.ps1')
    . (Join-Path $script:CoreRoot 'FieldService.ps1')
    . (Join-Path $script:CoreRoot 'ToolkitShell.ps1')
    $script:Settings=Import-PCMOperatorSettings -ToolRoot $script:ToolRoot;
    if($SuiteIdentity -and !$SmokeTest -and !$AuditSmokeTest){
        $identity=Get-Content -LiteralPath (Join-Path $script:ToolRoot 'Config\suite-identity.json') -Raw -Encoding UTF8|ConvertFrom-Json
        $env:COREVIA_SUITE_COMPANY=$identity.Company
        $env:COREVIA_SUITE_OPERATOR=$identity.Operator
    }
    if(!$SmokeTest -and !$AuditSmokeTest -and $env:COREVIA_SUITE_COMPANY){
        $script:Settings.CompanyName=$env:COREVIA_SUITE_COMPANY
        $script:Settings.OperatorName=[string]$env:COREVIA_SUITE_OPERATOR
    }
    $script:OperatorIdentity=Get-PCMOperatorIdentity $script:Settings;$script:SessionId=[guid]::NewGuid().ToString('N')
    if(!$SsdMode -and !$SmokeTest -and !$AuditSmokeTest){Show-PCMStartupPanel}
    if($SmokeTest){$script:Settings.CompactMode=$false}
    $env:COREVIA_COMPANY=$script:OperatorIdentity.CompanyName;$env:COREVIA_OPERATOR=$script:OperatorIdentity.OperatorName;$env:COREVIA_EXECUTION_IDENTITY=$script:OperatorIdentity.DisplayName
    . $script:Paths.Report;. $script:Paths.History;. $script:Paths.Integration;. $script:Paths.Session;. $script:Paths.Utility
    . $script:Paths.Health;. $script:Paths.Workflow;. $script:Paths.Hardening;. $script:Paths.Guide
    if($SsdMode){
        . (Join-Path $script:CoreRoot 'OfflineDesk.ps1')
        Show-CoreviaOfflineDesk -Check:$SmokeTest
        return
    }
    . $script:Paths.Triage;. $script:Paths.Field
    . $script:Paths.Privacy
    $script:IntegrationStatus=Get-PCMIntegrationStatus $script:ToolRoot
    $script:IntegrityStatus=[pscustomobject]@{Status='Verificare…';Valid=$false;Details='Verificare în fundal'}
    $script:SignatureStatus=[pscustomobject]@{Summary='În curs';Valid=0;Invalid=0}
    Start-PCMPanelJob Integrity
}catch{$path=if(Get-Command Write-PCMCrashLog -ErrorAction SilentlyContinue){Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'Startup' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}else{$fallback=Join-Path $script:LogsRoot("Startup-{0}.log" -f(Get-Date -Format 'yyyyMMdd-HHmmss'));[IO.File]::WriteAllText($fallback,($_|Out-String));$fallback};throw "Pornirea Corevia PC Toolkit a eșuat. Jurnal: $path`r`n$($_.Exception.Message)"}

$xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="Corevia PC Toolkit" Width="1360" Height="880" MinWidth="600" MinHeight="380" WindowStartupLocation="CenterScreen" UseLayoutRounding="True" ShowActivated="True" Background="#EAF1F7" Foreground="#07162D" FontFamily="Segoe UI">
 <Window.Resources>
@@RESOURCES@@
 </Window.Resources>
 <Grid><Grid.RowDefinitions><RowDefinition x:Name="HeaderRow" Height="76"/><RowDefinition Height="*"/><RowDefinition x:Name="FooterRow" Height="50"/></Grid.RowDefinitions>
   <Border x:Name="Header" Grid.Row="0" Background="{StaticResource HeaderGradient}" BorderBrush="#13B9F1" BorderThickness="0,0,0,2" Padding="10,0"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><Border x:Name="LogoPanel" Width="52" Height="52" Background="White" BorderBrush="#13B9F1" BorderThickness="1" CornerRadius="4" Padding="3" Margin="0,0,14,0" VerticalAlignment="Center"><Image x:Name="ImgCoreviaLogo" Stretch="Uniform" SnapsToDevicePixels="True"/></Border><StackPanel Grid.Column="1" VerticalAlignment="Center"><TextBlock x:Name="ProductTitle" TextTrimming="CharacterEllipsis" Text="COREVIA // PC TOOLKIT" Foreground="White" FontSize="23" FontWeight="Bold"/><TextBlock x:Name="TxtProductSubtitle" TextTrimming="CharacterEllipsis" Text="FIELD SERVICE PLATFORM // AUDIT • DIAGNOSTIC • REMEDIERE" Foreground="#A9E7FF" FontSize="11" FontFamily="Cascadia Mono, Consolas"/></StackPanel><Border x:Name="TrustBadge" Grid.Column="2" Background="#071A35" BorderBrush="#1689BC" BorderThickness="1" CornerRadius="3" Padding="13,7" Margin="0,0,8,0" VerticalAlignment="Center"><TextBlock x:Name="TxtIntegrity" Foreground="#DDF6FF" FontWeight="SemiBold" FontFamily="Cascadia Mono, Consolas" FontSize="11"/></Border><ToggleButton x:Name="ChkOfflineMode" Grid.Column="3" Content="OFFLINE" Style="{StaticResource HeaderToggle}" ToolTip="Omite Windows Update, WinGet, descărcările și testele externe" VerticalAlignment="Center"/><StackPanel Orientation="Horizontal" Grid.Column="4"><Button x:Name="BtnSettings" FontFamily="Segoe MDL2 Assets" Content="&#xE713;" Style="{StaticResource HeaderIconButton}" ToolTip="Setări" VerticalAlignment="Center"/><Button x:Name="DeskKey" Content="▦" Style="{StaticResource HeaderIconButton}" VerticalAlignment="Center"/><Button x:Name="BtnTheme" Content="◐" Style="{StaticResource HeaderIconButton}" ToolTip="Comută la modul întunecat" VerticalAlignment="Center"/></StackPanel><Border x:Name="AdminPanel" Grid.Column="5" Background="#071A35" BorderBrush="#1689BC" BorderThickness="1" CornerRadius="3" Padding="13,7" VerticalAlignment="Center"><TextBlock x:Name="TxtAdmin" Foreground="#DDF6FF" FontWeight="SemiBold" FontFamily="Cascadia Mono, Consolas" FontSize="11"/></Border></Grid></Border>
  <Grid x:Name="WorkspaceGrid" Grid.Row="1" Background="{StaticResource FieldGridLight}"><Grid.ColumnDefinitions><ColumnDefinition x:Name="NavColumn" Width="226"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
   <Border x:Name="MenuBorder" Grid.Column="0" Background="#061328" BorderBrush="#1689BC" BorderThickness="0,0,1,0" Padding="12,14"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions><Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><StackPanel x:Name="NavigationHeaderText"><TextBlock x:Name="TxtModuleLabel" Text="// MENTENANȚĂ PC" Foreground="#43C7F3" FontSize="10" FontWeight="Bold" FontFamily="Cascadia Mono, Consolas"/><TextBlock x:Name="TxtCurrentSection" TextTrimming="CharacterEllipsis" Text="REZUMAT" Foreground="White" FontSize="17" FontWeight="Bold" Margin="0,4,0,10"/></StackPanel><Button x:Name="BtnNavCollapse" Grid.Column="1" Content="≡" ToolTip="Pliază meniul" MinWidth="38" MinHeight="34" Padding="8,6" Margin="4,0,0,8" Background="#0B2B4E" Foreground="White" BorderBrush="#1689BC"/></Grid><ScrollViewer x:Name="NavScrollViewer" Grid.Row="2" VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled" PanningMode="VerticalOnly"><StackPanel x:Name="NavigationPanel"/></ScrollViewer><StackPanel x:Name="NavFooter" Grid.Row="3"><TextBlock x:Name="TxtSessionMemoryHint" Visibility="Collapsed" Text="SESSION DATA // MEMORIE VOLATILĂ PÂNĂ LA EXPORT"/></StackPanel></Grid></Border>
  <ScrollViewer x:Name="PageViewport" Grid.Column="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" CanContentScroll="False" PanningMode="Both">
  <TabControl x:Name="MainTabs" Width="{Binding ViewportWidth, ElementName=PageViewport}" Height="{Binding ViewportHeight, ElementName=PageViewport}" Background="Transparent" BorderThickness="0" ItemContainerStyle="{StaticResource HiddenMainTabItem}">
   <TabItem Header="Rezumat"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="4,6,4,6">
    <Border Background="#0A1E34" BorderBrush="#255374" BorderThickness="1" CornerRadius="8" Padding="14,11" Margin="0,0,0,10">
      <StackPanel>
        <DockPanel><Button DockPanel.Dock="Right" x:Name="EditBoard" Content="▦  Personalizează" Background="#125264" Foreground="White" Margin="10,0,0,0"/><TextBlock DockPanel.Dock="Right" x:Name="LastAudit" Foreground="#87DEF9" FontFamily="Consolas" Text="FĂRĂ AUDIT" Margin="10,0,0,0" VerticalAlignment="Center"/>
        <TextBlock x:Name="HostModel" Text="STAȚIE LOCALĂ" FontWeight="SemiBold" Foreground="#F1F8FF" FontSize="16" TextTrimming="CharacterEllipsis"/></DockPanel>
        <UniformGrid x:Name="LivePanel" Columns="3" Margin="-4,9,-4,0">
          <Border Background="#102F49" CornerRadius="5" Margin="4,0" Padding="10,7" ToolTip="CPU utilizată • ultimele 30 de citiri">
            <StackPanel><DockPanel><TextBlock Foreground="#47D3FF" Text="CPU" FontFamily="Consolas" FontWeight="Bold" VerticalAlignment="Center"/><TextBlock x:Name="CpuValue" Foreground="#F4FAFF" Text="—" FontSize="17" HorizontalAlignment="Right" FontWeight="Bold"/></DockPanel>
            <Viewbox Height="24" Stretch="Fill"><Grid Width="116" Height="26"><Border BorderBrush="#38607F" BorderThickness="0,0,0,1"/><Polyline x:Name="CpuTrend" Stroke="#47D3FF" StrokeThickness="1.6" StrokeLineJoin="Round"/></Grid></Viewbox></StackPanel>
          </Border>
          <Border Background="#102F49" CornerRadius="5" Margin="4,0" Padding="10,7" ToolTip="RAM utilizată • ultimele 30 de citiri">
            <StackPanel><DockPanel><TextBlock Foreground="#5AE9BB" Text="RAM" FontFamily="Consolas" FontWeight="Bold" VerticalAlignment="Center"/><TextBlock x:Name="RamValue" Foreground="#F4FAFF" Text="—" FontSize="17" HorizontalAlignment="Right" FontWeight="Bold"/></DockPanel>
            <Viewbox Height="24" Stretch="Fill"><Grid Width="116" Height="26"><Border BorderBrush="#38607F" BorderThickness="0,0,0,1"/><Polyline x:Name="RamTrend" Stroke="#5AE9BB" StrokeThickness="1.6" StrokeLineJoin="Round"/></Grid></Viewbox></StackPanel>
          </Border>
          <Border Background="#102F49" CornerRadius="5" Margin="4,0" Padding="10,7" ToolTip="Spațiu ocupat pe discul de sistem • ultimele 30 de citiri">
            <StackPanel><DockPanel><TextBlock Foreground="#F4C579" Text="DISC" FontFamily="Consolas" FontWeight="Bold" VerticalAlignment="Center"/><TextBlock x:Name="DiskValue" Foreground="#F4FAFF" Text="—" FontSize="17" HorizontalAlignment="Right" FontWeight="Bold"/></DockPanel>
            <Viewbox Height="24" Stretch="Fill"><Grid Width="116" Height="26"><Border BorderBrush="#38607F" BorderThickness="0,0,0,1"/><Polyline x:Name="DiskTrend" Stroke="#F4C579" StrokeThickness="1.6" StrokeLineJoin="Round"/></Grid></Viewbox></StackPanel>
          </Border>
        </UniformGrid>
      </StackPanel>
    </Border>
    <WrapPanel x:Name="ShortcutBar" Margin="0,0,0,4"><Button x:Name="BtnShortcuts" Content="★  Comenzi   Ctrl+K" ToolTip="Caută, fixează favorite sau reia o comandă recentă"/></WrapPanel>
     <Border Style="{StaticResource Card}" Margin="0,0,0,14"><StackPanel><WrapPanel><Button x:Name="BtnFieldPC" Content="Field Mode · Ctrl+Shift+K" Background="#076B75" Foreground="White"/><Button x:Name="BtnHealthDesk" Content="Sănătate PC" ToolTip="SSD, RAM, temperaturi, baterie și incidente BSOD" Background="#076B75" Foreground="White"/><Button x:Name="BtnFieldService" Content="Intervenție rapidă" Background="#087767" Foreground="White"/><Button x:Name="BtnGuidedQuick" Content="⚡ Audit rapid" Style="{StaticResource PrimaryButton}" ToolTip="Audit read-only rapid al stării generale; nu pornește mentenanța ghidată"/><Button x:Name="BtnGuidedFull" Content="Mentenanță ghidată" ToolTip="Alege tipul fluxului și confirmă separat fiecare pas"/><Button x:Name="BtnRunAudit" Content="Alte audituri"/><Button x:Name="BtnQuickSaveReport" Content="↓ Export PDF" IsEnabled="False"/><StackPanel Orientation="Horizontal" Margin="0,0,0,8"><TextBlock Text="Profil PC:" VerticalAlignment="Center" Margin="3,0,5,0" Foreground="{StaticResource Muted}"/><ComboBox x:Name="CmbProfile" Width="145" SelectedIndex="0" Margin="0"><ComboBoxItem Content="Automat"/><ComboBoxItem Content="Workstation"/><ComboBoxItem Content="Laptop"/><ComboBoxItem Content="Server"/><ComboBoxItem Content="Domain Controller"/><ComboBoxItem Content="File Server"/><ComboBoxItem Content="Hyper-V"/><ComboBoxItem Content="RDS"/><ComboBoxItem Content="SQL Server"/></ComboBox></StackPanel></WrapPanel><Grid Margin="0,6,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><StackPanel Margin="0,0,18,0" VerticalAlignment="Center"><TextBlock x:Name="TxtScanStatus" TextWrapping="Wrap" Text="Alege auditul sau intră fără scanare." FontWeight="SemiBold"/><ProgressBar x:Name="OperationProgress" Height="5" Margin="0,7,0,0"/></StackPanel><Border x:Name="StatusPill" Grid.Column="1" Background="#E2E8F0" CornerRadius="18" Padding="15,8" VerticalAlignment="Center"><TextBlock x:Name="TxtOverallStatus" Text="Fără audit" FontWeight="Bold"/></Border></Grid></StackPanel></Border>
    <UniformGrid x:Name="HealthMetrics" Columns="7" Margin="-4,0,-4,8"><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="SCOR GENERAL" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValHealth" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#0F766E"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="CRITICE" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValCritical" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#B91C1C"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="AVERTIZĂRI" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValWarnings" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#B45309"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="ACTUALIZĂRI" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValUpdates" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#1D4ED8"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="DISC LIBER" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValDisk" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#0F766E"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="RAM ACUM" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValMemory" Text="—" FontSize="21" TextWrapping="Wrap" FontWeight="Bold" Foreground="#6D28D9"/></StackPanel></Border><Border Style="{StaticResource Card}" Padding="9,10" Margin="4"><StackPanel><TextBlock Text="PROFIL" Foreground="{StaticResource Muted}" FontSize="10" Margin="0,0,0,5"/><TextBlock x:Name="ValProfile" Text="—" FontSize="17" FontWeight="Bold" Foreground="#334155" TextWrapping="Wrap"/></StackPanel></Border></UniformGrid>
    <Border Style="{StaticResource Card}" Margin="0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="360"/></Grid.RowDefinitions><Grid Margin="2,0,0,12"><TextBlock Text="Constatări prioritare" FontSize="17" FontWeight="Bold"/><TextBlock x:Name="SummaryHint" Text="Enter sau dublu clic pentru detalii" HorizontalAlignment="Right" VerticalAlignment="Center" Foreground="{StaticResource Muted}" FontSize="11"/></Grid><DataGrid x:Name="DgDashboard" Grid.Row="1" Tag="FindingGrid" RowStyle="{StaticResource FindingRowStyle}" ToolTip="Dublu-click sau Enter pentru a deschide constatarea completă"><DataGrid.Columns><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Severitate" Binding="{Binding Severitate}" Width="100"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Categorie" Binding="{Binding Categorie}" Width="110"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Constatare" Binding="{Binding Constatare}" Width="250"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Detalii" Binding="{Binding Detalii}" Width="*"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Recomandare" Binding="{Binding Recomandare}" Width="1.25*"/></DataGrid.Columns></DataGrid></Grid></Border>
   </StackPanel></ScrollViewer></TabItem>
   <TabItem Header="Constatări"><Grid Margin="4,14,4,4"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><WrapPanel Margin="0,0,0,10"><TextBlock Text="Severitate:" VerticalAlignment="Center" Margin="0,0,8,0"/><ComboBox x:Name="CmbSeverity" Width="180" SelectedIndex="0"><ComboBoxItem Content="Toate"/><ComboBoxItem Content="Critic" Tag="Critic"/><ComboBoxItem Content="Avertizare" Tag="Avertizare"/><ComboBoxItem Content="Informare" Tag="Informare"/><ComboBoxItem Content="OK" Tag="OK"/></ComboBox></WrapPanel><DataGrid x:Name="DgFindings" Grid.Row="1" Tag="FindingGrid" RowStyle="{StaticResource FindingRowStyle}" ToolTip="Dublu-click sau Enter pentru a deschide constatarea completă"><DataGrid.Columns><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Severitate" Binding="{Binding Severitate}" Width="105"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Categorie" Binding="{Binding Categorie}" Width="115"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Constatare" Binding="{Binding Constatare}" Width="240"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Detalii" Binding="{Binding Detalii}" Width="1.2*"/><DataGridTextColumn ElementStyle="{StaticResource FindingText}" Header="Recomandare" Binding="{Binding Recomandare}" Width="1.4*"/></DataGrid.Columns></DataGrid></Grid></TabItem>
   <TabItem Header="Istoric și schimbări"><Grid Margin="4,14,4,4"><Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="12"/><RowDefinition Height="*"/></Grid.RowDefinitions><Border Style="{StaticResource Card}" Margin="0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><TextBlock Text="Schimbări față de auditul precedent" FontSize="17" FontWeight="Bold" Margin="0,0,0,10"/><DataGrid x:Name="DgChanges" Grid.Row="1" Tag="ChangeGrid" RowStyle="{StaticResource ChangeRowStyle}"><DataGrid.Columns><DataGridTextColumn Header="Impact" Binding="{Binding Impact}" Width="90"/><DataGridTextColumn Header="Categorie" Binding="{Binding Categorie}" Width="140"/><DataGridTextColumn Header="Element" Binding="{Binding Element}" Width="*"/><DataGridTextColumn Header="Înainte" Binding="{Binding Înainte}" Width="1.1*"/><DataGridTextColumn Header="Acum" Binding="{Binding Acum}" Width="1.1*"/></DataGrid.Columns></DataGrid></Grid></Border><Border Grid.Row="2" Style="{StaticResource Card}" Margin="0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><Grid><TextBlock Text="Dashboard PC-uri din istoricul SSD-ului" FontSize="17" FontWeight="Bold"/><Button x:Name="BtnRefreshFleet" Content="Reîmprospătează" HorizontalAlignment="Right"/></Grid><DataGrid x:Name="DgFleet" Grid.Row="1"><DataGrid.Columns><DataGridTextColumn Header="PC" Binding="{Binding PC}" Width="120"/><DataGridTextColumn Header="Ediție" Binding="{Binding Ediție}" Width="110"/><DataGridTextColumn Header="Profil" Binding="{Binding Profil}" Width="130"/><DataGridTextColumn Header="Ultimul audit" Binding="{Binding UltimulAudit}" Width="150"/><DataGridTextColumn Header="Stare" Binding="{Binding Stare}" Width="120"/><DataGridTextColumn Header="Critice" Binding="{Binding Critice}" Width="70"/><DataGridTextColumn Header="Avertizări" Binding="{Binding Avertizări}" Width="80"/><DataGridTextColumn Header="Update W/A" Binding="{Binding UpdateRezumat}" Width="90"/><DataGridTextColumn Header="Disc liber %" Binding="{Binding SpațiuLiberProcente}" Width="90"/></DataGrid.Columns></DataGrid></Grid></Border></Grid></TabItem>
   <TabItem Header="Inventar"><Border Style="{StaticResource Card}" Margin="4,14,4,4"><TextBox x:Name="TxtInventory" IsReadOnly="True" TextWrapping="NoWrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" BorderThickness="0" FontFamily="Consolas" FontSize="12.5"/></Border></TabItem>
   <TabItem Header="Diagnostice"><ScrollViewer><StackPanel Margin="4,14,4,8"><Border Background="#EFF6FF" BorderBrush="#93C5FD" BorderThickness="1" CornerRadius="10" Padding="14" Margin="0,0,0,14"><TextBlock Text="Diagnosticele sunt read-only, dar pot consuma temporar CPU, disc sau rețea. Sysinternals și HWiNFO sunt opționale și nu sunt descărcate automat." TextWrapping="Wrap" Foreground="#1E3A8A"/></Border><WrapPanel>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="190" Margin="0,0,14,14"><StackPanel><TextBlock Text="Monitorizare performanță" FontSize="16" FontWeight="Bold"/><TextBlock Text="Colectează CPU, RAM, disk queue, latență, I/O, rețea și procese principale. Rezumatul rămâne în memorie și intră în raport numai dacă îl salvezi." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,14"/><WrapPanel><Button Content="1 min" Tag="Performance:1"/><Button Content="5 min" Tag="Performance:5"/><Button Content="10 min" Tag="Performance:10"/></WrapPanel></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="190" Margin="0,0,14,14"><StackPanel><TextBlock Text="Reverificare VSS" FontSize="16" FontWeight="Bold"/><TextBlock x:Name="TxtVssRecheckStatus" Text="Rulează auditul, apoi reverifică writerii VSS după finalizarea operațiilor active." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,14"/><Button x:Name="BtnRecheckVss" Content="Reverifică VSS acum" HorizontalAlignment="Left"/></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="220" Margin="0,0,14,14"><StackPanel><TextBlock Text="Suport producător" FontSize="16" FontWeight="Bold"/><TextBlock x:Name="TxtVendorStatus" Text="Rulează auditul pentru identificarea Lenovo, Dell sau HP." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,12"/><WrapPanel><Button x:Name="BtnVendorDrivers" Content="Drivere și BIOS"/><Button x:Name="BtnVendorWarranty" Content="Garanție"/><Button x:Name="BtnCopySerial" Content="Copiază seria"/><Button x:Name="BtnVendorTool" Content="Utilitar local"/></WrapPanel></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="190" Margin="0,0,14,14"><StackPanel><TextBlock Text="Roluri Windows Server" FontSize="16" FontWeight="Bold"/><TextBlock Text="Rulează Best Practices Analyzer și DCDIAG /q unde sunt disponibile." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,14"/><Button Content="Rulează diagnosticul Server" Tag="Action:ServerDeepDiagnostics" HorizontalAlignment="Left"/></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="220" Margin="0,0,14,14"><StackPanel><TextBlock Text="Sysinternals" FontSize="16" FontWeight="Bold"/><TextBlock x:Name="TxtSysinternalsStatus" TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,12"/><WrapPanel><Button Content="Autoruns audit" Tag="Integration:Autoruns"/><Button Content="Sigcheck" Tag="Integration:Sigcheck"/><Button x:Name="BtnOpenSysinternals" Content="Folder"/></WrapPanel><WrapPanel Margin="0,8,0,0"><Button x:Name="BtnLaunchTCPView" Content="TCPView"/><Button x:Name="BtnLaunchRAMMap" Content="RAMMap"/><Button x:Name="BtnSysinternalsWeb" Content="Pagina oficială"/></WrapPanel></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="220" Margin="0,0,14,14"><StackPanel><TextBlock Text="HWiNFO opțional" FontSize="16" FontWeight="Bold"/><TextBlock x:Name="TxtHWiNFOStatus" TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,12"/><WrapPanel><Button x:Name="BtnLaunchHWiNFO" Content="Pornește HWiNFO"/><Button x:Name="BtnImportHWiNFO" Content="Importă CSV"/></WrapPanel><WrapPanel Margin="0,8,0,0"><Button x:Name="BtnOpenHWiNFO" Content="Folder"/><Button x:Name="BtnHWiNFOWeb" Content="Pagina oficială"/></WrapPanel></StackPanel></Border>
    <Border Style="{StaticResource Card}" Width="390" MinHeight="220" Margin="0,0,14,14"><StackPanel><TextBlock Text="Microsoft Security Compliance Toolkit" FontSize="16" FontWeight="Bold"/><TextBlock x:Name="TxtSecurityToolkitStatus" TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,7,0,12"/><TextBlock Text="Policy Analyzer permite comparația read-only cu baseline-uri Microsoft. LGPO nu este executat automat." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,0,0,12"/><WrapPanel><Button x:Name="BtnLaunchPolicyAnalyzer" Content="Policy Analyzer"/><Button x:Name="BtnOpenSecurityToolkit" Content="Folder"/><Button x:Name="BtnSecurityToolkitWeb" Content="Pagina oficială"/></WrapPanel></StackPanel></Border>
   </WrapPanel></StackPanel></ScrollViewer></TabItem>
   <TabItem Header="Acțiuni"><ScrollViewer><StackPanel Margin="4,14,4,8"><Border Background="#FFF7ED" BorderBrush="#FDBA74" BorderThickness="1" CornerRadius="10" Padding="14" Margin="0,0,0,14"><StackPanel><TextBlock Text="Verde = citire/fără schimbări. Portocaliu = modificare controlată. Roșu = necesită confirmările de mai jos. Fiecare acțiune este confirmată și jurnalizată." TextWrapping="Wrap" Foreground="#9A3412" FontWeight="SemiBold"/><WrapPanel Margin="0,10,0,0"><CheckBox x:Name="ChkBackupVerified" Content="Backup verificat manual" Margin="0,0,22,0"/><CheckBox x:Name="ChkMaintenanceApproved" Content="Fereastră de mentenanță aprobată"/></WrapPanel><TextBlock Text="Jurnalul operațiilor curente" FontWeight="SemiBold" Margin="0,12,0,5"/><ListBox x:Name="LstActions" Height="105"/></StackPanel></Border><WrapPanel x:Name="ActionsPanel"/></StackPanel></ScrollViewer></TabItem>
   <TabItem Header="Rapoarte"><Grid x:Name="ReportPanels" Margin="4,14,4,4"><Grid.ColumnDefinitions><ColumnDefinition Width="1.45*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><Border Style="{StaticResource Card}" Margin="0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><TextBlock Text="Raport complet de sesiune" FontSize="17" FontWeight="Bold"/><WrapPanel Grid.Row="1" Margin="0,12"><Button x:Name="BtnPreviewCurrentReport" Content="Deschide în aplicație" IsEnabled="False" Style="{StaticResource PrimaryButton}"/><Button x:Name="SignReport" Content="Predare cu semnături" IsEnabled="False"/><Button x:Name="BtnSaveHtmlReport" Content="Exportă HTML" IsEnabled="False"/><Button x:Name="BtnSaveCurrentReport" Content="Exportă PDF final" IsEnabled="False"/><Button x:Name="BtnCopySummary" Content="Copiază rezumat" IsEnabled="False"/><Button x:Name="BtnOpenLatestReport" Content="Deschide ultimul raport"/><Button x:Name="BtnOpenReports" Content="Folder Reports"/><Button x:Name="BtnRefreshReports" Content="Reîmprospătează"/></WrapPanel><ListBox x:Name="LstReports" Grid.Row="2"/></Grid></Border><Border x:Name="ReportDetails" Grid.Column="2" Style="{StaticResource Card}" Margin="0"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel><TextBlock Text="Vizualizare, HTML și PDF" FontSize="17" FontWeight="Bold"/><TextBlock x:Name="TxtLatestReport" Text="Niciun audit în memorie. Raportul este construit automat în memorie după audit." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,10,0,12"/><TextBlock Text="PROFIL ANONIMIZARE EXPORT" FontFamily="Cascadia Mono, Consolas" FontSize="10" FontWeight="Bold" Foreground="{StaticResource Muted}"/><ComboBox x:Name="CmbRedactionProfile" DisplayMemberPath="Nume"/><TextBlock x:Name="TxtRedactionHint" TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,0,0,8"/><Button x:Name="BtnPreviewRedacted" Content="Previzualizează copia anonimizată" HorizontalAlignment="Left" IsEnabled="False"/><Button x:Name="BtnOpenLogs" Content="Deschide jurnalul tehnic" HorizontalAlignment="Left"/><TextBlock Text="Previzualizarea nu scrie fișiere permanente. Profilul selectat se aplică numai copiei HTML/PDF; JSON-ul local rămâne complet pentru comparații. Fișierele se salvează numai când alegi explicit destinația." TextWrapping="Wrap" Foreground="{StaticResource Muted}" Margin="0,14,0,0"/><TextBlock x:Name="TxtIntegrityDetails" TextWrapping="Wrap" Margin="0,18,0,0" Foreground="{StaticResource Muted}"/></StackPanel></ScrollViewer></Border></Grid></TabItem>
  </TabControl></ScrollViewer></Grid>
  <Border Grid.Row="2" Background="#07162D" BorderBrush="#13B9F1" BorderThickness="0,1,0,0" Padding="18,0"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition x:Name="ProgressColumn" Width="240"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><StackPanel VerticalAlignment="Center"><TextBlock TextTrimming="CharacterEllipsis" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" x:Name="TxtFooter" Text="SYSTEM // AȘTEAPTĂ SELECTAREA AUDITULUI" Foreground="#EAF8FF" FontFamily="Cascadia Mono, Consolas" FontSize="11"/><TextBlock TextTrimming="CharacterEllipsis" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" x:Name="TxtFooterHint" Text="INTERFAȚA ESTE DISPONIBILĂ // NICIUN AUDIT NU PORNEȘTE FĂRĂ ALEGERE" Foreground="#75A9C6" FontFamily="Cascadia Mono, Consolas" FontSize="9"/></StackPanel><ProgressBar x:Name="GlobalOperationProgress" Grid.Column="1" Height="7" Margin="12,0" VerticalAlignment="Center"/><TextBlock TextTrimming="CharacterEllipsis" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}" x:Name="TxtGlobalEta" Grid.Column="2" Text="" VerticalAlignment="Center" Foreground="#A9E7FF" FontFamily="Cascadia Mono, Consolas" Margin="8,0"/><Button x:Name="BtnGlobalCancel" Grid.Column="3" Content="■ OPREȘTE" IsEnabled="False" Height="34" MinHeight="0" MinWidth="104" VerticalAlignment="Center" Padding="10,4" Margin="10,0,0,0" Background="#5B1520" Foreground="#FFD7DC" BorderBrush="#E44757"/></Grid></Border>
  <Border x:Name="NoticeBox" Grid.Row="1" CornerRadius="7" IsHitTestVisible="False" Visibility="Collapsed" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="16" Padding="17,12" Background="#F3092036" BorderThickness="3,0,0,0" MaxWidth="440"><TextBlock Foreground="#F1F9FF" TextWrapping="Wrap" MaxHeight="110" TextTrimming="CharacterEllipsis"/></Border>
 </Grid>
</Window>
'@

$xaml=$xaml.Replace('@@RESOURCES@@',$script:ViewResources)
try{$reader=New-Object Xml.XmlNodeReader([xml]$xaml);$script:Window=[Windows.Markup.XamlReader]::Load($reader)}catch{$p=Join-Path $script:LogsRoot("Xaml-{0}.log" -f(Get-Date -Format 'yyyyMMdd-HHmmss'));[IO.File]::WriteAllText($p,($_|Out-String));throw}
Enable-CoreviaChrome $script:Window (C 'Header')
foreach($name in 'ChkOfflineMode','BtnSettings','BtnTheme'){[Windows.Shell.WindowChrome]::SetIsHitTestVisibleInChrome((C $name),$true)}
$script:Window.Dispatcher.Add_UnhandledException({param($sender,$eventArgs)$exception=$eventArgs.Exception;try{$path=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $exception -Stage 'UI' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}catch{$path=''};$recoverable=([bool]$script:NavigationMutation) -or $exception -is [ArgumentException] -or $exception -is [InvalidOperationException] -or $exception -is [NullReferenceException];if($recoverable){$script:RecoveredUiErrorCount=[int]$script:RecoveredUiErrorCount+1;$script:NavigationMutation=$false;$script:ModuleMutation=$false;try{if($script:Worker -and !$script:CompletingOperation){$script:Timer.Start()}elseif(!$script:Worker){Set-PCMState $false 'Interfață recuperată.'};(C 'TxtFooter').Text="UI RECUPERATĂ // $($exception.Message)";(C 'TxtFooterHint').Text=if($path){"JURNAL: $path"}else{'Evenimentul a fost izolat; aplicația poate continua.'}}catch{};$eventArgs.Handled=$true}else{$eventArgs.Handled=$false}})

$script:LogoImageSource=Get-PCMLogoImageSource
if($script:LogoImageSource){(C 'ImgCoreviaLogo').Source=$script:LogoImageSource}else{(C 'LogoPanel').Visibility='Collapsed'}

function New-PCMOperationsCenterTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Centru operații'
    $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4'
    $root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $header=New-Object Windows.Controls.Border;$header.Background=Brush '#172554';$header.CornerRadius=10;$header.Padding=18;$header.Margin='0,0,0,12'
    $headerGrid=New-Object Windows.Controls.Grid;$headerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$headerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}))
    $headerStack=New-Object Windows.Controls.StackPanel
    $title=New-Object Windows.Controls.TextBlock;$title.Text='Nicio operație selectată';$title.Foreground=Brush '#FFFFFF';$title.FontSize=20;$title.FontWeight='Bold';$title.TextWrapping='Wrap'
    $status=New-Object Windows.Controls.TextBlock;$status.Text='Pregătit';$status.Foreground=Brush '#BFDBFE';$status.Margin='0,5,0,10';$status.FontWeight='SemiBold'
    $progress=New-Object Windows.Controls.ProgressBar;$progress.Height=8;$progress.Minimum=0;$progress.Maximum=100;$progress.Value=0
    $headerStack.Children.Add($title)|Out-Null;$headerStack.Children.Add($status)|Out-Null;$headerStack.Children.Add($progress)|Out-Null
    $cancel=New-Object Windows.Controls.Button;$cancel.Content='Oprește';$cancel.IsEnabled=$false;$cancel.VerticalAlignment='Center';$cancel.Margin='18,0,0,0';$cancel.Background=Brush '#FEE2E2';$cancel.Foreground=Brush '#991B1B'
    [Windows.Controls.Grid]::SetColumn($cancel,1);$headerGrid.Children.Add($headerStack)|Out-Null;$headerGrid.Children.Add($cancel)|Out-Null;$header.Child=$headerGrid;$root.Children.Add($header)|Out-Null

    $body=New-Object Windows.Controls.Grid;$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='254'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='12'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));[Windows.Controls.Grid]::SetRow($body,1)
    $historyCard=New-Object Windows.Controls.Border;$historyCard.Background=Brush '#FFFFFF';$historyCard.BorderBrush=Brush '#DCE4F0';$historyCard.BorderThickness=1;$historyCard.CornerRadius=10;$historyCard.Padding=14
    $historyStack=New-Object Windows.Controls.DockPanel;$historyTitle=New-Object Windows.Controls.TextBlock;$historyTitle.Text='Istoric sesiune';$historyTitle.FontSize=16;$historyTitle.FontWeight='Bold';$historyTitle.Margin='0,0,0,10'
    $history=New-Object Windows.Controls.ListBox;$history.BorderThickness=0
    $historyStack.Children.Add($historyTitle)|Out-Null;$historyStack.Children.Add($history)|Out-Null;$historyCard.Child=$historyStack;$body.Children.Add($historyCard)|Out-Null

    $resultCard=New-Object Windows.Controls.Border;$resultCard.Background=Brush '#FFFFFF';$resultCard.BorderBrush=Brush '#DCE4F0';$resultCard.BorderThickness=1;$resultCard.CornerRadius=10;$resultCard.Padding=14;[Windows.Controls.Grid]::SetColumn($resultCard,2)
    $resultGrid=New-Object Windows.Controls.Grid;$resultGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$resultGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$resultGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}))
    $metrics=New-Object Windows.Controls.Primitives.UniformGrid;$metrics.Rows=1;$metrics.Margin='0,0,0,12'
    $metricValues=@();foreach($label in @('COD IEȘIRE','DURATĂ','RESTART','JURNAL')){$panel=New-Object Windows.Controls.StackPanel;$panel.Margin='8,4';$caption=New-Object Windows.Controls.TextBlock;$caption.Text=$label;$caption.Foreground=Brush '#64748B';$caption.FontSize=10;$value=New-Object Windows.Controls.TextBlock;$value.Text='—';$value.FontSize=16;$value.FontWeight='Bold';$value.TextTrimming='CharacterEllipsis';$panel.Children.Add($caption)|Out-Null;$panel.Children.Add($value)|Out-Null;$metrics.Children.Add($panel)|Out-Null;$metricValues+=$value};$resultGrid.Children.Add($metrics)|Out-Null
    $tabs=New-Object Windows.Controls.TabControl;[Windows.Controls.Grid]::SetRow($tabs,1)
    $summaryTab=New-Object Windows.Controls.TabItem;$summaryTab.Header='Rezumat';$summary=New-Object Windows.Controls.TextBox;$summary.IsReadOnly=$true;$summary.AcceptsReturn=$true;$summary.TextWrapping='Wrap';$summary.VerticalScrollBarVisibility='Auto';$summary.FontSize=14;$summary.BorderThickness=0;$summaryTab.Content=$summary
    $detailsTab=New-Object Windows.Controls.TabItem;$detailsTab.Header='Detalii complete';$details=New-Object Windows.Controls.TextBox;$details.IsReadOnly=$true;$details.AcceptsReturn=$true;$details.TextWrapping='Wrap';$details.VerticalScrollBarVisibility='Auto';$details.HorizontalScrollBarVisibility='Auto';$details.FontFamily='Consolas';$details.FontSize=12;$details.BorderThickness=0;$detailsTab.Content=$details
    $chartTab=New-Object Windows.Controls.TabItem;$chartTab.Header='Grafic monitorizare';$chartScroll=New-Object Windows.Controls.ScrollViewer;$chartScroll.HorizontalScrollBarVisibility='Auto';$chartScroll.VerticalScrollBarVisibility='Auto';$chart=New-Object Windows.Controls.Canvas;$chart.Width=820;$chart.Height=360;$chart.Background=Brush '#F8FAFC';$chartScroll.Content=$chart;$chartTab.Content=$chartScroll
    $tabs.Items.Add($summaryTab)|Out-Null;$tabs.Items.Add($detailsTab)|Out-Null;$tabs.Items.Add($chartTab)|Out-Null;$resultGrid.Children.Add($tabs)|Out-Null
    $buttons=New-Object Windows.Controls.WrapPanel;$buttons.Margin='0,12,0,0';[Windows.Controls.Grid]::SetRow($buttons,2)
    $copy=New-Object Windows.Controls.Button;$copy.Content='Copiază detaliile';$openLog=New-Object Windows.Controls.Button;$openLog.Content='Deschide jurnalul';$openLog.IsEnabled=$false;$continue=New-Object Windows.Controls.Button;$continue.Content='▶ Continuă';$continue.Visibility='Collapsed';$continue.Background=Brush '#0F766E';$continue.Foreground=Brush '#FFFFFF';$continue.BorderBrush=Brush '#0F766E';$postAudit=New-Object Windows.Controls.Button;$postAudit.Content='Rulează audit post-acțiune';$postAudit.Visibility='Collapsed';$postAudit.Background=Brush '#2563EB';$postAudit.Foreground=Brush '#FFFFFF'
    $buttons.Children.Add($copy)|Out-Null;$buttons.Children.Add($openLog)|Out-Null;$buttons.Children.Add($continue)|Out-Null;$buttons.Children.Add($postAudit)|Out-Null;$resultGrid.Children.Add($buttons)|Out-Null;$resultCard.Child=$resultGrid;$body.Children.Add($resultCard)|Out-Null;$root.Children.Add($body)|Out-Null
    # On a narrow display history becomes a tab, sharing the same live list.
    $historyTab=[Windows.Controls.TabItem]::new()
    $historyTab.Header='Istoric'
    $historyTab.Visibility='Collapsed'
    $null=$tabs.Items.Add($historyTab)
    $body.Add_SizeChanged({
        param($sender,$eventArgs)
        $compact=$sender.ActualWidth -lt 826
        if($compact -eq ($historyTab.Visibility -eq 'Visible')){return}
        if($compact){
            $historyStack.Children.Remove($history)
            $historyTab.Content=$history
            $historyTab.Visibility='Visible'
            $historyCard.Visibility='Collapsed'
            $body.ColumnDefinitions[0].Width=0
            $body.ColumnDefinitions[1].Width=0
        }else{
            if($historyTab.IsSelected){$tabs.SelectedIndex=0}
            $historyTab.Content=$null
            $historyTab.Visibility='Collapsed'
            $null=$historyStack.Children.Add($history)
            $historyCard.Visibility='Visible'
            $body.ColumnDefinitions[0].Width=254
            $body.ColumnDefinitions[1].Width=12
        }
    }.GetNewClosure())
    $tab.Content=$root;(C 'MainTabs').Items.Insert(5,$tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Title=$title;Status=$status;Progress=$progress;CancelButton=$cancel;History=$history;Summary=$summary;Details=$details;Chart=$chart;Tabs=$tabs;ExitValue=$metricValues[0];DurationValue=$metricValues[1];RestartValue=$metricValues[2];LogValue=$metricValues[3];CopyButton=$copy;OpenLogButton=$openLog;ContinueButton=$continue;ContinueTarget=$null;PostAuditButton=$postAudit;LogPath=''}
}

function New-PCMUtilitiesTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Utilitare'
    $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4'
    foreach($height in @('Auto','Auto','*','Auto')){$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height=$height}))}

    $intro=New-Object Windows.Controls.Border;$intro.Background=Brush '#172554';$intro.CornerRadius=12;$intro.Padding=18;$intro.Margin='0,0,0,10'
    $introGrid=New-Object Windows.Controls.Grid;$introGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$introGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}))
    $introStack=New-Object Windows.Controls.StackPanel;$introTitle=New-Object Windows.Controls.TextBlock;$introTitle.Text='Trusa portabilă de service';$introTitle.Foreground=Brush '#FFFFFF';$introTitle.FontSize=20;$introTitle.FontWeight='Bold'
    $introText=New-Object Windows.Controls.TextBlock;$introText.Text='Utilitare oficiale, versiuni și hash-uri păstrate pe SSD. Driverele și licențele comerciale rămân întotdeauna sub controlul tău.';$introText.TextWrapping='Wrap';$introText.Foreground=Brush '#BFDBFE';$introText.Margin='0,5,0,10'
    $stats=New-Object Windows.Controls.TextBlock;$stats.Text='Se încarcă inventarul utilitarelor...';$stats.Foreground=Brush '#DBEAFE';$stats.FontWeight='SemiBold'
    $introStack.Children.Add($introTitle)|Out-Null;$introStack.Children.Add($introText)|Out-Null;$introStack.Children.Add($stats)|Out-Null;$introGrid.Children.Add($introStack)|Out-Null
    $heroButtons=New-Object Windows.Controls.WrapPanel;$heroButtons.VerticalAlignment='Center';$heroButtons.Margin='20,0,0,0';$heroButtons.MaxWidth=305
    $installAll=New-Object Windows.Controls.Button;$installAll.Content='↓  Pregătește setul recomandat';$installAll.Background=Brush '#FFFFFF';$installAll.Foreground=Brush '#1E3A8A';$installAll.Margin='0,0,0,8'
    $openIntegrations=New-Object Windows.Controls.Button;$openIntegrations.Content='↗  Deschide folderul Integrations';$openIntegrations.Background=Brush '#1E3A8A';$openIntegrations.Foreground=Brush '#FFFFFF';$openIntegrations.BorderBrush=Brush '#60A5FA';$openIntegrations.Margin='0'
    $heroButtons.Children.Add($installAll)|Out-Null;$heroButtons.Children.Add($openIntegrations)|Out-Null;[Windows.Controls.Grid]::SetColumn($heroButtons,1);$introGrid.Children.Add($heroButtons)|Out-Null;$intro.Child=$introGrid;$root.Children.Add($intro)|Out-Null

    $filters=New-Object Windows.Controls.Border;$filters.Background=Brush '#FFFFFF';$filters.BorderBrush=Brush '#DCE4F0';$filters.BorderThickness=1;$filters.CornerRadius=10;$filters.Padding='12,8';$filters.Margin='0,0,0,10';[Windows.Controls.Grid]::SetRow($filters,1)
    $filterPanel=New-Object Windows.Controls.WrapPanel;$filterPanel.VerticalAlignment='Center'
    $searchLabel=New-Object Windows.Controls.TextBlock;$searchLabel.Text='Caută';$searchLabel.VerticalAlignment='Center';$searchLabel.Foreground=Brush '#64748B';$searchLabel.Margin='0,0,7,0'
    $search=New-Object Windows.Controls.TextBox;$search.Width=240;$search.Margin='0,0,14,0';$search.ToolTip='Caută după nume, categorie sau descriere'
    $categoryLabel=New-Object Windows.Controls.TextBlock;$categoryLabel.Text='Categorie';$categoryLabel.VerticalAlignment='Center';$categoryLabel.Foreground=Brush '#64748B';$categoryLabel.Margin='0,0,7,0'
    $category=New-Object Windows.Controls.ComboBox;$category.Width=185;$category.Margin='0,0,14,0'
    $recommended=New-Object Windows.Controls.CheckBox;$recommended.Content='Doar recomandate';$recommended.VerticalAlignment='Center';$recommended.Margin='0,0,18,0'
    $refresh=New-Object Windows.Controls.Button;$refresh.Content='⟳  Reîmprospătează';$refresh.Margin='0'
    foreach($control in @($searchLabel,$search,$categoryLabel,$category,$recommended,$refresh)){$control.Margin='3,4,8,4';$filterPanel.Children.Add($control)|Out-Null};$filters.Child=$filterPanel;$root.Children.Add($filters)|Out-Null

    $body=New-Object Windows.Controls.Grid;$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='1.65*'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='12'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));[Windows.Controls.Grid]::SetRow($body,2)
    $grid=New-Object Windows.Controls.DataGrid;$grid.IsReadOnly=$true;$grid.AutoGenerateColumns=$false;$grid.SelectionMode='Single';$grid.SelectionUnit='FullRow'
    foreach($info in @(@('Utilitar','Nume','220'),@('Categorie','Categorie','125'),@('Stare','Stare','135'),@('Portabil','Portabil','70'),@('Spațiu','Dimensiune','90'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$grid.Columns.Add($column)|Out-Null}
    $rowStyle=New-Object Windows.Style([Windows.Controls.DataGridRow]);$rowStyle.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::PaddingProperty,(New-Object Windows.Thickness(2)))))
    foreach($rule in @(@('Disponibil','#ECFDF5'),@('Pachet pregătit','#EFF6FF'),@('Dependență lipsă','#FFF7ED'),@('Necesită configurare','#FFFBEB'))){$trigger=New-Object Windows.DataTrigger;$trigger.Binding=New-Object Windows.Data.Binding('Stare');$trigger.Value=$rule[0];$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::BackgroundProperty,(Brush $rule[1]))));$rowStyle.Triggers.Add($trigger)};$grid.RowStyle=$rowStyle;$body.Children.Add($grid)|Out-Null

    $detailCard=New-Object Windows.Controls.Border;$detailCard.Background=Brush '#FFFFFF';$detailCard.BorderBrush=Brush '#DCE4F0';$detailCard.BorderThickness=1;$detailCard.CornerRadius=10;$detailCard.Padding=18;[Windows.Controls.Grid]::SetColumn($detailCard,2)
    $detailStack=New-Object Windows.Controls.StackPanel
    $statusBadge=New-Object Windows.Controls.Border;$statusBadge.Background=Brush '#E2E8F0';$statusBadge.CornerRadius=12;$statusBadge.Padding='10,5';$statusBadge.HorizontalAlignment='Left';$statusText=New-Object Windows.Controls.TextBlock;$statusText.Text='Nicio selecție';$statusText.FontSize=11;$statusText.FontWeight='Bold';$statusBadge.Child=$statusText
    $name=New-Object Windows.Controls.TextBlock;$name.Text='Selectează un utilitar';$name.FontSize=20;$name.FontWeight='Bold';$name.Margin='0,12,0,0';$name.TextWrapping='Wrap'
    $description=New-Object Windows.Controls.TextBlock;$description.Text='Detaliile și acțiunile vor apărea aici.';$description.TextWrapping='Wrap';$description.Foreground=Brush '#475569';$description.Margin='0,8,0,12'
    $meta=New-Object Windows.Controls.TextBlock;$meta.TextWrapping='Wrap';$meta.Foreground=Brush '#334155';$meta.FontSize=12;$meta.Margin='0,0,0,10'
    $pathLabel=New-Object Windows.Controls.TextBlock;$pathLabel.Text='Locație / sursă';$pathLabel.FontWeight='SemiBold';$pathLabel.Foreground=Brush '#64748B'
    $path=New-Object Windows.Controls.TextBox;$path.IsReadOnly=$true;$path.TextWrapping='Wrap';$path.MinHeight=72
    $install=New-Object Windows.Controls.Button;$install.Content='↓  Instalează / actualizează';$install.Background=Brush '#2563EB';$install.Foreground=Brush '#FFFFFF';$install.BorderBrush=Brush '#2563EB'
    $open=New-Object Windows.Controls.Button;$open.Content='↗  Deschide';$source=New-Object Windows.Controls.Button;$source.Content='Sursa oficială';$folder=New-Object Windows.Controls.Button;$folder.Content='Folder utilitar';$folder.Margin='0'
    foreach($control in @($statusBadge,$name,$description,$meta,$pathLabel,$path)){$detailStack.Children.Add($control)|Out-Null}
    $buttonPanel=New-Object Windows.Controls.WrapPanel;foreach($button in @($install,$open,$source,$folder)){$buttonPanel.Children.Add($button)|Out-Null};$detailStack.Children.Add($buttonPanel)|Out-Null;$detailView=[Windows.Controls.ScrollViewer]::new();$detailView.VerticalScrollBarVisibility='Auto';$detailView.Content=$detailStack;$detailCard.Child=$detailView;$body.Children.Add($detailCard)|Out-Null;$root.Children.Add($body)|Out-Null

    $footer=New-Object Windows.Controls.TextBlock;$footer.Text='BurnInTest și HWiNFO sunt lansate numai din copiile licențiate furnizate de operator.';$footer.Foreground=Brush '#64748B';$footer.TextWrapping='Wrap';$footer.Margin='2,10,0,0';[Windows.Controls.Grid]::SetRow($footer,3);$root.Children.Add($footer)|Out-Null
    Register-PCMAdaptivePanels $body $detailCard $introGrid $heroButtons
    $tab.Content=$root;(C 'MainTabs').Items.Insert(6,$tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Grid=$grid;Name=$name;Description=$description;Meta=$meta;Path=$path;StatusBadge=$statusBadge;StatusText=$statusText;DetailCard=$detailCard;InstallButton=$install;OpenButton=$open;SourceButton=$source;FolderButton=$folder;RefreshButton=$refresh;InstallAllButton=$installAll;OpenIntegrationsButton=$openIntegrations;SearchBox=$search;CategoryBox=$category;RecommendedBox=$recommended;Stats=$stats;AllItems=@()}
}

function New-PCMBenchmarkTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Benchmark'
    $scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Auto'
    $root=New-Object Windows.Controls.StackPanel;$root.Margin='4,14,4,8'

    $hero=New-Object Windows.Controls.Border;$hero.Background=Brush '#0F766E';$hero.CornerRadius=12;$hero.Padding=20;$hero.Margin='0,0,0,12'
    $heroGrid=New-Object Windows.Controls.Grid;$heroGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$heroGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}))
    $heroText=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text='Centru Benchmark & Stress';$title.Foreground=Brush '#FFFFFF';$title.FontSize=21;$title.FontWeight='Bold';$subtitle=New-Object Windows.Controls.TextBlock;$subtitle.Text='CPU/RAM prin 7-Zip și stocare prin Microsoft DiskSpd, cu rezultate adăugate automat în raportul final.';$subtitle.Foreground=Brush '#CCFBF1';$subtitle.TextWrapping='Wrap';$subtitle.Margin='0,6,20,0';$heroText.Children.Add($title)|Out-Null;$heroText.Children.Add($subtitle)|Out-Null;$heroGrid.Children.Add($heroText)|Out-Null
    $run=New-Object Windows.Controls.Button;$run.Content='▶  Rulează benchmark';$run.Background=Brush '#FFFFFF';$run.Foreground=Brush '#0F766E';$run.Padding='20,11';$run.Margin='0';[Windows.Controls.Grid]::SetColumn($run,1);$heroGrid.Children.Add($run)|Out-Null;$hero.Child=$heroGrid;$root.Children.Add($hero)|Out-Null

    $settings=New-Object Windows.Controls.Border;$settings.Background=Brush '#FFFFFF';$settings.BorderBrush=Brush '#DCE4F0';$settings.BorderThickness=1;$settings.CornerRadius=10;$settings.Padding=16;$settings.Margin='0,0,0,12'
    $settingsStack=New-Object Windows.Controls.StackPanel;$settingsTitle=New-Object Windows.Controls.TextBlock;$settingsTitle.Text='Configurare test';$settingsTitle.FontSize=17;$settingsTitle.FontWeight='Bold';$settingsStack.Children.Add($settingsTitle)|Out-Null
    $settingsPanel=New-Object Windows.Controls.WrapPanel;$settingsPanel.Margin='0,12,0,0'
    $profileLabel=New-Object Windows.Controls.TextBlock;$profileLabel.Text='Profil';$profileLabel.VerticalAlignment='Center';$profileLabel.Margin='0,0,7,0';$profile=New-Object Windows.Controls.ComboBox;$profile.Width=150;$profile.Margin='0,0,16,0';foreach($item in @('Rapid','Standard','Extins')){$profile.Items.Add($item)|Out-Null};$profile.SelectedIndex=0
    $targetLabel=New-Object Windows.Controls.TextBlock;$targetLabel.Text='Folder test disc';$targetLabel.VerticalAlignment='Center';$targetLabel.Margin='0,0,7,0';$target=New-Object Windows.Controls.TextBox;$target.Text=$env:TEMP;$target.Width=390;$target.Margin='0,0,8,0';$browse=New-Object Windows.Controls.Button;$browse.Content='Alege folder';$browse.Margin='0'
    foreach($control in @($profileLabel,$profile,$targetLabel,$target,$browse)){$settingsPanel.Children.Add($control)|Out-Null};$settingsStack.Children.Add($settingsPanel)|Out-Null
    $profileHint=New-Object Windows.Controls.TextBlock;$profileHint.Text='Rapid: 128 MB / ~45 sec • Standard: 512 MB / ~90 sec • Extins: 1 GB / ~3 min';$profileHint.Foreground=Brush '#64748B';$profileHint.Margin='0,8,0,0';$settingsStack.Children.Add($profileHint)|Out-Null;$settings.Child=$settingsStack;$root.Children.Add($settings)|Out-Null

    $cards=New-Object Windows.Controls.WrapPanel
    foreach($definition in @(
        @('Benchmark vizual disc','Deschide CrystalDiskMark pentru profile personalizate și comparații vizuale.','CrystalDiskMark'),
        @('Stress CPU controlat','Deschide CpuStres din Sysinternals. Acesta produce sarcină, nu un scor de benchmark.','CpuStres'),
        @('Test RAM bootabil','Pregătește USB-ul Memtest86+ și rulează testul în afara Windows.','MemTest86Plus'),
        @('Burn-in licențiat','Detectează și pornește copia ta PassMark BurnInTest, dacă este disponibilă.','BurnInTest')
    )){
        $card=New-Object Windows.Controls.Border;$card.Width=375;$card.MinHeight=160;$card.Background=Brush '#FFFFFF';$card.BorderBrush=Brush '#DCE4F0';$card.BorderThickness=1;$card.CornerRadius=10;$card.Padding=16;$card.Margin='0,0,12,12'
        $stack=New-Object Windows.Controls.StackPanel;$cardTitle=New-Object Windows.Controls.TextBlock;$cardTitle.Text=$definition[0];$cardTitle.FontSize=16;$cardTitle.FontWeight='Bold';$cardText=New-Object Windows.Controls.TextBlock;$cardText.Text=$definition[1];$cardText.TextWrapping='Wrap';$cardText.Foreground=Brush '#64748B';$cardText.Margin='0,7,0,12';$button=New-Object Windows.Controls.Button;$button.Content='Deschide';$button.HorizontalAlignment='Left';$button.Tag="BenchmarkTool:$($definition[2])";$stack.Children.Add($cardTitle)|Out-Null;$stack.Children.Add($cardText)|Out-Null;$stack.Children.Add($button)|Out-Null;$card.Child=$stack;$cards.Children.Add($card)|Out-Null
    };$root.Children.Add($cards)|Out-Null

    $result=New-Object Windows.Controls.Border;$result.Background=Brush '#F0FDFA';$result.BorderBrush=Brush '#5EEAD4';$result.BorderThickness=1;$result.CornerRadius=10;$result.Padding=16
    $resultStack=New-Object Windows.Controls.StackPanel;$resultTitle=New-Object Windows.Controls.TextBlock;$resultTitle.Text='Ultimul rezultat';$resultTitle.FontSize=16;$resultTitle.FontWeight='Bold';$resultText=New-Object Windows.Controls.TextBlock;$resultText.Text='Nu a fost rulat încă un benchmark în această sesiune.';$resultText.TextWrapping='Wrap';$resultText.Foreground=Brush '#115E59';$resultText.Margin='0,7,0,0';$resultStack.Children.Add($resultTitle)|Out-Null;$resultStack.Children.Add($resultText)|Out-Null;$result.Child=$resultStack;$root.Children.Add($result)|Out-Null
    $warning=New-Object Windows.Controls.TextBlock;$warning.Text='Benchmark-urile de disc scriu date temporare și nu rulează automat în mentenanța lunară. Pentru teste extinse conectează laptopul la alimentare și urmărește temperaturile.';$warning.TextWrapping='Wrap';$warning.Foreground=Brush '#9A3412';$warning.Margin='2,10,0,0';$root.Children.Add($warning)|Out-Null

    $scroll.Content=$root;$tab.Content=$scroll;(C 'MainTabs').Items.Insert(7,$tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;RunButton=$run;Profile=$profile;Target=$target;BrowseButton=$browse;ResultText=$resultText}
}

function New-PCMWorkflowTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Mentenanță ghidată'
    $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';foreach($height in @('Auto','Auto','*')){$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height=$height}))}
    $hero=New-Object Windows.Controls.Border;$hero.Background=Brush '#1E3A8A';$hero.CornerRadius=12;$hero.Padding=20;$hero.Margin='0,0,0,12'
    $heroGrid=New-Object Windows.Controls.Grid;$heroGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$heroGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}))
    $heroStack=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text='Mentenanță lunară ghidată';$title.Foreground=Brush '#FFFFFF';$title.FontSize=22;$title.FontWeight='Bold';$subtitle=New-Object Windows.Controls.TextBlock;$subtitle.Text='Audit inițial, operații controlate, monitorizare, audit final și comparație înainte / după. Nimic nu este exportat fără comanda ta.';$subtitle.Foreground=Brush '#DBEAFE';$subtitle.TextWrapping='Wrap';$subtitle.Margin='0,6,24,0';$heroStack.Children.Add($title)|Out-Null;$heroStack.Children.Add($subtitle)|Out-Null;$heroGrid.Children.Add($heroStack)|Out-Null
    $heroButtons=New-Object Windows.Controls.WrapPanel;$heroButtons.Orientation='Horizontal';$heroButtons.VerticalAlignment='Center';$workflowProfile=New-Object Windows.Controls.ComboBox;$workflowProfile.Width=210;$workflowProfile.DisplayMemberPath='Nume';foreach($item in @(Get-PCMWorkflowProfiles)){$workflowProfile.Items.Add($item)|Out-Null};$workflowProfile.SelectedIndex=1;$configure=New-Object Windows.Controls.Button;$configure.Content='✓ CONFIGUREAZĂ ȘI PORNEȘTE';$configure.Background=Brush '#0F766E';$configure.Foreground=Brush '#FFFFFF';$configure.BorderBrush=Brush '#5EEAD4';$configure.ToolTip='Alegi separat fiecare pas înainte de pornire';$heroButtons.Children.Add($workflowProfile)|Out-Null;$heroButtons.Children.Add($configure)|Out-Null;[Windows.Controls.Grid]::SetColumn($heroButtons,1);$heroGrid.Children.Add($heroButtons)|Out-Null;$hero.Child=$heroGrid;$root.Children.Add($hero)|Out-Null
    $options=New-Object Windows.Controls.Border;$options.Background=Brush '#FFFFFF';$options.BorderBrush=Brush '#DCE4F0';$options.BorderThickness=1;$options.CornerRadius=10;$options.Padding=14;$options.Margin='0,0,0,12';[Windows.Controls.Grid]::SetRow($options,1)
    $optionStack=New-Object Windows.Controls.StackPanel;$optionTitle=New-Object Windows.Controls.TextBlock;$optionTitle.Text='Operații suplimentare pentru profilul complet';$optionTitle.FontWeight='Bold';$optionStack.Children.Add($optionTitle)|Out-Null
    $optionHint=New-Object Windows.Controls.TextBlock;$optionHint.Text='Nu sunt selectate implicit. Operațiile roșii cer backup verificat și fereastră aprobată.';$optionHint.Foreground=Brush '#64748B';$optionHint.Margin='0,4,0,10';$optionStack.Children.Add($optionHint)|Out-Null;$optionHint.TextWrapping='Wrap'
    $checks=New-Object Windows.Controls.WrapPanel;$optional=@{}
    foreach($definition in @(@('OptimizeSystemDrive','Optimizează discul'),@('SfcScan','SFC /scannow'),@('DismRestoreHealth','DISM RestoreHealth'),@('ComponentCleanup','Curăță componente'),@('DefenderFullScan','Defender Full Scan'))){$check=New-Object Windows.Controls.CheckBox;$check.Content=$definition[1];$check.Tag=$definition[0];$check.Margin='0,0,20,8';if($script:Edition -eq 'Lite'){$check.IsEnabled=$false;$check.ToolTip='Disponibil numai în FULL'};$checks.Children.Add($check)|Out-Null;$optional[$definition[0]]=$check}
    $optionStack.Children.Add($checks)|Out-Null;$options.Child=$optionStack;$root.Children.Add($options)|Out-Null
    $body=New-Object Windows.Controls.Grid;$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='1.15*'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='12'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));[Windows.Controls.Grid]::SetRow($body,2)
    $queueCard=New-Object Windows.Controls.Border;$queueCard.Background=Brush '#FFFFFF';$queueCard.BorderBrush=Brush '#DCE4F0';$queueCard.BorderThickness=1;$queueCard.CornerRadius=10;$queueCard.Padding=14
    $queueGrid=New-Object Windows.Controls.Grid;$queueGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$queueGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$queueTitle=New-Object Windows.Controls.TextBlock;$queueTitle.Text='Planul sesiunii';$queueTitle.FontSize=17;$queueTitle.FontWeight='Bold';$queueGrid.Children.Add($queueTitle)|Out-Null
    $queue=New-Object Windows.Controls.DataGrid;$queue.AutoGenerateColumns=$false;$queue.IsReadOnly=$true;[Windows.Controls.Grid]::SetRow($queue,1);foreach($info in @(@('Pas','Pas','*'),@('Risc','Risc','82'),@('Stare','Stare','110'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$queue.Columns.Add($column)|Out-Null};$queueGrid.Children.Add($queue)|Out-Null;$queueCard.Child=$queueGrid;$body.Children.Add($queueCard)|Out-Null
    $summaryCard=New-Object Windows.Controls.Border;$summaryCard.Background=Brush '#FFFFFF';$summaryCard.BorderBrush=Brush '#DCE4F0';$summaryCard.BorderThickness=1;$summaryCard.CornerRadius=10;$summaryCard.Padding=14;[Windows.Controls.Grid]::SetColumn($summaryCard,2)
    $summaryGrid=New-Object Windows.Controls.Grid;$summaryGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$summaryGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='155'}));$summaryGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$summaryGrid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $state=New-Object Windows.Controls.TextBlock;$state.Text='Alege un profil pentru a vedea planul. Rezultatul nu este salvat automat.';$state.TextWrapping='Wrap';$state.FontWeight='SemiBold';$state.Margin='0,0,0,10';$summaryGrid.Children.Add($state)|Out-Null
    $scores=New-Object Windows.Controls.DataGrid;$scores.AutoGenerateColumns=$false;$scores.IsReadOnly=$true;[Windows.Controls.Grid]::SetRow($scores,1);foreach($info in @(@('Categorie','Categorie','120'),@('Scor','Scor','60'),@('Stare','Stare','80'),@('Explicație','Explicație','*'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$scores.Columns.Add($column)|Out-Null};$summaryGrid.Children.Add($scores)|Out-Null
    $compareTitle=New-Object Windows.Controls.TextBlock;$compareTitle.Text='Înainte / după';$compareTitle.FontSize=16;$compareTitle.FontWeight='Bold';$compareTitle.Margin='0,12,0,8';[Windows.Controls.Grid]::SetRow($compareTitle,2);$summaryGrid.Children.Add($compareTitle)|Out-Null
    $compare=New-Object Windows.Controls.DataGrid;$compare.AutoGenerateColumns=$false;$compare.IsReadOnly=$true;[Windows.Controls.Grid]::SetRow($compare,3);foreach($info in @(@('Indicator','Indicator','*'),@('Înainte','Înainte','90'),@('După','După','90'),@('Impact','Impact','85'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$compare.Columns.Add($column)|Out-Null};$summaryGrid.Children.Add($compare)|Out-Null;$summaryCard.Child=$summaryGrid;$body.Children.Add($summaryCard)|Out-Null;$root.Children.Add($body)|Out-Null
    Register-PCMAdaptivePanels $body $summaryCard $heroGrid $heroButtons
    $tab.Content=$root;(C 'MainTabs').Items.Insert(1,$tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Profile=$workflowProfile;ConfigureButton=$configure;Queue=$queue;State=$state;Scores=$scores;Compare=$compare;Optional=$optional}
}

function New-PCMAdvancedDiagnosticsTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Diagnostic avansat';$scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Auto';$root=New-Object Windows.Controls.StackPanel;$root.Margin='4,14,4,8'
    $hero=New-Object Windows.Controls.Border;$hero.Background=Brush '#334155';$hero.CornerRadius=12;$hero.Padding=18;$hero.Margin='0,0,0,12';$heroText=New-Object Windows.Controls.TextBlock;$heroText.Text='Diagnostic aprofundat • SMART/NVMe • temperaturi • WPR/ETW • crash dump';$heroText.Foreground=Brush '#FFFFFF';$heroText.FontSize=20;$heroText.FontWeight='Bold';$hero.Child=$heroText;$root.Children.Add($hero)|Out-Null
    $cards=New-Object Windows.Controls.WrapPanel
    foreach($definition in @(
        @('SMART și NVMe','Citește JSON smartctl, temperatură, uzură, ore, erori și stare generală.','Advanced:Smart','Diagnostic SMART'),
        @('Monitorizare termică','Colectează CPU/GPU/stocare și sarcina hardware prin Libre Hardware Monitor.','Advanced:Thermal','Monitorizează 60 sec'),
        @('WPR / ETW','Înregistrează 60 secunde de activitate pentru investigarea blocajelor și spike-urilor.','Advanced:Wpr','Capturează 60 sec'),
        @('Crash dump','Corelează minidump-uri, BugCheck și dumpchk unde este instalat.','Advanced:Crash','Analizează dump-uri')
    )){$card=New-Object Windows.Controls.Border;$card.Width=360;$card.MinHeight=175;$card.Margin='0,0,12,12';$card.Padding=16;$card.CornerRadius=10;$card.BorderThickness=1;$card.BorderBrush=Brush '#DCE4F0';$card.Background=Brush '#FFFFFF';$stack=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text=$definition[0];$title.FontSize=16;$title.FontWeight='Bold';$description=New-Object Windows.Controls.TextBlock;$description.Text=$definition[1];$description.TextWrapping='Wrap';$description.Foreground=Brush '#64748B';$description.Margin='0,7,0,14';$button=New-Object Windows.Controls.Button;$button.Content=$definition[3];$button.Tag=$definition[2];$button.HorizontalAlignment='Left';$stack.Children.Add($title)|Out-Null;$stack.Children.Add($description)|Out-Null;$stack.Children.Add($button)|Out-Null;$card.Child=$stack;$cards.Children.Add($card)|Out-Null};$root.Children.Add($cards)|Out-Null
    $selfTest=New-Object Windows.Controls.Border;$selfTest.Background=Brush '#FFF7ED';$selfTest.BorderBrush=Brush '#FDBA74';$selfTest.BorderThickness=1;$selfTest.CornerRadius=10;$selfTest.Padding=14
    $panel=New-Object Windows.Controls.WrapPanel;$label=New-Object Windows.Controls.TextBlock;$label.Text='Self-test SMART explicit:';$label.VerticalAlignment='Center';$label.FontWeight='Bold';$label.Margin='0,0,8,0';$device=New-Object Windows.Controls.TextBox;$device.Width=180;$device.Text='/dev/sda';$device.ToolTip='Exemplu: /dev/sda sau /dev/nvme0';$testType=New-Object Windows.Controls.ComboBox;$testType.Width=110;foreach($item in @('short','long')){$testType.Items.Add($item)|Out-Null};$testType.SelectedIndex=0;$runTest=New-Object Windows.Controls.Button;$runTest.Content='Pornește self-test';$runTest.Tag='Advanced:SmartSelfTest';foreach($control in @($label,$device,$testType,$runTest)){$panel.Children.Add($control)|Out-Null};$selfTest.Child=$panel;$root.Children.Add($selfTest)|Out-Null
    $scroll.Content=$root;$tab.Content=$scroll;(C 'MainTabs').Items.Add($tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;SmartDevice=$device;SmartTestType=$testType}
}

function New-PCMSecurityTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Securitate';$scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Auto';$root=New-Object Windows.Controls.StackPanel;$root.Margin='4,14,4,8'
    $notice=New-Object Windows.Controls.Border;$notice.Background=Brush '#FEF2F2';$notice.BorderBrush=Brush '#FCA5A5';$notice.BorderThickness=1;$notice.CornerRadius=10;$notice.Padding=16;$notice.Margin='0,0,0,12';$noticeText=New-Object Windows.Controls.TextBlock;$noticeText.Text='Analiza este locală. VirusTotal se deschide numai după alegerea manuală a unui fișier și confirmarea ta; aplicația nu încarcă fișiere.';$noticeText.TextWrapping='Wrap';$noticeText.Foreground=Brush '#991B1B';$notice.Child=$noticeText;$root.Children.Add($notice)|Out-Null
    $cards=New-Object Windows.Controls.WrapPanel
    foreach($definition in @(
        @('Persistență și semnături','Run keys, startup, servicii automate, task-uri la logon/boot, WMI permanent și extensii de browser.','Security:Persistence','Rulează auditul'),
        @('Microsoft Safety Scanner','Folosește numai copia proaspătă, semnată Microsoft, și preia rezultatul din msert.log.','Security:SafetyQuick','Scanare rapidă'),
        @('Defender Full Scan','Scanare completă prin Microsoft Defender. Poate dura mult și consuma resurse.','Action:DefenderFullScan','Rulează scanarea'),
        @('Defender Offline','Programează scanarea offline și repornește Windows. Necesită confirmările roșii.','Action:DefenderOfflineScan','Programează și repornește')
    )){$card=New-Object Windows.Controls.Border;$card.Width=360;$card.MinHeight=185;$card.Margin='0,0,12,12';$card.Padding=16;$card.CornerRadius=10;$card.BorderThickness=1;$card.BorderBrush=Brush '#DCE4F0';$card.Background=Brush '#FFFFFF';$stack=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text=$definition[0];$title.FontSize=16;$title.FontWeight='Bold';$description=New-Object Windows.Controls.TextBlock;$description.Text=$definition[1];$description.TextWrapping='Wrap';$description.Foreground=Brush '#64748B';$description.Margin='0,7,0,14';$button=New-Object Windows.Controls.Button;$button.Content=$definition[3];$button.Tag=$definition[2];$button.HorizontalAlignment='Left';$stack.Children.Add($title)|Out-Null;$stack.Children.Add($description)|Out-Null;$stack.Children.Add($button)|Out-Null;$card.Child=$stack;$cards.Children.Add($card)|Out-Null};$root.Children.Add($cards)|Out-Null
    $fileCard=New-Object Windows.Controls.Border;$fileCard.Background=Brush '#FFFFFF';$fileCard.BorderBrush=Brush '#DCE4F0';$fileCard.BorderThickness=1;$fileCard.CornerRadius=10;$fileCard.Padding=16;$fileTitle=New-Object Windows.Controls.TextBlock;$fileTitle.Text='Verificare manuală de fișier';$fileTitle.FontSize=16;$fileTitle.FontWeight='Bold';$fileHint=New-Object Windows.Controls.TextBlock;$fileHint.Text='Calculează SHA-256, verifică Authenticode și îți permite să copiezi hash-ul sau să deschizi manual căutarea VirusTotal.';$fileHint.TextWrapping='Wrap';$fileHint.Foreground=Brush '#64748B';$fileHint.Margin='0,7,0,12';$choose=New-Object Windows.Controls.Button;$choose.Content='Alege și verifică un fișier';$choose.Tag='Security:FileReview';$copyHash=New-Object Windows.Controls.Button;$copyHash.Content='Copiază ultimul hash';$copyHash.IsEnabled=$false;$openVt=New-Object Windows.Controls.Button;$openVt.Content='Caută hash-ul pe VirusTotal';$openVt.IsEnabled=$false;$fileButtons=New-Object Windows.Controls.WrapPanel;foreach($button in @($choose,$copyHash,$openVt)){$fileButtons.Children.Add($button)|Out-Null};$fileStack=New-Object Windows.Controls.StackPanel;$fileStack.Children.Add($fileTitle)|Out-Null;$fileStack.Children.Add($fileHint)|Out-Null;$fileStack.Children.Add($fileButtons)|Out-Null;$fileCard.Child=$fileStack;$root.Children.Add($fileCard)|Out-Null
    $scroll.Content=$root;$tab.Content=$scroll;(C 'MainTabs').Items.Add($tab)|Out-Null;return [pscustomobject]@{Tab=$tab;LastFileTrust=$null;CopyHashButton=$copyHash;OpenVirusTotalButton=$openVt}
}


function New-PCMFieldDiagnosticsTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Diagnostic zilnic';$root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $hero=New-Object Windows.Controls.Border;$hero.Background=Brush '#334155';$hero.CornerRadius=12;$hero.Padding=16;$hero.Margin='0,0,0,12';$heroText=New-Object Windows.Controls.TextBlock;$heroText.Text='Consolă PC zilnică • performanță • Power • Identity • capturi • crash • expunere • imprimare';$heroText.Foreground=Brush '#FFFFFF';$heroText.FontSize=18;$heroText.FontWeight='Bold';$heroText.TextWrapping='Wrap';$hero.Child=$heroText;$root.Children.Add($hero)|Out-Null
    $pages=New-Object Windows.Controls.TabControl;[Windows.Controls.Grid]::SetRow($pages,1)
    $newPage={param([string]$Header)$page=New-Object Windows.Controls.TabItem;$page.Header=$Header;$scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Auto';$stack=New-Object Windows.Controls.StackPanel;$stack.Margin='4,12,4,4';$scroll.Content=$stack;$page.Content=$scroll;$pages.Items.Add($page)|Out-Null;[pscustomobject]@{Page=$page;Stack=$stack}}
    $newCard={param([string]$Title,[string]$Hint)$card=New-Object Windows.Controls.Border;$card.Style=$script:Window.FindResource('Card');$card.Margin='0,0,0,12';$stack=New-Object Windows.Controls.StackPanel;$caption=New-Object Windows.Controls.TextBlock;$caption.Text=$Title;$caption.FontSize=17;$caption.FontWeight='Bold';$text=New-Object Windows.Controls.TextBlock;$text.Text=$Hint;$text.TextWrapping='Wrap';$text.Foreground=Brush '#64748B';$text.Margin='0,5,0,10';$stack.Children.Add($caption)|Out-Null;$stack.Children.Add($text)|Out-Null;$card.Child=$stack;[pscustomobject]@{Card=$card;Stack=$stack}}
    $newButton={param([string]$Text,[string]$Tag,[string]$Color='#FFFFFF',[string]$Foreground='#1E3A8A')$button=New-Object Windows.Controls.Button;$button.Content=$Text;$button.Tag=$Tag;$button.Background=Brush $Color;$button.Foreground=Brush $Foreground;$button}

    $monitorPage=& $newPage 'Monitor lung';$monitorCard=& $newCard 'Monitorizare 1 minut – 8 ore' 'Corelează CPU, RAM, disk busy/queue, retransmisii TCP, erori de adaptor, latență, procese dominante și evenimentele apărute în același interval.';$monitorControls=New-Object Windows.Controls.WrapPanel;$monitorDuration=New-Object Windows.Controls.ComboBox;$monitorDuration.Width=125;foreach($item in @('1 min','5 min','15 min','60 min','240 min','480 min')){$monitorDuration.Items.Add($item)|Out-Null};$monitorDuration.SelectedIndex=2;$monitorInterval=New-Object Windows.Controls.ComboBox;$monitorInterval.Width=110;foreach($item in @('2 sec','5 sec','10 sec','30 sec','60 sec')){$monitorInterval.Items.Add($item)|Out-Null};$monitorInterval.SelectedIndex=1;$monitorTargets=New-Object Windows.Controls.TextBox;$monitorTargets.Width=260;$monitorTargets.Text='1.1.1.1, 8.8.8.8';$monitorTargets.ToolTip='Ținte separate prin virgulă';$monitorRun=& $newButton '▶ Pornește monitorizarea' 'Field:LongMonitor' '#2563EB' '#FFFFFF';foreach($control in @($monitorDuration,$monitorInterval,$monitorTargets,$monitorRun)){$monitorControls.Children.Add($control)|Out-Null};$monitorStatus=New-Object Windows.Controls.TextBlock;$monitorStatus.Text='Monitorizarea nu a fost pornită.';$monitorStatus.TextWrapping='Wrap';$monitorStatus.Margin='0,8,0,0';$monitorCard.Stack.Children.Add($monitorControls)|Out-Null;$monitorCard.Stack.Children.Add($monitorStatus)|Out-Null;$monitorPage.Stack.Children.Add($monitorCard.Card)|Out-Null;$monitorGrid=New-Object Windows.Controls.DataGrid;$monitorGrid.AutoGenerateColumns=$true;$monitorGrid.IsReadOnly=$true;$monitorGrid.MinHeight=300;$monitorPage.Stack.Children.Add($monitorGrid)|Out-Null

    $systemPage=& $newPage 'Power & Identity';$powerCard=& $newCard 'Power, baterie și sleep' 'Audit read-only al planului, bateriei, sleep states, wake requests/timers. Rapoartele native se generează numai când apeși butonul.';$powerButtons=New-Object Windows.Controls.WrapPanel;foreach($spec in @(@('Audit Power','Field:PowerAudit'),@('Battery report','Field:PowerReport:Battery'),@('Energy report • FULL','Field:PowerReport:Energy'),@('SleepStudy • FULL','Field:PowerReport:SleepStudy'),@('System sleep • FULL','Field:PowerReport:SystemSleep'))){$powerButtons.Children.Add((& $newButton $spec[0] $spec[1]))|Out-Null};$powerCard.Stack.Children.Add($powerButtons)|Out-Null;$systemPage.Stack.Children.Add($powerCard.Card)|Out-Null
    $identityCard=& $newCard 'Domain / Entra / GPO / timp' 'Verifică join state, dsregcmd, secure channel, DC locator, DNS SRV, gpresult și Windows Time. Remedierile sunt separate și confirmate.';$identityButtons=New-Object Windows.Controls.WrapPanel;foreach($spec in @(@('Audit Identity','Field:IdentityAudit'),@('Resincronizează timpul • FULL','FieldFix:Identity:ResyncTime'),@('Actualizează GPO • FULL','FieldFix:Identity:RefreshPolicy'),@('Repară secure channel • FULL','FieldFix:Identity:RepairSecureChannel'))){$identityButtons.Children.Add((& $newButton $spec[0] $spec[1]))|Out-Null};$identityCard.Stack.Children.Add($identityButtons)|Out-Null;$systemPage.Stack.Children.Add($identityCard.Card)|Out-Null

    $capturePage=& $newPage 'Capturi & crash';$captureCard=& $newCard 'Capturi explicite pentru probleme intermitente' 'Procmon salvează PML/CSV; ProcDump așteaptă un hang/excepție/prag; WPR salvează ETL. Fișierele pot conține date sensibile și sunt create numai după confirmare.';$captureControls=New-Object Windows.Controls.WrapPanel;$procmonDuration=New-Object Windows.Controls.ComboBox;$procmonDuration.Width=105;foreach($item in @('10 sec','30 sec','60 sec','120 sec','300 sec')){$procmonDuration.Items.Add($item)|Out-Null};$procmonDuration.SelectedIndex=1;$procmonRun=& $newButton 'Procmon • FULL' 'Field:Procmon';$processName=New-Object Windows.Controls.TextBox;$processName.Width=150;$processName.Text='explorer.exe';$dumpTrigger=New-Object Windows.Controls.ComboBox;$dumpTrigger.Width=105;foreach($item in @('Hang','Exception','Cpu','Memory')){$dumpTrigger.Items.Add($item)|Out-Null};$dumpTrigger.SelectedIndex=0;$dumpThreshold=New-Object Windows.Controls.TextBox;$dumpThreshold.Width=75;$dumpThreshold.Text='80';$dumpRun=& $newButton 'ProcDump • FULL' 'Field:ProcDump';foreach($control in @($procmonDuration,$procmonRun,$processName,$dumpTrigger,$dumpThreshold,$dumpRun)){$captureControls.Children.Add($control)|Out-Null};$captureCard.Stack.Children.Add($captureControls)|Out-Null;$wprControls=New-Object Windows.Controls.WrapPanel;$wprProfile=New-Object Windows.Controls.ComboBox;$wprProfile.Width=145;foreach($item in @('GeneralProfile','CPU','DiskIO','FileIO','Network')){$wprProfile.Items.Add($item)|Out-Null};$wprProfile.SelectedIndex=0;$wprDuration=New-Object Windows.Controls.ComboBox;$wprDuration.Width=105;foreach($item in @('30 sec','60 sec','120 sec','300 sec')){$wprDuration.Items.Add($item)|Out-Null};$wprDuration.SelectedIndex=1;$wprRun=& $newButton 'WPR / ETW • FULL' 'Field:Wpr';foreach($control in @($wprProfile,$wprDuration,$wprRun)){$wprControls.Children.Add($control)|Out-Null};$captureCard.Stack.Children.Add($wprControls)|Out-Null;$capturePage.Stack.Children.Add($captureCard.Card)|Out-Null

    $securityPage=& $newPage 'Expunere & imprimare';$exposureCard=& $newCard 'Aplicații posibil expuse în CISA KEV' 'Compară orientativ numele aplicațiilor instalate cu catalogul oficial Known Exploited Vulnerabilities. Potrivirile nu confirmă automat versiunea vulnerabilă.';$exposureRun=& $newButton 'Verifică expunerea KEV' 'Field:Exposure';$exposureCard.Stack.Children.Add($exposureRun)|Out-Null;$securityPage.Stack.Children.Add($exposureCard.Card)|Out-Null;$printCard=& $newCard 'Remediere imprimare • FULL' 'Restart controlat al Spooler sau golirea fișierelor locale blocate din coadă, numai după confirmare.';$printButtons=New-Object Windows.Controls.WrapPanel;foreach($spec in @(@('Restartează Spooler','FieldFix:Print:RestartSpooler'),@('Golește coada locală','FieldFix:Print:ClearQueue'))){$printButtons.Children.Add((& $newButton $spec[0] $spec[1]))|Out-Null};$printCard.Stack.Children.Add($printButtons)|Out-Null;$securityPage.Stack.Children.Add($printCard.Card)|Out-Null

    $root.Children.Add($pages)|Out-Null;$tab.Content=$root;(C 'MainTabs').Items.Add($tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Pages=$pages;MonitorDuration=$monitorDuration;MonitorInterval=$monitorInterval;MonitorTargets=$monitorTargets;MonitorStatus=$monitorStatus;MonitorGrid=$monitorGrid;ProcmonDuration=$procmonDuration;ProcessName=$processName;DumpTrigger=$dumpTrigger;DumpThreshold=$dumpThreshold;WprProfile=$wprProfile;WprDuration=$wprDuration}
}


function New-PCMHardeningTab {
    $tab=New-Object Windows.Controls.TabItem;$tab.Header='Integritate';$root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
    $header=New-Object Windows.Controls.Border;$header.Background=Brush '#172554';$header.CornerRadius=10;$header.Padding=16;$header.Margin='0,0,0,12';$stack=New-Object Windows.Controls.StackPanel;$status=New-Object Windows.Controls.TextBlock;$status.Text='Se verifică integritatea...';$status.Foreground=Brush '#FFFFFF';$status.FontSize=18;$status.FontWeight='Bold';$hint=New-Object Windows.Controls.TextBlock;$hint.Text='Manifest aplicație, semnături PowerShell, hash-uri ale executabilelor, update-uri și reparare controlată.';$hint.Foreground=Brush '#BFDBFE';$hint.Margin='0,5,0,10';$buttons=New-Object Windows.Controls.WrapPanel;$refresh=New-Object Windows.Controls.Button;$refresh.Content='Reverifică local';$baseline=New-Object Windows.Controls.Button;$baseline.Content='Actualizează baseline hash';$updates=New-Object Windows.Controls.Button;$updates.Content='Caută versiuni noi';$repair=New-Object Windows.Controls.Button;$repair.Content='Repară utilitarul selectat';foreach($button in @($refresh,$baseline,$updates,$repair)){$buttons.Children.Add($button)|Out-Null};$stack.Children.Add($status)|Out-Null;$stack.Children.Add($hint)|Out-Null;$stack.Children.Add($buttons)|Out-Null;$header.Child=$stack;$root.Children.Add($header)|Out-Null
    $grid=New-Object Windows.Controls.DataGrid;$grid.AutoGenerateColumns=$false;$grid.IsReadOnly=$true;[Windows.Controls.Grid]::SetRow($grid,1);foreach($info in @(@('Utilitar','Utilitar','180'),@('Stare','Stare','120'),@('Versiune','Versiune','100'),@('Executabil','Executabil','*'),@('SHA-256 actual','SHA256Actual','270'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$grid.Columns.Add($column)|Out-Null};$root.Children.Add($grid)|Out-Null;$tab.Content=$root;(C 'MainTabs').Items.Add($tab)|Out-Null
    return [pscustomobject]@{Tab=$tab;Status=$status;Grid=$grid;RefreshButton=$refresh;BaselineButton=$baseline;UpdatesButton=$updates;RepairButton=$repair}
}


function Get-PCMStartupAuditDefinitions {
    param([ValidateSet('','PC','Network')][string]$Module='')
    $all=@(
        [pscustomobject]@{Module='PC';Mode='Rapid';NetworkProfile='';Nume='Audit PC rapid';Estimare='15–35 secunde';Accent='#087FCA';Recomandat=$true;Descriere='Verificarea practică pentru începutul unei intervenții: sistem, resurse, spațiu, discuri, Defender, Firewall și restart în așteptare.';Acoperire='Sistem • CPU/RAM • stocare • securitate de bază • conectivitatea stației';Observație='Problemele locale de rețea ale PC-ului apar în raport, dar nu se scanează infrastructura.'},
        [pscustomobject]@{Module='PC';Mode='Complet';NetworkProfile='';Nume='Audit PC complet';Estimare='1–3 minute';Accent='#0B684F';Recomandat=$false;Descriere='Audit extins pentru mentenanță lunară, VSS/backup, stabilitate, drivere, securitate, Windows Update și aplicații.';Acoperire='Toate familiile PC • raport și scor complet • comparație cu istoricul';Observație='Folosește-l pentru raportul final complet al stației.'},
        [pscustomobject]@{Module='PC';Mode='Apps';NetworkProfile='';Nume='Aplicații și actualizări';Estimare='10–60 secunde';Accent='#7A4A05';Recomandat=$false;Descriere='Colectează aplicațiile instalate și verifică read-only versiunile noi prin WinGet.';Acoperire='Software instalat • WinGet • versiuni disponibile';Observație='În modul offline, lista WinGet este omisă intenționat.'},
        [pscustomobject]@{Module='PC';Mode='Hardware';NetworkProfile='';Nume='Hardware și sănătate';Estimare='10–30 secunde';Accent='#086B88';Recomandat=$false;Descriere='Concentrează verificarea pe CPU, RAM, volume, discuri fizice și baterie, fără benchmark sau stress test.';Acoperire='CPU • RAM • stocare • stare disc • baterie';Observație='SMART aprofundat și temperaturile rămân în Diagnostice.'},
        [pscustomobject]@{Module='PC';Mode='Security';NetworkProfile='';Nume='Securitate și stabilitate';Estimare='15–45 secunde';Accent='#7A1C28';Recomandat=$false;Descriere='Verifică Defender, Firewall, BitLocker, UAC, SMBv1 și restartul în așteptare.';Acoperire='Defender • Firewall • criptare • UAC • protocoale vechi';Observație='Este read-only; nu schimbă politicile și nu pornește scanări antivirus.'}

    )
    if($Module){return @($all|Where-Object Module -eq $Module)}
    return $all
}

function Show-PCMStartupAuditDialog {
    param([ValidateSet('','PC','Network')][string]$InitialModule='')
    $dark=[bool]$script:DarkTheme;$surface=if($dark){'#07111F'}else{'#EAF1F7'};$card=if($dark){'#0B1728'}else{'#F8FBFE'};$text=if($dark){'#EAF8FF'}else{'#07162D'};$muted=if($dark){'#91B8CE'}else{'#52708B'};$line=if($dark){'#1F4E70'}else{'#AFC9DB'}
    $allDefinitions=@(Get-PCMStartupAuditDefinitions);$startupModule='PC';$definitions=@($allDefinitions|Where-Object Module -eq $startupModule);$startupState=[pscustomobject]@{Module=$startupModule;Definitions=$definitions}
    $dialog=New-Object Windows.Window;Set-PCMDialogControls $dialog;$dialog.Title='Corevia PC Toolkit • Selectare audit';$dialog.Owner=$script:Window;$dialog.Width=940;$dialog.Height=650;$dialog.MinWidth=520;$dialog.MinHeight=350;$dialog.WindowStartupLocation='CenterOwner';$dialog.ResizeMode='CanResize';$dialog.ShowInTaskbar=$false;$dialog.Background=Brush $surface;$dialog.Foreground=Brush $text;$dialog.Tag=$null
    $root=New-Object Windows.Controls.Grid;$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='68'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}))
    $header=New-Object Windows.Controls.Border;$header.Background=$script:Window.FindResource('HeaderGradient');$header.BorderBrush=Brush '#13B9F1';$header.BorderThickness='0,0,0,2';$header.Padding='24,0';$headStack=New-Object Windows.Controls.StackPanel;$headStack.VerticalAlignment='Center';$title=New-Object Windows.Controls.TextBlock;$title.Text='Ce vrei să verifici?';$title.Foreground=Brush '#FFFFFF';$title.FontFamily='Bahnschrift, Segoe UI';$title.FontSize=23;$title.FontWeight='Bold';$subtitle=New-Object Windows.Controls.TextBlock;$subtitle.Text='Poți deschide aplicația și fără să rulezi un audit.';$subtitle.Foreground=Brush '#A9E7FF';$subtitle.FontFamily='Cascadia Mono, Consolas';$subtitle.FontSize=11;$subtitle.Margin='0,5,0,0';$headStack.Children.Add($title)|Out-Null;$headStack.Children.Add($subtitle)|Out-Null;$header.Child=$headStack;$root.Children.Add($header)|Out-Null
    $body=New-Object Windows.Controls.Grid;$body.Margin=12;$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='2*'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='16'}));$body.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='3*'}));[Windows.Controls.Grid]::SetRow($body,1)
    $listCard=New-Object Windows.Controls.Border;$listCard.Background=Brush $card;$listCard.BorderBrush=Brush $line;$listCard.BorderThickness=1;$listCard.CornerRadius=4;$listCard.Padding=12;$listLayout=New-Object Windows.Controls.Grid;$listLayout.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$listLayout.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$listLayout.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$listLayout.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$typeLabel=New-Object Windows.Controls.TextBlock;$typeLabel.Text='PROFIL DE AUDIT';$typeLabel.FontFamily='Cascadia Mono, Consolas';$typeLabel.FontSize=10;$typeLabel.FontWeight='Bold';$typeLabel.Foreground=Brush $muted;$typeLabel.Margin='4,0,0,7';[Windows.Controls.Grid]::SetRow($typeLabel,2);$listLayout.Children.Add($typeLabel)|Out-Null;$list=New-Object Windows.Controls.ListBox;$list.ItemsSource=$definitions;$list.DisplayMemberPath='Nume';$list.SelectedIndex=0;$list.BorderThickness=0;$list.Background=Brush $card;$list.Foreground=Brush $text;$list.FontSize=14;$list.Padding=3;$list.Add_SelectionChanged({param($source,$args)if($source.SelectedItem){$source.ScrollIntoView($source.SelectedItem)}});[Windows.Controls.Grid]::SetRow($list,3);$listLayout.Children.Add($list)|Out-Null;$listCard.Child=$listLayout;$body.Children.Add($listCard)|Out-Null
    $detailCard=New-Object Windows.Controls.Border;$detailCard.Background=Brush $card;$detailCard.BorderBrush=Brush '#1689BC';$detailCard.BorderThickness=1;$detailCard.CornerRadius=4;$detailCard.Padding=14;[Windows.Controls.Grid]::SetColumn($detailCard,2)
    $detail=New-Object Windows.Controls.StackPanel;$signal=New-Object Windows.Controls.Border;$signal.Height=4;$signal.Background=Brush '#087FCA';$signal.Margin='0,0,0,17';$detailTitle=New-Object Windows.Controls.TextBlock;$detailTitle.FontSize=24;$detailTitle.FontWeight='Bold';$detailTitle.Foreground=Brush $text;$estimate=New-Object Windows.Controls.TextBlock;$estimate.FontFamily='Cascadia Mono, Consolas';$estimate.FontSize=11;$estimate.Foreground=Brush '#13B9F1';$estimate.Margin='0,6,0,18';$description=New-Object Windows.Controls.TextBlock;$description.TextWrapping='Wrap';$description.FontSize=15;$description.LineHeight=22;$description.Foreground=Brush $text;$description.Margin='0,0,0,18';$coverageLabel=New-Object Windows.Controls.TextBlock;$coverageLabel.Text='ACOPERIRE';$coverageLabel.FontFamily='Cascadia Mono, Consolas';$coverageLabel.FontWeight='Bold';$coverageLabel.FontSize=10;$coverageLabel.Foreground=Brush $muted;$coverage=New-Object Windows.Controls.TextBlock;$coverage.TextWrapping='Wrap';$coverage.Foreground=Brush $text;$coverage.Margin='0,5,0,18';$noteLabel=New-Object Windows.Controls.TextBlock;$noteLabel.Text='LIMITĂ / OBSERVAȚIE';$noteLabel.FontFamily='Cascadia Mono, Consolas';$noteLabel.FontWeight='Bold';$noteLabel.FontSize=10;$noteLabel.Foreground=Brush $muted;$note=New-Object Windows.Controls.TextBlock;$note.TextWrapping='Wrap';$note.Foreground=Brush $muted;$note.Margin='0,5,0,0'
    foreach($control in @($signal,$detailTitle,$estimate,$description,$coverageLabel,$coverage,$noteLabel,$note)){$detail.Children.Add($control)|Out-Null};$detailTitle.TextWrapping='Wrap';$estimate.TextWrapping='Wrap';$detailView=New-Object Windows.Controls.ScrollViewer;$detailView.VerticalScrollBarVisibility='Auto';$detailView.Content=$detail;$detailCard.Child=$detailView;$body.Children.Add($detailCard)|Out-Null;$root.Children.Add($body)|Out-Null
    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $card;$footer.BorderBrush=Brush $line;$footer.BorderThickness='0,1,0,0';[Windows.Controls.Grid]::SetRow($footer,2);$footerGrid=New-Object Windows.Controls.Grid;$footerGrid.Margin='0,10';$footerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$footerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$footerOptions=New-Object Windows.Controls.WrapPanel;$footerOptions.Margin='12,0';$footerOptions.VerticalAlignment='Center';$offline=New-Object Windows.Controls.CheckBox;$offline.Content='MOD OFFLINE';$offline.IsChecked=[bool]$script:OfflineMode;$offline.VerticalAlignment='Center';$offline.Margin='4,0,16,0';$offline.Foreground=Brush $text;$offline.ToolTip='Omite WinGet, Windows Update, descărcările și testele externe';$presetLabel=New-Object Windows.Controls.TextBlock;$presetLabel.Text='Profil:';$presetLabel.VerticalAlignment='Center';$presetLabel.Foreground=Brush $muted;$presetLabel.Margin='0,0,7,0';$presetBox=New-Object Windows.Controls.ComboBox;$presetBox.Width=156;$presetBox.DisplayMemberPath='Nume';$presetBox.Margin='0';foreach($preset in @(Get-PCMInterventionPresets|Where-Object Module -eq 'PC')){$presetBox.Items.Add($preset)|Out-Null};$footerOptions.Children.Add($offline)|Out-Null;$footerOptions.Children.Add($presetLabel)|Out-Null;$footerOptions.Children.Add($presetBox)|Out-Null;$footerGrid.Children.Add($footerOptions)|Out-Null
    $buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.VerticalAlignment='Center';$buttons.Margin='0,0,18,0';[Windows.Controls.Grid]::SetColumn($buttons,1);$none=New-Object Windows.Controls.Button;$none.Content='Intră fără audit';Set-PCMDialogButtonStyle $none 126 '0,0,10,0';$none.Background=Brush $(if($dark){'#16263A'}else{'#FFFFFF'});$none.Foreground=Brush $text;$none.BorderBrush=Brush $line;$run=New-Object Windows.Controls.Button;$run.Content='Pornește auditul';Set-PCMDialogButtonStyle $run 154 '0';$run.Background=Brush '#087FCA';$run.Foreground=Brush '#FFFFFF';$run.BorderBrush=Brush '#13B9F1';$buttons.Children.Add($none)|Out-Null;$buttons.Children.Add($run)|Out-Null;$footerGrid.Children.Add($buttons)|Out-Null;$footer.Child=$footerGrid;$root.Children.Add($footer)|Out-Null
    $updateDetail={param($sender,$eventArgs)$selected=$list.SelectedItem;if(-not $selected){return};$detailTitle.Text=$selected.Nume;$estimate.Text="ESTIMARE // $($selected.Estimare)$(if($selected.Recomandat){' // RECOMANDAT'}else{''})";$description.Text=$selected.Descriere;$coverage.Text=$selected.Acoperire;$note.Text=$selected.Observație;$signal.Background=[Windows.Media.SolidColorBrush]::new([Windows.Media.ColorConverter]::ConvertFromString([string]$selected.Accent))}.GetNewClosure()
    $setDomain={param([string]$module)$startupState.Module=$module;$startupState.Definitions=@($allDefinitions|Where-Object Module -eq $module);$list.ItemsSource=$startupState.Definitions;$list.SelectedIndex=0;& $updateDetail $null $null}.GetNewClosure()
    $list.Add_SelectionChanged($updateDetail);& $updateDetail $null $null
    & $setDomain 'PC'
    $presetBox.Add_SelectionChanged({$preset=$presetBox.SelectedItem;if($preset){$offline.IsChecked=[bool]$preset.Offline;& $setDomain ([string]$preset.Module);for($i=0;$i -lt $list.Items.Count;$i++){if([string]$list.Items[$i].Mode -eq [string]$preset.AuditMode -and ((-not $preset.PSObject.Properties['NetworkProfile']) -or -not $preset.NetworkProfile -or [string]$list.Items[$i].NetworkProfile -eq [string]$preset.NetworkProfile)){$list.SelectedIndex=$i;break}}}}.GetNewClosure())
    $none.Add_Click({$dialog.Tag=[pscustomobject]@{Module=[string]$startupState.Module;Mode='None';NetworkProfile='';Offline=[bool]$offline.IsChecked;Preset=$presetBox.SelectedItem};$dialog.Close()}.GetNewClosure())
    $run.Add_Click({$selected=$list.SelectedItem;if($selected){$dialog.Tag=[pscustomobject]@{Module=[string]$selected.Module;Mode=[string]$selected.Mode;NetworkProfile=[string]$selected.NetworkProfile;Offline=[bool]$offline.IsChecked;Preset=$presetBox.SelectedItem};$dialog.Close()}}.GetNewClosure())
    $dialog.Add_Closing({param($sender,$eventArgs)if($null -eq $dialog.Tag){$dialog.Tag=[pscustomobject]@{Module=[string]$startupState.Module;Mode='None';NetworkProfile='';Offline=[bool]$offline.IsChecked}}}.GetNewClosure())
    $dialog.Content=$root;$dialog.Add_ContentRendered({$list.Focus()}.GetNewClosure());Set-PCMWindowBounds $dialog -Dialog -Picker;$dialog.ShowDialog()|Out-Null
    return $dialog.Tag
}

function Add-PCMSessionEventLog {
    param([string]$Type,[string]$Title,[string]$Details='',[string]$Status='Informare',[string]$Source='Corevia PC Toolkit')
    if(-not $script:SessionEvents){$script:SessionEvents=New-Object 'System.Collections.Generic.List[object]'}
    $script:SessionEvents.Add((New-PCMSessionEvent -Type $Type -Title $Title -Details $Details -Status $Status -Source $Source))|Out-Null
}

function Update-PCMNextActionView {
    param($Report)
    if(-not $script:NextActionUi){return}
    $action=if($Report -and $Report.PSObject.Properties['NextBestAction']){$Report.NextBestAction}else{$null}
    $script:NextActionUi.Action=$action
    if(-not $action){$script:NextActionUi.Label.Text='PRIMII PAȘI';$script:NextActionUi.Title.Text='Începe cu un audit rapid pentru a vedea ce necesită atenție.';$script:NextActionUi.Reason.Text='Pentru o comandă anume, apasă Ctrl + K și scrie numele ei.';$script:NextActionUi.Button.IsEnabled=$false;return}
    $script:NextActionUi.Label.Text="URMĂTOAREA ACȚIUNE // $(([string]$action.Prioritate).ToUpperInvariant())"
    $script:NextActionUi.Title.Text=[string]$action.Titlu;$script:NextActionUi.Reason.Text=[string]$action.Motivație;$script:NextActionUi.Button.IsEnabled=([string]$action.CommandType -ne 'None')
    $script:NextActionUi.Signal.Background=Brush $(switch([string]$action.Prioritate){'Critic'{'#E44757'}'Avertizare'{'#F59E0B'}default{'#13B9F1'}})
}

function Invoke-PCMNextAction {
    $action=$script:NextActionUi.Action;if(-not $action){return}
    if([string]$action.CommandType -eq 'Action' -and $action.ActionId){Start-PCMAction ([string]$action.ActionId);return}
    $target=[string]$action.Target;if($target){$tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq $target}|Select-Object -First 1;if($tab){(C 'MainTabs').SelectedItem=$tab;Ensure-PCMPageData $target}}
}

function Show-PCMSettingsDialog {
    $dark=[bool]$script:DarkTheme;$surface=if($dark){'#07111F'}else{'#EAF1F7'};$card=if($dark){'#0B1728'}else{'#FFFFFF'};$text=if($dark){'#EAF8FF'}else{'#07162D'};$muted=if($dark){'#91B8CE'}else{'#52708B'}
    $dialog=New-Object Windows.Window;Set-PCMDialogControls $dialog;$dialog.Title='Corevia PC Toolkit • Configurare operator';$dialog.Owner=$script:Window;$dialog.Width=720;$dialog.Height=620;$dialog.WindowStartupLocation='CenterOwner';$dialog.ResizeMode='NoResize';$dialog.Background=Brush $surface;$dialog.Foreground=Brush $text
    $root=New-Object Windows.Controls.Grid;$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='84'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='74'}))
    $header=New-Object Windows.Controls.Border;$header.Background=$script:Window.FindResource('HeaderGradient');$header.Padding='22,0';$head=New-Object Windows.Controls.StackPanel;$head.VerticalAlignment='Center';$title=New-Object Windows.Controls.TextBlock;$title.Text='CONFIGURARE OPERATOR // V2';$title.Foreground=Brush '#FFFFFF';$title.FontSize=22;$title.FontWeight='Bold';$sub=New-Object Windows.Controls.TextBlock;$sub.Text='Preferințele sunt păstrate pe SSD. Rapoartele nu sunt salvate automat.';$sub.Foreground=Brush '#A9E7FF';$sub.Margin='0,4,0,0';$head.Children.Add($title)|Out-Null;$head.Children.Add($sub)|Out-Null;$header.Child=$head;$root.Children.Add($header)|Out-Null
    $body=New-Object Windows.Controls.Border;$body.Background=Brush $card;$body.Margin=18;$body.Padding=20;$body.CornerRadius=4;[Windows.Controls.Grid]::SetRow($body,1);$form=New-Object Windows.Controls.StackPanel
    $label={param($value)$block=New-Object Windows.Controls.TextBlock;$block.Text=$value;$block.FontWeight='Bold';$block.Foreground=Brush $muted;$block.Margin='0,4,0,2';$form.Children.Add($block)|Out-Null}
    & $label 'Companie / identitate afișată';$company=New-Object Windows.Controls.TextBox;$company.Text=[string]$script:Settings.CompanyName;$form.Children.Add($company)|Out-Null
    & $label 'Tehnician (opțional)';$operator=New-Object Windows.Controls.TextBox;$operator.Text=[string]$script:Settings.OperatorName;$form.Children.Add($operator)|Out-Null
    & $label 'Audit implicit';$audit=New-Object Windows.Controls.ComboBox;foreach($mode in @('Rapid','Complet','Apps','Hardware','Security','None')){$audit.Items.Add($mode)|Out-Null};$audit.SelectedItem=[string]$script:Settings.DefaultAudit;$form.Children.Add($audit)|Out-Null
    $startup=New-Object Windows.Controls.CheckBox;$startup.Content='Afișează selectorul de audit la pornire';$startup.IsChecked=[bool]$script:Settings.ShowStartupAudit;$startup.Margin='0,10,0,6';$rememberOffline=New-Object Windows.Controls.CheckBox;$rememberOffline.Content='Memorează modul offline';$rememberOffline.IsChecked=[bool]$script:Settings.RememberOfflineMode;$rememberOffline.Margin='0,4';$watchdog=New-Object Windows.Controls.CheckBox;$watchdog.Content='Watchdog pentru operații read-only blocate';$watchdog.IsChecked=[bool]$script:Settings.EnableReadOnlyWatchdog;$watchdog.Margin='0,4';foreach($control in @($startup,$rememberOffline,$watchdog)){$control.Foreground=Brush $text;$form.Children.Add($control)|Out-Null}
    $appearanceLink=[Windows.Controls.Button]::new()
    $appearanceLink.Name='EditAppearance'
    $appearanceLink.Content=if([Corevia.Look]::Romanian){'Aspect  /  temă, text, meniu, animații…'}else{'Appearance  /  theme, text, menu, motion…'}
    $appearanceLink.Margin='0,10,0,8'
    $appearanceLink.Add_Click({param($source,$evt)
        $owner=[Windows.Window]::GetWindow($source)
        if([Corevia.Skin]::Edit($owner)){Set-WorkspaceLook;[Corevia.Skin]::StyleChild($owner)}
    })
    $null=$form.Children.Add($appearanceLink)
    $extra=@{}
    foreach($item in @(@('StartDashboard',$(if([Corevia.Look]::Romanian){'Deschide dashboardul la pornire în locul auditului'}else{'Start on the dashboard instead of the startup audit'})),@('LiveMetrics','Afișează graficele live în Rezumat'))){
        $check=[Windows.Controls.CheckBox]::new();$check.Margin='0,5';$check.Foreground=Brush $text
        $check.Content=$item[1];$check.IsChecked=[bool]$script:Settings.($item[0])
        $extra[$item[0]]=$check;$null=$form.Children.Add($check)
    }
    $draft=@{Value=$script:Settings.PSObject.Copy()}
    $settingsRoot=$script:ToolRoot
    $sessionText=New-Object Windows.Controls.TextBlock;$sessionText.Text="Sesiuni distincte exportate: $($script:Settings.CompletedFieldSessions) / 30 recomandate pentru validarea în teren.`nRădăcină curentă: $script:ToolRoot";$sessionText.TextWrapping='Wrap';$sessionText.Foreground=Brush $muted;$sessionText.Margin='0,14,0,0';$form.Children.Add($sessionText)|Out-Null;$scroll=[Windows.Controls.ScrollViewer]::new();$scroll.VerticalScrollBarVisibility='Auto';$scroll.Content=$form;$body.Child=$scroll;$root.Children.Add($body)|Out-Null
    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $card;[Windows.Controls.Grid]::SetRow($footer,2);$buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.HorizontalAlignment='Right';$buttons.VerticalAlignment='Center';$buttons.Margin='0,0,18,0';$backup=New-Object Windows.Controls.Button;$backup.Content='Backup configurare';$restore=New-Object Windows.Controls.Button;$restore.Content='Importă configurare';$cancel=New-Object Windows.Controls.Button;$cancel.Content='Anulează';$save=New-Object Windows.Controls.Button;$save.Content='Salvează';$save.Background=Brush '#087FCA';$save.Foreground=Brush '#FFFFFF';foreach($button in @($backup,$restore,$cancel,$save)){$buttons.Children.Add($button)|Out-Null};$footer.Child=$buttons;$root.Children.Add($footer)|Out-Null
    $backup.Add_Click({$picker=New-Object Microsoft.Win32.SaveFileDialog;$picker.Filter='Configurare Corevia (*.json)|*.json';$picker.FileName="Corevia-Operator-Settings-$(Get-Date -Format 'yyyyMMdd').json";if($picker.ShowDialog()){$null=Export-PCMOperatorSettings -ToolRoot $settingsRoot -Settings $draft.Value -DestinationPath $picker.FileName;Show-PCMOperationNotice 'Backup configurare' "Configurarea a fost salvată în:`r`n$($picker.FileName)" 'Success' -NoSwitch}}.GetNewClosure())
    $restore.Add_Click({$picker=New-Object Microsoft.Win32.OpenFileDialog;$picker.Filter='Configurare Corevia (*.json)|*.json';if($picker.ShowDialog()){try{$draft.Value=Import-PCMOperatorSettingsBackup -ToolRoot $settingsRoot -SourcePath $picker.FileName -PreviewOnly;foreach($key in $extra.Keys){$extra[$key].IsChecked=[bool]$draft.Value.$key};$rememberOffline.IsChecked=$draft.Value.RememberOfflineMode;$watchdog.IsChecked=$draft.Value.EnableReadOnlyWatchdog;$company.Text=[string]$draft.Value.CompanyName;$operator.Text=[string]$draft.Value.OperatorName;$audit.SelectedItem=[string]$draft.Value.DefaultAudit;$startup.IsChecked=[bool]$draft.Value.ShowStartupAudit;Show-PCMOperationNotice 'Configurare importată' 'Setările au fost încărcate. Salvează pentru aplicare.' 'Success' -NoSwitch}catch{Show-PCMOperationNotice 'Import eșuat' $_.Exception.Message 'Error' -NoSwitch}}}.GetNewClosure())
    $cancel.Add_Click({$dialog.Close()}.GetNewClosure())
    $save.Add_Click({if ([string]::IsNullOrWhiteSpace($company.Text)){Show-PCMOperationNotice 'Configurare incompletă' 'Completează identitatea companiei.' 'Warning' -NoSwitch;return};$draft.Value.CompanyName=$company.Text.Trim();$draft.Value.OperatorName=$operator.Text.Trim();$draft.Value.DefaultAudit=[string]$audit.SelectedItem;$draft.Value.ShowStartupAudit=[bool]$startup.IsChecked;$draft.Value.RememberOfflineMode=[bool]$rememberOffline.IsChecked;$draft.Value.EnableReadOnlyWatchdog=[bool]$watchdog.IsChecked;foreach($key in $extra.Keys){$draft.Value.$key=[bool]$extra[$key].IsChecked};$dialog.Tag=$draft.Value;$dialog.Close()}.GetNewClosure())
    $dialog.Content=$root;Set-PCMWindowBounds $dialog -Dialog;$dialog.ShowDialog()|Out-Null
    if($dialog.Tag){
        $draft=$dialog.Tag
        $draft.DarkTheme=[bool]$script:DarkTheme;$draft.OfflineMode=[bool]$script:OfflineMode;$draft.LastModule=[string]$script:ActiveModule;$null=Save-PCMOperatorSettings -ToolRoot $script:ToolRoot -Settings $draft;
        $script:Settings=$draft
        $script:OperatorIdentity=Get-PCMOperatorIdentity $script:Settings;$env:COREVIA_COMPANY=$script:OperatorIdentity.CompanyName;$env:COREVIA_OPERATOR=$script:OperatorIdentity.OperatorName;$env:COREVIA_EXECUTION_IDENTITY=$script:OperatorIdentity.DisplayName;$script:Window.Title="$($script:OperatorIdentity.DisplayName) • Corevia PC Toolkit $($script:Edition.ToUpperInvariant()) v$script:ToolVersion";Add-PCMSessionEventLog 'Configurare' 'Identitatea operatorului a fost actualizată' $script:OperatorIdentity.DisplayName 'OK';
        Update-PCMPreferences
        Update-PCMTrustLabel
        Show-PCMToast 'Setări salvate.' Success
    }
}

function Show-PCMReleaseReadiness {
    if($script:PanelJobs.ContainsKey('Integrity')){Show-PCMToast 'Verificarea integrității este în curs.';return}
    $contracts=@(Test-PCMUtilityLaunchContracts -ToolRoot $script:ToolRoot);$script:ReleaseReadiness=Get-PCMReleaseReadiness -ToolRoot $script:ToolRoot -Version $script:ToolVersion -Settings $script:Settings -IntegrityStatus $script:IntegrityStatus -SignatureStatus $script:SignatureStatus -StartupMs $script:InitialUiReadyMs -UtilityContracts $contracts
    $details=@("COREVIA PC TOOLKIT v$script:ToolVersion","STATUS: $($script:ReleaseReadiness.Status)","IDENTITATE: $($script:OperatorIdentity.DisplayName)",'')+@($script:ReleaseReadiness.Checks|ForEach-Object{"[$($_.Stare)] $($_.Verificare): $($_.Detalii)"})
    Show-PCMOperationNotice 'V2 • Release readiness' ($details -join [Environment]::NewLine) $(if($script:ReleaseReadiness.Blocked){'Error'}elseif($script:ReleaseReadiness.Warnings){'Warning'}else{'Success'}) -NoSwitch
}

function Get-PCMCommandEntries {
    $items=New-Object 'System.Collections.Generic.List[object]'
    $items.Add([pscustomobject]@{Nume='Setări și identitate operator';Categorie='Sistem';Type='Settings';Value='';Module='PC';Descriere=$script:OperatorIdentity.DisplayName})|Out-Null
    $items.Add([pscustomobject]@{Nume='Verifică pregătirea versiunii';Categorie='Sistem';Type='Release';Value='';Module='PC';Descriere='Integritate, launchere, semnături, portabilitate și sesiuni în teren.'})|Out-Null
    foreach($preset in @(Get-PCMInterventionPresets)){$items.Add([pscustomobject]@{Nume=$preset.Nume;Categorie='Preset';Type='Preset';Value=$preset.Id;Module=$preset.Module;Descriere=$preset.Descriere;Data=$preset})|Out-Null}
    foreach($audit in @(Get-PCMStartupAuditDefinitions)){$items.Add([pscustomobject]@{Nume=$audit.Nume;Categorie='Audit';Type='Audit';Value=$audit.Mode;Module=$audit.Module;Descriere=$audit.Descriere;Data=$audit})|Out-Null}
    $pcPages=@('Rezumat','Intervenție','Triere rapidă','Diagnostic zilnic','Mentenanță ghidată','Constatări','Diagnostice','Diagnostic avansat','Securitate','WinUtil','Licențiere','Acțiuni','Aplicații','Benchmark','Istoric și schimbări','Ghid PC','Autori și licențe');$networkPages=@();$globalPages=@('Centru operații','Utilitare','Rapoarte')
    foreach($tab in @((C 'MainTabs').Items)){$header=[string]$tab.Header;if(-not $header -or $header -eq 'Triere rapidă' -or $header -notin @($pcPages+$networkPages+$globalPages)){continue};$module=if($header -in $networkPages){'Network'}else{'PC'};$items.Add([pscustomobject]@{Nume="Deschide $header";Categorie=if($header -in $globalPages){'Global'}else{'Navigare'};Type='Navigate';Value=$header;Module=$module;Descriere=if($header -in $globalPages){'Pagină PC Toolkit.'}else{"Pagină dedicată modulului $module."}})|Out-Null}
    $items.Add([pscustomobject]@{Nume='Triere rapidă PC';Categorie='Navigare PC';Type='Navigate';Value='Triere rapidă';Module='PC';Descriere='Simptome și remedieri dedicate stației Windows.'})|Out-Null
    foreach($definition in @($script:ActionDefinitions)){$items.Add([pscustomobject]@{Nume=$definition.Title;Categorie='Acțiune';Type='Action';Value=$definition.Id;Module='PC';Descriere="$($definition.Risk) • $($definition.Description)"})|Out-Null}
    foreach($utility in @(Get-PCMUtilityCatalog $script:ToolRoot|Where-Object Category -ne 'Rețea și acces')){$items.Add([pscustomobject]@{Nume="Deschide $($utility.Name)";Categorie='Utilitar';Type='Utility';Value=$utility.Id;Module='PC';Descriere=$utility.Description})|Out-Null}
    return @($items.ToArray()|Where-Object Module -eq 'PC')
}

function Invoke-PCMCommandEntry {
    param($Entry)
    if(-not $Entry){return}
    if($script:Worker -and $Entry.Type -ne 'Navigate'){Show-PCMToast 'Așteaptă finalizarea operației curente sau oprește-o.' Warning;return}
    $key=Get-PCMShortcutKey $Entry
    $script:Settings.RecentCommands=@($key)+@($script:Settings.RecentCommands|Where-Object {$_ -ne $key}|Select-Object -First 7)
    Update-PCMShortcuts
    switch([string]$Entry.Type){
        'Settings'{Show-PCMSettingsDialog}
        'Release'{Show-PCMReleaseReadiness}
        'Navigate'{if([string]$Entry.Categorie -ne 'Global'){Set-PCMModule ([string]$Entry.Module)};$tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq [string]$Entry.Value}|Select-Object -First 1;if($tab){Invoke-PCMNavigateToTab $tab}}
        'Audit'{Start-PCMAudit -AuditMode ([string]$Entry.Value)}
        'Action'{Set-PCMModule 'PC';Start-PCMAction ([string]$Entry.Value)}
        'Preset'{$preset=$Entry.Data;$script:OfflineMode=[bool]$preset.Offline;(C 'ChkOfflineMode').IsChecked=$script:OfflineMode;Set-PCMModule ([string]$preset.Module);if([string]$preset.AuditMode -eq 'None'){$tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq [string]$preset.Destination}|Select-Object -First 1;if($tab){(C 'MainTabs').SelectedItem=$tab;Ensure-PCMPageData ([string]$preset.Destination)}}else{Start-PCMAudit -AuditMode ([string]$preset.AuditMode)}}
        'Utility'{if(-not $script:UtilitiesLoaded){Show-PCMUtilityManager ([string]$Entry.Value);return};$row=@($script:UtilitiesUi.AllItems|Where-Object Id -eq [string]$Entry.Value|Select-Object -First 1)[0];if(-not $row){Show-PCMOperationNotice 'Utilitar' 'Utilitarul nu a fost găsit în catalog.' 'Warning';return};Invoke-PCMUtilityLaunch -Utility $row}
    }
}

function Show-PCMCommandPalette {
    $entries=@(Get-PCMCommandEntries);$dark=[bool]$script:DarkTheme;$surface=if($dark){'#07111F'}else{'#EAF1F7'};$card=if($dark){'#0B1728'}else{'#FFFFFF'};$text=if($dark){'#EAF8FF'}else{'#07162D'};$muted=if($dark){'#91B8CE'}else{'#52708B'}
    $prefs=$script:Settings
    foreach($entry in $entries){$entry|Add-Member -NotePropertyName Shortcut -NotePropertyValue (Get-PCMShortcutKey $entry)}
    $dialog=New-Object Windows.Window;Set-PCMDialogControls $dialog;$dialog.Title='Corevia PC Toolkit • Comenzi rapide';$dialog.Owner=$script:Window;$dialog.Width=880;$dialog.Height=650;$dialog.WindowStartupLocation='CenterOwner';$dialog.Background=Brush $surface;$dialog.Foreground=Brush $text
    $grid=New-Object Windows.Controls.Grid;$grid.Margin=18;$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$grid.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$search=New-Object Windows.Controls.TextBox;$search.FontSize=18;$search.Padding=12;$search.ToolTip='Scrie: audit, stocare, aplicații, setări...';$grid.Children.Add($search)|Out-Null;$list=New-Object Windows.Controls.ListBox;$list.Margin='0,12,0,12';$list.Background=Brush $card;$list.Foreground=Brush $text;[Windows.Controls.Grid]::SetRow($list,1);$grid.Children.Add($list)|Out-Null;$hint=New-Object Windows.Controls.TextBlock;$hint.Text="ENTER / dublu-click pentru executare • ESC pentru închidere • $($entries.Count) comenzi";$hint.Foreground=Brush $muted;[Windows.Controls.Grid]::SetRow($hint,2);$hint.Text='Enter: execută    •    Ctrl+D: fixează / elimină    •    Esc: închide'
    $hint.VerticalAlignment='Center'
    $pin=[Windows.Controls.Button]::new();$pin.Content='★  Favorite';$pin.HorizontalAlignment='Right';$pin.Padding='15,8'
    [Windows.Controls.Grid]::SetRow($pin,2);$null=$grid.Children.Add($pin);$null=$grid.Children.Add($hint)
    $refresh={param($sender,$eventArgs)$term=[Management.Automation.WildcardPattern]::Escape($search.Text.Trim());$filtered=if($term){@($entries|Where-Object{"$($_.Nume) $($_.Categorie) $($_.Descriere)" -like "*$term*"})}else{$entries};$list.Items.Clear();$ordered=@($filtered|Sort-Object @{Expression={if($_.Shortcut -in $prefs.FavoriteCommands){-1}elseif($_.Shortcut -in $prefs.RecentCommands){[array]::IndexOf($prefs.RecentCommands,$_.Shortcut)}else{100}}},Nume);foreach($entry in $ordered){$item=New-Object Windows.Controls.ListBoxItem;$mark=if($entry.Shortcut -in $prefs.FavoriteCommands){'★  '}elseif($entry.Shortcut -in $prefs.RecentCommands){'Recent   '}else{''};$item.Content="$mark[$($entry.Categorie)]  $($entry.Nume)`n$($entry.Descriere)";$item.DataContext=$entry;$item.Padding=9;$list.Items.Add($item)|Out-Null};if($list.Items.Count){$list.SelectedIndex=0}}.GetNewClosure();$run={if($list.SelectedItem){$dialog.Tag=$list.SelectedItem.DataContext;$dialog.Close()}}.GetNewClosure()
    $toggle={
        if(!$list.SelectedItem){return}
        $key=$list.SelectedItem.DataContext.Shortcut
        if($key -in $prefs.FavoriteCommands){$prefs.FavoriteCommands=@($prefs.FavoriteCommands|Where-Object {$_ -ne $key})}
        else{$prefs.FavoriteCommands=@($key)+@($prefs.FavoriteCommands)}
        & $refresh $null $null
        foreach($item in $list.Items){if($item.DataContext.Shortcut -eq $key){$list.SelectedItem=$item;$list.ScrollIntoView($item);break}}
    }.GetNewClosure()
    $pin.Add_Click($toggle)
    $dialog.Add_PreviewKeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq 'D' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control'){& $toggle;$eventArgs.Handled=$true}}.GetNewClosure())
    $search.Add_TextChanged($refresh);$search.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Down){$list.Focus();$eventArgs.Handled=$true}elseif($eventArgs.Key -eq [Windows.Input.Key]::Enter){& $run;$eventArgs.Handled=$true}elseif($eventArgs.Key -eq [Windows.Input.Key]::Escape){$dialog.Close()}}.GetNewClosure());$list.Add_MouseDoubleClick({& $run}.GetNewClosure());$list.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Enter){& $run;$eventArgs.Handled=$true}elseif($eventArgs.Key -eq [Windows.Input.Key]::Escape){$dialog.Close()}}.GetNewClosure());& $refresh $null $null;$dialog.Content=$grid;$dialog.Add_ContentRendered({$search.Focus()}.GetNewClosure());Set-PCMWindowBounds $dialog -Dialog;$dialog.ShowDialog()|Out-Null
    Update-PCMShortcuts
    if($dialog.Tag){Invoke-PCMCommandEntry $dialog.Tag}
}


function Update-PCMFindingButtons {
    param([bool]$Busy)
    $finding=(C 'DgFindings').SelectedItem
    $hasFinding=$null -ne $finding;$actionId=if($hasFinding){[string]$finding.ActionId}else{''};$hasAction=[bool]($actionId -and $script:ActionMap[$actionId])
    if($script:BtnFindingDetails){$script:BtnFindingDetails.IsEnabled=$hasFinding}
    if($script:BtnFindingAction){$script:BtnFindingAction.IsEnabled=(-not $Busy -and $hasAction);$script:BtnFindingAction.ToolTip=if(-not $hasFinding){'Selectează o constatare.'}elseif(-not $actionId){'Constatarea necesită investigare manuală.'}elseif(-not $hasAction){'Acțiunea nu este disponibilă în această ediție.'}elseif($Busy){'Așteaptă încheierea operației curente.'}else{'Deschide acțiunea asociată; confirmarea de risc rămâne obligatorie.'}}
}

function Draw-PCMPerformanceChart {
    param([object[]]$Samples)
    $canvas=$script:OperationsUi.Chart;$canvas.Children.Clear();$width=790.0;$height=310.0;$left=45.0;$top=20.0;$plotWidth=720.0;$plotHeight=250.0
    if(@($Samples).Count -lt 2){$note=New-Object Windows.Controls.TextBlock;$note.Text='Graficul apare după o monitorizare cu minimum două eșantioane.';$note.Foreground=Brush '#64748B';[Windows.Controls.Canvas]::SetLeft($note,24);[Windows.Controls.Canvas]::SetTop($note,24);$canvas.Children.Add($note)|Out-Null;return}
    foreach($value in @(0,25,50,75,100)){$y=$top+$plotHeight-(($value/100)*$plotHeight);$line=New-Object Windows.Shapes.Line;$line.X1=$left;$line.X2=$left+$plotWidth;$line.Y1=$y;$line.Y2=$y;$line.Stroke=Brush '#DCE4F0';$line.StrokeThickness=1;$canvas.Children.Add($line)|Out-Null;$label=New-Object Windows.Controls.TextBlock;$label.Text="$value%";$label.FontSize=10;$label.Foreground=Brush '#64748B';[Windows.Controls.Canvas]::SetLeft($label,5);[Windows.Controls.Canvas]::SetTop($label,$y-8);$canvas.Children.Add($label)|Out-Null}
    $series=@(@{Name='CPU';Property='CpuPct';Color='#DC2626'},@{Name='RAM';Property='MemoryCommittedPct';Color='#7C3AED'},@{Name='Disc';Property='DiskActivePct';Color='#0F766E'})
    $index=0;foreach($definition in $series){$poly=New-Object Windows.Shapes.Polyline;$poly.Stroke=Brush $definition.Color;$poly.StrokeThickness=2.5;$points=New-Object Windows.Media.PointCollection;for($i=0;$i -lt $Samples.Count;$i++){$raw=[double]$Samples[$i].PSObject.Properties[$definition.Property].Value;$value=[math]::Max(0,[math]::Min(100,$raw));$x=$left+(($i/[math]::Max(1,$Samples.Count-1))*$plotWidth);$y=$top+$plotHeight-(($value/100)*$plotHeight);$points.Add((New-Object Windows.Point($x,$y)))};$poly.Points=$points;$canvas.Children.Add($poly)|Out-Null;$legend=New-Object Windows.Controls.TextBlock;$legend.Text="● $($definition.Name)";$legend.Foreground=Brush $definition.Color;$legend.FontWeight='Bold';[Windows.Controls.Canvas]::SetLeft($legend,$left+($index*90));[Windows.Controls.Canvas]::SetTop($legend,285);$canvas.Children.Add($legend)|Out-Null;$index++}
}


function Show-PCMOperationNotice {
    param([string]$Title,[string]$Message,[ValidateSet('Info','Success','Warning','Error')][string]$Kind='Info',[switch]$NoSwitch)
    if(($script:Worker -and !$script:CompletingOperation) -or ($NoSwitch -and $Message.Length -lt 240 -and $Kind -ne 'Error') -or ($Kind -in 'Success','Info' -and $Message.Length -lt 145)){
        Show-PCMToast "$Title • $Message" $Kind;return
    }
    $ui=$script:OperationsUi;$ui.Title.Text=$Title;$ui.Status.Text=switch($Kind){'Success'{'Finalizat'}'Warning'{'Necesită atenție'}'Error'{'Eroare'}default{'Informare'}};$ui.Status.Foreground=Brush $(switch($Kind){'Success'{'#86EFAC'}'Warning'{'#FDE68A'}'Error'{'#FCA5A5'}default{'#BFDBFE'}});$ui.Summary.Text=$Message;$ui.Details.Text=$Message;$ui.Progress.IsIndeterminate=$false;$ui.Progress.Value=if($Kind -eq 'Success'){100}else{0};$ui.PostAuditButton.Visibility='Collapsed';if(-not $NoSwitch){(C 'MainTabs').SelectedItem=$ui.Tab}
}


function Show-PCMMainWindowForeground {
    if(-not $script:Window){return}
    try{
        $script:Window.ShowActivated=$true
        if($script:Window.WindowState -eq [Windows.WindowState]::Minimized){$script:Window.WindowState=[Windows.WindowState]::Normal}
        $script:Window.Topmost=$true
        $null=$script:Window.Activate();$null=$script:Window.Focus()
        if($script:ForegroundTimer){$script:ForegroundTimer.Stop()}
        $script:ForegroundTimer=New-Object Windows.Threading.DispatcherTimer
        $script:ForegroundTimer.Interval=[TimeSpan]::FromMilliseconds(260)
        $script:ForegroundTimer.Add_Tick({$script:ForegroundTimer.Stop();try{$script:Window.Topmost=$false;$null=$script:Window.Activate();$null=$script:Window.Focus()}catch{}})
        $script:ForegroundTimer.Start()
    }catch{try{$script:Window.Topmost=$false}catch{}}
}

function Apply-PCMUtilityFilter {
    if(-not $script:UtilitiesUi){return}
    $query=[string]$script:UtilitiesUi.SearchBox.Text
    $selectedCategory=[string]$script:UtilitiesUi.CategoryBox.SelectedItem
    $recommendedOnly=[bool]$script:UtilitiesUi.RecommendedBox.IsChecked
    $items=@($script:UtilitiesUi.AllItems)
    if($query){$items=@($items|Where-Object{"$($_.Nume) $($_.Categorie) $($_.Descriere) $($_.Licență)".IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0})}
    if($selectedCategory -and $selectedCategory -ne 'Toate categoriile'){$items=@($items|Where-Object Categorie -eq $selectedCategory)}
    if($recommendedOnly){$items=@($items|Where-Object Recomandat -eq 'Da')}
    $script:UtilitiesUi.Grid.ItemsSource=$items
}

function Refresh-PCMUtilities {
    param([object[]]$Rows)
    if(-not $script:UtilitiesUi){return}
    $selectedCategory=[string]$script:UtilitiesUi.CategoryBox.SelectedItem
    if(!$PSBoundParameters.ContainsKey('Rows')){Start-PCMPanelJob Utilities;return}
    $all=@($Rows|Where-Object Categorie -ne 'Rețea și acces')
    $script:UtilitiesUi.AllItems=$all
    if($script:BtnGlobalUtilities){$ready=@($all|Where-Object{$_.Stare -in @('Disponibil','Inclus în Windows','Pachet pregătit')}).Count;$script:BtnGlobalUtilities.ToolTip="$ready / $($all.Count) utilitare disponibile sau pregătite local. Deschide trusa portabilă pentru PC."}
    $script:UtilitiesUi.CategoryBox.Items.Clear()
    $script:UtilitiesUi.CategoryBox.Items.Add('Toate categoriile')|Out-Null
    foreach($name in @($all.Categorie|Sort-Object -Unique)){$script:UtilitiesUi.CategoryBox.Items.Add($name)|Out-Null}
    if($selectedCategory -and $script:UtilitiesUi.CategoryBox.Items.Contains($selectedCategory)){$script:UtilitiesUi.CategoryBox.SelectedItem=$selectedCategory}else{$script:UtilitiesUi.CategoryBox.SelectedIndex=0}
    $available=@($all|Where-Object Stare -in @('Disponibil','Inclus în Windows')).Count
    $packages=@($all|Where-Object Stare -eq 'Pachet pregătit').Count
    $portableBytes=($all|Where-Object Portabil -eq 'Da'|Measure-Object DimensiuneBytes -Sum).Sum
    $script:UtilitiesUi.Stats.Text="$available disponibile • $packages pachete pregătite • $([math]::Round($portableBytes/1MB,1)) MB pe SSD"
    $script:UtilitiesLoaded=$true
    Apply-PCMUtilityFilter
    if($script:PendingUtility){
        $id=$script:PendingUtility;$script:PendingUtility=''
        if((C 'MainTabs').SelectedItem -eq $script:UtilitiesUi.Tab){Show-PCMUtilityManager $id}
    }
}

function Show-PCMUtilityManager {
    param([string]$UtilityId='')
    if(-not $script:UtilitiesLoaded){$script:PendingUtility=$UtilityId;Refresh-PCMUtilities}
    (C 'MainTabs').SelectedItem=$script:UtilitiesUi.Tab
    if($UtilityId){$row=($script:UtilitiesUi.Grid.ItemsSource|Where-Object Id -eq $UtilityId|Select-Object -First 1);if($row){$script:UtilitiesUi.Grid.SelectedItem=$row;$script:UtilitiesUi.Grid.ScrollIntoView($row)}}
}

$script:AllActionDefinitions=@(
 [pscustomobject]@{Id='ClearTemporaryFiles';Title='Curățare TEMP sigură';Risk='Portocaliu';Changes=$true;Description='Șterge numai fișiere TEMP mai vechi de 7 zile și omite link-urile/reparse points.'},
 [pscustomobject]@{Id='OptimizeSystemDrive';Title='Optimizare disc sistem';Risk='Portocaliu';Changes=$true;Description='Windows alege metoda potrivită pentru HDD/SSD; poate produce activitate I/O.'},
 [pscustomobject]@{Id='AnalyzeStorage';Title='Analiză pentru optimizare';Risk='Verde';Changes=$false;Description='Verifică spațiul liber, tipul discului, TRIM și programarea optimizării fără a modifica volumul.'},
 [pscustomobject]@{Id='CheckDiskOnline';Title='CHKDSK online';Risk='Verde';Changes=$false;Description='Verifică volumul de sistem cu /scan, fără programarea automată a reparațiilor.'},
 [pscustomobject]@{Id='SfcScan';Title='System File Checker';Risk='Roșu';Changes=$true;Description='Verifică și poate repara fișierele protejate Windows.'},
 [pscustomobject]@{Id='DismScanHealth';Title='DISM ScanHealth';Risk='Verde';Changes=$false;Description='Analizează component store fără a aplica reparații.'},
 [pscustomobject]@{Id='DismRestoreHealth';Title='DISM RestoreHealth';Risk='Roșu';Changes=$true;Description='Repară imaginea Windows și poate utiliza Windows Update/WSUS.'},
 [pscustomobject]@{Id='ComponentCleanup';Title='Curățare componente Windows';Risk='Roșu';Changes=$true;Description='Elimină versiuni înlocuite din component store.'},
 [pscustomobject]@{Id='DefenderQuickScan';Title='Defender - scanare rapidă';Risk='Verde';Changes=$false;Description='Rulează o scanare rapidă și poate crește temporar consumul de resurse.'},
 [pscustomobject]@{Id='DefenderFullScan';Title='Defender - scanare completă';Risk='Portocaliu';Changes=$false;Description='Scanează toate fișierele accesibile; poate dura ore și poate utiliza intens discul și procesorul.'},
 [pscustomobject]@{Id='DefenderOfflineScan';Title='Defender - scanare offline și restart';Risk='Roșu';Changes=$true;Description='Programează scanarea Microsoft Defender Offline și repornește Windows. Nu este inclusă implicit în mentenanța ghidată.'},
 [pscustomobject]@{Id='UpdateDefenderSignatures';Title='Defender - actualizare semnături';Risk='Portocaliu';Changes=$true;Description='Descarcă definiții din sursa configurată de organizație.'},
 [pscustomobject]@{Id='CreateRestorePoint';Title='Creează restore point';Risk='Portocaliu';Changes=$true;Description='Creează un punct de restaurare unde funcția este disponibilă.'},
 [pscustomobject]@{Id='ReviewAppUpdates';Title='Revizuiește update-urile aplicațiilor';Risk='Verde';Changes=$false;Description='Listează read-only actualizările WinGet; nu instalează nimic.'},
 [pscustomobject]@{Id='OpenWindowsUpdate';Title='Deschide Windows Update';Risk='Verde';Changes=$false;Description='Deschide interfața Windows Update; instalarea și restartul rămân manuale.'}
)
$script:LiteAllowedActionIds=@('ClearTemporaryFiles','AnalyzeStorage','ReviewAppUpdates','OpenWindowsUpdate')
$script:ActionDefinitions=if($script:Edition -eq 'Lite'){@($script:AllActionDefinitions|Where-Object Id -in $script:LiteAllowedActionIds)}else{@($script:AllActionDefinitions)}
if($script:Edition -eq 'Lite'){
    $liteCleanup=$script:ActionDefinitions|Where-Object Id -eq 'ClearTemporaryFiles'|Select-Object -First 1
    $liteCleanup.Title='Curățare TEMP utilizator';$liteCleanup.Description='Șterge numai fișierele vechi din TEMP-ul contului curent; Windows\Temp nu este accesat.'
}
$script:ActionMap=@{};foreach($d in $script:ActionDefinitions){$script:ActionMap[$d.Id]=$d}
$script:ActionPresentation=@{
 ClearTemporaryFiles=@{Duration='1–10 min';Rollback='Nu; fișierele TEMP sunt șterse';Command=if($script:Edition -eq 'Lite'){'Motor intern: TEMP utilizator, vechime >7 zile'}else{'Motor intern: TEMP curent + Windows\Temp, vechime >7 zile'}};OptimizeSystemDrive=@{Duration='5–60 min';Rollback='Nu este necesar';Command='defrag %SystemDrive% /O /H /U /V'}
 AnalyzeStorage=@{Duration='<1 min';Rollback='Doar citire';Command='CIM + TRIM + Scheduled Tasks, fără optimizare efectivă'}
 CheckDiskOnline=@{Duration='2–30 min';Rollback='Doar citire';Command='chkdsk %SystemDrive% /scan'};SfcScan=@{Duration='10–60 min';Rollback='Restore point/backup, nu direct';Command='sfc /scannow'}
 DismScanHealth=@{Duration='5–30 min';Rollback='Doar citire';Command='DISM /Online /Cleanup-Image /ScanHealth'};DismRestoreHealth=@{Duration='10–90 min';Rollback='Backup/restore point, nu direct';Command='DISM /Online /Cleanup-Image /RestoreHealth'}
 ComponentCleanup=@{Duration='5–60 min';Rollback='Nu există rollback direct';Command='DISM /Online /Cleanup-Image /StartComponentCleanup'};DefenderQuickScan=@{Duration='2–20 min';Rollback='Doar scanare';Command='Start-MpScan -ScanType QuickScan'}
 DefenderFullScan=@{Duration='20–180 min';Rollback='Doar scanare';Command='Start-MpScan -ScanType FullScan'};DefenderOfflineScan=@{Duration='10–60 min + restart';Rollback='Scanarea poate fi întreruptă după restart';Command='Start-MpWDOScan; repornește Windows'}
 UpdateDefenderSignatures=@{Duration='1–10 min';Rollback='Gestionat de Defender';Command='Update-MpSignature'};CreateRestorePoint=@{Duration='1–5 min';Rollback='Nu este necesar';Command='Checkpoint-Computer -RestorePointType MODIFY_SETTINGS'}
 ReviewAppUpdates=@{Duration='1–5 min';Rollback='Doar citire';Command='winget list --upgrade-available'}
 OpenWindowsUpdate=@{Duration='<1 min';Rollback='Doar deschide interfața';Command='ms-settings:windowsupdate'}
}
foreach($definition in $script:ActionDefinitions){$presentation=$script:ActionPresentation[$definition.Id];$definition|Add-Member -NotePropertyName Duration -NotePropertyValue $presentation.Duration -Force;$definition|Add-Member -NotePropertyName Rollback -NotePropertyValue $presentation.Rollback -Force;$definition|Add-Member -NotePropertyName Command -NotePropertyValue $presentation.Command -Force}

if($script:Edition -eq 'Full'){
 $script:ActionMap['ServerDeepDiagnostics']=[pscustomobject]@{Id='ServerDeepDiagnostics';Title='Diagnostic aprofundat Windows Server';Risk='Portocaliu';Changes=$false;Command='Invoke-BpaModel și dcdiag /q'}
 $script:ActionMap['UpgradeSelectedApp']=[pscustomobject]@{Id='UpgradeSelectedApp';Title='Actualizare aplicație selectată';Risk='Portocaliu';Changes=$true;Command='winget upgrade --id <ID> --exact --disable-interactivity'}
}
function New-PCMActionCards {
 $panel=C 'ActionsPanel'
 foreach($definition in $script:ActionDefinitions){
  $border=New-Object Windows.Controls.Border;$border.Width=330;$border.MinHeight=205;$border.Margin='0,0,12,12';$border.Padding=16;$border.CornerRadius=4;$border.BorderThickness=1;$border.Background=Brush '#FFFFFF';$border.BorderBrush=Brush '#DCE4F0'
  $stack=New-Object Windows.Controls.StackPanel
  $title=New-Object Windows.Controls.TextBlock;$title.Text=$definition.Title;$title.FontSize=16;$title.FontWeight='Bold'
  $badge=New-Object Windows.Controls.TextBlock;$badge.Text=$definition.Risk.ToUpper();$badge.FontSize=10;$badge.FontWeight='Bold';$badge.Margin='0,5,0,7';$badge.Foreground=Brush $(if($definition.Risk -eq 'Roșu'){'#B91C1C'}elseif($definition.Risk -eq 'Portocaliu'){'#B45309'}else{'#15803D'})
  $description=New-Object Windows.Controls.TextBlock;$description.Text=$definition.Description;$description.TextWrapping='Wrap';$description.Foreground=Brush '#64748B';$description.Margin='0,0,0,7'
  $impact=New-Object Windows.Controls.TextBlock;$impact.Text="Durată estimată: $($definition.Duration)`nRollback: $($definition.Rollback)`nComandă: $($definition.Command)";$impact.TextWrapping='Wrap';$impact.Foreground=Brush '#475569';$impact.FontSize=11;$impact.Margin='0,0,0,13'
  $button=New-Object Windows.Controls.Button;$button.Content='Execută / deschide';$button.Tag="Action:$($definition.Id)";$button.HorizontalAlignment='Left';switch($definition.Risk){'Roșu'{$button.Background=Brush '#7A1C28';$button.Foreground=Brush '#FFFFFF';$button.BorderBrush=Brush '#E44757'}'Portocaliu'{$button.Background=Brush '#7A4A05';$button.Foreground=Brush '#FFFFFF';$button.BorderBrush=Brush '#F4B740'}default{$button.Background=Brush '#0B684F';$button.Foreground=Brush '#FFFFFF';$button.BorderBrush=Brush '#35D6BA'}}
  foreach($control in @($title,$badge,$description,$impact,$button)){$null=$stack.Children.Add($control)}
  $border.Child=$stack;$null=$panel.Children.Add($border)
 }
}
New-PCMActionCards


function New-PCMAppUpdatesTab {
 $tab=New-Object Windows.Controls.TabItem;$tab.Header='Aplicații'
 $root=New-Object Windows.Controls.Grid;$root.Margin='4,14,4,4';$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}))
 $header=New-Object Windows.Controls.Border;$header.Background=Brush '#FFFFFF';$header.BorderBrush=Brush '#DCE4F0';$header.BorderThickness=1;$header.CornerRadius=10;$header.Padding=14;$header.Margin='0,0,0,10'
 $headerPanel=New-Object Windows.Controls.StackPanel;$title=New-Object Windows.Controls.TextBlock;$title.Text='Actualizări individuale prin WinGet';$title.FontSize=17;$title.FontWeight='Bold';$note=New-Object Windows.Controls.TextBlock;$note.Text=if($script:Edition -eq 'Lite'){'Ediția LITE afișează lista read-only. Actualizarea aplicațiilor este disponibilă numai în FULL.'}else{'Selectează aplicația și apasă Actualizează. Este necesară o singură confirmare; bifele din pagina Acțiuni nu blochează actualizarea individuală.'};$note.TextWrapping='Wrap';$note.Foreground=Brush '#64748B';$note.Margin='0,5,0,10'
 $buttons=New-Object Windows.Controls.WrapPanel;$buttons.Orientation='Horizontal';$script:BtnRefreshAppUpdates=New-Object Windows.Controls.Button;$script:BtnRefreshAppUpdates.Content='Încarcă lista din ultimul audit';$script:BtnUpgradeSelectedApp=New-Object Windows.Controls.Button;$script:BtnUpgradeSelectedApp.Content='▶ Actualizează aplicația selectată';$script:BtnUpgradeSelectedApp.Background=Brush '#2563EB';$script:BtnUpgradeSelectedApp.Foreground=Brush '#FFFFFF';$script:BtnUpgradeSelectedApp.BorderBrush=Brush '#2563EB';$null=$buttons.Children.Add($script:BtnRefreshAppUpdates);$null=$buttons.Children.Add($script:BtnUpgradeSelectedApp);$null=$headerPanel.Children.Add($title);$null=$headerPanel.Children.Add($note);$null=$headerPanel.Children.Add($buttons);$header.Child=$headerPanel;$null=$root.Children.Add($header)
 $script:DgAppUpdates=New-Object Windows.Controls.DataGrid;$script:DgAppUpdates.Tag='AppUpdateGrid';$script:DgAppUpdates.IsReadOnly=$true;$script:DgAppUpdates.AutoGenerateColumns=$false;$script:DgAppUpdates.SelectionMode='Single';$script:DgAppUpdates.RowStyle=$script:Window.FindResource('AppUpdateRowStyle');[Windows.Controls.Grid]::SetRow($script:DgAppUpdates,1)
 foreach($columnInfo in @(@('Nume','Nume',195),@('ID','Id',185),@('Versiune instalată','VersiuneInstalată',150),@('Versiune disponibilă','VersiuneDisponibilă',160),@('Sursă','Sursă',100))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$columnInfo[0];$column.Binding=New-Object Windows.Data.Binding([string]$columnInfo[1]);$column.Width=$columnInfo[2];$null=$script:DgAppUpdates.Columns.Add($column)}
 $null=$root.Children.Add($script:DgAppUpdates);$tab.Content=$root
 $null=(C 'MainTabs').Items.Insert(6,$tab)
 if($script:Edition -eq 'Lite'){$script:BtnUpgradeSelectedApp.Visibility='Collapsed'}
}
$script:OperationsUi=New-PCMOperationsCenterTab
$script:UtilitiesUi=New-PCMUtilitiesTab
New-PCMAppUpdatesTab
$script:BenchmarkUi=New-PCMBenchmarkTab
$script:WorkflowUi=New-PCMWorkflowTab
$script:AdvancedUi=New-PCMAdvancedDiagnosticsTab
$script:SecurityUi=New-PCMSecurityTab

$script:TriageUi=New-PCMTriageTab
$script:FieldUi=New-PCMFieldDiagnosticsTab

$script:HardeningUi=New-PCMHardeningTab

$script:PCGuideUi=New-PCMGuideTab -Module PC -Header 'Ghid PC'

$script:TriageUi.Profile.Add_SelectionChanged({Update-PCMTriageQuickActions})

$script:UtilitiesUi.Grid.Add_SelectionChanged({
    $row=$script:UtilitiesUi.Grid.SelectedItem;if(-not $row){return}
    $script:UtilitiesUi.Name.Text=$row.Nume
    $script:UtilitiesUi.Description.Text=$row.Descriere
    $dependencyText=if($row.DependențeLipsă){"`nDependențe lipsă: $($row.DependențeLipsă)"}else{''}
    $script:UtilitiesUi.Meta.Text="Stare: $($row.Stare)`nAdministrator: $($row.Administrator) • Portabil: $($row.Portabil) • Spațiu: $($row.Dimensiune)`nLicență: $($row.Licență)$dependencyText"
    $script:UtilitiesUi.StatusText.Text=$row.Stare
    $script:UtilitiesUi.StatusBadge.Background=Brush $(switch($row.Stare){'Disponibil'{'#DCFCE7'}'Inclus în Windows'{'#DCFCE7'}'Pachet pregătit'{'#DBEAFE'}'Dependență lipsă'{'#FFEDD5'}'Necesită actualizare'{'#FEE2E2'}'Necesită configurare'{'#FEF3C7'}default{'#E2E8F0'}})
    $script:UtilitiesUi.StatusText.Foreground=Brush $(switch($row.Stare){'Disponibil'{'#166534'}'Inclus în Windows'{'#166534'}'Pachet pregătit'{'#1D4ED8'}'Dependență lipsă'{'#9A3412'}'Necesită actualizare'{'#B91C1C'}'Necesită configurare'{'#92400E'}default{'#475569'}})
    $script:UtilitiesUi.Path.Text=if($row.Executabil -and $row.Pachet){"Executabil detectat:`n$($row.Executabil)`n`nPachet local:`n$($row.Pachet)"}elseif($row.Executabil){$row.Executabil}elseif($row.Pachet){$row.Pachet}elseif($row.Sursă){"Nu este disponibil local.`nSursă: $($row.Sursă)"}else{'Inclus în Windows.'}
    $script:UtilitiesUi.InstallButton.IsEnabled=($row.Tip -in @('GitHubZip','GitHubExe','OfficialZip','OfficialExe','SourceForgeZip','WebPageZip','BootableExe','PortablePackage','AssistedInstaller','GitHubInstallerExtract') -and -not $script:Worker -and -not $script:OfflineMode)
    $script:UtilitiesUi.InstallButton.Content=if($row.Stare -in @('Disponibil','Pachet pregătit')){'⟳  Actualizează pachetul'}else{'↓  Instalează / pregătește'}
    $script:UtilitiesUi.OpenButton.Content="↗  $($row.Acțiune)"
    $script:UtilitiesUi.OpenButton.IsEnabled=($row.Lansabil -and $row.Stare -in @('Disponibil','Inclus în Windows','Pachet pregătit','Dependență lipsă'))
    $script:UtilitiesUi.SourceButton.IsEnabled=[bool]$row.Sursă
    $script:UtilitiesUi.FolderButton.IsEnabled=[bool]($row.Definition.Folder -and (Test-Path -LiteralPath $row.Definition.Folder))
    Start-PCMElementAnimation $script:UtilitiesUi.DetailCard 150
})
$script:UtilitiesUi.RefreshButton.Add_Click({Refresh-PCMUtilities})
$script:UtilitiesUi.SearchBox.Add_TextChanged({Apply-PCMUtilityFilter})
$script:UtilitiesUi.CategoryBox.Add_SelectionChanged({Apply-PCMUtilityFilter})
$script:UtilitiesUi.RecommendedBox.Add_Checked({Apply-PCMUtilityFilter})
$script:UtilitiesUi.RecommendedBox.Add_Unchecked({Apply-PCMUtilityFilter})
$script:UtilitiesUi.InstallAllButton.Add_Click({Start-PCMUtilityBulkInstall})
$script:UtilitiesUi.OpenIntegrationsButton.Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f (Join-Path $script:ToolRoot 'Integrations'))})
$script:UtilitiesUi.InstallButton.Add_Click({$row=$script:UtilitiesUi.Grid.SelectedItem;if($row){Start-PCMUtilityInstall $row}})
$script:UtilitiesUi.OpenButton.Add_Click({
    $row=$script:UtilitiesUi.Grid.SelectedItem;if(-not $row){return}
    Invoke-PCMUtilityLaunch -Utility $row -ShowSuccess
})
$script:UtilitiesUi.SourceButton.Add_Click({$row=$script:UtilitiesUi.Grid.SelectedItem;if($row -and $row.Sursă){Start-Process ([string]$row.Sursă)}})
$script:UtilitiesUi.FolderButton.Add_Click({$row=$script:UtilitiesUi.Grid.SelectedItem;if($row -and $row.Definition.Folder -and (Test-Path -LiteralPath $row.Definition.Folder)){Start-Process explorer.exe -ArgumentList ('"{0}"' -f $row.Definition.Folder)}})
$script:BenchmarkUi.RunButton.Add_Click({Start-PCMBenchmark})
$script:BenchmarkUi.BrowseButton.Add_Click({$dialog=New-Object System.Windows.Forms.FolderBrowserDialog;$dialog.Description='Alege folderul în care se creează temporar fișierul DiskSpd';$dialog.SelectedPath=$script:BenchmarkUi.Target.Text;if($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK){$script:BenchmarkUi.Target.Text=$dialog.SelectedPath}})
$script:OperationsUi.CopyButton.Add_Click({if($script:OperationsUi.Details.Text){[Windows.Clipboard]::SetText($script:OperationsUi.Details.Text);$script:OperationsUi.Status.Text='Detalii copiate'}})
$script:OperationsUi.OpenLogButton.Add_Click({if($script:OperationsUi.LogPath -and (Test-Path -LiteralPath $script:OperationsUi.LogPath)){Start-Process $script:OperationsUi.LogPath}})
$script:OperationsUi.ContinueButton.Add_Click({
    $target=$script:OperationsUi.ContinueTarget
    if($target -and [string]$target.Type -eq 'Retry'){
        $descriptor=$target.Descriptor;if(-not $descriptor -or $script:Worker){return}
        if([string]$descriptor.Context.Risk -ne 'Verde' -and -not(Show-PCMConfirmDialog 'Reîncerci operația?' "Operația $($descriptor.Context.Label) poate modifica sistemul. Confirmă reîncercarea manuală." 'Reîncearcă' '#B45309')){return}
        $remaining=[math]::Max(0,[int]$descriptor.RetriesRemaining-1);$script:OperationsUi.ContinueButton.Visibility='Collapsed';$script:OperationsUi.ContinueTarget=$null
        Start-PCMWorker -Mode ([string]$descriptor.Mode) -Context $descriptor.Context -Block $descriptor.Block -Arguments $descriptor.Arguments -RetriesRemaining $remaining
        return
    }
    if(-not $target -or -not $target.Path -or -not(Test-Path -LiteralPath $target.Path -PathType Leaf)){Show-PCMOperationNotice 'Fișier indisponibil' 'Installerul sau utilitarul pregătit nu mai există în locația înregistrată. Reîmprospătează pagina Utilitare.' 'Warning';return}
    try{
        Start-Process -FilePath ([string]$target.Path)
        $label=if([bool]$target.Installer){'Installerul a fost deschis. Continuă pașii în fereastra lui.'}else{'Utilitarul a fost deschis.'}
        $script:OperationsUi.Status.Text=$label
        $launched=[pscustomobject]@{Success=$true;Summary=$label;Details="Fișier: $($target.Path)";ExitCode=0;RebootRecommended=$false}
        Add-PCMSessionResult $launched ([string]$target.Label)
    }catch{Show-PCMOperationNotice 'Nu s-a putut deschide' $_.Exception.Message 'Error'}
})
$script:OperationsUi.PostAuditButton.Add_Click({$context=$script:OperationsUi.PostAuditButton.Tag;if($context -and $script:CurrentReport){$script:BeforeActionReport=$script:CurrentReport;$script:PendingActionId=$context.Id;$script:OperationsUi.PostAuditButton.Visibility='Collapsed';Start-PCMAudit}})
$script:OperationsUi.CancelButton.Add_Click({Stop-PCMCurrentOperation})

$script:CurrentReport=$null;$script:CurrentReportSaved=$true;$script:LatestReportPath='';$script:Worker=$null;$script:Handle=$null;$script:WorkerMode='';$script:WorkerContext=$null;$script:AutoStarted=$false;$script:BeforeActionReport=$null;$script:PendingActionId='';$script:LastPerformance=$null;$script:LastBenchmark=$null;$script:LastNetworkAudit=$null;$script:LastNetworkMonitor=$null;$script:LastTriage=$null;$script:LastFieldDiagnostic=$null;$script:LastSwitchAudit=$null;$script:LastTopology=$null;$script:LastSnmp=$null;$script:LastRecorder=$null;$script:LastPlaybook=$null;$script:LastVault=$null;$script:LastComparison=$null;$script:ImportedSensors=@();$script:VendorSupport=$null;$script:VssBaseline=@();$script:SessionActions=New-Object 'System.Collections.Generic.List[object]';$script:SessionEvents=New-Object 'System.Collections.Generic.List[object]';$script:LastWorkerDescriptor=$null;$script:ReleaseReadiness=$null;$script:NavigationMutation=$false;$script:ModuleMutation=$false;$script:ForegroundTimer=$null
$script:OfflineMode=$false;$script:WorkflowActive=$false;$script:WorkflowQueue=@();$script:WorkflowIndex=-1;$script:WorkflowBaseline=$null;$script:WorkflowAdvancePending=$false;$script:LastFileTrust=$null
$script:UtilitiesLoaded=$false;$script:HardeningLoaded=$false;$script:ReportsLoaded=$false;$script:FleetLoaded=$false
$script:Window.Title="$($script:OperatorIdentity.DisplayName) • Corevia PC Toolkit $($script:Edition.ToUpperInvariant()) v$script:ToolVersion"
(C 'TxtProductSubtitle').Text="$($script:OperatorIdentity.DisplayName.ToUpperInvariant()) // $($script:Edition.ToUpperInvariant()) v$script:ToolVersion"
(C 'CmbProfile').SelectedIndex=0
foreach($profile in @(Get-PCMRedactionProfiles)){(C 'CmbRedactionProfile').Items.Add($profile)|Out-Null};(C 'CmbRedactionProfile').SelectedIndex=0
$script:BtnFindingAction=New-Object Windows.Controls.Button
$script:BtnFindingAction.Content='Deschide / execută acțiunea recomandată'
$script:BtnFindingAction.Margin='12,0,0,10'
$script:BtnFindingDetails=New-Object Windows.Controls.Button
$script:BtnFindingDetails.Content='Vezi detalii'
$script:BtnFindingDetails.Margin='12,0,0,10'
$script:BtnFindingDetails.IsEnabled=$false
$findingToolbar=[Windows.LogicalTreeHelper]::GetParent((C 'CmbSeverity'))
$null=$findingToolbar.Children.Add($script:BtnFindingDetails)
$null=$findingToolbar.Children.Add($script:BtnFindingAction)

$script:BtnGlobalUtilities=New-Object Windows.Controls.Button;$script:BtnGlobalUtilities.Content='▣  UTILITARE';$script:BtnGlobalUtilities.ToolTip='Trusa portabilă comună pentru PC și rețea';$script:BtnGlobalUtilities.Margin='0,0,0,5';$script:BtnGlobalUtilities.Background=Brush '#0B3154';$script:BtnGlobalUtilities.Foreground=Brush '#FFFFFF';$script:BtnGlobalUtilities.BorderBrush=Brush '#13B9F1'
$script:BtnGlobalReport=New-Object Windows.Controls.Button;$script:BtnGlobalReport.Content='↓  RAPORT';$script:BtnGlobalReport.ToolTip='Previzualizare și export explicit HTML/PDF';$script:BtnGlobalReport.Margin='0,4,0,5';$script:BtnGlobalReport.Background=Brush '#0B2B4E';$script:BtnGlobalReport.Foreground=Brush '#CDEBFA';$script:BtnGlobalReport.BorderBrush=Brush '#1689BC'
$script:BtnCommandPalette=New-Object Windows.Controls.Button;$script:BtnCommandPalette.Content='⌕  COMENZI RAPIDE';$script:BtnCommandPalette.ToolTip='Caută audituri, pagini, preseturi, acțiuni și utilitare (Ctrl+K)';$script:BtnCommandPalette.Margin='0,0,0,7';$script:BtnCommandPalette.Background=Brush '#0B2B4E';$script:BtnCommandPalette.Foreground=Brush '#FFFFFF';$script:BtnCommandPalette.BorderBrush=Brush '#13B9F1'
$navFooter=C 'NavFooter';$navFooter.Children.Insert(0,$script:BtnGlobalReport);$navFooter.Children.Insert(1,$script:BtnGlobalUtilities);$navFooter.Children.Insert(2,$script:BtnCommandPalette)

$summaryToolbar=[Windows.LogicalTreeHelper]::GetParent((C 'BtnGuidedQuick'));$summaryGrid=[Windows.LogicalTreeHelper]::GetParent($summaryToolbar);$summaryCard=[Windows.LogicalTreeHelper]::GetParent($summaryGrid);$summaryRoot=[Windows.LogicalTreeHelper]::GetParent($summaryCard)
$nextCard=New-Object Windows.Controls.Border;$nextCard.Style=$script:Window.FindResource('Card');$nextCard.Margin='0,0,0,14';$nextGrid=New-Object Windows.Controls.Grid;$nextGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$nextGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$nextGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$nextSignal=New-Object Windows.Controls.Border;$nextSignal.Width=5;$nextSignal.Background=Brush '#13B9F1';$nextSignal.Margin='0,0,14,0';$nextText=New-Object Windows.Controls.StackPanel;[Windows.Controls.Grid]::SetColumn($nextText,1);$nextLabel=New-Object Windows.Controls.TextBlock;$nextLabel.Text='PRIMII PAȘI';$nextLabel.FontFamily='Cascadia Mono, Consolas';$nextLabel.FontSize=10;$nextLabel.Foreground=Brush '#52708B';$nextTitle=New-Object Windows.Controls.TextBlock;$nextTitle.Text='Începe cu un audit rapid pentru a vedea ce necesită atenție.';$nextTitle.TextWrapping='Wrap';$nextTitle.FontSize=16;$nextTitle.FontWeight='Bold';$nextTitle.Margin='0,4,0,2';$nextReason=New-Object Windows.Controls.TextBlock;$nextReason.Text='Pentru o comandă anume, apasă Ctrl + K și scrie numele ei.';$nextReason.TextWrapping='Wrap';$nextReason.Foreground=Brush '#52708B';$nextText.Children.Add($nextLabel)|Out-Null;$nextText.Children.Add($nextTitle)|Out-Null;$nextText.Children.Add($nextReason)|Out-Null;$nextButton=New-Object Windows.Controls.Button;$nextButton.Content='DESCHIDE';$nextButton.IsEnabled=$false;$nextButton.VerticalAlignment='Center';$nextButton.Margin='16,0,0,0';[Windows.Controls.Grid]::SetColumn($nextButton,2);$nextGrid.Children.Add($nextSignal)|Out-Null;$nextGrid.Children.Add($nextText)|Out-Null;$nextGrid.Children.Add($nextButton)|Out-Null;$nextCard.Child=$nextGrid;$summaryRoot.Children.Insert(4,$nextCard);$script:NextActionUi=[pscustomobject]@{Card=$nextCard;Signal=$nextSignal;Label=$nextLabel;Title=$nextTitle;Reason=$nextReason;Button=$nextButton;Action=$null}

function Get-PCMMetadata {
    return [pscustomobject][ordered]@{
        Profile = [string](C 'CmbProfile').SelectedItem.Content
        BackupVerified = [bool](C 'ChkBackupVerified').IsChecked
        MaintenanceApproved = [bool](C 'ChkMaintenanceApproved').IsChecked
        CompanyName = [string]$script:OperatorIdentity.CompanyName
        OperatorName = [string]$script:OperatorIdentity.OperatorName
        OperatorIdentity = [string]$script:OperatorIdentity.DisplayName
        SessionId = [string]$script:SessionId
        CapturedAt = Get-Date
    }
}

function Set-PCMState {
    param([bool]$Busy,[string]$Message)
    (C 'BtnRunAudit').IsEnabled = -not $Busy
    (C 'ChkOfflineMode').IsEnabled=-not $Busy
    (C 'BtnGuidedQuick').IsEnabled = -not $Busy
    (C 'BtnGuidedFull').IsEnabled = -not $Busy
    if($script:WorkflowUi){$script:WorkflowUi.ConfigureButton.IsEnabled=-not $Busy;$script:WorkflowUi.Profile.IsEnabled=-not $Busy}
    foreach ($button in $script:TaggedButtons) { $button.IsEnabled = -not $Busy }
    if($script:Edition -eq 'Lite'){foreach($button in $script:TaggedButtons){$tag=[string]$button.Tag;if($tag -like 'FieldFix:*' -or $tag -in @('Field:Procmon','Field:ProcDump','Field:Wpr','Field:PowerReport:Energy','Field:PowerReport:SleepStudy','Field:PowerReport:SystemSleep','Field:PowerReport:SystemPower')){$button.IsEnabled=$false}}}
    if($script:BtnRefreshAppUpdates){$script:BtnRefreshAppUpdates.IsEnabled=-not $Busy}
    if($script:BtnUpgradeSelectedApp){$script:BtnUpgradeSelectedApp.IsEnabled=(-not $Busy -and $script:Edition -eq 'Full')}
    Update-PCMFindingButtons $Busy
    if($script:UtilitiesUi){$script:UtilitiesUi.InstallAllButton.IsEnabled=(-not $Busy -and -not $script:OfflineMode);$script:UtilitiesUi.InstallButton.IsEnabled=(-not $Busy -and -not $script:OfflineMode -and $script:UtilitiesUi.Grid.SelectedItem -and $script:UtilitiesUi.Grid.SelectedItem.Tip -in @('GitHubZip','GitHubExe','OfficialZip','OfficialExe','SourceForgeZip','WebPageZip','BootableExe','PortablePackage','AssistedInstaller','GitHubInstallerExtract'))}
    if($script:BenchmarkUi){$script:BenchmarkUi.RunButton.IsEnabled=-not $Busy}
    if($script:HardeningUi){$script:HardeningUi.RefreshButton.IsEnabled=-not $Busy;$script:HardeningUi.BaselineButton.IsEnabled=-not $Busy;$script:HardeningUi.UpdatesButton.IsEnabled=(-not $Busy -and -not $script:OfflineMode);$script:HardeningUi.RepairButton.IsEnabled=(-not $Busy -and -not $script:OfflineMode)}

    # Navigarea și controalele strict vizuale rămân active. Doar comenzile care ar
    # porni o a doua operație sunt blocate pe durata worker-ului curent.
    (C 'MainTabs').IsEnabled=$true;(C 'NavigationPanel').IsEnabled=$true
    (C 'BtnNavCollapse').IsEnabled=$true;(C 'BtnTheme').IsEnabled=$true

    foreach($globalButton in @($script:BtnGlobalUtilities,$script:BtnGlobalReport,$script:BtnCommandPalette)){if($globalButton){$globalButton.IsEnabled=$true;$globalButton.IsHitTestVisible=$true}}
    foreach($navigationButton in $script:NavigationButtons.Values){$navigationButton.IsEnabled=$true;$navigationButton.IsHitTestVisible=$true}
    (C 'BtnQuickSaveReport').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)
    (C 'BtnHealthDesk').IsEnabled=!$Busy
    (C 'BtnFieldPC').IsEnabled=!$Busy
    (C 'BtnPreviewCurrentReport').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)
    (C 'BtnSaveHtmlReport').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)
    (C 'SignReport').IsEnabled=(C 'BtnSaveHtmlReport').IsEnabled
    (C 'BtnSaveCurrentReport').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)
    (C 'BtnCopySummary').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)
    (C 'BtnPreviewRedacted').IsEnabled=(-not $Busy -and $null -ne $script:CurrentReport)

    Update-PCMTriageQuickActions
    (C 'OperationProgress').IsIndeterminate = $Busy
    (C 'GlobalOperationProgress').IsIndeterminate=$Busy
    (C 'BtnGlobalCancel').IsEnabled=$Busy
    if (-not $Busy) { (C 'OperationProgress').Value = $(if($script:CurrentReport){100}else{0});(C 'GlobalOperationProgress').Value=0;(C 'TxtGlobalEta').Text='' }
    if($script:OperationsUi){
        $script:OperationsUi.CancelButton.IsEnabled=$Busy
        if(-not $Busy){$script:OperationsUi.Progress.IsIndeterminate=$false;$script:OperationsUi.Progress.Value=0}
    }
    (C 'TxtScanStatus').Text = $Message
    (C 'TxtFooter').Text = $Message
}

function Test-PCMUiButtonContracts {
    <# Verifică toate rutele declarative ale butoanelor fără să execute acțiunile. #>
    $invalid=New-Object 'System.Collections.Generic.List[object]'
    $allowed=@{
        Performance=@('1','5','10')
        Integration=@('Autoruns','Sigcheck')
        BenchmarkTool=@('CrystalDiskMark','CpuStres','MemTest86Plus','BurnInTest')
        Advanced=@('Smart','SmartSelfTest','Thermal','Wpr','Crash')
        Security=@('Persistence','SafetyQuick','FileReview')


        Triage=@('Run')
        FieldFix=@('Identity:ResyncTime','Identity:RefreshPolicy','Identity:RepairSecureChannel','Print:RestartSpooler','Print:ClearQueue')
        Field=@('LongMonitor','PowerAudit','PowerReport:Battery','PowerReport:Energy','PowerReport:SleepStudy','PowerReport:SystemSleep','IdentityAudit','Procmon','ProcDump','Wpr','WifiAudit','WlanReport','Tls','Remote','Exposure')


    }
    $utilities=@{};foreach($row in @($script:UtilitiesUi.AllItems)){if($row -and $row.Id){$utilities[[string]$row.Id]=$true}}
    foreach($button in @($script:TaggedButtons)){
        $tag=[string]$button.Tag;if([string]::IsNullOrWhiteSpace($tag)){continue}
        $split=$tag.IndexOf(':');if($split -lt 1){$invalid.Add([pscustomobject]@{Tag=$tag;Buton=[string]$button.Content;Motiv='Tag fără familie/rută'})|Out-Null;continue}
        $family=$tag.Substring(0,$split);$route=$tag.Substring($split+1);$valid=$false
        switch($family){
            'Action'{$valid=(@($script:AllActionDefinitions|Where-Object Id -eq $route).Count -eq 1 -or $route -in @('ServerDeepDiagnostics'))}
            'NetworkTool'{$valid=$false}
            default{$valid=($allowed.ContainsKey($family) -and $route -in $allowed[$family])}
        }
        if(-not $valid){$invalid.Add([pscustomobject]@{Tag=$tag;Buton=[string]$button.Content;Motiv='Ruta nu are un handler valid sau nu există în catalog'})|Out-Null}
    }
    [pscustomobject]@{Valid=($invalid.Count -eq 0);Checked=@($script:TaggedButtons).Count;Invalid=$invalid.ToArray()}
}

function Update-PCMOperationProgress {
    if(-not $script:WorkerContext -or -not $script:OperationsUi){return}
    $context=$script:WorkerContext
    $records=$script:Worker.Streams.Progress
    $last=if($records.Count){$records[$records.Count-1]}
    $elapsed=[math]::Max(0.0,((Get-Date)-[datetime]$context.StartedAt).TotalSeconds)
    if($last -and $last.RecordType -ne 'Completed' -and $last.PercentComplete -ge 0){
        $percent=[int]$last.PercentComplete
        $status="Raportat • $percent%"
        (C 'TxtGlobalEta').Text="$percent% real"
    }elseif([double]$context.ExpectedSeconds -gt 0){
        $percent=[math]::Min(99.0,[math]::Round(100*$elapsed/[double]$context.ExpectedSeconds))
        $status="Estimat • $percent%"
        (C 'TxtGlobalEta').Text="≈ $percent% estimat"
    }else{
        $script:OperationsUi.Status.Text="În curs • $([int]$elapsed) s"
        return
    }
    foreach($bar in @($script:OperationsUi.Progress,(C 'OperationProgress'),(C 'GlobalOperationProgress'))){
        $bar.IsIndeterminate=$false;$bar.Value=$percent
    }
    $script:OperationsUi.Status.Text="$status • $([int]$elapsed) s"
    $eta=Get-PCMRemainingTime $context $script:WorkflowQueue $script:WorkflowIndex $elapsed $(if($status -like 'Raportat*'){$percent}else{-1})
    (C 'TxtGlobalEta').Text=$eta
    $script:OperationsUi.Status.Text+="  •  $eta"
    if($context.Workflow -and $script:WorkflowActive){
        $script:WorkflowUi.State.Text="Pas $($script:WorkflowIndex+1)/$($script:WorkflowQueue.Count)  •  $($context.Label)  •  Rămas: $eta"
    }
    if($AuditSmokeTest -and $status -like 'Raportat*'){$script:MeasuredAudit=$true}
}

function Show-PCMOperationResult {
    param($Result,$Context,[string]$LogPath,[bool]$CanCompare=$false)
    $ui=$script:OperationsUi;$success=[bool]$Result.Success;$ui.Title.Text=[string]$Context.Label;$ui.Status.Text=if($success){'Finalizat cu succes'}else{'Finalizat cu avertizări / erori'};$ui.Status.Foreground=Brush $(if($success){'#86EFAC'}else{'#FCA5A5'});$ui.Progress.IsIndeterminate=$false;$ui.Progress.Value=if($success){100}else{0}
    $ui.Summary.Text="$($Result.Summary)`r`n`r`n$($Result.Details)";$ui.Details.Text="OPERAȚIE: $($Context.Label)`r`nEXECUTAT DE: $($script:OperatorIdentity.DisplayName)`r`nSESSION ID: $script:SessionId`r`nSTARE: $($ui.Status.Text)`r`nDATA: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`nCOD IEȘIRE: $($Result.ExitCode)`r`nRESTART RECOMANDAT: $($Result.RebootRecommended)`r`nJURNAL: $LogPath`r`n`r`n$($Result.Details)"
    $elapsed=if($Context.PSObject.Properties['StartedAt']){(Get-Date)-[datetime]$Context.StartedAt}else{[timespan]::Zero};$ui.ExitValue.Text=[string]$Result.ExitCode;$ui.DurationValue.Text=if($elapsed.TotalMinutes -ge 1){'{0:N1} min' -f $elapsed.TotalMinutes}else{"$([math]::Round($elapsed.TotalSeconds)) sec"};$ui.RestartValue.Text=if($Result.RebootRecommended){'Da'}else{'Nu'};$ui.LogValue.Text=if($LogPath){Split-Path $LogPath -Leaf}else{'—'};$ui.LogPath=$LogPath;$ui.OpenLogButton.IsEnabled=[bool]($LogPath -and (Test-Path -LiteralPath $LogPath))
    $ui.ContinueButton.Visibility='Collapsed';$ui.ContinueTarget=$null
    if($success -and $Context.Mode -eq 'Utility'){
        $nextPath=if($Result.PSObject.Properties['Package'] -and $Result.Package){[string]$Result.Package}elseif($Result.PSObject.Properties['Executable'] -and $Result.Executable){[string]$Result.Executable}else{''}
        if($nextPath -and (Test-Path -LiteralPath $nextPath -PathType Leaf)){
            $isPackage=[bool]($Result.PSObject.Properties['Package'] -and $Result.Package -and [string]$Result.Package -eq $nextPath)
            $ui.ContinueTarget=[pscustomobject]@{Path=$nextPath;Label=[string]$Context.Label;Installer=$isPackage}
            $ui.ContinueButton.Content=if($isPackage){'▶ Continuă instalarea'}else{'↗ Deschide utilitarul'}
            $ui.ContinueButton.Visibility='Visible'
        }
    }
    $ui.PostAuditButton.Visibility=if($CanCompare){'Visible'}else{'Collapsed'};$ui.PostAuditButton.Tag=$Context;$ui.History.Items.Insert(0,"[$(Get-Date -Format 'HH:mm:ss')] $(if($success){'✓'}else{'!'}) $($Context.Label)");$ui.Tabs.SelectedIndex=0
    if($Result.PSObject.Properties['LongMonitorSamples']){$chartSamples=@($Result.LongMonitorSamples|ForEach-Object{[pscustomobject]@{CpuPct=$_.CPUProcente;MemoryCommittedPct=$_.RAMProcente;DiskActivePct=$_.DiscBusyProcente}});Draw-PCMPerformanceChart $chartSamples}elseif($Result.PSObject.Properties['RecorderSamples']){$chartSamples=@($Result.RecorderSamples|ForEach-Object{[pscustomobject]@{CpuPct=$_.CPUProcente;MemoryCommittedPct=$_.RAMProcente;DiskActivePct=$_.DiscActivProcente}});Draw-PCMPerformanceChart $chartSamples}elseif($Result.PSObject.Properties['Samples']){Draw-PCMPerformanceChart @($Result.Samples)}else{Draw-PCMPerformanceChart @()}
    (C 'MainTabs').SelectedItem=$ui.Tab
}

function Initialize-PCMNavigation {
    $panel=C 'NavigationPanel';$panel.Children.Clear();$script:NavigationButtons=@{}
    $order=@('Rezumat','Intervenție','Triere rapidă','Diagnostic zilnic','Mentenanță ghidată','Constatări','Diagnostice','Diagnostic avansat','Securitate','WinUtil','Licențiere','Acțiuni','Aplicații','Benchmark','Istoric și schimbări','Ghid PC','Autori și licențe')
    $sections=@{'WinUtil'='WINDOWS';'Rezumat'='STAȚIE';'Constatări'='ANALIZĂ';'Acțiuni'='INTERVENȚII';'Istoric și schimbări'='REFERINȚE';'Rețea'='CONECTIVITATE';'Switch Inspector'='INFRASTRUCTURĂ'}
    $script:NavGroups=@()
    foreach($header in $order){
        $tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq $header}|Select-Object -First 1;if(-not $tab){continue}
        if($sections[$header]){
            $group=[Windows.Controls.TextBlock]::new();$group.Text=$sections[$header]
            $group.Margin='10,9,0,6';$group.FontFamily='Consolas';$group.FontSize=11;$group.Foreground=Brush '#8CC8E6'
            if($script:NavigationCompact){$group.Visibility='Collapsed'}
            $script:NavGroups+=$group;$null=$panel.Children.Add($group)
        }
        $button=New-Object Windows.Controls.Button;$button.Style=$script:Window.FindResource('NavButton');Set-PCMNavigationLabel $button $header;$button.Uid=$header;$button.DataContext=$tab;$button.ToolTip=$header
        [Windows.Controls.ToolTipService]::SetInitialShowDelay($button,150);[Windows.Controls.ToolTipService]::SetShowDuration($button,15000)
        $button.Add_Click({param($sender,$eventArgs)$target=$sender.DataContext;if($target -is [Windows.Controls.TabItem]){Invoke-PCMNavigateToTab $target}})
        $panel.Children.Add($button)|Out-Null;$script:NavigationButtons[$header]=$button
        if($script:NavigationCompact){$button.HorizontalContentAlignment='Center';$button.Padding='4,8'}
    }
    $selected=(C 'MainTabs').SelectedItem;if($selected){Set-PCMNavigationSelection ([string]$selected.Header)}
}

function Update-PCMTriageProfiles {
    if(-not $script:TriageUi){return}
    $selected=if($script:TriageUi.Profile.SelectedItem){[string]$script:TriageUi.Profile.SelectedItem.Id}else{''}
    $profiles=@(Get-PCMTriageProfiles|Where-Object Modul -eq $script:ActiveModule)
    $script:TriageUi.Profile.Items.Clear();foreach($profile in $profiles){$script:TriageUi.Profile.Items.Add($profile)|Out-Null}
    if($selected){for($i=0;$i -lt $script:TriageUi.Profile.Items.Count;$i++){if([string]$script:TriageUi.Profile.Items[$i].Id -eq $selected){$script:TriageUi.Profile.SelectedIndex=$i;break}}}
    if($script:TriageUi.Profile.SelectedIndex -lt 0 -and $script:TriageUi.Profile.Items.Count){$script:TriageUi.Profile.SelectedIndex=0}
    $script:TriageUi.Target.Visibility=if($script:ActiveModule -eq 'Network'){'Visible'}else{'Collapsed'}
    Update-PCMTriageQuickActions
}

function Update-PCMTriageQuickActions {
    if(-not $script:TriageUi -or -not $script:TriageUi.PrintQuickPanel){return}
    $profile=$script:TriageUi.Profile.SelectedItem;$show=($script:ActiveModule -eq 'PC' -and $profile -and [string]$profile.Id -eq 'Printing')
    $script:TriageUi.PrintQuickPanel.Visibility=if($show){'Visible'}else{'Collapsed'}
    foreach($button in @($script:TriageUi.PrintRestartButton,$script:TriageUi.PrintClearButton)){$button.IsEnabled=($show -and -not $script:Worker -and $script:Edition -eq 'Full');if($script:Edition -eq 'Lite'){$button.ToolTip='LITE diagnostichează coada; remedierea serviciului necesită FULL / administrator.'}}
}

function Set-PCMModule {
    param([ValidateSet('PC','Network')][string]$Module,[switch]$KeepPage)
    if($script:ModuleMutation){return}
    $script:ModuleMutation=$true;$script:NavigationMutation=$true
    try{
        $script:ActiveModule='PC'
        (C 'TxtModuleLabel').Text='// PC OPERATIONS';(C 'TxtProductSubtitle').Text="$($script:OperatorIdentity.DisplayName.ToUpperInvariant()) // $($script:Edition.ToUpperInvariant()) • WINDOWS MAINTENANCE"
        Update-PCMTriageProfiles
        Initialize-PCMNavigation
        if(-not $KeepPage){
            $targetHeader='Rezumat'
            $target=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq $targetHeader}|Select-Object -First 1
            if($target){(C 'MainTabs').SelectedItem=$target;Set-PCMNavigationSelection $targetHeader}
        }

    }catch{
        try{$null=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'UI-ModuleSwitch' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}catch{}
        (C 'TxtFooter').Text="NAVIGAȚIE RECUPERATĂ // $($_.Exception.Message)"
    }finally{$script:NavigationMutation=$false;$script:ModuleMutation=$false}
}

function Invoke-PCMNavigateToTab {
    param([Parameter(Mandatory=$true)][Windows.Controls.TabItem]$Tab)
    if($script:NavigationMutation -or -not $Tab){return}
    $script:NavigationMutation=$true
    try{
        (C 'MainTabs').SelectedItem=$Tab
        Ensure-PCMPageData ([string]$Tab.Header)
        Set-PCMNavigationSelection ([string]$Tab.Header)
        if($Tab.Content){Start-PCMElementAnimation $Tab.Content 150}
    }catch{
        try{$null=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'UI-Navigation' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}catch{}
        (C 'TxtFooter').Text="NAVIGAȚIE RECUPERATĂ // $($_.Exception.Message)"
    }finally{$script:NavigationMutation=$false}
}

function Set-PCMNavigationSelection {
    param([string]$Header)
    (C 'TxtCurrentSection').Text=$Header.ToUpperInvariant()
    foreach($name in $script:NavigationButtons.Keys){
        $button=$script:NavigationButtons[$name]
        $script:LookSelection=$Header
        if([Corevia.Skin]::Active){[Corevia.Skin]::Navigation($button,($name -eq $Header));continue}
        if($name -eq $Header){$button.Background=Brush '#087FCA';$button.Foreground=Brush '#FFFFFF';$button.BorderBrush=Brush '#13B9F1'}
        else{$button.ClearValue([Windows.Controls.Control]::BackgroundProperty);$button.ClearValue([Windows.Controls.Control]::ForegroundProperty);$button.ClearValue([Windows.Controls.Control]::BorderBrushProperty)}
    }
}

function Set-PCMCompactNavigation {
    $script:NavigationCompact=-not $script:NavigationCompact

    (C 'NavColumn').Width=if($script:NavigationCompact){74}else{226}
    (C 'NavigationHeaderText').Visibility=if($script:NavigationCompact){'Collapsed'}else{'Visible'}
    (C 'BtnNavCollapse').Content=if($script:NavigationCompact){'»'}else{'≡'}
    (C 'BtnNavCollapse').ToolTip=if($script:NavigationCompact){'Extinde meniul'}else{'Pliază meniul'}
    (C 'BtnNavCollapse').Margin=if($script:NavigationCompact){'0,0,0,8'}else{'4,0,0,8'}
    (C 'BtnTheme').Content=if($script:DarkTheme){'◐'}else{'◐'}
    (C 'BtnTheme').ToolTip=if([Corevia.Look]::Romanian){'Aspect  ·  Ctrl + Shift + T'}else{'Appearance  ·  Ctrl + Shift + T'}
    (C 'TxtSessionMemoryHint').Visibility='Collapsed'

    $script:BtnGlobalUtilities.Content=if($script:NavigationCompact){'▣'}else{'▣  UTILITARE'};$script:BtnGlobalReport.Content=if($script:NavigationCompact){'↓'}else{'↓  RAPORT'};$script:BtnCommandPalette.Content=if($script:NavigationCompact){'⌕'}else{'⌕  COMENZI RAPIDE'}
    foreach($group in $script:NavGroups){$group.Visibility=if($script:NavigationCompact){'Collapsed'}else{'Visible'}}
    foreach($name in $script:NavigationButtons.Keys){$button=$script:NavigationButtons[$name];Set-PCMNavigationLabel $button $name;$button.HorizontalContentAlignment=if($script:NavigationCompact){'Center'}else{'Left'};$button.Padding=if($script:NavigationCompact){'4,8'}else{'11,8'}}
}

function New-PCMDarkDataGridHeaderStyle {
    $style=New-Object Windows.Style -ArgumentList ([Windows.Controls.Primitives.DataGridColumnHeader])
    $style.Setters.Add((New-Object Windows.Setter -ArgumentList ([Windows.Controls.Control]::BackgroundProperty),(Brush '#092C50')))|Out-Null
    $style.Setters.Add((New-Object Windows.Setter -ArgumentList ([Windows.Controls.Control]::ForegroundProperty),(Brush '#EAF8FF')))|Out-Null
    $style.Setters.Add((New-Object Windows.Setter -ArgumentList ([Windows.Controls.Control]::BorderBrushProperty),(Brush '#1689BC')))|Out-Null
    $style.Setters.Add((New-Object Windows.Setter -ArgumentList ([Windows.Controls.Control]::BorderThicknessProperty),(New-Object Windows.Thickness(0,0,1,2))))|Out-Null
    $style.Setters.Add((New-Object Windows.Setter -ArgumentList ([Windows.Controls.Control]::PaddingProperty),(New-Object Windows.Thickness(8,7,8,7))))|Out-Null
    return $style
}


function New-PCMDarkChangeRowStyle {
    $style=New-Object Windows.Style([Windows.Controls.DataGridRow])
    foreach($rule in @(@('Negativ','#4A111B','#FFD7DD'),@('Pozitiv','#0A382B','#C7FFE9'))){$trigger=New-Object Windows.DataTrigger;$trigger.Binding=New-Object Windows.Data.Binding('Impact');$trigger.Value=$rule[0];$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::BackgroundProperty,(Brush $rule[1]))));$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::ForegroundProperty,(Brush $rule[2]))));$style.Triggers.Add($trigger)}
    return $style
}

function New-PCMDarkAppUpdateRowStyle {
    $style=New-Object Windows.Style([Windows.Controls.DataGridRow])
    $style.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::BackgroundProperty,(Brush '#493006'))))|Out-Null
    $style.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::ForegroundProperty,(Brush '#FFE4A3'))))|Out-Null
    foreach($rule in @(
        @('Eroare','#4A111B','#FFD7DD'),
        @('Critic','#4A111B','#FFD7DD'),
        @('Actualizată','#0A382B','#C7FFE9'),
        @('OK','#0A382B','#C7FFE9')
    )){$trigger=New-Object Windows.DataTrigger;$trigger.Binding=New-Object Windows.Data.Binding('Stare');$trigger.Value=$rule[0];$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::BackgroundProperty,(Brush $rule[1]))));$trigger.Setters.Add((New-Object Windows.Setter([Windows.Controls.Control]::ForegroundProperty,(Brush $rule[2]))));$style.Triggers.Add($trigger)}
    return $style
}

function Set-PCMDialogControls($Dialog) {
    $Dialog.FontFamily='Segoe UI'
    foreach($kind in [Windows.Controls.CheckBox],[Windows.Controls.ComboBox],[Windows.Controls.ComboBoxItem],[Windows.Controls.TextBox],[Windows.Controls.PasswordBox],[Windows.Controls.ListBoxItem],[Windows.Controls.Button],[Windows.Controls.Primitives.ScrollBar]){
        $style=$script:Window.TryFindResource($kind)
        if($style){$Dialog.Resources[$kind]=$style}
    }
}

function Initialize-PCMTechVisualSystem {
    param([object[]]$Controls=@())
    if(-not $Controls.Count){$Controls=@(Get-PCMLogicalChildren $script:Window)}
    foreach($control in $Controls){
        if($control -is [Windows.Controls.Border]){
            if($control.Name -eq 'LogoPanel'){$control.CornerRadius=New-Object Windows.CornerRadius(4);continue}
            if($control.CornerRadius.TopLeft -gt 0 -or $control.CornerRadius.TopRight -gt 0 -or $control.CornerRadius.BottomRight -gt 0 -or $control.CornerRadius.BottomLeft -gt 0){$control.CornerRadius=New-Object Windows.CornerRadius(4)}
            $background=[string]$control.Background
            switch($background){
                '#FFFFFFFF'{$control.Background=Brush '#F8FBFE'}
                '#FFF3F6FB'{$control.Background=Brush '#EDF4F9'}
                '#FFF8FAFC'{$control.Background=Brush '#F4F9FC'}
                '#FFEFF6FF'{$control.Background=Brush '#E7F7FF'}
                '#FFE8EEF7'{$control.Background=Brush '#E8F2F8'}
                '#FF172554'{$control.Background=Brush '#071E48'}
                '#FF1E3A8A'{$control.Background=Brush '#082B5C'}
                '#FF334155'{$control.Background=Brush '#0A315E'}
                '#FF0F766E'{$control.Background=Brush '#086B88'}
            }
            if([string]$control.BorderBrush -in @('#FFDCE4F0','#FFD4DEEC','#FFCBD5E1','#FFBFDBFE','#FF93C5FD')){$control.BorderBrush=Brush '#AFC9DB'}
        }
        elseif($control -is [Windows.Controls.Button]){
            $background=[string]$control.Background
            if($background -in @('#FFFFFFFF','#FFF8FAFC','#FFEFF6FF')){$control.Background=Brush '#F8FBFE';$control.Foreground=Brush '#082B5C';$control.BorderBrush=Brush '#8CBAD5'}
            elseif($background -in @('#FF2563EB','#FF1D4ED8')){$control.Background=Brush '#087FCA';$control.Foreground=Brush '#FFFFFF';$control.BorderBrush=Brush '#13B9F1'}
            elseif($background -eq '#FF0F766E'){$control.Background=Brush '#087F74';$control.Foreground=Brush '#FFFFFF';$control.BorderBrush=Brush '#35D6BA'}
        }
        elseif($control -is [Windows.Controls.TextBlock]){
            $foreground=[string]$control.Foreground
            if($foreground -in @('#FF64748B','#FF475569','#FF334155')){$control.Foreground=Brush '#52708B'}
            elseif($foreground -in @('#FF1E3A8A','#FF1D4ED8')){$control.Foreground=Brush '#082B5C'}
        }
        elseif($control -is [Windows.Controls.ListBox]){$control.Background=Brush '#F8FBFE';$control.Foreground=Brush '#07162D';$control.BorderBrush=Brush '#AFC9DB'}
    }
}

function Set-PCMTheme {
    param([bool]$Dark)
    if($Dark -and -not $script:ThemeSnapshot){
        $script:ThemeSnapshot=New-Object 'System.Collections.Generic.List[object]'
        foreach($control in @($script:Window)+@(Get-PCMUiControls)){
            foreach($property in @('Background','Foreground','BorderBrush','RowBackground','AlternatingRowBackground','HorizontalGridLinesBrush','VerticalGridLinesBrush','ColumnHeaderStyle','RowStyle','Style')){if($control.PSObject.Properties[$property]){$script:ThemeSnapshot.Add([pscustomobject]@{Control=$control;Property=$property;Value=$control.$property})|Out-Null}}
        }
    }
    if(-not $Dark){
        foreach($entry in $script:ThemeSnapshot){try{$entry.Control.PSObject.Properties[$entry.Property].Value=$entry.Value}catch{}}
        (C 'WorkspaceGrid').Background=$script:Window.FindResource('FieldGridLight')
        $lightHeaderStyle=$script:Window.FindResource([Windows.Controls.Primitives.DataGridColumnHeader]);foreach($grid in @(Get-PCMUiControls|Where-Object{$_ -is [Windows.Controls.DataGrid]})){$grid.Background=Brush '#F9FCFE';$grid.Foreground=Brush '#07162D';$grid.ColumnHeaderStyle=$lightHeaderStyle}
        $script:DarkTheme=$false;(C 'BtnTheme').Content='◐';(C 'BtnTheme').ToolTip=if([Corevia.Look]::Romanian){'Aspect  ·  Ctrl + Shift + T'}else{'Appearance  ·  Ctrl + Shift + T'}
        if($script:CurrentReport){Update-PCMView $script:CurrentReport}
        return
    }
    $script:Window.Background=Brush '#050C18';$script:Window.Foreground=Brush '#EAF8FF';(C 'WorkspaceGrid').Background=$script:Window.FindResource('FieldGridDark')
    foreach($control in @(Get-PCMUiControls)){
        if($control -is [Windows.Controls.Border]){
            if($control.Name -eq 'LogoPanel'){continue}
            $color=[string]$control.Background
            if($color -in @('#FFFFFFFF','#FFF3F6FB','#FFF8FAFC','#FFF8FBFE','#FFF9FCFE','#FFF4F9FC','#FFEDF4F9','#FFE8F2F8','#FFEEF3FA','#FFE2E8F0')){$control.Background=Brush '#102239'}
            elseif($color -in @('#FFEFF6FF','#FFE7F7FF','#FFF0FDFA','#FFE0F2FE')){$control.Background=Brush '#08253A'}
            elseif($color -in @('#FFFFF7ED','#FFFEF3C7')){$control.Background=Brush '#3B2608'}
            elseif($color -in @('#FFFEF2F2','#FFFEE2E2')){$control.Background=Brush '#3F151A'}
            elseif($color -eq '#FFDCFCE7'){$control.Background=Brush '#123522'}
            if([string]$control.BorderBrush -in @('#FFDCE4F0','#FFD4DEEC','#FFCBD5E1','#FFBFDBFE','#FFAFC9DB','#FF9BBBD0','#FF91B8CE','#FF8CBAD5')){$control.BorderBrush=Brush '#1F4E70'}
        }
        elseif($control -is [Windows.Controls.TabControl]){
            $control.Background=Brush '#050C18';$control.Foreground=Brush '#EAF8FF';$control.BorderBrush=Brush '#1F4E70'
        }
        elseif($control -is [Windows.Controls.TabItem]){
            $parent=[Windows.LogicalTreeHelper]::GetParent($control)
            if(-not($parent -is [Windows.Controls.TabControl] -and $parent.Name -eq 'MainTabs')){$control.Style=$script:Window.FindResource('DarkTabItem')}
        }
        elseif($control -is [Windows.Controls.TextBox]){$control.Background=Brush '#07111F';$control.Foreground=Brush '#EAF8FF';$control.BorderBrush=Brush '#1F5F83';$control.CaretBrush=Brush '#13B9F1'}
        elseif($control -is [Windows.Controls.PasswordBox]){$control.Background=Brush '#07111F';$control.Foreground=Brush '#EAF8FF';$control.BorderBrush=Brush '#1F5F83';$control.CaretBrush=Brush '#13B9F1'}
        elseif($control -is [Windows.Controls.DataGrid]){
            $control.Background=Brush '#07111F';$control.Foreground=Brush '#EAF8FF';$control.RowBackground=Brush '#07111F';$control.AlternatingRowBackground=Brush '#102239';$control.HorizontalGridLinesBrush=Brush '#214261';$control.VerticalGridLinesBrush=Brush '#214261';$control.BorderBrush=Brush '#1F4E70';$control.ColumnHeaderStyle=New-PCMDarkDataGridHeaderStyle
            switch([string]$control.Tag){
                'FindingGrid'{$control.RowStyle=New-PCMDarkFindingRowStyle}
                'ChangeGrid'{$control.RowStyle=New-PCMDarkChangeRowStyle}
                'AppUpdateGrid'{$control.RowStyle=New-PCMDarkAppUpdateRowStyle}
                default{$control.RowStyle=$null}
            }
        }
        elseif($control -is [Windows.Controls.ListBox]){$control.Background=Brush '#07111F';$control.Foreground=Brush '#EAF8FF';$control.BorderBrush=Brush '#1F4E70'}
        elseif($control -is [Windows.Controls.CheckBox] -or $control -is [Windows.Controls.Label]){$control.Foreground=Brush '#F8FAFC'}
        elseif($control -is [Windows.Controls.Button]){
            $background=[string]$control.Background
            if($background -in @('#FFFFFFFF','#FFF8FAFC','#FFF8FBFE','#FFF9FCFE','#FFEFF6FF')){$control.Background=Brush '#0E2138';$control.Foreground=Brush '#EAF8FF';$control.BorderBrush=Brush '#1F5F83'}
        }
        elseif($control -is [Windows.Controls.Canvas]){$control.Background=if([string]$control.Tag -eq 'TopologyMap'){$script:Window.FindResource('FieldGridDark')}else{Brush '#07111F'}}
        elseif($control -is [Windows.Controls.TextBlock]){
            $foreground=[string]$control.Foreground
            if($foreground -in @('#FF52708B','#FF64748B')){$control.Foreground=Brush '#A6C8DE'}
            elseif($foreground -in @('#FF000000','#FF07162D','#FF172033','#FF31506C','#FF334155','#FF475569','#FF52708B','#FF64748B')){$control.Foreground=Brush '#EAF8FF'}
            elseif($foreground -in @('#FF0F766E','#FF115E59','#FF166534')){$control.Foreground=Brush '#5EEAD4'}
            elseif($foreground -in @('#FFB91C1C','#FF991B1B')){$control.Foreground=Brush '#FCA5A5'}
            elseif($foreground -in @('#FFB45309','#FF9A3412','#FF92400E')){$control.Foreground=Brush '#FCD34D'}
            elseif($foreground -in @('#FF1D4ED8','#FF1E3A8A','#FF0369A1')){$control.Foreground=Brush '#93C5FD'}
            elseif($foreground -eq '#FF6D28D9'){$control.Foreground=Brush '#C4B5FD'}
        }
    }
    $script:DarkTheme=$true;(C 'BtnTheme').Content='◐';(C 'BtnTheme').ToolTip=if([Corevia.Look]::Romanian){'Aspect  ·  Ctrl + Shift + T'}else{'Appearance  ·  Ctrl + Shift + T'}
}

function Refresh-PCMHardeningView {
    param($Result)
    if(-not $script:HardeningUi){return}
    if(!$Result){Start-PCMPanelJob Hardening;return}
    $summary=$Result.Summary;$script:HardeningUi.Grid.ItemsSource=$Result.Rows;$script:HardeningUi.Status.Text="$($summary.Evaluare) • aplicație $($summary.IntegritateAplicație) • $($summary.UtilitareModificate) utilitare modificate • $($summary.BaselineLipsă) fără baseline";$script:HardeningLoaded=$true
}


$script:NavigationIcons=@{'WinUtil'=[char]0xECAA;'Licențiere'=[char]0xE8D7;'Autori și licențe'=[char]0xE946;'Intervenție'=[char]0xE8F1;'Rezumat'=[char]0xE80F;'Triere rapidă'=[char]0xE9D9;'Diagnostic zilnic'=[char]0xE823;'Switch Inspector'=[char]0xE968;'OPS LAB'=[char]0xE943;'Mentenanță ghidată'=[char]0xE73E;'Centru operații'=[char]0xE768;'Constatări'=[char]0xE7BA;'Diagnostice'=[char]0xE9D9;'Diagnostic avansat'=[char]0xE721;'Securitate'=[char]0xEA18;'Rețea'=[char]0xE774;'Acțiuni'=[char]0xE90F;'Aplicații'=[char]0xE71D;'Utilitare'=[char]0xE821;'Benchmark'=[char]0xE9D2;'Istoric și schimbări'=[char]0xE81C;'Inventar'=[char]0xE8FD;'Integritate'=[char]0xE73E;'Rapoarte'=[char]0xE896;'Ghid PC'=[char]0xE897;'Ghid Rețea'=[char]0xE897}
New-PCMFieldTab
. (Join-Path $script:CoreRoot 'WindowsHub.ps1')
Initialize-PCMWindowsHub
$desiredDark=(!$SmokeTest -and !$AuditSmokeTest) -or [bool]$Appearance;$desiredModule='PC'
$script:NavigationCompact=$false;$script:DarkTheme=$false;$script:ThemeSnapshot=$null;$script:ActiveModule=$desiredModule;$script:OfflineMode=if($SmokeTest -or $AuditSmokeTest){$false}else{[bool]($script:Settings.RememberOfflineMode -and $script:Settings.OfflineMode)}
$script:UiControls=@(Get-PCMLogicalChildren $script:Window)
Initialize-PCMTechVisualSystem $script:UiControls
Set-PCMModule $desiredModule
if($desiredDark){Set-PCMTheme $true}
(C 'ChkOfflineMode').IsChecked=$script:OfflineMode
$script:TaggedButtons = @($script:UiControls | Where-Object { $_ -is [Windows.Controls.Button] -and $_.Tag })
if($script:Edition -eq 'Lite'){

    foreach($button in $script:TaggedButtons){
        $tag=[string]$button.Tag
        if($tag -eq 'Action:ServerDeepDiagnostics' -or $tag -like 'Integration:*' -or $tag -in @('Advanced:Smart','Advanced:SmartSelfTest','Advanced:Wpr','Network:Nmap','Network:Pktmon','Security:SafetyQuick','Action:DefenderFullScan','Action:DefenderOfflineScan')){$button.Visibility='Collapsed'}
        if($tag -like 'FieldFix:*' -or $tag -in @('Field:Procmon','Field:ProcDump','Field:Wpr','Field:PowerReport:Energy','Field:PowerReport:SleepStudy','Field:PowerReport:SystemSleep','Field:PowerReport:SystemPower')){$button.IsEnabled=$false;$button.ToolTip='Funcție disponibilă numai în FULL cu administrator.'}
    }
    foreach($name in @('BtnVendorTool','BtnOpenSysinternals','BtnLaunchTCPView','BtnLaunchRAMMap','BtnSysinternalsWeb','BtnLaunchHWiNFO','BtnImportHWiNFO','BtnOpenHWiNFO','BtnHWiNFOWeb','BtnLaunchPolicyAnalyzer','BtnOpenSecurityToolkit','BtnSecurityToolkitWeb')){
        $control=C $name;if($control){$control.Visibility='Collapsed'}
    }
}

function Format-PCMInventory {
    param($Report)
    $builder = New-Object Text.StringBuilder
    foreach ($name in $Report.Inventory.Keys) {
        $null = $builder.AppendLine('=' * 78)
        $null = $builder.AppendLine([string]$name)
        $null = $builder.AppendLine('=' * 78)
        $rows = @($Report.Inventory[$name])
        if ($rows.Count -eq 0 -or $null -eq $rows[0]) { $null = $builder.AppendLine('  (nu există date / componenta nu este disponibilă)'); continue }
        $index = 0
        foreach ($row in $rows) {
            $index++
            if ($rows.Count -gt 1) { $null = $builder.AppendLine("[$index]") }
            foreach ($property in $row.PSObject.Properties) {
                if ($property.Name -in @('SizeBytes','FreeBytes')) { continue }
                $value = $property.Value
                if ($value -is [array]) { $value = $value -join ', ' }
                $null = $builder.AppendLine(('  {0,-32} {1}' -f ($property.Name + ':'), [string]$value))
            }
            $null = $builder.AppendLine()
        }
    }
    return $builder.ToString()
}

function Get-PCMSelectedRedactionProfileId {
    $profile=C 'CmbRedactionProfile';if($profile -and $profile.SelectedItem){return [string]$profile.SelectedItem.Id};return 'None'
}

function Show-PCMRedactedReportPreview {
    if(-not $script:CurrentReport){Show-PCMOperationNotice 'Raport sesiune' 'Nu există încă un audit în memorie.' 'Warning';return};$profile=Get-PCMSelectedRedactionProfileId;$copy=Protect-PCMReportForExport -Report $script:CurrentReport -ProfileId $profile;Show-PCMReportPreview -Report $copy -TitleSuffix " • COPIE $(if($profile -eq 'None'){'COMPLETĂ'}else{'ANONIMIZATĂ'})"
}

function Show-PCMReportPreview {
    param($Report=$null,[string]$TitleSuffix='')
    if(-not $Report){$Report=$script:CurrentReport};if(-not $Report){Show-PCMOperationNotice 'Raport sesiune' 'Nu există încă un audit în memorie.' 'Warning';return}
    $report=$Report;$dark=[bool]$script:DarkTheme;$background=if($dark){'#0F172A'}else{'#F3F6FB'};$surface=if($dark){'#172033'}else{'#FFFFFF'};$foreground=if($dark){'#F8FAFC'}else{'#172033'};$line=if($dark){'#475569'}else{'#DCE4F0'}
    $dialog=New-Object Windows.Window;Set-PCMDialogControls $dialog;$dialog.Title="$($script:OperatorIdentity.DisplayName) • Raport de intervenție$TitleSuffix";$dialog.Owner=$script:Window;$dialog.Width=1160;$dialog.Height=780;$dialog.MinWidth=900;$dialog.MinHeight=620;$dialog.WindowStartupLocation='CenterOwner';$dialog.Background=Brush $background;$dialog.Foreground=Brush $foreground
    $root=New-Object Windows.Controls.Grid;$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='82'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='66'}))
    $header=New-Object Windows.Controls.Border;$header.Background=Brush '#1E3A8A';$header.Padding='20,0';$headerStack=New-Object Windows.Controls.StackPanel;$headerStack.VerticalAlignment='Center';$title=New-Object Windows.Controls.TextBlock;$title.Text="Probleme, dovezi și acțiuni • $($report.ComputerName)";$title.Foreground=Brush '#FFFFFF';$title.FontSize=22;$title.FontWeight='Bold';$subtitle=New-Object Windows.Controls.TextBlock;$subtitle.Text="$($script:OperatorIdentity.DisplayName) • $($report.OverallStatus) • $($report.ToolEdition) v$($report.ToolVersion)";$subtitle.Foreground=Brush '#DBEAFE';$subtitle.Margin='0,5,0,0';$headerStack.Children.Add($title)|Out-Null;$headerStack.Children.Add($subtitle)|Out-Null;$header.Child=$headerStack;$root.Children.Add($header)|Out-Null
    $tabs=New-Object Windows.Controls.TabControl;$tabs.Margin=18;[Windows.Controls.Grid]::SetRow($tabs,1)
    $newTextTab={param([string]$Name,[string]$Text)$tab=New-Object Windows.Controls.TabItem;$tab.Header=$Name;$box=New-Object Windows.Controls.TextBox;$box.Text=$Text;$box.IsReadOnly=$true;$box.AcceptsReturn=$true;$box.TextWrapping='NoWrap';$box.FontFamily='Consolas';$box.FontSize=12.5;$box.VerticalScrollBarVisibility='Hidden';$box.HorizontalScrollBarVisibility='Hidden';$box.BorderThickness=0;$box.Margin=8;$box.Background=Brush $surface;$box.Foreground=Brush $foreground;$tab.Content=$box;$tabs.Items.Add($tab)|Out-Null}
    $summaryText=@("STARE GENERALĂ: $($report.OverallStatus)","PC: $($report.ComputerName)","Profil: $($report.Profile)","Durată audit: $($report.DurationSeconds) secunde","Critice PC: $($report.Metrics.Critical)","Avertizări PC: $($report.Metrics.Warnings)","Scor: $(if($report.Metrics.PSObject.Properties['HealthScore']){$report.Metrics.HealthScore}else{'n/a'})/100",'',"ERORI / LIMITĂRI AUDIT: $(@($report.AuditErrors).Count)",(@($report.AuditErrors)|ForEach-Object{"- $_"}),'',"RAPORTUL CURENT CONȚINE $(@($report.Findings).Count) CONSTATĂRI, $($report.Inventory.Keys.Count) GRUPURI DE DOVEZI ȘI $(@($report.SessionActions).Count) OPERAȚII DE SESIUNE.") -join [Environment]::NewLine;& $newTextTab 'Rezumat' $summaryText
    $newFindingTab={param([string]$Name,[object[]]$Rows)$tab=New-Object Windows.Controls.TabItem;$tab.Header=$Name;$grid=New-Object Windows.Controls.DataGrid;$grid.Tag='FindingGrid';$grid.AutoGenerateColumns=$false;$grid.IsReadOnly=$true;$grid.ItemsSource=@($Rows);$grid.Margin=8;$grid.Background=Brush $surface;$grid.Foreground=Brush $foreground;$grid.BorderBrush=Brush $line;$grid.ToolTip='Dublu-click pentru explicația completă';foreach($info in @(@('Severitate','Severitate','95'),@('Categorie','Categorie','125'),@('Constatare','Constatare','220'),@('Ce s-a găsit','Detalii','1.2*'),@('Verificare / remediere','Recomandare','1.25*'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$grid.Columns.Add($column)|Out-Null};$grid.Add_MouseDoubleClick({if($grid.SelectedItem){Show-PCMFindingDetails $grid.SelectedItem}}.GetNewClosure());$tab.Content=$grid;$tabs.Items.Add($tab)|Out-Null}
    & $newFindingTab 'Constatări PC' @($report.Findings)
    & $newTextTab 'Dovezi găsite' (Format-PCMInventory $report)
    $actionsTab=New-Object Windows.Controls.TabItem;$actionsTab.Header='Operații sesiune';$actionsGrid=New-Object Windows.Controls.DataGrid;$actionsGrid.AutoGenerateColumns=$false;$actionsGrid.IsReadOnly=$true;$actionsGrid.Margin=8;$actionsGrid.ItemsSource=@($report.SessionActions);foreach($info in @(@('Data','Data','150'),@('Operație','Operație','190'),@('Succes','Succes','75'),@('Rezumat','Rezumat','1.1*'),@('Detalii','Detalii','1.5*'))){$column=New-Object Windows.Controls.DataGridTextColumn;$column.Header=$info[0];$column.Binding=New-Object Windows.Data.Binding($info[1]);$column.Width=$info[2];$actionsGrid.Columns.Add($column)|Out-Null};$actionsTab.Content=$actionsGrid;$tabs.Items.Add($actionsTab)|Out-Null
    $newAutoGridTab={param([string]$Name,[object[]]$Rows)$tab=New-Object Windows.Controls.TabItem;$tab.Header=$Name;$grid=New-Object Windows.Controls.DataGrid;$grid.AutoGenerateColumns=$true;$grid.IsReadOnly=$true;$grid.Margin=8;$grid.ItemsSource=@($Rows);$grid.Background=Brush $surface;$grid.Foreground=Brush $foreground;$tab.Content=$grid;$tabs.Items.Add($tab)|Out-Null};if($report.PSObject.Properties['Correlations']){& $newAutoGridTab 'Corelări' @($report.Correlations)};if($report.PSObject.Properties['SessionTimeline']){& $newAutoGridTab 'Timeline unificat' @($report.SessionTimeline)};$root.Children.Add($tabs)|Out-Null
    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $surface;$footer.BorderBrush=Brush $line;$footer.BorderThickness='0,1,0,0';$buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.HorizontalAlignment='Right';$buttons.VerticalAlignment='Center';$exportHtml=New-Object Windows.Controls.Button;$exportHtml.Content='Exportă HTML';$exportPdf=New-Object Windows.Controls.Button;$exportPdf.Content='Exportă PDF';$close=New-Object Windows.Controls.Button;$close.Content='Închide';foreach($button in @($exportHtml,$exportPdf,$close)){Set-PCMDialogButtonStyle $button 120;$buttons.Children.Add($button)|Out-Null};$footer.Child=$buttons;[Windows.Controls.Grid]::SetRow($footer,2);$root.Children.Add($footer)|Out-Null
    $exportHtml.Add_Click({Save-PCMCurrentHtmlReport}.GetNewClosure());$exportPdf.Add_Click({Save-PCMCurrentReport}.GetNewClosure());$close.Add_Click({$dialog.Close()}.GetNewClosure());$dialog.Content=$root;Set-PCMWindowBounds $dialog -Dialog;$dialog.ShowDialog()|Out-Null
}

function Refresh-PCMFindings {
    if (-not $script:CurrentReport) { return }
    # Use a stable identifier, not the translated text displayed by the selector.
    $selected = [string](C 'CmbSeverity').SelectedItem.Tag
    (C 'DgFindings').ItemsSource = @(
        foreach($row in $script:CurrentReport.Findings){
            if($null -ne $row -and (!$selected -or $row.Severitate -eq $selected)){ $row }
        }
    )
    Update-PCMFindingButtons ([bool]$script:Worker)
}
function Refresh-PCMReports { (C 'LstReports').ItemsSource = @(Get-ChildItem $script:ReportsRoot -File -Recurse -ErrorAction SilentlyContinue|Where-Object Extension -in @('.pdf','.html')|Sort-Object LastWriteTime -Descending|Select-Object -First 150|ForEach-Object FullName);$script:ReportsLoaded=$true }
function Refresh-PCMFleet { (C 'DgFleet').ItemsSource = @(Get-PCMMultiComputerSummary $script:ReportsRoot);$script:FleetLoaded=$true }
function Ensure-PCMPageData {
    param([string]$Header)
    switch($Header){
        'Intervenție'{Update-PCMFieldDesk}
        'Utilitare'{if(-not $script:UtilitiesLoaded){Refresh-PCMUtilities}}
        'Integritate'{if(-not $script:HardeningLoaded){Refresh-PCMHardeningView}}
        'Rapoarte'{if(-not $script:ReportsLoaded){Refresh-PCMReports}}
        'Istoric și schimbări'{if(-not $script:FleetLoaded){Refresh-PCMFleet}}
    }
}

function Update-PCMView {
    param($Report)
    $script:CurrentReport = $Report
    if($Report.CompletedAt){
        $completed=[datetime]$Report.CompletedAt
        (C 'LastAudit').Text="AUDIT  /  $($completed.ToString('HH:mm'))"
    }
    (C 'ValHealth').Text = if($Report.Metrics.PSObject.Properties['HealthScore']){"$($Report.Metrics.HealthScore)/100"}else{'—'}
    (C 'ValCritical').Text = [string]$Report.Metrics.Critical
    (C 'ValWarnings').Text = [string]$Report.Metrics.Warnings
    $apps = if ($Report.Metrics.PSObject.Properties['AppUpdates']) { $Report.Metrics.AppUpdates } else { 0 }
    (C 'ValUpdates').Text = "$($Report.Metrics.PendingUpdates) / $apps"
    (C 'ValDisk').Text = "$($Report.Metrics.SystemDriveFreePct)%"
    (C 'ValMemory').Text = "$($Report.Metrics.MemoryUsedPct)%"
    $checklist=if($Report.Metrics.PSObject.Properties['MonthlyChecklist']){"`nChecklist $($Report.Metrics.MonthlyChecklist)"}else{''}
    (C 'ValProfile').Text = "$( [string]$Report.Profile )$checklist"
    (C 'TxtOverallStatus').Text = [string]$Report.OverallStatus
    switch ($Report.OverallStatus) {
        'Critic' { (C 'StatusPill').Background = Brush '#FEE2E2'; (C 'TxtOverallStatus').Foreground = Brush '#991B1B' }
        'Necesită atenție' { (C 'StatusPill').Background = Brush '#FEF3C7'; (C 'TxtOverallStatus').Foreground = Brush '#92400E' }
        default { (C 'StatusPill').Background = Brush '#DCFCE7'; (C 'TxtOverallStatus').Foreground = Brush '#166534' }
    }
    $priority = @($Report.Findings | Where-Object Severitate -ne 'OK' | Select-Object -First 15)
    if ($priority.Count -eq 0) { $priority = @($Report.Findings | Select-Object -First 15) }
    (C 'DgDashboard').ItemsSource = $priority
    Update-PCMNextActionView $Report
    (C 'DgChanges').ItemsSource = @($Report.Changes)
    if($script:WorkflowUi){
        $script:WorkflowUi.Scores.ItemsSource = @(if($Report.PSObject.Properties['HealthAnalysis']){ $Report.HealthAnalysis.Categorii })
        $script:WorkflowUi.Compare.ItemsSource = @(if($Report.PSObject.Properties['BeforeAfter']){ $Report.BeforeAfter.Rows })
    }
    $script:DgAppUpdates.ItemsSource = @($Report.Inventory['Actualizări aplicații - WinGet'])
    $script:VendorSupport=if($Report.PSObject.Properties['VendorSupport']){$Report.VendorSupport}else{@($Report.Inventory['Suport producător'])|Select-Object -First 1}
    if($script:VendorSupport){
        (C 'TxtVendorStatus').Text="$($script:VendorSupport.Producător) $($script:VendorSupport.Model)`nSerie: $($script:VendorSupport.Serie)`nBIOS: $($script:VendorSupport.VersiuneBIOS) ($($script:VendorSupport.DataBIOS)); utilitar: $($script:VendorSupport.UtilitarLocal)"
    }
    $script:VssBaseline=@($Report.Inventory['VSS writers'])
    (C 'TxtVssRecheckStatus').Text="Audit: $(@($script:VssBaseline|Where-Object Clasificare -eq 'Problemă').Count) probleme, $(@($script:VssBaseline|Where-Object Clasificare -eq 'Tranzitoriu').Count) tranzitorii."
    Refresh-PCMFindings
    (C 'TxtInventory').Text = Format-PCMInventory $Report
}

function Get-PCMAuditCompletionPresentation {
    param($Report)

    $auditErrors=if($Report.PSObject.Properties['AuditErrors']){@($Report.AuditErrors|Where-Object{$_})}else{@()}
    $criticalFindings=@($Report.Findings|Where-Object Severitate -eq 'Critic')
    $warningFindings=@($Report.Findings|Where-Object Severitate -eq 'Avertizare')
    $status=switch([string]$Report.OverallStatus){'Critic'{'Audit finalizat • stare critică'}'Necesită atenție'{'Audit finalizat • necesită atenție'}default{'Audit finalizat cu succes'}}
    $statusColor=switch([string]$Report.OverallStatus){'Critic'{'#FCA5A5'}'Necesită atenție'{'#FDE68A'}default{'#86EFAC'}}
    $summaryLines=New-Object 'System.Collections.Generic.List[string]'
    $null=$summaryLines.Add("Stare PC: $($Report.OverallStatus). Critice: $($Report.Metrics.Critical); avertizări: $($Report.Metrics.Warnings); durată: $($Report.DurationSeconds) secunde.")
    if($Report.PSObject.Properties['ScopedAudit'] -and $Report.ScopedAudit){$null=$summaryLines.Add("Audit profilat: $($Report.Profile). Rezultatul descrie numai acoperirea selectată și nu reprezintă un scor global al PC-ului.")}
    if($auditErrors.Count){$null=$summaryLines.Add("$($auditErrors.Count) verificare/verificări nu au putut fi citite. Lista exactă este în fila «Detalii complete».")}
    elseif($criticalFindings.Count){$null=$summaryLines.Add('Execuția auditului a reușit. Starea critică provine din constatările de sistem de mai jos, nu dintr-un crash al aplicației.')}
    else{$null=$summaryLines.Add('Execuția auditului s-a încheiat fără erori tehnice.')}
    $null=$summaryLines.Add('Rezultatul este în memorie și nu a fost salvat.')

    $detailLines=New-Object 'System.Collections.Generic.List[string]'
    $null=$detailLines.Add('REZUMAT EXECUȚIE')
    $null=$detailLines.Add(($summaryLines -join [Environment]::NewLine))
    $null=$detailLines.Add('')
    $null=$detailLines.Add('CONSTATĂRI PRIORITARE')
    $priority=@($criticalFindings+$warningFindings|Select-Object -First 20)
    if($priority.Count){foreach($finding in $priority){$null=$detailLines.Add("[$($finding.Severitate)] $($finding.Categorie): $($finding.Constatare)`r`n  $($finding.Detalii)")}}
    else{$null=$detailLines.Add('Nu există constatări critice sau avertizări.')}
    $null=$detailLines.Add('')
    $null=$detailLines.Add('VERIFICĂRI CARE NU AU PUTUT FI CITITE')
    if($auditErrors.Count){foreach($errorText in $auditErrors){$null=$detailLines.Add("- $errorText")}}
    else{$null=$detailLines.Add('Niciuna.')}

    return [pscustomobject]@{Status=$status;StatusColor=$statusColor;Summary=($summaryLines -join [Environment]::NewLine);Details=($detailLines -join [Environment]::NewLine);AuditErrorCount=$auditErrors.Count;CriticalCount=$criticalFindings.Count}
}

function Complete-PCMAudit {
    param($Output)
    if (@($Output).Count -eq 0) { throw 'Auditul nu a returnat date.' }
    $report = @($Output)[-1]
    if ($script:ImportedSensors.Count) { $report.Inventory['Senzori HWiNFO importați'] = $script:ImportedSensors }
    if ($script:LastPerformance) { $report.Inventory['Ultima monitorizare performanță'] = @($script:LastPerformance) }
    if ($script:LastBenchmark) { $report.Inventory['Ultimul benchmark controlat'] = @($script:LastBenchmark) }


    $report | Add-Member -NotePropertyName SessionActions -NotePropertyValue $script:SessionActions.ToArray() -Force
    $isScoped=[bool]($report.PSObject.Properties['ScopedAudit'] -and $report.ScopedAudit)
    $previous = if($isScoped){$null}else{Find-PCMPreviousReport $script:ReportsRoot $report.ComputerName}
    $workflowPhase=if($script:WorkerContext -and $script:WorkerContext.PSObject.Properties['WorkflowPhase']){[string]$script:WorkerContext.WorkflowPhase}else{''}
    $comparisonBase=if($workflowPhase -eq 'Final' -and $script:WorkflowBaseline){$script:WorkflowBaseline}elseif($script:BeforeActionReport){$script:BeforeActionReport}else{$null}
    if(-not $isScoped){
        $report=Update-PCMHealthAnalysis -Report $report -PreviousReport $(if($previous){$previous.Report}else{$null}) -BeforeReport $comparisonBase
        if ($comparisonBase) {
            $report.Changes = @(Compare-PCMAuditReports $report $comparisonBase)
            $report.PreviousReport = if($workflowPhase -eq 'Final'){'Audit inițial din aceeași sesiune'}else{"Audit înainte de acțiunea $($script:PendingActionId)"}
            $script:BeforeActionReport = $null; $script:PendingActionId = ''
        } elseif ($previous) {
            $report.Changes = @(Compare-PCMAuditReports $report $previous.Report); $report.PreviousReport = "Reports\$($report.ComputerName)\$(Split-Path $previous.Path -Leaf)"
        }
    }else{
        $report.Changes=@();$report.PreviousReport='';$script:BeforeActionReport=$null;$script:PendingActionId=''
    }

    if($workflowPhase -eq 'Baseline'){$script:WorkflowBaseline=$report}
    $report | Add-Member -NotePropertyName ToolEdition -NotePropertyValue $script:Edition -Force
    $report=Update-PCMReportIntelligence -Report $report -SessionEvents $script:SessionEvents.ToArray() -OperatorIdentity $script:OperatorIdentity -SessionId $script:SessionId -Edition $script:Edition -AvailableActionIds @($script:ActionMap.Keys) -LastTriage $script:LastTriage -LastNetworkMonitor $script:LastNetworkMonitor -LastPerformance $script:LastPerformance
    Update-PCMView $report
    $phase=if($script:WorkerContext.FieldPhase){$script:WorkerContext.FieldPhase}else{$workflowPhase}
    if($phase){Set-PCMFieldMeasurement $report $phase}
    elseif($script:FieldDesk.AfterData){Reset-PCMFieldDesk}
    $script:CurrentReportSaved=$false
    $script:LatestReportPath=''
    (C 'TxtLatestReport').Text = "Raport complet generat în memorie — NESALVAT.`r`nÎl poți deschide în aplicație sau exporta HTML / PDF după terminarea operațiilor."
    Set-PCMState $false "Audit finalizat în $($report.DurationSeconds) secunde; raportul complet este disponibil în aplicație."
    $presentation=Get-PCMAuditCompletionPresentation $report;$ui=$script:OperationsUi
    $auditLabel=if($script:WorkerContext -and $script:WorkerContext.Label){[string]$script:WorkerContext.Label}else{'Audit'}
    $ui.Title.Text="$auditLabel finalizat";$ui.Status.Text=$presentation.Status;$ui.Status.Foreground=Brush $presentation.StatusColor;$ui.Progress.IsIndeterminate=$false;$ui.Progress.Value=100
    $ui.Summary.Text=$presentation.Summary;$ui.Details.Text=$presentation.Details;$ui.ExitValue.Text='0';$ui.DurationValue.Text=if([double]$report.DurationSeconds -ge 60){'{0:N1} min' -f ([double]$report.DurationSeconds/60)}else{"$($report.DurationSeconds) sec"};$ui.RestartValue.Text='Nu';$ui.LogValue.Text='—';$ui.LogPath='';$ui.OpenLogButton.IsEnabled=$false;$ui.PostAuditButton.Visibility='Collapsed';$ui.CancelButton.IsEnabled=$false;$ui.Tabs.SelectedIndex=0
    $historyIcon=if($presentation.AuditErrorCount -or $presentation.CriticalCount){'!'}else{'✓'};$ui.History.Items.Insert(0,"[$(Get-Date -Format 'HH:mm:ss')] $historyIcon $auditLabel • $($report.OverallStatus)")
    if($script:WorkflowActive){Complete-PCMWorkflowStep -Success $true -Summary "Audit $workflowPhase finalizat"}
    elseif($script:WorkerContext.FieldPhase){Invoke-PCMNavigateToTab $script:FieldDesk.Tab}
}

function Save-PCMCurrentReport {
    if(-not $script:CurrentReport){Show-PCMOperationNotice 'Export PDF' 'Nu există un audit curent de salvat.' 'Warning';return}
    $metadata=Get-PCMMetadata
    $script:CurrentReport.Intervention=$metadata
    $script:CurrentReport.Inventory['Sesiune mentenanță']=@($metadata)
    $script:CurrentReport.SessionActions=$script:SessionActions.ToArray()
    $script:CurrentReport.ToolEdition=$script:Edition
    $defaultFolder=Join-Path $script:ReportsRoot $script:CurrentReport.ComputerName
    if(-not(Test-Path -LiteralPath $defaultFolder)){$null=New-Item -ItemType Directory -Path $defaultFolder -Force}
    $dialog=New-Object Microsoft.Win32.SaveFileDialog
    $dialog.Filter='PDF (*.pdf)|*.pdf';$dialog.DefaultExt='.pdf';$dialog.AddExtension=$true;$dialog.InitialDirectory=$defaultFolder
    $dialog.FileName="Mentenanta-$($script:CurrentReport.ComputerName)-$(Get-Date -Format 'yyyyMMdd-HHmmss').pdf"
    if(-not $dialog.ShowDialog()){return}
    try{
        Set-PCMState $true 'Generare PDF final în curs...'
        Add-PCMSessionEventLog 'Export' 'Export PDF solicitat' $dialog.FileName 'În curs'
        $script:CurrentReport=Update-PCMReportIntelligence -Report $script:CurrentReport -SessionEvents $script:SessionEvents.ToArray() -OperatorIdentity $script:OperatorIdentity -SessionId $script:SessionId -Edition $script:Edition -AvailableActionIds @($script:ActionMap.Keys) -LastTriage $script:LastTriage -LastNetworkMonitor $script:LastNetworkMonitor -LastPerformance $script:LastPerformance
        $redactionProfile=Get-PCMSelectedRedactionProfileId;$exportReport=Protect-PCMReportForExport -Report $script:CurrentReport -ProfileId $redactionProfile
        $pdf=Export-PCMAuditPdf -Report $exportReport -DestinationPath $dialog.FileName
        $script:CurrentReport|Add-Member -NotePropertyName FinalPdfPath -NotePropertyValue $pdf.Path -Force
        $jsonPath=Save-PCMAuditJson -Report $script:CurrentReport -ReportsRoot $script:ReportsRoot
        $script:LatestReportPath=$pdf.Path
        $script:CurrentReportSaved=$true;$null=Register-PCMFieldSession -ToolRoot $script:ToolRoot -Settings $script:Settings -SessionId $script:SessionId
        (C 'TxtLatestReport').Text="PDF final exportat ($redactionProfile):`r`n$($pdf.Path)`r`n`r`nIstoric tehnic JSON complet:`r`n$jsonPath"
        Refresh-PCMReports;Refresh-PCMFleet
        Set-PCMState $false "PDF final creat ($([math]::Round($pdf.Bytes/1KB)) KB)."
        Show-PCMOperationNotice 'PDF final creat' "Raportul final a fost creat cu succes.`r`n`r`n$($pdf.Path)`r`n`r`nDimensiune: $([math]::Round($pdf.Bytes/1KB)) KB" 'Success'
    }catch{
        Set-PCMState $false "Exportul PDF a eșuat: $($_.Exception.Message)"
        Show-PCMOperationNotice 'Export PDF eșuat' $_.Exception.Message 'Error'
    }
}

function Save-PCMCurrentHtmlReport {
    if(-not $script:CurrentReport){Show-PCMOperationNotice 'Export HTML' 'Nu există un audit curent de salvat.' 'Warning';return}
    $metadata=Get-PCMMetadata;$script:CurrentReport.Intervention=$metadata;$script:CurrentReport.Inventory['Sesiune mentenanță']=@($metadata);$script:CurrentReport.SessionActions=$script:SessionActions.ToArray();$script:CurrentReport.ToolEdition=$script:Edition
    $defaultFolder=Join-Path $script:ReportsRoot $script:CurrentReport.ComputerName;if(-not(Test-Path -LiteralPath $defaultFolder)){New-Item -ItemType Directory -Path $defaultFolder -Force|Out-Null}
    $dialog=New-Object Microsoft.Win32.SaveFileDialog;$dialog.Filter='Raport HTML (*.html)|*.html';$dialog.DefaultExt='.html';$dialog.AddExtension=$true;$dialog.InitialDirectory=$defaultFolder;$dialog.FileName="Raport-$($script:CurrentReport.ComputerName)-$(Get-Date -Format 'yyyyMMdd-HHmmss').html";if(-not $dialog.ShowDialog()){return}
    try{
        Set-PCMState $true 'Generare raport HTML în curs...';Add-PCMSessionEventLog 'Export' 'Export HTML solicitat' $dialog.FileName 'În curs';$script:CurrentReport=Update-PCMReportIntelligence -Report $script:CurrentReport -SessionEvents $script:SessionEvents.ToArray() -OperatorIdentity $script:OperatorIdentity -SessionId $script:SessionId -Edition $script:Edition -AvailableActionIds @($script:ActionMap.Keys) -LastTriage $script:LastTriage -LastNetworkMonitor $script:LastNetworkMonitor -LastPerformance $script:LastPerformance;$redactionProfile=Get-PCMSelectedRedactionProfileId;$exportReport=Protect-PCMReportForExport -Report $script:CurrentReport -ProfileId $redactionProfile;$html=Export-PCMAuditHtml -Report $exportReport -DestinationPath $dialog.FileName;$script:CurrentReport|Add-Member -NotePropertyName FinalHtmlPath -NotePropertyValue $html.Path -Force;$jsonPath=Save-PCMAuditJson -Report $script:CurrentReport -ReportsRoot $script:ReportsRoot;$script:LatestReportPath=$html.Path;$script:CurrentReportSaved=$true;$null=Register-PCMFieldSession -ToolRoot $script:ToolRoot -Settings $script:Settings -SessionId $script:SessionId
        (C 'TxtLatestReport').Text="HTML final exportat ($redactionProfile):`r`n$($html.Path)`r`n`r`nIstoric tehnic JSON complet:`r`n$jsonPath";Refresh-PCMReports;Refresh-PCMFleet;Set-PCMState $false "Raport HTML creat ($([math]::Round($html.Bytes/1KB)) KB).";Show-PCMOperationNotice 'Raport HTML creat' "Raportul standalone poate fi deschis în orice browser.`r`n`r`n$($html.Path)" 'Success'
    }catch{Set-PCMState $false "Exportul HTML a eșuat: $($_.Exception.Message)";Show-PCMOperationNotice 'Export HTML eșuat' $_.Exception.Message 'Error'}
}

function Copy-PCMCurrentSummary {
    if(-not $script:CurrentReport){return}
    $report=$script:CurrentReport
    $issues=@($report.Findings|Where-Object Severitate -in @('Critic','Avertizare')|Select-Object -First 12|ForEach-Object{"[$($_.Severitate)] $($_.Categorie): $($_.Constatare)"})
    $text=@(
        "$($script:OperatorIdentity.DisplayName) • Corevia PC Toolkit $($script:Edition.ToUpperInvariant()) v$script:ToolVersion",
        "PC: $($report.ComputerName)","Profil: $($report.Profile)","Stare: $($report.OverallStatus)",
        "Critice: $($report.Metrics.Critical); Avertizări: $($report.Metrics.Warnings)",
        "Checklist lunar: $(if($report.Metrics.PSObject.Properties['MonthlyChecklist']){$report.Metrics.MonthlyChecklist}else{'n/a'})",'',
        'Priorități:',$issues
    ) -join [Environment]::NewLine
    [Windows.Clipboard]::SetText($text)
    Set-PCMState $false 'Rezumatul auditului a fost copiat în clipboard.'
}

function Add-PCMSessionResult {
    param($Result,[string]$Label)
    $entry = [pscustomobject]@{ Data=Get-Date; Operație=$Label; Succes=$Result.Success; Rezumat=$Result.Summary; Detalii=$Result.Details; Operator=$script:OperatorIdentity.DisplayName; SessionId=$script:SessionId }
    $null = $script:SessionActions.Add($entry)
    Add-PCMSessionEventLog 'Operație' $Label ([string]$Result.Summary) $(if($Result.Success){'OK'}else{'Avertizare'})
    if($script:CurrentReport){
        $script:CurrentReport.SessionActions=$script:SessionActions.ToArray()
        $script:CurrentReportSaved=$false
        (C 'TxtLatestReport').Text='Auditul curent a fost modificat de o operație ulterioară și este NESALVAT.'
    }
    (C 'LstActions').Items.Insert(0,"[$(Get-Date -Format 'HH:mm:ss')] $($Result.Summary)")
}

function Invoke-PCMUtilityLaunch {
    param([Parameter(Mandatory=$true)]$Utility,[switch]$ShowSuccess)
    if($script:Edition -eq 'Lite' -and $Utility.Administrator -eq 'Da'){
        Show-PCMOperationNotice 'Funcție FULL' "$($Utility.Nume) poate solicita drepturi administrative și nu este lansat din LITE." 'Warning'
        return
    }
    try{
        $path=Start-PCMUtility $Utility
        $result=[pscustomobject]@{Success=$true;Summary="$($Utility.Nume) a fost lansat.";Details="Executat de: $($script:OperatorIdentity.DisplayName)`r`nFișier: $path";ExitCode=0;RebootRecommended=$false}
        $log=Write-PCMActionLog -LogsRoot $script:LogsRoot -ActionId "Utility:$($Utility.Id)" -Result $result -Risk 'Verde' -Intervention (Get-PCMMetadata) -Command $path
        $result.Details+="`r`nJurnal Corevia: $log"
        Add-PCMSessionResult $result $Utility.Nume
        if($ShowSuccess){Show-PCMOperationNotice 'Utilitar lansat' "$($Utility.Nume) a fost deschis de $($script:OperatorIdentity.DisplayName).`r`n`r`n$path" 'Success' -NoSwitch}
        return $path
    }catch{
        $failure=[pscustomobject]@{Success=$false;Summary="$($Utility.Nume) nu a putut fi lansat.";Details=$_.Exception.Message;ExitCode=1;RebootRecommended=$false}
        try{$null=Write-PCMActionLog -LogsRoot $script:LogsRoot -ActionId "Utility:$($Utility.Id)" -Result $failure -Risk 'Verde' -Intervention (Get-PCMMetadata) -Command ([string]$Utility.Executabil)}catch{}
        Show-PCMOperationNotice 'Utilitar indisponibil' $_.Exception.Message 'Warning'
    }
}

function Complete-PCMResult {
    param($Output,$Context)
    if (@($Output).Count -eq 0) { throw 'Operația nu a returnat rezultat.' }
    $result = @($Output)[-1]
    if($result.PSObject.Properties['VssWriters']){
        $beforeFailures=@($script:VssBaseline|Where-Object Clasificare -eq 'Problemă').Count
        $beforeTransient=@($script:VssBaseline|Where-Object Clasificare -eq 'Tranzitoriu').Count
        $afterWriters=@($result.VssWriters)
        $afterFailures=@($afterWriters|Where-Object Clasificare -eq 'Problemă').Count
        $afterTransient=@($afterWriters|Where-Object Clasificare -eq 'Tranzitoriu').Count
        $comparison="Audit inițial: $beforeFailures probleme / $beforeTransient tranzitorii. Reverificare: $afterFailures probleme / $afterTransient tranzitorii."
        $result.Details="$comparison`r`n$($result.Details)"
        (C 'TxtVssRecheckStatus').Text=$comparison
        $script:VssBaseline=$afterWriters
        if($script:CurrentReport){
            $script:CurrentReport.Inventory['VSS writers - ultima reverificare']=$afterWriters
            $script:CurrentReport.Inventory['VSS - comparație sesiune']=@([pscustomobject]@{Moment=Get-Date;ÎnainteProbleme=$beforeFailures;ÎnainteTranzitorii=$beforeTransient;AcumProbleme=$afterFailures;AcumTranzitorii=$afterTransient})
        }
    }
    Add-PCMSessionResult $result $Context.Label
    if ($Context.Mode -eq 'Action') {
        $definition = $script:ActionMap[$Context.Id]
        if (-not $definition) { $definition = [pscustomobject]@{ Risk='Verde'; Changes=$false } }
        $commandText=if($Context.PSObject.Properties['Command'] -and $Context.Command){$Context.Command}else{$definition.Command}
        $log = Write-PCMActionLog -LogsRoot $script:LogsRoot -ActionId $Context.Id -Result $result -Risk $definition.Risk -Intervention (Get-PCMMetadata) -Command $commandText -BeforeReport $script:LatestReportPath
    } else {
        $log = Write-PCMActionLog -LogsRoot $script:LogsRoot -ActionId $Context.Label -Result $result -Risk $Context.Risk -Intervention (Get-PCMMetadata) -Command $Context.Command -BeforeReport $script:LatestReportPath
    }
    if ($result.PSObject.Properties['PerformanceSummary']) {
        $script:LastPerformance = $result.PerformanceSummary
        if ($script:CurrentReport) { $script:CurrentReport.Inventory['Ultima monitorizare performanță'] = @($result.PerformanceSummary); Update-PCMView $script:CurrentReport }
    }
    if ($result.PSObject.Properties['BenchmarkSummary']) {
        $script:LastBenchmark = $result.BenchmarkSummary
        if($script:BenchmarkUi){$script:BenchmarkUi.ResultText.Text=$result.Details}
        if ($script:CurrentReport) { $script:CurrentReport.Inventory['Ultimul benchmark controlat'] = @($result.BenchmarkSummary); Update-PCMView $script:CurrentReport }
    }

    if($result.PSObject.Properties['TriageSummary']){$script:LastTriage=$result;$script:TriageUi.Status.Text=$result.Summary;$script:TriageUi.FindingsGrid.ItemsSource=@($result.TriageFindings);$script:TriageUi.EvidenceGrid.ItemsSource=@($result.TriageEvidence);$script:TriageUi.TimelineGrid.ItemsSource=@($result.TriageTimeline);$script:TriageUi.PlanGrid.ItemsSource=@($result.TriageRemediationPlan)}
    if($result.TriageSummary -and $result.TriageSummary.Modul -eq 'PC'){$script:FieldDesk.LastResult=$result}
    if($result.PSObject.Properties['LongMonitorSummary']){$script:LastFieldDiagnostic=$result;$script:FieldUi.MonitorStatus.Text="$($result.Summary)`r`nCPU max $($result.LongMonitorSummary.CPUMax)% • RAM max $($result.LongMonitorSummary.RAMMax)% • Disk max $($result.LongMonitorSummary.DiscBusyMax)%";$script:FieldUi.MonitorGrid.ItemsSource=@($result.LongMonitorSamples)}

    if ($result.PSObject.Properties['Sensors']) {
        $script:ImportedSensors = @($result.Sensors)
        if ($script:CurrentReport) { $script:CurrentReport.Inventory['Senzori HWiNFO importați'] = $script:ImportedSensors; Update-PCMView $script:CurrentReport }
    }
    if($script:CurrentReport){
        $inventoryUpdates=@{
            SmartRows='Diagnostic SMART / NVMe';SensorSummary='Ultima monitorizare termică';PersistenceRows='Audit persistență';BrowserExtensions='Extensii browser';NetworkQuality='Ultimul test calitate rețea';NetworkAuditSummary='Audit rețea - rezumat';NetworkFindings='Audit rețea - constatări';NetworkAdapters='Audit rețea - adaptoare';NetworkConfiguration='Audit rețea - configurație IP și DHCP';NetworkDrivers='Audit rețea - drivere';NetworkAdapterProperties='Audit rețea - bindings și proprietăți adaptor';NetworkServices='Audit rețea - servicii';NetworkProxy='Audit rețea - proxy';NetworkHostsFile='Audit rețea - hosts';NetworkNrpt='Audit rețea - NRPT';NetworkFirewall='Audit rețea - firewall';NetworkEndpoints='Audit rețea - conexiuni și porturi locale';NetworkVpnNat='Audit rețea - VPN și NAT';NetworkSmb='Audit rețea - SMB';NetworkTcpStack='Audit rețea - stack TCP UDP';NetworkPathMtu='Audit rețea - Path MTU';NetworkRoutes='Audit rețea - rute IPv4 IPv6';NetworkNeighbors='Audit rețea - vecini ARP';NetworkNeighborChanges='Audit rețea - schimbări IP-MAC';NetworkDns='Audit rețea - DNS';NetworkWifi='Audit rețea - Wi-Fi';NetworkEvents='Audit rețea - evenimente';NetworkMonitorSummary='Monitorizare rețea - rezumat';NetworkSamples='Monitorizare rețea - eșantioane';NetworkPath='Ultimul traseu de rețea';PathMtu='Ultimul test Path MTU';TcpPortProbe='Ultimul test port TCP';NetworkCapture='Ultima captură Pktmon';CaptureAnalysisSummary='Analiză captură - rezumat';CaptureFindings='Analiză captură - constatări';CaptureExpert='Analiză captură - TShark Expert';NetworkRemediation='Remedieri rețea efectuate';NetworkVerification='Remedieri rețea - verificare după';NetworkBeforeAfter='Remedieri rețea - stare înainte și după';NmapHosts='Topologie / scanare Nmap';IperfSummary='Ultimul test iPerf3';CrashDumps='Analiză crash dump';BugCheckEvents='Evenimente BugCheck';FileTrust='Ultimul fișier verificat';UpdateRows='Verificare versiuni utilitare';TriageSummary='Triere după simptom - rezumat';TriageEvidence='Triere după simptom - dovezi';TriageFindings='Triere după simptom - constatări';TriageTimeline='Triere după simptom - timeline';TriageRemediationPlan='Triere după simptom - plan';PowerSummary='Power și baterie - rezumat';PowerEvidence='Power și baterie - dovezi';PowerBatteries='Power și baterie - baterii';PowerRaw='Power și baterie - date native';PowerReport='Power - raport explicit';IdentitySummary='Identity Domain Entra - rezumat';IdentityEvidence='Identity Domain Entra - dovezi';IdentityRaw='Identity Domain Entra - date native';IdentityRemediation='Remedieri Identity efectuate';WifiSummary='Wi-Fi avansat - rezumat';WifiEvidence='Wi-Fi avansat - dovezi';WifiNetworks='Wi-Fi avansat - rețele';WifiEvents='Wi-Fi avansat - evenimente';WifiRaw='Wi-Fi avansat - date native';WlanReport='WLAN report explicit';LongMonitorSummary='Monitorizare lungă - rezumat';LongMonitorSamples='Monitorizare lungă - eșantioane';LongMonitorTopProcesses='Monitorizare lungă - procese dominante';LongMonitorFindings='Monitorizare lungă - constatări';LongMonitorTimeline='Monitorizare lungă - timeline';ProcmonSummary='Captură Procmon explicită';ProcDumpSummary='Trigger ProcDump explicit';TlsEndpoint='Ultimul endpoint TLS';ExposureSummary='CISA KEV - rezumat';ExposureMatches='CISA KEV - potriviri potențiale';PrintRemediation='Remedieri imprimare efectuate';RemoteEndpointSummary='Endpoint remote - rezumat';RemoteEndpointPorts='Endpoint remote - porturi';RemoteEndpointInventory='Endpoint remote - inventar';SwitchSummary='Switch Inspector - rezumat';SwitchFindings='Switch Inspector - constatări';SwitchEvidence='Switch Inspector - dovezi';SwitchPortCounters='Switch Inspector - porturi cu erori';SwitchMacTable='Switch Inspector - tabel MAC';SwitchVlans='Switch Inspector - VLAN';SwitchPoe='Switch Inspector - PoE';SwitchRaw='Switch Inspector - CLI read-only';TopologySummary='OPS LAB - topologie rezumat';TopologyNodes='OPS LAB - topologie noduri';TopologyLinks='OPS LAB - topologie legături';TopologyFindings='OPS LAB - topologie constatări';TopologyChanges='OPS LAB - topologie schimbări';TopologyDiscovery='OPS LAB - discovery local dispozitive';SnmpSummary='OPS LAB - SNMP rezumat';SnmpSystem='OPS LAB - SNMP sistem';SnmpInterfaces='OPS LAB - SNMP interfețe';SnmpPhysicalInventory='OPS LAB - SNMP componente ENTITY-MIB';SnmpSensors='OPS LAB - SNMP senzori';SnmpPoe='OPS LAB - SNMP PoE';SnmpFindings='OPS LAB - SNMP constatări';RecorderSummary='OPS LAB - Incident Recorder rezumat';RecorderSamples='OPS LAB - Incident Recorder eșantioane';RecorderFindings='OPS LAB - Incident Recorder constatări';RecorderTopProcesses='OPS LAB - Incident Recorder procese';RecorderEvents='OPS LAB - Incident Recorder evenimente';PlaybookSummary='OPS LAB - Playbook rezumat';PlaybookSteps='OPS LAB - Playbook pași';PlaybookFindings='OPS LAB - Playbook constatări';VaultSummary='OPS LAB - Offline Vault rezumat';VaultPackages='OPS LAB - Offline Vault pachete';ComparisonSummary='OPS LAB - comparație rezumat';ComparisonRows='OPS LAB - comparație intervenții'
        }
        foreach($propertyName in $inventoryUpdates.Keys){if($result.PSObject.Properties[$propertyName] -and $null -ne $result.$propertyName){$section=$inventoryUpdates[$propertyName];if($propertyName -in @('NetworkRemediation','NetworkVerification','NetworkBeforeAfter','IdentityRemediation','PrintRemediation','PowerReport','WlanReport','ProcmonSummary','ProcDumpSummary')){$script:CurrentReport.Inventory[$section]=@($script:CurrentReport.Inventory[$section])+@($result.$propertyName)}else{$script:CurrentReport.Inventory[$section]=@($result.$propertyName)}}}
        if($result.PSObject.Properties['TracePath'] -and $result.TracePath){$script:CurrentReport.Inventory['Captură WPR / ETW']=@([pscustomobject]@{Data=Get-Date;Fișier=$result.TracePath;Observație='Fișier ETL creat explicit de operator în Logs.'})}
        $script:CurrentReport=Update-PCMReportIntelligence -Report $script:CurrentReport -SessionEvents $script:SessionEvents.ToArray() -OperatorIdentity $script:OperatorIdentity -SessionId $script:SessionId -Edition $script:Edition -AvailableActionIds @($script:ActionMap.Keys) -LastTriage $script:LastTriage -LastNetworkMonitor $script:LastNetworkMonitor -LastPerformance $script:LastPerformance
        $script:CurrentReportSaved=$false
        Update-PCMView $script:CurrentReport
    }
    if($result.PSObject.Properties['FileTrust']){$script:LastFileTrust=$result.FileTrust;$script:SecurityUi.CopyHashButton.IsEnabled=[bool]$result.FileTrust.SHA256;$script:SecurityUi.OpenVirusTotalButton.IsEnabled=[bool]$result.FileTrust.SHA256}
    if($result.PSObject.Properties['UtilityId']){
        $script:IntegrationStatus=Get-PCMIntegrationStatus $script:ToolRoot
        Refresh-PCMUtilities
    }
    if($Context.Mode -eq 'Hardening'){Refresh-PCMUtilities;Refresh-PCMHardeningView}
    Set-PCMState $false $result.Summary
    $canCompare = $Context.Mode -eq 'Action' -and $definition.Changes -and $script:CurrentReport
    Show-PCMOperationResult -Result $result -Context $Context -LogPath $log -CanCompare $canCompare
    if($script:WorkflowActive){Complete-PCMWorkflowStep -Success ([bool]$result.Success) -Summary ([string]$result.Summary)}
    if($Context.FieldDesk){Invoke-PCMNavigateToTab $script:FieldDesk.Tab}
}

function Show-PCMWorkflowPreview {
    param([ValidateSet('Rapid','Complet','Stabilitate','Stocare','Securitate','Performanta')][string]$Profile,[object[]]$Steps)
    $optional=@();foreach($id in $script:WorkflowUi.Optional.Keys){if([bool]$script:WorkflowUi.Optional[$id].IsChecked){$optional+=$id}}
    $steps=if($Steps){@($Steps)}else{@(Get-PCMWorkflowDefinition -Profile $Profile -Edition $script:Edition -OptionalActionIds $optional -OfflineMode:$script:OfflineMode)};$estimate=Get-PCMWorkflowEstimate $steps
    $script:WorkflowUi.Queue.ItemsSource=$steps;$script:WorkflowUi.State.Text="Profil $Profile • $($estimate.Pași) pași • estimare maximă aproximativă $($estimate.Minute) minute. Operațiile suplimentare lungi pot depăși estimarea."
    Invoke-PCMNavigateToTab $script:WorkflowUi.Tab
    return $steps
}

function Show-PCMWorkflowConfigurationDialog {
    param([ValidateSet('Rapid','Complet','Stabilitate','Stocare','Securitate','Performanta')][string]$InitialProfile='Complet')
    $dark=[bool]$script:DarkTheme;$surface=if($dark){'#07111F'}else{'#EAF1F7'};$card=if($dark){'#0B1728'}else{'#FFFFFF'};$text=if($dark){'#EAF8FF'}else{'#07162D'};$muted=if($dark){'#91B8CE'}else{'#52708B'};$line=if($dark){'#1F4E70'}else{'#AFC9DB'}
    $dialog=New-Object Windows.Window;Set-PCMDialogControls $dialog;$dialog.Title='Corevia PC Toolkit • Configurare mentenanță';$dialog.Owner=$script:Window;$dialog.Width=940;$dialog.Height=760;$dialog.MinWidth=820;$dialog.MinHeight=640;$dialog.WindowStartupLocation='CenterOwner';$dialog.Background=Brush $surface;$dialog.Foreground=Brush $text;$dialog.ShowInTaskbar=$false;$dialog.Tag=$null
    $root=New-Object Windows.Controls.Grid;$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='92'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='Auto'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='*'}));$root.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition -Property @{Height='76'}))
    $header=New-Object Windows.Controls.Border;$header.Background=$script:Window.FindResource('HeaderGradient');$header.Padding='24,0';$head=New-Object Windows.Controls.StackPanel;$head.VerticalAlignment='Center';$title=New-Object Windows.Controls.TextBlock;$title.Text='CONFIGUREAZĂ MISIUNEA DE MENTENANȚĂ';$title.Foreground=Brush '#FFFFFF';$title.FontSize=22;$title.FontWeight='Bold';$sub=New-Object Windows.Controls.TextBlock;$sub.Text='Fiecare pas este vizibil înainte de pornire. Debifează orice verificare sau operație pe care nu o dorești.';$sub.Foreground=Brush '#A9E7FF';$sub.Margin='0,5,0,0';$head.Children.Add($title)|Out-Null;$head.Children.Add($sub)|Out-Null;$header.Child=$head;$root.Children.Add($header)|Out-Null
    $profileBar=New-Object Windows.Controls.Border;$profileBar.Background=Brush $card;$profileBar.BorderBrush=Brush $line;$profileBar.BorderThickness='0,0,0,1';$profileBar.Padding='20,12';[Windows.Controls.Grid]::SetRow($profileBar,1);$profileWrap=New-Object Windows.Controls.WrapPanel;$profileLabel=New-Object Windows.Controls.TextBlock;$profileLabel.Text='TIP FLUX:';$profileLabel.FontFamily='Cascadia Mono, Consolas';$profileLabel.FontWeight='Bold';$profileLabel.Foreground=Brush $muted;$profileLabel.VerticalAlignment='Center';$profileLabel.Margin='0,0,8,8';$profileBox=New-Object Windows.Controls.ComboBox;$profileBox.Width=245;$profileBox.DisplayMemberPath='Nume';foreach($profile in @(Get-PCMWorkflowProfiles)){$profileBox.Items.Add($profile)|Out-Null};for($i=0;$i -lt $profileBox.Items.Count;$i++){if([string]$profileBox.Items[$i].Id -eq $InitialProfile){$profileBox.SelectedIndex=$i;break}};$estimateText=New-Object Windows.Controls.TextBlock;$estimateText.VerticalAlignment='Center';$estimateText.Foreground=Brush '#087FCA';$estimateText.FontWeight='Bold';$estimateText.Margin='14,0,0,8';foreach($control in @($profileLabel,$profileBox,$estimateText)){$profileWrap.Children.Add($control)|Out-Null};$profileBar.Child=$profileWrap;$root.Children.Add($profileBar)|Out-Null
    $scroll=New-Object Windows.Controls.ScrollViewer;$scroll.VerticalScrollBarVisibility='Auto';$stepStack=New-Object Windows.Controls.StackPanel;$stepStack.Margin='20,16,20,8';$scroll.Content=$stepStack;[Windows.Controls.Grid]::SetRow($scroll,2);$root.Children.Add($scroll)|Out-Null
    $checks=New-Object 'System.Collections.Generic.List[object]';$allOptional=@('SfcScan','DismRestoreHealth','ComponentCleanup','DefenderFullScan','OptimizeSystemDrive')
    $rebuild={
        $stepStack.Children.Clear();$checks.Clear();$selectedProfile=[string]$profileBox.SelectedItem.Id;$base=@(Get-PCMWorkflowDefinition -Profile $selectedProfile -Edition $script:Edition -OfflineMode:$script:OfflineMode);$baseIds=@($base.Id);$all=@(Get-PCMWorkflowDefinition -Profile $selectedProfile -Edition $script:Edition -OptionalActionIds $allOptional -OfflineMode:$script:OfflineMode)
        foreach($step in $all){$row=New-Object Windows.Controls.Border;$row.Background=Brush $card;$row.BorderBrush=Brush $(switch($step.Risc){'Roșu'{'#E44757'}'Portocaliu'{'#F59E0B'}default{$line}});$row.BorderThickness='1,1,1,1';$row.CornerRadius=3;$row.Padding='12,9';$row.Margin='0,0,0,7';$grid=New-Object Windows.Controls.Grid;$grid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$grid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$grid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$check=New-Object Windows.Controls.CheckBox;$check.IsChecked=($baseIds -contains [string]$step.Id -or ($script:WorkflowUi.Optional.ContainsKey([string]$step.Id) -and [bool]$script:WorkflowUi.Optional[[string]$step.Id].IsChecked));$check.VerticalAlignment='Center';$check.Margin='0,0,12,0';if([string]$step.Id -eq 'AuditBaseline'){$check.IsChecked=$true;$check.IsEnabled=$false;$check.ToolTip='Auditul inițial este necesar pentru un flux documentat.'};$labels=New-Object Windows.Controls.StackPanel;[Windows.Controls.Grid]::SetColumn($labels,1);$name=New-Object Windows.Controls.TextBlock;$name.Text=[string]$step.Pas;$name.FontWeight='Bold';$name.FontSize=14;$name.Foreground=Brush $text;$desc=New-Object Windows.Controls.TextBlock;$desc.Text=[string]$step.Descriere;$desc.TextWrapping='Wrap';$desc.Foreground=Brush $muted;$desc.Margin='0,3,12,0';$labels.Children.Add($name)|Out-Null;$labels.Children.Add($desc)|Out-Null;$risk=New-Object Windows.Controls.TextBlock;$risk.Text="$($step.Risc.ToUpperInvariant()) // ~$([math]::Ceiling($step.DuratăEstimatăSecunde/60)) MIN";$risk.FontFamily='Cascadia Mono, Consolas';$risk.FontSize=10;$risk.FontWeight='Bold';$risk.Foreground=Brush $(switch($step.Risc){'Roșu'{'#E44757'}'Portocaliu'{'#D97706'}default{'#0F766E'}});$risk.VerticalAlignment='Center';[Windows.Controls.Grid]::SetColumn($risk,2);$grid.Children.Add($check)|Out-Null;$grid.Children.Add($labels)|Out-Null;$grid.Children.Add($risk)|Out-Null;$row.Child=$grid;$stepStack.Children.Add($row)|Out-Null;$checks.Add([pscustomobject]@{Check=$check;Step=$step})|Out-Null}
        $estimate=Get-PCMWorkflowEstimate @($checks|Where-Object{$_.Check.IsChecked}|ForEach-Object Step);$estimateText.Text="$($estimate.Pași) PAȘI // APROX. $($estimate.Minute) MIN";foreach($entry in $checks){$entry.Check.Add_Checked({$selected=@($checks|Where-Object{$_.Check.IsChecked}|ForEach-Object Step);$e=Get-PCMWorkflowEstimate $selected;$estimateText.Text="$($e.Pași) PAȘI // APROX. $($e.Minute) MIN"}.GetNewClosure());$entry.Check.Add_Unchecked({$selected=@($checks|Where-Object{$_.Check.IsChecked}|ForEach-Object Step);$e=Get-PCMWorkflowEstimate $selected;$estimateText.Text="$($e.Pași) PAȘI // APROX. $($e.Minute) MIN"}.GetNewClosure())}
    }.GetNewClosure()
    $footer=New-Object Windows.Controls.Border;$footer.Background=Brush $card;$footer.BorderBrush=Brush $line;$footer.BorderThickness='0,1,0,0';[Windows.Controls.Grid]::SetRow($footer,3);$footerGrid=New-Object Windows.Controls.Grid;$footerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='*'}));$footerGrid.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{Width='Auto'}));$note=New-Object Windows.Controls.TextBlock;$note.Text='Roșu cere backup + fereastră aprobate. Nimic nu se exportă automat.';$note.Foreground=Brush $muted;$note.Margin='20,0';$note.VerticalAlignment='Center';$footerGrid.Children.Add($note)|Out-Null;$buttons=New-Object Windows.Controls.StackPanel;$buttons.Orientation='Horizontal';$buttons.Margin='0,0,18,0';$buttons.VerticalAlignment='Center';[Windows.Controls.Grid]::SetColumn($buttons,1);$cancel=New-Object Windows.Controls.Button;$cancel.Content='Anulează';Set-PCMDialogButtonStyle $cancel 110 '0,0,10,0';$run=New-Object Windows.Controls.Button;$run.Content='▶ PORNEȘTE SELECȚIA';Set-PCMDialogButtonStyle $run 190 '0';$run.Background=Brush '#0F766E';$run.Foreground=Brush '#FFFFFF';$run.BorderBrush=Brush '#5EEAD4';$buttons.Children.Add($cancel)|Out-Null;$buttons.Children.Add($run)|Out-Null;$footerGrid.Children.Add($buttons)|Out-Null;$footer.Child=$footerGrid;$root.Children.Add($footer)|Out-Null
    $profileBox.Add_SelectionChanged({& $rebuild}.GetNewClosure());$cancel.Add_Click({$dialog.Close()}.GetNewClosure());$run.Add_Click({$selected=@($checks|Where-Object{$_.Check.IsChecked}|ForEach-Object Step);if($selected.Count -lt 2){$note.Text='Selectează cel puțin auditul inițial și încă un pas.';$note.Foreground=Brush '#E44757';return};$dialog.Tag=[pscustomobject]@{Profile=[string]$profileBox.SelectedItem.Id;Steps=$selected};$dialog.Close()}.GetNewClosure());$dialog.Content=$root;& $rebuild;Set-PCMWindowBounds $dialog -Dialog;$dialog.ShowDialog()|Out-Null;return $dialog.Tag
}

function Start-PCMWorkflow {
    param([ValidateSet('Rapid','Complet','Stabilitate','Stocare','Securitate','Performanta')][string]$Profile)
    if($script:Worker){Show-PCMOperationNotice 'Operație ocupată' 'O altă operație este deja în curs. Oprește-o sau așteaptă finalizarea.' 'Warning';return}
    $configuration=Show-PCMWorkflowConfigurationDialog $Profile;if(-not $configuration){return};$Profile=[string]$configuration.Profile;$steps=@(Show-PCMWorkflowPreview -Profile $Profile -Steps @($configuration.Steps));if(-not $steps){return}
    if($script:CurrentReport -and -not $script:CurrentReportSaved){if(-not(Show-PCMConfirmDialog 'Înlocuiești auditul nesalvat?' 'Fluxul ghidat începe cu un audit nou. Rezultatul curent din memorie va fi înlocuit și nu a fost exportat.' 'Începe fluxul')){return}}
    $red=@($steps|Where-Object Risc -eq 'Roșu')
    if($red.Count -and (-not (C 'ChkBackupVerified').IsChecked -or -not (C 'ChkMaintenanceApproved').IsChecked)){Show-PCMOperationNotice 'Confirmări necesare' 'Ai selectat operații roșii. Bifează „Backup verificat manual” și „Fereastră de mentenanță aprobată” în fila Acțiuni.' 'Warning';return}
    $message="Profil: $Profile`r`nPași: $($steps.Count)`r`nMod: $($script:Edition.ToUpperInvariant())$(if($script:OfflineMode){' / OFFLINE'}else{''})`r`n`r`nOperațiile roșii selectate: $(if($red.Count){$red.Pas -join ', '}else{'niciuna'}).`r`nNu se instalează Windows Update, nu se face Upgrade All și nu se exportă nimic automat."
    if(-not(Show-PCMConfirmDialog 'Pornești mentenanța ghidată?' $message 'Pornește' '#1E3A8A')){return}
    $script:SessionActions.Clear();(C 'LstActions').Items.Clear();$script:WorkflowQueue=$steps;$script:WorkflowIndex=-1;$script:WorkflowBaseline=$null;$script:WorkflowActive=$true;$script:WorkflowAdvancePending=$false;$script:WorkflowUi.Queue.ItemsSource=$script:WorkflowQueue;$script:WorkflowUi.State.Text="Flux $Profile pornit. Rezultatele rămân în memorie până la exportul HTML/PDF.";(C 'MainTabs').SelectedItem=$script:WorkflowUi.Tab
    Continue-PCMWorkflow
}

function Complete-PCMWorkflowStep {
    param([bool]$Success,[string]$Summary)
    if(-not $script:WorkflowActive -or $script:WorkflowIndex -lt 0 -or $script:WorkflowIndex -ge @($script:WorkflowQueue).Count){return}
    $step=$script:WorkflowQueue[$script:WorkflowIndex];$step.Stare=if($Success){'Finalizat'}else{'Atenție'};$step.Rezultat=$Summary;$script:WorkflowUi.Queue.Items.Refresh();$script:WorkflowUi.State.Text="Pas $($script:WorkflowIndex+1)/$($script:WorkflowQueue.Count): $($step.Pas) - $($step.Stare).";$script:WorkflowAdvancePending=$true
}

function Continue-PCMWorkflow {
    if(-not $script:WorkflowActive -or $script:Worker){return}
    $script:WorkflowAdvancePending=$false;$script:WorkflowIndex++
    if($script:WorkflowIndex -ge @($script:WorkflowQueue).Count){$script:WorkflowActive=$false;Update-PCMFieldDesk;$script:WorkflowUi.State.Text='Mentenanța ghidată s-a încheiat. Revizuiește raportul în aplicație și exportă HTML/PDF numai dacă dorești să-l păstrezi.';Set-PCMState $false 'Mentenanța ghidată s-a încheiat; raportul este în memorie și nesalvat.';return}
    $step=$script:WorkflowQueue[$script:WorkflowIndex];$step.Stare='În curs';$script:WorkflowUi.Queue.Items.Refresh();$script:WorkflowUi.Queue.SelectedItem=$step;$script:WorkflowUi.Queue.ScrollIntoView($step);$script:WorkflowUi.State.Text="Pas $($script:WorkflowIndex+1)/$($script:WorkflowQueue.Count): $($step.Pas)"
    $context=[pscustomobject]@{Mode=$step.Mode;Id=$step.Id;Label=$step.Pas;Risk=$step.Risc;Command=$step.Id;Message="Flux ghidat: $($step.Pas)...";ExpectedSeconds=$step.DuratăEstimatăSecunde;Workflow=$true;WorkflowPhase=$step.Fază}
    switch($step.Mode){
        'Audit'{Start-PCMWorker 'Audit' $context {param($BasePath,$ExtendedPath,$VendorPath,$Profile,$Metadata,$Edition,$Offline,$ToolRoot). $BasePath;. $VendorPath;. $ExtendedPath;$report=Invoke-PCMAudit -OfflineMode:$Offline;$report=Invoke-PCMExtendedAudit $report $Profile $Metadata -OfflineMode:$Offline;$report|Add-Member -NotePropertyName ToolEdition -NotePropertyValue $Edition -Force;. (Join-Path $ToolRoot 'Core\FieldService.ps1');$report|Add-Member -NotePropertyName FieldMiBps -NotePropertyValue (Measure-PCMFieldThroughput) -Force;$report.CompletedAt=Get-Date;. (Join-Path $ToolRoot 'Core\ServiceHistory.ps1');$report.Inventory['Corelare locală']=@(Get-CoreviaHistory $report (Join-Path $ToolRoot 'Reports'));$report.DurationSeconds=[math]::Round(((Get-Date)-[datetime]$report.StartedAt).TotalSeconds,1);$report} @($script:Paths.Audit,$script:Paths.Extended,$script:Paths.Vendor,(Get-PCMMetadata).Profile,(Get-PCMMetadata),$script:Edition,$script:OfflineMode,$script:ToolRoot)}
        'Action'{Start-PCMWorker 'Action' $context {param($Path,$ActionId,$Edition). $Path;Invoke-PCMAction $ActionId -Edition $Edition} @($script:Paths.Actions,$step.Id,$script:Edition)}
        'Performance'{Start-PCMWorker 'Performance' $context {param($Path,$Duration,$Root). $Path;Invoke-PCMPerformanceCapture -DurationMinutes $Duration -ToolRoot $Root} @($script:Paths.Performance,1,$script:ToolRoot)}
        'Diagnostic'{if($step.Id -eq 'SmartDiagnostics'){Start-PCMWorker 'Diagnostic' $context {param($Path,$Root). $Path;Invoke-PCMSmartDiagnostics $Root} @($script:Paths.Diagnostic,$script:ToolRoot)}else{Start-PCMWorker 'Diagnostic' $context {param($Path,$Root). $Path;Invoke-PCMThermalMonitor -ToolRoot $Root -DurationSeconds 60} @($script:Paths.Diagnostic,$script:ToolRoot)}}
        'Security'{Start-PCMWorker 'Security' $context {param($Path). $Path;Invoke-PCMPersistenceAudit} @($script:Paths.Security)}

    }
}

$script:StopHandle=$null
$script:CloseAfterStop=$false
$script:CompletingOperation=$false

function Request-PCMStop([ValidateSet('Operator','Watchdog')][string]$Reason='Operator'){
    if(-not $script:Worker -or $script:CompletingOperation){return $false}
    if($script:StopHandle){return $true}
    if($script:Handle.IsCompleted){$script:CancelAfterStep=$true;return $true}
    try{
        $script:StopHandle=$script:Worker.BeginStop($null,$null)
    }catch{
        if($script:Handle.IsCompleted){$script:CancelAfterStep=$true;return $true}
        (C 'TxtFooter').Text="Nu am putut solicita oprirea: $($_.Exception.Message)"
        return $false
    }
    $script:StopReason=$Reason
    $script:WorkflowAdvancePending=$false
    (C 'BtnGlobalCancel').IsEnabled=$false
    $script:OperationsUi.CancelButton.IsEnabled=$false
    $script:OperationsUi.Status.Text='Se oprește…'
    (C 'TxtGlobalEta').Text='Se oprește…'
    (C 'TxtFooter').Text='Se încheie operația. Așteaptă înainte să începi alta.'
    return $true
}

function Stop-PCMCurrentOperation {
    if(-not $script:Worker -or $script:StopHandle -or $script:CompletingOperation){return}
    # A modal prompt pumps dispatcher events. Do not advance to another step underneath it.
    $script:Timer.Stop()
    try {
        if(Show-PCMConfirmDialog 'Oprești operația?' 'Rezultatul parțial nu va intra în raport. Oprirea nu anulează modificările deja efectuate.' 'Oprește' '#B91C1C'){
            $null=Request-PCMStop
        }
    } finally { $script:Timer.Start() }
}

function Clear-PCMWorker {
    $worker=$script:Worker
    $script:Worker=$null
    $script:Handle=$null
    $script:WorkerContext=$null
    $script:StopHandle=$null
    $script:CompletingOperation=$false
    if($worker){try{$worker.Dispose()}catch{Write-Warning $_.Exception.Message}}
    Update-PCMFieldDesk
}

function Complete-PCMStop {
    $expired=$script:WorkerContext
    $reason=$script:StopReason
    try{$script:Worker.EndStop($script:StopHandle)}catch{Write-Warning $_.Exception.Message}
    try{$null=$script:Worker.EndInvoke($script:Handle)}catch [Management.Automation.PipelineStoppedException]{}catch{Write-Warning $_.Exception.Message}
    Clear-PCMWorker
    if($script:WorkflowActive -and $script:WorkflowIndex -ge 0 -and $script:WorkflowIndex -lt $script:WorkflowQueue.Count){
        $script:WorkflowQueue[$script:WorkflowIndex].Stare='Oprit'
        $script:WorkflowUi.Queue.Items.Refresh()
    }
    $script:WorkflowActive=$false
    $script:WorkflowAdvancePending=$false
    if($reason -eq 'Watchdog'){
            $timeoutError=New-Object TimeoutException -ArgumentList ("Operația read-only a depășit limita de siguranță de $([int]$expired.HardTimeoutSeconds) secunde.")
            $path=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $timeoutError -Stage 'Watchdog' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion
            Add-PCMSessionEventLog 'Watchdog' ([string]$expired.Label) $timeoutError.Message 'Avertizare';Set-PCMState $false $timeoutError.Message
            $script:OperationsUi.Title.Text=[string]$expired.Label;$script:OperationsUi.Status.Text='Oprit de watchdog';$script:OperationsUi.Summary.Text="$($timeoutError.Message)`r`nJurnal: $path";$script:OperationsUi.LogPath=$path;$script:OperationsUi.OpenLogButton.IsEnabled=$true
            if($script:Settings.EnableRetry -and $script:LastWorkerDescriptor -and [int]$script:LastWorkerDescriptor.RetriesRemaining -gt 0){$script:OperationsUi.ContinueTarget=[pscustomobject]@{Type='Retry';Descriptor=$script:LastWorkerDescriptor};$script:OperationsUi.ContinueButton.Content='↻ Reîncearcă operația';$script:OperationsUi.ContinueButton.Visibility='Visible'}
    }else{
        Set-PCMState $false 'Operația a fost oprită.'
        Add-PCMSessionEventLog 'Anulare' ([string]$expired.Label) 'Oprită explicit de operator.' 'Avertizare'
        Show-PCMOperationNotice 'Operație oprită' 'Rezultatul parțial nu a fost adăugat în raport.' 'Warning'
        $script:OperationsUi.Status.Text='Oprită'
    }
}

$script:Timer = New-Object Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(250)
$script:Timer.Add_Tick({
    if($script:StopHandle){
        if(-not $script:StopHandle.IsCompleted -or -not $script:Handle.IsCompleted){return}
        $script:Timer.Stop()
        try{Complete-PCMStop}finally{
            if($script:CloseAfterStop){$script:CloseAfterStop=$false;$script:Window.Close()}
        }
        return
    }
    Update-PCMOperationProgress
    if($script:Handle -and -not $script:Handle.IsCompleted -and $script:WorkerContext -and [int]$script:WorkerContext.HardTimeoutSeconds -gt 0){
        $elapsed=((Get-Date)-[datetime]$script:WorkerContext.StartedAt).TotalSeconds
        if($elapsed -gt [int]$script:WorkerContext.HardTimeoutSeconds){$null=Request-PCMStop 'Watchdog';return}
    }
    if (-not $script:Handle -or -not $script:Handle.IsCompleted) { return }
    $script:CompletingOperation=$true
    $script:Timer.Stop(); $context = $script:WorkerContext
    try {
        $output = $script:Worker.EndInvoke($script:Handle)
        if ($script:Worker.HadErrors) {
            $workerError = ($script:Worker.Streams.Error | ForEach-Object ToString) -join "`r`n"
            if ($workerError) { throw $workerError }
        }
        if ($context.Mode -eq 'Audit') { Complete-PCMAudit $output } else { Complete-PCMResult $output $context }
    } catch {
        Register-DeskError96 $_
        $path = Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'Worker' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion
        Add-PCMSessionEventLog 'Eroare' $(if($context){[string]$context.Label}else{'Worker'}) $_.Exception.Message 'Critic'
        Set-PCMState $false "Operația a eșuat: $($_.Exception.Message)"
        Show-PCMOperationNotice 'Operația a eșuat' "$($_.Exception.Message)`r`n`r`nJurnal: $path" 'Error'
        $script:OperationsUi.Status.Text='Eșuată'
        if($script:Settings.EnableRetry -and $script:LastWorkerDescriptor -and [int]$script:LastWorkerDescriptor.RetriesRemaining -gt 0){$script:OperationsUi.ContinueTarget=[pscustomobject]@{Type='Retry';Descriptor=$script:LastWorkerDescriptor};$script:OperationsUi.ContinueButton.Content='↻ Reîncearcă operația';$script:OperationsUi.ContinueButton.Visibility='Visible'}
        if($script:WorkflowActive){Complete-PCMWorkflowStep -Success $false -Summary $_.Exception.Message}
    } finally {
        Clear-PCMWorker
        if($script:CancelAfterStep){
            $script:CancelAfterStep=$false
            $script:WorkflowAdvancePending=$false
            if($script:WorkflowActive){
                $script:WorkflowActive=$false
                for($i=$script:WorkflowIndex+1;$i -lt $script:WorkflowQueue.Count;$i++){$script:WorkflowQueue[$i].Stare='Omis'}
                $script:WorkflowUi.Queue.Items.Refresh()
                $script:WorkflowUi.State.Text='Flux oprit după ultimul pas încheiat.'
                Update-PCMFieldDesk
            }
            if($script:CloseAfterStop){$script:CloseAfterStop=$false;$script:Window.Close()}
        }elseif($script:WorkflowAdvancePending){Continue-PCMWorkflow}
    }
})

function Start-PCMWorker {
    param([string]$Mode,$Context,[scriptblock]$Block,[object[]]$Arguments,[int]$RetriesRemaining=1)
    if ($script:Worker) { Show-PCMOperationNotice 'Operație ocupată' 'O altă operație este deja în curs. Așteaptă finalizarea sau folosește Oprește.' 'Warning' -NoSwitch; return }
    $Context|Add-Member -NotePropertyName StartedAt -NotePropertyValue (Get-Date) -Force
    $hardTimeout=Get-PCMWorkerTimeoutSeconds -Context $Context -Settings $script:Settings;$Context|Add-Member -NotePropertyName HardTimeoutSeconds -NotePropertyValue $hardTimeout -Force
    $script:LastWorkerDescriptor=if($Mode -notmatch 'Snmp|OpsLab' -and $Context.Command -notmatch 'Snmp|Password|Community' -and $Context.Risk -eq 'Verde'){[pscustomobject]@{Mode=$Mode;Context=$Context;Block=$Block;Arguments=@($Arguments);RetriesRemaining=$RetriesRemaining}}
    Add-PCMSessionEventLog 'Pornire operație' $(if($Context.Label){[string]$Context.Label}else{$Mode}) "Comandă/motor: $($Context.Command); watchdog: $(if($hardTimeout){"$hardTimeout sec"}else{'dezactivat'})" 'În curs'
    try {
    Set-PCMState $true $Context.Message
    $script:WorkerContext=$Context; $script:Worker=[PowerShell]::Create()
    $label=if($Context.PSObject.Properties['Label']){$Context.Label}else{'Audit extins'}
    $script:OperationsUi.Title.Text=$label;$script:OperationsUi.Status.Text='În curs';$script:OperationsUi.Status.Foreground=Brush '#BFDBFE';$script:OperationsUi.Summary.Text=$Context.Message;$script:OperationsUi.Details.Text="COREVIA TECH SOLUTIONS // EXECUȚIE CONTROLATĂ`r`nOperator: $($script:OperatorIdentity.DisplayName)`r`nSession ID: $script:SessionId`r`nPornit: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`nComandă/motor: $($Context.Command)`r`nWatchdog: $(if($hardTimeout){"$hardTimeout secunde"}else{'fără oprire automată'})`r`n`r`n$($Context.Message)";$script:OperationsUi.Progress.Value=0;$script:OperationsUi.Progress.IsIndeterminate=-not($Context.PSObject.Properties['ExpectedSeconds']);$script:OperationsUi.ContinueButton.Visibility='Collapsed';$script:OperationsUi.ContinueTarget=$null;$script:OperationsUi.PostAuditButton.Visibility='Collapsed';$script:OperationsUi.CancelButton.IsEnabled=$true
    $script:OperationsUi.LogPath='';$script:OperationsUi.OpenLogButton.IsEnabled=$false
    foreach($field in 'ExitValue','DurationValue','RestartValue','LogValue'){$script:OperationsUi.$field.Text='—'}
    if(-not($Context.PSObject.Properties['Workflow'] -and [bool]$Context.Workflow)){(C 'MainTabs').SelectedItem=$script:OperationsUi.Tab}
    $null=$script:Worker.AddScript($Block)
    foreach ($argument in $Arguments) { $null=$script:Worker.AddArgument($argument) }
    $script:Handle=$script:Worker.BeginInvoke(); $script:Timer.Start()
    Update-PCMFieldDesk
    }catch{
        $script:Timer.Stop()
        Clear-PCMWorker
        $script:WorkflowActive=$false
        $script:WorkflowAdvancePending=$false
        Set-PCMState $false 'Operația nu a putut porni.'
        Show-PCMOperationNotice 'Eroare la pornire' $_.Exception.Message 'Error'
    }
}

function Start-PCMAudit {
    param([ValidateSet('Complet','Rapid','Apps','Hardware','Security')][string]$AuditMode='Complet',[string]$FieldPhase='')
    if($script:Worker){Show-PCMToast 'O operație este în curs.' Warning;return}
    if($script:CurrentReport -and -not $script:CurrentReportSaved -and -not $script:BeforeActionReport){
        if(-not(Show-PCMConfirmDialog 'Audit nesalvat' 'Auditul curent este nesalvat. Un audit nou va înlocui rezultatul din memorie.' 'Rulează auditul')){return}
    }
    $metadata=Get-PCMMetadata
    $labels=@{Complet='Audit complet';Rapid='Audit rapid';Apps='Aplicații și actualizări';Hardware='Hardware și sănătate';Security='Securitate și stabilitate'}
    $messages=@{Complet='Audit complet în curs: sistem, securitate, backup, aplicații, drivere, istoric și roluri...';Rapid='Audit rapid în curs: sistem, resurse, stocare și securitate de bază...';Apps='Inventariere aplicații și verificare WinGet read-only...';Hardware='Audit hardware și sănătate în curs...';Security='Audit securitate și stabilitate în curs...'}
    $seconds=@{Complet=90;Rapid=30;Apps=60;Hardware=35;Security=45}
    $context=[pscustomobject]@{Mode='Audit';FieldPhase=$FieldPhase;Label=$labels[$AuditMode];AuditMode=$AuditMode;Risk='Verde';Command="Audit profilat read-only: $AuditMode";Message=$messages[$AuditMode];ExpectedSeconds=$seconds[$AuditMode]}
    Start-PCMWorker 'Audit' $context {
        param($BasePath,$ExtendedPath,$VendorPath,$StartupPath,$AuditMode,$Profile,$Metadata,$Edition,$Offline,$ToolRoot,$Phase)
        . $BasePath; . $VendorPath; . $ExtendedPath
        if($AuditMode -eq 'Complet'){
            $report=Invoke-PCMAudit -OfflineMode:$Offline
            $report=Invoke-PCMExtendedAudit $report $Profile $Metadata -OfflineMode:$Offline
        }else{
            . $StartupPath
            $report=Invoke-PCMStartupAuditReport -Mode $AuditMode -ToolRoot $ToolRoot -Edition $Edition -Metadata $Metadata -OfflineMode:$Offline
        }
        $report|Add-Member -NotePropertyName ToolEdition -NotePropertyValue $Edition -Force
        if($Phase){. (Join-Path $ToolRoot 'Core\FieldService.ps1');$report|Add-Member -NotePropertyName FieldMiBps -NotePropertyValue (Measure-PCMFieldThroughput) -Force}
        $report.CompletedAt=Get-Date
        . (Join-Path $ToolRoot 'Core\ServiceHistory.ps1');$report.Inventory['Corelare locală']=@(Get-CoreviaHistory $report (Join-Path $ToolRoot 'Reports'))
        $report.DurationSeconds=[math]::Round(((Get-Date)-[datetime]$report.StartedAt).TotalSeconds,1)
        $report
    } @($script:Paths.Audit,$script:Paths.Extended,$script:Paths.Vendor,$script:Paths.Startup,$AuditMode,$metadata.Profile,$metadata,$script:Edition,$script:OfflineMode,$script:ToolRoot,$FieldPhase)
}

function Start-PCMQuickAudit {
    Start-PCMAudit -AuditMode Rapid
}

function Show-PCMStartupAuditPicker {
    $requestedModule='PC'
    $choice=Show-PCMStartupAuditDialog -InitialModule $requestedModule
    if(-not $choice){return}
    $script:OfflineMode=[bool]$choice.Offline
    (C 'ChkOfflineMode').IsChecked=$script:OfflineMode
    $selectedModule=if($choice.PSObject.Properties['Module'] -and [string]$choice.Module){[string]$choice.Module}elseif($choice.PSObject.Properties['Preset'] -and $choice.Preset){[string]$choice.Preset.Module}else{'PC'}
    Set-PCMModule $selectedModule
    $script:Settings.DefaultAudit=[string]$choice.Mode;$script:Settings.OfflineMode=$script:OfflineMode;$script:Settings.LastModule=$script:ActiveModule
    if([string]$choice.Mode -eq 'None'){
        Set-PCMState $false 'Pregătit — ai intrat fără audit.'
        (C 'TxtFooterHint').Text='NICIUN AUDIT RULAT // POȚI ALEGE ORICÂND „ALEGE AUDIT”'
        if($choice.PSObject.Properties['Preset'] -and $choice.Preset){$tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq [string]$choice.Preset.Destination}|Select-Object -First 1;if($tab){(C 'MainTabs').SelectedItem=$tab;Ensure-PCMPageData ([string]$choice.Preset.Destination)}}
        return
    }
    Start-PCMAudit -AuditMode ([string]$choice.Mode)
}

function Start-PCMAction {
    param([string]$Id)
    if($script:Worker){Show-PCMToast 'O operație este în curs.' Warning;return}
    if($script:OfflineMode -and $Id -in @('ReviewAppUpdates','OpenWindowsUpdate','UpdateDefenderSignatures','DismRestoreHealth')){Show-PCMOperationNotice 'Mod offline' "Acțiunea $Id poate contacta servicii externe și este blocată în modul offline." 'Warning';return}
    if($script:Edition -eq 'Lite' -and $Id -notin $script:LiteAllowedActionIds){
        Show-PCMOperationNotice 'Funcție FULL' 'Această operație este disponibilă numai în ediția FULL. Ediția LITE nu solicită și nu încearcă elevarea.' 'Warning';return
    }
    $definition=$script:ActionMap[$Id]
    if ($Id -eq 'OpenWindowsUpdate') {
        try { Start-Process 'ms-settings:windowsupdate' } catch { Start-Process control.exe -ArgumentList '/name Microsoft.WindowsUpdate' }
        $result=[pscustomobject]@{Success=$true;Summary='Windows Update a fost deschis; instalarea rămâne manuală.';Details='Aplicația nu a instalat actualizări și nu a programat restart.';ExitCode=0;RebootRecommended=$false;CompletedAt=Get-Date}
        Add-PCMSessionResult $result $definition.Title
        $log=Write-PCMActionLog -LogsRoot $script:LogsRoot -ActionId $Id -Result $result -Risk $definition.Risk -Intervention (Get-PCMMetadata) -Command $definition.Command -BeforeReport $script:LatestReportPath
        Show-PCMOperationResult $result ([pscustomobject]@{Label=$definition.Title;Id=$Id;Mode='Action';StartedAt=Get-Date}) $log $false
        return
    }
    if (-not $definition) {
        if ($Id -in @('ServerDeepDiagnostics')) { $definition=[pscustomobject]@{Id=$Id;Title=$Id;Risk='Portocaliu';Changes=$false} } else { return }
    }
    $metadata=Get-PCMMetadata
    if ($definition.Risk -eq 'Roșu' -and (-not $metadata.BackupVerified -or -not $metadata.MaintenanceApproved)) {
        Show-PCMOperationNotice 'Acțiune blocată' 'Pentru o acțiune roșie trebuie bifate „Backup verificat manual” și „Fereastră de mentenanță aprobată” în fila Acțiuni.' 'Warning';return
    }
    if ($definition.Risk -ne 'Verde') {
        if(-not(Show-PCMConfirmDialog "Nivel $($definition.Risk)" "$($definition.Title)`r`n`r`n$($definition.Description)" 'Execută')){return}
    }
    $context=[pscustomobject]@{Mode='Action';Id=$Id;Label=$definition.Title;Message="Acțiune în curs: $($definition.Title)."}
    Start-PCMWorker 'Action' $context {param($Path,$ActionId,$Edition). $Path;Invoke-PCMAction $ActionId -Edition $Edition} @($script:Paths.Actions,$Id,$script:Edition)
}

function Start-PCMPerformance {
    param([int]$Minutes)
    $context=[pscustomobject]@{Mode='Performance';Label="Monitorizare $Minutes minute";Risk='Verde';Command="CIM performance counters, $Minutes minute";Message="Monitorizare performanță $Minutes minute în curs...";ExpectedSeconds=($Minutes*60)}
    Start-PCMWorker 'Performance' $context {param($Path,$Duration,$Root). $Path;Invoke-PCMPerformanceCapture -DurationMinutes $Duration -ToolRoot $Root} @($script:Paths.Performance,$Minutes,$script:ToolRoot)
}
function Start-PCMVssRecheck {
    if(-not $script:CurrentReport){Show-PCMOperationNotice 'Reverificare VSS' 'Rulează mai întâi auditul pentru a avea o valoare VSS de comparație.' 'Warning';return}
    $context=[pscustomobject]@{Mode='Diagnostic';Label='Reverificare VSS';Risk='Verde';Command='vssadmin list writers';Message='Reverificare VSS în curs...'}
    Start-PCMWorker 'Diagnostic' $context {param($Path). $Path;Test-PCMVssWriters} @($script:Paths.Extended)
}
function Start-PCMSelectedAppUpgrade {
    if($script:Edition -ne 'Full'){Show-PCMOperationNotice 'Funcție FULL' 'Actualizarea aplicațiilor este disponibilă numai în ediția FULL.' 'Warning';return}
    $package=$script:DgAppUpdates.SelectedItem
    if(-not $package){Show-PCMOperationNotice 'Actualizare aplicație' 'Selectează o aplicație din listă.' 'Info';return}
    if(-not(Show-PCMConfirmDialog 'Confirmare actualizare' "Va fi actualizată numai aplicația selectată:`r`n`r`n$($package.Nume)`r`n$($package.VersiuneInstalată) → $($package.VersiuneDisponibilă)`r`nID: $($package.Id)`r`n`r`nBifele din pagina Acțiuni sunt informative pentru acest flux și nu îl blochează." 'Actualizează acum' '#2563EB')){return}
    $context=[pscustomobject]@{Mode='Action';Id='UpgradeSelectedApp';Label="Actualizare $($package.Nume)";Command="winget upgrade --id $($package.Id) --exact --disable-interactivity";Message="Actualizare în curs: $($package.Nume)."}
    Start-PCMWorker 'Action' $context {param($Path,$PackageId). $Path;Invoke-PCMSelectedAppUpgrade $PackageId} @($script:Paths.Actions,[string]$package.Id)
}
function Start-PCMIntegration {
    param([string]$Mode)
    if(-not(Show-PCMConfirmDialog 'Confirmare Sysinternals' "$Mode va rula din folderul local. Prima rulare acceptă EULA Sysinternals; nu se trimit hash-uri la VirusTotal și nu se modifică setările Windows." 'Rulează')){return}
    $context=[pscustomobject]@{Mode='Integration';Label="Sysinternals $Mode";Risk='Portocaliu';Command="$Mode -accepteula, fără VirusTotal";Message="Audit Sysinternals $Mode în curs..."}
    Start-PCMWorker 'Integration' $context {param($Path,$SelectedMode,$Tool). $Path;Invoke-PCMSysinternalsAudit $SelectedMode $Tool} @($script:Paths.Integration,$Mode,$script:ToolRoot)
}
function Start-PCMHWiNFOImport {
    param([string]$Path)
    $context=[pscustomobject]@{Mode='Integration';Label='Import HWiNFO';Risk='Verde';Command='Import CSV local read-only';Message='Import HWiNFO CSV în curs...'}
    Start-PCMWorker 'Integration' $context {param($Engine,$File). $Engine;Import-PCMHWiNFOCsv $File} @($script:Paths.Integration,$Path)
}
function Start-PCMUtilityInstall {
    param($Row)
    if(-not $Row){return}
    if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Descărcările de utilitare sunt blocate în modul offline.' 'Warning';return}
    if($Row.Id -eq 'Sysinternals'){
        $message='Sysinternals va fi descărcat direct de la Microsoft la comanda ta. Licența permite utilizarea pe dispozitivele pe care le administrezi, dar nu permite redistribuirea suitei împreună cu aplicația. Nu copia mai departe folderul descărcat ca parte a unui pachet software.'
        if(-not(Show-PCMConfirmDialog 'Microsoft Sysinternals EULA' $message 'Descarcă oficial' '#1D4ED8')){return}
    }

    $context=[pscustomobject]@{Mode='Utility';Label="Instalare $($Row.Nume)";Risk='Verde';Command="Descărcare din $($Row.Sursă)";Message="Se descarcă și se verifică $($Row.Nume)..."}
    Start-PCMWorker 'Utility' $context {param($Path,$Root,$Id). $Path;Install-PCMUtility -ToolRoot $Root -UtilityId $Id} @($script:Paths.Utility,$script:ToolRoot,[string]$Row.Id)
}

function Start-PCMUtilityBulkInstall {
    if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Pregătirea trusei prin descărcare este blocată în modul offline.' 'Warning';return}
    if(!$script:UtilitiesLoaded){Show-PCMUtilityManager;Show-PCMToast 'Se încarcă inventarul. Reia comanda după afișarea listei.';return}
    $items=@($script:UtilitiesUi.AllItems|Where-Object{$_.Recomandat -eq 'Da' -and $_.Tip -notin @('Builtin','BuiltinUri','Manual','LicensedManual')})
    if(-not $items){Show-PCMOperationNotice 'Set recomandat' 'Nu există utilitare eligibile în catalog.' 'Info';return}
    $message="Vor fi verificate și pregătite $($items.Count) componente recomandate pe SSD.`r`n`r`nSunt incluse uneltele portabile, Smartmontools, Microsoft Safety Scanner proaspăt, TestDisk și Memtest86+. Nu se instalează drivere și nu se modifică Windows. Aplicațiile comerciale nu intră în acest lot."
    if(-not(Show-PCMConfirmDialog 'Pregătești trusa portabilă?' $message 'Descarcă și verifică' '#1D4ED8')){return}
    $ids=@($items.Id)
    $context=[pscustomobject]@{Mode='Utility';Label='Pregătire trusă portabilă';Risk='Verde';Command="Descărcare oficială în lot: $($ids -join ', ')";Message='Se descarcă și se verifică setul recomandat...';ExpectedSeconds=360}
    Start-PCMWorker 'Utility' $context {param($Path,$Root,$SelectedIds). $Path;Install-PCMBulkUtilities -ToolRoot $Root -UtilityIds $SelectedIds} @($script:Paths.Utility,$script:ToolRoot,$ids)
}

function Start-PCMBenchmark {
    $profile=[string]$script:BenchmarkUi.Profile.SelectedItem
    $target=[string]$script:BenchmarkUi.Target.Text
    if(-not $profile){$profile='Rapid'}
    if(-not(Test-Path -LiteralPath $target -PathType Container)){Show-PCMOperationNotice 'Benchmark' 'Folderul ales pentru fișierul temporar nu există.' 'Warning';return}
    $size=switch($profile){'Extins'{'1 GB'}'Standard'{'512 MB'}default{'128 MB'}}
    $message="Profil $profile`r`nFolder: $target`r`nFișier temporar: $size`r`n`r`nTestul solicită CPU/RAM și efectuează citiri plus scrieri controlate pe unitatea aleasă. Fișierul temporar este șters la final. Oprește testul dacă observi temperaturi sau zgomote anormale."
    if(-not(Show-PCMConfirmDialog 'Confirmare benchmark' $message 'Rulează benchmark' '#0F766E')){return}
    $expected=switch($profile){'Extins'{180}'Standard'{90}default{45}}
    $context=[pscustomobject]@{Mode='Benchmark';Label="Benchmark $profile";Risk='Portocaliu';Command="7-Zip b + DiskSpd, profil $profile, $target";Message="Benchmark $profile în curs...";ExpectedSeconds=$expected}
    Start-PCMWorker 'Benchmark' $context {param($Path,$Root,$SelectedProfile,$SelectedTarget). $Path;Invoke-PCMBenchmarkSuite -ToolRoot $Root -Profile $SelectedProfile -TargetFolder $SelectedTarget} @($script:Paths.Benchmark,$script:ToolRoot,$profile,$target)
}

function Start-PCMBenchmarkTool {
    param([string]$ToolId)
    switch($ToolId){

        'CpuStres'{
            if(-not(Show-PCMConfirmDialog 'Stress CPU' 'CpuStres poate încărca procesorul continuu. Urmărește temperaturile și oprește manual sarcina după test.' 'Deschide CpuStres' '#B45309')){return}
            $path=@((Join-Path $script:ToolRoot 'Integrations\Sysinternals\CPUSTRES64.EXE'),(Join-Path $script:ToolRoot 'Integrations\Sysinternals\CPUSTRES.EXE'))|Where-Object{Test-Path -LiteralPath $_}|Select-Object -First 1
            if($path){Start-Process $path;$result=[pscustomobject]@{Success=$true;Summary='CpuStres a fost lansat manual.';Details="Executabil: $path. Controlul sarcinii și oprirea rămân la operator."};Add-PCMSessionResult $result 'CpuStres';Show-PCMOperationNotice 'CpuStres lansat' 'Controlează firele și nivelul de sarcină din fereastra CpuStres. Monitorizează temperaturile.' 'Warning' -NoSwitch}else{Show-PCMUtilityManager 'Sysinternals'}
            return
        }
    }
    $utilityId=switch($ToolId){'CrystalDiskMark'{'CrystalDiskMark'}'MemTest86Plus'{'MemTest86Plus'}'BurnInTest'{'BurnInTest'}default{$ToolId}}
    if(!$script:UtilitiesLoaded){Show-PCMUtilityManager $utilityId;return}
    $row=$script:UtilitiesUi.AllItems|Where-Object Id -eq $utilityId|Select-Object -First 1
    if(-not $row){return}
    if($script:Edition -eq 'Lite' -and $row.Administrator -eq 'Da'){Show-PCMOperationNotice 'Funcție FULL' "$($row.Nume) este disponibil numai în FULL." 'Warning';return}
    if($row.Stare -in @('Disponibil','Pachet pregătit','Dependență lipsă')){
        Invoke-PCMUtilityLaunch -Utility $row -ShowSuccess
    }else{Show-PCMUtilityManager $utilityId}
}

function Start-PCMAdvancedDiagnostic {
    param([string]$Mode)
    if($Mode -in @('Smart','SmartSelfTest','Wpr') -and $script:Edition -ne 'Full'){Show-PCMOperationNotice 'Funcție FULL' 'Accesul la discurile fizice și captura WPR sunt disponibile numai în FULL.' 'Warning';return}
    switch($Mode){
        'Smart'{$context=[pscustomobject]@{Mode='Diagnostic';Label='Diagnostic SMART / NVMe';Risk='Verde';Command='smartctl --scan-open și -a -j';Message='Citire SMART/NVMe în curs...';ExpectedSeconds=120};Start-PCMWorker 'Diagnostic' $context {param($Path,$Root). $Path;Invoke-PCMSmartDiagnostics $Root} @($script:Paths.Diagnostic,$script:ToolRoot)}
        'SmartSelfTest'{$device=[string]$script:AdvancedUi.SmartDevice.Text;$type=[string]$script:AdvancedUi.SmartTestType.SelectedItem;if(-not(Show-PCMConfirmDialog 'Self-test SMART' "Dispozitiv: $device`r`nTip: $type`r`n`r`nTestul este executat de firmware și poate dura de la câteva minute la ore. Nu deconecta unitatea." 'Pornește testul' '#B45309')){return};$context=[pscustomobject]@{Mode='Diagnostic';Label="Self-test SMART $type";Risk='Portocaliu';Command="smartctl -t $type $device";Message='Inițiere self-test SMART...';ExpectedSeconds=45};Start-PCMWorker 'Diagnostic' $context {param($Path,$Root,$Device,$Type). $Path;Invoke-PCMSmartSelfTest -ToolRoot $Root -Device $Device -TestType $Type} @($script:Paths.Diagnostic,$script:ToolRoot,$device,$type)}
        'Thermal'{$context=[pscustomobject]@{Mode='Diagnostic';Label='Monitorizare termică';Risk='Verde';Command='Libre Hardware Monitor sensors';Message='Monitorizare termică 60 secunde în curs...';ExpectedSeconds=65};Start-PCMWorker 'Diagnostic' $context {param($Path,$Root). $Path;Invoke-PCMThermalMonitor -ToolRoot $Root -DurationSeconds 60} @($script:Paths.Diagnostic,$script:ToolRoot)}
        'Wpr'{if(-not(Show-PCMConfirmDialog 'Captură WPR / ETW' 'Se va crea explicit un fișier ETL în Logs după 60 de secunde. Captura poate conține nume de procese, căi și activitate de sistem.' 'Capturează' '#334155')){return};$context=[pscustomobject]@{Mode='Diagnostic';Label='Captură WPR / ETW';Risk='Portocaliu';Command='wpr -start GeneralProfile -filemode';Message='Captură WPR 60 secunde în curs...';ExpectedSeconds=70};Start-PCMWorker 'Diagnostic' $context {param($Path,$Logs). $Path;Invoke-PCMWprCapture -LogsRoot $Logs -DurationSeconds 60} @($script:Paths.Diagnostic,$script:LogsRoot)}
        'Crash'{$context=[pscustomobject]@{Mode='Diagnostic';Label='Analiză crash dump';Risk='Verde';Command='Minidump + BugCheck + dumpchk';Message='Analiză crash dump în curs...';ExpectedSeconds=120};Start-PCMWorker 'Diagnostic' $context {param($Path). $Path;Invoke-PCMCrashDumpAnalysis -Days 60} @($script:Paths.Diagnostic)}
    }
}

function Start-PCMSecurityOperation {
    param([string]$Mode)
    switch($Mode){
        'Persistence'{$context=[pscustomobject]@{Mode='Security';Label='Audit persistență și semnături';Risk='Verde';Command='Registry, CIM, Scheduled Tasks, WMI, extensii';Message='Audit persistență în curs...';ExpectedSeconds=180};Start-PCMWorker 'Security' $context {param($Path). $Path;Invoke-PCMPersistenceAudit} @($script:Paths.Security)}
        'SafetyQuick'{if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Safety Scanner necesită o copie proaspătă. Dezactivează modul offline și actualizează pachetul.' 'Warning';return};if($script:Edition -ne 'Full'){Show-PCMOperationNotice 'Funcție FULL' 'Microsoft Safety Scanner este disponibil numai în FULL.' 'Warning';return};if(-not(Show-PCMConfirmDialog 'Microsoft Safety Scanner' 'Va rula o scanare rapidă în mod silențios și va citi jurnalul local msert.log. Copia trebuie să aibă cel mult 10 zile.' 'Scanează' '#B91C1C')){return};$context=[pscustomobject]@{Mode='Security';Label='Microsoft Safety Scanner - rapid';Risk='Portocaliu';Command='msert.exe /Q';Message='Microsoft Safety Scanner rulează...';ExpectedSeconds=1800};Start-PCMWorker 'Security' $context {param($Path,$Root). $Path;Invoke-PCMSafetyScanner -ToolRoot $Root -ScanType Quick} @($script:Paths.Security,$script:ToolRoot)}
        'FileReview'{$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Filter='Executabile și scripturi|*.exe;*.dll;*.sys;*.msi;*.ps1;*.bat;*.cmd|Toate fișierele|*.*';if(-not $dialog.ShowDialog()){return};$context=[pscustomobject]@{Mode='Security';Label='Verificare manuală fișier';Risk='Verde';Command="SHA-256 + Authenticode: $($dialog.FileName)";Message='Se calculează hash-ul și semnătura...';ExpectedSeconds=30};Start-PCMWorker 'Security' $context {param($Path,$File). $Path;Invoke-PCMFileTrustReview $File} @($script:Paths.Security,$dialog.FileName)}
    }
}


function Start-PCMTriageOperation {
    $profile=$script:TriageUi.Profile.SelectedItem;if(-not $profile){Show-PCMOperationNotice 'Triere rapidă' 'Selectează un profil de incident.' 'Warning';return}
    $target=[string]$script:TriageUi.Target.Text;$seconds=[int](([string]$script:TriageUi.Duration.SelectedItem -split ' ')[0]);if($profile.Modul -eq 'Network' -and $target -and -not(Test-PCMNetworkTarget $target)){Show-PCMOperationNotice 'Triere rapidă' 'Ținta de rețea nu este validă.' 'Warning';return}
    $context=[pscustomobject]@{Mode='Triage';FieldDesk=((C 'MainTabs').SelectedItem -eq $script:FieldDesk.Tab);Label="Triere — $($profile.Nume)";Risk='Verde';Command="Profil $($profile.Id)";Message="Se colectează și se corelează dovezile pentru «$($profile.Nume)»...";ExpectedSeconds=([math]::Max(30,$seconds+35))}
    Start-PCMWorker 'Triage' $context {param($TriagePath,$FieldPath,$DiagnosticPath,$Root,$Id,$Target,$Seconds,$Offline,$Edition). $DiagnosticPath;. $FieldPath;. $TriagePath;Invoke-PCMTriageProfile -ToolRoot $Root -ProfileId $Id -Target $Target -DurationSeconds $Seconds -OfflineMode:$Offline -Edition $Edition} @($script:Paths.Triage,$script:Paths.Field,$script:Paths.Diagnostic,$script:ToolRoot,[string]$profile.Id,$target,$seconds,$script:OfflineMode,$script:Edition)
}

function Start-PCMFieldOperation {
    param([string]$Mode)
    if($script:Edition -eq 'Lite' -and $Mode -in @('Procmon','ProcDump','Wpr','PowerReport:Energy','PowerReport:SleepStudy','PowerReport:SystemSleep','PowerReport:SystemPower')){Show-PCMOperationNotice 'Funcție FULL' 'Această captură sau analiză necesită ediția FULL rulată ca administrator.' 'Warning';return}
    switch($Mode){
        'LongMonitor'{$minutes=[int](([string]$script:FieldUi.MonitorDuration.SelectedItem -split ' ')[0]);$interval=[int](([string]$script:FieldUi.MonitorInterval.SelectedItem -split ' ')[0]);$targets=@([string]$script:FieldUi.MonitorTargets.Text -split '[,; ]+'|Where-Object{$_});if($script:OfflineMode){$targets=@('127.0.0.1')};$context=[pscustomobject]@{Mode='Field';Label="Monitorizare lungă $minutes min";Risk='Verde';Command='CPU/RAM/disk/network/process/event timeline';Message="Monitorizare pentru $minutes minute în curs...";ExpectedSeconds=($minutes*60+15)};Start-PCMWorker 'Field' $context {param($FieldPath,$TriagePath,$Minutes,$Interval,$Targets). $TriagePath;. $FieldPath;Invoke-PCMLongMonitor -DurationMinutes $Minutes -IntervalSeconds $Interval -Targets $Targets} @($script:Paths.Field,$script:Paths.Triage,$minutes,$interval,$targets)}
        'PowerAudit'{$context=[pscustomobject]@{Mode='Field';Label='Audit Power / Battery';Risk='Verde';Command='powercfg read-only + Win32_Battery';Message='Audit Power și baterie în curs...';ExpectedSeconds=75};Start-PCMWorker 'Field' $context {param($Path). $Path;Invoke-PCMPowerAudit} @($script:Paths.Field)}
        'IdentityAudit'{$context=[pscustomobject]@{Mode='Field';Label='Audit Identity / Domain / Entra';Risk='Verde';Command='dsregcmd, secure channel, DC, GPO, time';Message='Audit Identity în curs...';ExpectedSeconds=150};Start-PCMWorker 'Field' $context {param($Path,$Edition,$Offline). $Path;Invoke-PCMIdentityAudit -Edition $Edition -OfflineMode:$Offline} @($script:Paths.Field,$script:Edition,$script:OfflineMode)}

        'Exposure'{if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Catalogul CISA KEV necesită acces online.' 'Warning';return};$context=[pscustomobject]@{Mode='Field';Label='Revizuire CISA KEV';Risk='Verde';Command='Inventar aplicații + feed oficial CISA';Message='Se compară orientativ aplicațiile cu CISA KEV...';ExpectedSeconds=90};Start-PCMWorker 'Field' $context {param($Path). $Path;Invoke-PCMExposureReview} @($script:Paths.Field)}

        'Procmon'{$seconds=[int](([string]$script:FieldUi.ProcmonDuration.SelectedItem -split ' ')[0]);if(-not(Show-PCMConfirmDialog 'Captură Procmon' "Se va crea explicit un PML și un CSV în Logs după $seconds secunde. Captura poate include căi, procese și date operaționale." 'Capturează' '#B45309')){return};$context=[pscustomobject]@{Mode='Field';Label="Procmon $seconds sec";Risk='Portocaliu';Command='Procmon backing file + CSV';Message='Captură Procmon în curs...';ExpectedSeconds=($seconds+45)};Start-PCMWorker 'Field' $context {param($Path,$Root,$Logs,$Seconds). $Path;Invoke-PCMProcmonCapture -ToolRoot $Root -LogsRoot $Logs -DurationSeconds $Seconds} @($script:Paths.Field,$script:ToolRoot,$script:LogsRoot,$seconds)}
        'ProcDump'{$name=[string]$script:FieldUi.ProcessName.Text;$trigger=[string]$script:FieldUi.DumpTrigger.SelectedItem;$threshold=0;if(-not[int]::TryParse([string]$script:FieldUi.DumpThreshold.Text,[ref]$threshold)){Show-PCMOperationNotice 'ProcDump' 'Pragul nu este numeric.' 'Warning';return};if(-not(Show-PCMConfirmDialog 'Trigger ProcDump' "Proces: $name`r`nTrigger: $trigger`r`nPrag: $threshold`r`n`r`nDump-ul poate conține date sensibile din memoria procesului." 'Armează triggerul' '#B45309')){return};$context=[pscustomobject]@{Mode='Field';Label="ProcDump $name / $trigger";Risk='Portocaliu';Command='ProcDump full memory';Message='ProcDump așteaptă declanșarea...';ExpectedSeconds=615};Start-PCMWorker 'Field' $context {param($Path,$Root,$Logs,$Name,$Trigger,$Threshold). $Path;Invoke-PCMProcDumpTrigger -ToolRoot $Root -LogsRoot $Logs -ProcessName $Name -Trigger $Trigger -Threshold $Threshold} @($script:Paths.Field,$script:ToolRoot,$script:LogsRoot,$name,$trigger,$threshold)}
        'Wpr'{$profile=[string]$script:FieldUi.WprProfile.SelectedItem;$seconds=[int](([string]$script:FieldUi.WprDuration.SelectedItem -split ' ')[0]);if(-not(Show-PCMConfirmDialog 'Captură WPR / ETW' "Profil: $profile`r`nDurată: $seconds secunde`r`n`r`nSe va crea explicit un ETL în Logs." 'Capturează' '#B45309')){return};$context=[pscustomobject]@{Mode='Field';Label="WPR $profile / $seconds sec";Risk='Portocaliu';Command="wpr $profile";Message='Captură WPR în curs...';ExpectedSeconds=($seconds+30)};Start-PCMWorker 'Field' $context {param($Path,$Logs,$Seconds,$Profile). $Path;Invoke-PCMWprCapture -LogsRoot $Logs -DurationSeconds $Seconds -Profile $Profile} @($script:Paths.Diagnostic,$script:LogsRoot,$seconds,$profile)}
        default{if($Mode -like 'PowerReport:*'){$reportMode=$Mode.Substring(12);$context=[pscustomobject]@{Mode='Field';Label="Raport Power $reportMode";Risk=if($reportMode -eq 'Battery'){'Verde'}else{'Portocaliu'};Command="powercfg /$reportMode";Message="Se generează explicit raportul Power $reportMode...";ExpectedSeconds=if($reportMode -eq 'Energy'){130}else{75}};Start-PCMWorker 'Field' $context {param($Path,$Logs,$ReportMode,$Edition). $Path;Invoke-PCMPowerHtmlReport -Mode $ReportMode -LogsRoot $Logs -Edition $Edition} @($script:Paths.Field,$script:LogsRoot,$reportMode,$script:Edition)}}
    }
}

function Start-PCMFieldRepair {
    param([string]$Spec)
    if($script:Edition -ne 'Full'){Show-PCMOperationNotice 'Funcție FULL' 'Remedierea necesită ediția FULL rulată ca administrator.' 'Warning';return}
    $parts=$Spec -split ':';$family=$parts[0];$mode=$parts[1];$message=if($family -eq 'Print'){"Remediere imprimare: $mode"}else{"Remediere Identity: $mode"};$detail=if($family -eq 'Print' -and $mode -eq 'ClearQueue'){'Toate joburile locale aflate încă în coadă vor fi eliminate definitiv. Folosește această opțiune numai după restartul Spooler și după ce ai confirmat că joburile pot fi retrimise.'}elseif($family -eq 'Print'){'Serviciul Spooler va fi restartat. Joburile din coadă nu sunt șterse în acest pas.'}else{'Operația poate modifica starea de identitate a sistemului.'};$confirmText=if($family -eq 'Print' -and $mode -eq 'ClearQueue'){'GOLEȘTE DEFINITIV'}else{'Execută'};$accent=if($family -eq 'Print' -and $mode -eq 'ClearQueue'){'#B91C1C'}else{'#B45309'};if(-not(Show-PCMConfirmDialog 'Remediere controlată' "$message`r`n`r`n$detail`r`n`r`nRezultatul va fi verificat și adăugat în raportul sesiunii." $confirmText $accent)){return}
    $context=[pscustomobject]@{Mode='FieldFix';Label=$message;Risk='Portocaliu';Command=$mode;Message="$message în curs...";ExpectedSeconds=180}
    Start-PCMWorker 'FieldFix' $context {param($Path,$Family,$Mode,$Edition). $Path;if($Family -eq 'Print'){Invoke-PCMPrintRepair -Mode $Mode -Edition $Edition}else{Invoke-PCMIdentityRepair -Mode $Mode -Edition $Edition}} @($script:Paths.Field,$family,$mode,$script:Edition)
}


function Start-PCMHardeningOperation {
    param([string]$Mode)
    switch($Mode){
        'Baseline'{if(-not(Show-PCMConfirmDialog 'Actualizare baseline hash' 'Se vor salva în metadatele locale hash-urile executabilelor existente. Folosește funcția numai după ce ai confirmat că trusa este curată.' 'Actualizează baseline' '#334155')){return};$context=[pscustomobject]@{Mode='Hardening';Label='Baseline integritate utilitare';Risk='Portocaliu';Command='SHA-256 executabile locale';Message='Actualizare baseline hash...';ExpectedSeconds=120};Start-PCMWorker 'Hardening' $context {param($Path,$Root). $Path;Set-PCMUtilityIntegrityBaselines $Root} @($script:Paths.Hardening,$script:ToolRoot)}
        'Updates'{if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Verificarea versiunilor este blocată în modul offline.' 'Warning';return};$context=[pscustomobject]@{Mode='Hardening';Label='Verificare versiuni utilitare';Risk='Verde';Command='Surse oficiale / GitHub API';Message='Se verifică versiunile disponibile...';ExpectedSeconds=240};Start-PCMWorker 'Hardening' $context {param($Path,$Root). $Path;Test-PCMUtilityUpdates $Root} @($script:Paths.Hardening,$script:ToolRoot)}
        'Repair'{$row=$script:HardeningUi.Grid.SelectedItem;if(-not $row){Show-PCMOperationNotice 'Reparare integrare' 'Selectează un utilitar din listă.' 'Info';return};if($script:OfflineMode){Show-PCMOperationNotice 'Mod offline' 'Repararea prin descărcare este blocată în modul offline.' 'Warning';return};if(-not(Show-PCMConfirmDialog 'Reparare integrare' "Se va descărca din nou $($row.Utilitar) din sursa configurată și se va actualiza baseline-ul." 'Repară' '#B45309')){return};$context=[pscustomobject]@{Mode='Hardening';Label="Reparare $($row.Utilitar)";Risk='Portocaliu';Command="Reinstall $($row.Id)";Message="Reparare $($row.Utilitar)...";ExpectedSeconds=240};Start-PCMWorker 'Hardening' $context {param($Path,$Root,$Id). $Path;Repair-PCMUtilityIntegration -ToolRoot $Root -UtilityId $Id} @($script:Paths.Hardening,$script:ToolRoot,[string]$row.Id)}
    }
}


(C 'BtnRunAudit').Add_Click({Show-PCMStartupAuditPicker})
(C 'BtnGuidedQuick').Add_Click({Start-PCMQuickAudit})
(C 'BtnGuidedFull').Add_Click({Start-PCMWorkflow 'Complet'})
$script:WorkflowUi.ConfigureButton.Add_Click({$profile=if($script:WorkflowUi.Profile.SelectedItem){[string]$script:WorkflowUi.Profile.SelectedItem.Id}else{'Complet'};Start-PCMWorkflow $profile})
(C 'BtnQuickSaveReport').Add_Click({Save-PCMCurrentReport})
(C 'BtnPreviewCurrentReport').Add_Click({Show-PCMReportPreview})
(C 'BtnPreviewRedacted').Add_Click({Show-PCMRedactedReportPreview})
(C 'CmbRedactionProfile').Add_SelectionChanged({$profile=(C 'CmbRedactionProfile').SelectedItem;if($profile){(C 'TxtRedactionHint').Text="$($profile.Descriere) Operatorul Corevia rămâne identificat în raport."}})
$initialRedaction=(C 'CmbRedactionProfile').SelectedItem;if($initialRedaction){(C 'TxtRedactionHint').Text="$($initialRedaction.Descriere) Operatorul Corevia rămâne identificat în raport."}
(C 'BtnSaveHtmlReport').Add_Click({Save-PCMCurrentHtmlReport})
(C 'SignReport').Add_Click({Show-CoreviaHandover})
(C 'BtnSaveCurrentReport').Add_Click({Save-PCMCurrentReport})
(C 'BtnCopySummary').Add_Click({Copy-PCMCurrentSummary})
(C 'BtnRecheckVss').Add_Click({Start-PCMVssRecheck})
(C 'BtnVendorDrivers').Add_Click({if($script:VendorSupport -and $script:VendorSupport.DrivereȘiBIOS){Start-Process ([string]$script:VendorSupport.DrivereȘiBIOS)}else{Show-PCMOperationNotice 'Suport producător' 'Nu există o pagină de suport detectată. Rulează auditul.' 'Info'}})
(C 'BtnVendorWarranty').Add_Click({if($script:VendorSupport -and $script:VendorSupport.Garanție){Start-Process ([string]$script:VendorSupport.Garanție)}else{Show-PCMOperationNotice 'Garanție' 'Producătorul detectat nu oferă o legătură de garanție configurată.' 'Info'}})
(C 'BtnCopySerial').Add_Click({if($script:VendorSupport -and $script:VendorSupport.Serie){[Windows.Clipboard]::SetText([string]$script:VendorSupport.Serie);(C 'TxtVendorStatus').Text+="`nSeria a fost copiată în clipboard."}})
(C 'BtnVendorTool').Add_Click({if($script:Edition -ne 'Full'){Show-PCMOperationNotice 'Funcție FULL' 'Utilitarul producătorului este disponibil numai în FULL.' 'Warning';return};if($script:VendorSupport -and $script:VendorSupport.CaleUtilitar -and (Test-Path -LiteralPath $script:VendorSupport.CaleUtilitar)){Start-Process ([string]$script:VendorSupport.CaleUtilitar)}else{Show-PCMOperationNotice 'Utilitar producător' 'Nu a fost detectat un utilitar local Lenovo/Dell/HP. Folosește pagina oficială Drivere și BIOS.' 'Info'}})
(C 'CmbSeverity').Add_SelectionChanged({Refresh-PCMFindings})
(C 'DgFindings').Add_SelectionChanged({Update-PCMFindingButtons ([bool]$script:Worker)})
$script:BtnFindingDetails.Add_Click({Open-PCMSelectedFinding (C 'DgFindings')})
foreach($findingGrid in @((C 'DgDashboard'),(C 'DgFindings'),$script:TriageUi.FindingsGrid)){
    $findingGrid.Add_MouseDoubleClick({param($sender,$eventArgs)if(Test-PCMDataGridRowEvent $eventArgs){Open-PCMSelectedFinding $sender;$eventArgs.Handled=$true}})
    $findingGrid.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::Enter -and $sender.SelectedItem){Open-PCMSelectedFinding $sender;$eventArgs.Handled=$true}})
}
$script:BtnRefreshAppUpdates.Add_Click({if($script:CurrentReport){$script:DgAppUpdates.ItemsSource=@($script:CurrentReport.Inventory['Actualizări aplicații - WinGet'])}})
$script:BtnUpgradeSelectedApp.Add_Click({Start-PCMSelectedAppUpgrade})
$script:BtnFindingAction.Add_Click({$finding=(C 'DgFindings').SelectedItem;if(-not $finding-or-not $finding.ActionId){Show-PCMOperationNotice 'Recomandare manuală' 'Constatarea selectată nu are o acțiune automată asociată. Urmează recomandarea și investighează manual.' 'Info';return};$action=[string]$finding.ActionId;if($action -like 'NetworkFix:*'){Show-PCMOperationNotice 'NET OPS' 'Deschide NET OPS pentru remedieri de rețea.' 'Info'}else{Start-PCMAction $action}})
foreach ($button in $script:TaggedButtons) {
    $button.Add_Click({param($sender,$eventArgs)
        $tag=[string]$sender.Tag
        if ($tag -like 'Action:*') { Start-PCMAction $tag.Substring(7) }
        elseif ($tag -like 'Performance:*') { Start-PCMPerformance ([int]$tag.Substring(12)) }
        elseif ($tag -like 'Integration:*') { Start-PCMIntegration $tag.Substring(12) }
        elseif ($tag -like 'BenchmarkTool:*') { Start-PCMBenchmarkTool $tag.Substring(14) }
        elseif ($tag -like 'Advanced:*') { Start-PCMAdvancedDiagnostic $tag.Substring(9) }
        elseif ($tag -like 'Security:*') { Start-PCMSecurityOperation $tag.Substring(9) }

        elseif ($tag -eq 'Triage:Run') { Start-PCMTriageOperation }
        elseif ($tag -like 'FieldFix:*') { Start-PCMFieldRepair $tag.Substring(9) }
        elseif ($tag -like 'Field:*') { Start-PCMFieldOperation $tag.Substring(6) }

    })
}



(C 'MainTabs').Add_SelectionChanged({
    param($sender,$eventArgs)
    if($eventArgs.OriginalSource -ne (C 'MainTabs') -or $script:NavigationMutation){return}
    $script:NavigationMutation=$true
    try{$selected=(C 'MainTabs').SelectedItem;if($selected){Set-PCMNavigationSelection ([string]$selected.Header);Ensure-PCMPageData ([string]$selected.Header);if($selected.Content){Start-PCMElementAnimation $selected.Content 150}}}
    catch{try{$null=Write-PCMCrashLog -LogsRoot $script:LogsRoot -ErrorRecord $_ -Stage 'UI-TabSelection' -OperatorIdentity $script:OperatorIdentity -Version $script:ToolVersion}catch{};(C 'TxtFooter').Text="NAVIGAȚIE RECUPERATĂ // $($_.Exception.Message)"}
    finally{$script:NavigationMutation=$false}
})

(C 'BtnNavCollapse').Add_Click({Set-PCMCompactNavigation})

$script:BtnGlobalUtilities.Add_Click({Show-PCMUtilityManager})
$script:BtnGlobalReport.Add_Click({$tab=(C 'MainTabs').Items|Where-Object{[string]$_.Header -eq 'Rapoarte'}|Select-Object -First 1;if($tab){Invoke-PCMNavigateToTab $tab}})
$script:BtnCommandPalette.Add_Click({Show-PCMCommandPalette})
$script:NextActionUi.Button.Add_Click({Invoke-PCMNextAction})
$script:Window.Add_KeyDown({param($sender,$eventArgs)if($eventArgs.Key -eq [Windows.Input.Key]::K -and ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control)){Show-PCMCommandPalette;$eventArgs.Handled=$true}})
(C 'BtnGlobalCancel').Add_Click({Stop-PCMCurrentOperation})
(C 'ChkOfflineMode').Add_Checked({$script:OfflineMode=$true;(C 'TxtFooterHint').Text='MOD OFFLINE: Windows Update, WinGet, descărcările și testele externe sunt omise';Set-PCMState ([bool]$script:Worker) 'Mod offline activ.'})
(C 'ChkOfflineMode').Add_Unchecked({$script:OfflineMode=$false;(C 'TxtFooterHint').Text='Rapoartele se salvează numai la comanda ta';Set-PCMState ([bool]$script:Worker) 'Mod online controlat activ.'})
$script:SecurityUi.CopyHashButton.Add_Click({if($script:LastFileTrust -and $script:LastFileTrust.SHA256){[Windows.Clipboard]::SetText([string]$script:LastFileTrust.SHA256);Show-PCMOperationNotice 'Hash copiat' 'SHA-256 a fost copiat în clipboard.' 'Success' -NoSwitch}})
$script:SecurityUi.OpenVirusTotalButton.Add_Click({if($script:LastFileTrust -and $script:LastFileTrust.SHA256 -and (Show-PCMConfirmDialog 'Căutare manuală VirusTotal' 'Se va deschide în browser pagina publică de căutare pentru hash-ul SHA-256. Fișierul nu este încărcat de aplicație.' 'Deschide căutarea' '#334155')){Start-Process ("https://www.virustotal.com/gui/file/{0}" -f $script:LastFileTrust.SHA256)}})
$script:HardeningUi.RefreshButton.Add_Click({Refresh-PCMHardeningView})
$script:HardeningUi.BaselineButton.Add_Click({Start-PCMHardeningOperation 'Baseline'})
$script:HardeningUi.UpdatesButton.Add_Click({Start-PCMHardeningOperation 'Updates'})
$script:HardeningUi.RepairButton.Add_Click({Start-PCMHardeningOperation 'Repair'})

(C 'BtnRefreshFleet').Add_Click({Refresh-PCMFleet})
(C 'DgFleet').Add_MouseDoubleClick({$item=(C 'DgFleet').SelectedItem;if($item -and $item.RaportPdf -and (Test-Path $item.RaportPdf)){Start-Process $item.RaportPdf}})
(C 'BtnOpenLatestReport').Add_Click({if($script:LatestReportPath -and (Test-Path $script:LatestReportPath)){Start-Process $script:LatestReportPath}})

(C 'BtnOpenReports').Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:ReportsRoot)})
(C 'BtnOpenLogs').Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:LogsRoot)})
(C 'BtnRefreshReports').Add_Click({Refresh-PCMReports})
(C 'LstReports').Add_MouseDoubleClick({$path=[string](C 'LstReports').SelectedItem;if($path -and (Test-Path $path)){Start-Process $path}})
(C 'BtnOpenSysinternals').Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:IntegrationStatus.Folders.Sysinternals)})
(C 'BtnOpenHWiNFO').Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:IntegrationStatus.Folders.HWiNFO)})
(C 'BtnOpenSecurityToolkit').Add_Click({Start-Process explorer.exe -ArgumentList ('"{0}"' -f $script:IntegrationStatus.Folders.SecurityToolkit)})
(C 'BtnSysinternalsWeb').Add_Click({Start-Process 'https://learn.microsoft.com/sysinternals/downloads/sysinternals-suite'})
(C 'BtnHWiNFOWeb').Add_Click({Start-Process 'https://www.hwinfo.com/download/'})
(C 'BtnSecurityToolkitWeb').Add_Click({Start-Process 'https://www.microsoft.com/en-us/download/details.aspx?id=55319'})
(C 'BtnLaunchTCPView').Add_Click({if($script:IntegrationStatus.TCPView){Start-Process $script:IntegrationStatus.TCPView}else{Show-PCMUtilityManager 'Sysinternals'}})
(C 'BtnLaunchRAMMap').Add_Click({if($script:IntegrationStatus.RAMMap){Start-Process $script:IntegrationStatus.RAMMap}else{Show-PCMUtilityManager 'Sysinternals'}})
(C 'BtnLaunchHWiNFO').Add_Click({if($script:IntegrationStatus.HWiNFO){Start-Process $script:IntegrationStatus.HWiNFO}else{Show-PCMUtilityManager 'HWiNFO'}})
(C 'BtnLaunchPolicyAnalyzer').Add_Click({if($script:IntegrationStatus.PolicyAnalyzer){Start-Process $script:IntegrationStatus.PolicyAnalyzer}else{Show-PCMUtilityManager 'PolicyAnalyzer'}})
(C 'BtnImportHWiNFO').Add_Click({$dialog=New-Object Microsoft.Win32.OpenFileDialog;$dialog.Filter='HWiNFO CSV (*.csv)|*.csv';if($dialog.ShowDialog()){Start-PCMHWiNFOImport $dialog.FileName}})

(C 'TxtAdmin').Text=if($script:Edition -eq 'Lite'){"LITE • fără elevare • $env:COMPUTERNAME"}elseif($script:IsAdministrator){"FULL • Administrator • $env:COMPUTERNAME"}else{"FULL • neelevat (test) • $env:COMPUTERNAME"}
function Update-PCMTrustLabel {
    (C 'TxtIntegrity').Text="Integritate: $($script:IntegrityStatus.Status)"
    (C 'TxtIntegrityDetails').Text="Identitate execuție: $($script:OperatorIdentity.DisplayName)`nVerificare SHA-256: $($script:IntegrityStatus.Details)`nSemnături Authenticode: $($script:SignatureStatus.Summary)"
}
Update-PCMTrustLabel
$autoruns=if($script:IntegrationStatus.Autoruns){'disponibil'}else{'lipsește'};$sigcheck=if($script:IntegrationStatus.Sigcheck){'disponibil'}else{'lipsește'};$tcpview=if($script:IntegrationStatus.TCPView){'disponibil'}else{'lipsește'};$rammap=if($script:IntegrationStatus.RAMMap){'disponibil'}else{'lipsește'}
(C 'TxtSysinternalsStatus').Text="Autoruns: $autoruns; Sigcheck: $sigcheck; TCPView: $tcpview; RAMMap: $rammap."
(C 'TxtHWiNFOStatus').Text=if($script:IntegrationStatus.HWiNFO){"Disponibil: $($script:IntegrationStatus.HWiNFO)"}else{'Nu este instalat în folderul opțional.'}
(C 'TxtSecurityToolkitStatus').Text=if($script:IntegrationStatus.PolicyAnalyzer){'Policy Analyzer este disponibil.'}else{'Toolkit-ul este opțional și nu este instalat în folder.'}
if($script:Edition -eq 'Lite'){
 (C 'TxtSysinternalsStatus').Text='Integrările externe sunt ascunse în LITE pentru a evita executabile care pot solicita elevare.'
 (C 'TxtHWiNFOStatus').Text='Disponibil numai în FULL.'
 (C 'TxtSecurityToolkitStatus').Text='Disponibil numai în FULL.'
}
Register-PCMAdaptivePanels (C 'ReportPanels') (C 'ReportDetails')
Initialize-PCMLayout
Initialize-PCMPanels
. (Join-Path $script:CoreRoot 'Board.ps1')
$pcGroups=@(
    New-BoardGroup (C 'LivePanel') 'Grafice live' @('Procesor','Memorie RAM','Disc de sistem') @(0,1)
    New-BoardGroup (C 'HealthMetrics') 'Indicatori audit' @('Scor general','Critice','Avertizări','Actualizări','Disc liber','RAM acum','Profil') @(1,2,4,0)
)
Initialize-Board $script:Window $script:ToolRoot $Edition $pcGroups -Check:$SmokeTest -Safe:$SafeMode
. (Join-Path $PSScriptRoot 'Core\Language.ps1')
Initialize-FieldLanguage $window -Preview:($SmokeTest -or [bool]$UiSnapshotPath)
Connect-WorkspaceLook PC ($SmokeTest -or $AuditSmokeTest -or [bool]$UiSnapshotPath)
Update-PCMPreferences
(C 'BtnSettings').Add_Click({if($script:Worker){Show-PCMToast 'Setările sunt disponibile după terminarea operației.';return};Show-PCMSettingsDialog})
(C 'BtnShortcuts').Add_Click({Show-PCMCommandPalette})
(C 'BtnFieldService').Add_Click({Invoke-PCMNavigateToTab $script:FieldDesk.Tab})
(C 'BtnHealthDesk').Add_Click({Show-PCMHealthDesk})
$script:Window.Add_PreviewKeyDown({param($src,$evt)if($evt.Key -eq 'K' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control, Shift' -and (C 'BtnFieldPC').IsEnabled){$evt.Handled=$true;Show-FieldPC}})
(C 'BtnFieldPC').Add_Click({Show-FieldPC})
$script:FieldBookmark=Join-Path $script:ToolRoot "Config\resume-$env:COMPUTERNAME.txt"
if(!$SmokeTest -and !$AuditSmokeTest){
    $script:Window.Add_ContentRendered({
        try{
            if(!$script:Desk.Cover.IsVisible -and (Test-Path -LiteralPath $script:FieldBookmark)){
                $page=[IO.File]::ReadAllText($script:FieldBookmark)
                if($page -and $script:NavigationButtons.ContainsKey($page) -and $page -ne 'Rezumat' -and (Show-PCMConfirmDialog 'Corevia • Continuare' "Reiei pagina «$page» de pe acest calculator? Nu se repetă operații." 'Reia')){
                    Invoke-PCMNavigateToTab $script:NavigationButtons[$page].DataContext
                }
            }
        }catch{}
    })
    $script:Window.Add_Closing({
        try{[IO.File]::WriteAllText($script:FieldBookmark,[string](C 'MainTabs').SelectedItem.Header)}catch{}
    })
}
$script:StartupStopwatch.Stop();$script:InitialUiReadyMs=[math]::Round($script:StartupStopwatch.Elapsed.TotalMilliseconds)
if($LayoutSmokeTest){
    $ErrorActionPreference='Stop'
    1..35|ForEach-Object {Update-PCMSamples ([pscustomobject]@{Cpu=($_*13)%55;Ram=30+($_%9);Disk=63})}
    if((C 'CpuTrend').Points.Count -ne 30){throw 'Istoric live nelimitat.'}
    $script:Window.ShowInTaskbar=$false
    $script:Window.ShowActivated=$false
    $script:Window.Opacity=0
    $script:Window.Show()
    $script:Window.UpdateLayout()
    Test-HubLayout
    # Exercise the actual WPF grid and its selector; PowerShell unwraps singletons in conditionals.
    $single=[pscustomobject]@{Severitate='Informare';Constatare='QA';ActionId=''}
    $filter=C 'CmbSeverity'
    $saved=$script:CurrentReport
    try{
        foreach($n in 0,1,3){
            $script:CurrentReport=[pscustomobject]@{Findings=@($single)*$n}
            foreach($idx in 0,1,2,3,4,0){
                $filter.SelectedIndex=$idx
                Refresh-PCMFindings
                $expected=if($idx -in 0,3){$n}else{0}
                if((C 'DgFindings').Items.Count -ne $expected){throw "Findings filter: $idx / $n"}
            }
        }
        'FINDINGS_OK empty single multiple filters'
    }finally{$script:CurrentReport=$saved;(C 'DgFindings').ItemsSource=$null}

    Show-BoardEditor (C 'EditBoard').Tag -Check
    Show-FieldPC -Check
    Show-PCMHealthDesk -Check
    $results=@()
    try {
        foreach($size in @(Get-FieldSizeMatrix)+@(@(1366,720),@(1024,710),@(910,465),@(800,530),@(640,420),@(600,380))){
            $script:Window.Width=$size[0]
            $script:Window.Height=$size[1]
            $script:Window.UpdateLayout()
            $null=$script:Window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            $view=C 'PageViewport'
            $tabs=C 'MainTabs'
            if($view.ActualWidth -le 0 -or $view.ActualHeight -le 0 -or $view.ScrollableWidth -gt 1){throw "Rezumat tăiat: $size / $($view.ScrollableWidth)"}
            $layoutWidth=(C 'WorkspaceGrid').ActualWidth
            $expectedCompact=switch([Corevia.Look]::Current.Nav){
                Compact {$true}
                Expanded {$layoutWidth -lt 970}
                default {$layoutWidth -lt 1110 -or $script:Settings.CompactMode}
            }
            if($script:NavigationCompact -ne $expectedCompact){throw "Meniu incorect: $size / $layoutWidth / $([Corevia.Look]::Current.Nav)"}
            if((C 'NavScrollViewer').ActualHeight -lt 42){throw "Meniu indisponibil: $size / $((C 'NavScrollViewer').ActualHeight)"}
            foreach($name in 'BtnGlobalCancel','CmbProfile','BtnGuidedFull','BtnGuidedQuick','BtnRunAudit','BtnQuickSaveReport','BtnTheme'){
                $button=C $name
                $point=$button.TranslatePoint([Windows.Point]::new(0,0),$script:Window.Content)
                if($button.ActualWidth -lt 20 -or $point.X -lt 0 -or ($point.X+$button.ActualWidth) -gt $script:Window.Content.ActualWidth+1){throw "$name nu încape la $size"}
            }
            if($size[0] -eq 1366 -and $size[1] -eq 720 -and $UiSnapshotPath){
                if(!$script:DarkTheme){Set-PCMTheme $true}
                Set-WorkspaceLook
                (C 'TxtAdmin').Text="$Edition  •  EXEMPLU OFFLINE"
                (C 'HostModel').Text='COREVIA-DEMO  /  Windows'
                (C 'LastAudit').Text='DEMONSTRAȚIE'
                $script:Window.UpdateLayout()
                [Corevia.FieldLanguage]::Refresh();$window.UpdateLayout()
            $root=$script:Window.Content
                $root.Background=$script:Window.Background
                $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$root.ActualWidth,[int]$root.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
                $bitmap.Render($root)
                $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
                $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
                $stream=[IO.File]::Open($UiSnapshotPath,[IO.FileMode]::Create)
                try{$encoder.Save($stream)}finally{$stream.Dispose()}
                Save-HubDemo $root (Split-Path -Parent ([IO.Path]::GetFullPath($UiSnapshotPath)))
            }
            $results+="$($size[0])x$($size[1])"
        }
        Set-PCMCompactNavigation
        $script:Window.UpdateLayout()
        if((C 'NavScrollViewer').ActualHeight -lt 42){throw 'Meniul extins este prea scund.'}
        Set-PCMCompactNavigation
        $script:Window.UpdateLayout()
        $sample=[pscustomobject]@{ComputerName='QA';CompletedAt=Get-Date;Inventory=@{'Volume locale'=@([pscustomobject]@{Unitate=$env:SystemDrive;FreeBytes=3GB})};Metrics=@{CpuLoadPct=9;MemoryUsedPct=50;Critical=0;Warnings=0}}
        $sample|Add-Member Findings @([pscustomobject]@{Categorie='Disc';Constatare='Spațiu';Severitate='Avertizare'},[pscustomobject]@{Categorie='CPU';Constatare='Temp';Severitate='Critic'})
        Set-PCMFieldMeasurement $sample Before
        $sample.Findings[0].Severitate='Critic'
        $sample.Findings=@($sample.Findings[0],[pscustomobject]@{Categorie='RAM';Constatare='RAM';Severitate='Avertizare'})
        $sample.Inventory['Volume locale'][0].FreeBytes=4GB
        Set-PCMFieldMeasurement $sample After
        if(($script:FieldDesk.AlertChanges.ItemsSource.Evoluție|Sort-Object) -join ',' -ne 'Agravată,Nereobservată,Nouă'){throw 'Evoluție incorectă a alertelor.'}
        if($script:FieldDesk.Comparison.Items.Count -ne 5 -or $script:FieldDesk.Comparison.Items[0].Diferență -ne '+1024 MiB' -or $script:FieldDesk.Symptom.Items.Count -ne 15){throw 'Intervenție: comparație sau profiluri incorecte.'}
        Reset-PCMFieldDesk
        $script:scrollChanges=0
        $view.Add_ScrollChanged({param($source,$e) if($source -eq $e.OriginalSource){$script:scrollChanges++}})
        $testTimer=[Windows.Threading.DispatcherTimer]::new([Windows.Threading.DispatcherPriority]::Send)
        $testTimer.Interval=[timespan]::FromMilliseconds(160)
        $testTimer.Add_Tick({$script:pageFrame.Continue=$false})
        $peak=0
        $pageNames=@($tabs.Items | Where-Object Header -ne 'Rezumat' | ForEach-Object Header)+@('Rezumat')
        Write-Host "PC: $($pageNames.Count) pagini / 4 dimensiuni"
        foreach($size in @(@(600,380),@(1366,720),@(800,530),@(1024,710))){
            $script:Window.Width=$size[0];$script:Window.Height=$size[1]
            foreach($name in $pageNames){
                $tabs.SelectedItem=$tabs.Items|Where-Object Header -eq $name|Select-Object -First 1
                $script:Window.UpdateLayout()
                $script:scrollChanges=0
                $script:pageFrame=[Windows.Threading.DispatcherFrame]::new()
                $testTimer.Start()
                try{[Windows.Threading.Dispatcher]::PushFrame($script:pageFrame)}finally{$testTimer.Stop()}
                $peak=[math]::Max($peak,$script:scrollChanges)
                if($script:scrollChanges -gt 15){throw "Buclă la $size / $name : $script:scrollChanges"}
                if($tabs.SelectedItem.Header -ne $name -or !$tabs.SelectedItem.Content.IsVisible){throw "Pagină indisponibilă: $name"}
                if($name -eq 'Diagnostic zilnic'){
                    $pages=$script:FieldUi.Pages
                    $initial=$pages.SelectedIndex
                    for($i=0;$i -lt $pages.Items.Count;$i++){
                        $pages.SelectedIndex=$i;$script:Window.UpdateLayout()
                        if(!$pages.SelectedContent.IsVisible -or $pages.SelectedContent.ActualWidth -lt 100){throw "Diagnostic zilnic: fila $i"}
                    }
                    $pages.SelectedIndex=$initial
                }
                if($view.ScrollableWidth -gt 1){throw "Conținut tăiat: $name / $size"}
            }
        }
        $script:Window.Width=600;$script:Window.Height=380
        $script:Window.UpdateLayout()
        $script:Settings.CompactMode=$true
        $script:Settings.ReducedMotion=$true
        $script:Settings.LiveMetrics=$false
        Update-PCMPreferences
        if((C 'LivePanel').Visibility -ne 'Collapsed'){throw 'Graficele nu s-au dezactivat.'}
        $script:Settings.CompactMode=$false
        $script:Settings.LiveMetrics=$true
        Update-PCMPreferences
        $script:PrefsTimer=[Windows.Threading.DispatcherTimer]::new()
        $script:PrefsTimer.Interval=[timespan]::FromMilliseconds(180)
        $script:PrefsTimer.Add_Tick({
            $owned=@($script:Window.OwnedWindows)
            if(!$owned.Count){return}
            $script:PrefsTimer.Stop()
            try{
                $controls=@(Get-PCMLogicalChildren $owned[0])
                $pin=$controls|Where-Object {$_ -is [Windows.Controls.Button] -and $_.Content -eq '★  Favorite'}|Select-Object -First 1
                if($pin){$pin.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))}
                if($controls|Where-Object {$_ -is [Windows.Controls.Button] -and $_.Name -eq 'EditAppearance' -and $_.IsEnabled -and $_.IsVisible}){$script:PrefsChecked=$true}
            }finally{$owned[0].Close()}
        })
        $script:Settings.FavoriteCommands=@()
        $script:PrefsTimer.Start();Show-PCMSettingsDialog
        $script:PrefsTimer.Start();Show-PCMCommandPalette
        if(!$script:PrefsChecked -or !$script:Settings.FavoriteCommands.Count -or (C 'ShortcutBar').Children.Count -lt 2){throw 'Setări / favorite indisponibile.'}
        $script:UtilitiesUi.SearchBox.Text='[test'
        $script:UtilitiesUi.SearchBox.Clear()
        (C 'MainTabs').SelectedItem=$script:OperationsUi.Tab
        $script:Window.UpdateLayout()
        $null=$script:Window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
        if((C 'PageViewport').ScrollableWidth -gt 1 -or $script:OperationsUi.History.Parent -isnot [Windows.Controls.TabItem]){throw 'Centru operații: modul îngust nu este activ.'}
        $script:Window.Width=1350
        $script:Window.UpdateLayout()
        $null=$script:Window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
        $limit=[datetime]::UtcNow.AddSeconds(2)
        while($script:OperationsUi.History.Parent -isnot [Windows.Controls.DockPanel] -and [datetime]::UtcNow -lt $limit){
            $script:Window.UpdateLayout()
            [void]$script:Window.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::ApplicationIdle)
            Start-Sleep -Milliseconds 20
        }
        if($script:OperationsUi.History.Parent -isnot [Windows.Controls.DockPanel]){throw "Istoricul nu a revenit în panou. Viewport: $((C 'PageViewport').ActualWidth) / Window: $($script:Window.ActualWidth)"}
        $testContext=[pscustomobject]@{Mode='Diagnostic';Label='Test oprire';Command='Test';Risk='Verde';Message='Simulare locală'}
        Start-PCMWorker 'Diagnostic' $testContext {Write-Progress -Activity QA -PercentComplete 37;Start-Sleep -Seconds 10} @()
        $testContext|Add-Member ExpectedSeconds 40
        $deadline=[datetime]::UtcNow.AddSeconds(3)
        while(!$script:Worker.Streams.Progress.Count -and [datetime]::UtcNow -lt $deadline){Start-Sleep -Milliseconds 25}
        Update-PCMOperationProgress
        if($script:OperationsUi.Status.Text -notmatch '(Raportat|Reported) • 37%'){throw 'Lipsește progresul.'}
        $script:Worker.Streams.Progress.Clear()
        Update-PCMOperationProgress
        if($script:OperationsUi.Status.Text -notmatch 'Estimat'){throw 'Lipsește estimarea.'}
        $previous=$script:OperationsUi.Title.Text
        Invoke-PCMCommandEntry ([pscustomobject]@{Type='Preset';Data=$null})
        if($script:OperationsUi.Title.Text -ne $previous -or (C 'NoticeBox').Visibility -ne 'Visible'){throw 'Conflict de operații.'}
        if(-not (Request-PCMStop) -or -not $script:StopHandle -or -not $script:Worker){throw 'Oprirea nu a fost inițiată.'}
        $script:layoutTicker=[Windows.Threading.DispatcherTimer]::new()
        $script:layoutFrame=[Windows.Threading.DispatcherFrame]::new()
        $script:layoutWatch=[Diagnostics.Stopwatch]::StartNew()
        $script:layoutTicker.Interval=[TimeSpan]::FromMilliseconds(40)
        $script:layoutTicker.Add_Tick({if(-not $script:Worker -or $script:layoutWatch.Elapsed.TotalSeconds -gt 5){$script:layoutFrame.Continue=$false}})
        $script:layoutTicker.Start()
        try{[Windows.Threading.Dispatcher]::PushFrame($script:layoutFrame)}finally{$script:layoutTicker.Stop()}
        if($script:Worker -or $script:Timer.IsEnabled -or -not (C 'BtnGuidedQuick').IsEnabled -or $script:RecoveredUiErrorCount){throw "Oprire eșuată: $($script:RecoveredUiErrorCount)"}
        if($script:OperationsUi.Status.Text -notin @('Oprită',[Corevia.FieldLanguage]::Translate('Oprită')) -or $script:OperationsUi.Progress.Value -ne 0){throw 'Progres după anulare.'}
        $script:Settings.KeepCrashLogs=$false
        $script:WorkflowActive=$true;$script:WorkflowIndex=0
        $script:WorkflowQueue=@([pscustomobject]@{Pas='Simulare';Stare='';Rezultat=''},[pscustomobject]@{Pas='NU EXECUTA';Stare='';Rezultat=''})
        Start-PCMWorker 'Diagnostic' $testContext {throw 'Eroare controlată QA'} @()
        $script:Timer.Stop()
        if(!$script:Handle.AsyncWaitHandle.WaitOne(4000) -or !(Request-PCMStop)){throw 'Anulare între pași eșuată.'}
        $script:Timer.Start()
        $script:layoutFrame=[Windows.Threading.DispatcherFrame]::new()
        $script:layoutWatch.Restart();$script:layoutTicker.Start()
        try{[Windows.Threading.Dispatcher]::PushFrame($script:layoutFrame)}finally{$script:layoutTicker.Stop()}
        if($script:Worker -or $script:WorkflowActive -or $script:WorkflowAdvancePending -or $script:WorkflowQueue[1].Stare -ne 'Omis' -or $script:OperationsUi.Status.Text -notin @('Eșuată',[Corevia.FieldLanguage]::Translate('Eșuată')) -or $script:RecoveredUiErrorCount){throw "Flux nesigur: $($script:OperationsUi.Status.Text)"}
        Invoke-FieldEndurance $script:Window "PC-$Edition" {
            param($seq)
            Update-PCMSamples ([pscustomobject]@{Cpu=($seq%91);Ram=(30+$seq%47);Disk=63})
            if((C 'CpuTrend').Points.Count -gt 30){throw 'Seria CPU crește peste limită.'}
            if($seq%10 -eq 0){Set-PCMCompactNavigation}
        } $SoakSeconds
        Test-WorkspaceLook
        "LAYOUT_OK $Edition $results STOP_OK RACE_OK PANELS_OK PEAK=$peak"
    } finally { $script:Window.Close() }
    return
}
if($SmokeTest){
  $lazyStartupReady=(-not $script:UtilitiesLoaded -and -not $script:HardeningLoaded -and -not $script:ReportsLoaded)
  Refresh-PCMUtilities;Refresh-PCMHardeningView
  $deadline=[datetime]::UtcNow.AddSeconds(90)
  while($script:PanelJobs.Count -and [datetime]::UtcNow -lt $deadline){Receive-PCMPanelJobs;Start-Sleep -Milliseconds 40}
  if(!$script:UtilitiesLoaded -or !$script:HardeningLoaded -or $script:PanelJobs.Count){throw 'Verificările de fundal nu s-au încheiat.'}
  $samples=@([pscustomobject]@{CpuPct=10;MemoryCommittedPct=35;DiskActivePct=5},[pscustomobject]@{CpuPct=55;MemoryCommittedPct=42;DiskActivePct=80},[pscustomobject]@{CpuPct=20;MemoryCommittedPct=39;DiskActivePct=15})

 $findingSample=[pscustomobject]@{Severitate='Avertizare';Categorie='Stocare';Constatare='Spațiu liber redus';Detalii='Volumul de sistem are mai puțin de 15% spațiu liber.';Recomandare='Eliberează spațiu și verifică din nou.';ActionId='AnalyzeStorage'}
 $findingRows=@([pscustomobject]@{Severitate='Critic';Categorie='Securitate';Constatare='Protecție necesară';Detalii='Exemplu vizual pentru stare critică.';Recomandare='Intervenție prioritară.';ActionId='DefenderQuickScan'},$findingSample,[pscustomobject]@{Severitate='Informare';Categorie='Sistem';Constatare='Date colectate';Detalii='Exemplu vizual informativ.';Recomandare='Revizuiește rezultatul.';ActionId=''},[pscustomobject]@{Severitate='OK';Categorie='Rețea';Constatare='Conectivitate stabilă';Detalii='Exemplu vizual pentru stare normală.';Recomandare='Nicio acțiune.';ActionId=''})
 (C 'DgFindings').ItemsSource=$findingRows;(C 'DgDashboard').ItemsSource=$findingRows;(C 'DgFindings').SelectedItem=$findingSample;Update-PCMFindingButtons $false;$findingText=Get-PCMFindingDetailText $findingSample
 $findingDetailsReady=($script:BtnFindingDetails.IsEnabled -and $script:BtnFindingAction.IsEnabled -and $findingText -match 'CE S-A GĂSIT EXACT:' -and $findingText -match 'CE ÎNSEAMNĂ:' -and $findingText -match 'VERIFICARE / REMEDIERE:' -and $findingText -match 'AnalyzeStorage')
 $logoLoaded=[bool]((C 'ImgCoreviaLogo').Source -and (C 'LogoPanel').Visibility -ne [Windows.Visibility]::Collapsed)
    Draw-PCMPerformanceChart $samples
 $script:UtilitiesUi.Grid.SelectedIndex=0;(C 'MainTabs').SelectedItem=$script:UtilitiesUi.Tab
 $paddingSetter=@($script:UtilitiesUi.Grid.RowStyle.Setters|Where-Object Property -eq ([Windows.Controls.Control]::PaddingProperty)|Select-Object -First 1)
 $utilitiesWasVisible=$script:Window.IsVisible;if(-not $utilitiesWasVisible){$script:Window.Show()};$script:Window.UpdateLayout();$utilityRow=$script:UtilitiesUi.Grid.ItemContainerGenerator.ContainerFromIndex(0)
 $utilitiesPageReady=([string](C 'MainTabs').SelectedItem.Header -eq 'Utilitare' -and $paddingSetter -and $paddingSetter.Value -is [Windows.Thickness] -and $utilityRow -and $utilityRow.Padding.Left -eq 2);if(-not $utilitiesWasVisible){$script:Window.Hide()}
 $navStyle=$script:NavigationButtons['Rezumat'].Style;$templateSetter=@($navStyle.Setters|Where-Object Property -eq ([Windows.Controls.Control]::TemplateProperty)|Select-Object -First 1);$hoverTrigger=if($templateSetter){@($templateSetter.Value.Triggers|Where-Object{$_.Property -eq [Windows.UIElement]::IsMouseOverProperty}|Select-Object -First 1)}else{@()}
 $navigationHoverReadable=($hoverTrigger -and @($hoverTrigger.Setters).Count -ge 3 -and [string]$script:BtnGlobalUtilities.ToolTip -match 'portabilă')
 if($script:NavigationCompact){Set-PCMCompactNavigation}
 Set-PCMCompactNavigation
 $compactNavigationClean=((C 'NavColumn').Width.Value -eq 74 -and (C 'NavigationHeaderText').Visibility -eq [Windows.Visibility]::Collapsed -and (C 'TxtSessionMemoryHint').Visibility -eq [Windows.Visibility]::Collapsed -and [string](C 'ChkOfflineMode').Content -eq 'OFFLINE' -and ([string](C 'BtnTheme').Content).Length -eq 1 -and [string]$script:BtnGlobalUtilities.Content -eq '▣' -and [string]$script:BtnGlobalReport.Content -eq '↓')
 Set-PCMCompactNavigation;$compactNavigationClean=($compactNavigationClean -and (C 'NavigationHeaderText').Visibility -eq [Windows.Visibility]::Visible -and (C 'TxtSessionMemoryHint').Visibility -eq [Windows.Visibility]::Collapsed -and [string](C 'ChkOfflineMode').Content -eq 'OFFLINE')
 $auditPresentation=Get-PCMAuditCompletionPresentation ([pscustomobject]@{OverallStatus='Critic';DurationSeconds=12.3;Metrics=[pscustomobject]@{Critical=1;Warnings=2};Findings=@([pscustomobject]@{Severitate='Critic';Categorie='Stocare';Constatare='Disc critic';Detalii='Detaliu test'});AuditErrors=@('Windows Update: acces refuzat')})
 $auditStatusSemantic=($auditPresentation.Status -eq 'Audit finalizat • stare critică' -and $auditPresentation.Details -match 'Disc critic' -and $auditPresentation.Details -match 'Windows Update: acces refuzat')
 (C 'MainTabs').SelectedItem=$script:BenchmarkUi.Tab
 $clickEvent=New-Object Windows.RoutedEventArgs([Windows.Controls.Button]::ClickEvent)
  $script:BtnGlobalReport.RaiseEvent($clickEvent);$navigationAtRest=([string](C 'MainTabs').SelectedItem.Header -eq 'Rapoarte')
  Set-PCMState $true 'Test stare ocupată';$busyClick=New-Object Windows.RoutedEventArgs([Windows.Controls.Button]::ClickEvent);$script:NavigationButtons['Rezumat'].RaiseEvent($busyClick);$navigationWhileBusy=($script:NavigationButtons['Rezumat'].IsEnabled -and [string](C 'MainTabs').SelectedItem.Header -eq 'Rezumat');$findingDetailsReady=($findingDetailsReady -and $script:BtnFindingDetails.IsEnabled -and -not $script:BtnFindingAction.IsEnabled);Set-PCMState $false 'Pregătit'
Show-CoreviaHandover -Check
$fieldReady=($script:FieldUi.Pages.Items.Count -eq 4 -and @($script:TaggedButtons|Where-Object{[string]$_.Tag -like 'Field:*'}).Count -ge 8);$redactionReady=((C 'CmbRedactionProfile').Items.Count -eq 4 -and (C 'BtnPreviewRedacted') -and (Get-Command Protect-PCMReportForExport -ErrorAction SilentlyContinue));$pcTriageCount=$script:TriageUi.Profile.Items.Count;$triageReady=($pcTriageCount -eq 15 -and $script:TriageUi.PrintQuickPanel);$guideReady=($script:PCGuideUi.Entries.Count -ge 65 -and $script:NavigationButtons.ContainsKey('Ghid PC'));$reportUiReady=((C 'BtnPreviewCurrentReport') -and (C 'BtnSaveHtmlReport') -and (C 'BtnPreviewRedacted') -and (Get-Command Export-PCMAuditHtml -ErrorAction SilentlyContinue));$pcIsolated=(-not $script:NavigationButtons.ContainsKey('Rețea') -and -not (Get-Command Start-PCMNetworkOperation -ErrorAction SilentlyContinue))
 $quickAuditSource=[IO.File]::ReadAllText((Join-Path $script:ToolRoot 'MaintenanceTool.ps1'));$quickAuditReady=([string](C 'BtnGuidedQuick').Content -match 'Audit rapid' -and [string](C 'BtnGuidedQuick').ToolTip -match 'nu pornește mentenanța ghidată' -and $quickAuditSource -match "\(C 'BtnGuidedQuick'\)\.Add_Click\(\{Start-PCMQuickAudit\}\)" -and $quickAuditSource -match 'function Start-PCMQuickAudit\s*\{\s*Start-PCMAudit -AuditMode Rapid')
 $continueFixture=[pscustomobject]@{Success=$true;Summary='Pachet QA pregătit.';Details='Fixture local pentru verificarea butonului Continuă.';ExitCode=0;RebootRecommended=$false;Package=(Join-Path $script:ToolRoot 'MaintenanceTool.ps1')};$continueContext=[pscustomobject]@{Mode='Utility';Label='Utilitar QA';StartedAt=Get-Date};Show-PCMOperationResult $continueFixture $continueContext '' $false;$operationContinueReady=($script:OperationsUi.ContinueButton.Visibility -eq [Windows.Visibility]::Visible -and $script:OperationsUi.ContinueTarget.Path -eq $continueFixture.Package);Draw-PCMPerformanceChart $samples;(C 'MainTabs').SelectedItem=((C 'MainTabs').Items|Where-Object{[string]$_.Header -eq 'Rezumat'}|Select-Object -First 1)
 Set-PCMTheme $true
 $mainWasVisible=$script:Window.IsVisible;if(-not $mainWasVisible){$script:Window.Show();$script:Window.UpdateLayout()};$script:FindingDialogOpened=$false;$script:FindingDialogTestTimer=New-Object Windows.Threading.DispatcherTimer;$script:FindingDialogTestTimer.Interval=[TimeSpan]::FromMilliseconds(120);$script:FindingDialogTestTimer.Add_Tick({$owned=@($script:Window.OwnedWindows);if($owned.Count){$script:FindingDialogOpened=$true;$script:FindingDialogTestTimer.Stop();$owned[0].Close()}});$script:FindingDialogTestTimer.Start();Show-PCMFindingDetails $findingSample;$script:FindingDialogTestTimer.Stop();$findingDetailsReady=($findingDetailsReady -and $script:FindingDialogOpened);if(-not $mainWasVisible){$script:Window.Hide()}

 $dashboardTitle=@(Get-PCMLogicalChildren $script:Window|Where-Object{$_ -is [Windows.Controls.TextBlock] -and $_.Text -in @('Constatări prioritare',[Corevia.FieldLanguage]::Translate('Constatări prioritare'))}|Select-Object -First 1)
  $darkThemeReadable=([string](C 'DgDashboard').Foreground -in @('#FFF8FAFC','#FFEAF8FF') -and (C 'DgDashboard').ColumnHeaderStyle -and $dashboardTitle -and [string]$dashboardTitle[0].Foreground -ne '#FF000000')
  $cellStyle=$script:Window.FindResource([Windows.Controls.DataGridCell]);$transparentCell=@($cellStyle.Setters|Where-Object Property -eq ([Windows.Controls.Control]::BackgroundProperty)|Where-Object{[string]$_.Value -eq '#00FFFFFF'}).Count -gt 0
  $rowColorsReady=($transparentCell -and [string](C 'DgDashboard').Tag -eq 'FindingGrid' -and (C 'DgDashboard').RowStyle.Triggers.Count -ge 4 -and [string]$script:DgAppUpdates.Tag -eq 'AppUpdateGrid' -and $script:DgAppUpdates.RowStyle.Triggers.Count -ge 4)
  $globalCancelCompact=((C 'BtnGlobalCancel').Height -le 34 -and (C 'BtnGlobalCancel').MinHeight -eq 0 -and (C 'BtnGlobalCancel').VerticalAlignment -eq [Windows.VerticalAlignment]::Center)
 $scrollbarsHidden=((C 'NavScrollViewer').VerticalScrollBarVisibility -eq [Windows.Controls.ScrollBarVisibility]::Hidden)
  if($UiSnapshotPath){
    $snapshotFolder=Split-Path -Parent $UiSnapshotPath;if($snapshotFolder -and -not(Test-Path -LiteralPath $snapshotFolder)){$null=New-Item -ItemType Directory -Path $snapshotFolder -Force}
     if($UiSnapshotLight){Set-PCMTheme $false}

   (C 'MainTabs').SelectedItem=((C 'MainTabs').Items|Where-Object{[string]$_.Header -eq $UiSnapshotPage}|Select-Object -First 1);$snapshotChangedCompact=$false;if($UiSnapshotCompact -and -not $script:NavigationCompact){Set-PCMCompactNavigation;$snapshotChangedCompact=$true}
   [Windows.Media.RenderOptions]::ProcessRenderMode=[Windows.Interop.RenderMode]::SoftwareOnly;$script:Window.Show();$script:Window.UpdateLayout();$renderFrame=New-Object Windows.Threading.DispatcherFrame;$renderTimer=New-Object Windows.Threading.DispatcherTimer;$renderTimer.Interval=[TimeSpan]::FromMilliseconds(350);$renderTimer.Add_Tick({$renderTimer.Stop();$renderFrame.Continue=$false});$renderTimer.Start();[Windows.Threading.Dispatcher]::PushFrame($renderFrame);$script:Window.UpdateLayout();$bitmap=New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$script:Window.ActualWidth,[int]$script:Window.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32);$bitmap.Render($script:Window);$encoder=New-Object Windows.Media.Imaging.PngBitmapEncoder;$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap));$stream=[IO.File]::Open($UiSnapshotPath,[IO.FileMode]::Create);try{$encoder.Save($stream)}finally{$stream.Dispose()};$script:Window.Hide()
   if($snapshotChangedCompact){Set-PCMCompactNavigation}
  }
   $script:StartupPickerDialogOpened=$false;$script:StartupPickerTestTimer=New-Object Windows.Threading.DispatcherTimer;$script:StartupPickerTestTimer.Interval=[TimeSpan]::FromMilliseconds(120);$script:StartupPickerTestTimer.Add_Tick({$owned=@($script:Window.OwnedWindows);if($owned.Count){$script:StartupPickerDialogOpened=$true;$script:StartupPickerTestTimer.Stop();$owned[0].Close()}});$script:StartupPickerTestTimer.Start();$startupPickerChoice=Show-PCMStartupAuditDialog;$script:StartupPickerTestTimer.Stop();$startupPickerReady=($script:StartupPickerDialogOpened -and [string]$startupPickerChoice.Mode -eq 'None' -and [string]$startupPickerChoice.Module -in @('PC','Network') -and @(Get-PCMStartupAuditDefinitions).Count -eq 5)
  $visitedPages=New-Object 'System.Collections.Generic.List[string]';$uiPageSweepReady=$true;$recoveredBefore=[int]$script:RecoveredUiErrorCount;try{foreach($cycle in 1..4){foreach($module in @('PC')){Set-PCMModule $module;foreach($tab in @((C 'MainTabs').Items)){$null=(C 'MainTabs').SelectedItem=$tab;Ensure-PCMPageData ([string]$tab.Header);$script:Window.UpdateLayout();if(-not $tab.Content){throw "Pagina $module/$($tab.Header) nu are conținut."};$visitedPages.Add("$cycle/$module/$($tab.Header)")|Out-Null}}}}catch{$uiPageSweepReady=$false};Set-PCMModule 'PC';$uiPageSweepReady=($uiPageSweepReady -and $visitedPages.Count -ge (4*(C 'MainTabs').Items.Count) -and [int]$script:RecoveredUiErrorCount -eq $recoveredBefore)
  $visibleFooterButtons=@((C 'NavFooter').Children|Where-Object{$_ -is [Windows.Controls.Button] -and $_.Visibility -eq [Windows.Visibility]::Visible});$headerControlsReady=((C 'ChkOfflineMode') -is [Windows.Controls.Primitives.ToggleButton] -and [string](C 'ChkOfflineMode').Content -eq 'OFFLINE' -and ([string](C 'BtnTheme').Content).Length -eq 1 -and $visibleFooterButtons.Count -eq 3 -and @($visibleFooterButtons|Where-Object{[string]$_.Content -match 'SESIUNE'}).Count -eq 0)
  $utilityContracts=@(Test-PCMUtilityLaunchContracts -ToolRoot $script:ToolRoot);$buttonContracts=Test-PCMUiButtonContracts;$v2Next=Get-PCMNextBestAction -Findings $findingRows -Edition $script:Edition -AvailableActionIds @($script:ActionMap.Keys);$commandEntries=@(Get-PCMCommandEntries);$commandPaletteReady=((Get-Command Show-PCMCommandPalette -ErrorAction SilentlyContinue) -and $script:BtnCommandPalette -and $commandEntries.Count -gt 50);$reliabilityReady=((Get-Command Write-PCMCrashLog -ErrorAction SilentlyContinue) -and (Get-Command Get-PCMReleaseReadiness -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath (Join-Path $script:ToolRoot 'Corevia PC Toolkit LITE.exe')))
  Set-PCMTheme $false;$workflow=@(Get-PCMWorkflowDefinition -Profile Complet -Edition $script:Edition -OfflineMode)
  [pscustomobject]@{Result='OK';Edition=$script:Edition;WindowTitle=$script:Window.Title;OperatorIdentity=$script:OperatorIdentity.DisplayName;ConfigSchema=$script:Settings.SchemaVersion;Presets=@(Get-PCMInterventionPresets).Count;CommandPaletteReady=[bool]$commandPaletteReady;NextActionReady=($v2Next.Titlu -eq 'Protecție necesară' -and (($script:Edition -eq 'Full' -and $v2Next.ActionId -eq 'DefenderQuickScan') -or ($script:Edition -eq 'Lite' -and $v2Next.Target -eq 'Securitate')));UtilityContracts=$utilityContracts.Count;UtilityContractsValid=(@($utilityContracts|Where-Object{-not $_.Valid}).Count -eq 0);ButtonContractsChecked=$buttonContracts.Checked;ButtonContractsValid=$buttonContracts.Valid;UnhandledButtons=@($buttonContracts.Invalid).Count;ReliabilityReady=[bool]$reliabilityReady;RecoveredUiErrors=[int]$script:RecoveredUiErrorCount;HeaderControlsReady=[bool]$headerControlsReady;StartupUiReadyMs=$script:InitialUiReadyMs;LazyStartupReady=$lazyStartupReady;StartupAuditModes=@(Get-PCMStartupAuditDefinitions).Count;StartupPickerReady=$startupPickerReady;LogoLoaded=$logoLoaded;FindingDetailsReady=$findingDetailsReady;TacticalThemeReady=([string]$script:Window.FontFamily -eq 'Segoe UI' -and $script:Window.TryFindResource([Windows.Controls.CheckBox]) -and (C 'WorkspaceGrid') -and $script:Window.TryFindResource('FieldGridLight') -and $script:Window.TryFindResource('FieldGridDark'));TaggedButtons=$script:TaggedButtons.Count;ActionCards=$script:ActionDefinitions.Count;CoreModules=@($script:Paths.Values|Where-Object{Test-Path $_}).Count;Utilities=@($script:UtilitiesUi.AllItems).Count;UtilityCategories=$script:UtilitiesUi.CategoryBox.Items.Count;UtilitiesPageReady=$utilitiesPageReady;OperationContinueReady=[bool]$operationContinueReady;AppUpgradeSimpleReady=if($script:Edition -eq 'Full'){$script:ActionMap['UpgradeSelectedApp'].Risk -eq 'Portocaliu'}else{$script:BtnUpgradeSelectedApp.Visibility -eq [Windows.Visibility]::Collapsed};PcIsolated=$pcIsolated;QuickAuditReady=[bool]$quickAuditReady;TriageReady=$triageReady;TriageProfiles=$pcTriageCount;FieldDiagnosticsReady=$fieldReady;RedactionReady=[bool]$redactionReady;RedactionProfiles=(C 'CmbRedactionProfile').Items.Count;GuideReady=$guideReady;GuideEntries=$script:PCGuideUi.Entries.Count;UiPageSweepReady=[bool]$uiPageSweepReady;UiPagesVisited=$visitedPages.Count;ReportUiReady=[bool]$reportUiReady;ButtonChromeReady=[bool]$script:Window.TryFindResource([Windows.Controls.Button]).Setters;RowColorsReady=[bool]$rowColorsReady;GlobalCancelCompact=[bool]$globalCancelCompact;BenchmarkProfile=[string]$script:BenchmarkUi.Profile.SelectedItem;WorkflowSteps=$workflow.Count;NavigationItems=$script:NavigationButtons.Count;NavigationAtRest=$navigationAtRest;NavigationWhileBusy=$navigationWhileBusy;NavigationHoverReadable=$navigationHoverReadable;CompactNavigationClean=$compactNavigationClean;AuditStatusSemantic=$auditStatusSemantic;DarkThemeReadable=$darkThemeReadable;ScrollbarsHidden=$scrollbarsHidden;DarkThemeRestored=(-not $script:DarkTheme);DashboardColumnWidths=@((C 'DgDashboard').Columns|ForEach-Object{"$($_.Header)=$([math]::Round($_.ActualWidth))"}) -join ', ';GraphElements=$script:OperationsUi.Chart.Children.Count;Integrity=$script:IntegrityStatus.Status;Signatures=$script:SignatureStatus.Summary;RequiresElevation=($script:Edition -eq 'Full')}
 $script:Window.Close();return
}
$script:Window.Add_ContentRendered({
    if($script:AutoStarted){return}
    $script:AutoStarted=$true
    if($script:Splash){$script:Splash.Close();$script:Splash=$null}
    Show-PCMMainWindowForeground
    $steps=@(Get-PCMWorkflowDefinition -Profile Rapid -Edition $script:Edition -OfflineMode:$script:OfflineMode);$script:WorkflowUi.Queue.ItemsSource=$steps;$estimate=Get-PCMWorkflowEstimate $steps;$script:WorkflowUi.State.Text="Profil rapid pregătit: $($estimate.Pași) pași, aproximativ $($estimate.Minute) minute. Alege auditul de pornire sau intră fără scanare; fluxul ghidat rămâne disponibil separat."
    Add-PCMSessionEventLog 'Sesiune' 'Corevia PC Toolkit pornit' "$($script:Edition.ToUpperInvariant()) v$script:ToolVersion • $($script:OperatorIdentity.DisplayName)" 'OK'
    if($AuditSmokeTest){
        $script:OfflineMode=$true
        (C 'ChkOfflineMode').IsChecked=$true
        if($AuditTestProfile -eq 'Pair'){Start-PCMAudit -AuditMode Rapid -FieldPhase Before}
        else{Start-PCMAudit -AuditMode $AuditTestProfile}
        return
    }
    (C 'TxtFooterHint').Text="$($script:OperatorIdentity.DisplayName.ToUpperInvariant()) // RAPORT ÎN MEMORIE PÂNĂ LA EXPORT"
    if($SafeMode){$script:OfflineMode=$true;(C 'ChkOfflineMode').IsChecked=$true;Set-PCMState $false 'Mod sigur · LITE • fără audit automat';return}
    if($script:Desk.Cover.IsVisible){
        if($script:Settings.StartDashboard -ne $false -or $DeskTool -or $script:Desk.Private){return}
        Set-DeskVisible $false
    }
    if([bool]$script:Settings.ShowStartupAudit){Show-PCMStartupAuditPicker}else{$mode=[string]$script:Settings.DefaultAudit;if($mode -in 'Rapid','Complet','Apps','Hardware','Security'){Start-PCMAudit -AuditMode $mode}else{Set-PCMState $false 'Pregătit — pornire fără audit conform configurării.'}}
})
$script:Window.Add_Closing({
 param($sender,$eventArgs)
 if($script:Worker){
     $eventArgs.Cancel=$true
     if($script:CompletingOperation){return}
     $script:Timer.Stop()
     try{
         if($AuditSmokeTest -or (Show-PCMConfirmDialog 'Operație în curs' 'Aplicația se va închide după oprirea operației. Modificările deja efectuate se păstrează.' 'Închide și oprește' '#B91C1C')){
             $script:CloseAfterStop=Request-PCMStop
         }
     }finally{$script:Timer.Start()}
     return
 }
 if($AuditSmokeTest){return}
 if($script:CurrentReport -and -not $script:CurrentReportSaved){if(-not(Show-PCMConfirmDialog 'Raport nesalvat' 'Raportul curent nu a fost exportat. Închiderea aplicației va elimina rezultatul din memorie.' 'Închide fără export' '#B91C1C')){$eventArgs.Cancel=$true;return}}
 if(-not $SmokeTest -and !$SafeMode){try{$script:Settings.DarkTheme=[bool]$script:DarkTheme;$script:Settings.OfflineMode=[bool]$script:OfflineMode;$script:Settings.LastModule=[string]$script:ActiveModule;$null=Save-PCMOperatorSettings -ToolRoot $script:ToolRoot -Settings $script:Settings}catch{}}
})
$script:AuditSmokeTimer=$null;$script:AuditSmokeNavigation=$false;$script:AuditSmokeTimedOut=$false;$script:AuditSmokeStarted=Get-Date
if($AuditSmokeTest){
 $script:Window.ShowInTaskbar=$false;$script:Window.ShowActivated=$false;$script:Window.Opacity=0
 $script:AuditSmokeTimer=New-Object Windows.Threading.DispatcherTimer;$script:AuditSmokeTimer.Interval=[TimeSpan]::FromMilliseconds(500)
 $script:AuditSmokeTimer.Add_Tick({
   if($script:Worker -and -not $script:AuditSmokeNavigation){$click=New-Object Windows.RoutedEventArgs([Windows.Controls.Button]::ClickEvent);$script:BtnGlobalReport.RaiseEvent($click);$script:AuditSmokeNavigation=([string](C 'MainTabs').SelectedItem.Header -eq 'Rapoarte')}
   $elapsed=((Get-Date)-$script:AuditSmokeStarted).TotalSeconds
   if($elapsed -gt 180){$script:AuditSmokeTimedOut=$true;$script:AuditSmokeTimer.Stop();$script:Window.Close()}
   elseif($script:AutoStarted -and -not $script:Worker){
       if($AuditTestProfile -eq 'Pair' -and !$script:TestAfterStarted -and $script:FieldDesk.BeforeData){
           $script:TestAfterStarted=$true
           $script:CurrentReportSaved=$true # disposable audit fixture; never show an overwrite prompt
           Start-PCMAudit -AuditMode Rapid -FieldPhase After
           return
       }
       $script:AuditSmokeTimer.Stop()
       $script:Window.Close()
   }
 })
 $script:AuditSmokeTimer.Start()
}
$null=$script:Window.ShowDialog()
if($AuditSmokeTest){
 if($script:AuditSmokeTimer){$script:AuditSmokeTimer.Stop()}
 $fieldOk=($script:FieldDesk.AfterData.Throughput -gt 0 -and $script:FieldDesk.Comparison.Items.Count -ge 5 -and $script:CurrentReport.Inventory['Intervenție - predare'].Count -eq 5)
 $rowsOK=((C 'DgFindings').Items.Count -eq @($script:CurrentReport.Findings).Count)
 $auditOk=($script:CurrentReport -and -not $script:AuditSmokeTimedOut -and ($fieldOk -or $AuditTestProfile -ne 'Pair') -and $rowsOK -and $script:OperationsUi.ExitValue.Text -eq '0' -and $script:OperationsUi.Progress.Value -eq 100)
 $auditErrors=@($script:CurrentReport.AuditErrors|Where-Object{$_});$firstAuditError=if($auditErrors.Count){[string]$auditErrors[0]}else{''};$auditErrorDetailsVisible=if($firstAuditError){$script:OperationsUi.Details.Text -match [regex]::Escape($firstAuditError)}else{$script:OperationsUi.Details.Text -match 'Niciuna'}
 [pscustomobject]@{Result=if($auditOk){'OK'}else{'FAIL'};Edition=$script:Edition;AutoStarted=$script:AutoStarted;AuditCompleted=[bool]$script:CurrentReport;FieldComparison=$fieldOk;ProgressReported=[bool]$script:MeasuredAudit;NavigationDuringAudit=$script:AuditSmokeNavigation;TimedOut=$script:AuditSmokeTimedOut;Findings=if($script:CurrentReport){@($script:CurrentReport.Findings).Count}else{0};InventorySections=if($script:CurrentReport){$script:CurrentReport.Inventory.Count}else{0};AuditErrors=$auditErrors.Count;OperationStatus=$script:OperationsUi.Status.Text;AuditStatusSemantic=($script:OperationsUi.Status.Text -like 'Audit finalizat*' -and $script:OperationsUi.Status.Text -ne 'Eroare');AuditErrorDetailsVisible=$auditErrorDetailsVisible;ElapsedSeconds=[math]::Round(((Get-Date)-$script:AuditSmokeStarted).TotalSeconds,1)}
 if($auditOk){return}else{throw 'Audit smoke test failed.'}
}
