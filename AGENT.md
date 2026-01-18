# R/Shiny Development Agent Skills

**Purpose**: This document captures essential skills, methodologies, and best practices for developing high-quality R code, data visualizations, and Shiny applications, derived from real-world debugging and development experience.

---

## Table of Contents

1. [Core R Programming Skills](#core-r-programming-skills)
2. [Shiny Development Best Practices](#shiny-development-best-practices)
3. [Htmlwidgets Debugging Methodology](#htmlwidgets-debugging-methodology)
4. [Data Visualization Principles](#data-visualization-principles)
5. [Reactive Programming Patterns](#reactive-programming-patterns)
6. [Common Pitfalls and Solutions](#common-pitfalls-and-solutions)
7. [Testing Strategies](#testing-strategies)
8. [Code Quality Guidelines](#code-quality-guidelines)
9. [Debugging Workflow](#debugging-workflow)
10. [Professional Development Roadmap](#professional-development-roadmap)

---

## Core R Programming Skills

### 1. NA/NULL Handling

**Problem**: NA values propagate through calculations and break visualization functions.

**Best Practices**:

```r
# ✅ GOOD: Proactive NA handling
df |>
  mutate(
    yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_),
    contribution_pp = coalesce(contribution_pp, 0)  # Replace NA with 0
  )

# ✅ GOOD: Safe division
safe_divide <- function(numerator, denominator, default = NA_real_) {
  if_else(denominator > 0, numerator / denominator, default)
}

# ❌ BAD: Unhandled NA
styleColorBar(df$contribution_pp, 'lightblue')  # Breaks if any NA values

# ✅ GOOD: Handle before passing to viz functions
styleColorBar(coalesce(df$contribution_pp, 0), 'lightblue')
```

**Key Lessons**:
- Always use `NA_real_`, `NA_integer_`, `NA_character_` for type-safe NA
- Use `coalesce()` for NA replacement
- Use `if_else()` instead of `ifelse()` for type safety
- Validate data before passing to visualization functions
- Consider edge cases: division by zero, empty datasets, missing columns

### 2. Pipe Operators

**Context**: Different packages prefer different pipes.

**Guidelines**:

```r
# ✅ Use |> (native pipe) for dplyr/tidyverse
df |>
  filter(sector == "Retail") |>
  group_by(merchant) |>
  summarise(total = sum(spend))

# ✅ Use %>% (magrittr pipe) for highcharter
highchart() %>%
  hc_chart(type = "line") %>%
  hc_add_series(data = df$value)

# ✅ Use %>% for DT (safer serialization)
datatable(df) %>%
  formatStyle('column', color = 'red')
```

**Why**:
- Htmlwidgets (highcharter, DT) were built with `%>%` and may have serialization issues with `|>`
- Native pipe `|>` is faster for pure R operations
- Consistency within each chain matters more than across the app

### 3. Type Safety

**Best Practices**:

```r
# ✅ GOOD: Explicit type checking
sector_spend <- reactive({
  req(input$sector)  # Ensure input exists
  validate(need(input$sector %in% sectors, "Invalid sector"))

  df <- filtered_spend() |>
    filter(sector_reported == input$sector)

  validate(need(nrow(df) > 0, "No data for this sector"))
  df
})

# ✅ GOOD: Type-safe data transformations
df |>
  mutate(
    year = as.integer(year),
    week_start = as_date(week_start),
    spend_usd = as.numeric(spend_usd)
  )

# ❌ BAD: Assuming types
max(df$week_index)  # What if df is empty? Returns -Inf

# ✅ GOOD: Defensive programming
if (nrow(df) > 0) {
  wk <- max(df$week_index)
} else {
  wk <- NA_integer_
}
```

### 4. Functional Programming Patterns

**Best Practices**:

```r
# ✅ GOOD: Pure functions for reusable logic
calculate_yoy <- function(current, previous) {
  if_else(previous > 0, (current - previous) / previous, NA_real_)
}

# ✅ GOOD: Use purrr for iteration
cards <- list(
  list(title = "Spend", value = dollar(kpi$spend_2024)),
  list(title = "YoY", value = percent(kpi$yoy))
)

fluidRow(
  purrr::map(cards, function(card) {
    column(width = 6, bslib::card(bslib::card_body(card$title, card$value)))
  })
)

# ✅ GOOD: Compose small functions
process_sector_data <- function(df, sector, week) {
  df |>
    filter_sector(sector) |>
    filter_week(week) |>
    calculate_metrics() |>
    format_for_display()
}
```

---

## Shiny Development Best Practices

### 1. Project Structure

**Recommended Layout**:

```
merchants-dashboard/
├── app.R                 # Entry point
├── R/
│   ├── global.R          # Data loading, shared setup
│   ├── ui.R              # UI definition
│   ├── server.R          # Server logic
│   ├── utils.R           # Helper functions
│   └── modules/          # Shiny modules for complex features
│       ├── sector_overview.R
│       └── merchant_detail.R
├── data/                 # Data files
├── www/                  # Static assets (CSS, JS, images)
├── tests/                # Unit and integration tests
└── docs/                 # Documentation
```

**Why**:
- Separation of concerns
- Easier testing and maintenance
- Better collaboration
- Clear file responsibilities

### 2. Reactive Programming Patterns

**Best Practices**:

```r
# ✅ GOOD: Layer reactive dependencies clearly
server <- function(input, output, session) {
  # Level 1: Input-driven reactives
  sector_selected <- reactive({
    req(input$sector)
    input$sector
  })

  # Level 2: Filtered data
  sector_spend <- reactive({
    filtered_spend() |>
      filter(sector_reported == sector_selected())
  })

  # Level 3: Aggregated metrics
  sector_kpi <- reactive({
    calculate_kpi(sector_spend())
  })

  # Level 4: Outputs
  output$sector_plot <- renderHighchart({
    plot_sector_yoy(sector_kpi())
  })
}

# ✅ GOOD: Use reactiveValues for state management
rv <- reactiveValues(
  excluded_aggs = character(),
  excluded_locations = character()
)

# ✅ GOOD: Use observeEvent for side effects
observeEvent(input$reset_filters, {
  updateSelectInput(session, "sector", selected = sectors[[1]])
  rv$excluded_aggs <- character(0)
})

# ❌ BAD: Reactive expressions with side effects
sector_data <- reactive({
  rv$excluded_aggs <- character(0)  # Side effect in reactive!
  filter(spend, sector == input$sector)
})
```

**Key Principles**:
- Reactives are for **reading/computing** (pure functions)
- `observeEvent`/`observe` are for **side effects** (updating state, UI)
- Use `req()` to establish dependencies and prevent premature execution
- Use `validate(need(...))` for user-facing validation messages

### 3. Performance Optimization

**Best Practices**:

```r
# ✅ GOOD: Cache expensive computations
sector_yoy_baseline <- reactive({
  # Only recalculates when spend data changes
  spend |>
    filter(sector_reported == input$sector) |>
    calculate_yoy()
})

# ✅ GOOD: Debounce rapid inputs
library(shinyjs)
observeEvent(input$search_text, {
  delay(500, {
    # Only search after 500ms of no typing
    update_search_results(input$search_text)
  })
}, ignoreInit = TRUE)

# ✅ GOOD: Use DT server-side processing for large tables
output$large_table <- renderDT({
  datatable(
    big_df,
    options = list(
      serverSide = TRUE,  # Process on server
      processing = TRUE
    )
  )
})

# ✅ GOOD: Limit reactive invalidation
sector_spend <- reactive({
  # Only depends on sector input, not all filters
  req(input$sector)
  spend |> filter(sector_reported == input$sector)
}) |> bindCache(input$sector)  # Cache based on sector
```

### 4. User Experience

**Best Practices**:

```r
# ✅ GOOD: Loading states
output$sector_plot <- renderHighchart({
  # Show spinner while calculating
  df <- sector_yoy()
  validate(need(nrow(df) > 0, "No data available after applying filters."))

  create_plot(df)
})

# ✅ GOOD: Informative validation messages
validate(
  need(nrow(df) > 0, "No data available for the selected sector and filters. Try adjusting your filters or selecting a different sector."),
  need(length(unique(df$merchant)) >= 3, "At least 3 merchants required for comparison. Current filters returned only 2 merchants.")
)

# ✅ GOOD: Help text and guidance
p(class = "text-muted small",
  "Click rows to exclude/include merchants. Metrics update immediately to show impact.")

# ✅ GOOD: Confirm destructive actions
observeEvent(input$delete_all, {
  showModal(modalDialog(
    title = "Confirm Deletion",
    "Are you sure you want to delete all exclusions? This cannot be undone.",
    footer = tagList(
      actionButton("confirm_delete", "Delete", class = "btn-danger"),
      modalButton("Cancel")
    )
  ))
})
```

---

## Htmlwidgets Debugging Methodology

### The Core Problem

**Symptom**: Server logs show successful execution, but widgets don't render in browser.

**Root Cause**: Htmlwidgets involve **two-stage rendering**:
1. **Server-side** (R): Create widget object, serialize to JSON
2. **Client-side** (JavaScript): Receive JSON, initialize widget in browser

**When server succeeds but client fails**, the issue is in **serialization** or **client-side initialization**.

### Debugging Process

**Step 1: Confirm Server-Side Success**

```r
output$my_plot <- renderHighchart({
  cat("DEBUG: Render called\n")
  df <- my_data()
  cat("DEBUG: Data has", nrow(df), "rows\n")

  hc <- highchart() %>% hc_add_series(data = df$value)
  cat("DEBUG: Highchart created\n")

  hc
})
```

**Step 2: Check Browser Console**

Open Developer Tools → Console tab. Look for:
- JavaScript errors
- Failed network requests
- Widget initialization failures

**Step 3: Isolate the Widget**

Create minimal test app:

```r
# minimal_test.R
library(shiny)
library(highcharter)

ui <- fluidPage(
  highchartOutput("test_plot")
)

server <- function(input, output, session) {
  output$test_plot <- renderHighchart({
    highchart() %>%
      hc_add_series(data = c(1, 2, 3))
  })
}

shinyApp(ui, server)
```

**If this works**, the issue is in your complex widget configuration.

**Step 4: Binary Search for Culprit**

```r
# Start with absolute minimum
output$plot <- renderHighchart({
  highchart() %>% hc_add_series(data = df$value)
})

# ✅ Works? Add one feature
output$plot <- renderHighchart({
  highchart() %>%
    hc_chart(type = "line") %>%  # Added
    hc_add_series(data = df$value)
})

# ✅ Still works? Add another
output$plot <- renderHighchart({
  highchart() %>%
    hc_chart(type = "line") %>%
    hc_title(text = "My Title") %>%  # Added
    hc_add_series(data = df$value)
})

# ❌ Broken? The last addition is the culprit
```

**Step 5: Test Each Addition**

After adding each feature:
1. Restart Shiny app
2. Reload browser
3. Check if widget appears
4. If broken, immediately revert

### Common Serialization Breakers

**1. Complex Parameters**

```r
# ❌ BAD: zIndex can break serialization
hc_add_series(data = df$value, zIndex = 2)

# ✅ GOOD: Omit or use simple values
hc_add_series(data = df$value)
```

**2. NA Values in Visual Functions**

```r
# ❌ BAD: styleColorBar with NA
formatStyle('contribution', background = styleColorBar(df$contribution, 'blue'))

# ✅ GOOD: Handle NA first
formatStyle('contribution', background = styleColorBar(coalesce(df$contribution, 0), 'blue'))
```

**3. Too Many Chained Format Calls**

```r
# ❌ BAD: 5+ formatStyle calls
datatable(df) %>%
  formatStyle('col1', ...) %>%
  formatStyle('col2', ...) %>%
  formatStyle('col3', ...) %>%
  formatStyle('col4', ...) %>%
  formatStyle('col5', ...) %>%
  formatStyle(columns = 0, ...)  # May break

# ✅ GOOD: Limit to 2-3 essential calls
datatable(df) %>%
  formatStyle('col1', color = styleInterval(0, c('red', 'green'))) %>%
  formatStyle('col2', backgroundColor = styleEqual(1:3, rep('#fffbea', 3)))
```

**4. Complex Conditional Logic**

```r
# ❌ BAD: Complex nested conditionals in widget
renderHighchart({
  hc <- highchart()
  if (condition1) {
    if (condition2) {
      hc <- hc %>% hc_add_series(...)
    } else {
      hc <- hc %>% hc_add_series(...) %>% hc_tooltip(...)
    }
  }
  hc
})

# ✅ GOOD: Prepare data first, simple widget
renderHighchart({
  series_data <- if (condition1 && condition2) data1 else data2

  highchart() %>%
    hc_add_series(data = series_data)
})
```

**5. Using escape = FALSE**

```r
# ❌ BAD: Can break with complex HTML
datatable(df, escape = FALSE)

# ✅ GOOD: Avoid unless absolutely necessary
datatable(df)  # Let DT handle escaping
```

### The Golden Rule

**When widgets won't render:**
1. Strip to absolute minimum
2. Confirm it works
3. Add features **ONE AT A TIME**
4. Test after **EACH** addition
5. Stop when you have essential features working

---

## Data Visualization Principles

### 1. Year-over-Year Analysis

**Best Practices**:

```r
# ✅ GOOD: Clear YoY visualization
highchart() %>%
  hc_chart(type = "line") %>%
  hc_title(text = "Spend Year-over-Year Comparison") %>%
  hc_xAxis(categories = df$week_index, title = list(text = "Week")) %>%
  hc_yAxis(
    labels = list(format = "{value}%"),
    title = list(text = "YoY Growth"),
    plotLines = list(list(  # Add zero line
      value = 0,
      color = '#999',
      width = 1,
      dashStyle = 'Dash'
    ))
  ) %>%
  hc_add_series(
    name = "YoY %",
    data = round(df$yoy * 100, 1),
    color = "#2C3E50"
  ) %>%
  hc_tooltip(
    pointFormat = "YoY: <b>{point.y}%</b>",
    valueSuffix = "%"
  )
```

**Key Elements**:
- Zero line for reference
- Percentage formatting
- Clear axis labels
- Informative tooltips

### 2. Comparison and Baseline

**Best Practices**:

```r
# ✅ GOOD: Show baseline for context
highchart() %>%
  hc_add_series(
    name = "Baseline (no exclusions)",
    data = baseline_data,
    color = "#c5c6c8",
    dashStyle = "Dash",
    lineWidth = 2
  ) %>%
  hc_add_series(
    name = "Current (with exclusions)",
    data = current_data,
    color = "#2C3E50",
    lineWidth = 3
  )
```

**Important**: Test baseline comparison separately—it was a known serialization issue in this project.

### 3. Table Design

**Best Practices**:

```r
# ✅ GOOD: Format for readability
df_display <- df |>
  transmute(
    `#` = rank_contribution,                                    # Rank
    Merchant = aggregate_reported,                              # Name
    `2024 Spend` = dollar(spend_2024),                         # Currency
    `YoY %` = percent(yoy, accuracy = 0.1),                    # Percentage
    `Δ vs 2023` = dollar(change_usd),                          # Change
    `Contribution (pp)` = sprintf("%+.1fpp", contribution_pp * 100)  # Basis points
  )

datatable(
  df_display,
  options = list(
    dom = "t",              # Just table, no search/pagination controls
    pageLength = 12,        # Show 12 rows
    ordering = FALSE        # Preserve your sorting
  ),
  rownames = FALSE
) |>
  formatStyle(
    'YoY %',
    color = styleInterval(0, c('#d9534f', '#5cb85c'))  # Red/green by sign
  ) |>
  formatStyle(
    '#',
    backgroundColor = styleEqual(1:3, rep('#fffbea', 3))  # Highlight top 3
  )
```

**Formatting Guidelines**:
- Use `dollar()` for currency
- Use `percent()` for percentages
- Use `sprintf("%+.1fpp", x * 100)` for basis points with sign
- Color-code positive/negative values
- Highlight important rows (top 3, outliers)
- Limit formatStyle calls to 2-3
- Use tabular-nums font for number alignment

### 4. Interactive Elements

**Best Practices**:

```r
# ✅ GOOD: Click-to-exclude with visual feedback
datatable(
  df,
  selection = list(mode = "multiple", selected = selected_rows, target = "row")
) |>
  formatStyle(
    columns = 0,  # Row-level formatting
    target = "row",
    cursor = "pointer"
  )

# CSS for hover states
tags$style(HTML("
  table.dataTable tbody tr {
    cursor: pointer;
    transition: background-color 0.2s ease;
  }
  table.dataTable tbody tr:hover {
    background-color: #f5f7fa !important;
  }
  table.dataTable tbody tr.row-excluded {
    background-color: #fce8e6 !important;
  }
"))
```

### 5. Color Choices

**Best Practices**:

```r
# ✅ GOOD: Accessible, meaningful colors
colors <- list(
  primary = "#2C3E50",      # Dark blue-gray (main data)
  baseline = "#c5c6c8",     # Light gray (reference)
  positive = "#5cb85c",     # Green (growth)
  negative = "#d9534f",     # Red (decline)
  highlight = "#fffbea",    # Yellow (top performers)
  excluded = "#fce8e6"      # Light red (excluded items)
)

# Consider colorblind-friendly palettes
library(viridis)
scale_color_viridis_d()
```

**Guidelines**:
- Use color to encode meaning (red = negative, green = positive)
- Ensure sufficient contrast
- Don't rely solely on color (use dashes, shapes, labels too)
- Test with colorblind simulation tools

---

## Reactive Programming Patterns

### 1. Reactive Dependency Chain

**Best Practice**: Layer reactives by dependency level.

```r
server <- function(input, output, session) {
  # LEVEL 1: Raw inputs
  sector_input <- reactive({ req(input$sector); input$sector })

  # LEVEL 2: Input-driven filters
  spend_flagged <- reactive({
    df <- spend
    if (isTRUE(input$exclude_flagged)) {
      df <- df |> filter(is.na(issue_notes))
    }
    df
  })

  # LEVEL 3: Apply user exclusions
  filtered_spend <- reactive({
    df <- spend_flagged()
    if (length(rv$excluded_aggs)) {
      df <- df |> filter(!aggregate_reported %in% rv$excluded_aggs)
    }
    df
  })

  # LEVEL 4: Sector-specific data
  sector_spend <- reactive({
    filtered_spend() |>
      filter(sector_reported == sector_input())
  })

  # LEVEL 5: Aggregated metrics
  sector_kpi <- reactive({
    df <- sector_spend()
    validate(need(nrow(df) > 0, "No data"))
    calculate_kpi(df)
  })

  # LEVEL 6: Outputs
  output$kpi_display <- renderUI({ format_kpi(sector_kpi()) })
}
```

**Why This Works**:
- Clear dependency flow
- Easier debugging (check each level)
- Efficient reactivity (only recalculates what changed)
- Reusable components

### 2. State Management

**Best Practice**: Use `reactiveValues` for mutable state.

```r
# ✅ GOOD: Centralized state
rv <- reactiveValues(
  excluded_aggs = character(),
  excluded_locations = character(),
  last_update = Sys.time()
)

# Update state in observeEvent
observeEvent(input$agg_selector_rows_selected, {
  df <- agg_selector_data()
  rv$excluded_aggs <- df$aggregate_reported[input$agg_selector_rows_selected]
  rv$last_update <- Sys.time()
})

# ❌ BAD: Scattered state in multiple reactives
excluded_aggs <- reactiveVal(character())  # State 1
excluded_locs <- reactiveVal(character())  # State 2
# Hard to see all state at once
```

### 3. Observers and Side Effects

**Best Practice**: Use `observeEvent` for clear, targeted side effects.

```r
# ✅ GOOD: Clear trigger and action
observeEvent(input$reset_filters, {
  updateSelectInput(session, "sector", selected = sectors[[1]])
  updateCheckboxInput(session, "exclude_flagged", value = FALSE)
  rv$excluded_aggs <- character(0)
  rv$excluded_locations <- character(0)
})

# ✅ GOOD: Multiple triggers with ignoreNULL
observeEvent(list(input$sector, rv$excluded_aggs), {
  # Recalculate choices when sector or exclusions change
  choices <- get_valid_choices(input$sector, rv$excluded_aggs)
  updateSelectInput(session, "focus_agg", choices = choices)
}, ignoreNULL = FALSE)

# ❌ BAD: Generic observe with unclear dependencies
observe({
  # What triggers this? Hard to tell
  if (some_condition) {
    do_something()
  }
})
```

### 4. Conditional Reactivity

**Best Practice**: Use `req()` and `validate()` appropriately.

```r
# ✅ GOOD: req() for required inputs
sector_spend <- reactive({
  req(input$sector)  # Silently prevent execution until available
  spend |> filter(sector_reported == input$sector)
})

# ✅ GOOD: validate() for user-facing messages
output$plot <- renderHighchart({
  df <- sector_spend()
  validate(
    need(nrow(df) > 0, "No data available for the selected sector."),
    need(length(unique(df$merchant)) >= 2, "Need at least 2 merchants for comparison.")
  )
  create_plot(df)
})

# ❌ BAD: Mixing concerns
sector_spend <- reactive({
  if (is.null(input$sector)) {
    validate(need(FALSE, "Please select a sector"))  # User message in data reactive
  }
  spend |> filter(sector_reported == input$sector)
})
```

**Rules**:
- `req()`: Silent prerequisite checks (stops reactive chain)
- `validate(need(...))`: User-facing validation messages
- Use `req()` in data reactives
- Use `validate()` in render functions

---

## Common Pitfalls and Solutions

### Pitfall 1: Overcomplicating Widget Rendering

**Problem**: Too many features/parameters break htmlwidget serialization.

**Solution**: Start minimal, add incrementally.

```r
# ❌ BAD: Kitchen sink approach
output$plot <- renderHighchart({
  hc <- highchart() %>%
    hc_chart(type = "line", zoomType = "x") %>%
    hc_title(text = title, style = list(fontFamily = "Custom Font")) %>%
    hc_legend(enabled = TRUE, layout = "vertical") %>%
    hc_plotOptions(series = list(
      marker = list(enabled = TRUE),
      states = list(hover = list(enabled = TRUE))
    ))

  if (show_baseline) {
    hc <- hc %>% hc_add_series(..., zIndex = 1)
  }

  hc %>%
    hc_add_series(..., zIndex = 2) %>%
    hc_tooltip(shared = TRUE, crosshairs = TRUE, ...)
})

# ✅ GOOD: Minimal, essential features
output$plot <- renderHighchart({
  highchart() %>%
    hc_chart(type = "line") %>%
    hc_title(text = title) %>%
    hc_add_series(data = df$value, name = "YoY")
})
```

### Pitfall 2: Not Testing After Each Change

**Problem**: Adding multiple features, then discovering something broke.

**Solution**: Test after EVERY change.

```r
# Workflow:
# 1. Add ONE feature
# 2. Restart app (Ctrl+C, then re-run)
# 3. Reload browser
# 4. Verify widget appears
# 5. If works → commit/move to next feature
# 6. If broken → immediately revert, try different approach
```

### Pitfall 3: Ignoring NA Values

**Problem**: NAs propagate through calculations and break visualizations.

**Solution**: Handle NA at every step.

```r
# ✅ GOOD: NA handling throughout pipeline
df |>
  mutate(
    yoy = safe_divide(`2024`, `2023`),  # Returns NA_real_ for invalid
    yoy_clean = coalesce(yoy, 0),       # Replace NA for display
    contribution = coalesce(contribution, 0)  # Safe for styleColorBar
  )

safe_divide <- function(num, denom, default = NA_real_) {
  if_else(!is.na(num) & !is.na(denom) & denom > 0, num / denom, default)
}
```

### Pitfall 4: Reactive Loops

**Problem**: Reactive creates infinite loop.

```r
# ❌ BAD: Infinite loop
observeEvent(rv$value, {
  rv$value <- rv$value + 1  # Triggers itself!
})

# ✅ GOOD: Break the loop
observeEvent(input$increment, {  # Only triggers on button click
  rv$value <- rv$value + 1
})
```

### Pitfall 5: Not Validating User State Changes

**Problem**: User changes sector, location exclusions become invalid.

**Solution**: Clean up dependent state on parent state change.

```r
# ✅ GOOD: Clear dependent state
observeEvent(input$sector, {
  # Keep only exclusions relevant to new sector
  sector_aggs <- spend |>
    filter(sector_reported == input$sector) |>
    pull(aggregate_reported) |>
    unique()

  rv$excluded_aggs <- intersect(rv$excluded_aggs, sector_aggs)
  rv$excluded_locations <- character(0)  # Clear location exclusions
})
```

### Pitfall 6: Forgetting to Update UI Inputs

**Problem**: Internal state changes but UI input doesn't reflect it.

**Solution**: Use `updateSelectInput()`, `updateCheckboxInput()`, etc.

```r
# ✅ GOOD: Sync UI with state
observeEvent(input$reset_filters, {
  # Update state
  rv$excluded_aggs <- character(0)

  # Update UI to match
  updateSelectInput(session, "sector", selected = sectors[[1]])
  updateCheckboxInput(session, "exclude_flagged", value = FALSE)
})
```

---

## Testing Strategies

### 1. Minimal Test Apps

**Purpose**: Isolate components to test in controlled environment.

**Example**:

```r
# test_widget.R - Test if highcharter works at all
library(shiny)
library(highcharter)

ui <- fluidPage(
  highchartOutput("test_plot")
)

server <- function(input, output, session) {
  output$test_plot <- renderHighchart({
    highchart() %>% hc_add_series(data = c(1, 2, 3, 4, 5))
  })
}

shinyApp(ui, server, options = list(port = 4447))
```

**When to Use**:
- Widget won't render in main app
- Suspect package/dependency issue
- Testing new widget configuration

### 2. Test with Actual Data

**Purpose**: Use real data to catch edge cases.

```r
# test_with_real_data.R
library(shiny)
library(tidyverse)

# Load actual data
spend <- read_csv('data/merchant_spend.csv')

ui <- fluidPage(
  selectInput("sector", "Sector", choices = unique(spend$sector_reported)),
  plotOutput("test_plot")
)

server <- function(input, output, session) {
  output$test_plot <- renderPlot({
    spend |>
      filter(sector_reported == input$sector) |>
      ggplot(aes(x = week_index, y = spend_usd)) +
      geom_line()
  })
}

shinyApp(ui, server)
```

**What to Check**:
- NA values in data
- Empty datasets after filtering
- Extreme values
- Data type mismatches

### 3. Gradual Integration

**Purpose**: Add features one at a time to main app.

**Process**:
1. Get minimal version working
2. Add ONE feature
3. Test thoroughly
4. Commit/save working version
5. Repeat

### 4. Unit Tests for Helper Functions

**Purpose**: Test R functions outside Shiny context.

```r
# tests/testthat/test-calculations.R
library(testthat)

test_that("safe_divide handles edge cases", {
  expect_equal(safe_divide(10, 2), 5)
  expect_equal(safe_divide(10, 0), NA_real_)
  expect_equal(safe_divide(NA, 5), NA_real_)
  expect_equal(safe_divide(10, NA), NA_real_)
})

test_that("calculate_yoy works correctly", {
  expect_equal(calculate_yoy(120, 100), 0.2)
  expect_equal(calculate_yoy(80, 100), -0.2)
  expect_equal(calculate_yoy(100, 0), NA_real_)
  expect_equal(calculate_yoy(NA, 100), NA_real_)
})
```

### 5. Browser Testing Checklist

**Before Declaring "Fixed"**:
- [ ] Clear browser cache
- [ ] Hard refresh (Ctrl+Shift+R)
- [ ] Check browser console for errors
- [ ] Test all tabs/panels
- [ ] Test with different input combinations
- [ ] Test edge cases (empty data, single row, etc.)
- [ ] Verify on different screen sizes
- [ ] Check for console warnings

---

## Code Quality Guidelines

### 1. Naming Conventions

```r
# ✅ GOOD: Clear, consistent names
# Reactives: noun phrases
sector_spend <- reactive({ ... })
sector_kpi <- reactive({ ... })

# Observers: verb phrases or event names
observeEvent(input$reset_filters, { ... })

# Functions: verb phrases
calculate_yoy <- function(current, previous) { ... }
format_currency <- function(value) { ... }

# Variables: descriptive nouns
excluded_merchants <- c(...)
current_week <- max(df$week_index)

# ❌ BAD: Unclear names
data1 <- reactive({ ... })
x <- function(a, b) { ... }
temp <- c(...)
```

### 2. Code Organization

```r
# ✅ GOOD: Logical sections with comments
server <- function(input, output, session) {
  # Reactive values ---------------------------------------------------------
  rv <- reactiveValues(
    excluded_aggs = character(),
    excluded_locations = character()
  )

  # Input observers ---------------------------------------------------------
  observeEvent(input$reset_filters, { ... })
  observeEvent(input$sector, { ... })

  # Data reactives ----------------------------------------------------------
  sector_spend <- reactive({ ... })
  sector_kpi <- reactive({ ... })

  # Outputs -----------------------------------------------------------------
  output$sector_plot <- renderHighchart({ ... })
  output$kpi_cards <- renderUI({ ... })
}
```

### 3. Comments

```r
# ✅ GOOD: Explain WHY, not WHAT
# Keep only exclusions relevant to the selected sector; clear locations
# since they're no longer valid for a different sector
observeEvent(input$sector, {
  sector_aggs <- spend |>
    filter(sector_reported == input$sector) |>
    pull(aggregate_reported) |>
    unique()
  rv$excluded_aggs <- intersect(rv$excluded_aggs, sector_aggs)
  rv$excluded_locations <- character(0)
})

# ❌ BAD: State the obvious
# Filter spend by sector
sector_spend <- reactive({
  spend |> filter(sector_reported == input$sector)
})

# ✅ GOOD: Document complex calculations
# YoY contribution in percentage points: how much each merchant
# contributed to the sector's total YoY change
contribution_pp = (spend_2024 - spend_2023) / sector_baseline
```

### 4. Error Messages

```r
# ✅ GOOD: Actionable, user-friendly
validate(
  need(
    nrow(df) > 0,
    "No data available for the selected sector. Try selecting a different sector or adjusting your filters."
  )
)

# ❌ BAD: Technical jargon
validate(need(nrow(df) > 0, "Empty dataframe"))

# ✅ GOOD: Specific about what's wrong
validate(
  need(
    length(unique(df$merchant)) >= 2,
    "At least 2 merchants required for comparison. Current filters returned only 1 merchant."
  )
)
```

### 5. Function Documentation

```r
#' Calculate year-over-year growth rate
#'
#' @param current Numeric value for current period
#' @param previous Numeric value for previous period
#' @param default Value to return if calculation is invalid (default: NA_real_)
#'
#' @return Numeric growth rate (e.g., 0.15 for 15% growth)
#'
#' @examples
#' calculate_yoy(120, 100)  # Returns 0.2 (20% growth)
#' calculate_yoy(80, 100)   # Returns -0.2 (20% decline)
#' calculate_yoy(100, 0)    # Returns NA_real_
calculate_yoy <- function(current, previous, default = NA_real_) {
  if_else(
    !is.na(current) & !is.na(previous) & previous > 0,
    (current - previous) / previous,
    default
  )
}
```

---

## Debugging Workflow

### When Widget Won't Render

**Step-by-step checklist**:

1. **Verify server-side execution**
   ```r
   output$my_widget <- renderHighchart({
     cat("DEBUG: Render started\n")
     df <- my_data()
     cat("DEBUG: Data has", nrow(df), "rows\n")

     widget <- create_widget(df)
     cat("DEBUG: Widget created\n")
     widget
   })
   ```

2. **Check browser console**
   - Open DevTools (F12)
   - Look for JavaScript errors
   - Check Network tab for failed requests

3. **Create minimal test**
   ```r
   # Does the widget work at all?
   output$test <- renderHighchart({
     highchart() %>% hc_add_series(data = c(1, 2, 3))
   })
   ```

4. **If test works, binary search**
   - Start with minimal widget
   - Add features one by one
   - Test after each addition
   - Identify which feature breaks it

5. **Check for common issues**
   - NA values in data
   - zIndex or complex parameters
   - Too many formatStyle calls
   - escape = FALSE
   - Complex conditional logic

6. **Simplify the culprit**
   ```r
   # If zIndex breaks it, remove zIndex
   # If styleColorBar breaks it, remove or fix NA values
   # If too many formatStyle, reduce to 2-3 essential ones
   ```

### When Reactive Won't Update

**Debugging checklist**:

1. **Add print statements**
   ```r
   my_reactive <- reactive({
     cat("my_reactive triggered\n")
     cat("input$sector =", input$sector, "\n")
     result <- compute_something()
     cat("result has", nrow(result), "rows\n")
     result
   })
   ```

2. **Check dependencies**
   - Does it depend on a `req()` that's not satisfied?
   - Is it inside an `isolate()` block?
   - Are all inputs available?

3. **Check for reactive loops**
   - Does the reactive trigger itself?
   - Use `browser()` to step through

4. **Verify observer patterns**
   ```r
   # Should use observeEvent, not reactive
   observeEvent(input$button, {  # ✅
     rv$value <- rv$value + 1
   })

   # Not this:
   reactive({ rv$value <- rv$value + 1 })  # ❌
   ```

### When Data Looks Wrong

**Debugging checklist**:

1. **Inspect at each step**
   ```r
   df <- spend |>
     filter(sector == input$sector) |>
     (\(x) { print(paste("After filter:", nrow(x))); x })() |>
     group_by(merchant) |>
     summarise(total = sum(spend)) |>
     (\(x) { print(paste("After summarise:", nrow(x))); x })()
   ```

2. **Check for NA propagation**
   ```r
   df |>
     summarise(
       n_rows = n(),
       n_na_spend = sum(is.na(spend)),
       n_na_yoy = sum(is.na(yoy))
     )
   ```

3. **Verify data types**
   ```r
   str(df)  # Check structure
   ```

4. **Test with simple data**
   ```r
   # Create test data
   test_df <- tibble(
     sector = c("A", "A", "B"),
     spend = c(100, 200, 150)
   )
   # Run same operations
   ```

---

## Professional Development Roadmap

### Phase 1: Core Functionality (Current State)

**Status**: ✅ Complete

**Achievements**:
- Basic YoY visualization
- Interactive exclusion system
- Sector and merchant drill-down
- Issue flagging

### Phase 2: Enhanced Analytics

**Goals**:
- [ ] Contribution waterfall charts
- [ ] Statistical significance testing
- [ ] Before/after baseline comparison (code exists, needs testing)
- [ ] Sparklines in tables
- [ ] Weekly drill-down

**Estimated Effort**: 2-3 weeks

**Approach**:
1. Add baseline comparison to chart (test thoroughly for serialization)
2. Implement waterfall chart for contribution breakdown
3. Add sparklines to merchant table
4. Create weekly detail view

### Phase 3: User Experience

**Goals**:
- [ ] Better loading states and spinners
- [ ] Undo/redo for exclusions
- [ ] Export to Excel/CSV
- [ ] Help documentation
- [ ] Keyboard shortcuts
- [ ] Responsive design

**Estimated Effort**: 2-3 weeks

**Approach**:
1. Add `shinyjs` for loading states
2. Implement undo stack with reactiveValues
3. Use `writexl` for Excel export
4. Create help modal with examples
5. Use `bslib` for responsive layouts

### Phase 4: Performance & Scale

**Goals**:
- [ ] Server-side DataTables processing
- [ ] Caching expensive calculations
- [ ] Database backend (if data grows)
- [ ] Automated testing suite
- [ ] Deployment configuration

**Estimated Effort**: 3-4 weeks

**Approach**:
1. Profile app to identify bottlenecks
2. Implement `bindCache()` for reactives
3. Use `pool` for database connections
4. Write `testthat` tests for functions
5. Dockerize for deployment

### Phase 5: Advanced Features

**Goals**:
- [ ] Anomaly detection
- [ ] Forecasting
- [ ] Custom alerts/notifications
- [ ] User authentication
- [ ] Multi-user state management

**Estimated Effort**: 4-6 weeks

**Approach**:
1. Integrate anomaly detection algorithms
2. Use `forecast` package for projections
3. Implement email alerts with `blastula`
4. Add `shinymanager` for auth
5. Use database for shared state

---

## Key Takeaways for R/Shiny Agents

### 1. Htmlwidgets Are Fragile

- Always start minimal
- Add features incrementally
- Test after every change
- Complex formatting breaks serialization
- NA values are toxic to visualization functions

### 2. Debugging Is Systematic

- Server logs first (confirm R execution)
- Browser console second (check JavaScript)
- Minimal test third (isolate the component)
- Binary search fourth (find the culprit)

### 3. Reactive Programming Requires Discipline

- Layer reactives by dependency
- Use `req()` for prerequisites
- Use `validate()` for user messages
- Never mix data logic with UI updates
- Clean up dependent state when parent state changes

### 4. User Experience Matters

- Informative error messages
- Loading states for long operations
- Visual feedback for interactions
- Help text and guidance
- Responsive design

### 5. Code Quality Is Essential

- Clear naming conventions
- Logical organization with comments
- Document complex calculations
- Write tests for helper functions
- Keep functions pure when possible

### 6. Start Simple, Build Up

- Get minimal version working first
- Add ONE feature at a time
- Test thoroughly after each addition
- Don't overcomplicate on first pass
- Refactor when patterns emerge

### 7. NA Values Are Everywhere

- Handle NA at every step
- Use type-safe NA values (`NA_real_`, etc.)
- Use `coalesce()` for defaults
- Validate before passing to viz functions
- Test with datasets that have NAs

### 8. Performance Comes Later

- Focus on correctness first
- Profile before optimizing
- Cache expensive reactives
- Use server-side processing for large tables
- Consider debouncing rapid inputs

---

## Resources

### Essential Packages

- **Core Shiny**: `shiny`, `bslib`, `shinyjs`
- **Data Manipulation**: `dplyr`, `tidyr`, `lubridate`
- **Visualization**: `highcharter`, `DT`, `ggplot2`
- **Formatting**: `scales`, `glue`, `htmltools`
- **Testing**: `testthat`, `shinytest2`

### Documentation

- [Shiny Documentation](https://shiny.rstudio.com/)
- [Mastering Shiny](https://mastering-shiny.org/) (book)
- [Highcharter Documentation](https://jkunst.com/highcharter/)
- [DT Documentation](https://rstudio.github.io/DT/)

### Tools

- **RStudio**: IDE with Shiny integration
- **Browser DevTools**: JavaScript debugging
- **reactlog**: Visual reactive dependency graph
- **profvis**: Performance profiling

### Best Practices References

- [Shiny Production Guide](https://engineering-shiny.org/)
- [R for Data Science](https://r4ds.had.co.nz/)
- [Advanced R](https://adv-r.hadley.nz/)

---

## Conclusion

Developing high-quality R/Shiny applications requires:

1. **Systematic debugging** when things break
2. **Incremental development** to catch issues early
3. **Defensive programming** to handle edge cases
4. **Clear reactive patterns** for maintainability
5. **User-focused design** for usability
6. **Continuous testing** throughout development

The methodologies in this document are derived from real debugging experience and represent battle-tested approaches to common R/Shiny challenges.

**Remember**: When htmlwidgets won't render, strip to minimum, confirm it works, then add features ONE AT A TIME with testing after each. This single principle prevents 90% of widget debugging frustration.
