# Predicting next-month credit card default

How much does a six-month account history tell us beyond the latest repayment status? In a holdout of 6,000 existing cardholders, the additional information raised ROC AUC from **0.720 to 0.774**. At a 0.50 cutoff, it identified 35 more defaults and produced 19 more false alerts.

This repository contains a reproducible follow-up in base R and [the original STAT 380 group study](#original-course-project). The two analyses use different splits and features. The numbers below come from the follow-up.

## What changed on the same 6,000 accounts?

There were 1,327 defaults. Predicting no defaults gives 77.9% accuracy and misses every event, so the comparison includes ranking quality, probability error and classification counts.

| Model | Cutoff | ROC AUC | Brier ↓ | Precision | Recall | Defaults found | False alerts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Training prevalence | 0.50 | 0.500 | 0.1723 | — | 0.0% | 0 | 0 |
| Latest status | 0.50 | 0.720 | 0.1406 | 70.3% | 33.8% | 448 | 189 |
| Six-month history | 0.50 | 0.774 | 0.1347 | 69.9% | 36.4% | 483 | 208 |
| Six-month history | 0.25 | 0.774 | 0.1347 | 52.5% | 56.2% | 746 | 675 |

Lowering the history model’s cutoff from 0.50 to 0.25 would flag 730 additional accounts. Of these, 263 defaulted and 467 did not. The model gives the same probability estimates at both cutoffs. Only the classification rule changes. Choosing between them requires costs for missed events and false alerts.

The paired ROC AUC difference was **+0.0538** (95% bootstrap interval **+0.0413 to +0.0661**). The interval reflects sampling variation in the test accounts with both fitted models held fixed. It excludes uncertainty from refitting and changes over time.

[Full metrics and confusion counts](results/metrics.csv) · [Paired comparison](results/gain.csv) · [Model and evaluation code](analysis/default.R)

## Reproduce the results

Run from the repository root. The checked-in CSVs were generated with R 4.5.0 and Python 3.12. Python uses one package to read the original Excel workbook. The follow-up needs only the standard R distribution.

```sh
python -m venv .venv
. .venv/bin/activate
python -m pip install xlrd==2.0.2
python analysis/prepare.py
Rscript --vanilla analysis/run.R
Rscript --vanilla tests/test-default.R
```

[The converter](analysis/prepare.py) downloads the UCI archive, verifies its SHA-256 and worksheet structure, and writes `data/UCI_Credit_Card.csv`. It skips the row of variable codes and replaces spaces in the outcome header with dots. For an existing download, run `python analysis/prepare.py --archive /path/to/uci.zip`. The raw CSV stays out of version control.

The R script validates the input and regenerates both aggregate CSVs under `results/`. The tests use synthetic accounts and require no network access. [GitHub Actions](.github/workflows/analysis.yml) runs these checks on pushes and pull requests. A manual workflow run also downloads the verified workbook and compares the regenerated CSVs against the repository.

## Study design

- **Data.** I. Yeh (2009), [Default of Credit Card Clients](https://doi.org/10.24432/C55S3H), UCI Machine Learning Repository, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The 30,000 accounts cover April through September 2005 in Taiwan. The outcome is default in the next month, observed for 6,636 accounts (22.12%).
- **Split.** Sample 20% of each outcome class, rounded to the nearest account, with seed 380. Fit both logistic regressions on the remaining 24,000 accounts. The baseline gives every test account the training default rate.
- **Inputs.** The first model treats `PAY_0` as categorical, pooling codes ≥3. The second adds five indicators for prior repayment codes ≥2, credit limit, six statement balances and six payment amounts. Each monetary amount uses `sign(x) * log1p(abs(x) / 1000)` to compress large values and retain negative adjustments. Both models exclude ID and demographic fields.
- **Evaluation.** Higher scores mean higher default risk. Tied scores receive half credit in ROC AUC. Brier score measures mean squared probability error. Precision is undefined when no accounts are flagged. Both cutoffs are illustrative. The 1,000 bootstrap replicates use seed 381 and resample cases and controls separately with replacement, pairing the two scores for every account. The interval uses the 2.5th and 97.5th percentiles.

The data cover one historical cohort of existing cardholders. They cannot establish outcomes for rejected applicants, causal effects of intervention or performance in a future cohort. Excluding demographics alone does not establish fairness. Prospective use would require later cohorts, subgroup checks and an explicit decision policy.

## Original course project

Ya-Nuo Hsu, Ziyue Han and Ruiyan Tang · May 5, 2025

The [Quarto source](final_project.qmd) compares logistic regression, regularization, trees, random forests, XGBoost, an RBF support vector machine and a neural network. It reads the same prepared CSV. The archived [HTML export](final_project.html) preserves the original submission. Its linked `final_project_files/` assets were absent from the repository, so some plots and styling are unavailable.

The course source now describes the training subsets, boosting rounds and fold counts used in the code. Its original package versions were not recorded. The automated checks cover the follow-up analysis. Rendering the full course study additionally requires Quarto and the R packages loaded in the report.
