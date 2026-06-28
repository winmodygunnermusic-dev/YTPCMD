# YTPCMD

`YTPCMD` is a Windows Command Prompt workflow for generating an old-school YouTube Poop (YTP) style remix from a source video using FFmpeg only.

The included script is designed for Windows 8.1-compatible `cmd.exe` syntax and does **not** require Python, PowerShell, Bash, or any non-FFmpeg helper tools at runtime.

## Files

- `ytp_remix.bat` — the remix generator batch script.
- `ffmpeg.exe` — must be placed in the same folder as `ytp_remix.bat` before running.
- `ffprobe.exe` — must be placed in the same folder as `ytp_remix.bat` before running.

## Basic usage

Open Command Prompt in the folder containing the batch file and FFmpeg binaries, then run:

```bat
ytp_remix.bat "input.mp4" "output.mp4"
```

Both input and output filenames may contain spaces:

```bat
ytp_remix.bat "C:\Videos\Source Clip.mp4" "C:\Videos\YTP Output.mp4"
```

The script writes a single MP4 output encoded with H.264 video and AAC audio.

## Reproducible randomness

Random remix choices are controlled by the `SEED` variable near the top of `ytp_remix.bat`:

```bat
set "SEED=8675309"
```

Using the same input file and the same seed produces the same sequence of clip choices and effects. Change the seed to generate a different remix.

## What the script randomizes

The script generates many short clips, usually between `0.1` and `1.5` seconds, and applies randomized YTP-style transformations before concatenating successful clips.

Video transformations include:

- Clip reversal
- Speed-up and slow-down
- Brief freeze frames
- Clip duplication
- Horizontal mirroring
- Slight rotation up to about ±5 degrees
- Hue and saturation shifts
- Brightness and contrast changes
- Noise
- Sharpening
- Blur
- Pixelation

Audio transformations include:

- Volume changes
- Pitch shifts using FFmpeg audio resampling and `atempo`
- Echo
- Crusher/distortion-style processing
- Low-pass and high-pass filtering
- Flanger

Audio and video filters are applied in the same per-clip FFmpeg command so timing changes stay synchronized as much as possible.

## Temporary files and cleanup

During a run, the script creates a temporary folder under `%TEMP%`, renders individual MP4 clip files there, creates a concat list, and then removes the temporary folder before exiting.

If a randomly generated clip fails to encode, the script reports that clip as skipped and continues with the remaining clips. If no clips can be generated successfully, the final concat step fails with an error.

## Requirements and limitations

- Use Windows 8.1 or newer Command Prompt.
- Keep `ffmpeg.exe` and `ffprobe.exe` beside `ytp_remix.bat`.
- Use an input video format that your FFmpeg build can decode.
- The input should include an audio stream for the full set of audio effects.
- Very long inputs may take significant time because each randomized clip is rendered separately before concatenation.
- Some filters require an FFmpeg build that includes common GPL/nonfree-compatible filter support, depending on where the binaries came from.

## Troubleshooting

### `ffmpeg.exe must be beside this batch file`

Copy `ffmpeg.exe` into the same directory as `ytp_remix.bat`.

### `ffprobe.exe must be beside this batch file`

Copy `ffprobe.exe` into the same directory as `ytp_remix.bat`.

### `Could not read input duration`

Confirm the input path is correct and that `ffprobe.exe` can read the video file.

### Output looks different after changing the seed

That is expected. The seed controls deterministic pseudo-random choices; changing it changes clip selection and effects.
