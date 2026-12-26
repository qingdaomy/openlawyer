#!/usr/bin/env python3
"""生成公开的虚构千页大案卷测试语料（Apache-2.0）。

不改动真实案件材料；所有人物、公司、金额、日期均为虚构。
每个 .txt 文件用换页符 \\f 分页，应用阅卷会按页拆分并保留页码坐标。
"""
from __future__ import annotations

import argparse
import json
import random
from pathlib import Path

NAMES = ["赵甲", "钱乙", "孙丙", "李丁", "周戊", "吴己", "郑庚", "王辛"]
COMPANIES = ["星河供应链有限公司", "远山贸易有限公司", "青禾物流有限公司", "明德商业银行"]
FACTS = [
    {"id": "F01", "page_hint": 12, "required_keywords": ["2023年3月15日", "借款合同", "500万元"], "description": "2023年3月15日赵甲与钱乙签订借款合同，借款本金500万元"},
    {"id": "F02", "page_hint": 48, "required_keywords": ["2023年3月18日", "转账", "500万元"], "description": "2023年3月18日赵甲通过银行转账交付500万元"},
    {"id": "F03", "page_hint": 135, "required_keywords": ["年利率", "6%"], "description": "借款合同约定年利率6%"},
    {"id": "F04", "page_hint": 207, "required_keywords": ["2023年9月18日", "到期"], "description": "借款期限于2023年9月18日到期"},
    {"id": "F05", "page_hint": 321, "required_keywords": ["已偿还", "120万元"], "description": "钱乙仅偿还120万元本金"},
    {"id": "F06", "page_hint": 456, "required_keywords": ["微信催告", "剩余380万元"], "description": "2023年10月20日赵甲通过微信催告剩余380万元"},
    {"id": "F07", "page_hint": 589, "required_keywords": ["担保", "孙丙"], "description": "孙丙为案涉借款提供连带责任保证"},
    {"id": "F08", "page_hint": 703, "required_keywords": ["扣押", "手机", "电子数据"], "description": "扣押的钱乙手机未提取电子数据"},
    {"id": "F09", "page_hint": 812, "required_keywords": ["鉴定意见", "签名"], "description": "鉴定意见载明合同签名与钱乙样本笔迹一致"},
    {"id": "F10", "page_hint": 905, "required_keywords": ["矛盾", "金额"], "description": "银行流水显示转账金额与借条金额存在20万元差额"},
    {"id": "F11", "page_hint": 960, "required_keywords": ["诉讼时效", "2025年"], "description": "2025年1月赵甲再次催告，涉及诉讼时效中断"},
    {"id": "F12", "page_hint": 998, "required_keywords": ["利息", "计算"], "description": "利息应自2023年9月19日起按年利率6%计算至实际清偿日"},
]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    parser.add_argument("--pages", type=int, default=1000)
    parser.add_argument("--volumes", type=int, default=5)
    parser.add_argument("--chars-per-page", type=int, default=260)
    args = parser.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    rng = random.Random(20261226)
    per_volume = (args.pages + args.volumes - 1) // args.volumes
    fact_by_page: dict[int, list[dict]] = {}
    for fact in FACTS:
        fact_by_page.setdefault(fact["page_hint"], []).append(fact)
    volumes = []
    global_page = 0
    for v in range(1, args.volumes + 1):
        start = global_page + 1
        end = min(args.pages, global_page + per_volume)
        if start > args.pages:
            break
        pages = []
        for page_no in range(start, end + 1):
            parts = [f"卷{v} 第{page_no}页 证据材料摘录"]
            if page_no in fact_by_page:
                for fact in fact_by_page[page_no]:
                    # 在固定页埋入关键事实，每个关键词都写出，便于召回率评测
                    extra = f"【关键事实】{fact['description']}。记录：{'｜'.join(fact['required_keywords'])}。"
                    parts.append(extra)
            noise_len = max(40, args.chars_per_page - sum(len(x) for x in parts))
            words = []
            while sum(len(x) for x in words) < noise_len:
                a, b = rng.sample(NAMES, 2)
                c = rng.choice(COMPANIES)
                words.append(f"{a}与{b}就{c}业务往来形成对账单，日期2024年{rng.randint(1,12)}月{rng.randint(1,28)}日，金额{rng.randint(1,90)}万元，备注扫描件编号P{page_no:04d}。")
            parts.append("".join(words)[:noise_len])
            pages.append("\n".join(parts))
        filename = f"卷{v}-证据材料.txt"
        (out / filename).write_text("\n\f\n".join(pages), encoding="utf-8")
        volumes.append({"name": filename, "pages": end - start + 1, "page_start": start, "page_end": end})
        global_page = end
    expected = {
        "case_title": "虚构千页借款合同纠纷评测卷宗",
        "total_pages": global_page,
        "volumes": volumes,
        "facts": FACTS,
        "note": "100% 虚构测试语料，仅用于 OpenLawyer 大案卷蒸馏速度/完整性/召回率评测。"
    }
    (out / "expected_facts.json").write_text(json.dumps(expected, ensure_ascii=False, indent=2), encoding="utf-8")
    total_chars = sum(len(p.read_text(encoding="utf-8")) for p in out.glob("卷*-证据材料.txt"))
    print(f"已生成 {global_page} 页 / {len(volumes)} 卷 / {total_chars} 字 → {out}")
    print("expected_facts.json 已生成；请把 卷*-证据材料.txt 加入 OpenLawyer 阅卷进行测试。")


if __name__ == "__main__":
    main()
