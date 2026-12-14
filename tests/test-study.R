# Offline integration test. Run Rscript --vanilla tests/test-study.R from the root.
options(warn = 2)
source("analysis/study.R")

set.seed(3801)
n <- 1000L
d <- data.frame(ID = seq_len(n), SEX = sample(1:2, n, TRUE), AGE = sample(21:80, n, TRUE),
                EDUCATION = sample(1:4, n, TRUE), MARRIAGE = sample(1:3, n, TRUE),
                LIMIT_BAL = sample(2:20, n, TRUE) * 10000)
d[[target]] <- sample(rep(0:1, c(727, 273)))
for (field in status) d[[field]] <- sample(-2:4, n, TRUE)
for (j in 1:6) {
  d[[paste0("BILL_AMT", j)]] <- sample(-5000:150000, n, TRUE)
  d[[paste0("PAY_AMT", j)]] <- sample(1:20000, n, TRUE) * rbinom(n, 1, 0.8)
}

# Exactly one test account has a financial profile also seen during fitting.
idx <- split_accounts(d[[target]])
profile <- c(status, amounts)
d[idx$test[1], profile] <- d[idx$train[1], profile]
x <- study_features(d)
specs <- model_specs()
stopifnot(identical(names(specs), c("recent", "snapshot", paste0("months_", 2:5),
                                    "history", "extended")),
          identical(specs$recent, "recent"),
          setequal(specs$history, c("recent", status[-1], amounts)),
          setequal(setdiff(specs$extended, specs$history),
                   c("prior_minus_two", "prior_minus_one", "zero_payments", "high_balance",
                     "mean_utilization", "change_utilization", "late_interaction", "limit_squared")),
          all(specs$history %in% specs$extended),
          !any(c("default", target, "ID", "SEX", "AGE", "EDUCATION", "MARRIAGE") %in% unlist(specs)))
for (j in 1:6) {
  expected <- c("recent", "LIMIT_BAL", status[seq_len(j)][-1],
                paste0("BILL_AMT", seq_len(j)), paste0("PAY_AMT", seq_len(j)))
  stopifnot(setequal(specs[[j + 1]], expected))
}

# Perturb all earlier months without altering the September snapshot.
changed <- d
earlier <- c(status[-1], paste0("BILL_AMT", 2:6), paste0("PAY_AMT", 2:6))
changed[earlier] <- lapply(d[earlier], rev)
altered <- study_features(changed)
stopifnot(identical(x[specs$snapshot], altered[specs$snapshot]),
          !identical(x[specs$history], altered[specs$history]))
changed <- transform(d, SEX = 3 - SEX, AGE = AGE + 1, EDUCATION = 1, MARRIAGE = 1, ID = rev(ID))
changed[[target]] <- 1 - changed[[target]]
stopifnot(identical(x[specs$extended], study_features(changed)[specs$extended]))

train <- x[idx$train, ]
test <- x[idx$test, ]
fold <- fold_ids(train$default)
counts <- table(train$default, fold)
stopifnot(identical(fold, fold_ids(train$default)), identical(sort(unique(fold)), 1:5),
          all(counts > 0), all(apply(counts, 1, function(row) diff(range(row))) <= 1),
          !length(intersect(idx$train, idx$test)))
# Independently assemble the extended model's out-of-fold scores by account.
oof <- rep(NA_real_, nrow(train))
for (j in 1:5) {
  valid <- which(fold == j)
  stopifnot(all(is.na(oof[valid])))
  fit <- glm(reformulate(specs$extended, "default"), data = train[-valid, ], family = binomial())
  oof[valid] <- predict(fit, newdata = train[valid, specs$extended], type = "response")
}
stopifnot(all(is.finite(oof)))

out <- study(d, draws = 20L)
v <- out$validation
stopifnot(identical(v$model, names(specs)), all(v$months == c(0:6, 6)),
          all(v$n == nrow(train)), all(v$folds == 5),
          abs(v$auc[v$model == "extended"] - auc(train$default, oof)) < 1e-12,
          abs(v$brier[v$model == "extended"] - mean((train$default - oof)^2)) < 1e-12)

# Freeze the split. Removing the held-out outcomes must leave predictions unchanged.
y <- test$default
masked <- test
masked$default <- NA_real_
s <- out$summary_scores
stopifnot(identical(s$model, c("prevalence", "recent", "snapshot", "history", "extended")),
          abs(s$predicted[1] - mean(train$default)) < 1e-12)
for (model in s$model[-1]) {
  p <- score_logit(train, masked, specs[[model]])
  stopifnot(identical(p, score_logit(train, test, specs[[model]])),
            abs(s$brier[s$model == model] - mean((p - y)^2)) < 1e-12)
}
pairs <- out$paired
old <- match(pairs$reference, s$model)
new <- match(pairs$candidate, s$model)
stopifnot(nrow(pairs) == 4, all(abs(pairs$auc_gain - (s$auc[new] - s$auc[old])) < 1e-12),
          all(abs(pairs$brier_reduction - (s$brier[old] - s$brier[new])) < 1e-12),
          nrow(out$reliability) == 10 * nrow(s), nrow(out$curves) == 101 * nrow(s),
          all(tapply(out$reliability$n, out$reliability$model, sum) == length(y)),
          all(tapply(out$reliability$events, out$reliability$model, sum) == sum(y)),
          all(with(out$curves, tp + fn == sum(y) & fp + tn == length(y) - sum(y))),
          all(tapply(out$subgroups$n, out$subgroups$dimension, sum) == length(y)),
          all(out$sensitivity$n == c(length(y), length(y) - 1L)),
          abs(out$primary_bootstrap$auc_gain - out$paired$auc_gain[1]) < 1e-12,
          abs(out$gain$auc_gain - out$paired$auc_gain[2]) < 1e-12)
cat("Study integration checks passed.\n")
