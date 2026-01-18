# Dashboard UI Improvements - TODO

## Overview
This document outlines recommended improvements to the Merchant Monitoring Dashboard based on data visualization best practices. Improvements are prioritized for the primary use case: QC analysis to identify and exclude problematic merchants/locations and understand their impact on Sector YoY.

**Primary User Workflow**: Data scientists need to:
1. Identify which merchants/locations drive Sector YoY spikes (positive or negative)
2. Exclude problematic entities (potential misclassifications)
3. See immediate impact of exclusions on the Sector YoY metric
4. Communicate findings and justify exclusions

---

## HIGH PRIORITY - Critical for QC Workflow

### 1. Add Contribution Metrics to Tables

**Problem**: Tables show YoY and absolute change, but users must manually calculate which merchants/locations contribute most to sector-level changes. This requires mental math and slows down driver identification.

**Why It Matters**: In QC workflows, the key question is "what's driving this number?" The current table shows individual merchant performance but hides their impact on the sector metric.

#### Detailed Solutions:

**Approach A: Percentage Point Contribution (Recommended)**

Calculate each merchant's contribution to the overall sector YoY in percentage points.

**Formula**:
```r
# For each merchant M:
contribution_pp = (M_spend_2024 - M_spend_2023) / sector_spend_2023 * 100

# This tells you how many percentage points each merchant adds to sector YoY
# Example: If sector YoY is 15%, and merchant A contributes 8pp,
# they account for more than half the growth
```

**Implementation** (in `server.R:agg_selector_data`):
```r
agg_selector_data <- reactive({
  df <- spend_flagged() |>
    filter(sector_reported == input$sector)
  validate(need(nrow(df) > 0, "No data for sector."))

  wk <- max(df$week_index)

  # Calculate sector baseline for denominator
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

      # NEW: Contribution to sector YoY in percentage points
      contribution_pp = (spend_2024 - spend_2023) / sector_baseline,

      # NEW: Share of sector spend
      pct_of_sector = spend_2024 / sum(spend_2024, na.rm = TRUE),

      # NEW: Rank by contribution for easy identification
      rank_contribution = dense_rank(desc(abs(contribution_pp)))
    ) |>
    arrange(desc(abs(contribution_pp)))  # Sort by impact, not just spend
})
```

**Display** (in `renderDT`):
```r
datatable(
  df |>
    transmute(
      aggregate = aggregate_reported,
      spend_2024 = dollar(spend_2024),
      yoy = percent(yoy, accuracy = 0.1),
      change_usd = dollar(change_usd),

      # NEW COLUMNS:
      `Contribution (pp)` = paste0(
        ifelse(contribution_pp >= 0, "+", ""),
        sprintf("%.1f", contribution_pp * 100), "pp"
      ),
      `% of Sector` = percent(pct_of_sector, accuracy = 0.1)
    ),
  # ... rest of config
)
```

**Visual Enhancement**: Add a mini horizontal bar chart in the contribution column using DT::formatStyle():
```r
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  dt <- datatable(df_display, ...) |>
    formatStyle(
      'Contribution (pp)',
      background = styleColorBar(
        range = c(min(df$contribution_pp), max(df$contribution_pp)),
        color = 'lightblue'
      ),
      backgroundSize = '95% 80%',
      backgroundRepeat = 'no-repeat',
      backgroundPosition = 'center'
    )

  dt
})
```

**Approach B: Waterfall Data Column**

Add a column showing how removing this merchant would affect sector YoY.

```r
# In data prep:
mutate(
  sector_yoy_without = calculate_sector_yoy_excluding(aggregate_reported),
  impact_if_excluded = sector_yoy_current - sector_yoy_without
)
```

Display: "Excluding this would change sector YoY by -2.3pp"

**Approach C: Contribution Decomposition**

Break down contribution into size effect vs. performance effect:
- **Size effect**: How much would this merchant contribute if it grew at sector average?
- **Performance effect**: Additional contribution due to growing faster/slower than sector

```r
mutate(
  size_effect = (spend_2023 / sector_spend_2023) * sector_yoy,
  performance_effect = contribution_pp - size_effect
)
```

This helps identify: "Large merchants growing normally" vs. "Small merchants with extreme YoY"

**Trade-offs**:
- **Approach A**: Simplest to understand, directly answers "what drives the number"
- **Approach B**: More expensive to compute (requires recalculation), but shows exclusion impact
- **Approach C**: Most analytical, helps understand why contribution is high

**Recommendation**: Start with Approach A. Add Approach B as a tooltip or on-hover calculation.

---

### 2. Visual Indicators for Outliers in Tables

**Problem**: Large YoY changes or spend values don't stand out visually. Users must scan every number to find anomalies. In a table with 10+ merchants, outliers should be immediately visible.

**Why It Matters**: Human visual system is better at detecting color/shape than comparing numbers. Outliers should "pop out" pre-attentively.

#### Detailed Solutions:

**Approach A: Conditional Text Formatting (Quick Win)**

Use DT's `formatStyle()` to color-code cells based on thresholds.

```r
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  datatable(df_display, ...) |>
    # Red text for negative YoY
    formatStyle(
      'yoy',
      color = styleInterval(
        cuts = c(0),
        values = c('#d9534f', '#5cb85c')  # Red, Green
      ),
      fontWeight = styleInterval(
        cuts = c(-0.10, 0.20),
        values = c('bold', 'normal', 'bold')  # Bold if <-10% or >+20%
      )
    ) |>
    # Highlight top contributors with background color
    formatStyle(
      'Contribution (pp)',
      backgroundColor = styleEqual(
        levels = head(df$aggregate_reported[order(desc(abs(df$contribution_pp)))], 3),
        values = rep('#fff3cd', 3)  # Light yellow for top 3
      )
    )
})
```

**Approach B: Arrow Indicators + Icons**

Add directional arrows and magnitude indicators.

```r
# In data preparation:
df_display <- df |>
  transmute(
    aggregate = aggregate_reported,
    spend_2024 = dollar(spend_2024),

    # Add arrow based on direction and magnitude
    yoy_display = paste0(
      case_when(
        yoy >= 0.20 ~ "▲▲ ",      # Strong positive
        yoy >= 0.05 ~ "▲ ",       # Moderate positive
        yoy >= -0.05 ~ "→ ",      # Flat
        yoy >= -0.20 ~ "▼ ",      # Moderate negative
        TRUE ~ "▼▼ "              # Strong negative
      ),
      percent(yoy, accuracy = 0.1)
    ),

    # Add flag icon for outliers
    flag = if_else(abs(yoy) > 0.15, "🚩", "")
  )
```

**Approach C: Heatmap/Gradient Background**

Use color intensity to show magnitude.

```r
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  datatable(df_display, ...) |>
    formatStyle(
      'yoy',
      background = styleColorBar(
        data = df$yoy,
        color = styleInterval(
          cuts = 0,
          values = c('#ffcccc', '#ccffcc')  # Red gradient, Green gradient
        )
      ),
      backgroundSize = '100% 80%',
      backgroundRepeat = 'no-repeat',
      backgroundPosition = 'center'
    )
})
```

**Approach D: In-line Data Bars**

Add horizontal bars next to numbers showing relative magnitude.

```r
# Custom rendering function:
render_with_bar <- function(value, max_value) {
  bar_width <- abs(value) / max_value * 100
  bar_color <- if_else(value >= 0, "#5cb85c", "#d9534f")

  sprintf(
    '<div style="display:flex; align-items:center;">
      <span style="min-width:60px; text-align:right;">%s</span>
      <div style="background:%s; width:%s%%; height:12px; margin-left:5px;"></div>
    </div>',
    percent(value, accuracy = 0.1),
    bar_color,
    bar_width
  )
}

# Apply in transmute:
yoy_with_bar = sapply(yoy, render_with_bar, max_value = max(abs(df$yoy)))

# Then use escape = FALSE in datatable()
datatable(..., escape = FALSE)
```

