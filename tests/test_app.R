# Checks for the operating-characteristics functions and the Shiny app.
# Run from the repository root: source("tests/test_app.R")
if (!file.exists("R/config.R")) {
  stop("Open clinical-trial-conformal.Rproj or setwd() to the repository root first.")
}
source("R/simulate_trial.R")
source("R/analyze_trial.R")
source("R/operating_characteristics.R")

# 1. The app's copies must match the shared functions exactly.
files <- c("simulate_trial.R", "analyze_trial.R", "operating_characteristics.R")
same <- vapply(files, function(f) identical(readLines(file.path("R", f)),
                                            readLines(file.path("app/R", f))), logical(1))
if (!all(same)) stop("app/R is out of date: run scripts/sync_app_functions.R (",
                     paste(files[!same], collapse = ", "), ")")

# 2. Same seed gives identical results; a different seed does not.
a <- operating_characteristics(reps = 50, seed = 11)
stopifnot(identical(a, operating_characteristics(reps = 50, seed = 11)),
          !identical(a, operating_characteristics(reps = 50, seed = 12)),
          identical(a$scenario, c("Null", "Alternative")))

# 3. Under the null, the rejection rate is consistent with alpha
#    (99.9% binomial acceptance region for 400 trials).
null_rate <- operating_characteristics(reps = 400, seed = 7)$rejection_rate[1]
bounds <- qbinom(c(0.0005, 0.9995), 400, 0.05) / 400
stopifnot(null_rate >= bounds[1], null_rate <= bounds[2])

# 4. Power grows with sample size at the ends of the curve, and estimates
#    stay within [0, 1].
pc <- power_curve(c(60, 600), effect = 3, residual_sd = 8, reps = 200, seed = 3)
stopifnot(pc$power[2] > pc$power[1], all(pc$power >= 0 & pc$power <= 1),
          all(pc$mc_lower <= pc$power & pc$power <= pc$mc_upper))
stopifnot(inherits(try(power_curve(c(61), reps = 10), silent = TRUE), "try-error"))

# 5. Shiny server smoke test (only if shiny is installed).
if (requireNamespace("shiny", quietly = TRUE)) {
  shiny::testServer(shiny::shinyAppDir("app"), {
    session$setInputs(n = 120, effect = 4, sd = 8, alpha = "0.05", reps = 100,
                      seed = 5, trial_seed = 9, run = 1)
    stopifnot(nrow(oc()) == 2, oc()$replicates[1] == 100,
              nrow(baseline_tbl()) == 6, nrow(safety_tbl()) == 10,
              nrow(trial()) == 120, nrow(curve()) >= 5)
  })
}
cat("All app checks passed.\n")
