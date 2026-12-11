# Plot every series multiplied by its factor loading

Small multiples of `lambda_i * x_it`: each standardised series times its
loading on a factor, one panel per series, ordered by the size of the
loading. Because every series is standardised before fitting, the panels
share one scale, so the figure shows which series move with the factor
and how strongly: a series with a large loading and large swings is one
the factor follows closely, a series with a loading near zero draws a
flat line. The factor itself is drawn in grey behind each panel for
reference.

## Usage

``` r
mfbdfm_plot_weighted(
  fit,
  factor = 1,
  labels = NULL,
  from = NULL,
  to = NULL,
  clip = c(0.005, 0.995),
  ncol = 4,
  show_factor = TRUE,
  file = NULL,
  width = 11
)
```

## Arguments

- fit:

  A fit from
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  or
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).

- factor:

  Which factor's loadings to use. Only `1` for
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).

- labels:

  Optional named character vector of display names, named by series key;
  series without one keep their key.

- from, to:

  Optional start and end of the plotted period, in decimal years.

- clip:

  Two quantiles, of all plotted values, that set the shared y range;
  `NULL` shows the full range.

- ncol:

  Number of panel columns.

- show_factor:

  Draw the (standardised) factor in grey behind each panel.

- file:

  Optional path of a PDF to save the figure to. Its height grows with
  the number of panels.

- width:

  Width of the PDF in inches; the height follows from the number of
  panel rows.

## Value

The ggplot object, invisibly when `file` is given.

## Details

Only observed values are drawn (a monthly series is a point per month,
at the week its month ends), and the panels share one y range, cut at
the `clip` quantiles of all plotted values so that a few extreme weeks
(the COVID-19 swings) do not flatten every other period.

The figure is meant for inspecting a fit, not for publication on the WAI
website.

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
p <- mfbdfm_plot_weighted(fit)
mfbdfm_plot_weighted(fit, file = tempfile(fileext = ".pdf"))
# }
```