**Approach E: Rank Badges**

Show explicit rank for top contributors.

```r
# Add rank column:
mutate(
  rank_badge = case_when(
    rank_contribution == 1 ~ '<span class="badge bg-danger">🥇 #1 Driver</span>',
    rank_contribution == 2 ~ '<span class="badge bg-warning">🥈 #2</span>',
    rank_contribution == 3 ~ '<span class="badge bg-info">🥉 #3</span>',
    TRUE ~ ""
  )
)
```

**Approach F: Threshold-Based Alert Icons**

Define QC thresholds and flag violations.

```r
# Define thresholds:
THRESHOLD_HIGH_YOY <- 0.25      # +25% triggers review
THRESHOLD_LOW_YOY <- -0.15      # -15% triggers review
THRESHOLD_CONTRIBUTION <- 0.05  # 5pp contribution triggers review

mutate(
  alert = case_when(
    yoy > THRESHOLD_HIGH_YOY ~ "⚠️ High growth",
    yoy < THRESHOLD_LOW_YOY ~ "⚠️ Decline",
    abs(contribution_pp) > THRESHOLD_CONTRIBUTION ~ "⚠️ Major driver",
    TRUE ~ ""
  )
)
```

**Combining Approaches (Recommended)**:
```r
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  # Prepare display with arrows and flags
  df_display <- df |>
    transmute(
      `#` = row_number(),
      Merchant = aggregate_reported,
      `2024 Spend` = dollar(spend_2024),
      `YoY` = paste0(
        case_when(yoy >= 0.20 ~ "▲ ", yoy <= -0.10 ~ "▼ ", TRUE ~ ""),
        percent(yoy, accuracy = 0.1)
      ),
      `Δ vs 2023` = dollar(change_usd),
      `Contribution` = sprintf("%+.1fpp", contribution_pp * 100),
      `% of Sector` = percent(pct_of_sector, accuracy = 1)
    )

  datatable(df_display, ...) |>
    # Color code YoY
    formatStyle(
      'YoY',
      color = styleInterval(0, c('#d9534f', '#5cb85c')),
      fontWeight = styleInterval(c(-0.10, 0.20), c('bold', 'normal', 'bold'))
    ) |>
    # Highlight top 3 contributors
    formatStyle(
      '#',
      target = 'row',
      backgroundColor = styleEqual(1:3, rep('#fffbea', 3))
    ) |>
    # Add data bars to contribution
    formatStyle(
      'Contribution',
      background = styleColorBar(df$contribution_pp, 'lightblue'),
      backgroundSize = '95% 70%',
      backgroundRepeat = 'no-repeat',
      backgroundPosition = 'right'
    )
})
```

**Trade-offs**:
- **Approach A**: Simplest, works with existing DT package
- **Approach B**: Clear directional signals, but adds clutter
- **Approach C**: Good for scanning, but colors can be harder to read numbers on
- **Approach D**: Professional look, similar to Excel data bars
- **Approach E**: Very clear ranking, but only highlights top 3
- **Approach F**: Domain-specific, requires threshold calibration

**Recommendation**: Combine A + D + E (color coding + data bars + top-3 highlighting)

---

### 3. Before/After Comparison for Exclusions

**Problem**: When excluding merchants/locations, users see the new YoY but can't easily compare to the baseline. The mental model is: "If I exclude merchant X, how much does that change the sector YoY?" Currently, users must remember the original value.

**Why It Matters**: The whole point of the QC workflow is to understand exclusion impact. This should be the most prominent feature.

#### Detailed Solutions:

**Approach A: Dual-Line Chart with Baseline Reference (Recommended)**

Add a gray baseline series showing unfiltered sector YoY for comparison.

```r
# In server.R, create baseline reactive (never filtered):
sector_yoy_baseline <- reactive({
  spend |>  # Use raw spend, not filtered_spend()
    filter(sector_reported == input$sector) |>
    group_by(year, week_index) |>
    summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend_usd) |>
    arrange(week_index) |>
    mutate(
      yoy = if_else(`2023` > 0, (`2024` - `2023`) / `2023`, NA_real_)
    )
})

# Modify chart rendering:
output$sector_yoy_plot <- renderHighchart({
  df_current <- sector_yoy()
  df_baseline <- sector_yoy_baseline()

  validate(need(nrow(df_current) > 0, "No data after filters."))

  # Check if any exclusions are active
  has_exclusions <- length(rv$excluded_aggs) > 0 ||
                    length(rv$excluded_locations) > 0 ||
                    input$exclude_flagged

  hc <- highchart() |>
    hc_chart(type = "line") |>
    hc_title(text = paste0("Spend YoY - ", input$sector)) |>
    hc_xAxis(categories = df_current$week_index, title = list(text = "Week")) |>
    hc_yAxis(
      labels = list(format = "{value}%"),
      title = list(text = "YoY"),
      plotLines = list(
        list(value = 0, color = '#999', width = 1, dashStyle = 'Dash')  # Zero line
      )
    ) |>
    hc_tooltip(shared = TRUE, crosshairs = TRUE)

  # Add baseline series if exclusions are active
  if (has_exclusions) {
    hc <- hc |>
      hc_add_series(
        name = "Baseline (no exclusions)",
        data = round(df_baseline$yoy * 100, 1),
        color = "#cccccc",
        dashStyle = "Dash",
        lineWidth = 2,
        marker = list(enabled = FALSE),
        zIndex = 1,
        enableMouseTracking = TRUE
      )
  }

  # Add current (filtered) series
  hc <- hc |>
    hc_add_series(
      name = if_else(has_exclusions, "Current (with exclusions)", "Sector YoY"),
      data = round(df_current$yoy * 100, 1),
      color = "#2C3E50",
      lineWidth = 3,
      zIndex = 2
    )

  hc
})
```

**Approach B: Delta KPI Cards**

Show baseline vs. current prominently in KPI cards.

```r
output$sector_kpis <- renderUI({
  kpi_current <- sector_kpi()          # Current filtered
  kpi_baseline <- sector_kpi_baseline()  # Unfiltered

  if (is.null(kpi_current)) {
    return(tags$em("No data for this sector after filters."))
  }

  has_exclusions <- length(rv$excluded_aggs) > 0 ||
                    length(rv$excluded_locations) > 0 ||
                    input$exclude_flagged

  # Calculate deltas
  delta_yoy <- kpi_current$yoy - kpi_baseline$yoy
  delta_spend <- kpi_current$spend_2024 - kpi_baseline$spend_2024

  cards <- list(
    list(
      title = "Spend (latest week, 2024)",
      value = dollar(kpi_current$spend_2024),
      delta = if (has_exclusions) {
        tags$div(
          class = "text-muted small mt-1",
          sprintf("Baseline: %s (Δ %s)",
                  dollar(kpi_baseline$spend_2024),
                  dollar(delta_spend))
        )
      } else NULL
    ),
    list(
      title = "YoY (latest week)",
      value = percent(kpi_current$yoy, accuracy = 0.1),
      delta = if (has_exclusions) {
        tags$div(
          class = if_else(abs(delta_yoy) > 0.02, "text-warning small mt-1 fw-bold", "text-muted small mt-1"),
          sprintf("Baseline: %s (Δ %+.1fpp)",
                  percent(kpi_baseline$yoy, accuracy = 0.1),
                  delta_yoy * 100)
        )
      } else NULL
    ),
    list(
      title = "Δ $ vs 2023 (latest week)",
      value = dollar(kpi_current$delta)
    )
  )

  fluidRow(
    lapply(cards, function(card) {
      column(
        width = 4,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", card$title),
            tags$h4(card$value, class = "fw-bold"),
            card$delta
          ),
          class = "mb-3"
        )
      )
    })
  )
})
```

**Approach C: Impact Summary Banner**

Add a prominent alert/info box showing exclusion impact when filters are active.

```r
output$exclusion_impact <- renderUI({
  has_exclusions <- length(rv$excluded_aggs) > 0 ||
                    length(rv$excluded_locations) > 0

  if (!has_exclusions) return(NULL)

  kpi_current <- sector_kpi()
  kpi_baseline <- sector_kpi_baseline()

  delta_yoy_pp <- (kpi_current$yoy - kpi_baseline$yoy) * 100
  direction <- if_else(delta_yoy_pp > 0, "increased", "decreased")
  color_class <- if_else(abs(delta_yoy_pp) > 2, "alert-warning", "alert-info")

  n_excluded_aggs <- length(rv$excluded_aggs)
  n_excluded_locs <- length(rv$excluded_locations)

  exclusion_text <- paste(
    if (n_excluded_aggs > 0) paste(n_excluded_aggs, "merchant(s)"),
    if (n_excluded_locs > 0) paste(n_excluded_locs, "location(s)")
  )

  tags$div(
    class = paste("alert", color_class, "mb-3"),
    role = "alert",
    tags$strong("Exclusion Impact: "),
    sprintf(
      "Excluding %s %s sector YoY from %s to %s (Δ %+.1fpp)",
      exclusion_text,
      direction,
      percent(kpi_baseline$yoy, accuracy = 0.1),
      percent(kpi_current$yoy, accuracy = 0.1),
      delta_yoy_pp
    )
  )
})

