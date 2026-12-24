#!/usr/bin/env python3
"""OpenLawyer 律师说法成片：墨金律师风格 + 配音 + 动态画面 + 字幕 + ffmpeg。

视觉系统：
  - 深墨蓝底 + 香槟金强调色，宋体大标题 + 黑体字幕，律政刊物质感；
  - 片头强钩子标题卡 + 律师名片 + 章节编号；
  - 正文每句一景，配合法条索引、关键词金色高亮、底部进度条；
  - 片尾默认生成律师关注页，仍支持自定义片头片尾；
  - 有 ComfyUI 时生成律师行业风格画面，不可用时退回程序化法律主题视觉，
    视频流程不中断。
"""
import argparse
import importlib.util
import math
import os
import random
import re
import subprocess
import sys
import tempfile
import wave

try:
    import numpy as np
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
    HAS_PIL = True
except Exception:  # noqa: BLE001
    HAS_PIL = False
    np = None

VOICE = "com.apple.voice.compact.zh-CN.Tingting"
W, H = 1080, 1920
FPS = 30
FADE = 0.35

# ---------------------------------------------------------------------------
# Palette / typography
# ---------------------------------------------------------------------------

THEMES = {
    "gold": {
        "bg_top": (8, 12, 23),
        "bg_mid": (15, 23, 40),
        "bg_bottom": (7, 10, 18),
        "ink": (9, 13, 24),
        "gold": (214, 174, 108),
        "gold_soft": (176, 140, 86),
        "ivory": (246, 241, 229),
        "muted": (166, 172, 188),
        "panel": (9, 13, 24, 205),
    },
    "crimson": {
        "bg_top": (20, 8, 10),
        "bg_mid": (38, 15, 17),
        "bg_bottom": (11, 5, 6),
        "ink": (18, 8, 9),
        "gold": (222, 184, 124),
        "gold_soft": (176, 122, 88),
        "ivory": (248, 240, 228),
        "muted": (184, 166, 158),
        "panel": (17, 7, 8, 205),
    },
    "ink": {
        "bg_top": (7, 16, 20),
        "bg_mid": (12, 31, 38),
        "bg_bottom": (5, 11, 14),
        "ink": (6, 13, 16),
        "gold": (201, 184, 130),
        "gold_soft": (142, 150, 122),
        "ivory": (238, 243, 236),
        "muted": (154, 171, 172),
        "panel": (6, 13, 16, 205),
    },
}

LEGAL_KEYWORDS = [
    "民法典", "刑法", "劳动法", "劳动合同法", "公司法", "民事诉讼法",
    "行政诉讼法", "治安管理处罚法", "司法解释", "最高人民法院",
    "保证责任", "连带责任", "担保", "保证人", "见证人", "借条", "欠条",
    "劳动合同", "经济补偿", "赔偿金", "工伤", "社保", "试用期", "辞退", "裁员",
    "股权", "股东", "董事", "并购", "章程", "清算",
    "离婚", "抚养权", "抚养费", "共同财产", "继承", "遗嘱", "遗产",
    "交通事故", "醉驾", "逃逸", "保险理赔",
    "刑事拘留", "取保候审", "诈骗", "判刑", "量刑", "缓刑", "不起诉",
    "商标", "专利", "著作权", "侵权", "商业秘密",
    "房产", "二手房", "租赁", "物业", "过户",
    "执行", "失信", "限高", "财产保全", "仲裁", "起诉", "诉讼时效",
    "隐私", "个人信息", "数据合规", "谣言", "诽谤", "名誉权",
    "税务", "发票", "合规", "行政处罚", "监管",
    "医疗事故", "司法鉴定", "涉外", "跨境", "海关",
    "法院", "判决", "裁定", "证据", "合同", "违约", "风险", "维权", "责任",
]


def _font_candidates(kind):
    """Return [(path, index)] ordered by preference for serif/sans."""
    songti = "/System/Library/Fonts/Supplemental/Songti.ttc"
    hiragino = "/System/Library/Fonts/Hiragino Sans GB.ttc"
    heiti = "/System/Library/Fonts/STHeiti Medium.ttc"
    kaiti = "/System/Library/Fonts/Supplemental/Kaiti.ttc"
    if kind == "serif_black":
        return [(songti, 0), (songti, 1), (heiti, 1)]
    if kind == "serif_bold":
        return [(songti, 1), (songti, 0), (heiti, 1)]
    if kind == "serif":
        return [(songti, 6), (songti, 1), (heiti, 1)]
    if kind == "sans_bold":
        return [(hiragino, 2), (heiti, 1), (songti, 1)]
    if kind == "sans":
        return [(hiragino, 0), (heiti, 1), (songti, 6)]
    if kind == "kai":
        return [(kaiti, 0), (songti, 1), (heiti, 1)]
    return [(heiti, 1)]


_FONT_CACHE = {}


def font(kind, size):
    key = (kind, int(size))
    if key in _FONT_CACHE:
        return _FONT_CACHE[key]
    for path, index in _font_candidates(kind):
        if not os.path.isfile(path):
            continue
        try:
            face = ImageFont.truetype(path, int(size), index=index)
            _FONT_CACHE[key] = face
            return face
        except Exception:  # noqa: BLE001
            continue
    face = ImageFont.load_default()
    _FONT_CACHE[key] = face
    return face


# ---------------------------------------------------------------------------
# Script / scene helpers
# ---------------------------------------------------------------------------

SCENES = [
    (["劳动", "工伤", "工资", "辞退", "裁员", "试用期", "社保"],
     "明亮克制的律师事务所会客区，深色西装袖口与摊开的劳动合同文件，窗外城市天际线，暖金侧光"),
    (["合同", "协议", "条款", "违约", "签署"],
     "深色胡桃木律所会议桌上的皮质合同文件夹与金属钢笔，背后整面法律藏书墙，暖金台灯光，浅景深"),
    (["公司", "股权", "股东", "上市", "并购", "董事"],
     "商务写字楼高层律所会议室，落地窗外的城市天际线，桌面合上的深蓝文件夹，冷调与暖金交错"),
    (["婚姻", "离婚", "子女", "抚养", "继承", "遗嘱"],
     "傍晚柔光下的律师事务所谈话室，两把相对的空椅子与一束暖光，安静克制"),
    (["交通事故", "赔偿", "醉驾"],
     "夜晚湿漉漉的城市街道，车灯长曝光光轨，玻璃幕墙映出暖金灯光，电影感"),
    (["刑事", "辩护", "取保", "诈骗", "判刑"],
     "庄重的木质法庭内部，法槌与厚重法典特写，背景虚化，暗调暖金轮廓光"),
    (["知识产权", "商标", "专利", "侵权", "著作权"],
     "知识产权律所工作台，设计手稿、商标图样文件与放大镜，暖色台灯，专业编辑感"),
    (["房产", "租赁", "物业", "买房", "二手房"],
     "住宅门口的一串钥匙与购房合同文件夹，自然侧光，浅景深，律师行业商业摄影"),
    (["债", "欠款", "执行", "借贷", "担保", "借条", "保证"],
     "深色桌面俯拍，借条文件、计算器与金属签字笔，法律书籍边缘入镜，暖金侧光"),
    (["网络", "数据", "隐私", "信息", "算法", "AI"],
     "律所会议室里的笔记本电脑与冷色数据光带，屏幕不发可读文字，深蓝配暖金点缀"),
    (["谣言", "辟谣", "转发", "舆论", "热搜"],
     "律师在暗色会议桌前查看手机，屏幕冷光映亮桌面卷宗，背景虚化的城市夜景"),
    (["税务", "发票", "合规", "监管"],
     "律所办公室桌面上的票据文件夹与放大镜，专业文件堆叠，暖光俯拍"),
    (["医疗", "医院", "事故", "鉴定"],
     "医院走廊的尽头一束光，安静无人，冷调与暖金对比，电影级构图"),
    (["涉外", "跨境", "出海", "海关"],
     "清晨港口集装箱与远处货轮，城市天际线薄雾与金色晨光，高端商业摄影"),
]

IMAGE_STYLE = (
    "律师行业专业视觉，律政大片质感，中国执业律师题材的商业摄影，"
    "深墨蓝与香槟暖金配色，电影级侧逆光，低饱和高级灰，浅景深，杂志编辑风格，"
    "主体位于画面上半部，下半部暗部留白便于字幕排版。"
    "画面主体：{scene}。"
    "纯视觉画面，画面中不得出现任何文字、汉字、字母、数字、标志、水印、印章、排版稿。"
)


def scene_for(text):
    for keys, scene in SCENES:
        if any(k in text for k in keys):
            return scene
    return "律所内的黄铜天平、厚重法典与深色木质桌面，暖金色轮廓光，深墨蓝背景，专业法律行业摄影"


