#' Estimate a single-factor, target-anchored dynamic factor model
#'
#' Estimates the Bayesian mixed-frequency dynamic factor model behind the
#' Swiss Weekly Activity Index (WAI) by Markov chain Monte Carlo (Gibbs)
#' sampling. Flow and stock indicator series of different frequencies are
#' combined into a single weekly activity factor that is coherent with the
#' low-frequency target series (typically quarterly real GDP), from which
#' weekly GDP nowcasts are derived.
#'
#' @details
#' The factor is identified by fixing its loading on `target` to one and
#' shrinking the target's measurement-error variance and autocorrelation
#' toward zero (informative priors), so the extracted factor closely
#' tracks the observed growth rate of `target` rather than being merely
#' correlated with it. This resolves the usual scale/sign indeterminacy
#' of dynamic factor models and yields a directly interpretable
#' high-frequency proxy for the target series (see Kronenberg 2026,
#' Sect. 2.4). All other series are standardized and enter with
#' uninformative priors. Missing and lower-frequency observations are
#' estimated as latent states via data augmentation; the factor state
#' equation includes stochastic volatility, and measurement errors are
#' quasi-differenced to remove serial correlation (see `@references`).
#'
#' Because the factor's scale is pinned by the loading restriction, the
#' factor innovation variance is a free parameter that the data must
#' determine. Setting `stochastic_volatility = FALSE` therefore does **not**
#' fix that variance: it replaces the time-varying volatility path with a
#' single constant variance which is still estimated, drawn from its
#' conjugate inverse-gamma posterior each iteration. (This differs from
#' [fcast_dfm()], whose loadings are unrestricted and whose innovation
#' variance consequently carries the identification and *is* fixed at one
#' when its stochastic volatility is switched off. The two models pin the
#' scale in different places, so switching the same option off means
#' something different in each.)
#'
#' # Assumptions
#'
#' This is a linear state-space model with time-invariant coefficients, so the
#' input series are assumed **stationary** -- in practice, that they arrive
#' already transformed, as growth rates or differences rather than levels.
#' Spelled out, per input series:
#'
#' \itemize{
#'   \item a constant mean and a constant autocovariance function (weak, or
#'     second-order, stationarity). [prepare_data()] subtracts a full-sample
#'     mean and divides by a full-sample standard deviation, which centres and
#'     scales but does **not** detrend or difference: a trending or unit-root
#'     series handed over stays one.
#'   \item constant measurement coefficients: one loading and one idiosyncratic
#'     variance for the whole sample, with the measurement error an AR(1) whose
#'     coefficient is likewise constant (`serial_correlation`).
#'   \item no seasonality, which is not modelled at all -- a seasonal input
#'     pushes its seasonality into the common factor, so inputs are assumed
#'     seasonally adjusted (the shipped series are).
#'   \item no structural breaks in the loadings or variances. Stochastic
#'     volatility absorbs changes in the *factor's* innovation variance, which
#'     is what carries the 2020 swing, but nothing else is allowed to move.
#' }
#'
#' Of the model's own quantities only that factor innovation variance may vary
#' over time, and the factor's state equation is held inside the stationary
#' region: here [dfm_control()]'s `phi_sum_max` (default 0.9) rejects a draw
#' whose autoregressive coefficients sum beyond it and keeps the previous one,
#' while [fcast_dfm()] rejects an unstable VAR draw in its Metropolis-Hastings
#' step. Those are constraints on the sampler, not tests of the data: they keep
#' the state equation stationary whatever the input looks like.
#'
#' Nothing here checks the input for stationarity, deliberately -- the package
#' cannot know what transformation you intended, and refusing a persistent
#' series would be wrong as often as right. It reports instead:
#' [mfbdfm_data()] computes a lag-1 autocorrelation and a Dickey-Fuller
#' t-ratio per series, and its `print()` names any flow that looks like a
#' level. See the "Levels or growth rates?" section of [mfbdfm_data()] for what
#' that screen can and cannot tell you.
#'
#' # Forecast horizon and error margins
#'
#' Nowcast errors widen with the forecast horizon, for two reasons that are
#' worth separating:
#'
#' \itemize{
#'   \item **Within the target period**, each further high-frequency
#'     observation enters the distributed-lag aggregation (see
#'     [create_inventory()]), so a larger share of the period is observed
#'     rather than projected.
#'   \item **Beyond the end of the data**, the factor is projected by its own
#'     state equation: the conditional mean decays toward the unconditional one
#'     at roughly `phi^h` while the forecast variance accumulates innovation
#'     variance, so both the error and `nowcast_var` grow with the horizon `h`.
#' }
#'
#' Measured on synthetic data drawn from this model's own measurement equation,
#' over six real-time cut-offs and against the noise-free target (the fixture
#' in `tests/testthat/helper-synthetic.R`): RMSE 0.78 for a target period that
#' is complete but not yet published, 1.14 one period ahead and 1.35 two ahead,
#' against a target standard deviation of 1 and 1.65 for a no-information
#' benchmark. (Figures from one run on one platform; MCMC output is not
#' bit-identical across platforms, so the pattern is what carries, not the
#' third digit.)
#'
#' **Backcasting runs the other way, and that is not a contradiction.** What
#' drives the error is missing data, not distance from the target period. Once
#' the period has passed, waiting longer only adds data -- so at those same
#' cut-offs the RMSE for a period whose target value has since been published
#' is 0.013 one period back and 0.016 two back -- the 0.02 measurement noise
#' built into the fixture, rather than anything that grows with distance. That is the anchoring at work: with `target`
#' observed, the model reproduces it almost exactly (see [dm_test_modified()]
#' for why that makes in-sample comparisons uninformative). Both cases are
#' tested in `tests/testthat/test-ind_dfm.R`.
#'
#' `nowcast_var` is the posterior variance of the nowcast across the retained
#' draws, so an error margin is immediate -- and trimming by it is a filter on
#' the series:
#'
#' ```r
#' half_width <- 1.96 * sqrt(fit$nowcast_var)   # ~95% credible interval
#' usable <- fit$nowcast[half_width < 0.5]      # drop the too-uncertain ones
#' ```
#'
#' Read it for what it is: a posterior variance conditional on the model, which
#' widens with the horizon for the same reason the errors do, but which is
#' pinned near zero wherever `target` is observed. It is informative about the
#' unobserved periods -- the nowcasts and forecasts -- and not a substitute for
#' an out-of-sample error measured over vintages (see [cut_data_real_time()]).
#'
#' @section Degenerate input series:
#' Every series is standardized by its own standard deviation before it enters
#' the model, so a series that is constant, or that has no non-missing
#' observations at all, cannot be used: standardizing it divides by zero or by
#' `NA`. Such a series also carries no information about the factor, so it is
#' **dropped before fitting**, with a warning naming every series dropped
#' (condition class `mfbdfm_warning_dropped_series` -- see [dfm_control()] on
#' muffling it). A series with a single non-missing observation counts as
#' constant.
#'
#' `target` is the exception. The factor is anchored to it in [ind_dfm()] and it
#' selects the surfaced nowcast in [fcast_dfm()], so a degenerate target is an
#' error rather than a drop. A zero-length series, or one whose storage mode is
#' not numeric (a character or complex `ts` is still a valid `ts`), is likewise
#' an error, naming the series.
#'
#' More series than time periods is *not* degenerate -- summarising many series
#' with few factors is what the model is for -- and both entry points fit such
#' a panel.
#'
#' @section Missing values and the absence of an na_action argument:
#' **Missing observations are expected input, not a problem to be disposed of
#' before fitting.** `NA` is how an unobserved high-frequency period is spelled,
#' and a mixed-frequency panel is mostly made of them: a quarterly target
#' observed once every thirteen weeks is missing in twelve of thirteen weekly
#' periods, and a series that starts late, ends early or is published with a lag
#' is missing at the edges. Every one of those is estimated as a latent state by
#' data augmentation -- a draw from its conditional posterior at each iteration,
#' given the factor and that series' own loading and error process -- so the
#' missing periods are part of what the sampler infers rather than something it
#' works around.
#'
#' Neither entry point therefore takes an `na_action` argument, and neither has
#' a `...` to pass one through. The two choices such an argument usually offers do
#' not exist here: *erroring* on `NA` would reject nearly every real
#' mixed-frequency panel, including the shipped datasets, and *imputing* `NA`
#' before fitting would substitute a worse estimate of the same quantity the
#' model estimates jointly with everything else -- then hide it, by handing the
#' sampler a fabricated observation as if it had been measured. The estimator is
#' the missing-value treatment, and it is not optional.
#'
#' Two consequences worth knowing:
#'
#' \itemize{
#'   \item `Inf` and `NaN` are **not** missing values and are refused by name,
#'     before fitting. `prepare_data()` standardizes each series by its own mean
#'     and standard deviation, so one `Inf` makes both `NaN` and the entire
#'     column leaves the standardization as `NaN`; `NaN` also passes `is.na()`,
#'     so it would otherwise be augmented as though it were a genuinely
#'     unobserved period. Supply `NA` for missing.
#'   \item A series with *no* non-missing observations at all cannot be
#'     standardized and is dropped -- see "Degenerate input series" above.
#' }
#'
#' @section Character arguments are case-sensitive:
#' Throughout the package, character arguments are matched **exactly**, with no
#' case folding. `target` is compared against the names of the supplied series
#' as given, so `target = "GDP"` does not find a series named `"gdp"` -- it
#' errors, listing the available names. Fixed choice sets (`model` and `type` in
#' [dfm_priors()], `model` in [dfm_control()], `method` and `analysis_set` in the
#' analytics table builders, and the rest) go through [match.arg()], which is
#' likewise case-sensitive, though it does accept an unambiguous abbreviation.
#'
#' This is deliberate rather than an oversight: series names are data, and
#' lower-casing them to be helpful would quietly merge two series that differ
#' only in case and make the name the fit reports back differ from the name that
#' went in.
#'
#' @section Reproducibility across seeds:
#' A fit is exactly reproducible given a seed, but two *different* seeds give
#' two different chains, and on a finite chain they do not land in the same
#' place. How far apart they land was measured rather than assumed: five seeds
#' at `length_sample = 300`, `burn_in = 100`, on `data_ch_dataset_test`
#' windowed from 2019 (three flows, two stocks), pairwise correlations across
#' all ten pairs of seeds.
#'
#' \tabular{llll}{
#'   **component** \tab **worst pair** \tab **best pair** \tab **median** \cr
#'   `nowcast`     \tab 0.9999        \tab 1.000         \tab 1.000 \cr
#'   `factor`      \tab 0.998         \tab 0.999         \tab 0.999 \cr
#'   `pars$lambda` \tab 0.9996        \tab 1.000         \tab 0.9999
#' }
#'
#' The anchoring pins the factor's 23-week aggregate to the target, but weekly
#' movements that cancel within that window are free, so a panel could in
#' principle have more than one mode. None was seen on this panel: at 2000 draws,
#' 12 of 12 seeds gave the financial series the same sign, though their plug-in
#' `logLik()` still ranged from -1061 to -1032. That does not prove there is no
#' other mode. If you fit a small panel, compare a few seeds.
#'
#' These correlations describe paths, not the Monte Carlo error of a number being
#' published. For that use [mfbdfm_exact()], which removes the error from the
#' imputed data, and [mfbdfm_quality()], which reports what is left. The same
#' measurement for [fcast_dfm()] is in `?fcast_dfm`, and its factors agree much
#' less closely, for a reason specific to that model.
#'
#' Perturbing the inputs by noise of `.Machine$double.eps` scale, with the seed
#' held fixed, moved the nowcast by 1.5e-16 at most -- the perturbation
#' propagates, it is not amplified. Both measurements are asserted against in
#' the extended test suite (`MFBDFM_EXTENDED_TESTS=true`).
#'
#' @param flows Either an [mfbdfm_data()] object carrying every series with its
#'   flow/stock classification -- in which case `stocks` is left empty -- or a
#'   named list of `ts` objects treated as flow variables. Must contain
#'   `target`.
#' @param stocks Named list of `ts` objects treated as stock variables, or
#'   `NULL`. Ignored when `flows` is an [mfbdfm_data()] object.
#' @param target Character, name of the low-frequency target series in
#'   `flows` (e.g. `"ch.seco.gdp.real.gdp.ssa"`).
#' @param p Integer, number of factor lags in the factor state equation.
#' @param length_sample Integer, number of posterior draws to keep.
#' @param burn_in Integer, number of initial draws to discard. `0` is
#'   allowed, which is what the second leg of a continued chain wants --
#'   see [dfm_control()]'s `starting_values`.
#' @param thinning Integer, keep every `thinning`-th draw after burn-in.
#' @param plots Logical, if `TRUE` draw base-graphics diagnostic plots of
#'   the data and of factor/volatility convergence during sampling.
#' @param extend_to Numeric (decimal time) or `NULL`. If beyond the sample
#'   end, the dataset is extended with zeros so forecasts can be produced.
#' @param stochastic_volatility Logical. If `TRUE` (default) the factor
#'   innovation variance follows a stochastic volatility process. If `FALSE`
#'   it is a single constant variance, **still estimated** rather than fixed
#'   -- see `@details`.
#' @param serial_correlation Logical. If `TRUE` (default) the measurement
#'   errors are allowed to be serially correlated and their autocorrelations
#'   are drawn. If `FALSE` they are held at (effectively) zero.
#' @param fat_tails Logical. If `TRUE`, the measurement errors of every series
#'   except `target` are Student-t rather than Gaussian: each innovation gets
#'   its own variance multiplier `kappa ~ IG(nu/2, nu/2)`, drawn from the data,
#'   so a single observation far from what the factor implies is down-weighted
#'   instead of setting the series' loading (Antolin-Diaz, Drechsel and
#'   Petrella 2024). `nu` is `priors$kappa$nu`, 5 by default; see
#'   [dfm_priors()]. The posterior mean of `kappa` is returned as `$kappa`.
#'   Default `FALSE`, the published model. Compare it with the Gaussian fit
#'   before relying on it: when the loadings are identified mainly by one
#'   large common episode, such as the COVID-19 recession, the errors can
#'   explain that episode as an outlier in each series separately. The
#'   loadings then shrink towards zero and the factor loses its tie to the
#'   indicators. On the Swiss WAI panel this made the backcast markedly worse.
#' @param time_varying_mean Logical. If `TRUE`, the target's mean growth is
#'   not a constant: its growth is a cycle `f`, which the indicators load on,
#'   plus a trend `m`, a slow weekly random walk that only the target sees
#'   (Antolin-Diaz, Drechsel and Petrella 2017). The two are drawn jointly. The
#'   activity factor stays the target's growth rate, trend plus cycle; the
#'   parts are returned as `$trend` and `$cycle`. How fast the trend may move
#'   is set by `priors$trend`, see [dfm_priors()]. Default `FALSE`, the
#'   published model with a constant mean.
#'   On the Swiss WAI panel's pseudo-real-time backcast it made the backcast
#'   slightly better and the current quarter slightly worse, neither
#'   significantly, so it is an option to compare against rather than a
#'   default.
#' @param factor_outliers Logical. If `TRUE`, the factor's own innovations are
#'   Student-t given the volatility path: the innovation at week `t` is
#'   `exp(h_t) * sqrt(o_t) * z_t`, `o_t ~ IG(nu/2, nu/2)`, so a single extreme
#'   week such as March 2020 is carried by its `o_t` rather than by a jump in
#'   the volatility path `h`, which stays smooth (Antolin-Diaz, Drechsel and
#'   Petrella 2024). Unlike `fat_tails`, the outlier is common to all series,
#'   so the loadings keep being identified by it. `nu` is
#'   `priors$factor_outliers$nu`, 5 by default. The posterior mean of `o` is
#'   returned as `$factor_outliers`. Default `FALSE`, the published model.
#' @param sv_process `"random_walk"` (default, the published model) or
#'   `"ar1"`. With `"ar1"` the factor's log-volatility `h` reverts to a level
#'   `mu` with persistence `phi_h`, both drawn, instead of following a random
#'   walk with an improper prior. `mu`'s prior is centred on the level that
#'   reproduces the target's robust variance; see [dfm_priors()], "Factor
#'   outliers and a stationary volatility process". Under the random walk only
#'   the rejection bound `h_max` in [dfm_control()] keeps `h` from drifting up,
#'   and the weekly factor from turning into noise that cancels within each
#'   quarter; `"ar1"` with `h_max = Inf` replaces that bound with a prior.
#'   Their posterior means are returned in `$pars` as `h_mu` and `h_phi`.
#' @param priors Prior specification from [dfm_priors()]. The default
#'   reproduces the published priors exactly. Note that two of them -- the
#'   target's measurement-error variance and serial correlation -- carry the
#'   identification rather than being tuning knobs; see [dfm_priors()].
#'
#' @param control Optional numerical and algorithmic settings from
#'   [dfm_control()], or a named list of them. Bundles the stability bounds and
#'   numerical guards that were previously hard-coded -- the stationarity screen
#'   on the measurement-error autocorrelations, the caps on `phi` and `sigma`,
#'   and the numerical jitter. Omit it (the default) and the published behaviour
#'   is reproduced exactly. `dfm_control("ind_dfm", verbose = FALSE)` silences
#'   the progress messages and the progress bar; `seed` and `starting_values`
#'   there make a fit reproducible on its own terms and let a chain be
#'   continued.
#'
#' @return An object of class `"ind_dfm"`: a list with components
#'   \describe{
#'     \item{factor}{`ts`, posterior mean of the annualized activity factor.}
#'     \item{factor_var}{`ts`, posterior variance of the factor.}
#'     \item{factor_std}{`ts`, posterior mean of the factor on the model's own
#'       standardized scale -- the quantity the observation equation multiplies
#'       by the loadings -- covering the `2*(k - 1)` latent periods the
#'       distributed-lag aggregation reaches back into as well as the sample.
#'       `factor` is the same path de-standardized and annualized, and that
#'       transform is convex, so it cannot be inverted back to this.}
#'     \item{index}{`ts`, posterior mean of the cumulated activity index.}
#'     \item{nowcast}{`ts`, posterior mean nowcast of the target series.}
#'     \item{nowcast_var}{`ts`, posterior variance of the nowcast.}
#'     \item{target}{Character, the target series name.}
#'     \item{pars}{List of posterior parameter means (`h`, `lambda`, `phi`,
#'       `sigma`, `omega`, `rho`, `rho_var`).}
#'     \item{pars_dist}{List of posterior spreads -- `sd` and the 2.5%/97.5%
#'       quantiles -- for `lambda`, `phi`, `sigma`, `rho`, `h` and the
#'       volatility parameter, summarised from the retained draws at fit time.
#'       The posterior *mean* stays in `pars`, so the two cannot disagree. Used
#'       by [mfbdfm_table_loadings()] and [mfbdfm_table_parameters()]; see
#'       there for which blocks are present and why.}
#'     \item{data}{`ts` matrix of the prepared (standardized) data, in which
#'       `0` encodes a missing observation.}
#'     \item{data_raw}{The input series, as supplied.}
#'     \item{data_augmented}{`ts` matrix of the augmented dataset.}
#'     \item{inventory}{Data frame describing the series (see
#'       [create_inventory()]).}
#'     \item{draws}{The retained posterior draws (see [mfbdfm_draws]), or
#'       `NULL` with `keep_draws = FALSE` in [dfm_control()]. Present by
#'       default; this is what [mfbdfm_diagnostics()] reads.}
#'     \item{priors}{The [dfm_priors()] object the fit ran under, **resolved**:
#'       the data-dependent entries that [dfm_priors()] holds as `NULL` are
#'       filled in with the numbers this sample implies, so this records what
#'       the sampler used rather than the rule it followed. Present whether or
#'       not `priors` was given, so a default fit records its priors too, and it
#'       carries the `structural_modified` flag -- which `print()` and
#'       `summary()` report loudly, since a fit with an identifying prior
#'       overridden is not the published model.}
#'     \item{control}{The [dfm_control()] object the fit ran under, likewise
#'       including the defaults. One exception: `starting_values` is replaced by
#'       a marker rather than stored, because it is either a whole previous fit
#'       or a full set of parameter blocks, and keeping it would nest one fit
#'       inside the next. `rng$start` already records where the chain began.}
#'     \item{rng}{The random stream the fit ran under: `seed` (the
#'       [dfm_control()] setting, or `NULL`), `kind` ([RNGkind()]), `start`
#'       (the `.Random.seed` the sampler began from) and `end` (its position
#'       when the sampler finished). Recorded whether or not a seed was given,
#'       so an unseeded fit is still reproducible after the fact.}
#'     \item{final_state}{The sampler's last draw, in its own parameter blocks
#'       (`f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`,
#'       `indicators`). Pass the fit as [dfm_control()]'s `starting_values` to
#'       continue the chain from here.}
#'     \item{internal}{Bookkeeping the sampler's matrices cannot be rebuilt
#'       without: `p` (the factor lag order), `t2` (the number of periods that
#'       held data before `extend_to` padded the panel) and `h_full` (the
#'       posterior mean volatility path over all `t+s` periods, where `pars$h`
#'       covers the `t` in-sample ones only). Read by [mfbdfm_news()] and
#'       [mfbdfm_contributions()]; not part of the API, and present on
#'       [fcast_dfm()] fits too so the two agree.}
#'     \item{kappa}{Only with `fat_tails = TRUE`: `ts` matrix, periods by
#'       series, of the posterior mean of each observation's variance multiplier.
#'       Well above 1 marks an observation the model treated as an outlier for
#'       that series; the target's column is 1.}
#'     \item{trend, cycle}{Only with `time_varying_mean = TRUE`: `ts`, the
#'       posterior mean of the trend in the target's growth and of the cycle
#'       around it, annualised like `factor`. `trend_bands` holds the 5% and
#'       95% posterior quantiles of the trend. `factor` is trend plus cycle, the
#'       cycle being `factor` with the full-sample mean in place of the trend.
#'       `pars$omega_m` is the variance of the trend's weekly steps on the
#'       standardised scale.}
#'     \item{factor_outliers}{Only with `factor_outliers = TRUE`: `ts`, the
#'       posterior mean of each week's factor-innovation multiplier `o`. Well
#'       above 1 marks a week the model treated as a common outlier.}
#'     \item{call}{The matched call.}
#'   }
#'
#' @seealso [fcast_dfm()] for the multi-factor model, [dfm_priors()] to vary
#'   the priors, [mfbdfm_nowcast()] to extract the nowcasts from the fit,
#'   [mfbdfm_diagnostics()] for convergence diagnostics over the retained
#'   draws, and [ind_dfm_methods] for the `print`, `summary`, `plot`, `coef`,
#'   `fitted`, `residuals` and `as.data.frame` methods.
#'
#' @examples
#' \donttest{
#' # the shipped example dataset already carries the GDP target and its
#' # flow/stock classification, so no `target =` is needed here
#' data(mfbdfm_example_data)
#' set.seed(1)
#' fit <- ind_dfm(mfbdfm_example_data, length_sample = 50, burn_in = 10)
#' fit$nowcast
#'
#' # an error margin from the posterior variance, and the nowcasts that are
#' # precise enough to use (see "Forecast horizon and error margins")
#' half_width <- 1.96 * sqrt(fit$nowcast_var)
#' utils::tail(cbind(nowcast = fit$nowcast, half_width = half_width), 4)
#' fit$nowcast[half_width < 0.5]
#' }
#'
#' @references
#' Kronenberg, P. (2026). A high-frequency GDP indicator for
#' Switzerland. *Swiss Journal of Economics and Statistics*, 162, 10.
#' \doi{10.1186/s41937-026-00157-w}
#'
#' Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025).
#' Tracking economic activity with alternative high-frequency data.
#' *Journal of Applied Econometrics*, 40(3), 270-290.
#' \doi{10.1002/jae.3104}
#'
#' @family model fitting functions
#' @import Matrix
#' @importFrom stats ts time frequency window var plot.ts
#' @importFrom graphics par
#' @export
ind_dfm <- function(flows = NULL,
                    stocks = NULL,
                    target,
                    p = 1,
                    length_sample = 10000,
                    burn_in = 1000,
                    thinning = 1,
                    plots = FALSE,
                    extend_to = NULL,
                    stochastic_volatility = TRUE,
                    serial_correlation = TRUE,
                    fat_tails = FALSE,
                    time_varying_mean = FALSE,
                    factor_outliers = FALSE,
                    sv_process = c("random_walk", "ar1"),
                    priors = dfm_priors("ind_dfm"),
                    control = NULL){

  # accept either an mfbdfm_data object as the first argument, or the original
  # flows/stocks pair
  if(missing(target)) target <- NULL
  .d <- resolve_data_arg(flows, stocks, target)
  flows <- .d$flows; stocks <- .d$stocks; target <- .d$target

  # validate inputs early, naming the offending argument
  validate_model_inputs(flows = flows, stocks = stocks, target = target,
                        p = p, length_sample = length_sample, burn_in = burn_in,
                        thinning = thinning, call = "ind_dfm")

  # a constant or all-missing series cannot be standardized (G5.8c)
  .d <- screen_degenerate_series(flows, stocks, target)
  flows <- .d$flows; stocks <- .d$stocks

  check_priors(priors, "ind_dfm")
  control <- resolve_control(control, "ind_dfm")

  if(!is.logical(fat_tails) || length(fat_tails) != 1L || is.na(fat_tails)){
    stop("`fat_tails` must be TRUE or FALSE.", call. = FALSE)
  }
  if(fat_tails){
    # a dfm_priors() object from before #180 has no `kappa` entry
    if(is.null(priors$kappa$nu)) priors$kappa <- list(nu = 5)
    nu <- priors$kappa$nu
    if(!is.numeric(nu) || length(nu) != 1L || !is.finite(nu) || nu <= 0){
      stop("`priors$kappa$nu`, the degrees of freedom of the fat-tailed ",
           "errors, must be a single positive finite number, not ",
           deparse(nu), ".", call. = FALSE)
    }
  }

  if(!is.logical(time_varying_mean) || length(time_varying_mean) != 1L ||
     is.na(time_varying_mean)){
    stop("`time_varying_mean` must be TRUE or FALSE.", call. = FALSE)
  }
  if(time_varying_mean){
    # a dfm_priors() object from before #181 has no `trend` entry
    if(is.null(priors$trend)) priors$trend <- list(change_10y = 1, k0 = 100, initial_sd = 2)
    for(nm in c("change_10y", "k0", "initial_sd")){
      v <- priors$trend[[nm]]
      if(!is.numeric(v) || length(v) != 1L || !is.finite(v) || v <= 0){
        stop("`priors$trend$", nm, "` must be a single positive finite number, ",
             "not ", deparse(v), ".", call. = FALSE)
      }
    }
    if(priors$trend$k0 <= 1){
      stop("`priors$trend$k0` must be larger than 1, so that the prior on the ",
           "trend's variance has a mean.", call. = FALSE)
    }
  }
  if(!is.logical(factor_outliers) || length(factor_outliers) != 1L || is.na(factor_outliers)){
    stop("`factor_outliers` must be TRUE or FALSE.", call. = FALSE)
  }
  sv_process <- match.arg(sv_process)
  if(sv_process == "ar1" && !isTRUE(stochastic_volatility)){
    stop("`sv_process = \"ar1\"` describes a volatility path, which ",
         "`stochastic_volatility = FALSE` switches off.", call. = FALSE)
  }
  if(factor_outliers){
    # a dfm_priors() object from before #182 has no `factor_outliers` entry
    if(is.null(priors$factor_outliers$nu)) priors$factor_outliers <- list(nu = 5)
    nu_f <- priors$factor_outliers$nu
    if(!is.numeric(nu_f) || length(nu_f) != 1L || !is.finite(nu_f) || nu_f <= 0){
      stop("`priors$factor_outliers$nu`, the degrees of freedom of the factor ",
           "innovations, must be a single positive finite number, not ",
           deparse(nu_f), ".", call. = FALSE)
    }
  }
  if(sv_process == "ar1"){
    if(is.null(priors$sv_ar1)) priors$sv_ar1 <- list(mu0 = NULL, M0 = 0.25^2, phi0 = 0.95, Phi0 = 0.05^2)
    a1 <- priors$sv_ar1
    ok <- function(x, lo = -Inf) is.numeric(x) && length(x) == 1L && is.finite(x) && x > lo
    if(!(is.null(a1$mu0) || ok(a1$mu0)) || !ok(a1$M0, 0) || !ok(a1$Phi0, 0) ||
       !ok(a1$phi0) || abs(a1$phi0) >= 1){
      stop("`priors$sv_ar1` must hold a finite `mu0` (or NULL), positive ",
           "variances `M0` and `Phi0`, and a `phi0` inside (-1, 1).", call. = FALSE)
    }
  }

  # create an inventory of the time series involved
  inventory <- create_inventory(flows = flows, stocks = stocks,
                                scale_exclude = control$scale_exclude)

  # import and transform data
  Ymat <- prepare_data(flows = flows,
                       stocks = stocks,
                       inventory = inventory,
                       target = target)

  # the data-based centre of the volatility level (#182): the log-sd of a weekly
  # innovation which, through an AR(1) factor with persistence 0.5 and the
  # target's aggregation weights, reproduces the target's robust variance
  if(sv_process == "ar1" && is.null(priors$sv_ar1$mu0)){
    priors$sv_ar1$mu0 <- sv_level_from_target(Ymat, inventory, target)
  }

  t2 <- nrow(Ymat)

  # the trend prior in the sampler's own units, which depend on the target's
  # standard deviation (#181)
  if(time_varying_mean){
    priors$trend <- resolve_trend_prior(priors$trend,
                                        target_sd = inventory$sd[inventory$key == target],
                                        freq = frequency(Ymat))
  }

  # extend dataset to allow for forecasts
  if(!(is.null(extend_to))){
    if(extend_to > as.numeric(tail(time(Ymat),1))){

      Ymat <- window(Ymat,
                     end = as.numeric(extend_to),
                     extend = TRUE)
      Ymat[which(is.na(Ymat))] <- 0

    }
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

    tsl <- c(stocks,flows)
    par(mfrow = c(length(unique(inventory$freq)), 1))
    for(x in unique(inventory$freq)){
      plot.ts(scale(do.call(cbind,tsl[inventory$key[inventory$freq == x]])),
              xlab = NULL,
              ylab = paste("frequency: ",x),
              ylim = c(-15,15),
              plot.type="single")
    }

  }

  verbose <- isTRUE(control$verbose)

  # WHERE THE CHAIN STARTS --------------------------------------------------

  # Resolved here rather than in the sampler: the dimensions a starting value
  # has to match are only known now, and validation belongs in the exported
  # function. Nothing above this point touches the random stream, so setting
  # the seed here is as good as setting it on entry (#117).
  spec <- fit_spec(model = "ind_dfm", n = n, t = t, s = s, p = p, q = 1,
                   stochastic_volatility = stochastic_volatility,
                   serial_correlation = serial_correlation,
                   fat_tails = fat_tails,
                   time_varying_mean = time_varying_mean,
                   factor_outliers = factor_outliers,
                   sv_process = sv_process)
  start <- resolve_starting_values(control$starting_values, spec)
  rng <- rng_begin(control$seed, continue_from = start$rng)
  on.exit(rng_restore_caller(rng), add = TRUE)

  if(verbose) message("preallocating..")
  # q = 1 for this model
  Gmat_prealloc <- get_gmat_prealloc(n = n, q = 1, s = s, t = t)


  # SAMPLING ----------------------------------------------------------------

  # run markov chain monte carlo sampling
  if(verbose) message("simulating posterior distribution..")
  par_save <- run_sampling(Ymat = Ymat,
                           target = target,
                           n = n,
                           t = t,
                           t2 = t2,
                           p = p,
                           s = s,
                           length_sample = length_sample,
                           burn_in = burn_in,
                           thinning = thinning,
                           inventory = inventory,
                           plots = plots,
                           Gmat_prealloc = Gmat_prealloc,
                           fdat = flows,
                           stochastic_volatility = stochastic_volatility,
                           serial_correlation = serial_correlation,
                           fat_tails = fat_tails,
                           time_varying_mean = time_varying_mean,
                           factor_outliers = factor_outliers,
                           sv_process = sv_process,
                           priors = priors,
                       control = control,
                       verbose = verbose,
                       start = start$state)

  # read the stream position the sampler left behind, before anything else can
  # move it; this is what a continuation resumes from. Kept in its own variable
  # because `rng` still carries what the on.exit() above has to put back.
  rng_rec <- rng_finish(rng)

  if(verbose) message("processing output..")


  # EVALUATE POSTERIOR ------------------------------------------------------

  # average over parameter draws
  h_out <- Reduce("+", par_save$h)/length(par_save$h)
  lambda_out <- Reduce("+", par_save$lambda)/length(par_save$lambda)
  sigma_out <- Reduce("+", par_save$sigma)/length(par_save$sigma)
  omega_out <- Reduce("+", par_save$omega)/length(par_save$omega)
  phi_out <- Reduce("+", par_save$phi)/length(par_save$phi)
  rho_out <- Reduce("+", par_save$rho)/length(par_save$rho)
  Xmat_out <- par_save$Xmat_sum/par_save$Xmat_n
  rho_var <- apply(do.call(cbind,par_save$rho),1,var)

  # extract nowcasts
  ncst_mean <- ts(data = apply(do.call(cbind,par_save$ncast),1,mean),
                  start = time(par_save$ncast[[1]])[1],
                  frequency = frequency(par_save$ncast[[1]]))

  ncst_var <- ts(data = apply(do.call(cbind,par_save$ncast),1,var),
                 start = time(par_save$ncast[[1]])[1],
                 frequency = frequency(par_save$ncast[[1]]))

  # full dataset
  Xmat_full <- ts(Xmat_out,
                  start = time(Ymat)[1],
                  frequency = frequency(Ymat))



  # MEAN AND VARIANCE OF GROWTH RATES AND INDEX ------------------------------

  # cut off latent states from distributed lags and de-standardize each
  # posterior draw once; used below for both the growth-rate series (flist)
  # and the cumulated index (ilist)
  target_sd <- inventory[which(inventory$key == target),"sd"]
  target_mean <- inventory[which(inventory$key == target),"mean"]

  # with a time-varying mean the target's growth is trend plus cycle, f + m
  # (#181); the factor stays the target's growth rate
  growth_draws <- if(time_varying_mean) Map(`+`, par_save$f, par_save$m) else par_save$f
  rescale_growth <- function(fx){

    f_cut <- fx[(s+1):(t+s)]
    (f_cut * target_sd) + target_mean/k

  }
  rescaled_list <- lapply(growth_draws, rescale_growth)

  # growth rates of factor at a quarterly rate, annualized
  flist <- lapply(rescaled_list, function(f_rescaled){

    ts(((1+f_rescaled)^frequency(Ymat)-1)*100,
       start = time(Ymat)[1],
       frequency = frequency(Ymat))

  })

  f_mean <- Reduce("+", flist)/length(flist)
  f_var <- ts(apply(do.call(cbind,flist),1,var),
              start = time(f_mean)[1],
              frequency = frequency(f_mean))


  # cumulated activity index
  #
  # cumprod(1 + f), not exp(cumsum(f)). `f_rescaled` is a NET per-period rate -
  # the growth-rate block just above treats it as one, via
  # ((1 + f_rescaled)^frequency - 1) - so the gross per-period factor is
  # (1 + f_rescaled). exp(cumsum(f)) is prod(exp(f)), and exp(x) > 1 + x for
  # every x != 0, so the error was one-signed: it could only push the index up,
  # never down, and it compounded at ~f^2/2 per period. Negligible while the
  # factor is small; not negligible when it swings by tens of percent. See #92,
  # where the same slip in extract_wai_data() put the WAI level index a
  # permanent 0.08 index points above GDP after 2020.
  ilist <- lapply(rescaled_list, function(f_rescaled){

    ts(cumprod(1 + f_rescaled),
       start = time(Ymat)[1],
       frequency = frequency(Ymat))

  })

  i_mean <- Reduce("+", ilist)/length(ilist) * 100


  # posterior mean of the factor on the model's own standardized scale, kept on
  # the full t+s grid so the s latent states the distributed-lag aggregation
  # reaches back into are present. This is the factor the observation equation
  # uses, and it cannot be recovered from `f_mean` above: ((1+f)^freq - 1) is
  # convex, so inverting the mean of the annualized series does not return the
  # mean of f (at weekly frequency the gap is O(freq * var(f)) across draws,
  # which is the same order as f itself). `fcast_dfm()` returns exactly this
  # quantity as its `$factor`; #99 needs it from both models.
  f_std <- ts(as.numeric(Reduce("+", par_save$f)/length(par_save$f)),
              start = time(Ymat)[1] - s/frequency(Ymat),
              frequency = frequency(Ymat))



  # OUTPUT ------------------------------------------------------------------

  out <- list("factor" = f_mean,
              "factor_var" = f_var,
              "factor_std" = f_std,
              "index" = i_mean,
              "nowcast" = ncst_mean,
              "nowcast_var" = ncst_var,
              "target" = target,
              # h spans t+s periods, of which the first s are the latent states
              # carried by the distributed lags. Drop those and keep the t
              # in-sample periods, using the same slice as the factor above -
              # h_t describes the innovation to f_t, so the two must share an
              # index. The previous (s+2):(t+s+1) ran one past the end of h,
              # leaving a trailing NA, and was shifted one period against the
              # factor (#49).
              #
              # Returned as a `ts` on the factor's own index, which is what
              # fcast_dfm() has always done (helpers_fcast.R). It was a bare
              # numeric here, so the same quantity carried a date axis from one
              # entry point and an integer index from the other, and windowing it
              # by calendar year silently matched nothing rather than erroring
              # (#67). Values are unchanged - this adds the tsp attribute only.
              "pars" = list("h" = ts(h_out[(s+1):(t+s)],
                                     start = time(f_mean)[1],
                                     frequency = frequency(f_mean)),
                            "lambda" = lambda_out,
                            "phi" = phi_out,
                            "sigma" = sigma_out,
                            "omega" = omega_out,
                            "rho" = rho_out,
                            "rho_var" = rho_var),
              # posterior spread of each parameter block, summarised from the
              # same retained draws the means above come from. A few numbers
              # per parameter rather than every draw, which is what lets
              # mfbdfm_table_*() report uncertainty without the fit carrying
              # the whole chain. Consumes no RNG and changes nothing above it;
              # see R/tables.R (#113).
              "pars_dist" = pars_dist_ind(par_save,
                                          stochastic_volatility = stochastic_volatility,
                                          s = s, t = t),
              # `data` is the prepared matrix and `data_raw` the series as
              # supplied. Both fit classes use these names for these meanings
              # (#50); `data_raw` is new here, added so the two agree.
              "data" = Ymat,
              "data_raw" = c(flows, stocks),
              "data_augmented" = Xmat_full,
              "inventory" = inventory)

  # retained draws (#110), assembled from the draws the sampler already
  # produced and after every posterior mean above has been taken, so nothing is
  # re-simulated and no RNG is consumed. `flist` rather than par_save$f, so
  # colMeans(out$draws$factor) reproduces out$factor.
  if(isTRUE(control$keep_draws)){
    out$draws <- build_draws_ind(par_save = par_save,
                                 flist = flist,
                                 inventory = inventory,
                                 target = target,
                                 s = s, t = t,
                                 stochastic_volatility = stochastic_volatility,
                                 control = control,
                                 length_sample = length_sample,
                                 burn_in = burn_in,
                                 thinning = thinning,
                                 t2 = t2)
  }

  # the prior and control specification the fit ran under (#119, BS5.2). The
  # priors come back resolved - the data-dependent entries filled in with the
  # numbers this sample implies - and the starting values elided; see
  # fit_specification().
  # without fat tails the record is the published model's, which has no `kappa`
  if(!fat_tails) priors$kappa <- NULL
  if(!time_varying_mean) priors$trend <- NULL
  if(!factor_outliers) priors$factor_outliers <- NULL
  if(sv_process != "ar1") priors$sv_ar1 <- NULL
  .spec <- fit_specification(priors, control, t = t, p = p)
  out$priors <- .spec$priors
  out$control <- .spec$control

  # reproducibility record and the sampler's last state (#117). The state
  # carries the specification it belongs to as an attribute, so handing this
  # fit back as `starting_values` cannot silently continue a chain onto
  # different data or a different model configuration.
  out$rng <- rng_rec
  out$final_state <- structure(par_save$final_state, spec = spec)

  # what it takes to rebuild the sampler's own matrices from a fit (#101).
  # `pars` carries the posterior means a reader wants; these three are
  # bookkeeping that happens to be needed to reconstruct F0, G and K, and would
  # have had to be guessed otherwise: `p` is not recoverable from a scalar
  # `pars$phi`, `t2` is lost the moment `extend_to` pads the panel, and
  # `pars$h` is documented to cover the t in-sample periods only, so the s
  # pre-sample ones were being approximated by repeating its first value.
  # Additive, and deliberately under its own name rather than widening the
  # documented `pars` list.
  out$internal <- list(p = p, t2 = t2, h_full = as.numeric(h_out),
                       rho_fallback = par_save$rho_fallback,
                       rho_fallback_by_series = par_save$rho_fallback_by_series)
  # posterior mean of each cell's weight 1/kappa, t x n, for the plug-in precision
  # of mfbdfm_contributions(), mfbdfm_news() and logLik() (#180)
  if(fat_tails) out$internal$kappa_weight <- par_save$kappa_inv_sum / par_save$Xmat_n

  # posterior mean of the fat-tail multipliers, a t x n matrix in the panel's
  # column order; a value well above 1 marks an observation the model treated as
  # an outlier for that series (#180). Absent without fat tails.
  if(time_varying_mean){
    annualise <- function(x) ((1 + rescale_growth(x))^frequency(Ymat) - 1) * 100
    tr <- do.call(cbind, lapply(par_save$m, annualise))
    like <- function(x) ts(x, start = time(Ymat)[1], frequency = frequency(Ymat))
    out$trend <- like(rowMeans(tr))
    out$trend_bands <- like(t(apply(tr, 1, stats::quantile, probs = c(0.05, 0.95))))
    colnames(out$trend_bands) <- c("q05", "q95")
    out$cycle <- like(rowMeans(do.call(cbind, lapply(par_save$f, annualise))))
    out$pars$omega_m <- mean(unlist(par_save$omega_m))
    # the posterior mean trend on the standardised t+s grid, which fitted() and
    # residuals() add to the target's common component
    out$internal$trend_std <- as.numeric(Reduce("+", par_save$m)/length(par_save$m))
  }

  if(fat_tails){
    out$kappa <- stats::ts(par_save$kappa_sum / par_save$Xmat_n,
                           start = time(Ymat)[1], frequency = frequency(Ymat))
    colnames(out$kappa) <- as.character(inventory$key)
  }

  # factor outliers (#182): the posterior mean multiplier of each week's factor
  # innovation, and, for the plug-in precision of contributions, news and
  # logLik(), the posterior mean of 1/o over all t+s periods
  if(factor_outliers){
    o_draws <- do.call(cbind, par_save$fo)
    out$factor_outliers <- ts(rowMeans(o_draws)[(s+1):(t+s)],
                              start = time(Ymat)[1], frequency = frequency(Ymat))
    out$internal$o_weight <- rowMeans(1/o_draws)
  }

  # the stationary volatility process (#182): its level and persistence
  if(sv_process == "ar1"){
    out$pars$h_mu <- mean(unlist(par_save$h_mu))
    out$pars$h_phi <- mean(unlist(par_save$h_phi))
  }

  out$call <- match.call()
  class(out) <- "ind_dfm"

  # return results
  return(out)

}
