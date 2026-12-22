$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$bin = '__BIN__'
$doYt = __YT__; $doDeno = __DENO__; $doFf = __FF__; $check = __CHECK__
$updated = @(); $current = @(); $failedCheck = @()

function Get-LatestTag($assetUrl) {
    $req = [Net.HttpWebRequest]::Create($assetUrl)
    $req.Method = 'HEAD'; $req.AllowAutoRedirect = $false; $req.UserAgent = 'Muninn'
    $resp = $req.GetResponse()
    try { $loc = $resp.Headers['Location'] } finally { $resp.Close() }
    if (-not $loc -or $loc -notmatch '/releases/download/([^/]+)/') { throw 'GitHub did not report a latest version.' }
    return [Uri]::UnescapeDataString($Matches[1])
}
function Get-AssetDate($url) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.Method = 'HEAD'; $req.AllowAutoRedirect = $true; $req.UserAgent = 'Muninn'
    $resp = $req.GetResponse()
    try { return $resp.LastModified.ToUniversalTime() } finally { $resp.Close() }
}
function Is-Newer($latest, $local) {
    try { return ([version]($latest.TrimStart('v'))) -gt ([version]($local.TrimStart('v'))) }
    catch { return ($latest.TrimStart('v') -ne $local.TrimStart('v')) }
}
function Get-Sha256($filePath) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($filePath)
    try { return ([BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', '').ToLowerInvariant() }
    finally { $fs.Close(); $sha.Dispose() }
}
function Fetch-Text($url) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'Muninn'
    $req.AllowAutoRedirect = $true
    $req.Timeout = 15000
    $resp = $req.GetResponse()
    $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
    try { return $sr.ReadToEnd() } finally { $sr.Close(); $resp.Close() }
}
function Verify-Checksum($filePath, $sumsUrl, $assetName) {
    try {
        $txt = Fetch-Text $sumsUrl
        $expected = ''
        foreach ($line in ($txt -split "[\r\n]+")) {
            if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
                if ($Matches[2].Trim() -ieq $assetName) { $expected = $Matches[1].ToLowerInvariant(); break }
            }
            elseif ($line -match '^\s*([0-9a-fA-F]{64})\s*$') {
                $expected = $Matches[1].ToLowerInvariant(); break
            }
        }
        if (-not $expected) {
            [Console]::Out.WriteLine("  (Checksum entry not found for $assetName; continuing)")
            return
        }
        $actual = Get-Sha256 $filePath
        if ($actual -ne $expected) {
            throw "Download integrity check failed for $assetName (expected $expected, got $actual). Please try again."
        }
        [Console]::Out.WriteLine("  checksum verified (SHA-256)")
    }
    catch {
        if ($_.Exception.Message -like 'Download integrity check failed*') { throw }
        [Console]::Out.WriteLine("  (Could not download checksum file: $($_.Exception.Message))")
    }
}
function Safe-Install($srcFile, $dstFile) {
    $tmpDst = $dstFile + '.new'
    Copy-Item -LiteralPath $srcFile -Destination $tmpDst -Force
    if (Test-Path -LiteralPath $dstFile) {
        $bak = $dstFile + '.bak'
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue }
        try {
            Move-Item -LiteralPath $dstFile -Destination $bak -Force
            Move-Item -LiteralPath $tmpDst -Destination $dstFile -Force
            Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
        }
        catch {
            if ((Test-Path -LiteralPath $bak) -and -not (Test-Path -LiteralPath $dstFile)) {
                Move-Item -LiteralPath $bak -Destination $dstFile -Force -ErrorAction SilentlyContinue
            }
            Remove-Item -LiteralPath $tmpDst -Force -ErrorAction SilentlyContinue
            throw
        }
    }
    else {
        Move-Item -LiteralPath $tmpDst -Destination $dstFile -Force
    }
}

$total = 0; foreach ($f in @($doYt, $doDeno, $doFf)) { if ($f) { $total++ } }
$script:step = 0
$tmp = Join-Path $env:TEMP ('muninn_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
New-Item -ItemType Directory -Force -Path $bin | Out-Null

function Step($label) { [Console]::Out.WriteLine('STEP|' + $label + '|' + $script:step + '|' + $total); [Console]::Out.Flush() }
function Fetch($url, $out) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'Muninn'
    $req.AllowAutoRedirect = $true
    $resp = $req.GetResponse()
    $len = $resp.ContentLength
    $in = $resp.GetResponseStream()
    $fs = [IO.File]::Create($out)
    $buf = New-Object byte[] 262144
    $done = 0; $sw = [Diagnostics.Stopwatch]::StartNew(); $last = -1000
    try {
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $fs.Write($buf, 0, $n); $done += $n
            if ($sw.ElapsedMilliseconds - $last -ge 200) {
                $last = $sw.ElapsedMilliseconds
                [Console]::Out.WriteLine('DL|' + $done + '|' + $len + '|' + $sw.ElapsedMilliseconds); [Console]::Out.Flush()
            }
        }
        [Console]::Out.WriteLine('DL|' + $done + '|' + $len + '|' + $sw.ElapsedMilliseconds); [Console]::Out.Flush()
    }
    finally { $fs.Close(); $in.Close(); $resp.Close() }
    [Console]::Out.WriteLine(('  done, {0:N1} MB' -f ($done / 1MB)))
}

