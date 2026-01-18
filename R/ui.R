# UI definition

ui <- fluidPage(
  theme = theme_main,
  tags$head(
    tags$style(HTML("
      /* Catppuccin Mocha DataTable styling */
      table.dataTable { background-color: #313244; color: #cdd6f4; }
      table.dataTable tbody tr { cursor: pointer; transition: background-color 0.2s ease; }
      table.dataTable tbody tr:hover { background-color: #45475a !important; }
      table.dataTable tbody tr.selected,
      table.dataTable tbody tr.row-excluded { background-color: rgba(243, 139, 168, 0.2) !important; }
      table.dataTable tbody tr.selected:hover,
      table.dataTable tbody tr.row-excluded:hover { background-color: rgba(243, 139, 168, 0.3) !important; }
      table.dataTable tbody tr.selected td:first-child,
      table.dataTable tbody tr.row-excluded td:first-child { border-left: 4px solid #f38ba8; }
      table.dataTable thead th { white-space: nowrap; background-color: #45475a; color: #cdd6f4; border-bottom: 2px solid #585b70; }
      table.dataTable tbody td { border-color: #45475a; }

      /* Link colors */
      a { color: #89b4fa; }
      a:hover { color: #b4befe; }

      /* HR styling */
      hr { border-color: #45475a; opacity: 1; }
    "))
  ),
  titlePanel("Merchant Monitoring Dashboard"),
  fluidRow(
    column(
      width = 3,
      selectInput("sector", "Sector", choices = sectors, selected = sectors[[1]])
    )
  ),
  hr(),
  tabsetPanel(
    tabPanel(
      "Sector overview",
      br(),
      uiOutput("exclusion_summary"),
      uiOutput("exclusion_impact"),
      uiOutput("sector_kpis"),
      br(),
      fluidRow(
        column(
          width = 6,
          highchartOutput("sector_yoy_plot", height = "500px")
        ),
        column(
          width = 6,
          tags$div(
            class = "d-flex justify-content-between align-items-center mb-2",
            tags$h5("Merchants", class = "mb-0"),
            tags$div(
              p(class = "text-muted small mb-0", "Click to toggle exclusion"),
              actionLink("clear_aggs", "Clear exclusions", class = "small")
            )
          ),
          DTOutput("agg_selector")
        )
      )
    ),
    tabPanel(
      "Merchant detail",
      br(),
      selectInput("focus_agg", "Focus aggregate merchant", choices = agg_choices, selected = agg_choices[[1]]),
      br(),
      uiOutput("merchant_summary"),
      br(),
      fluidRow(
        column(
          width = 6,
          highchartOutput("merchant_yoy_plot", height = "380px")
        ),
        column(
          width = 6,
          tags$div(
            class = "d-flex justify-content-between align-items-center mb-2",
            tags$h5("Locations", class = "mb-0"),
            tags$div(
              p(class = "text-muted small mb-0", "Click to toggle exclusion"),
              actionLink("clear_locations", "Clear exclusions", class = "small")
            )
          ),
          DTOutput("location_selector")
        )
      )
    ),
    tabPanel(
      "Issues",
      br(),
      uiOutput("issues_summary"),
      br(),
      h5("Flagged Issues by Type"),
      p(class = "text-muted small", "Issues identified in the merchant spend data, sorted by frequency."),
      br(),
      DTOutput("issues_table")
    )
  )
)
