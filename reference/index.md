# Package index

## Models

The two Bayesian mixed-frequency dynamic factor models: the
target-anchored single-factor model behind the WAI (Kronenberg 2026) and
the rotation-identified multi-factor model (Eckert et al. 2025), plus
the helpers that prepare their input data.

- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  : Estimate a single-factor, target-anchored dynamic factor model
- [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  : Estimate a multi-factor mixed-frequency dynamic factor model
- [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  : Choose the number of factors with the Bai-Ng information criteria
- [`print(`*`<select_factors>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors_methods.md)
  [`plot(`*`<select_factors>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors_methods.md)
  [`screeplot(`*`<select_factors>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors_methods.md)
  : Methods for factor-count selection
- [`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md)
  : Extract the nowcasts from a model fit
- [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  : Specify the prior distributions for a dynamic factor model
- [`print(`*`<dfm_priors>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/print.dfm_priors.md)
  : Print a prior specification
- [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  : Numerical and algorithmic settings for the samplers
- [`print(`*`<dfm_control>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/print.dfm_control.md)
  : Print a dfm_control object
- [`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  [`dfm_workers()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  : Estimate the peak memory of a model fit, and size a parallel run
  from it
- [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  : Assemble and check the input data for a dynamic factor model
- [`print(`*`<mfbdfm_data>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/print.mfbdfm_data.md)
  : Print an mfbdfm_data object
- [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)
  : Build an inventory of the model input series
- [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  : Standardize and align mixed-frequency series into one matrix
- [`mfbdfm_example_inputs()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_example_inputs.md)
  : Synthetic input bundle for the analytics table builders

## Methods on fitted models

The generics both fit classes support: print, summary, plot, coef,
fitted, residuals, as.data.frame and logLik (and hence AIC/BIC), plus
the decomposition of the factor and nowcast into per-series
contributions, and the news decomposition of a nowcast revision between
two data vintages.

- [`coef(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`fitted(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`residuals(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`logLik(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`as.data.frame(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`plot(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`autoplot(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`summary(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`print(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  [`screeplot(`*`<ind_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  : Methods for single-factor model fits
- [`print(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`coef(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`fitted(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`residuals(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`logLik(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`as.data.frame(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`plot(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`autoplot(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`summary(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  [`screeplot(`*`<fcast_dfm>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm_methods.md)
  : Methods for multi-factor model fits
- [`print(`*`<summary.mfbdfm_fit>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/print.summary.mfbdfm_fit.md)
  : Print a fit summary
- [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  [`print(`*`<mfbdfm_contributions>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  [`as.data.frame(`*`<mfbdfm_contributions>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  [`plot(`*`<mfbdfm_contributions>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  : Contribution of each input series to the factor and to the nowcast
- [`mfbdfm_news()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  [`print(`*`<mfbdfm_news>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  [`as.data.frame(`*`<mfbdfm_news>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  [`plot(`*`<mfbdfm_news>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  : News decomposition of a nowcast revision between two data vintages
- [`mfbdfm_plot_weighted()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_plot_weighted.md)
  : Plot every series multiplied by its factor loading

## Posterior draws & convergence diagnostics

The retained MCMC draws a fit carries, the single-chain convergence
statistics computed from them, and the trace and posterior-density plots
that go with both.

- [`print(`*`<mfbdfm_draws>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)
  [`as.data.frame(`*`<mfbdfm_draws>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)
  [`as.mcmc(`*`<mfbdfm_draws>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)
  [`plot(`*`<mfbdfm_draws>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)
  : Retained posterior draws of a fitted model
- [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  [`print(`*`<mfbdfm_diagnostics>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  [`plot(`*`<mfbdfm_diagnostics>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  : MCMC convergence diagnostics for a fitted model
- [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  [`print(`*`<mfbdfm_exact>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  : Exact estimate of the factor and the nowcast over stored parameter
  draws
- [`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)
  [`print(`*`<mfbdfm_quality>`*`)`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)
  : Quality checks on a fit's published quantities
- [`mfbdfm_quality_chains()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality_chains.md)
  : Quality checks across several chains of one model

## Tables from a fitted model

Table-ready summaries of a fit – loadings, parameters and the nowcast,
each with posterior uncertainty – as tidy data frames or rendered to
LaTeX, HTML or Markdown.

- [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md)
  : Factor loadings as a table, with posterior uncertainty
- [`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md)
  : Estimated parameters as a table, with posterior uncertainty
- [`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md)
  : The target series' nowcast as a table, with posterior uncertainty
- [`mfbdfm_kable()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_kable.md)
  : Render a table in one of the supported output formats

## Backcasting & real-time vintages

Fitting the AR benchmark and the WAI at a given evaluation date, and
handling real-time GDP vintages.

- [`run_ar()`](https://philippkronenberg.github.io/mfbdfm/reference/run_ar.md)
  : Fit an AR(1) benchmark model and nowcast the target
- [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  : Fit the WAI dynamic factor model at a given evaluation date
- [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)
  : Fit the multi-factor model at a given evaluation date
- [`retrieve_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/retrieve_nowcast.md)
  : Extract the nowcast from a fit object
- [`retrieve_nowcast_var()`](https://philippkronenberg.github.io/mfbdfm/reference/retrieve_nowcast_var.md)
  : Extract the nowcast variance from a fit object
- [`extract_wai_data()`](https://philippkronenberg.github.io/mfbdfm/reference/extract_wai_data.md)
  : Extract WAI growth, level and year-over-year tables from a saved fit
- [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  : Read the real-time GDP vintage database
- [`select_most_recent_GDP_vintage()`](https://philippkronenberg.github.io/mfbdfm/reference/select_most_recent_GDP_vintage.md)
  : Select the newest GDP vintage available at a given date
- [`cut_data()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data.md)
  : Cut a dataset to what was observable at a given date
- [`cut_data_real_time()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data_real_time.md)
  : Cut a dataset in real time, using GDP vintages for the target

## Frequency & date utilities

Converting between weekly/monthly/daily frequencies and decimal dates.

- [`week2mon()`](https://philippkronenberg.github.io/mfbdfm/reference/week2mon.md)
  : Aggregate weekly series in a dataset to monthly frequency
- [`drop_weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_weekly.md)
  : Drop all weekly series from a dataset
- [`drop_financial()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_financial.md)
  : Drop the financial market series from a dataset
- [`drop_retail()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_retail.md)
  : Drop the non-total retail trade series from a dataset
- [`dec2week()`](https://philippkronenberg.github.io/mfbdfm/reference/dec2week.md)
  : Convert decimal weekly dates to calendar dates
- [`decimal_date_local()`](https://philippkronenberg.github.io/mfbdfm/reference/decimal_date_local.md)
  : Convert dates to decimal years (day-of-year convention)
- [`is_crisis_period()`](https://philippkronenberg.github.io/mfbdfm/reference/is_crisis_period.md)
  : Flag crisis periods
- [`daily2weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/daily2weekly.md)
  : Aggregate a higher-frequency series to the 48-week grid
- [`aggregate_predictor_to_quarterly()`](https://philippkronenberg.github.io/mfbdfm/reference/aggregate_predictor_to_quarterly.md)
  : Aggregate a predictor data frame to quarterly frequency

## Analytics configuration & output

Sample configuration for the analytics scripts.

- [`wai_sample_config()`](https://philippkronenberg.github.io/mfbdfm/reference/wai_sample_config.md)
  : Build the sample configuration for an analytics run

## Evaluation tables & plots

In-sample and out-of-sample forecast evaluation tables and plots.

- [`plot_comparison()`](https://philippkronenberg.github.io/mfbdfm/reference/plot_comparison.md)
  : Plot the WAI against a comparison indicator and GDP
- [`get_combined_cor_table()`](https://philippkronenberg.github.io/mfbdfm/reference/get_combined_cor_table.md)
  : Cross correlations of the WAI and benchmarks with GDP
- [`render_correlation_heatmap()`](https://philippkronenberg.github.io/mfbdfm/reference/render_correlation_heatmap.md)
  : Render the lag-correlation heatmap grid and save it
- [`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md)
  : Modified Diebold-Mariano test
- [`get_insample_fit_table()`](https://philippkronenberg.github.io/mfbdfm/reference/get_insample_fit_table.md)
  : In-sample fit metrics of the WAI and benchmarks against GDP
- [`create_error_summary_tables()`](https://philippkronenberg.github.io/mfbdfm/reference/create_error_summary_tables.md)
  : Error summary tables with crisis/non-crisis split
- [`get_insample_error_details()`](https://philippkronenberg.github.io/mfbdfm/reference/get_insample_error_details.md)
  : Per-observation in-sample errors of each series against GDP
- [`create_rel_error_tables()`](https://philippkronenberg.github.io/mfbdfm/reference/create_rel_error_tables.md)
  : Relative out-of-sample error tables across vintages

## Data

- [`mfbdfm_example_data`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_example_data.md)
  : Small self-contained example dataset, GDP target included
- [`data_ch_dataset`](https://philippkronenberg.github.io/mfbdfm/reference/data_ch_dataset.md)
  : Harmonized Swiss indicator dataset for the WAI model
- [`data_ch_dataset_test`](https://philippkronenberg.github.io/mfbdfm/reference/data_ch_dataset_test.md)
  : Harmonized Swiss indicator dataset (test variant)
