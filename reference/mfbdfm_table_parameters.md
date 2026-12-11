# Estimated parameters as a table, with posterior uncertainty

Every parameter block of a fitted model in one tidy data frame: the
factor autoregressive coefficients `phi`, the measurement-error
variances `sigma` and autocorrelations `rho`, and the volatility
parameter - `omega` where a stochastic volatility path was estimated,
the constant `factor_var` where it was not.

## Usage

``` r
mfbdfm_table_parameters(
  fit,
  format = c("data.frame", "latex", "html", "markdown"),
  digits = 4,
  caption = NULL
)
```

## Arguments

- fit:

  A fit from
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  or
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).

- format:

  Character, `"data.frame"` (the default), `"latex"`, `"html"` or
  `"markdown"`. The data frame is the primary output; the other three
  render it through
  [`mfbdfm_kable()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_kable.md).

- digits:

  Integer, significant digits for the rendered formats. The data frame
  is returned unrounded.

- caption:

  Character or `NULL`, a caption for the rendered formats.

## Value

A data frame with columns `block`, `parameter`, `series` (`NA` for
blocks that are not per-series), `mean`, `sd`, `lower`, `upper`, `fixed`
and `structural`; or a `"knitr_kable"` object when `format` is not
`"data.frame"`.

## What is not an estimate

Two columns mark values that should not be read as estimates:

- `fixed`:

  The value was imposed, not drawn. The only case is a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit with `stochastic_volatility = FALSE`, whose factor innovation
  variance is fixed at exactly one because it carries the identification
  there.

- `structural`:

  The value was drawn, but under a prior that *is* the model's
  identification rather than a tuning knob - so it is informative by
  design and tells you about the restriction as much as about the data.
  For
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  these are the target series' own `sigma` and `rho`, shrunk toward zero
  to anchor the factor to the target; see
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md),
  which lists the same two as structural.

## Blocks that are absent, and why

- `omega` for a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit:

  `omega` is drawn in that model but is not packed into the retained
  draw vector, so no posterior summary of it exists. It is omitted
  rather than reported from a value that was never retained.

- `omega` with `stochastic_volatility = FALSE`:

  There is no volatility path for `omega` to be the innovation variance
  of, and the sampler never draws it - it keeps its start value.
  Reporting that number would be a silent wrong answer, so `factor_var`
  is reported instead.

- The volatility path itself:

  `h` is a latent state, one value per period, not a parameter. It is in
  `fit$pars$h`, with its posterior spread in `fit$pars_dist$h`. Note
  that the `factor_var` row is the posterior mean of the *variance*,
  `mean(exp(2h))` over draws – not `exp(2h)` evaluated at the posterior
  mean of `h`, which is strictly smaller since `exp` is convex.

- The loadings:

  In
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md),
  which also handles the original-scale conversion they need.

## See also

[`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md),
[`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md),
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
for which priors are structural

Other model tables:
[`mfbdfm_kable()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_kable.md),
[`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md),
[`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md)

## Examples

``` r
# \donttest{
data(data_ch_dataset_test)
target <- "ch.seco.gdp.real.gdp.ssa"
fit <- ind_dfm(flows = lapply(data_ch_dataset_test$flows[c(target, "SWISSMI")],
                              stats::window, start = 2021),
               stocks = lapply(data_ch_dataset_test$stocks[1:2],
                               stats::window, start = 2021),
               target = target, length_sample = 20, burn_in = 5)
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
mfbdfm_table_parameters(fit)
#>    block                       parameter                   series         mean
#> 1    phi                          phi[1]                     <NA> 8.144085e-01
#> 2  sigma sigma[ch.seco.gdp.real.gdp.ssa] ch.seco.gdp.real.gdp.ssa 3.126742e-03
#> 3  sigma                  sigma[SWISSMI]                  SWISSMI 8.150549e-01
#> 4  sigma                sigma[SWCONPRCE]                SWCONPRCE 3.757244e-01
#> 5  sigma                sigma[SWPROPRCE]                SWPROPRCE 3.579107e-01
#> 6    rho   rho[ch.seco.gdp.real.gdp.ssa] ch.seco.gdp.real.gdp.ssa 4.531348e-07
#> 7    rho                    rho[SWISSMI]                  SWISSMI 4.358552e-01
#> 8    rho                  rho[SWCONPRCE]                SWCONPRCE 9.094001e-02
#> 9    rho                  rho[SWPROPRCE]                SWPROPRCE 3.924484e-03
#> 10 omega                           omega                     <NA> 9.700094e-03
#>              sd         lower        upper fixed structural
#> 1  0.0526065279  7.356803e-01 8.865785e-01 FALSE      FALSE
#> 2  0.0049503930  9.559159e-04 1.655912e-02 FALSE       TRUE
#> 3  0.0650074567  7.277239e-01 9.445846e-01 FALSE      FALSE
#> 4  0.1042067459  2.234931e-01 5.626404e-01 FALSE      FALSE
#> 5  0.0680084426  2.555221e-01 4.876427e-01 FALSE      FALSE
#> 6  0.0000349922 -6.001363e-05 5.870574e-05 FALSE       TRUE
#> 7  0.0691056663  3.314488e-01 5.730638e-01 FALSE      FALSE
#> 8  0.8059538297 -8.911793e-01 8.938595e-01 FALSE      FALSE
#> 9  0.7881973053 -8.309325e-01 8.299013e-01 FALSE      FALSE
#> 10 0.0008180877  8.404561e-03 1.107827e-02 FALSE      FALSE
# }
```
