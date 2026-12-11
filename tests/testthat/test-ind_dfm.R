# Smoke and determinism tests for the MCMC engine. Kept small: a short
# chain on a reduced dataset — structure and reproducibility, not values.

run_small_ind_dfm <- function(seed) {
  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI", "trendecon_wai")],
                  function(x) if (is.null(x)) NULL else stats::window(x, start = 2019))
  flows <- Filter(Negate(is.null), flows)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2019)

  set.seed(seed)
  suppressMessages(
    ind_dfm(flows = flows, stocks = stocks, target = target,
          length_sample = 30, burn_in = 5, thinning = 1, plots = FALSE)
  )
}

test_that("ind_dfm returns a complete, finite fit object", {
  fit <- run_small_ind_dfm(42)

  expect_s3_class(fit, "ind_dfm")
  expect_named(fit, c("factor", "factor_var", "factor_std", "index", "nowcast",
                      "nowcast_var", "target", "pars", "pars_dist", "data",
                      "data_raw",
                      "data_augmented", "inventory", "draws", "priors",
                      "control", "rng", "final_state", "internal", "call"))
  expect_s3_class(fit$factor, "ts")
  expect_equal(frequency(fit$factor), 48)
  expect_equal(frequency(fit$nowcast), 4)
  expect_false(anyNA(fit$factor))
  expect_false(anyNA(fit$nowcast))
  expect_true(all(fit$factor_var >= 0))
  expect_true(all(fit$nowcast_var >= 0))
  expect_equal(fit$target, "ch.seco.gdp.real.gdp.ssa")
  # identifying restriction: target loading fixed at 1
  expect_equal(as.numeric(fit$pars$lambda[fit$inventory$key == fit$target]), 1)
})

test_that("$internal carries p, t2 and the full volatility path", {
  fit <- run_small_ind_dfm(42)

  k <- max(fit$inventory$freq)/min(fit$inventory$freq)
  s <- 2*(k - 1)
  t <- nrow(fit$data)

  expect_named(fit$internal, c("p", "t2", "h_full", "rho_fallback", "rho_fallback_by_series"))
  expect_identical(names(fit$internal$rho_fallback_by_series), fit$inventory$key)
  expect_identical(sum(fit$internal$rho_fallback_by_series), fit$internal$rho_fallback)
  expect_identical(fit$internal$p, 1)
  # no extend_to here, so every period of the panel held data
  expect_identical(fit$internal$t2, t)
  # h_full spans the pre-sample periods the distributed lags reach into;
  # pars$h is documented to be its in-sample slice (#49)
  expect_length(fit$internal$h_full, t + s)
  expect_equal(fit$internal$h_full[(s + 1):(t + s)],
               as.numeric(fit$pars$h))
})

test_that("factor_std spans the sample plus the aggregation's latent periods", {
  fit <- run_small_ind_dfm(42)

  k <- max(fit$inventory$freq)/min(fit$inventory$freq)
  s <- 2*(k - 1)

  expect_s3_class(fit$factor_std, "ts")
  expect_length(fit$factor_std, nrow(fit$data) + s)
  expect_false(anyNA(fit$factor_std))

  # it leads $data by exactly the s latent periods, on the same frequency -
  # this alignment is what the common-component reconstruction in summary()
  # depends on
  expect_equal(frequency(fit$factor_std), frequency(fit$data))
  expect_equal(as.numeric(stats::time(fit$factor_std))[s + 1],
               as.numeric(stats::time(fit$data))[1])
})

test_that("pars$h is complete and aligned with the factor (#49)", {
  fit <- run_small_ind_dfm(11)

  # h spans the same t in-sample periods as the factor: no trailing NA from
  # slicing one past the end of h, and the same length as the factor
  expect_false(anyNA(fit$pars$h))
  expect_equal(length(fit$pars$h), length(fit$factor))

  # and it carries the factor's time index, not just its length (#67). This is
  # the parity half: fcast_dfm() has always returned a ts here, ind_dfm() a bare
  # numeric, so the same quantity had a date axis from one entry point and an
  # integer index from the other. Length alone cannot catch that - which is why
  # the assertions above passed while windowing h by calendar year matched
  # nothing at all, silently.
  expect_true(stats::is.ts(fit$pars$h))
  expect_equal(as.numeric(stats::time(fit$pars$h)),
               as.numeric(stats::time(fit$factor)))
  expect_gt(length(stats::window(fit$pars$h,
                                 start = stats::time(fit$factor)[2])), 0)

  # positional [ still drops to a plain numeric, which
  # analysis/5_plots/analytics_data.R depends on
  expect_type(fit$pars$h[1:3], "double")
  expect_false(stats::is.ts(fit$pars$h[1:3]))
})

