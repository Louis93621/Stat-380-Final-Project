# How much does payment history add?

For **6,000 existing credit card accounts in Taiwan**, extending the observation window from September to April–September (the **one-month snapshot** against the **six-month history**) raised next-month default ROC AUC from **0.7522 to 0.7736**. Both models already knew the latest repayment status, credit limit, statement balance and payment. The paired improvement was **+0.0214** (95% DeLong interval **0.0138–0.0289**).

**[Interactive study](https://louis93621.github.io/credit-default-prediction/)** · [繁體中文版](https://louis93621.github.io/credit-default-prediction/?lang=zh-Hant) · [繁體中文預覽](docs/report-zh.png) · [Threshold comparison](docs/thresholds.png) · [Results](results/) · [Original STAT 380 project](#original-course-project)

The interactive study opens in the browser from the link above. The English and Traditional Chinese report remembers the chosen language; add `?lang=zh-Hant` to the address to open it in Traditional Chinese. To read it offline, open [`docs/credit-study.html`](docs/credit-study.html) on GitHub, use **Download raw file**, then open the downloaded file in a browser; the single file works without a network connection. Select a history window, adjust the cutoff or inspect the calibration of each fitted model. All data in the report are aggregates.

[![Research note headline: held-out ROC AUC of 0.7522 for the one-month snapshot and 0.7736 for the six-month history, set as two framed figures above the paired gain of +0.0214 (95% CI 0.0138–0.0289)](docs/report.png)](https://louis93621.github.io/credit-default-prediction/)

## What explains the improvement?

The first comparison started with a repayment code alone (*status only*). Adding the September financial amounts already explains **0.0324** of the **0.0538** AUC increase along this sequence. The one-month snapshot separates that step from the addition of earlier records. These are differences between fitted models under a particular encoding.

| Test model | ROC AUC ↑ | Average precision ↑ | Brier ↓ | Log loss ↓ |
| --- | ---: | ---: | ---: | ---: |
| Training event rate | 0.5000 | 0.2212 | 0.1723 | 0.5284 |
| Status only (September repayment code) | 0.7198 | 0.4650 | 0.1406 | 0.4503 |
| **One-month snapshot** (September) | **0.7522** | **0.5160** | **0.1388** | **0.4432** |
| **Six-month history** (April–September) | **0.7736** | **0.5492** | **0.1347** | **0.4315** |
| Exploratory extension (six-month history plus eight derived features) | 0.7793 | 0.5515 | 0.1335 | 0.4276 |

- **How much history?** In [five-fold validation](results/validation.csv) on 24,000 training accounts, AUC rose from 0.7513 with one month to 0.7669 with three and 0.7716 with six. The last three months added 0.0047. Intermediate windows were evaluated on training folds only.
- **How stable is the difference?** A [paired bootstrap](results/primary_bootstrap.csv) gives a 95% interval of 0.0139–0.0285. The [Brier reduction](results/paired.csv) was 0.00414 (95% interval 0.00278–0.00550). Both estimates condition on the fitted models and test class counts.
- **What if profiles overlap?** [Excluding 180 test records](results/sensitivity.csv) that match a training record on all 19 raw financial fields leaves 5,820 accounts and an AUC gain of 0.0195. Equal fields do not establish that records belong to the same person.
- **Does the extension win consistently?** The exploratory extension had the highest test AUC. Its training-fold average precision was 0.5302, below 0.5367 for the simpler six-month history. It remains a separate experiment.

## What changes when the cutoff moves?

Among 1,327 defaults and 4,673 non-defaults, a rule that flags nobody is 77.9% accurate and misses every default. The table shows the counts behind two illustrative cutoffs. An account is flagged when its score reaches the cutoff.

| Cutoff | Defaults found, one-month snapshot → six-month history | False alerts, one-month snapshot → six-month history | Six-month history precision | Six-month history recall |
| --- | ---: | ---: | ---: | ---: |
| 25% | 693 → 746 (+53) | 681 → 675 (−6) | 52.5% | 56.2% |
| 50% | 453 → 483 (+30) | 195 → 208 (+13) | 69.9% | 36.4% |

Within the six-month history, moving from 50% to 25% finds 263 additional defaults and raises 467 additional false alerts. Choosing a cutoff requires costs for both errors. See [all 101 cutoffs per model](results/curves.csv).

## How reliable are these estimates?

The six-month history predicted a 22.21% average default rate against 22.12% observed. This hides local errors. In the 80–90% band its average forecast was 83.72%, while 121 of 158 accounts defaulted (76.58%). See [bin counts and Wilson intervals](results/reliability.csv) and [model diagnostics](results/summary_scores.csv).

The [subgroup audit](docs/audit.md) holds the six-month history's cutoff fixed at 50%. It found 44.3% of defaults among holders under 30 and 31.3% among those aged 50 or older. The intervals overlap. Removing demographic fields from the predictors cannot establish fairness.

This follow-up reuses a previously examined test split. The comparisons are descriptive. One cohort of existing cardholders from 2005 cannot establish performance on future accounts, outcomes for rejected applicants or the effects of a lending decision. The project publishes aggregate research results only.

## Reproduce the study

From the repository root, **Python 3.12 alone** can rebuild the report from the committed aggregate tables.

```sh
python analysis/report.py
```

For the complete refit, use Python 3.12, xlrd 2.0.2 and the standard R 4.5.0 distribution. The converter verifies the UCI archive and the exact CSV bytes. The account-level CSV stays under the ignored `data/` directory. With a saved archive, substitute `python analysis/prepare.py --archive /path/to/uci.zip`.

```sh
python -m venv .venv
. .venv/bin/activate
python -m pip install xlrd==2.0.2
python analysis/prepare.py
Rscript --vanilla analysis/run.R
python analysis/report.py
git diff --exit-code -- results docs/credit-study.html
```

Run the network-free tests after installing xlrd.

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
for file in tests/test-*.R; do Rscript --vanilla "$file" || exit 1; done
```

[Continuous integration](.github/workflows/analysis.yml) also checks offline interaction, keyboard use, language switching, embedded fonts, layout and automated accessibility rules in Chrome. Each successful run packages the standalone HTML as `credit-study`. A [separate workflow](.github/workflows/pages.yml) publishes the same file unchanged as the [study page](https://louis93621.github.io/credit-default-prediction/) whenever it changes on `main`. The manual workflow additionally downloads the verified workbook, refits the models and compares all 11 CSVs byte for byte.

[Study protocol](docs/design.md) · [Source verification](docs/source.md) · [Paired intervals](docs/paired.md) · [Probability diagnostics](docs/diagnostics.md) · [Quality and subgroup checks](docs/audit.md)

**Data credit** — I. Yeh (2009), [Default of Credit Card Clients](https://doi.org/10.24432/C55S3H), UCI Machine Learning Repository, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The workbook was converted to CSV, modelled and summarized for this study.

## Original course project

Ya-Nuo Hsu, Ziyue Han and Ruiyan Tang · May 5, 2025

The [Quarto source](final_project.qmd) compares logistic regression, regularization, trees, random forests, XGBoost, an RBF support vector machine and a neural network. The [archived HTML](final_project.html) preserves the submission. Its linked `final_project_files/` directory was absent from the repository, so some graphics and styles are unavailable.

The follow-up uses its own split and features. Its numbers should be compared within this study. The course source reads the converted CSV and describes its training subsets, boosting rounds and folds. The course package versions were not recorded. Rendering that study separately requires Quarto and the R packages loaded in the source.
