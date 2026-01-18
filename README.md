# Merchant Monitoring Dashboard

An interactive Shiny dashboard for analyzing Year-over-Year (YoY) spend patterns across merchant sectors with the ability to identify and exclude outliers for cleaner analysis.

## Purpose

This dashboard helps data scientists and analysts:
- Monitor merchant spend trends across sectors (Restaurants, Grocery, etc.)
- Identify which specific merchants or locations drive YoY changes
- Exclude problematic data points to understand underlying trends
- Investigate data quality issues flagged during QC

## How It Works

### Data Flow

1. **Data Source**: Synthetic merchant spend data (`data/merchant_spend.csv`) containing:
   - Weekly spend amounts for 2023 and 2024
   - Hierarchical structure: Sector → Aggregate Merchant → Individual Locations
   - Data quality flags for known issues

2. **Automatic Filtering**:
   - Flagged data quality issues are **automatically excluded** from all analysis
   - Ensures clean baseline for YoY calculations
   - Flagged records remain visible in the Issues tab for review

3. **Interactive Exclusions**:
   - Users can click table rows to **toggle exclusion** of specific merchants or locations
   - Metrics recalculate instantly to show impact
   - Charts compare baseline (raw) vs adjusted (filtered) YoY trends

### Application Architecture

```
app.R                    # Entry point
├── R/global.R          # Data loading, theme, helper functions
├── R/ui.R              # UI definition with 3 tabs
└── R/server.R          # Reactive logic and calculations
```

**Reactive Data Pipeline**:
```
spend (raw data)
  ↓
spend_flagged() → Excludes data quality issues
  ↓
filtered_spend() → Applies user exclusions (merchants/locations)
  ↓
sector_spend() → Filters by selected sector
  ↓
Aggregations → KPIs, YoY calculations, table data
  ↓
Outputs → Charts, tables, summary cards
```

## User Interface

### Tab 1: Sector Overview

**Purpose**: Analyze sector-level YoY trends and identify key merchant drivers.

**Features**:
- **Sector Selector**: Choose sector (Restaurant, Grocery, etc.) at top of page
- **KPI Cards**: Show latest week metrics:
  - Total Spend (in millions)
  - YoY % Growth
  - Δ vs 2023 (absolute change)
  - When exclusions are active: Shows baseline comparison
- **YoY Chart**: Line chart showing spend growth over time
  - Grey line: Raw Sector YoY (baseline)
  - Blue line: Adjusted Sector YoY (appears when you exclude merchants)
  - Legend in top-left corner
- **Merchants Table**: Sortable table showing:
  - Rank by contribution to YoY change
  - 2024 Spend (in millions)
  - YoY % (color-coded: red = decline, green = growth)
  - Δ vs 2023 (absolute change in millions)
  - Contribution (pp): How much this merchant contributed to sector's total YoY change
  - % of Sector: This merchant's share of sector spend
  - **Top 3 merchants highlighted in yellow**

**Interaction**:
- Click any merchant row to exclude/include it
- Click again to toggle back
- Chart and metrics update instantly
- "Clear exclusions" link to reset

### Tab 2: Merchant Detail

**Purpose**: Drill down into individual merchant performance across locations.

**Features**:
- **Merchant Selector**: Choose specific merchant to analyze
- **Summary Cards**: Show merchant-level metrics:
  - Latest Week Spend
  - YoY Growth (color-coded)
  - Active Locations count
  - Excluded Locations count (warning color if > 0)
- **YoY Chart**: Merchant's trend over time (teal line)
- **Locations Table**: All locations for selected merchant
  - Rank by absolute YoY change
  - 2024 Spend (in millions)
  - YoY %
  - Δ vs 2023
  - **Top 3 locations highlighted**

**Interaction**:
- Click location rows to exclude/include
- Immediately see impact on merchant-level metrics
- Helps identify which specific locations are causing anomalies

### Tab 3: Issues

