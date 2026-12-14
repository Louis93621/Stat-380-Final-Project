"""Convert the pinned UCI credit workbook into the CSV used by both R analyses."""

import argparse
import csv
import hashlib
import math
import os
import time
from io import BytesIO
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.request import urlopen
from zipfile import BadZipFile, ZipFile

import xlrd

URL = "https://archive.ics.uci.edu/static/public/350/default+of+credit+card+clients.zip"
SHA256 = "56c885f84457f6680f8438f02bfcdac9579323d8a94465ee5f26e32baa727602"
CSV_SHA256 = "f7b7d22d1f8dd27dadb25d4b78d8a4ae7c441ab6cc12d1ea58c0efc54d4d1788"
WORKBOOK = "default of credit card clients.xls"
MAX_BYTES = 8 * 1024**2
SOCKET_TIMEOUT = 30
DOWNLOAD_TIMEOUT = 90
ROWS = 30_000
COLUMNS = [
    "ID",
    "LIMIT_BAL",
    "SEX",
    "EDUCATION",
    "MARRIAGE",
    "AGE",
    "PAY_0",
    *(f"PAY_{i}" for i in range(2, 7)),
    *(f"BILL_AMT{i}" for i in range(1, 7)),
    *(f"PAY_AMT{i}" for i in range(1, 7)),
    "default payment next month",
]
CODES = ["", *(f"X{i}" for i in range(1, 24)), "Y"]
CSV_COLUMNS = COLUMNS[:-1] + ["default.payment.next.month"]


def read_archive(path=None):
    """Bound both local and remote reads even when no length is available."""
    deadline = time.monotonic() + DOWNLOAD_TIMEOUT
    source = (
        path.open("rb") if path is not None else urlopen(URL, timeout=SOCKET_TIMEOUT)
    )
    with source as stream:
        read = getattr(stream, "read1", stream.read)
        data = bytearray()
        while True:
            chunk = read(min(64 * 1024, MAX_BYTES + 1 - len(data)))
            if path is None and time.monotonic() >= deadline:
                raise TimeoutError("UCI download timed out")
            if not chunk:
                return bytes(data)
            data.extend(chunk)
            if len(data) > MAX_BYTES:
                raise ValueError("Archive exceeds the byte limit")


def _rows(sheet):
    if (
        sheet.nrows != ROWS + 2
        or sheet.ncols != len(COLUMNS)
        or sheet.row_values(0) != CODES
        or sheet.row_values(1) != COLUMNS
    ):
        raise ValueError("Unexpected UCI workbook dimensions or headers")

    for index in range(2, sheet.nrows):
        cells = sheet.row(index)
        if len(cells) != len(COLUMNS):
            raise ValueError("Incomplete workbook row")
        values = []
        for cell in cells:
            value = cell.value
            if cell.ctype != xlrd.XL_CELL_NUMBER or not (
                type(value) is int
                or (
                    type(value) is float and math.isfinite(value) and value.is_integer()
                )
            ):
                raise ValueError("Expected finite integer-valued numeric cells")
            values.append(int(value))

        # Consecutive IDs also rule out gaps, duplicates and reordering.
        if values[0] != index - 1:
            raise ValueError("Account IDs must be consecutive in source order")
        if values[-1] not in (0, 1) or any(
            not -2 <= code <= 9 for code in values[6:12]
        ):
            raise ValueError("Invalid outcome or repayment code")
        yield values


def _write_csv(sheet, output):
    """Publish a verified file by renaming it on the destination filesystem."""
    output.parent.mkdir(parents=True, exist_ok=True)
    staged = None
    try:
        with NamedTemporaryFile(
            mode="w", encoding="utf-8", newline="", dir=output.parent, delete=False
        ) as stream:
            staged = Path(stream.name)
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(CSV_COLUMNS)
            writer.writerows(_rows(sheet))
            stream.flush()
            os.fsync(stream.fileno())
        with staged.open("rb") as saved:
            if hashlib.file_digest(saved, "sha256").hexdigest() != CSV_SHA256:
                raise ValueError("Prepared CSV checksum mismatch")
        staged.replace(output)
    finally:
        if staged is not None:
            staged.unlink(missing_ok=True)


def convert(raw, output):
    if hashlib.sha256(raw).hexdigest() != SHA256:
        raise ValueError("Unexpected UCI archive checksum. Check the dataset version.")
    with ZipFile(BytesIO(raw)) as archive:
        if (
            archive.namelist() != [WORKBOOK]
            or archive.getinfo(WORKBOOK).file_size > MAX_BYTES
        ):
            raise ValueError("Unexpected UCI archive layout")
        workbook = archive.read(WORKBOOK)
    with xlrd.open_workbook(file_contents=workbook) as book:
        if book.nsheets != 1:
            raise ValueError("Expected one UCI worksheet")
        _write_csv(book.sheet_by_index(0), Path(output))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use an existing UCI zip offline")
    parser.add_argument("--output", type=Path, default=Path("data/UCI_Credit_Card.csv"))
    args = parser.parse_args(argv)
    if args.archive and args.archive.resolve() == args.output.resolve():
        parser.error("Choose separate archive and output paths")
    try:
        convert(read_archive(args.archive), args.output)
    except ValueError as exc:
        parser.error(str(exc))
    except (OSError, BadZipFile, xlrd.XLRDError):
        parser.error("Could not read the source or publish the CSV")
    print(f"Verified {ROWS:,} accounts. CSV SHA-256 {CSV_SHA256}")


if __name__ == "__main__":
    main()
