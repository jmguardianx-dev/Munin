param(
    [string]$Payload = $PSScriptRoot,
    [string]$SetupExe = '',
    [switch]$Uninstall
)
# Muninn Setup - installs or removes Muninn for the current user. Created by Joel Michael (jmguardianx@gmail.com)
$ErrorActionPreference = 'Stop'
$AppName = 'Muninn'; $AppVersion = '2.2'; $Publisher = 'Joel Michael'; $Contact = 'jmguardianx@gmail.com'
$RegKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Muninn'
$StartLnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Muninn.lnk'
$DeskLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Muninn.lnk'
$DefaultDir = Join-Path $env:LOCALAPPDATA 'Programs\Muninn'
$AppFiles = @('Muninn.ps1', 'Muninn.bat', 'Muninn.exe', 'Muninn.ico', 'README.txt')
$AppDirs = @('src', 'ui', 'fonts')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

$existing = $null
try { $existing = Get-ItemProperty -Path $RegKey -ErrorAction Stop } catch { }
$InstallDir = $DefaultDir
if ($existing -and $existing.InstallLocation) { $InstallDir = $existing.InstallLocation }

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Muninn Setup" Width="640" Height="500" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Foreground="#ECE8E2"
        UseLayoutRounding="True">
  <Window.Resources>
    <!-- Muninn "Runestone and raven": raven ink with one rune-red accent -->
    <SolidColorBrush x:Key="Accent" Color="#E0664A"/>
    <SolidColorBrush x:Key="AccentFg" Color="#1A0D09"/>
    <SolidColorBrush x:Key="Sub" Color="#9B968F"/>
    <SolidColorBrush x:Key="Line" Color="#2A2E33"/>
    <FontFamily x:Key="Display">Georgia</FontFamily>
    <Geometry x:Key="Raven">F0 M22,93 L33,71 C37,56 45,44 55,38 C60,32 64,27 70,24.5 C74,22.5 79,22.5 82.5,24 C88,25.5 93,28.5 98,33.5 C92,35 86.5,36.5 82,39 L80,41.5 L77.5,40.5 L76.5,44.5 L74,43.5 L72.5,48 C72,57.5 68,66 60,72 C53,77 45,81 37,84 L30,94 Z M76.6,28.6 a2,2 0 1,0 4,0 a2,2 0 1,0 -4,0 Z</Geometry>
    <Style x:Key="FocusRing">
      <Setter Property="Control.Template"><Setter.Value><ControlTemplate>
        <Border BorderBrush="#F0876C" BorderThickness="2" CornerRadius="10" Margin="-3"/>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#ECE8E2"/>
      <Setter Property="Background" Value="#23272B"/>
      <Setter Property="Padding" Value="22,10"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid x:Name="root" RenderTransformOrigin="0.5,0.5" Background="Transparent">
              <Grid.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
              <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8"/>
              <Border x:Name="hl" Background="{TemplateBinding Foreground}" CornerRadius="8" Opacity="0"/>
              <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="hl" Storyboard.TargetProperty="Opacity" To="0.08" Duration="0:0:0.12"/></Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName="hl" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.2"/></Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="root" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)"><SplineDoubleKeyFrame KeyTime="0:0:0.1" Value="0.97" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="root" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)"><SplineDoubleKeyFrame KeyTime="0:0:0.1" Value="0.97" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="root" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)"><SplineDoubleKeyFrame KeyTime="0:0:0.18" Value="1" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="root" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)"><SplineDoubleKeyFrame KeyTime="0:0:0.18" Value="1" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Main" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="Foreground" Value="{StaticResource AccentFg}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Padding" Value="34,12"/>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#ECE8E2"/>
      <Setter Property="Margin" Value="0,5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{StaticResource FocusRing}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Background="Transparent">
              <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Grid>
                <Border Width="36" Height="20" CornerRadius="10" Background="#2C3035" BorderBrush="#33383E" BorderThickness="1"/>
                <Border x:Name="on" Width="36" Height="20" CornerRadius="10" Background="{StaticResource Accent}" Opacity="0"/>
                <Ellipse x:Name="knob" Width="14" Height="14" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
                  <Ellipse.RenderTransform><TranslateTransform X="0"/></Ellipse.RenderTransform>
                </Ellipse>
              </Grid>
              <ContentPresenter Grid.Column="1" Margin="11,0,0,0" VerticalAlignment="Center"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Trigger.EnterActions><BeginStoryboard><Storyboard>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="knob" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)"><SplineDoubleKeyFrame KeyTime="0:0:0.2" Value="16" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                  <DoubleAnimation Storyboard.TargetName="on" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.15"/>
                </Storyboard></BeginStoryboard></Trigger.EnterActions>
                <Trigger.ExitActions><BeginStoryboard><Storyboard>
                  <DoubleAnimationUsingKeyFrames Storyboard.TargetName="knob" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)"><SplineDoubleKeyFrame KeyTime="0:0:0.2" Value="0" KeySpline="0.23,1 0.32,1"/></DoubleAnimationUsingKeyFrames>
                  <DoubleAnimation Storyboard.TargetName="on" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.15"/>
                </Storyboard></BeginStoryboard></Trigger.ExitActions>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Flight" TargetType="ProgressBar">
      <Setter Property="Height" Value="28"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" Height="6" CornerRadius="3" Background="#2C3035" VerticalAlignment="Bottom"/>
              <Grid x:Name="PART_Indicator" HorizontalAlignment="Left">
                <Border Height="6" CornerRadius="3" Background="{StaticResource Accent}" VerticalAlignment="Bottom"/>
                <Viewbox Width="20" Height="20" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-2,-12,0">
                  <Path Data="{StaticResource Raven}" Fill="#ECE8E2"/>
                </Viewbox>
              </Grid>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border Margin="14" CornerRadius="16" BorderBrush="#2A2E33" BorderThickness="1" Background="#141619">
    <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="6" Direction="270" Opacity="0.45"/></Border.Effect>
    <Grid>
      <DockPanel x:Name="TitleBar" VerticalAlignment="Top" Height="44" Background="Transparent" LastChildFill="False">
        <TextBlock DockPanel.Dock="Left" x:Name="WinTitle" Text="Muninn Setup" Margin="20,0,0,0" VerticalAlignment="Center" Foreground="{StaticResource Sub}" FontSize="12"/>
        <Button x:Name="CloseX" DockPanel.Dock="Right" Padding="12,9" Margin="0,6,10,0" Background="Transparent" ToolTip="Close">
          <Path Data="M0,0 L10,10 M10,0 L0,10" Stroke="#ECE8E2" StrokeThickness="1.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Width="10" Height="10"/>
        </Button>
      </DockPanel>

      <Grid x:Name="PageWelcome" Margin="40,44,40,30">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel Grid.Row="0" HorizontalAlignment="Center">
          <Grid Width="96" Height="70" HorizontalAlignment="Center">
            <Viewbox Width="58" Height="58" HorizontalAlignment="Center" VerticalAlignment="Top"><Path Data="{StaticResource Raven}" Fill="#ECE8E2"/></Viewbox>
            <Border Height="4" CornerRadius="2" VerticalAlignment="Bottom" Background="{StaticResource Accent}"/>
          </Grid>
          <TextBlock x:Name="Headline" Text="Install Muninn" FontFamily="{DynamicResource Display}" FontSize="38" HorizontalAlignment="Center" Margin="0,10,0,-2"/>
          <TextBlock Text="Fetch anything. Shrink everything." Foreground="{StaticResource Sub}" FontSize="13.5" HorizontalAlignment="Center"/>
        </StackPanel>
        <StackPanel Grid.Row="1" Margin="0,22,0,0" x:Name="Options">
          <TextBlock Text="Install to" Foreground="{StaticResource Sub}" FontSize="12" FontWeight="SemiBold" Margin="0,0,0,6"/>
          <DockPanel>
            <Button x:Name="ChangeDir" DockPanel.Dock="Right" Content="Change" Padding="16,8" Margin="8,0,0,0"/>
            <Border CornerRadius="8" Background="#191C1F" BorderBrush="#33383E" BorderThickness="1" Padding="12,9">
              <TextBlock x:Name="DirText" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
            </Border>
          </DockPanel>
          <Grid Margin="0,14,0,0">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
            <StackPanel Grid.Column="0">
              <CheckBox x:Name="OptDesktop" Content="Desktop shortcut" IsChecked="True"/>
              <CheckBox x:Name="OptStart" Content="Start menu shortcut" IsChecked="True"/>
            </StackPanel>
            <StackPanel Grid.Column="1">
              <CheckBox x:Name="OptLaunch" Content="Open Muninn when done" IsChecked="True"/>
            </StackPanel>
          </Grid>
          <TextBlock x:Name="Note" Foreground="{StaticResource Sub}" FontSize="12" TextWrapping="Wrap" Margin="0,12,0,0"/>
        </StackPanel>
        <DockPanel Grid.Row="2">
          <TextBlock DockPanel.Dock="Left" x:Name="Credit" Text="Version 2.2  |  by Joel Michael" Foreground="#7A766F" FontSize="11.5" VerticalAlignment="Center"/>
          <Button x:Name="GoBtn" DockPanel.Dock="Right" Content="Install" Style="{StaticResource Main}" HorizontalAlignment="Right"/>
        </DockPanel>
      </Grid>

      <Grid x:Name="PageWork" Margin="50,44,50,40" Visibility="Collapsed">
        <StackPanel VerticalAlignment="Center">
          <Viewbox x:Name="WorkRaven" Width="88" Height="88" HorizontalAlignment="Center" RenderTransformOrigin="0.5,0.5">
            <Viewbox.RenderTransform><TranslateTransform Y="0"/></Viewbox.RenderTransform>
            <Path Data="{StaticResource Raven}" Fill="#ECE8E2"/>
          </Viewbox>
          <TextBlock x:Name="WorkTitle" Text="Installing Muninn" FontFamily="{DynamicResource Display}" FontSize="32" HorizontalAlignment="Center" Margin="0,16,0,0"/>
          <ProgressBar x:Name="Bar" Style="{StaticResource Flight}" Minimum="0" Maximum="100" Margin="0,16,12,10"/>
          <TextBlock x:Name="WorkStep" Foreground="{StaticResource Sub}" HorizontalAlignment="Center"/>
        </StackPanel>
      </Grid>

      <Grid x:Name="PageDone" Margin="50,44,50,30" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel VerticalAlignment="Center">
          <Grid Width="88" Height="88" HorizontalAlignment="Center">
            <Ellipse Fill="{StaticResource Accent}"/>
            <Path x:Name="DoneMark" Data="M26,46 L39,59 L63,32" Stroke="#1A0D09" StrokeThickness="6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
          </Grid>
          <TextBlock x:Name="DoneTitle" Text="Muninn is ready" FontFamily="{DynamicResource Display}" FontSize="36" HorizontalAlignment="Center" Margin="0,18,0,0"/>
          <TextBlock x:Name="DoneText" Foreground="{StaticResource Sub}" FontSize="13" TextWrapping="Wrap" TextAlignment="Center" HorizontalAlignment="Center" Margin="0,6,0,0" MaxWidth="440"/>
        </StackPanel>
        <StackPanel Grid.Row="1" Orientation="Horizontal" HorizontalAlignment="Center">
          <Button x:Name="DoneClose" Content="Close" Margin="0,0,10,0"/>
          <Button x:Name="DoneOpen" Content="Open Muninn" Style="{StaticResource Main}"/>
        </StackPanel>
      </Grid>
    </Grid>
  </Border>
