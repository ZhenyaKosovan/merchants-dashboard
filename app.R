# Entry point for the Shiny app (package-style layout)

source(file.path("R", "global.R"))
source(file.path("R", "ui.R"))
source(file.path("R", "server.R"))

shinyApp(ui = ui, server = server)
