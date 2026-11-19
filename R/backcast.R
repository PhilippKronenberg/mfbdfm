#' Fit an AR(1) benchmark model and nowcast the target
#'
#' Estimates an AR(1) model on the target series and produces a one-step
#' nowcast with variance. Used as the benchmark model in the
#' out-of-sample evaluation.
#'
#' @param flows Named list of `ts` objects containing `target`.
#' @param stocks Named list of `ts` objects (unused, kept for a uniform
#'   interface with [run_wai_adj()]).
#' @param target Character, name of the target series in `flows`.
#' @param date Numeric (decimal time), evaluation date used in the file
#'   name when saving.
#' @param dataset_used Character, dataset label used as sub-directory
#'   when saving.
#' @param stochastic_volatility Logical, unused; kept for a uniform
#'   interface with [run_wai_adj()].
#' @param output_dir Directory to save the fit to, or `NULL` (default) to
#'   skip saving. When given, the fit is saved as
#'   `file.path(output_dir, dataset_used, "fit_<date>.Rda")`.
#'
#' @return Invisibly, a list with elements `nowcast` and `nowcast_var`.
#'
#' @importFrom stats arima predict
#' @examples
#' \donttest{
#' data(data_ch_dataset_test)
#' fit <- run_ar(flows = data_ch_dataset_test$flows, stocks = NULL,
#'               target = "ch.seco.gdp.real.gdp.ssa",
#'               date = 2024.5, dataset_used = "example")
#' fit$nowcast
#' }
#' @export
run_ar <- function(flows, stocks, target, date, dataset_used, stochastic_volatility = TRUE,
                   output_dir = NULL){

  gdpdta <- flows[[target]]

  # Estimate AR Model
  fit <- arima(gdpdta,order = c(1,0,0))
  mod <- list("nowcast" = predict(fit, h = 1)$pred,
              "nowcast_var" = predict(fit, h = 1)$se^2)

  if(!is.null(output_dir)){
    fit_dir <- file.path(output_dir, dataset_used)
    dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
    save(mod, file = file.path(fit_dir, paste0("fit_",round(date,3),".Rda")))
  }

  invisible(mod)

}


