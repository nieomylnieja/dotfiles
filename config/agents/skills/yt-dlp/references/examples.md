# Request examples

## Analyze a supplied video

User: "Obejrzyj ten film i ustal, jakie dysze poleca autor: URL."

Inspect metadata and retrieve the original captions into a temporary directory.
Read the relevant timestamps. Inspect frames if the part is only visible on
screen. Base the answer on that evidence and identify any remaining uncertainty.
Keep playback silent unless the user explicitly requests playback.

## Download a video

User: "Download URL in 720p to DIRECTORY."

Run `scripts/download_video.py URL --quality 720p --output DIRECTORY`.
Report the verified path, or preserve the exact redacted error.

## Extract audio

User: "Extract the audio from URL as FLAC to DIRECTORY."

Run `scripts/extract_audio.py URL --format flac --output DIRECTORY`.
Conversion to FLAC does not restore information lost in the source audio.

## A link without an operation

User: "Here is the video mentioned in the article: URL."

Continue the user's actual task. This message alone does not request media
retrieval or playback.
