# Methods for multi-factor model fits

The generics supported by a
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
fit. These mirror the single-factor methods exactly – see
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
for what each one does and for why there is no
[`predict()`](https://rdrr.io/r/stats/predict.html) method.

## Usage

``` r
# S3 method for class 'fcast_dfm'
print(x, n_show = 8, ...)

# S3 method for class 'fcast_dfm'
coef(object, ...)

# S3 method for class 'fcast_dfm'
fitted(object, scale = c("standardized", "original"), ...)

# S3 method for class 'fcast_dfm'
residuals(object, scale = c("standardized", "original"), ...)

# S3 method for class 'fcast_dfm'
logLik(object, ...)

# S3 method for class 'fcast_dfm'
as.data.frame(x, row.names = NULL, optional = FALSE, ...)

# S3 method for class 'fcast_dfm'
plot(
  x,
  type = c("factor", "nowcast", "loadings", "residuals", "volatility", "fit"),
  series = NULL,
  level = 0.95,
  ...
)

# S3 method for class 'fcast_dfm'
autoplot(object, ...)

# S3 method for class 'fcast_dfm'
summary(object, ...)

# S3 method for class 'fcast_dfm'
screeplot(x, npcs = NULL, type = c("barplot", "lines"), main = NULL, ...)
```

## Arguments

- n_show:

  Integer, how many of the most recent periods
  [`print()`](https://rdrr.io/r/base/print.html) shows.

- ...:

  Ignored, present for compatibility with the generics. For
  `autoplot()`, passed on to
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html).

- object, x:

  A fit from
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).

- scale:

  Character, the scale
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) and
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) report on:
  `"standardized"` (the default) or `"original"`. As for
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md);
  see
  [ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md).

- row.names, optional:

  Ignored, present for compatibility with the
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html)
  generic.

- type:

  Character. For
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html), which view
  to draw (see "Plot views" in
  [ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md));
  for [`screeplot()`](https://rdrr.io/r/stats/screeplot.html),
  `"barplot"` or `"lines"`, as for
  [`stats::screeplot()`](https://rdrr.io/r/stats/screeplot.html).

- series:

  Character vector of series names, or a numeric vector of column
  positions, restricting the `"residuals"` and `"fit"` views. `NULL`
  (the default) draws every series.

- level:

  Numeric in `(0, 1)`, the coverage of the credible band drawn by the
  `"factor"` and `"nowcast"` views. Defaults to `0.95`.

- npcs:

  Integer, how many factors
  [`screeplot()`](https://rdrr.io/r/stats/screeplot.html) shows, or
  `NULL` for all of them.

- main:

  [`screeplot()`](https://rdrr.io/r/stats/screeplot.html) title, or
  `NULL` for the default.

## Value

As
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md),
except that [`coef()`](https://rdrr.io/r/stats/coef.html) returns a
matrix and [`screeplot()`](https://rdrr.io/r/stats/screeplot.html)
invisibly returns the sorted variance shares.

## Details

[`coef()`](https://rdrr.io/r/stats/coef.html) returns an `n x q` loading
matrix here rather than a vector, and
[`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) returns
one mean/lower/upper triple per factor.

[`screeplot()`](https://rdrr.io/r/stats/screeplot.html) shows the share
of the standardized panel's variance explained by each factor, computed
from the posterior mean loadings and factors: the factor's own variance
times the sum of squared loadings on it, over the total variance of the
observed entries of the prepared data. **The rotated factors are not
ordered by variance the way principal components are** – the post-hoc
rotation has no such convention – so the bars are sorted for the plot
and labelled `f1`, `f2`, ... by their position in the fit, not by their
position in the plot. It is a description of a fitted model, not a
selection criterion; for choosing `q` before fitting, use
[`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md).

As for
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
fits, the stored nowcasts are reached with
[`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md).

[`logLik()`](https://rdrr.io/r/stats/logLik.html) uses the same
definition as it does for
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
– see "What [`logLik()`](https://rdrr.io/r/stats/logLik.html) means
here" in
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md),
including why [`AIC()`](https://rdrr.io/r/stats/AIC.html) and
[`BIC()`](https://rdrr.io/r/stats/AIC.html) are only approximate. The
`df` count differs: the loadings are unrestricted in sampling and
identified post hoc by rotation, so `n*q - q*(q-1)/2` of them are
counted as free, and the volatility contributes a parameter only when
`stochastic_volatility = TRUE` (with it off the factor innovation
variance is *fixed* at one and carries the identification, where
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
still estimates a constant).

[`plot()`](https://rdrr.io/r/graphics/plot.default.html) offers the same
views as
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
– `"factor"`, `"nowcast"`, `"loadings"`, `"residuals"`, `"volatility"`
and `"fit"` – and returns a `ggplot`. The `"factor"` view gets one panel
per factor here, and `"loadings"` one facet per factor, with the series
ordered by their loading on the first factor so that a series sits in
the same row of every panel.

## See also

[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md),
[`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md)
for the nowcasts

## Examples

``` r
# \donttest{
data(mfbdfm_example_data)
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
#> Rotation iteration 1: convergence 1.36e-08
#> Rotation iteration 2: convergence 2.01e-11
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
#>     2026.000         NA     0.0057    -0.0118     0.0232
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
coef(fit)          # a q-column matrix here, a vector for ind_dfm()
#>                                  factor1     factor2
#> ch.fso.rtt.ind.r.noga0801.sa  0.04463192 -0.14117064
#> ch.ozd.e.wa.index.re.d11     -0.01033634 -0.11165494
#> SWISSMI                      -0.13757940 -0.13048071
#> traffic_PW                   -0.03285064 -0.64146998
#> electricity_out               0.04763507 -0.04430997
#> ch.seco.gdp.real.gdp.ssa     -0.02393498 -0.19138596
#> SWPMIPROQ                    -0.61158370 -0.06234221
#> Arbeitsmarkt                 -0.05182567 -0.22379261
screeplot(fit)     # share of panel variance per rotated factor

head(as.data.frame(fit))
#>       time     factor1 factor1_lower factor1_upper     factor2 factor2_lower
#> 1 2014.542 -0.16421868     -1.694782      1.366345 -0.40225144     -2.633969
#> 2 2014.562  0.14153879     -1.635528      1.918606 -0.14838707     -1.921870
#> 3 2014.583  0.11503687     -2.124296      2.354370  0.04930162     -1.747205
#> 4 2014.604 -0.17261303     -3.185815      2.840589 -0.36708410     -2.528592
#> 5 2014.625  0.08491221     -2.332038      2.501862 -0.13437969     -2.824233
#> 6 2014.646  0.62711578     -1.530907      2.785139 -0.26300973     -2.924861
#>   factor2_upper
#> 1      1.829467
#> 2      1.625096
#> 3      1.845808
#> 4      1.794424
#> 5      2.555473
#> 6      2.398842
logLik(fit)
#> 'log Lik.' -3210.769 (df=36)
BIC(fit)           # approximate here - see ?ind_dfm_methods
#> [1] 6704.366
mfbdfm_nowcast(fit, last = TRUE)
#>   time     nowcast          sd       lower      upper
#> 1 2026 0.005699874 0.008936855 -0.01181604 0.02321579

plot(fit)                       # one panel per factor

plot(fit, type = "loadings")    # one facet per factor

plot(fit, type = "fit", series = 1:2)

# }
```
