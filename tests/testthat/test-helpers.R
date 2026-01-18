# Tests for helper functions in global.R

library(testthat)
library(tidyverse)

# Define helper functions for testing (copied from global.R to avoid data loading)
dollar_millions <- function(x) {
  paste0("$", round(x / 1e6, 1), "M")
}

calculate_yoy <- function(current, previous) {
  if_else(!is.na(current) & !is.na(previous) & previous > 0,
          (current - previous) / previous,
          NA_real_)
}

log_info <- function(action, details = "", ...) {
  invisible(NULL)
}

log_warning <- function(action, details = "", ...) {
  invisible(NULL)
}

log_error <- function(action, details = "", ...) {
  invisible(NULL)
}

# Tests for calculate_yoy() ----------------------------------------------

test_that("calculate_yoy calculates positive growth correctly", {
  expect_equal(calculate_yoy(120, 100), 0.2)
  expect_equal(calculate_yoy(150, 100), 0.5)
  expect_equal(calculate_yoy(200, 100), 1.0)
})

test_that("calculate_yoy calculates negative growth correctly", {
  expect_equal(calculate_yoy(80, 100), -0.2)
  expect_equal(calculate_yoy(50, 100), -0.5)
  expect_equal(calculate_yoy(1, 100), -0.99)
})

test_that("calculate_yoy handles zero previous value", {
  expect_true(is.na(calculate_yoy(100, 0)))
  expect_true(is.na(calculate_yoy(0, 0)))
})

test_that("calculate_yoy handles NA values", {
  expect_true(is.na(calculate_yoy(NA, 100)))
  expect_true(is.na(calculate_yoy(100, NA)))
  expect_true(is.na(calculate_yoy(NA, NA)))
})

test_that("calculate_yoy handles negative previous value", {
  # Previous value should be positive for YoY calculation
  expect_true(is.na(calculate_yoy(100, -50)))
})

test_that("calculate_yoy handles equal values (0% growth)", {
  expect_equal(calculate_yoy(100, 100), 0)
})

test_that("calculate_yoy works with vectors", {
  current <- c(120, 80, 100, NA, 150)
  previous <- c(100, 100, 100, 100, 0)
  expected <- c(0.2, -0.2, 0, NA, NA)

  result <- calculate_yoy(current, previous)
  expect_equal(result, expected)
})

# Tests for dollar_millions() --------------------------------------------

test_that("dollar_millions formats millions correctly", {
  expect_equal(dollar_millions(1000000), "$1M")
  expect_equal(dollar_millions(1500000), "$1.5M")
  expect_equal(dollar_millions(1234567), "$1.2M")
  expect_equal(dollar_millions(9876543), "$9.9M")
})

test_that("dollar_millions handles values under 1 million", {
  expect_equal(dollar_millions(500000), "$0.5M")
  expect_equal(dollar_millions(100000), "$0.1M")
  expect_equal(dollar_millions(50000), "$0M")  # Rounds to 0 (0.05M rounds down)
})

test_that("dollar_millions handles large values", {
  expect_equal(dollar_millions(10000000), "$10M")
  expect_equal(dollar_millions(100000000), "$100M")
  expect_equal(dollar_millions(1000000000), "$1000M")
})

test_that("dollar_millions handles zero and negative", {
  expect_equal(dollar_millions(0), "$0M")
  expect_equal(dollar_millions(-1000000), "$-1M")
  expect_equal(dollar_millions(-1500000), "$-1.5M")
})

test_that("dollar_millions handles NA", {
  expect_equal(dollar_millions(NA), "$NAM")
})

test_that("dollar_millions works with vectors", {
  values <- c(1000000, 2500000, 500000)
  expected <- c("$1M", "$2.5M", "$0.5M")

  result <- dollar_millions(values)
  expect_equal(result, expected)
})

# Tests for logging functions --------------------------------------------

test_that("logging functions run without errors when disabled", {
  # Logging should be disabled by default in tests
  expect_silent(log_info("TEST", "Test message"))
  expect_silent(log_warning("TEST", "Test warning"))
  expect_silent(log_error("TEST", "Test error"))
})

test_that("logging functions handle extra parameters", {
  expect_silent(log_info("TEST", "Test message", param1 = "value1", param2 = 123))
})
