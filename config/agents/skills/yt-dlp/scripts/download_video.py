#!/usr/bin/env python3
"""Inspect one video, retrieve captions, or download media without playback."""

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlparse

VALID_DOMAINS = [
    'youtube.com', 'youtu.be', 'twitter.com', 'x.com', 'vimeo.com',
    'tiktok.com', 'instagram.com', 'facebook.com', 'fb.watch',
    'twitch.tv', 'dailymotion.com', 'nicovideo.jp', 'bilibili.com',
    'reddit.com', 'streamable.com', 'clips.twitch.tv', 'video.twimg.com'
]

QUALITY_FORMATS = {
    'best': 'best',
    '1080p': 'bestvideo[height<=1080]+bestaudio/best',
    '720p': 'bestvideo[height<=720]+bestaudio/best',
    '480p': 'bestvideo[height<=480]+bestaudio/best',
    'audio': 'bestaudio',
}
OUTPUT_MARKER = "__YTDLP_OUTPUT__"
CAPTIONS_MARKER = "__YTDLP_CAPTIONS__"
HTTP_URL_PATTERN = re.compile(r"https?://[^\s<>\"']+", re.IGNORECASE)


def is_video_url(url):
    """Check if URL looks like a video URL."""
    try:
        parsed = urlparse(url)
        domain = (parsed.hostname or '').lower().rstrip('.')

        if domain.startswith('www.'):
            domain = domain[4:]

        return (
            parsed.scheme in {'http', 'https'}
            and not parsed.username
            and not parsed.password
            and any(
                domain == valid_domain or domain.endswith(f'.{valid_domain}')
                for valid_domain in VALID_DOMAINS
            )
        )
    except ValueError:
        return False


def video_hostname(url):
    """Return a hostname that is safe to include in logs."""
    try:
        return urlparse(url).hostname or 'unknown host'
    except ValueError:
        return 'unknown host'


def redact_url(text, _source_url=None):
    """Remove every HTTP URL from diagnostic text."""
    return HTTP_URL_PATTERN.sub(
        lambda match: f"<video URL on {video_hostname(match.group(0))}>",
        text,
    )


def output_path(stdout):
    """Return one verified path from yt-dlp's marked output."""
    paths = [
        line.removeprefix(OUTPUT_MARKER)
        for line in stdout.splitlines()
        if line.startswith(OUTPUT_MARKER)
    ]
    if len(paths) != 1:
        return None

    path = Path(paths[0])
    return str(path) if path.is_file() and path.stat().st_size else None


def run_yt_dlp(arguments, operation, timeout=None):
    """Keep diagnostics separate from machine-readable standard output."""
    command = [
        'yt-dlp', '--ignore-config', '--no-playlist', '--no-colors',
        '--socket-timeout', '20', '--retries', '1', '--extractor-retries', '1',
        *arguments,
    ]
    try:
        result = subprocess.run(
            command, capture_output=True, check=True, text=True, timeout=timeout,
        )
    except FileNotFoundError:
        print(
            f"{operation} failed: yt-dlp is not available on PATH. "
            "Use an authorized package environment, then retry.",
            file=sys.stderr,
        )
        return None
    except subprocess.TimeoutExpired:
        print(f"{operation} failed: yt-dlp timed out after {timeout} seconds", file=sys.stderr)
        return None
    except (subprocess.CalledProcessError, OSError) as error:
        detail = getattr(error, 'stderr', None) or str(error)
        detail = redact_url(detail.strip())[-6000:]
        print(f"{operation} failed: {detail}", file=sys.stderr)
        if 'HTTP Error 403' in detail:
            print(
                "Use download_video.py with --diagnose to check the version and runtimes. "
                "HTTP 403 alone does not identify the cause.", file=sys.stderr,
            )
        elif any(message in detail for message in (
            'Failed to resolve', 'Name or service not known',
            'Temporary failure in name resolution',
        )):
            print("Check network access and sandbox permissions before retrying.", file=sys.stderr)
        return None

    if result.stderr.strip():
        print(redact_url(result.stderr.strip())[-6000:], file=sys.stderr)
    return result.stdout


def summarize_info(info):
    """Exclude transport URLs and the large per-format and caption objects."""
    fields = (
        'id', 'title', 'description', 'uploader', 'channel', 'upload_date',
        'duration', 'language', 'availability', 'extractor',
    )
    summary = {key: info[key] for key in fields if key in info}
    summary['yt_dlp_version'] = (info.get('_version') or {}).get('version')
    summary['chapters'] = [
        {key: chapter[key] for key in ('start_time', 'end_time', 'title') if key in chapter}
        for chapter in info.get('chapters') or []
    ]
    for key in ('subtitles', 'automatic_captions'):
        summary[key] = sorted(info.get(key) or {})
    return summary


def extract_video_info(url):
    """Extract video information using yt-dlp."""
    stdout = run_yt_dlp(
        ['--skip-download', '--dump-json', '--', url],
        'Video information', timeout=90,
    )
    if stdout is None:
        return None
    try:
        info = json.loads(stdout)
        if not isinstance(info, dict) or not info.get('id'):
            raise ValueError('expected metadata for one video')
        return summarize_info(info)
    except (ValueError, TypeError):
        print("Video information failed: invalid metadata JSON", file=sys.stderr)
        return None


