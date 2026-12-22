# Interactive Phase II trial simulator.
# Run from the repository root with: shiny::runApp("app")
# Synthetic educational data only; not for real trial planning.
# Analysis functions are loaded automatically from app/R/ (copies of R/).

library(shiny)

# Load the analysis functions shipped with the app (copies of ../R/).
if (!dir.exists("R") || !file.exists("R/operating_characteristics.R")) {
  stop("Cannot find app/R/. Unzip the whole project folder first, then run ",
       "shiny::runApp(\"app\") from the repository root.")
}
for (f in list.files("R", pattern = "[.]R$", full.names = TRUE)) source(f, local = TRUE)

fmt_pct <- function(x) sprintf("%.1f%%", 100 * x)
fmt_num <- function(x, d = 2) formatC(x, format = "f", digits = d)

ui <- navbarPage(
  title = "Phase II Trial Simulator",
  header = tags$p(style = "margin: 0 15px 10px; color: #666;",
    "Two-arm randomized trial, ANCOVA primary analysis. All data are simulated."),
  tabPanel("Design and operating characteristics",
    sidebarLayout(
      sidebarPanel(width = 3,
        sliderInput("n", "Total sample size (1:1 randomization)",
                    min = 40, max = 600, value = 240, step = 20, ticks = FALSE),
        sliderInput("effect", "True treatment effect (score points)",
                    min = 0.5, max = 8, value = 3, step = 0.5),
        sliderInput("sd", "Residual standard deviation",
                    min = 4, max = 16, value = 8, step = 0.5),
        selectInput("alpha", "Two-sided significance level",
                    c("0.01" = 0.01, "0.05" = 0.05, "0.10" = 0.10),
                    selected = 0.05),
        numericInput("reps", "Simulated trials per scenario",
                     value = 500, min = 100, max = 2000, step = 100),
        numericInput("seed", "Random seed", value = 20261023, min = 1),
        actionButton("run", "Run simulation", class = "btn-primary"),
        helpText("Power and type I error are estimated by Monte Carlo,",
                 "so each estimate is shown with its simulation error.")
      ),
      mainPanel(width = 9,
        h4("Summary"),
        uiOutput("headline"),
        h4("Operating characteristics"),
        tableOutput("oc_table"),
        fluidRow(
          column(6, plotOutput("estimate_plot", height = 320)),
          column(6, plotOutput("power_plot", height = 320))
        ),
        helpText("The power curve uses the same number of simulated trials (up to 500)",
                 "per sample size; the dotted line marks the chosen sample size.")
      )
    )
  ),
  tabPanel("Example trial: tables and figure",
    sidebarLayout(
      sidebarPanel(width = 3,
        numericInput("trial_seed", "Seed for one simulated trial", value = 101),
        helpText("Uses the sample size, effect and standard deviation set on",
                 "the first tab."),
        downloadButton("download_data", "Download simulated dataset (CSV)"),
        br(), br(),
        downloadButton("download_tables", "Download tables (CSV)")
      ),
      mainPanel(width = 9,
        h4("Table 1. Baseline characteristics by arm"),
        tableOutput("baseline"),
        h4("Table 2. Primary efficacy analysis (ANCOVA)"),
        tableOutput("efficacy"),
        h4("Table 3. Adverse events by arm"),
        tableOutput("safety"),
        h4("Figure 1. Week-12 improvement by arm"),
        plotOutput("box_plot", height = 320)
      )
    )
  ),
  tabPanel("About",
    fluidRow(column(8, offset = 1,
      h4("What this app does"),
      p("It simulates a two-arm Phase II trial with a continuous week-12",
        "endpoint and analyzes each trial with ANCOVA adjusted for baseline",
        "score, age and biomarker, as specified in the project's statistical",
        "analysis plan."),
      p("Under the null (no effect) the rejection rate estimates the type I",
        "error; under the chosen effect it estimates power. Bias, RMSE and",
        "confidence-interval coverage of the treatment estimate are also",
        "reported, each with Monte Carlo uncertainty."),
      p("The example-trial tab produces the summary tables a study report",
        "would contain: baseline characteristics, the primary efficacy",
        "result, and adverse-event incidence by arm."),
      p("All data are synthetic. Source code and tests:",
        a("github.com/TareqAldirawi94/clinical-trial-conformal",
          href = "https://github.com/TareqAldirawi94/clinical-trial-conformal",
          target = "_blank"))
    ))
  )
)