# Add to UI:
uiOutput("exclusion_impact")
```

**Approach D: Contribution Table with Exclusion Impact Column**

Show each excluded item's specific contribution.

```r
output$exclusion_detail <- renderTable({
  if (length(rv$excluded_aggs) == 0) return(NULL)

  spend_flagged() |>
    filter(
      sector_reported == input$sector,
      aggregate_reported %in% rv$excluded_aggs,
      week_index == max(week_index)
    ) |>
    group_by(aggregate_reported) |>
    summarise(
      spend_2023 = sum(spend_usd[year == 2023]),
      spend_2024 = sum(spend_usd[year == 2024]),
      .groups = "drop"
    ) |>
    mutate(
      contribution_pp = (spend_2024 - spend_2023) / sector_baseline * 100
    ) |>
    transmute(
      `Excluded Merchant` = aggregate_reported,
      `Contribution to Sector YoY` = sprintf("%+.1fpp", contribution_pp)
    )
}, bordered = TRUE, striped = TRUE)
```

**Approach E: Toggle to Show/Hide Exclusions on Chart**

Add a checkbox to toggle baseline visibility.

```r
# In UI sidebar:
checkboxInput("show_baseline", "Show baseline comparison", value = TRUE)

# In chart logic:
if (has_exclusions && input$show_baseline) {
  # Add baseline series
}
```

**Approach F: Difference Area Chart**

Show the delta between baseline and current as a filled area.

```r
# Calculate difference series:
df_diff <- df_baseline |>
  left_join(df_current, by = "week_index", suffix = c("_base", "_curr")) |>
  mutate(
    diff = (yoy_curr - yoy_base) * 100
  )