def caption_language(value):
    if value == 'all' or not re.fullmatch(r'[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*', value):
        raise argparse.ArgumentTypeError('select one language code, such as pl or en-orig')
    return value


def extract_captions(url, language, output_dir):
    """Return one nonempty VTT file, preferring manual over automatic captions."""
    stdout = run_yt_dlp([
        '--skip-download', '--no-simulate', '--write-subs', '--write-auto-subs',
        '--sub-langs', re.escape(caption_language(language)), '--sub-format', 'vtt',
        '-o', f'{output_dir}/%(id)s.%(ext)s',
        '--print', f'after_video:{CAPTIONS_MARKER}%(requested_subtitles)j',
        '--', url,
    ], 'Caption extraction', timeout=90)
    if stdout is None:
        return None
    try:
        marked = [line[len(CAPTIONS_MARKER):] for line in stdout.splitlines()
                  if line.startswith(CAPTIONS_MARKER)]
        tracks = json.loads(marked[0]) if len(marked) == 1 else None
        if isinstance(tracks, dict) and len(tracks) == 1:
            track = tracks.get(language) or {}
            path = Path(track.get('filepath', ''))
            if path.is_file():
                with path.open(encoding='utf-8-sig') as captions:
                    if captions.read(7).startswith('WEBVTT'):
                        return str(path)
    except (ValueError, TypeError, OSError):
        pass
    print(f"Caption extraction failed: no valid VTT file for {language}", file=sys.stderr)
    return None


def download_video(
    url,
    output_dir=None,
    format=None,
    quality=None,
    write_info_json=False,
    write_thumbnail=False,
):
    """Download video using yt-dlp."""
    if output_dir is None:
        output_dir = os.getcwd()

    cmd = []
    cmd.extend(['-o', f'{output_dir}/%(title)s.%(ext)s'])
    cmd.extend(['--print', f'after_move:{OUTPUT_MARKER}%(filepath)s'])

    if format:
        cmd.extend(['-f', format])
    elif quality in QUALITY_FORMATS:
        cmd.extend(['-f', QUALITY_FORMATS[quality]])

    if write_info_json:
        cmd.append('--write-info-json')
    if write_thumbnail:
        cmd.append('--write-thumbnail')

    print(f"Downloading video from host: {video_hostname(url)}", file=sys.stderr)
    print(f"Output directory: {output_dir}", file=sys.stderr)

    stdout = run_yt_dlp([*cmd, '--', url], 'Download')
    if stdout is None:
        return None
    path = output_path(stdout)
    if path is None:
        print("Download failed: yt-dlp did not report one nonempty output file", file=sys.stderr)
    return path


def main():
    parser = argparse.ArgumentParser(description='Download video using yt-dlp')
    parser.add_argument('url', help='Video URL to download')
    parser.add_argument('-o', '--output', help='Output directory', default=os.getcwd())
    parser.add_argument('-f', '--format', help='Video format selector')
    parser.add_argument('-q', '--quality',
                       choices=['best', '1080p', '720p', '480p', 'audio'],
                       help='Video quality')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--info-only', action='store_true',
                      help='Print compact metadata without downloading media')
    mode.add_argument('--captions', type=caption_language, metavar='LANGUAGE',
                      help='Download one VTT caption track without media')
    mode.add_argument('--diagnose', action='store_true',
                      help='Print redacted version/runtime diagnostics without downloading')
    parser.add_argument('--write-info-json', action='store_true',
                       help='Write a separate yt-dlp metadata JSON file')
    parser.add_argument('--write-thumbnail', action='store_true',
                       help='Write a separate thumbnail file')

    args = parser.parse_args()
    if (args.info_only or args.captions or args.diagnose) and (
        args.format or args.quality or args.write_info_json or args.write_thumbnail
    ):
        parser.error('media format and sidecar options require media download mode')

    if not is_video_url(args.url):
        print(
            "Warning: URL host is not a known video platform: "
            f"{video_hostname(args.url)}",
            file=sys.stderr,
        )
        print("Will attempt download anyway.", file=sys.stderr)

    if args.info_only:
        info = extract_video_info(args.url)
        if info:
            print(json.dumps(info, indent=2, ensure_ascii=False))
            sys.exit(0)
        else:
            sys.exit(1)
    elif args.captions:
        path = extract_captions(args.url, args.captions, args.output)
        if path:
            print(path)
            sys.exit(0)
        sys.exit(1)
    elif args.diagnose:
        stdout = run_yt_dlp(
            ['--verbose', '--simulate', '--', args.url], 'Diagnostics', timeout=90,
        )
        if stdout is not None:
            print(redact_url(stdout.strip())[-6000:])
            sys.exit(0)
        sys.exit(1)
    else:
        downloaded_path = download_video(
            args.url,
            args.output,
            args.format,
            args.quality,
            args.write_info_json,
            args.write_thumbnail,
        )
        if downloaded_path:
            print(downloaded_path)
            sys.exit(0)
        sys.exit(1)

if __name__ == '__main__':
    main()
