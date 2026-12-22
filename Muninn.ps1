<#
    Muninn 2.2 - Fetch anything. Shrink everything.
    Created by Joel Michael (jmguardianx@gmail.com)
    Named after Odin's raven of memory. Start it by double-clicking "Muninn.exe" (or "Muninn.bat").
    Tools live in the "bin" folder next to this file: yt-dlp.exe, ffmpeg.exe, ffprobe.exe, deno.exe
#>

$ErrorActionPreference = 'Stop'

$AppDir       = Split-Path -Parent $PSCommandPath
$SrcDir       = Join-Path $AppDir 'src'
$UiDir        = Join-Path $AppDir 'ui'
$Bin          = Join-Path $AppDir 'bin'
$YtDlp        = Join-Path $Bin 'yt-dlp.exe'
$Ffmpeg       = Join-Path $Bin 'ffmpeg.exe'
$Ffprobe      = Join-Path $Bin 'ffprobe.exe'
$Deno         = Join-Path $Bin 'deno.exe'
$SettingsPath = Join-Path $AppDir 'settings.json'
$QueuePath    = Join-Path $AppDir 'queue.json'
$CrashLog     = Join-Path $AppDir 'crash.log'
$AppVersion   = '2.2'
$AppEmail     = 'jmguardianx@gmail.com'
$IconPath     = Join-Path $AppDir 'Muninn.ico'
$SitesCache   = Join-Path $AppDir 'sites.txt'
$LauncherExe  = Join-Path $AppDir 'Muninn.exe'
$FontDir      = Join-Path $AppDir 'fonts'
$DisplayFont  = Join-Path $FontDir 'InstrumentSerif-Regular.ttf'

# Load pure helper functions (also used by tests/smoke_test.ps1)
. (Join-Path $SrcDir 'Helpers.ps1')

# Stop here when the file is only being loaded for testing
if ($env:MUNINN_TEST -eq '1') { return }

