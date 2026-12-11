#' Estimate a multi-factor mixed-frequency dynamic factor model
#'
#' Estimates the Bayesian multi-factor mixed-frequency dynamic factor model
#' of Eckert, Kronenberg, Mikosch & Neuwirth (2025) by Markov chain Monte
#' Carlo. Flow and stock indicator series of different frequencies are
#' combined into `q` common factors, from which high-frequency estimates and
#' nowcasts are derived for every input series.
#'
#' @details
#' This is a different model from [ind_dfm()], not a multi-factor setting of
#' it. The two differ in how the factors are identified, in their priors,
#' and in how the autoregressive coefficients are drawn:
#'
#' \describe{
#'   \item{Identification}{[ind_dfm()] identifies the factor *during* sampling,
#'     by fixing the loading on `target` to one and shrinking that series'
#'     measurement error toward zero, so the factor is directly interpretable
#'     as the target's growth rate. `fcast_dfm()` instead samples an
#'     unidentified model and resolves the rotational indeterminacy
#'     afterwards: every draw is rotated onto a common reference by
#'     orthogonal Procrustes, then one global rotation is chosen to make the
#'     average loading matrix close to its varimax rotation.}
#'   \item{Priors}{`fcast_dfm()` uses uninformative priors throughout; no
#'     series is treated specially.}
#'   \item{Factor dynamics}{The factors follow a VAR(`p`) whose coefficients
#'     are drawn by Metropolis-Hastings with a stationarity constraint,
#'     rather than the conjugate Gibbs step used by [ind_dfm()]. A single
#'     stochastic volatility path is shared by all `q` factors.}
#' }
#'
#' Because identification differs, `fcast_dfm(q = 1)` is **not** equivalent to
#' [ind_dfm()]. Use [ind_dfm()] for the target-anchored single-factor model of
#' Kronenberg (2026), and `fcast_dfm()` for the multi-factor model.
#'
#' # Maturity
#'
#' The **sampler is validated by simulation recovery**: data generated from a
#' known `q`-factor process is recovered at the trace R-squared values published
#' for this model (Eckert et al. 2025, Table 1, columns 6-8), with the paper's
#' figure inside the 95% interval of the Monte Carlo mean in all three cells --
#' including the misspecified `q_f = 2, q_hat = 1` cell, which acts as a negative
#' control by scoring around 0.4 rather than high. (`dev/mc_recovery.R`, #52.)
#'
#' The **post-hoc rotation is not** so validated, and cannot be by that measure:
#' the trace R-squared is rotation-invariant by construction, so it is blind to
#' the rotation step -- measured directly, unrotated 0.868 against rotated 0.869.
#' A test that does exercise it, agreement of the loading matrix across seeds,
#' shows the rotation doing real work (0.62 to 0.88 in the worst case) but not
#' reaching uniqueness: runs at different seeds still settle on visibly different
#' rotations. The likely cause is the stopping rule, which uses the mean of the
#' Givens angles where the online appendix specifies the sum; see #46.
#'
#' So the factors and the nowcasts are on solid ground, while the *sign and
#' scale of individual loadings* should not be read as unique across runs.
#' [ind_dfm()], whose factor is identified during sampling rather than
#' afterwards, remains the settled entry point.
#'
#' `target` does not enter the estimation. It names the series whose nowcast
#' is surfaced at the top level of the return value for convenience; results
#' for every series remain available in `ncst` and `data_hf`.
#'
#' @inheritSection ind_dfm Degenerate input series
#' @inheritSection ind_dfm Missing values and the absence of an na_action argument
#' @inheritSection ind_dfm Character arguments are case-sensitive
#'
#' @section Reproducibility across seeds:
#' Measured the same way as for [ind_dfm()] (see `?ind_dfm`): five seeds at
#' `length_sample = 300`, `burn_in = 100`, `q = 2`, on `data_ch_dataset_test`
#' windowed from 2019, pairwise over all ten pairs of seeds. Factors are
#' identified only up to rotation and sign, so each factor is matched to
#' whichever factor of the other fit it correlates with most strongly in
#' absolute value, and the loadings are permuted onto a common order with them.
#'
#' \tabular{lll}{
#'   **component** \tab **worst pair** \tab **best pair** \cr
#'   `nowcast`     \tab 0.981         \tab 1.000         \cr
#'   `factor`      \tab 0.454         \tab 0.998         \cr
#'   `pars$lambda` \tab 0.805         \tab 1.000
#' }
#'
#' The nowcast path is close to as reproducible as [ind_dfm()]'s, and the
#' factors and loadings are far less so. A path correlation hides the level of
#' the latest quarter, which on this panel and chain length still differs
#' clearly between seeds. That is a property of the model, not a defect:
#' the chain samples an unidentified system and the rotation is resolved
#' afterwards, and the post-hoc rotation does not reach uniqueness across runs.
#' The nowcast is invariant to the rotation, which is why it is unaffected. Do
#' not read a factor from a single run as the factor; the nowcast is the
#' quantity to compare across runs.
#'
#' Perturbing the inputs by noise of `.Machine$double.eps` scale, with the seed
#' held fixed, moved the nowcast by 1.5e-16 at most and left both factors
#' matched at correlation 1. Both measurements are asserted against in the
#' extended test suite (`MFBDFM_EXTENDED_TESTS=true`).
#'
#' @param flows Either an [mfbdfm_data()] object carrying all series and
#'   their flow/stock classification, or a named list of `ts` objects treated
#'   as flow variables, or
#'   `NULL`. Must contain `target` if `stocks` does not.
#' @param stocks Named list of `ts` objects treated as stock variables, or
#'   `NULL`.
#' @param target Character, name of the series of interest (e.g.
#'   `"ch.seco.gdp.real.gdp.ssa"`). Must be present in `flows` or `stocks`.
#'   Does not affect estimation; see Details.
#' @param p Integer, number of lags in the factor VAR.
#' @param q Integer, number of factors. Must be smaller than the number of
#'   input series.
#' @param length_sample Integer, number of posterior draws to keep.
#' @param burn_in Integer, number of initial draws to discard. `0` is
#'   allowed, which is what the second leg of a continued chain wants --
#'   see [dfm_control()]'s `starting_values`.
#' @param thinning Integer, keep every `thinning`-th draw after burn-in.
#' @param plots Logical, if `TRUE` draw diagnostic plots of the factors,
#'   stochastic volatility and trace plots during sampling.
#' @param extend Numeric or `NULL`. If given, the dataset is extended by this
#'   many years with zeros so forecasts can be produced.
#' @param stochastic_volatility Logical, include stochastic volatility in the
#'   factor state equation.
#' @param serial_correlation Logical, model serial correlation in the
#'   measurement errors. If `FALSE`, the autocorrelations are fixed near zero.
#' @param fat_tails Logical. Student-t measurement errors, as in [ind_dfm()]:
#'   a weekly cell's error variance is `sigma * kappa`, `kappa ~ IG(nu/2, nu/2)`
#'   with `nu` from `priors$kappa`; a lower-frequency observation has one
#'   `kappa`, shared by the weeks of its period. Unlike in [ind_dfm()] the
#'   target gets one too, as nothing anchors it here. The factor redraw of the
#'   evaluation phase, which gives `fit$factor`, weights each cell by the
#'   posterior mean of `1/kappa`. Experimental (#189); default `FALSE`.
#' @param time_varying_mean Logical. A trend in the target's mean growth, as in
#'   [ind_dfm()]. Not implemented for this model yet: `TRUE` is an error.
#'   Default `FALSE`.
#' @param factor_outliers Logical. Student-t factor innovations: the q factors'
#'   innovation is `exp(h_t) * sqrt(o_t) * z_t` with one multiplier
#'   `o_t ~ IG(nu/2, nu/2)` per week, shared by the factors, and `nu` from
#'   `priors$factor_outliers` (Antolín-Díaz, Drechsel and Petrella 2024). A
#'   large common shock can then be carried by the factors in that week, which
#'   the stochastic volatility here cannot do, as its spread is normalised away
#'   on every draw. Experimental (#189); default `FALSE`.
#' @param sv_process A stationary volatility process, as in [ind_dfm()]. Not
#'   implemented for this model, whose volatility path's level is normalised
#'   away on every draw: anything but `"random_walk"` is an error.
#' @param ncores Integer or `NULL`. Number of cores for the rotation step,
#'   which is run in parallel via \pkg{doParallel} when supplied.
#' @param priors Prior specification from [dfm_priors()]. The default
#'   reproduces the published priors exactly. Note that the loading prior
#'   carries the identification -- it must stay diffuse for the post-hoc
#'   rotation to work; see [dfm_priors()].
#' @param control Optional numerical and algorithmic settings from
#'   [dfm_control()], or a named list of them. Bundles the rotation stopping
#'   rule and the stability bounds that were previously hard-coded. Omit it (the
#'   default) and the published behaviour is reproduced exactly;
#'   `dfm_control("fcast_dfm", strict = TRUE)` switches the rotation to the
#'   algorithm as specified in the online appendix, and
#'   `dfm_control("fcast_dfm", verbose = FALSE)` silences the progress messages
#'   and the progress bar. `seed` and `starting_values` there make a fit
#'   reproducible on its own terms and let a chain be continued.
#'
#' @return An object of class `"fcast_dfm"`: a list with components
#'   \describe{
#'     \item{factor}{`ts` matrix of the `q` posterior mean factors, on the
#'       model's own standardized scale and covering the `2*(k - 1)` latent
#'       periods the distributed-lag aggregation reaches back into as well as
#'       the sample. (`ind_dfm()` annualizes and de-standardizes its `factor`;
#'       the counterpart of this component there is `factor_std`.)}
#'     \item{factor_var}{`ts` matrix of the corresponding variances.}
#'     \item{target}{Character, the series named by `target`.}
#'     \item{nowcast, nowcast_var}{`ts`, posterior mean and variance of the
#'       nowcast for `target`, extracted from `ncst`.}
#'     \item{pars}{List of posterior means (`lambda`, `phi`, `sigma`, `rho`,
#'       `rho_var`, `h`) and the model dimensions (`n`, `q`, `p`, `s`, `t`,
#'       `k`).}
#'     \item{pars_dist}{List of posterior spreads -- `sd` and the 2.5%/97.5%
#'       quantiles -- for `lambda`, `phi`, `sigma`, `rho` and `h`, read out of
#'       the rotated draws at fit time. The posterior *mean* stays in `pars`,
#'       so the two cannot disagree. There is deliberately no `omega` entry:
#'       `omega` is drawn here but not packed into the rotated draws these
#'       summaries are read from (its draws are in `draws`). Used by
#'       [mfbdfm_table_loadings()] and [mfbdfm_table_parameters()].}
#'     \item{ncst}{List with `mean` and `var`, each a named list of nowcasts
#'       for every input series at its own frequency.}
#'     \item{data}{`ts` matrix of the prepared (standardized) data, in which
#'       `0` encodes a missing observation.}
#'     \item{data_raw}{The input series, as supplied.}
#'     \item{data_hf}{List with `mean` and `var`, each a named list of
#'       high-frequency growth-rate estimates for every input series.}
#'     \item{data_augmented}{`ts` matrix of the augmented dataset.}
#'     \item{data_augmented_rescaled}{The same, back on each series' original
#'       scale.}
#'     \item{inventory}{Data frame describing the series (see
#'       [create_inventory()]).}
#'     \item{target_series}{List collecting everything about `target` for
#'       inspection: `nowcast` (a data frame of `time`, `observed`, `mean`,
#'       `lower`, `upper` at the target's own frequency) and
#'       `high_frequency` (the same columns for the high-frequency growth
#'       estimate). See [fcast_dfm_methods].}
#'     \item{draws}{The retained posterior draws, **after rotation and
#'       identification** (see [mfbdfm_draws]), or `NULL` with
#'       `keep_draws = FALSE` in [dfm_control()]. Present by default; this is
#'       what [mfbdfm_diagnostics()] reads.}
#'     \item{priors, control}{The resolved [dfm_priors()] and [dfm_control()]
#'       objects the fit ran under, including the defaults when nothing was
#'       passed; see [ind_dfm()] for what "resolved" covers and why
#'       `control$starting_values` is elided. `print()` and `summary()` show the
#'       full specification, and flag a fit whose identifying prior was
#'       overridden.}
#'     \item{rng}{The random stream the fit ran under: `seed` (the
#'       [dfm_control()] setting, or `NULL`), `kind` ([RNGkind()]), `start`
#'       (the `.Random.seed` the sampler began from) and `end` (its position
#'       when the **sampler** finished, which is before the evaluation phase
#'       redraws the factors -- that is the position a continuation resumes
#'       from). Recorded whether or not a seed was given.}
#'     \item{final_state}{The sampler's last draw, **unrotated**, in its own
#'       parameter blocks (`f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`,
#'       `Xmat`, `indicators`). Pass the fit as [dfm_control()]'s
#'       `starting_values` to continue the chain from here; see there for why
#'       the two legs' *rotated* output is not comparable.}
#'     \item{internal}{`p`, `t2` and `h_full`, for parity with [ind_dfm()] --
#'       see there. All three are already available from `pars` in this class;
#'       the element exists so a consumer need not know which class it was
#'       handed. Not part of the API.}
#'     \item{call}{The matched call.}
#'   }
#'
# NOTE (not part of the example): \donttest rather than \dontrun, because this
# does work on the shipped data - it is only slow, since the post-hoc rotation
# scales with the number of retained draws. \donttest is run under
# --run-donttest, so the example stays checked; see the documentation
# conventions in CLAUDE.md.
#' @examples
#' \donttest{
#' data(mfbdfm_example_data)
#' set.seed(1)
#' fit <- fcast_dfm(mfbdfm_example_data, q = 2, length_sample = 20, burn_in = 5)
#' fit
#'
#' # an error margin from the posterior variance of the nowcast, and the
#' # nowcasts precise enough to use (see "Forecast horizon and error margins")
#' half_width <- 1.96 * sqrt(fit$nowcast_var)
#' utils::tail(cbind(nowcast = fit$nowcast, half_width = half_width), 4)
#' fit$nowcast[half_width < 0.5]
#' }
#'
# NOTE (not part of the documentation): the two sections below are inherited
# rather than restated, so the parity rule cannot be broken by editing one copy
# - they describe assumptions and horizon behaviour that both models share. The
# differences between the two (which step keeps the state equation stationary,
# where the scale is pinned) are named inside the shared text.
#' @inheritSection ind_dfm Assumptions
#' @inheritSection ind_dfm Forecast horizon and error margins
#'
#' @references
#' Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025).
#' Tracking economic activity with alternative high-frequency data.
#' *Journal of Applied Econometrics*, 40(3), 270-290.
#' \doi{10.1002/jae.3104}
#'
#' Kronenberg, P. (2026). A high-frequency GDP indicator for
#' Switzerland. *Swiss Journal of Economics and Statistics*, 162, 10.
#' \doi{10.1186/s41937-026-00157-w}
#'
#' @seealso [ind_dfm()] for the single-factor, target-anchored model,
#'   [mfbdfm_nowcast()] to extract the nowcasts from the fit, and
#'   [fcast_dfm_methods] for the methods the fit supports.
#'
#' @family model fitting functions
#' @import Matrix
#' @importFrom stats ts time frequency window plot.ts
#' @importFrom graphics par
#' @export
fcast_dfm <- function(flows = NULL,
                      stocks = NULL,
                      target,
                      p = 1,
                      q = 2,
                      length_sample = 1000,
                      burn_in = 1000,
                      thinning = 1,
                      plots = FALSE,
                      extend = NULL,
                      stochastic_volatility = TRUE,
                      serial_correlation = TRUE,
                      fat_tails = FALSE,
                      time_varying_mean = FALSE,
                      factor_outliers = FALSE,
                      sv_process = "random_walk",
                      ncores = NULL,
                      priors = dfm_priors("fcast_dfm"),
                      control = NULL){

  if(!is.logical(fat_tails) || length(fat_tails) != 1L || is.na(fat_tails)){
    stop("`fat_tails` must be TRUE or FALSE.", call. = FALSE)
  }
  if(!is.logical(factor_outliers) || length(factor_outliers) != 1L || is.na(factor_outliers)){
    stop("`factor_outliers` must be TRUE or FALSE.", call. = FALSE)
  }
  if(!identical(time_varying_mean, FALSE)){
    stop("`time_varying_mean = TRUE` is implemented for ind_dfm() only so far ",
         "(#181); fcast_dfm() has a constant mean.", call. = FALSE)
  }
  if(!identical(sv_process, "random_walk")){
    stop("`sv_process = \"ar1\"` is implemented for ind_dfm() only so far ",
         "(#182); fcast_dfm() normalises its volatility path's level away on ",
         "every draw, so it has no level to give a prior.", call. = FALSE)
  }

  check_priors(priors, "fcast_dfm")
  control <- resolve_control(control, "fcast_dfm")

  # accept either an mfbdfm_data object as the first argument, or the original
  # flows/stocks pair
  if(missing(target)) target <- NULL
  .d <- resolve_data_arg(flows, stocks, target)
  flows <- .d$flows; stocks <- .d$stocks; target <- .d$target

  # validate inputs early, naming the offending argument
  validate_model_inputs(flows = flows, stocks = stocks, target = target,
                        p = p, length_sample = length_sample, burn_in = burn_in,
                        thinning = thinning, q = q, call = "fcast_dfm")

  # a constant or all-missing series cannot be standardized (G5.8c)
  .d <- screen_degenerate_series(flows, stocks, target, q = q)
  flows <- .d$flows; stocks <- .d$stocks

  # create an inventory of the time series involved
  inventory <- create_inventory(flows = flows, stocks = stocks,
                                scale_exclude = control$scale_exclude)

  # import and transform data
  Ymat <- prepare_data(flows = flows,
                       stocks = stocks,
                       inventory = inventory,
                       target = target)

  # extend to allow for forecasts
  if(!is.null(extend)){

    Ymat <- window(Ymat,
                   end = as.numeric(tail(time(Ymat),1) + extend),
                   extend = TRUE)
    Ymat[which(is.na(Ymat))] <- 0

  }

  # define parameters
  n <- ncol(Ymat) # Number of variables
  t <- nrow(Ymat) # Number of high-frequency periods
  k <- max(inventory$freq)/min(inventory$freq) # Fraction of high-frequency periods in lowest frequency
  s <- 2*(k - 1) # Number of periods for aggregation rule in formula (3)

  # plot the time series as a check for the user
  if(plots == TRUE){

    oldpar <- par(no.readonly = TRUE)
    on.exit(par(oldpar), add = TRUE)

    tsl <- c(stocks, flows)
    par(mfrow = c(length(unique(inventory$freq)), 1))
    for(x in unique(inventory$freq)){
      plot.ts(scale(do.call(cbind, tsl[inventory$key[inventory$freq == x]])),
              xlab = NULL,
              ylab = paste("frequency: ", x),
              ylim = c(-15,15),
              plot.type = "single")
    }

  }

  verbose <- isTRUE(control$verbose)

  # WHERE THE CHAIN STARTS --------------------------------------------------

  # Resolved here rather than in the sampler: the dimensions a starting value
  # has to match are only known now, and validation belongs in the exported
  # function. Nothing above this point touches the random stream (#117).
  spec <- fit_spec(model = "fcast_dfm", n = n, t = t, s = s, p = p, q = q,
                   stochastic_volatility = stochastic_volatility,
                   serial_correlation = serial_correlation)
  start <- resolve_starting_values(control$starting_values, spec)
  rng <- rng_begin(control$seed, continue_from = start$rng)
  on.exit(rng_restore_caller(rng), add = TRUE)

  if(verbose) message("preallocating..")
  Gmat_prealloc <- get_gmat_prealloc(n = n, q = q, s = s, t = t)


  # SAMPLING ----------------------------------------------------------------

  if(verbose) message("simulating posterior distribution..")
  theta_out <- run_sampling_fcast(Ymat = Ymat,
                               q = q, n = n, t = t, p = p, s = s,
                               length_sample = length_sample,
                               burn_in = burn_in,
                               thinning = thinning,
                               inventory = inventory,
                               plots = plots,
                               Gmat_prealloc = Gmat_prealloc,
                               stochastic_volatility = stochastic_volatility,
                               serial_correlation = serial_correlation,
                               priors = priors,
                               control = control,
                               verbose = verbose,
                               start = start$state,
                               factor_outliers = factor_outliers,
                               fat_tails = fat_tails)
  kappa_eval <- attr(theta_out, "kappa_eval")

  # read the stream position the sampler left behind BEFORE the evaluation
  # phase below, which redraws the factors from every retained draw and so
  # consumes the stream further. A continuation resumes from here, not from
  # where the fit as a whole ends. Kept in its own variable because `rng` still
  # carries what the on.exit() above has to put back.
  rng_rec <- rng_finish(rng)
  final_state <- attr(theta_out, "final_state")


  # ROTATION ----------------------------------------------------------------

  if(verbose) message("running rotation of each draw..")
  D_save <- run_rotation_fcast(theta_out, n = n, q = q, p = p, s = s, t = t,
                               ncores = ncores, control = control)


  # IDENTIFICATION ----------------------------------------------------------

  if(verbose) message("running identification..")
  rlist <- run_identification_fcast(theta_out, D_save, n = n, q = q, p = p, s = s, t = t)

  # omega is not packed into theta, so it rides along as an attribute; read it
  # off before theta_out is dropped below (#110)
  omega_draws <- attr(theta_out, "omega")

  # Nothing below reads theta_out or D_save - run_evaluation_fcast() works from
  # rlist. Left in the frame they stay reachable through the whole evaluation
  # phase, which is where peak memory occurs, and theta_out alone is
  # length_sample x ~64,600 doubles: roughly 0.5 MB per retained draw. Dropping
  # them here is not a change to any computation, only to when the collector is
  # allowed to reclaim them. See #64.
  rm(theta_out, D_save)
  invisible(gc(verbose = FALSE))


  # EVALUATION --------------------------------------------------------------

  if(verbose) message("processing output..")
  out <- run_evaluation_fcast(rlist, Ymat, Gmat_prealloc, k, n, q, p, s, t,
                        inventory, flows, stocks, target,
                        stochastic_volatility = stochastic_volatility,
                        omega_draws = omega_draws,
                        control = control,
                        length_sample = length_sample,
                        burn_in = burn_in,
                        thinning = thinning,
                        kappa = kappa_eval)

  # the prior and control specification the fit ran under (#119, BS5.2). The
  # priors come back resolved - the data-dependent entries filled in with the
  # numbers this sample implies - and the starting values elided; see
  # fit_specification().
  .spec <- fit_specification(priors, control, t = t, p = p)
  out$priors <- .spec$priors
  out$control <- .spec$control

  # reproducibility record and the sampler's last state (#117). The state
  # carries the specification it belongs to as an attribute, so handing this
  # fit back as `starting_values` cannot silently continue a chain onto
  # different data or a different model configuration.
  out$rng <- rng_rec
  out$final_state <- structure(final_state, spec = spec)

  # parity with ind_dfm()'s `$internal` (#101). `p` and the full volatility path
  # are already in `pars` here, so this duplicates rather than adds -- but a
  # consumer that reads `fit$internal` should not have to know which class it
  # was handed. There is no `extend_to` in this entry point, so t2 == t.
  out$internal <- list(p = p, t2 = t, h_full = as.numeric(out$pars$h))

  out$call <- match.call()
  class(out) <- "fcast_dfm"

  return(out)

}


