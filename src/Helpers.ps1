# Pure, testable helper functions for Muninn (no UI dependencies).
# Loaded by Muninn.ps1 and by tests/smoke_test.ps1.

function Parse-Time([string]$t) {
    $t = ($t + '').Trim()
    if ($t -eq '') { return $null }
    if ($t -notmatch '^\d+(:\d{1,2}){0,2}(\.\d+)?$') { throw "'$t' is not a valid time. Use h:mm:ss, mm:ss or seconds." }
    $sec = 0.0
    foreach ($p in $t.Split(':')) { $sec = $sec * 60 + [double]::Parse($p, [Globalization.CultureInfo]::InvariantCulture) }
    return $sec
}

function Format-Time([double]$s) {
    $ts = [TimeSpan]::FromSeconds([math]::Round($s))
    return ('{0}:{1:00}:{2:00}' -f [int][math]::Floor($ts.TotalHours), $ts.Minutes, $ts.Seconds)
}

function Format-Sec([double]$s) { return $s.ToString('0.###', [Globalization.CultureInfo]::InvariantCulture) }

function Format-Bytes([double]$b) {
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N0} MB' -f ($b / 1MB)) }
    return ('{0:N0} KB' -f ($b / 1KB))
}

function Build-Args {
    param(
        [string]$Url, [string]$Quality, [string]$Container, [bool]$PreferH264,
        [object[]]$Sections, [bool]$Exact, [bool]$EmbedThumb, [bool]$EmbedMeta, [bool]$Subs,
        [bool]$LiveFromStart, [bool]$Playlist, [string]$Cookies, [string]$Rate,
        [string]$OutDir, [string]$Template, [string]$BinDir,
        [int]$AudioKbps = 0, [string]$ListFile = '', [string]$SubLangs = 'en.*,ml.*'
    )
    $a = New-Object System.Collections.Generic.List[string]
    $a.AddRange([string[]]@(
        '--newline', '--color', 'never', '--encoding', 'utf-8', '--no-mtime',
        '--continue', '--retries', '30', '--fragment-retries', '30', '--socket-timeout', '30',
        '--retry-sleep', 'http:exp=1:30', '--retry-sleep', 'fragment:exp=1:30', '--concurrent-fragments', '4',
        '--ffmpeg-location', $BinDir,
        '--progress-template',
        'download:PROG|%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s|%(progress._total_bytes_str)s|%(progress._total_bytes_estimate_str)s|%(progress._downloaded_bytes_str)s'
    ))

    if ($Quality -like 'Audio only*') {
        $fmt = 'm4a'; if ($Quality -like '*MP3*') { $fmt = 'mp3' }
        $aq = '0'; if ($AudioKbps -gt 0) { $aq = [string]$AudioKbps + 'K' }
        $a.AddRange([string[]]@('-f', 'ba/b', '-x', '--audio-format', $fmt, '--audio-quality', $aq))
        if ($Template -like '*.%(ext)s') { $Template = $Template.Substring(0, $Template.Length - 8) + ' (audio).%(ext)s' }
    }
    else {
        if ($Quality -match '^(\d+)p') { $h = $Matches[1]; $f = "bv*[height<=?$h]+ba/b[height<=?$h]" } else { $f = 'bv*+ba/b' }
        $a.AddRange([string[]]@('-f', $f, '--merge-output-format', $Container.ToLower()))
        if ($PreferH264) { $a.AddRange([string[]]@('-S', 'vcodec:h264,res,acodec:m4a')) }
    }

    if ($Sections -and $Sections.Count -gt 0) {
        foreach ($s in $Sections) {
            $end = 'inf'; if ($null -ne $s.End) { $end = Format-Sec $s.End }
            $a.Add('--download-sections'); $a.Add('*' + (Format-Sec $s.Start) + '-' + $end)
        }
        if ($Exact) { $a.Add('--force-keyframes-at-cuts') }
        if ($Template -like '*.%(ext)s') {
            $Template = $Template.Substring(0, $Template.Length - 8) + ' - clip %(section_start>%H-%M-%S)s to %(section_end>%H-%M-%S|end)s.%(ext)s'
        }
    }

    $langs = ($SubLangs + '').Trim()
    if (-not $langs) { $langs = 'en.*,ml.*' }

    if ($EmbedThumb) { $a.Add('--embed-thumbnail') }
    if ($EmbedMeta)  { $a.Add('--embed-metadata'); $a.Add('--embed-chapters') }
    if ($Subs)       { $a.AddRange([string[]]@('--write-subs', '--write-auto-subs', '--sub-langs', $langs, '--embed-subs')) }
    if ($LiveFromStart) { $a.Add('--live-from-start') }
    if ($Playlist) { $a.Add('--yes-playlist') } else { $a.Add('--no-playlist') }
    if ($Cookies -and $Cookies -ne 'None') { $a.Add('--cookies-from-browser'); $a.Add($Cookies.ToLower()) }
    if ($Rate) { $a.Add('-r'); $a.Add($Rate) }
    if ($ListFile) { $a.AddRange([string[]]@('--print-to-file', 'after_move:%(filepath)s', $ListFile)) }
    $a.AddRange([string[]]@('-P', $OutDir, '-o', $Template, $Url))
    return , $a.ToArray()
}