test_that("stochastic_volatility = FALSE gives a constant but estimated variance", {
  run <- function(seed) {
    data(data_ch_dataset_test, envir = environment())
    target <- "ch.seco.gdp.real.gdp.ssa"
    flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                    stats::window, start = 2020)
    stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2020)
    set.seed(seed)
    suppressMessages(ind_dfm(flows = flows, stocks = stocks, target = target,
                             length_sample = 10, burn_in = 4, plots = FALSE,
                             stochastic_volatility = FALSE))
  }

  fit <- run(1)
  h <- fit$pars$h[!is.na(fit$pars$h)]

  # constant over time - not a volatility path
  expect_equal(length(unique(h)), 1)
  expect_true(is.finite(h[1]))
  # ... and a positive variance
  expect_gt(exp(2 * h[1]), 0)

  # estimated, not fixed: a different seed gives a different value
  h2 <- run(2)$pars$h[1]
  expect_false(isTRUE(all.equal(h[1], as.numeric(h2))))
})

test_that("serial_correlation = FALSE holds the autocorrelations at zero", {
  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                  stats::window, start = 2020)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2020)

  set.seed(3)
  off <- suppressMessages(ind_dfm(flows = flows, stocks = stocks, target = target,
                                  length_sample = 10, burn_in = 4, plots = FALSE,
                                  serial_correlation = FALSE))
  set.seed(3)
  on <- suppressMessages(ind_dfm(flows = flows, stocks = stocks, target = target,
                                 length_sample = 10, burn_in = 4, plots = FALSE))

  expect_lt(max(abs(off$pars$rho)), 1e-6)
  # the default really does estimate them, so the flag is doing something
  expect_gt(max(abs(on$pars$rho)), 1e-6)
  expect_false(identical(off$factor, on$factor))
})

test_that("ind_dfm is deterministic given a seed", {
  fit1 <- run_small_ind_dfm(7)
  fit2 <- run_small_ind_dfm(7)
  expect_identical(fit1, fit2)
})

test_that("ind_dfm(plots = TRUE) restores the caller's graphics state", {
  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")], stats::window, start = 2019)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2019)

  grDevices::pdf(NULL) # avoid popping up a window/writing Rplots.pdf
  on.exit(grDevices::dev.off(), add = TRUE)
  graphics::par(mfrow = c(2, 3))
  before <- graphics::par(no.readonly = TRUE)

  set.seed(1)
  suppressMessages(
    ind_dfm(flows = flows, stocks = stocks, target = target,
          length_sample = 5, burn_in = 2, thinning = 1, plots = TRUE)
  )

  expect_identical(graphics::par("mfrow"), before$mfrow)
})

# NOTE: there is deliberately no fit-level test tying $index to $factor. Both are
# posterior MEANS over draws, and the mean of a nonlinear transform is not the
# transform of the mean, so the per-draw identity between them does not survive
# averaging - a first attempt at such a test failed for exactly that reason, not
# because the code was wrong. The identical arithmetic is covered on the exported
# path by test-backcast.R's "the level index compounds the net growth rate, not
# exp() of it". Adding `index` to dev/baseline.R's snapshot would give this
# component proper regression cover (#92).


test_that("ind_dfm is quiet under verbose = FALSE, messages under TRUE (BS2.13)", {

  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                  stats::window, start = 2021)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2021)

  fit_quiet <- function(verbose){
    set.seed(3)
    ind_dfm(flows = flows, stocks = stocks, target = target,
            length_sample = 8, burn_in = 4, plots = FALSE,
            control = dfm_control("ind_dfm", verbose = verbose))
  }

  # Both channels, because they are silenced by different mechanisms: the
  # message() calls go to stderr, the txtProgressBar writes with cat() and so
  # survives suppressMessages() entirely - which was the gap in #118.
  printed <- utils::capture.output(expect_no_message(fit <- fit_quiet(FALSE)))
  expect_identical(printed, character(0))
  expect_s3_class(fit, "ind_dfm")

  # the default is still verbose, on both channels
  printed_on <- utils::capture.output(expect_message(fit_quiet(TRUE)))
  expect_true(any(nzchar(printed_on)))
})


test_that("the rho stationarity fallback warns once per fit, with a class", {

  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                  stats::window, start = 2021)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2021)

  # A screen this tight rejects essentially every draw, so the fallback is
  # guaranteed to fire. Forcing it is the only reliable way to reach the branch
  # on a short, well-behaved fit.
  run <- function(){
    set.seed(3)
    ind_dfm(flows = flows, stocks = stocks, target = target,
            length_sample = 6, burn_in = 2, plots = FALSE,
            control = dfm_control("ind_dfm", verbose = FALSE,
                                  rho_max = 1e-6, rho_fallback = 1e-7))
  }

  w <- expect_warning(run(), class = "mfbdfm_warning_rho_fallback")
  # one warning for the whole chain, not one per series per draw
  expect_match(conditionMessage(w), "stationarity screen")
  expect_match(conditionMessage(w), "By series")

  expect_silent(withCallingHandlers(
    run(),
    mfbdfm_warning_rho_fallback = function(w) invokeRestart("muffleWarning")))
})


