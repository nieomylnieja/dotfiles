---
name: yt-dlp
description: |
  Use yt-dlp when the user asks to watch, analyze, or summarize a video at a
  supplied URL, retrieve its captions, download it, extract audio, or inspect
  metadata. A video link alone does not request a media operation.
---

# yt-dlp video analysis and downloads

Use the wrappers in [`scripts/`](scripts/). A request to watch or analyze a
supplied video authorizes temporary retrieval for that analysis.
Use a temporary directory when the user does not need a saved artifact.
Ask only for a missing choice that materially affects the result.

Analyze files without playback. Open a player or enable audible playback only
when the user explicitly requests playback.

## Environment

Check `command -v yt-dlp` and `yt-dlp --version` before network work.
Python 3 runs the wrappers. Media conversion and merging need ffmpeg.
YouTube also needs a supported JavaScript runtime and matching EJS components.
Packaged yt-dlp can bundle these dependencies even when they are absent from
the parent shell's `PATH`.

On NixOS, use an authorized temporary package environment when dependencies are
missing. For example, `nix-shell -p yt-dlp ffmpeg deno` supplies the required tools.
Respect local approval rules for package downloads and package shells.
Keep store paths and automatic system or channel updates out of the skill.

## Analyze a video

1. Inspect compact metadata, chapter times, and available caption languages:

   ```bash
   scripts/download_video.py URL --info-only
   ```

2. Retrieve one caption language into a temporary directory:

   ```bash
   scripts/download_video.py URL --captions pl --output DIRECTORY
   ```

   Select a language from the metadata. Prefer the original language over a
   translation. If available, `pl-orig` selects the original Polish track.
   The wrapper prefers manual captions over automatic captions for the same
   code. It downloads one VTT file without media.

3. Read the timestamped captions and inspect relevant visual frames when needed.
   If captions are unavailable, retrieve only the media needed for analysis.
   Use an available transcription tool for speech, or report that limitation.
   Metadata and descriptions alone do not establish what the speaker said.

Identify automatic captions when their accuracy affects a claim.
Preserve timestamps for claims the user might want to check.

## Commands

Download one video without playlist expansion:

```bash
scripts/download_video.py URL --output DIRECTORY
```

The default uses yt-dlp's best format and creates no metadata or thumbnail
sidecars. Supported presets are `best`, `1080p`, `720p`, `480p`, and `audio`.
The wrappers ignore user and system yt-dlp configuration so those defaults stay
deterministic.
Use `--format` only when the user supplied a yt-dlp format selector.
Add `--write-info-json` or `--write-thumbnail` only when requested.

Extract one audio file:

```bash
scripts/extract_audio.py URL --output DIRECTORY
```

The default is MP3 at quality `192` with no metadata or thumbnail sidecars.
Supported formats are `mp3`, `m4a`, `opus`, `flac`, and `wav`.

Extract supported media URLs from user-supplied text only when the requested
operation needs it:

```bash
scripts/extract_urls.py -
```

Pass the text on standard input. Do not scan earlier conversation turns or
offer downloads proactively. The wrappers operate on one URL at a time.
Playlist downloads are outside their supported workflow.

## Safety and errors

- Inspect each wrapper's `--help` before using an option not listed here.
- Keep signed URL queries and credentials out of progress and error messages.
- Do not add cookie, browser-profile, authentication, overwrite, or playlist
  options without explicit authorization.
- Treat a missing `yt-dlp` or `ffmpeg`, a nonzero exit, and invalid output as a
  failure. Preserve the useful error text after redacting the source URL.
- Report the verified primary path printed by the wrapper. If the user requested
  sidecars, report only the sidecar paths that you confirm on disk.
- Do not claim success from an exit code alone when the requested output file
  cannot be found.

If extraction fails, read [troubleshooting](references/troubleshooting.md).
See [examples](references/examples.md) for analysis and download requests.
