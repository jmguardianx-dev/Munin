<p align="center">
  <img src="assets/muninn-logo.jpg" alt="Muninn. Fetch anything. Shrink everything." width="520" />
</p>

Muninn is a Windows app for downloading videos and making them smaller. It puts a window on top of [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org/), so you paste a link and pick a quality instead of typing commands. It is named after one of Odin's two ravens.

## Downloading

- Paste one link or a whole list. A playlist becomes one row per video, saved in its own folder.
- Choose anything from 360p to 4K, as MP4 or MKV. For sound only there is MP3 and M4A.
- Cut out just the parts you want by giving start and end times.
- Subtitles, thumbnails, chapters and live streams from the beginning are all optional extras.
- If the connection drops, it waits and picks up from the same place, up to 10 times. Anything left in the queue is there when you reopen the app.

It works with well over a thousand sites, and "What can I download?" in the app lets you search them. Netflix, Prime Video, Spotify, Apple Music and anything else with DRM won't work.

## Compressing

- Drag in videos or folders and pick a preset. They use HandBrake's quality settings, from RF 18 to RF 24.
- Or type a size in MB and Muninn works out the bitrate.
- It uses your NVIDIA, AMD or Intel graphics when they can do the job, and the processor when they can't.
- The new file gets "(compressed)" in its name. The original stays as it was.

## Install it

You need 64-bit Windows 10 or 11.

Download `Muninn Setup.exe` from the [latest release](../../releases/latest) to install it with shortcuts and an uninstaller. `Muninn-Portable.zip` is the same app in a folder you can keep on a USB drive.

The first time it opens, Muninn offers to download yt-dlp, FFmpeg and Deno. That is about 200 MB. They come from GitHub and aren't part of this repository.

There is a longer guide in [README.txt](README.txt), which also comes with the app.

## Build it yourself

You don't need to install anything: it uses the PowerShell 5.1 and C# compiler that come with Windows.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke_test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

The second command makes `Muninn.exe`, and puts the portable zip and the installer in `dist`.

`Muninn.ps1` is the app and `ui/MainWindow.xaml` is its window. The download and encoding code is in `src`, and the installer is in `installer`.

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

Made by Joel Michael ([jmguardianx@gmail.com](mailto:jmguardianx@gmail.com)).

yt-dlp, FFmpeg and [Deno](https://deno.com/) do the actual work. The headings use [Instrument Serif](fonts/InstrumentSerif-OFL.txt), under the SIL Open Font License.