# Forecast error against the forecast horizon (rOpenSci TS3.0-TS3.3). Both
# blocks read one set of six real-time fits from synth_horizon_errors(), which
# generates its data from this model's own measurement equation - see
# helper-synthetic.R.

test_that("nowcast errors widen with the forecast horizon (TS3.0, TS3.2)", {

  err <- synth_horizon_errors()

  expect_setequal(unique(err$h), -2:2)
  expect_identical(err$lag_number, -err$h)
  # the no-information benchmark is where an uninformative forecast sits
  expect_gt(horizon_rmse(err, 0:2, "benchmark_error"), 0.8)

  rmse <- vapply(0:2, function(h) horizon_rmse(err, h), numeric(1))

  # (a) a forecast is worse than the completed-but-unpublished quarter, and
  # (b) the longest horizon is worse than the shortest. Stated as two
  # inequalities with room in them rather than as strict monotonicity of the
  # whole profile: MCMC output is not bit-identical across platforms (see
  # CLAUDE.md), and h = 1 against h = 2 is the pair that can swap. Checked at
  # DGP seeds 3, 5, 7, 11 and 42 before being written down - the two
  # inequalities below hold at all five, strict monotonicity at four.
  expect_gt(horizon_rmse(err, 1:2), rmse[1])
  expect_gt(rmse[3], rmse[1])

  # and the model is doing better than no information at the short horizon,
  # which is what makes the widening a statement about the forecast rather
  # than about an uninformative constant
  expect_lt(rmse[1], horizon_rmse(err, 0, "benchmark_error"))
})

test_that("backcast errors do not widen with distance (TS3.1)", {

  err <- synth_horizon_errors()

  # The counter-case to TS3.0. Distance from the target quarter is not what
  # drives the error - missing data is - so once the quarter has passed and its
  # value has been published, moving the cut-off further away adds data and the
  # error collapses to the noise built into the fixture (target_noise = 0.02)
  # rather than growing.
  back <- vapply(c(-1, -2), function(h) horizon_rmse(err, h), numeric(1))

  expect_true(all(back < 0.1))
  expect_lt(back[2], 5 * back[1])                 # flat in distance, not rising
  expect_lt(max(back), 0.2 * horizon_rmse(err, 0))

  # per target quarter, not just on average. Stated as a bound rather than as
  # a strict improvement quarter by quarter: the pre-publication error is
  # occasionally tiny by luck (0.002 at one quarter here, below the 0.02 noise
  # floor), so "always better afterwards" is not a property of the model.
  both <- intersect(err$quarter[err$h == 0], err$quarter[err$h == -1])
  expect_gt(length(both), 2)
  paired <- function(h) err$error[err$h == h & err$quarter %in% both]
  expect_true(all(abs(paired(-1)) < 0.1))
  expect_lt(sqrt(mean(paired(-1)^2)), sqrt(mean(paired(0)^2)))
})

test_that("the error-table machinery tabulates errors by horizon", {

  err <- synth_horizon_errors()

  # Same errors through create_error_summary_tables(), the builder the published
  # evaluation uses, to show the widening is visible in the package's own
  # tables and not only in a bespoke calculation. `lag_number = -h` is that
  # builder's convention: its "-2" column is the two-quarters-ahead forecast.
  long <- rbind(
    data.frame(observation_date = zoo::as.Date(zoo::as.yearqtr(err$quarter)),
               error = err$error, model = "WAI", method = "mean",
               lag_number = err$lag_number, frequency = "QoQ"),
    data.frame(observation_date = zoo::as.Date(zoo::as.yearqtr(err$quarter)),
               error = err$benchmark_error, model = "MEAN", method = "mean",
               lag_number = err$lag_number, frequency = "QoQ"))
  long <- long[long$lag_number <= 0, , drop = FALSE]

  tabs <- create_error_summary_tables(long, model_order = c("WAI", "MEAN"),
                                      date_col = "observation_date",
                                      lag_range = -2:0)

  expect_named(tabs, c("rel_rmse", "rel_mae", "abs_rmse", "abs_mae", "summary"))

  wai <- tabs$summary[tabs$summary$model == "WAI", ]
  wai <- wai[order(-wai$lag_number), ]           # horizon 0, 1, 2
  expect_equal(wai$lag_number, c(0, -1, -2))
  expect_gt(wai$RMSE[3], wai$RMSE[1])
  expect_gt(sqrt(mean(wai$RMSE[2:3]^2)), wai$RMSE[1])
})


