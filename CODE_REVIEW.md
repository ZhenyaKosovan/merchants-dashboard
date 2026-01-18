# Code Review & Improvement Recommendations

## Executive Summary

The dashboard is functional and provides good interactive capabilities for YoY analysis. However, there are opportunities to improve code organization, performance, maintainability, and robustness.

**Priority Levels**:
- 🔴 **Critical**: Fixes bugs or significant performance issues
- 🟡 **High**: Improves maintainability or user experience significantly
- 🟢 **Medium**: Nice-to-have improvements
- 🔵 **Low**: Minor polish or optional enhancements

---

## Critical Issues 🔴

### 1. Missing Error Handling for Empty Data

**Location**: `server.R` - Multiple reactive expressions

**Problem**:
```r
sector_spend <- reactive({
  req(input$sector)
  filtered_spend() |>
    filter(sector_reported == input$sector)
})
```

What if `filtered_spend()` returns 0 rows? Or what if the sector name has a typo in the data?

**Impact**: App could crash or show confusing empty states.

**Fix**:
```r
sector_spend <- reactive({
  req(input$sector)

  df <- filtered_spend() |>
    filter(sector_reported == input$sector)

  validate(
    need(nrow(df) > 0,
         sprintf("No data available for sector '%s'. This may indicate a data loading issue.",
                 input$sector))
  )

  df
})
```

**Recommendation**: Add validation checks after all major filtering operations.

---

### 2. Hardcoded Year References

**Location**: `server.R` - Lines 70-78, 100-106, and many others

**Problem**:
```r
pivot_wider(names_from = year, values_from = spend_usd) |>
arrange(week_index) |>
mutate(
  yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)
)
```

Hardcoded `2023` and `2024` means the app breaks when data rolls into 2025.

**Impact**: App will fail at year boundaries without code changes.

**Fix**:
```r
# In global.R
current_year <- max(spend$year)
previous_year <- current_year - 1

# In calculations
mutate(
  yoy = if_else(
    .data[[as.character(previous_year)]] > 0,
    (.data[[as.character(current_year)]] - .data[[as.character(previous_year)]]) /
      .data[[as.character(previous_year)]],
    NA_real_
  )
)
```

**Recommendation**: Extract year logic to global.R and use dynamic year references throughout.

---

## High Priority 🟡

### 3. Code Duplication - YoY Calculation

**Location**: `server.R` - Repeated pattern in multiple reactives

**Problem**: YoY calculation logic is duplicated 6+ times:
```r
# In sector_yoy
yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)

# In merchant_yoy
yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)

# In location_selector_data
yoy = if_else(spend_2023 > 0, (spend_2024 - spend_2023) / spend_2023, NA_real_)
```

**Impact**: Bug fixes require changes in multiple places; inconsistency risk.

**Fix**: Create reusable helper function in `global.R`:
```r
# Calculate year-over-year growth rate
calculate_yoy <- function(current, previous) {
  if_else(!is.na(current) & !is.na(previous) & previous > 0,
          (current - previous) / previous,
          NA_real_)
}

# Usage
mutate(yoy = calculate_yoy(`2024`, `2023`))
```

**Recommendation**: Extract all repeated calculations to helper functions.

---

### 4. Reactive Inefficiency - Baseline Calculation

**Location**: `server.R:82-93` and `110-123`

**Problem**: `sector_yoy_baseline()` recalculates from raw data every time, even though it never changes for a given sector.

```r
sector_yoy_baseline <- reactive({
  req(input$sector)
  spend |>  # Starts from raw data
    filter(sector_reported == input$sector) |>
    group_by(year, week_index) |>
    summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
    # ... more computation
})
```

**Impact**: Wasted computation on every exclusion change.

**Fix**: Use `bindCache()` to memoize results:
```r
sector_yoy_baseline <- reactive({
  req(input$sector)
  spend |>
    filter(sector_reported == input$sector) |>
    group_by(year, week_index) |>
    summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend_usd) |>
    arrange(week_index) |>
    mutate(
      yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)
    )
}) |> bindCache(input$sector)
```

