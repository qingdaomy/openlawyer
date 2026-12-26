# OpenLawyer 自建离线法规库导入器

本目录代码由 OpenLawyer 项目自行实现，采用仓库根目录 Apache-2.0 许可。

## 合规说明

- **国家法律法规数据库 `flk.npc.gov.cn` 的 `robots.txt` 明确写明：禁止使用任何自动化工具、脚本、爬虫程序采集或复制网站数据。**
- 因此 OpenLawyer 不内置任何官方站点爬虫，也不自动抓取官方站点。
- 法规文本本身依《著作权法》第五条通常不属于著作权保护对象，但整理数据库、抓取方式和页面数据仍应尊重来源规则。
- 推荐的数据来源：
  1. 律师在浏览器中**手动下载**的官方 DOCX / TXT / Markdown 文件（国家法律法规数据库、国家行政法规库、国务院公报等）；
  2. 明确采用 MIT / CC0 / Apache-2.0 等开源许可的公开语料；
  3. 本仓库已包含的 `tools/legal-kb/data/laws.db`（来自 MIT 许可的 `china-law-mcp` 公开语料，当前 378 部法规 / 23,995 条条文，可按需由律师自行扩充）。

## 用法

```bash
# 1. 从已有开源语料初始化并升级字段（默认输出到
#    ~/Library/Application Support/OpenLawyer/legal/laws.db）
python3 tools/legal-import/import_official.py init \
  --base tools/legal-kb/data/laws.db \
  --out "$HOME/Library/Application Support/OpenLawyer/legal/laws.db"

# 2. 导入手动下载的官方 DOCX 文件（也可用 import-text 导入 TXT/MD）
python3 tools/legal-import/import_official.py import-docx \
  --file ~/Downloads/中华人民共和国民法典.docx \
  --level 法律 --issuer 全国人民代表大会 \
  --status 现行有效 --publish 2020-05-28 --effective 2021-01-01 \
  --source-url "https://flk.npc.gov.cn/（律师手动下载，未自动抓取）"

# 3. 导入有明确开源许可的 JSONL 语料
python3 tools/legal-import/import_official.py import-jsonl \
  --file corpus.jsonl --license MIT --source-url https://example.org/dataset

# 4. 校验
python3 tools/legal-import/import_official.py validate
```

## 数据库字段

- `laws`：法规元数据（publish_date、effective_date、version_date、status、level、valid_to、source_url、source_license、source_level 等）；
- `articles`：条文（law_id、law_name、article_no、article_no_arabic、article_text、chapter、section、status 等）；
- `legal_imports`：每次导入来源文件、SHA-256、许可、导入时间审计记录。

## 运行测试

```bash
python3 -m unittest discover -s tools/legal-import/tests -v
```
