# Smoke test for Muninn's pure helper functions (run on Windows PowerShell 5.1)
# Usage:  powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke_test.ps1

$ErrorActionPreference = 'Stop'
$env:MUNINN_TEST = '1'
$Root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
. (Join-Path $Root 'Muninn.ps1')

function Assert-Eq($actual, $expected, $label) {
    if ($actual -ne $expected) {
        throw "FAIL [$label]: expected '$expected', got '$actual'"
    }
    Write-Host "PASS [$label]" -ForegroundColor Green
}

Assert-Eq (Parse-Time '1:30') 90 'Parse-Time mm:ss'
Assert-Eq (Parse-Time '1:02:03.5') 3723.5 'Parse-Time h:mm:ss.d'
Assert-Eq (Format-Time 3723) '1:02:03' 'Format-Time'
Assert-Eq (Get-Kbps '8 Mbps (high)') 8000 'Get-Kbps Mbps'
Assert-Eq (Get-Kbps '192 kbps') 192 'Get-Kbps kbps'
Assert-Eq (Get-AudioKey 'No sound') 'none' 'Get-AudioKey none'
Assert-Eq (Get-AudioBps 'aac96') 96000 'Get-AudioBps 96k'
Assert-Eq (Get-AudioBps 'none') 0 'Get-AudioBps none'
Assert-Eq (Test-Mp4CompatibleAudio 'opus') $false 'MP4 blocks opus'
Assert-Eq (Test-Mp4CompatibleAudio 'aac') $true 'MP4 allows aac'
Assert-Eq (Resolve-CompressAudio 'copy' 'opus' '.mp4') 'aac160' 'Resolve-CompressAudio fallback opus'
Assert-Eq (Resolve-CompressAudio 'copy' 'aac' '.mp4') 'copy' 'Resolve-CompressAudio keeps aac'
Assert-Eq (Get-SafeName 'My: Video / Test?') 'My_ Video _ Test_' 'Get-SafeName'

$argsOut = Build-Args -Url 'https://example.com/v' -Quality '1080p' -Container 'MP4' -PreferH264 $true `
    -Sections @() -Exact $false -EmbedThumb $true -EmbedMeta $true -Subs $true -SubLangs 'en.*,es.*' `
    -LiveFromStart $false -Playlist $false -Cookies 'None' -Rate '' -OutDir 'C:\Out' `
    -Template '%(title)s.%(ext)s' -BinDir 'C:\Bin'
if (-not ($argsOut -contains 'en.*,es.*')) { throw 'FAIL [Build-Args custom SubLangs]' }
Write-Host 'PASS [Build-Args custom SubLangs]' -ForegroundColor Green

# Safe-ReplaceFile test
$tmpDir = Join-Path $env:TEMP ('muninn_test_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
try {
    $orig = Join-Path $tmpDir 'orig.txt'
    $newf = Join-Path $tmpDir 'new.txt'
    'old' | Set-Content -Path $orig -NoNewline
    'new' | Set-Content -Path $newf -NoNewline
    Safe-ReplaceFile $newf $orig
    Assert-Eq (Get-Content -Raw $orig).Trim() 'new' 'Safe-ReplaceFile swaps content'
    if (Test-Path -LiteralPath ($orig + '.muninn.bak')) { throw 'FAIL [Safe-ReplaceFile left .bak]' }
    Write-Host 'PASS [Safe-ReplaceFile cleans .bak]' -ForegroundColor Green
}
finally {
    Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
}

Write-Host "`nAll smoke tests passed!" -ForegroundColor Cyan