</Window>
'@

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
$ui = @{}
foreach ($m in [regex]::Matches($xaml, 'x:Name="([^"]+)"')) { $ui[$m.Groups[1].Value] = $win.FindName($m.Groups[1].Value) }
try { $win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri (Join-Path $Payload 'Muninn.ico'))) } catch { }
$fontDir = Join-Path $Payload 'fonts'
if (-not (Test-Path -LiteralPath $fontDir)) { $fontDir = $Payload }
if (Test-Path -LiteralPath (Join-Path $fontDir 'InstrumentSerif-Regular.ttf')) {
    try { $win.Resources['Display'] = New-Object System.Windows.Media.FontFamily ((New-Object Uri ($fontDir.TrimEnd('\') + '\')), './#Instrument Serif') } catch { }
}
$ui.Credit.Text = 'Version ' + $AppVersion + '  |  by Joel Michael'

function Show-Page([string]$name) {
    foreach ($p in 'PageWelcome', 'PageWork', 'PageDone') { $ui[$p].Visibility = $(if ($p -eq $name) { 'Visible' } else { 'Collapsed' }) }
}
function Pump { $win.Dispatcher.Invoke([action] {}, [System.Windows.Threading.DispatcherPriority]::Background) }
function Step([string]$text, [double]$to) {
    $ui.WorkStep.Text = $text
    $anim = New-Object System.Windows.Media.Animation.DoubleAnimation -ArgumentList $to, (New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(380)))
    $ui.Bar.BeginAnimation([System.Windows.Controls.Primitives.RangeBase]::ValueProperty, $anim)
    $until = [DateTime]::Now.AddMilliseconds(420)
    while ([DateTime]::Now -lt $until) { Pump; Start-Sleep -Milliseconds 15 }
}
function Stop-RunningMuninn([string]$dir) {
    $procs = @()
    try {
        $procs = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine -like ('*' + (Join-Path $dir 'Muninn.ps1') + '*') })
    } catch { }
    if ($procs.Count -eq 0) { return $true }
    $r = [System.Windows.MessageBox]::Show('Muninn is open right now. Close it to continue? Anything downloading will stop and can be resumed later.', 'Muninn Setup', 'OKCancel', 'Question')
    if ($r -ne 'OK') { return $false }
    foreach ($p in $procs) { try { Stop-Process -Id $p.ProcessId -Force } catch { } }
    Start-Sleep -Milliseconds 600
    return $true
}
function New-Shortcut([string]$path, [string]$dir) {
    $ws = New-Object -ComObject WScript.Shell
    $l = $ws.CreateShortcut($path)
    $l.TargetPath = Join-Path $dir 'Muninn.exe'
    $l.WorkingDirectory = $dir
    $l.IconLocation = (Join-Path $dir 'Muninn.ico') + ',0'
    $l.Description = 'Muninn - Fetch anything. Shrink everything.'
    $l.Save()
}
function Remove-Later([string]$path) {
    $cmd = $(if (Test-Path -LiteralPath $path -PathType Container) { 'rmdir /s /q "' + $path + '"' } else { 'del /f /q "' + $path + '"' })
    Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList ('/c timeout /t 3 /nobreak >nul & ' + $cmd) -WindowStyle Hidden
}
function Remove-Now([string]$path) {
    try { Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop } catch { Remove-Later $path }
}

$bob = New-Object System.Windows.Media.Animation.DoubleAnimation -ArgumentList 4, -4, (New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds(650)))
$bob.AutoReverse = $true; $bob.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
$ease = New-Object System.Windows.Media.Animation.SineEase; $ease.EasingMode = 'EaseInOut'; $bob.EasingFunction = $ease
$ui.WorkRaven.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $bob)

