# Synthetic merchant/location data generator
#
# Creates a two-year weekly panel for Restaurant and Grocery sectors with
# aggregate merchants, generic merchants, and known data quality issues that
# affect Spend YoY tracking.

library(tidyverse)
library(lubridate)

set.seed(2024)

# Merchant roster (at least 10 named + generic)
merchants <- tribble(
  ~aggregate_merchant, ~sector,       ~is_generic, ~n_locations,
  "Harvest Market",    "Grocery",     FALSE,       3,
  "QuickChow",         "Restaurant",  FALSE,       3,
  "Urban Bites",       "Restaurant",  FALSE,       3,  # will be reclassified
  "Green Spoon",       "Restaurant",  FALSE,       3,
  "Sunrise Diner",     "Restaurant",  FALSE,       3,
  "Bay City Grocers",  "Grocery",     FALSE,       3,  # location will move
  "Metro Fresh",       "Grocery",     FALSE,       3,
  "Prairie Foods",     "Grocery",     FALSE,       3,
  "Coastal Eats",      "Restaurant",  FALSE,       3,
  "Heartland Grill",   "Restaurant",  FALSE,       3,
  "Indie Restaurants", "Restaurant",  TRUE,        4,
  "Local Grocers",     "Grocery",     TRUE,        4
) |>
  mutate(aggregate_id = str_c("AG", str_pad(row_number(), 2, pad = "0")))

# Location roster
city_state <- tribble(
  ~city,         ~state,
  "Austin",      "TX",
  "Boston",      "MA",
  "Chicago",     "IL",
  "Denver",      "CO",
  "Seattle",     "WA",
  "Atlanta",     "GA",
  "Phoenix",     "AZ",
  "Miami",       "FL",
  "Portland",    "OR",
  "Dallas",      "TX",
  "Houston",     "TX",
  "San Diego",   "CA",
  "Minneapolis", "MN",
  "Philadelphia","PA",
  "Charlotte",   "NC"
)

locations <- merchants |>
  rowwise() |>
  mutate(
    locations = list({
      draws <- sample(nrow(city_state), n_locations, replace = TRUE)
      tibble(
        aggregate_id = aggregate_id,
        aggregate_original = aggregate_merchant,
        sector_original = sector,
        is_generic = is_generic,
        location_id = str_c(aggregate_id, "-L", seq_len(n_locations)),
        city = city_state$city[draws],
        state = city_state$state[draws]
      ) |>
        mutate(location_name = str_c(aggregate_original, " - ", city))
    })
  ) |>
  ungroup() |>
  select(locations) |>
  unnest(locations) |>
  mutate(
    # Base weekly spend varies by sector
    base_spend = if_else(
      sector_original == "Grocery",
      runif(n(), min = 42000, max = 62000),
      runif(n(), min = 22000, max = 36000)
    )
  )

# Weekly calendar (align weeks across years for YoY)
weeks <- crossing(
  year = c(2023, 2024),
  week_index = 1:16
) |>
  mutate(
    week_start = as.Date(if_else(year == 2023, "2023-01-02", "2024-01-01")) +
      weeks(week_index - 1)
  )

# Base panel
spend_panel <- crossing(locations, weeks) |>
  mutate(
    seasonal = 1 + 0.02 * sin(week_index / 2),
    growth = if_else(year == 2024, 1.05, 1),
    spend_usd = base_spend * seasonal * growth * rnorm(n(), mean = 1, sd = 0.07),
    spend_usd = round(pmax(spend_usd, 8000), 0),
    aggregate_reported = aggregate_original,
    sector_reported = sector_original,
    issue_notes = NA_character_
  )

# Helper to append issue notes
add_issue <- function(existing, text, condition) {
  if_else(
    condition,
    if_else(is.na(existing), text, str_c(existing, "; ", text)),
    existing
  )
}

# 1) Aggregate reclassified: Urban Bites moves to Grocery mid-2024
spend_panel <- spend_panel |>
  mutate(
    sector_reported = if_else(
      aggregate_original == "Urban Bites" & year == 2024 & week_index >= 9,
      "Grocery",
      sector_reported
    ),
    issue_notes = add_issue(
      issue_notes,
      "Aggregate reclassified Restaurant->Grocery",
      aggregate_original == "Urban Bites" & year == 2024 & week_index >= 9
    )
  )

# 2) Location shifted to a different aggregate/sector (Bay City Grocers L2 -> Green Spoon)
spend_panel <- spend_panel |>
  mutate(
    aggregate_reported = if_else(
      location_id == "AG06-L2" & year == 2024 & week_index >= 12,
      "Green Spoon",
      aggregate_reported
    ),
    sector_reported = if_else(
      location_id == "AG06-L2" & year == 2024 & week_index >= 12,
      "Restaurant",
      sector_reported
    ),
    issue_notes = add_issue(
      issue_notes,
      "Location moved from Bay City Grocers (Grocery) to Green Spoon (Restaurant)",
      location_id == "AG06-L2" & year == 2024 & week_index >= 12
    )
  )

# 3) Outlier spike: QuickChow L1 anomalous spend in week 8 of 2024
spend_panel <- spend_panel |>
  mutate(
    spend_usd = if_else(
      location_id == "AG02-L1" & year == 2024 & week_index == 8,
      round(spend_usd * 3, 0),
      spend_usd
    ),
    issue_notes = add_issue(
      issue_notes,
      "Outlier spike (possible miscoding) at QuickChow L1 in W08 2024",
      location_id == "AG02-L1" & year == 2024 & week_index == 8
    )
  )

# 4) Missing reporting: Prairie Foods L3 skipped week 6 of 2024
spend_panel <- spend_panel |>
  filter(!(location_id == "AG08-L3" & year == 2024 & week_index == 6)) |>
  mutate(
    issue_notes = add_issue(
      issue_notes,
      "Gap in reporting (week missing)",
      location_id == "AG08-L3" & year == 2024 & week_index %in% 5:7
    )
  )

output_path <- file.path("data", "merchant_spend.csv")
write_csv(
  spend_panel |>
    select(
      year,
      week_index,
      week_start,
      sector_reported,
      sector_original,
      aggregate_reported,
      aggregate_original,
      aggregate_id,
      is_generic,
      location_id,
      location_name,
      city,
      state,
      spend_usd,
      issue_notes
    ),
  output_path
)

message("Wrote synthetic data to: ", output_path)
