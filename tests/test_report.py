"""Check the boundary between aggregate CSVs and the offline report."""

import shutil
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from analysis import report


class ReportTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for table in report.TABLES:
            shutil.copy(report.ROOT / "results" / f"{table}.csv", self.root)

    def test_aggregate_fields_only(self):
        (self.root / "accounts.csv").write_text("ID\nnever_embed_me\n")
        scores = self.root / "summary_scores.csv"
        rows = scores.read_text().splitlines()
        scores.write_text(rows[0] + ",extra\n" + "".join(
            line + ",never_embed_me\n" for line in rows[1:]
        ))
        page = report.build(self.root)
        self.assertNotIn("never_embed_me", page)
        self.assertNotIn("@data@", page)
        self.assertNotIn("@script@", page)
        self.assertIn('"precision":null', page)

    def test_unsorted_thresholds(self):
        path = self.root / "curves.csv"
        rows = path.read_text().splitlines()
        rows[1], rows[2] = rows[2], rows[1]
        path.write_text("\n".join(rows))
        with self.assertRaisesRegex(ValueError, "thresholds"):
            report.build(self.root)

    def test_changed_denominator(self):
        path = self.root / "reliability.csv"
        rows = path.read_text().splitlines()
        index = next(i for i, row in enumerate(rows) if ",6000," in row)
        rows[index] = rows[index].replace(",6000,", ",5999,")
        path.write_text("\n".join(rows))
        with self.assertRaisesRegex(ValueError, "counts"):
            report.build(self.root)

    def test_missing_fold_summary(self):
        path = self.root / "validation.csv"
        path.write_text("\n".join(path.read_text().splitlines()[:-1]))
        with self.assertRaisesRegex(ValueError, "aggregate rows"):
            report.build(self.root)


if __name__ == "__main__":
    unittest.main()
