# Protocol for the history comparison

The [follow-up](../analysis/study.R) asks how much earlier financial records add after the latest month is available. The target is next-month default (1) among 30,000 existing credit card accounts in Taiwan. There are 6,636 events (22.12%). [Source checks](source.md) pin the order of accounts before any random sampling.

## Split and validation

1. Use the default R 4.5.0 random number generator and seed 380. Within outcome classes 0 and 1, sample 20% without replacement, rounded to the nearest account. Set these same 6,000 accounts aside for all test comparisons.
2. On the other 24,000 accounts, shuffle each outcome stratum with seed 382 and allocate it cyclically to five folds. Use the same folds for every specification. Fit each model on four folds and predict the fifth. Calculate [pooled scores](../results/validation.csv) once across the 24,000 out-of-fold predictions. These are neither averages of five AUCs nor test-set estimates.
3. Refit the status, snapshot, history and exploratory models on all 24,000 training accounts. The constant baseline uses the training event rate. The previously examined test set is reused for descriptive comparisons. No model is recalibrated or tuned on that set.

## Inputs and transformations

All models with predictors are logistic regressions with an intercept. Monetary inputs use `sign(x) * log1p(abs(x) / 1000)`, retaining negative statement adjustments. Every transformation is local to one row. The outcome, account identifier and demographic fields are excluded from the design matrix. Prediction fails if the fit does not converge or a coefficient is unidentified.

| Window | Included terms |
| --- | --- |
| Status only | Categorical September repayment code `PAY_0`, retaining −2, −1, 0, 1 and 2 separately and pooling ≥3 |
| One-month snapshot | Status, credit limit, September statement and September payment |
| Two to six months (six = six-month history) | One-month terms plus one code ≥2 indicator, one bill and one payment for each added month, from August back to April |
| Exploratory extension | All six-month terms plus the eight summaries below |

The monthly code sequence is `PAY_0`, then `PAY_2` through `PAY_6`. Bill and payment suffixes run from 1 to 6. The model uses the recorded values without imposing meanings on poorly documented codes. The contrast depends on the chosen representation of earlier months.

The exploratory model adds the two counts of prior codes −2 and −1, the number of zero payments, the number of months with balances at least 90% of the limit, mean utilization, September utilization minus its previous five-month mean, an interaction of September code ≥2 with the count of preceding codes ≥2, and the squared transformed limit. Utilization is the raw bill divided by the positive limit and clipped to [0, 2]. The payment and utilization summaries cover six months unless indicated otherwise.

## Uncertainty and overlap

The primary contrast is six months minus one month on the same accounts. [Paired DeLong estimates](paired.md) measure AUC change. The Brier reduction reverses the subtraction so that positive is better for both. [Bootstrap intervals](../results/primary_bootstrap.csv) use 1,000 draws with seed 383. Each draw samples test defaults and non-defaults separately with replacement, keeping the two predictions together. Limits are the 2.5th and 97.5th percentiles. The [earlier comparison](../results/metrics.csv) and its [bootstrap](../results/gain.csv) with seed 381 are retained for replication.

For a sensitivity check, construct exact profiles using the original credit limit, six repayment codes, six balances and six payments. Remove a test row if its full profile occurs anywhere in training, then recompute the paired AUC difference on the retained test rows. The fitted models stay fixed. This changes the evaluation population. It cannot resolve whether matching rows refer to one person.

Confidence intervals condition on the fitted models and observed test class counts. They assume independent accounts within outcome classes. They omit refitting variation, model selection and temporal change. The comparisons share data and have no multiplicity adjustment. Validation in a later cohort would be necessary to establish performance over time.

## Report and checks

