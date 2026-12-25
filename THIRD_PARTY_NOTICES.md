# Third-party notices

## douyin-open-cli

- Project: https://github.com/xqe-bkflda/douyinopencli-reimplement
- License: MIT
- Usage: invoked as a local CLI process by the macOS app for Douyin QR login,
  publishing and comment management. Not bundled in the repository; install with
  `tools/install-douyin-cli.sh`.

This project is not affiliated with Douyin. Automation may violate platform
terms and lead to account restrictions; use only with your own account and at
your own risk.

## CipherNoct / douyin-cli

- Project: https://github.com/CipherNoct/douyin-cli
- License: MIT
- Usage: optional comment-management backend. Runs a local Bridge Server and a
  Tampermonkey userscript in the user's logged-in browser. Not bundled in the
  repository; install with `tools/install-douyin-comment-cli.sh`.

This project is not affiliated with Douyin. Comment automation is a write
action and may violate platform terms; every send should require human approval.

## Decikingship/legal-agent-skills

- Project: https://github.com/Decikingship/legal-agent-skills
- License: MIT (`tools/legal-skills/LICENSE`)
- Copyright: Copyright (c) 2026 John He (Decikingship)
- Usage: skill and expert specifications (70 skills / 34 expert workflows) are
  transformed into the bundled offline catalog
  `packages/OpenLawyerCore/Sources/OpenLawyerCore/Resources/legal-skills-catalog.json`
  by `tools/legal-skills/build_catalog.py`. The app embeds the catalog for local
  browsing and for optional skill/expert context in assistant conversations.
- Pinned upstream commit: `83df6b13a60b2dfeaf30001c7894bcb45a59fcc4`
  (2026-10-14). External retrieval APIs or local scripts referenced by individual
  skills are not bundled and are not executed automatically by the app.

## Supplemental legal-skill sources (bundled catalog)

The curated supplemental skills below are included in the same offline catalog
(`legal-skills-catalog.json`, 47 supplemental skills, total 117 skills). Each
supplemental skill carries its own `source` attribution in the catalog JSON.
Only non-duplicate practice-gap skills from each repository are bundled; the
upstream repositories contain additional material that is not included here.
External retrieval APIs, local scripts, templates and reference documents
mentioned in skill bodies are not bundled or executed automatically by the app.

### feely0208/legal-skills (10 skills)

- Project: https://github.com/feely0208/legal-skills
- License: MIT (`tools/legal-skills/third_party/feely0208-legal-skills-LICENSE`)
- Copyright: Copyright (c) 2026 温州深鲸智能科技有限公司 (Wenzhou DeepWhale Intelligent Technology Co., Ltd.)
- Additional notice: `tools/legal-skills/third_party/feely0208-legal-skills-NOTICE.md`
- Pinned commit: `8729ed6ab52e26bd3948a92165efb6cc34d587b0` (2026-11-28)
- Usage: curated skills for divorce agreements, outbound data export, cross-border
  litigation, damages calculation, property preservation, enforcement, lawyer
  letters, moot-court preparation, litigation visualization, and case-file notes.

### dainch/my-skills (3 skills)

- Project: https://github.com/dainch/my-skills
- License: MIT (`tools/legal-skills/third_party/dainch-my-skills-LICENSE`)
- Copyright: Copyright (c) 2026 dainch
- Pinned commit: `3f65193e027edb5770948af406aa6290ae825a4b` (2026-11-04)
- Usage: curated skills for PRC patent drafting/prosecution, patent/element claim
  charts, and online-loan/financial-loan defense. Non-legal skills in the same
  repository are not bundled.

### yel66026-stack/cn-criminal-defense-skill (1 skill)

- Project: https://github.com/yel66026-stack/cn-criminal-defense-skill
- License: MIT (`tools/legal-skills/third_party/yel66026-cn-criminal-defense-LICENSE`)
- Copyright: Copyright (c) 2026 yel66026-stack and contributors
- Pinned commit: `0e9f7fb68882f877b5a7191add438ad0032ddaed` (2026-10-15)
- Usage: full PRC criminal-defense workflow skill.

### Kianchales/ibd-skills (8 skills)

- Project: https://github.com/Kianchales/ibd-skills
- License: MIT (`tools/legal-skills/third_party/Kianchales-ibd-skills-LICENSE`)
- Copyright: Copyright (c) 2026 Kianchales
- Pinned commit: `809ea1e7759c38c646d214d6ed2d4d7e08a4e918` (2026-12-13)
- Usage: A-share investment-banking document review, annotation, writing,
  finance/legal review, methodology and quality-gate skills.

