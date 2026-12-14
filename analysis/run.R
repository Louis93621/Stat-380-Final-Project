source("analysis/study.R")
args <- commandArgs(trailingOnly = TRUE)
input <- if (length(args)) args[1] else "data/UCI_Credit_Card.csv"
out <- if (length(args) > 1) args[2] else "results"
if (length(args) > 2L) stop("Usage: Rscript analysis/run.R [input.csv] [output_directory]")
if (!file.exists(input)) stop("Missing CSV. Run python analysis/prepare.py first.")
# Lock row order as well as values. The split uses positions in the verified CSV.
if (unname(tools::md5sum(input)) != "70ba0b2389a81549c5dc34a3fa813424") {
  stop("CSV differs from the verified conversion. Rebuild with analysis/prepare.py.")
}
d <- read.csv(input)
stopifnot(nrow(d) == 30000, identical(d$ID, seq_len(nrow(d))), sum(d[[target]]) == 6636)
results <- study(d)
dir.create(out, recursive = TRUE, showWarnings = FALSE)
for (name in names(results)) {
  tab <- results[[name]]
  numeric_cols <- vapply(tab, is.numeric, logical(1))
  tab[numeric_cols] <- lapply(tab[numeric_cols], round, digits = 6)
  write.csv(tab, file.path(out, paste0(name, ".csv")), row.names = FALSE)
  message(name, ": ", nrow(tab), " aggregate rows")
}