# Add as area series:
hc_add_series(
  name = "Impact of exclusions",
  data = df_diff$diff,
  type = "area",
  color = "rgba(255, 0, 0, 0.2)",
  fillOpacity = 0.3
)
```

**Trade-offs**:
- **Approach A**: Clear visual comparison, standard pattern
- **Approach B**: Shows exact numbers, good for documentation
- **Approach C**: Most visible, ensures users notice the impact
- **Approach D**: Detailed breakdown, good for QC reporting
- **Approach E**: Reduces clutter when not needed
- **Approach F**: Shows temporal variation in impact

**Recommendation**: Combine A + B + C (dual-line chart + delta in KPIs + impact banner)

---

### 4. Improve Click-to-Exclude Discoverability

**Problem**: The click-to-exclude interaction is mentioned in small gray text. Users may not realize rows are clickable. Visual feedback for excluded state is minimal (only via the exclusion summary badges).

**Why It Matters**: This is the core interaction of the dashboard. If users don't discover it quickly, the dashboard fails its primary purpose.

#### Detailed Solutions:

**Approach A: Add Visual Affordances (Quick Win)**

Make rows clearly interactive with CSS styling.

```r
# In global.R or ui.R, add custom CSS:
tags$head(
  tags$style(HTML("
    /* Table row hover effect */
    table.dataTable tbody tr {
      cursor: pointer;
      transition: background-color 0.2s ease;
    }

    table.dataTable tbody tr:hover {
      background-color: #f0f0f0 !important;
    }

    /* Excluded row styling */
    table.dataTable tbody tr.row-excluded {
      opacity: 0.5;
      background-color: #fff3cd !important;
      text-decoration: line-through;
    }

    table.dataTable tbody tr.row-excluded:hover {
      opacity: 0.7;
      background-color: #ffe8a1 !important;
    }

    /* Header instruction styling */
    .table-instruction {
      background-color: #e7f3ff;
      border-left: 4px solid #2196F3;
      padding: 8px 12px;
      margin-bottom: 10px;
      font-size: 14px;
    }

    .table-instruction strong {
      color: #1976D2;
    }
  "))
)

# Then apply row class dynamically:
output$agg_selector <- renderDT({
  df <- agg_selector_data()
  selected_rows <- which(df$aggregate_reported %in% rv$excluded_aggs)

  datatable(
    df_display,
    selection = list(mode = "multiple", selected = selected_rows, target = "row"),
    options = list(
      dom = "t",
      pageLength = 10,
      rowCallback = JS("
        function(row, data, index) {
          if ($(row).hasClass('selected')) {
            $(row).addClass('row-excluded');
          } else {
            $(row).removeClass('row-excluded');
          }
        }
      ")
    ),
    rownames = FALSE
  )
})
```

**Approach B: Add Instruction Callout Box**

Replace small gray text with prominent instruction box.

```r
# In UI (before table):
tags$div(
  class = "table-instruction",
  tags$strong("💡 How to use: "),
  "Click any row to exclude/include that merchant from the YoY calculation. ",
  "Excluded merchants are highlighted and crossed out."
)
```

**Approach C: Add Checkbox Column (Explicit Control)**

Make selection more obvious with checkboxes (while keeping click-anywhere functionality).

```r
# Modify datatable options:
datatable(
  df_display,
  selection = list(mode = "multiple", selected = selected_rows, target = "row"),
  options = list(
    dom = "t",
    columnDefs = list(
      list(
        targets = 0,
        orderable = FALSE,
        className = 'select-checkbox',
        render = JS("function() { return ''; }")  # Empty, CSS handles checkbox
      )
    ),
    select = list(
      style = 'multi',
      selector = 'td:first-child'
    )
  ),
  # Add extension for select:
  extensions = 'Select'
)

# Add CSS for checkbox appearance:
tags$style(HTML("
  table.dataTable tbody td.select-checkbox:before,
  table.dataTable tbody th.select-checkbox:before {
    content: '';
    display: inline-block;
    width: 16px;
    height: 16px;
    border: 2px solid #ccc;
    border-radius: 3px;
    background-color: white;
    vertical-align: middle;
    margin: 0 auto;
  }

  table.dataTable tbody tr.selected td.select-checkbox:before {
    content: '✓';
    background-color: #2C3E50;
    color: white;
    text-align: center;
    line-height: 16px;
    font-weight: bold;
  }
"))
```

**Approach D: Add Exclusion Counter in Table Header**

Show count of excluded items prominently.

```r
# In UI:
fluidRow(
  column(
    width = 8,
    tags$h5("Aggregate Merchants", class = "mb-2")
  ),
  column(
    width = 4,
    class = "text-end",
    uiOutput("agg_exclusion_count")
  )
)

# In server:
output$agg_exclusion_count <- renderUI({
  n_excluded <- length(rv$excluded_aggs)
  total <- nrow(agg_selector_data())

  tags$span(
    class = if_else(n_excluded > 0, "badge bg-warning", "badge bg-secondary"),
    sprintf("%d of %d excluded", n_excluded, total)
  )
})
```

**Approach E: Add Action Buttons for Bulk Operations**

Provide explicit controls for common operations.

```r
# In UI:
fluidRow(
  column(
    width = 12,
    actionButton("exclude_top_3", "Exclude Top 3 Contributors",
                 class = "btn-sm btn-outline-secondary me-2"),
    actionButton("exclude_negative", "Exclude All Negative YoY",
                 class = "btn-sm btn-outline-secondary me-2"),
    actionButton("exclude_flagged_aggs", "Exclude Flagged Merchants",
                 class = "btn-sm btn-outline-secondary me-2"),
    actionLink("clear_aggs", "Clear all exclusions", class = "text-danger ms-3")
  )
)

# In server:
observeEvent(input$exclude_top_3, {
  df <- agg_selector_data()
  top_3 <- df |>
    arrange(desc(abs(contribution_pp))) |>
    head(3) |>
    pull(aggregate_reported)
  rv$excluded_aggs <- union(rv$excluded_aggs, top_3)
})

observeEvent(input$exclude_negative, {
  df <- agg_selector_data()
  negative_aggs <- df |>
    filter(yoy < 0) |>
    pull(aggregate_reported)
  rv$excluded_aggs <- union(rv$excluded_aggs, negative_aggs)
})
```

**Approach F: Add Animated Hints on First Use**

Show a brief animated hint when the user first sees the table.

```r
# Add shinyjs for showing/hiding elements:
library(shinyjs)

# In UI (global.R):
useShinyjs()

# Add hint overlay:
tags$div(
  id = "table-hint",
  class = "alert alert-info animate__animated animate__pulse",
  style = "position: relative; z-index: 100;",
  tags$button(
    type = "button",
    class = "btn-close",
    `data-bs-dismiss` = "alert",
    `aria-label` = "Close"
  ),
  tags$strong("👉 Tip: "),
  "Click any row in the table below to exclude/include that merchant from calculations."
)

# In server (hide after first interaction):
observeEvent(input$agg_selector_rows_selected, {
  shinyjs::hide("table-hint", anim = TRUE, animType = "fade")
}, once = TRUE)
```

**Approach G: Tooltip on Hover**

Show tooltip when hovering over rows.

```r
# Use JavaScript to add title attribute dynamically:
datatable(
  ...,
  options = list(
    rowCallback = JS("
      function(row, data, index) {
        $(row).attr('title', 'Click to exclude/include this merchant');
        $(row).tooltip({
          placement: 'left',
          trigger: 'hover',
          delay: { show: 500, hide: 100 }
        });
      }
    ")
  )
)

# Requires Bootstrap's tooltip JS to be loaded
```

**Trade-offs**:
- **Approach A**: Essential baseline, should always be included
- **Approach B**: Clear instructions, no interaction required
- **Approach C**: Most explicit, but adds visual clutter
- **Approach D**: Provides feedback without cluttering table
- **Approach E**: Power user features, good for repetitive tasks
- **Approach F**: Guides new users, but requires shinyjs
- **Approach G**: Discoverable on interaction, but may be too subtle

**Recommendation**: Combine A + B + D (hover effects + instruction box + counter)

Add Approach E for advanced workflows, Approach C if user testing shows click-to-select is still not obvious.

---

### 5. Add Sector Composition Visualization

**Problem**: Sector YoY chart shows only a single trend line. Cannot see which merchants are driving the trend or identify which merchants cause anomalous weeks. Users must drill down to tables to understand composition.

**Why It Matters**: A spike in week 23 could be caused by one merchant or all merchants. The current line chart hides this critical information.

#### Detailed Solutions:

**Approach A: Stacked Area Chart (Recommended for Continuous Monitoring)**

Show each merchant's contribution as a stacked area, making composition visible over time.

```r
sector_yoy_contribution <- reactive({
  df <- sector_spend()

  # Calculate sector baseline for all weeks
  sector_baseline <- df |>
    filter(year == 2023) |>
    group_by(week_index) |>
    summarise(baseline = sum(spend_usd), .groups = "drop")

  # Calculate each merchant's contribution for each week
  df |>
    group_by(aggregate_reported, year, week_index) |>
    summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend_usd, values_fill = 0) |>
    left_join(sector_baseline, by = "week_index") |>
    mutate(
      # Contribution in percentage points
      contribution_pp = (`2024` - `2023`) / baseline * 100
    ) |>
    select(aggregate_reported, week_index, contribution_pp)
})

output$sector_yoy_composition <- renderHighchart({
  df <- sector_yoy_contribution()

  # Pivot to wide format for stacking
  df_wide <- df |>
    pivot_wider(names_from = aggregate_reported, values_from = contribution_pp, values_fill = 0)

  # Create color palette
  merchants <- unique(df$aggregate_reported)
  colors <- colorRampPalette(c("#2C3E50", "#18BC9C", "#E74C3C", "#F39C12", "#9B59B6"))(length(merchants))

  hc <- highchart() |>
    hc_chart(type = "area") |>
    hc_title(text = paste0("Sector YoY Composition - ", input$sector)) |>
    hc_xAxis(categories = df_wide$week_index, title = list(text = "Week")) |>
    hc_yAxis(
      labels = list(format = "{value}pp"),
      title = list(text = "Contribution to Sector YoY (pp)"),
      plotLines = list(
        list(value = 0, color = '#000', width = 2)  # Zero line
      )
    ) |>
    hc_plotOptions(
      area = list(
        stacking = "normal",
        marker = list(enabled = FALSE),
        lineWidth = 1
      )
    ) |>
    hc_tooltip(
      shared = TRUE,
      headerFormat = '<b>Week {point.x}</b><br/>',
      pointFormat = '{series.name}: <b>{point.y:.1f}pp</b><br/>'
    ) |>
    hc_legend(
      enabled = TRUE,
      reversed = TRUE,
      layout = "horizontal",
      align = "center",
      verticalAlign = "bottom"
    )

  # Add series for each merchant
  for (i in seq_along(merchants)) {
    merchant <- merchants[i]
    hc <- hc |>
      hc_add_series(
        name = merchant,
        data = df_wide[[merchant]],
        color = colors[i]
      )
  }

  hc
})
```

**Pros**: Shows composition continuously over time, identifies which merchants drive each peak/valley
**Cons**: Can be cluttered with many merchants (>8-10)

**Solution for Many Merchants**: Group small contributors into "Other"

```r
sector_yoy_contribution <- reactive({
  # ... previous code ...

  # Identify top contributors by absolute contribution
  top_merchants <- df |>
    group_by(aggregate_reported) |>
    summarise(total_contribution = sum(abs(contribution_pp)), .groups = "drop") |>
    arrange(desc(total_contribution)) |>
    head(7) |>  # Top 7
    pull(aggregate_reported)

  df |>
    mutate(
      merchant_display = if_else(
        aggregate_reported %in% top_merchants,
        aggregate_reported,
        "Other (Small Contributors)"
      )
    ) |>
    group_by(merchant_display, week_index) |>
    summarise(contribution_pp = sum(contribution_pp), .groups = "drop")
})
```

**Approach B: Waterfall Chart for Latest Week (Recommended for QC Analysis)**

Show how each merchant contributes to the final sector YoY for the most recent week.

```r
sector_waterfall_data <- reactive({
  df <- sector_spend()
  wk <- max(df$week_index)

  sector_baseline <- df |>
    filter(week_index == wk, year == 2023) |>
    summarise(total = sum(spend_usd)) |>
    pull(total)

  contributions <- df |>
    filter(week_index == wk) |>
    group_by(aggregate_reported) |>
    summarise(
      spend_2023 = sum(spend_usd[year == 2023]),
      spend_2024 = sum(spend_usd[year == 2024]),
      .groups = "drop"
    ) |>
    mutate(
      contribution_pp = (spend_2024 - spend_2023) / sector_baseline * 100
    ) |>
    arrange(desc(contribution_pp))

  # Build waterfall data structure
  waterfall_data <- contributions |>
    mutate(
      cumulative = cumsum(contribution_pp),
      cumulative_prev = lag(cumulative, default = 0),
      is_positive = contribution_pp >= 0
    ) |>
    select(
      name = aggregate_reported,
      y = contribution_pp,
      cumulative,
      cumulative_prev,
      is_positive
    )

  waterfall_data
})

output$sector_waterfall <- renderHighchart({
  df <- sector_waterfall_data()

  # Prepare data for Highcharts waterfall
  waterfall_series <- lapply(1:nrow(df), function(i) {
    list(
      name = df$name[i],
      y = round(df$y[i], 2),
      color = if_else(df$is_positive[i], "#5cb85c", "#d9534f")
    )
  })

  # Add total at the end
  total_yoy <- sum(df$y)
  waterfall_series[[length(waterfall_series) + 1]] <- list(
    name = "Total Sector YoY",
    isSum = TRUE,
    color = "#2C3E50"
  )

  highchart() |>
    hc_chart(type = "waterfall") |>
    hc_title(text = paste0("YoY Drivers - ", input$sector, " (Week ", max(sector_spend()$week_index), ")")) |>
    hc_xAxis(type = "category") |>
    hc_yAxis(
      title = list(text = "Contribution (pp)"),
      labels = list(format = "{value}pp")
    ) |>
    hc_legend(enabled = FALSE) |>
    hc_tooltip(
      pointFormat = "<b>{point.y:.1f}pp</b>"
    ) |>
    hc_add_series(
      name = "Contribution",
      data = waterfall_series,
      dataLabels = list(
        enabled = TRUE,
        format = "{point.y:.1f}pp",
        style = list(fontWeight = "bold")
      ),
      pointPadding = 0
    )
})
```

**Pros**: Clear driver attribution for QC, easy to explain in reports
**Cons**: Only shows one week, doesn't show trends

**Approach C: Hybrid - Waterfall + Trend Line**

Combine waterfall for latest week with trend line for historical context.

```r
# In UI:
fluidRow(
  column(
    width = 6,
    highchartOutput("sector_yoy_trend", height = "320px")
  ),
  column(
    width = 6,
    highchartOutput("sector_waterfall", height = "320px")
  )
)
```

**Approach D: Small Multiples (Individual Merchant Trends)**

Show a mini chart for each merchant's contribution trend.

```r
output$merchant_small_multiples <- renderUI({
  df <- sector_yoy_contribution()
  merchants <- unique(df$aggregate_reported)

  # Limit to top 6 by absolute contribution
  top_merchants <- df |>
    group_by(aggregate_reported) |>
    summarise(total = sum(abs(contribution_pp)), .groups = "drop") |>
    arrange(desc(total)) |>
    head(6) |>
    pull(aggregate_reported)

  charts <- lapply(top_merchants, function(merchant) {
    column(
      width = 4,
      renderHighchart({
        merchant_data <- df |>
          filter(aggregate_reported == merchant)

        highchart() |>
          hc_chart(type = "area", height = 150) |>
          hc_title(text = merchant, style = list(fontSize = "12px")) |>
          hc_xAxis(visible = FALSE) |>
          hc_yAxis(
            visible = TRUE,
            title = list(text = NULL),
            labels = list(format = "{value}pp", style = list(fontSize = "10px"))
          ) |>
          hc_add_series(
            name = "Contribution",
            data = merchant_data$contribution_pp,
            showInLegend = FALSE,
            color = "#2C3E50",
            fillOpacity = 0.3
          ) |>
          hc_tooltip(enabled = FALSE) |>
          hc_plotOptions(
            series = list(marker = list(enabled = FALSE))
          )
      })
    )
  })

  fluidRow(charts)
})
```

**Approach E: Interactive Area Chart with Click-to-Highlight**

Allow clicking on areas to highlight that merchant in the table.

```r
# Add click event handler:
output$sector_yoy_composition <- renderHighchart({
  # ... previous stacked area code ...

  hc |>
    hc_plotOptions(
      area = list(
        stacking = "normal",
        events = list(
          click = JS("
            function(event) {
              var merchantName = this.name;
              Shiny.setInputValue('clicked_merchant', merchantName, {priority: 'event'});
            }
          ")
        )
      )
    )
})

# In server, handle click:
observeEvent(input$clicked_merchant, {
  # Scroll to and highlight that merchant in the table
  # Or filter table to show only that merchant
  updateSelectInput(session, "focus_agg", selected = input$clicked_merchant)
  updateTabsetPanel(session, "main_tabs", selected = "Merchant detail")
})
```

**Approach F: Heatmap for Contribution Over Time**

Show merchants (rows) × weeks (columns) with color intensity showing contribution.

```r
output$contribution_heatmap <- renderHighchart({
  df <- sector_yoy_contribution()

  # Prepare matrix format
  df_matrix <- df |>
    pivot_wider(names_from = week_index, values_from = contribution_pp, values_fill = 0) |>
    arrange(aggregate_reported)

  merchants <- df_matrix$aggregate_reported
  weeks <- names(df_matrix)[-1]

  # Convert to format Highcharts expects
  heatmap_data <- lapply(1:nrow(df_matrix), function(i) {
    lapply(1:length(weeks), function(j) {
      list(
        x = j - 1,
        y = i - 1,
        value = df_matrix[[weeks[j]]][i]
      )
    })
  }) |> unlist(recursive = FALSE)

  highchart() |>
    hc_chart(type = "heatmap") |>
    hc_title(text = "Merchant Contribution Heatmap") |>
    hc_xAxis(categories = weeks, title = list(text = "Week")) |>
    hc_yAxis(categories = merchants, title = list(text = NULL), reversed = TRUE) |>
    hc_colorAxis(
      stops = color_stops(n = 7, colors = c("#d9534f", "#ffffff", "#5cb85c")),
      min = -10,
      max = 10
    ) |>
    hc_add_series(
      name = "Contribution",
      data = heatmap_data,
      borderWidth = 1,
      dataLabels = list(
        enabled = TRUE,
        format = "{point.value:.1f}"
      )
    ) |>
    hc_tooltip(
      pointFormat = "{series.yAxis.categories.(point.y)}<br>Week {point.x}: <b>{point.value:.1f}pp</b>"
    )
})
```

**Pros**: Shows full temporal and categorical variation
**Cons**: Harder to read absolute magnitudes

**Trade-offs Summary**:
- **Approach A (Stacked Area)**: Best for continuous monitoring, seeing trends
- **Approach B (Waterfall)**: Best for QC analysis, explaining latest number
- **Approach C (Hybrid)**: Best of both, but takes more space
- **Approach D (Small Multiples)**: Good for pattern comparison
- **Approach E (Interactive)**: Adds discoverability to drill-down
- **Approach F (Heatmap)**: Good for data-dense display, pattern recognition

**Recommendation**:
- **Primary**: Approach B (Waterfall for latest week) for QC workflow
- **Secondary**: Approach A (Stacked area) as second chart or toggle option
- **Enhancement**: Add Approach E (click-to-highlight) to both charts

---

### 6. Improve Table Column Headers and Formatting

**Problem**: Column headers use technical variable names. Formatting inconsistencies make scanning harder. Numbers aren't right-aligned. No tooltips to explain calculations.

**Why It Matters**: Professional data visualization follows typography and alignment conventions. Poor formatting increases cognitive load.

#### Detailed Solutions:

**Approach A: Improve Header Labels**

Use clear, human-readable headers with proper capitalization and units.

```r
# Current (bad):
transmute(
  aggregate = aggregate_reported,
  spend_2024 = dollar(spend_2024),
  yoy = percent(yoy, accuracy = 0.1),
  change_usd = dollar(change_usd)
)

# Improved (good):
transmute(
  Merchant = aggregate_reported,
  `2024 Spend` = dollar(spend_2024),
  `YoY %` = percent(yoy, accuracy = 0.1),
  `Δ$ vs '23` = dollar(change_usd),
  `Contribution (pp)` = sprintf("%+.1fpp", contribution_pp * 100)
)
```

**Best practices**:
- Use title case for headers
- Include units in header name, not just formatting
- Use symbols sparingly but meaningfully (Δ for change, % for percentage)
- Keep headers concise but unambiguous

**Approach B: Add Header Tooltips**

Explain what each metric means and how it's calculated.

```r
# Use DT's container argument to customize headers:
sketch <- htmltools::withTags(table(
  class = 'display',
  thead(
    tr(
      th(title = "Merchant name", "Merchant"),
      th(title = "Total spend in 2024 for latest week", "2024 Spend"),
      th(title = "Year-over-year percent change: (2024-2023)/2023", "YoY %"),
      th(title = "Absolute dollar change: 2024 spend minus 2023 spend", "Δ$ vs '23"),
      th(title = "Percentage point contribution to sector-level YoY", "Contribution (pp)"),
      th(title = "This merchant's 2024 spend as % of total sector spend", "% of Sector")
    )
  )
))

datatable(
  df_display,
  container = sketch,
  options = list(...)
)
```

**Approach C: Right-Align Numeric Columns**

Follow standard table design conventions.

```r
datatable(
  df_display,
  options = list(
    columnDefs = list(
      # Right-align all columns except first (merchant name)
      list(className = 'dt-right', targets = 1:(ncol(df_display) - 1)),
      list(className = 'dt-left', targets = 0)
    )
  )
)
```

**Approach D: Use Fixed-Width Fonts for Numbers**

Improves scanability by aligning digits vertically.

```r
# Add CSS:
tags$style(HTML("
  table.dataTable tbody td {
    font-variant-numeric: tabular-nums;  /* Use tabular number glyphs */
  }

  /* Alternative: monospace font for specific columns */
  table.dataTable tbody td.numeric-col {
    font-family: 'Courier New', monospace;
    font-size: 13px;
  }
"))

# Apply to specific columns:
datatable(...) |>
  formatStyle(
    columns = c('2024 Spend', 'YoY %', 'Δ$ vs \'23'),
    fontFamily = "'Roboto Mono', monospace"
  )
```

**Approach E: Add Thousand Separators and Consistent Decimal Places**

Already using `dollar()` and `percent()` from scales package, but ensure consistency.

```r
# Ensure consistent formatting:
transmute(
  Merchant = aggregate_reported,
  `2024 Spend` = dollar(spend_2024, accuracy = 1, scale = 1),  # No decimals for currency
  `YoY %` = percent(yoy, accuracy = 0.1),                      # One decimal
  `Δ$ vs '23` = dollar(change_usd, accuracy = 1),
  `Contribution (pp)` = sprintf("%+.1fpp", contribution_pp * 100)  # Always show sign
)

# For very large numbers, consider scaling:
mutate(
  `2024 Spend` = case_when(
    spend_2024 >= 1e6 ~ paste0("$", round(spend_2024 / 1e6, 1), "M"),
    spend_2024 >= 1e3 ~ paste0("$", round(spend_2024 / 1e3, 1), "K"),
    TRUE ~ dollar(spend_2024)
  )
)
```

**Approach F: Add Units Row or Column Groups**

For complex tables, group related columns.

```r
# Using DT's container with column groups:
sketch <- htmltools::withTags(table(
  class = 'display',
  thead(
    tr(
      th(rowspan = 2, "Merchant"),
      th(colspan = 2, "Spend ($)"),
      th(colspan = 2, "Growth"),
      th(colspan = 2, "Sector Impact")
    ),
    tr(
      th("2023"),
      th("2024"),
      th("YoY %"),
      th("Δ $"),
      th("Contribution (pp)"),
      th("% of Sector")
    )
  )
))
```

**Approach G: Improve Empty State Messaging**

When table is empty due to filters, show helpful message.

```r
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  if (nrow(df) == 0) {
    return(
      tags$div(
        class = "alert alert-warning text-center",
        role = "alert",
        tags$h5("No merchants to display"),
        tags$p("All merchants have been excluded. Use the \"Reset filters\" button to start over.")
      )
    )
  }

  # ... normal table rendering ...
})
```

**Approach H: Add Column Sorting Indicators**

Make it clear which column is sorted and in which direction.

```r
# DT adds this automatically, but ensure it's visible:
tags$style(HTML("
  table.dataTable thead th.sorting_asc::after {
    content: ' ▲';
    color: #2C3E50;
  }

  table.dataTable thead th.sorting_desc::after {
    content: ' ▼';
    color: #2C3E50;
  }

  table.dataTable thead th.sorting::after {
    content: ' ⇅';
    color: #ccc;
    opacity: 0.5;
  }
"))
```

**Complete Example (Combining All Approaches)**:

```r
# In server.R:
output$agg_selector <- renderDT({
  df <- agg_selector_data()

  # Handle empty state
  validate(need(nrow(df) > 0, "No merchants available after filtering."))

  selected_rows <- which(df$aggregate_reported %in% rv$excluded_aggs)

  # Prepare display data with improved formatting
  df_display <- df |>
    transmute(
      Merchant = aggregate_reported,
      `2024 Spend` = dollar(spend_2024, accuracy = 1),
      `YoY %` = percent(yoy, accuracy = 0.1),
      `Δ$ vs '23` = dollar(change_usd, accuracy = 1),
      `Contribution (pp)` = sprintf("%+.1fpp", contribution_pp * 100),
      `% of Sector` = percent(pct_of_sector, accuracy = 0.1)
    )

  # Create header with tooltips
  sketch <- htmltools::withTags(table(
    class = 'display',
    thead(
      tr(
        th(title = "Merchant name", "Merchant"),
        th(title = "Total spend in 2024 for latest week", "2024 Spend"),
        th(title = "Year-over-year percent change: (2024-2023)/2023", "YoY %"),
        th(title = "Absolute dollar change from 2023 to 2024", "Δ$ vs '23"),
        th(title = "Percentage point contribution to sector-level YoY", "Contribution (pp)"),
        th(title = "This merchant's share of total sector spend", "% of Sector")
      )
    )
  ))

  dt <- datatable(
    df_display,
    container = sketch,
    selection = list(mode = "multiple", selected = selected_rows, target = "row"),
    options = list(
      dom = "t",
      pageLength = 15,
      order = list(list(4, "desc")),  # Sort by contribution by default
      columnDefs = list(
        list(className = 'dt-left', targets = 0),
        list(className = 'dt-right', targets = 1:5)
      ),
      rowCallback = JS("
        function(row, data, index) {
          if ($(row).hasClass('selected')) {
            $(row).addClass('row-excluded');
          } else {
            $(row).removeClass('row-excluded');
          }
        }
      ")
    ),
    rownames = FALSE
  ) |>
    formatStyle(
      columns = 1:6,
      fontFamily = "'Roboto', sans-serif"
    ) |>
    formatStyle(
      columns = 2:6,
      `font-variant-numeric` = 'tabular-nums'
    )

  dt
})
```

**Trade-offs**:
- **Approach A**: Essential, no downsides
- **Approach B**: Very helpful, minimal implementation cost
- **Approach C**: Standard practice, should always be included
- **Approach D**: Improves scanability, but may look less modern
- **Approach E**: Professional appearance, essential for credibility
- **Approach F**: Good for complex tables, overkill for simple ones
- **Approach G**: Better UX, prevents confusion
- **Approach H**: Standard table behavior, already in DT

**Recommendation**: Implement all of A, B, C, E, G (all are quick wins with high impact)

---

## MEDIUM PRIORITY - Enhances Analysis

*(Due to length constraints, I'll provide detailed approaches for just a few medium-priority items. Let me know if you'd like me to expand any specific item.)*

### 7. Add Merchant Comparison View

**Problem**: Can only view one merchant at a time in "Merchant detail" tab. Cannot compare multiple merchants' YoY trends side-by-side to identify outliers or similar patterns.

**Why It Matters**: QC often requires asking: "Is this merchant's pattern unusual compared to peers?" Currently requires switching between merchants and remembering previous charts.

#### Detailed Solutions:

**Approach A: Small Multiples Grid**

Display mini charts for all merchants in a grid layout.

```r
# In UI (new tab):
tabPanel(
  "Merchant Comparison",
  br(),
  selectInput("comparison_metric", "Compare by:",
              choices = c("YoY Trend", "Absolute Spend", "Contribution to Sector"),
              selected = "YoY Trend"),
  uiOutput("merchant_small_multiples_grid")
)

# In server:
output$merchant_small_multiples_grid <- renderUI({
  df <- sector_spend()
  merchants <- df |> distinct(aggregate_reported) |> pull()

  # Calculate global y-axis range for consistent scaling
  all_yoy <- df |>
    group_by(aggregate_reported, year, week_index) |>
    summarise(spend = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend) |>
    mutate(yoy = (`2024` - `2023`) / `2023`)

  y_range <- range(all_yoy$yoy, na.rm = TRUE)

  # Create grid of charts (3 columns)
  charts <- lapply(merchants, function(merchant) {
    merchant_data <- all_yoy |> filter(aggregate_reported == merchant)

    column(
      width = 4,
      tags$div(
        class = "mb-4",
        highchartOutput(
          outputId = paste0("sm_", gsub("[^A-Za-z0-9]", "_", merchant)),
          height = "200px"
        )
      )
    )
  })

  do.call(fluidRow, charts)
})

# Render individual charts:
observe({
  df <- sector_spend()
  merchants <- df |> distinct(aggregate_reported) |> pull()

  lapply(merchants, function(merchant) {
    local({
      merchant_name <- merchant
      output[[paste0("sm_", gsub("[^A-Za-z0-9]", "_", merchant_name))]] <- renderHighchart({
        merchant_data <- df |>
          filter(aggregate_reported == merchant_name) |>
          group_by(year, week_index) |>
          summarise(spend = sum(spend_usd), .groups = "drop") |>
          pivot_wider(names_from = year, values_from = spend) |>
          mutate(yoy = (`2024` - `2023`) / `2023`) |>
          arrange(week_index)

        highchart() |>
          hc_chart(type = "line", height = 180) |>
          hc_title(
            text = merchant_name,
            style = list(fontSize = "14px", fontWeight = "bold")
          ) |>
          hc_xAxis(
            categories = merchant_data$week_index,
            visible = FALSE
          ) |>
          hc_yAxis(
            labels = list(format = "{value}%", style = list(fontSize = "10px")),
            title = list(text = NULL),
            min = y_range[1] * 100,
            max = y_range[2] * 100,
            plotLines = list(
              list(value = 0, color = "#999", width = 1, dashStyle = "Dot")
            )
          ) |>
          hc_add_series(
            name = "YoY",
            data = round(merchant_data$yoy * 100, 1),
            color = "#2C3E50",
            showInLegend = FALSE
          ) |>
          hc_tooltip(
            valueSuffix = "%",
            headerFormat = "Week {point.x}<br/>"
          ) |>
          hc_plotOptions(
            series = list(
              marker = list(enabled = FALSE),
              states = list(
                hover = list(lineWidth = 2)
              )
            )
          )
      })
    })
  })
})
```

**Pros**: See all merchants at once, identify outliers quickly
**Cons**: Lots of screen space, can be overwhelming

**Approach B: Multi-Select Overlay Chart**

Allow selecting 2-4 merchants to overlay on a single chart for detailed comparison.

```r
# In UI:
selectInput(
  "compare_merchants",
  "Select merchants to compare (2-4):",
  choices = NULL,  # Will be updated dynamically
  multiple = TRUE,
  selected = NULL
)

# In server:
observe({
  choices <- sector_spend() |>
    distinct(aggregate_reported) |>
    arrange(aggregate_reported) |>
    pull()

  updateSelectInput(session, "compare_merchants", choices = choices)
})

output$merchant_comparison_chart <- renderHighchart({
  req(input$compare_merchants)
  validate(need(
    length(input$compare_merchants) >= 2 && length(input$compare_merchants) <= 4,
    "Please select 2-4 merchants to compare"
  ))

  # Calculate YoY for each selected merchant
  comparison_data <- sector_spend() |>
    filter(aggregate_reported %in% input$compare_merchants) |>
    group_by(aggregate_reported, year, week_index) |>
    summarise(spend = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend) |>
    mutate(yoy = (`2024` - `2023`) / `2023`) |>
    arrange(week_index)

  # Color palette
  colors <- c("#2C3E50", "#E74C3C", "#3498DB", "#F39C12")

  hc <- highchart() |>
    hc_chart(type = "line") |>
    hc_title(text = "Merchant YoY Comparison") |>
    hc_xAxis(
      categories = unique(comparison_data$week_index),
      title = list(text = "Week")
    ) |>
    hc_yAxis(
      labels = list(format = "{value}%"),
      title = list(text = "YoY %"),
      plotLines = list(
        list(value = 0, color = "#999", width = 2)
      )
    ) |>
    hc_tooltip(
      shared = TRUE,
      crosshairs = TRUE,
      valueSuffix = "%"
    ) |>
    hc_legend(
      enabled = TRUE,
      layout = "horizontal",
      align = "center"
    )

  # Add series for each merchant
  for (i in seq_along(input$compare_merchants)) {
    merchant <- input$compare_merchants[i]
    merchant_series <- comparison_data |>
      filter(aggregate_reported == merchant)

    hc <- hc |>
      hc_add_series(
        name = merchant,
        data = round(merchant_series$yoy * 100, 1),
        color = colors[i],
        lineWidth = 2
      )
  }

  hc
})
```

**Pros**: Detailed comparison, less cluttered
**Cons**: Requires explicit selection, limits to 4 merchants

**Recommendation**: Implement Approach B for detailed QC, optionally add Approach A for overview

---

### 8. Add Sparklines to Tables

**Problem**: Tables show only latest week snapshot. Cannot see if a merchant's YoY is trending up, down, or volatile without clicking through to detail view.

**Why It Matters**: A -5% YoY could be alarming if it was +10% last week, or normal if it's been declining steadily.

#### Detailed Solutions:

**Approach A: HTML Sparklines Using sparkline Package**

```r
# Install: install.packages("sparkline")
library(sparkline)

# In datatable preparation:
df_display <- df |>
  rowwise() |>
  mutate(
    # Get last 12 weeks of YoY data for this merchant
    trend_data = list(
      spend_flagged() |>
        filter(
          sector_reported == input$sector,
          aggregate_reported == !!aggregate_reported,
          week_index >= max(week_index) - 11
        ) |>
        group_by(year, week_index) |>
        summarise(spend = sum(spend_usd), .groups = "drop") |>
        pivot_wider(names_from = year, values_from = spend) |>
        mutate(yoy = (`2024` - `2023`) / `2023` * 100) |>
        pull(yoy)
    ),
    # Create sparkline HTML
    `Trend (12w)` = as.character(sparkline(trend_data, type = "line"))
  ) |>
  ungroup() |>
  select(-trend_data)

# Render with escape = FALSE:
datatable(
  df_display,
  escape = FALSE,  # Allow HTML in sparkline column
  options = list(
    fnDrawCallback = htmlwidgets::JS('function() { HTMLWidgets.staticRender(); }')
  )
) |>
  spk_add_deps()  # Add sparkline dependencies
```

**Pros**: Actual interactive sparklines, professional look
**Cons**: Requires sparkline package, more complex rendering

**Approach B: Unicode/Text-Based Sparklines**

Simpler approach using block characters for a text-based sparkline.

```r
# Helper function to create text sparkline:
text_sparkline <- function(values, width = 8) {
  blocks <- c(" ", "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█")

  # Normalize to 0-8 range
  min_val <- min(values, na.rm = TRUE)
  max_val <- max(values, na.rm = TRUE)

  if (max_val == min_val) return(paste(rep("▄", width), collapse = ""))

  normalized <- (values - min_val) / (max_val - min_val) * 8
  indices <- pmin(pmax(round(normalized), 0), 8) + 1

  # Take last `width` values
  indices <- tail(indices, width)

  paste(blocks[indices], collapse = "")
}

# In data prep:
df_display <- df |>
  rowwise() |>
  mutate(
    trend_data = list(
      # ... get YoY data as above ...
    ),
    `Trend` = text_sparkline(trend_data, width = 10)
  ) |>
  select(-trend_data)

# Render normally, but use monospace font:
datatable(...) |>
  formatStyle(
    'Trend',
    fontFamily = "'Courier New', monospace",
    fontSize = "16px"
  )
```

**Pros**: No dependencies, works everywhere, simple
**Cons**: Less precise, not truly interactive

**Approach C: SVG Sparklines**

Generate inline SVG for each row.

```r
svg_sparkline <- function(values, width = 60, height = 20) {
  if (length(values) < 2 || all(is.na(values))) {
    return("")
  }

  # Remove NAs
  values <- values[!is.na(values)]
  n <- length(values)

  # Normalize
  min_val <- min(values)
  max_val <- max(values)
  range_val <- max_val - min_val

  if (range_val == 0) {
    y_values <- rep(height / 2, n)
  } else {
    y_values <- height - ((values - min_val) / range_val) * (height - 2) - 1
  }

  x_values <- seq(0, width, length.out = n)

  # Create polyline path
  points <- paste(
    sprintf("%.1f,%.1f", x_values, y_values),
    collapse = " "
  )

  # Determine line color based on trend
  color <- if (tail(values, 1) >= head(values, 1)) "#5cb85c" else "#d9534f"

  sprintf(
    '<svg width="%d" height="%d" style="vertical-align:middle;">
      <polyline points="%s" fill="none" stroke="%s" stroke-width="1.5"/>
    </svg>',
    width, height, points, color
  )
}

# Use in table:
mutate(
  `Trend (12w)` = svg_sparkline(trend_data, width = 80, height = 25)
)

# Render with escape = FALSE
datatable(..., escape = FALSE)
```

**Pros**: Customizable, no dependencies, looks professional
**Cons**: Manual SVG generation, escape = FALSE can be security concern

**Recommendation**:
- Start with Approach B (text-based) for quick implementation
- Upgrade to Approach A (sparkline package) for production

---

### 11. Add Weekly Drill-Down Capability

**Problem**: When you see a spike in week 23, you can't easily identify which merchants caused it without manually filtering the table to that week.

#### Detailed Solutions:

**Approach A: Click-to-Filter Chart**

Make chart points clickable to filter tables to that week.

```r
output$sector_yoy_plot <- renderHighchart({
  df_current <- sector_yoy()

  hc <- highchart() |>
    hc_chart(type = "line") |>
    # ... other config ...
    hc_plotOptions(
      series = list(
        cursor = "pointer",
        point = list(
          events = list(
            click = JS("
              function() {
                var week = this.category;
                Shiny.setInputValue('selected_week', week, {priority: 'event'});
              }
            ")
          )
        ),
        marker = list(
          states = list(
            hover = list(
              enabled = TRUE,
              radius = 6
            )
          )
        )
      )
    )

  # Highlight selected week if any
  if (!is.null(input$selected_week)) {
    week_index <- which(df_current$week_index == input$selected_week)
    if (length(week_index) > 0) {
      hc <- hc |>
        hc_xAxis(
          plotBands = list(
            list(
              from = week_index - 1.5,
              to = week_index - 0.5,
              color = "rgba(68, 170, 213, 0.1)"
            )
          )
        )
    }
  }

  hc
})

# In server, handle week selection:
selected_week <- reactiveVal(NULL)

observeEvent(input$selected_week, {
  selected_week(input$selected_week)
})

# Modify table data reactive to filter by week:
agg_selector_data <- reactive({
  df <- spend_flagged() |>
    filter(sector_reported == input$sector)

  # Use selected week or default to latest
  wk <- if (!is.null(selected_week())) {
    as.numeric(selected_week())
  } else {
    max(df$week_index)
  }

  # ... rest of calculation using wk ...
})

# Add UI indicator:
output$week_indicator <- renderUI({
  wk <- selected_week()

  if (is.null(wk)) {
    tags$div(
      class = "text-muted small",
      "Showing latest week. Click a point on the chart to investigate a specific week."
    )
  } else {
    tags$div(
      class = "alert alert-info d-flex justify-content-between align-items-center",
      role = "alert",
      tags$span(
        tags$strong("Viewing Week ", wk),
        " - Click another point or ",
        actionLink("clear_week_selection", "return to latest week", class = "alert-link")
      )
    )
  }
})

observeEvent(input$clear_week_selection, {
  selected_week(NULL)
})
```

**Approach B: Enhanced Tooltip with Top Contributors**

Show which merchants drive the YoY for each week on hover.

```r
# Calculate top contributors for each week:
weekly_contributors <- reactive({
  sector_spend() |>
    group_by(week_index, aggregate_reported, year) |>
    summarise(spend = sum(spend_usd), .groups = "drop") |>
    pivot_wider(names_from = year, values_from = spend) |>
    group_by(week_index) |>
    mutate(
      sector_baseline = sum(`2023`, na.rm = TRUE),
      contribution_pp = (`2024` - `2023`) / sector_baseline * 100
    ) |>
    arrange(week_index, desc(abs(contribution_pp))) |>
    group_by(week_index) |>
    summarise(
      top_contributors = paste(
        head(aggregate_reported, 3),
        sprintf("(%+.1fpp)", head(contribution_pp, 3)),
        collapse = "<br/>"
      ),
      .groups = "drop"
    )
})

# In chart:
hc_tooltip(
  useHTML = TRUE,
  formatter = JS(sprintf("
    function() {
      var contributors = %s;
      var week = this.x;
      var yoy = this.y;

      var tooltip = '<b>Week ' + week + '</b><br/>';
      tooltip += 'YoY: <b>' + yoy + '%%</b><br/><br/>';
      tooltip += '<small><b>Top Drivers:</b><br/>' + contributors[week] + '</small>';

      return tooltip;
    }
  ", jsonlite::toJSON(setNames(weekly_contributors()$top_contributors,
                                 weekly_contributors()$week_index))))
)
```

**Recommendation**: Combine both approaches for maximum utility

---

## Implementation Recommendations

Given the detailed approaches above, here's a suggested implementation priority:

**Phase 1 - Quick Wins (1-2 days)**:
1. Item 6: Table formatting improvements (headers, alignment, tooltips)
2. Item 1: Add contribution metrics to tables
3. Item 2: Visual indicators for outliers (color coding + data bars)
4. Item 4: Improve click-to-exclude UI (hover effects, instruction box)

**Phase 2 - Core Analytics (3-5 days)**:
5. Item 3: Before/after comparison (baseline chart + delta KPIs)
6. Item 5: Sector composition (waterfall chart)
7. Item 11: Weekly drill-down capability

**Phase 3 - Enhanced Features (5-7 days)**:
8. Item 7: Merchant comparison view
9. Item 8: Sparklines in tables
10. Items 9, 10, 12, 13: Polish and refinement

Let me know which items you'd like me to expand further or if you'd like implementation code for specific features!
