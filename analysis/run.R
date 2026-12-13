source("analysis/default.R")
args <- commandArgs(trailingOnly = TRUE)
input <- if (length(args)) args[1] else "data/UCI_Credit_Card.csv"
out <- if (length(args) > 1) args[2] else "results"
if (!file.exists(input)) stop("Missing CSV. Run python analysis/prepare.py first.")
x <- features(read.csv(input))
stopifnot(nrow(x) == 30000, sum(x$default) == 6636)
results <- evaluate(x)
dir.create(out, recursive = TRUE, showWarnings = FALSE)
for (name in names(results)) {
  table <- results[[name]]
  numeric_cols <- vapply(table, is.numeric, logical(1))
  table[numeric_cols] <- lapply(table[numeric_cols], round, digits = 6)
  print(table, row.names = FALSE)
  write.csv(table, file.path(out, paste0(name, ".csv")), row.names = FALSE)
}
