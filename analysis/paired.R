# Paired, pointwise 95% intervals for two frozen sets of predictions.
# Both comparisons condition on the numbers of defaults and non-defaults.
paired_comparison <- function(y, before, after, reference, candidate) {
  label <- function(x) {
    is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
  }
  if (!label(reference) || !label(candidate)) stop("Expected two model labels")
  if (!(is.numeric(y) || is.logical(y)) || !is.null(dim(y)) || !all(y %in% 0:1)) {
    stop("Expected a binary outcome vector")
  }
  probability <- function(p) {
    is.numeric(p) && is.null(dim(p)) && length(p) == length(y) &&
      all(is.finite(p)) && all(p >= 0 & p <= 1)
  }
  if (!probability(before) || !probability(after)) {
    stop("Expected one finite probability per account and model")
  }
  ids <- Filter(Negate(is.null), lapply(list(y, before, after), names))
  if (length(ids) > 1L && !all(vapply(ids[-1L], identical, logical(1), ids[[1L]]))) {
    stop("Named vectors must use the same account order")
  }
  cases <- y == 1
  m <- sum(cases)
  n <- sum(!cases)
  if (min(m, n) < 2L) stop("Need at least two accounts per outcome class")

  # Pooled minus within-class midrank counts lower scores in the opposite
  # class, with half credit for ties. Controls win against higher case scores.
  placements <- function(p) {
    pooled <- rank(p, ties.method = "average")
    lower_controls <- pooled[cases] - rank(p[cases], ties.method = "average")
    lower_cases <- pooled[!cases] - rank(p[!cases], ties.method = "average")
    list(case = lower_controls / n, control = (m - lower_cases) / m)
  }
  old <- placements(before)
  new <- placements(after)
  d_case <- new$case - old$case
  d_control <- new$control - old$control
  # The variance of the paired differences retains DeLong's covariance term.
  gain <- mean(d_case)
  se_auc <- sqrt(var(d_case) / m + var(d_control) / n)

  # Combine stratum-specific mean losses with fixed test-cohort weights.
  d_loss <- (before - y)^2 - (after - y)^2
  reduction <- mean(d_loss)
  se_brier <- sqrt(m * var(d_loss[cases]) + n * var(d_loss[!cases])) / (m + n)

  z <- qnorm(0.975)
  data.frame(reference = unname(reference), candidate = unname(candidate),
             auc_gain = gain, auc_lo = gain - z * se_auc, auc_hi = gain + z * se_auc,
             brier_reduction = reduction, brier_lo = reduction - z * se_brier,
             brier_hi = reduction + z * se_brier, stringsAsFactors = FALSE)
}