def motif_for(text, seed=0):
    keys_map = [
        (["劳动", "工伤", "工资", "辞退", "裁员", "试用期", "社保", "合同", "协议", "条款", "违约", "签署"], "document"),
        (["公司", "股权", "股东", "上市", "并购", "董事", "写字楼", "商务"], "columns"),
        (["婚姻", "离婚", "子女", "抚养", "继承", "遗嘱", "房产", "租赁", "物业", "买房", "二手房", "家"], "shield"),
        (["交通事故", "赔偿", "醉驾", "车", "债", "欠款", "执行", "借贷", "担保", "借条"], "gavel"),
        (["刑事", "辩护", "取保", "诈骗", "判刑", "法庭", "判", "天平", "法典"], "scales"),
        (["网络", "数据", "隐私", "信息", "算法", "AI", "谣言", "热搜", "手机"], "phone"),
        (["知识产权", "商标", "专利", "侵权", "著作权", "创意"], "lock"),
        (["涉外", "跨境", "出海", "海关", "公司", "上市"], "city"),
    ]
    for keys, motif in keys_map:
        if any(k in text for k in keys):
            return motif
    return ["scales", "gavel", "columns", "document", "shield"][seed % 5]


def clean_title(text):
    t = re.sub(r"\s+", " ", str(text or "").replace("\n", " ").replace("**", "").replace("__", "").replace("#", "")).strip()
    t = re.sub(r"^(?:口播标题|视频标题|文案标题|推荐标题|标题)\s*[：:]\s*", "", t)
    t = re.sub(r"^(?:AI|人工智能)\s*(?:生成|制作|分析)?(?:过程|说明|记录)?\s*[：:]\s*", "", t)
    return t.strip("《》“”\"' ")


def clean_script(text):
    """只保留要念出来的口播正文：去掉口播标题/正文标签、分镜/字幕/发布标题、
    模型流程说明和 AI 生成提示词等，绝不让这些字进入配音或字幕。"""
    meta_words = [
        "标题已锁定", "标题锁定", "文案已锁定", "现在走「生成成片」", "规格如下",
        "回复「直接进成片」", "请审片", "请确认是否", "回复直接进成片",
    ]
    skip_labels = [
        "口播标题", "文案标题", "视频标题", "推荐标题", "发布标题", "备选标题", "标题",
        "封面标题", "分镜脚本", "分镜", "画面", "镜头", "字幕", "角标字幕", "封面",
        "备注", "说明", "提示", "标签", "话题", "关键词", "核心事实", "切入角度",
        "引用法条", "可引用法条", "合规边界", "片头", "片尾",
    ]
    keep_labels = {
        "口播稿", "口播文案", "口播正文", "正文", "视频文案", "文案", "逐字稿", "解说词", "旁白", "配音稿"
    }
    bare_skip = {"正文", "口播稿", "口播文案", "口播正文", "文案", "标题", "口播标题", "分镜脚本", "画面", "字幕", "片头", "片尾"}
    cut_markers = ["发布标题", "推荐标题", "备选标题", "分镜脚本", "画面提示词", "生图提示词"]
    lines = []
    stopped = False
    stop_labels = ("发布标题", "推荐标题", "备选标题", "分镜脚本", "画面提示词", "生图提示词")
    for raw in str(text or "").replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        if stopped:
            break
        line = raw.strip()
        if not line:
            continue
        line = re.sub(r"^#{1,6}\s*", "", line)
        line = line.replace("**", "").replace("__", "").strip()
        if not line:
            continue
        if re.match(r"^[-*_]\s*([-*_]\s*){2,}$", line):
            continue
        if line.startswith(stop_labels):
            break
        for marker in cut_markers:
            m = re.search(re.escape(marker) + r"\s*[：:]", line)
            if m:
                if m.start() == 0:
                    stopped = True
                    line = ""
                else:
                    line = line[:m.start()].strip()
                    stopped = True
                break
        if not line:
            continue
        if any(word in line for word in meta_words):
            continue
        if re.match(r"^(?:AI|人工智能)\s*(?:生成|制作|分析)?(?:过程|说明|记录|提示词)\s*[：:]", line):
            continue
        if re.match(r"^(?:生成|分析|思考|制作)过程\s*[：:]", line):
            continue
        if re.match(r"^(?:以下|下面).{0,20}(?:文案|口播|脚本|视频)", line):
            continue
        if re.match(r"^(?:已为|已帮)(?:您|你).{0,20}(?:生成|整理|写好|完成)", line):
            continue
        handled_label = False
        m = re.match(r"^([^：:]{1,12})\s*[：:]\s*(.*)$", line)
        if m:
            label = m.group(1).replace(" ", "").replace("\u3000", "").strip()
            tail = m.group(2).strip()
            if any(label == p or label.startswith(p) for p in skip_labels):
                continue
            if label in keep_labels or any(label.endswith(k) and len(label) <= len(k) + 4 for k in keep_labels):
                line = tail
                if not line:
                    continue
                handled_label = True
        if not handled_label and line in bare_skip:
            continue
        line = re.sub(r"^\s*(?:[-*•·]|\d+[.、．)）])\s*", "", line)
        line = re.sub(r"[（(【\[]\s*(?:AI|人工智能)(?:生成|辅助|制作)?\s*[）)】\]]", "", line)
        line = line.strip()
        if len(line) > 1 and ((line.startswith("“") and line.endswith("”")) or (line.startswith('"') and line.endswith('"'))):
            line = line[1:-1].strip()
        if len(line) <= 2:
            continue
        lines.append(line)
    merged = " ".join(lines)
    merged = re.sub(r"\s+", " ", merged).strip().strip("“”\"")
    return merged


def split_sentences(script, max_scenes=16):
    clean = clean_script(script)
    raw_parts = [p.strip(" ，,、；;") for p in re.split(r"[。！？!?；;\n]+", clean) if p.strip(" ，,、；;")]
    chunks = []
    for part in raw_parts:
        part = part.strip()
        if not part:
            continue
        if len(part) <= 32:
            chunks.append(part)
            continue
        pieces = [p.strip() for p in re.split(r"(?<=[，,、：:])", part) if p.strip()]
        buf = ""
        for piece in pieces:
            if buf and len(buf) + len(piece) > 30:
                chunks.append(buf.strip("，,、：:"))
                buf = piece
            else:
                buf += piece
        if buf:
            chunks.append(buf.strip("，,、：:"))
    chunks = [c for c in chunks if len(c) > 3]
    if not chunks:
        chunks = ["法律不是冰冷的条文，而是每个人生活的底线。"]
    while len(chunks) > max_scenes:
        i = min(range(len(chunks) - 1), key=lambda k: len(chunks[k]) + len(chunks[k + 1]))
        chunks[i:i + 2] = [chunks[i] + "，" + chunks[i + 1]]
    return chunks


def extract_citation(text):
    law = re.search(r"《[^》]{1,20}》", text)
    article = re.search(r"第[一二三四五六七八九十百千零〇两\d]{1,6}条", text)
    if law and article:
        return f"{law.group(0)}{article.group(0)}"[:26]
    if law:
        return law.group(0)[:26]
    if article:
        return f"法条 · {article.group(0)}"[:26]
    return ""


def highlight_spans(text):
    """Return a list of (char, highlighted) for keyword emphasis."""
    marks = [False] * len(text)
    patterns = [re.escape(k) for k in sorted(LEGAL_KEYWORDS, key=len, reverse=True)]
    patterns += [r"\d+(?:\.\d+)?%?", r"[一二三四五六七八九十百千万亿]+(?:元|万|年|个月|天|日)"]
    for pattern in patterns:
        for m in re.finditer(pattern, text):
            for i in range(m.start(), m.end()):
                marks[i] = True
    # Do not paint an entire very long sentence gold.
    if sum(marks) > len(text) * 0.45:
        marks = [False] * len(text)
    return [(ch, marks[i]) for i, ch in enumerate(text)]


def wrap_chars(text, face, max_width):
    lines = []
    line = ""
    for ch in text:
        if ch == "\n":
            lines.append(line)
            line = ""
            continue
        trial = line + ch
        if face.getlength(trial) <= max_width:
            line = trial
            continue
        if ch in "，。！？：；、）》」』】”’":
            line += ch
            lines.append(line)
            line = ""
        else:
            if line:
                lines.append(line)
            line = ch
    if line:
        lines.append(line)
    return lines


def split_clauses(text):
    out = []
    buf = ""
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == "—" and i + 1 < len(text) and text[i + 1] == "—":
            if buf:
                out.append(buf)
                buf = ""
            while i < len(text) and text[i] == "—":
                buf += text[i]
                i += 1
            continue
        buf += ch
        if ch in "，,。！？!?；;：:、":
            while i + 1 < len(text) and text[i + 1] in "”’）》」』】":
                i += 1
                buf += text[i]
            out.append(buf)
            buf = ""
        i += 1
    if buf:
        out.append(buf)
    return out or [text]


