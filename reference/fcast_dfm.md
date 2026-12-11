# Estimate a multi-factor mixed-frequency dynamic factor model

Estimates the Bayesian multi-factor mixed-frequency dynamic factor model
of Eckert, Kronenberg, Mikosch & Neuwirth (2025) by Markov chain Monte
Carlo. Flow and stock indicator series of different frequencies are
combined into `q` common factors, from which high-frequency estimates
and nowcasts are derived for every input series.

## Usage

``` r
fcast_dfm(
  flows = NULL,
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
  control = NULL
)
```

## Arguments

- flows:

  Either an
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  object carrying all series and their flow/stock classification, or a
  named list of `ts` objects treated as flow variables, or `NULL`. Must
  contain `target` if `stocks` does not.

- stocks:

  Named list of `ts` objects treated as stock variables, or `NULL`.

- target:

  Character, name of the series of interest (e.g.
  `"ch.seco.gdp.real.gdp.ssa"`). Must be present in `flows` or `stocks`.
  Does not affect estimation; see Details.

- p:

  Integer, number of lags in the factor VAR.

- q:

  Integer, number of factors. Must be smaller than the number of input
  series.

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

  Logical, if `TRUE` draw diagnostic plots of the factors, stochastic
  volatility and trace plots during sampling.

- extend:

  Numeric or `NULL`. If given, the dataset is extended by this many
  years with zeros so forecasts can be produced.

- stochastic_volatility:

  Logical, include stochastic volatility in the factor state equation.

- serial_correlation:

  Logical, model serial correlation in the measurement errors. If
  `FALSE`, the autocorrelations are fixed near zero.

- fat_tails:

  Logical. Student-t measurement errors, as in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md):
  a weekly cell's error variance is `sigma * kappa`,
  `kappa ~ IG(nu/2, nu/2)` with `nu` from `priors$kappa`; a
  lower-frequency observation has one `kappa`, shared by the weeks of
  its period. Unlike in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  the target gets one too, as nothing anchors it here. The factor redraw
  of the evaluation phase, which gives `fit$factor`, weights each cell
  by the posterior mean of `1/kappa`. Experimental (#189); default
  `FALSE`.

- time_varying_mean:

  Logical. A trend in the target's mean growth, as in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  Not implemented for this model yet: `TRUE` is an error. Default
  `FALSE`.

- factor_outliers:

  Logical. Student-t factor innovations: the q factors' innovation is
  `exp(h_t) * sqrt(o_t) * z_t` with one multiplier
  `o_t ~ IG(nu/2, nu/2)` per week, shared by the factors, and `nu` from
  `priors$factor_outliers` (Antolín-Díaz, Drechsel and Petrella 2024). A
  large common shock can then be carried by the factors in that week,
  which the stochastic volatility here cannot do, as its spread is
  normalised away on every draw. Experimental (#189); default `FALSE`.

- sv_process:

  A stationary volatility process, as in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  Not implemented for this model, whose volatility path's level is
  normalised away on every draw: anything but `"random_walk"` is an
  error.

- ncores:

  Integer or `NULL`. Number of cores for the rotation step, which is run
  in parallel via doParallel when supplied.

- priors:

  Prior specification from
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).
  The default reproduces the published priors exactly. Note that the
  loading prior carries the identification – it must stay diffuse for
  the post-hoc rotation to work; see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md).

- control:

  Optional numerical and algorithmic settings from
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md),
  or a named list of them. Bundles the rotation stopping rule and the
  stability bounds that were previously hard-coded. Omit it (the
  default) and the published behaviour is reproduced exactly;
  `dfm_control("fcast_dfm", strict = TRUE)` switches the rotation to the
  algorithm as specified in the online appendix, and
  `dfm_control("fcast_dfm", verbose = FALSE)` silences the progress
  messages and the progress bar. `seed` and `starting_values` there make
  a fit reproducible on its own terms and let a chain be continued.

## Value

An object of class `"fcast_dfm"`: a list with components

