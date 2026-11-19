# Diagnose extraction failures

Use one diagnostic run after a failure:

```bash
scripts/download_video.py URL --diagnose
```

This simulates extraction and prints bounded, redacted diagnostics.
It does not download or play media. It reports the extractor version,
JavaScript runtimes, optional components, and upstream errors.
Successful simulation does not prove that media or captions can be downloaded.

- `yt-dlp is not available on PATH`: Use an authorized package environment.
  On NixOS, prefer `nix-shell -p yt-dlp ffmpeg deno`.
- DNS errors or a sandbox network denial: Check network permissions.
  Retry with authorized network access.
- An outdated-version warning: Check the current official release.
  Test an authorized temporary update before blaming the old version.
- Missing JavaScript runtime or EJS warnings: Check the
  [official EJS setup guide](https://github.com/yt-dlp/yt-dlp/wiki/EJS).
  Deno is enabled by default.
  Node needs `--js-runtimes node` in direct yt-dlp commands.
- `HTTP Error 403: Forbidden`: Check the preceding warnings and version.
  Review the [YouTube extractor notes](https://github.com/yt-dlp/yt-dlp/wiki/Extractors#youtube)
  for current client or token requirements.
- `HTTP Error 429: Too Many Requests`: Stop requests and report the rate limit.
- No caption file: Check the selected language against `--info-only`.
  Distinguish missing captions from a failed caption request.

HTTP 403 alone does not establish whether the cause is the version, a YouTube
restriction, or a token requirement. Changing resolution does not diagnose it.
Keep cookies, account access, and token-provider installation subject to explicit
authorization. Check existing dependencies before proposing additional software.

After one diagnostic run, retry only when evidence supports a concrete change.
If the block persists, report it and use another available transcript source
for analysis. Identify that source and the limits of its evidence.
