# Operating characteristics of the Phase II design by Monte Carlo simulation.
# Shared by scripts/run_operating_characteristics.R and the Shiny app (app/).
# Synthetic educational data only.

simulate_scenario <- function(n, true_effect, residual_sd, alpha, reps,
                              seed, scenario_index) {
  stopifnot(reps >= 2, reps == floor(reps))
  results <- do.call(rbind, lapply(seq_len(reps), function(i) {
    data <- simulate_trial(n, true_effect, residual_sd,
                           seed + scenario_index * 100000L + i)
    analyze_trial(data, alpha)
  }))
  results$true_effect <- true_effect
  results
}

summarize_scenario <- function(results, true_effect) {
  reps <- nrow(results)
  rejection <- mean(results$reject)
  covered <- results$lower <= true_effect & results$upper >= true_effect
  coverage <- mean(covered)
  binomial_ci <- binom.test(sum(results$reject), reps)$conf.int
  data.frame(scenario = if (true_effect == 0) "Null" else "Alternative",
             true_effect = true_effect, replicates = reps,
             rejection_rate = rejection,
             rejection_mcse = sqrt(rejection * (1 - rejection) / reps),
             rejection_mc_lower = binomial_ci[1],
             rejection_mc_upper = binomial_ci[2],
             bias = mean(results$estimate - true_effect),
             bias_mcse = sd(results$estimate) / sqrt(reps),
             rmse = sqrt(mean((results$estimate - true_effect)^2)),
             ci_coverage = coverage,
             coverage_mcse = sqrt(coverage * (1 - coverage) / reps))
}

# Null (effect 0) and alternative (effect > 0) scenarios, with the same
# seeding scheme as the original operating-characteristics script.
operating_characteristics <- function(n = 240L, effect = 3, residual_sd = 8,
                                      alpha = 0.05, reps = 1000L,
                                      seed = 20261023L, keep_estimates = FALSE) {
  truths <- c(0, effect)
  sims <- lapply(seq_along(truths), function(k)
    simulate_scenario(n, truths[k], residual_sd, alpha, reps, seed, k))
  summary <- do.call(rbind, Map(summarize_scenario, sims, truths))
  if (keep_estimates) attr(summary, "estimates") <- sims
  summary
}

# Power across a grid of total sample sizes (alternative scenario only).
power_curve <- function(sizes, effect = 3, residual_sd = 8, alpha = 0.05,
                        reps = 200L, seed = 20261023L) {
  stopifnot(all(sizes %% 2 == 0), all(sizes >= 20))
  do.call(rbind, lapply(sizes, function(n) {
    res <- simulate_scenario(n, effect, residual_sd, alpha, reps, seed, 2L)
    power <- mean(res$reject)
    ci <- binom.test(sum(res$reject), reps)$conf.int
    data.frame(n = n, power = power, mc_lower = ci[1], mc_upper = ci[2])
  }))
}