function Get-Kbps([string]$label) {
    if ($label -match '^([\d.]+) Mbps') { return [int]([double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) * 1000) }
    if ($label -match '^(\d+) kbps') { return [int]$Matches[1] }
    return 0
}

function Build-ConvertArgs([string]$InFile, [string]$OutFile, [int]$VideoKbps, [int]$AudioKbps) {
    $a = New-Object System.Collections.Generic.List[string]
    $a.AddRange([string[]]@('-hide_banner', '-nostdin', '-y', '-i', $InFile, '-map', '0', '-c', 'copy'))
    if ($VideoKbps -gt 0) {
        $a.AddRange([string[]]@('-c:v:0', 'libx264', '-preset', 'veryfast', '-b:v:0', "$($VideoKbps)k",
            '-maxrate:v:0', "$([int]($VideoKbps * 1.5))k", '-bufsize:v:0', "$($VideoKbps * 2)k", '-pix_fmt:v:0', 'yuv420p'))
    }
    if ($AudioKbps -gt 0) { $a.AddRange([string[]]@('-c:a', 'aac', '-b:a', "$($AudioKbps)k")) }
    if ($OutFile -match '\.(mp4|m4a|mov)$') { $a.AddRange([string[]]@('-movflags', '+faststart')) }
    $a.Add($OutFile)
    return , $a.ToArray()
}

function Get-SafeName([string]$name) {
    $n = ($name -replace '[\\/:*?"<>|\x00-\x1f]', '_').Trim().TrimEnd('.').Trim()
    if ($n.Length -gt 80) { $n = $n.Substring(0, 80).Trim() }
    return $n
}

function Expand-PlaylistTemplate([string]$Template, [int]$Index, [int]$Count, [string]$PlaylistTitle) {
    $safeTitle = ($PlaylistTitle + '').Replace('%', '%%')
    $hasField = $Template -match '%\((playlist_index|playlist_autonumber|title|fulltitle|id)'
    $t = [regex]::Replace($Template, '%\((?:playlist_index|playlist_autonumber)\)(\d*)d', [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        $w = 0; if ($m.Groups[1].Value) { $w = [int]$m.Groups[1].Value }
        if ($w -gt 0) { return $Index.ToString('D' + $w) } else { return [string]$Index }
    })
    $t = [regex]::Replace($t, '%\((?:playlist_index|playlist_autonumber)\)s', [string]$Index)
    $t = [regex]::Replace($t, '%\((?:playlist_count|n_entries)\)\w', [string]$Count)
    $t = [regex]::Replace($t, '%\((?:playlist_title|playlist)\)s', $safeTitle.Replace('$', '$$'))
    if (-not $hasField) {
        $num = ' - ' + $Index.ToString('D3')
        if ($t -like '*.%(ext)s') { $t = $t.Substring(0, $t.Length - 8) + $num + '.%(ext)s' } else { $t += $num }
    }
    return $t
}

function Parse-PlaylistLines([string[]]$Lines) {
    $items = New-Object System.Collections.Generic.List[object]
    $skipped = 0
    foreach ($l in $Lines) {
        if (-not $l -or -not $l.StartsWith('PL|')) { continue }
        $p = $l.Split([char[]]'|', 6)
        if ($p.Count -lt 6) { continue }
        $url = $p[4].Trim(); $title = $p[5].Trim()
        if (-not $url -or $url -eq 'NA') { $skipped++; continue }
        if ($title -match '^\[(Private|Deleted|Unavailable) video\]$') { $skipped++; continue }
        $idx = 0; [void][int]::TryParse($p[1], [ref]$idx)
        $cnt = 0; [void][int]::TryParse($p[2], [ref]$cnt)
        $plt = $p[3].Trim(); if ($plt -eq 'NA') { $plt = '' }
        if ($title -eq 'NA') { $title = '' }
        $items.Add([pscustomobject]@{ Index = $idx; Count = $cnt; PlaylistTitle = $plt; Url = $url; Title = $title })
    }
    return [pscustomobject]@{ Items = $items.ToArray(); Skipped = $skipped }
}