$ui.DirText.Text = $InstallDir
if ($Uninstall) {
    $win.Title = 'Uninstall Muninn'; $ui.WinTitle.Text = 'Uninstall Muninn'
    $ui.Headline.Text = 'Remove Muninn?'
    $ui.ChangeDir.Visibility = 'Collapsed'; $ui.OptDesktop.Visibility = 'Collapsed'; $ui.OptStart.Visibility = 'Collapsed'
    $ui.OptLaunch.Content = 'Also remove the downloaded tools and settings'
    $ui.Note.Text = 'Muninn and its shortcuts will be removed from this PC. Videos you downloaded or compressed are not touched.'
    $ui.GoBtn.Content = 'Uninstall'
    $ui.GoBtn.Background = (New-Object System.Windows.Media.BrushConverter).ConvertFromString('#C8372D')
}
elseif ($existing) {
    $ui.Headline.Text = 'Update Muninn'
    $ui.GoBtn.Content = 'Update'
    $ui.Note.Text = "Muninn $($existing.DisplayVersion) is already installed. Updating keeps your settings and downloaded tools."
}
else {
    $ui.Note.Text = 'About 1 MB. The first time Muninn opens, it offers to download its free video tools (yt-dlp, FFmpeg and Deno, about 200 MB) with one click.'
}

