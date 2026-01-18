# Shared setup for the Shiny app (package-style layout)

library(shiny)
library(bslib)
library(tidyverse)
library(lubridate)
library(highcharter)
library(scales)
library(DT)

# Constants ---------------------------------------------------------------

# Data validation constants
MIN_WEEK_INDEX <- 1
MAX_WEEK_INDEX <- 53

# Data --------------------------------------------------------------------

spend <- readr::read_csv(file.path("data", "merchant_spend.csv"), show_col_types = FALSE) |>
  mutate(week_start = as_date(week_start))

# Validate required columns exist
required_cols <- c("sector_reported", "aggregate_reported", "location_id",
                   "location_name", "year", "week_index", "week_start",
                   "spend_usd", "issue_notes")

missing_cols <- setdiff(required_cols, names(spend))
if (length(missing_cols) > 0) {
  stop(sprintf("Missing required columns in merchant_spend.csv: %s",
               paste(missing_cols, collapse = ", ")))
}

# Validate and convert data types
spend <- spend |>
  mutate(
    week_start = as_date(week_start),
    year = as.integer(year),
    week_index = as.integer(week_index),
    spend_usd = as.numeric(spend_usd)
  )

# Validate data ranges
if (any(spend$spend_usd < 0, na.rm = TRUE)) {
  warning("Negative spend values detected in data")
}

if (any(spend$week_index < MIN_WEEK_INDEX | spend$week_index > MAX_WEEK_INDEX, na.rm = TRUE)) {
  warning(sprintf("Week index values outside valid range (%d-%d)", MIN_WEEK_INDEX, MAX_WEEK_INDEX))
}

# Dynamic year detection - future-proof for year rollover
current_year <- max(spend$year, na.rm = TRUE)
previous_year <- current_year - 1

# Verify we have both years in the data
available_years <- unique(spend$year)
if (!all(c(current_year, previous_year) %in% available_years)) {
  warning(sprintf("Expected years %d and %d, but found: %s",
                  previous_year, current_year,
                  paste(sort(available_years), collapse = ", ")))
}

sectors <- spend |> distinct(sector_reported) |> arrange(sector_reported) |> pull()
agg_choices <- spend |> distinct(aggregate_reported) |> arrange(aggregate_reported) |> pull()

# Log successful data load
log_info("DATA_LOAD", "Merchant spend data loaded successfully",
         rows = nrow(spend),
         sectors = length(sectors),
         merchants = length(agg_choices),
         years = paste(sort(unique(spend$year)), collapse = ","))

# Theme - Catppuccin Mocha -----------------------------------------------

# Catppuccin Mocha color palette
mocha <- list(
  base = "#1e1e2e",
  mantle = "#181825",
  crust = "#11111b",
  surface0 = "#313244",
  surface1 = "#45475a",
  surface2 = "#585b70",
  overlay0 = "#6c7086",
  overlay1 = "#7f849c",
  overlay2 = "#9399b2",
  subtext0 = "#a6adc8",
  subtext1 = "#bac2de",
  text = "#cdd6f4",
  lavender = "#b4befe",
  blue = "#89b4fa",
  sapphire = "#74c7ec",
  sky = "#89dceb",
  teal = "#94e2d5",
  green = "#a6e3a1",
  yellow = "#f9e2af",
  peach = "#fab387",
  maroon = "#eba0ac",
  red = "#f38ba8",
  mauve = "#cba6f7",
  pink = "#f5c2e7",
  flamingo = "#f2cdcd",
  rosewater = "#f5e0dc"
)

theme_main <- bs_theme(
  version = 5,
  bg = mocha$base,
  fg = mocha$text,
  primary = mocha$blue,
  secondary = mocha$surface1,
  success = mocha$green,
  info = mocha$sky,
  warning = mocha$yellow,
  danger = mocha$red,
  base_font = font_google("Barlow"),
  heading_font = font_google("Montserrat"),
  "body-bg" = mocha$base,
  "body-color" = mocha$text,
  "card-bg" = mocha$surface0,
  "card-border-color" = mocha$surface1
)

# UI Constants ----------------------------------------------------------------