#' @rdname fcast_dfm_methods
#' @method print fcast_dfm
#' @export
print.fcast_dfm <- function(x, n_show = 8, ...){

  cat("Multi-factor mixed-frequency dynamic factor model (Eckert et al. 2025)\n")
  if(!is.null(x$call)) cat("Call: ", deparse(x$call, nlines = 2), "\n", sep = "")
  cat_structural_flag(x$priors)
  cat("\n")
  cat("  series (n)      : ", x$pars$n, "\n", sep = "")
  cat("  factors (q)     : ", x$pars$q, "\n", sep = "")
  cat("  factor lags (p) : ", x$pars$p, "\n", sep = "")
  cat("  periods (t)     : ", x$pars$t, "\n", sep = "")

  ts_target <- x$target_series
  cat("\nTarget series: ", ts_target$name, "\n", sep = "")

  nc <- ts_target$nowcast
  show <- utils::tail(nc, n_show)

  cat("\n  Most recent nowcasts (95% band):\n\n")
  fmt <- function(v) ifelse(is.na(v), "        NA", formatC(v, format = "f", digits = 4, width = 10))
  cat(sprintf("  %10s %10s %10s %10s %10s\n",
              "time", "observed", "nowcast", "lower", "upper"))
  for(i in seq_len(nrow(show))){
    cat(sprintf("  %10s %s %s %s %s\n",
                formatC(show$time[i], format = "f", digits = 3, width = 10),
                fmt(show$observed[i]), fmt(show$mean[i]),
                fmt(show$lower[i]), fmt(show$upper[i])))
  }

  n_missing <- sum(is.na(nc$observed))
  if(n_missing > 0){
    cat("\n  ", n_missing, " of ", nrow(nc),
        " periods have no observed value (nowcast/backcast).\n", sep = "")
  }

  cat_fit_specification(x)

  cat("\nFull results: $factor, $ncst (all series), $data_hf, $target_series;\n")
  cat("mfbdfm_nowcast() for the target's nowcasts\n")
  cat("Tables: mfbdfm_table_loadings(), mfbdfm_table_parameters(),\n")
  cat("mfbdfm_table_nowcast()\n")
  if(!is.null(x$draws))
    cat("Draws: $draws, mfbdfm_diagnostics()\n")

  invisible(x)

}
