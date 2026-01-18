# This file is part of the standard testthat testing framework.
# Learn more at https://r-pkgs.org/testing-basics.html

library(testthat)

# Source the application code
source(file.path("..", "..", "R", "global.R"))

test_check("merchants-dashboard")
