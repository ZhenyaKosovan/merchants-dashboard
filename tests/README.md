# Unit Tests

This directory contains unit tests for the Merchants Dashboard application.

## Running Tests

### Run all tests
```r
# From the project root directory
testthat::test_dir("tests/testthat")
```

### Run tests in R console
```r
# Load testthat
library(testthat)

# Run all tests
test_dir("tests/testthat")

# Run a specific test file
test_file("tests/testthat/test-helpers.R")
```

### Run tests from command line
```bash
# From the project root directory
Rscript -e "testthat::test_dir('tests/testthat')"
```

## Test Coverage

### Helper Functions (`test-helpers.R`)
- ✅ `calculate_yoy()` - Tests for positive/negative growth, edge cases (zero, NA, negative values)
- ✅ `dollar_millions()` - Tests for formatting, rounding, large values, edge cases
- ✅ Logging functions - Tests for silent execution when disabled

### Data Validation (`test-data-validation.R`)
- ✅ Constants validation (`MIN_WEEK_INDEX`, `MAX_WEEK_INDEX`)
- ✅ Required columns presence check
- ✅ Data type validation (Date, integer, numeric)
- ✅ Week index range validation
- ✅ Spend value non-negativity check
- ✅ Year detection logic
- ✅ UI constants validation
- ✅ Color code format validation

## Adding New Tests

When adding new helper functions or business logic:

1. Create a new test file: `tests/testthat/test-<feature>.R`
2. Follow the naming convention: `test_that("description", { ... })`
3. Test both normal cases and edge cases
4. Test NA/NULL handling
5. Run tests locally before committing

## Test Structure

```r
test_that("function does what it should", {
  # Arrange: Set up test data
  input <- 100

  # Act: Call the function
  result <- my_function(input)

  # Assert: Check the result
  expect_equal(result, expected_value)
})
```

## Continuous Testing

For development, you can run tests automatically on file changes:

```r
# Install if needed
install.packages("testthat")

# Run in interactive mode
testthat::auto_test("R", "tests/testthat")
```