#' Fit the WAI dynamic factor model at a given evaluation date
#'
#' Runs [ind_dfm()] with the settings used in the WAI out-of-sample
#' evaluation and windows the factor and nowcast output to the
#' evaluation date.
#'
#' @param flows Named list of `ts` objects containing `target`.
#' @param stocks Named list of `ts` objects.
#' @param target Character, name of the target series in `flows`.
#' @param date Numeric (decimal time), evaluation date; the factor is cut
#'   at this date.
#' @param dataset_used Character, dataset label used as sub-directory
#'   when saving.
#' @param output_dir Directory to save the fit to, or `NULL` (default) to
#'   skip saving. When given, the fit is saved as
#'   `file.path(output_dir, dataset_used, "fit_<date>.Rda")`.
#' @param extend_to Numeric (decimal time) or `NULL` (default). Passed to
#'   [ind_dfm()], which pads the panel to this date so the factor is forecast
#'   past the data. When given, the factor and its variance are kept up to
#'   `extend_to` instead of being cut at `date`, and `fit$internal$t2` records
#'   where the observed data ends. The nowcast is cut, as without it, at the
#'   quarter after the last published GDP; the padding only guarantees that
#'   quarter is there, which without it happens only once the data covers the
#'   whole quarter.
#' @param control Optional settings from [dfm_control()], passed to
#'   [ind_dfm()], e.g. `dfm_control("ind_dfm", verbose = FALSE)` for a quiet
#'   fit or `scale_exclude` (#190).
#'
#' @details
#' Every modelling argument is passed straight through to [ind_dfm()], and the
#' defaults are the ones this wrapper has always used, so existing results are
#' unaffected: `p = 1`, 5000 retained draws after 1000 burn-in, unthinned, with
#' both stochastic volatility and serial correlation on. They are arguments
#' rather than hard-coded values so that a short chain can check the wiring —
#' which is what the example below does — and so that the wrapper does not
#' silently withhold settings the model supports. `length_sample`'s default
#' differs from [run_fcast()]'s 1000 deliberately: that is what each wrapper has
#' always run.
#'
#' @return Invisibly, the windowed `ind_dfm` fit object.
#'
#' @inheritParams ind_dfm
#' @importFrom stats window time frequency
#' @examples
#' \donttest{
#' # Short chain on the shipped data; a real evaluation uses the defaults, which
#' # run for minutes to tens of minutes.
#' data(mfbdfm_example_data)
#' d <- mfbdfm_example_data
#' out <- tempfile(); dir.create(out)
#'
#' set.seed(1)
#' fit <- run_wai_adj(flows = d$flows, stocks = d$stocks, target = d$target,
#'                    date = 2023, dataset_used = "example",
#'                    length_sample = 20, burn_in = 5,
#'                    output_dir = out)
#' fit$nowcast
#' list.files(out, recursive = TRUE)
#' unlink(out, recursive = TRUE)
#' }
#' @export
run_wai_adj <- function(flows, stocks, target, date, dataset_used,
                        p = 1,
                        length_sample = 5000, burn_in = 1000, thinning = 1,
                        stochastic_volatility = TRUE, serial_correlation = TRUE,
                        fat_tails = FALSE, time_varying_mean = FALSE,
                        factor_outliers = FALSE,
                        sv_process = c("random_walk", "ar1"),
                        priors = dfm_priors("ind_dfm"), control = NULL,
                        output_dir = NULL, extend_to = NULL){

  if(!is.null(extend_to) &&
     (!is.numeric(extend_to) || length(extend_to) != 1L || !is.finite(extend_to))){
    stop("`extend_to` must be NULL or a single finite decimal time, not ",
         deparse(extend_to), ".", call. = FALSE)
  }

  mod <- ind_dfm(flows = flows,
                 stocks = stocks,
                 target = target,
                 burn_in = burn_in,
                 length_sample = length_sample,
                 thinning = thinning,
                 p = p,
                 plots = FALSE,
                 extend_to = extend_to,
                 stochastic_volatility = stochastic_volatility,
                 serial_correlation = serial_correlation,
                 fat_tails = fat_tails,
                 time_varying_mean = time_varying_mean,
                 factor_outliers = factor_outliers,
                 sv_process = match.arg(sv_process),
                 priors = priors,
                 control = control)

  # trim_to() rather than window(): the requested end is often past the series,
  # where window() leaves it untouched but warns "'end' value not changed".
  # Four such warnings per call, carrying no information. Same treatment as
  # run_fcast(), per the parity rule - the two wrappers should not differ in
  # how noisy they are.
  target_end <- as.numeric(tail(time(flows[[target]]), 1)) + 0.25
  # With `extend_to` the factor runs on past `date` as a forecast, and is kept.
  factor_end <- if(is.null(extend_to)) date else max(date, extend_to)
  mod$factor <- trim_to(mod$factor, factor_end)
  mod$factor_var <- trim_to(mod$factor_var, factor_end)
  mod$nowcast <- trim_to(mod$nowcast, target_end)
  mod$nowcast_var <- trim_to(mod$nowcast_var, target_end)

  if(!is.null(output_dir)){
    fit_dir <- file.path(output_dir, dataset_used)
    dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
    save(mod, file = file.path(fit_dir, paste0("fit_",round(date,3),".Rda")))
  }

  invisible(mod)

}


#' Cut a series at `end`, but only when that actually trims something
#'
#' `window(x, end = e)` warns "'end' value not changed" when `e` is at or past
#' the end of `x`. That is the normal case when an evaluation date sits beyond
#' the available data, and the warning carries no information, so it is avoided
#' rather than suppressed.
#'
#' @details
#' The comparison carries a tolerance, because evaluation dates travel through
#' this workflow rounded to three decimals -- `round(date, 3)` appears in the
#' driver scripts and in the fit file names -- while a series' own grid points
#' are not rounded. At frequency 48 the last week of 2021 is 2021.979167, which
#' rounds *down* to 2021.979, so an exact comparison silently dropped the very
#' observation the date names: fits came out one period short (measured 1557
#' against 1558) with no warning, since the whole point of this function is that
#' it does not warn.
#'
#' A tenth of a period is the tolerance. It is comfortably above the 5e-4 worst
#' case from rounding to three decimals and far below the spacing between grid
#' points, so it can pull a rounded date back onto the point it names but can
#' never reach the next one.
#'
#' @noRd
#' @importFrom stats window time frequency
trim_to <- function(x, end){

  if(is.null(x) || !length(x)) return(x)

  tol <- 0.1 / frequency(x)

  last <- as.numeric(tail(time(x), 1))
  if(!is.finite(end) || end + tol >= last) return(x)

  window(x, end = end + tol)

}


