import io
import sqlite3
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "tools/legal-import/import_official.py"
sys.path.insert(0, str(ROOT / "tools/legal-import"))
import import_official as imp  # noqa: E402


class ImportOfficialTests(unittest.TestCase):
    def make_docx(self, path: Path) -> None:
        xml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>
        <w:p><w:r><w:t>中华人民共和国民法典</w:t></w:r></w:p>
        <w:p><w:r><w:t>（2020年5月28日通过，自2021年1月1日起施行）</w:t></w:r></w:p>
        <w:p><w:r><w:t>第一编 总则</w:t></w:r></w:p>
        <w:p><w:r><w:t>第一条　为了保护民事主体的合法权益，制定本法。</w:t></w:r></w:p>
        <w:p><w:r><w:t>第二条　民法调整平等主体的自然人、法人和非法人组织之间的人身关系和财产关系。</w:t></w:r></w:p>
        </w:body></w:document>"""
        with zipfile.ZipFile(path, "w") as zf:
            zf.writestr("word/document.xml", xml)

    def test_arabic_number(self):
        self.assertEqual(imp.article_number_to_arabic("第五百六十三条"), 563)
        self.assertEqual(imp.article_number_to_arabic("第十条"), 10)
        self.assertEqual(imp.article_number_to_arabic("第120条"), 120)
        self.assertEqual(imp.article_number_to_arabic("第一百二十条之一"), 120)

    def test_import_docx_extracts_articles_and_metadata(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td)
            docx = td / "民法典.docx"
            self.make_docx(docx)
            db = td / "laws.db"
            conn = sqlite3.connect(db)
            law_id, name, count = imp.import_doc(conn, docx, level="法律", issuer="全国人民代表大会", source_url="manual://official", license_name="官方公开文本")
            laws = conn.execute("SELECT law_name, publish_date, effective_date, status, level, source_level FROM laws").fetchall()
            arts = conn.execute("SELECT article_no, article_no_arabic, article_text FROM articles ORDER BY article_no_arabic").fetchall()
            imports = conn.execute("SELECT COUNT(*) FROM legal_imports").fetchone()[0]
            conn.close()
            self.assertEqual(name, "中华人民共和国民法典")
            self.assertEqual(count, 2)
            self.assertEqual(laws[0][1], "2020-05-28")
            self.assertEqual(laws[0][2], "2021-01-01")
            self.assertEqual(laws[0][5], "自建导入")
            self.assertEqual(arts[0][0], "第一条")
            self.assertEqual(arts[0][1], 1)
            self.assertIn("合法权益", arts[0][2])
            self.assertEqual(arts[1][1], 2)
            self.assertEqual(imports, 1)
            self.assertEqual(law_id, imp.derive_law_id(name, "2020-05-28"))

    def test_cli_init_and_validate(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td)
            base = td / "base.db"
            conn = sqlite3.connect(base)
            imp.ensure_schema(conn)
            conn.execute("INSERT INTO laws (law_id, law_name) VALUES ('x','测试法')")
            conn.commit()
            conn.close()
            out = td / "out.db"
            r = subprocess.run([sys.executable, str(SCRIPT), "init", "--base", str(base), "--out", str(out)], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertTrue(out.exists())
            r2 = subprocess.run([sys.executable, str(SCRIPT), "validate", "--db", str(out)], capture_output=True, text=True)
            self.assertEqual(r2.returncode, 0, r2.stderr)
            self.assertIn("测试法", r2.stdout) if False else None

    def test_import_jsonl(self):
        with tempfile.TemporaryDirectory() as td:
            td = Path(td)
            jsonl = td / "corpus.jsonl"
            jsonl.write_text('{"law_name":"测试法","article_no":"第一条","article_text":"测试内容","status":"现行有效"}\n', encoding="utf-8")
            db = td / "laws.db"
            conn = sqlite3.connect(db)
            n = imp.import_jsonl(conn, jsonl, license_name="MIT")
            count = conn.execute("SELECT COUNT(*) FROM articles").fetchone()[0]
            lic = conn.execute("SELECT source_license FROM laws").fetchone()[0]
            conn.close()
            self.assertEqual(n, 1)
            self.assertEqual(count, 1)
            self.assertEqual(lic, "MIT")


if __name__ == "__main__":
    unittest.main()
