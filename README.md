<p align="center">
  <img src="assets/muninn-logo.jpg" alt="Muninn. Fetch anything. Shrink everything." width="520" />
</p>

<p align="center">
  A Windows app that downloads videos and makes them smaller.
</p>

<p align="center">
  <a href="https://github.com/jmguardianx-dev/Munin/releases/latest/download/Muninn.Setup.exe"><b>Download the installer</b></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/jmguardianx-dev/Munin/releases/latest/download/Muninn-Portable.zip"><b>Portable version</b></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/jmguardianx-dev/Munin/releases">All versions</a>
</p>

<p align="center">
  <img src="assets/screenshot-download.png" alt="Muninn downloading Big Buck Bunny in dark mode" width="100%" />
</p>

[yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/) can download and convert almost any video, but you have to type commands to use them. Muninn gives them a window: paste a link, pick a quality, click download. It is named after one of Odin's two ravens.

## Downloading

- Paste one link or a whole list. A playlist becomes one row per video, saved in its own folder.
- Choose anything from 360p to 4K, as MP4 or MKV. For sound only there is MP3 and M4A.
- Give start and end times to save only the parts you want.
- Subtitles, thumbnails, chapters and recording a live stream from its beginning are all optional.
- If the connection drops, Muninn waits and carries on from the same place, up to 10 times.
- Whatever is left in the queue is still there when you reopen the app.

It works with well over a thousand sites. Click "What can I download?" in the app to search them. Netflix, Prime Video, Spotify, Apple Music and anything else with DRM won't work.

## Compressing

<p align="center">
  <img src="assets/screenshot-compress.png" alt="The Compress tab shrinking a video" width="100%" />
</p>

Drag in videos or whole folders and pick a preset, or type the size you want in MB. In a test, a 317 MB copy of Big Buck Bunny came out at 133 MB with the recommended preset.

| Preset | HandBrake quality |
| --- | --- |
| Super HQ | RF 18 |
| HQ | RF 20 |
| Fast (recommended) | RF 22 |
| Very fast | RF 24 |

Muninn uses your NVIDIA, AMD or Intel graphics when they can do the job, and the processor when they can't. The new file gets "(compressed)" in its name. The original stays as it was.

## Installing

You need 64-bit Windows 10 or 11.

1. Download the [installer](https://github.com/jmguardianx-dev/Munin/releases/latest/download/Muninn.Setup.exe), or the [portable zip](https://github.com/jmguardianx-dev/Munin/releases/latest/download/Muninn-Portable.zip) if you'd like to keep it on a USB drive.
2. Windows may say it doesn't recognise the app, because it isn't signed with a paid certificate. Choose "More info", then "Run anyway".
3. Open Muninn and click "Set everything up". It downloads yt-dlp, FFmpeg and Deno from GitHub, about 200 MB, once.

There is a longer guide in [README.txt](README.txt), which also comes with the app.

<details>
<summary>Build it yourself</summary>

You don't need to install anything. It uses the PowerShell 5.1 and C# compiler that come with Windows.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke_test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

The first command runs the tests. The second makes `Muninn.exe`, and puts the portable zip and the installer in `dist`.

`Muninn.ps1` is the app and `ui/MainWindow.xaml` is its window. The download and encoding code is in `src`, and the installer is in `installer`.

</details>

## Changes

### 2.2

- Fixed two characters in `Muninn.ps1` that Windows PowerShell could misread, which could stop the app from opening.
- Rewrote the README, the guide and some of the messages in the app.

### 2.1

- The queue is saved when you close the app.
- Checking for updates and testing the graphics card no longer hold up the window.
- yt-dlp and Deno downloads are checked against their published SHA-256 checksums.
- Sound that MP4 can't hold is converted to AAC. It used to fail.
- Fixed the size calculation for "Target file size", decimal numbers, and the Escape key closing more than one window.

## Credits

Made by Joel Michael (jmguardianx@gmail.com).

yt-dlp, FFmpeg and [Deno](https://deno.com) do the actual work. The headings use [Instrument Serif](fonts/InstrumentSerif-OFL.txt), under the SIL Open Font License.