#' Fit the multi-factor model at a given evaluation date
#'
#' Runs [fcast_dfm()] at one evaluation date and windows the factor and
#' nowcast output to it. The multi-factor counterpart of [run_wai_adj()],
#' with the same arguments, the same file layout and the same
#' no-side-effects-by-default rule, so the two can be driven by the same
#' backcasting loop.
#'
#' @details
#' Note what `target` does and does not do here. [fcast_dfm()] estimates every
#' series jointly and `target` only selects which nowcast is surfaced at the top
#' level -- unlike [run_wai_adj()], where the target is what identifies the
#' factor. Results for every series remain in `ncst` and `data_hf` on the
#' returned object.
#'
#' `q` is the setting that has no counterpart in [run_wai_adj()]: the
#' single-factor model has exactly one factor by construction, so a
#' multi-factor sweep varies `q` where the WAI sweep varies the dataset.
#'
#' @inheritParams run_wai_adj
#' @inheritParams fcast_dfm
#' @param q Integer, number of factors, passed to [fcast_dfm()].
#' @param extend Numeric, years by which to extend the dataset past its end
#'   before estimating, passed to [fcast_dfm()]. **Required for this function to
#'   nowcast at all**, and the reason it defaults to a non-`NULL` value here.
#'   At a real-time evaluation date the target's last observation is one or two
#'   quarters old, so the quarter actually being nowcast lies beyond the data;
#'   without extending, [fcast_dfm()] produces values only over the observed
#'   span and every result is an in-sample fit rather than a forecast. The
#'   default of half a year covers the current quarter and the next.
#' @param ncores Integer or `NULL`, passed to [fcast_dfm()] to parallelise
#'   the rotation step.
#' @param control Optional settings from [dfm_control()], passed to
#'   [fcast_dfm()]. Use `dfm_control("fcast_dfm", strict = TRUE)` to run the
#'   rotation as specified in the online appendix, or
#'   `dfm_control("fcast_dfm", verbose = FALSE)` to silence the progress
#'   messages and the progress bar in a sweep.
#' @param on_error Character, what to do when [fcast_dfm()] fails: `"stop"`
#'   (the default, the error propagates) or `"warn"`, which converts it into a
#'   warning naming the vintage and returns `NULL` for that vintage. Matched
#'   with [match.arg()]. `"warn"` is for the expanding-window loops in
#'   `analysis/`, where one vintage that fails to converge should not discard
#'   the dozens already estimated; the caller is then responsible for skipping
#'   the `NULL`. The warning has condition class
#'   `"mfbdfm_warning_fit_failed"` -- see [dfm_control()] on muffling.
#'
#' @return Invisibly, the windowed `fcast_dfm` fit object, or `NULL` if the fit
#'   failed and `on_error = "warn"`.
#'
#' @seealso [run_wai_adj()] for the single-factor equivalent, [fcast_dfm()]
#'   for the model itself.
#'
#' @importFrom stats window time
#' @examples
#' \donttest{
#' # Short chain on the shipped data; a real evaluation uses the defaults.
#' data(mfbdfm_example_data)
#' d <- mfbdfm_example_data
#' set.seed(1)
#' fit <- run_fcast(flows = d$flows, stocks = d$stocks, target = d$target,
#'                  date = 2023, dataset_used = "example",
#'                  q = 2, length_sample = 20, burn_in = 5)
#' fit$nowcast
#' }
#'
#' @family model fitting functions
#' @export
run_fcast <- function(flows, stocks, target, date, dataset_used,
                      q = 2, p = 1,
                      length_sample = 1000, burn_in = 1000, thinning = 1,
                      stochastic_volatility = TRUE, serial_correlation = TRUE,
                      extend = 0.5,
                      ncores = NULL, control = NULL, output_dir = NULL,
                      on_error = c("stop", "warn")){

  on_error <- match.arg(on_error)

  fit_one <- function(){
    fcast_dfm(flows = flows,
              stocks = stocks,
              target = target,
              q = q,
              p = p,
              burn_in = burn_in,
              length_sample = length_sample,
              thinning = thinning,
              plots = FALSE,
              extend = extend,
              stochastic_volatility = stochastic_volatility,
              serial_correlation = serial_correlation,
              ncores = ncores,
              control = control)
  }

  # With "stop" the call is made directly rather than inside tryCatch(), so the
  # default path is untouched: the error surfaces with its own call and
  # traceback, not re-signalled from a handler.
  if(identical(on_error, "stop")){

    mod <- fit_one()

  } else {

    mod <- tryCatch(fit_one(), error = function(e){
      mfbdfm_warn(paste0("fcast_dfm() failed at vintage ", format(date),
                         " (dataset \"", dataset_used, "\"): ",
                         conditionMessage(e),
                         "\n  Returning NULL for this vintage; nothing was ",
                         "written to `output_dir`."),
                  "mfbdfm_warning_fit_failed")
      NULL
    })

    if(is.null(mod)) return(invisible(NULL))

  }

  # Window to the evaluation date, as run_wai_adj() does. The factor is a
  # q-column matrix here rather than a single series, but window() handles both.
  #
  # trim_to() rather than window() directly: the requested end often lies beyond
  # the series, in which case window() leaves it untouched but emits
  # "'end' value not changed". That warning carries no information here - there
  # was simply nothing to trim - and a wrapper that warns on ordinary use trains
  # people to ignore its warnings.
  mod$factor <- trim_to(mod$factor, date)
  mod$factor_var <- trim_to(mod$factor_var, date)

  target_end <- as.numeric(tail(time(flows[[target]]), 1)) + 0.25
  mod$nowcast <- trim_to(mod$nowcast, target_end)
  mod$nowcast_var <- trim_to(mod$nowcast_var, target_end)

  if(!is.null(output_dir)){
    fit_dir <- file.path(output_dir, dataset_used)
    dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
    save(mod, file = file.path(fit_dir, paste0("fit_", round(date, 3), ".Rda")))
  }

  invisible(mod)

}


