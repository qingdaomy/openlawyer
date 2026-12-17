#!/usr/bin/env python3
"""Build OpenLawyer's bundled legal-skill catalog.

Primary source: Decikingship/legal-agent-skills (MIT, pinned commit).
Supplemental sources: Apache-2.0 / MIT repositories pinned by commit that fill
practice-area gaps without duplicating the primary 70-skill catalog. Each
supplemental skill records its own source attribution in the generated JSON.

Usage:
    python3 tools/legal-skills/build_catalog.py \
        [--source PATH] [--supplemental-root PATH]

Without --source the script downloads the pinned upstream snapshot from GitHub.
Without --supplemental-root it downloads every pinned supplemental snapshot.
Output:
    packages/OpenLawyerCore/Sources/OpenLawyerCore/Resources/legal-skills-catalog.json
"""
from __future__ import annotations

import argparse
import io
import json
import re
import shutil
import tarfile
import tempfile
import urllib.request
from pathlib import Path

REPO = "Decikingship/legal-agent-skills"
REPO_URL = f"https://github.com/{REPO}"
COMMIT = "83df6b13a60b2dfeaf30001c7894bcb45a59fcc4"
COMMIT_DATE = "2026-10-14T15:32:20Z"
ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "packages/OpenLawyerCore/Sources/OpenLawyerCore/Resources/legal-skills-catalog.json"

SKILL_GROUPS = [
    ("core", "底座技能", "skills/core"),
    ("litigation", "诉讼技能", "skills/litigation"),
    ("nonlitigation", "非诉技能", "skills/nonlitigation"),
    ("utility", "工具技能", "skills/utility"),
]

CATEGORY_NAMES = {
    "core": "底座技能",
    "litigation": "诉讼技能",
    "nonlitigation": "非诉技能",
    "utility": "工具技能",
}

EXPERT_GROUPS = [
    ("诉讼争议", {
        "expert-administrative", "expert-bankruptcy", "expert-contract-case",
        "expert-criminal-defense", "expert-criminal-sentencing", "expert-enforcement",
        "expert-enforcement-hard", "expert-evidence", "expert-intake",
        "expert-litigation-drafting", "expert-litigation-response",
        "expert-litigation-strategy", "expert-opponent", "expert-pretrial",
        "expert-shareholder", "expert-similar-case-research",
    }),
    ("企业非诉", {
        "expert-china-business", "expert-data-compliance", "expert-dd-transaction",
        "expert-doc-engineering", "expert-inhouse", "expert-industry-compliance",
        "expert-ipo", "expert-new-business", "expert-regulatory", "expert-service-proposal",
    }),
    ("劳动用工", {"expert-labor", "expert-labor-employee", "expert-labor-employer"}),
    ("通用与交付", {
        "expert-citation-audit", "expert-client-communication", "expert-closing",
        "expert-contract-review", "expert-legal-training",
    }),
]