$ui.ChangeDir.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Choose where to install Muninn (a "Muninn" folder is created inside)'
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:InstallDir = $(if ((Split-Path $dlg.SelectedPath -Leaf) -eq 'Muninn') { $dlg.SelectedPath } else { Join-Path $dlg.SelectedPath 'Muninn' })
        $ui.DirText.Text = $script:InstallDir
    }
})

function Do-Install {
    $dir = $script:InstallDir
    if (-not (Stop-RunningMuninn $dir)) { return }
    Show-Page 'PageWork'
    try {
        Step 'Preparing the folder...' 12
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Step 'Copying Muninn...' 42
        foreach ($f in $AppFiles) {
            $src = Join-Path $Payload $f
            if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $dir $f) -Force }
        }
        foreach ($d in $AppDirs) {
            $srcDir = Join-Path $Payload $d
            if (Test-Path -LiteralPath $srcDir) {
                $dstDir = Join-Path $dir $d
                New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
                Copy-Item -Path (Join-Path $srcDir '*') -Destination $dstDir -Recurse -Force
            }
        }
        if ($SetupExe -and (Test-Path -LiteralPath $SetupExe)) { Copy-Item -LiteralPath $SetupExe -Destination (Join-Path $dir 'Uninstall Muninn.exe') -Force }
        Step 'Creating shortcuts...' 70
        if ([bool]$ui.OptStart.IsChecked) { New-Shortcut $StartLnk $dir } elseif (Test-Path $StartLnk) { Remove-Item $StartLnk -Force }
        if ([bool]$ui.OptDesktop.IsChecked) { New-Shortcut $DeskLnk $dir }
        Step 'Adding Muninn to Installed apps...' 88
        if (-not (Test-Path $RegKey)) { New-Item -Path $RegKey -Force | Out-Null }
        $sizeKb = [int]((Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum / 1KB)
        $vals = @{
            DisplayName = 'Muninn'; DisplayVersion = $AppVersion; Publisher = $Publisher; Contact = $Contact
            DisplayIcon = (Join-Path $dir 'Muninn.ico'); InstallLocation = $dir; HelpLink = "mailto:$Contact"
            UninstallString = '"' + (Join-Path $dir 'Uninstall Muninn.exe') + '"'; Comments = 'Fetch anything. Shrink everything.'
            InstallDate = (Get-Date -Format 'yyyyMMdd')
        }
        foreach ($k in $vals.Keys) { New-ItemProperty -Path $RegKey -Name $k -Value $vals[$k] -PropertyType String -Force | Out-Null }
        foreach ($k in 'NoModify', 'NoRepair') { New-ItemProperty -Path $RegKey -Name $k -Value 1 -PropertyType DWord -Force | Out-Null }
        New-ItemProperty -Path $RegKey -Name 'EstimatedSize' -Value $sizeKb -PropertyType DWord -Force | Out-Null
        Step 'All done' 100
        $ui.DoneTitle.Text = $(if ($existing) { 'Muninn is up to date' } else { 'Muninn is ready' })
        $ui.DoneText.Text = 'Find it on your desktop and in the Start menu. To remove it later, use Settings > Apps > Installed apps.'
        $script:Installed = $dir
        Show-Page 'PageDone'
        if ([bool]$ui.OptLaunch.IsChecked) { Start-Process (Join-Path $dir 'Muninn.exe'); $win.Close() }
    }
    catch {
        $ui.DoneTitle.Text = 'Something went wrong'
        $ui.DoneText.Text = $_.Exception.Message + "`n`nPlease send this message to $Contact."
        $ui.DoneMark.Data = [System.Windows.Media.Geometry]::Parse('M32,32 L56,56 M56,32 L32,56')
        $ui.DoneOpen.Visibility = 'Collapsed'
        Show-Page 'PageDone'
    }
}

