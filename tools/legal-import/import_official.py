#!/usr/bin/env python3
"""OpenLawyer 自建离线法规库导入器（Apache-2.0）。

只处理律师手动准备的合法文件，不联网、不爬取任何网站：
  - 律师从国家法律法规数据库等官方渠道手动下载的 DOCX / TXT / Markdown
  - 明确开源许可（MIT / CC0 / Apache-2.0 等）的 JSONL 语料
  - 已有开源语料（如本仓库 tools/legal-kb/data/laws.db，MIT）

注意：flk.npc.gov.cn 的 robots.txt 明确禁止自动化工具/脚本/爬虫采集或复制网站数据，
因此本工具不包含任何爬虫逻辑，也不自动访问官方站点。
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import shutil
import sqlite3
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

DEFAULT_DB = Path.home() / "Library/Application Support/OpenLawyer/legal/laws.db"

SCHEMA = """
CREATE TABLE IF NOT EXISTS laws (
    law_id TEXT PRIMARY KEY, law_name TEXT NOT NULL, doc_type TEXT,
    level TEXT, issuing_body TEXT, publish_date TEXT, effective_date TEXT,
    version_date TEXT, status TEXT, law_department TEXT,
    valid_to TEXT DEFAULT '', source_url TEXT DEFAULT '', source_license TEXT DEFAULT '',
    source_level TEXT DEFAULT ''
);
CREATE TABLE IF NOT EXISTS articles (
    id INTEGER PRIMARY KEY, law_id TEXT NOT NULL, law_name TEXT NOT NULL,
    law_department TEXT, level TEXT, status TEXT, chapter TEXT, section TEXT,
    article_no TEXT, article_no_arabic INTEGER, article_text TEXT, char_count INTEGER
);
CREATE INDEX IF NOT EXISTS idx_articles_law ON articles(law_id);
CREATE INDEX IF NOT EXISTS idx_articles_status ON articles(status);
CREATE TABLE IF NOT EXISTS legal_imports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    source_file TEXT NOT NULL,
    sha256 TEXT NOT NULL,
    imported_at TEXT NOT NULL,
    law_id TEXT,
    law_name TEXT,
    publish_date TEXT,
    effective_date TEXT,
    status TEXT,
    source_url TEXT,
    source_license TEXT,
    note TEXT
);
"""

CN_DIGITS = {"零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9}
CN_UNITS = {"十": 10, "百": 100, "千": 1000}


def ensure_schema(conn: sqlite3.Connection) -> None:
    conn.executescript(SCHEMA)
    # 兼容旧版 laws.db：补充可选元数据列
    law_cols = {row[1] for row in conn.execute("PRAGMA table_info(laws)")}
    for name, ddl in [
        ("valid_to", "TEXT DEFAULT ''"),
        ("source_url", "TEXT DEFAULT ''"),
        ("source_license", "TEXT DEFAULT ''"),
        ("source_level", "TEXT DEFAULT ''"),
    ]:
        if name not in law_cols:
            conn.execute(f"ALTER TABLE laws ADD COLUMN {name} {ddl}")
    conn.commit()


def article_number_to_arabic(article_no: str) -> int | None:
    text = article_no.strip()
    m = re.search(r"第(.*?)条", text)
    if not m:
        digits = re.search(r"(\d+)", text)
        return int(digits.group(1)) if digits else None
    raw = m.group(1)
    if raw.isdigit():
        return int(raw)
    total, current = 0, 0
    saw = False
    for ch in raw:
        if ch in CN_DIGITS:
            current = current * 10 + CN_DIGITS[ch]
            saw = True
        elif ch in CN_UNITS:
            if current == 0:
                current = 1
            total += current * CN_UNITS[ch]
            current = 0
            saw = True
        else:
            return None
    return total + current if saw else None


def extract_docx_lines(path: Path) -> list[str]:
    with zipfile.ZipFile(path) as zf:
        xml = zf.read("word/document.xml")
    root = ET.fromstring(xml)
    ns = {"w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main"}
    lines: list[str] = []
    for p in root.findall(".//w:p", ns):
        texts = [t.text or "" for t in p.findall(".//w:t", ns)]
        line = "".join(texts).strip()
        if line:
            lines.append(line)
    return lines


def extract_text_lines(path: Path) -> list[str]:
    raw = path.read_bytes()
    for enc in ("utf-8-sig", "utf-8", "gb18030", "utf-16"):
        try:
            text = raw.decode(enc)
            return [line.strip() for line in text.splitlines() if line.strip()]
        except UnicodeDecodeError:
            continue
    raise ValueError(f"无法识别文件编码：{path}")


def parse_articles(lines: list[str]) -> tuple[str, list[tuple[str, str, str]]]:
    title = ""
    for line in lines:
        if line.startswith("#"):
            line = line.lstrip("#").strip()
        if line and not line.startswith("（") and not line.startswith("("):
            title = line
            break
    article_re = re.compile(r"^(第[零一二三四五六七八九十百千0-9]+条(?:之[零一二三四五六七八九十百千0-9]+)?)\s*(.*)$")
    english_article_re = re.compile(r"^(Section|Article|s\.|Art\.)\s*(\d+[A-Za-z]*(?:\s*\([0-9A-Za-z]+\))?)\s*[.:\-]?\s*(.*)$", re.IGNORECASE)
    articles: list[tuple[str, str, str]] = []
    current_no: str | None = None
    chapter = ""
    current_lines: list[str] = []
    chapter_re = re.compile(r"^(第[零一二三四五六七八九十百千0-9]+[编章节]|目\s*录)\s*(.*)$")

    def flush() -> None:
        nonlocal current_no, current_lines
        if current_no is not None:
            body = "\n".join(x for x in current_lines if x).strip()
            articles.append((current_no, body, chapter))
        current_no = None
        current_lines = []

    for line in lines:
        if chapter_re.match(line) and not article_re.match(line):
            flush()
            chapter = line
            continue
        m = article_re.match(line)
        em = english_article_re.match(line)
        if m:
            flush()
            current_no = m.group(1)
            first = m.group(2).strip()
            if first:
                current_lines.append(first)
        elif em:
            flush()
            prefix = "Section" if em.group(1).lower().startswith("s") else "Article"
            current_no = f"{prefix} {em.group(2).strip()}"
            first = em.group(3).strip()
            if first:
                current_lines.append(first)
        elif current_no is not None:
            current_lines.append(line)
    flush()
    # 去掉明显目录行：正文里“第X条”后面没有内容的情况仍然保留，由后续核验处理
    return title, articles


def infer_dates(text: str) -> tuple[str, str]:
    publish = ""
    effective = ""
    m = re.search(r"(\d{4})年(\d{1,2})月(\d{1,2})日", text)
    if m:
        publish = f"{int(m.group(1)):04d}-{int(m.group(2)):02d}-{int(m.group(3)):02d}"
    m2 = re.search(r"自(\d{4})年(\d{1,2})月(\d{1,2})日起?施行", text)
    if m2:
        effective = f"{int(m2.group(1)):04d}-{int(m2.group(2)):02d}-{int(m2.group(3)):02d}"
    return publish, effective


def derive_law_id(name: str, publish: str) -> str:
    return hashlib.sha1(f"{name}|{publish}".encode("utf-8")).hexdigest()[:16]


def import_doc(
    conn: sqlite3.Connection,
    path: Path,
    *,
    name: str | None = None,
    publish: str = "",
    effective: str = "",
    valid_to: str = "",
    status: str = "现行有效",
    level: str = "",
    issuer: str = "",
    source_url: str = "",
    license_name: str = "",
    note: str = "",
    is_docx: bool = True,
) -> tuple[str, str, int]:
    lines = extract_docx_lines(path) if path.suffix.lower() == ".docx" else extract_text_lines(path)
    if not lines:
        raise ValueError(f"文件没有可用文字：{path}")
    detected_title, articles = parse_articles(lines)
    law_name = (name or detected_title).strip()
    if not law_name:
        raise ValueError("无法识别法规名称，请用 --name 指定")
    full_text = "\n".join(lines)
    inferred_publish, inferred_effective = infer_dates(full_text)
    publish = publish or inferred_publish
    effective = effective or inferred_effective or publish
    if not articles:
        # 没有条号的文件按单条原文导入（仍可被“待核验”，不丢内容）
        articles = [(f"全文", full_text, "")]
    law_id = derive_law_id(law_name, publish)
    ensure_schema(conn)
    conn.execute("DELETE FROM articles WHERE law_id = ?", (law_id,))
    conn.execute("DELETE FROM laws WHERE law_id = ?", (law_id,))
    conn.execute(
        """INSERT INTO laws
        (law_id, law_name, doc_type, level, issuing_body, publish_date, effective_date,
         version_date, status, law_department, valid_to, source_url, source_license, source_level)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
        (
            law_id, law_name, "法律法规", level, issuer, publish, effective,
            publish or effective, status, issuer, valid_to, source_url, license_name, "自建导入",
        ),
    )
    count = 0
    for article_no, body, chapter in articles:
        if article_no == "全文":
            arabic = 0
            text = body
        else:
            arabic = article_number_to_arabic(article_no)
            text = body or article_no
            if not body:
                # 目录项/空条：跳过，避免把目录当成条文
                continue
        conn.execute(
            """INSERT INTO articles
            (law_id, law_name, law_department, level, status, chapter, section,
             article_no, article_no_arabic, article_text, char_count)
            VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
            (
                law_id, law_name, issuer, level, status, chapter, "",
                article_no, arabic, text, len(text),
            ),
        )
        count += 1
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    conn.execute(
        """INSERT INTO legal_imports
        (source_file, sha256, imported_at, law_id, law_name, publish_date, effective_date,
         status, source_url, source_license, note)
        VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
        (
            str(path), digest, dt.datetime.now().isoformat(timespec="seconds"),
            law_id, law_name, publish, effective, status, source_url, license_name, note,
        ),
    )
    conn.commit()
    return law_id, law_name, count


