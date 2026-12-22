MUNINN 2.2 - Fetch anything. Shrink everything.
By Joel Michael  (jmguardianx@gmail.com)

START
  Double-click "Muninn.exe" (or "Muninn.bat"). "Desktop shortcut" puts it on your desktop for next time.
  You can copy this folder to a USB drive or another 64-bit Windows 10 or 11 PC and it will still work.

FIRST RUN
  If a yellow bar says tools are missing, click "Set everything up". It downloads about 200 MB, once.
  "Update everything" only downloads what is out of date. FFmpeg counts as out of date after 30 days.
  yt-dlp is checked for updates once a day, in the background.

DOWNLOAD
  1. Paste a link, or several with one on each line. "Get video info" shows the title, length and best quality.
     "What can I download?" has a list of sites you can search.
  2. Pick the resolution and file type. For sound only, choose MP3 or M4A.
  3. If you only want part of a video, add clips with start and end times.
  4. Click "Download now", or "Add to queue" and then "Start queue".

COMPRESS (second tab)
  Drag in videos or folders, pick a preset and click "Compress now".
  The presets use HandBrake's quality settings: Super HQ (RF 18), HQ (RF 20), Fast (RF 22, recommended) and
  Very fast (RF 24). "Target file size" aims for a size in MB.
  H.265 files are about 40% smaller. H.264 files play on more devices.
  "Automatic" uses your NVIDIA, AMD or Intel graphics if they work for this, and the processor if they don't.
  MP4 can't hold some kinds of sound. "Keep original sound" converts those to AAC.
  New files have "(compressed)" in the name. Your originals are never changed.

TIPS
  - Whatever is left in the queue is still there the next time you open Muninn.
  - If the internet drops, Muninn waits and carries on from the same place. It tries 10 times.
  - Dark mode is at the top right.
  - Subtitles are in English and Malayalam. For others, change "SubLangs" in settings.json.
  - Double-click a finished item in the queue to open the file.
  - If something fails, the Activity log says why. If Muninn won't open, look at crash.log in this folder.