# ---------------------------------------------------------------- Start the app
try {
    $csPath   = Join-Path $SrcDir 'Core.cs'
    $xamlPath = Join-Path $UiDir  'MainWindow.xaml'
    $setupTplPath = Join-Path $SrcDir 'SetupTemplate.ps1'

    $cs   = [IO.File]::ReadAllText($csPath, [Text.Encoding]::UTF8)
    $xaml = [IO.File]::ReadAllText($xamlPath, [Text.Encoding]::UTF8)
    $SetupTemplate = [IO.File]::ReadAllText($setupTplPath, [Text.Encoding]::UTF8)

    if (-not ('Muninn.Runner' -as [type])) {
        # Compiling the helpers takes seconds; do it once per version and reuse the DLL afterwards
        $sha = [Security.Cryptography.SHA1]::Create()
        $hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($cs))) -replace '-', '').Substring(0, 12)
        $sha.Dispose()
        $cacheDir = Join-Path $AppDir 'cache'
        $dll = Join-Path $cacheDir ('Muninn.Core.' + $hash + '.dll')
        $loaded = $false
        if (Test-Path -LiteralPath $dll) { try { Add-Type -Path $dll; $loaded = $true } catch { } }
        if (-not $loaded) {
            try {
                New-Item -ItemType Directory -Force -Path $cacheDir | Out-Null
                Get-ChildItem -Path $cacheDir -Filter 'Muninn.Core.*.dll' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
                Add-Type -TypeDefinition $cs -Language CSharp -OutputAssembly $dll -OutputType Library
                if (-not ('Muninn.Runner' -as [type])) { Add-Type -Path $dll }
            } catch { if (-not ('Muninn.Runner' -as [type])) { Add-Type -TypeDefinition $cs -Language CSharp } }
        }
    }
    [Muninn.Native]::HideConsole()
    [Muninn.Native]::SetAppId('Muninn.Downloader')
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

    New-Item -ItemType Directory -Force -Path $Bin | Out-Null
    # Re-use a yt-dlp.exe that already sits in the parent folder
    $parentYt = Join-Path (Split-Path $AppDir -Parent) 'yt-dlp.exe'
    if (-not (Test-Path -LiteralPath $YtDlp) -and (Test-Path -LiteralPath $parentYt)) { Copy-Item -LiteralPath $parentYt -Destination $YtDlp }

    # ---- settings
    $S = [ordered]@{
        OutDir = (Join-Path $env:USERPROFILE 'Downloads\YT'); Quality = '1080p'; Container = 'MP4'; PreferH264 = $true
        Exact = $false; EmbedThumb = $true; EmbedMeta = $true; Subs = $false; SubLangs = 'en.*,ml.*'
        LiveFromStart = $false; Playlist = $false; Cookies = 'None'; Rate = ''; Template = '%(title)s [%(id)s].%(ext)s'
        AutoUpdate = $true; LastYtUpdateCheck = ''
        VideoBitrate = 'Original (no re-encode)'; AudioBitrate = 'Best (original)'; Dark = $false
        CmpPreset = 'Fast (recommended)'; CmpRes = 'Keep original'; CmpFps = 'Keep original'; CmpFmt = 'H.264 (plays everywhere)'
        CmpEnc = 'Automatic (fastest available)'; CmpAudio = 'AAC 160 kbps (HandBrake default)'; CmpTarget = ''; CmpKeepMeta = $true
        CmpSameFolder = $true; CmpOut = (Join-Path $env:USERPROFILE 'Videos')
        EncCacheKey = ''; EncCache = @{}
    }
    if (Test-Path -LiteralPath $SettingsPath) {
        try {
            $saved = Get-Content -Raw -Encoding UTF8 $SettingsPath | ConvertFrom-Json
            foreach ($p in $saved.PSObject.Properties) {
                if (-not $S.Contains($p.Name)) { continue }
                if ($p.Name -eq 'EncCache' -and $p.Value) {
                    $ht = @{}
                    foreach ($ep in $p.Value.PSObject.Properties) { $ht[$ep.Name] = [bool]$ep.Value }
                    $S['EncCache'] = $ht
                }
                else { $S[$p.Name] = $p.Value }
            }
        } catch { }
    }
    if (-not $S.OutDir) { $S.OutDir = Join-Path $env:USERPROFILE 'Downloads\YT' }
    if (-not $S.CmpOut) { $S.CmpOut = Join-Path $env:USERPROFILE 'Videos' }
    if (-not $S.SubLangs) { $S.SubLangs = 'en.*,ml.*' }

    # ---- build window
    $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
    if (Test-Path -LiteralPath $DisplayFont) {
        try { $win.Resources['Display'] = New-Object System.Windows.Media.FontFamily ((New-Object Uri ($FontDir.TrimEnd('\') + '\')), './#Instrument Serif') } catch { }
    }
    $ui = @{}
    foreach ($m in [regex]::Matches($xaml, 'x:Name="([^"]+)"')) { $n = $m.Groups[1].Value; if ($n -ne 'b') { $ui[$n] = $win.FindName($n) } }
    if (Test-Path -LiteralPath $IconPath) {
        try {
            $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create((New-Object Uri $IconPath), 'None', 'OnLoad')
            $win.Icon = $dec.Frames | Sort-Object PixelWidth -Descending | Select-Object -First 1
        } catch { }
    }

    $Qualities = [string[]]@('Best available', '2160p (4K)', '1440p', '1080p', '720p', '480p', '360p', 'Audio only (MP3)', 'Audio only (M4A)')
    $ui.QualityBox.ItemsSource   = $Qualities
    $ui.ContainerBox.ItemsSource = [string[]]@('MP4', 'MKV')
    $ui.CookieBox.ItemsSource    = [string[]]@('None', 'Chrome', 'Edge', 'Firefox', 'Brave', 'Opera')

    $ui.VBitBox.ItemsSource = [string[]]@('Original (no re-encode)', '12 Mbps (very high)', '8 Mbps (high)', '5 Mbps (good)',
                                           '3 Mbps (medium)', '1.5 Mbps (small file)', '0.8 Mbps (tiny)')
    $ui.ABitBox.ItemsSource = [string[]]@('Best (original)', '320 kbps', '256 kbps', '192 kbps', '160 kbps', '128 kbps', '96 kbps', '64 kbps')
    $ui.VBitBox.SelectedItem = [string]$S.VideoBitrate; if ($ui.VBitBox.SelectedIndex -lt 0) { $ui.VBitBox.SelectedIndex = 0 }
    $ui.ABitBox.SelectedItem = [string]$S.AudioBitrate; if ($ui.ABitBox.SelectedIndex -lt 0) { $ui.ABitBox.SelectedIndex = 0 }
    $ui.QualityBox.SelectedItem   = [string]$S.Quality;   if ($ui.QualityBox.SelectedIndex -lt 0)   { $ui.QualityBox.SelectedItem = '1080p' }
    $ui.ContainerBox.SelectedItem = [string]$S.Container; if ($ui.ContainerBox.SelectedIndex -lt 0) { $ui.ContainerBox.SelectedIndex = 0 }
    $ui.CookieBox.SelectedItem    = [string]$S.Cookies;   if ($ui.CookieBox.SelectedIndex -lt 0)    { $ui.CookieBox.SelectedIndex = 0 }
    $ui.H264Box.IsChecked     = [bool]$S.PreferH264
    $ui.ExactBox.IsChecked    = [bool]$S.Exact
    $ui.ThumbBox.IsChecked    = [bool]$S.EmbedThumb
    $ui.MetaBox.IsChecked     = [bool]$S.EmbedMeta
    $ui.SubsBox.IsChecked     = [bool]$S.Subs
    $ui.SubsBox.ToolTip       = 'Subtitle languages: ' + [string]$S.SubLangs + ' (change "SubLangs" in settings.json for other languages)'
    $ui.LiveBox.IsChecked     = [bool]$S.LiveFromStart
    $ui.PlaylistBox.IsChecked = [bool]$S.Playlist
    $ui.AutoUpdBox.IsChecked  = [bool]$S.AutoUpdate
    $ui.RateBox.Text     = [string]$S.Rate
    $ui.OutDirBox.Text   = [string]$S.OutDir
    $ui.TemplateBox.Text = [string]$S.Template

    $Jobs = New-Object 'System.Collections.ObjectModel.ObservableCollection[Muninn.Job]'
    $ui.QueueList.ItemsSource = $Jobs
    $SectionView = New-Object 'System.Collections.ObjectModel.ObservableCollection[string]'
    $ui.SectionList.ItemsSource = $SectionView
    $script:SectionData  = New-Object System.Collections.ArrayList
    $script:Runner       = $null
    $script:TaskKind     = ''
    $script:CurrentJob   = $null
    $script:QueueRunning = $false
    $script:Cancelled    = $false
    $script:SectionIdx   = 0
    $script:LastError    = ''
    $script:Info         = @{}
    $script:InfoUrl      = ''
    $script:TitleCache   = @{}
    $script:Durations    = @{}
    $script:ConvQueue    = New-Object System.Collections.ArrayList
    $script:ConvTotal    = 0
    $script:ConvIn       = ''
    $script:ConvTmp      = ''
    $script:ConvDur      = 0.0
    $script:ConvProbing  = $false
    $script:ResumeTimers = New-Object System.Collections.ArrayList

    # ---- UI helpers
    $script:LogBuf = New-Object System.Text.StringBuilder
    $script:LogLen = 0
    function Log([string]$t) { [void]$script:LogBuf.Append($t).Append("`r`n") }
    function Flush-Log {
        if ($script:LogBuf.Length -eq 0) { return }
        $lb = $ui.LogBox
        $chunk = $script:LogBuf.ToString(); [void]$script:LogBuf.Clear()
        $script:LogLen += $chunk.Length
        if ($script:LogLen -gt 300000) {
            $txt = $lb.Text + $chunk
            $txt = $txt.Substring($txt.Length - 150000)
            $lb.Text = $txt; $script:LogLen = $txt.Length
        }
        else { $lb.AppendText($chunk) }
        $lb.ScrollToEnd()
    }
    $script:BarTarget = 0.0
    function Set-Progress([double]$v) {
        $v = [math]::Max(0, [math]::Min(100, $v))
        if ([math]::Abs($v - $script:BarTarget) -lt 0.05) { return }
        $ms = 450; if ($v -lt $script:BarTarget) { $ms = 150 }
        $script:BarTarget = $v
        $anim = New-Object System.Windows.Media.Animation.DoubleAnimation -ArgumentList $v, (New-Object System.Windows.Duration ([TimeSpan]::FromMilliseconds($ms)))
        $ease = New-Object System.Windows.Media.Animation.QuadraticEase; $ease.EasingMode = 'EaseOut'
        $anim.EasingFunction = $ease
        $ui.Bar.BeginAnimation([System.Windows.Controls.Primitives.RangeBase]::ValueProperty, $anim)
    }
    function Set-Status([string]$t) { $ui.StatusText.Text = $t }
    $script:Tab = 'download'
    $IdleTitles = @('Ready to download', 'Ready to compress', 'Nothing downloading', 'All done')
    function Get-IdleTitle { if ($script:Tab -eq 'compress') { return 'Ready to compress' } else { return 'Ready to download' } }
    function Get-IdleStats {
        if ($script:Tab -eq 'compress') { return 'Add videos on the left, choose a preset, then Compress now. Several videos run one after another.' }
        return 'Paste a link on the left, then Download now.'
    }

    $BrushConv = New-Object System.Windows.Media.BrushConverter
    function Brush([string]$hex) { return $BrushConv.ConvertFromString($hex) }
    $ChipOk = Brush '#4CC38A'; $ChipOk.Freeze(); $ChipBad = Brush '#F0705A'; $ChipBad.Freeze()
    function Set-Chip($border, $text, [string]$label, [bool]$ok) {
        try { $border.Child.Children[0].Fill = $(if ($ok) { $ChipOk } else { $ChipBad }) } catch { }
        $text.Text = $label
        $border.ToolTip = $(if ($ok) { $label + ' is installed' } else { $label + ': click Install missing tools' })
    }

    # Motion helpers: strong ease-out, 0.23,1,0.32,1
    $EaseOut = New-Object System.Windows.Media.Animation.KeySpline 0.23, 1, 0.32, 1
    $EaseOut.Freeze()
    function Anim($target, $prop, [double]$to, [int]$ms, $from = $null, [scriptblock]$done = $null) {
        $a = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
        if ($null -ne $from) {
            [void]$a.KeyFrames.Add((New-Object System.Windows.Media.Animation.DiscreteDoubleKeyFrame ([double]$from), ([System.Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::Zero))))
        }
        $k = New-Object System.Windows.Media.Animation.SplineDoubleKeyFrame
        $k.Value = $to; $k.KeyTime = [System.Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromMilliseconds($ms)); $k.KeySpline = $EaseOut
        [void]$a.KeyFrames.Add($k)
        if ($done) { $a.Add_Completed($done) }
        $target.BeginAnimation($prop, $a)
    }
    $POpacity = [System.Windows.UIElement]::OpacityProperty
    $PScaleX  = [System.Windows.Media.ScaleTransform]::ScaleXProperty
    $PScaleY  = [System.Windows.Media.ScaleTransform]::ScaleYProperty
    $PX       = [System.Windows.Media.TranslateTransform]::XProperty
    $PY       = [System.Windows.Media.TranslateTransform]::YProperty
    function Animate-Panel($panel, $card, [bool]$show) {
        $st = $card.RenderTransform
        if ($show) {
            $panel.Visibility = 'Visible'
            Anim $panel $POpacity 1 180
            Anim $st $PScaleX 1 260 0.96; Anim $st $PScaleY 1 260 0.96
        }
        else {
            Anim $panel $POpacity 0 140 $null ({ if ($panel.Opacity -lt 0.05) { $panel.Visibility = 'Collapsed' } }.GetNewClosure())
            Anim $st $PScaleX 0.98 140; Anim $st $PScaleY 0.98 140
        }
    }

    # Background helper processes that run alongside downloads (version check, auto-update, probes, site list)
    $script:Side = New-Object System.Collections.ArrayList
    function Start-Side([string]$exe, [string[]]$argList, [scriptblock]$onDone, [object]$state = $null) {
        $r = New-Object Muninn.Runner
        try { $r.Start($exe, $argList, $AppDir, $Bin) }
        catch {
            try { & $onDone (New-Object System.Collections.Generic.List[string]) -1 $state } catch { }
            return
        }
        [void]$script:Side.Add(@{ R = $r; Done = $onDone; Out = (New-Object System.Collections.Generic.List[string]); State = $state })
    }
    function Poll-Side {
        if ($script:Side.Count -eq 0) { return }
        foreach ($sd in @($script:Side)) {
            $line = $null
            while ($sd.R.Lines.TryDequeue([ref]$line)) { $sd.Out.Add($line) }
            if ($sd.R.Done -and $sd.R.Lines.IsEmpty) {
                $script:Side.Remove($sd)
                try { & $sd.Done $sd.Out $sd.R.ExitCode $sd.State } catch { Log ('Internal error: ' + $_.Exception.Message) }
            }
        }
    }
    function Stop-AllSide {
        foreach ($sd in @($script:Side)) { try { $sd.R.Kill() } catch { } }
        $script:Side.Clear()
    }

    $script:YtVersion = ''
    function Refresh-Tools([bool]$checkVersion = $true) {
        $hasYt = Test-Path -LiteralPath $YtDlp; $hasFf = (Test-Path -LiteralPath $Ffmpeg) -and (Test-Path -LiteralPath $Ffprobe); $hasDeno = Test-Path -LiteralPath $Deno
        if ($hasYt) {
            Set-Chip $ui.ChipYtB $ui.ChipYt $(if ($script:YtVersion) { 'yt-dlp ' + $script:YtVersion } else { 'yt-dlp' }) $true
            if ($checkVersion) {
                Start-Side $YtDlp @('--version') { param($out, $code) if ($code -eq 0 -and $out.Count -gt 0) { $script:YtVersion = $out[0].Trim(); Set-Chip $ui.ChipYtB $ui.ChipYt ('yt-dlp ' + $script:YtVersion) $true } }
            }
        }
        else { Set-Chip $ui.ChipYtB $ui.ChipYt 'yt-dlp missing' $false }
        if ($hasFf) { Set-Chip $ui.ChipFfB $ui.ChipFf 'FFmpeg' $true } else { Set-Chip $ui.ChipFfB $ui.ChipFf 'FFmpeg missing' $false }
        if ($hasDeno) { Set-Chip $ui.ChipDenoB $ui.ChipDeno 'Deno' $true } else { Set-Chip $ui.ChipDenoB $ui.ChipDeno 'Deno missing' $false }
        $missing = -not ($hasYt -and $hasFf -and $hasDeno)
        if ($missing) { $ui.Banner.Visibility = 'Visible' } else { $ui.Banner.Visibility = 'Collapsed' }
        $ui.InstallBtn.Visibility = $(if ($missing) { 'Visible' } else { 'Collapsed' })
        return (-not $missing)
    }

    function Set-Busy([bool]$b) {
        foreach ($n in 'InfoBtn', 'InstallBtn', 'UpdateBtn', 'BannerBtn') { $ui[$n].IsEnabled = -not $b }
        if ($b) { $ui.Bar.Tag = 'run' } else { $ui.Bar.Tag = $null }
        $ui.CancelBtn.IsEnabled = $b
        if (-not $b) { $ui.Bar.IsIndeterminate = $false }
    }

    function Start-Task([string]$kind, [string]$exe, [string[]]$argList) {
        $r = New-Object Muninn.Runner
        try { $r.Start($exe, $argList, $AppDir, $Bin) }
        catch { Log ("Could not start " + (Split-Path $exe -Leaf) + ": " + $_.Exception.Message); return $false }
        $script:Runner = $r; $script:TaskKind = $kind; $script:LastError = ''
        Set-Busy $true
        return $true
    }

    function Save-Settings {
        $o = [ordered]@{
            OutDir = $ui.OutDirBox.Text; Quality = [string]$ui.QualityBox.SelectedItem; Container = [string]$ui.ContainerBox.SelectedItem
            PreferH264 = [bool]$ui.H264Box.IsChecked; Exact = [bool]$ui.ExactBox.IsChecked; EmbedThumb = [bool]$ui.ThumbBox.IsChecked
            EmbedMeta = [bool]$ui.MetaBox.IsChecked; Subs = [bool]$ui.SubsBox.IsChecked; SubLangs = [string]$S.SubLangs
            LiveFromStart = [bool]$ui.LiveBox.IsChecked; Playlist = [bool]$ui.PlaylistBox.IsChecked; Cookies = [string]$ui.CookieBox.SelectedItem
            Rate = $ui.RateBox.Text; Template = $ui.TemplateBox.Text; AutoUpdate = [bool]$ui.AutoUpdBox.IsChecked
            LastYtUpdateCheck = [string]$S.LastYtUpdateCheck
            VideoBitrate = [string]$ui.VBitBox.SelectedItem; AudioBitrate = [string]$ui.ABitBox.SelectedItem
            Dark = [bool]$ui.DarkBox.IsChecked
            CmpPreset = [string]$ui.CPreset.SelectedItem; CmpRes = [string]$ui.CRes.SelectedItem; CmpFps = [string]$ui.CFps.SelectedItem
            CmpFmt = [string]$ui.CFmt.SelectedItem; CmpEnc = [string]$ui.CEnc.SelectedItem; CmpAudio = [string]$ui.CAudio.SelectedItem
            CmpTarget = $ui.CTarget.Text; CmpKeepMeta = [bool]$ui.CKeepMeta.IsChecked; CmpSameFolder = [bool]$ui.CSameFolder.IsChecked; CmpOut = $ui.CmpOutBox.Text
            EncCacheKey = [string]$S.EncCacheKey; EncCache = $S.EncCache
        }
        try { ($o | ConvertTo-Json -Depth 4) | Set-Content -Path $SettingsPath -Encoding UTF8 } catch { }
    }

    # ---- Queue persistence (remembers unfinished items across restarts)
    function Save-Queue {
        try {
            $save = New-Object System.Collections.Generic.List[object]
            foreach ($j in $Jobs) {
                if ($j.Status -in @('Done', 'Reading list')) { continue }
                $save.Add([ordered]@{
                    Url = $j.Url; Title = $j.Title; Quality = $j.Quality; OutDir = $j.OutDir
                    Args = $j.Args; SectionLengths = $j.SectionLengths; OutputFile = $j.OutputFile
                    ListFile = $j.ListFile; AudioOnly = $j.AudioOnly; VideoKbps = $j.VideoKbps
                    AudioKbps = $j.AudioKbps; Retries = $j.Retries; Kind = $j.Kind
                    Duration = $j.Duration; SourceFile = $j.SourceFile; SourceSize = $j.SourceSize
                    Status = $(if ($j.Status -in @('Downloading', 'Converting', 'Compressing', 'Waiting')) { 'Stopped' } else { $j.Status })
                    Progress = $(if ($j.Status -in @('Downloading', 'Converting', 'Compressing', 'Waiting')) { 'Saved. Click Retry' } else { $j.Progress })
                })
            }
            if ($save.Count -eq 0) {
                if (Test-Path -LiteralPath $QueuePath) { Remove-Item -LiteralPath $QueuePath -Force -ErrorAction SilentlyContinue }
                return
            }
            (ConvertTo-Json -InputObject $save.ToArray() -Depth 5) | Set-Content -Path $QueuePath -Encoding UTF8
        } catch { }
    }

    function Load-Queue {
        if (-not (Test-Path -LiteralPath $QueuePath)) { return }
        try {
            $raw = Get-Content -Raw -Encoding UTF8 $QueuePath
            if (-not $raw -or -not $raw.Trim()) { return }
            $items = ConvertFrom-Json $raw
            if ($items -and -not ($items -is [Array])) { $items = @($items) }
            $count = 0
            foreach ($it in $items) {
                if (-not $it -or -not $it.Url) { continue }
                $j = New-Object Muninn.Job
                $j.Url = [string]$it.Url; $j.Title = [string]$it.Title; $j.Quality = [string]$it.Quality
                $j.OutDir = [string]$it.OutDir; $j.OutputFile = [string]$it.OutputFile; $j.ListFile = [string]$it.ListFile
                $j.AudioOnly = [bool]$it.AudioOnly; $j.VideoKbps = [int]$it.VideoKbps; $j.AudioKbps = [int]$it.AudioKbps
                $j.Retries = 0; $j.Kind = [string]$it.Kind; $j.Duration = [double]$it.Duration
                $j.SourceFile = [string]$it.SourceFile; $j.SourceSize = [double]$it.SourceSize
                $j.Status = [string]$it.Status; if (-not $j.Status) { $j.Status = 'Stopped' }
                $j.Progress = [string]$it.Progress
                if ($it.Args) { $j.Args = [string[]]@($it.Args) }
                if ($it.SectionLengths) { $j.SectionLengths = [double[]]@($it.SectionLengths) }
                $Jobs.Add($j); $count++
            }
            if ($count -gt 0) { Log ("Restored $count unfinished item" + $(if ($count -gt 1) { 's' } else { '' }) + ' from your last session.') }
        } catch { }
    }

    function Get-Urls {
        $list = @()
        foreach ($l in ($ui.UrlBox.Text -split "[\r\n\s]+")) { $l = $l.Trim(); if ($l -match '^https?://') { $list += $l } }
        return , $list
    }

    function Start-Setup([bool]$yt, [bool]$ff, [bool]$deno, [bool]$check = $false) {
        if ($script:Runner -or $script:ConvProbing) { Set-Status 'Please wait for the current task to finish.'; return }
        $code = $SetupTemplate.Replace('__BIN__', $Bin.Replace("'", "''")).Replace('__YT__', "`$$yt").Replace('__FF__', "`$$ff").Replace('__DENO__', "`$$deno").Replace('__CHECK__', "`$$check")
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
        $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $script:SetupSummary = ''
        if ($check) { Log '--- Checking for updates ---'; Set-Status 'Checking for updates...' }
        else { Log '--- Setting up tools ---'; Set-Status 'Downloading tools... (you can keep using the window)' }
        $ui.NowTitle.Text = 'Setting up tools'; $ui.Bar.IsIndeterminate = $true; $ui.NowStats.Text = 'Downloading from GitHub'
        [void](Start-Task 'setup' $ps @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc))
    }

    function Start-NextJob {
        if ($script:Runner -or $script:ConvProbing) { return }
        $next = $null
        foreach ($j in $Jobs) { if ($j.Status -eq 'Queued') { $next = $j; break } }
        if (-not $next) {
            foreach ($w in $Jobs) { if ($w.Status -in @('Waiting', 'Reading list')) { if ($w.Status -eq 'Waiting') { $ui.CancelBtn.IsEnabled = $true }; return } }
            if ($script:QueueRunning) {
                $script:QueueRunning = $false
                $msg = 'Everything in the queue is finished.'
                if ($script:CmpBatchDone -gt 1) { $msg = "All $($script:CmpBatchDone) videos are compressed." }
                $script:CmpBatchDone = 0
                Set-Status $msg
                $ui.NowTitle.Text = 'All done'; $ui.NowStats.Text = $msg
                try { [System.Media.SystemSounds]::Asterisk.Play() } catch { }
            }
            Save-Queue
            return
        }
        $toolsOk = (Test-Path -LiteralPath $Ffmpeg) -and (Test-Path -LiteralPath $Ffprobe)
        if ($next.Kind -ne 'compress') { $toolsOk = $toolsOk -and (Test-Path -LiteralPath $YtDlp) -and (Test-Path -LiteralPath $Deno) }
        if (-not $toolsOk) {
            $script:QueueRunning = $false
            [void](Refresh-Tools)
            Set-Status 'Some tools are missing. Click "Set everything up", then press Start queue.'
            return
        }
        try { New-Item -ItemType Directory -Force -Path $next.OutDir | Out-Null } catch { }
        if ($next.Kind -eq 'compress') {
            $script:CurrentJob = $next; $script:Cancelled = $false
            $rem = 0; foreach ($q in $Jobs) { if ($q -ne $next -and $q.Kind -eq 'compress' -and $q.Status -eq 'Queued') { $rem++ } }
            $batchTotal = $script:CmpBatchDone + 1 + $rem
            $script:CmpBatchDone++
            $script:CmpDur = $next.Duration
            $next.Status = 'Compressing'; $next.Progress = 'Starting...'
            $ui.NowTitle.Text = $(if ($batchTotal -gt 1) { "Compressing $($script:CmpBatchDone) of $($batchTotal):  " + $next.Title } else { 'Compressing:  ' + $next.Title })
            Set-Progress (0); $ui.Bar.IsIndeterminate = ($next.Duration -le 0); $ui.NowStats.Text = 'Starting the encoder...'
            Log ''
            Log ('--- Compressing: ' + $next.SourceFile + ' ---')
            Set-Status ('Compressing ' + $next.Title)
            if (-not (Start-Task 'compress' $Ffmpeg $next.Args)) {
                $next.Status = 'Failed'; $next.Progress = 'Could not start'
                $script:CurrentJob = $null; $script:QueueRunning = $false
            }
            return
        }
        $script:CurrentJob = $next; $script:Cancelled = $false; $script:SectionIdx = 0
        $script:Parts.Clear(); $script:Post = $null
        $next.Status = 'Downloading'; $next.Progress = 'Starting...'
        $ui.NowTitle.Text = $next.Title; Set-Progress (0); $ui.Bar.IsIndeterminate = $true; $ui.NowStats.Text = 'Connecting...'
        Log ''
        Log ('--- Downloading: ' + $next.Url + ' ---')
        Set-Status ('Downloading ' + $next.Title)
        if (-not (Start-Task 'download' $YtDlp $next.Args)) {
            $next.Status = 'Failed'; $next.Progress = 'Could not start'
            $script:CurrentJob = $null; $script:QueueRunning = $false
        }
    }

    $script:StepLabel = ''
    $script:SetupSummary = ''
    function Handle-SetupLine([string]$l) {
        if ($l.StartsWith('SUMMARY|')) { $script:SetupSummary = $l.Substring(8); Log $script:SetupSummary; return }
        if ($l.StartsWith('STEP|')) {
            $p = $l.Split('|')
            $script:StepLabel = ('Step {0} of {1}' -f $p[2], $p[3])
            $ui.NowTitle.Text = $p[1]
            $ui.Bar.IsIndeterminate = $true
            $ui.NowStats.Text = $script:StepLabel + $(if ($p[1] -like 'Unpacking*') { '   |   unpacking files...' } else { '   |   connecting...' })
            Log ($p[1] + '...')
            return
        }
        if ($l.StartsWith('DL|')) {
            $p = $l.Split('|')
            $done = [double]$p[1]; $total = [double]$p[2]; $ms = [double]$p[3]
            $speed = 0.0; if ($ms -gt 0) { $speed = $done / ($ms / 1000) }
            if ($total -gt 0) {
                $pct = [math]::Min(100, $done / $total * 100)
                $ui.Bar.IsIndeterminate = $false; Set-Progress ($pct)
                $eta = '--'; if ($speed -gt 0) { $eta = Format-Time (($total - $done) / $speed) }
                $ui.NowStats.Text = ('{0}   |   {1:N1} of {2:N1} MB   |   {3:N1} MB/s   |   {4} left' -f $script:StepLabel, ($done / 1MB), ($total / 1MB), ($speed / 1MB), $eta)
            }
            else {
                $ui.NowStats.Text = ('{0}   |   {1:N1} MB   |   {2:N1} MB/s' -f $script:StepLabel, ($done / 1MB), ($speed / 1MB))
            }
            return
        }
        if ($l.Trim()) { Log $l }
    }

    # Muninn "Runestone and raven": granite and parchment by day, raven plumage by night, one rune-red accent
    $Themes = @{
        Light = @{ WindowBg = '#EEECE8'; CardBg = '#FAF9F7'; CardBorder = '#DFDBD4'; Text = '#1B1B1D'; SubText = '#66625C'; InputBg = '#F5F3EF'
                   InputBorder = '#D2CDC5'; InputHover = '#ABA59B'; BtnBg = '#E9E6E0'; Track = '#E0DCD5'; SelBg = '#F4E0D8'; LogBg = '#F5F3EF'; ScrollThumb = '#C8C2B8'
                   BannerBg = '#FBF1DC'; BannerBorder = '#E8CF95'; BannerFg = '#6E4D00'; DangerBg = '#FBE7E5'; DangerFg = '#B42318'
                   Accent = '#B4432C'; AccentFg = '#FFFFFF'; AccentText = '#A63D27'; Focus = '#B4432C'
                   InkBg = '#17181B'; InkText = '#EEEAE4'; InkSub = '#A39E96'; InkBtn = '#24FFFFFF'; InkLine = '#1AFFFFFF' }
        Dark  = @{ WindowBg = '#111315'; CardBg = '#191C1F'; CardBorder = '#2A2E33'; Text = '#ECE8E2'; SubText = '#9B968F'; InputBg = '#141619'
                   InputBorder = '#33383E'; InputHover = '#4C525A'; BtnBg = '#23272B'; Track = '#2C3035'; SelBg = '#3B241E'; LogBg = '#131518'; ScrollThumb = '#3E434A'
                   BannerBg = '#2B2311'; BannerBorder = '#5A4619'; BannerFg = '#EFC56A'; DangerBg = '#3A1715'; DangerFg = '#FF8B80'
                   Accent = '#E0664A'; AccentFg = '#1A0D09'; AccentText = '#F0876C'; Focus = '#F0876C'
                   InkBg = '#0A0B0C'; InkText = '#ECE8E2'; InkSub = '#9B968F'; InkBtn = '#1FFFFFFF'; InkLine = '#14FFFFFF' }
    }
    function Apply-Theme([bool]$dark) {
        $t = $Themes.Light; if ($dark) { $t = $Themes.Dark }
        foreach ($k in $t.Keys) { $br = Brush $t[$k]; $br.Freeze(); $win.Resources[$k] = $br }
        try {
            $h = (New-Object System.Windows.Interop.WindowInteropHelper $win).Handle
            if ($h -ne [IntPtr]::Zero) { [Muninn.Native]::SetDarkTitle($h, $dark) }
        } catch { }
    }

    function Update-BitHint {
        $audioOnly = ([string]$ui.QualityBox.SelectedItem) -like 'Audio only*'
        $ui.VBitBox.IsEnabled = -not $audioOnly
        $v = Get-Kbps ([string]$ui.VBitBox.SelectedItem); $au = Get-Kbps ([string]$ui.ABitBox.SelectedItem)
        if ($audioOnly) {
            if ($au -gt 0) { $ui.BitHint.Text = ('About {0:N0} MB per hour of audio.' -f ($au * 3600 / 8 / 1000)) }
            else { $ui.BitHint.Text = 'Best quality audio (about 245 kbps for MP3).' }
            return
        }
        if ($v -gt 0) {
            $tot = $v + $(if ($au -gt 0) { $au } else { 160 })
            $ui.BitHint.Text = ('About {0:N1} GB per hour of video. The file is re-encoded after it downloads, which can take a while (often 10-30 minutes per hour of 1080p).' -f ($tot * 3600 / 8 / 1000 / 1000))
        }
        elseif ($au -gt 0) { $ui.BitHint.Text = 'Only the sound is re-encoded after download (quick). Video stays original.' }
        else { $ui.BitHint.Text = 'Original: kept exactly as YouTube sends it, fastest and no quality loss.' }
    }

    # Async duration probe before re-encoding so the UI never freezes
    function Start-NextConvert {
        $j = $script:CurrentJob
        if (-not $j) { return }
        if ($script:ConvQueue.Count -eq 0) {
            $j.Status = 'Done'; $j.Progress = '100%'; Set-Progress (100); $ui.NowStats.Text = 'Saved to ' + $j.OutDir
            $script:CurrentJob = $null
            Save-Queue
            return
        }
        $in = [string]$script:ConvQueue[0]; $script:ConvQueue.RemoveAt(0)
        $n = $script:ConvTotal - $script:ConvQueue.Count
        $ext = [IO.Path]::GetExtension($in)
        $tmp = Join-Path ([IO.Path]::GetDirectoryName($in)) ([IO.Path]::GetFileNameWithoutExtension($in) + '.converting' + $ext)
        $script:ConvIn = $in; $script:ConvTmp = $tmp; $script:ConvDur = 0.0
        $script:ConvProbing = $true
        $j.Status = 'Converting'
        $j.Progress = $(if ($script:ConvTotal -gt 1) { "Preparing $n/$($script:ConvTotal)..." } else { 'Preparing...' })
        Set-Busy $true
        Set-Progress (0); $ui.Bar.IsIndeterminate = $true
        $ui.NowStats.Text = 'Checking video duration...'
        Log ('--- Converting: ' + [IO.Path]::GetFileName($in) + ' ---')

        Start-Side $Ffprobe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'default=nw=1:nk=1', $in) {
            param($out, $code, $st)
            $script:ConvProbing = $false
            $jj = $st.Job
            if ($script:Cancelled) {
                Set-Busy $false
                if ($jj) { $jj.Status = 'Stopped'; $jj.Progress = 'Stopped (original kept)' }
                $script:ConvQueue.Clear(); $script:CurrentJob = $null
                Set-Status 'Stopped. The downloaded file was kept at its original quality.'
                Save-Queue
                return
            }
            $dd = 0.0
            foreach ($line in $out) {
                if ([double]::TryParse(($line + '').Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$dd)) {
                    $script:ConvDur = $dd; break
                }
            }
            $jj.Progress = $(if ($script:ConvTotal -gt 1) { "File $($st.N)/$($script:ConvTotal)" } else { 'Converting...' })
            $ui.Bar.IsIndeterminate = ($script:ConvDur -le 0)
            $ui.NowStats.Text = 'Re-encoding to the bitrate you chose...'
            $cargs = Build-ConvertArgs $st.In $st.Tmp $jj.VideoKbps $jj.AudioKbps
            if (-not (Start-Task 'convert' $Ffmpeg $cargs)) {
                Set-Busy $false
                $jj.Status = 'Failed'; $jj.Progress = 'Could not start FFmpeg'
                $script:CurrentJob = $null; $script:ConvQueue.Clear()
                Save-Queue
            }
        } @{ Job = $j; In = $in; Tmp = $tmp; N = $n }
    }

    function Handle-ConvertLine([string]$l) {
        $j = $script:CurrentJob
        if ($l -match '(frame|size)=' -and $l -match 'time=(\d+):(\d{2}):(\d{2}(?:\.\d+)?)') {
            $t = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [double]::Parse($Matches[3], [Globalization.CultureInfo]::InvariantCulture)
            $speed = ''; if ($l -match 'speed=\s*([\d.]+)x') { $speed = $Matches[1] + 'x speed' }
            if ($script:ConvDur -gt 0) {
                $pct = [math]::Min(100, $t / $script:ConvDur * 100)
                $ui.Bar.IsIndeterminate = $false; Set-Progress ($pct)
                $pre = ''; if ($script:ConvTotal -gt 1) { $pre = 'File ' + ($script:ConvTotal - $script:ConvQueue.Count) + '/' + $script:ConvTotal + '  ' }
                if ($j) { $j.Progress = ('{0}Converting {1:0}%' -f $pre, $pct) }
                $left = ''
                $sp = 0.0
                if ($speed -and [double]::TryParse(($speed -replace 'x speed', ''), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$sp) -and $sp -gt 0) {
                    $left = '   |   about ' + (Format-Time (($script:ConvDur - $t) / $sp)) + ' left'
                }
                $ui.NowStats.Text = ('Re-encoding: {0} of {1}   |   {2}{3}' -f (Format-Time $t), (Format-Time $script:ConvDur), $speed, $left)
            }
            else { $ui.NowStats.Text = ('Re-encoding: ' + (Format-Time $t) + ' done   ' + $speed) }
            return
        }
        if ($l -match '^\s*(Stream #|Metadata:|Duration:|Input #|Output #|Stream mapping|Press \[q\]|\s{2,})') { return }
        if ($l -match 'Error|error|Invalid') { $script:LastError = $l }
        Log $l
    }

    $MaxAutoResume = 10
    $ResumeDelaySec = 20
    function Is-NetworkError([string]$m) {
        if (-not $m) { return $false }
        return ($m -match 'timed out|timeout|[Cc]onnection|reset by peer|getaddrinfo|Name or service|Temporary failure|No route|Network is unreachable|IncompleteRead|EOF occurred|Remote end closed|HTTP Error 5\d\d|10054|10060|10065|11001|giving up after')
    }
    function Stop-ResumeTimers {
        foreach ($rt in @($script:ResumeTimers)) { try { $rt.Stop() } catch { } }
        $script:ResumeTimers.Clear()
    }
    function Schedule-Resume($job) {
        $t = New-Object System.Windows.Threading.DispatcherTimer
        $t.Interval = [TimeSpan]::FromSeconds($ResumeDelaySec)
        $t.Tag = $job
        $t.Add_Tick({
            param($sender, $e)
            $sender.Stop()
            [void]$script:ResumeTimers.Remove($sender)
            $jj = $sender.Tag
            if ($jj.Status -eq 'Waiting') {
                $jj.Status = 'Queued'; $jj.Progress = 'Resuming...'
                $script:QueueRunning = $true
                if (-not $script:Runner -and -not $script:ConvProbing) { Start-NextJob }
            }
        })
        [void]$script:ResumeTimers.Add($t)
        $t.Start()
    }

    # ---- progress for finishing steps (merge, metadata, thumbnail...): watch the output file grow
    $script:Parts = New-Object System.Collections.Generic.List[string]
    $script:Post = $null
    $PostLabels = @{
        Merger = 'Joining video and audio'; Metadata = 'Adding title and chapters'; EmbedThumbnail = 'Adding thumbnail'
        EmbedSubtitle = 'Adding subtitles'; FixupM3u8 = 'Fixing the file'; FixupM4a = 'Fixing the file'; FixupTimestamp = 'Fixing the file'
        FixupDuration = 'Fixing the file'; VideoRemuxer = 'Converting the file'; VideoConvertor = 'Converting the file'
    }
    function Get-Size([string]$path) {
        try {
            if ($path -and (Test-Path -LiteralPath $path)) { return [double]([IO.FileInfo]::new($path)).Length }
        } catch { }
        return 0.0
    }
    function Start-PostWatch([string]$step, [string]$target) {
        $total = 0.0
        if ($step -eq 'Merger') { foreach ($pp in $script:Parts) { $total += Get-Size $pp } }
        else { $total = Get-Size $target }
        $dir = [IO.Path]::GetDirectoryName($target)
        $temp = Join-Path $dir ([IO.Path]::GetFileNameWithoutExtension($target) + '.temp' + [IO.Path]::GetExtension($target))
        $label = $PostLabels[$step]; if (-not $label) { $label = 'Finishing' }
        $script:Post = @{ Label = $label; Temp = $temp; Total = $total; Start = [DateTime]::Now; Next = [DateTime]::MinValue }
        Set-Progress 0
        $ui.Bar.IsIndeterminate = ($total -le 0)
        $ui.NowStats.Text = $label + '...'
        if ($script:CurrentJob) { $script:CurrentJob.Progress = $label + '...' }
    }
    function Poll-PostWatch {
        $pw = $script:Post
        if (-not $pw -or [DateTime]::Now -lt $pw.Next) { return }
        $pw.Next = [DateTime]::Now.AddMilliseconds(400)
        $done = Get-Size $pw.Temp
        if ($done -le 0 -or $pw.Total -le 0) { return }
        $pct = [math]::Min(99.5, $done / $pw.Total * 100)
        $secs = ([DateTime]::Now - $pw.Start).TotalSeconds
        $speed = 0.0; if ($secs -gt 0.5) { $speed = $done / $secs }
        $eta = '--'; if ($speed -gt 0) { $eta = Format-Time (($pw.Total - $done) / $speed) }
        $ui.Bar.IsIndeterminate = $false; Set-Progress $pct
        $ui.NowStats.Text = ('{0}   |   {1:N2} of {2:N2} GB   |   {3:N0} MB/s   |   {4} left' -f $pw.Label, ($done / 1GB), ($pw.Total / 1GB), ($speed / 1MB), $eta)
        if ($script:CurrentJob) { $script:CurrentJob.Progress = ('{0} {1:0}%' -f ($pw.Label -replace '^(\w+).*$', '$1'), $pct) }
    }

    function Title-FromFile([string]$path) {
        $n = [IO.Path]::GetFileNameWithoutExtension($path)
        $n = $n -replace '\.f\d+(-\d+)?$', ''
        $n = $n -replace '\s\[[\w-]{6,}\]$', ''
        return $n
    }

    function Handle-DownloadLine([string]$l) {
        $j = $script:CurrentJob
        if (-not $j) { Log $l; return }
        if ($l.StartsWith('PROG|')) {
            $p = $l.Split('|')
            $pct = $p[1].Trim().TrimEnd('%').Trim(); $d = 0.0
            if ([double]::TryParse($pct, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) {
                $ui.Bar.IsIndeterminate = $false; Set-Progress ($d); $j.Progress = ('{0:0.0}%' -f $d)
            }
            $size = $p[4].Trim(); if ($size -match 'N/?A' -or $size -eq '') { $size = '~' + $p[5].Trim() }
            if ($size -match 'N/?A') { $size = $p[6].Trim() + ' so far' }
            $ui.NowStats.Text = ('{0} of {1}   |   {2}   |   {3} left' -f $p[1].Trim(), $size, $p[2].Trim(), $p[3].Trim())
            return
        }
        if ($l -match '(frame|size)=' -and $l -match 'time=(\d+):(\d{2}):(\d{2}(?:\.\d+)?)') {
            $t = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [double]::Parse($Matches[3], [Globalization.CultureInfo]::InvariantCulture)
            $lens = $j.SectionLengths
            if ($lens -and $lens.Count -gt 0) {
                $i = [math]::Max(0, [math]::Min($script:SectionIdx - 1, $lens.Count - 1))
                $len = $lens[$i]
                if ($len -gt 0) {
                    $pct = [math]::Min(100, $t / $len * 100)
                    $ui.Bar.IsIndeterminate = $false; Set-Progress ($pct)
                    $j.Progress = ('Clip {0}/{1}  {2:0}%' -f ($i + 1), $lens.Count, $pct)
                    $ui.NowStats.Text = ('Clip {0} of {1}   |   {2} of {3} saved' -f ($i + 1), $lens.Count, (Format-Time $t), (Format-Time $len))
                }
                else {
                    $j.Progress = ('Clip {0}/{1}  {2}' -f ($i + 1), $lens.Count, (Format-Time $t))
                    $ui.NowStats.Text = ('Clip {0} of {1}   |   {2} saved' -f ($i + 1), $lens.Count, (Format-Time $t))
                }
            }
            else { $ui.NowStats.Text = ((Format-Time $t) + ' saved') }
            return
        }
        if ($l -match '^\[(\w+)\] .*"(.+\.\w{2,4})"\s*$' -and $PostLabels.ContainsKey($Matches[1])) {
            $step = $Matches[1]; $target = $Matches[2]
            if ($step -eq 'Merger') { $j.OutputFile = $target }
            Start-PostWatch $step $target
            Log $l
            return
        }
        if ($l -match '^\[download\] Destination: (.+)$') {
            $script:Post = $null
            if ($Matches[1] -match '\.f\d+[\w-]*\.\w+$') { $script:Parts.Add($Matches[1]) }
            $j.OutputFile = $Matches[1]; $script:SectionIdx++
            if ($j.Title -eq $j.Url) { $j.Title = Title-FromFile $Matches[1]; $ui.NowTitle.Text = $j.Title }
        }
        elseif ($l -match '^\[ExtractAudio\] Destination: (.+)$') { $j.OutputFile = $Matches[1]; $j.Progress = 'Converting...' }
        elseif ($l -match '^\[download\] (.+) has already been downloaded') {
            $j.OutputFile = $Matches[1]
            if ($Matches[1] -match '\.f\d+[\w-]*\.\w+$') { $script:Parts.Add($Matches[1]) }
            if ($j.Title -eq $j.Url) { $j.Title = Title-FromFile $Matches[1] }
        }
        elseif ($l -match '^ERROR:') { $script:LastError = $l }
        Log $l
    }

    function Show-Info {
        $i = $script:Info
        $ui.InfoPanel.Visibility = 'Visible'
        if (-not $i.ContainsKey('title')) {
            $ui.InfoTitle.Text = "Couldn't read this link."
            $ui.InfoChannel.Text = 'Check the link, or see the activity log for details.'
            $ui.InfoMeta.Text = ''; $ui.Thumb.Source = $null
            return
        }
        $ui.InfoTitle.Text = $i['title']
        $ui.InfoChannel.Text = $i['channel']
        $meta = @()
        if ($i['duration'] -and $i['duration'] -ne 'NA') { $meta += ('Length ' + $i['duration']) }
        if ($i['height'] -match '^\d+$') { $meta += ('best ' + $i['height'] + 'p') }
        switch ($i['live']) {
            'was_live'    { $meta += 'recorded live stream' }
            'is_live'     { $meta += 'LIVE now: tick "Record from the very start"' }
            'is_upcoming' { $meta += 'not started yet' }
        }
        $ui.InfoMeta.Text = ($meta -join '  |  ')
        $script:TitleCache[$script:InfoUrl] = $i['title']
        if ($i['dursec'] -match '^\d+(\.\d+)?$') { $script:Durations[$script:InfoUrl] = [double]::Parse($i['dursec'], [Globalization.CultureInfo]::InvariantCulture) }
        foreach ($j in $Jobs) { if ($j.Url -eq $script:InfoUrl -and $j.Title -eq $j.Url) { $j.Title = $i['title'] } }
        $thumb = $i['thumb']
        if ($i['extractor'] -eq 'Youtube' -and $i['id']) { $thumb = 'https://i.ytimg.com/vi/' + $i['id'] + '/hqdefault.jpg' }
        $ui.Thumb.Source = $null
        if ($thumb -and $thumb -match '^https?://') {
            try {
                $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
                $bmp.BeginInit(); $bmp.UriSource = New-Object Uri $thumb; $bmp.DecodePixelWidth = 320; $bmp.CacheOption = 'OnLoad'; $bmp.EndInit()
                $ui.Thumb.Source = $bmp
            } catch { $ui.Thumb.Source = $null }
        }
    }

    function Finish-Task([int]$code) {
        $kind = $script:TaskKind
        $script:TaskKind = ''
        Set-Busy $false
        switch ($kind) {
            'download' {
                $script:Post = $null
                $j = $script:CurrentJob; $script:CurrentJob = $null
                $files = @()
                if ($j -and $j.ListFile -and (Test-Path -LiteralPath $j.ListFile)) {
                    $files = @(Get-Content -LiteralPath $j.ListFile -Encoding UTF8 | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
                    Remove-Item -LiteralPath $j.ListFile -Force -ErrorAction SilentlyContinue
                    if ($files.Count -gt 0) { $j.OutputFile = $files[-1] }
                }
                if ($j) {
                    if ($script:Cancelled) { $j.Status = 'Stopped'; $j.Progress = 'Stopped by you' }
                    elseif ($code -eq 0 -and -not $j.AudioOnly -and ($j.VideoKbps -gt 0 -or $j.AudioKbps -gt 0) -and $files.Count -gt 0) {
                        if (-not ((Test-Path -LiteralPath $Ffmpeg) -and (Test-Path -LiteralPath $Ffprobe))) { $j.Status = 'Done'; $j.Progress = 'Not re-encoded (FFmpeg missing)' }
                        else {
                            $script:CurrentJob = $j
                            $script:ConvQueue.Clear(); foreach ($f in $files) { [void]$script:ConvQueue.Add($f) }
                            $script:ConvTotal = $files.Count
                            Start-NextConvert
                        }
                    }
                    elseif ($code -eq 0) { $j.Status = 'Done'; $j.Progress = '100%'; Set-Progress (100); $ui.NowStats.Text = 'Saved to ' + $j.OutDir }
                    elseif ((Is-NetworkError $script:LastError) -and $j.Retries -lt $MaxAutoResume) {
                        $j.Retries++
                        $j.Status = 'Waiting'; $j.Progress = ('Network issue, resuming ({0}/{1})' -f $j.Retries, $MaxAutoResume)
                        Log ('Connection problem. Resuming from where it stopped in ' + $ResumeDelaySec + ' seconds (attempt ' + $j.Retries + ' of ' + $MaxAutoResume + ')...')
                        Set-Status 'Connection dropped. The download will pick up where it left off automatically.'
                        $ui.NowStats.Text = 'Waiting for the connection, then resuming...'
                        $ui.CancelBtn.IsEnabled = $true
                        Schedule-Resume $j
                    }
                    else {
                        $j.Status = 'Failed'; $j.Progress = 'See log'
                        $msg = $script:LastError; if (-not $msg) { $msg = 'yt-dlp stopped with code ' + $code }
                        Set-Status ('Download failed: ' + $msg)
                        if ($msg -match 'Sign in|cookies|age') { Log 'TIP: try "Use sign-in from browser" in Extras.' }
                        elseif ($msg -match 'HTTP Error 403|Requested format|challenge|nsig|JavaScript') { Log 'TIP: click "Update everything" and try again; YouTube changes often.' }
                    }
                }
                if ($script:Cancelled) { Set-Status 'Stopped. Unfinished downloads resume where they left off if you start them again.' }
            }
            'compress' {
                $j = $script:CurrentJob; $script:CurrentJob = $null
                if ($j) {
                    if ($script:Cancelled) {
                        Remove-Item -LiteralPath $j.OutputFile -Force -ErrorAction SilentlyContinue
                        $j.Status = 'Stopped'; $j.Progress = 'Stopped (original untouched)'
                        Set-Status 'Stopped. The original video was not changed.'
                    }
                    elseif ($code -eq 0 -and (Test-Path -LiteralPath $j.OutputFile)) {
                        $new = Get-Size $j.OutputFile
                        $j.Status = 'Done'
                        if ($j.SourceSize -gt 0) {
                            $pct = (1 - $new / $j.SourceSize) * 100
                            $j.Progress = ('{0} to {1}  ({2}{3:0}%)' -f (Format-Bytes $j.SourceSize), (Format-Bytes $new), $(if ($pct -ge 0) { '-' } else { '+' }), [math]::Abs($pct))
                        } else { $j.Progress = Format-Bytes $new }
                        Set-Progress 100
                        $ui.NowStats.Text = 'Saved as ' + [IO.Path]::GetFileName($j.OutputFile) + '   |   ' + $j.Progress
                        Log ('Saved: ' + $j.OutputFile + '  (' + $j.Progress + ')')
                    }
                    else {
                        Remove-Item -LiteralPath $j.OutputFile -Force -ErrorAction SilentlyContinue
                        $j.Status = 'Failed'; $j.Progress = 'See log'
                        $msg = $script:LastError; if (-not $msg) { $msg = 'FFmpeg stopped with code ' + $code }
                        Set-Status ('Compression failed: ' + $msg)
                        if ($j.Quality -match 'NVIDIA|Radeon|Intel') { Log 'TIP: set Encoder to "Processor" and try again, or update your graphics driver.' }
                    }
                }
            }
            'convert' {
                $j = $script:CurrentJob
                if ($script:Cancelled) {
                    Remove-Item -LiteralPath $script:ConvTmp -Force -ErrorAction SilentlyContinue
                    if ($j) { $j.Status = 'Stopped'; $j.Progress = 'Stopped (original kept)' }
                    $script:ConvQueue.Clear(); $script:CurrentJob = $null
                    Set-Status 'Stopped. The downloaded file was kept at its original quality.'
                }
                elseif ($code -eq 0 -and (Test-Path -LiteralPath $script:ConvTmp)) {
                    try {
                        Safe-ReplaceFile $script:ConvTmp $script:ConvIn
                        if ($j) { $j.OutputFile = $script:ConvIn }
                        Log 'Converted.'
                    } catch {
                        Log ('Could not replace the file (original kept safe): ' + $_.Exception.Message)
                        Remove-Item -LiteralPath $script:ConvTmp -Force -ErrorAction SilentlyContinue
                    }
                    if ($j) { Start-NextConvert }
                }
                else {
                    Remove-Item -LiteralPath $script:ConvTmp -Force -ErrorAction SilentlyContinue
                    if ($j) { $j.Status = 'Failed'; $j.Progress = 'Convert failed (original kept)' }
                    $script:ConvQueue.Clear(); $script:CurrentJob = $null
                    $msg = $script:LastError; if (-not $msg) { $msg = 'FFmpeg stopped with code ' + $code }
                    Set-Status ('Re-encoding failed: ' + $msg)
                }
            }
            'info' {
                $ui.Bar.IsIndeterminate = $false
                $ui.NowTitle.Text = (Get-IdleTitle); $ui.NowStats.Text = (Get-IdleStats)
                Show-Info
                Set-Status 'Ready.'
            }
            'setup' {
                $ui.NowTitle.Text = (Get-IdleTitle); $ui.NowStats.Text = (Get-IdleStats)
                if ($code -eq 0) {
                    if ($script:SetupSummary -match 'Updated: .*yt-dlp' -or -not (Test-Path -LiteralPath $SitesCache)) { $script:YtVersion = ''; Refresh-SiteList $true }
                    if ($script:SetupSummary -match 'Updated: .*FFmpeg') { $S.EncCacheKey = ''; $S.EncCache = @{}; $script:EncChecked = $false }
                    $sum = $script:SetupSummary; if (-not $sum) { $sum = 'Tools installed and up to date.' }
                    Set-Status $sum; $ui.NowTitle.Text = 'Tools ready'; $ui.NowStats.Text = $sum; Set-Progress 100
                }
                else { Set-Status 'Setup had a problem. See the activity log.' }
                [void](Refresh-Tools)
                Save-Settings
            }
        }
        Save-Queue
        if ($script:QueueRunning -and -not $script:Runner -and -not $script:ConvProbing) { Start-NextJob }
    }

    function Get-JobOptions {
        $outDir = $ui.OutDirBox.Text.Trim()
        if (-not $outDir) { Set-Status 'Choose a folder to save to.'; return $null }
        $rate = $ui.RateBox.Text.Trim()
        if ($rate -and $rate -notmatch '^\d+(\.\d+)?[KkMmGg]?$') { Set-Status 'Speed limit should look like 500K or 5M.'; return $null }
        $template = $ui.TemplateBox.Text.Trim(); if (-not $template) { $template = '%(title)s [%(id)s].%(ext)s' }
        if ($template -notlike '*%(ext)s*') { $template += '.%(ext)s' }
        $quality = [string]$ui.QualityBox.SelectedItem
        $audioOnly = $quality -like 'Audio only*'
        $vKbps = Get-Kbps ([string]$ui.VBitBox.SelectedItem); if ($audioOnly) { $vKbps = 0 }
        $aKbps = Get-Kbps ([string]$ui.ABitBox.SelectedItem)
        $sections = @($script:SectionData.ToArray())
        $q = ($quality -replace ' \(.*\)$', '')
        if ($audioOnly) { $q = ($quality -replace '^Audio only \((\w+)\)$', '$1') }
        if ($vKbps -gt 0) { $q += ' / ' + ([string]$ui.VBitBox.SelectedItem -replace ' \(.*\)$', '') }
        if ($aKbps -gt 0) { $q += ' / ' + [string]$aKbps + 'k' }
        if ($sections.Count -gt 0) { $q += ' / ' + $sections.Count + ' clip' + $(if ($sections.Count -gt 1) { 's' } else { '' }) }
        return @{
            OutDir = $outDir; Rate = $rate; Template = $template; Quality = $quality; QualityLabel = $q
            Container = [string]$ui.ContainerBox.SelectedItem; PreferH264 = [bool]$ui.H264Box.IsChecked
            Sections = $sections; Exact = [bool]$ui.ExactBox.IsChecked; EmbedThumb = [bool]$ui.ThumbBox.IsChecked
            EmbedMeta = [bool]$ui.MetaBox.IsChecked; Subs = [bool]$ui.SubsBox.IsChecked; SubLangs = [string]$S.SubLangs
            LiveFromStart = [bool]$ui.LiveBox.IsChecked
            Cookies = [string]$ui.CookieBox.SelectedItem; AudioOnly = $audioOnly; VKbps = $vKbps; AKbps = $aKbps
        }
    }

    function New-DownloadJob($o, [string]$url, [string]$title, [string]$template, [string]$outDir, [bool]$playlist) {
        $listFile = Join-Path $env:TEMP ('muninn_' + [guid]::NewGuid().ToString('N') + '.txt')
        $argsArr = Build-Args -Url $url -Quality $o.Quality -Container $o.Container -PreferH264 $o.PreferH264 -Sections $o.Sections `
            -Exact $o.Exact -EmbedThumb $o.EmbedThumb -EmbedMeta $o.EmbedMeta -Subs $o.Subs -SubLangs $o.SubLangs `
            -LiveFromStart $o.LiveFromStart -Playlist $playlist -Cookies $o.Cookies -Rate $o.Rate -OutDir $outDir `
            -Template $template -BinDir $Bin -AudioKbps $o.AKbps -ListFile $listFile
        $job = New-Object Muninn.Job
        $job.Url = $url; $job.Args = $argsArr; $job.OutDir = $outDir; $job.ListFile = $listFile
        $job.AudioOnly = $o.AudioOnly; $job.AudioKbps = $o.AKbps; $job.VideoKbps = $o.VKbps
        $job.Quality = $o.QualityLabel
        $job.Title = $url
        if ($title) { $job.Title = $title } elseif ($script:TitleCache.ContainsKey($url)) { $job.Title = $script:TitleCache[$url] }
        if ($o.Sections.Count -gt 0) {
            $dur = -1.0; if ($script:Durations.ContainsKey($url)) { $dur = $script:Durations[$url] }
            $lens = foreach ($sec in $o.Sections) { if ($null -ne $sec.End) { [double]($sec.End - $sec.Start) } elseif ($dur -gt 0) { [double]($dur - $sec.Start) } else { -1.0 } }
            $job.SectionLengths = [double[]]@($lens)
        }
        return $job
    }

    # A playlist link becomes one row per video. The list is read in the background first.
    function Start-PlaylistExpand($o, [string]$url) {
        $ph = New-Object Muninn.Job
        $ph.Url = $url; $ph.Title = $url; $ph.Quality = $o.QualityLabel; $ph.Status = 'Reading list'; $ph.Progress = 'Finding videos...'
        $Jobs.Add($ph)
        $argl = New-Object System.Collections.Generic.List[string]
        $argl.AddRange([string[]]@('--flat-playlist', '--yes-playlist', '--color', 'never', '--encoding', 'utf-8',
            '--print', 'PL|%(playlist_index|)s|%(playlist_count|)s|%(playlist_title|)s|%(url,webpage_url|)s|%(title|)s'))
        if ($o.Cookies -and $o.Cookies -ne 'None') { $argl.Add('--cookies-from-browser'); $argl.Add($o.Cookies.ToLower()) }
        $argl.Add($url)
        Log ('Reading playlist: ' + $url)
        Start-Side $YtDlp $argl.ToArray() { param($out, $code, $st) Complete-PlaylistExpand $st.Ph $st.O $out $code } @{ Ph = $ph; O = $o }
    }

    function Complete-PlaylistExpand($ph, $o, $out, [int]$code) {
        $pos = $Jobs.IndexOf($ph)
        if ($pos -lt 0) { return }
        $res = Parse-PlaylistLines @($out)
        $items = @($res.Items)
        if ($items.Count -eq 0) {
            if ($code -eq 0) {
                $Jobs[$pos] = New-DownloadJob $o $ph.Url $null $o.Template $o.OutDir $true
            }
            else {
                $ph.Status = 'Failed'; $ph.Progress = 'Could not read the playlist'
                foreach ($l in $out) { if ($l -match '^(ERROR|WARNING):') { Log $l } }
                Set-Status 'Could not read that playlist. See the activity log.'
            }
        }
        elseif ($items.Count -eq 1) {
            $Jobs[$pos] = New-DownloadJob $o $items[0].Url $items[0].Title $o.Template $o.OutDir $false
        }
        else {
            $n = $items.Count
            $plTitle = $items[0].PlaylistTitle
            $folder = $o.OutDir
            if ($plTitle) { $safe = Get-SafeName $plTitle; if ($safe) { $folder = Join-Path $o.OutDir $safe } }
            $Jobs.RemoveAt($pos)
            for ($k = 0; $k -lt $n; $k++) {
                $it = $items[$k]
                $num = $k + 1; if ($it.Index -gt 0) { $num = $it.Index }
                $tpl = Expand-PlaylistTemplate $o.Template $num $n $plTitle
                $name = $it.Title; if (-not $name) { $name = $it.Url }
                $job = New-DownloadJob $o $it.Url ('[{0}/{1}] {2}' -f ($k + 1), $n, $name) $tpl $folder $false
                $Jobs.Insert($pos + $k, $job)
            }
            $msg = 'Playlist'; if ($plTitle) { $msg += ' "' + $plTitle + '"' }
            $msg += ": $n videos added"; if ($res.Skipped -gt 0) { $msg += " ($($res.Skipped) private or deleted skipped)" }
            Log ($msg + '. Saving to ' + $folder)
            Set-Status ($msg + '.')
        }
        Save-Queue
        if ($script:QueueRunning -and -not $script:Runner -and -not $script:ConvProbing) { Start-NextJob }
    }

    function Add-Jobs {
        $urls = Get-Urls
        if ($urls.Count -eq 0) { Set-Status 'Paste a video link first.'; $ui.UrlBox.Focus() | Out-Null; return 0 }
        $o = Get-JobOptions
        if (-not $o) { return 0 }
        $added = 0
        foreach ($u in $urls) {
            if ([bool]$ui.PlaylistBox.IsChecked) { Start-PlaylistExpand $o $u }
            else { $Jobs.Add((New-DownloadJob $o $u $null $o.Template $o.OutDir $false)) }
            $added++
        }
        Save-Settings
        Save-Queue
        if ([bool]$ui.PlaylistBox.IsChecked) { Set-Status 'Reading the playlist... videos will appear in the queue in a moment.' }
        else { Set-Status ("$added added to the queue.") }
        return $added
    }

    # ---- event handlers
    $ui.DarkBox.IsChecked = [bool]$S.Dark
    Apply-Theme ([bool]$S.Dark)
    $ui.DarkBox.Add_Click({
        Apply-Theme ([bool]$ui.DarkBox.IsChecked)
        Show-Tab $script:Tab
        Save-Settings
    })
    $win.Add_SourceInitialized({ Apply-Theme ([bool]$ui.DarkBox.IsChecked) })

    $ui.QualityBox.Add_SelectionChanged({ Update-BitHint })
    $ui.VBitBox.Add_SelectionChanged({ Update-BitHint })
    $ui.ABitBox.Add_SelectionChanged({ Update-BitHint })
    Update-BitHint

    # ---- What can I download?
    function New-Tile([string]$name, [string]$caption, [string]$icon, [string]$color) {
        $t = New-Object Muninn.SiteTile
        $t.Name = $name; $t.Caption = $caption
        $t.Icon = [System.Windows.Media.Geometry]::Parse($icon); $t.Color = Brush $color
        return $t
    }
    $Ico = @{
        Video   = 'F0 M4,4 H20 A2,2 0 0 1 22,6 V18 A2,2 0 0 1 20,20 H4 A2,2 0 0 1 2,18 V6 A2,2 0 0 1 4,4 Z M10,8.5 V15.5 L15.5,12 Z'
        Live    = 'F0 M2,12 A10,10 0 1 1 22,12 A10,10 0 1 1 2,12 Z M5,12 A7,7 0 1 1 19,12 A7,7 0 1 1 5,12 Z M8.5,12 A3.5,3.5 0 1 1 15.5,12 A3.5,3.5 0 1 1 8.5,12 Z'
        Social  = 'M4,3 H20 A2,2 0 0 1 22,5 V15 A2,2 0 0 1 20,17 H10 L5,21.5 V17 H4 A2,2 0 0 1 2,15 V5 A2,2 0 0 1 4,3 Z'
        Audio   = 'M9,5 L21,2.5 V16 A3,3 0 1 1 19,13.2 V7 L11,8.7 V18 A3,3 0 1 1 9,15.2 Z'
        Podcast = 'M12,2 A4,4 0 0 1 16,6 V11 A4,4 0 0 1 8,11 V6 A4,4 0 0 1 12,2 Z M5,10 H7 A5,5 0 0 0 17,10 H19 A7,7 0 0 1 13,16.9 V20 H16 V22 H8 V20 H11 V16.9 A7,7 0 0 1 5,10 Z'
        News    = 'F0 M3,3 H17 V19 A2,2 0 0 0 19,21 H5 A2,2 0 0 1 3,19 Z M18.5,7 H21 V19 A1.25,1.25 0 0 1 18.5,19 Z M6,6 H14 V9 H6 Z M6,11 H14 V12.5 H6 Z M6,14.5 H14 V16 H6 Z'
        File    = 'F0 M6,2 H14 L20,8 V20 A2,2 0 0 1 18,22 H6 A2,2 0 0 1 4,20 V4 A2,2 0 0 1 6,2 Z M11,10 H13 V14 H15.5 L12,18 L8.5,14 H11 Z'
        Lock    = 'F0 M7,10 V7 A5,5 0 0 1 17,7 V10 H19 V22 H5 V10 Z M9,10 H15 V7 A3,3 0 0 0 9,7 Z'
    }
    $Tiles = New-Object 'System.Collections.ObjectModel.ObservableCollection[Muninn.SiteTile]'
    foreach ($t in @(
        @('YouTube', 'Videos, Shorts, live streams', 'Video', '#EF4444'), @('Vimeo', 'Videos and showcases', 'Video', '#06B6D4'),
        @('Dailymotion', 'Videos', 'Video', '#3B82F6'), @('Twitch', 'Live streams and VODs', 'Live', '#A855F7'),
        @('Facebook', 'Videos, reels, live', 'Social', '#3B82F6'), @('Instagram', 'Reels and posts', 'Social', '#EC4899'),
        @('X / Twitter', 'Video posts', 'Social', '#64748B'), @('TikTok', 'Videos', 'Social', '#14B8A6'),
        @('Reddit', 'Video posts', 'Social', '#F97316'), @('LinkedIn', 'Video posts', 'Social', '#0EA5E9'),
        @('SoundCloud', 'Tracks and sets', 'Audio', '#F97316'), @('Bandcamp', 'Albums and tracks', 'Audio', '#0EA5E9'),
        @('Mixcloud', 'DJ mixes and shows', 'Audio', '#6366F1'), @('Podcasts', 'Most podcast pages', 'Podcast', '#8B5CF6'),
        @('News and TV', 'BBC, CNN and many more', 'News', '#64748B'), @('Direct links', '.mp4, .mp3, .m3u8 files', 'File', '#22C55E')
    )) { $Tiles.Add((New-Tile $t[0] $t[1] $Ico[$t[2]] $t[3])) }
    $ui.SiteTiles.ItemsSource = $Tiles
    $NoTilesList = New-Object 'System.Collections.ObjectModel.ObservableCollection[Muninn.SiteTile]'
    foreach ($n in @('Netflix', 'Prime Video', 'JioHotstar', 'Spotify', 'Apple Music / TV+')) { $NoTilesList.Add((New-Tile $n 'Copy-protected (DRM)' $Ico.Lock '#EF4444')) }
    $ui.NoTiles.ItemsSource = $NoTilesList

    $script:AllSites = @()
    function Load-Sites([string[]]$lines) {
        $seen = New-Object 'System.Collections.Generic.SortedDictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($l in $lines) {
            if (-not $l -or $l -match 'CURRENTLY BROKEN') { continue }
            $n = ($l -split ':')[0].Trim()
            if (-not $n -or $n -eq 'generic' -or $n -match '^\W') { continue }
            if ($n -ceq $n.ToLower()) { $n = $n.Substring(0, 1).ToUpper() + $n.Substring(1) }
            if (-not $seen.ContainsKey($n)) { $seen[$n] = $n }
        }
        $script:AllSites = [string[]]@($seen.Values)
        $ui.SiteCount.Text = ('ALL SUPPORTED SITES  ({0:N0})' -f $script:AllSites.Count)
        Filter-Sites
    }
    function Filter-Sites {
        $q = $ui.SiteSearch.Text.Trim()
        if ($q) { $ui.SiteList.ItemsSource = [string[]]@($script:AllSites | Where-Object { $_ -like ('*' + $q + '*') }) }
        else { $ui.SiteList.ItemsSource = $script:AllSites }
        $ui.SiteSearchHint.Visibility = $(if ($ui.SiteSearch.Text) { 'Collapsed' } else { 'Visible' })
    }
    function Refresh-SiteList([bool]$force) {
        $fresh = (Test-Path -LiteralPath $SitesCache) -and ((Get-Item -LiteralPath $SitesCache).LastWriteTime -gt (Get-Date).AddDays(-14))
        if ($fresh -and -not $force) {
            try { Load-Sites (Get-Content -LiteralPath $SitesCache -Encoding UTF8); return } catch { }
        }
        if (-not (Test-Path -LiteralPath $YtDlp)) { return }
        if ($ui.SiteList.Items.Count -eq 0) { $ui.SiteCount.Text = 'ALL SUPPORTED SITES  (loading...)' }
        Start-Side $YtDlp @('--list-extractors', '--color', 'never') {
            param($out, $code)
            if ($code -eq 0 -and $out.Count -gt 100) {
                try { $out | Set-Content -LiteralPath $SitesCache -Encoding UTF8 } catch { }
                Load-Sites $out.ToArray()
            }
        }
    }
    function Show-Sites([bool]$show) {
        Animate-Panel $ui.SitesPanel $ui.SitesCard $show
        if ($show) {
            if ($script:AllSites.Count -eq 0) { Refresh-SiteList $false }
            $ui.SiteSearch.Focus() | Out-Null
        }
    }
    # ---- About
    $ui.AboutVersion.Text = 'Version ' + $AppVersion
    $ui.AboutEmail.Text = $AppEmail
    function Show-Panel($panel, [bool]$show) { Animate-Panel $panel $ui.AboutCard $show }
    $ui.AboutBtn.Add_Click({ Show-Panel $ui.AboutPanel $true })
    $ui.AboutClose.Add_Click({ Show-Panel $ui.AboutPanel $false })
    $ui.AboutScrim.Add_MouseLeftButtonDown({ Show-Panel $ui.AboutPanel $false })
    $ui.AboutMail.Add_Click({ try { Start-Process ('mailto:' + $AppEmail + '?subject=Muninn') } catch { Set-Status ('Email: ' + $AppEmail) } })
    $ui.AboutCopy.Add_Click({ try { [Windows.Clipboard]::SetText($AppEmail); Set-Status 'Email address copied.' } catch { } })

    $ui.SitesBtn.Add_Click({ Show-Sites $true })
    $ui.SitesClose.Add_Click({ Show-Sites $false })
    $ui.SitesScrim.Add_MouseLeftButtonDown({ Show-Sites $false })
    $ui.SiteSearch.Add_TextChanged({ Filter-Sites })

    # Single unified Escape handler: closes only the topmost open overlay
    $win.Add_KeyDown({
        param($sender, $e)
        if ($e.Key -ne 'Escape') { return }
        if ($ui.AboutPanel.Visibility -eq 'Visible') {
            Show-Panel $ui.AboutPanel $false
            $e.Handled = $true
        }
        elseif ($ui.SitesPanel.Visibility -eq 'Visible') {
            Show-Sites $false
            $e.Handled = $true
        }
    })

    # ================= Compress tab =================
    $script:CmpDur = 0.0
    $script:CmpBatchDone = 0
    function Handle-CompressLine([string]$l) {
        $j = $script:CurrentJob
        if ($l -match '(frame|size)=' -and $l -match 'time=(\d+):(\d{2}):(\d{2}(?:\.\d+)?)') {
            $t = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [double]::Parse($Matches[3], [Globalization.CultureInfo]::InvariantCulture)
            $speed = ''; $sp = 0.0
            if ($l -match 'speed=\s*([\d.]+)x') { $speed = $Matches[1] + 'x'; [void][double]::TryParse($Matches[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$sp) }
            $size = ''; if ($l -match 'size=\s*([\d.]+)\s*(\w+)') { $size = $Matches[1] + ' ' + $Matches[2] }
            if ($script:CmpDur -gt 0) {
                $pct = [math]::Min(100, $t / $script:CmpDur * 100)
                $ui.Bar.IsIndeterminate = $false; Set-Progress $pct
                if ($j) { $j.Progress = ('{0:0.0}%' -f $pct) }
                $left = ''; if ($sp -gt 0) { $left = '   |   about ' + (Format-Time (($script:CmpDur - $t) / $sp)) + ' left' }
                $ui.NowStats.Text = ('{0} of {1}   |   {2} speed   |   {3} so far{4}' -f (Format-Time $t), (Format-Time $script:CmpDur), $speed, $size, $left)
            }
            return
        }
        if ($l -match 'rror|Invalid|not supported|failed|Cannot') { $script:LastError = $l }
        if ($l -match '^\s*(Stream #|Metadata:|Duration:|Input #|Output #|Stream mapping|Press \[q\]|\s{2,}|encoder\s*:|Side data:)') { return }
        Log $l
    }

    $CmpFiles = New-Object 'System.Collections.ObjectModel.ObservableCollection[Muninn.CmpFile]'
    $ui.CmpList.ItemsSource = $CmpFiles
    $VideoExt = @('.mp4', '.mkv', '.mov', '.avi', '.webm', '.m4v', '.wmv', '.flv', '.ts', '.mts', '.m2ts', '.mpg', '.mpeg', '.3gp')

    $ui.CPreset.ItemsSource = [string[]]@($CmpPresets.Keys)
    $ui.CRes.ItemsSource    = [string[]]@('Keep original', '2160p (4K)', '1440p', '1080p', '720p', '480p', '360p')
    $ui.CFps.ItemsSource    = [string[]]@('Keep original', '60', '30', '25', '24')
    $ui.CFmt.ItemsSource    = [string[]]@('H.264 (plays everywhere)', 'H.265 (about 40% smaller)')
    $ui.CEnc.ItemsSource    = [string[]]@('Automatic (fastest available)', 'NVIDIA graphics', 'AMD Radeon graphics', 'Intel graphics', 'Processor (smallest files, slowest)')
    $ui.CAudio.ItemsSource  = [string[]]@('AAC 160 kbps (HandBrake default)', 'AAC 128 kbps', 'AAC 96 kbps', 'Keep original sound', 'No sound')
    foreach ($pair in @(@('CPreset', 'CmpPreset', 'Fast (recommended)'), @('CRes', 'CmpRes', 'Keep original'), @('CFps', 'CmpFps', 'Keep original'),
                        @('CFmt', 'CmpFmt', 'H.264 (plays everywhere)'), @('CEnc', 'CmpEnc', 'Automatic (fastest available)'), @('CAudio', 'CmpAudio', 'AAC 160 kbps (HandBrake default)'))) {
        $cb = $ui[$pair[0]]; $v = [string]$S[$pair[1]]; if (-not $v) { $v = $pair[2] }
        $cb.SelectedItem = $v; if ($cb.SelectedIndex -lt 0) { $cb.SelectedItem = $pair[2] }
    }
    $ui.CTarget.Text = [string]$S.CmpTarget
    $ui.CKeepMeta.IsChecked = [bool]$S.CmpKeepMeta
    $ui.CSameFolder.IsChecked = [bool]$S.CmpSameFolder
    $ui.CmpOutBox.Text = [string]$S.CmpOut

    function Update-CmpHints {
        $pr = [string]$ui.CPreset.SelectedItem
        $ui.CTargetRow.Visibility = $(if ($pr -eq 'Target file size') { 'Visible' } else { 'Collapsed' })
        $hint = $CmpPresets[$pr].Hint
        $audioKey = Get-AudioKey ([string]$ui.CAudio.SelectedItem)
        if ($pr -eq 'Target file size') {
            $mb = 0.0
            if ([double]::TryParse(($ui.CTarget.Text + '').Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$mb) -and $mb -gt 0 -and $CmpFiles.Count -gt 0 -and $CmpFiles[0].Duration -gt 0) {
                $effAudio = Resolve-CompressAudio $audioKey $CmpFiles[0].AudioCodec '.mp4'
                $abps = Get-AudioBps $effAudio
                $kbps = ($mb * 8 * 1024 * 1024 * 0.97) / $CmpFiles[0].Duration / 1000 - ($abps / 1000)
                if ($kbps -lt 100) { $kbps = 100 }
                $hint += ('  For "{0}" that is about {1:N0} kbps of video.' -f $CmpFiles[0].Name, $kbps)
                if ($kbps -lt 1500) { $hint += ' That is low for 1080p: choose 720p or lower for a cleaner picture.' }
            }
        }
        # Note incompatible audio fallback when "Keep original sound" is chosen
        if ($audioKey -eq 'copy' -and $CmpFiles.Count -gt 0) {
            $incompat = @($CmpFiles | Where-Object { $_.AudioCodec -and -not (Test-Mp4CompatibleAudio $_.AudioCodec) })
            if ($incompat.Count -gt 0) {
                $hint += ('  Note: {0} file(s) have {1} sound, which MP4 cannot hold, so it will be converted to AAC 160 kbps.' -f $incompat.Count, $incompat[0].AudioCodec)
            }
        }
        $ui.CPresetHint.Text = $hint
        $ui.CmpOutRow.IsEnabled = -not [bool]$ui.CSameFolder.IsChecked
        $ui.DropHint.Visibility = $(if ($CmpFiles.Count -eq 0) { 'Visible' } else { 'Collapsed' })
        if ($CmpFiles.Count -gt 0) {
            $tb = 0.0; $td = 0.0; foreach ($f in $CmpFiles) { $tb += $f.Size; $td += $f.Duration }
            $ui.CmpSummary.Text = ('{0} video{1}  |  {2}  |  {3}' -f $CmpFiles.Count, $(if ($CmpFiles.Count -gt 1) { 's' } else { '' }), (Format-Bytes $tb), (Format-Time $td))
        } else { $ui.CmpSummary.Text = '' }
        $fmt = [string]$ui.CFmt.SelectedItem; $codec = $(if ($fmt -like 'H.265*') { 'hevc' } else { 'h264' })
        if ($script:EncChecked) {
            $names = @(); foreach ($k in 'nvenc', 'amf', 'qsv') { if ($script:HwEnc["$($codec)_$k"]) { $names += @{ nvenc = 'NVIDIA'; amf = 'AMD Radeon'; qsv = 'Intel' }[$k] } }
            $auto = Resolve-Encoder 'Automatic (fastest available)' $codec
            $autoName = @{ nvenc = 'NVIDIA graphics'; amf = 'AMD Radeon graphics'; qsv = 'Intel graphics'; cpu = 'the processor' }[$auto]
            if ($names.Count) { $ui.CEncHint.Text = 'Graphics encoders found on this PC: ' + ($names -join ', ') + '. Automatic uses ' + $autoName + '. The processor gives slightly smaller files but is much slower.' }
            else { $ui.CEncHint.Text = 'No working graphics encoder found for this format, so the processor is used. (Updating your graphics driver can enable one.)' }
        } else { $ui.CEncHint.Text = 'Checking which graphics encoders work on this PC...' }
    }

    # Parallel hardware encoder probing with FFmpeg build-keyed caching
    $script:HwEnc = @{}; $script:EncChecked = $false; $script:EncPending = 0
    function Get-FfmpegCacheKey {
        try {
            $fi = [IO.FileInfo]::new($Ffmpeg)
            return "$($fi.LastWriteTimeUtc.Ticks)_$($fi.Length)"
        } catch { return '' }
    }
    function Test-Encoders {
        if ($script:EncChecked -or $script:EncPending -gt 0 -or -not (Test-Path -LiteralPath $Ffmpeg)) { return }
        $cacheKey = Get-FfmpegCacheKey
        if ($cacheKey -and $S.EncCacheKey -eq $cacheKey -and $S.EncCache -and $S.EncCache.Count -gt 0) {
            foreach ($k in $S.EncCache.Keys) { $script:HwEnc[$k] = [bool]$S.EncCache[$k] }
            $script:EncChecked = $true
            Update-CmpHints
            return
        }
        $candidates = @('h264_nvenc', 'hevc_nvenc', 'h264_amf', 'hevc_amf', 'h264_qsv', 'hevc_qsv')
        $script:EncPending = 1
        Start-Side $Ffmpeg @('-hide_banner', '-encoders') {
            param($out, $code, $st)
            $listed = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            if ($code -eq 0) {
                foreach ($ln in $out) {
                    if ($ln -match '^\s*V\S*\s+((?:h264|hevc)_(?:nvenc|amf|qsv))\b') { [void]$listed.Add($Matches[1]) }
                }
            }
            else {
                foreach ($c in $st.Candidates) { [void]$listed.Add($c) }
            }
            $toTest = @()
            foreach ($e in $st.Candidates) {
                if ($listed.Contains($e)) { $toTest += $e }
                else { $script:HwEnc[$e] = $false }
            }
            if ($toTest.Count -eq 0) {
                $script:EncPending = 0; $script:EncChecked = $true
                $S.EncCacheKey = $st.CacheKey; $S.EncCache = $script:HwEnc.Clone(); Save-Settings
                Update-CmpHints
                return
            }
            $script:EncPending = $toTest.Count
            foreach ($e in $toTest) {
                Start-Side $Ffmpeg @('-hide_banner', '-loglevel', 'error', '-f', 'lavfi', '-i', 'color=c=black:s=1280x720:r=30', '-t', '0.5', '-c:v', $e, '-f', 'null', '-') {
                    param($pout, $pcode, $pst)
                    $script:HwEnc[$pst.Enc] = ($pcode -eq 0)
                    $script:EncPending--
                    if ($script:EncPending -le 0) {
                        $script:EncChecked = $true
                        $S.EncCacheKey = $pst.CacheKey; $S.EncCache = $script:HwEnc.Clone(); Save-Settings
                        Update-CmpHints
                    }
                } @{ Enc = $e; CacheKey = $st.CacheKey }
            }
        } @{ Candidates = $candidates; CacheKey = $cacheKey }
    }
    function Resolve-Encoder([string]$choice, [string]$codec) {
        switch -Wildcard ($choice) {
            'NVIDIA*'    { return 'nvenc' }
            'AMD*'       { return 'amf' }
            'Intel*'     { return 'qsv' }
            'Processor*' { return 'cpu' }
        }
        foreach ($k in 'nvenc', 'amf', 'qsv') { if ($script:HwEnc["$($codec)_$k"]) { return $k } }
        return 'cpu'
    }

    # Video details (including audio codec for MP4 compatibility) read in background, 2 at a time
    $script:ProbeQueue = New-Object System.Collections.Queue
    $script:ProbeBusy = 0
    function Start-Probes {
        while ($script:ProbeBusy -lt 2 -and $script:ProbeQueue.Count -gt 0) {
            $f = $script:ProbeQueue.Dequeue()
            $script:ProbeBusy++
            Start-Side $Ffprobe @('-v', 'error', '-show_entries', 'stream=codec_type,codec_name,height,avg_frame_rate', '-show_entries', 'format=duration', '-of', 'default=nw=1', $f.Path) {
                param($out, $code, $f)
                $curType = ''
                foreach ($ln in $out) {
                    if ($ln -match '^codec_type=(\w+)') { $curType = $Matches[1]; continue }
                    if ($curType -eq 'video') {
                        if ($ln -match '^height=(\d+)' -and -not $f.Height) { $f.Height = [int]$Matches[1] }
                        elseif ($ln -match '^avg_frame_rate=(\d+)/(\d+)' -and [int]$Matches[2] -gt 0 -and -not $f.Fps) { $f.Fps = [double]$Matches[1] / [double]$Matches[2] }
                    }
                    elseif ($curType -eq 'audio') {
                        if ($ln -match '^codec_name=(\S+)' -and -not $f.AudioCodec) { $f.AudioCodec = $Matches[1] }
                    }
                    if ($ln -match '^duration=([\d.]+)') { $f.Duration = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) }
                }
                $bits = @(); if ($f.Height) { $bits += "$($f.Height)p" }; if ($f.Fps) { $bits += ('{0:0.##} fps' -f $f.Fps) }
                if ($f.Duration) { $bits += (Format-Time $f.Duration) }; if ($f.AudioCodec) { $bits += $f.AudioCodec.ToUpper() }
                $bits += (Format-Bytes $f.Size)
                if ($code -ne 0 -and -not $f.Duration) { $bits = @('Could not read this file', (Format-Bytes $f.Size)) }
                $f.Info = $bits -join '  |  '
                $script:ProbeBusy--
                Start-Probes
                if ($script:ProbeBusy -eq 0) { Update-CmpHints }
            } $f
        }
    }

    function Add-CmpFiles([string[]]$paths) {
        if (-not (Test-Path -LiteralPath $Ffprobe)) { Set-Status 'FFmpeg is missing. Click "Set everything up" first.'; return }
        $list = New-Object System.Collections.Generic.List[string]
        foreach ($p in $paths) {
            if (Test-Path -LiteralPath $p -PathType Container) {
                Get-ChildItem -LiteralPath $p -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $VideoExt -contains $_.Extension.ToLower() } | ForEach-Object { $list.Add($_.FullName) }
            } elseif ($VideoExt -contains [IO.Path]::GetExtension($p).ToLower()) { $list.Add($p) }
        }
        # O(1) duplicate detection with HashSet
        $existing = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($cf in $CmpFiles) { [void]$existing.Add($cf.Path) }
        $added = 0
        foreach ($p in $list) {
            if (-not $existing.Add($p)) { continue }
            $f = New-Object Muninn.CmpFile
            $f.Path = $p; $f.Name = [IO.Path]::GetFileName($p); $f.Size = Get-Size $p
            $f.Info = 'Reading video details...  |  ' + (Format-Bytes $f.Size)
            $CmpFiles.Add($f); $added++
            [void]$script:ProbeQueue.Enqueue($f)
        }
        Start-Probes
        Update-CmpHints
        if ($added) { Set-Status ("$added video" + $(if ($added -gt 1) { 's' } else { '' }) + ' added to compress.') }
        elseif ($list.Count -eq 0) { Set-Status 'No video files found there.' }
    }

    function Add-CmpJobs {
        if ($CmpFiles.Count -eq 0) { Set-Status 'Add a video to compress first.'; return 0 }
        if ($script:ProbeBusy -gt 0 -or $script:ProbeQueue.Count -gt 0) { Set-Status 'Still reading the video details... one moment.'; return 0 }
        $pr = [string]$ui.CPreset.SelectedItem
        $mb = 0.0
        if ($pr -eq 'Target file size' -and -not ([double]::TryParse(($ui.CTarget.Text + '').Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$mb) -and $mb -gt 0)) { Set-Status 'Type the target size in MB, for example 700.'; return 0 }
        if (-not [bool]$ui.CSameFolder.IsChecked -and -not $ui.CmpOutBox.Text.Trim()) { Set-Status 'Choose a folder to save to, or tick "Save next to the original file".'; return 0 }
        if (-not $script:EncChecked -and [string]$ui.CEnc.SelectedItem -like 'Automatic*') { Set-Status 'Still checking your graphics encoders... try again in a few seconds.'; Test-Encoders; return 0 }
        $codec = $(if ([string]$ui.CFmt.SelectedItem -like 'H.265*') { 'hevc' } else { 'h264' })
        $enc = Resolve-Encoder ([string]$ui.CEnc.SelectedItem) $codec
        $maxH = 0; if ([string]$ui.CRes.SelectedItem -match '^(\d+)p') { $maxH = [int]$Matches[1] }
        $maxF = 0.0; if ([string]$ui.CFps.SelectedItem -match '^\d+$') { $maxF = [double]$ui.CFps.SelectedItem }
        $audio = Get-AudioKey ([string]$ui.CAudio.SelectedItem)
        $encName = @{ nvenc = 'NVIDIA'; amf = 'Radeon'; qsv = 'Intel'; cpu = 'Processor' }[$enc]
        $label = ($pr -replace ' \(.*\)$', '') + ' / ' + $(if ($codec -eq 'hevc') { 'H.265' } else { 'H.264' }) + ' / ' + $encName
        if ($pr -eq 'Target file size') { $label = ('{0} MB' -f $mb) + ' / ' + $(if ($codec -eq 'hevc') { 'H.265' } else { 'H.264' }) + ' / ' + $encName }
        if ($maxH) { $label += " / $($maxH)p" }
        $n = 0
        $outSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($j in $Jobs) { if ($j.OutputFile -and $j.Status -in @('Queued', 'Compressing')) { [void]$outSet.Add($j.OutputFile) } }
        foreach ($f in @($CmpFiles)) {
            $dir = [IO.Path]::GetDirectoryName($f.Path); if (-not [bool]$ui.CSameFolder.IsChecked) { $dir = $ui.CmpOutBox.Text.Trim() }
            $out = Get-CompressedName $f.Path $dir
            if ($outSet.Contains($out)) { $out = $out -replace '\.mp4$', (' ' + [guid]::NewGuid().ToString('N').Substring(0, 4) + '.mp4') }
            [void]$outSet.Add($out)
            $effAudio = Resolve-CompressAudio $audio $f.AudioCodec '.mp4'
            if ($audio -eq 'copy' -and $effAudio -ne 'copy') {
                Log ("Note: '$($f.Name)' uses $($f.AudioCodec) audio, which MP4 can't hold. Converting the sound to AAC 160 kbps.")
            }
            $job = New-Object Muninn.Job
            $job.Kind = 'compress'; $job.Url = $f.Path; $job.SourceFile = $f.Path; $job.SourceSize = $f.Size; $job.Duration = $f.Duration
            $job.OutDir = $dir; $job.OutputFile = $out; $job.Title = $f.Name; $job.Quality = $label
            $job.Args = Build-CompressArgs -InFile $f.Path -OutFile $out -Preset $pr -TargetMB $mb -Duration $f.Duration -SrcHeight $f.Height -SrcFps $f.Fps `
                -MaxHeight $maxH -MaxFps $maxF -Codec $codec -Encoder $enc -Audio $audio -KeepMeta ([bool]$ui.CKeepMeta.IsChecked) -SrcAudioCodec $f.AudioCodec
            $Jobs.Add($job); $n++
        }
        $CmpFiles.Clear(); Update-CmpHints
        Save-Settings
        Save-Queue
        Set-Status ("$n added to the queue.")
        return $n
    }

    function Show-Tab([string]$name) {
        $isCmp = $name -eq 'compress'
        $switching = $script:Tab -ne $name
        $show = $(if ($isCmp) { $ui.CmpPane } else { $ui.DlPane }); $hide = $(if ($isCmp) { $ui.DlPane } else { $ui.CmpPane })
        $hide.Visibility = 'Collapsed'; $show.Visibility = 'Visible'
        $fg = [System.Windows.Controls.Control]::ForegroundProperty
        $ui.TabDl.SetResourceReference($fg, $(if ($isCmp) { 'SubText' } else { 'Text' }))
        $ui.TabCmp.SetResourceReference($fg, $(if ($isCmp) { 'Text' } else { 'SubText' }))
        $x = $(if ($isCmp) { [double]$ui.TabDl.Width } else { 0.0 })
        if ($switching) {
            Anim $ui.TabThumb.RenderTransform $PX $x 260
            Anim $show $POpacity 1 200 0
            Anim $show.RenderTransform $PY 0 260 8
        }
        else { $ui.TabThumb.RenderTransform.BeginAnimation($PX, $null); $ui.TabThumb.RenderTransform.X = $x }
        $script:Tab = $name
        if (-not $script:Runner -and -not $script:ConvProbing -and ($IdleTitles -contains $ui.NowTitle.Text)) {
            $ui.NowTitle.Text = (Get-IdleTitle); $ui.NowStats.Text = (Get-IdleStats)
        }
        if ($isCmp) { Test-Encoders; Update-CmpHints }
    }
    $ui.TabDl.Add_Click({ Show-Tab 'download' })
    $ui.TabCmp.Add_Click({ Show-Tab 'compress' })

    $ui.AddFilesBtn.Add_Click({
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = 'Choose videos to compress'; $dlg.Multiselect = $true
        $dlg.Filter = 'Videos|' + (($VideoExt | ForEach-Object { '*' + $_ }) -join ';') + '|All files|*.*'
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Add-CmpFiles $dlg.FileNames }
    })
    $ui.RemoveFileBtn.Add_Click({ $sel = $ui.CmpList.SelectedItem; if ($sel) { [void]$CmpFiles.Remove($sel); Update-CmpHints } })
    $ui.ClearFilesBtn.Add_Click({ $CmpFiles.Clear(); Update-CmpHints })
    $dragOver = { param($sender, $e) if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { $e.Effects = 'Copy' } else { $e.Effects = 'None' }; $e.Handled = $true }
    $drop = { param($sender, $e) if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { Add-CmpFiles ([string[]]$e.Data.GetData([System.Windows.DataFormats]::FileDrop)) }; $e.Handled = $true }
    foreach ($el in @($ui.DropZone, $ui.CmpList)) { $el.Add_DragOver($dragOver); $el.Add_Drop($drop) }
    $ui.CmpBrowse.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Choose where to save compressed videos'
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $ui.CmpOutBox.Text = $dlg.SelectedPath; Save-Settings }
    })
    foreach ($c in 'CPreset', 'CFmt', 'CEnc', 'CRes', 'CFps', 'CAudio') { $ui[$c].Add_SelectionChanged({ Update-CmpHints }) }
    $ui.CTarget.Add_TextChanged({ Update-CmpHints })
    $ui.CSameFolder.Add_Click({ Update-CmpHints })
    $ui.CmpQueueBtn.Add_Click({ [void](Add-CmpJobs) })
    $ui.CmpNowBtn.Add_Click({ if ((Add-CmpJobs) -gt 0) { $script:QueueRunning = $true; Start-NextJob } })
    Show-Tab 'download'
    Update-CmpHints
    $ui.NowStats.Text = (Get-IdleStats)

    $ui.PasteBtn.Add_Click({ try { $t = [Windows.Clipboard]::GetText(); if ($t) { $ui.UrlBox.Text = $t.Trim() } } catch { } })
    $ui.ClearUrlBtn.Add_Click({ $ui.UrlBox.Text = ''; $ui.InfoPanel.Visibility = 'Collapsed' })

    $ui.InfoBtn.Add_Click({
        $urls = Get-Urls
        if ($urls.Count -eq 0) { Set-Status 'Paste a video link first.'; return }
        if (-not (Test-Path -LiteralPath $YtDlp)) { Set-Status 'yt-dlp is missing. Click "Set everything up" first.'; return }
        if ($script:Runner -or $script:ConvProbing) { Set-Status 'Busy - wait for the current task, or add the link to the queue.'; return }
        $script:Info = @{}; $script:InfoUrl = $urls[0]
        $pr = @('title=%(title)s', 'channel=%(channel,uploader|Unknown channel)s', 'duration=%(duration_string|NA)s', 'dursec=%(duration|NA)s',
                'height=%(height|NA)s', 'live=%(live_status|NA)s', 'thumb=%(thumbnail|)s', 'extractor=%(extractor_key)s', 'id=%(id)s')
        $argList = New-Object System.Collections.Generic.List[string]
        $argList.AddRange([string[]]@('--skip-download', '--no-playlist', '--color', 'never', '--encoding', 'utf-8'))
        foreach ($p in $pr) { $argList.Add('--print'); $argList.Add('SSINFO' + $p) }
        $c = [string]$ui.CookieBox.SelectedItem; if ($c -and $c -ne 'None') { $argList.Add('--cookies-from-browser'); $argList.Add($c.ToLower()) }
        $argList.Add($script:InfoUrl)
        $ui.NowTitle.Text = 'Reading video info...'; $ui.Bar.IsIndeterminate = $true; $ui.NowStats.Text = $script:InfoUrl
        Set-Status 'Reading video info...'
        [void](Start-Task 'info' $YtDlp $argList.ToArray())
    })

    $ui.AddSecBtn.Add_Click({
        try {
            $st = Parse-Time $ui.StartBox.Text; if ($null -eq $st) { $st = 0.0 }
            $en = Parse-Time $ui.EndBox.Text
            if ($null -ne $en -and $en -le $st) { throw 'End must be after start.' }
            [void]$script:SectionData.Add([pscustomobject]@{ Start = [double]$st; End = $en })
            $endTxt = 'end of video'; if ($null -ne $en) { $endTxt = Format-Time $en }
            $lenTxt = ''; if ($null -ne $en) { $lenTxt = '   (' + (Format-Time ($en - $st)) + ' long)' }
            $num = $SectionView.Count + 1
            $SectionView.Add(('Clip {0}:   {1}  to  {2}{3}' -f $num, (Format-Time $st), $endTxt, $lenTxt))
            $ui.StartBox.Text = ''; $ui.EndBox.Text = ''; $ui.StartBox.Focus() | Out-Null
            Set-Status 'Clip added. Every link you queue now will download only these clips.'
        } catch { Set-Status $_.Exception.Message }
    })
    $ui.RemoveSecBtn.Add_Click({
        $i = $ui.SectionList.SelectedIndex
        if ($i -ge 0) {
            $script:SectionData.RemoveAt($i)
            $old = @($SectionView); $SectionView.Clear()
            for ($k = 0; $k -lt $old.Count; $k++) { if ($k -ne $i) { $SectionView.Add(($old[$k] -replace '^Clip \d+:', ('Clip ' + ($SectionView.Count + 1) + ':'))) } }
        }
    })
    $ui.ClearSecBtn.Add_Click({ $script:SectionData.Clear(); $SectionView.Clear() })

    $ui.BrowseBtn.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Choose where to save downloads'
        if (Test-Path -LiteralPath $ui.OutDirBox.Text) { $dlg.SelectedPath = $ui.OutDirBox.Text }
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $ui.OutDirBox.Text = $dlg.SelectedPath; Save-Settings }
    })
    $ui.OpenDirBtn.Add_Click({
        $d = $ui.OutDirBox.Text
        try { New-Item -ItemType Directory -Force -Path $d | Out-Null; Start-Process explorer.exe -ArgumentList ('"' + $d + '"') } catch { Set-Status 'Folder not found.' }
    })

    $ui.QueueBtn.Add_Click({ [void](Add-Jobs) })
    $ui.DownloadBtn.Add_Click({ if ((Add-Jobs) -gt 0) { $script:QueueRunning = $true; Start-NextJob } })
    $ui.StartQBtn.Add_Click({ $script:QueueRunning = $true; if (-not $script:Runner -and -not $script:ConvProbing) { Start-NextJob }; if (-not $script:QueueRunning) { Set-Status 'Nothing waiting in the queue.' } })

    $ui.CancelBtn.Add_Click({
        Stop-ResumeTimers
        $stoppedWaiting = $false
        foreach ($w in $Jobs) {
            if ($w.Status -eq 'Waiting') { $w.Status = 'Stopped'; $w.Progress = 'Stopped by you'; $stoppedWaiting = $true }
        }
        $script:Cancelled = $true; $script:QueueRunning = $false
        if ($script:Runner) {
            $script:Runner.Kill()
            Set-Status 'Stopping...'
        }
        elseif ($script:ConvProbing) {
            Set-Status 'Stopping...'
        }
        elseif ($stoppedWaiting) {
            Set-Busy $false
            $ui.NowTitle.Text = (Get-IdleTitle)
            $ui.NowStats.Text = 'Stopped. Unfinished downloads resume where they left off.'
            Set-Status 'Stopped. Click Retry on the job to resume.'
            Save-Queue
        }
    })
    $ui.RetryBtn.Add_Click({
        $j = $ui.QueueList.SelectedItem
        if ($j -and $j.Status -in @('Failed', 'Stopped', 'Done', 'Waiting')) {
            $j.Retries = 0; $j.Status = 'Queued'; $j.Progress = 'Will resume'
            Save-Queue
            Set-Status 'Queued again. It continues from where it stopped. Click Start queue.'
        }
    })
    $ui.RemoveJobBtn.Add_Click({
        $j = $ui.QueueList.SelectedItem
        if ($j -and $j -ne $script:CurrentJob) { [void]$Jobs.Remove($j); Save-Queue }
    })
    $ui.ClearDoneBtn.Add_Click({
        foreach ($j in @($Jobs)) { if ($j.Status -in @('Done', 'Failed', 'Stopped')) { [void]$Jobs.Remove($j) } }
        Save-Queue
    })
    $showFile = {
        $j = $ui.QueueList.SelectedItem
        if (-not $j) { return }
        if ($j.OutputFile -and (Test-Path -LiteralPath $j.OutputFile)) { Start-Process explorer.exe -ArgumentList ('/select,"' + $j.OutputFile + '"') }
        elseif (Test-Path -LiteralPath $j.OutDir) { Start-Process explorer.exe -ArgumentList ('"' + $j.OutDir + '"') }
    }
    $ui.ShowFileBtn.Add_Click($showFile)
    $ui.QueueList.Add_MouseDoubleClick($showFile)

    $ui.CopyLogBtn.Add_Click({ try { Flush-Log; [Windows.Clipboard]::SetText($ui.LogBox.Text); Set-Status 'Log copied.' } catch { } })
    $ui.ClearLogBtn.Add_Click({ [void]$script:LogBuf.Clear(); $ui.LogBox.Clear(); $script:LogLen = 0 })

    $installMissing = {
        Start-Setup (-not (Test-Path -LiteralPath $YtDlp)) (-not ((Test-Path -LiteralPath $Ffmpeg) -and (Test-Path -LiteralPath $Ffprobe))) (-not (Test-Path -LiteralPath $Deno))
    }
    $ui.InstallBtn.Add_Click($installMissing)
    $ui.BannerBtn.Add_Click($installMissing)
    $ui.UpdateBtn.Add_Click({ Start-Setup $true $true $true $true })

    function New-AppShortcut {
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Muninn.lnk'))
        if (Test-Path -LiteralPath $LauncherExe) { $lnk.TargetPath = $LauncherExe; $lnk.Arguments = ''; $lnk.WindowStyle = 1 }
        else {
            $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "' + $PSCommandPath + '"'
            $lnk.WindowStyle = 7
        }
        $lnk.WorkingDirectory = $AppDir
        if (Test-Path -LiteralPath $IconPath) { $lnk.IconLocation = $IconPath + ',0' } else { $lnk.IconLocation = 'shell32.dll,115' }
        $lnk.Description = 'Muninn - Fetch anything. Shrink everything.'
        $lnk.Save()
    }
    $ui.ShortcutBtn.Add_Click({
        try { New-AppShortcut; Set-Status 'Shortcut added to your desktop.' }
        catch { Set-Status ('Could not create shortcut: ' + $_.Exception.Message) }
    })

    # Non-blocking background yt-dlp update check (at most once every 24 hours)
    function Maybe-AutoUpdateYtDlp {
        if (-not (Test-Path -LiteralPath $YtDlp) -or -not [bool]$ui.AutoUpdBox.IsChecked) { return }
        $due = $true
        if ($S.LastYtUpdateCheck) {
            try {
                $last = [DateTime]::Parse([string]$S.LastYtUpdateCheck, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
                if (([DateTime]::UtcNow - $last).TotalHours -lt 24) { $due = $false }
            } catch { $due = $true }
        }
        if (-not $due) { return }
        Log 'Checking for yt-dlp updates in the background...'
        Start-Side $YtDlp @('-U') {
            param($out, $code)
            $S.LastYtUpdateCheck = [DateTime]::UtcNow.ToString('o')
            Save-Settings
            foreach ($ln in $out) {
                if ($ln -match '(?:stable|nightly|master)@(\d{4}\.\d{2}\.\d{2}(?:\.\d+)?)') { $script:YtVersion = $Matches[1] }
                if ($ln -match 'Updating to|is up to date|Updated yt-dlp') { Log $ln }
            }
            if ($code -eq 0) {
                [void](Refresh-Tools (-not $script:YtVersion))
                if (-not $script:Runner) { Set-Status 'Ready. (yt-dlp is up to date)' }
            }
        }
    }

    # ---- timer: reads tool output without freezing the window
    function Dispatch-Line([string]$line) {
        switch ($script:TaskKind) {
            'download' { Handle-DownloadLine $line }
            'convert'  { Handle-ConvertLine $line }
            'setup'    { Handle-SetupLine $line }
            'compress' { Handle-CompressLine $line }
            'info' {
                if ($line -match '^SSINFO(\w+)=(.*)$') { $script:Info[$Matches[1]] = $Matches[2] }
                elseif ($line.Trim()) { Log $line }
            }
            default { if ($line.Trim()) { Log $line } }
        }
    }

    $script:LoaderOn = $false
    $RavenSb = $win.Resources['RavenPulse']
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(100)
    $timer.Add_Tick({
        try {
            Flush-Log
            Poll-Side
            if ($script:Post) { Poll-PostWatch }
            $ind = [bool]$ui.Bar.IsIndeterminate
            if ($ind -ne $script:LoaderOn) {
                $script:LoaderOn = $ind
                if ($ind) { $ui.PctText.Visibility = 'Hidden'; $ui.RavenLoader.Visibility = 'Visible'; $RavenSb.Begin($win, $true) }
                else { $RavenSb.Stop($win); $ui.RavenLoader.Visibility = 'Collapsed'; $ui.PctText.Visibility = 'Visible' }
            }
            if (-not $ind) { $pt = ('{0:0}%' -f $ui.Bar.Value); if ($ui.PctText.Text -ne $pt) { $ui.PctText.Text = $pt } }
            $r = $script:Runner
            if (-not $r) { return }
            $line = $null; $n = 0; $lastStat = $null
            while ($n -lt 400 -and $r.Lines.TryDequeue([ref]$line)) {
                $n++
                if ($line.StartsWith('PROG|') -or $line.StartsWith('DL|') -or ($line -match '^\s*(frame|size)=' -and $line -match 'time=')) { $lastStat = $line; continue }
                if ($lastStat) { $held = $lastStat; $lastStat = $null; Dispatch-Line $held }
                Dispatch-Line $line
            }
            if ($lastStat) { Dispatch-Line $lastStat }
            if ($r.Done -and $r.Lines.IsEmpty) {
                $script:Runner = $null
                Finish-Task $r.ExitCode
            }
            Flush-Log
        }
        catch { Log ('Internal error: ' + $_.Exception.Message) }
    })
    $timer.Start()

    $script:Started = $false
    $win.Add_ContentRendered({
        if ($script:Started) { return }
        $script:Started = $true
        Set-Status 'Checking tools...'
        $ok = Refresh-Tools $true
        Load-Queue
        if (-not $ok) { Set-Status 'Some tools are missing. Click "Set everything up".' }
        else { Set-Status 'Ready.' }
        $ui.UrlBox.Focus() | Out-Null
        # Housekeeping waits until the intro animation finishes
        $later = New-Object System.Windows.Threading.DispatcherTimer
        $later.Interval = [TimeSpan]::FromMilliseconds(1400)
        $later.Add_Tick({
            param($sender, $e)
            $sender.Stop()
            Refresh-SiteList $false
            Maybe-AutoUpdateYtDlp
        })
        $later.Start()
    })

    # Re-check tools whenever the window is brought back to the front
    $script:ToolState = ''
    $win.Add_Activated({
        if (-not $script:Started -or $script:Runner) { return }
        $state = '' + (Test-Path -LiteralPath $YtDlp) + (Test-Path -LiteralPath $Ffmpeg) + (Test-Path -LiteralPath $Ffprobe) + (Test-Path -LiteralPath $Deno)
        if ($script:ToolState -and $state -ne $script:ToolState) {
            if (-not (Refresh-Tools)) { Set-Status 'Some tools are missing. Click "Set everything up" to download them again.' }
            else { Set-Status 'All tools are ready.' }
        }
        $script:ToolState = $state
    })

    $win.Add_Closing({
        param($sender, $e)
        if ($script:Runner -or $script:ConvProbing) {
            $res = [System.Windows.MessageBox]::Show('Something is still running. Stop it and close?', 'Muninn', 'YesNo', 'Question')
            if ($res -ne 'Yes') { $e.Cancel = $true; return }
            $script:Cancelled = $true
            if ($script:Runner) { $script:Runner.Kill() }
        }
        Stop-ResumeTimers
        Stop-AllSide
        Save-Settings
        Save-Queue
        $timer.Stop()
    })

    [void]$win.ShowDialog()
}
catch {
    $msg = $_.Exception.Message + "`r`n`r`n" + $_.ScriptStackTrace
    try { $msg | Set-Content -Path $CrashLog -Encoding UTF8 } catch { }
    try { [System.Windows.MessageBox]::Show("Muninn could not start:`r`n`r`n" + $msg, 'Muninn') | Out-Null } catch { }
}