# Supplemental sources are pinned to commits whose LICENSE files were verified
# to be compatible with this repository's Apache-2.0 distribution:
# MIT, or Apache-2.0 (with NOTICE preserved for OpenLawKit).
SUPPLEMENTAL_SOURCES = {
    "feely0208": {
        "name": "feely0208/legal-skills",
        "url": "https://github.com/feely0208/legal-skills",
        "commit": "8729ed6ab52e26bd3948a92165efb6cc34d587b0",
        "commitDate": "2026-11-28T19:40:41+08:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 温州深鲸智能科技有限公司 (Wenzhou DeepWhale Intelligent Technology Co., Ltd.)",
        "local_dir": "feely0208__legal-skills",
    },
    "dainch": {
        "name": "dainch/my-skills",
        "url": "https://github.com/dainch/my-skills",
        "commit": "3f65193e027edb5770948af406aa6290ae825a4b",
        "commitDate": "2026-11-04T20:46:07+08:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 dainch",
        "local_dir": "dainch__my-skills",
    },
    "yel66026": {
        "name": "yel66026-stack/cn-criminal-defense-skill",
        "url": "https://github.com/yel66026-stack/cn-criminal-defense-skill",
        "commit": "0e9f7fb68882f877b5a7191add438ad0032ddaed",
        "commitDate": "2026-10-15T12:29:30+09:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 yel66026-stack and contributors",
        "local_dir": "yel66026-stack__cn-criminal-defense-skill",
    },
    "ibd": {
        "name": "Kianchales/ibd-skills",
        "url": "https://github.com/Kianchales/ibd-skills",
        "commit": "809ea1e7759c38c646d214d6ed2d4d7e08a4e918",
        "commitDate": "2026-12-13T00:30:11+08:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 Kianchales",
        "local_dir": "Kianchales__ibd-skills",
    },
    "openlawkit": {
        "name": "qwertyzhu/openlawkit",
        "url": "https://github.com/qwertyzhu/openlawkit",
        "commit": "a9a2a34fab6b2ade83525a81d60bbb5417261ae5",
        "commitDate": "2026-08-29T18:44:17+08:00",
        "license": "Apache-2.0",
        "copyright": "Copyright 2026 OpenLawKit contributors",
        "local_dir": "qwertyzhu__openlawkit",
    },
    "cnlawhub": {
        "name": "ZongziForu/cn-law-hub",
        "url": "https://github.com/ZongziForu/cn-law-hub",
        "commit": "8a62d5cbec94489dcb7a661dd0df411742a2a1e2",
        "commitDate": "2026-10-15T16:00:26+08:00",
        "license": "Apache-2.0",
        "copyright": "Copyright 2026 Qichen Yuan (ZongziForu)",
        "local_dir": "ZongziForu__cn-law-hub",
    },
    "soe": {
        "name": "HsuanZhao/SOE-Legal-Checker",
        "url": "https://github.com/HsuanZhao/SOE-Legal-Checker",
        "commit": "e8ed4b7583b1816ff1b63c5a8f10e2a328639338",
        "commitDate": "2026-07-08T23:27:35+08:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 赵璇律师 | 北京市百瑞（上海）律师事务所",
        "local_dir": "HsuanZhao__SOE-Legal-Checker",
    },
    "govproc": {
        "name": "zj-ai-lab/government-procurement-skills",
        "url": "https://github.com/zj-ai-lab/government-procurement-skills",
        "commit": "28f2336c127a600e00b8c6ac6e1cef3c9b82b24c",
        "commitDate": "2026-08-20T20:03:41+08:00",
        "license": "MIT",
        "copyright": "Copyright (c) 2026 cuplgjln-afk",
        "local_dir": "zj-ai-lab__government-procurement-skills",
    },
    "wesky820": {
        "name": "wesky820/cn-nonlit-legal-skills",
        "url": "https://github.com/wesky820/cn-nonlit-legal-skills",
        "commit": "6576ed6f67c7bd93017228d2734535577ba17a38",
        "commitDate": "2026-12-15T22:16:40+08:00",
        "license": "Apache-2.0",
        "copyright": "Copyright 2026 wesky820",
        "local_dir": "wesky820__cn-nonlit-legal-skills",
    },
}

