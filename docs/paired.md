# Paired differences in held-out performance

[paired_comparison](../analysis/paired.R) compares two sets of default probabilities on the **same accounts**. Pass the observed binary outcomes, reference probabilities, candidate probabilities and two model labels in that order. Each row must refer to the same account in all three vectors. Named vectors are checked for matching names and order. When account names are absent the caller must verify alignment.

Both estimates are oriented so **positive means improvement**.

| Estimate | Definition | 95% confidence limits |
| --- | --- | --- |
| `auc_gain` | Candidate ROC AUC minus reference ROC AUC | `auc_lo`, `auc_hi` |
| `brier_reduction` | Reference mean squared probability error minus candidate error | `brier_lo`, `brier_hi` |

Both intervals use the estimate plus or minus 1.96 standard errors, with the exact normal quantile calculated by R. The observations are assumed independent across accounts within each outcome class. Pairing retains the correlation between a given account's two predictions.

## AUC and tied scores

Let $m$ be the number of defaults (cases) and $n$ the number of non-defaults (controls). For a randomly selected case and control, AUC credits a higher risk score on the case with 1, an equal score with 1/2 and a lower score with 0.

For each model, compute one average credit per case against all controls and one per control against all cases. A score's pooled midrank minus its within-class midrank counts how many opposite-class scores are lower, with half weight for ties. For a case, divide that count by $n$. For a control, subtract the count from $m$ before dividing by $m$. Ranking avoids constructing the full $m$ by $n$ matrix of pairwise comparisons and takes $O((m+n) \log(m+n))$ time with linear storage.

Subtract reference credits from candidate credits **for each account**. The mean case difference gives the AUC gain. With sample variances $s_1^2$ and $s_0^2$ of the case and control differences respectively, the paired [DeLong et al. (1988)](https://doi.org/10.2307/2531595) variance estimate is

$$
\widehat{\mathrm{Var}}(\Delta_{\mathrm{AUC}}) =
\frac{s_1^2}{m} + \frac{s_0^2}{n}.
$$

The test accounts also appear in the original paired bootstrap. Normal and percentile intervals can have different endpoints because they estimate uncertainty in different ways. They use the same evidence.

## Brier score and the class mix

For account $i$, compute the difference in squared error,

$$
d_i = (p_{\mathrm{reference},i} - y_i)^2 - (p_{\mathrm{candidate},i} - y_i)^2.
$$

Its mean is the Brier reduction. The split samples cases and controls separately, so this analysis holds their observed proportions fixed. If $v_1$ and $v_0$ are the sample variances of $d_i$ within cases and controls, respectively, the estimated variance of the reduction is

$$
\widehat{\mathrm{Var}}(\bar d) = \frac{m v_1 + n v_0}{(m+n)^2}.
$$

A change in the default rate can change the Brier reduction. This interval excludes uncertainty in that rate.

## Interpretation and checks

These intervals condition on the fitted models, the test class counts and the historical cohort. They exclude variability from retraining, trying different splits, selecting among models or moving to another period. Each interval covers an individual comparison with no adjustment for multiple comparisons. Treat repeated comparisons on the same holdout as descriptive. No decision threshold enters either metric.

At least two cases and two controls are needed to estimate the sample variances. Small samples or nearly perfect rankings can make normal intervals unreliable. The limits are left untruncated and can extend beyond the possible difference range of −1 to 1. A zero-width interval means the observed paired differences have zero estimated variance under this method.

Run `Rscript --vanilla tests/test-paired.R` from the repository root. The [offline checks](../tests/test-paired.R) independently enumerate case-control pairs and recompute both statistics after deleting one account at a time within its class. The original class weights stay fixed throughout. This stratified jackknife reproduces the analytic variance formulas on the small test examples, including tied scores and unequal class sizes.
