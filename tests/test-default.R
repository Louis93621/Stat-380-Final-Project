# Run offline with Rscript --vanilla tests/test-default.R from the repository root.
options(warn = 2)
source("analysis/default.R")
fails <- function(expr) inherits(try(expr, silent = TRUE), "try-error")

# Check positive-class direction, ties, threshold equality and undefined precision.
y <- c(0, 0, 1, 1)
p <- c(0.1, 0.5, 0.5, 0.9)
m <- metrics(y, p)
stopifnot(m$auc == 0.875, m$tp == 2, m$fp == 1, m$fn == 0, m$tn == 1,
          m$precision == 2/3, m$recall == 1, abs(m$brier - 0.13) < 1e-12,
          auc(y, 1 - y) == 0, auc(y, rep(0.3, 4)) == 0.5,
          is.na(metrics(y, rep(0.3, 4))$precision),
          fails(metrics(y, c(0, 0, NA, 1))), fails(metrics(y, c(0, 0, 1, 2))),
          fails(metrics(c(0, 0), c(0.3, 0.4))))

# The resampled difference must vanish for identical scores and vary otherwise.
same <- auc_gain(y, p, p, draws = 100)
different <- auc_gain(y, p, rep(0.3, 4), draws = 100)
stopifnot(same$lower == 0, same$upper == 0, different$auc_gain == 0.375,
          different$lower < different$upper)

set.seed(1)
n <- 1000
d <- data.frame(ID = seq_len(n), SEX = 1, AGE = 30, EDUCATION = 1, MARRIAGE = 1,
                default.payment.next.month = rep(c(1, 0, 0, 0, 0), n / 5))
for (k in amounts) d[[k]] <- sample(-10000:10000, n)
for (k in status) d[[k]] <- sample(-2:6, n, replace = TRUE)

x <- features(d)
stopifnot(ncol(x) == 20, all(x$default == d[[target]]),
          !any(c("ID", "SEX", "AGE", "EDUCATION", "MARRIAGE", target) %in% names(x)),
          all(sign(x$BILL_AMT1) == sign(d$BILL_AMT1)),
          all(x$PAY_2 == (d$PAY_2 >= 2)), max(as.numeric(as.character(x$recent))) == 3,
          fails(features(rbind(d, d[1, ]))), fails(features(transform(d, PAY_0 = 99))),
          fails(features(transform(d, default.payment.next.month = -1))),
          fails(features(transform(d, LIMIT_BAL = NA_real_))))

idx <- split_accounts(x$default)
stopifnot(identical(idx, split_accounts(x$default)),
          identical(sort(c(idx$train, idx$test)), seq_len(n)),
          length(idx$test) == 200, sum(x$default[idx$test]) == 40)
out <- evaluate(x, draws = 30)
stopifnot(identical(out, evaluate(x, draws = 30)), nrow(out$metrics) == 4,
          all(with(out$metrics, tp + fn == 40 & fp + tn == 160)),
          out$metrics$auc[3] == out$metrics$auc[4],
          out$metrics$recall[3] <= out$metrics$recall[4])
cat("All default analysis checks passed.\n")