**Purpose**: Review data quality problems identified during QC.

**Features**:
- **Summary Cards**:
  - Total Flagged Records count (warning color)
  - Number of distinct issue types
- **Issues Table**: Breakdown by issue type
  - Issue description
  - Number of occurrences
  - % of total records affected
  - 2024 Spend impact (in millions)
  - **Top 3 issues highlighted**

**Note**: Flagged records are automatically excluded from analysis in other tabs.

## Key Features

### 1. Toggle Exclusion System
- **One click to exclude**, second click to re-include
- Visual feedback: Selected rows highlighted in red with left border
- Hover states for better interactivity
- Works independently for merchants and locations

### 2. Real-time Metric Updates
All metrics recalculate instantly when you exclude/include data:
- KPI cards show before/after comparison
- Charts overlay baseline vs adjusted trends
- Tables re-sort based on new calculations

### 3. Contribution Analysis
The dashboard calculates how much each merchant contributes to the sector's total YoY change:
- **Contribution (pp)** = (Merchant's 2024 Spend - Merchant's 2023 Spend) / Sector's 2023 Spend
- Helps identify which merchants are driving the sector's overall growth/decline
- Ranked by absolute contribution to highlight biggest drivers

### 4. Clean Data by Default
- Data quality issues are automatically excluded
- Ensures analysis starts with clean baseline
- Issues remain visible in dedicated tab for transparency

### 5. Catppuccin Mocha Dark Theme
- Professional dark color scheme
- High contrast for readability
- Consistent color coding:
  - Red: Negative YoY
  - Green: Positive YoY
  - Yellow: Top 3 highlights
  - Blue: Primary data series
  - Grey: Baseline reference

## Running the App

### Start the Dashboard

From `merchants-dashboard/` directory:

```bash
Rscript -e "shiny::runApp('.', host='127.0.0.1', port=4623)"
```

Then open `http://127.0.0.1:4623` in your browser.

### Dependencies

Install required R packages:

```r
install.packages(c(
  "shiny",
  "bslib",
  "tidyverse",
  "lubridate",
  "highcharter",
  "scales",
  "DT"
))
```

## Project Structure

```
merchants-dashboard/
├── app.R                           # Application entry point
├── data/
│   └── merchant_spend.csv          # Synthetic merchant data
├── notebooks/
│   └── merchant_spend_yoy.qmd      # Exploratory analysis
└── R/
    ├── global.R                    # Data loading, theme, helpers
    ├── ui.R                        # User interface definition
    ├── server.R                    # Server logic and reactivity
    └── data_generation.R           # Script to generate synthetic data
```

## Typical Workflow

1. **Select a Sector**: Choose Restaurant, Grocery, etc. from the top dropdown

2. **Review Sector Overview**:
   - Check the YoY chart for unusual spikes or drops
   - Look at the merchants table to see which merchants contributed most

3. **Exclude Outliers**:
   - Click on merchants with suspicious patterns (e.g., extreme YoY changes)
   - Watch the chart update to show adjusted trend
   - Check KPI cards to see impact of exclusions

4. **Drill Down to Locations**:
   - Switch to "Merchant detail" tab
   - Select a problematic merchant
   - Review location-level data
   - Exclude specific locations causing issues

5. **Check Data Quality**:
   - Switch to "Issues" tab
   - Review flagged problems
   - Understand what data was automatically excluded

6. **Export Findings**:
   - Share cleaned YoY numbers (adjusted values)
   - Document which merchants/locations were excluded and why
   - Use baseline comparison to show impact of outlier removal

## Technical Notes

- **Values in Millions**: All dollar amounts displayed as "$X.XM" for readability
- **Week-based Data**: Analysis by week index (1-52)
- **Persistent State**: Exclusions maintained when switching tabs
- **Sector-scoped Exclusions**: Changing sectors resets location exclusions, keeps relevant merchant exclusions
- **Baseline Always Available**: Raw data baseline shown whenever exclusions are active