[The builder](../analysis/report.py) reads a fixed subset of aggregate columns, checks cohort totals and threshold order, then embeds the data with the [report source](../report/). The [Pages workflow](../.github/workflows/pages.yml) publishes the built `docs/credit-study.html` unchanged as the index page of <https://louis93621.github.io/credit-default-prediction/>. Latin typography uses [Bodoni Moda](../report/fonts/bodoni-moda-OFL.txt) for display figures and headings, [Newsreader](../report/fonts/newsreader-OFL.txt) for running text and [IBM Plex Sans](../report/fonts/ibm-plex-sans-OFL.txt) for labels, tables and controls, all distributed under the SIL Open Font License. Traditional Chinese uses installed system fonts (PingFang TC, Noto Sans CJK TC or Microsoft JhengHei).

The page is styled as a piece of security printing. Colours are CSS custom properties: a pale tinted paper `#f1f3ea`, green-black ink `#13231f`, intaglio green `#0b5a4a` for the six-month history and the rules, blue-black `#1c3557` for the one-month snapshot and serial red `#a3301c` for serial numbers, section numbers and worse-than-baseline changes. The two models also differ by mark shape (square and circle), so colour is never the only cue. The guilloche rosette, band, corner and ground patterns are static path data computed by [`scripts/guilloche.py`](../scripts/guilloche.py), so the page draws no curves at load. They sit in marked blocks of the report source: the rosette and brand mark between `<!-- guilloche:rosette -->` and `<!-- guilloche:mark -->` comments in `report/index.html`, and the band, corner and ground data URIs in the custom properties between `/* guilloche:begin */` and `/* guilloche:end */` at the end of `report/style.css`. To change the artwork, edit the curves or colours in the script, then run `python scripts/guilloche.py --write` to replace those blocks and `python analysis/report.py` to rebuild the page; without `--write` the script only prints the snippets. Under `prefers-reduced-motion: reduce` nothing moves.

Text contrast was checked from the token values, because the automated audit cannot measure text over the textured layers (it reports those nodes as incomplete rather than failing them). Ratios for text colours (rows) on each background:

| Text on | Paper `#f1f3ea` | Panel `#f6f7f1` | Threshold band `#e4eadb` | Ground lines `#dde4d3` | Hero band lines `#c3d2c1` |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ink `#13231f` | 14.56 | 15.14 | 13.27 | 12.51 | 10.33 |
| Body `#2c3c37` | 10.37 | 10.78 | 9.45 | 8.91 | 7.36 |
| Muted `#4a5a53` | 6.51 | 6.77 | 5.94 | 5.60 | 4.62 |
| Green `#0b5a4a` | 7.28 | 7.57 | 6.64 | 6.26 | 5.17 |
| Blue `#1c3557` | 11.05 | 11.49 | 10.08 | 9.50 | 7.85 |
| Red `#a3301c` | 6.26 | 6.50 | 5.70 | 5.38 | 4.44 |

The last column is the worst case, where a hairline of the hero band crosses a letter at full strength; the band layer is drawn at 85% opacity, which lifts red to 4.69:1 and muted to 4.88:1. Panel text on a filled green control is 7.57:1. The certificate title and serial number sit on a panel-coloured strip, so the rosette lines do not cross them.

To run the browser checks locally with Node 22 and an installed Chromium browser, set `CHROME_PATH` to its executable. This example uses a temporary package directory.

```sh
check_dir=$(mktemp -d)
npm install --prefix "$check_dir" --no-save --ignore-scripts playwright-core@1.56.1 axe-core@4.10.3
NODE_PATH="$check_dir/node_modules" CHROME_PATH=/usr/bin/chromium node scripts/check_report.cjs
```

The checks intercept all page requests, supply only the local report and fail on additional requests. The audit covers widths of 320, 390, 768 and 1,280 pixels in both languages. Automated rules cover part of accessibility testing. Screen-reader behavior still requires manual review.

The README screenshots come from the built report. With the same packages and `CHROME_PATH`, this writes `docs/report.png` and `docs/report-zh.png` (1440 × 900 heroes) and `docs/thresholds.png` (1440 × 567, threshold panel at the default 25% cutoff).

```sh
NODE_PATH="$check_dir/node_modules" CHROME_PATH=/usr/bin/chromium node scripts/capture.cjs
```
