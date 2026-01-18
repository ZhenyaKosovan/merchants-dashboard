# Synthetic Spend Data

File: `data/merchant_spend.csv`

Weekly panel for 2023–2024 capturing Spend YoY drivers across Grocery and Restaurant sectors, including known data-quality issues for testing.

Columns:
- year, week_index, week_start: weekly calendar aligned for YoY.
- sector_original / aggregate_original: baseline classification.
- sector_reported / aggregate_reported: classification as reported (may change mid-stream).
- aggregate_id: stable aggregate key.
- is_generic: TRUE for generic roll-up merchants.
- location_id, location_name, city, state: location detail.
- spend_usd: weekly spend amount.
- issue_notes: flagged anomalies.

Embedded anomalies:
- Urban Bites reclassified from Restaurant to Grocery starting week 9 of 2024.
- Bay City Grocers location `AG06-L2` moves to Restaurant aggregate Green Spoon from week 12 of 2024.
- QuickChow location `AG02-L1` has an outlier spike in week 8 of 2024.
- Prairie Foods location `AG08-L3` is missing week 6 of 2024 (partial reporting).
