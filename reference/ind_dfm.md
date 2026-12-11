# Estimate a single-factor, target-anchored dynamic factor model

Estimates the Bayesian mixed-frequency dynamic factor model behind the
Swiss Weekly Activity Index (WAI) by Markov chain Monte Carlo (Gibbs)
sampling. Flow and stock indicator series of different frequencies are
combined into a single weekly activity factor that is coherent with the
low-frequency target series (typically quarterly real GDP), from which
weekly GDP nowcasts are derived.

## Usage

``` r
ind_dfm(
  flows = NULL,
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
  control = NULL
)
```

## Arguments

- flows:

  Either an
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  object carrying every series with its flow/stock classification – in
  which case `stocks` is left empty – or a named list of `ts` objects
  treated as flow variables. Must contain `target`.

- stocks:

  Named list of `ts` objects treated as stock variables, or `NULL`.
  Ignored when `flows` is an
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  object.

- target:

  Character, name of the low-frequency target series in `flows` (e.g.
  `"ch.seco.gdp.real.gdp.ssa"`).

- p:

  Integer, number of factor lags in the factor state equation.

- length_sample:

  Integer, number of posterior draws to keep.

- burn_in:

  Integer, number of initial draws to discard. `0` is allowed, which is
  what the second leg of a continued chain wants – see
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)'s
  `starting_values`.

- thinning:

  Integer, keep every `thinning`-th draw after burn-in.

- plots:

  Logical, if `TRUE` draw base-graphics diagnostic plots of the data and
  of factor/volatility convergence during sampling.

- extend_to:

  Numeric (decimal time) or `NULL`. If beyond the sample end, the
  dataset is extended with zeros so forecasts can be produced.

- stochastic_volatility:

  Logical. If `TRUE` (default) the factor innovation variance follows a
  stochastic volatility process. If `FALSE` it is a single constant
  variance, **still estimated** rather than fixed – see `@details`.

- serial_correlation:

  Logical. If `TRUE` (default) the measurement errors are allowed to be
  serially correlated and their autocorrelations are drawn. If `FALSE`
  they are held at (effectively) zero.

- fat_tails:

  Logical. If `TRUE`, the measurement errors of every series except
  `target` are Student-t rather than Gaussian: each innovation gets its
  own variance multiplier `kappa ~ IG(nu/2, nu/2)`, drawn from the data,
  so a single observation far from what the factor implies is
  down-weighted instead of setting the series' loading (Antolin-Diaz,
  Drechsel and Petrella 2024). `nu` is `priors$kappa$nu`, 5 by default;
  see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).
  The posterior mean of `kappa` is returned as `$kappa`. Default
  `FALSE`, the published model. Compare it with the Gaussian fit before
  relying on it: when the loadings are identified mainly by one large
  common episode, such as the COVID-19 recession, the errors can explain
  that episode as an outlier in each series separately. The loadings
  then shrink towards zero and the factor loses its tie to the
  indicators. On the Swiss WAI panel this made the backcast markedly
  worse.

- time_varying_mean:

  Logical. If `TRUE`, the target's mean growth is not a constant: its
  growth is a cycle `f`, which the indicators load on, plus a trend `m`,
  a slow weekly random walk that only the target sees (Antolin-Diaz,
  Drechsel and Petrella 2017). The two are drawn jointly. The activity
  factor stays the target's growth rate, trend plus cycle; the parts are
  returned as `$trend` and `$cycle`. How fast the trend may move is set
  by `priors$trend`, see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).
  Default `FALSE`, the published model with a constant mean. On the
  Swiss WAI panel's pseudo-real-time backcast it made the backcast
  slightly better and the current quarter slightly worse, neither
  significantly, so it is an option to compare against rather than a
  default.

