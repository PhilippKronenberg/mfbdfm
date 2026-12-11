# Factor loadings as a table, with posterior uncertainty

The posterior mean, standard deviation and 95% interval of every factor
loading, as a tidy data frame - one row per series for an
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
fit, one row per series and factor for a
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
fit.

## Usage

``` r
mfbdfm_table_loadings(
  fit,
  scale = c("standardized", "original"),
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

- scale:

  Character, `"standardized"` (the default, the model's own loadings) or
  `"original"` (rescaled into each series' own units). See Details.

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

A data frame with columns `series`, `type` (flow or stock), `freq`,
`factor`, `mean`, `sd`, `lower`, `upper`, `fixed`, `weight_sum`,
`loading_std`, `std_lower`, `std_upper` and `r_squared`; or a
`"knitr_kable"` object when `format` is not `"data.frame"`. `sd`,
`lower` and `upper` are `NA` for a fit made before `$pars_dist` existed.

**Compare series with `loading_std` and `r_squared`, not `mean`.** A raw
loading multiplies a weighted sum of factor values, and the weights sum
to 12 for a quarterly flow, 4 for a monthly flow and 1 for a weekly
series or a stock, so raw loadings of different frequencies are not
comparable. `loading_std = mean * weight_sum / weight_sum[target]` puts
them on one scale, on which the target is 1 in
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
`r_squared` is the share of the series' variance the common component
explains.

## Scale

The model works on standardized data:
[`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
replaces each series `x` by `(x - mean(x))/sd(x)`, so the loadings it
estimates are loadings on the standardized series. That is the
**default** here, `scale = "standardized"` - the model's own numbers,
unaltered, and the same values
[`coef()`](https://rdrr.io/r/stats/coef.html) returns.

`scale = "original"` multiplies each row by that series' standard
deviation from the inventory. Writing the measurement equation for
series `i` as `(x_i - m_i)/s_i = lambda_i f + e_i` and multiplying
through by `s_i` gives `x_i = m_i + (s_i lambda_i) f + s_i e_i`, so
`s_i lambda_i` is the loading in the series' own units: the change in
`x_i` per unit of the factor. The series mean does not enter, being an
intercept rather than a slope.

## The fixed loading

An
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
fit pins the loading on `target` at exactly one - that restriction is
the model's identification, which is what makes the factor interpretable
as the target's growth rate (see
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
and
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)).
The `fixed` column flags that row, so a value of one is not read as an
estimate that happened to land there. Its posterior `sd` is zero for the
same reason. On the original scale the fixed row reads `sd(target)`, the
target's own standard deviation, which is the correct unit conversion of
a loading of one.

A
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
fit has no fixed loading: its loadings are unrestricted during sampling
and identified afterwards by rotation. Note that the rotation does not
reach uniqueness (see the Maturity section of
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)),
so individual loadings there should not be read as unique across runs
even though this table reports a posterior interval for them.

## See also

[`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md),
[`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md),
[ind_dfm_methods](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)

Other model tables:
[`mfbdfm_kable()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_kable.md),
[`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md),
[`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md)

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
mfbdfm_table_loadings(fit)
#>                     series  type freq  factor      mean        sd      lower
#> 1 ch.seco.gdp.real.gdp.ssa  flow    4 factor1 1.0000000 0.0000000  1.0000000
#> 2                  SWISSMI  flow   48 factor1 0.2440928 0.6891194 -0.7218152
#> 3                SWCONPRCE stock   12 factor1 0.5658709 0.9839535 -1.1915509
#> 4                SWPROPRCE stock   12 factor1 0.8579283 0.8079918 -0.3692450
#>      upper fixed weight_sum loading_std   std_lower std_upper   r_squared
#> 1 1.000000  TRUE         12  1.00000000  1.00000000 1.0000000 0.999882507
#> 2 1.353496 FALSE          1  0.02034107 -0.06015126 0.1127913 0.002385505
#> 3 2.021549 FALSE          1  0.04715591 -0.09929591 0.1684624 0.012255002
#> 4 2.600497 FALSE          1  0.07149402 -0.03077042 0.2167081 0.050494884
mfbdfm_table_loadings(fit, scale = "original")
#>                     series  type freq  factor         mean          sd
#> 1 ch.seco.gdp.real.gdp.ssa  flow    4 factor1 0.0069821027 0.000000000
#> 2                  SWISSMI  flow   48 factor1 0.0034736660 0.009806805
#> 3                SWCONPRCE stock   12 factor1 0.0008580895 0.001492072
#> 4                SWPROPRCE stock   12 factor1 0.0023177921 0.002182883
#>          lower       upper fixed weight_sum loading_std   std_lower std_upper
#> 1  0.006982103 0.006982103  TRUE         12  1.00000000  1.00000000 1.0000000
#> 2 -0.010272095 0.019261494 FALSE          1  0.02034107 -0.06015126 0.1127913
#> 3 -0.001806874 0.003065488 FALSE          1  0.04715591 -0.09929591 0.1684624
#> 4 -0.000997558 0.007025542 FALSE          1  0.07149402 -0.03077042 0.2167081
#>     r_squared
#> 1 0.999882507
#> 2 0.002385505
#> 3 0.012255002
#> 4 0.050494884
mfbdfm_table_loadings(fit, format = "markdown")
#> 
#> 
#> |series                   |type  | freq|factor  |   mean|     sd|   lower|  upper|fixed | weight_sum| loading_std| std_lower| std_upper| r_squared|
#> |:------------------------|:-----|----:|:-------|------:|------:|-------:|------:|:-----|----------:|-----------:|---------:|---------:|---------:|
#> |ch.seco.gdp.real.gdp.ssa |flow  |    4|factor1 | 1.0000| 0.0000|  1.0000| 1.0000|TRUE  |         12|      1.0000|    1.0000|    1.0000|    0.9999|
#> |SWISSMI                  |flow  |   48|factor1 | 0.2441| 0.6891| -0.7218| 1.3535|FALSE |          1|      0.0203|   -0.0602|    0.1128|    0.0024|
#> |SWCONPRCE                |stock |   12|factor1 | 0.5659| 0.9840| -1.1916| 2.0215|FALSE |          1|      0.0472|   -0.0993|    0.1685|    0.0123|
#> |SWPROPRCE                |stock |   12|factor1 | 0.8579| 0.8080| -0.3692| 2.6005|FALSE |          1|      0.0715|   -0.0308|    0.2167|    0.0505|
# }
```
