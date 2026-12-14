# Held-out probability diagnostics

The [diagnostic functions](../analysis/diagnostics.R) compare fixed predictions
on the same accounts. The event is next-month default, coded as 1. Higher
scores indicate greater predicted event probability. All outputs are aggregate
tables. The functions leave the predictions unchanged.

Run from the repository root using the standard R distribution. The offline
checks need neither the workbook nor a network connection.

```sh
Rscript --vanilla tests/test-diagnostics.R
```

For an in-memory analysis, supply a binary vector with both outcomes and a
named list of numeric probability vectors in the same order. Each vector
must have one finite value in [0, 1] per outcome. Model names must be unique.
When vectors have account names, their names must agree in order. Alignment
of unnamed vectors is the caller's responsibility.

```r
source("analysis/default.R")
source("analysis/diagnostics.R")
tables <- diagnostics(y, list(recent = recent, history = history))
tables$summary_scores
```

## Reference holdout

With seed 380, the common holdout contains 6,000 accounts and 1,327 defaults
(22.12%). The [model definitions](../analysis/study.R) specify each feature set.
The history model's average precision was 0.5492 versus 0.5160 for a one-month
snapshot. Its log loss was 0.4315 versus 0.4432. These measures describe the
ranking and probability estimates across the same observations.

| Model | ROC AUC | Average precision | Brier | Log loss | Intercept | Slope |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| prevalence | 0.5000 | 0.2212 | 0.1723 | 0.5284 | — | — |
| recent | 0.7198 | 0.4650 | 0.1406 | 0.4503 | 0.0027 | 1.0125 |
| snapshot | 0.7522 | 0.5160 | 0.1388 | 0.4432 | −0.0057 | 1.0039 |
| history | 0.7736 | 0.5492 | 0.1347 | 0.4315 | 0.0060 | 1.0111 |
| extended | 0.7793 | 0.5515 | 0.1335 | 0.4276 | 0.0213 | 1.0215 |

## Model summaries

Each row of `summary_scores` describes one model. Compare models on the same
holdout because event prevalence affects several of these measures.

| Column | Interpretation |
| --- | --- |
| `auc` | Probability that a randomly paired event outranks a non-event, with half credit for a tie. |
| `average_precision` | Precision averaged over increases in recall across all distinct score levels. |
| `brier` | Mean squared difference between a probability and its binary outcome. |
| `log_loss` | Mean negative natural log probability assigned to the observed outcome. |
| `observed`, `predicted` | Holdout event fraction and mean predicted probability. |
| `cal_intercept`, `cal_slope` | Intercept and slope estimated jointly in a logistic calibration regression. |

**Ties matter.** Average precision sorts scores from highest to lowest and adds
all observations at each tied level together. Each level contributes its
precision after inclusion multiplied by its increase in recall. A constant
score gives average precision equal to the observed prevalence and ROC AUC of
0.5. Average precision uses the full score resolution, independently of the
cutoff grid below.

**Probability error.** Lower Brier score and log loss indicate smaller errors
under their respective loss functions. Log loss penalizes confident mistakes
heavily. The calculation floors the probability assigned to the observed
outcome at R's `.Machine$double.eps` (about 2.22 × 10⁻¹⁶). It uses `log1p(-p)`
for non-events to preserve precision at small probabilities.

**Calibration.** The diagnostic regression estimates both coefficients in
`logit(Pr(Y = 1)) = intercept + slope × logit(p)`. Probabilities are bounded
to [ε, 1 − ε] for this regression, with the same machine epsilon. Ideal values
are 0 and 1. The fitted intercept can differ from an intercept estimated while
holding the slope at 1. A slope below 1 suggests predictions that vary too
widely on the log-odds scale. Both estimates are missing for constant scores,
complete or quasi-complete separation, and failed or rank-deficient fits.
These estimates describe the existing holdout. Applying fitted coefficients
would require independent evaluation.

## Reliability by probability range

`reliability` contains ten rows per model. Bins 1 through 10 use fixed
boundaries at 0.0, 0.1, …, 1.0. Each bin includes its lower boundary and
excludes its upper boundary, except the last bin includes 1. For each bin,
`n` counts accounts and `events` counts defaults. Compare the mean score
`predicted` with the event fraction `observed`. Empty bins have zero counts
and missing estimates.

`lo` and `hi` are pointwise 95% Wilson score limits for the observed event
fraction. They describe binomial sampling variation under an independent
account assumption, treating the model and bins as fixed. They omit model
refitting, multiple-comparison adjustments and changes across cohorts.
Sparse bins can have wide intervals even when all outcomes agree.

## Cutoff counts

`curves` contains 101 rows per model at increments of 0.01 from 0 to 1.
Scores equal to the cutoff count as positive, including an exact 1 at the
final cutoff. The columns `tp`, `fp`, `tn` and `fn` give the corresponding
counts. Precision is `tp / (tp + fp)` and is missing when no scores qualify.
Recall is `tp / (tp + fn)`. The false-positive rate is `fp / (fp + tn)`.
The grid describes this historical cohort. It provides no estimate of the
effects of an intervention.
