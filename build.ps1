<#
    build.ps1 - Builds Muninn's Windows release artifacts:
      1. Muninn.exe                  (windowless launcher)
      2. dist\Muninn-Portable.zip    (portable copy you can run anywhere)
      3. dist\Muninn Setup.exe       (single-file installer)

    Run on Windows with PowerShell:  .\build.ps1
#>
param(
    [string]$Version = '2.2'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSCommandPath
$Dist = Join-Path $Root 'dist'
$Icon = Join-Path $Root 'Muninn.ico'
$LauncherOut = Join-Path $Root 'Muninn.exe'
$SetupOut = Join-Path $Dist 'Muninn Setup.exe'
$PortableZip = Join-Path $Dist 'Muninn-Portable.zip'

New-Item -ItemType Directory -Force -Path $Dist | Out-Null

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $csc)) { throw 'Could not find Windows C# compiler (csc.exe).' }

$ver4 = (($Version.Split('.') + @('0', '0', '0', '0'))[0..3]) -join '.'

# 1. Build Muninn.exe launcher
Write-Host "Building Muninn.exe (v$Version)..." -ForegroundColor Cyan
$launcherSrc = Join-Path $Root 'src\Launcher.cs'
$buildTmp = Join-Path $Dist '_build'
New-Item -ItemType Directory -Force -Path $buildTmp | Out-Null
$stampedLauncher = Join-Path $buildTmp 'Launcher.cs'
$lText = [IO.File]::ReadAllText($launcherSrc) -replace 'AssemblyVersion\("[^"]*"\)', ('AssemblyVersion("' + $ver4 + '")') -replace 'AssemblyFileVersion\("[^"]*"\)', ('AssemblyFileVersion("' + $ver4 + '")')
[IO.File]::WriteAllText($stampedLauncher, $lText, (New-Object Text.UTF8Encoding $true))

& $csc /nologo /target:winexe /optimize+ /platform:anycpu ("/out:$LauncherOut") ("/win32icon:$Icon") $stampedLauncher
if ($LASTEXITCODE -ne 0) { throw 'Failed to compile Muninn.exe' }

# 2. Build Portable ZIP
Write-Host 'Creating dist\Muninn-Portable.zip...' -ForegroundColor Cyan
$stage = Join-Path $buildTmp 'Muninn'
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

foreach ($f in 'Muninn.ps1', 'Muninn.bat', 'Muninn.exe', 'Muninn.ico', 'README.txt', 'settings.example.json') {
    Copy-Item -LiteralPath (Join-Path $Root $f) -Destination (Join-Path $stage $f) -Force
}
foreach ($d in 'src', 'ui', 'fonts') {
    Copy-Item -LiteralPath (Join-Path $Root $d) -Destination (Join-Path $stage $d) -Recurse -Force
}
if (Test-Path -LiteralPath $PortableZip) { Remove-Item -LiteralPath $PortableZip -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $PortableZip, [IO.Compression.CompressionLevel]::Optimal, $true)

# 3. Build Muninn Setup.exe
Write-Host 'Building dist\Muninn Setup.exe...' -ForegroundColor Cyan
$stubSrc = Join-Path $Root 'installer\stub.cs'
$instSrc = Join-Path $Root 'installer\installer.ps1'
$manifest = Join-Path $Root 'installer\app.manifest'

$stampedStub = Join-Path $buildTmp 'stub.cs'
$sText = [IO.File]::ReadAllText($stubSrc) -replace 'AssemblyVersion\("[^"]*"\)', ('AssemblyVersion("' + $ver4 + '")') -replace 'AssemblyFileVersion\("[^"]*"\)', ('AssemblyFileVersion("' + $ver4 + '")')
[IO.File]::WriteAllText($stampedStub, $sText, (New-Object Text.UTF8Encoding $true))

$stampedInst = Join-Path $buildTmp 'installer.ps1'
$iText = [IO.File]::ReadAllText($instSrc) -replace '\$AppVersion = ''[^'']*''', ('$$AppVersion = ''' + $Version + '''')
[IO.File]::WriteAllText($stampedInst, $iText, (New-Object Text.UTF8Encoding $true))

$cscArgs = New-Object System.Collections.Generic.List[string]
$cscArgs.AddRange([string[]]@('/nologo', '/target:winexe', '/optimize+', '/platform:anycpu', "/out:$SetupOut", "/win32icon:$Icon", "/win32manifest:$manifest"))
$cscArgs.Add("/resource:$stampedInst,payload/installer.ps1")

foreach ($f in 'Muninn.ps1', 'Muninn.bat', 'Muninn.exe', 'Muninn.ico', 'README.txt') {
    $cscArgs.Add("/resource:$(Join-Path $Root $f),payload/$f")
}
foreach ($d in 'src', 'ui', 'fonts') {
    $dirPath = Join-Path $Root $d
    Get-ChildItem -LiteralPath $dirPath -File -Recurse | ForEach-Object {
        $rel = $_.FullName.Substring($Root.Length + 1).Replace('\', '/')
        $cscArgs.Add("/resource:$($_.FullName),payload/$rel")
    }
}
$cscArgs.Add($stampedStub)

& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw 'Failed to compile Muninn Setup.exe' }

Remove-Item -LiteralPath $buildTmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ''
Write-Host 'Build complete:' -ForegroundColor Green
Write-Host "  Launcher : $LauncherOut"
Write-Host "  Portable : $PortableZip"
Write-Host "  Installer: $SetupOut"