# Safely replace DestOriginal with SourceTmp using a backup swap so originals are never lost on move failure.
function Safe-ReplaceFile([string]$SourceTmp, [string]$DestOriginal) {
    $bak = $DestOriginal + '.muninn.bak'
    if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue }
    $movedOrig = $false
    try {
        if (Test-Path -LiteralPath $DestOriginal) {
            Move-Item -LiteralPath $DestOriginal -Destination $bak -Force
            $movedOrig = $true
        }
        Move-Item -LiteralPath $SourceTmp -Destination $DestOriginal -Force
        if ($movedOrig -and (Test-Path -LiteralPath $bak)) {
            Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
        }
    }
    catch {
        if ($movedOrig -and (Test-Path -LiteralPath $bak) -and -not (Test-Path -LiteralPath $DestOriginal)) {
            Move-Item -LiteralPath $bak -Destination $DestOriginal -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

# Compression presets, from HandBrake's official General presets (x264 RF and speed, AAC stereo)
$CmpPresets = [ordered]@{
    'Super HQ (near lossless)'      = @{ RF = 18; X = 'slow';     Nv = 'p6'; Amf = 'quality';  Hint = 'HandBrake Super HQ: RF 18. Very high quality, larger files, slowest.' }
    'HQ (high quality)'             = @{ RF = 20; X = 'medium';   Nv = 'p5'; Amf = 'quality';  Hint = 'HandBrake HQ: RF 20. High quality, moderately smaller files.' }
    'Fast (recommended)'            = @{ RF = 22; X = 'fast';     Nv = 'p4'; Amf = 'balanced'; Hint = 'HandBrake Fast, its default: RF 22. Looks the same to the eye, much smaller.' }
    'Very fast (smaller, quickest)' = @{ RF = 24; X = 'veryfast'; Nv = 'p2'; Amf = 'speed';    Hint = 'HandBrake Very Fast: RF 24. Small files, slight softening on busy scenes.' }
    'Target file size'              = @{ RF = 22; X = 'fast';     Nv = 'p4'; Amf = 'balanced'; Hint = 'Pick an exact size per video. Muninn works out the bitrate for you.' }
}

function Get-AudioKey([string]$AudioLabel) {
    switch -Wildcard ($AudioLabel) {
        'AAC 160*' { return 'aac160' }
        'AAC 128*' { return 'aac128' }
        'AAC 96*'  { return 'aac96' }
        'Keep*'    { return 'copy' }
        default    { return 'none' }
    }
}

function Get-AudioBps([string]$AudioKey) {
    switch ($AudioKey) {
        'aac160' { return 160000 }
        'aac128' { return 128000 }
        'aac96'  { return 96000 }
        'copy'   { return 192000 }
        default  { return 0 }
    }
}

function Test-Mp4CompatibleAudio([string]$CodecName) {
    if (-not $CodecName) { return $true }
    $c = $CodecName.Trim().ToLowerInvariant()
    if ($c -match '^(pcm_|adpcm_|wmav|opus$|vorbis$|flac$|dts$|truehd$|speex$|amr_)') { return $false }
    return $true
}

# Ensures "Keep original sound" never crashes FFmpeg when muxing incompatible audio into .mp4.
function Resolve-CompressAudio([string]$AudioKey, [string]$SrcAudioCodec = '', [string]$OutExt = '.mp4') {
    if ($AudioKey -eq 'copy' -and $OutExt.ToLowerInvariant() -eq '.mp4' -and -not (Test-Mp4CompatibleAudio $SrcAudioCodec)) {
        return 'aac160'
    }
    return $AudioKey
}

function Build-CompressArgs {
    param(
        [string]$InFile, [string]$OutFile, [string]$Preset, [double]$TargetMB = 0, [double]$Duration = 0,
        [int]$SrcHeight = 0, [double]$SrcFps = 0, [int]$MaxHeight = 0, [double]$MaxFps = 0,
        [string]$Codec = 'h264', [string]$Encoder = 'cpu', [string]$Audio = 'aac160', [bool]$KeepMeta = $true,
        [string]$SrcAudioCodec = ''
    )
    $p = $CmpPresets[$Preset]; if (-not $p) { $p = $CmpPresets['Fast (recommended)'] }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $outExt = [IO.Path]::GetExtension($OutFile)
    if (-not $outExt) { $outExt = '.mp4' }
    $Audio = Resolve-CompressAudio $Audio $SrcAudioCodec $outExt

    $a = New-Object System.Collections.Generic.List[string]
    $a.AddRange([string[]]@('-hide_banner', '-nostdin', '-y', '-i', $InFile, '-map', '0:v:0'))
    if ($Audio -ne 'none') { $a.AddRange([string[]]@('-map', '0:a:0?')) }
    if ($KeepMeta) { $a.AddRange([string[]]@('-map_metadata', '0', '-map_chapters', '0')) } else { $a.AddRange([string[]]@('-map_metadata', '-1', '-map_chapters', '-1')) }
    $vf = New-Object System.Collections.Generic.List[string]
    if ($MaxHeight -gt 0 -and $SrcHeight -gt $MaxHeight) { $vf.Add("scale=-2:$($MaxHeight):flags=lanczos") }
    if ($MaxFps -gt 0 -and $SrcFps -gt ($MaxFps + 0.5)) { $vf.Add('fps=' + $MaxFps.ToString($inv)) }
    $vf.Add('format=yuv420p')
    $a.AddRange([string[]]@('-vf', ($vf -join ',')))

    $abps = Get-AudioBps $Audio
    $vbps = 0
    if ($Preset -eq 'Target file size' -and $TargetMB -gt 0 -and $Duration -gt 0) {
        $vbps = [int](($TargetMB * 8 * 1024 * 1024 * 0.97) / $Duration - $abps)
        if ($vbps -lt 100000) { $vbps = 100000 }
    }
    $rf = $p.RF
    $enc = switch ($Encoder) { 'nvenc' { "$($Codec)_nvenc" } 'amf' { "$($Codec)_amf" } 'qsv' { "$($Codec)_qsv" } default { if ($Codec -eq 'hevc') { 'libx265' } else { 'libx264' } } }
    $a.AddRange([string[]]@('-c:v', $enc))
    switch ($Encoder) {
        'nvenc' {
            $a.AddRange([string[]]@('-preset', $p.Nv, '-tune', 'hq', '-spatial-aq', '1'))
            if ($vbps -gt 0) { $a.AddRange([string[]]@('-rc', 'vbr', '-b:v', "$vbps", '-maxrate', "$([int]($vbps * 1.5))", '-bufsize', "$($vbps * 2)")) }
            else { $a.AddRange([string[]]@('-rc', 'vbr', '-cq', "$($rf + 1)", '-b:v', '0')) }
        }
        'amf' {
            $a.AddRange([string[]]@('-quality', $p.Amf))
            if ($vbps -gt 0) { $a.AddRange([string[]]@('-rc', 'vbr_peak', '-b:v', "$vbps", '-maxrate', "$([int]($vbps * 1.5))")) }
            else { $a.AddRange([string[]]@('-rc', 'cqp', '-qp_i', "$rf", '-qp_p', "$($rf + 2)")) }
        }
        'qsv' {
            $a.AddRange([string[]]@('-preset', $(if ($p.X -eq 'slow') { 'slow' } elseif ($p.X -eq 'veryfast') { 'veryfast' } else { 'medium' })))
            if ($vbps -gt 0) { $a.AddRange([string[]]@('-b:v', "$vbps", '-maxrate', "$([int]($vbps * 1.5))")) }
            else { $a.AddRange([string[]]@('-global_quality', "$rf")) }
        }
        default {
            $a.AddRange([string[]]@('-preset', $p.X))
            if ($vbps -gt 0) { $a.AddRange([string[]]@('-b:v', "$vbps", '-maxrate', "$([int]($vbps * 1.5))", '-bufsize', "$($vbps * 2)")) }
            else { $a.AddRange([string[]]@('-crf', "$rf")) }
        }
    }
    if ($Codec -eq 'hevc') { $a.AddRange([string[]]@('-tag:v', 'hvc1')) }
    if ($enc -eq 'libx265') { $a.AddRange([string[]]@('-x265-params', 'log-level=error')) }
    switch ($Audio) {
        'none' { $a.Add('-an') }
        'copy' { $a.AddRange([string[]]@('-c:a', 'copy')) }
        default { $a.AddRange([string[]]@('-c:a', 'aac', '-b:a', "$abps", '-ac', '2')) }
    }
    $a.AddRange([string[]]@('-movflags', '+faststart', $OutFile))
    return , $a.ToArray()
}

function Get-CompressedName([string]$InFile, [string]$OutDir) {
    $base = [IO.Path]::GetFileNameWithoutExtension($InFile) + ' (compressed)'
    $out = Join-Path $OutDir ($base + '.mp4'); $n = 2
    while (Test-Path -LiteralPath $out) { $out = Join-Path $OutDir ("$base $n.mp4"); $n++ }
    return $out
}