**Recommendation**: Cache all reactives that only depend on sector selection, not exclusions.

---

### 5. Missing Data Validation on Load

**Location**: `global.R:13-14`

**Problem**: No validation that required columns exist or data is properly formatted.

```r
spend <- readr::read_csv(file.path("data", "merchant_spend.csv"), show_col_types = FALSE) |>
  mutate(week_start = as_date(week_start))
```

What if the CSV is missing columns? What if dates are invalid?

**Impact**: Cryptic errors later in the app instead of clear startup message.

**Fix**:
```r
spend <- readr::read_csv(file.path("data", "merchant_spend.csv"), show_col_types = FALSE)

# Validate required columns
required_cols <- c("sector_reported", "aggregate_reported", "location_id",
                   "location_name", "year", "week_index", "week_start",
                   "spend_usd", "issue_notes")

missing_cols <- setdiff(required_cols, names(spend))
if (length(missing_cols) > 0) {
  stop(sprintf("Missing required columns in merchant_spend.csv: %s",
               paste(missing_cols, collapse = ", ")))
}

# Validate data types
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

if (any(spend$week_index < 1 | spend$week_index > 53, na.rm = TRUE)) {
  warning("Week index values outside valid range (1-53)")
}
```

**Recommendation**: Add comprehensive data validation on startup.

---

### 6. Inconsistent Reactive Naming

**Location**: `server.R` throughout

**Problem**: Reactives mix different naming conventions:
- `sector_spend()` - noun
- `filtered_spend()` - past participle
- `spend_flagged()` - past participle
- `sector_yoy()` - noun

**Impact**: Harder to understand code flow and purpose.

**Fix**: Standardize to present tense verbs or clear nouns:
```r
# Data reactives (nouns)
spend_flagged → clean_spend or spend_clean
filtered_spend → excluded_spend or spend_filtered
sector_spend → sector_data

# Computed reactives (nouns describing what they are)
sector_yoy → sector_yoy_data
sector_kpi → sector_kpis
```

**Recommendation**: Adopt consistent naming convention documented in style guide.

---

## Medium Priority 🟢

### 7. Magic Numbers Throughout Code

**Location**: Multiple files

**Problem**:
```r
style = "height: 160px;"
pageLength = 15
width = 3
height = "500px"
```

**Impact**: Hard to maintain consistent sizing; unclear why these specific values.

**Fix**: Define constants in `global.R`:
```r
# UI Constants
UI_CONSTANTS <- list(
  kpi_card_height = "160px",
  chart_height_sector = "500px",
  chart_height_merchant = "380px",
  table_page_length_sector = 15,
  table_page_length_merchant = 10,
  table_page_length_issues = 15,
  sidebar_width = 3
)

# Usage
style = sprintf("height: %s;", UI_CONSTANTS$kpi_card_height)
```

**Recommendation**: Extract all magic numbers to named constants.

---

### 8. No Logging for Debugging

**Location**: Entire codebase

**Problem**: No logging mechanism for debugging production issues.

**Impact**: Hard to diagnose user-reported issues.

**Fix**: Add optional logging:
```r
# In global.R
LOG_ENABLED <- Sys.getenv("SHINY_LOG", "FALSE") == "TRUE"

log_info <- function(msg, ...) {
  if (LOG_ENABLED) {
    cat(sprintf("[INFO] %s: %s\n", Sys.time(), sprintf(msg, ...)))
  }
}

# Usage in server.R
observeEvent(input$sector, {
  log_info("Sector changed to: %s", input$sector)
  # ... rest of logic
})
```

**Recommendation**: Add structured logging for key events.

---

### 9. Contribution Calculation Could Be Clearer

**Location**: `server.R:272`

**Problem**:
```r
contribution_pp = if (is.na(sector_baseline)) NA_real_ else (spend_2024 - spend_2023) / sector_baseline
```

