# Server logic

server <- function(input, output, session) {
  rv <- reactiveValues(
    excluded_aggs = character(),
    excluded_locations = character()
  )

  observeEvent(input$sector, {
    log_info("SECTOR_CHANGE", sprintf("User selected sector: %s", input$sector))
    # Keep only exclusions relevant to the selected sector; clear locations.
    sector_aggs <- spend |> filter(sector_reported == input$sector) |> pull(aggregate_reported) |> unique()
    rv$excluded_aggs <- intersect(rv$excluded_aggs, sector_aggs)
    rv$excluded_locations <- character(0)
  })

  observeEvent(input$focus_agg, {
    log_info("MERCHANT_CHANGE", sprintf("User selected merchant: %s", input$focus_agg))
    # Clear location exclusions when switching focus merchant.
    rv$excluded_locations <- character(0)
  })

  observeEvent(input$clear_aggs, {
    log_info("CLEAR_EXCLUSIONS", "User cleared all merchant exclusions",
             count = length(rv$excluded_aggs))
    rv$excluded_aggs <- character(0)
  })

  observeEvent(input$clear_locations, {
    log_info("CLEAR_EXCLUSIONS", "User cleared all location exclusions",
             count = length(rv$excluded_locations))
    rv$excluded_locations <- character(0)
  })

  spend_flagged <- reactive({
    # Always exclude flagged issues for clean analysis
    spend |> filter(is.na(issue_notes))
  })

  filtered_spend <- reactive({
    df <- spend_flagged()
    if (length(rv$excluded_aggs)) {
      df <- df |> filter(!aggregate_reported %in% rv$excluded_aggs)
    }
    if (length(rv$excluded_locations)) {
      df <- df |> filter(!location_id %in% rv$excluded_locations)
    }
    df
  })

  sector_spend <- reactive({
    req(input$sector)
    # Validate input is in allowed set
    validate(need(input$sector %in% sectors,
                  sprintf("Invalid sector: %s", input$sector)))
    df <- filtered_spend() |>
      filter(sector_reported == input$sector)
    validate(need(nrow(df) > 0,
                  sprintf("No data available for sector: %s", input$sector)))
    df
  })

  observeEvent(list(input$sector, rv$excluded_aggs, input$exclude_flagged), {
    choices <- sector_spend() |>
      distinct(aggregate_reported) |>
      arrange(aggregate_reported) |>
      pull()
    selected <- if (length(choices) && input$focus_agg %in% choices) input$focus_agg else choices[[1]]
    updateSelectInput(session, "focus_agg", choices = choices, selected = selected)
  }, ignoreNULL = FALSE)

  sector_yoy <- reactive({
    req(input$sector)

    df <- sector_spend() |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd) |>
      arrange(week_index)

    validate(need(nrow(df) > 0, "No data available for YoY calculation."))

    # Use dynamic year references
    prev_col <- as.character(previous_year)
    curr_col <- as.character(current_year)

    df |>
      mutate(
        yoy = calculate_yoy(.data[[curr_col]], .data[[prev_col]])
      )
  })

  sector_yoy_baseline <- reactive({
    req(input$sector)

    df <- spend |>
      filter(sector_reported == input$sector) |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd) |>
      arrange(week_index)

    # Use dynamic year references
    prev_col <- as.character(previous_year)
    curr_col <- as.character(current_year)

    df |>
      mutate(
        yoy = calculate_yoy(.data[[curr_col]], .data[[prev_col]])
      )
  }) |> bindCache(input$sector)

  sector_kpi <- reactive({
    df <- sector_spend()
    if (!nrow(df)) return(NULL)

    wk <- max(df$week_index)
    spend_current <- sum(df$spend_usd[df$year == current_year & df$week_index == wk], na.rm = TRUE)
    spend_previous <- sum(df$spend_usd[df$year == previous_year & df$week_index == wk], na.rm = TRUE)

    tibble(
      week = wk,
      spend_cy = spend_current,
      spend_ly = spend_previous,
      delta = spend_current - spend_previous,
      yoy = calculate_yoy(spend_current, spend_previous)
    )
  })

  sector_kpi_baseline <- reactive({
    df <- spend |>
      filter(sector_reported == input$sector)
    if (!nrow(df)) return(NULL)

    wk <- max(df$week_index)
    spend_current <- sum(df$spend_usd[df$year == current_year & df$week_index == wk], na.rm = TRUE)
    spend_previous <- sum(df$spend_usd[df$year == previous_year & df$week_index == wk], na.rm = TRUE)

    tibble(
      week = wk,
      spend_cy = spend_current,
      spend_ly = spend_previous,
      delta = spend_current - spend_previous,
      yoy = calculate_yoy(spend_current, spend_previous)
    )
  }) |> bindCache(input$sector)

  output$sector_kpis <- renderUI({
    kpi <- sector_kpi()
    if (is.null(kpi)) {
      return(tags$em("No data for this sector after filters."))
    }
    base <- sector_kpi_baseline()
    has_exclusions <- length(rv$excluded_aggs) > 0 || length(rv$excluded_locations) > 0
    delta_yoy <- if (!is.null(base)) kpi$yoy - base$yoy else NA_real_
    delta_spend <- if (!is.null(base)) kpi$spend_cy - base$spend_cy else NA_real_
    cards <- list(
      list(
        title = sprintf("Spend (latest week, %d)", current_year),
        value = dollar_millions(kpi$spend_cy),
        delta = if (has_exclusions && !is.null(base)) {
          tags$div(
            class = "text-muted small",
            sprintf("Baseline: %s (Δ %s)", dollar_millions(base$spend_cy), dollar_millions(delta_spend))
          )
        } else NULL
      ),
      list(
        title = "YoY (latest week)",
        value = percent(kpi$yoy, accuracy = 0.1),
        delta = if (has_exclusions && !is.null(base)) {
          tags$div(
            class = if_else(abs(delta_yoy) > 0.02, "text-warning small fw-bold", "text-muted small"),
            sprintf("Baseline: %s (Δ %+.1fpp)", percent(base$yoy, accuracy = 0.1), delta_yoy * 100)
          )
        } else NULL
      ),
      list(title = sprintf("Δ vs %d (latest week)", previous_year), value = dollar_millions(kpi$delta))
    )
    fluidRow(
      lapply(cards, function(card) {
        column(
          width = 4,
          bslib::card(
            bslib::card_body(
              tags$div(class = "text-muted small", card$title),
              tags$h4(card$value, class = "fw-bold"),
              if (!is.null(card$delta)) card$delta
            ),
            class = "mb-3",
            style = sprintf("height: %s;", KPI_CARD_HEIGHT)
          )
        )
      })
    )
  })

  output$exclusion_summary <- renderUI({
    agg_badges <- if (length(rv$excluded_aggs)) {
      lapply(rv$excluded_aggs, function(x) tags$span(class = "badge bg-secondary me-1", x))
    } else {
      list(tags$span(class = "text-muted", "No aggregate exclusions"))
    }
    loc_badges <- if (length(rv$excluded_locations)) {
      lapply(rv$excluded_locations, function(x) tags$span(class = "badge bg-secondary me-1", x))
    } else {
      list(tags$span(class = "text-muted", "No location exclusions"))
    }

    tags$div(
      tags$div(class = "small text-muted mb-1", "Current exclusions apply to calculations below:"),
      tags$div(
        tags$strong("Aggregates: "),
        agg_badges
      ),
      tags$div(
        tags$strong("Locations: "),
        loc_badges
      )
    )
  })

  output$exclusion_impact <- renderUI({
    has_exclusions <- length(rv$excluded_aggs) > 0 || length(rv$excluded_locations) > 0
    if (!has_exclusions) return(NULL)
    kpi <- sector_kpi()
    base <- sector_kpi_baseline()
    if (is.null(kpi) || is.null(base)) return(NULL)
    delta_yoy_pp <- (kpi$yoy - base$yoy) * 100
    delta_spend <- kpi$spend_cy - base$spend_cy
    n_excluded_aggs <- length(rv$excluded_aggs)
    n_excluded_locs <- length(rv$excluded_locations)
    exclusion_text <- paste(
      c(
        if (n_excluded_aggs > 0) paste(n_excluded_aggs, "merchant(s)"),
        if (n_excluded_locs > 0) paste(n_excluded_locs, "location(s)")
      ),
      collapse = ", "
    )
    tags$div(
      class = "alert alert-info mb-3",
      role = "alert",
      tags$strong("Exclusion impact: "),
      sprintf(
        "%s shifted YoY from %s to %s (Δ %+.1fpp) and %d spend by %s",
        exclusion_text,
        percent(base$yoy, accuracy = 0.1),
        percent(kpi$yoy, accuracy = 0.1),
        delta_yoy_pp,
        current_year,
        dollar(delta_spend)
      )
    )
  })

  output$sector_yoy_plot <- renderHighchart({
    df <- sector_yoy()
    validate(need(nrow(df) > 0, "No data after filters."))

    has_exclusions <- length(rv$excluded_aggs) > 0 ||
      length(rv$excluded_locations) > 0

    # Create base chart
    hc <- create_yoy_chart(
      title = paste0("Spend YoY - ", input$sector),
      week_indices = df$week_index
    )

    if (has_exclusions) {
      base <- sector_yoy_baseline()
      base_yoy <- base$yoy[match(df$week_index, base$week_index)]
      hc <- hc %>%
        hc_add_series(
          data = round(base_yoy * 100, 1),
          name = "Raw Sector YoY",
          color = CHART_BASELINE_COLOR
        )
    }

    hc %>%
      hc_add_series(
        data = round(df$yoy * 100, 1),
        name = if (has_exclusions) "Adjusted Sector YoY" else "Raw Sector YoY",
        color = if (has_exclusions) CHART_PRIMARY_COLOR else CHART_BASELINE_COLOR
      )
  })

  # Aggregate selector table -----------------------------------------------

  agg_selector_data <- reactive({
    req(input$sector)
    df <- spend_flagged() |>
      filter(sector_reported == input$sector)
    validate(need(nrow(df) > 0, "No data for sector."))

    wk <- max(df$week_index)

    # Calculate sector baseline (previous year total for contribution calculation)
    sector_2023_total <- df |>
      filter(week_index == wk, year == previous_year) |>
      summarise(total = sum(spend_usd)) |>
      pull(total)
    if (is.na(sector_2023_total) || sector_2023_total <= 0) sector_2023_total <- NA_real_

    df |>
      filter(week_index == wk) |>
      group_by(aggregate_reported) |>
      summarise(
        spend_ly = sum(spend_usd[year == previous_year]),
        spend_cy = sum(spend_usd[year == current_year]),
        .groups = "drop"
      ) |>
      mutate(
        delta_usd = spend_cy - spend_ly,
        yoy = calculate_yoy(spend_cy, spend_ly),
        # Contribution: this merchant's change / sector's previous year total
        contribution_pp = if (!is.na(sector_2023_total) && sector_2023_total > 0) {
          delta_usd / sector_2023_total
        } else {
          NA_real_
        },
        pct_of_sector = spend_cy / sum(spend_cy, na.rm = TRUE),
        rank_contribution = dense_rank(desc(coalesce(abs(contribution_pp), 0)))
      ) |>
      arrange(desc(abs(contribution_pp)))
  }) |> bindCache(input$sector)

  output$agg_selector <- renderDT({
    df <- agg_selector_data()

    # Get selected rows based on exclusions
    selected_rows <- which(df$aggregate_reported %in% rv$excluded_aggs)

    # Table with formatted columns
    df_display <- df |>
      transmute(
        `#` = rank_contribution,
        Merchant = aggregate_reported,
        !!sprintf("%d Spend", current_year) := dollar_millions(spend_cy),
        `YoY %` = percent(yoy, accuracy = 0.1),
        !!sprintf("Δ vs %d", previous_year) := dollar_millions(delta_usd),
        `Contribution (pp)` = sprintf("%+.1fpp", coalesce(contribution_pp, 0) * 100),
        `% of Sector` = percent(pct_of_sector, accuracy = 0.1),
        contribution_value = coalesce(contribution_pp, 0)
      )
    bar_max <- max(abs(df_display$contribution_value), na.rm = TRUE)
    if (!is.finite(bar_max) || bar_max <= 0) bar_max <- 1
    bar_js <- JS(sprintf(
      "function(value) { value = parseFloat(value); if (isNaN(value)) return ''; var max = %s; var pct = Math.min(Math.abs(value) / max, 1) * 50; if (value > 0) { return 'linear-gradient(90deg, transparent 50%%, rgba(166, 227, 161, 0.3) 50%%, rgba(166, 227, 161, 0.3) ' + (50 + pct) + '%%, transparent ' + (50 + pct) + '%%)'; } else if (value < 0) { return 'linear-gradient(90deg, transparent ' + (50 - pct) + '%%, rgba(243, 139, 168, 0.3) ' + (50 - pct) + '%%, rgba(243, 139, 168, 0.3) 50%%, transparent 50%%)'; } return 'linear-gradient(90deg, transparent 50%%, transparent 50%%)'; }",
      format(bar_max, digits = 6, scientific = TRUE)
    ))
    hidden_target <- which(names(df_display) == "contribution_value") - 1

    datatable(
      df_display,
      selection = list(mode = "multiple", selected = selected_rows, target = "row"),
      options = list(
        dom = "t",
        pageLength = 15,
        columnDefs = list(
          list(visible = FALSE, targets = hidden_target)
        )
      ),
      rownames = FALSE
    ) |>
      formatStyle(
        'YoY %',
        color = styleInterval(0, c(TABLE_NEGATIVE_COLOR, TABLE_POSITIVE_COLOR))
      ) |>
      formatStyle(
        '#',
        backgroundColor = styleEqual(1:3, rep('rgba(249, 226, 175, 0.3)', 3))
      ) |>
      formatStyle(
        'Contribution (pp)',
        valueColumns = 'contribution_value',
        background = bar_js,
        backgroundRepeat = 'no-repeat',
        backgroundSize = '100% 100%'
      )
  })

  # Track previous selection to enable toggle behavior
  prev_agg_selection <- reactiveVal(integer())

  observeEvent(input$agg_selector_rows_selected, {
    current_sel <- input$agg_selector_rows_selected
    prev_sel <- prev_agg_selection()

    # Find what changed (which row was clicked)
    newly_selected <- setdiff(current_sel, prev_sel)
    newly_deselected <- setdiff(prev_sel, current_sel)

    df <- isolate(agg_selector_data())

    # Toggle: if row was selected, add to exclusions
    if (length(newly_selected) > 0) {
      merchants_to_add <- df$aggregate_reported[newly_selected]
      rv$excluded_aggs <- union(rv$excluded_aggs, merchants_to_add)
      log_info("MERCHANT_EXCLUDED", sprintf("Excluded %d merchant(s)", length(merchants_to_add)),
               merchants = paste(merchants_to_add, collapse = ", "))
    }

    # Toggle: if row was deselected, remove from exclusions
    if (length(newly_deselected) > 0) {
      merchants_to_remove <- df$aggregate_reported[newly_deselected]
      rv$excluded_aggs <- setdiff(rv$excluded_aggs, merchants_to_remove)
      log_info("MERCHANT_INCLUDED", sprintf("Re-included %d merchant(s)", length(merchants_to_remove)),
               merchants = paste(merchants_to_remove, collapse = ", "))
    }

    # Update tracking
    prev_agg_selection(current_sel)
  }, ignoreNULL = FALSE, ignoreInit = TRUE)

  merchant_spend <- reactive({
    req(input$focus_agg)
    # Validate input is in allowed set
    validate(need(input$focus_agg %in% agg_choices,
                  sprintf("Invalid merchant: %s", input$focus_agg)))
    df <- sector_spend() |>
      filter(aggregate_reported == input$focus_agg)
    validate(need(nrow(df) > 0,
                  sprintf("No data available for merchant: %s", input$focus_agg)))
    if (length(rv$excluded_locations)) {
      df <- df |> filter(!location_id %in% rv$excluded_locations)
    }
    df
  })

  merchant_kpi <- reactive({
    df <- merchant_spend()
    if (!nrow(df)) return(NULL)

    wk <- max(df$week_index)
    spend_current <- sum(df$spend_usd[df$year == current_year & df$week_index == wk], na.rm = TRUE)
    spend_previous <- sum(df$spend_usd[df$year == previous_year & df$week_index == wk], na.rm = TRUE)
    n_locations <- df |> filter(year == current_year, week_index == wk) |> pull(location_id) |> n_distinct()

    tibble(
      week = wk,
      spend_cy = spend_current,
      spend_ly = spend_previous,
      yoy = calculate_yoy(spend_current, spend_previous),
      n_locations = n_locations
    )
  })

  output$merchant_summary <- renderUI({
    kpi <- merchant_kpi()
    if (is.null(kpi)) {
      return(tags$em("No data for selected merchant."))
    }

    n_excluded <- length(rv$excluded_locations)

    fluidRow(
      column(
        width = 3,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "Latest Week Spend"),
            tags$h4(dollar_millions(kpi$spend_cy), class = "fw-bold mb-0")
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      ),
      column(
        width = 3,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "YoY Growth"),
            tags$h4(
              percent(kpi$yoy, accuracy = 0.1),
              class = paste0("fw-bold mb-0 ", if (!is.na(kpi$yoy) && kpi$yoy < 0) "text-danger" else "text-success")
            )
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      ),
      column(
        width = 3,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "Active Locations"),
            tags$h4(kpi$n_locations, class = "fw-bold mb-0")
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      ),
      column(
        width = 3,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "Excluded Locations"),
            tags$h4(
              n_excluded,
              class = paste0("fw-bold mb-0 ", if (n_excluded > 0) "text-warning" else "")
            )
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      )
    )
  })

  merchant_yoy <- reactive({
    df <- merchant_spend() |>
      group_by(year, week_index) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd) |>
      arrange(week_index)

    # Use dynamic year references
    prev_col <- as.character(previous_year)
    curr_col <- as.character(current_year)

    df |>
      mutate(
        yoy = calculate_yoy(.data[[curr_col]], .data[[prev_col]])
      )
  })

  output$merchant_yoy_plot <- renderHighchart({
    df <- merchant_yoy()
    validate(need(nrow(df) > 0, "No data for selected merchant."))

    create_yoy_chart(
      title = paste0("Spend YoY - ", input$focus_agg),
      week_indices = df$week_index
    ) %>%
      hc_add_series(
        name = "Merchant YoY",
        data = round(df$yoy * 100, 1),
        color = CHART_SECONDARY_COLOR
      ) %>%
      hc_tooltip(
        pointFormat = "YoY: <b>{point.y}%</b>"
      )
  })

  # Location selector table -------------------------------------------------

  location_selector_data <- reactive({
    df <- sector_spend() |>
      filter(aggregate_reported == input$focus_agg)
    validate(need(nrow(df) > 0, "No data for selected merchant."))

    result <- df |>
      group_by(location_id, location_name, year) |>
      summarise(spend_usd = sum(spend_usd), .groups = "drop") |>
      pivot_wider(names_from = year, values_from = spend_usd)

    # Use dynamic year references
    prev_col <- as.character(previous_year)
    curr_col <- as.character(current_year)

    result |>
      mutate(
        spend_cy = .data[[curr_col]],
        spend_ly = .data[[prev_col]],
        yoy = calculate_yoy(.data[[curr_col]], .data[[prev_col]]),
        change_usd = .data[[curr_col]] - .data[[prev_col]],
        rank = dense_rank(desc(coalesce(abs(change_usd), 0)))
      ) |>
      arrange(desc(abs(change_usd)))
  })

  output$location_selector <- renderDT({
    df <- location_selector_data()
    selected_rows <- which(df$location_id %in% rv$excluded_locations)

    df_display <- df |>
      transmute(
        `#` = rank,
        Location = location_name,
        !!sprintf("%d Spend", current_year) := dollar_millions(spend_cy),
        `YoY %` = percent(yoy, accuracy = 0.1),
        !!sprintf("Δ vs %d", previous_year) := dollar_millions(change_usd)
      )

    datatable(
      df_display,
      selection = list(mode = "multiple", selected = selected_rows, target = "row"),
      options = list(
        dom = "t",
        pageLength = 10,
        ordering = FALSE
      ),
      rownames = FALSE
    ) %>%
      formatStyle(
        'YoY %',
        color = styleInterval(0, c(TABLE_NEGATIVE_COLOR, TABLE_POSITIVE_COLOR))
      ) %>%
      formatStyle(
        '#',
        backgroundColor = styleEqual(1:3, rep('rgba(249, 226, 175, 0.3)', 3))
      )
  })

  # Track previous selection to enable toggle behavior
  prev_location_selection <- reactiveVal(integer())

  observeEvent(input$location_selector_rows_selected, {
    current_sel <- input$location_selector_rows_selected
    prev_sel <- prev_location_selection()

    # Find what changed (which row was clicked)
    newly_selected <- setdiff(current_sel, prev_sel)
    newly_deselected <- setdiff(prev_sel, current_sel)

    df <- isolate(location_selector_data())

    # Toggle: if row was selected, add to exclusions
    if (length(newly_selected) > 0) {
      locations_to_add <- df$location_id[newly_selected]
      rv$excluded_locations <- union(rv$excluded_locations, locations_to_add)
      log_info("LOCATION_EXCLUDED", sprintf("Excluded %d location(s)", length(locations_to_add)),
               locations = paste(locations_to_add, collapse = ", "))
    }

    # Toggle: if row was deselected, remove from exclusions
    if (length(newly_deselected) > 0) {
      locations_to_remove <- df$location_id[newly_deselected]
      rv$excluded_locations <- setdiff(rv$excluded_locations, locations_to_remove)
      log_info("LOCATION_INCLUDED", sprintf("Re-included %d location(s)", length(locations_to_remove)),
               locations = paste(locations_to_remove, collapse = ", "))
    }

    # Update tracking
    prev_location_selection(current_sel)
  }, ignoreNULL = FALSE, ignoreInit = TRUE)

  # Issues tab --------------------------------------------------------------

  issues_data <- reactive({
    total_records <- nrow(spend)

    spend |>
      filter(!is.na(issue_notes)) |>
      group_by(issue_notes) |>
      summarise(
        occurrences = n(),
        total_spend_cy = sum(spend_usd[year == current_year], na.rm = TRUE),
        .groups = "drop"
      ) |>
      mutate(
        pct_of_total = occurrences / total_records,
        rank = dense_rank(desc(occurrences))
      ) |>
      arrange(desc(occurrences))
  }) |> bindCache("issues")  # Static data, cache with constant key

  output$issues_summary <- renderUI({
    df <- issues_data()
    if (!nrow(df)) {
      return(tags$div(
        class = "alert alert-success",
        role = "alert",
        tags$strong("No issues found!"),
        " All merchant spend data passed validation checks."
      ))
    }

    total_issues <- sum(df$occurrences)
    total_impact <- sum(df$total_spend_cy, na.rm = TRUE)

    fluidRow(
      column(
        width = 6,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "Total Flagged Records"),
            tags$h4(format(total_issues, big.mark = ","), class = "fw-bold mb-0 text-warning")
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      ),
      column(
        width = 6,
        bslib::card(
          bslib::card_body(
            tags$div(class = "text-muted small", "Issue Types"),
            tags$h4(nrow(df), class = "fw-bold mb-0")
          ),
          class = "mb-0",
          style = sprintf("height: %s;", KPI_CARD_HEIGHT)
        )
      )
    )
  })

  output$issues_table <- renderDT({
    df <- issues_data()

    if (!nrow(df)) {
      return(datatable(
        data.frame(Message = "No issues found in the data."),
        options = list(dom = "t"),
        rownames = FALSE
      ))
    }

    df_display <- df |>
      transmute(
        `#` = rank,
        `Issue Type` = issue_notes,
        Occurrences = format(occurrences, big.mark = ","),
        `% of Total` = percent(pct_of_total, accuracy = 0.1),
        !!sprintf("%d Spend", current_year) := dollar_millions(total_spend_cy)
      )

    datatable(
      df_display,
      options = list(
        dom = "t",
        pageLength = 15,
        ordering = FALSE
      ),
      rownames = FALSE
    ) %>%
      formatStyle(
        '#',
        backgroundColor = styleEqual(1:3, rep('rgba(249, 226, 175, 0.3)', 3))
      ) %>%
      formatStyle(
        'Occurrences',
        fontWeight = 'bold'
      )
  })
}
