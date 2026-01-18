library(shiny)
library(highcharter)
library(DT)

ui <- fluidPage(
  titlePanel("Minimal Widget Test"),
  h3("If you can see a chart and table below, htmlwidgets are working:"),
  hr(),
  h4("Chart:"),
  highchartOutput("test_chart", height = "300px"),
  hr(),
  h4("Table:"),
  DTOutput("test_table")
)

server <- function(input, output, session) {
  cat("Server started\n")

  output$test_chart <- renderHighchart({
    cat("Rendering chart\n")
    highchart() %>%
      hc_add_series(data = c(1, 3, 2, 4, 5), name = "Test Data") %>%
      hc_title(text = "Simple Test Chart")
  })

  output$test_table <- renderDT({
    cat("Rendering table\n")
    datatable(data.frame(
      A = 1:5,
      B = letters[1:5]
    ))
  })
}

shinyApp(ui, server, options = list(port = 4444))