# Curated supplemental skills: only non-duplicate practice gaps are included.
# source / id / name / path (directory or markdown file inside the source root)
SUPPLEMENTAL_SKILLS = [
    # --- feely0208/legal-skills (MIT): family, outbound data, cross-border, damages, preservation, enforcement, letters, hearing simulation, visualization, case-file notes
    ("feely0208", "legal-divorce-agreement", "离婚协议起草", "skills/legal-divorce-agreement", "nonlitigation"),
    ("feely0208", "legal-data-export", "数据出境合规路径", "skills/legal-data-export", "nonlitigation"),
    ("feely0208", "legal-crossborder-litigation", "涉外民商事诉讼", "skills/legal-crossborder-litigation", "litigation"),
    ("feely0208", "legal-damages-calc", "损害赔偿计算", "skills/legal-damages-calc", "utility"),
    ("feely0208", "legal-preservation", "财产保全申请", "skills/legal-preservation", "litigation"),
    ("feely0208", "legal-enforcement", "强制执行申请", "skills/legal-enforcement", "litigation"),
    ("feely0208", "legal-lawyer-letter", "律师函起草", "skills/legal-lawyer-letter", "nonlitigation"),
    ("feely0208", "legal-moot-court", "庭审模拟预演", "skills/legal-moot-court", "litigation"),
    ("feely0208", "legal-litigation-viz", "诉讼可视化", "skills/legal-litigation-viz", "utility"),
    ("feely0208", "legal-evidence-review-notes", "阅卷笔录", "skills/legal-evidence-review-notes", "litigation"),
    # --- dainch/my-skills (MIT): patent drafting, claim charts, online-loan defense
    ("dainch", "china-patent-writer", "中国专利撰写与答复", "china-patent-writer", "nonlitigation"),
    ("dainch", "claim-chart", "专利与要件对照表", "claim-chart", "litigation"),
    ("dainch", "loan-defense", "网贷与金融借款应诉", "loan-defense", "litigation"),
    # --- yel66026-stack/cn-criminal-defense-skill (MIT)
    ("yel66026", "cn-criminal-defense", "刑事辩护全流程", "skills/cn-criminal-defense", "litigation"),
    # --- Kianchales/ibd-skills (MIT): A-share investment-banking document workflow
    ("ibd", "ibd-doc-review", "IBD 投行格式复核", "skills/ibd-doc-review", "nonlitigation"),
    ("ibd", "ibd-doc-annotate", "IBD 批注与修订交付", "skills/ibd-doc-annotate", "nonlitigation"),
    ("ibd", "ibd-doc-write", "IBD 投行文档写作", "skills/ibd-doc-write", "nonlitigation"),
    ("ibd", "ibd-finance-review", "IBD 财务章节复核", "skills/ibd-finance-review", "nonlitigation"),
    ("ibd", "ibd-legal-review", "IBD 法律惯例复核", "skills/ibd-legal-review", "nonlitigation"),
    ("ibd", "ibd-methods-ops", "IBD 方法论学习与维护", "skills/ibd-methods-ops", "nonlitigation"),
    ("ibd", "ibd-methods-query", "IBD 方法论检索", "skills/ibd-methods-query", "nonlitigation"),
    ("ibd", "ibd-quality-gates", "IBD 投行质量校验", "skills/ibd-quality-gates", "nonlitigation"),
    # --- qwertyzhu/openlawkit (Apache-2.0)
    ("openlawkit", "contract-comment-review", "合同批注审查", "skills/contract-comment-review", "nonlitigation"),
    ("openlawkit", "legal-deadline-extractor", "法律期限提取", "skills/legal-deadline-extractor", "utility"),
    # --- ZongziForu/cn-law-hub (Apache-2.0)
    ("cnlawhub", "cn-law-hub", "中国官方法规检索", "SKILL.md", "core"),
    # --- HsuanZhao/SOE-Legal-Checker (MIT) uses lowercase skill.md
    ("soe", "soe-contract-review", "国企合同审查", "skill.md", "nonlitigation"),
    # --- zj-ai-lab/government-procurement-skills (MIT)
    ("govproc", "gp-bid-document", "政采投标文件生成", "gp-bid-document", "nonlitigation"),
    ("govproc", "gp-bid-scoring-analysis", "政采评分与报价分析", "gp-bid-scoring-analysis", "nonlitigation"),
    ("govproc", "gp-challenge-complaint", "政采质疑投诉救济", "gp-challenge-complaint", "nonlitigation"),
    ("govproc", "gp-lead-radar", "政采招标线索雷达", "gp-lead-radar", "nonlitigation"),
    ("govproc", "gp-mock-evaluation", "政采模拟评审", "gp-mock-evaluation", "nonlitigation"),
    ("govproc", "gp-procurement-inspection", "政采专项检查合规", "gp-procurement-inspection", "nonlitigation"),
    # --- wesky820/cn-nonlit-legal-skills (Apache-2.0): curated non-litigation gaps
    ("wesky820", "nonlit-nda-termination", "保密协议与合同变更解除", "01_商事合同起草审查与比对/保密协议快筛与合同变更解除清算", "nonlitigation"),
    ("wesky820", "nonlit-crossdoc-compare", "跨文档合同比对与隐蔽修改", "01_商事合同起草审查与比对/跨文档合同比对与隐蔽修改识别", "nonlitigation"),
    ("wesky820", "nonlit-three-meetings", "三会与审计委员会文件", "02_公司治理股权激励与新公司法/三会与审计委员会文件生成", "nonlitigation"),
    ("wesky820", "nonlit-capital-contribution", "新公司法认缴催缴与增减资", "02_公司治理股权激励与新公司法/新公司法认缴催缴失权与增资减资", "nonlitigation"),
    ("wesky820", "nonlit-equity-incentive", "股权激励方案与全套协议", "02_公司治理股权激励与新公司法/股权激励方案设计与全套协议", "nonlitigation"),
    ("wesky820", "nonlit-dd-management", "尽调资料管理与独立验收", "03_法律尽职调查与专项核查/尽调资料管理问题汇总与独立验收", "nonlitigation"),
    ("wesky820", "nonlit-capital-markets-dd", "资本市场专项核查底稿", "03_法律尽职调查与专项核查/资本市场深度专项核查底稿库", "nonlitigation"),
    ("wesky820", "nonlit-ma-fullcycle", "并购重组全流程与投后交割", "04_私募投融资并购重组与特殊交易/并购重组全流程与投后交割管理", "nonlitigation"),
    ("wesky820", "nonlit-pe-vc-docs", "私募投融资交易文件", "04_私募投融资并购重组与特殊交易/私募投融资全套交易文件起草与审查", "nonlitigation"),
    ("wesky820", "nonlit-abs-reits-claims", "资产证券化REITs与破产债权", "04_私募投融资并购重组与特殊交易/资产证券化公募REITs与破产债权审查", "nonlitigation"),
    ("wesky820", "nonlit-ai-filing", "AI 算法备案与产品上线", "05_企业专项合规数据安全与劳动人事/人工智能算法备案与新产品上线评估", "nonlitigation"),
    ("wesky820", "nonlit-soe-fdi-compliance", "央国企监管与外商投资合规", "05_企业专项合规数据安全与劳动人事/央国企国资监管与外商投资FDI合规", "nonlitigation"),
    ("wesky820", "nonlit-marketing-medical", "市场营销商标与医药合规", "05_企业专项合规数据安全与劳动人事/市场营销商标防撤三与医药食品合规", "nonlitigation"),
    ("wesky820", "nonlit-general-counsel", "常年法律顾问与行政听证", "06_常年法律顾问法律意见书与非诉函件/常法顾问日常咨询专项意见书与行政听证", "nonlitigation"),
    ("wesky820", "nonlit-report-proofread", "法律报告校对与核验", "06_常年法律顾问法律意见书与非诉函件/法律报告校对与逐段事实法规核验", "nonlitigation"),
]


