# Fit the multi-factor model at a given evaluation date

Runs
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
at one evaluation date and windows the factor and nowcast output to it.
The multi-factor counterpart of
[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md),
with the same arguments, the same file layout and the same
no-side-effects-by-default rule, so the two can be driven by the same
backcasting loop.

## Usage

``` r
run_fcast(
  flows,
  stocks,
  target,
  date,
  dataset_used,
  q = 2,
  p = 1,
  length_sample = 1000,
  burn_in = 1000,
  thinning = 1,
  stochastic_volatility = TRUE,
  serial_correlation = TRUE,
  extend = 0.5,
  ncores = NULL,
  control = NULL,
  output_dir = NULL,
  on_error = c("stop", "warn")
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

- q:

  Integer, number of factors, passed to
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).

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

- extend:

  Numeric, years by which to extend the dataset past its end before
  estimating, passed to
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).
  **Required for this function to nowcast at all**, and the reason it
  defaults to a non-`NULL` value here. At a real-time evaluation date
  the target's last observation is one or two quarters old, so the
  quarter actually being nowcast lies beyond the data; without
  extending,
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  produces values only over the observed span and every result is an
  in-sample fit rather than a forecast. The default of half a year
  covers the current quarter and the next.

- ncores:

  Integer or `NULL`, passed to
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  to parallelise the rotation step.

- control:

  Optional settings from
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md),
  passed to
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).
  Use `dfm_control("fcast_dfm", strict = TRUE)` to run the rotation as
  specified in the online appendix, or
  `dfm_control("fcast_dfm", verbose = FALSE)` to silence the progress
  messages and the progress bar in a sweep.

- output_dir:

  Directory to save the fit to, or `NULL` (default) to skip saving. When
  given, the fit is saved as
  `file.path(output_dir, dataset_used, "fit_<date>.Rda")`.

- on_error:

  Character, what to do when
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fails: `"stop"` (the default, the error propagates) or `"warn"`, which
  converts it into a warning naming the vintage and returns `NULL` for
  that vintage. Matched with
  [`match.arg()`](https://rdrr.io/r/base/match.arg.html). `"warn"` is
  for the expanding-window loops in `analysis/`, where one vintage that
  fails to converge should not discard the dozens already estimated; the
  caller is then responsible for skipping the `NULL`. The warning has
  condition class `"mfbdfm_warning_fit_failed"` – see
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  on muffling.

## Value

Invisibly, the windowed `fcast_dfm` fit object, or `NULL` if the fit
failed and `on_error = "warn"`.

## Details

Note what `target` does and does not do here.
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
estimates every series jointly and `target` only selects which nowcast
is surfaced at the top level – unlike
[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md),
where the target is what identifies the factor. Results for every series
remain in `ncst` and `data_hf` on the returned object.

`q` is the setting that has no counterpart in
[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md):
the single-factor model has exactly one factor by construction, so a
multi-factor sweep varies `q` where the WAI sweep varies the dataset.

## See also

[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
for the single-factor equivalent,
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
for the model itself.

Other model fitting functions:
[`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md),
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
[`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)

## Examples

``` r
# \donttest{
# Short chain on the shipped data; a real evaluation uses the defaults.
data(mfbdfm_example_data)
d <- mfbdfm_example_data
set.seed(1)
fit <- run_fcast(flows = d$flows, stocks = d$stocks, target = d$target,
                 date = 2023, dataset_used = "example",
                 q = 2, length_sample = 20, burn_in = 5)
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
#> Rotation iteration 1: convergence 7.25e-06
#> Rotation iteration 2: convergence 6.12e-06
#> Rotation iteration 3: convergence 2.01e-06
#> Rotation iteration 4: convergence 1.6e-07
#> Rotation iteration 5: convergence 5.01e-08
#> Warning: Rotation did not converge after 5 iterations (last change 5.01e-08, criterion "mean", tolerance 1e-09). Factor draws may not be rotated onto a common reference; consider raising `rotation_max_iter` in dfm_control().
#> running identification..
#> processing output..
fit$nowcast
#>               Qtr1          Qtr2          Qtr3          Qtr4
#> 2015 -0.0005456313  0.0016734674  0.0070060756  0.0073791192
#> 2016  0.0034290218  0.0027131432  0.0023327352  0.0004948927
#> 2017  0.0026201670  0.0080289925  0.0079216065  0.0100128091
#> 2018  0.0103583740  0.0073478383 -0.0014077086  0.0052683632
#> 2019  0.0020117998  0.0065038818  0.0030230469  0.0019995005
#> 2020 -0.0107538559 -0.0657943436  0.0590156502  0.0091010799
#> 2021  0.0059676704  0.0253669600  0.0197808030  0.0101044175
#> 2022  0.0023577427  0.0068061714  0.0049972926  0.0020752643
#> 2023  0.0061920517 -0.0036205486  0.0045566814  0.0036726690
#> 2024 -0.0011813277  0.0078459480  0.0029016447  0.0051754985
#> 2025  0.0078584960  0.0012306915 -0.0044007985  0.0015062859
#> 2026  0.0012609154                                          
# }
```
