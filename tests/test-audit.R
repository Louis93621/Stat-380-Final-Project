# Run from the repository root. The optional CSV argument enables a full check.
options(warn = 2)
source("analysis/audit.R")
audit_fails <- function(expr) inherits(try(expr, silent = TRUE), "try-error")

# Four pairs exercise age boundaries and groups with a zero denominator.
y <- c(0, 0, 1, 1, 1, 0, 0, 1)
p <- c(0.5, 0.1, 0.4, 0.9, 0.3, 0.8, 0.2, 0.5)
d <- data.frame(ID = seq_along(y), default.payment.next.month = y,
                SEX = rep(c(1, 2), 4), AGE = c(21, 29, 30, 39, 40, 49, 50, 70),
                EDUCATION = c(0, 1, 2, 3, 4, 5, 6, NA), MARRIAGE = c(0, rep(1, 7)),
                LIMIT_BAL = c(1, 2, 3, 4, 5, 6, 7, 1))
for (k in paste0("PAY_", c(0, 2:6))) d[[k]] <- -1
for (k in c(paste0("BILL_AMT", 1:6), paste0("PAY_AMT", 1:6))) d[[k]] <- 0
d$PAY_0[2:4] <- c(-2, 0, 12)
d$PAY_2[2] <- -2

tables <- audit_tables(d, y, p)
s <- tables$subgroups
q <- tables$quality
stopifnot(identical(names(tables), c("subgroups", "quality")),
          identical(names(s), c("dimension", "group", "n", "events", "observed",
                    "predicted", "brier", "flagged", "tp", "fp", "fn", "tn",
                    "tpr", "fpr", "tpr_lo", "tpr_hi", "fpr_lo", "fpr_hi")),
          identical(names(q), c("field", "check", "count", "n", "share")),
          all(q$n == 8), all(q$share == q$count / q$n),
          all(q$count == c(0, 0, 4, 1, 1, 1, 1, 2, 1)),
          identical(s$group, c("Male", "Female", "<30", "30-39", "40-49", "50+")),
          all(s$n == c(4, 4, 2, 2, 2, 2)),
          all(s$events == c(2, 2, 0, 2, 1, 1)),
          all(s$flagged == c(1, 3, 1, 1, 1, 1)),
          all(s$tp + s$fp == s$flagged), all(s$tp + s$fn == s$events),
          all(s$tn + s$fp == s$n - s$events),
          all(is.na(s[3, c("tpr", "tpr_lo", "tpr_hi")])),
          all(is.na(s[4, c("fpr", "fpr_lo", "fpr_hi")])),
          s$tpr[1] == 0, s$tpr_lo[1] == 0, s$tpr[2] == 1, s$tpr_hi[2] == 1,
          abs(s$fpr_lo[3] - 0.09453121) < 1e-7,
          abs(s$fpr_hi[3] - 0.90546879) < 1e-7)

for (part in split(s, s$dimension)) {
  stopifnot(sum(part$n) == length(y), sum(part$events) == sum(y),
            abs(weighted.mean(part$predicted, part$n) - mean(p)) < 1e-12,
            abs(weighted.mean(part$brier, part$n) - mean((y - p)^2)) < 1e-12)
}
# IDs, labels and demographics never define the raw account profile.
altered <- transform(d, ID = ID + 9, SEX = 2, AGE = 25, default.payment.next.month = 1 - y)
stopifnot(identical(audit_quality(altered), q))
unusual <- d
unusual$AGE[1:3] <- c(NA, -1, 22.5)
unusual$SEX[1:2] <- c(NA, 3)
u <- audit_tables(unusual, y, p)$subgroups
stopifnot(sum(u$group == "Unknown") == 2, all(u$n[u$group == "Unknown"] == c(2, 3)),
          all(tapply(u$n, u$dimension, sum) == nrow(d)),
          all(audit_tables(d, y, p, 0)$subgroups$flagged == s$n),
          audit_fails(audit_tables(d, y, p[-1])),
          audit_fails(audit_tables(d, rev(y), p)),
          audit_fails(audit_tables(d, y, setNames(p, rev(rownames(d))))),
          audit_fails(audit_tables(d, y, replace(p, 1, Inf))),
          audit_fails(audit_tables(d, y, replace(p, 1, -0.1))),
          audit_fails(audit_tables(d, y, p, c(0.25, 0.5))),
          audit_fails(audit_tables(d, y, p, 1.1)),
          audit_fails(audit_tables(d, y, p, NA_real_)))

args <- commandArgs(trailingOnly = TRUE)
if (length(args)) {
  source("analysis/study.R")
  raw <- read.csv(args[1])
  x <- study_features(raw)
  idx <- split_accounts(x$default)
  holdout <- x[idx$test, ]
  fields <- model_specs()$history
  stopifnot(!any(c("ID", "SEX", "AGE", "EDUCATION", "MARRIAGE", target) %in% fields))
  scores <- score_logit(x[idx$train, ], holdout, fields)
  actual <- audit_tables(raw[idx$test, ], holdout$default, scores)
  for (part in split(actual$subgroups, actual$subgroups$dimension)) {
    stopifnot(sum(part$n) == 6000, sum(part$events) == 1327,
              sum(part$tp) == 483, sum(part$fp) == 208)
  }
  stopifnot(all(actual$quality$count == c(0, 0, 64, 11, 1292, 4185, 0, 141, 102)),
            all(audit_quality(raw)$count == c(0, 0, 345, 54, 6561, 21173, 0, 951, 817)))
  print(actual, row.names = FALSE)
}
cat("Audit checks passed.\n")
