#!/usr/bin/env python3

import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

import download_video
import extract_audio
import extract_urls


def completed_download(directory, filename):
    path = Path(directory, filename)
    path.write_text("media", encoding="utf-8")
    return subprocess.CompletedProcess(
        [],
        0,
        f"{download_video.OUTPUT_MARKER}{path}\n",
        "",
    )


def temporary_directory():
    timestamp = datetime.now(UTC).strftime("%Y%m%dT%H%M%SZ")
    return tempfile.TemporaryDirectory(prefix=f"yt-dlp-test-{timestamp}-")


class VideoUrlTest(unittest.TestCase):
    def test_accepts_exact_hosts_and_subdomains(self):
        self.assertTrue(download_video.is_video_url("https://youtube.com/watch?v=1"))
        self.assertTrue(download_video.is_video_url("https://M.YOUTUBE.COM./watch?v=1"))

    def test_rejects_lookalikes_and_embedded_credentials(self):
        self.assertFalse(download_video.is_video_url("https://youtube.com.example.test/video"))
        self.assertFalse(download_video.is_video_url("https://youtube.com@example.test/video"))
        self.assertFalse(download_video.is_video_url("https://user:secret@youtube.com/video"))

    def test_redacts_the_full_source_url(self):
        url = "https://youtube.com/watch?v=1&token=secret"
        redacted = download_video.redact_url(f"failed for {url}", url)

        self.assertNotIn("token=secret", redacted)
        self.assertIn("youtube.com", redacted)

    def test_redacts_normalized_and_redirect_urls(self):
        source = "https://youtube.com/watch?v=1&token=secret#fragment"
        diagnostic = (
            "failed at https://youtube.com/watch?v=1&token=secret and "
            "https://cdn.example.test/file?token=cdn-secret"
        )

        redacted = download_video.redact_url(diagnostic, source)

        self.assertNotIn("token=secret", redacted)
        self.assertNotIn("cdn-secret", redacted)
        self.assertIn("youtube.com", redacted)
        self.assertIn("cdn.example.test", redacted)


class DownloaderCommandTest(unittest.TestCase):
    @patch("download_video.subprocess.run")
    def test_defaults_to_one_video_without_sidecars(self, run):
        with temporary_directory() as directory:
            run.return_value = completed_download(directory, "video.mp4")

            result = download_video.download_video(
                "https://youtube.com/watch?v=1", directory
            )

            self.assertEqual(result, str(Path(directory, "video.mp4")))

        command = run.call_args.args[0]
        self.assertIn("--ignore-config", command)
        self.assertIn("--no-playlist", command)
        self.assertNotIn("--write-info-json", command)
        self.assertNotIn("--write-thumbnail", command)
        self.assertTrue(run.call_args.kwargs["capture_output"])

    @patch("download_video.subprocess.run")
    def test_explicit_format_takes_priority_over_quality(self, run):
        with temporary_directory() as directory:
            run.return_value = completed_download(directory, "video.mp4")

            download_video.download_video(
                "https://youtube.com/watch?v=1",
                output_dir=directory,
                format="137+140",
                quality="720p",
            )

        command = run.call_args.args[0]
        format_index = command.index("-f")
        self.assertEqual(command[format_index + 1], "137+140")

    @patch("download_video.subprocess.run")
    def test_rejects_zero_exit_without_an_output_file(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, "", "")
        stderr = io.StringIO()

        with redirect_stderr(stderr):
            result = download_video.download_video(
                "https://youtube.com/watch?v=1"
            )

        self.assertIsNone(result)
        self.assertIn("did not report one nonempty output file", stderr.getvalue())

    @patch("download_video.subprocess.run")
    def test_failure_output_redacts_a_signed_url(self, run):
        url = "https://youtube.com/watch?v=1&token=secret"
        run.side_effect = subprocess.CalledProcessError(
            1,
            ["yt-dlp"],
            stderr=f"failed to download {url}",
        )
        stderr = io.StringIO()

        with redirect_stderr(stderr):
            success = download_video.download_video(url)

        self.assertFalse(success)
        self.assertNotIn("token=secret", stderr.getvalue())

    @patch("download_video.subprocess.run")
    def test_info_timeout_does_not_print_a_signed_url(self, run):
        url = "https://youtube.com/watch?v=1&token=secret"
        run.side_effect = subprocess.TimeoutExpired(
            ["yt-dlp", "--dump-json", url], 30
        )
        stderr = io.StringIO()

        with redirect_stderr(stderr):
            info = download_video.extract_video_info(url)

        self.assertIsNone(info)
        self.assertNotIn("token=secret", stderr.getvalue())
        self.assertIn("timed out", stderr.getvalue())

    @patch("download_video.subprocess.run")
    def test_info_mode_disables_playlist_expansion(self, run):
        run.return_value = subprocess.CompletedProcess(
            [], 0, '{"id":"video-1"}\n', ""
        )

        info = download_video.extract_video_info(
            "https://youtube.com/watch?v=1"
        )

        self.assertEqual(info["id"], "video-1")
        self.assertIn("--ignore-config", run.call_args.args[0])
        self.assertIn("--no-playlist", run.call_args.args[0])


