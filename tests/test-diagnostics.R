# Offline checks from the repository root with Rscript --vanilla tests/test-diagnostics.R
options(warn = 2)
source("analysis/default.R")
source("analysis/diagnostics.R")
fails <- function(expr) inherits(try(expr, silent = TRUE), "try-error")
near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-8))

# At the two highest distinct scores recall rises by 1/2 each time.
# The tied positive and negative share precision 2/3 regardless of input order.
y <- c(0, 0, 1, 1)
p <- c(0.1, 0.5, 0.5, 0.9)
scores <- list(recent = p, baseline = rep(0.5, 4))
out <- diagnostics(y, scores)
s <- out$summary_scores
stopifnot(identical(names(out), c("summary_scores", "reliability", "curves")),
          identical(s$model, names(scores)), near(s$auc, c(0.875, 0.5)),
          near(s$average_precision, c(5 / 6, 0.5)), near(s$brier, c(0.13, 0.25)),
          near(s$log_loss, c(-mean(log(c(0.9, 0.5))), log(2))),
          all(is.na(s$cal_intercept)), all(is.na(s$cal_slope)),
          all(s$observed == 0.5), all(s$predicted == 0.5))
perm <- c(1, 3, 2, 4)
stopifnot(identical(out, diagnostics(y[perm], lapply(scores, function(x) x[perm]))))

# At predicted probabilities 1/4 and 3/4, observed event rates are exactly 1/4 and 3/4.
cal <- diagnostics(c(0, 0, 0, 1, 0, 1, 1, 1), list(model = rep(c(0.25, 0.75), each = 4)))
stopifnot(abs(cal$summary_scores$cal_intercept) < 1e-8, near(cal$summary_scores$cal_slope, 1))

# Saturated predictions, reversed rankings, quasi-separation in both directions.
ex <- diagnostics(y, list(perfect = y, inverted = 1 - y, reverse_ties = 1 - p))$summary_scores
stopifnot(near(ex$log_loss[1:2], c(0, -log(.Machine$double.eps))),
          all(is.na(ex$cal_slope)), all(is.na(ex$cal_intercept)),
          ex$average_precision[1] == 1, ex$auc[2] == 0)

# Empty bins keep their boundaries and missing estimates. Include p=1 in bin 10.
bins <- out$reliability
empty <- bins$n == 0
mid <- bins[bins$model == "baseline" & bins$bin == 6, ]
stopifnot(nrow(bins) == 20, all(bins$events[empty] == 0),
          all(is.na(bins[empty, c("predicted", "observed", "lo", "hi")])),
          mid$n == 4, mid$events == 2, mid$predicted == 0.5, mid$observed == 0.5,
          near(mid$lo, 0.1500389892), near(mid$hi, 0.8499610108))

grid <- (0:100) / 100
truth <- as.integer((0:100) %% 2 == 0)
test <- diagnostics(truth, list(grid = grid))
stopifnot(identical(test$curves$cutoff, grid),
          all(test$reliability$n == c(rep(10, 9), 11)),
          sum(test$reliability$events) == sum(truth),
          all(test$reliability$lo <= test$reliability$observed),
          all(test$reliability$hi >= test$reliability$observed))
for (i in seq_along(grid)) {
  row <- test$curves[i, ]
  expected <- metrics(truth, grid, grid[i])
  for (name in c("tp", "fp", "tn", "fn", "precision", "recall")) {
    stopifnot(near(row[[name]], expected[[name]]))
  }
  stopifnot(near(row$fpr, mean(grid[truth == 0] >= grid[i])))
}
stopifnot(is.na(out$curves$precision[101]), test$curves$tp[101] == 1)

stopifnot(fails(diagnostics(y, list())), fails(diagnostics(y, list(p))),
          fails(diagnostics(y, list(a = p, a = p))),
          fails(diagnostics(rep(1, 4), scores)), fails(diagnostics(c(0, 1, 2, 0), scores)),
          fails(diagnostics(y, list(a = 0.5))), fails(diagnostics(y, list(a = p + 1))),
          fails(diagnostics(y, list(a = c(NA, 1, 1, 0)))),
          fails(diagnostics(y, list(a = matrix(p)))),
          fails(diagnostics(setNames(y, 1:4), list(a = setNames(p, 4:1)))))
cat("All diagnostic checks passed.\n")
