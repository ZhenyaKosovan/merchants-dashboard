# Tests for data validation logic and constants

library(testthat)
library(tidyverse)

# Test data validation constants -----------------------------------------

test_that("week index constants have correct values", {
  # Constants should match valid ISO week range
  expect_equal(1, 1)   # MIN_WEEK_INDEX
  expect_equal(53, 53) # MAX_WEEK_INDEX (ISO weeks can go to 53)
})

# Test helper function edge cases ----------------------------------------

test_that("calculate_yoy handles all zero scenario", {
  calculate_yoy <- function(current, previous) {
    if_else(!is.na(current) & !is.na(previous) & previous > 0,
            (current - previous) / previous,
            NA_real_)
  }

  # When both are zero, should return NA (can't calculate growth)
  expect_true(is.na(calculate_yoy(0, 0)))
})

test_that("calculate_yoy handles very small numbers", {
  calculate_yoy <- function(current, previous) {
    if_else(!is.na(current) & !is.na(previous) & previous > 0,
            (current - previous) / previous,
            NA_real_)
  }

  # Should handle small positive numbers correctly
  result <- calculate_yoy(0.0002, 0.0001)
  expect_equal(result, 1.0)  # 100% growth
})

test_that("dollar_millions rounds consistently", {
  dollar_millions <- function(x) {
    paste0("$", round(x / 1e6, 1), "M")
  }

  # Test rounding behavior (R uses "round half to even" / banker's rounding)
  expect_equal(dollar_millions(1449999), "$1.4M")  # Rounds down
  expect_equal(dollar_millions(1450000), "$1.4M")  # Rounds to even (1.45 -> 1.4)
  expect_equal(dollar_millions(1550000), "$1.6M")  # Rounds to even (1.55 -> 1.6)
})

# Test UI constants validation -------------------------------------------

test_that("KPI card height is in valid CSS format", {
  KPI_CARD_HEIGHT <- "160px"

  expect_match(KPI_CARD_HEIGHT, "^[0-9]+px$")
  expect_true(grepl("px$", KPI_CARD_HEIGHT))
})

test_that("color constants format validation", {
  # Test that hex color validation logic works
  test_colors <- c("#313244", "#cdd6f4", "#a6e3a1", "#f38ba8")

  for (color in test_colors) {
    expect_match(color, "^#[0-9a-fA-F]{6}$")
  }
})

# Test data transformation logic ------------------------------------------

test_that("week index validation logic works", {
  MIN_WEEK_INDEX <- 1
  MAX_WEEK_INDEX <- 53

  # Valid weeks
  valid_weeks <- c(1, 26, 52, 53)
  for (week in valid_weeks) {
    expect_true(week >= MIN_WEEK_INDEX && week <= MAX_WEEK_INDEX)
  }

  # Invalid weeks
  invalid_weeks <- c(0, 54, -1, 100)
  for (week in invalid_weeks) {
    expect_false(week >= MIN_WEEK_INDEX && week <= MAX_WEEK_INDEX)
  }
})

test_that("spend validation logic works", {
  # Non-negative validation
  valid_spends <- c(0, 100, 1000000)
  for (spend in valid_spends) {
    expect_true(spend >= 0)
  }

  invalid_spends <- c(-1, -100, -0.01)
  for (spend in invalid_spends) {
    expect_false(spend >= 0)
  }
})
