# Holdout data and subgroup audit

The six-month history model uses repayment status, credit limit, bills and payments. The audit applies one illustrative cutoff of 0.50 to all 6,000 holdout probabilities before grouping the results. Sex and age enter the descriptive tables only. The model excludes demographics, record IDs and the next-month outcome from its predictors.

## Reading the estimates

The [UCI data dictionary](https://doi.org/10.24432/C55S3H) records sex as 1 for male and 2 for female. These categories reflect the historical coding and cannot describe identities beyond those codes. Four age bands were fixed before comparing outcomes. Missing or unrecognized sex codes and invalid ages would appear in an additional Unknown row. All holdout records fall within the listed groups.

Each dimension separately covers the same 6,000 accounts, including 1,327 defaults. **Do not add the sex and age totals together.** Each row shows the observed default percentage, the mean predicted probability and the two conditional flag rates. Parentheses give pointwise 95% Wilson score intervals. All four rate columns use percentages.

| Recorded group | Accounts | Defaults | Observed | Mean prediction | True positive rate | False positive rate |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Male | 2,353 | 546 | 23.20 | 22.66 | 34.07 (30.21–38.14) | 5.31 (4.37–6.44) |
| Female | 3,647 | 781 | 21.41 | 21.92 | 38.03 (34.69–41.48) | 3.91 (3.26–4.68) |
| Under 30 | 1,937 | 445 | 22.97 | 24.42 | 44.27 (39.72–48.91) | 5.50 (4.45–6.77) |
| 30–39 | 2,247 | 436 | 19.40 | 20.46 | 33.49 (29.22–38.04) | 3.70 (2.92–4.67) |
| 40–49 | 1,280 | 312 | 24.38 | 21.59 | 31.41 (26.51–36.76) | 3.82 (2.79–5.22) |
| 50 and older | 536 | 134 | 25.00 | 23.03 | 31.34 (24.10–39.62) | 5.47 (3.64–8.15) |

The model flagged 197 of 445 defaults among people under 30 and 42 of 134 among those aged 50 or older. The smaller denominator for the older group contributes to a wider interval. Similar group averages can conceal variation in prediction error within a group.

The [subgroup table](../results/subgroups.csv) contains the counts behind the percentages. The true positive rate divides flagged defaults by all defaults in that group. The false positive rate divides flagged non-defaults by all non-defaults in that group. A rate and its interval are undefined when their denominator is zero. The Brier score averages squared probability errors across every account in the group. A flag means only that the recorded score met or exceeded the common cutoff.

## Data quality

The [audit code](../analysis/audit.R) counts each account at most once per check. Checks can overlap. In [the quality table](../results/quality.csv), `test` refers to the holdout supplied to `audit_tables` and `source` refers to the full cohort evaluated separately with `audit_quality`.

| Check | Holdout of 6,000 | Full cohort of 30,000 |
| --- | ---: | ---: |
| Education outside codes 1–4 | 64 | 345 |
| Marital status outside codes 1–3 | 11 | 54 |
| Repayment code −2 in at least one month | 1,292 | 6,561 |
| Repayment code 0 in at least one month | 4,185 | 21,173 |
| Accounts sharing a raw history profile | 141 | 951 |
| Rows beyond the first per profile | 102 | 817 |

The holdout includes education codes 0, 5 and 6 on 2, 55 and 7 records respectively. All 11 unexpected marital-status entries use code 0. Repayment codes −2 and 0 occur frequently despite the limited descriptions in the source dictionary. The audit gives them no inferred financial interpretation. All repayment codes fall within the analysis range of integers −2 through 9.

A raw profile consists of the credit limit, six repayment statuses, six statement balances and six payments. The audit compares those 19 raw values before model transformations, excluding demographics, the label and the ID. Within the holdout, 141 accounts fall into 39 repeated profiles, leaving 102 rows beyond the first occurrence. Matching values can arise from shared limits and periods of little activity. The audit retains all rows. The [separate sensitivity analysis](../analysis/study.R) checks for matching histories across partitions. Neither check establishes whether two records describe the same person.

## Scope and reproduction

The estimates describe existing Taiwanese cardholders in one 2005 cohort. They do not establish causality, equitable treatment, outcomes for people without accounts or future performance. Variables related to demographic characteristics can remain in account histories. These exploratory intervals assume independent accounts and condition on the fitted model. They omit refitting uncertainty, dependence among accounts and adjustments for multiple comparisons. They are intervals for individual rates. A comparison of two groups would require uncertainty for their difference.

Run from the repository root using base R. The first command uses synthetic inputs only. The second also checks the real holdout against the aggregate counts after [preparing the data](../README.md).

```sh
Rscript --vanilla tests/test-audit.R
Rscript --vanilla tests/test-audit.R data/UCI_Credit_Card.csv
```

`audit_tables(d, y, p, cutoff = 0.5)` expects original rows, binary outcomes and corresponding history probabilities in identical order. It checks outcomes against the source column and any vector names against the data frame's row names. Unnamed probabilities require the caller to preserve row order. It returns only the aggregate `subgroups` and `quality` data frames.