def wrap_smart(text, face, max_width):
    """Wrap on Chinese punctuation first so captions never bisect a word
    across a clause boundary when the clause fits on one line."""
    clauses = split_clauses(text)
    lines = []
    current = ""
    for clause in clauses:
        trial = current + clause
        if face.getlength(trial) <= max_width:
            current = trial
            continue
        if current:
            lines.append(current)
            current = ""
        if face.getlength(clause) <= max_width:
            current = clause
        else:
            broken = wrap_chars(clause, face, max_width)
            lines.extend(broken[:-1])
            current = broken[-1] if broken else ""
    if current:
        lines.append(current)
    return lines


def all_clauses_fit(text, face, max_width):
    return all(face.getlength(clause) <= max_width for clause in split_clauses(text))


def fit_wrapped(text, kind, max_width, max_lines, start_size, min_size=38, line_factor=1.42):
    # First try a slightly smaller size so every clause stays on one line
    # and words are never split mid-clause.
    for shrink in range(0, 15, 2):
        size = start_size - shrink
        if size < min_size:
            break
        face = font(kind, size)
        if not all_clauses_fit(text, face, max_width):
            continue
        lines = wrap_smart(text, face, max_width)
        if len(lines) <= max_lines:
            return face, lines, size
    size = start_size
    while size >= min_size:
        face = font(kind, size)
        lines = wrap_smart(text, face, max_width)
        if len(lines) <= max_lines:
            return face, lines, size
        size -= 4
    face = font(kind, min_size)
    limited = wrap_smart(text, face, max_width)
    return face, limited[:max_lines], min_size


# ---------------------------------------------------------------------------
# Background art
# ---------------------------------------------------------------------------

def gradient_base(w, h, palette):
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    top = np.array(palette["bg_top"], dtype=np.float32)
    mid = np.array(palette["bg_mid"], dtype=np.float32)
    bottom = np.array(palette["bg_bottom"], dtype=np.float32)
    upper = top[None, None, :] * (1 - y[..., None] * 2) + mid[None, None, :] * (y[..., None] * 2)
    lower = mid[None, None, :] * (1 - (y[..., None] - 0.5) * 2) + bottom[None, None, :] * ((y[..., None] - 0.5) * 2)
    arr = np.where(y[..., None] < 0.5, upper, lower)
    arr = np.repeat(arr, w, axis=1).astype(np.uint8)
    return Image.fromarray(arr).convert("RGBA")


