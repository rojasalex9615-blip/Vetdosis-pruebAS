import csv
import json
from pathlib import Path
import tempfile
import unittest

import fitz
from tools.doc04.extract import run, source_sha


class ExtractTests(unittest.TestCase):
    def test_traceability_resume_and_source_guard(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            pdf = root / 'sample.pdf'
            doc = fitz.open()
            for page_no in (1, 2):
                page = doc.new_page()
                page.insert_text((50, 50), f'Página {page_no}')
                page.insert_text((50, 100), 'Penicilina dosis 5 mg/kg')
                page.insert_text((50, 130), 'Dosis 8 sin unidad')
                page.insert_text((50, 160), 'A = B × C')
            doc.save(pdf)
            out = root / 'out'
            first = run(pdf, out, 1, 1, use_tables=False)
            self.assertTrue(first)
            cache = out / 'pages/00001.json'
            mtime = cache.stat().st_mtime_ns
            rows = run(pdf, out, 1, 2, use_tables=False)
            self.assertEqual(cache.stat().st_mtime_ns, mtime)
            self.assertEqual(len(rows), len(first) * 2)
            self.assertEqual(len({r['id'] for r in rows}), len(rows))
            self.assertEqual({r['source_sha256'] for r in rows}, {source_sha(pdf)})
            self.assertTrue(all(r['review_status'] == 'candidate_unvalidated' for r in rows))
            self.assertTrue(any('possible_duplicate' in r['flags'] for r in rows))
            self.assertTrue(any('incomplete_dose' in r['flags'] for r in rows))
            self.assertEqual(json.loads((out / 'checkpoint.json').read_text())['next_page'], 3)
            with (out / 'candidates.csv').open(newline='') as f:
                self.assertEqual(len(list(csv.DictReader(f))), len(rows))
            with self.assertRaises(ValueError):
                run(pdf, out, 2, 2, use_tables=False)


if __name__ == '__main__':
    unittest.main()
