# Run from the repository root with Rscript --vanilla tests/test-paired.R.
options(warn = 2)
source("analysis/default.R")
source("analysis/paired.R")

# Independent small-sample oracle. Enumerate every case-control pair, then
# delete one account at a time within each class, retaining the original
# class weights. For these two statistics this jackknife gives the analytic SE.
oracle <- function(y, before, after) {
  groups <- split(seq_along(y), y)
  weights <- lengths(groups) / length(y)
  estimate <- function(keep) {
    cases <- keep[y[keep] == 1]
    controls <- keep[y[keep] == 0]
    concordance <- function(p) {
      gaps <- outer(p[cases], p[controls], "-")
      mean((gaps > 0) + 0.5 * (gaps == 0))
    }
    loss <- function(p) {
      weights[[1]] * mean(p[controls]^2) + weights[[2]] * mean((1 - p[cases])^2)
    }
    c(concordance(after) - concordance(before), loss(before) - loss(after))
  }
  accounts <- seq_along(y)
  value <- estimate(accounts)
  variance <- function(group) {
    leave_out <- vapply(group, function(i) estimate(accounts[-i]), numeric(2))
    (length(group) - 1) / length(group) * rowSums((leave_out - value)^2)
  }
  margin <- qnorm(0.975) * sqrt(variance(groups[[1]]) + variance(groups[[2]]))
  as.vector(rbind(value, value - margin, value + margin))
}

check <- function(y, before, after) {
  row <- paired_comparison(y, before, after, "A", "B")
  expected <- c("reference", "candidate", "auc_gain", "auc_lo", "auc_hi",
                "brier_reduction", "brier_lo", "brier_hi")
  stopifnot(identical(names(row), expected), nrow(row) == 1L,
            row$reference == "A", row$candidate == "B",
            isTRUE(all.equal(row$auc_gain, auc(y, after) - auc(y, before), tolerance = 1e-12)),
            max(abs(unlist(row[3:8]) - oracle(y, before, after))) < 1e-12)
  row
}

y <- c(0, 0, 1, 1)
before <- rep(0.5, 4)
after <- c(0.1, 0.5, 0.5, 0.9)
tied <- check(y, before, after)
stopifnot(tied$auc_gain == 0.375, abs(tied$brier_reduction - 0.12) < 1e-12,
          tied$auc_lo < tied$auc_hi, tied$brier_lo < tied$brier_hi)
same <- check(y, after, after)
perfect <- check(y, 1 - y, y)
stopifnot(all(unlist(same[3:8]) == 0), all(unlist(perfect[3:8]) == 1))

# Identical ranking with different calibration must have a zero AUC interval.
recalibrated <- check(y, after, after^2)
stopifnot(all(unlist(recalibrated[3:5]) == 0), recalibrated$brier_reduction < 0)

# Small, imbalanced cohorts with repeated values, shuffled rows and both directions.
set.seed(380)
for (i in 1:30) {
  y <- sample(rep(0:1, c(2 + i %% 11, 2 + i %% 5)))
  scores <- function() sample(0:4, length(y), replace = TRUE) / 4
  before <- scores()
  after <- scores()
  forward <- check(y, before, after)
  reverse <- check(y, after, before)
  stopifnot(max(abs(unlist(forward[3:8]) + unlist(reverse[c(3, 5, 4, 6, 8, 7)]))) < 1e-12)
}

fails <- function(...) inherits(try(paired_comparison(...), silent = TRUE), "try-error")
p <- c(a = 0.2, b = 0.5, c = 0.6, d = 0.9)
y <- c(0, 0, 1, 1)
stopifnot(fails(c(0, 0, 0, 1), p, p, "A", "B"),
          fails(c(0, 1, NA, 0), p, p, "A", "B"),
          fails(c(0, 1, 2, 0), p, p, "A", "B"),
          fails(y, p[-1], p, "A", "B"),
          fails(y, p, rev(p), "A", "B"),
          fails(y, p, replace(p, 1, Inf), "A", "B"),
          fails(y, p, replace(p, 1, -0.1), "A", "B"),
          fails(y, p, p, "A", c("B", "C")))
cat("Paired interval checks passed.\n")
