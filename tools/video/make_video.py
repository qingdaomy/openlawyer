#!/usr/bin/env python3
"""OpenLawyer 图文成片：配音 + AI 画面 + 字幕卡 + ffmpeg。

如果配置了远程文生图（ComfyUI），每一句口播都会配一张 AI 画面，
字幕压在画面上；生图失败时自动退回纯色渐变卡片，视频流程不中断。
"""
import argparse
import importlib.util
import os
import re
import subprocess
import sys
import tempfile
import wave
from concurrent.futures import ThreadPoolExecutor

VOICE = "Tingting (中文（中国大陆）)"

IMAGE_STYLE = (
    "深色极简商业摄影，电影级侧光，低饱和灰蓝调，浅景深，大面积留白便于排版。"
    "画面主体：{scene}。"
    "纯视觉画面，画面中不得出现任何文字、汉字、字母、数字、标志、水印、排版稿。"
)

SCENES = [
    (["劳动", "工伤", "工资", "辞退", "裁员", "试用期", "社保"],
     "一间安静的现代办公室，桌面摊开的劳动合同与钢笔，窗外是写字楼玻璃幕墙"),
    (["合同", "协议", "条款", "违约", "签署"],
     "深色木桌上的一份文件与金属钢笔特写，纸面只有模糊横线，没有可读文字"),
    (["公司", "股权", "股东", "上市", "并购", "董事"],
     "现代写字楼玻璃幕墙仰拍，冷调光线，几何线条"),
    (["婚姻", "离婚", "子女", "抚养", "继承", "遗嘱"],
     "傍晚客厅的一束光落在空沙发上，安静克制"),
    (["交通事故", "赔偿", "醉驾"],
     "夜晚城市道路的长曝光光轨，湿漉漉的沥青反光"),
    (["刑事", "辩护", "取保", "诈骗", "判刑"],
     "昏暗法庭里的木质法台与法槌特写，背景虚化"),
    (["知识产权", "商标", "专利", "侵权", "著作权"],
     "创意工作室的桌面，设计稿与铅笔，暖色台灯"),
    (["房产", "租赁", "物业", "买房", "二手房"],
     "住宅楼道里的一扇门与一串钥匙特写，自然光"),
    (["债", "欠款", "执行", "借贷", "担保"],
     "账本、计算器与一叠整齐的文件，桌面俯拍"),
    (["网络", "数据", "隐私", "信息", "算法"],
     "服务器机房的冷光通道，细密的数据光线"),
    (["谣言", "辟谣", "转发", "舆论", "热搜"],
     "手机屏幕的冷光映在深色桌面上，背景虚化的城市夜景"),
    (["税务", "发票", "合规", "监管"],
     "办公桌上摊开的票据与放大镜，俯拍，冷调"),
    (["医疗", "医院", "事故", "鉴定"],
     "医院走廊的尽头一束光，安静无人"),
    (["涉外", "跨境", "出海", "海关"],
     "港口集装箱与远处的货轮，清晨薄雾"),
]


def scene_for(text):
    for keys, scene in SCENES:
        if any(k in text for k in keys):
            return scene
    return "抽象的金属天平与柔和光带，深色背景，几何构图"


def run(args):
    subprocess.run(args, check=True)


def load_comfy():
    here = os.path.dirname(os.path.abspath(__file__))
    for candidate in (
        os.path.join(here, "comfy-gen.py"),
        os.path.expanduser("~/Library/Application Support/OpenLawyer/tools/comfy-gen.py"),
    ):
        if os.path.isfile(candidate):
            spec = importlib.util.spec_from_file_location("comfy_gen", candidate)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            return module
    return None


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


def make_slide(text, output, size=60, width=14, background=None):
    txt = output + ".txt"
    with open(txt, "w") as f:
        f.write(wrap(text, width))

    drawtext = (
        f"drawtext=font='PingFang SC':textfile='{txt}':fontcolor=white:"
        f"fontsize={size}:line_spacing=22:x=(w-text_w)/2:y=(h-text_h)/2"
    )

    if background and os.path.isfile(background):
        vf = (
            "scale=1080:1920:force_original_aspect_ratio=increase,"
            "crop=1080:1920,eq=brightness=-0.20:saturation=0.85,"
            f"{drawtext}:box=1:boxcolor=0x000000@0.52:boxborderw=46"
        )
        run([
            "ffmpeg", "-y", "-v", "error",
            "-loop", "1", "-i", background,
            "-vf", vf, "-frames:v", "1", "-update", "1", output
        ])
        return

    vf = f"{drawtext}"
    run([
        "ffmpeg", "-y", "-v", "error",
        "-f", "lavfi", "-i", "gradients=s=1080x1920:c0=0x0C0D10:c1=0x1A2233:d=1",
        "-vf", vf, "-frames:v", "1", output
    ])


def image_prompt(title, sentence):
    # Never pass the headline text through: the model would paint it as glyphs.
    return IMAGE_STYLE.format(scene=scene_for(title + sentence))


