# Fixed study design. Paths below are relative to the repository root.
source("analysis/default.R")
source("analysis/diagnostics.R")
source("analysis/paired.R")
source("analysis/audit.R")

# Month 1 is September, month 6 is April. The limit is common to all windows.
window_fields <- function(months) {
  stopifnot(length(months) == 1, months %in% 1:6)
  c("recent", head(status, months)[-1], "LIMIT_BAL",
    paste0("BILL_AMT", seq_len(months)), paste0("PAY_AMT", seq_len(months)))
}

study_features <- function(d) {
  x <- features(d)
  stopifnot(all(d$LIMIT_BAL > 0))
  # Prespecified row-wise summaries. No outcome, ID, demographic predictors or
  # estimated preprocessing parameters enter these transformations.
  prior <- as.matrix(d[status[-1]])
  bills <- as.matrix(d[paste0("BILL_AMT", 1:6)])
  payments <- as.matrix(d[paste0("PAY_AMT", 1:6)])
  utilization <- pmin(pmax(bills / d$LIMIT_BAL, 0), 2)
  x$prior_minus_two <- rowSums(prior == -2)
  x$prior_minus_one <- rowSums(prior == -1)
  x$zero_payments <- rowSums(payments == 0)
  x$high_balance <- rowSums(utilization >= 0.9)
  x$mean_utilization <- rowMeans(utilization)
  x$change_utilization <- utilization[, 1] - rowMeans(utilization[, 2:6])
  x$late_interaction <- (d$PAY_0 >= 2) * rowSums(prior >= 2)
  x$limit_squared <- x$LIMIT_BAL^2
  x
}

model_specs <- function() {
  windows <- setNames(lapply(1:6, window_fields),
                      c("snapshot", paste0("months_", 2:5), "history"))
  extra <- c("prior_minus_two", "prior_minus_one", "zero_payments", "high_balance",
             "mean_utilization", "change_utilization", "late_interaction", "limit_squared")
  c(list(recent = "recent"), windows, list(extended = c(windows$history, extra)))
}

fold_ids <- function(y, folds = 5L, seed = 382L) {
  groups <- split(seq_along(y), y)
  stopifnot(length(groups) == 2, all(y %in% 0:1), length(folds) == 1,
            folds >= 2, folds == as.integer(folds), all(lengths(groups) >= folds))
  set.seed(seed)
  assignment <- integer(length(y))
  for (group in groups) {
    assignment[sample(group)] <- rep(seq_len(folds), length.out = length(group))
  }
  assignment
}

# Each training account receives one prediction from a fit that omits its fold.
cross_validate <- function(train, specs = model_specs(), folds = 5L) {
  y <- train$default
  fold <- fold_ids(y, folds)
  rows <- lapply(names(specs), function(name) {
    p <- rep(NA_real_, nrow(train))
    for (j in seq_len(folds)) {
      valid <- fold == j
      p[valid] <- score_logit(train[!valid, ], train[valid, ], specs[[name]])
    }
    stopifnot(all(is.finite(p)), all(p > 0 & p < 1))
    months <- sum(startsWith(specs[[name]], "BILL_AMT"))
    data.frame(model = name, months, folds, n = length(y), auc = auc(y, p),
               average_precision = average_precision(y, p),
               brier = mean((p - y)^2),
               log_loss = -mean(ifelse(y == 1, log(p), log1p(-p))))
  })
  do.call(rbind, rows)
}

# Shared financial profiles do not prove duplicate clients. Repeat the primary
# comparison after excluding any test profile also observed during training.
sensitivity <- function(d, idx, y, scores) {
  profiles <- do.call(paste, c(as.list(d[c(status, amounts)]), sep = "|"))
  unseen <- !profiles[idx$test] %in% profiles[idx$train]
  row <- function(keep, cohort) {
    old <- scores$snapshot[keep]
    new <- scores$history[keep]
    data.frame(cohort, n = sum(keep), events = sum(y[keep]),
               snapshot_auc = auc(y[keep], old), history_auc = auc(y[keep], new),
               gain = auc(y[keep], new) - auc(y[keep], old))
  }
  rbind(row(rep(TRUE, length(y)), "all"), row(unseen, "unseen_profile"))
}

study <- function(d, draws = 1000L) {
  x <- study_features(d)
  idx <- split_accounts(x$default)
  train <- x[idx$train, ]
  specs <- model_specs()
  validation <- cross_validate(train, specs)
  test <- x[idx$test, ]
  y <- test$default
  fixed <- specs[c("recent", "snapshot", "history", "extended")]
  scores <- c(list(prevalence = rep(mean(train$default), length(y))),
              lapply(fixed, function(fields) score_logit(train, test, fields)))
  archived <- reference_tables(y, scores, draws)
  comparison <- function(old, new) {
    paired_comparison(y, scores[[old]], scores[[new]], old, new)
  }
  pairs <- rbind(comparison("snapshot", "history"),
                 comparison("recent", "history"),
                 comparison("recent", "snapshot"),
                 comparison("history", "extended"))
  primary <- auc_gain(y, scores$history, scores$snapshot, draws, seed = 383)
  audit <- audit_tables(d[idx$test, ], y, scores$history)
  audit$quality <- rbind(data.frame(cohort = "source", audit_quality(d)),
                         data.frame(cohort = "test", audit$quality))
  c(archived, list(validation = validation, paired = pairs, primary_bootstrap = primary,
                   sensitivity = sensitivity(d, idx, y, scores)),
    diagnostics(y, scores), audit)
}
