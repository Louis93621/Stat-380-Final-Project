# Rebuilding the credit dataset

The source is the [UCI Default of Credit Card Clients archive](https://archive.ics.uci.edu/static/public/350/default+of+credit+card+clients.zip). See the [dataset record](https://doi.org/10.24432/C55S3H) for field definitions and licensing.

Run from the repository root with Python 3.12. The unit tests use synthetic cells and a simulated download. They need no network connection after dependency installation.

```sh
python -m pip install xlrd==2.0.2
python -m unittest discover -s tests -p 'test_prepare.py' -v
python analysis/prepare.py
```

For offline conversion, keep the original ZIP intact. The following command uses the same default output location as the download path.

```sh
python analysis/prepare.py --archive /path/to/uci.zip --output data/UCI_Credit_Card.csv
```

## Verification

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| UCI ZIP | 5,539,494 | `56c885f84457f6680f8438f02bfcdac9579323d8a94465ee5f26e32baa727602` |
| Prepared CSV | 2,867,208 | `f7b7d22d1f8dd27dadb25d4b78d8a4ae7c441ab6cc12d1ea58c0efc54d4d1788` |

For comparison with base R, `tools::md5sum("data/UCI_Credit_Card.csv")` returns `70ba0b2389a81549c5dc34a3fa813424`. The converter validates both files using SHA-256.

The converter limits reads to 8 MiB. Downloads use a 30-second socket timeout and check a 90-second elapsed-time budget between reads. If the archive digest changes, verify the source version before updating any expected fingerprints.

The single worksheet has two header rows, 25 columns and 30,000 accounts. The converter validates both headers, drops the variable-code row and changes the outcome heading to `default.payment.next.month`. All data cells must be finite whole numbers. IDs must run from 1 through 30,000 in order, repayment codes must fall in −2 through 9 and outcomes must be binary. Negative balances and special repayment codes remain unchanged.

The converter writes UTF-8 with LF line endings to a temporary file in the destination directory. It verifies the complete file before replacing the previous CSV. Account records stay out of command output. Keep private working files under the ignored `data/` directory.