# Card dimensions
KPI_CARD_HEIGHT <- "160px"

# Chart colors (semantic names for Catppuccin Mocha palette usage)
CHART_BG_COLOR <- mocha$surface0          # "#313244"
CHART_TEXT_COLOR <- mocha$text            # "#cdd6f4"
CHART_AXIS_LABEL_COLOR <- mocha$subtext1  # "#bac2de"
CHART_GRID_COLOR <- mocha$surface1        # "#45475a"
CHART_ZERO_LINE_COLOR <- mocha$overlay0   # "#6c7086"
CHART_PRIMARY_COLOR <- mocha$blue         # "#89b4fa"
CHART_SECONDARY_COLOR <- mocha$teal       # "#94e2d5"
CHART_BASELINE_COLOR <- mocha$overlay0    # "#6c7086"
CHART_TOOLTIP_BG <- mocha$surface1        # "#45475a"
CHART_TOOLTIP_BORDER <- mocha$surface2    # "#585b70"

# Table colors
TABLE_POSITIVE_COLOR <- mocha$green       # "#a6e3a1"
TABLE_NEGATIVE_COLOR <- mocha$red         # "#f38ba8"

# Logging --------------------------------------------------------------------

# Enable logging via environment variable or option
LOG_ENABLED <- isTRUE(as.logical(Sys.getenv("SHINY_LOG", "FALSE"))) ||
               isTRUE(getOption("app.logging", FALSE))

# Log application events
log_event <- function(level = "INFO", action, details = "", ...) {
  if (LOG_ENABLED) {
    timestamp <- format(Sys.time(), "%Y-%m-%d %H:%M:%S")
    extra_info <- list(...)

    msg <- sprintf("[%s] [%s] %s", timestamp, level, action)
    if (nzchar(details)) {
      msg <- sprintf("%s: %s", msg, details)
    }
    if (length(extra_info) > 0) {
      extra_str <- paste(names(extra_info), extra_info, sep = "=", collapse = ", ")
      msg <- sprintf("%s (%s)", msg, extra_str)
    }

    cat(msg, "\n", file = stderr())
  }
  invisible(NULL)
}

# Convenience wrappers
log_info <- function(action, details = "", ...) {
  log_event("INFO", action, details, ...)
}

log_warning <- function(action, details = "", ...) {
  log_event("WARN", action, details, ...)
}

log_error <- function(action, details = "", ...) {
  log_event("ERROR", action, details, ...)
}

# Helper functions ------------------------------------------------------------

# Format dollar values in millions
dollar_millions <- function(x) {
  paste0("$", round(x / 1e6, 1), "M")
}

# Calculate year-over-year growth rate
calculate_yoy <- function(current, previous) {
  if_else(!is.na(current) & !is.na(previous) & previous > 0,
          (current - previous) / previous,
          NA_real_)
}

# Create base YoY chart configuration
create_yoy_chart <- function(title, week_indices) {
  highchart() %>%
    hc_chart(type = "line", backgroundColor = CHART_BG_COLOR) %>%
    hc_title(text = title, style = list(color = CHART_TEXT_COLOR)) %>%
    hc_xAxis(
      categories = week_indices,
      title = list(text = ""),
      labels = list(style = list(color = CHART_AXIS_LABEL_COLOR)),
      gridLineColor = CHART_GRID_COLOR
    ) %>%
    hc_yAxis(
      labels = list(format = "{value}%", style = list(color = CHART_AXIS_LABEL_COLOR)),
      title = list(text = ""),
      gridLineColor = CHART_GRID_COLOR,
      plotLines = list(list(
        value = 0,
        color = CHART_ZERO_LINE_COLOR,
        width = 1,
        dashStyle = "Dash"
      ))
    ) %>%
    hc_legend(
      align = "left",
      verticalAlign = "top",
      itemStyle = list(color = CHART_TEXT_COLOR)
    ) %>%
    hc_tooltip(
      backgroundColor = CHART_TOOLTIP_BG,
      style = list(color = CHART_TEXT_COLOR),
      borderColor = CHART_TOOLTIP_BORDER
    )
}