try {
    $ytPath = Join-Path $bin 'yt-dlp.exe'
    $denoPath = Join-Path $bin 'deno.exe'
    $ffPath = Join-Path $bin 'ffmpeg.exe'

    # ---------- yt-dlp
    if ($doYt) {
        $script:step++
        $need = $true; $latest = ''
        if ($check) {
            Step 'Checking yt-dlp for updates'
            try {
                $latest = Get-LatestTag 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe'
                $local = ''; if (Test-Path $ytPath) { $local = ((& $ytPath --version) | Select-Object -First 1).Trim() }
                [Console]::Out.WriteLine('yt-dlp: installed ' + $(if ($local) { $local } else { 'none' }) + ', latest ' + $latest)
                if ($local -and -not (Is-Newer $latest $local)) { $need = $false; $current += 'yt-dlp' }
            } catch { [Console]::Out.WriteLine('Could not check yt-dlp: ' + $_.Exception.Message); $need = $false; $failedCheck += 'yt-dlp' }
        }
        if ($need) {
            Step ('Downloading yt-dlp ' + $latest).Trim()
            $f = Join-Path $tmp 'yt-dlp.exe'
            Fetch 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe' $f
            $sumsUrl = $(if ($latest) { "https://github.com/yt-dlp/yt-dlp/releases/download/$latest/SHA2-256SUMS" } else { 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/SHA2-256SUMS' })
            Verify-Checksum $f $sumsUrl 'yt-dlp.exe'
            Safe-Install $f $ytPath
            [Console]::Out.WriteLine('yt-dlp installed.'); $updated += 'yt-dlp'
        }
    }

    # ---------- Deno
    if ($doDeno) {
        $script:step++
        $need = $true; $latest = ''
        if ($check) {
            Step 'Checking Deno for updates'
            try {
                $latest = Get-LatestTag 'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip'
                $local = ''
                if (Test-Path $denoPath) { $v = ((& $denoPath --version) | Select-Object -First 1); if ($v -match 'deno (\S+)') { $local = $Matches[1] } }
                [Console]::Out.WriteLine('Deno: installed ' + $(if ($local) { $local } else { 'none' }) + ', latest ' + $latest)
                if ($local -and -not (Is-Newer $latest $local)) { $need = $false; $current += 'Deno' }
            } catch { [Console]::Out.WriteLine('Could not check Deno: ' + $_.Exception.Message); $need = $false; $failedCheck += 'Deno' }
        }
        if ($need) {
            Step ('Downloading Deno ' + $latest).Trim()
            $z = Join-Path $tmp 'deno.zip'
            Fetch 'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip' $z
            $sumsUrl = $(if ($latest) { "https://github.com/denoland/deno/releases/download/$latest/deno-x86_64-pc-windows-msvc.zip.sha256sum" } else { 'https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip.sha256sum' })
            Verify-Checksum $z $sumsUrl 'deno-x86_64-pc-windows-msvc.zip'
            Step 'Unpacking Deno'
            $d = Join-Path $tmp 'deno'
            [IO.Compression.ZipFile]::ExtractToDirectory($z, $d)
            $exe = Get-ChildItem -Path $d -Recurse -Filter 'deno.exe' | Select-Object -First 1
            if (-not $exe) { throw 'deno.exe was not found inside the downloaded archive.' }
            Safe-Install $exe.FullName $denoPath
            [Console]::Out.WriteLine('Deno installed.'); $updated += 'Deno'
        }
    }

    # ---------- FFmpeg (a new build is published every day, so only refresh when ours is 30+ days behind)
    if ($doFf) {
        $script:step++
        $need = $true
        if ($check) {
            Step 'Checking FFmpeg for updates'
            try {
                $remote = Get-AssetDate 'https://github.com/yt-dlp/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip'
                if ((Test-Path $ffPath) -and (Test-Path (Join-Path $bin 'ffprobe.exe'))) {
                    $localDate = (Get-Item $ffPath).LastWriteTimeUtc
                    $behind = [int]($remote - $localDate).TotalDays
                    [Console]::Out.WriteLine('FFmpeg: installed build ' + $localDate.ToString('yyyy-MM-dd') + ', latest ' + $remote.ToString('yyyy-MM-dd'))
                    if ($behind -lt 30) { $need = $false; $current += 'FFmpeg' }
                }
                else { [Console]::Out.WriteLine('FFmpeg: not installed, latest ' + $remote.ToString('yyyy-MM-dd')) }
            } catch { [Console]::Out.WriteLine('Could not check FFmpeg: ' + $_.Exception.Message); $need = $false; $failedCheck += 'FFmpeg' }
        }
        if ($need) {
            Step 'Downloading FFmpeg'
            $z = Join-Path $tmp 'ffmpeg.zip'
            Fetch 'https://github.com/yt-dlp/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip' $z
            Step 'Unpacking FFmpeg'
            $d = Join-Path $tmp 'ff'
            [IO.Compression.ZipFile]::ExtractToDirectory($z, $d)
            $exe = Get-ChildItem -Path $d -Recurse -Filter 'ffmpeg.exe' | Select-Object -First 1
            if (-not $exe) { throw 'ffmpeg.exe was not found inside the downloaded archive.' }
            Safe-Install $exe.FullName $ffPath
            Safe-Install (Join-Path $exe.DirectoryName 'ffprobe.exe') (Join-Path $bin 'ffprobe.exe')
            [Console]::Out.WriteLine('FFmpeg installed.'); $updated += 'FFmpeg'
        }
    }

    $parts = @()
    if ($updated.Count) { $parts += ('Updated: ' + ($updated -join ', ')) }
    if ($current.Count) { $parts += ('Already up to date: ' + ($current -join ', ')) }
    if ($failedCheck.Count) { $parts += ('Could not check (no internet?): ' + ($failedCheck -join ', ')) }
    if (-not $parts.Count) { $parts += 'Nothing to do.' }
    [Console]::Out.WriteLine('SUMMARY|' + ($parts -join '.  ') + '.')
    [Console]::Out.WriteLine('Setup finished.')
}
catch {
    [Console]::Out.WriteLine('ERROR: ' + $_.Exception.Message)
    exit 1
}
finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
