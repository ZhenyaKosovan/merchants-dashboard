# Minimal diagnostic test for the dashboard
# Run this with: Rscript diagnostic_test.R

library(shiny)
library(tidyverse)
library(highcharter)
library(DT)
library(scales)

# Load data
spend <- read_csv('data/merchant_spend.csv', show_col_types = FALSE)
sectors <- spend |> distinct(sector_reported) |> arrange(sector_reported) |> pull()

cat("Data loaded:\n")
cat("- Total rows:", nrow(spend), "\n")
cat("- Sectors:", paste(sectors, collapse = ", "), "\n\n")

# Test UI
ui <- fluidPage(
  titlePanel("Diagnostic Test - Minimal Dashboard"),
  sidebarLayout(
    sidebarPanel(
      h4("Controls:"),
      selectInput("sector", "Select Sector:", choices = sectors, selected = sectors[[1]]),
      hr(),
      h4("Session Info:"),
      verbatimTextOutput("session_info"),
      width = 3
    ),
    mainPanel(
      h3("Diagnostic Results:"),
      verbatimTextOutput("diagnostic"),
      hr(),
      h3("Test Plot (should show below):"),
      highchartOutput("test_plot", height = "300px"),
      hr(),
      h3("Test Table (should show below):"),
      DTOutput("test_table")
    )
  )
)

# Test Server
server <- function(input, output, session) {
  cat("\n=== SERVER FUNCTION CALLED - Session started ===\n")
  cat("Timestamp:", format(Sys.time()), "\n\n")

  # Reactive to get sector data
  sector_data <- reactive({
    cat(">>> sector_data reactive triggered for sector:", input$sector, "\n")
    result <- spend |> filter(sector_reported == input$sector)
    cat(">>> sector_data returning", nrow(result), "rows\n")
    result
  })

  # Reactive for YoY calculation
  yoy_calc <- reactive({
    cat(">>> yoy_calc reactive triggered\n")
    df <- sector_data() |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd) |>
      mutate(yoy = (`2024` - `2023`) / `2023`)
    cat(">>> yoy_calc returning", nrow(df), "rows\n")
    df
  })

  # Session info output
  output$session_info <- renderPrint({
    cat("Session ID:", session$token, "\n")
    cat("Connected:", !is.null(session$clientData$url_hostname), "\n")
    cat("Current sector:", input$sector, "\n")
  })

  # Diagnostic output
  output$diagnostic <- renderPrint({
    cat("=== Diagnostic Info ===\n")
    cat("Selected sector:", input$sector, "\n")
    cat("Sector data rows:", nrow(sector_data()), "\n")
    cat("YoY calculation rows:", nrow(yoy_calc()), "\n")
    cat("\nFirst few YoY values:\n")
    print(head(yoy_calc() |> select(week_index, `2023`, `2024`, yoy), 3))
  })

  # Test plot
  output$test_plot <- renderHighchart({
    cat(">>> renderHighchart called for test_plot\n")
    df <- yoy_calc()
    cat(">>> Creating plot with", nrow(df), "data points\n")

    highchart() |>
      hc_chart(type = "line") |>
      hc_title(text = paste0("YoY for ", input$sector)) |>
      hc_xAxis(categories = df$week_index, title = list(text = "Week")) |>
      hc_yAxis(labels = list(format = "{value}%"), title = list(text = "YoY %")) |>
      hc_add_series(
        name = "YoY",
        data = round(df$yoy * 100, 1),
        color = "#2C3E50"
      )
  })

  # Test table
  output$test_table <- renderDT({
    cat(">>> renderDT called for test_table\n")
    df <- yoy_calc()
    cat(">>> Creating table with", nrow(df), "rows\n")

    datatable(
      df |> transmute(
        Week = week_index,
        `2023 Spend` = dollar(`2023`),
        `2024 Spend` = dollar(`2024`),
        `YoY %` = percent(yoy, accuracy = 0.1)
      ),
      options = list(pageLength = 10),
      rownames = FALSE
    )
  })
}

# Run the app
cat("\n=== Starting diagnostic app ===\n")
cat("Open in browser: http://127.0.0.1:4625\n")
cat("Watch the console for diagnostic messages\n\n")

shinyApp(ui, server, options = list(port = 4625, host = "127.0.0.1"))
