# Compare two nested logistic models on identical accounts.
status <- paste0("PAY_", c(0, 2:6))
amounts <- c("LIMIT_BAL", paste0("BILL_AMT", 1:6), paste0("PAY_AMT", 1:6))
target <- "default.payment.next.month"

features <- function(d) {
  required <- c("ID", status, amounts, target)
  stopifnot(!anyDuplicated(names(d)), all(required %in% names(d)), !anyDuplicated(d$ID),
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
  stopifnot(all(y %in% 0:1), all(is.finite(p)))
  cases <- sum(y)
  controls <- length(y) - cases
  stopifnot(cases > 0, controls > 0, length(y) == length(p))
  (sum(rank(p, ties.method = "average")[y == 1]) - cases * (cases + 1) / 2) /
    (cases * controls)
}

metrics <- function(y, p, cutoff = 0.5) {
  stopifnot(all(y %in% 0:1), all(is.finite(p)), all(p >= 0 & p <= 1),
            length(p) == length(y), length(cutoff) == 1L,
            is.finite(cutoff), cutoff >= 0, cutoff <= 1)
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
  stopifnot(length(y) == length(expanded), length(y) == length(recent),
            all(y %in% 0:1), all(is.finite(c(expanded, recent))),
            length(draws) == 1, draws >= 2, draws == as.integer(draws))
  delta <- function(i) auc(y[i], expanded[i]) - auc(y[i], recent[i])
  groups <- split(seq_along(y), y)
  stopifnot(length(groups) == 2, all(lengths(groups) >= 2))
  set.seed(seed)
  boot <- replicate(draws, delta(unlist(lapply(groups, sample, replace = TRUE), use.names = FALSE)))
  ci <- quantile(boot, c(0.025, 0.975), names = FALSE)
  data.frame(auc_gain = delta(seq_along(y)), lower = ci[1], upper = ci[2], draws)
}

score_logit <- function(train, test, fields) {
  stopifnot(!any(c("default", target, "ID", "AGE", "EDUCATION", "MARRIAGE", "SEX") %in% fields))
  fit <- glm(reformulate(fields, response = "default"), data = train,
             family = binomial(), na.action = na.fail)
  stopifnot(fit$converged, all(is.finite(coef(fit))))
  p <- predict(fit, newdata = test, type = "response")
  stopifnot(identical(names(p), rownames(test)), all(is.finite(p)))
  p
}

# Retain the first follow-up's estimands and CSV layout verbatim.
reference_tables <- function(y, scores, draws) {
  results <- rbind(
    data.frame(model = "Train prevalence", metrics(y, scores$prevalence)),
    data.frame(model = "Latest status", metrics(y, scores$recent)),
    data.frame(model = "History", metrics(y, scores$history)),
    data.frame(model = "History", metrics(y, scores$history, 0.25))
  )
  list(metrics = results, gain = auc_gain(y, scores$history, scores$recent, draws))
}

evaluate <- function(x, draws = 1000) {
  idx <- split_accounts(x$default)
  train <- x[idx$train, ]
  test <- x[idx$test, ]
  scores <- list(prevalence = rep(mean(train$default), nrow(test)),
                 recent = score_logit(train, test, "recent"),
                 history = score_logit(train, test, c("recent", status[-1], amounts)))
  reference_tables(test$default, scores, draws)
}