def import_jsonl(conn: sqlite3.Connection, path: Path, *, license_name: str = "", source_url: str = "") -> int:
    ensure_schema(conn)
    n = 0
    latest: dict[str, dict] = {}
    with path.open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            row = json.loads(line)
            law_name = row.get("law_name") or row.get("name") or ""
            law_id = row.get("law_id") or derive_law_id(law_name, row.get("publish_date", ""))
            text = row.get("article_text") or row.get("text") or ""
            article_no = row.get("article_no") or row.get("article") or "第0条"
            arabic = row.get("article_no_arabic") or article_number_to_arabic(article_no)
            status = row.get("status") or "现行有效"
            conn.execute(
                """INSERT INTO articles
                (law_id, law_name, law_department, level, status, chapter, section,
                 article_no, article_no_arabic, article_text, char_count)
                VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
                (
                    law_id, law_name, row.get("law_department") or row.get("issuing_body") or "",
                    row.get("level") or "", status, row.get("chapter") or "", row.get("section") or "",
                    article_no, arabic, text, len(text),
                ),
            )
            latest[law_id] = {**row, "law_name": law_name, "status": status}
            n += 1
    for law_id, r in latest.items():
        conn.execute(
            """INSERT OR REPLACE INTO laws
            (law_id, law_name, doc_type, level, issuing_body, publish_date, effective_date,
             version_date, status, law_department, valid_to, source_url, source_license, source_level)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
            (
                law_id, r.get("law_name", ""), r.get("doc_type", "法律法规"), r.get("level", ""),
                r.get("issuing_body", ""), r.get("publish_date", ""), r.get("effective_date", ""),
                r.get("version_date", r.get("publish_date", "")), r.get("status", "现行有效"),
                r.get("law_department", r.get("issuing_body", "")), r.get("valid_to", ""),
                source_url, license_name, "自建导入",
            ),
        )
    conn.commit()
    return n