test_that("ind_dfm drops a degenerate series and errors on a degenerate target (G5.8c)", {

  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                  stats::window, start = 2021)
  stocks <- lapply(data_ch_dataset_test$stocks[1:2], stats::window, start = 2021)

  # a constant and an all-missing series, both well-formed and both impossible
  # to standardize: create_inventory() would divide by 0 and by NA
  flows$flat <- stats::ts(rep(2, length(flows$SWISSMI)),
                          start = stats::start(flows$SWISSMI),
                          frequency = stats::frequency(flows$SWISSMI))
  stocks$blank <- stats::ts(rep(NA_real_, length(stocks[[1]])),
                            start = stats::start(stocks[[1]]),
                            frequency = stats::frequency(stocks[[1]]))

  run <- function(fl = flows, st = stocks){
    set.seed(5)
    ind_dfm(flows = fl, stocks = st, target = target,
            length_sample = 6, burn_in = 2, plots = FALSE,
            control = dfm_control("ind_dfm", verbose = FALSE))
  }

  w <- expect_warning(fit <- run(), class = "mfbdfm_warning_dropped_series")
  expect_match(conditionMessage(w), "flat")
  expect_match(conditionMessage(w), "blank")

  # the fit goes ahead on the surviving panel, and the dropped series are
  # absent from the inventory rather than present with an NaN sd
  expect_s3_class(fit, "ind_dfm")
  expect_false(any(c("flat", "blank") %in% fit$inventory$key))
  expect_false(any(is.na(fit$inventory$sd)))

  # and the result is the one you get by dropping them yourself
  set.seed(5)
  ref <- suppressWarnings(run(flows[c(target, "SWISSMI")], stocks[1:2]))
  expect_equal(fit$nowcast, ref$nowcast)

  # the target is the exception: there is no model left without it
  flat_target <- flows
  flat_target[[target]] <- stats::ts(rep(1, length(flows[[target]])),
                                     start = stats::start(flows[[target]]),
                                     frequency = stats::frequency(flows[[target]]))
  expect_error(suppressWarnings(run(flat_target)),
               "nothing for the factor to track")
})


test_that("ind_dfm fits a panel with more series than observations (G5.8d)", {

  # n > t is the normal case for a factor model, not an edge case to reject
  wide <- make_synth_wide_panel()

  set.seed(5)
  fit <- suppressMessages(
    ind_dfm(flows = wide$flows, target = wide$target,
            length_sample = 12, burn_in = 4, plots = FALSE,
            control = dfm_control("ind_dfm", verbose = FALSE)))

  expect_s3_class(fit, "ind_dfm")
  expect_gt(ncol(fit$data), nrow(fit$data))
  expect_true(all(is.finite(fit$nowcast)))
  expect_true(all(is.finite(fit$factor)))
})


test_that("the headline components of an ind_dfm fit carry no NA/NaN/Inf (G5.3)", {

  fit <- run_small_ind_dfm(42)

  expect_all_finite(fit, c("factor", "factor_var", "factor_std", "index",
                           "nowcast", "nowcast_var", "data", "data_augmented"))
  expect_all_finite(fit$pars, c("h", "lambda", "phi", "sigma", "omega", "rho",
                                "rho_var"))
  expect_all_finite(fit$inventory, c("freq", "mean", "sd"))
})


# Reproducibility across seeds and under input noise (G5.9a, G5.9b).
#
# These are quantified tolerances, not pass/fail claims of "no difference".
# The thresholds below sit just under the worst value measured on five seeds
# (1:5) at length_sample = 300, burn_in = 100, on data_ch_dataset_test
# windowed from 2019 - the same numbers recorded in ?ind_dfm. An MCMC chain is
# not bit-reproducible across BLAS implementations, so the measurement is
# platform-dependent in the same way dev/baseline.R is; treat a miss as a
# reason to re-measure and update both places, not as a silent failure.
#
# Behind the extended-test switch because five chains of 400 iterations is
# ~90 s, which the default suite's budget does not have room for.
ind_seed_fits <- function(seeds = 1:5, flows, stocks, target,
                          length_sample = 300, burn_in = 100) {
  lapply(seeds, function(s) {
    set.seed(s)
    suppressMessages(suppressWarnings(
      ind_dfm(flows = flows, stocks = stocks, target = target,
              length_sample = length_sample, burn_in = burn_in,
              control = dfm_control("ind_dfm", verbose = FALSE))))
  })
}

ind_seed_data <- function() {
  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  list(target = target,
       flows = lapply(data_ch_dataset_test$flows[c(target, "SWISSMI", "FINANSW")],
                      stats::window, start = 2019),
       stocks = lapply(data_ch_dataset_test$stocks[c("SWCONPRCE", "VIX")],
                       stats::window, start = 2019))
}