def add_glow(img, cx, cy, rx, ry, color, strength=110):
    w, h = img.size
    xs = np.arange(w, dtype=np.float32)[None, :]
    ys = np.arange(h, dtype=np.float32)[:, None]
    dist = ((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2
    mask = np.exp(-dist * 2.2) * strength
    mask = np.clip(mask, 0, 255).astype(np.uint8)
    layer = Image.new("RGBA", (w, h), tuple(color) + (0,))
    layer.putalpha(Image.fromarray(mask))
    img.alpha_composite(layer)


def add_grain(img, amount=7, seed=0):
    rng = np.random.default_rng(seed)
    arr = np.array(img.convert("RGB"), dtype=np.int16)
    noise = rng.normal(0, amount, arr.shape[:2])[..., None]
    arr = np.clip(arr + noise, 0, 255).astype(np.uint8)
    return Image.fromarray(arr).convert("RGBA")


def add_vignette(img):
    w, h = img.size
    xs = np.linspace(-1, 1, w, dtype=np.float32)[None, :]
    ys = np.linspace(-1, 1, h, dtype=np.float32)[:, None]
    d = np.sqrt(xs * xs * 0.85 + ys * ys)
    mask = np.clip((d - 0.55) * 0.9, 0, 0.75)
    shade = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shade.putalpha(Image.fromarray((mask * 255).astype(np.uint8)))
    img.alpha_composite(shade)


def draw_fine_grid(draw, palette):
    gold = palette["gold"]
    for x in range(0, W + 1, 108):
        draw.line([(x, 0), (x, H)], fill=gold + (10,), width=1)
    for y in range(0, H + 1, 108):
        draw.line([(0, y), (W, y)], fill=gold + (8,), width=1)
    # corner editorial brackets
    m = 44
    for pts in [
        [(m, m + 46), (m, m), (m + 46, m)],
        [(W - m - 46, m), (W - m, m), (W - m, m + 46)],
        [(m, H - m - 46), (m, H - m), (m + 46, H - m)],
        [(W - m - 46, H - m), (W - m, H - m), (W - m, H - m - 46)],
    ]:
        draw.line(pts, fill=gold + (85,), width=2)
    # diagonal hairline
    draw.line([(W - 340, 0), (W, 420)], fill=gold + (26,), width=1)
    draw.line([(0, H - 420), (340, H)], fill=gold + (22,), width=1)


def draw_motif_layer(motif, palette, center=(540, 760), scale=1.0, alpha=64):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    gold = palette["gold"]
    c = gold + (alpha,)
    soft = gold + (max(20, alpha // 2),)
    cx, cy = center
    s = scale

    def P(x, y):
        return (cx + x * s, cy + y * s)

    if motif == "scales":
        # beam, pillar, pans
        d.line([P(-250, -150), P(250, -150)], fill=c, width=max(3, int(7 * s)))
        d.line([P(0, -150), P(0, 190)], fill=c, width=max(3, int(6 * s)))
        d.ellipse([P(-16, -188), P(16, -156)], outline=c, width=max(3, int(5 * s)))
        d.line([P(-90, 205), P(90, 205)], fill=c, width=max(3, int(8 * s)))
        d.line([P(-42, 190), P(42, 190)], fill=c, width=max(3, int(6 * s)))
        for side in (-1, 1):
            x = side * 250
            d.line([P(x, -150), P(x - 58 * side, -10)], fill=soft, width=max(2, int(3 * s)))
            d.line([P(x, -150), P(x + 58 * side, -10)], fill=soft, width=max(2, int(3 * s)))
            d.arc([P(x - 86, -36), P(x + 86, 74)], 0, 180, fill=c, width=max(4, int(7 * s)))
            d.line([P(x - 86, 28), P(x + 86, 28)], fill=soft, width=max(2, int(3 * s)))
            d.arc([P(x - 50, -8), P(x + 50, 62)], 0, 180, fill=soft, width=max(2, int(2 * s)))
    elif motif == "gavel":
        layer2 = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d2 = ImageDraw.Draw(layer2)
        # rotate a gavel drawn around canvas center
        d2.rounded_rectangle([cx - 130, cy - 220, cx + 130, cy - 80], radius=34, outline=c, width=max(4, int(8 * s)))
        d2.line([cx - 110, cy - 130, cx - 330, cy + 150], fill=c, width=max(7, int(26 * s)))
        d2.line([cx - 330, cy + 150, cx - 360, cy + 190], fill=c, width=max(7, int(18 * s)))
        layer2 = layer2.rotate(-32, resample=Image.BICUBIC, center=(cx, cy))
        layer.alpha_composite(layer2)
        d = ImageDraw.Draw(layer)
        d.rounded_rectangle([cx - 250, cy + 190, cx + 170, cy + 250], radius=22, outline=soft, width=max(3, int(5 * s)))
        d.line([cx - 120, cy + 168, cx + 120, cy + 168], fill=soft, width=max(2, int(3 * s)))
    elif motif == "columns":
        base_y = cy + 230
        d.polygon([P(-360, -70), P(0, -240), P(360, -70)], outline=c, width=max(4, int(7 * s)))
        d.line([P(-360, -70), P(360, -70)], fill=c, width=max(4, int(7 * s)))
        d.line([P(-330, 238), P(330, 238)], fill=c, width=max(4, int(8 * s)))
        d.line([P(-300, 210), P(300, 210)], fill=soft, width=max(2, int(4 * s)))
        for x in (-250, -85, 85, 250):
            d.rectangle([P(x - 38, -52), P(x + 38, 210)], outline=c, width=max(3, int(5 * s)))
            for i in (-18, 0, 18):
                d.line([P(x + i, -28), P(x + i, 188)], fill=soft, width=max(1, int(2 * s)))
            d.line([P(x - 48, -64), P(x + 48, -64)], fill=c, width=max(2, int(5 * s)))
        _ = base_y
    elif motif == "document":
        for i, (dx, dy) in enumerate([(150, 70), (75, 35), (0, 0)]):
            x0, y0 = cx - 210 + dx, cy - 280 + dy
            x1, y1 = x0 + 420, y0 + 560
            d.rounded_rectangle([x0, y0, x1, y1], radius=20, outline=c if i == 0 else soft, width=max(3, int(6 * s)))
            if i == 0:
                for k in range(5):
                    ly = y0 + 90 + k * 66
                    d.line([(x0 + 70, ly), (x1 - 70 - (k % 2) * 80, ly)], fill=soft, width=max(3, int(5 * s)))
                d.ellipse([x1 - 168, y1 - 168, x1 - 48, y1 - 48], outline=c, width=max(3, int(5 * s)))
                d.ellipse([x1 - 142, y1 - 142, x1 - 74, y1 - 74], outline=soft, width=max(2, int(3 * s)))
                # pen
                d.line([P(-280, 260), P(-140, -10)], fill=c, width=max(4, int(12 * s)))
                d.polygon([P(-140, -10), P(-118, -58), P(-152, -24)], fill=soft)
    elif motif == "shield":
        pts = [P(0, -290), P(230, -190), P(200, 100), P(0, 290), P(-200, 100), P(-230, -190)]
        d.polygon(pts, outline=c, width=max(4, int(8 * s)))
        d.line([P(0, -290), P(0, 290)], fill=soft, width=max(2, int(3 * s)))
        d.arc([P(-120, -120), P(120, 120)], 200, 340, fill=c, width=max(4, int(7 * s)))
        d.line([P(-80, 40), P(-10, 110), P(110, -70)], fill=c, width=max(5, int(11 * s)), joint="curve")
    elif motif == "phone":
        d.rounded_rectangle([P(-150, -300), P(150, 300)], radius=44, outline=c, width=max(4, int(7 * s)))
        d.rounded_rectangle([P(-112, -236), P(112, 238)], radius=20, outline=soft, width=max(2, int(3 * s)))
        d.line([P(-40, 268), P(40, 268)], fill=c, width=max(3, int(5 * s)))
        for k in range(3):
            y = -140 + k * 110
            d.rounded_rectangle([P(-76, y), P(76, y + 70)], radius=12, outline=soft, width=max(2, int(3 * s)))
            d.line([P(-46, y + 24), P(38 - k * 22, y + 24)], fill=soft, width=max(2, int(4 * s)))
            d.line([P(-46, y + 48), P(16, y + 48)], fill=soft, width=max(2, int(4 * s)))
    elif motif == "lock":
        d.arc([P(-120, -240), P(120, 20)], 180, 360, fill=c, width=max(4, int(9 * s)))
        d.line([P(-120, -110), P(-120, -20)], fill=c, width=max(4, int(9 * s)))
        d.line([P(120, -110), P(120, -20)], fill=c, width=max(4, int(9 * s)))
        d.rounded_rectangle([P(-170, -30), P(170, 280)], radius=28, outline=c, width=max(4, int(8 * s)))
        d.ellipse([P(-28, 80), P(28, 136)], outline=c, width=max(4, int(7 * s)))
        d.line([P(0, 132), P(0, 206)], fill=c, width=max(4, int(8 * s)))
    elif motif == "city":
        rng = random.Random(7)
        x = -390
        while x < 390:
            bw = rng.randint(54, 108)
            bh = rng.randint(170, 440)
            d.rectangle([P(x, 250 - bh), P(x + bw, 250)], outline=soft, width=max(2, int(4 * s)))
            for wy in range(int(250 - bh + 34), 236, 48):
                for wx in range(int(x + 16), int(x + bw - 18), 28):
                    if rng.random() > 0.4:
                        d.rectangle([P(wx, wy), P(wx + 10, wy + 16)], fill=soft)
            x += bw + 14
        d.line([P(-400, 250), P(400, 250)], fill=c, width=max(3, int(5 * s)))
    else:
        d.ellipse([P(-220, -220), P(220, 220)], outline=c, width=max(4, int(7 * s)))
        d.line([P(-120, 0), P(120, 0)], fill=c, width=max(3, int(5 * s)))

    # frame ring accents behind motif
    r = 330 * s
    d.arc([cx - r, cy - r, cx + r, cy + r], 205, 335, fill=soft, width=2)
    d.arc([cx - r, cy - r, cx + r, cy + r], 25, 155, fill=soft, width=2)
    return layer


def make_abstract_bg(text, seed, palette, show_motif=True, prefer_motif=None):
    img = gradient_base(W, H, palette)
    add_glow(img, W * 0.72, H * 0.30, 560, 620, palette["gold"], 78)
    add_glow(img, W * 0.18, H * 0.78, 520, 560, (70, 88, 128), 55)
    draw = ImageDraw.Draw(img)
    draw_fine_grid(draw, palette)
    if show_motif:
        primary = prefer_motif or motif_for(text, seed)
        alternates = [m for m in ["scales", "gavel", "document", "columns", "shield", "city", "phone", "lock"] if m != primary]
        if prefer_motif or seed % 2 == 0:
            motif = primary
        else:
            motif = alternates[(seed // 2) % len(alternates)]
        layer = draw_motif_layer(motif, palette, center=(540, 760), scale=1.06, alpha=58)
        layer = layer.filter(ImageFilter.GaussianBlur(0.4))
        img.alpha_composite(layer)
    # soft light sweep lines
    for i in range(3):
        y = 250 + i * 46
        draw.line([(64, y), (64 + 180 + i * 60, y)], fill=palette["gold"] + (46 - i * 10,), width=2)
    add_vignette(img)
    img = add_grain(img, 3, seed)
    return img.convert("RGB")


def grade_ai_bg(path, palette, seed):
    src = Image.open(path).convert("RGB")
    src = ImageOps.fit(src, (W, H), method=Image.LANCZOS, centering=(0.5, 0.42))
    src = ImageOps.autocontrast(src, cutoff=1)
    lum = ImageOps.grayscale(src)
    duotone = ImageOps.colorize(
        lum,
        black=palette["bg_top"],
        mid=palette["bg_mid"],
        white=(206, 176, 122),
    )
    img = Image.blend(src, duotone, 0.58).convert("RGBA")
    # darken for typography and brand overlay
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ys = np.linspace(0, 1, H, dtype=np.float32)[:, None]
    alpha = np.where(ys < 0.30, 0.34, np.where(ys < 0.58, 0.30, 0.72))
    alpha = np.clip(alpha + (1 - np.abs(ys - 0.5) * 2) * 0.0, 0, 0.86)
    alpha_img = Image.fromarray((np.repeat(alpha, W, axis=1) * 255).astype(np.uint8))
    shade.putalpha(alpha_img)
    img.alpha_composite(shade)
    add_glow(img, W * 0.85, H * 0.12, 380, 380, palette["gold"], 36)
    draw = ImageDraw.Draw(img)
    draw_fine_grid(draw, palette)
    layer = draw_motif_layer(motif_for("", seed), palette, center=(540, 760), scale=1.0, alpha=30)
    img.alpha_composite(layer)
    add_vignette(img)
    img = add_grain(img, 3, seed)
    return img.convert("RGB")


# ---------------------------------------------------------------------------
# Foreground composition
# ---------------------------------------------------------------------------

def text_width(text, face):
    return face.getlength(text)


def draw_tracked(draw, xy, text, face, fill, tracking=0):
    x, y = xy
    for ch in text:
        draw.text((x, y), ch, font=face, fill=fill)
        x += face.getlength(ch) + tracking


def draw_brand_bar(fg, palette, right_label=""):
    d = ImageDraw.Draw(fg)
    gold = palette["gold"]
    ivory = palette["ivory"]
    # seal
    cx, cy, r = 104, 126, 29
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=gold + (235,), width=2)
    d.ellipse([cx - r + 6, cy - r + 6, cx + r - 6, cy + r - 6], outline=gold + (110,), width=1)
    seal_face = font("serif_bold", 30)
    d.text((cx - seal_face.getlength("法") / 2, cy - 21), "法", font=seal_face, fill=gold + (245,))
    # wordmark
    d.text((154, 94), "律师说法", font=font("serif_bold", 40), fill=ivory + (242,))
    draw_tracked(d, (155, 146), "LAWYER'S VIEW", font("sans", 17), gold + (190,), tracking=4)
    if right_label:
        face = font("sans_bold", 22)
        tw = face.getlength(right_label)
        d.text((W - 68 - tw, 118), right_label, font=face, fill=gold + (210,))
    d.line([(68, 196), (W - 68, 196)], fill=gold + (72,), width=1)
    d.line([(68, 196), (210, 196)], fill=gold + (230,), width=2)


def draw_highlighted_text(draw, lines_chars, x, top, face, palette, line_height, align="left"):
    gold = palette["gold"]
    ivory = palette["ivory"]
    y = top
    for line in lines_chars:
        # group contiguous runs by highlight flag
        runs = []
        for ch, hot in line:
            if runs and runs[-1][1] == hot:
                runs[-1][0].append(ch)
            else:
                runs.append([[ch], hot])
        total = sum(face.getlength("".join(chars)) for chars, _ in runs)
        cx = x if align == "left" else x + max(0, (W - 2 * x - total) / 2)
        for chars, hot in runs:
            text = "".join(chars)
            draw.text((cx, y), text, font=face, fill=(gold + (255,)) if hot else (ivory + (255,)))
            cx += face.getlength(text)
        y += line_height
    return y


def draw_wrapped_plain(draw, text, kind, size, x, top, max_width, palette, color,
                       line_factor=1.5, tracking=0):
    face = font(kind, size)
    lines = wrap_chars(text, face, max_width)
    y = top
    for line in lines:
        if tracking:
            draw_tracked(draw, (x, y), line, face, color, tracking=tracking)
        else:
            draw.text((x, y), line, font=face, fill=color)
        y += int(size * line_factor)
    return y, lines, face


def compose_title_fg(title, intro_text, lawyer, firm, areas, palette):
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    gold, ivory, muted = palette["gold"], palette["ivory"], palette["muted"]
    draw_brand_bar(fg, palette, "LEGAL BRIEF")

    # ghost issue number
    d.text((W - 300, 240), "01", font=font("serif_black", 210), fill=gold + (26,))

    main = (intro_text or title or "律师说法").strip()
    kicker = "本期话题"
    if intro_text and title and intro_text.strip() != title.strip():
        kicker = "本期话题"
    draw_tracked(d, (80, 420), kicker, font("sans_bold", 25), gold + (235,), tracking=8)
    d.line([(80, 472), (200, 472)], fill=gold + (225,), width=2)

    headline = main
    face, lines, size = fit_wrapped(headline, "serif_black", 920, 3, 112, min_size=68, line_factor=1.22)
    highlighted = []
    for line in lines:
        flagged = highlight_spans(line)
        # if nothing highlighted, keep whole line ivory; title keyword emphasis uses numbers/legal terms only
        highlighted.append(flagged)
    line_h = int(size * 1.24)
    top = 520
    y = draw_highlighted_text(d, highlighted, 80, top, face, palette, line_h)
    rule_y = min(y + 46, 1120)
    d.line([(80, rule_y), (80 + 250, rule_y)], fill=gold + (235,), width=4)

    sub_y = rule_y + 44
    if intro_text and title and intro_text.strip() != title.strip():
        sub_text = title
    else:
        sub_text = f"{lawyer}律师 · 专业法律解读" if lawyer else "专业法律解读"
    sub_end, _, _ = draw_wrapped_plain(d, sub_text, "sans", 34, 80, sub_y, 880, palette, ivory + (232,), line_factor=1.45)

    # lawyer card
    card_y = max(1280, min(1430, sub_end + 90))
    if card_y > 1510:
        card_y = 1380
    card_h = 280
    panel = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(panel)
    pd.rounded_rectangle([72, card_y, W - 72, card_y + card_h], radius=30,
                         fill=(9, 13, 24, 168), outline=gold + (88,), width=1)
    fg.alpha_composite(panel)
    d = ImageDraw.Draw(fg)

    # monogram seal
    mc = (164, card_y + 124)
    d.ellipse([mc[0] - 66, mc[1] - 66, mc[0] + 66, mc[1] + 66], fill=gold + (24,), outline=gold + (230,), width=3)
    d.ellipse([mc[0] - 54, mc[1] - 54, mc[0] + 54, mc[1] + 54], outline=gold + (120,), width=1)
    initial = (lawyer or "律")[:1]
    f_init = font("serif_bold", 60)
    d.text((mc[0] - f_init.getlength(initial) / 2, mc[1] - 45), initial, font=f_init, fill=gold + (245,))

    name = f"{lawyer}律师" if lawyer else "律师"
    d.text((260, card_y + 62), name, font=font("serif_bold", 54), fill=ivory + (250,))
    if firm:
        d.text((262, card_y + 138), firm, font=font("sans", 28), fill=muted + (235,))
    area_text = areas.strip() if areas else "法律服务 · 普法解读"
    area_y = card_y + (196 if firm else 146)
    draw_tracked(d, (262, area_y), "专业领域", font("sans_bold", 19), gold + (210,), tracking=3)
    area_end, _, _ = draw_wrapped_plain(d, area_text, "sans", 28, 376, area_y - 3, 610, palette, ivory + (232,), line_factor=1.35)

    # bottom sweep line + small label
    d.line([(72, 1740), (W - 72, 1740)], fill=gold + (64,), width=1)
    draw_tracked(d, (80, 1766), "LAWYER'S VIEW  ·  律师说法", font("sans", 20), muted + (200,), tracking=3)
    episode = "法律实务 · 案例解读"
    f_ep = font("sans", 20)
    d.text((W - 80 - f_ep.getlength(episode), 1766), episode, font=f_ep, fill=muted + (200,))
    _ = area_end
    return fg


def compose_body_fg(sentence, index, total, lawyer, firm, palette):
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    gold, ivory, muted = palette["gold"], palette["ivory"], palette["muted"]
    draw_brand_bar(fg, palette, f"CASE {index + 1:02d}/{total:02d}")

    # giant index numeral on the right
    d.text((W - 260, 250), f"{index + 1:02d}", font=font("serif_black", 190), fill=gold + (30,))

    # subtle vertical hairline + label
    d.line([(80, 760), (80, 1010)], fill=gold + (120,), width=2)
    # rotate label: draw small dots/issue
    draw_tracked(d, (100, 760), "LEGAL NOTE", font("sans", 16), gold + (140,), tracking=5)
    d.line([(100, 800), (420, 800)], fill=gold + (50,), width=1)

    citation = extract_citation(sentence)
    panel = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(panel)

    # caption panel sizing
    face, lines, size = fit_wrapped(sentence, "sans_bold", 790, 6, 62, min_size=42, line_factor=1.42)
    line_h = int(size * 1.44)
    panel_h = 106 + line_h * len(lines) + 38
    panel_bottom = 1572
    panel_top = panel_bottom - panel_h
    if panel_top < 980:
        panel_top = 980
    panel_x0, panel_x1 = 64, W - 64
    pd.rounded_rectangle([panel_x0, panel_top, panel_x1, panel_bottom], radius=30,
                         fill=palette["panel"], outline=gold + (78,), width=1)
    # gold accent bar
    pd.rounded_rectangle([panel_x0 + 26, panel_top + 40, panel_x0 + 36, panel_bottom - 40],
                         radius=6, fill=gold + (242,))
    # soft corner ticks
    pd.line([(panel_x0 + 22, panel_top + 22), (panel_x0 + 62, panel_top + 22)], fill=gold + (210,), width=2)
    panel = panel.filter(ImageFilter.GaussianBlur(0.1))
    fg.alpha_composite(panel)
    d = ImageDraw.Draw(fg)

    # citation chip above panel
    if citation:
        chip_face = font("sans_bold", 24)
        tw = chip_face.getlength(citation)
        chip_y = panel_top - 58
        chip_x0 = 64
        chip_x1 = chip_x0 + tw + 58
        d.rounded_rectangle([chip_x0, chip_y, chip_x1, chip_y + 42], radius=21,
                            fill=gold + (30,), outline=gold + (190,), width=1)
        d.ellipse([chip_x0 + 16, chip_y + 15, chip_x0 + 28, chip_y + 27], fill=gold + (240,))
        d.text((chip_x0 + 38, chip_y + 6), citation, font=chip_face, fill=gold + (250,))

    # caption lines with keyword highlights
    text_top = panel_top + 54
    line_chars = [highlight_spans(line) for line in lines]
    end_y = draw_highlighted_text(d, line_chars, 126, text_top, face, palette, line_h)
    _ = end_y

    # footer: brand + progress dots
    footer_y = 1658
    name = f"{lawyer}律师" if lawyer else "律师说法"
    d.text((68, footer_y), name, font=font("serif_bold", 30), fill=ivory + (228,))
    if firm:
        name_w = font("serif_bold", 30).getlength(name)
        d.ellipse([68 + name_w + 20, footer_y + 14, 68 + name_w + 28, footer_y + 22], fill=gold + (210,))
        d.text((68 + name_w + 40, footer_y + 2), firm, font=font("sans", 24), fill=muted + (212,))

    # segment progress bars
    bars_y = 1818
    gap = 10
    total_w = W - 136
    seg_w = (total_w - gap * (total - 1)) / max(1, total)
    for i in range(total):
        x0 = 68 + i * (seg_w + gap)
        x1 = x0 + seg_w
        if i < index:
            color = gold + (150,)
        elif i == index:
            color = gold + (252,)
        else:
            color = (255, 255, 255, 48)
        d.rounded_rectangle([x0, bars_y, x1, bars_y + 5], radius=2, fill=color)
    pager = f"{index + 1:02d} / {total:02d}"
    f_p = font("sans", 18)
    d.text((W - 68 - f_p.getlength(pager), 1768), pager, font=f_p, fill=muted + (180,))
    return fg


def compose_outro_fg(title, outro_text, lawyer, firm, areas, palette):
    fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(fg)
    gold, ivory, muted = palette["gold"], palette["ivory"], palette["muted"]
    draw_brand_bar(fg, palette, "END")

    # giant quote mark
    d.text((70, 360), "”", font=font("serif_black", 240), fill=gold + (70,))

    if outro_text.strip():
        main = outro_text.strip()
        face, lines, size = fit_wrapped(main, "serif_black", 890, 4, 88, min_size=52, line_factor=1.32)
        line_h = int(size * 1.34)
        top = 560
        y = top
        for line in lines:
            flagged = highlight_spans(line)
            y = draw_highlighted_text(d, [flagged], 86, y, face, palette, line_h)
        rule_y = min(y + 56, 1200)
    else:
        lines1 = "多懂一点法"
        lines2 = "少走一步弯路"
        d.text((86, 600), lines1, font=font("serif_black", 110), fill=ivory + (250,))
        d.text((86, 760), lines2, font=font("serif_black", 110), fill=gold + (250,))
        rule_y = 970

    d.line([(86, rule_y), (86 + 300, rule_y)], fill=gold + (235,), width=4)

    # follow line
    follow = f"关注{lawyer}律师" if lawyer else "关注「律师说法」"
    d.text((86, rule_y + 46), follow, font=font("serif_bold", 54), fill=ivory + (245,))
    tagline = "把复杂法律问题，讲清楚、讲明白" if not areas else f"专注 {areas.strip()}"
    end_y, _, _ = draw_wrapped_plain(d, tagline, "sans", 30, 86, rule_y + 136, 860, palette, muted + (235,), line_factor=1.45)

    if title:
        end_y2, _, _ = draw_wrapped_plain(d, f"本期：{title}", "sans", 24, 86, end_y + 16, 860, palette, gold + (200,), line_factor=1.4)
        end_y = end_y2

    # seal block at bottom
    seal_y = 1480
    cx = W // 2
    d.ellipse([cx - 72, seal_y - 72, cx + 72, seal_y + 72], outline=gold + (235,), width=3)
    d.ellipse([cx - 58, seal_y - 58, cx + 58, seal_y + 58], outline=gold + (110,), width=1)
    initial = (lawyer or "律")[:1]
    fi = font("serif_bold", 64)
    d.text((cx - fi.getlength(initial) / 2, seal_y - 48), initial, font=fi, fill=gold + (245,))
    name_line = f"{lawyer}律师" if lawyer else "律师说法"
    fn = font("serif_bold", 40)
    d.text((cx - fn.getlength(name_line) / 2, seal_y + 112), name_line, font=fn, fill=ivory + (240,))
    if firm:
        ff = font("sans", 26)
        d.text((cx - ff.getlength(firm) / 2, seal_y + 170), firm, font=ff, fill=muted + (230,))
    end_text = "下期见"
    fend = font("sans_bold", 22)
    draw_tracked(d, (cx - 54, 1818), "LAWYER'S VIEW  ·  下期见" if not end_text else "LAWYER'S VIEW  ·  下期见",
                 font("sans", 18), muted + (190,), tracking=3)
    return fg


# ---------------------------------------------------------------------------
# AI images
# ---------------------------------------------------------------------------

def run(args, check=True, capture=False):
    return subprocess.run(args, check=check, capture_output=capture)


def load_comfy():
    here = os.path.dirname(os.path.abspath(__file__))
    for candidate in (
        os.path.join(here, "comfy-gen.py"),
        os.path.join(here, "..", "media", "comfy-gen.py"),
        os.path.expanduser("~/Library/Application Support/OpenLawyer/tools/video/comfy-gen.py"),
        os.path.expanduser("~/Library/Application Support/OpenLawyer/tools/media/comfy-gen.py"),
        os.path.expanduser("~/Library/Application Support/OpenLawyer/tools/comfy-gen.py"),
    ):
        if os.path.isfile(candidate):
            spec = importlib.util.spec_from_file_location("comfy_gen", candidate)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            return module
    return None


_SYSTEM_VOICE_CACHE = {}


def _system_voice_candidates(preferred=""):
    candidates = []
    base = ""
    if preferred and not preferred.startswith("edge:"):
        base = preferred.split(" (")[0].strip()
        if preferred.startswith("com.apple."):
            candidates.append(preferred)
    mapping = {
        "Tingting": [
            "com.apple.voice.compact.zh-CN.Tingting",
            "Tingting (Chinese (China mainland))",
        ],
        "Meijia": [
            "com.apple.voice.compact.zh-TW.Meijia",
            "Meijia (Chinese (Taiwan))",
        ],
        "Sinji": [
            "com.apple.voice.compact.zh-HK.Sinji",
            "Sinji (Chinese (Hong Kong))",
        ],
        "Flo": [
            "com.apple.eloquence.zh-CN.Flo",
            "Flo (Chinese (China mainland))",
        ],
        "Eddy": [
            "com.apple.eloquence.zh-CN.Eddy",
            "Eddy (Chinese (China mainland))",
        ],
    }
    if base:
        candidates.extend(mapping.get(base, []))
        candidates.extend([base, f"{base} (Chinese (China mainland))"])
    candidates.extend([
        "com.apple.voice.compact.zh-CN.Tingting",
        "com.apple.voice.compact.zh-TW.Meijia",
        "com.apple.voice.compact.zh-HK.Sinji",
        "com.apple.eloquence.zh-CN.Eddy",
        "com.apple.eloquence.zh-CN.Flo",
        "Tingting (Chinese (China mainland))",
        "Meijia (Chinese (Taiwan))",
        "Eddy (Chinese (China mainland))",
    ])
    seen = set()
    return [c for c in candidates if c and not (c in seen or seen.add(c))]


def resolve_system_voice(preferred=""):
    """Pick a macOS system voice that actually renders audio.

    Localized display names (e.g. "Eddy (中文（中国大陆）)") can make `say`
    exit 0 while writing only ~10KB of silence, so we verify a probe file size.
    """
    cache_key = (preferred or "").split(" (")[0]
    if cache_key in _SYSTEM_VOICE_CACHE:
        return _SYSTEM_VOICE_CACHE[cache_key]
    probe = os.path.join(tempfile.gettempdir(), f"openlawyer-voice-probe-{os.getpid()}.aiff")
    chosen = None
    for candidate in _system_voice_candidates(preferred):
        ok = False
        try:
            subprocess.run(
                ["say", "-v", candidate, "-r", "130", "-o", probe, "这是配音测试。"],
                check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            ok = os.path.isfile(probe) and os.path.getsize(probe) > 30000
        except Exception:  # noqa: BLE001
            ok = False
        finally:
            try:
                os.remove(probe)
            except OSError:
                pass
        if ok:
            chosen = candidate
            break
    if not chosen:
        chosen = "com.apple.voice.compact.zh-CN.Tingting"
    _SYSTEM_VOICE_CACHE[cache_key] = chosen
    return chosen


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
                run([venv, "--voice", voice[5:], f"--rate={rate_arg}",
                     "--text", text, "--write-media", mp3])
                if not (os.path.isfile(mp3) and os.path.getsize(mp3) > 1000):
                    raise RuntimeError("edge-tts produced empty audio")
                run(["ffmpeg", "-y", "-v", "error", "-i", mp3,
                     "-ar", "22050", "-ac", "1", wav])
                with wave.open(wav) as f:
                    duration = f.getnframes() / f.getframerate()
                if duration > 0.1:
                    return wav, duration
            except Exception:  # noqa: BLE001
                pass
        voice = resolve_system_voice()
    else:
        voice = resolve_system_voice(voice)
    run(["say", "-v", voice, "-r", str(rate), "-o", aiff, text])
    if not os.path.isfile(aiff) or os.path.getsize(aiff) < 1200:
        fallback = resolve_system_voice()
        if fallback != voice:
            voice = fallback
            run(["say", "-v", voice, "-r", str(rate), "-o", aiff, text])
    run(["ffmpeg", "-y", "-v", "error", "-i", aiff, "-ar", "22050", "-ac", "1", wav])
    with wave.open(wav) as f:
        duration = f.getnframes() / f.getframerate()
    return wav, duration


def image_prompt(title, sentence):
    # Never pass the headline text through: the model would paint it as glyphs.
    return IMAGE_STYLE.format(scene=scene_for(title + " " + sentence))


def build_images(comfy, endpoint, title, sentences, tmp, timeout, steps,
                 width=768, height=1344, budget=4):
    """Generate one AI background per selected sentences; failures return None."""
    if comfy is None:
        return [None] * len(sentences)
    base = endpoint or None
    try:
        probe = comfy.probe(base)
    except Exception:  # noqa: BLE001
        return [None] * len(sentences)
    if not probe.get("reachable"):
        print(f"文生图不可用：{probe.get('error')}", file=sys.stderr)
        return [None] * len(sentences)
    if not (probe.get("unet_on_disk") or probe.get("unet")):
        print("文生图不可用：服务端没有扩散模型", file=sys.stderr)
        return [None] * len(sentences)

    # Rendering on one GPU is slow, so cap the number of pictures and reuse
    # them across the script instead of paying per sentence.
    count = max(1, min(budget, len(sentences)))
    picks = [round(i * (len(sentences) - 1) / max(1, count - 1)) for i in range(count)] if count > 1 else [0]
    picks = sorted(set(picks))

    def one(index):
        out = os.path.join(tmp, f"ai{index}.png")
        try:
            comfy.generate(image_prompt(title, sentences[index]), "", width, height,
                           steps=steps, out=out, timeout=timeout, base=base,
                           models=probe)
            return index, out
        except Exception as exc:  # noqa: BLE001
            print(f"第 {index + 1} 张配图失败：{exc}", file=sys.stderr)
            return index, None

    rendered = {}
    for index in picks:
        i, path = one(index)
        rendered[i] = path

    backgrounds = []
    for i in range(len(sentences)):
        keys = list(rendered.keys())
        nearest = min(keys, key=lambda p: abs(p - i)) if keys else None
        # Prefer a picture no earlier than the sentence when distances tie.
        backgrounds.append(rendered.get(nearest) if nearest is not None else None)
    return backgrounds


# ---------------------------------------------------------------------------
# Audio bed
# ---------------------------------------------------------------------------

def write_silence(out, seconds, sample_rate=22050):
    with wave.open(out, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(sample_rate)
        f.writeframes(b"\x00\x00" * int(seconds * sample_rate))


def build_bgm(total_seconds, out, scene_times, sample_rate=22050):
    if np is None:
        write_silence(out, total_seconds, sample_rate)
        return False
    n = int(total_seconds * sample_rate)
    t = np.arange(n, dtype=np.float64) / sample_rate
    audio = np.zeros(n, dtype=np.float64)
    # Soft minor/major progression, very low in the mix.
    chords = [
        [146.83, 174.61, 220.00],   # D minor
        [116.54, 146.83, 174.61],   # Bb major
        [130.81, 164.81, 196.00],   # C major
        [110.00, 138.59, 164.81],   # A minor-ish
    ]
    chord_len = max(4.0, total_seconds / max(1, math.ceil(total_seconds / 5.0)))
    for ci, chord in enumerate(chords):
        start = ci * chord_len
        while start < total_seconds:
            seg = min(chord_len, total_seconds - start)
            i0 = int(start * sample_rate)
            i1 = min(n, int((start + seg) * sample_rate))
            if i1 <= i0:
                break
            local = np.arange(i1 - i0) / sample_rate
            env = np.minimum(1.0, local / 0.9) * np.minimum(1.0, (seg - local) / 1.1)
            env = np.clip(env, 0, 1)
            tone = np.zeros_like(local)
            for f in chord:
                tone += np.sin(2 * math.pi * f * local) * 0.32
                tone += np.sin(2 * math.pi * f * 2.0 * local) * 0.06
            audio[i0:i1] += tone * env * 0.055
            start += chord_len * len(chords)
    # gentle title hit and outro chime
    hit_len = min(n, int(1.1 * sample_rate))
    if hit_len > 0:
        tt = np.arange(hit_len) / sample_rate
        audio[:hit_len] += np.sin(2 * math.pi * 58 * tt) * np.exp(-tt * 3.4) * 0.16
        audio[:hit_len] += np.sin(2 * math.pi * 87 * tt) * np.exp(-tt * 4.2) * 0.06
    if len(scene_times) >= 2:
        outro_t = sum(scene_times[:-1])
        i0 = int(outro_t * sample_rate)
        if i0 < n:
            seg = np.arange(n - i0) / sample_rate
            chime = (np.sin(2 * math.pi * 587.33 * seg) * 0.5
                     + np.sin(2 * math.pi * 880 * seg) * 0.3
                     + np.sin(2 * math.pi * 1174.66 * seg) * 0.15)
            chime *= np.exp(-seg * 1.8) * 0.055
            audio[i0:] += chime[:n - i0]
    # global fade in/out
    fade_in = min(n, int(0.8 * sample_rate))
    fade_out = min(n, int(1.6 * sample_rate))
    if fade_in:
        audio[:fade_in] *= np.linspace(0, 1, fade_in) ** 1.5
    if fade_out:
        audio[-fade_out:] *= np.linspace(1, 0, fade_out) ** 1.3
    audio = np.clip(audio, -0.35, 0.35)
    pcm = (audio * 32767).astype(np.int16)
    with wave.open(out, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(sample_rate)
        f.writeframes(pcm.tobytes())
    return True


def mix_audio(voice_wav, bgm_wav, out):
    run([
        "ffmpeg", "-y", "-v", "error",
        "-i", voice_wav, "-i", bgm_wav,
        "-filter_complex",
        "[0:a]volume=1.0[a0];[1:a]volume=1.0[a1];[a0][a1]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]",
        "-map", "[a]", "-ar", "44100", "-ac", "2", out
    ])


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

def render_clip(bg_path, fg_path, duration, out_path, zoom_to=1.055, frames_hint=0):
    frames = frames_hint or max(2, int(round(duration * FPS)))
    bg_filter = (
        f"zoompan=z='1+{zoom_to - 1:.4f}*on/{max(1, frames - 1)}':"
        f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':"
        f"d={frames}:s={W}x{H}:fps={FPS},format=yuv420p[bg]"
    )
    run([
        "ffmpeg", "-y", "-v", "error",
        "-i", bg_path,
        "-loop", "1", "-framerate", str(FPS), "-i", fg_path,
        "-filter_complex", f"{bg_filter};[bg][1:v]overlay=0:0:format=auto,format=yuv420p[v]",
        "-map", "[v]", "-frames:v", str(frames), "-r", str(FPS),
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "19", "-an",
        out_path
    ])


def render_fallback(title, intro, outro, sentences, wavs, durations, out, args, palette, lawyer, firm, areas):
    """Old ffmpeg-only path when Pillow is unavailable."""
    def wrap(text, width=14):
        text = re.sub(r"\s+", "", text)
        lines = [text[i:i + width] for i in range(0, len(text), width)]
        return "\n".join(lines[:6])

    def make_slide(text, output, size=60, width=14):
        txt = output + ".txt"
        with open(txt, "w") as f:
            f.write(wrap(text, width))
        drawtext = (
            f"drawtext=font='PingFang SC':textfile='{txt}':fontcolor=white:"
            f"fontsize={size}:line_spacing=22:x=(w-text_w)/2:y=(h-text_h)/2"
        )
        run([
            "ffmpeg", "-y", "-v", "error",
            "-f", "lavfi", "-i", "gradients=s=1080x1920:c0=0x0C0D10:c1=0x1A2233:d=1",
            "-vf", drawtext, "-frames:v", "1", output
        ])

    tmp = os.path.dirname(out)
    slides = []
    title_png = os.path.join(tmp, "fb_title.png")
    make_slide(intro or title, title_png, 84, 10)
    slides.append((title_png, 2.2))
    for i, s in enumerate(sentences):
        png = os.path.join(tmp, f"fb_s{i}.png")
        make_slide(s, png)
        slides.append((png, durations[i] + 0.55))
    outro_text = outro.strip() or (f"关注{lawyer}律师" if lawyer else "关注律师说法")
    outro_png = os.path.join(tmp, "fb_outro.png")
    make_slide(outro_text, outro_png, 64, 12)
    slides.append((outro_png, 2.4))

    concat = os.path.join(tmp, "fb_concat.txt")
    with open(concat, "w") as f:
        for path, duration in slides:
            f.write(f"file '{path}'\nduration {duration:.3f}\n")
        f.write(f"file '{slides[-1][0]}'\n")
    audio = os.path.join(tmp, "fb_audio.wav")
    with wave.open(audio, "wb") as o:
        o.setnchannels(1)
        o.setsampwidth(2)
        o.setframerate(22050)
        o.writeframes(b"\x00\x00" * int(2.2 * 22050))
        for i, (wav, _) in enumerate(wavs):
            with wave.open(wav) as f:
                o.writeframes(f.readframes(f.getnframes()))
            o.writeframes(b"\x00\x00" * int(0.55 * 22050))
        o.writeframes(b"\x00\x00" * int(2.4 * 22050))
    run([
        "ffmpeg", "-y", "-v", "error",
        "-f", "concat", "-safe", "0", "-i", concat,
        "-i", audio,
        "-vf", f"fps={FPS},format=yuv420p",
        "-c:v", "libx264", "-preset", "medium", "-crf", "19",
        "-c:a", "aac", "-b:a", "144k",
        "-shortest", "-movflags", "+faststart", out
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
    parser.add_argument("--images", choices=["auto", "on", "off"], default="auto")
    parser.add_argument("--image-endpoint", default="")
    parser.add_argument("--image-steps", type=int, default=8)
    parser.add_argument("--image-timeout", type=int, default=420)
    parser.add_argument("--image-budget", type=int, default=4)
    parser.add_argument("--image-width", type=int, default=768)
    parser.add_argument("--image-height", type=int, default=1344)
    parser.add_argument("--lawyer", default="")
    parser.add_argument("--firm", default="")
    parser.add_argument("--areas", default="")
    parser.add_argument("--style", choices=["gold", "crimson", "ink"], default="gold")
    parser.add_argument("--music", choices=["soft", "off"], default="soft")
    parser.add_argument("--skip-title", action="store_true")
    parser.add_argument("--skip-outro", action="store_true")
    parser.add_argument("--seed", type=int, default=0)
    args = parser.parse_args()

    palette = THEMES[args.style]
    lawyer = args.lawyer.strip()
    firm = args.firm.strip()
    areas = args.areas.strip()
    title = clean_title(args.title) or "律师说法"

    sentences = split_sentences(args.script)
    tmp = tempfile.mkdtemp(prefix="openlawyer-video-")

    # 1) TTS per sentence first, so scene durations follow real narration.
    wavs = []
    durations = []
    for i, sentence in enumerate(sentences):
        wav, duration = tts(sentence, os.path.join(tmp, f"s{i}"), rate=args.rate, voice=args.voice)
        wavs.append(wav)
        durations.append(duration)
    title_time = 0.0 if args.skip_title else 2.4
    gap = 0.55
    outro_time = 0.0 if args.skip_outro else 2.6
    scene_times = ([] if args.skip_title else [title_time]) + [d + gap for d in durations] + ([] if args.skip_outro else [outro_time])

    # 2) Optional AI lawyer-style backgrounds; fallback to procedural legal art.
    ai_backgrounds = [None] * len(sentences)
    ai_title_bg = None
    if HAS_PIL and args.images != "off":
        comfy = load_comfy()
        if comfy is None:
            print("找不到 comfy-gen.py，使用律师风格程序化画面", file=sys.stderr)
        else:
            try:
                probe = comfy.probe(args.image_endpoint or None)
            except Exception:  # noqa: BLE001
                probe = {"reachable": False, "error": "probe failed"}
            if probe.get("reachable") and (probe.get("unet_on_disk") or probe.get("unet")):
                if not args.skip_title:
                    title_bg_path = os.path.join(tmp, "ai_title.png")
                    try:
                        comfy.generate(
                            image_prompt(title, " ".join(sentences[:2])), "",
                            args.image_width, args.image_height,
                            steps=args.image_steps, out=title_bg_path,
                            timeout=args.image_timeout,
                            base=args.image_endpoint or None, models=probe,
                        )
                        ai_title_bg = title_bg_path
                    except Exception as exc:  # noqa: BLE001
                        print(f"片头配图失败：{exc}", file=sys.stderr)
                ai_backgrounds = build_images(
                    comfy, args.image_endpoint, title, sentences, tmp,
                    args.image_timeout, args.image_steps,
                    width=args.image_width, height=args.image_height,
                    budget=args.image_budget,
                )
            else:
                print(f"文生图不可用：{probe.get('error') or '服务端没有模型'}，使用律师风格程序化画面",
                      file=sys.stderr)

    if not HAS_PIL:
        print("未安装 Pillow，退回基础字幕卡模式", file=sys.stderr)
        render_fallback(title, args.intro, args.outro, sentences, wavs, durations, args.out,
                        args, palette, lawyer, firm, areas)
        print(args.out)
        return

    # 3) Build per-scene background + foreground and animated clips.
    seed = args.seed or int(os.environ.get("OPENLAWYER_VIDEO_SEED", "0") or "0")
    rng = random.Random(seed) if seed else random.Random()
    clips = []
    n_scenes = len(sentences)
    total_slots = len(scene_times)

    def make_scene(prefix, bg_img, fg_img, slot_time, zoom):
        bg_path = os.path.join(tmp, f"{prefix}_bg.png")
        fg_path = os.path.join(tmp, f"{prefix}_fg.png")
        clip_path = os.path.join(tmp, f"{prefix}.mp4")
        bg_img.convert("RGB").save(bg_path)
        fg_img.save(fg_path)
        render_clip(bg_path, fg_path, slot_time + (FADE if prefix != f"c{n_scenes + 1:02d}" else 0),
                    clip_path, zoom_to=zoom)
        return clip_path

    # Title card（可被律师要求跳过）
    body_offset = 0
    if not args.skip_title:
        if ai_title_bg:
            try:
                title_bg = grade_ai_bg(ai_title_bg, palette, rng.randint(0, 9999))
            except Exception:  # noqa: BLE001
                title_bg = make_abstract_bg(title, rng.randint(0, 9999), palette, prefer_motif="scales")
        else:
            title_bg = make_abstract_bg(title + " 天平 法典", 10, palette, prefer_motif="scales")
        title_fg = compose_title_fg(title, args.intro.strip(), lawyer, firm, areas, palette)
        clips.append(make_scene("c00", title_bg, title_fg, scene_times[0], 1.06))
        body_offset = 1

    # Body cards
    for i, sentence in enumerate(sentences):
        bg_src = None
        if ai_backgrounds[i]:
            try:
                bg_src = grade_ai_bg(ai_backgrounds[i], palette, 100 + i)
            except Exception:  # noqa: BLE001
                bg_src = None
        if bg_src is None:
            bg_src = make_abstract_bg(sentence, 100 + i + rng.randint(0, 50), palette)
        fg = compose_body_fg(sentence, i, n_scenes, lawyer, firm, palette)
        zoom = 1.045 + (i % 3) * 0.012
        clips.append(make_scene(f"c{i + 1:02d}", bg_src, fg, scene_times[body_offset + i], zoom))

    # Outro card（可被律师要求跳过）
    if not args.skip_outro:
        outro_bg = make_abstract_bg(title + " 天平 法典", 778, palette, prefer_motif="scales")
        outro_fg = compose_outro_fg(title, args.outro.strip(), lawyer, firm, areas, palette)
        clips.append(make_scene(f"c{n_scenes + 1:02d}", outro_bg, outro_fg, scene_times[body_offset + n_scenes], 1.04))

    # 4) Build audio with matching timeline.
    voice_wav = os.path.join(tmp, "voice.wav")
    sr = 22050
    with wave.open(voice_wav, "wb") as o:
        o.setnchannels(1)
        o.setsampwidth(2)
        o.setframerate(sr)
        o.writeframes(b"\x00\x00" * int(round(title_time * sr)))
        for wav, _ in zip(wavs, durations):
            with wave.open(wav) as f:
                o.writeframes(f.readframes(f.getnframes()))
            o.writeframes(b"\x00\x00" * int(round(gap * sr)))
        o.writeframes(b"\x00\x00" * int(round(outro_time * sr)))
    total_duration = sum(scene_times)
    final_audio = voice_wav
    if args.music == "soft" and np is not None:
        bgm_wav = os.path.join(tmp, "bgm.wav")
        if build_bgm(total_duration, bgm_wav, scene_times, sr):
            mixed = os.path.join(tmp, "mix.wav")
            try:
                mix_audio(voice_wav, bgm_wav, mixed)
                final_audio = mixed
            except Exception as exc:  # noqa: BLE001
                print(f"背景音乐混合失败：{exc}", file=sys.stderr)

    # 5) Crossfade clips and mux audio.
    if len(clips) == 1:
        cmd = [
            "ffmpeg", "-y", "-v", "error", "-i", clips[0], "-i", final_audio,
            "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "144k", "-shortest", "-movflags", "+faststart", args.out
        ]
        run(cmd)
    else:
        cmd = ["ffmpeg", "-y", "-v", "error"]
        for clip in clips:
            cmd += ["-i", clip]
        cmd += ["-i", final_audio]
        parts = []
        for i in range(len(clips)):
            parts.append(f"[{i}:v]settb=AVTB,setpts=PTS-STARTPTS,fps={FPS},format=yuv420p[v{i}]")
        prev = "v0"
        offset = scene_times[0]
        for i in range(1, len(clips)):
            label = f"x{i}"
            parts.append(
                f"[{prev}][v{i}]xfade=transition=fade:duration={FADE}:offset={offset:.3f}[{label}]"
            )
            prev = label
            if i < len(clips) - 1:
                offset += scene_times[i]
        cmd += [
            "-filter_complex", ";".join(parts),
            "-map", f"[{prev}]",
            "-map", f"{len(clips)}:a",
            "-t", f"{total_duration:.3f}",
            "-c:v", "libx264", "-preset", "medium", "-crf", "22",
            "-pix_fmt", "yuv420p", "-r", str(FPS),
            "-c:a", "aac", "-b:a", "144k",
            "-movflags", "+faststart", args.out
        ]
        try:
            run(cmd)
        except subprocess.CalledProcessError:
            # Fallback without transitions if xfade is unavailable.
            cmd2 = ["ffmpeg", "-y", "-v", "error"]
            for clip in clips:
                cmd2 += ["-i", clip]
            cmd2 += ["-i", final_audio]
            inputs = "".join(f"[{i}:v]" for i in range(len(clips)))
            parts2 = [f"{inputs}concat=n={len(clips)}:v=1:a=0[v]"]
            cmd2 += [
                "-filter_complex", ";".join(parts2),
                "-map", "[v]", "-map", f"{len(clips)}:a",
                "-t", f"{total_duration:.3f}",
                "-c:v", "libx264", "-preset", "medium", "-crf", "22",
                "-pix_fmt", "yuv420p", "-r", str(FPS),
                "-c:a", "aac", "-b:a", "144k",
                "-movflags", "+faststart", args.out
            ]
            run(cmd2)

    print(args.out)


if __name__ == "__main__":
    main()