#' Extract the nowcast from a fit object
#'
#' @param fit A fit object from [run_ar()] or [run_wai_adj()].
#' @param model Character, which kind of fit `fit` is: `"ar"` for the AR
#'   benchmark (whose nowcast is already a single value) or `"wai"` for the
#'   dynamic factor model (whose nowcast is a series, of which the last value
#'   is taken). Matched with [match.arg()].
#'
#' @return The nowcast value.
#' @examples
#' fit <- list(nowcast = stats::ts(c(0.3, 0.5), start = 2024, frequency = 4))
#' retrieve_nowcast(fit, model = "wai")
#' @seealso [mfbdfm_nowcast()], which is the accessor to reach for with an
#'   [ind_dfm()] or [fcast_dfm()] fit in hand: it dispatches on the fit's
#'   class rather than taking a `model` string, and returns the whole nowcast
#'   path with its credible band. This function exists for the
#'   [run_ar()]/[run_wai_adj()] backcast workflow, which also needs the AR
#'   benchmark, and returns only the latest value.
#' @family backcasting functions
#' @export
retrieve_nowcast <- function(fit, model = c("ar", "wai")){

  # previously an if/if chain with no else: an unmatched `model` left `ncst`
  # undefined and the user got "object 'ncst' not found", naming neither the
  # argument nor the expectation
  model <- match.arg(model)

  switch(model,
         ar  = fit$nowcast,
         wai = tail(fit$nowcast, 1))

}

#' Extract the nowcast variance from a fit object
#'
#' @inheritParams retrieve_nowcast
#'
#' @return The nowcast variance.
#' @examples
#' fit <- list(nowcast_var = stats::ts(c(0.02, 0.04), start = 2024, frequency = 4))
#' retrieve_nowcast_var(fit, model = "wai")
#' @seealso [mfbdfm_nowcast()], which reports the posterior standard deviation
#'   and credible bounds alongside the nowcast for an [ind_dfm()] or
#'   [fcast_dfm()] fit. See [retrieve_nowcast()] for why both exist.
#' @family backcasting functions
#' @export
retrieve_nowcast_var <- function(fit, model = c("ar", "wai")){

  model <- match.arg(model)

  switch(model,
         ar  = fit$nowcast_var,
         wai = tail(fit$nowcast_var, 1))

}