test_that("ind_dfm agrees across seeds to the documented tolerance (G5.9b)", {

  skip_if_not_extended()

  d <- ind_seed_data()
  fits <- ind_seed_fits(flows = d$flows, stocks = d$stocks, target = d$target)

  # measured: 0.9999 to 1.0000
  expect_gte(min(pairwise_cor(lapply(fits, function(x) as.numeric(x$nowcast)))),
             0.98)

  # Before the draw order was repaired and the target's latent weeks integrated
  # out (#168, #169), 4 of 12 seeds on this panel settled where the financial
  # series load negatively. Measured since: none of 12. The sign of one series'
  # loading tells the two apart, so this is what would catch it coming back.
  main <- vapply(fits, function(x) x$pars$lambda[2] > 0, logical(1))
  expect_gte(sum(main), 3)

  # measured: 0.9976 to 0.9994. The weekly factor is the least pinned down of
  # the three, which is why it gets the loosest bound.
  expect_gte(min(pairwise_cor(lapply(fits[main], function(x) as.numeric(x$factor)))),
             0.97)
  # measured: 0.9996 to 1.0000. Includes the target's loading, which the
  # identifying restriction fixes at 1 and which therefore agrees exactly.
  expect_gte(min(pairwise_cor(lapply(fits[main], function(x) as.numeric(x$pars$lambda)))),
             0.99)
})


test_that("ind_dfm is insensitive to double.eps-scale input noise (G5.9a)", {

  skip_if_not_extended()

  d <- ind_seed_data()
  plain <- ind_seed_fits(1, d$flows, d$stocks, d$target)[[1]]
  noised <- ind_seed_fits(1, jitter_double_eps(d$flows),
                          jitter_double_eps(d$stocks), d$target)[[1]]

  # measured: correlation 1 to within printing, max absolute nowcast
  # difference 1.53e-16. Six orders of headroom on both, because the size of
  # the propagated perturbation is itself platform-dependent.
  expect_lt(max(abs(plain$nowcast - noised$nowcast)), 1e-10)
  expect_gt(stats::cor(as.numeric(plain$factor), as.numeric(noised$factor)),
            1 - 1e-9)
  expect_gt(stats::cor(as.numeric(plain$nowcast), as.numeric(noised$nowcast)),
            1 - 1e-9)
})


test_that("ind_dfm fits a single-frequency panel (#147)", {
  # k = 1, so s = 0: the temporal-aggregation machinery degenerates. Two
  # separate failures lived here - get_gmat()'s middle lag blocks recursed to a
  # stack overflow, and get_nowcast()'s float modulo then selected no rows for
  # a monthly target, because 1/12 never comes out of `%%` as an exact zero.
  for (f in c(12, 52)) {
    set.seed(1)
    mk <- function(x) stats::ts(x, start = c(2014, 1), frequency = f)
    p <- list(a = mk(stats::rnorm(60)), b = mk(stats::rnorm(60)),
              c = mk(stats::rnorm(60)))

    fit <- suppressMessages(
      ind_dfm(flows = p[c("a", "b")], stocks = p["c"], target = "a",
              length_sample = 10, burn_in = 3, thinning = 1, plots = FALSE))

    expect_s3_class(fit, "ind_dfm")
    expect_equal(frequency(fit$nowcast), f)
    expect_equal(frequency(fit$factor), f)
    # the target is observed every period, so the nowcast spans the whole panel
    expect_length(fit$nowcast, 60)
    expect_false(anyNA(fit$nowcast))
    expect_false(anyNA(fit$factor))
    # factor_std has no latent lead periods to carry
    expect_length(fit$factor_std, nrow(fit$data))
    expect_equal(as.numeric(fit$pars$lambda[fit$inventory$key == "a"]), 1)
  }
})


# --- seed, starting values and continuing a chain (#117) -------------------
#
# The example dataset rather than the windowed test data: 8 series over a
# short span, so each of the fits below is about a second. All of them go
# through dfm_control(), which is where these settings live.

# deliberately not suppressWarnings(): one of the tests below is about a
# warning this path raises
small_ind <- function(..., length_sample = 4, burn_in = 3) {
  suppressMessages(
    ind_dfm(mfbdfm_example_data, length_sample = length_sample,
            burn_in = burn_in, thinning = 1, plots = FALSE, ...))
}


test_that("dfm_control(seed =) makes a fit reproducible and leaves the stream", {

  ctl <- function(...) dfm_control("ind_dfm", verbose = FALSE, ...)

  set.seed(123)
  before <- get(".Random.seed", envir = globalenv(), inherits = FALSE)

  a <- small_ind(control = ctl(seed = 42))
  # the caller's position is handed back: a seeded fit does not silently move
  # the global stream
  expect_identical(get(".Random.seed", envir = globalenv(), inherits = FALSE),
                   before)

  b <- small_ind(control = ctl(seed = 42))
  expect_identical(a$nowcast, b$nowcast)
  expect_identical(a$factor, b$factor)
  expect_identical(unclass(a$final_state), unclass(b$final_state))

  c_ <- small_ind(control = ctl(seed = 43))
  expect_false(identical(a$nowcast, c_$nowcast))

  # the record is there whether or not a seed was given, which is what makes an
  # unseeded fit reproducible after the fact
  expect_identical(a$rng$seed, 42L)
  expect_identical(a$rng$kind, RNGkind())
  expect_type(a$rng$start, "integer")
  expect_false(identical(a$rng$start, a$rng$end))

  set.seed(5)
  d <- small_ind()
  expect_null(d$rng$seed)
  set.seed(5)
  expect_identical(d$rng$start,
                   get(".Random.seed", envir = globalenv(), inherits = FALSE))
})


