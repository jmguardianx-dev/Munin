MUNINN 2.1 - Fetch anything. Shrink everything.
Created by Joel Michael  (jmguardianx@gmail.com)
(Named after Muninn, one of Odin's two ravens in Norse mythology.)

START
  Double-click "Muninn.exe" (or "Muninn.bat"). Click "Desktop shortcut" once to open it from your desktop next time.
  The portable folder works anywhere: copy it to a USB drive or another Windows 10/11 (64-bit) PC.

FIRST RUN
  If a yellow bar says tools are missing, click "Set everything up" (about 200 MB, one time).
  Downloads are verified with SHA-256 checksums where available.
  "Update everything" only downloads tools that are out of date. FFmpeg is refreshed when it is 30+ days old.
  Automatic yt-dlp update checks run quietly in the background at most once every 24 hours.

DOWNLOAD
  1. Paste a link (or several, one per line). "Get video info" shows title, length and best quality.
     "What can I download?" lists supported sites and lets you search all of them.
  2. Pick resolution, file type and (optional) video / audio bitrate. Audio only = MP3 or M4A.
  3. Optional: add clips (start/end times) to download only those parts.
  4. "Download now", or "Add to queue" then "Start queue".

COMPRESS (second tab)
  Drag videos or folders in (or "Add videos"), pick a preset and click "Compress now".
  Presets follow HandBrake's official ones: Super HQ (RF 18), HQ (RF 20), Fast (RF 22, recommended), Very fast (RF 24),
  or "Target file size" to hit an exact size. H.265 makes files about 40% smaller; H.264 plays everywhere.
  Automatic encoder probes your NVIDIA / AMD / Intel graphics in parallel and remembers what works.
  If "Keep original sound" encounters an audio codec incompatible with MP4, Muninn safely converts it to AAC.
  New files get "(compressed)" in the name. Originals are never changed.

TIPS
  - Unfinished items in the queue are remembered between sessions (queue.json).
  - Downloads resume where they stopped. If the internet drops, Muninn waits and continues by itself
    (up to 10 times).
  - Dark mode: switch at the top right.
  - Subtitle languages default to English and Malayalam ("SubLangs" in settings.json can be customized).
  - Double-click a finished item in the queue to open its file.
  - If it fails, the Activity log says why. If the app won't open, check crash.log in this folder.
