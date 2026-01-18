# Logging Guide

## Overview

The Merchants Dashboard includes comprehensive logging to track user actions and debug production issues.

## Enabling Logging

### Method 1: Environment Variable
```bash
# Start app with logging enabled
SHINY_LOG=TRUE Rscript -e "shiny::runApp('.', host='127.0.0.1', port=4623)"
```

### Method 2: R Option
```r
# Enable logging in R session
options(app.logging = TRUE)
shiny::runApp('.', host='127.0.0.1', port=4623)
```

## Log Format

Logs are written to stderr in the following format:
```
[TIMESTAMP] [LEVEL] ACTION: Details (key=value, ...)
```

**Components:**
- **TIMESTAMP**: `YYYY-MM-DD HH:MM:SS` format
- **LEVEL**: INFO, WARN, or ERROR
- **ACTION**: Descriptive action name (e.g., SECTOR_CHANGE, DATA_LOAD)
- **Details**: Human-readable description
- **Extra info**: Optional key=value pairs in parentheses

## Logged Events

### Data Loading
```
[2024-12-15 10:30:15] [INFO] DATA_LOAD: Merchant spend data loaded successfully (rows=52416, sectors=3, merchants=24, years=2023,2024)
```

### User Navigation
```
[2024-12-15 10:30:22] [INFO] SECTOR_CHANGE: User selected sector: Restaurant
[2024-12-15 10:30:45] [INFO] MERCHANT_CHANGE: User selected merchant: QuickChow
```

### Exclusion Actions
```
[2024-12-15 10:30:35] [INFO] MERCHANT_EXCLUDED: Excluded 2 merchant(s) (merchants=Urban Bites, QuickChow)
[2024-12-15 10:30:50] [INFO] MERCHANT_INCLUDED: Re-included 1 merchant(s) (merchants=Urban Bites)
[2024-12-15 10:31:05] [INFO] LOCATION_EXCLUDED: Excluded 3 location(s) (locations=AG02-L1, AG06-L2, AG08-L3)
```

### Clear Actions
```
[2024-12-15 10:31:20] [INFO] CLEAR_EXCLUSIONS: User cleared all merchant exclusions (count=2)
[2024-12-15 10:31:25] [INFO] CLEAR_EXCLUSIONS: User cleared all location exclusions (count=3)
```

## Logging API

### Log Functions

```r
# Information logs (default level)
log_info("ACTION_NAME", "Descriptive message", param1 = value1, param2 = value2)

# Warning logs
log_warning("WARNING_NAME", "What went wrong", error_code = 123)

# Error logs
log_error("ERROR_NAME", "Error description", stack_trace = trace)
```

### Example Usage

```r
# Log with extra parameters
log_info("CALCULATION_COMPLETE",
         "YoY calculation finished",
         sector = "Restaurant",
         merchants_excluded = 5,
         duration_ms = 125)

# Output:
# [2024-12-15 10:35:00] [INFO] CALCULATION_COMPLETE: YoY calculation finished (sector=Restaurant, merchants_excluded=5, duration_ms=125)
```

## Production Deployment

### Redirect logs to file
```bash
# Capture all logs to file
SHINY_LOG=TRUE Rscript -e "shiny::runApp(...)" 2>> app.log

# Capture with rotation
SHINY_LOG=TRUE Rscript -e "shiny::runApp(...)" 2>&1 | tee -a logs/app_$(date +%Y%m%d).log
```

### Monitor logs in real-time
```bash
# Watch log file
tail -f app.log

# Filter for specific events
tail -f app.log | grep "MERCHANT_EXCLUDED"

# Count exclusion events
grep "EXCLUDED" app.log | wc -l
```

## Disable Logging

Logging is disabled by default. It only activates when:
- `SHINY_LOG` environment variable is set to `TRUE`
- OR `app.logging` option is set to `TRUE`

To disable:
```bash
# Don't set environment variable
Rscript -e "shiny::runApp(...)"

# Or explicitly disable
SHINY_LOG=FALSE Rscript -e "shiny::runApp(...)"
```

## Performance Impact

When disabled (default):
- **Zero performance impact** - logging functions return immediately
- **No I/O operations** - nothing is written to disk or stderr
- **Minimal overhead** - single boolean check per log call

When enabled:
- **Minimal impact** - <1ms per log event
- **Asynchronous** - doesn't block UI rendering
- **Efficient** - uses stderr (no file I/O overhead)

## Privacy Considerations

**Logged information:**
- ✅ Sector names (Restaurant, Grocery, etc.)
- ✅ Merchant names (Urban Bites, QuickChow, etc.)
- ✅ Location IDs (AG02-L1, etc.)
- ✅ Action counts and timings

**NOT logged:**
- ❌ User personal information (IP addresses, emails, etc.)
- ❌ Authentication credentials
- ❌ Financial data values (actual spend amounts)
- ❌ Sensitive business metrics

Logs contain only metadata needed for debugging and analytics.
