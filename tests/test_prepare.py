"""Network-free converter checks using two synthetic accounts."""

import hashlib
import unittest
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch
from zipfile import ZipFile

import xlrd

from analysis import prepare


class ConverterTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.output = Path(tmp.name) / "data.csv"
        self.output.write_bytes(b"previous")
        self.enterContext(patch.object(prepare, "ROWS", 2))
        self.sheet = Mock(nrows=4, ncols=25)
        self.sheet.row_values.side_effect = [prepare.CODES, prepare.COLUMNS].__getitem__
        self.rows = [
            [
                xlrd.sheet.Cell(xlrd.XL_CELL_NUMBER, float(value))
                for value in [account, *([0] * 5), -2, *([0] * 17), account % 2]
            ]
            for account in (1, 2)
        ]
        self.sheet.row.side_effect = lambda index: self.rows[index - 2]
        body = "\n".join(",".join(str(int(c.value)) for c in row) for row in self.rows)
        self.expected = (",".join(prepare.CSV_COLUMNS) + "\n" + body + "\n").encode()
        self.enterContext(
            patch.object(
                prepare, "CSV_SHA256", hashlib.sha256(self.expected).hexdigest()
            )
        )

    def assert_preserved(self):
        self.assertEqual(self.output.read_bytes(), b"previous")
        self.assertEqual(list(self.output.parent.iterdir()), [self.output])

    def test_valid_offline_conversion(self):
        source = self.output.with_suffix(".zip")
        with ZipFile(source, "w") as archive:
            archive.writestr(prepare.WORKBOOK, b"fixture")
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        with (
            patch.object(prepare, "SHA256", digest),
            patch.object(prepare, "urlopen") as network,
            patch.object(xlrd, "open_workbook") as load,
        ):
            book = load.return_value.__enter__.return_value
            book.nsheets = 1
            book.sheet_by_index.return_value = self.sheet
            prepare.convert(prepare.read_archive(source), self.output)
            network.assert_not_called()
            self.assertEqual(self.output.read_bytes(), self.expected)

    def test_bad_archive_rejected_before_parsing(self):
        with (
            patch.object(xlrd, "open_workbook") as load,
            self.assertRaisesRegex(ValueError, "checksum"),
        ):
            prepare.convert(b"not a workbook", self.output)
        load.assert_not_called()
        self.assert_preserved()

    def test_headers_and_dimensions(self):
        for key, value in (("nrows", 5), ("ncols", 26)):
            with (
                self.subTest(key=key),
                patch.object(self.sheet, key, value),
                self.assertRaisesRegex(ValueError, "dimensions"),
            ):
                prepare._write_csv(self.sheet, self.output)
        self.sheet.row_values.side_effect = [
            prepare.CODES,
            list(reversed(prepare.COLUMNS)),
        ].__getitem__
        with self.assertRaisesRegex(ValueError, "headers"):
            prepare._write_csv(self.sheet, self.output)
        self.assert_preserved()

    def test_malformed_last_row_leaves_no_partial_output(self):
        for value in (None, "5", True, 0.5, float("nan"), float("inf"), -float("inf")):
            self.rows[1][1].value = value
            with (
                self.subTest(value=value),
                self.assertRaisesRegex(ValueError, "integer"),
            ):
                prepare._write_csv(self.sheet, self.output)
            self.assert_preserved()
        self.rows[1][1] = xlrd.sheet.Cell(xlrd.XL_CELL_BOOLEAN, 1)
        with self.assertRaisesRegex(ValueError, "integer"):
            prepare._write_csv(self.sheet, self.output)
        self.rows[1].pop()
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            prepare._write_csv(self.sheet, self.output)
        self.assert_preserved()

    def test_duplicate_gap_and_reordering(self):
        for first, second in ((1, 1), (1, 3), (2, 1)):
            self.rows[0][0].value, self.rows[1][0].value = first, second
            with (
                self.subTest(first=first, second=second),
                self.assertRaisesRegex(ValueError, "source order"),
            ):
                prepare._write_csv(self.sheet, self.output)
            self.assert_preserved()

    def test_outcome_and_repayment_codes(self):
        for index, value in ((-1, 2), (6, -3), (11, 10)):
            with (
                patch.object(self.rows[1][index], "value", value),
                self.assertRaisesRegex(ValueError, "repayment"),
            ):
                prepare._write_csv(self.sheet, self.output)
        self.assert_preserved()

    def test_output_digest_and_write_failure(self):
        with (
            patch.object(prepare, "CSV_SHA256", "incorrect"),
            self.assertRaisesRegex(ValueError, "CSV checksum"),
        ):
            prepare._write_csv(self.sheet, self.output)
        self.assert_preserved()
        with (
            patch.object(Path, "replace", side_effect=OSError),
            self.assertRaises(OSError),
        ):
            prepare._write_csv(self.sheet, self.output)
        self.assert_preserved()

    def test_read_limit_and_timeout(self):
        with (
            patch.object(prepare, "MAX_BYTES", 8),
            patch.object(
                prepare, "urlopen", return_value=BytesIO(b"123456789")
            ) as network,
        ):
            with self.assertRaisesRegex(ValueError, "limit"):
                prepare.read_archive()
            network.assert_called_once_with(prepare.URL, timeout=prepare.SOCKET_TIMEOUT)
        with (
            patch.object(prepare, "urlopen", return_value=BytesIO(b"123")),
            patch.object(
                prepare.time, "monotonic", side_effect=[0, prepare.DOWNLOAD_TIMEOUT + 1]
            ),
            self.assertRaises(TimeoutError),
        ):
            prepare.read_archive()


if __name__ == "__main__":
    unittest.main()
