# Run from the repository root (open the .Rproj file in RStudio).
if (!file.exists("R/config.R")) {
  stop("Open clinical-trial-conformal.Rproj or setwd() to the repository root first.")
}

source("R/config.R")
source("R/simulate_trial.R")
source("R/analyze_trial.R")
source("R/operating_characteristics.R")
cfg <- trial_config()
args <- commandArgs(trailingOnly = TRUE)
reps <- if (length(args)) suppressWarnings(as.numeric(args[1])) else 1000
stopifnot(length(reps) == 1, is.finite(reps), reps >= 2, reps == floor(reps))
summary <- operating_characteristics(cfg$n, cfg$effect, cfg$residual_sd,
                                     cfg$test_alpha, reps, cfg$seed)
dir.create("outputs", showWarnings = FALSE)
write.csv(summary, "outputs/operating_characteristics.csv", row.names = FALSE)
print(summary)