def download_source(dest: Path) -> Path:
    return _download_commit(REPO, COMMIT, dest)


def _download_commit(repo: str, commit: str, dest: Path) -> Path:
    url = f"https://codeload.github.com/{repo}/tar.gz/{commit}"
    req = urllib.request.Request(url, headers={"User-Agent": "OpenLawyer-catalog-builder"})
    data = urllib.request.urlopen(req, timeout=120).read()
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tf:
        tf.extractall(dest)
    children = [p for p in dest.iterdir() if p.is_dir()]
    return children[0]


def parse_markdown(path: Path) -> tuple[str, str, str]:
    text = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    match = re.match(r"^---\n(.*?)\n---\n?", text, re.S)
    if not match:
        return "", "", text
    frontmatter = match.group(1)
    body = text[match.end():]
    name = re.search(r"^name:\s*(.+)$", frontmatter, re.M)
    desc = re.search(r"^description:\s*(.+)$", frontmatter, re.M)
    return (name.group(1).strip().strip('"') if name else "",
            desc.group(1).strip().strip('"') if desc else "",
            body)


def parse_frontmatter(path: Path) -> tuple[dict[str, str], str]:
    """Parse the small YAML subset used by community SKILL.md frontmatter."""
    text = path.read_text(encoding="utf-8-sig").replace("\r\n", "\n")
    match = re.match(r"^---\n(.*?)\n---\n?", text, re.S)
    if not match:
        return {}, text
    frontmatter = match.group(1)
    body = text[match.end():]
    meta: dict[str, str] = {}
    lines = frontmatter.split("\n")
    index = 0
    while index < len(lines):
        line = lines[index]
        kv = re.match(r"^([A-Za-z0-9_-]+):\s*(.*)$", line)
        if not kv:
            index += 1
            continue
        key, value = kv.group(1), kv.group(2).strip()
        if value and value[0] in "|>":
            folded = value[0] == ">"
            block: list[str] = []
            index += 1
            while index < len(lines):
                nxt = lines[index]
                if nxt == "" or nxt.startswith((" ", "\t")):
                    block.append(nxt.strip())
                    index += 1
                else:
                    break
            meta[key] = (" " if folded else "\n").join(block).strip()
            continue
        if value and value[0] in "\"'":
            quote = value[0]
            parts = [value]
            while not (len(parts[-1]) >= 2 and parts[-1].endswith(quote)) and index + 1 < len(lines):
                index += 1
                parts.append(lines[index].strip())
            joined = " ".join(parts)
            if len(joined) >= 2 and joined[0] == quote and joined[-1] == quote:
                joined = joined[1:-1]
            meta[key] = joined.strip()
            index += 1
            continue
        meta[key] = value
        index += 1
    return meta, body