class AudioCommandTest(unittest.TestCase):
    @patch("download_video.subprocess.run")
    def test_defaults_to_one_audio_file_without_sidecars(self, run):
        with temporary_directory() as directory:
            run.return_value = completed_download(directory, "audio.mp3")

            result = extract_audio.extract_audio(
                "https://youtube.com/watch?v=1", directory
            )

            self.assertEqual(result, str(Path(directory, "audio.mp3")))

        command = run.call_args.args[0]
        self.assertIn("--ignore-config", command)
        self.assertIn("--no-playlist", command)
        self.assertNotIn("--write-info-json", command)
        self.assertNotIn("--write-thumbnail", command)
        self.assertTrue(run.call_args.kwargs["capture_output"])

    @patch("download_video.subprocess.run")
    def test_rejects_zero_exit_without_an_output_file(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, "", "")
        stderr = io.StringIO()

        with redirect_stderr(stderr):
            result = extract_audio.extract_audio(
                "https://youtube.com/watch?v=1"
            )

        self.assertIsNone(result)
        self.assertIn("did not report one nonempty output file", stderr.getvalue())

    @patch("download_video.subprocess.run")
    def test_failure_output_redacts_a_signed_url(self, run):
        url = "https://youtube.com/watch?v=1&token=secret"
        run.side_effect = subprocess.CalledProcessError(
            1,
            ["yt-dlp", url],
            stderr=f"failed to download {url}",
        )
        stderr = io.StringIO()

        with redirect_stderr(stderr):
            success = extract_audio.extract_audio(url)

        self.assertFalse(success)
        self.assertNotIn("token=secret", stderr.getvalue())


