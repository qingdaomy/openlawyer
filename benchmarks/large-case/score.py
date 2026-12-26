#!/usr/bin/env python3
"""OpenLawyer 大案卷蒸馏公开 benchmark 评分器（Apache-2.0）。

读取应用落盘的 01_ledger_db 目录（l0_master_ledger.md / l1_dispute_summaries.md /
l2_distilled/ / distillation_manifest.json），计算：
  - 速度：elapsed_seconds
  - 完整性：L2 任务计划/完成数、硬门禁、卷页覆盖率
  - 召回率：expected_facts.json 中埋入事实关键词在 L2+L1+L0 中的命中率
  - L1 争点数、案由 Checklist 覆盖率
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


def read_artifacts(artifacts: Path) -> dict:
    manifest = {}
    mp = artifacts / "distillation_manifest.json"
    if mp.exists():
        manifest = json.loads(mp.read_text(encoding="utf-8"))
    l2_texts = []
    l2_dir = artifacts / "l2_distilled"
    if l2_dir.exists():
        for p in sorted(l2_dir.glob("*.md")):
            l2_texts.append(p.read_text(encoding="utf-8"))
    l0 = (artifacts / "l0_master_ledger.md").read_text(encoding="utf-8") if (artifacts / "l0_master_ledger.md").exists() else ""
    l1 = (artifacts / "l1_dispute_summaries.md").read_text(encoding="utf-8") if (artifacts / "l1_dispute_summaries.md").exists() else ""
    return {"manifest": manifest, "l2": "\n".join(l2_texts), "l1": l1, "l0": l0}


def page_coverage(manifest: dict, expected: dict) -> tuple[int, int, float]:
    # manifest units 里 page_ranges 形如 "卷1-证据材料.txt 第1-30页"
    covered: set[tuple[str, int]] = set()
    for unit in manifest.get("units", []):
        for rng in unit.get("page_ranges", []):
            m = re.search(r"(.+?)\s*第(\d+)(?:[-—~至](\d+))?页", rng)
            if not m:
                continue
            name = Path(m.group(1).strip()).name
            a = int(m.group(2))
            b = int(m.group(3) or a)
            for page in range(a, b + 1):
                covered.add((name, page))
    expected_pages = sum(v["pages"] for v in expected.get("volumes", []))
    expected_set = set()
    for vol in expected.get("volumes", []):
        for page in range(vol["page_start"], vol["page_end"] + 1):
            expected_set.add((Path(vol["name"]).name, page))
    if expected_set:
        hit = len(covered & expected_set)
        total = len(expected_set)
    else:
        hit = len(covered)
        total = expected_pages or len(covered)
    return hit, total, (hit / total * 100 if total else 0.0)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifacts", required=True, help="01_ledger_db 目录")
    parser.add_argument("--expected", default="", help="expected_facts.json（可选）")
    parser.add_argument("--out", default="", help="输出报告前缀（生成 .json/.md）")
    args = parser.parse_args()
    artifacts = Path(args.artifacts)
    data = read_artifacts(artifacts)
    manifest = data["manifest"]
    expected = json.loads(Path(args.expected).read_text(encoding="utf-8")) if args.expected else {"facts": []}
    combined = "\n".join([data["l2"], data["l1"], data["l0"]])
    fact_results = []
    for fact in expected.get("facts", []):
        kws = fact.get("required_keywords", [])
        hits = [k for k in kws if k in combined]
        fact_results.append({"id": fact.get("id"), "hit": len(hits) == len(kws), "matched": hits, "missing": [k for k in kws if k not in combined]})
    hit_count = sum(1 for x in fact_results if x["hit"])
    recall = (hit_count / len(fact_results) * 100) if fact_results else 0.0
    pages_hit, pages_total, page_cov = page_coverage(manifest, expected)
    result = {
        "case_title": expected.get("case_title", ""),
        "elapsed_seconds": manifest.get("elapsed_seconds"),
        "plan_task_count": manifest.get("plan_task_count"),
        "completed_task_count": manifest.get("completed_task_count"),
        "barrier_passed": manifest.get("barrier_passed"),
        "page_coverage": {"hit": pages_hit, "total": pages_total, "percent": round(page_cov, 2)},
        "fact_recall": {"hit": hit_count, "total": len(fact_results), "percent": round(recall, 2), "facts": fact_results},
        "l1_dispute_count": manifest.get("l1_dispute_count", data["l1"].count("\n## ") if data["l1"] else 0),
        "checklist_coverage": manifest.get("checklist_coverage"),
        "total_source_chars": manifest.get("total_source_chars"),
        "total_distilled_chars": manifest.get("total_distilled_chars"),
    }
    out = Path(args.out) if args.out else artifacts / "benchmark_result"
    Path(str(out) + ".json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    md = f"""# OpenLawyer 大案卷蒸馏 benchmark 结果

- 案件：{result['case_title']}
- 耗时：{result['elapsed_seconds']} 秒
- L2 任务：{result['completed_task_count']}/{result['plan_task_count']}，硬门禁：{'通过' if result['barrier_passed'] else '未通过'}
- 页覆盖：{pages_hit}/{pages_total}（{page_cov:.2f}%）
- 事实召回：{hit_count}/{len(fact_results)}（{recall:.2f}%）
- L1 争点数：{result['l1_dispute_count']}
- 案由 Checklist 覆盖率：{result['checklist_coverage']}
- 源文字数 → 蒸馏字数：{result['total_source_chars']} → {result['total_distilled_chars']}

## 埋入事实命中明细
| ID | 命中 | 缺失关键词 |
|---|---|---|
""" + "\n".join(f"| {f['id']} | {'✅' if f['hit'] else '❌'} | {', '.join(f['missing'])} |" for f in fact_results)
    Path(str(out) + ".md").write_text(md, encoding="utf-8")
    print(md)
    print(f"报告：{out}.md / {out}.json")


if __name__ == "__main__":
    main()
