library(shiny)
library(bslib)
library(highcharter)
library(DT)

# Same theme as the main app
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
      table.dataTable tbody tr { cursor: pointer; transition: background-color 0.2s ease; }
      table.dataTable tbody tr:hover { background-color: #f5f7fa !important; }
    "))
  ),
  titlePanel("Test with Tabs and Theme"),
  sidebarLayout(
    sidebarPanel(
      selectInput("test", "Test", choices = c("A", "B")),
      width = 3
    ),
    mainPanel(
      tabsetPanel(
        tabPanel(
          "Tab 1",
          br(),
          h4("Chart should appear below:"),
          highchartOutput("test_chart", height = "320px"),
          br(),
          h4("Table should appear below:"),
          DTOutput("test_table")
        ),
        tabPanel(
          "Tab 2",
          br(),
          p("Second tab content")
        )
      )
    )
  )
)

server <- function(input, output, session) {
  cat("=== Server started ===\n")

  output$test_chart <- renderHighchart({
    cat("DEBUG: Rendering chart\n")
    result <- highchart() %>%
      hc_chart(type = "line") %>%
      hc_title(text = "Test Chart") %>%
      hc_add_series(data = c(1, 3, 2, 4, 5), name = "Test")
    cat("DEBUG: Chart created and returning\n")
    result
  })

  output$test_table <- renderDT({
    cat("DEBUG: Rendering table\n")
    result <- datatable(data.frame(
      A = 1:5,
      B = letters[1:5],
      C = c(10, 20, 30, 40, 50)
    ))
    cat("DEBUG: Table created and returning\n")
    result
  })
}

cat("Starting test app on port 4445\n")
cat("Open: http://127.0.0.1:4445\n")
shinyApp(ui, server, options = list(port = 4445))
