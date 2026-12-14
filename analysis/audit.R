# Descriptive checks on a fixed set of accounts. No fitting or subgroup tuning.
audit_wilson <- function(k, n) {
  if (!n) return(c(NA_real_, NA_real_))
  z <- qnorm(0.975)
  rate <- k / n
  denom <- 1 + z^2 / n
  center <- (rate + z^2 / (2 * n)) / denom
  half <- z * sqrt(rate * (1 - rate) / n + z^2 / (4 * n^2)) / denom
  c(if (k == 0) 0 else center - half, if (k == n) 1 else center + half)
}

audit_valid_age <- function(age) {
  is.finite(age) & age > 0 & age == floor(age)
}

audit_quality <- function(d) {
  repayment <- paste0("PAY_", c(0, 2:6))
  history <- c("LIMIT_BAL", repayment, paste0("BILL_AMT", 1:6), paste0("PAY_AMT", 1:6))
  required <- c("SEX", "AGE", "EDUCATION", "MARRIAGE", history)
  stopifnot(is.data.frame(d), nrow(d) > 0, !anyDuplicated(names(d)), all(required %in% names(d)),
            all(vapply(d[required], is.numeric, logical(1))))
  check_rows <- function(field, check, flag) {
    data.frame(field, check, count = sum(flag), n = nrow(d), share = mean(flag))
  }
  # Count accounts once per check, including when several months have the code.
  pay <- as.matrix(d[repayment])
  profile <- d[history]
  repeated <- duplicated(profile)
  rbind(
    check_rows("SEX", "Outside codes 1-2", !d$SEX %in% 1:2),
    check_rows("AGE", "Missing or invalid years", !audit_valid_age(d$AGE)),
    check_rows("EDUCATION", "Outside codes 1-4", !d$EDUCATION %in% 1:4),
    check_rows("MARRIAGE", "Outside codes 1-3", !d$MARRIAGE %in% 1:3),
    check_rows("Repayment", "Code -2 in any month", rowSums(pay == -2, na.rm = TRUE) > 0),
    check_rows("Repayment", "Code 0 in any month", rowSums(pay == 0, na.rm = TRUE) > 0),
    check_rows("Repayment", "Outside codes -2 to 9",
               rowSums(matrix(!pay %in% -2:9, nrow = nrow(d))) > 0),
    check_rows("History", "Rows sharing a raw profile",
               repeated | duplicated(profile, fromLast = TRUE)),
    check_rows("History", "Rows beyond the first per raw profile", repeated)
  )
}

audit_tables <- function(d, y, p, cutoff = 0.5) {
  outcome <- "default.payment.next.month"
  stopifnot(is.data.frame(d), nrow(d) > 0, outcome %in% names(d),
            is.numeric(y) || is.logical(y), is.null(dim(y)), length(y) == nrow(d),
            all(y %in% 0:1), all(y == d[[outcome]]),
            is.numeric(p), is.null(dim(p)), length(p) == nrow(d),
            all(is.finite(p)), all(p >= 0 & p <= 1),
            is.numeric(cutoff), length(cutoff) == 1, is.null(dim(cutoff)),
            is.finite(cutoff), cutoff >= 0, cutoff <= 1)
  for (v in list(y, p)) {
    if (!is.null(names(v)) && !identical(names(v), rownames(d))) {
      stop("Named vectors must follow the same row order as the account data")
    }
  }
  # Calculate the common threshold decision before accessing audit groups.
  flagged <- p >= cutoff
  quality <- audit_quality(d)
  by_group <- function(dimension, group, levels) {
    group[is.na(group)] <- "Unknown"
    groups <- intersect(c(levels, "Unknown"), group)
    lapply(groups, function(label) {
      i <- group == label
      n <- sum(i)
      events <- sum(y[i])
      controls <- n - events
      tp <- sum(flagged[i] & y[i] == 1)
      fp <- sum(flagged[i] & y[i] == 0)
      tpr_ci <- audit_wilson(tp, events)
      fpr_ci <- audit_wilson(fp, controls)
      data.frame(dimension, group = label, n, events,
                 observed = events / n, predicted = mean(p[i]),
                 brier = mean((y[i] - p[i])^2), flagged = tp + fp,
                 tp, fp, fn = events - tp, tn = controls - fp,
                 tpr = if (events) tp / events else NA_real_,
                 fpr = if (controls) fp / controls else NA_real_,
                 tpr_lo = tpr_ci[1], tpr_hi = tpr_ci[2],
                 fpr_lo = fpr_ci[1], fpr_hi = fpr_ci[2])
    })
  }
  sex_levels <- c("Male", "Female")
  sex <- sex_levels[match(d$SEX, 1:2)]
  age_levels <- c("<30", "30-39", "40-49", "50+")
  age <- as.character(cut(d$AGE, c(0, 30, 40, 50, Inf),
                          labels = age_levels, right = FALSE))
  age[!audit_valid_age(d$AGE)] <- NA_character_
  subgroups <- do.call(rbind, c(by_group("sex", sex, sex_levels),
                                 by_group("age", age, age_levels)))
  list(subgroups = subgroups, quality = quality)
}
