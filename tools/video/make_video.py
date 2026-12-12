#!/usr/bin/env python3
import argparse, os, re, subprocess, tempfile, wave

VOICE = "Tingting (中文（中国大陆）)"


def run(args):
    subprocess.run(args, check=True)


def tts(text, path, rate=55, voice=VOICE):
    aiff = path + ".aiff"
    wav = path + ".wav"
    if voice.startswith("edge:"):
        venv = os.path.expanduser("~/Library/Application Support/OpenLawyer/tts-venv/bin/edge-tts")
        if os.path.isfile(venv) and os.access(venv, os.X_OK):
            mp3 = path + ".mp3"
            percent = max(-30, min(40, (rate - 130) // 2))
            rate_arg = f"+{percent}%" if percent >= 0 else f"{percent}%"
            try:
                run([venv, "--voice", voice[5:], "--rate", rate_arg,
                     "--text", text, "--write-media", mp3])
                run(["ffmpeg", "-y", "-v", "error", "-i", mp3,
                     "-ar", "22050", "-ac", "1", wav])
                with wave.open(wav) as f:
                    return wav, f.getnframes() / f.getframerate()
            except Exception:
                pass
        voice = VOICE
    run(["say", "-v", voice, "-r", str(rate), "-o", aiff, text])
    run(["ffmpeg", "-y", "-v", "error", "-i", aiff, "-ar", "22050", "-ac", "1", wav])
    with wave.open(wav) as f:
        duration = f.getnframes() / f.getframerate()
    return wav, duration


def wrap(text, width=14):
    text = re.sub(r"\s+", "", text)
    lines = [text[i:i + width] for i in range(0, len(text), width)]
    return "\n".join(lines[:6])


def make_slide(text, output, size=60, width=14):
    txt = output + ".txt"
    with open(txt, "w") as f:
        f.write(wrap(text, width))
    vf = (
        f"drawtext=font='PingFang SC':textfile='{txt}':fontcolor=white:"
        f"fontsize={size}:line_spacing=20:x=(w-text_w)/2:y=(h-text_h)/2"
    )
    run([
        "ffmpeg", "-y", "-v", "error",
        "-f", "lavfi", "-i", "color=c=0x0C0D10:s=1080x1920:d=1",
        "-vf", vf, "-frames:v", "1", output
    ])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--title", required=True)
    parser.add_argument("--script", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--rate", type=int, default=55)
    parser.add_argument("--voice", default=VOICE)
    parser.add_argument("--intro", default="")
    parser.add_argument("--outro", default="")
    args = parser.parse_args()

    tmp = tempfile.mkdtemp(prefix="openlawyer-video-")
    sentences = [s.strip() for s in re.split(r"[。！？!?]", args.script) if len(s.strip()) > 3][:8]
    if not sentences:
        sentences = [args.title]

    title_png = os.path.join(tmp, "title.png")
    make_slide(args.intro.strip() or args.title, title_png, size=84, width=10)
    slides = [(title_png, 1.6)]
    wavs = []

    for i, sentence in enumerate(sentences):
        wav, duration = tts(sentence, os.path.join(tmp, f"s{i}"), rate=args.rate, voice=args.voice)
        png = os.path.join(tmp, f"s{i}.png")
        make_slide(sentence, png)
        slides.append((png, duration + 0.4))
        wavs.append((wav, duration))

    outro_text = args.outro.strip()
    outro_png = None
    if outro_text:
        outro_png = os.path.join(tmp, "outro.png")
        make_slide(outro_text, outro_png, size=64, width=12)
        slides.append((outro_png, 1.0))

    concat = os.path.join(tmp, "concat.txt")
    with open(concat, "w") as f:
        for path, duration in slides:
            f.write(f"file '{path}'\nduration {duration:.3f}\n")
        f.write(f"file '{slides[-1][0]}'\n")

    audio = os.path.join(tmp, "audio.wav")
    silence = b"\x00\x00" * int(0.4 * 22050)
    with wave.open(audio, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(22050)
        out.writeframes(b"\x00\x00" * int(1.6 * 22050))
        for i, (wav, _) in enumerate(wavs):
            with wave.open(wav) as f:
                out.writeframes(f.readframes(f.getnframes()))
            if i < len(wavs) - 1:
                out.writeframes(silence)
        if outro_png:
            out.writeframes(b"\x00\x00" * int(1.0 * 22050))

    run([
        "ffmpeg", "-y", "-v", "error",
        "-f", "concat", "-safe", "0", "-i", concat,
        "-i", audio,
        "-vf", "fps=30,format=yuv420p",
        "-c:v", "libx264", "-preset", "medium", "-crf", "18",
        "-c:a", "aac", "-b:a", "128k",
        "-shortest", "-movflags", "+faststart", args.out
    ])
    print(args.out)


if __name__ == "__main__":
    main()