function Do-Uninstall {
    $dir = $script:InstallDir
    if (-not (Stop-RunningMuninn $dir)) { return }
    $ui.WorkTitle.Text = 'Removing Muninn'
    Show-Page 'PageWork'
    try {
        Step 'Removing shortcuts...' 25
        foreach ($l in $StartLnk, $DeskLnk) { if (Test-Path $l) { Remove-Item $l -Force -ErrorAction SilentlyContinue } }
        Step 'Removing from Installed apps...' 50
        if (Test-Path $RegKey) { Remove-Item $RegKey -Recurse -Force }
        Step 'Deleting files...' 80
        if (Test-Path -LiteralPath $dir) {
            if ([bool]$ui.OptLaunch.IsChecked) { Remove-Now $dir }
            else {
                foreach ($f in $AppFiles + $AppDirs + @('Uninstall Muninn.exe', 'crash.log', 'cache', 'queue.json')) {
                    $fp = Join-Path $dir $f
                    if (Test-Path -LiteralPath $fp) { Remove-Now $fp }
                }
            }
        }
        Step 'Done' 100
        $ui.DoneTitle.Text = 'Muninn has been removed'
        $ui.DoneText.Text = $(if ([bool]$ui.OptLaunch.IsChecked) { 'Everything is gone, including the downloaded tools and settings.' } else { 'Your settings and downloaded tools were kept, in case you install Muninn again.' })
        $ui.DoneOpen.Visibility = 'Collapsed'
        Show-Page 'PageDone'
    }
    catch {
        $ui.DoneTitle.Text = 'Something went wrong'
        $ui.DoneText.Text = $_.Exception.Message
        $ui.DoneOpen.Visibility = 'Collapsed'
        Show-Page 'PageDone'
    }
}

$ui.GoBtn.Add_Click({ if ($Uninstall) { Do-Uninstall } else { Do-Install } })
$ui.DoneOpen.Add_Click({ if ($script:Installed) { Start-Process (Join-Path $script:Installed 'Muninn.exe') }; $win.Close() })
$ui.DoneClose.Add_Click({ $win.Close() })
$ui.CloseX.Add_Click({ $win.Close() })
$ui.TitleBar.Add_MouseLeftButtonDown({ try { $win.DragMove() } catch { } })
$win.Add_Closed({ Remove-Later $Payload })
[void]$win.ShowDialog()