def clean_inline(value: str) -> str:
    value = re.sub(r"[\*`_]", "", value)
    value = re.sub(r"\s+", " ", value)
    return value.strip()


def first_sentence(text: str) -> str:
    text = clean_inline(text)
    text = re.split(r"(?:务必在用户提到|务必|⚠️|委派前请先|委派前未确认|用户上传|用户作为|用户是想|用户是要|用户把|用户提供|在用户提到)", text)[0].strip(" 。；;，,")
    parts = re.split(r"(?<=[。！？])", text)
    result = parts[0].strip() if parts and parts[0].strip() else text
    if len(result) > 92:
        result = result[:90].rstrip("，、；;：: ") + "…"
    return result


def summary_from(desc: str, body: str) -> str:
    short = first_sentence(desc)
    if len(short) >= 8:
        return short
    for raw in body.splitlines():
        line = raw.strip()
        if not line or line.startswith(("#", ">", "|", "---", "```")):
            continue
        candidate = clean_inline(re.sub(r"^[-*]\s+", "", line))
        if len(candidate) >= 8:
            return candidate[:92].rstrip("，、；;：: ") + ("…" if len(candidate) > 92 else "")
    return short or "法律工作技能"


def list_files(directory: Path, sub: str) -> list[str]:
    root = directory / sub
    if not root.is_dir():
        return []
    return sorted(str(p.relative_to(directory)) for p in root.rglob("*") if p.is_file())


