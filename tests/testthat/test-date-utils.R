test_that("decimal_date_local follows the day-of-year convention", {
  expect_equal(decimal_date_local(as.Date("2020-01-01")), 2020)
  expect_equal(decimal_date_local(as.Date("2021-12-31")), 2021 + 364 / 365)
})

test_that("is_crisis_period flags the two crisis windows", {
  dates <- as.Date(c("2008-09-15", "2015-06-01", "2020-04-01", "2022-01-01"))
  expect_equal(is_crisis_period(dates), c(TRUE, FALSE, TRUE, FALSE))
})

test_that('is_crisis_period(windows = "fcast") flags the four Eckert et al. windows', {

  # Windows are inclusive at both ends, so the boundaries are pinned explicitly:
  # a shifted edge would silently reclassify whole quarters of the evaluation.
  expect_true(all(is_crisis_period(
    c(2008.75, 2009.5,      # global financial crisis, both edges
      2011.5,  2013,        # euro crisis
      2015,    2015.25,     # Swiss franc shock
      2020,    2021.5),     # Covid-19
    windows = "fcast")))

  # just outside each window
  expect_false(any(is_crisis_period(
    c(2008.5, 2009.75, 2011.25, 2013.25, 2014.75, 2015.5, 2019.75, 2021.75),
    windows = "fcast")))

  expect_equal(is_crisis_period(c(2019, 2020, 2021.25, 2022), windows = "fcast"),
               c(FALSE, TRUE, TRUE, FALSE))
})


test_that("the two crisis definitions are different and not interchangeable", {

  # This is the trap the `windows` argument exists to make explicit. 2012 is a
  # crisis quarter for Eckert et al. (euro crisis) but is not in the "wai"
  # windows at all; 2015Q1 likewise. Measured on the paper's own panel the two
  # agree on only 124 of its 240 crisis rows.
  expect_true(is_crisis_period(2012, windows = "fcast"))
  expect_false(is_crisis_period(as.Date("2012-06-01")))

  expect_true(is_crisis_period(2015, windows = "fcast"))
  expect_false(is_crisis_period(as.Date("2015-02-01")))

  # and they take different inputs, so a mixed-up call is an error rather than
  # a silently wrong classification
  expect_error(is_crisis_period(as.Date("2020-04-01"), windows = "fcast"),
               "must be numeric decimal time")

  # an unknown definition is an error, not a silent fallback to the default
  expect_error(is_crisis_period(2012, windows = "ekmn"), "should be one of")
})


test_that("daily2weekly averages onto the 48-period grid", {
  daily <- zoo::zoo(rep(2, 96), order.by = seq(as.Date("2022-01-01"), by = "day", length.out = 96))
  weekly <- daily2weekly(daily)
  expect_equal(frequency(weekly), 48)
  expect_true(all(abs(na.omit(as.numeric(weekly)) - 2) < 1e-12))
})

test_that("daily2weekly uses the paper's weeks: 1-7, 8-14, 15-21, 22-end (#192)", {
  days <- seq(as.Date("2027-01-01"), as.Date("2028-03-31"), by = "day")
  weekly <- daily2weekly(zoo::zoo(as.numeric(format(days, "%d")), order.by = days))
  slot <- week48_slot(days)
  # every slot holds exactly the days the paper names, in its own month
  runs <- split(days, slot)
  first <- as.numeric(format(do.call(c, lapply(runs, min)), "%d"))
  last <- do.call(c, lapply(runs, max))
  expect_equal(unique(first), c(1, 8, 15, 22))
  expect_true(all(format(do.call(c, lapply(runs, min)), "%m") == format(last, "%m")))
  expect_equal(as.numeric(format(last[first == 8], "%d")), rep(14, 15))
  expect_equal(as.numeric(format(last[first == 15], "%d")), rep(21, 15))
  month_end <- as.numeric(format(last[first == 22] + 1, "%d"))
  expect_true(all(month_end == 1))                  # 22-end runs to the last day
  # the 31st, 30th and 29 February all stay in their month's last week
  expect_equal(week48_slot(as.Date("2027-01-31")), week48_slot(as.Date("2027-01-22")))
  expect_equal(week48_slot(as.Date("2028-02-29")), week48_slot(as.Date("2028-02-22")))
  expect_equal(week48_slot(as.Date("2027-02-01")), 2027 + 4 / 48)
  # the mean of the day numbers: 4, 11, 18, then 26.5 for a 31-day month
  expect_equal(as.numeric(weekly)[1:4], c(4, 11, 18, 26.5))
  expect_equal(frequency(weekly), 48)
  expect_equal(length(weekly), 60)
  # the time a slot gets is bit-identical to the old round_any() form
  # (plyr::round_any(x, 1/48, floor) is floor(x / (1/48)) * (1/48))
  old <- floor((2027 + 4 / 48 + 1e-6) / (1 / 48)) * (1 / 48)
  expect_identical(week48_slot(as.Date("2027-02-01")), old)
})

test_that("aggregate_predictor_to_quarterly aggregates by the requested method", {
  df <- data.frame(time = seq(as.Date("2015-01-01"), by = "month", length.out = 12),
                   value = rep(1:4, each = 3))

  by_mean <- aggregate_predictor_to_quarterly(df, method = "mean")
  expect_equal(nrow(by_mean), 4)
  expect_equal(by_mean$value, 1:4)

  by_last <- aggregate_predictor_to_quarterly(df, cut_off_month_pos = 3, method = "last")
  expect_equal(by_last$value, 1:4)

  expect_error(aggregate_predictor_to_quarterly(df, method = "bogus"),
               "should be one of")
})


test_that("aggregate_predictor_to_quarterly requires an explicit method", {
  df <- data.frame(time = seq(as.Date("2015-01-01"), by = "month", length.out = 12),
                   value = rep(1:4, each = 3))

  # no default: the aggregation changes the result, so the caller must choose
  expect_error(aggregate_predictor_to_quarterly(df), "must be given explicitly")

  # and the requirement holds on the "AR" dispatch path too, which does no
  # aggregation but must not be a way to skip the decision
  AR_df <- df
  expect_error(aggregate_predictor_to_quarterly(AR_df), "must be given explicitly")

  # the two positional methods need the month they read
  expect_error(aggregate_predictor_to_quarterly(df, method = "last"),
               "`cut_off_month_pos` is required")
  expect_error(aggregate_predictor_to_quarterly(df, method = "last_month"),
               "`cut_off_month_pos` is required")
  # "mean" ignores it, so it stays optional there
  expect_silent(aggregate_predictor_to_quarterly(df, method = "mean"))
})

test_that("aggregate_predictor_to_quarterly dispatches on an 'AR'-named argument", {
  AR_df <- data.frame(time = as.Date(c("2020-01-01", "2020-04-01")), value = c(1, 2))
  out <- aggregate_predictor_to_quarterly(AR_df, method = "mean")
  expect_true("yearqtr" %in% names(out))
  expect_identical(out$value, AR_df$value)
})

test_that("get_next_target_vintage finds the first later vintage", {
  expect_equal(get_next_target_vintage(2023.5, c(2023.25, 2023.75, 2024.25)), 2023.75)
  expect_true(is.na(get_next_target_vintage(2025, c(2023.25, 2023.75))))
})
