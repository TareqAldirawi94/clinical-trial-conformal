# Copy the shared analysis functions into app/R so the Shiny app is
# self-contained (needed for deployment). Run from the repository root
# after changing any of these files; tests/test_app.R checks the copies.
files <- c("simulate_trial.R", "analyze_trial.R", "operating_characteristics.R")
dir.create("app/R", showWarnings = FALSE)
ok <- file.copy(file.path("R", files), file.path("app/R", files), overwrite = TRUE)
stopifnot(all(ok))
cat("Synced", length(files), "files to app/R\n")
