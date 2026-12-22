<p align="center">
  <img src="assets/overview-banner.jpg" alt="Muninn — Fetch anything. Shrink everything." width="100%" />
</p>

<h1 align="center">Muninn</h1>

<p align="center">
  <strong>Fetch anything. Shrink everything.</strong><br/>
  A fast, self-contained Windows desktop video downloader &amp; compressor powered by <code>yt-dlp</code>, <code>FFmpeg</code>, and <code>Deno</code>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-2.1-B4432C?style=flat-square" alt="Version 2.1" />
  <img src="https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011%20(64--bit)-17181B?style=flat-square" alt="Windows 10/11" />
  <img src="https://img.shields.io/badge/Runtime-PowerShell%20%2B%20WPF%20%2F%20.NET-23272B?style=flat-square" alt="PowerShell + WPF" />
  <img src="https://img.shields.io/badge/Themes-Light%20%26%20Dark-E0664A?style=flat-square" alt="Light & Dark" />
</p>

---

## Why Muninn?

Named after Odin's raven of memory, **Muninn** brings the power of `yt-dlp`, `FFmpeg`, and `Deno` into a single, calm, zero-bloat Windows desktop app—no Python install, no command-line flags to memorize, and no adware.

- **One-Click Setup & Portable Mode** — Run the single-file installer (`Muninn Setup.exe`) or drop the portable folder (`Muninn-Portable.zip`) onto any USB drive or Windows 10/11 PC.
- **Download from 1,000+ Sites** — YouTube, Vimeo, Twitch, Reddit, X/Twitter, TikTok, SoundCloud, Bandcamp, news sites, direct media links, and more—with a built-in searchable site directory.
- **HandBrake-Style Compression** — Shrink local videos using official HandBrake quality presets (*Super HQ*, *HQ*, *Fast*, *Very fast*) or hit an exact **Target file size** in MB.
- **Smart Hardware Acceleration** — Probes NVIDIA NVENC, AMD AMF, and Intel Quick Sync encoders in parallel, caches what works on your PC, and falls back to CPU automatically.
- **Built for Real Connections** — Resumes interrupted downloads automatically (up to 10 retries), remembers unfinished queue items across restarts (`queue.json`), and swaps re-encoded files safely via backup rename so originals are never lost.
- **Thoughtful "Runestone & Raven" Design** — Bundled **Instrument Serif** display typography, flying-raven progress indicator, smooth ease-out transitions, and both parchment Light & charcoal Dark themes.

---

## Download & Install

Grab the latest package from the **[Releases](../../releases/latest)** page:

| Option | File | Best For |
| --- | --- | --- |
| **Installer** | `Muninn Setup.exe` | Standard Windows install with Start Menu, Desktop shortcut, and Settings → Apps uninstaller |
| **Portable** | `Muninn-Portable.zip` | USB drives or running anywhere without modifying Windows |

> **First Run:** If tools aren't present yet, Muninn displays a banner offering a one-click download of `yt-dlp`, `FFmpeg`, and `Deno` (~200 MB). Downloads are verified with SHA-256 checksums where published.

---

## Key Features

### Download Tab
- **Batch Links & Playlists** — Paste multiple URLs (one per line), or expand entire playlists into individual queue rows saved inside a playlist folder.
- **Quality & Format Control** — Choose Best / 4K / 1440p / 1080p / 720p / 480p / 360p, MP4 or MKV, optional H.264 preference for universal editor/phone playback, custom video/audio bitrates, or audio-only **MP3 / M4A**.
- **Clip Extraction** — Download only specific start/end timestamps (multiple clips per video), with optional frame-exact cuts.
- **Metadata & Extras** — Embed thumbnails, title/description/chapters, auto-generated subtitles (configurable via `SubLangs` in `settings.json`, default `en.*,ml.*`), live-stream-from-start recording, browser cookies, and speed limits.

### Compress Tab
- **Drag & Drop Folders** — Drop individual videos or whole folders; duplicate checking is instant even for large batches.
- **Official Presets & Target Size** — Pick RF 18 / 20 / 22 / 24 or enter a target size in MB with an accurate bitrate preview based on your selected audio setting.
- **MP4 Audio Safeguard** — When *Keep original sound* is selected on videos containing MP4-incompatible audio (like Opus, Vorbis, FLAC, or PCM), Muninn automatically converts audio to AAC 160 kbps instead of failing.
- **Safe Non-Destructive Output** — Originals are never modified; compressed copies are saved with `(compressed)` appended.

---

## What's New in 2.1

- **Modular codebase** — Split cleanly into `src/`, `ui/`, `fonts/`, `installer/`, and `tests/` for maintainability and clean Git diffs.
- **Non-blocking startup & probing** — Background `yt-dlp` update checks (once every 24 hours), async `ffprobe` before re-encoding, and parallel + cached GPU encoder detection.
- **Stronger safety** — Backup-swap atomic file replacement, SHA-256 verification on `yt-dlp`/`Deno` downloads, clean shutdown of background helper processes, and MP4 audio compatibility fallback.
- **Persistent queue** — Unfinished jobs are saved to `queue.json` and restored next time Muninn opens.
- **Dedicated packaging script** — `build.ps1` builds `Muninn.exe`, `dist/Muninn-Portable.zip`, and `dist/Muninn Setup.exe` cleanly on demand instead of rebuilding on app launch.
- **Bug fixes** — Accurate Target File Size audio math, proper decimal parsing, Escape closes only the topmost dialog, clean Stop behavior during auto-resume waits, and decimal FFmpeg progress size parsing.

---

## Project Structure

```text
Munin/
├── assets/
│   └── overview-banner.jpg      # GitHub overview banner
├── fonts/
│   ├── InstrumentSerif-Regular.ttf
│   └── InstrumentSerif-OFL.txt
├── installer/
│   ├── app.manifest
│   ├── installer.ps1            # GUI installer & uninstaller
│   └── stub.cs                  # Self-extracting Setup wrapper
├── src/
│   ├── Core.cs                  # C# models, process runner & Win32 helpers
│   ├── Helpers.ps1              # Pure testable helper functions
│   ├── Launcher.cs              # Windowless Muninn.exe launcher
│   └── SetupTemplate.ps1        # Tool downloader/updater (SHA-256 verified)
├── tests/
│   └── smoke_test.ps1           # Pure-function verification tests
├── ui/
│   └── MainWindow.xaml          # WPF "Runestone and raven" layout
├── build.ps1                    # Builds Launcher, Portable ZIP & Setup EXE
├── Muninn.bat                   # Fallback batch launcher
├── Muninn.ico                   # App icon
├── Muninn.ps1                   # Main application entrypoint
├── README.txt                   # Offline quick guide bundled with releases
└── settings.example.json        # Clean default settings template
```

---

## Building from Source (Windows)

Muninn uses the built-in Windows PowerShell 5.1 and .NET Framework C# compiler (`csc.exe`)—no extra SDKs needed:

```powershell
# Run smoke tests
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke_test.ps1

# Build Muninn.exe, dist\Muninn-Portable.zip, and dist\Muninn Setup.exe
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

---

## Credits & Notes

- **Author:** Joel Michael ([jmguardianx@gmail.com](mailto:jmguardianx@gmail.com))
- **Powered by:** [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org/), and [Deno](https://deno.com/) (downloaded separately into `bin/` on first run, never bundled in Git)
- **Typography:** Instrument Serif (SIL Open Font License, see `fonts/InstrumentSerif-OFL.txt`)
- **Note:** Muninn cannot download DRM-protected streaming services (such as Netflix, Prime Video, Spotify, or Apple Music/TV+).
