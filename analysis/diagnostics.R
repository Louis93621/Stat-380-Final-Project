# Source analysis/default.R first for its tie-aware ROC AUC.
# All tables describe the supplied holdout scores. No probabilities are refitted.

average_precision <- function(y, p) {
  # Add every tied block as a unit. Weight precision by the gain in recall.
  idx <- order(p, decreasing = TRUE)
  ends <- c(which(diff(p[idx]) != 0), length(p))
  tp <- cumsum(y[idx])[ends]
  sum((tp / ends) * diff(c(0, tp))) / sum(y)
}

calibration_fit <- function(y, p) {
  eps <- .Machine$double.eps
  z <- qlogis(pmin(1 - eps, pmax(eps, p)))
  cases <- range(z[y == 1])
  controls <- range(z[y == 0])
  undefined <- c(NA_real_, NA_real_)
  # With one predictor, touching ranges also imply quasi-separation.
  # This handles a constant predictor as well as either direction of separation.
  if (cases[1] >= controls[2] || controls[1] >= cases[2]) return(undefined)
  fit <- tryCatch(
    suppressWarnings(glm.fit(cbind(1, z), y, family = binomial())),
    error = function(e) NULL
  )
  if (is.null(fit) || !fit$converged || fit$rank != 2 || any(!is.finite(fit$coefficients))) {
    return(undefined)
  }
  unname(fit$coefficients)
}

reliability_bins <- function(model, y, p) {
  edges <- (0:10) / 10
  bin <- seq_len(10)
  group <- findInterval(p, edges, rightmost.closed = TRUE)
  n <- tabulate(group, 10)
  events <- tabulate(group[y == 1], 10)
  predicted <- as.numeric(tapply(p, factor(group, levels = bin), mean))
  size <- ifelse(n > 0, n, NA_real_)
  observed <- events / size

  # Pointwise two-sided 95% Wilson score limits for the observed event fraction.
  z <- qnorm(0.975)
  center <- (events + z^2 / 2) / (size + z^2)
  half <- z * sqrt(events * (1 - observed) + z^2 / 4) / (size + z^2)
  data.frame(model, bin, lower = edges[bin], upper = edges[bin + 1],
             n, events, predicted, observed,
             lo = ifelse(n > 0 & events == 0, 0, center - half),
             hi = ifelse(n > 0 & events == n, 1, center + half))
}

cutoff_curve <- function(model, y, p) {
  cutoff <- (0:100) / 100
  # Count scores strictly below the cutoff to retain equality as positive.
  fn <- findInterval(cutoff, sort(p[y == 1]), left.open = TRUE)
  tn <- findInterval(cutoff, sort(p[y == 0]), left.open = TRUE)
  tp <- sum(y == 1) - fn
  fp <- sum(y == 0) - tn
  data.frame(model, cutoff, tp, fp, tn, fn,
             precision = ifelse(tp + fp > 0, tp / (tp + fp), NA_real_),
             recall = tp / (tp + fn), fpr = fp / (fp + tn))
}

diagnostics <- function(y, scores) {
  if (!is.null(dim(y)) || !(is.numeric(y) || is.logical(y)) ||
      !all(y %in% 0:1) || length(unique(y)) != 2) {
    stop("Expected a binary outcome vector containing both classes")
  }
  ids <- names(scores)
  if (!is.list(scores) || !length(scores) || is.null(ids) ||
      anyNA(ids) || any(!nzchar(trimws(ids))) || anyDuplicated(ids)) {
    stop("Provide a nonempty list with one unique name per model")
  }
  keys <- Filter(Negate(is.null), c(list(names(y)), lapply(scores, names)))
  if (length(keys) > 1 && !all(vapply(keys, identical, logical(1), keys[[1]]))) {
    stop("Named vectors must use the same account order")
  }
  y <- as.integer(y)
  results <- lapply(seq_along(scores), function(i) {
    model <- ids[i]
    p <- scores[[i]]
    if (!is.numeric(p) || !is.null(dim(p)) || length(p) != length(y) ||
        !all(is.finite(p)) || any(p < 0 | p > 1)) {
      stop("Expected one finite probability per outcome for model ", model)
    }
    p <- as.numeric(p)
    eps <- .Machine$double.eps
    loss <- -c(log(pmax(eps, p[y == 1])), log1p(-pmin(1 - eps, p[y == 0])))
    calibration <- calibration_fit(y, p)
    list(
      summary_scores = data.frame(
        model, auc = auc(y, p), average_precision = average_precision(y, p),
        brier = mean((p - y)^2), log_loss = mean(loss),
        cal_intercept = calibration[1], cal_slope = calibration[2],
        observed = mean(y), predicted = mean(p)
      ),
      reliability = reliability_bins(model, y, p),
      curves = cutoff_curve(model, y, p)
    )
  })
  fields <- names(results[[1]])
  setNames(lapply(fields, function(field) {
    do.call(rbind, lapply(results, `[[`, field))
  }), fields)
}
