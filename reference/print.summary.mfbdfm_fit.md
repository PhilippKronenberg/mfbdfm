# Print a fit summary

Print a fit summary

## Usage

``` r
# S3 method for class 'summary.mfbdfm_fit'
print(x, ...)
```

## Arguments

- x:

  An object from
  [`summary.ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  or
  [`summary.fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md).

- ...:

  Ignored.

## Value

`x`, invisibly.

## Examples

``` r
# \donttest{
data(mfbdfm_example_data)
fit <- ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5)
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
summary(fit)          # dispatches here
#> Single-factor mixed-frequency dynamic factor model (Kronenberg 2026)
#> Call: ind_dfm(flows = mfbdfm_example_data, length_sample = 20, burn_in = 5)
#> 
#>   series (n) : 8
#>   factors (q): 1
#>   periods (t): 541
#>   target     : ch.seco.gdp.real.gdp.ssa
#> 
#> How each series relates to the factor: R-squared, and the loading
#> standardised by its aggregation weights, target = 1 (95% interval):
#>                         series r_squared loading_std std_lower std_upper
#> 1 ch.fso.rtt.ind.r.noga0801.sa    0.1123      0.2294    0.1366    0.3155
#> 2     ch.ozd.e.wa.index.re.d11    0.1252      0.2321    0.0838    0.3345
#> 3                      SWISSMI    0.0498      0.1175    0.0674    0.1655
#> 4                   traffic_PW    0.3880      0.3101    0.2520    0.3613
#> 5              electricity_out    0.0024      0.0311   -0.0032    0.0709
#> 6     ch.seco.gdp.real.gdp.ssa    0.9986      1.0000    1.0000    1.0000
#> 7                    SWPMIPROQ    0.0526      0.0669    0.0188    0.1424
#> 8                 Arbeitsmarkt    0.4402      0.3526    0.2005    0.4042
#> 
#> Measurement error variance (posterior mean, 95% interval):
#>                         series   mean     sd  lower  upper
#> 1 ch.fso.rtt.ind.r.noga0801.sa 0.8691 0.1506 0.6883 1.1682
#> 2     ch.ozd.e.wa.index.re.d11 0.8434 0.1239 0.6883 1.1258
#> 3                      SWISSMI 0.8103 0.0392 0.7324 0.8784
#> 4                   traffic_PW 0.5973 0.0644 0.5200 0.7327
#> 5              electricity_out 0.9991 0.0530 0.9086 1.0996
#> 6     ch.seco.gdp.real.gdp.ssa 0.0043 0.0074 0.0010 0.0247
#> 7                    SWPMIPROQ 0.0860 0.0146 0.0634 0.1150
#> 8                 Arbeitsmarkt 0.2056 0.0455 0.1546 0.2964
#>   (the measurement error sd is the square root of `mean`)
#> 
#> Fit to observed data:
#>   observed values: 2582
#>   residual RMSE  : 0.8848 (standardized scale)
#> 
#> R-squared of the common component, by series:
#>   series                                  freq  n_obs R-squared
#>   ch.seco.gdp.real.gdp.ssa                   4     44     0.999
#>   Arbeitsmarkt                              48    541     0.440
#>   traffic_PW                                48    532     0.388
#>   ch.ozd.e.wa.index.re.d11                  12    131     0.125
#>   ch.fso.rtt.ind.r.noga0801.sa              12    133     0.112
#>   SWPMIPROQ                                 12    134     0.053
#>   SWISSMI                                   48    538     0.050
#>   electricity_out                           48    529     0.002
#>   Note: the target's loading is fixed to 1 and its measurement error
#>   shrunk towards zero to identify the factor, so its R-squared is ~1
#>   by construction rather than as a finding.
#> 
#> Priors for ind_dfm()  [type: default]
#> 
#>   sigma_target  c0 = 541, d0 = 0.541  [structural]
#>   rho_target    r0 = 0, R0 = 1e-09  [structural]
#>   sigma_other   c0 = 3, d0 = 0.05
#>   rho_other     r0 = 0, R0 = 5
#>   lambda        b0 = 0, B0 = 1
#>   phi           a0 = 0, A0 = 0.12
#>   omega         k0 = 541, l0 = 5.41
#>   factor_var    c0 = 3, d0 = 0.01
#> 
#> Control settings for ind_dfm()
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
#>   phi_sum_max              0.9       
#>   h_max                    -2.15     
#>   keep_burn_in             FALSE     
#>   keep_paths               200       
#> 
#>   (the specification above is stored with the fit, as $priors and $control)
# }
```