test_that("an explicit starting value is used rather than drawn", {

  fit <- small_ind(control = dfm_control("ind_dfm", verbose = FALSE, seed = 1,
                                         starting_values = list(phi = 0.5)))
  expect_s3_class(fit, "ind_dfm")

  # supplying a block skips its initialisation, so the stream is consumed
  # differently and the chain is a different one
  plain <- small_ind(control = dfm_control("ind_dfm", verbose = FALSE, seed = 1))
  expect_false(identical(fit$nowcast, plain$nowcast))

  # a starting value that does not fit the data is an error naming the block
  expect_error(
    small_ind(control = dfm_control("ind_dfm", verbose = FALSE,
                                    starting_values = list(f = 1:3))),
    "starting_values$f", fixed = TRUE)
})


test_that("two legs of a continued chain are the same chain as one long run", {

  ctl <- function(...) dfm_control("ind_dfm", verbose = FALSE, ...)

  leg1 <- small_ind(length_sample = 4, burn_in = 3, control = ctl(seed = 7))
  leg2 <- small_ind(length_sample = 4, burn_in = 0,
                    control = ctl(starting_values = leg1))
  full <- small_ind(length_sample = 8, burn_in = 3, control = ctl(seed = 7))

  # the acceptance test from #117: N draws then a continuation of N equals one
  # run of 2N, exactly
  expect_identical(unclass(leg2$final_state), unclass(full$final_state))
  expect_identical(leg2$rng$end, full$rng$end)
  expect_identical(leg1$draws$parameters, full$draws$parameters[1:4, ])
  expect_identical(leg2$draws$parameters, full$draws$parameters[5:8, ])
  expect_identical(leg2$draws$nowcast, full$draws$nowcast[5:8, ])

  # each leg's posterior means summarise only its own draws, so they are NOT
  # the long run's - the draws have to be pooled instead
  expect_false(identical(leg2$nowcast, full$nowcast))

  # a seed as well asks for two different stream positions, and says so
  expect_warning(small_ind(length_sample = 2, burn_in = 0,
                           control = ctl(seed = 1, starting_values = leg1)),
                 "`seed` wins")
})


test_that("a fit cannot be continued onto a different specification", {

  ctl <- function(...) dfm_control("ind_dfm", verbose = FALSE, ...)
  leg1 <- small_ind(length_sample = 2, burn_in = 2, control = ctl(seed = 2))

  expect_error(small_ind(length_sample = 2, burn_in = 0, p = 2,
                         control = ctl(starting_values = leg1)),
               "different model specification")
  expect_error(small_ind(length_sample = 2, burn_in = 0,
                         stochastic_volatility = FALSE,
                         control = ctl(starting_values = leg1)),
               "stochastic_volatility")
})

test_that("ind_dfm(fat_tails = TRUE) returns the multipliers and is seed-deterministic (#180)", {
  run <- function(seed) suppressMessages(ind_dfm(
    mfbdfm_example_data, length_sample = 20, burn_in = 5, fat_tails = TRUE,
    control = dfm_control("ind_dfm", verbose = FALSE, seed = seed)))
  a <- run(7); b <- run(7)
  expect_identical(a$nowcast, b$nowcast)
  expect_identical(a$kappa, b$kappa)
  expect_s3_class(a$kappa, "ts")
  expect_equal(dim(a$kappa), dim(a$data))
  expect_equal(colnames(a$kappa), as.character(a$inventory$key))
  expect_true(all(a$kappa[, a$target] == 1))
  expect_true(all(is.finite(a$kappa)) && all(a$kappa > 0))
  expect_equal(dim(a$internal$kappa_weight), dim(a$data))
  expect_equal(a$priors$kappa$nu, 5)
  expect_true(all(is.finite(a$nowcast)))
  expect_no_error(mfbdfm_contributions(a))
})

test_that("without fat tails the fit carries no kappa (#180)", {
  fit <- suppressMessages(ind_dfm(mfbdfm_example_data, length_sample = 10, burn_in = 2,
                                  control = dfm_control("ind_dfm", verbose = FALSE, seed = 1)))
  expect_null(fit$kappa)
  expect_null(fit$internal$kappa_weight)
  expect_null(fit$priors$kappa)
})