def collect_supplemental_resources(root: Path, md_file: Path) -> tuple[list[str], list[str], bool]:
    skill_dir = md_file.parent
    scripts: list[str] = []
    references: list[str] = []
    script_names = {"scripts", "script", "脚本"}
    reference_names = {"references", "规范手册"}
    for child in sorted(skill_dir.iterdir()):
        if not child.is_dir():
            continue
        if child.name in script_names:
            target = scripts
        elif child.name in reference_names:
            target = references
        else:
            continue
        for path in sorted(child.rglob("*")):
            if not path.is_file():
                continue
            rel = str(path.relative_to(skill_dir))
            if "/tests/" in f"/{rel}" or "__pycache__" in rel or rel.endswith((".pyc", ".class")):
                continue
            target.append(rel)
    # Keep the built-in catalog compact: at most 24 resource names per group.
    evals_dir = skill_dir / "evals"
    has_evals = evals_dir.is_dir() and any(evals_dir.iterdir())
    return scripts[:24], references[:24], has_evals


def build(source: Path) -> dict:
    skills = []
    by_id: dict[str, dict] = {}
    for category, category_name, rel in SKILL_GROUPS:
        group_dir = source / rel
        if not group_dir.is_dir():
            continue
        for skill_dir in sorted(group_dir.iterdir()):
            md = skill_dir / "SKILL.md"
            if not skill_dir.is_dir() or not md.is_file():
                continue
            dist_dir = source / "dist" / skill_dir.name
            parsed_dir = dist_dir if (dist_dir / "SKILL.md").is_file() else skill_dir
            name, desc, body = parse_markdown(parsed_dir / "SKILL.md")
            if not name:
                name = skill_dir.name
            item = {
                "id": skill_dir.name,
                "name": name,
                "category": category,
                "categoryName": category_name,
                "summary": summary_from(desc, body),
                "description": clean_inline(desc),
                "body": body.strip() + "\n",
                "scripts": list_files(parsed_dir, "scripts"),
                "references": list_files(parsed_dir, "references"),
                "hasEvals": (parsed_dir / "evals").is_dir() and any((parsed_dir / "evals").iterdir()),
            }
            skills.append(item)
            by_id[item["id"]] = item

    expert_group = {}
    for name, ids in EXPERT_GROUPS:
        for eid in ids:
            expert_group[eid] = name

    experts = []
    for expert_dir in sorted((source / "experts").iterdir()):
        md = expert_dir / "EXPERT.md"
        if not expert_dir.is_dir() or not md.is_file():
            continue
        name, desc, body = parse_markdown(md)
        if not name:
            name = expert_dir.name
        raw = md.read_text(encoding="utf-8")
        frontmatter = raw.split("---", 2)[1] if raw.startswith("---") else ""
        skill_pairs = re.findall(
            r"-\s+kind:\s*\w+\s*\n\s+dir:\s*([^\s]+)\s*\n\s+name:\s*(.+)",
            frontmatter,
        )
        skill_ids = [s[0].strip() for s in skill_pairs]
        skill_names = [s[1].strip() for s in skill_pairs]
        category_name = expert_group.get(expert_dir.name, "通用与交付")
        experts.append({
            "id": expert_dir.name,
            "name": name,
            "category": category_name,
            "categoryName": category_name,
            "summary": summary_from(desc, body),
            "description": clean_inline(desc),
            "body": body.strip() + "\n",
            "skillIds": skill_ids,
            "skillNames": skill_names,
        })

    if len(skills) != 70 or len(experts) != 34:
        raise SystemExit(f"unexpected upstream counts: {len(skills)} skills, {len(experts)} experts")
    missing = sorted({sid for e in experts for sid in e["skillIds"] if sid not in by_id})
    if missing:
        raise SystemExit(f"expert references unknown skills: {missing}")

    return {
        "version": 1,
        "source": {
            "name": REPO,
            "url": REPO_URL,
            "commit": COMMIT,
            "commitDate": COMMIT_DATE,
            "license": "MIT",
            "copyright": "Copyright (c) 2026 John He (Decikingship)",
        },
        "skills": skills,
        "experts": experts,
    }