class MediaCliTest(unittest.TestCase):
    def setUp(self):
        self.directory = temporary_directory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        stub = self.bin / 'yt-dlp'
        stub.write_text(f'#!{sys.executable}\n' + '''
import json
import os
import sys
from pathlib import Path

args = sys.argv[1:]
root = Path(os.environ['YTDLP_TEST_ROOT'])
(root / 'arguments.json').write_text(json.dumps(args))
mode = os.environ.get('YTDLP_TEST_MODE', 'info')
if mode == 'error':
    print(os.environ['YTDLP_TEST_ERROR'], file=sys.stderr)
    sys.exit(1)
if mode == 'info':
    print(os.environ['YTDLP_TEST_METADATA'])
elif mode == 'captions':
    assert '--skip-download' in args
    language = args[args.index('--sub-langs') + 1].replace('\\\\', '')
    output = root / ('video.' + language + '.vtt')
    output.write_text(os.environ.get('YTDLP_TEST_CAPTION',
        'WEBVTT\\n\\n00:00:01.000 --> 00:00:02.000\\nCaption text\\n'))
    print('__YTDLP_CAPTIONS__' + json.dumps({language: {'filepath': str(output)}}))
elif mode == 'empty_captions':
    print('__YTDLP_CAPTIONS__null')
elif mode == 'empty_media':
    output = root / 'empty.mp4'
    output.touch()
    print('__YTDLP_OUTPUT__' + str(output))
elif mode == 'diagnose':
    assert '--simulate' in args
    print('[debug] yt-dlp version test', file=sys.stderr)
    print('https://cdn.example.test/video?token=secret', file=sys.stderr)
if os.environ.get('YTDLP_TEST_WARNING'):
    print(os.environ['YTDLP_TEST_WARNING'], file=sys.stderr)
''', encoding='utf-8')
        stub.chmod(0o755)
        self.env = {
            **os.environ, 'PATH': str(self.bin), 'YTDLP_TEST_ROOT': str(self.root),
            'YTDLP_TEST_MODE': 'info', 'YTDLP_TEST_METADATA': '{"id":"video"}',
        }

    def run_cli(self, *arguments, script='download_video.py'):
        return subprocess.run(
            [sys.executable, str(Path(download_video.__file__).with_name(script)),
             'https://youtube.com/watch?v=video', *arguments],
            capture_output=True, text=True, env=self.env, timeout=10,
        )

    def test_metadata_omits_transport_data_and_preserves_content_and_warnings(self):
        self.env['YTDLP_TEST_METADATA'] = json.dumps({
            'id': 'video', 'title': 'Title', 'description': 'Description',
            'chapters': [{'start_time': 0, 'end_time': 5, 'title': 'Intro'}],
            'formats': [{'url': 'https://cdn.example.test/?token=secret'}] * 1000,
            'automatic_captions': {'pl': [{'url': 'https://captions.test/?token=secret'}]},
            '_version': {'version': '2026.10.26'},
        })
        self.env['YTDLP_TEST_WARNING'] = 'WARNING: example runtime warning'
        result = self.run_cli('--info-only')
        self.assertEqual(result.returncode, 0, result.stderr)
        info = json.loads(result.stdout)
        self.assertEqual(info['title'], 'Title')
        self.assertEqual(info['chapters'][0]['start_time'], 0)
        self.assertEqual(info['automatic_captions'], ['pl'])
        self.assertEqual(info['yt_dlp_version'], '2026.10.26')
        self.assertLess(len(result.stdout), 1000)
        self.assertNotIn('secret', result.stdout)
        self.assertIn('runtime warning', result.stderr)

    def test_missing_dependency_is_an_actionable_failure(self):
        self.env['PATH'] = str(self.root / 'missing')
        result = self.run_cli('--info-only')
        self.assertEqual(result.returncode, 1)
        self.assertIn('yt-dlp is not available on PATH', result.stderr)
        self.assertEqual(result.stdout, '')

    def test_captions_return_only_a_verified_vtt_path(self):
        self.env['YTDLP_TEST_MODE'] = 'captions'
        result = self.run_cli('--captions', 'pl-orig', '--output', str(self.root))
        self.assertEqual(result.returncode, 0, result.stderr)
        path = Path(result.stdout.strip())
        self.assertTrue(path.read_text().startswith('WEBVTT'))
        self.assertEqual(path.name, 'video.pl-orig.vtt')
        args = json.loads((self.root / 'arguments.json').read_text())
        self.assertIn('--no-playlist', args)
        self.assertIn('--ignore-config', args)

    def test_missing_captions_and_empty_media_are_failures(self):
        for mode, arguments in (
            ('empty_captions', ['--captions', 'pl']), ('empty_media', []),
            ('captions', ['--captions', 'pl']),
        ):
            with self.subTest(mode=mode):
                self.env['YTDLP_TEST_MODE'] = mode
                self.env['YTDLP_TEST_CAPTION'] = '<html>Access denied</html>'
                result = self.run_cli(*arguments)
                self.assertEqual(result.returncode, 1)
                self.assertIn('failed', result.stderr)
                self.assertEqual(result.stdout, '')

    def test_rejects_multi_language_requests_before_network_access(self):
        for language in ('all', 'pl,en', 'en.*'):
            with self.subTest(language=language):
                result = self.run_cli('--captions', language)
                self.assertEqual(result.returncode, 2)
                self.assertFalse((self.root / 'arguments.json').exists())

    def test_network_failures_preserve_error_and_redact_urls(self):
        for error, expected in (
            ('ERROR: HTTP Error 403: Forbidden', 'HTTP 403 alone does not identify'),
            ('ERROR: Failed to resolve www.youtube.com', 'sandbox permissions'),
            ('ERROR: HTTP Error 429: Too Many Requests', 'HTTP Error 429'),
        ):
            with self.subTest(error=error):
                self.env['YTDLP_TEST_MODE'] = 'error'
                self.env['YTDLP_TEST_ERROR'] = error + ' https://cdn.test/?token=secret'
                result = self.run_cli('--info-only')
                self.assertEqual(result.returncode, 1)
                self.assertIn(error, result.stderr)
                self.assertIn(expected, result.stderr)
                self.assertNotIn('secret', result.stderr)
                self.assertEqual(result.stdout, '')

    def test_diagnostics_simulate_and_redact_transport_urls(self):
        self.env['YTDLP_TEST_MODE'] = 'diagnose'
        result = self.run_cli('--diagnose')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('yt-dlp version test', result.stderr)
        self.assertNotIn('secret', result.stderr)
        self.assertFalse(list(self.root.glob('*.mp4')))

    def test_malformed_metadata_is_a_failure_without_raw_output(self):
        self.env['YTDLP_TEST_METADATA'] = 'invalid https://cdn.test/?token=secret'
        result = self.run_cli('--info-only')
        self.assertEqual(result.returncode, 1)
        self.assertIn('invalid metadata JSON', result.stderr)
        self.assertNotIn('secret', result.stderr)
        self.assertEqual(result.stdout, '')


class UrlExtractionTest(unittest.TestCase):
    def test_filters_lookalike_hosts(self):
        text = (
            "keep https://youtu.be/abc and "
            "drop https://youtube.com.example.test/watch?v=1"
        )

        self.assertEqual(
            extract_urls.extract_urls_from_text(text),
            ["https://youtu.be/abc"],
        )

    def test_dash_reads_piped_input(self):
        script = Path(extract_urls.__file__)
        result = subprocess.run(
            [sys.executable, str(script), "-"],
            input="watch https://vimeo.com/123",
            capture_output=True,
            check=False,
            text=True,
        )

        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout), ["https://vimeo.com/123"])


if __name__ == "__main__":
    unittest.main()