test_that("fat_tails is validated, and fcast_dfm() says it does not have it yet (#180)", {
  expect_error(ind_dfm(mfbdfm_example_data, fat_tails = NA), "`fat_tails` must be TRUE or FALSE")
  expect_error(ind_dfm(mfbdfm_example_data, fat_tails = TRUE,
                       priors = dfm_priors("ind_dfm", kappa = list(nu = -1))),
               "single positive finite number")
  expect_error(fcast_dfm(mfbdfm_example_data, fat_tails = TRUE), "ind_dfm() only so far", fixed = TRUE)
})


test_that("the nowcast is dated by the panel when a series starts before the target (#186)", {
  # get_nowcast() reads the target's periods of the whole panel, which starts
  # with its earliest series, and used to date them from the target's start, two
  # years late here; run_wai_adj() then trimmed the latest quarters away by those
  # dates.
  set.seed(186)
  d <- make_synth_dat()
  d$flows$m0 <- stats::ts(rnorm(144), start = c(2012, 1), frequency = 12)
  fit <- suppressMessages(
    ind_dfm(flows = d$flows, stocks = d$stocks, target = "gdp",
            length_sample = 20, burn_in = 5, thinning = 1, plots = FALSE))
  expect_equal(as.numeric(time(fit$nowcast))[1], 2012)
  # the anchoring: at the target's own dates the nowcast is the observed target
  tg <- d$flows$gdp
  nc <- stats::window(fit$nowcast, start = start(tg), end = end(tg))
  expect_equal(as.numeric(nc), as.numeric(tg), tolerance = 1e-3)

  wai <- suppressMessages(
    run_wai_adj(flows = d$flows, stocks = d$stocks, target = "gdp", date = 2024,
                dataset_used = "t", length_sample = 20, burn_in = 5))
  # the latest quarter survives the trimming, with its own value
  expect_equal(as.numeric(tail(time(wai$nowcast), 1)), 2023.75)
  expect_equal(as.numeric(stats::window(wai$nowcast, start = 2023.75, end = 2023.75)),
               as.numeric(tail(tg, 1)), tolerance = 1e-3)
})

test_that("ind_dfm(time_varying_mean = TRUE) returns trend and cycle (#181)", {
  run <- function(seed) suppressMessages(ind_dfm(
    mfbdfm_example_data, length_sample = 20, burn_in = 5, time_varying_mean = TRUE,
    control = dfm_control("ind_dfm", verbose = FALSE, seed = seed)))
  a <- run(7); b <- run(7)
  expect_identical(a$nowcast, b$nowcast)
  expect_identical(a$trend, b$trend)
  for(nm in c("trend", "cycle")){
    expect_s3_class(a[[nm]], "ts")
    expect_equal(tsp(a[[nm]]), tsp(a$factor))
    expect_true(all(is.finite(a[[nm]])))
  }
  expect_equal(colnames(a$trend_bands), c("q05", "q95"))
  expect_true(all(a$trend_bands[, 1] <= a$trend + 1e-12 & a$trend <= a$trend_bands[, 2] + 1e-12))
  expect_true(is.finite(a$pars$omega_m) && a$pars$omega_m > 0)
  expect_length(a$internal$trend_std, length(a$factor_std))
  expect_true(all(c("l0", "V0") %in% names(a$priors$trend)))
  expect_equal(dim(fitted(a)), dim(a$data))
  expect_error(mfbdfm_contributions(a), "time_varying_mean = TRUE")
})

test_that("a time-varying-mean chain continues exactly, and only onto the same model (#181)", {
  ctl <- function(...) dfm_control("ind_dfm", verbose = FALSE, ...)
  fit_n <- function(n, ...) suppressMessages(ind_dfm(mfbdfm_example_data, length_sample = n,
                                                     burn_in = 0, time_varying_mean = TRUE,
                                                     control = ctl(...)))
  one <- fit_n(10, seed = 3)
  leg1 <- fit_n(5, seed = 3)
  leg2 <- fit_n(5, starting_values = leg1)
  expect_identical(one$final_state$m, leg2$final_state$m)
  expect_identical(one$final_state$omega_m, leg2$final_state$omega_m)
  expect_error(suppressMessages(ind_dfm(mfbdfm_example_data, length_sample = 2, burn_in = 0,
                                        control = ctl(starting_values = leg1))),
               "time_varying_mean")
})

test_that("without a time-varying mean the fit carries none of it (#181)", {
  fit <- suppressMessages(ind_dfm(mfbdfm_example_data, length_sample = 10, burn_in = 2,
                                  control = dfm_control("ind_dfm", verbose = FALSE, seed = 1)))
  expect_null(fit$trend)
  expect_null(fit$cycle)
  expect_null(fit$pars$omega_m)
  expect_null(fit$internal$trend_std)
  expect_null(fit$priors$trend)
  expect_null(attr(fit$final_state, "spec")$time_varying_mean)
})

