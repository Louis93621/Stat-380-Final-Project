"""Convert the published UCI workbook into the CSV consumed by both R analyses."""

import argparse
import csv
import hashlib
from io import BytesIO
from pathlib import Path
from urllib.request import urlopen
from zipfile import ZipFile

import xlrd

URL = "https://archive.ics.uci.edu/static/public/350/default+of+credit+card+clients.zip"
SHA256 = "56c885f84457f6680f8438f02bfcdac9579323d8a94465ee5f26e32baa727602"
COLUMNS = [
    "ID", "LIMIT_BAL", "SEX", "EDUCATION", "MARRIAGE", "AGE",
    "PAY_0", *(f"PAY_{i}" for i in range(2, 7)),
    *(f"BILL_AMT{i}" for i in range(1, 7)),
    *(f"PAY_AMT{i}" for i in range(1, 7)),
    "default payment next month",
]


def convert(raw, output):
    if hashlib.sha256(raw).hexdigest() != SHA256:
        raise ValueError("Unexpected UCI archive checksum. Check the dataset version.")
    with ZipFile(BytesIO(raw)) as archive:
        workbook = archive.read("default of credit card clients.xls")
    sheet = xlrd.open_workbook(file_contents=workbook).sheet_by_index(0)
    if sheet.nrows != 30002 or sheet.row_values(1) != COLUMNS:
        raise ValueError("Unexpected UCI workbook dimensions or header")

    # The pinned workbook contains integer-valued cells. Keep source row order.
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(COLUMNS[:-1] + ["default.payment.next.month"])
        for i in range(2, sheet.nrows):
            writer.writerow(map(int, sheet.row_values(i)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use an existing UCI zip offline")
    parser.add_argument("--output", type=Path, default=Path("data/UCI_Credit_Card.csv"))
    args = parser.parse_args()
    if args.archive:
        raw = args.archive.read_bytes()
    else:
        with urlopen(URL, timeout=60) as response:
            raw = response.read()
    convert(raw, args.output)
    print(f"Wrote 30,000 accounts to {args.output}")