def append_supplemental(catalog: dict, roots: dict[str, Path]) -> None:
    skills = catalog["skills"]
    by_id = {skill["id"]: skill for skill in skills}
    for source_key, skill_id, name, rel_path, category in SUPPLEMENTAL_SKILLS:
        if skill_id in by_id:
            raise SystemExit(f"duplicate supplemental skill id: {skill_id}")
        if category not in CATEGORY_NAMES:
            raise SystemExit(f"unknown category {category} for {skill_id}")
        source_root = roots[source_key]
        target = source_root / rel_path
        md_file = target / "SKILL.md" if target.is_dir() else target
        if not md_file.is_file():
            raise SystemExit(f"missing supplemental skill file: {md_file}")
        meta, body = parse_frontmatter(md_file)
        if not body.strip():
            raise SystemExit(f"empty supplemental skill body: {md_file}")
        desc = meta.get("description") or ""
        preferred = meta.get("summary") or desc
        short = first_sentence(preferred)
        summary = short if len(short) >= 4 else summary_from(desc, body)
        scripts, references, has_evals = collect_supplemental_resources(source_root, md_file)
        source_meta = SUPPLEMENTAL_SOURCES[source_key]
        source = {
            "name": source_meta["name"],
            "url": source_meta["url"],
            "commit": source_meta["commit"],
            "commitDate": source_meta["commitDate"],
            "license": source_meta["license"],
            "copyright": source_meta["copyright"],
        }
        item = {
            "id": skill_id,
            "name": name,
            "category": category,
            "categoryName": CATEGORY_NAMES[category],
            "summary": summary,
            "description": clean_inline(desc),
            "body": body.strip() + "\n",
            "scripts": scripts,
            "references": references,
            "hasEvals": has_evals,
            "source": source,
        }
        skills.append(item)
        by_id[skill_id] = item

    if len(skills) != 70 + len(SUPPLEMENTAL_SKILLS):
        raise SystemExit(f"unexpected total skills: {len(skills)}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", help="path to a legal-agent-skills checkout (optional)")
    parser.add_argument("--supplemental-root", help="directory containing local checkouts named per source (optional)")
    args = parser.parse_args()
    tmp = None
    try:
        if args.source:
            source = Path(args.source).resolve()
        else:
            tmp = Path(tempfile.mkdtemp(prefix="legal-skills-"))
            source = download_source(tmp)
        catalog = build(source)

        supplemental_roots: dict[str, Path] = {}
        if args.supplemental_root:
            base = Path(args.supplemental_root).resolve()
            for key, meta in SUPPLEMENTAL_SOURCES.items():
                local = base / meta["local_dir"]
                if not local.is_dir():
                    raise SystemExit(f"missing local supplemental checkout: {local}")
                supplemental_roots[key] = local
        else:
            if tmp is None:
                tmp = Path(tempfile.mkdtemp(prefix="legal-skills-"))
            for key, meta in SUPPLEMENTAL_SOURCES.items():
                dest = tmp / key
                dest.mkdir(parents=True, exist_ok=True)
                supplemental_roots[key] = _download_commit(meta["name"], meta["commit"], dest)
        append_supplemental(catalog, supplemental_roots)

        OUTPUT.parent.mkdir(parents=True, exist_ok=True)
        OUTPUT.write_text(json.dumps(catalog, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"wrote {OUTPUT} ({OUTPUT.stat().st_size} bytes)")
        print(f"skills={len(catalog['skills'])} experts={len(catalog['experts'])}")
        counts: dict[str, int] = {}
        for skill in catalog["skills"]:
            counts[skill["category"]] = counts.get(skill["category"], 0) + 1
        print(f"categories={counts}")
    finally:
        if tmp is not None:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