server <- function(input, output, session) {
  design <- eventReactive(input$run, {
    list(n = input$n, effect = input$effect, sd = input$sd,
         alpha = as.numeric(input$alpha),
         reps = max(100, min(2000, round(input$reps))),
         seed = as.integer(input$seed))
  }, ignoreNULL = FALSE)

  oc <- reactive({
    d <- design()
    withProgress(message = "Simulating trials", value = 0.3, {
      operating_characteristics(d$n, d$effect, d$sd, d$alpha, d$reps,
                                d$seed, keep_estimates = TRUE)
    })
  })

  curve <- reactive({
    d <- design()
    sizes <- sort(unique(pmax(20, 2 * round(seq(0.25, 2, by = 0.25) * d$n / 2))))
    withProgress(message = "Computing power curve", value = 0.6, {
      # Same seed and scenario index as the main alternative scenario, so the
      # curve point at the chosen sample size matches the headline power
      # whenever reps <= 500.
      power_curve(sizes, d$effect, d$sd, d$alpha, reps = min(d$reps, 500L),
                  seed = d$seed)
    })
  })

  output$headline <- renderUI({
    s <- oc(); d <- design()
    alt <- s[s$scenario == "Alternative", ]; nul <- s[s$scenario == "Null", ]
    target <- curve()$n[curve()$power >= 0.8]
    tags$ul(
      tags$li(sprintf("With %d patients and a true effect of %s points, estimated power is %s (95%% Monte Carlo interval %s to %s).",
                      d$n, d$effect, fmt_pct(alt$rejection_rate),
                      fmt_pct(alt$rejection_mc_lower), fmt_pct(alt$rejection_mc_upper))),
      tags$li(sprintf("Under no effect, the type I error is %s against a nominal %s.",
                      fmt_pct(nul$rejection_rate), fmt_pct(d$alpha))),
      tags$li(if (length(target))
        sprintf("On the power curve, the smallest sample size with estimated power of at least 80%% is %d.", min(target))
        else "None of the sample sizes on the power curve reached 80% power.")
    )
  })

  output$oc_table <- renderTable({
    s <- oc()
    data.frame(Scenario = s$scenario, `True effect` = s$true_effect,
               `Trials` = s$replicates,
               `Rejection rate` = fmt_pct(s$rejection_rate),
               `Monte Carlo 95% CI` = paste0(fmt_pct(s$rejection_mc_lower), " to ",
                                             fmt_pct(s$rejection_mc_upper)),
               Bias = fmt_num(s$bias), RMSE = fmt_num(s$rmse),
               `CI coverage` = fmt_pct(s$ci_coverage), check.names = FALSE)
  }, striped = TRUE)

  output$estimate_plot <- renderPlot({
    est <- attr(oc(), "estimates")[[2]]; d <- design()
    hist(est$estimate, breaks = 30, col = "#9ecae1", border = "white",
         main = "Estimated treatment effect across simulated trials",
         xlab = "ANCOVA estimate (score points)")
    abline(v = d$effect, lwd = 2, col = "#08519c")
    legend("topright", "True effect", lwd = 2, col = "#08519c", bty = "n")
  })

  output$power_plot <- renderPlot({
    pc <- curve()
    plot(pc$n, pc$power, type = "b", pch = 19, ylim = c(0, 1),
         xlab = "Total sample size", ylab = "Power", col = "#08519c",
         main = "Power by sample size")
    arrows(pc$n, pc$mc_lower, pc$n, pc$mc_upper, angle = 90, code = 3,
           length = 0.03, col = "#6baed6")
    abline(h = 0.8, lty = 2, col = "grey40")
    abline(v = design()$n, lty = 3, col = "grey60")
  })

  trial <- reactive({
    d <- design()
    simulate_trial(d$n, d$effect, d$sd, as.integer(input$trial_seed))
  })

  baseline_tbl <- reactive({
    b <- baseline_table(trial())
    labels <- c(age = "Age (years)", baseline_score = "Baseline score",
                biomarker = "Biomarker (standardized)")
    data.frame(Arm = b$arm, Variable = unname(labels[b$variable]), N = as.integer(b$n),
               Mean = fmt_num(b$mean), SD = fmt_num(b$sd))
  })
  efficacy_tbl <- reactive({
    e <- analyze_trial(trial(), as.numeric(design()$alpha))
    data.frame(`Adjusted difference` = fmt_num(e$estimate),
               `Standard error` = fmt_num(e$standard_error),
               `Confidence interval` = sprintf("%s to %s", fmt_num(e$lower), fmt_num(e$upper)),
               `p-value` = formatC(e$p_value, format = "g", digits = 3),
               check.names = FALSE)
  })
  safety_tbl <- reactive({
    s <- safety_table(trial())
    data.frame(Arm = s$arm, Event = sub("^ae_", "", s$event),
               Patients = as.integer(s$patients_with_event), N = as.integer(s$denominator),
               Percent = sprintf("%.1f%%", s$percent))
  })

  output$baseline <- renderTable(baseline_tbl(), striped = TRUE)
  output$efficacy <- renderTable(efficacy_tbl(), striped = TRUE)
  output$safety <- renderTable(safety_tbl(), striped = TRUE)

  output$box_plot <- renderPlot({
    t <- trial()
    boxplot(improvement_week12 ~ factor(treatment, labels = c("Control", "Investigational")),
            data = t, col = c("#d9d9d9", "#9ecae1"), xlab = "",
            ylab = "Week-12 improvement (score points)")
  })

  output$download_data <- downloadHandler(
    filename = function() sprintf("simulated_trial_seed%s.csv", input$trial_seed),
    content = function(file) write.csv(trial(), file, row.names = FALSE))
  output$download_tables <- downloadHandler(
    filename = function() sprintf("trial_tables_seed%s.csv", input$trial_seed),
    content = function(file) {
      out <- rbind(
        cbind(table = "Baseline", baseline_tbl()[, c("Arm", "Variable")],
              value = paste0(baseline_tbl()$Mean, " (", baseline_tbl()$SD, ")")),
        cbind(table = "Safety", Arm = safety_tbl()$Arm, Variable = safety_tbl()$Event,
              value = paste0(safety_tbl()$Patients, " (", safety_tbl()$Percent, ")")))
      write.csv(out, file, row.names = FALSE)
    })
}

shinyApp(ui, server)
