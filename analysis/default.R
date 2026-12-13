# Compare two nested logistic models on identical accounts.
status <- paste0("PAY_", c(0, 2:6))
amounts <- c("LIMIT_BAL", paste0("BILL_AMT", 1:6), paste0("PAY_AMT", 1:6))
target <- "default.payment.next.month"

features <- function(d) {
  required <- c("ID", status, amounts, target)
  stopifnot(all(required %in% names(d)), !anyDuplicated(d$ID),
            all(vapply(d[required], is.numeric, logical(1))),
            all(is.finite(as.matrix(d[required]))),
            all(d[[target]] %in% 0:1), all(as.matrix(d[status]) %in% -2:9))

  # Keep the special repayment codes distinct. Pool sparse long delays.
  x <- data.frame(default = d[[target]], recent = factor(pmin(d$PAY_0, 3), levels = -2:3))
  for (key in status[-1]) x[[key]] <- as.integer(d[[key]] >= 2)
  # Compress long monetary tails while retaining negative billing adjustments.
  x[amounts] <- lapply(d[amounts], function(a) sign(a) * log1p(abs(a) / 1000))
  x
}

split_accounts <- function(y, seed = 380) {
  set.seed(seed)
  groups <- split(seq_along(y), y)
  stopifnot(length(groups) == 2, all(lengths(groups) >= 2))
  test <- unlist(lapply(groups, function(i) sample(i, max(1, round(length(i) / 5)))),
                 use.names = FALSE)
  list(train = setdiff(seq_along(y), test), test = test)
}

# Mann-Whitney AUC with half credit for ties. Larger scores always mean higher risk.
auc <- function(y, p) {
  cases <- sum(y)
  controls <- length(y) - cases
  stopifnot(cases > 0, controls > 0, length(y) == length(p))
  (sum(rank(p, ties.method = "average")[y == 1]) - cases * (cases + 1) / 2) /
    (cases * controls)
}

metrics <- function(y, p, cutoff = 0.5) {
  stopifnot(all(y %in% 0:1), all(is.finite(p)), all(p >= 0 & p <= 1),
            length(p) == length(y))
  flag <- p >= cutoff
  tp <- sum(flag & y == 1)
  fp <- sum(flag & y == 0)
  fn <- sum(!flag & y == 1)
  tn <- sum(!flag & y == 0)
  data.frame(cutoff, auc = auc(y, p), brier = mean((p - y)^2),
             accuracy = (tp + tn) / length(y),
             precision = if (tp + fp > 0) tp / (tp + fp) else NA_real_,
             recall = tp / (tp + fn), tp, fp, fn, tn)
}

# Resample held-out accounts in pairs, preserving the number of cases and controls.
auc_gain <- function(y, expanded, recent, draws = 1000, seed = 381) {
  delta <- function(i) auc(y[i], expanded[i]) - auc(y[i], recent[i])
  groups <- split(seq_along(y), y)
  stopifnot(length(groups) == 2, all(lengths(groups) >= 2))
  set.seed(seed)
  boot <- replicate(draws, delta(unlist(lapply(groups, sample, replace = TRUE), use.names = FALSE)))
  ci <- quantile(boot, c(0.025, 0.975), names = FALSE)
  data.frame(auc_gain = delta(seq_along(y)), lower = ci[1], upper = ci[2], draws)
}

evaluate <- function(x, draws = 1000) {
  idx <- split_accounts(x$default)
  train <- x[idx$train, ]
  test <- x[idx$test, ]
  score <- function(formula) {
    fit <- glm(formula, data = train, family = binomial(), na.action = na.fail)
    stopifnot(fit$converged, !anyNA(coef(fit)))
    predict(fit, newdata = test, type = "response")
  }
  recent <- score(default ~ recent)
  history <- score(default ~ .)
  y <- test$default
  baseline <- rep(mean(train$default), length(y))
  results <- rbind(
    data.frame(model = "Train prevalence", metrics(y, baseline)),
    data.frame(model = "Latest status", metrics(y, recent)),
    data.frame(model = "History", metrics(y, history)),
    data.frame(model = "History", metrics(y, history, 0.25))
  )
  list(metrics = results, gain = auc_gain(y, history, recent, draws))
}
