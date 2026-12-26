# OpenLawyer 大案卷蒸馏公开 Benchmark

本目录为 OpenLawyer 的大案卷按卷蒸馏提供可重复的公开评测工具（Apache-2.0）：

- `generate_fixture.py`：生成 **1000 页 / 5 卷 / 12 个埋入事实** 的 100% 虚构中文案卷（`.txt` 用 `\f` 分页），同时输出 `expected_facts.json`；
- `score.py`：读取应用落盘的 `01_ledger_db`，计算耗时、L2 硬门禁、卷页覆盖率、事实召回率、L1 争点数与 Checklist 覆盖率。

## 一、生成千页测试卷宗

```bash
python3 benchmarks/large-case/generate_fixture.py --out /private/tmp/openlawyer-1000p-fixture
```

## 二、在 OpenLawyer 中运行

1. 打开 办案 → 阅卷，添加 `/private/tmp/openlawyer-1000p-fixture/卷*-证据材料.txt`；
2. 填写虚构案情，开始阅卷（会自动进入按卷 L2 并行蒸馏 → L1 争点 Map-Reduce → L0 总账）；
3. 完成后，应用会把蒸馏产物写入：

```text
~/Library/Application Support/OpenLawyer/cases/<recordID>/01_ledger_db/
  ├── l0_master_ledger.md
  ├── l1_dispute_summaries.md
  ├── l2_distilled/*.md
  └── distillation_manifest.json
```

找到最新记录目录后运行评分：

```bash
python3 benchmarks/large-case/score.py \
  --artifacts "$HOME/Library/Application Support/OpenLawyer/cases/<recordID>/01_ledger_db" \
  --expected /private/tmp/openlawyer-1000p-fixture/expected_facts.json \
  --out /private/tmp/openlawyer-1000p-result
```

## 三、用你自己准备的真实千页卷宗

若用真实卷宗测试，`/private/tmp/openlawyer-1000p-fixture/expected_facts.json` 可替换为你的埋点事实表（格式见生成器），或不传 `--expected`，仍会统计耗时、任务完成数、硬门禁、页覆盖、L1 争点数与 Checklist 覆盖率。

也可把真实卷宗关键事实按如下格式放入 `expected_facts.json`：

```json
{
  "case_title": "真实卷宗脱敏评测",
  "total_pages": 1000,
  "volumes": [{"name": "卷1.pdf", "pages": 200, "page_start": 1, "page_end": 200}],
  "facts": [{"id": "F01", "required_keywords": ["关键词1", "金额/日期"], "description": "埋点事实"}]
}
```