def cmd_init(args: argparse.Namespace) -> None:
    base = Path(args.base)
    out = Path(args.out)
    if not base.exists():
        sys.exit(f"找不到基础法规库：{base}")
    out.parent.mkdir(parents=True, exist_ok=True)
    if base.resolve() != out.resolve():
        shutil.copy2(base, out)
    conn = sqlite3.connect(out)
    ensure_schema(conn)
    conn.close()
    print(f"已初始化自建法规库：{out}")


def cmd_validate(args: argparse.Namespace) -> None:
    db = Path(args.db)
    if not db.exists():
        sys.exit(f"数据库不存在：{db}")
    conn = sqlite3.connect(db)
    ensure_schema(conn)
    laws = conn.execute("SELECT COUNT(*) FROM laws").fetchone()[0]
    articles = conn.execute("SELECT COUNT(*) FROM articles").fetchone()[0]
    imports = conn.execute("SELECT COUNT(*) FROM legal_imports").fetchone()[0]
    print(f"离线法规库：{db}\n  法规 {laws} 部 / 条文 {articles} 条 / 自建导入记录 {imports} 条")
    conn.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="OpenLawyer 自建离线法规库导入器（不联网、不爬取）")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_init = sub.add_parser("init", help="从已有开源语料数据库初始化并升级 schema")
    p_init.add_argument("--base", default="tools/legal-kb/data/laws.db")
    p_init.add_argument("--out", default=str(DEFAULT_DB))
    p_init.set_defaults(func=cmd_init)

    for name, is_docx in (("import-docx", True), ("import-text", False)):
        p = sub.add_parser(name, help="导入手动准备的官方 DOCX / TXT / MD 法规文件")
        p.add_argument("--db", default=str(DEFAULT_DB))
        p.add_argument("--file", required=True)
        p.add_argument("--name", default="")
        p.add_argument("--publish", default="")
        p.add_argument("--effective", default="")
        p.add_argument("--valid-to", default="")
        p.add_argument("--status", default="现行有效")
        p.add_argument("--level", default="")
        p.add_argument("--issuer", default="")
        p.add_argument("--source-url", default="")
        p.add_argument("--license", default="")
        p.add_argument("--note", default="")

        def make_func(docx_flag: bool):
            def run(a: argparse.Namespace) -> None:
                db = Path(a.db)
                db.parent.mkdir(parents=True, exist_ok=True)
                conn = sqlite3.connect(db)
                law_id, law_name, count = import_doc(
                    conn, Path(a.file), name=a.name or None, publish=a.publish, effective=a.effective,
                    valid_to=a.valid_to, status=a.status, level=a.level, issuer=a.issuer,
                    source_url=a.source_url, license_name=a.license, note=a.note, is_docx=docx_flag,
                )
                conn.close()
                print(f"已导入：{law_name}（{law_id}），{count} 条")
            return run

        p.set_defaults(func=make_func(is_docx))

    p_jsonl = sub.add_parser("import-jsonl", help="导入有明确开源许可的 JSONL 语料")
    p_jsonl.add_argument("--db", default=str(DEFAULT_DB))
    p_jsonl.add_argument("--file", required=True)
    p_jsonl.add_argument("--license", default="")
    p_jsonl.add_argument("--source-url", default="")

    def run_jsonl(a: argparse.Namespace) -> None:
        db = Path(a.db)
        db.parent.mkdir(parents=True, exist_ok=True)
        conn = sqlite3.connect(db)
        n = import_jsonl(conn, Path(a.file), license_name=a.license, source_url=a.source_url)
        conn.close()
        print(f"已导入 {n} 条 JSONL 条文 → {db}")

    p_jsonl.set_defaults(func=run_jsonl)

    p_validate = sub.add_parser("validate", help="检查数据库统计")
    p_validate.add_argument("--db", default=str(DEFAULT_DB))
    p_validate.set_defaults(func=cmd_validate)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
