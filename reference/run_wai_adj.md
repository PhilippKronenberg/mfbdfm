# Fit the WAI dynamic factor model at a given evaluation date

Runs
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
with the settings used in the WAI out-of-sample evaluation and windows
the factor and nowcast output to the evaluation date.

## Usage

``` r
run_wai_adj(
  flows,
  stocks,
  target,
  date,
  dataset_used,
  p = 1,
  length_sample = 5000,
  burn_in = 1000,
  thinning = 1,
  stochastic_volatility = TRUE,
  serial_correlation = TRUE,
  fat_tails = FALSE,
  time_varying_mean = FALSE,
  factor_outliers = FALSE,
  sv_process = c("random_walk", "ar1"),
  priors = dfm_priors("ind_dfm"),
  control = NULL,
  output_dir = NULL,
  extend_to = NULL
)
```

## Arguments

- flows:

  Named list of `ts` objects containing `target`.

- stocks:

  Named list of `ts` objects.

- target:

  Character, name of the target series in `flows`.

- date:

  Numeric (decimal time), evaluation date; the factor is cut at this
  date.

- dataset_used:

  Character, dataset label used as sub-directory when saving.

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

  Optional settings from
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md),
  passed to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  e.g. `dfm_control("ind_dfm", verbose = FALSE)` for a quiet fit or
  `scale_exclude` (#190).

- output_dir:

  Directory to save the fit to, or `NULL` (default) to skip saving. When
  given, the fit is saved as
  `file.path(output_dir, dataset_used, "fit_<date>.Rda")`.

- extend_to:

  Numeric (decimal time) or `NULL` (default). Passed to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  which pads the panel to this date so the factor is forecast past the
  data. When given, the factor and its variance are kept up to
  `extend_to` instead of being cut at `date`, and `fit$internal$t2`
  records where the observed data ends. The nowcast is cut, as without
  it, at the quarter after the last published GDP; the padding only
  guarantees that quarter is there, which without it happens only once
  the data covers the whole quarter.

## Value

Invisibly, the windowed `ind_dfm` fit object.

## Details

Every modelling argument is passed straight through to
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
and the defaults are the ones this wrapper has always used, so existing
results are unaffected: `p = 1`, 5000 retained draws after 1000 burn-in,
unthinned, with both stochastic volatility and serial correlation on.
They are arguments rather than hard-coded values so that a short chain
can check the wiring — which is what the example below does — and so
that the wrapper does not silently withhold settings the model supports.
`length_sample`'s default differs from
[`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)'s
1000 deliberately: that is what each wrapper has always run.

## Examples

``` r
# \donttest{
# Short chain on the shipped data; a real evaluation uses the defaults, which
# run for minutes to tens of minutes.
data(mfbdfm_example_data)
d <- mfbdfm_example_data
out <- tempfile(); dir.create(out)

set.seed(1)
fit <- run_wai_adj(flows = d$flows, stocks = d$stocks, target = d$target,
                   date = 2023, dataset_used = "example",
                   length_sample = 20, burn_in = 5,
                   output_dir = out)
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
#> processing output..
fit$nowcast
#>               Qtr1          Qtr2          Qtr3          Qtr4
#> 2015 -0.0005457363  0.0016735159  0.0070058593  0.0073790860
#> 2016  0.0034292383  0.0027133730  0.0023326153  0.0004949634
#> 2017  0.0026201705  0.0080288198  0.0079215760  0.0100126723
#> 2018  0.0103581705  0.0073476599 -0.0014075161  0.0052685469
#> 2019  0.0020117097  0.0065041489  0.0030230867  0.0019993062
#> 2020 -0.0107537155 -0.0657943355  0.0590157323  0.0091009700
#> 2021  0.0059674385  0.0253669005  0.0197808184  0.0101046076
#> 2022  0.0023577510  0.0068061259  0.0049971831  0.0020752830
#> 2023  0.0061923285 -0.0036205819  0.0045565768  0.0036724680
#> 2024 -0.0011814137  0.0078461706  0.0029018794  0.0051755931
#> 2025  0.0078585032  0.0012307624 -0.0044005955  0.0015062633
#> 2026 -0.0031351972                                          
list.files(out, recursive = TRUE)
#> [1] "example/fit_2023.Rda"
unlink(out, recursive = TRUE)
# }
```