### qwertyzhu/openlawkit (2 skills)

- Project: https://github.com/qwertyzhu/openlawkit
- License: Apache-2.0 (`tools/legal-skills/third_party/qwertyzhu-openlawkit-LICENSE`)
- Copyright: Copyright 2026 OpenLawKit contributors
- NOTICE preserved at `tools/legal-skills/third_party/qwertyzhu-openlawkit-NOTICE`
- Pinned commit: `a9a2a34fab6b2ade83525a81d60bbb5417261ae5` (2026-08-29)
- Usage: contract comment-only review and legal deadline extraction skills. The
  OpenLawKit NOTICE records that its contract-review methodology is adapted from
  the JiCheng contract-review skill distributed by Yuanli under Apache-2.0, and
  that its deadline rule pack and implementation are independently written from
  official public legal sources.

### ZongziForu/cn-law-hub (1 skill)

- Project: https://github.com/ZongziForu/cn-law-hub
- License: Apache-2.0 (`tools/legal-skills/third_party/ZongziForu-cn-law-hub-LICENSE`)
- Copyright: Copyright 2026 Qichen Yuan (ZongziForu)
- Pinned commit: `8a62d5cbec94489dcb7a661dd0df411742a2a1e2` (2026-10-15)
- Usage: retrieval/verification workflow for official PRC legal databases.

### HsuanZhao/SOE-Legal-Checker (1 skill)

- Project: https://github.com/HsuanZhao/SOE-Legal-Checker
- License: MIT (`tools/legal-skills/third_party/HsuanZhao-SOE-Legal-Checker-LICENSE`)
- Copyright: Copyright (c) 2026 赵璇律师 | 北京市百瑞（上海）律师事务所
- Pinned commit: `e8ed4b7583b1816ff1b63c5a8f10e2a328639338` (2026-07-08)
- Usage: state-owned enterprise contract review skill (upstream lowercase `skill.md`).

### zj-ai-lab/government-procurement-skills (6 skills)

- Project: https://github.com/zj-ai-lab/government-procurement-skills
- License: MIT (`tools/legal-skills/third_party/zj-ai-lab-government-procurement-skills-LICENSE`)
- Copyright: Copyright (c) 2026 cuplgjln-afk
- Pinned commit: `28f2336c127a600e00b8c6ac6e1cef3c9b82b24c` (2026-08-20)
- Usage: government-procurement bid document generation, scoring analysis,
  challenge/complaint remedies, tender lead radar, mock evaluation and
  compliance inspection skills.

### wesky820/cn-nonlit-legal-skills (15 skills)

- Project: https://github.com/wesky820/cn-nonlit-legal-skills
- License: Apache-2.0 (`tools/legal-skills/third_party/wesky820-cn-nonlit-legal-skills-LICENSE`)
- Copyright: Copyright 2026 wesky820
- Pinned commit: `6576ed6f67c7bd93017228d2734535577ba17a38` (2026-12-15)
- Usage: curated non-litigation skills covering NDA/termination, cross-document
  comparison, corporate meetings, registered-capital rules, equity incentives,
  due-diligence management/capital-markets checks, M&A, private equity/VC,
  ABS/REITs and bankruptcy claims, AI algorithm filing, SOE/FDI compliance,
  marketing/trademark/medical compliance, general-counsel work and report proofreading.

## 文书模板数据

### qwertyzhu/cn-lawyer-ai-toolbox（最高法 2025 要素式示范文本结构化数据）

- Project: https://github.com/qwertyzhu/cn-lawyer-ai-toolbox
- License: Apache-2.0 (`tools/legal-skills/third_party/qwertyzhu-cn-lawyer-ai-toolbox-LICENSE`)
- NOTICE preserved at `tools/legal-skills/third_party/qwertyzhu-cn-lawyer-ai-toolbox-NOTICE`
- Usage: `apps/macos/Sources/Resources/spc-2025-templates.json` — 113 份最高人民法院
  2025 年部分案件起诉状答辩状要素式示范文本（法〔2025〕82号）的结构化整理数据，
  转换为本应用文书模板格式随应用本地内置；来源为公开示范文本。

### liujunchao-nju/legal-writing-samples（文书要素与结构参考）

- Project: https://github.com/liujunchao-nju/legal-writing-samples
- License: MIT (`tools/legal-skills/third_party/liujunchao-nju-legal-writing-samples-LICENSE`)
- Usage: reference for element/structure wording of 民事反诉状、支付令申请书、
  刑事辩护词等通用标准文书模板。