- factor_outliers:

  Logical. If `TRUE`, the factor's own innovations are Student-t given
  the volatility path: the innovation at week `t` is
  `exp(h_t) * sqrt(o_t) * z_t`, `o_t ~ IG(nu/2, nu/2)`, so a single
  extreme week such as March 2020 is carried by its `o_t` rather than by
  a jump in the volatility path `h`, which stays smooth (Antolin-Diaz,
  Drechsel and Petrella 2024). Unlike `fat_tails`, the outlier is common
  to all series, so the loadings keep being identified by it. `nu` is
  `priors$factor_outliers$nu`, 5 by default. The posterior mean of `o`
  is returned as `$factor_outliers`. Default `FALSE`, the published
  model.

- sv_process:

  `"random_walk"` (default, the published model) or `"ar1"`. With
  `"ar1"` the factor's log-volatility `h` reverts to a level `mu` with
  persistence `phi_h`, both drawn, instead of following a random walk
  with an improper prior. `mu`'s prior is centred on the level that
  reproduces the target's robust variance; see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md),
  "Factor outliers and a stationary volatility process". Under the
  random walk only the rejection bound `h_max` in
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  keeps `h` from drifting up, and the weekly factor from turning into
  noise that cancels within each quarter; `"ar1"` with `h_max = Inf`
  replaces that bound with a prior. Their posterior means are returned
  in `$pars` as `h_mu` and `h_phi`.

- priors:

  Prior specification from
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).
  The default reproduces the published priors exactly. Note that two of
  them – the target's measurement-error variance and serial correlation
  – carry the identification rather than being tuning knobs; see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).

- control:

  Optional numerical and algorithmic settings from
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md),
  or a named list of them. Bundles the stability bounds and numerical
  guards that were previously hard-coded – the stationarity screen on
  the measurement-error autocorrelations, the caps on `phi` and `sigma`,
  and the numerical jitter. Omit it (the default) and the published
  behaviour is reproduced exactly.
  `dfm_control("ind_dfm", verbose = FALSE)` silences the progress
  messages and the progress bar; `seed` and `starting_values` there make
  a fit reproducible on its own terms and let a chain be continued.

## Value

An object of class `"ind_dfm"`: a list with components

- factor:

  `ts`, posterior mean of the annualized activity factor.

- factor_var:

  `ts`, posterior variance of the factor.

- factor_std:

  `ts`, posterior mean of the factor on the model's own standardized
  scale – the quantity the observation equation multiplies by the
  loadings – covering the `2*(k - 1)` latent periods the distributed-lag
  aggregation reaches back into as well as the sample. `factor` is the
  same path de-standardized and annualized, and that transform is
  convex, so it cannot be inverted back to this.

- index:

  `ts`, posterior mean of the cumulated activity index.

- nowcast:

  `ts`, posterior mean nowcast of the target series.

- nowcast_var:

  `ts`, posterior variance of the nowcast.

- target:

  Character, the target series name.

- pars:

  List of posterior parameter means (`h`, `lambda`, `phi`, `sigma`,
  `omega`, `rho`, `rho_var`).

