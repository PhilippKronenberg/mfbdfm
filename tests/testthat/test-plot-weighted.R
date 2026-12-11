test_that("mfbdfm_plot_weighted() draws loading x series, ordered by the loading", {
  set.seed(1)
  fit <- ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5,
                 control = dfm_control("ind_dfm", verbose = FALSE))
  p <- mfbdfm_plot_weighted(fit)
  expect_s3_class(p, "ggplot")

  d <- p$data
  lam <- as.matrix(fit$pars$lambda)[, 1]
  # one panel per series, the largest absolute loading first
  expect_equal(nlevels(d$panel), nrow(fit$inventory))
  expect_match(levels(d$panel)[1], fit$inventory$key[which.max(abs(lam))], fixed = TRUE)
  # the plotted values are the loading times the observed standardised data
  i <- 1L
  Y <- as.matrix(fit$data)[, i]
  obs <- Y != 0
  lab <- grep(fit$inventory$key[i], levels(d$panel), fixed = TRUE, value = TRUE)
  expect_equal(d$value[d$panel == lab], unname(lam[i] * Y[obs]))
})

test_that("mfbdfm_plot_weighted() saves a PDF and validates its arguments", {
  set.seed(1)
  fit <- ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5,
                 control = dfm_control("ind_dfm", verbose = FALSE))
  f <- tempfile(fileext = ".pdf")
  on.exit(unlink(f), add = TRUE)
  p <- mfbdfm_plot_weighted(fit, file = f, labels = c(foo = "unused"), from = 2015)
  expect_true(file.exists(f))
  expect_gt(file.size(f), 0)
  expect_true(all(p$data$time >= 2015))

  expect_error(mfbdfm_plot_weighted(list()), "`fit` must be")
  expect_error(mfbdfm_plot_weighted(fit, factor = 2), "`factor` must be")
  expect_error(mfbdfm_plot_weighted(fit, clip = c(0.9, 0.1)), "`clip` must be")
})

test_that("mfbdfm_plot_weighted() works for fcast_dfm() and picks the factor", {
  set.seed(1)
  fit <- suppressWarnings(fcast_dfm(mfbdfm_example_data, q = 2, length_sample = 20, burn_in = 5,
                   control = dfm_control("fcast_dfm", verbose = FALSE)))
  p <- mfbdfm_plot_weighted(fit, factor = 2, show_factor = FALSE)
  expect_s3_class(p, "ggplot")
  expect_match(p$labels$title, "factor 2")
})