def build_images(comfy, endpoint, title, sentences, tmp, timeout, steps,
                 width=768, height=1344, budget=4):
    """Generate one 1080x1920 background per sentence; failures return None."""
    if comfy is None:
        return []

    base = endpoint or None
    try:
        probe = comfy.probe(base)
    except Exception:  # noqa: BLE001
        return []
    if not probe.get("reachable"):
        print(f"文生图不可用：{probe.get('error')}", file=sys.stderr)
        return []
    if not (probe.get("unet_on_disk") or probe.get("unet")):
        print("文生图不可用：服务端没有扩散模型", file=sys.stderr)
        return []

    # Rendering on one GPU is slow, so cap the number of pictures and reuse
    # them across the script instead of paying per sentence.
    count = max(1, min(budget, len(sentences)))
    picks = [round(i * (len(sentences) - 1) / max(1, count - 1)) for i in range(count)] if count > 1 else [0]
    picks = sorted(set(picks))

    def one(index):
        out = os.path.join(tmp, f"bg{index}.png")
        try:
            comfy.generate(image_prompt(title, sentences[index]), "", width, height,
                           steps=steps, out=out, timeout=timeout, base=base,
                           models=probe)
            return index, out
        except Exception as exc:  # noqa: BLE001
            print(f"第 {index} 张配图失败：{exc}", file=sys.stderr)
            return index, None

    rendered = {}
    with ThreadPoolExecutor(max_workers=1) as pool:
        for index, path in pool.map(one, picks):
            rendered[index] = path

    # Map every sentence to the closest rendered picture.
    backgrounds = []
    for i in range(len(sentences)):
        nearest = min(rendered, key=lambda p: abs(p - i)) if rendered else None
        backgrounds.append(rendered.get(nearest) if nearest is not None else None)
    return backgrounds


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--title", required=True)
    parser.add_argument("--script", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--rate", type=int, default=55)
    parser.add_argument("--voice", default=VOICE)
    parser.add_argument("--intro", default="")
    parser.add_argument("--outro", default="")
    parser.add_argument("--images", choices=["auto", "on", "off"], default="auto")
    parser.add_argument("--image-endpoint", default="")
    parser.add_argument("--image-steps", type=int, default=8)
    parser.add_argument("--image-timeout", type=int, default=420)
    parser.add_argument("--image-budget", type=int, default=4)
    parser.add_argument("--image-width", type=int, default=768)
    parser.add_argument("--image-height", type=int, default=1344)
    args = parser.parse_args()

    tmp = tempfile.mkdtemp(prefix="openlawyer-video-")
    sentences = [s.strip() for s in re.split(r"[。！？!?]", args.script) if len(s.strip()) > 3][:8]
    if not sentences:
        sentences = [args.title]

    backgrounds = [None] * len(sentences)
    title_background = None
    if args.images != "off":
        comfy = load_comfy()
        if comfy is None:
            print("找不到 comfy-gen.py，跳过 AI 配图", file=sys.stderr)
        else:
            title_bg_path = os.path.join(tmp, "bg_title.png")
            try:
                probe = comfy.probe(args.image_endpoint or None)
                if probe.get("reachable") and (probe.get("unet_on_disk") or probe.get("unet")):
                    comfy.generate(
                        image_prompt(args.title, ""), "", args.image_width, args.image_height,
                        steps=args.image_steps, out=title_bg_path,
                        timeout=args.image_timeout,
                        base=args.image_endpoint or None, models=probe,
                    )
                    title_background = title_bg_path
                else:
                    print(f"文生图不可用：{probe.get('error') or '服务端没有模型'}",
                          file=sys.stderr)
            except Exception as exc:  # noqa: BLE001
                print(f"片头配图失败：{exc}", file=sys.stderr)

            backgrounds = build_images(
                comfy, args.image_endpoint, args.title, sentences, tmp,
                args.image_timeout, args.image_steps,
                width=args.image_width, height=args.image_height,
                budget=args.image_budget,
            )
            backgrounds = (backgrounds + [None] * len(sentences))[:len(sentences)]

    title_png = os.path.join(tmp, "title.png")
    make_slide(args.intro.strip() or args.title, title_png, size=84, width=10,
               background=title_background)
    slides = [(title_png, 1.6)]
    wavs = []

    for i, sentence in enumerate(sentences):
        wav, duration = tts(sentence, os.path.join(tmp, f"s{i}"), rate=args.rate, voice=args.voice)
        png = os.path.join(tmp, f"s{i}.png")
        make_slide(sentence, png, background=backgrounds[i])
        slides.append((png, duration + 0.4))
        wavs.append((wav, duration))

    outro_text = args.outro.strip()
    outro_png = None
    if outro_text:
        outro_png = os.path.join(tmp, "outro.png")
        make_slide(outro_text, outro_png, size=64, width=12,
                   background=title_background)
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