- pars_dist:

  List of posterior spreads – `sd` and the 2.5%/97.5% quantiles – for
  `lambda`, `phi`, `sigma`, `rho`, `h` and the volatility parameter,
  summarised from the retained draws at fit time. The posterior *mean*
  stays in `pars`, so the two cannot disagree. Used by
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md)
  and
  [`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md);
  see there for which blocks are present and why.

- data:

  `ts` matrix of the prepared (standardized) data, in which `0` encodes
  a missing observation.

- data_raw:

  The input series, as supplied.

- data_augmented:

  `ts` matrix of the augmented dataset.

- inventory:

  Data frame describing the series (see
  [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)).

- draws:

  The retained posterior draws (see
  [mfbdfm_draws](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)),
  or `NULL` with `keep_draws = FALSE` in
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md).
  Present by default; this is what
  [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  reads.

- priors:

  The
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  object the fit ran under, **resolved**: the data-dependent entries
  that
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  holds as `NULL` are filled in with the numbers this sample implies, so
  this records what the sampler used rather than the rule it followed.
  Present whether or not `priors` was given, so a default fit records
  its priors too, and it carries the `structural_modified` flag – which
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`summary()`](https://rdrr.io/r/base/summary.html) report loudly,
  since a fit with an identifying prior overridden is not the published
  model.

- control:

  The
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  object the fit ran under, likewise including the defaults. One
  exception: `starting_values` is replaced by a marker rather than
  stored, because it is either a whole previous fit or a full set of
  parameter blocks, and keeping it would nest one fit inside the next.
  `rng$start` already records where the chain began.

- rng:

  The random stream the fit ran under: `seed` (the
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  setting, or `NULL`), `kind`
  ([`RNGkind()`](https://rdrr.io/r/base/Random.html)), `start` (the
  `.Random.seed` the sampler began from) and `end` (its position when
  the sampler finished). Recorded whether or not a seed was given, so an
  unseeded fit is still reproducible after the fact.

- final_state:

  The sampler's last draw, in its own parameter blocks (`f`, `lambda`,
  `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`, `indicators`). Pass the
  fit as
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)'s
  `starting_values` to continue the chain from here.

- internal:

  Bookkeeping the sampler's matrices cannot be rebuilt without: `p` (the
  factor lag order), `t2` (the number of periods that held data before
  `extend_to` padded the panel) and `h_full` (the posterior mean
  volatility path over all `t+s` periods, where `pars$h` covers the `t`
  in-sample ones only). Read by
  [`mfbdfm_news()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  and
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md);
  not part of the API, and present on
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fits too so the two agree.

- kappa:

  Only with `fat_tails = TRUE`: `ts` matrix, periods by series, of the
  posterior mean of each observation's variance multiplier. Well above 1
  marks an observation the model treated as an outlier for that series;
  the target's column is 1.

- trend, cycle:

  Only with `time_varying_mean = TRUE`: `ts`, the posterior mean of the
  trend in the target's growth and of the cycle around it, annualised
  like `factor`. `trend_bands` holds the 5% and 95% posterior quantiles
  of the trend. `factor` is trend plus cycle, the cycle being `factor`
  with the full-sample mean in place of the trend. `pars$omega_m` is the
  variance of the trend's weekly steps on the standardised scale.

- factor_outliers:

  Only with `factor_outliers = TRUE`: `ts`, the posterior mean of each
  week's factor-innovation multiplier `o`. Well above 1 marks a week the
  model treated as a common outlier.

- call:

  The matched call.

## Details

The factor is identified by fixing its loading on `target` to one and
shrinking the target's measurement-error variance and autocorrelation
toward zero (informative priors), so the extracted factor closely tracks
the observed growth rate of `target` rather than being merely correlated
with it. This resolves the usual scale/sign indeterminacy of dynamic
factor models and yields a directly interpretable high-frequency proxy
for the target series (see Kronenberg 2026, Sect. 2.4). All other series
are standardized and enter with uninformative priors. Missing and
lower-frequency observations are estimated as latent states via data
augmentation; the factor state equation includes stochastic volatility,
and measurement errors are quasi-differenced to remove serial
correlation (see `@references`).

Because the factor's scale is pinned by the loading restriction, the
factor innovation variance is a free parameter that the data must
determine. Setting `stochastic_volatility = FALSE` therefore does
**not** fix that variance: it replaces the time-varying volatility path
with a single constant variance which is still estimated, drawn from its
conjugate inverse-gamma posterior each iteration. (This differs from
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
whose loadings are unrestricted and whose innovation variance
consequently carries the identification and *is* fixed at one when its
stochastic volatility is switched off. The two models pin the scale in
different places, so switching the same option off means something
different in each.)

## Assumptions

This is a linear state-space model with time-invariant coefficients, so
the input series are assumed **stationary** – in practice, that they
arrive already transformed, as growth rates or differences rather than
levels. Spelled out, per input series:

- a constant mean and a constant autocovariance function (weak, or
  second-order, stationarity).
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  subtracts a full-sample mean and divides by a full-sample standard
  deviation, which centres and scales but does **not** detrend or
  difference: a trending or unit-root series handed over stays one.

- constant measurement coefficients: one loading and one idiosyncratic
  variance for the whole sample, with the measurement error an AR(1)
  whose coefficient is likewise constant (`serial_correlation`).

- no seasonality, which is not modelled at all – a seasonal input pushes
  its seasonality into the common factor, so inputs are assumed
  seasonally adjusted (the shipped series are).

- no structural breaks in the loadings or variances. Stochastic
  volatility absorbs changes in the *factor's* innovation variance,
  which is what carries the 2020 swing, but nothing else is allowed to
  move.

Of the model's own quantities only that factor innovation variance may
vary over time, and the factor's state equation is held inside the
stationary region: here
[`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)'s
`phi_sum_max` (default 0.9) rejects a draw whose autoregressive
coefficients sum beyond it and keeps the previous one, while
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
rejects an unstable VAR draw in its Metropolis-Hastings step. Those are
constraints on the sampler, not tests of the data: they keep the state
equation stationary whatever the input looks like.

Nothing here checks the input for stationarity, deliberately – the
package cannot know what transformation you intended, and refusing a
persistent series would be wrong as often as right. It reports instead:
[`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
computes a lag-1 autocorrelation and a Dickey-Fuller t-ratio per series,
and its [`print()`](https://rdrr.io/r/base/print.html) names any flow
that looks like a level. See the "Levels or growth rates?" section of
[`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
for what that screen can and cannot tell you.

## Forecast horizon and error margins

Nowcast errors widen with the forecast horizon, for two reasons that are
worth separating:

- **Within the target period**, each further high-frequency observation
  enters the distributed-lag aggregation (see
  [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)),
  so a larger share of the period is observed rather than projected.

- **Beyond the end of the data**, the factor is projected by its own
  state equation: the conditional mean decays toward the unconditional
  one at roughly `phi^h` while the forecast variance accumulates
  innovation variance, so both the error and `nowcast_var` grow with the
  horizon `h`.

Measured on synthetic data drawn from this model's own measurement
equation, over six real-time cut-offs and against the noise-free target
(the fixture in `tests/testthat/helper-synthetic.R`): RMSE 0.78 for a
target period that is complete but not yet published, 1.14 one period
ahead and 1.35 two ahead, against a target standard deviation of 1 and
1.65 for a no-information benchmark. (Figures from one run on one
platform; MCMC output is not bit-identical across platforms, so the
pattern is what carries, not the third digit.)

**Backcasting runs the other way, and that is not a contradiction.**
What drives the error is missing data, not distance from the target
period. Once the period has passed, waiting longer only adds data – so
at those same cut-offs the RMSE for a period whose target value has
since been published is 0.013 one period back and 0.016 two back – the
0.02 measurement noise built into the fixture, rather than anything that
grows with distance. That is the anchoring at work: with `target`
observed, the model reproduces it almost exactly (see
[`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md)
for why that makes in-sample comparisons uninformative). Both cases are
tested in `tests/testthat/test-ind_dfm.R`.

`nowcast_var` is the posterior variance of the nowcast across the
retained draws, so an error margin is immediate – and trimming by it is
a filter on the series:

    half_width <- 1.96 * sqrt(fit$nowcast_var)   # ~95% credible interval
    usable <- fit$nowcast[half_width < 0.5]      # drop the too-uncertain ones

Read it for what it is: a posterior variance conditional on the model,
which widens with the horizon for the same reason the errors do, but
which is pinned near zero wherever `target` is observed. It is
informative about the unobserved periods – the nowcasts and forecasts –
and not a substitute for an out-of-sample error measured over vintages
(see
[`cut_data_real_time()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data_real_time.md)).

## Degenerate input series

Every series is standardized by its own standard deviation before it
enters the model, so a series that is constant, or that has no
non-missing observations at all, cannot be used: standardizing it
divides by zero or by `NA`. Such a series also carries no information
about the factor, so it is **dropped before fitting**, with a warning
naming every series dropped (condition class
`mfbdfm_warning_dropped_series` – see
[`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
on muffling it). A series with a single non-missing observation counts
as constant.

`target` is the exception. The factor is anchored to it in `ind_dfm()`
and it selects the surfaced nowcast in
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
so a degenerate target is an error rather than a drop. A zero-length
series, or one whose storage mode is not numeric (a character or complex
`ts` is still a valid `ts`), is likewise an error, naming the series.

More series than time periods is *not* degenerate – summarising many
series with few factors is what the model is for – and both entry points
fit such a panel.

## Missing values and the absence of an na_action argument

**Missing observations are expected input, not a problem to be disposed
of before fitting.** `NA` is how an unobserved high-frequency period is
spelled, and a mixed-frequency panel is mostly made of them: a quarterly
target observed once every thirteen weeks is missing in twelve of
thirteen weekly periods, and a series that starts late, ends early or is
published with a lag is missing at the edges. Every one of those is
estimated as a latent state by data augmentation – a draw from its
conditional posterior at each iteration, given the factor and that
series' own loading and error process – so the missing periods are part
of what the sampler infers rather than something it works around.

Neither entry point therefore takes an `na_action` argument, and neither
has a `...` to pass one through. The two choices such an argument
usually offers do not exist here: *erroring* on `NA` would reject nearly
every real mixed-frequency panel, including the shipped datasets, and
*imputing* `NA` before fitting would substitute a worse estimate of the
same quantity the model estimates jointly with everything else – then
hide it, by handing the sampler a fabricated observation as if it had
been measured. The estimator is the missing-value treatment, and it is
not optional.

Two consequences worth knowing:

- `Inf` and `NaN` are **not** missing values and are refused by name,
  before fitting.
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  standardizes each series by its own mean and standard deviation, so
  one `Inf` makes both `NaN` and the entire column leaves the
  standardization as `NaN`; `NaN` also passes
  [`is.na()`](https://rdrr.io/r/base/NA.html), so it would otherwise be
  augmented as though it were a genuinely unobserved period. Supply `NA`
  for missing.

- A series with *no* non-missing observations at all cannot be
  standardized and is dropped – see "Degenerate input series" above.

## Character arguments are case-sensitive

Throughout the package, character arguments are matched **exactly**,
with no case folding. `target` is compared against the names of the
supplied series as given, so `target = "GDP"` does not find a series
named `"gdp"` – it errors, listing the available names. Fixed choice
sets (`model` and `type` in
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md),
`model` in
[`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md),
`method` and `analysis_set` in the analytics table builders, and the
rest) go through [`match.arg()`](https://rdrr.io/r/base/match.arg.html),
which is likewise case-sensitive, though it does accept an unambiguous
abbreviation.

This is deliberate rather than an oversight: series names are data, and
lower-casing them to be helpful would quietly merge two series that
differ only in case and make the name the fit reports back differ from
the name that went in.

## Reproducibility across seeds

A fit is exactly reproducible given a seed, but two *different* seeds
give two different chains, and on a finite chain they do not land in the
same place. How far apart they land was measured rather than assumed:
five seeds at `length_sample = 300`, `burn_in = 100`, on
`data_ch_dataset_test` windowed from 2019 (three flows, two stocks),
pairwise correlations across all ten pairs of seeds.

|               |                |               |            |
|---------------|----------------|---------------|------------|
| **component** | **worst pair** | **best pair** | **median** |
| `nowcast`     | 0.9999         | 1.000         | 1.000      |
| `factor`      | 0.998          | 0.999         | 0.999      |
| `pars$lambda` | 0.9996         | 1.000         | 0.9999     |

The anchoring pins the factor's 23-week aggregate to the target, but
weekly movements that cancel within that window are free, so a panel
could in principle have more than one mode. None was seen on this panel:
at 2000 draws, 12 of 12 seeds gave the financial series the same sign,
though their plug-in [`logLik()`](https://rdrr.io/r/stats/logLik.html)
still ranged from -1061 to -1032. That does not prove there is no other
mode. If you fit a small panel, compare a few seeds.

These correlations describe paths, not the Monte Carlo error of a number
being published. For that use
[`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md),
which removes the error from the imputed data, and
[`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md),
which reports what is left. The same measurement for
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
is in
[`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
and its factors agree much less closely, for a reason specific to that
model.

Perturbing the inputs by noise of `.Machine$double.eps` scale, with the
seed held fixed, moved the nowcast by 1.5e-16 at most – the perturbation
propagates, it is not amplified. Both measurements are asserted against
in the extended test suite (`MFBDFM_EXTENDED_TESTS=true`).

## References

Kronenberg, P. (2026). A high-frequency GDP indicator for Switzerland.
*Swiss Journal of Economics and Statistics*, 162, 10.
[doi:10.1186/s41937-026-00157-w](https://doi.org/10.1186/s41937-026-00157-w)

Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025). Tracking
economic activity with alternative high-frequency data. *Journal of
Applied Econometrics*, 40(3), 270-290.
[doi:10.1002/jae.3104](https://doi.org/10.1002/jae.3104)

## See also

[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
for the multi-factor model,
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
to vary the priors,
[`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md)
to extract the nowcasts from the fit,
[`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
for convergence diagnostics over the retained draws, and
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
for the `print`, `summary`, `plot`, `coef`, `fitted`, `residuals` and
`as.data.frame` methods.

Other model fitting functions:
[`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md),
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
[`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md),
[`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)

## Examples

``` r
# \donttest{
# the shipped example dataset already carries the GDP target and its
# flow/stock classification, so no `target =` is needed here
data(mfbdfm_example_data)
set.seed(1)
fit <- ind_dfm(mfbdfm_example_data, length_sample = 50, burn_in = 10)
#> preallocating..
#> simulating posterior distribution..
#> 
  |                                                                            
  |                                                                      |   0%
  |                                                                            
  |=                                                                     |   2%
  |                                                                            
  |==                                                                    |   3%
  |                                                                            
  |====                                                                  |   5%
  |                                                                            
  |=====                                                                 |   7%
  |                                                                            
  |======                                                                |   8%
  |                                                                            
  |=======                                                               |  10%
  |                                                                            
  |========                                                              |  12%
  |                                                                            
  |=========                                                             |  13%
  |                                                                            
  |==========                                                            |  15%
  |                                                                            
  |============                                                          |  17%
  |                                                                            
  |=============                                                         |  18%
  |                                                                            
  |==============                                                        |  20%
  |                                                                            
  |===============                                                       |  22%
  |                                                                            
  |================                                                      |  23%
  |                                                                            
  |==================                                                    |  25%
  |                                                                            
  |===================                                                   |  27%
  |                                                                            
  |====================                                                  |  28%
  |                                                                            
  |=====================                                                 |  30%
  |                                                                            
  |======================                                                |  32%
  |                                                                            
  |=======================                                               |  33%
  |                                                                            
  |========================                                              |  35%
  |                                                                            
  |==========================                                            |  37%
  |                                                                            
  |===========================                                           |  38%
  |                                                                            
  |============================                                          |  40%
  |                                                                            
  |=============================                                         |  42%
  |                                                                            
  |==============================                                        |  43%
  |                                                                            
  |================================                                      |  45%
  |                                                                            
  |=================================                                     |  47%
  |                                                                            
  |==================================                                    |  48%
  |                                                                            
  |===================================                                   |  50%
  |                                                                            
  |====================================                                  |  52%
  |                                                                            
  |=====================================                                 |  53%
  |                                                                            
  |======================================                                |  55%
  |                                                                            
  |========================================                              |  57%
  |                                                                            
  |=========================================                             |  58%
  |                                                                            
  |==========================================                            |  60%
  |                                                                            
  |===========================================                           |  62%
  |                                                                            
  |============================================                          |  63%
  |                                                                            
  |==============================================                        |  65%
  |                                                                            
  |===============================================                       |  67%
  |                                                                            
  |================================================                      |  68%
  |                                                                            
  |=================================================                     |  70%
  |                                                                            
  |==================================================                    |  72%
  |                                                                            
  |===================================================                   |  73%
  |                                                                            
  |====================================================                  |  75%
  |                                                                            
  |======================================================                |  77%
  |                                                                            
  |=======================================================               |  78%
  |                                                                            
  |========================================================              |  80%
  |                                                                            
  |=========================================================             |  82%
  |                                                                            
  |==========================================================            |  83%
  |                                                                            
  |============================================================          |  85%
  |                                                                            
  |=============================================================         |  87%
  |                                                                            
  |==============================================================        |  88%
  |                                                                            
  |===============================================================       |  90%
  |                                                                            
  |================================================================      |  92%
  |                                                                            
  |=================================================================     |  93%
  |                                                                            
  |==================================================================    |  95%
  |                                                                            
  |====================================================================  |  97%
  |                                                                            
  |===================================================================== |  98%
  |                                                                            
  |======================================================================| 100%
#> processing output..
fit$nowcast
#>               Qtr1          Qtr2          Qtr3          Qtr4
#> 2015 -0.0005456292  0.0016734822  0.0070060618  0.0073792162
#> 2016  0.0034292630  0.0027131786  0.0023326706  0.0004949588
#> 2017  0.0026201805  0.0080288959  0.0079215772  0.0100128250
#> 2018  0.0103582395  0.0073476294 -0.0014075064  0.0052685248
#> 2019  0.0020118178  0.0065040392  0.0030230680  0.0019994029
#> 2020 -0.0107537191 -0.0657944637  0.0590157120  0.0091009801
#> 2021  0.0059674656  0.0253669372  0.0197807886  0.0101044575
#> 2022  0.0023578164  0.0068061945  0.0049971056  0.0020752306
#> 2023  0.0061922769 -0.0036206366  0.0045566291  0.0036724641
#> 2024 -0.0011813888  0.0078461420  0.0029017371  0.0051754696
#> 2025  0.0078585022  0.0012306401 -0.0044005708  0.0015063374
#> 2026 -0.0023499176                                          

# an error margin from the posterior variance, and the nowcasts that are
# precise enough to use (see "Forecast horizon and error margins")
half_width <- 1.96 * sqrt(fit$nowcast_var)
utils::tail(cbind(nowcast = fit$nowcast, half_width = half_width), 4)
#>              nowcast   half_width
#> 2025 Q2  0.001230640 9.605866e-07
#> 2025 Q3 -0.004400571 1.057995e-06
#> 2025 Q4  0.001506337 8.508158e-07
#> 2026 Q1 -0.002349918 1.590734e-02
fit$nowcast[half_width < 0.5]
#>  [1] -0.0005456292  0.0016734822  0.0070060618  0.0073792162  0.0034292630
#>  [6]  0.0027131786  0.0023326706  0.0004949588  0.0026201805  0.0080288959
#> [11]  0.0079215772  0.0100128250  0.0103582395  0.0073476294 -0.0014075064
#> [16]  0.0052685248  0.0020118178  0.0065040392  0.0030230680  0.0019994029
#> [21] -0.0107537191 -0.0657944637  0.0590157120  0.0091009801  0.0059674656
#> [26]  0.0253669372  0.0197807886  0.0101044575  0.0023578164  0.0068061945
#> [31]  0.0049971056  0.0020752306  0.0061922769 -0.0036206366  0.0045566291
#> [36]  0.0036724641 -0.0011813888  0.0078461420  0.0029017371  0.0051754696
#> [41]  0.0078585022  0.0012306401 -0.0044005708  0.0015063374 -0.0023499176
# }
```