#' Extract WAI growth, level and year-over-year tables from a saved fit
#'
#' Loads a saved `ind_dfm` fit (an `.Rda` file containing an object `mod`)
#' and derives long-format tables of the weekly growth rate (with 95%
#' bands), the cumulated level index (rebased so that the mean of the last
#' quarter of 2019 equals 100), and year-over-year growth, as used by the
#' plotting scripts and by [export_wai_web()].
#'
#' @param file_path Path to a fit `.Rda` file containing an object `mod`
#'   with elements `factor` and `factor_var`.
#'
#' @return A list of data frames: `tab_wai_yoy_full`, `tab_wai_yoy`,
#'   `tab_gr_full`, `tab_gr_qoq`, `tab_gr_lv`, `tab_gr_lv_full`.
#'   `tab_gr_full` and `tab_gr_lv_full` carry `min`/`max` columns holding the
#'   95% band; `tab_gr_qoq`, `tab_gr_lv` and `tab_wai_yoy` are the narrow
#'   `time`/`name`/`value` shape the analytics helpers consume.
#'
#' @importFrom zoo zoo as.yearmon
#' @importFrom tidyr pivot_longer
#' @importFrom dplyr select %>%
#' @importFrom stats ts time window frequency
#' @examples
#' \donttest{
#' # Needs a fit file, and run_wai_adj() is what makes one - so this example
#' # produces the file it then reads, on a short chain.
#' data(mfbdfm_example_data)
#' d <- mfbdfm_example_data
#' out <- tempfile(); dir.create(out)
#'
#' set.seed(1)
#' run_wai_adj(flows = d$flows, stocks = d$stocks, target = d$target,
#'             date = 2023, dataset_used = "example",
#'             length_sample = 20, burn_in = 5, output_dir = out)
#'
#' result_wai <- extract_wai_data(file.path(out, "example", "fit_2023.Rda"))
#' head(result_wai$tab_gr_qoq)
#' unlink(out, recursive = TRUE)
#' }
#' @export
extract_wai_data <- function(file_path) {
  # Load model object
  load(file_path)
  if (exists("mod", inherits = FALSE)) {
    out <- mod
  } else {
    stop("File does not contain a fit object named 'mod': ", file_path)
  }

  # Dates for the irregular weekly ts (7th, 14th, 21st, 28th), taken from the
  # fit itself.
  #
  # This used to be a hard-coded `dec2week(seq(1990, 2025 + 47/48, 1/48))`, and
  # the level-bound merge below is where that bites: zoo() silently RECYCLES its
  # data to the length of `order.by` rather than erroring, so any fit shorter
  # than the 1728-period grid had its level index wrapped around and re-dated,
  # and the bounds were then computed off the wrong values. It went unnoticed
  # because lv_max/lv_min were never returned - tab_gr_lv surfaced only the
  # (correct) index column. They are returned now, via tab_gr_lv_full, so the
  # grid has to come from the data.
  dates <- dec2week(as.numeric(time(out$factor)))

  # Growth rate series
  res_gr <- zoo(
    x = cbind(out$factor,
              out$factor + 1.96 * sqrt(out$factor_var),
              out$factor - 1.96 * sqrt(out$factor_var)),
    order.by = dates
  )

  tab_gr <- data.frame("mean" = as.numeric(res_gr[,1]),
                       "max" = as.numeric(res_gr[,2]),
                       "min" = as.numeric(res_gr[,3]),
                       "time" = time(res_gr)) %>%
    pivot_longer(-c(time, min, max))

  tab_gr_full <- tab_gr
  tab_gr_qoq <- tab_gr %>% select(time, name, value)
  # Level index series
  gr <- (1 + out$factor/100)^(1/48) - 1
  gr <- window(gr, start = time(out$factor)[[1]], end = time(out$factor)[length(out$factor)])

  # Compound the NET rate `gr` as (1 + gr), not exp(gr).
  #
  # gr is already a net per-period rate - (1 + factor/100)^(1/48) - 1 - so the
  # gross growth factor is (1 + gr), and the loop used to apply exp(gr) instead.
  # exp(x) > 1 + x for every x != 0, so the error was ONE-SIGNED: it could only
  # push the level up, never down, and it accumulated. Its size is ~gr^2/2 per
  # period, negligible while the weekly factor is small but not while it swings
  # by tens of percent - sum(gr^2/2) over 2020 alone was 0.00078 against 0.00044
  # for all 35 other years combined. The result was a level index that stepped
  # permanently ~0.08 index points above GDP during 2020 and never came back.
  #
  # (1 + gr) is exactly (1 + factor/100)^(1/48), so the cumulation is a cumprod
  # of the gross factors and the loop is gone.
  idx <- 100 * cumprod(as.numeric(1 + gr))

  idx_ts <- ts(idx, start = time(out$factor)[1], frequency = frequency(out$factor))

  # Rebase to the mean of the last quarter of 2019. A fit that does not span
  # that window used to leave `valid_indices` empty, making the base mean(NULL)
  # = NaN and every level value NaN - silently, including in this function's own
  # documented example, which fits from 2021. Fall back to the first
  # observation and say so rather than returning a table of NaN.
  expected_times <- 2019 + (36:47) / 48
  indices <- findInterval(expected_times, time(idx_ts))
  valid_indices <- indices[indices > 0 & indices <= length(idx_ts)]
  if (length(valid_indices) == 0) {
    warning("Fit does not cover the 2019Q4 base window; rebasing the level ",
            "index to its first observation instead. Level values are not ",
            "comparable with those from a fit that does cover it.",
            call. = FALSE)
    idx_ts_base <- idx_ts[1]
  } else {
    idx_ts_base <- mean(idx_ts[valid_indices])
  }
  idx_ts <- 100 * idx_ts / idx_ts_base

  # Level bounds: scale the index by the per-period growth implied by each
  # growth-rate bound. `dates` now indexes both operands, so the merge is an
  # exact one-to-one alignment rather than a partial one.
  merged_max <- merge(zoo(idx_ts, order.by = dates), (1 + res_gr[,2]/100)^(1/48), all = FALSE)
  merged_min <- merge(zoo(idx_ts, order.by = dates), (1 + res_gr[,3]/100)^(1/48), all = FALSE)

  lv_max <- ts(merged_max[,1] * merged_max[,2], start = time(out$factor)[1], frequency = frequency(out$factor))
  lv_min <- ts(merged_min[,1] * merged_min[,2], start = time(out$factor)[1], frequency = frequency(out$factor))

  res_lv <- zoo(x = cbind(idx_ts, lv_max, lv_min), order.by = dates)

  tab_gr_lv <- data.frame("mean" = as.numeric(res_lv[,1]),
                          "time" = time(res_lv)) %>%
    pivot_longer(-time)

  # Same series with the bounds attached, shaped like tab_gr_full. Kept
  # separate from tab_gr_lv, whose narrow time/name/value shape the analytics
  # helpers depend on.
  tab_gr_lv_full <- data.frame("mean" = as.numeric(res_lv[,1]),
                               "max" = as.numeric(res_lv[,2]),
                               "min" = as.numeric(res_lv[,3]),
                               "time" = time(res_lv)) %>%
    pivot_longer(-c(time, min, max))

  # Year-over-year growth. `idx_ts - lag(idx_ts)` is ts arithmetic, so the
  # result already carries the correct time base; it used to be re-wrapped with
  # a hard-coded start = c(1991, 1), which is only right for a fit starting in
  # 1990.
  wai_yoy <- 100 * (idx_ts - stats::lag(idx_ts, k = -48)) / stats::lag(idx_ts, k = -48)

  res_wai_yoy <- zoo(
    x = wai_yoy,
    order.by = dec2week(as.numeric(time(wai_yoy)))
  )

  tab_wai_yoy <- data.frame("mean" = as.numeric(res_wai_yoy[,1]),
                            "time" = time(res_wai_yoy)) %>%
    pivot_longer(-time)

  tab_wai_yoy_full <- tab_wai_yoy

  return(list(
    tab_wai_yoy_full = tab_wai_yoy_full,
    tab_wai_yoy = tab_wai_yoy,
    tab_gr_full = tab_gr_full,
    tab_gr_qoq = tab_gr_qoq,
    tab_gr_lv = tab_gr_lv,
    tab_gr_lv_full = tab_gr_lv_full
  ))
}
