library(shiny)
library(tidyverse)
library(bslib)
library(highcharter)
library(DT)
library(scales)

# Load the actual data
spend <- read_csv('data/merchant_spend.csv', show_col_types = FALSE) |>
  mutate(week_start = as_date(week_start))

sectors <- spend |> distinct(sector_reported) |> arrange(sector_reported) |> pull()

# Same theme
theme_main <- bs_theme(
  bootswatch = "flatly",
  primary = "#2C3E50",
  base_font = font_google("Barlow"),
  heading_font = font_google("Montserrat")
)

ui <- fluidPage(
  theme = theme_main,
  tags$head(
    tags$style(HTML("
      table.dataTable tbody tr { cursor: pointer; }
      table.dataTable tbody tr:hover { background-color: #f5f7fa !important; }
    "))
  ),
  titlePanel("Test Sector Overview"),
  sidebarLayout(
    sidebarPanel(
      selectInput("sector", "Sector", choices = sectors, selected = sectors[[1]]),
      width = 3
    ),
    mainPanel(
      tabsetPanel(
        tabPanel(
          "Sector overview",
          br(),
          h4("Chart below:"),
          highchartOutput("sector_yoy_plot", height = "320px"),
          br(),
          h4("Table below:"),
          DTOutput("agg_selector")
        ),
        tabPanel(
          "Other tab",
          br(),
          p("Other content")
        )
      )
    )
  )
)

server <- function(input, output, session) {
  cat("=== Server started ===\n")

  # Mimic the exact same reactive chain
  sector_spend <- reactive({
    req(input$sector)
    cat("sector_spend reactive for:", input$sector, "\n")
    spend |> filter(sector_reported == input$sector)
  })

  sector_yoy <- reactive({
    req(input$sector)
    cat("sector_yoy reactive\n")
    sector_spend() |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd) |>
      arrange(week_index) |>
      mutate(
        yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)
      )
  })

  output$sector_yoy_plot <- renderHighchart({
    cat("DEBUG: sector_yoy_plot render called\n")
    df <- sector_yoy()
    cat("DEBUG: sector_yoy() returned", nrow(df), "rows\n")
    validate(need(nrow(df) > 0, "No data after filters."))

    cat("DEBUG: Creating highchart\n")
    hc <- highchart() |>
      hc_chart(type = "line") |>
      hc_title(text = paste0("Spend YoY - ", input$sector)) |>
      hc_xAxis(categories = df$week_index, title = list(text = "Week")) |>
      hc_yAxis(labels = list(format = "{value}%"), title = list(text = "YoY")) |>
      hc_add_series(
        name = "YoY",
        data = round(df$yoy * 100, 1),
        color = "#2C3E50",
        lineWidth = 3
      )

    cat("DEBUG: Returning highchart\n")
    hc
  })

  agg_selector_data <- reactive({
    req(input$sector)
    cat("agg_selector_data reactive\n")
    df <- spend |> filter(sector_reported == input$sector)

    wk <- max(df$week_index)
    sector_baseline <- df |>
      filter(week_index == wk, year == 2023) |>
      summarise(total = sum(spend_usd)) |>
      pull(total)

    df |>
      filter(week_index == wk) |>
      group_by(aggregate_reported) |>
      summarise(
        spend_2023 = sum(spend_usd[year == 2023]),
        spend_2024 = sum(spend_usd[year == 2024]),
        .groups = "drop"
      ) |>
      mutate(
        yoy = if_else(spend_2023 > 0, (spend_2024 - spend_2023) / spend_2023, NA_real_),
        change_usd = spend_2024 - spend_2023,
        contribution_pp = (spend_2024 - spend_2023) / sector_baseline
      )
  })

  output$agg_selector <- renderDT({
    cat("DEBUG: agg_selector render called\n")
    df <- agg_selector_data()
    cat("DEBUG: agg_selector_data() returned", nrow(df), "rows\n")

    cat("DEBUG: Creating datatable\n")
    dt <- datatable(
      df |> transmute(
        Merchant = aggregate_reported,
        `2024 Spend` = dollar(spend_2024),
        `YoY %` = percent(yoy, accuracy = 0.1),
        `Δ vs 2023` = dollar(change_usd)
      ),
      options = list(pageLength = 10),
      rownames = FALSE
    )

    cat("DEBUG: Returning datatable\n")
    dt
  })
}

cat("Starting test app on port 4446\n")
shinyApp(ui, server, options = list(port = 4446))