- factor:

  `ts` matrix of the `q` posterior mean factors, on the model's own
  standardized scale and covering the `2*(k - 1)` latent periods the
  distributed-lag aggregation reaches back into as well as the sample.
  ([`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  annualizes and de-standardizes its `factor`; the counterpart of this
  component there is `factor_std`.)

- factor_var:

  `ts` matrix of the corresponding variances.

- target:

  Character, the series named by `target`.

- nowcast, nowcast_var:

  `ts`, posterior mean and variance of the nowcast for `target`,
  extracted from `ncst`.

- pars:

  List of posterior means (`lambda`, `phi`, `sigma`, `rho`, `rho_var`,
  `h`) and the model dimensions (`n`, `q`, `p`, `s`, `t`, `k`).

- pars_dist:

  List of posterior spreads – `sd` and the 2.5%/97.5% quantiles – for
  `lambda`, `phi`, `sigma`, `rho` and `h`, read out of the rotated draws
  at fit time. The posterior *mean* stays in `pars`, so the two cannot
  disagree. There is deliberately no `omega` entry: `omega` is drawn
  here but not packed into the rotated draws these summaries are read
  from (its draws are in `draws`). Used by
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md)
  and
  [`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md).

- ncst:

  List with `mean` and `var`, each a named list of nowcasts for every
  input series at its own frequency.

- data:

  `ts` matrix of the prepared (standardized) data, in which `0` encodes
  a missing observation.

- data_raw:

  The input series, as supplied.

- data_hf:

  List with `mean` and `var`, each a named list of high-frequency
  growth-rate estimates for every input series.

- data_augmented:

  `ts` matrix of the augmented dataset.

- data_augmented_rescaled:

  The same, back on each series' original scale.

- inventory:

  Data frame describing the series (see
  [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)).

- target_series:

  List collecting everything about `target` for inspection: `nowcast` (a
  data frame of `time`, `observed`, `mean`, `lower`, `upper` at the
  target's own frequency) and `high_frequency` (the same columns for the
  high-frequency growth estimate). See
  [fcast_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md).

- draws:

  The retained posterior draws, **after rotation and identification**
  (see
  [mfbdfm_draws](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)),
  or `NULL` with `keep_draws = FALSE` in
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md).
  Present by default; this is what
  [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  reads.

- priors, control:

  The resolved
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  and
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  objects the fit ran under, including the defaults when nothing was
  passed; see
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  for what "resolved" covers and why `control$starting_values` is
  elided. [`print()`](https://rdrr.io/r/base/print.html) and
  [`summary()`](https://rdrr.io/r/base/summary.html) show the full
  specification, and flag a fit whose identifying prior was overridden.

- rng:

  The random stream the fit ran under: `seed` (the
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  setting, or `NULL`), `kind`
  ([`RNGkind()`](https://rdrr.io/r/base/Random.html)), `start` (the
  `.Random.seed` the sampler began from) and `end` (its position when
  the **sampler** finished, which is before the evaluation phase redraws
  the factors – that is the position a continuation resumes from).
  Recorded whether or not a seed was given.

- final_state:

  The sampler's last draw, **unrotated**, in its own parameter blocks
  (`f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`,
  `indicators`). Pass the fit as
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)'s
  `starting_values` to continue the chain from here; see there for why
  the two legs' *rotated* output is not comparable.

- internal:

  `p`, `t2` and `h_full`, for parity with
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  – see there. All three are already available from `pars` in this
  class; the element exists so a consumer need not know which class it
  was handed. Not part of the API.

- call:

  The matched call.

## Details

This is a different model from
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
not a multi-factor setting of it. The two differ in how the factors are
identified, in their priors, and in how the autoregressive coefficients
are drawn:

- Identification:

  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  identifies the factor *during* sampling, by fixing the loading on
  `target` to one and shrinking that series' measurement error toward
  zero, so the factor is directly interpretable as the target's growth
  rate. `fcast_dfm()` instead samples an unidentified model and resolves
  the rotational indeterminacy afterwards: every draw is rotated onto a
  common reference by orthogonal Procrustes, then one global rotation is
  chosen to make the average loading matrix close to its varimax
  rotation.

- Priors:

  `fcast_dfm()` uses uninformative priors throughout; no series is
  treated specially.

- Factor dynamics:

  The factors follow a VAR(`p`) whose coefficients are drawn by
  Metropolis-Hastings with a stationarity constraint, rather than the
  conjugate Gibbs step used by
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  A single stochastic volatility path is shared by all `q` factors.

Because identification differs, `fcast_dfm(q = 1)` is **not** equivalent
to
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
Use
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
for the target-anchored single-factor model of Kronenberg (2026), and
`fcast_dfm()` for the multi-factor model.

## Maturity

The **sampler is validated by simulation recovery**: data generated from
a known `q`-factor process is recovered at the trace R-squared values
published for this model (Eckert et al. 2025, Table 1, columns 6-8),
with the paper's figure inside the 95% interval of the Monte Carlo mean
in all three cells – including the misspecified `q_f = 2, q_hat = 1`
cell, which acts as a negative control by scoring around 0.4 rather than
high. (`dev/mc_recovery.R`, \#52.)

The **post-hoc rotation is not** so validated, and cannot be by that
measure: the trace R-squared is rotation-invariant by construction, so
it is blind to the rotation step – measured directly, unrotated 0.868
against rotated 0.869. A test that does exercise it, agreement of the
loading matrix across seeds, shows the rotation doing real work (0.62 to
0.88 in the worst case) but not reaching uniqueness: runs at different
seeds still settle on visibly different rotations. The likely cause is
the stopping rule, which uses the mean of the Givens angles where the
online appendix specifies the sum; see \#46.

So the factors and the nowcasts are on solid ground, while the *sign and
scale of individual loadings* should not be read as unique across runs.
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
whose factor is identified during sampling rather than afterwards,
remains the settled entry point.

`target` does not enter the estimation. It names the series whose
nowcast is surfaced at the top level of the return value for
convenience; results for every series remain available in `ncst` and
`data_hf`.

## Reproducibility across seeds

Measured the same way as for
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
(see
[`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)):
five seeds at `length_sample = 300`, `burn_in = 100`, `q = 2`, on
`data_ch_dataset_test` windowed from 2019, pairwise over all ten pairs
of seeds. Factors are identified only up to rotation and sign, so each
factor is matched to whichever factor of the other fit it correlates
with most strongly in absolute value, and the loadings are permuted onto
a common order with them.

|               |                |               |
|---------------|----------------|---------------|
| **component** | **worst pair** | **best pair** |
| `nowcast`     | 0.981          | 1.000         |
| `factor`      | 0.454          | 0.998         |
| `pars$lambda` | 0.805          | 1.000         |

The nowcast path is close to as reproducible as
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)'s,
and the factors and loadings are far less so. A path correlation hides
the level of the latest quarter, which on this panel and chain length
still differs clearly between seeds. That is a property of the model,
not a defect: the chain samples an unidentified system and the rotation
is resolved afterwards, and the post-hoc rotation does not reach
uniqueness across runs. The nowcast is invariant to the rotation, which
is why it is unaffected. Do not read a factor from a single run as the
factor; the nowcast is the quantity to compare across runs.

Perturbing the inputs by noise of `.Machine$double.eps` scale, with the
seed held fixed, moved the nowcast by 1.5e-16 at most and left both
factors matched at correlation 1. Both measurements are asserted against
in the extended test suite (`MFBDFM_EXTENDED_TESTS=true`).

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

`target` is the exception. The factor is anchored to it in
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
and it selects the surfaced nowcast in `fcast_dfm()`, so a degenerate
target is an error rather than a drop. A zero-length series, or one
whose storage mode is not numeric (a character or complex `ts` is still
a valid `ts`), is likewise an error, naming the series.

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
`fcast_dfm()` rejects an unstable VAR draw in its Metropolis-Hastings
step. Those are constraints on the sampler, not tests of the data: they
keep the state equation stationary whatever the input looks like.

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

## References

Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025). Tracking
economic activity with alternative high-frequency data. *Journal of
Applied Econometrics*, 40(3), 270-290.
[doi:10.1002/jae.3104](https://doi.org/10.1002/jae.3104)

Kronenberg, P. (2026). A high-frequency GDP indicator for Switzerland.
*Swiss Journal of Economics and Statistics*, 162, 10.
[doi:10.1186/s41937-026-00157-w](https://doi.org/10.1186/s41937-026-00157-w)

## See also

[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
for the single-factor, target-anchored model,
[`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md)
to extract the nowcasts from the fit, and
[fcast_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
for the methods the fit supports.

Other model fitting functions:
[`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md),
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
[`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md),
[`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)

## Examples

``` r
# \donttest{
data(mfbdfm_example_data)
set.seed(1)
fit <- fcast_dfm(mfbdfm_example_data, q = 2, length_sample = 20, burn_in = 5)
#> preallocating..
#> simulating posterior distribution..
#> 
  |                                                                            
  |                                                                      |   0%
  |                                                                            
  |===                                                                   |   4%
  |                                                                            
  |======                                                                |   8%
  |                                                                            
  |========                                                              |  12%
  |                                                                            
  |===========                                                           |  16%
  |                                                                            
  |==============                                                        |  20%
  |                                                                            
  |=================                                                     |  24%
  |                                                                            
  |====================                                                  |  28%
  |                                                                            
  |======================                                                |  32%
  |                                                                            
  |=========================                                             |  36%
  |                                                                            
  |============================                                          |  40%
  |                                                                            
  |===============================                                       |  44%
  |                                                                            
  |==================================                                    |  48%
  |                                                                            
  |====================================                                  |  52%
  |                                                                            
  |=======================================                               |  56%
  |                                                                            
  |==========================================                            |  60%
  |                                                                            
  |=============================================                         |  64%
  |                                                                            
  |================================================                      |  68%
  |                                                                            
  |==================================================                    |  72%
  |                                                                            
  |=====================================================                 |  76%
  |                                                                            
  |========================================================              |  80%
  |                                                                            
  |===========================================================           |  84%
  |                                                                            
  |==============================================================        |  88%
  |                                                                            
  |================================================================      |  92%
  |                                                                            
  |===================================================================   |  96%
  |                                                                            
  |======================================================================| 100%
#> running rotation of each draw..
#> Rotation iteration 1: convergence 8.05e-07
#> Rotation iteration 2: convergence 4.52e-08
#> Rotation iteration 3: convergence 2.69e-09
#> Rotation iteration 4: convergence 1.61e-10
#> running identification..
#> processing output..
fit
#> Multi-factor mixed-frequency dynamic factor model (Eckert et al. 2025)
#> Call: fcast_dfm(flows = mfbdfm_example_data, q = 2, length_sample = 20,     burn_in = 5)
#> 
#>   series (n)      : 8
#>   factors (q)     : 2
#>   factor lags (p) : 1
#>   periods (t)     : 541
#> 
#> Target series: ch.seco.gdp.real.gdp.ssa
#> 
#>   Most recent nowcasts (95% band):
#> 
#>         time   observed    nowcast      lower      upper
#>     2024.250     0.0078     0.0078     0.0078     0.0078
#>     2024.500     0.0029     0.0029     0.0029     0.0029
#>     2024.750     0.0052     0.0052     0.0052     0.0052
#>     2025.000     0.0079     0.0079     0.0079     0.0079
#>     2025.250     0.0012     0.0012     0.0012     0.0012
#>     2025.500    -0.0044    -0.0044    -0.0044    -0.0044
#>     2025.750     0.0015     0.0015     0.0015     0.0015
#>     2026.000         NA    -0.0003    -0.0195     0.0188
#> 
#>   1 of 45 periods have no observed value (nowcast/backcast).
#> 
#> Priors for fcast_dfm()  [type: default]
#> 
#>   lambda        b0 = 0, B0 = 1e+09  [structural]
#>   sigma         c0 = 3, d0 = 1e-09
#>   rho           r0 = 0, R0 = 0.001848
#>   omega         c0 = 3, d0 = 1
#>   factor_outliers nu = 5
#>   kappa         nu = 5
#> 
#> Control settings for fcast_dfm()
#> 
#>   rho_max                  0.99      
#>   rho_max_tries            10        
#>   rho_fallback             0.98      
#>   jitter                   1e-09     
#>   sv_offset                0.001     
#>   verbose                  TRUE      
#>   keep_draws               TRUE      
#>   keep_factor_draws        FALSE     
#>   seed                     NULL      
#>   starting_values          NULL      
#>   scale_exclude            NULL      
#>   omega_max                1         
#>   rotation_criterion       "mean"    
#>   rotation_tol             1e-09     
#>   rotation_max_iter        5         
#>   rotation_init_tol        1e-09     
#>   rotation_init_max_iter   100       
#>   rotation_on_failure      "warning" 
#> 
#>   Note: rotation_criterion "mean" is weaker than the published rule.
#>   dfm_control("fcast_dfm", strict = TRUE) matches Eckert et al. (2025).
#> 
#>   (the specification above is stored with the fit, as $priors and $control)
#> 
#> Full results: $factor, $ncst (all series), $data_hf, $target_series;
#> mfbdfm_nowcast() for the target's nowcasts
#> Tables: mfbdfm_table_loadings(), mfbdfm_table_parameters(),
#> mfbdfm_table_nowcast()
#> Draws: $draws, mfbdfm_diagnostics()

# an error margin from the posterior variance of the nowcast, and the
# nowcasts precise enough to use (see "Forecast horizon and error margins")
half_width <- 1.96 * sqrt(fit$nowcast_var)
utils::tail(cbind(nowcast = fit$nowcast, half_width = half_width), 4)
#>               nowcast   half_width
#> 2025 Q2  0.0012306365 8.933517e-07
#> 2025 Q3 -0.0044006116 8.730815e-07
#> 2025 Q4  0.0015061483 8.621732e-07
#> 2026 Q1 -0.0003330438 1.911762e-02
fit$nowcast[half_width < 0.5]
#>  [1] -0.0005457759  0.0016735613  0.0070060273  0.0073792474  0.0034293895
#>  [6]  0.0027133380  0.0023327265  0.0004948371  0.0026201045  0.0080288845
#> [11]  0.0079216267  0.0100128516  0.0103582214  0.0073478659 -0.0014078238
#> [16]  0.0052684702  0.0020119152  0.0065038044  0.0030231492  0.0019994601
#> [21] -0.0107536835 -0.0657945000  0.0590157037  0.0091011026  0.0059673572
#> [26]  0.0253671559  0.0197807212  0.0101045353  0.0023577189  0.0068061416
#> [31]  0.0049972177  0.0020753160  0.0061922612 -0.0036205028  0.0045566253
#> [36]  0.0036725205 -0.0011814419  0.0078462449  0.0029018744  0.0051755171
#> [41]  0.0078584757  0.0012306365 -0.0044006116  0.0015061483 -0.0003330438
# }
```