test_that("time_varying_mean is validated, and fcast_dfm() says it does not have it yet (#181)", {
  expect_error(ind_dfm(mfbdfm_example_data, time_varying_mean = NA),
               "`time_varying_mean` must be TRUE or FALSE")
  expect_error(ind_dfm(mfbdfm_example_data, time_varying_mean = TRUE,
                       priors = dfm_priors("ind_dfm", trend = list(change_10y = -1, k0 = 100, initial_sd = 2))),
               "single positive finite number")
  expect_error(ind_dfm(mfbdfm_example_data, time_varying_mean = TRUE,
                       priors = dfm_priors("ind_dfm", trend = list(change_10y = 1, k0 = 1, initial_sd = 2))),
               "larger than 1")
  expect_error(fcast_dfm(mfbdfm_example_data, time_varying_mean = TRUE), "ind_dfm() only so far",
               fixed = TRUE)
})

test_that("ind_dfm(factor_outliers = TRUE) returns the multipliers and is seed-deterministic (#182)", {
  fit <- function() ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5,
                            factor_outliers = TRUE,
                            control = dfm_control("ind_dfm", seed = 2, verbose = FALSE))
  a <- fit(); b <- fit()
  expect_identical(a$factor_outliers, b$factor_outliers)
  expect_s3_class(a$factor_outliers, "ts")
  expect_equal(length(a$factor_outliers), length(a$factor))
  expect_true(all(is.finite(a$factor_outliers)) && all(a$factor_outliers > 0))
  expect_length(a$internal$o_weight, length(a$internal$h_full))
  expect_equal(a$priors$factor_outliers$nu, 5)
  expect_equal(dim(a$draws$o_paths), dim(a$draws$h_paths))
  expect_null(a$priors$sv_ar1)
})


test_that("ind_dfm(sv_process = \"ar1\") draws a level and persistence for h (#182)", {
  a <- ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5, sv_process = "ar1",
               control = dfm_control("ind_dfm", seed = 2, verbose = FALSE, h_max = Inf))
  expect_true(is.finite(a$pars$h_mu))
  expect_true(abs(a$pars$h_phi) < 1)
  # the prior's centre comes from the target's robust variance, and is recorded
  expect_true(is.finite(a$priors$sv_ar1$mu0))
  expect_equal(a$priors$sv_ar1$mu0,
               mfbdfm:::sv_level_from_target(a$data, a$inventory, a$target))
  expect_null(a$factor_outliers)
  expect_null(a$priors$factor_outliers)
})


test_that("a default fit carries none of the #182 additions", {
  fit <- ind_dfm(mfbdfm_example_data, length_sample = 10, burn_in = 2,
                 control = dfm_control("ind_dfm", seed = 2, verbose = FALSE))
  expect_null(fit$factor_outliers)
  expect_null(fit$internal$o_weight)
  expect_null(fit$pars$h_mu)
  expect_null(fit$priors$sv_ar1)
  expect_null(fit$priors$factor_outliers)
  expect_null(attr(fit$final_state, "spec")$factor_outliers)
})


test_that("factor outliers and an AR(1) volatility are validated (#182)", {
  expect_error(ind_dfm(mfbdfm_example_data, factor_outliers = NA), "`factor_outliers` must be TRUE or FALSE")
  expect_error(ind_dfm(mfbdfm_example_data, sv_process = "ar1", stochastic_volatility = FALSE),
               "switches off")
  expect_error(ind_dfm(mfbdfm_example_data, sv_process = "garch"), "should be one of")
  expect_error(ind_dfm(mfbdfm_example_data, factor_outliers = TRUE,
                       priors = dfm_priors("ind_dfm", factor_outliers = list(nu = 0))),
               "factor_outliers$nu", fixed = TRUE)
  expect_error(ind_dfm(mfbdfm_example_data, sv_process = "ar1",
                       priors = dfm_priors("ind_dfm", sv_ar1 = list(phi0 = 1))),
               "inside (-1, 1)", fixed = TRUE)
  expect_error(fcast_dfm(mfbdfm_example_data, factor_outliers = TRUE), "ind_dfm() only so far", fixed = TRUE)
  expect_error(fcast_dfm(mfbdfm_example_data, sv_process = "ar1"), "ind_dfm() only so far", fixed = TRUE)
})


test_that("a fit with factor outliers and an AR(1) volatility can be continued (#182)", {
  ctl <- function(...) dfm_control("ind_dfm", verbose = FALSE, h_max = Inf, ...)
  a <- ind_dfm(mfbdfm_example_data, length_sample = 10, burn_in = 2, factor_outliers = TRUE,
               sv_process = "ar1", control = ctl(seed = 4))
  b <- ind_dfm(mfbdfm_example_data, length_sample = 5, burn_in = 0, factor_outliers = TRUE,
               sv_process = "ar1", control = ctl(starting_values = a))
  expect_true(is.finite(b$pars$h_mu))
  # but not into a model without them
  expect_error(ind_dfm(mfbdfm_example_data, length_sample = 5, burn_in = 0,
                       control = ctl(starting_values = a)), "different model specification")
})