Variable name `sector_baseline` is misleading (it's actually 2023 sector total, not a YoY baseline).

**Impact**: Confusing for maintenance.

**Fix**:
```r
# Clearer naming
sector_2023_total <- df |>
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
    delta_usd = spend_2024 - spend_2023,
    yoy = calculate_yoy(spend_2024, spend_2023),
    # Contribution: this merchant's change / sector's 2023 total
    contribution_pp = if (!is.na(sector_2023_total) && sector_2023_total > 0) {
      delta_usd / sector_2023_total
    } else {
      NA_real_
    }
  )
```

**Recommendation**: Use descriptive variable names; add comments explaining business logic.

---

### 10. Chart Configuration Duplication

**Location**: `server.R:234-260` and `501-544`

**Problem**: Chart styling (colors, fonts, tooltips) duplicated between sector and merchant charts.

**Fix**: Extract to helper function in `global.R`:
```r
create_base_chart <- function(title, x_categories, y_format = "{value}%") {
  highchart() %>%
    hc_chart(type = "line", backgroundColor = mocha$surface0) %>%
    hc_title(text = title, style = list(color = mocha$text)) %>%
    hc_xAxis(
      categories = x_categories,
      title = list(text = "Week", style = list(color = mocha$text)),
      labels = list(style = list(color = mocha$subtext1)),
      gridLineColor = mocha$surface1
    ) %>%
    hc_yAxis(
      labels = list(format = y_format, style = list(color = mocha$subtext1)),
      title = list(text = ""),
      gridLineColor = mocha$surface1,
      plotLines = list(list(value = 0, color = mocha$overlay0, width = 1, dashStyle = "Dash"))
    ) %>%
    hc_legend(align = "left", verticalAlign = "top", itemStyle = list(color = mocha$text)) %>%
    hc_tooltip(
      backgroundColor = mocha$surface1,
      style = list(color = mocha$text),
      borderColor = mocha$surface2
    )
}

# Usage
output$sector_yoy_plot <- renderHighchart({
  df <- sector_yoy()
  validate(need(nrow(df) > 0, "No data after filters."))

  hc <- create_base_chart(
    title = paste0("Spend YoY - ", input$sector),
    x_categories = df$week_index
  )

  # Add data series
  hc %>% hc_add_series(...)
})
```

**Recommendation**: DRY up chart configuration.

---

### 11. No Unit Tests

**Location**: Missing `tests/` directory

**Problem**: No automated tests for calculation logic.

**Impact**: Risk of regression bugs when making changes.

**Fix**: Add `testthat` tests:
```r
# tests/testthat/test-calculations.R
library(testthat)

test_that("calculate_yoy handles edge cases", {
  expect_equal(calculate_yoy(120, 100), 0.2)
  expect_equal(calculate_yoy(80, 100), -0.2)
  expect_true(is.na(calculate_yoy(100, 0)))
  expect_true(is.na(calculate_yoy(NA, 100)))
  expect_true(is.na(calculate_yoy(100, NA)))
})

test_that("dollar_millions formats correctly", {
  expect_equal(dollar_millions(1234567), "$1.2M")
  expect_equal(dollar_millions(1500000), "$1.5M")
  expect_equal(dollar_millions(999999), "$1M")
})
```

**Recommendation**: Add tests for all helper functions and key business logic.

---

## Low Priority 🔵

### 12. Missing Accessibility Features

**Location**: UI components throughout

**Problem**: No ARIA labels, keyboard navigation support, or screen reader hints.

**Fix**:
```r
# Add ARIA labels
selectInput("sector", "Sector",
            choices = sectors,
            selected = sectors[[1]],
            ariaLabel = "Select sector for analysis")

# Add keyboard shortcuts
tags$script(HTML("
  $(document).on('keydown', function(e) {
    if (e.key === 'c' && e.ctrlKey) {
      $('#clear_aggs').click();
    }
  });
"))
```

**Recommendation**: Add basic accessibility improvements for keyboard users.

---

### 13. No Export Functionality

**Location**: Missing feature

**Problem**: Users can't export filtered data or charts.

**Fix**: Add download buttons:
```r
# In ui.R
downloadButton("download_data", "Export to CSV", class = "btn-secondary btn-sm")

# In server.R
output$download_data <- downloadHandler(
  filename = function() {
    sprintf("sector_%s_yoy_%s.csv", input$sector, Sys.Date())
  },
  content = function(file) {
    df <- sector_spend() |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop")
    write_csv(df, file)
  }
)
```

**Recommendation**: Add CSV export for filtered data.

---

### 14. Performance Monitoring

**Location**: Missing infrastructure

**Problem**: No visibility into app performance or bottlenecks.

**Fix**: Add basic profiling:
```r
# In global.R
PROFILE_ENABLED <- Sys.getenv("SHINY_PROFILE", "FALSE") == "TRUE"

profile_reactive <- function(name, expr) {
  if (PROFILE_ENABLED) {
    start_time <- Sys.time()
    result <- expr
    elapsed <- as.numeric(Sys.time() - start_time, units = "secs")
    cat(sprintf("[PROFILE] %s: %.3f seconds\n", name, elapsed))
    result
  } else {
    expr
  }
}

# Usage
sector_yoy <- reactive({
  profile_reactive("sector_yoy", {
    sector_spend() |>
      group_by(year, week_index) |>
      # ... calculations
  })
})
```

**Recommendation**: Add optional performance profiling.

---

## Architecture Recommendations

### 15. Consider Shiny Modules

**Current**: All logic in single `server.R` file (720+ lines).

**Recommendation**: Split into modules:

```r
# R/modules/sector_overview_module.R
sectorOverviewUI <- function(id) {
  ns <- NS(id)
  tagList(
    uiOutput(ns("kpis")),
    highchartOutput(ns("yoy_plot")),
    DTOutput(ns("merchants_table"))
  )
}

sectorOverviewServer <- function(id, sector, exclusions) {
  moduleServer(id, function(input, output, session) {
    # Module-specific logic
  })
}

# In main server.R
sectorOverviewServer("sector_overview",
                     sector = reactive(input$sector),
                     exclusions = rv)
```

**Benefits**:
- Better code organization
- Easier testing
- Reusable components
- Clearer dependencies

---

## Summary of Actionable Next Steps

### Immediate (This Week)
1. Fix hardcoded years → dynamic year detection
2. Add data validation on load
3. Extract YoY calculation to helper function
4. Add `bindCache()` to baseline reactives

### Short-term (This Month)
5. Standardize reactive naming
6. Extract magic numbers to constants
7. Add error handling to all key reactives
8. DRY up chart configuration

### Medium-term (This Quarter)
9. Add logging infrastructure
10. Write unit tests for calculations
11. Consider refactoring to modules
12. Add export functionality

### Long-term (Future)
13. Add accessibility features
14. Performance monitoring
15. User documentation/help system

---

## Code Quality Metrics

**Current State**:
- Lines of Code: ~720 (server.R) + ~100 (ui.R) + ~75 (global.R)
- Code Duplication: ~15-20% (YoY calculations, chart configs)
- Test Coverage: 0%
- Documentation: Minimal inline comments
- Error Handling: Basic validation in some places

**Target State**:
- Code Duplication: <5%
- Test Coverage: >70% for business logic
- All reactives have error handling
- Comprehensive inline documentation
- Modular architecture

---

## Conclusion

The dashboard is well-designed for its current purpose but would benefit from:
1. **Robustness**: Better error handling and validation
2. **Maintainability**: DRY principles, consistent naming, helper functions
3. **Performance**: Caching baseline calculations
4. **Future-proofing**: Dynamic year handling, modular architecture

Most critical improvements can be implemented incrementally without major refactoring.
