# Changelog

## mfbdfm 0.2.0.9000

### Breaking changes

- **[`daily2weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/daily2weekly.md)
  uses the paper’s weeks: days 1-7, 8-14, 15-21 and 22 to the end of the
  month**
  ([\#192](https://github.com/PhilippKronenberg/mfbdfm/issues/192)).
  Kronenberg (2026) describes the aggregation that way, but the code,
  from the paper’s own first version on, indexed days by
  `year + (month - 1)/12 + day/365`, which put the boundaries at days
  7.6, 15.2 and 22.8: weeks 1-7, 8-15, 16-22 and 23-30, with the 31st
  averaged into the next month’s first week. Every series aggregated
  from daily or weekly data changes slightly, and so do the names
  [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  gives vintages released on the 15th, the 22nd or the 31st. A slot’s
  decimal time is unchanged, so
  [`dec2week()`](https://philippkronenberg.github.io/mfbdfm/reference/dec2week.md)
  and the shipped datasets are not affected. `plyr` is no longer a
  dependency; `round_any()` was its only use.

- **[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  draws the factors with the low-frequency series’ latent weeks
  integrated out**
  ([\#188](https://github.com/PhilippKronenberg/mfbdfm/issues/188)), as
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  does since
  [\#169](https://github.com/PhilippKronenberg/mfbdfm/issues/169) and
  [\#170](https://github.com/PhilippKronenberg/mfbdfm/issues/170). The
  model does not change, but the sampler barely mixed: the factors were
  drawn from the imputed weeks of every monthly and quarterly series,
  the target included, while those were imputed from the factors, so
  each pinned the other. On the WAI panel (q = 4, 1,000 draws) the
  latest nowcast had an effective sample size of 3 and a Monte Carlo
  error of 1.3 annualised points. Now those series enter the factor draw
  through their own observations, their weeks are drawn given the
  factors, and their `rho`, `sigma` and q loadings are drawn from the
  observations with the weeks integrated out
  (`draw_low_frequency_fcast()`). Results of
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  change. On the same panel, three chains of 1,000 draws now give the
  latest nowcast an effective sample size of 70 to 86 per chain, against
  3 to 16 before. A Geweke joint-distribution test of the multi-factor
  sampler, `dev/geweke_fcast.R`, passes (max \|z\| 1.94 over 25
  moments); with the paper’s loading regressor swapped back in, it fails
  at \|z\| = 429.

- **The grid draw of a low-frequency series’ `rho` no longer depends on
  the order of near-equal probabilities**
  ([\#188](https://github.com/PhilippKronenberg/mfbdfm/issues/188)). It
  used `sample.int(prob = )`, which sorts the cell masses first, so two
  cells of almost equal mass (`+rho` and `-rho`, when the data see `rho`
  only through an even power) could swap places under rounding noise and
  the same uniform number picked a different cell. The draw is now the
  inverse CDF in the grid’s own order: the same distribution and one
  uniform number as before, but continuous in the masses. Found by the
  double-precision input-noise test of
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  where one `rho` jumped by 0.09 between sweeps 40 and 45. Results of
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  change by Monte Carlo noise wherever `serial_correlation = TRUE`.

- **`dfm_control("ind_dfm")` no longer has `sigma_max`**
  ([\#176](https://github.com/PhilippKronenberg/mfbdfm/issues/176)). The
  measurement-error variance draws were clipped at 5, so wherever the
  cap bound the chain did not target the stated posterior: the Geweke
  test gave `sigma_wk` z = -5.5 with the cap and -1.6 without it.
  Passing `sigma_max` is now an error, and a stored control object that
  carries it is accepted with a warning. The baseline fits never reached
  the cap, so their results are unchanged.

- **Results of
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  change: the loading draw used a wrong regressor**
  ([\#166](https://github.com/PhilippKronenberg/mfbdfm/issues/166)).
  `get_zmat()` and `get_zmat_fcast()` had two distributed-lag indices
  swapped, so `lambda` was drawn from a regressor that did not match the
  measurement equation. For a weekly series that regressor was
  `f[t] + f[t-1]` instead of `f[t] - rho * f[t-1]`. The published code
  of Kronenberg (2026) and Eckert et al. (2025) has the same error, so
  fits no longer reproduce those papers’ results.
  `dev/paper_replication/` in the repository restores the old behaviour
  for replication.

- **Results change again: the order of the Gibbs draws is corrected**
  ([\#168](https://github.com/PhilippKronenberg/mfbdfm/issues/168)). The
  mixture indicators of the volatility step are drawn directly before
  `h` (Del Negro & Primiceri 2015), `sigma` conditions on the `lambda`
  just drawn and includes the first period, and under `extend_to` the
  rows past the data are redrawn after the factor. Both models, except
  the last, which is
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  only. `dev/geweke.R` adds a joint-distribution test of the sampler.

- **[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  draws the factor and the target’s latent weeks jointly**
  ([\#169](https://github.com/PhilippKronenberg/mfbdfm/issues/169)). The
  model does not change, but its latest-quarter nowcast was barely
  mixing: the factor was conditioned on the target’s imputed weekly
  values while those were imputed from the factor, and under the tight
  anchoring prior each pinned the other. The chain’s autocorrelation
  time falls by about three orders of magnitude at fixed parameters, at
  about the same cost per iteration.

- **[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  draws `rho`, `sigma` and `lambda` of low-frequency series from their
  observations, with the latent weeks integrated out**
  ([\#170](https://github.com/PhilippKronenberg/mfbdfm/issues/170)). The
  model does not change. The data identify such a series’ weekly `rho`
  only through `rho^4`, its sign not at all, and given imputed weekly
  errors the chain could only cross that plateau in tiny steps. Its
  posterior is symmetric in the sign of `rho`, which the chain now
  shows: a monthly `rho` near zero spends about half its draws on each
  side.

- New
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  computes the factor and the nowcast exactly over a thinned set of the
  chain’s parameter draws, instead of averaging sampled paths
  ([\#171](https://github.com/PhilippKronenberg/mfbdfm/issues/171)). A
  fit now stores 200 whole volatility paths in `$draws` for this.

- New
  [`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)
  checks the mixing and precision of what is published, as a gate before
  publishing
  ([\#172](https://github.com/PhilippKronenberg/mfbdfm/issues/172)).
  [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  now reports `rho_obs` and `innovation`, what the data identify for a
  low-frequency series, and no longer judges a `rho` whose sign is not
  identified.

- [`summary()`](https://rdrr.io/r/base/summary.html),
  `plot(type = "loadings")` and the dashboard’s series file report
  R-squared and loadings standardised by their aggregation weights, with
  the target at 1
  ([\#172](https://github.com/PhilippKronenberg/mfbdfm/issues/172)). Raw
  loadings do not compare across frequencies. They stay available from
  [`coef()`](https://rdrr.io/r/stats/coef.html) and
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md).

- [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md),
  [`mfbdfm_news()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  and [`logLik()`](https://rdrr.io/r/stats/logLik.html) plug in `rho`
  and `sigma` that reproduce the identified moments of a low-frequency
  series, not the mean of a `rho` whose sign is not identified
  ([\#172](https://github.com/PhilippKronenberg/mfbdfm/issues/172)).

- **[`fitted()`](https://rdrr.io/r/stats/fitted.values.html) returns the
  common component, and
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) the data minus
  it**, for both fit classes. They returned the augmented dataset and
  the data minus that, but the sampler pins the augmented data’s
  observed entries to the data, so
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) was the data
  itself and every residual was sampling noise of order 1e-5. The
  augmented data remain in `$data_augmented`. A fit saved before
  `$factor_std` existed has no common component, and
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) and
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) now error on
  it rather than return the data.

- **[`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md)
  gives larger, correct p-values.** It divided the statistic by the
  Harvey-Leybourne-Newbold factor instead of multiplying, used the
  normal instead of the t(n-1) distribution, and ignored the
  autocovariances that `h > 1` requires. With 18 errors and a statistic
  of 2.0 the two-sided p-value was 0.040 and is now 0.062. It now equals
  [`forecast::dm.test()`](https://pkg.robjhyndman.com/forecast/reference/dm.test.html),
  and validates `alternative` and `h`.

- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  keeps a running sum of the augmented data instead of every draw of it,
  which is all it used them for. Results are bit-identical, and a
  10,000-draw fit on a 47-series weekly panel needs about 6 GB less
  memory.

- The `rho` fallback is counted per series. The warning names the series
  that fell back, `fit$internal$rho_fallback_by_series` holds the
  counts, and
  [`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)’s
  `rho_fallback` check now applies its limit per series, as documented,
  rather than to the panel average.

- **The export surface is narrower by 19 functions**
  ([\#102](https://github.com/PhilippKronenberg/mfbdfm/issues/102)). 18
  analysis-script helpers are now package internals, and
  `is_crisis_period_fcast()` has been folded into
  [`is_crisis_period()`](https://philippkronenberg.github.io/mfbdfm/reference/is_crisis_period.md).
  The criterion applied was whether a user of
  [`library(mfbdfm)`](https://github.com/PhilippKronenberg/mfbdfm) who
  is not running the scripts in this repository would have a reason to
  call the function; the 19 below failed it. They are still in `R/` and
  still covered by the test suite, so nothing was deleted – but they are
  no longer part of the API and carry no stability promise. The package
  is GitHub-distributed at 0.2.x and every known caller lives in this
  repository, so this is a clean break with no deprecation cycle.

  No longer exported, from `analytics-config.R`:
  [`write_table_output()`](https://philippkronenberg.github.io/mfbdfm/reference/write_table_output.md),
  [`save_result_output()`](https://philippkronenberg.github.io/mfbdfm/reference/save_result_output.md),
  [`output_figure_path()`](https://philippkronenberg.github.io/mfbdfm/reference/output_figure_path.md),
  [`filter_to_sample()`](https://philippkronenberg.github.io/mfbdfm/reference/filter_to_sample.md),
  [`latest_fit_file()`](https://philippkronenberg.github.io/mfbdfm/reference/latest_fit_file.md),
  [`get_latest_numeric_vintage()`](https://philippkronenberg.github.io/mfbdfm/reference/get_latest_numeric_vintage.md),
  [`get_next_extending_numeric_vintage()`](https://philippkronenberg.github.io/mfbdfm/reference/get_next_extending_numeric_vintage.md).
  From `analytics-cor.R`:
  [`rescale_to_gdp()`](https://philippkronenberg.github.io/mfbdfm/reference/rescale_to_gdp.md),
  [`build_wai_qoq_mean_series()`](https://philippkronenberg.github.io/mfbdfm/reference/build_wai_qoq_mean_series.md),
  [`prepare_wai_qoq_series()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_wai_qoq_series.md),
  [`suffix_cols()`](https://philippkronenberg.github.io/mfbdfm/reference/suffix_cols.md).
  From `analytics-tables.R`:
  [`calculate_relative_errors()`](https://philippkronenberg.github.io/mfbdfm/reference/calculate_relative_errors.md),
  [`annotate_relative_errors()`](https://philippkronenberg.github.io/mfbdfm/reference/annotate_relative_errors.md),
  [`create_combined_latex_table()`](https://philippkronenberg.github.io/mfbdfm/reference/create_combined_latex_table.md),
  [`print_evaluation_periods()`](https://philippkronenberg.github.io/mfbdfm/reference/print_evaluation_periods.md).
  From `date-utils.R`:
  [`get_next_target_vintage()`](https://philippkronenberg.github.io/mfbdfm/reference/get_next_target_vintage.md).
  From `web-export.R`:
  [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md),
  [`gdp_web_series()`](https://philippkronenberg.github.io/mfbdfm/reference/gdp_web_series.md).

  That takes the package from 65 exports to 46. The 38 S3 methods are
  untouched, and so is every model, data-preparation, vintage, frequency
  and analytics *entry point* –
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md),
  [`wai_sample_config()`](https://philippkronenberg.github.io/mfbdfm/reference/wai_sample_config.md),
  [`get_combined_cor_table()`](https://philippkronenberg.github.io/mfbdfm/reference/get_combined_cor_table.md),
  [`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md)
  and the rest all remain exported.

- **[`is_crisis_period()`](https://philippkronenberg.github.io/mfbdfm/reference/is_crisis_period.md)
  gains a `windows` argument and `is_crisis_period_fcast()` is gone**
  ([\#102](https://github.com/PhilippKronenberg/mfbdfm/issues/102)).
  `is_crisis_period(x)` is unchanged – it still takes `Date`s and the
  two Weekly Activity Index crisis windows – and
  `is_crisis_period(x, windows = "fcast")` replaces
  `is_crisis_period_fcast(x)`, taking target quarters in decimal time
  and the four Eckert et al. (2025) windows. Two exported functions for
  one concept with different hard-coded windows was exactly the parity
  problem the argument removes; a mixed-up call is still an error rather
  than a silently wrong classification.

- The analysis scripts reach the un-exported helpers through a new
  `analysis/_internals.R`, which binds them once and whose list is the
  record of which internals the research workflow depends on.
  `analysis/5_plots/_setup.R`, `analysis/fcast/_setup.R` and the three
  scripts that use neither prelude source it.

### New features

- **`dfm_control("ind_dfm", keep_paths = )`** sets how many whole
  volatility paths a fit stores for
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md),
  previously fixed at 200
  ([\#202](https://github.com/PhilippKronenberg/mfbdfm/issues/202)). The
  default stays 200: a path is about 15 KB on the weekly panel, and
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  takes 1 to 2 seconds per draw.
  **[`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  now warns when `n_draws` exceeds the number stored**, instead of
  silently using fewer. A check that paired its result with that many
  chain draws went wrong unnoticed. Results are unchanged.

- **[`mfbdfm_plot_weighted()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_plot_weighted.md)**:
  small multiples of every standardised series times its factor loading,
  ordered by the loading, with the factor behind each panel, for both
  models; `file =` saves it as a PDF. For inspecting a fit, not for the
  WAI website.

- **`dfm_control(scale_exclude = c(from, to))`**
  ([\#190](https://github.com/PhilippKronenberg/mfbdfm/issues/190)), for
  both models: each series’ mean and standard deviation, which both
  models standardise by, are computed without that period, though its
  data are still used. `c(2020, 2021.5)` keeps the COVID-19 swings from
  setting the scale that every other period is measured in.
  [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)
  gains the same argument, and
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  gains `control`, passed to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  The default `NULL` reproduces earlier fits exactly. The published WAI
  uses `c(2020, 2021.5)`: on the same data and seed it nearly halves the
  week-to-week changes of the weekly path and narrows its bands by a
  third, with the same pseudo real-time accuracy (RMSE ratio 1.03 over
  40 dates).

- **`ind_dfm(time_varying_mean = TRUE)`: a trend in mean growth**
  ([\#181](https://github.com/PhilippKronenberg/mfbdfm/issues/181)). The
  target’s growth becomes a cycle, which the indicators load on, plus a
  slow weekly random walk that only the target sees (Antolin-Diaz,
  Drechsel and Petrella 2017). The two are drawn jointly, since given
  the target’s observations either one pins the other. The activity
  factor stays the target’s growth, trend plus cycle; the parts are
  returned as `$trend` (with `$trend_bands`) and `$cycle`.
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  gains `trend`, calibrated in annualised points: by default the trend’s
  10-year change has a prior standard deviation of 1 point.
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  passes the argument on. The default is `FALSE`, which leaves every
  result unchanged. Contributions, news,
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  and [`logLik()`](https://rdrr.io/r/stats/logLik.html) do not support
  it yet and say so.
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  takes the argument for parity, and `TRUE` is an error there. **This is
  an opt-in option, not a recommended default.** On the WAI panel’s
  pseudo-real-time backcast (106 dates, 2010–2026) it lowered the RMSE
  of the backcast against the first release by 6% and raised that of the
  current quarter by 7%, neither significant (p = 0.12 and 0.08).

- **`ind_dfm(factor_outliers = TRUE)` and
  `ind_dfm(sv_process = "ar1")`**
  ([\#182](https://github.com/PhilippKronenberg/mfbdfm/issues/182)), two
  opt-in alternatives to the bound on the factor’s log-volatility.

  - `factor_outliers = TRUE` makes the factor innovations Student-t
    given the volatility path, `exp(h) * sqrt(o) * z` with
    `o ~ IG(nu/2, nu/2)` (Antolin-Diaz, Drechsel and Petrella 2024), so
    a week like March 2020 is carried by its own `o` instead of a jump
    in `h`. `$factor_outliers` returns the posterior mean of `o`; `nu`
    is `dfm_priors(factor_outliers = )`.
  - `sv_process = "ar1"` replaces the random walk of `h`, whose prior is
    improper, with a stationary AR(1) around a level `mu`. Its prior is
    centred on the log-sd that reproduces the target’s robust variance,
    and both `mu` and the persistence are drawn. See
    `dfm_priors(sv_ar1 = )`.
  - `dfm_control("ind_dfm", h_max = )` exposes the bound itself,
    previously hard-coded at -2.15: `draw_volatility()` keeps the
    previous `h` where a draw exceeds it. It binds during COVID-19 on
    the WAI panel. `Inf` removes it, and on its own that is worse: `h`
    drifts up in every year and the weekly factor turns into noise that
    cancels within each quarter.
  - [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
    now passes `factor_outliers`, `sv_process`, `priors` and `control`
    through to
    [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  - The defaults are unchanged and reproduce the existing results
    exactly.

- **`fcast_dfm(factor_outliers = TRUE)` and
  `fcast_dfm(fat_tails = TRUE)`**
  ([\#189](https://github.com/PhilippKronenberg/mfbdfm/issues/189)),
  experimental, both off by default. `factor_outliers` gives the q
  factors Student-t innovations, `exp(h_t) sqrt(o_t) z_t` with one
  `o_t ~ IG(nu/2, nu/2)` per week shared by the factors, so a large
  common shock can be carried by the factors in that week; their
  stochastic volatility cannot do this, as its spread is normalised away
  on every draw. `fat_tails` gives the measurement errors Student-t
  tails, as
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  has since
  [\#180](https://github.com/PhilippKronenberg/mfbdfm/issues/180);
  unlike there, the target gets them too, as nothing anchors it in this
  model. Both are covered by `dev/geweke_fcast.R`
  (`factor_outliers = TRUE`: max \|z\| 1.52 over 29 moments;
  `fat_tails = TRUE`: 2.43 and 1.65 over 30, seeds 2026 and 7). Default
  fits are unchanged.

- **[`mfbdfm_quality_chains()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality_chains.md)**
  ([\#188](https://github.com/PhilippKronenberg/mfbdfm/issues/188))
  checks several chains of one model against each other: split R-hat
  across chains, pooled effective sample size and Monte Carlo error for
  the latest nowcast, week and 13 weeks, the worst parameter that
  compares across chains, and whether the chains find the same factors.
  [`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)
  now also checks the latest week and 13 weeks of a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit, through the target’s weekly common component, which
  `fit$draws$factor_recent` now carries for both models. Both gates
  grade the last quarter, and the last 13 weeks, that contain data: a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit with `extend` keeps the quarters and weeks past the data, which
  are a forecast.

- **`ind_dfm(fat_tails = TRUE)`: Student-t measurement errors**
  ([\#180](https://github.com/PhilippKronenberg/mfbdfm/issues/180)).
  Every series except `target` gets a variance multiplier
  `kappa ~ IG(nu/2, nu/2)` per observation, drawn from the data, so an
  observation far from what the factor implies is down-weighted instead
  of setting the series’ loading (Antolín-Díaz, Drechsel and Petrella
  2024). Weekly series have one multiplier per week; low-frequency
  series have one per observation period, drawn with their latent weeks
  integrated out as in
  [\#170](https://github.com/PhilippKronenberg/mfbdfm/issues/170). `nu`
  is
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)’s
  new `kappa = list(nu = 5)`. The fit returns the posterior mean
  multipliers as `$kappa`, and
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md),
  [`mfbdfm_news()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  and [`logLik()`](https://rdrr.io/r/stats/logLik.html) use the
  posterior mean weight `1/kappa` in their plug-in precision. The
  default `FALSE` is the published model and its results are unchanged
  (`baseline_check()`).
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  has the argument too, and `TRUE` is an error there for now.
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  passes it through. **This is an opt-in option, not a recommended
  default.** On the WAI panel’s pseudo-real-time backcast (18 dates,
  2022–2026), it raised the RMSE against the first release by a factor
  of 1.87. The errors absorbed the COVID-19 swings as outliers in each
  series separately, and the loadings, which that episode largely
  identifies, shrank towards zero.

- **The dashboard export can carry a forecast that completes the running
  quarter.**
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  gains `extend_to`, passed to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  and keeps the factor and its variance up to that date instead of
  cutting them at `date`. The nowcast still ends at the quarter after
  the last published GDP, which the padding now guarantees is there even
  before the data covers all of it.
  [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md)
  writes the forecast weeks to a new `wai_forecast.csv` and never into
  `wai_data.csv`, whose last row stays the latest week with data. In
  `wai_data.csv` the running quarter’s `wai_qoq_q` is the quarter **to
  date**; in `wai_forecast.csv` each quarter’s value sits on its last
  week and covers the whole quarter. `wai_meta.json` gains
  `weeks_observed`, `weeks_per_quarter`, `forecast_end` and
  `forecast_columns`. On a padded fit,
  [`export_wai_measures()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_measures.md)
  keeps the contributions to the observed weeks and pins the news to the
  published nowcast’s quarter, and
  [`mfbdfm_quality()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_quality.md)
  grades the latest observed week and the published nowcast rather than
  the forecast. A fit without `extend_to` is exported exactly as before.

- **[`export_wai_measures()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_measures.md)
  writes the news for every quarter without published GDP that the old
  fit covers**: on a padded fit, the quarter just ended and the running
  one. `wai_news.csv` becomes long, `period,component,impact`, one block
  per quarter, each the revision of that quarter’s GDP nowcast (growth
  over the whole quarter). `wai_measures_meta.json` keeps `news_period`,
  `news_nowcast_old` and `news_nowcast_new` for the first quarter and
  adds `news_periods`, `news_nowcasts_old` and `news_nowcasts_new` for
  all of them. An old fit that is not padded gives one quarter, as
  before.

- **[`mfbdfm_news()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_news.md)
  decomposes a nowcast revision into the news in each newly released
  observation**
  ([\#101](https://github.com/PhilippKronenberg/mfbdfm/issues/101)),
  after Bańbura and Modugno (2014). Between the vintage a fit was
  estimated on and a newer one it reports, per release, the `actual`
  value, the `forecast` the old vintage implied for it, the `news`
  (actual minus forecast), the `gain` that news carries on the target
  and the resulting `impact` – and the impacts add up to the revision.
  This is the answer to “the nowcast moved this week, which release did
  that?”, which nothing in the package could previously give.

  There is no Kalman filter here to run the textbook derivation through:
  the factors are drawn by a stacked, precision-based sampler. What
  takes its place is that at fixed parameters the whole system is one
  sparse Gaussian, so `E[z_L | y] = -Q_LL^-1 Q_LO y` and
  `Cov(z_L | y) = Q_LL^-1` – the forecast of a not-yet-released
  observation and the weight it carries are both blocks of the same
  matrix, and a vintage update is just conditioning that Gaussian on
  more of its own entries.
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)’s
  joint-precision construction is reused rather than duplicated:
  contributions are `W y`, news is the same `W` applied to the forecast
  errors. One sparse Cholesky factorisation serves the whole
  decomposition and `Q` is never inverted.

  Exact, and tested as such: the impacts sum to the change in the
  plug-in nowcast to 1e-8 on synthetic data, an observation equal to its
  own forecast has exactly zero impact, and the exact conditioning
  agrees with the samplers’ own `1e-9` observation nugget to `O(1e-9)`.
  Three things are held at the old vintage’s values, and the last of
  them is easy to get wrong: the parameters, the volatility path, and
  **the standardisation** –
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  computes each series’ mean and standard deviation from the vintage in
  hand, so the new vintage is re-prepared with the fit’s inventory.
  Using the new vintage’s own moments would make the nowcast nonlinear
  in the data and nothing would add up.

  What does not fit in the sum is reported rather than folded in: a
  `revision` block for observations present in both vintages whose value
  changed (also exact, and also additive per observation), and a
  `parameter` term, `nowcast(theta_new) - nowcast(theta_old)`, which
  needs a fit on the new vintage and is `NA` unless `new_fit` is
  supplied. The change in standardisation lands in that term by
  construction.

  With [`print()`](https://rdrr.io/r/base/print.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) – one
  tidy table, per-observation rows plus summary rows for the total and
  the parameter term – and
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html), a waterfall
  from the old nowcast to the new one. Impacts aggregate to
  `by = "series"` or `by = "group"`, since per-observation output is too
  fine to read for a 45-series panel.

  **[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  is deferred, deliberately**
  ([\#152](https://github.com/PhilippKronenberg/mfbdfm/issues/152)). The
  algebra carries over but the target does not: that model’s factors are
  pinned by a post-hoc Procrustes plus varimax rotation, so a gain
  computed at a fixed `theta` would belong to a rotation the new
  vintage’s fit does not reproduce. An `fcast_dfm` fit is an informative
  error here rather than a plausible-looking number.

- **A fit carries `$internal`**, holding the three things the samplers’
  own matrices cannot be rebuilt from a fit without: `p` (not
  recoverable from a scalar `pars$phi`), `t2` (lost the moment
  `extend_to` pads the panel) and `h_full`, the posterior mean
  volatility path over all `t+s` periods. On both fit classes, per the
  parity rule, though
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  already had all three in `pars`. Not part of the API.

  One consequence worth noting: `dfm_joint_precision()` was
  approximating the `s` pre-sample volatility periods of an
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  fit by repeating `pars$h`’s first value, because that slice is all
  `pars$h` keeps
  ([\#49](https://github.com/PhilippKronenberg/mfbdfm/issues/49)). It
  now reads `h_full` when present, so
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  and [`logLik()`](https://rdrr.io/r/stats/logLik.html) on a newly
  estimated fit use the real path. Both still work unchanged on a fit
  saved before this release, which falls back to the old padding.

### Other changes

- **[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  is about twice as fast**
  ([\#200](https://github.com/PhilippKronenberg/mfbdfm/issues/200)).
  `get_gmat()` drops the explicit zeros its banded construction stored,
  which were most of the matrix for weekly series; the factor draw
  multiplies by the observation weights without forming the
  `(t-1)n x (t-1)n` weight matrix; and `get_zmat_fcast()` builds the
  loading regressor directly, as `get_zmat()` has since
  [\#44](https://github.com/PhilippKronenberg/mfbdfm/issues/44). On a
  37-series real-time cut of the production panel the CPU time per draw
  fell from about 6.6 s to 3.2 s. Results are unchanged up to rounding
  (relative differences around 4e-10, from a different sparse Cholesky
  ordering); `dev/geweke_fcast.R` gives max \|z\| 2.60 over 25 moments
  on the new code.

- **The
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  nowcast is dated correctly when a series starts before the target**
  ([\#186](https://github.com/PhilippKronenberg/mfbdfm/issues/186)).
  `get_nowcast()` read the target’s periods over the whole panel, which
  starts with its earliest series, but dated them from the target’s own
  start. Every value was therefore labelled too late by the difference,
  and
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md),
  which trims the nowcast by these dates, dropped the latest quarters,
  the backcast among them. It is now dated from the first period it
  reads, by the rule
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  uses. Results for panels whose series all start with the target, which
  includes the published WAI, are unchanged (`baseline_check()`).
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  was not affected.

- **The real-time GDP vintages are now rebuilt by a script, and gain the
  2026q2 vintage**
  ([\#164](https://github.com/PhilippKronenberg/mfbdfm/issues/164)).
  `data-raw/realtime_gdp.R` downloads SECO’s real-time database
  (`realtime-database.xlsx`, the updated Indergand & Leist 2014 data
  set) and writes `inst/extdata/realtime_gdp.csv` (sheet `gdp`) and
  `realtime_gdp_cssa.csv` (sheet `gdp_cssa`, the WAI target) in exactly
  the format
  [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  reads. Updating the vintages is now a rerun, with no code change. It
  is the same source the shipped files were exported from. For all 104
  vintages they already held, the output is textually identical, and
  [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  returns identical values for them. The rebuild adds one vintage:
  `2026q2`, released 2026-06-01, with data through 2026Q1. The script
  stops without writing if the workbook’s layout changes, its vintages
  are not consecutive, or it holds fewer vintages than the files it
  would replace.

- **The weekly website export now carries the WAI’s measures**, so the
  dashboard can show what moves the indicator, not just the indicator. A
  new internal
  [`export_wai_measures()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_measures.md),
  called by `analysis/update_wai_web.R` next to
  [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md),
  writes `wai_contributions.csv` (each group’s contribution, plus
  `trend` and `parameter_uncertainty`), `wai_series.csv` (per-series
  name, group, R-squared and loading with its 95% band), `wai_news.csv`
  (the news since the previous run’s fit) and `wai_measures_meta.json`.
  Everything is on the published scale. The annualisation is not linear,
  so contributions and news use an exact additive split of it: per date
  the contributions sum to `wai_qoq`, and the news impacts sum to the
  nowcast revision. News reuses the fit the previous weekly run left in
  `fits/web/`, so it costs no extra fitting. `update_wai_web.R` also
  fits at the exact weekly grid date now rather than a rounded one
  ([\#157](https://github.com/PhilippKronenberg/mfbdfm/issues/157)).

- **[`cut_data()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data.md)
  and
  [`cut_data_real_time()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data_real_time.md)
  no longer drop the latest observation when the evaluation date arrives
  rounded down**
  ([\#157](https://github.com/PhilippKronenberg/mfbdfm/issues/157)).
  Evaluation dates travel through the workflow rounded to 3 decimals,
  because they name the fit files, and 20 of the 48 weekly grid points
  round *down*: `2025 + 47/48 = 2025.979167` becomes `2025.979`. The cut
  compared exactly, so the rounded date fell just before its own grid
  point and the most recent week was dropped without any warning.
  `analysis/update_wai_web.R` passes exactly such a date, so in about 4
  of every 10 weekly updates the published WAI omitted its latest week.
  The cut now allows a tenth of a week of tolerance, the remedy
  `trim_to()` got in
  [\#65](https://github.com/PhilippKronenberg/mfbdfm/issues/65). That is
  far below every publication lag, so an exact date cuts exactly as
  before. The analysis scripts that pass unrounded `seq(..., 1/48)`
  dates (`2_backcast.R`, `real_time_backcast.R`), and so every stored
  fit they produced, were never affected.

- **A fit now carries the prior and control specification it ran under**
  ([\#119](https://github.com/PhilippKronenberg/mfbdfm/issues/119),
  rOpenSci BS5.2). `fit$priors` and `fit$control` hold the resolved
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  and
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  objects, on both fit classes per the parity rule, whether or not
  either argument was passed – so a default fit records its defaults
  too. Previously the only record was the unevaluated expression in
  `fit$call`, which says nothing when the defaults were used and is
  unresolvable once the object it names is gone.

  “Resolved” means the numbers the sampler used: the data-dependent
  prior entries
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  holds as `NULL` (`sigma_target`’s `c0`/`d0`, `omega`’s `k0`/`l0`,
  `phi`’s `A0`, `fcast_dfm`’s `rho$R0`) come back filled in for this
  sample. [`print()`](https://rdrr.io/r/base/print.html) and
  [`summary()`](https://rdrr.io/r/base/summary.html) now show the full
  specification, and flag loudly at the top when `structural_modified`
  is `TRUE` – a fit whose identifying prior was overridden is not the
  published model, and that flag previously did not survive the fit at
  all, which is the gap the issue was opened for.

  One exception to “resolved”: `control$starting_values` is recorded as
  a marker rather than stored, because it is either a whole previous fit
  or a full set of parameter blocks, and keeping it would nest one fit
  inside the next – a chain continued `k` times would serialise `O(k^2)`
  fits. Where the chain began is already in `fit$rng$start` and the
  state it reached in `fit$final_state`. Reusing such a control object
  to fit is an error naming what to pass instead. Numerics are
  untouched: `baseline_check()` reports every component of every
  baseline fit identical.

- **Six small conformance gaps from the rOpenSci standards self-audit
  are closed**
  ([\#125](https://github.com/PhilippKronenberg/mfbdfm/issues/125),
  G4.0/G2.3b/G2.12/G2.14/G2.16/G5.2a). Four of them change behaviour:

  - **Output file names are completed and checked** (G4.0). The internal
    [`write_table_output()`](https://philippkronenberg.github.io/mfbdfm/reference/write_table_output.md),
    [`save_result_output()`](https://philippkronenberg.github.io/mfbdfm/reference/save_result_output.md)
    and
    [`output_figure_path()`](https://philippkronenberg.github.io/mfbdfm/reference/output_figure_path.md)
    took their `filename` verbatim, so
    `save_result_output(x, "results")` wrote an extensionless file that
    [`load()`](https://rdrr.io/r/base/load.html) does not recognise as
    its own and `save_result_output(x, "results.csv")` wrote a
    [`save()`](https://rdrr.io/r/base/save.html) payload under a name
    promising text. A name with no extension now gets the writer’s own
    (`.Rda`/`.tex`/`.pdf` respectively) and a name whose extension the
    writer cannot produce is an error naming the argument, what was
    given and what is accepted.
    [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md)
    likewise checks that `fit_path` names a file
    [`load()`](https://rdrr.io/r/base/load.html) can read, rather than
    leaving the user with a “bad restore file magic number”.
  - **`Inf` and `NaN` in an input observation are refused by name**
    (G2.16), from the shared validator, so both entry points get it. One
    `Inf` made
    [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)’s
    mean and standard deviation `NaN` and the whole column left
    standardization as `NaN`, and `NaN` additionally passes
    [`is.na()`](https://rdrr.io/r/base/NA.html), so it was being imputed
    by the data augmentation as though it were a genuinely unobserved
    period. Supply `NA` for missing.
  - **A list column in a data frame passed to
    [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
    is named and refused** (G2.12) instead of travelling as far as
    [`stats::ts()`](https://rdrr.io/r/stats/ts.html), whose complaint
    about a storage mode identifies neither the column nor the argument.
    Only the columns the long/wide shape actually reads are checked: an
    extra list column in a long frame rides along as before.
  - **Two repeated [`stop()`](https://rdrr.io/r/base/stop.html) messages
    now have one home each** (G5.2a): `"Missing required inputs: "`
    moves to an internal `require_analysis_inputs()` shared by the three
    analytics table builders, and
    `"No valid vintages found for the configured sample."` to an
    internal `valid_vintage_columns()` shared by the two vintage
    pickers.

  The other two are documentation:
  [`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  now state that there is deliberately **no `na_action` argument** – the
  estimator *is* the missing-value treatment, so erroring on `NA` would
  reject nearly every real mixed-frequency panel and imputing it would
  hide a worse estimate of what the sampler already infers (G2.14/TS2.1)
  – and that **character arguments, `target` included, are matched
  case-sensitively** (G2.3b).

- **A fit can now be seeded, started from explicit values, and
  continued**
  ([\#117](https://github.com/PhilippKronenberg/mfbdfm/issues/117),
  rOpenSci BS2.7/BS2.8/BS2.11/BS5.0/BS1.3a). Three new
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  settings, in both models per the parity rule:

  - `seed` runs [`set.seed()`](https://rdrr.io/r/base/Random.html) at
    the start of the fit and **restores the caller’s stream position on
    exit**, so a seeded fit no longer silently moves the global stream.
    Independently of it, every fit now records the state it actually ran
    under in `fit$rng` (`seed`, `kind`, `start`, `end`), so even an
    unseeded fit is reproducible after the fact – previously a fit was
    only reproducible if the caller happened to remember which
    [`set.seed()`](https://rdrr.io/r/base/Random.html) preceded it.
  - `starting_values` takes a named list of the sampler’s own parameter
    blocks (`f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`,
    `indicators`), validated for shape against the prepared data and
    naming the offending block. A partial list is fine: the blocks not
    supplied are initialised exactly as before. Two
    differently-initialised chains can therefore be compared, which is
    the usual informal convergence check.
  - `starting_values` also takes a **previous fit of the same model**,
    which continues its chain. Both the parameter state
    (`fit$final_state`, the sampler’s last draw, new on the fit) and the
    random stream (`fit$rng$end`) are resumed, so `N` draws followed by
    a continuation of `N` with `burn_in = 0` is bit-identical to one run
    of `2N`: the fits’ `$final_state`, `$rng$end` and `$draws` all agree
    exactly. Asserted for both models in the test suite.

  Three things worth knowing. `burn_in = 0` is now accepted – the second
  leg of a continued chain has nothing left to burn in. For
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  the continuation is exact *in the sampler* but the two legs’
  **rotated** output is not comparable, each leg being rotated onto a
  reference built from its own retained draws; continue the chain to
  extend the sampler, not to splice the output. And a chain cannot be
  continued onto different data, a different `p`/`q`, different
  `stochastic_volatility`/`serial_correlation`, or by the other model:
  the specification the state belongs to is recorded with it and a
  mismatch is an error naming what moved.

  **Defaults are untouched.** With `seed = NULL` and
  `starting_values = NULL` – both defaults – the samplers consume the
  random stream exactly as before, verified by refitting all four
  `dev/baseline.R` configurations against the parent commit on one
  machine: bit-identical in every component. The one place this needed
  care is
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  whose sampler draws a random subset of the augmented data to track for
  its `plots = TRUE` convergence trace; that single
  [`sample()`](https://rdrr.io/r/base/sample.html) call would otherwise
  sit between two legs of a continued chain, so a fit *given* starting
  values takes the subset deterministically instead. Nothing in the
  returned fit depends on which entries are tracked.

  Not applicable yet: BS2.9 (distinct seeds per chain by default) and
  BS2.10 (a diagnostic message on identical seeds) describe several
  chains in one call, which neither entry point runs – one call is one
  chain. Noted rather than silently skipped.

- **Both models now fit a single-frequency panel** – a plain dynamic
  factor model, where every input series shares one frequency, so
  `k = 1` and the temporal-aggregation lag count `s = 2*(k - 1)` is
  zero. Previously both
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  died on such input with `evaluation nested too deeply` (or
  `C stack usage ... too close to the limit`, depending on
  `options(expressions)`). Three separate `s = 0` defects were behind it
  ([\#147](https://github.com/PhilippKronenberg/mfbdfm/issues/147)):

  - `get_gmat()` built its middle lag blocks with
    `lapply((s-1):0, ...)`, and the colon operator counts *up* from `-1`
    when `s = 0`, so the loop read `Llist[["-1"]]` – `NULL` – and
    `rho %*% NULL` sent `Matrix`’s `%*%` dispatch into unbounded
    recursion instead of erroring. Shared by both models, which is why
    both failed.
  - `get_nowcast()` located the target’s periods with
    `round(time + 1/freq_max, 3) %% (1/freq_target) == 0`, which demands
    an exact zero out of a floating-point modulo. That only materialises
    when `1/freq_target` is exactly representable: a quarterly target
    works, a monthly or weekly one selects **no rows at all**. The rule
    now lives in one internal helper, used by `get_nowcast()` and by
    [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)’s
    nowcast decomposition, and compares in integer periods with a
    tolerance.
  - `draw_omega_fcast()` differenced the volatility path over
    `h[(s+1):N] - h[s:(N-1)]`; for `s = 0` R drops the zero index from
    the second operand, so the two differed in length by one and the
    subtraction recycled with a warning.

  All three fixes are behaviour-preserving for mixed-frequency data: the
  `dev/baseline.R` digests are bit-identical before and after, and the
  new period-selection helper returns the identical row index to the old
  modulo expression wherever that expression returned anything.

- [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  now applies the same degenerate-series screen as the two model entry
  points: a constant or all-missing series is **dropped before the
  criteria are computed**, with one warning naming every series dropped
  and carrying the condition class `mfbdfm_warning_dropped_series`
  ([\#146](https://github.com/PhilippKronenberg/mfbdfm/issues/146)).
  Such a series standardizes to a column of `NaN`, which listwise
  deletion then turned into an empty panel – so the call used to fail
  with “No usable periods remain after removing missing values”, which
  blamed missing data, suggested `na_action = "interpolate"` (which does
  not help) and never named the offending series. A supplied `target`
  that is degenerate errors instead, as it does in
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md);
  with `target = NULL` the internal first-series stand-in is not
  protected and can be dropped like any other series.

- The stationarity the models assume is now **stated and screened for**,
  rather than only embodied in the code.
  [`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  gains an “Assumptions” section – inherited verbatim by
  [`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  so the two cannot drift – setting out what is assumed of each input
  series (constant mean and autocovariance, constant loading and
  idiosyncratic variance, no seasonality, no breaks), what
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  does and does not do about it (standardizes; does not detrend or
  difference), and that `phi_sum_max` and the Metropolis-Hastings
  stationarity constraint bound the *sampler*, not the data
  ([\#124](https://github.com/PhilippKronenberg/mfbdfm/issues/124),
  TS2.3).

- [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  now reports two statistics per series in `$meta` – `ac1`, the lag-1
  autocorrelation, and `df_t`, a Dickey-Fuller t-ratio – and
  [`print()`](https://rdrr.io/r/base/print.html) names any **flow**
  whose `df_t` fails to reach -2.86 as a possible level, suggesting a
  growth rate or a difference. It advises and nothing more: the data is
  unchanged, no warning is raised, and the entry points still accept
  whatever they are given
  ([\#124](https://github.com/PhilippKronenberg/mfbdfm/issues/124),
  TS2.4b).

  Two things in it were settled by measurement rather than by taste, and
  are recorded in the “Levels or growth rates?” section of
  [`?mfbdfm_data`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md):
  **stocks are not screened**, since a stock is documented as a level or
  an average and the shipped ones include an interest-rate level at
  `ac1` 0.995; and the statistic is `df_t` rather than `ac1`, because
  **no `ac1` cut-off works** – the largest `ac1` among the 79 shipped
  flows is 0.841 while a 60-observation random walk sits at 0.86-0.89,
  so the two groups overlap, whereas on `df_t` every shipped flow
  reaches -3.72 or lower against -2.27 for that random walk. The issue
  proposed `ac1`; the measurement it also asked for is what ruled it
  out.

- `mfbdfm_example_data` is rebuilt so its `$meta` carries the two new
  columns (same series, same pinned GDP vintage, same values – only the
  two columns are added).

- Tests cover how the nowcast error behaves against the forecast
  horizon, in both directions
  ([\#124](https://github.com/PhilippKronenberg/mfbdfm/issues/124),
  TS3.0-TS3.2). On synthetic data generated from
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)’s
  own measurement equation, over six real-time cut-offs: RMSE 0.78 for a
  quarter that is complete but unpublished, 1.14 one quarter ahead and
  1.35 two ahead, against a target standard deviation of 1 – and 0.013,
  the fixture’s own measurement noise, for a quarter whose value has
  since been published, which does not grow as the cut-off recedes. The
  same errors are passed through
  [`create_error_summary_tables()`](https://philippkronenberg.github.io/mfbdfm/reference/create_error_summary_tables.md),
  where the widening shows up in its horizon columns.
  [`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  explains what drives both directions.

- [`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  show how to turn `$nowcast_var` into an error margin and trim a
  nowcast series by it
  ([\#124](https://github.com/PhilippKronenberg/mfbdfm/issues/124),
  TS3.3a). No new argument for it: the two lines in the example are the
  whole operation.

- Fits now **keep their posterior draws**, so convergence can be checked
  after the fact instead of only watched during sampling
  ([\#110](https://github.com/PhilippKronenberg/mfbdfm/issues/110)).
  Both samplers already held every retained draw in memory for the whole
  fit and then averaged and discarded it; the draws are now returned in
  `fit$draws`, an `mfbdfm_draws` object with a matrix of parameter draws
  (one column per scalar parameter), the nowcast draws, and optionally
  the factor paths. Nothing about the sampling changed: no RNG is
  consumed by storing them, and a fit is bit-identical with `keep_draws`
  on and off.

  - [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
    gains `keep_draws` (default `TRUE` – the parameter and nowcast
    matrices are small), `keep_factor_draws` (default `FALSE` – the
    factor paths are the one large component) and, for
    [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
    only, `keep_burn_in`, which retains the burn-in parameter draws so a
    trace plot can show the chain settling. `keep_burn_in` is
    deliberately absent from
    [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
    rather than accepted and ignored: that model identifies post hoc,
    and a burn-in draw has no rotation reference to be comparable
    against.
  - For
    [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
    the draws are stored **after** rotation and identification, so they
    are comparable across iterations.
  - [`print()`](https://rdrr.io/r/base/print.html),
    [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
    `as.mcmc()` (so the chain can be handed straight to coda) and
    [`plot()`](https://rdrr.io/r/graphics/plot.default.html) methods;
    see
    [`?mfbdfm_draws`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md).

- New
  [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md):
  effective sample size, the Geweke z-score and, on request, the
  Heidelberger-Welch tests for every parameter of either fit class, as a
  tidy data frame whose [`print()`](https://rdrr.io/r/base/print.html)
  highlights what failed. Single chain, so no R-hat, and the
  documentation says so rather than computing one from a single chain
  and leaving it quietly meaningless.

  - A zero-variance chain is a **normal** outcome in this package –
    `lambda[target]` is pinned by
    [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)’s
    identification, `rho` is held at `1e-9` when
    `serial_correlation = FALSE`, and the volatility parameters do not
    exist when `stochastic_volatility = FALSE` – so those rows are
    reported as `constant` and excluded from the pass/fail count rather
    than counted as convergence failures.

- New trace and posterior-density plots over the retained draws, in the
  package’s ggplot style: `plot(fit$draws)` or
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html) on the
  diagnostics object, which defaults to showing whatever it flagged.
  Trace left, density right, as in coda’s `plot.mcmc`, with the running
  mean overlaid, the posterior mean and 95% interval marked, and the
  burn-in shaded when it was retained.

- [`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  gains `keep_draws`/`keep_factor_draws`, which add the retained draws’
  footprint to the estimate. Their cost is arithmetic – one live copy of
  each matrix at its exact size – not a re-calibration: the eight
  calibration fits behind the model predate retained draws.

- coda moves from Suggests to Imports, being load-bearing for an
  exported function now rather than a plotting nicety.

## mfbdfm 0.2.0

Tools for reading a fitted model: tables with posterior uncertainty
(`mfbdfm_table_*()`), per-series contributions to the factor and nowcast
([`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)),
a nowcast accessor
([`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md)),
six ggplot views of a fit, per-series R-squared in
[`summary()`](https://rdrr.io/r/base/summary.html),
[`logLik()`](https://rdrr.io/r/stats/logLik.html)/[`AIC()`](https://rdrr.io/r/stats/AIC.html)/
[`BIC()`](https://rdrr.io/r/stats/AIC.html), and Bai-Ng factor-count
selection
([`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)).
Also a small self-contained example dataset with the GDP target
(`mfbdfm_example_data`), quiet fits and classed warnings for scripted
sweeps, and a precomputed applied vignette alongside a new methodology
vignette.

The samplers are unchanged, so factors, nowcasts and parameters match
0.1.0. One correction **does** change results: the cumulated activity
index now compounds `(1 + gr)` rather than `exp(gr)`, moving `$index`
and the level tables built on it by up to ~0.1 index points
([\#92](https://github.com/PhilippKronenberg/mfbdfm/issues/92), below).

Two changes can break existing code, both described in full below:

- [`plot()`](https://rdrr.io/r/graphics/plot.default.html) on a fit
  returns a ggplot object instead of drawing in base graphics and
  returning its input invisibly, so inside a loop or function it must be
  [`print()`](https://rdrr.io/r/base/print.html)ed.

- [`summary()`](https://rdrr.io/r/base/summary.html) prints the
  measurement-error **variance** with its interval, where it used to
  print the square root of its posterior mean.

- There is now an **extended test suite**, skipped unless
  `MFBDFM_EXTENDED_TESTS=true` is set, and a `tests/README.md`
  documenting both suites: how to enable the extended one, what each
  block costs, which artefacts need reading by hand, and why none of it
  runs in CI. It hosts the tests that could not fit in the 45-second
  default suite: simulation recovery of the factor space across several
  seeds with a misspecified-`q` negative control, recovery against
  sample length, prior recovery when the prior dominates the data, time
  scaling in series count and sample length, and the `dev/baseline.R`
  behaviour-preservation snapshot. The recovery blocks wrap
  `dev/mc_recovery.R` and `dev/baseline.R` rather than restating their
  data-generating process, and skip with a reason when `dev/` is out of
  reach (it is in `.Rbuildignore`) or when the baseline snapshot was
  written on another platform. Each block’s tolerance is derived from a
  measurement that is recorded next to it, including two that came out
  differently from what was expected: recovery improves with the sample
  length as a trend and not monotonically, and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  `phi` cannot be compared with the simulated value at all, because it
  is reported in the unrotated space
  ([\#122](https://github.com/PhilippKronenberg/mfbdfm/issues/122)).

- The default suite gained the scale checks that the extended suite did
  not need to own: fitted values and nowcasts come back on each input
  series’ own scale, measured at each series’ own observation frequency,
  and the prepared data is invariant to an affine change of units in any
  input, with the units living entirely in the inventory that
  de-standardises the output again. This is the bug class behind
  [\#92](https://github.com/PhilippKronenberg/mfbdfm/issues/92) and the
  un-standardisation slip in the vendored benchmark
  ([\#122](https://github.com/PhilippKronenberg/mfbdfm/issues/122)).

- The applied vignette is now **precomputed** (the rOpenSci `.Rmd.orig`
  pattern): `vignettes/mfbdfm.Rmd.orig` is the source to edit,
  `Rscript vignettes/precompile.R` knits it into the committed
  `vignettes/mfbdfm.Rmd` with output and figures baked in, and neither
  `R CMD check` nor pkgdown re-runs the fits.
  ([`vignette("methodology")`](https://philippkronenberg.github.io/mfbdfm/articles/methodology.md)
  fits nothing and stays an ordinary vignette.) The
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)/[`run_ar()`](https://philippkronenberg.github.io/mfbdfm/reference/run_ar.md)
  pipeline that was `eval = FALSE` now shows real fitted output, and the
  chains are 2000 draws after 500 burn-in rather than the 200/50 chosen
  to keep a live build fast. The
  [`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md)
  line that referenced objects it never created is gone: a
  Diebold-Mariano test needs a vector of *real-time* errors, and the
  in-sample WAI nowcast error is ~1e-16 by construction of the
  anchoring, so the vignette shows that identity instead and says why
  the published comparison has to be real-time
  ([\#98](https://github.com/PhilippKronenberg/mfbdfm/issues/98)).

- Degenerate-but-well-formed input series are handled at both model
  entry points instead of failing deep inside the sampler
  ([\#121](https://github.com/PhilippKronenberg/mfbdfm/issues/121)).
  Every series is standardized by its own standard deviation before it
  enters the model, so a **constant** series (including one with a
  single non-missing observation) and an **all-missing** series divide
  by zero or by `NA`; both are now dropped before fitting, with one
  warning naming every series dropped and carrying the condition class
  `mfbdfm_warning_dropped_series` (muffleable like the rest of the
  family – see
  [`?dfm_control`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)).
  A degenerate `target` cannot be dropped, since the factor is anchored
  to it, so that errors instead; `q` is re-checked against the series
  that survive the screen. A **zero-length** series and one whose
  storage mode is not numeric (a character or complex `ts` is still a
  valid `ts`) are errors naming the series, rather than the misleading
  “not a `ts` object” that
  [`stats::is.ts()`](https://rdrr.io/r/stats/ts.html)’s own length test
  produced. The screen lives in `R/validate.R`, so
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  behave identically. More series than time periods is explicitly *not*
  degenerate and both entry points fit such a panel; there are now tests
  for that, and for the headline return components of both fit classes
  being free of `NA`/`NaN`/`Inf`. The measured seed-to-seed and
  double-eps-noise agreement of both models is written into
  [`?ind_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)/[`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  and asserted against in the extended test suite
  (`MFBDFM_EXTENDED_TESTS=true`), as a quantified tolerance rather than
  a claim of no difference.

- The vignette is split in two by audience.
  [`vignette("mfbdfm")`](https://philippkronenberg.github.io/mfbdfm/articles/mfbdfm.md)
  is now purely applied - data in, fit, inspect, nowcast - and states no
  model equations; the measurement and state equations, the
  mixed-frequency aggregation weights, the estimation blocks and the
  identification of each of the two models move to a new
  [`vignette("methodology")`](https://philippkronenberg.github.io/mfbdfm/articles/methodology.md),
  which fits nothing and so costs nothing to build. The applied vignette
  gained sections it did not have (the standard extractors, nowcast
  uncertainty, the mixed-frequency and
  `stochastic_volatility`/`serial_correlation` options, and a pointer to
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)),
  and lost its one dead `eval = FALSE` model fit: it now fits an
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  object (`mfbdfm_example_data`) rather than showing that entry point as
  unexecuted code. The glossary, plot views, nowcast accessor and
  factor-count selection added to it alongside are kept, in the applied
  vignette’s order. Both vignettes are in the pkgdown article index
  ([\#106](https://github.com/PhilippKronenberg/mfbdfm/issues/106)).

- Documentation gaps found by a self-audit against the [rOpenSci
  Statistical Software
  standards](https://stats-devguide.ropensci.org/standards.html)
  (General, Bayesian, and Time Series categories) are closed. The audit
  itself is recorded on issue
  [\#107](https://github.com/PhilippKronenberg/mfbdfm/issues/107); it
  was done without adopting the `srr` package, so no standards tags
  appear in the source. Concretely
  ([\#107](https://github.com/PhilippKronenberg/mfbdfm/issues/107)):

  - **Algorithm status (G1.1).**
    [`?mfbdfm`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm-package.md)
    and the README now state plainly that the samplers are neither novel
    algorithms nor an improvement on an existing R implementation: they
    are the first *packaged* R implementation of two published
    estimators that previously existed only as unpackaged replication
    scripts, with each constituent method cited to its own source.
  - **Life cycle statement (G1.2).** A lifecycle badge in the README,
    plus a `Life cycle` section in
    [`?mfbdfm`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm-package.md):
    results are stable and guarded by `dev/baseline.R`, but the
    user-facing API is not frozen before 1.0.0.
  - **Terminology (G1.3).**
    [`vignette("mfbdfm")`](https://philippkronenberg.github.io/mfbdfm/articles/mfbdfm.md)
    gains a Glossary defining the model, estimation and output
    vocabulary the documentation assumes - factor, loading,
    identification, anchoring, data augmentation, quasi-differencing,
    stochastic volatility, burn-in, thinning, nowcast versus backcast,
    vintage, and the rest. It also records that the package deliberately
    does not use the word “hyperparameter” (BS1.0), and what it says
    instead.
  - **Internal documentation (G1.4a).** The eight internal functions
    that carried plain `#` comments rather than roxygen - one in
    `analytics-config.R` and seven in `web-export.R` - are documented in
    roxygen with `@noRd`, so every function in `R/` is now documented.

  Gaps that are not documentation-only were opened as their own issues
  rather than fixed here; they are listed in the audit comment on
  [\#107](https://github.com/PhilippKronenberg/mfbdfm/issues/107).

- New shipped dataset `mfbdfm_example_data`: eight series — the
  quarterly GDP target plus seven indicators covering all three modelled
  frequencies (4, 12,

  48. and both aggregation types — windowed to 2015 and shipped as a
      ready
      [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
      object, 17 KB as `.rda`. It exists because neither previous
      dataset made a self-contained example easy: `data_ch_dataset`
      carries no GDP target at all, and `data_ch_dataset_test` needed a
      three-line `lapply(..., window, start = )` prelude plus an
      explicit `target =` before anything could be fitted. Now
      `ind_dfm(mfbdfm_example_data)` is the whole call — the target
      comes off the object. The examples for
      [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
      [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
      both method topics,
      [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md),
      [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md),
      [`extract_wai_data()`](https://philippkronenberg.github.io/mfbdfm/reference/extract_wai_data.md)
      and
      [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md),
      plus the vignette’s and README’s fitting demos, are switched to
      it; the real-time and frequency-utility examples stay on
      `data_ch_dataset_test`, which is what they are actually about. The
      GDP target is **pinned to the 2026.167 vintage** so the dataset
      does not shift when a newer vintage is appended to
      `inst/extdata/realtime_gdp.csv`; `data-raw/example_data.R`
      rebuilds it. Fit on the same 2015– window, the eight series give a
      factor of essentially the same scale as all 46 (sd 8.0 against
      8.6) and a comparable activity index (99.7–122.9 against
      98.8–121.1), so it is a small dataset rather than a toy one. Not
      for real-time evaluation — one baked-in vintage is the wrong thing
      there
      ([\#105](https://github.com/PhilippKronenberg/mfbdfm/issues/105)).

- **[`plot()`](https://rdrr.io/r/graphics/plot.default.html) on a fit
  now returns a ggplot object rather than its input, and takes a `type`
  argument selecting one of six views.** This is a user-visible change
  to the return value: `plot(fit)` still draws at the console, because
  the returned object auto-prints, but code that relied on the old
  `invisible(x)` return will see a `ggplot` instead, and code that
  expected base graphics (adding to the plot with
  [`lines()`](https://rdrr.io/r/graphics/lines.html), say) has to add a
  ggplot layer instead. In exchange every view can be modified before
  printing, and [`plot()`](https://rdrr.io/r/graphics/plot.default.html)
  no longer touches the caller’s
  [`par()`](https://rdrr.io/r/graphics/par.html) at all. The views are
  `"factor"` (the default, the previous behaviour), `"nowcast"` (the
  target’s nowcast overlaid with its observed values), `"loadings"`,
  `"residuals"`, `"volatility"` (the posterior mean `exp(h)`) and
  `"fit"` (observed against the common component). `"residuals"` and
  `"fit"` are built on the **common component** – loadings times
  factors, temporally aggregated, as in the
  [`summary()`](https://rdrr.io/r/base/summary.html) R-squared – not on
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html): the
  augmented data
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) returns is
  pinned to the observations, so residuals against it are `1e-5` noise
  and an observed-versus-fitted plot of it would be the data drawn
  twice. They take a `series` argument, and `"factor"`/`"nowcast"` a
  `level` one; an unknown `type` is an error naming the valid ones. Both
  fit classes get the identical set, per the parity rule. `autoplot()`
  is registered as an alias on both. The `"loadings"` view draws the 95%
  posterior interval from
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md).
  `type = "volatility"` on a fit with `stochastic_volatility = FALSE`
  reports the constant in a message and returns `NULL` invisibly rather
  than drawing a flat line. One shared palette, theme and credible-band
  layer (`R/plots.R`) back every view, and are what later plot methods
  should build on
  ([\#112](https://github.com/PhilippKronenberg/mfbdfm/issues/112)).

- New
  [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md),
  which computes the Bai & Ng (2002) information criteria IC1/IC2/IC3
  and answers the question
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  `q` argument poses and the model itself gives no guidance on. It takes
  the same data specification as the models
  ([`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  object or `flows`/`stocks`) and returns an object with
  [`print()`](https://rdrr.io/r/base/print.html),
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html) and
  [`screeplot()`](https://rdrr.io/r/stats/screeplot.html) methods. The
  criteria are defined for a balanced single-frequency panel, so the
  reduction to one is explicit and reported: only the highest-frequency
  block is used (the lower-frequency series are observed on too few
  periods for an imputation rule not to drive the answer), missing
  values are dropped listwise or interpolated (`na_action`), and the
  retained block is re-standardized. They are **frequentist,
  principal-component criteria informing a Bayesian, rotation-identified
  model** –
  [`?select_factors`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  says so plainly, and [`print()`](https://rdrr.io/r/base/print.html)
  shows all three criteria rather than one number, because they can and
  do disagree
  ([\#100](https://github.com/PhilippKronenberg/mfbdfm/issues/100)).

- [`screeplot()`](https://rdrr.io/r/stats/screeplot.html) on a
  `fcast_dfm` fit shows the share of the standardized panel’s variance
  explained by each rotated factor, from the posterior mean loadings and
  factors. Rotated factors are not ordered by variance the way principal
  components are, so the bars are sorted and labelled by their position
  in the fit. [`screeplot()`](https://rdrr.io/r/stats/screeplot.html) on
  an `ind_dfm` fit is an **error** that points to
  [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md):
  that model has exactly one factor by construction, so a single-bar
  plot would imply a choice it does not offer
  ([\#100](https://github.com/PhilippKronenberg/mfbdfm/issues/100)).

- [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  gains `fill`, the value written into unobserved cells. The default `0`
  is unchanged and is what the samplers expect; `fill = NA` keeps the
  missingness mask, which
  [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  needs and no model fit does
  ([\#100](https://github.com/PhilippKronenberg/mfbdfm/issues/100)).

- New
  [`mfbdfm_contributions()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_contributions.md)
  answers “which series drive the factor, and by how much, in each
  period?” for both fit classes, with
  [`print()`](https://rdrr.io/r/base/print.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) and
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html) methods. It
  is **not** “loading × standardised series” — that product is the
  series’ reconstruction *from* the factor, the reverse direction, and
  with missing data, mixed-frequency aggregation and serially correlated
  measurement errors it does not add up to the factor at all. What does
  add up is the smoother: conditional on the posterior mean parameters,
  `E[f | y, θ] = W y` is linear in the observed data, so grouping the
  columns of `W` by series (or by a group of series, via `by = "group"`)
  partitions the factor exactly, and an observation carries weight in
  periods in which its series was not observed. `W` is never formed — it
  has one column per observation, tens of gigabytes at the WAI’s
  dimensions — the group aggregation is pushed inside the sparse solve
  instead, leaving one solve against a few dozen right-hand sides.
  Contributions to the `target`’s nowcast are carried through the
  target’s loading and the distributed-lag aggregation, and split into
  `systematic` and `idiosyncratic`. Everything is on the standardised,
  non-annualised scale the sampler works on, the scale on which the
  decomposition is linear. The gap between `E[f | y, θ̂]` and the MCMC
  posterior mean factor is reported as an explicit `residual` column
  rather than hidden: it is parameter uncertainty, and on a short chain
  over a couple of years it is not small. The joint precision is now
  built once, by an internal `dfm_joint_precision()` shared with
  [`logLik()`](https://rdrr.io/r/stats/logLik.html) (whose values are
  bit-identical) and available for the news decomposition of
  [\#101](https://github.com/PhilippKronenberg/mfbdfm/issues/101).
  Sampling is untouched
  ([\#109](https://github.com/PhilippKronenberg/mfbdfm/issues/109)).

- **Table-ready summaries of a fit, with posterior uncertainty.** Three
  new exports return plain tidy data frames for both fit classes:
  [`mfbdfm_table_loadings()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_loadings.md)
  (series, type, frequency, factor, posterior mean, sd and 95%
  interval),
  [`mfbdfm_table_parameters()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_parameters.md)
  (every parameter block — `phi`, `sigma`, `rho`, and the volatility
  parameter) and
  [`mfbdfm_table_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_table_nowcast.md)
  (time, observed, nowcast, sd, interval). Each takes
  `format = c("data.frame", "latex", "html", "markdown")`, rendered
  through the also-exported
  [`mfbdfm_kable()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_kable.md);
  the data frame is the primary output and is left **unrounded**,
  `digits` affecting the rendered formats only. Reporting uncertainty
  needed something the fits did not store — they kept posterior *means*
  only — so both entry points now summarise the parameter blocks at fit
  time into a new `$pars_dist` component holding the posterior `sd` and
  the 2.5%/97.5% quantiles. That is a few numbers per parameter rather
  than the whole chain, consumes no RNG, and changes no existing
  computation: `baseline_run()` is
  [`identical()`](https://rdrr.io/r/base/identical.html) before and
  after. The posterior *mean* is deliberately **not** duplicated into
  `$pars_dist`, so a table cannot disagree with
  [`coef()`](https://rdrr.io/r/stats/coef.html) in the last bit
  ([\#113](https://github.com/PhilippKronenberg/mfbdfm/issues/113)).

  Two columns mark what is not an estimate. `fixed` flags an imposed
  value —
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)’s
  loading on `target`, pinned at one by the identifying restriction, and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  factor innovation variance with `stochastic_volatility = FALSE`, fixed
  at one because it carries the identification there. `structural` flags
  a value that *was* drawn but under a prior that is the model’s
  identification rather than a tuning knob — the target’s own `sigma`
  and `rho` in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  the same two
  [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  calls structural. Two blocks are **absent rather than filled in**:
  `omega` for a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit, because it is drawn there but never packed into the retained draw
  vector, and `omega` with `stochastic_volatility = FALSE`, where the
  sampler never draws it and reporting its untouched start value would
  be a silent wrong answer — `factor_var` is reported instead.

- [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) and
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) gain
  `scale = c("standardized", "original")` on both fit classes. The
  default and the NA-masking of unobserved periods are unchanged;
  `"original"` puts each column back in its own units, inverting
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)’s
  `(x - mean)/sd`. Residuals rescale by the standard deviation only, the
  series mean cancelling in a difference
  ([\#113](https://github.com/PhilippKronenberg/mfbdfm/issues/113)).

- [`summary()`](https://rdrr.io/r/base/summary.html) now carries
  `loadings_table` and `parameters_table` and its
  [`print()`](https://rdrr.io/r/base/print.html) method prints from
  them, so a printed summary and a tabulated one cannot report different
  numbers. The existing `$loadings`/`$phi`/`$sigma`/ `$rho` fields are
  kept. One visible change: the printed measurement-error block is the
  **variance** `sigma` with its interval, where it used to be the square
  root of the mean — printing
  [`sqrt()`](https://rdrr.io/r/base/MathFun.html) of a tabulated value
  is exactly the disagreement this was meant to remove
  ([\#113](https://github.com/PhilippKronenberg/mfbdfm/issues/113)).

- [`summary()`](https://rdrr.io/r/base/summary.html) on either fit class
  now reports a **per-series R-squared**, so the question “which of my
  series does the factor actually explain?” has an answer in the fit
  object (`$r_squared`: `series`, `freq`, `n_obs`, `r_squared`, sorted
  best-first). It is `1 - Var(residual)/Var(observed)` over the periods
  where each series was observed, with the fitted value taken to be the
  **common component** - loadings times factors, temporally aggregated -
  so it measures what the factor explains rather than the idiosyncratic
  AR part. Deliberately not computed from
  [`residuals()`](https://rdrr.io/r/stats/residuals.html):
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html) is the
  augmented dataset, whose observed entries the sampler pins to the
  observed values with a 1e-9 measurement prior, so every R-squared
  derived from it would be ~1. Read the ranking across series rather
  than the level - the common component is built from posterior *mean*
  parameters, and in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  the factor’s scale is pinned to the target, which caps how much of a
  high-frequency series it can account for.
  [`print()`](https://rdrr.io/r/base/print.html) flags the target’s own
  ~1 as identification rather than a finding
  ([\#99](https://github.com/PhilippKronenberg/mfbdfm/issues/99)).

- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  gains a `$factor_std` component: the posterior mean factor on the
  model’s own standardized scale, over the `2*(k - 1)` latent periods
  the distributed-lag aggregation reaches back into as well as the
  sample. This is the quantity the observation equation multiplies by
  the loadings, and it is not recoverable from `$factor`, which is
  de-standardized and annualized through a convex transform.
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  already returns exactly this as its `$factor`
  ([\#99](https://github.com/PhilippKronenberg/mfbdfm/issues/99)).

- New
  [`mfbdfm_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_nowcast.md),
  an exported generic with methods for both fit classes, returns the
  stored nowcasts of the target series as a data frame of `time`,
  `nowcast`, `sd` and `level` credible bounds; `last = TRUE` returns
  only the most recent period. Previously the nowcasts were reachable
  only as `fit$nowcast`/`fit$nowcast_var` or through
  [`retrieve_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/retrieve_nowcast.md),
  which takes a `model` string, returns a single value and is really a
  helper for the
  [`run_ar()`](https://philippkronenberg.github.io/mfbdfm/reference/run_ar.md)/[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  backcast workflow. Those two are unchanged and keep serving the AR
  benchmark. There is still **no**
  [`predict()`](https://rdrr.io/r/stats/predict.html) method, for the
  reason recorded in
  [`?ind_dfm_methods`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md):
  the nowcasts are computed while the model is fitted, so a
  [`predict()`](https://rdrr.io/r/stats/predict.html) returning stored
  values would advertise a capability the model does not have
  ([\#104](https://github.com/PhilippKronenberg/mfbdfm/issues/104)).

- Input series that are near-perfectly correlated are now flagged before
  the fit instead of after.
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  warn, with condition class `mfbdfm_warning_collinear`, and
  [`print()`](https://rdrr.io/r/base/print.html) on an `mfbdfm_data`
  object lists the pairs. The statistic is the correlation of each pair
  on its *overlapping observed span*, flagged at `|r| > 0.99` and
  skipped below 24 overlapping observations — a correlation over the
  prepared matrix would not do, since the zeros there encode missing. It
  is deliberately a warning and not an error: a factor model does not
  break on collinear inputs, it splits the shared loading between the
  duplicates, so the signal is silently overweighted and no later
  diagnostic catches it. Which series to drop is a question about the
  data, so the warning names the pair and leaves the choice to the
  caller
  ([\#120](https://github.com/PhilippKronenberg/mfbdfm/issues/120)).

- [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  gains `verbose`, which turns the samplers quiet. Both models honour
  it, and it silences the
  [`utils::txtProgressBar`](https://rdrr.io/r/utils/txtProgressBar.html)
  as well as the progress
  [`message()`](https://rdrr.io/r/base/message.html)s — the bar writes
  with [`cat()`](https://rdrr.io/r/base/cat.html), so
  [`suppressMessages()`](https://rdrr.io/r/base/message.html) never
  reached it and a scripted or parallel sweep had no way to run quietly
  at all
  ([\#118](https://github.com/PhilippKronenberg/mfbdfm/issues/118)).

- The warnings a fit can raise repeatedly over a sweep now carry
  condition classes, so one kind can be muffled without hiding the rest:
  `mfbdfm_warning_rho_fallback`, `mfbdfm_warning_rotation_cap` and
  `mfbdfm_warning_fit_failed`, all inheriting from `mfbdfm_warning`.
  [`?dfm_control`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  documents the
  [`withCallingHandlers()`](https://rdrr.io/r/base/conditions.html)
  idiom. The rho stationarity-screen fallback did not warn at all before
  this — it had a commented-out
  [`print()`](https://rdrr.io/r/base/print.html) where the substitution
  happens — so it is a **new** warning, raised once per fit with a count
  rather than once per series per MCMC draw
  ([\#118](https://github.com/PhilippKronenberg/mfbdfm/issues/118)).

- [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)
  gains `on_error`. The default `"stop"` is unchanged; with `"warn"`, a
  vintage whose fit fails becomes a warning naming the vintage and
  returns `NULL`, so an expanding-window loop does not discard the
  vintages it has already estimated
  ([\#118](https://github.com/PhilippKronenberg/mfbdfm/issues/118)).

- Both fit classes gain a
  [`logLik()`](https://rdrr.io/r/stats/logLik.html) method, so
  [`AIC()`](https://rdrr.io/r/stats/AIC.html) and
  [`BIC()`](https://rdrr.io/r/stats/AIC.html) work on them. Neither
  sampler computes a likelihood and there is no Kalman filter in the
  package, so the quantity had to be *defined*: it is the Gaussian log
  density of the **observed** entries of the prepared data, at the
  posterior mean parameters and volatility path, with the factors and
  the unobserved entries marginalised out. It is computed exactly from
  the stacked Gaussian form the samplers already use — the factor prior
  precision from `draw_factors()` and the quasi-differenced measurement
  block from `draw_augmented_data()` — rather than by adding a filter,
  and it agrees with a dense brute-force evaluation to ~3e-12. Missing
  observations are encoded as `0` in the prepared data and are excluded,
  the same caveat that makes
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) return `NA`
  there; `nobs` counts genuinely observed values only.
  **[`AIC()`](https://rdrr.io/r/stats/AIC.html)/[`BIC()`](https://rdrr.io/r/stats/AIC.html)
  are approximate for this model class** — the value is a plug-in
  likelihood at one parameter value rather than a posterior quantity, it
  conditions on the volatility path rather than integrating over it, and
  `df` is a raw parameter count that ignores the shrinkage the
  (structural) priors impose.
  [`?ind_dfm_methods`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm_methods.md)
  says so plainly; prefer DIC or WAIC when the posterior matters.
  Sampling is untouched
  ([\#97](https://github.com/PhilippKronenberg/mfbdfm/issues/97)).

- [`extract_wai_data()`](https://philippkronenberg.github.io/mfbdfm/reference/extract_wai_data.md)
  compounds the level index with `(1 + gr)` rather than `exp(gr)`. `gr`
  is already a net per-period rate, so the gross growth factor is
  `1 + gr`; `exp(x) > 1 + x` for every `x != 0`, which made the error
  one-signed - it could only push the level up - and it compounded. Its
  size is ~`gr^2/2` per period, so it was invisible in normal times and
  not invisible when the weekly factor swings by tens of percent:
  `sum(gr^2/2)` over 2020 alone was 0.00078 against 0.00044 for all 35
  other years combined, and the index stepped ~0.08 index points above
  published GDP during 2020 and never came back. **This changes
  `tab_gr_lv`, `tab_gr_lv_full` and `tab_wai_yoy`, and any plot built on
  them, by up to ~0.1 index points.** Nowcast-based results are
  untouched - the nowcast path never goes through this cumulation, which
  is why the paper’s replication never showed it
  ([\#92](https://github.com/PhilippKronenberg/mfbdfm/issues/92)).

- The same slip is corrected in four further places found by sweeping
  the codebase for it:
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)’s
  returned `$index` (`exp(cumsum(f))` where `f` is a net rate, so
  `cumprod(1 + f)`), and three loops in the analysis scripts - the WAI
  level index in `analytics_data.R` and `analytics_out-of-sample.R`, and
  the historical GDP level path in `analytics_data.R`. The GDP one bites
  hardest per period, being a quarterly rate: `gr^2/2` for 2020Q4 alone
  is 0.002. Two cumulations in that same file were already correct,
  which is what marks the others as slips rather than a convention
  ([\#92](https://github.com/PhilippKronenberg/mfbdfm/issues/92)).

- [`aggregate_predictor_to_quarterly()`](https://philippkronenberg.github.io/mfbdfm/reference/aggregate_predictor_to_quarterly.md)
  no longer defaults `method` to `"cut_off"`, a value no branch
  implements - calling the function with its own default always errored,
  and the error message named `'cut_off'` as valid while omitting
  `'last_month'`, which is. `method` is now required, validated before
  the legacy `"AR"`-name dispatch so the requirement holds on every
  path. The only production caller already passed it explicitly
  ([\#91](https://github.com/PhilippKronenberg/mfbdfm/issues/91)).

- [`aggregate_predictor_to_quarterly()`](https://philippkronenberg.github.io/mfbdfm/reference/aggregate_predictor_to_quarterly.md)
  also requires `cut_off_month_pos` for the `"last_month"` and `"last"`
  methods. Left `NULL`, it reached `month %% 3 == (NULL %% 3)`, which is
  `logical(0)`, so [`filter()`](https://rdrr.io/r/stats/filter.html)
  dropped every row and the function returned an empty frame instead of
  complaining
  ([\#91](https://github.com/PhilippKronenberg/mfbdfm/issues/91)).

- [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md)
  gains `wai_qoq_q` and `wai_yoy_q`: the WAI aggregated to quarterly
  frequency the way GDP is actually measured. Quarterly GDP is a
  *flow* - the quarter’s average activity - so the like-for-like
  aggregate is the quarterly mean of the level index, with growth taken
  between those means. Compared that way the WAI matches published GDP
  at a correlation of 1.000 and an RMSE of 0.04pp over 143 quarters;
  compared against quarter *endpoints* it appears to miss 2020Q2
  entirely, because activity collapsed and recovered inside that
  quarter.

- New
  [`gdp_web_series()`](https://philippkronenberg.github.io/mfbdfm/reference/gdp_web_series.md),
  which returns published GDP as annualised QoQ growth, YoY growth and a
  level index rebased to 2019Q4 = 100 - the same three measures as the
  exported WAI series and on the same scale, so they share an axis. The
  conversion lives in one tested place because doing it by hand is what
  produced two bugs: raw log differences plotted against annualised
  percentages (wrong by a factor of ~400), and
  [`as.numeric()`](https://rdrr.io/r/base/numeric.html) on a `Date`
  (days since 1970, so no GDP point matched any week)
  ([\#76](https://github.com/PhilippKronenberg/mfbdfm/issues/76)).

- [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  gains `output_type = "level"`, validates `output_type` with
  [`match.arg()`](https://rdrr.io/r/base/match.arg.html), and takes
  `start_date`/`end_date`. An unmatched `output_type` used to fall
  through both branches and return the untransformed levels *silently*,
  so a typo produced levels labelled as growth. The levels are a
  documented option now rather than an accident
  ([\#76](https://github.com/PhilippKronenberg/mfbdfm/issues/76)).

- [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  no longer hard-codes a `2025-12-31` upper bound. It removed nothing
  while the shipped vintage files ended in 2025, and would have silently
  truncated the newest quarter the moment a 2026 vintage arrived -
  exactly when a live indicator needs it
  ([\#76](https://github.com/PhilippKronenberg/mfbdfm/issues/76)).

- [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md)
  accepts a `gdp` frame carrying any of `qoq`, `yoy` and `index` and
  writes `gdp_qoq`, `gdp_yoy` and `gdp_index` accordingly, so official
  GDP can be shown against all three WAI views. The older `time`/`value`
  shape still works and still lands in `gdp_qoq`
  ([\#76](https://github.com/PhilippKronenberg/mfbdfm/issues/76)).

- New
  [`export_wai_web()`](https://philippkronenberg.github.io/mfbdfm/reference/export_wai_web.md),
  which turns a saved WAI fit into the wide `wai_data.csv` and
  `wai_meta.json` pair consumed by the public dashboard. The CSV
  contract (column names and order, empty string for missing, ISO dates,
  LF endings) is the whole interface to the front end, and is what the
  new tests pin down
  ([\#71](https://github.com/PhilippKronenberg/mfbdfm/issues/71)).

- [`extract_wai_data()`](https://philippkronenberg.github.io/mfbdfm/reference/extract_wai_data.md)
  no longer dates the level index against a hard-coded 1990-2025 weekly
  grid. `zoo()` silently recycles its data to the length of `order.by`,
  so any fit shorter than that grid had its index wrapped around and
  re-dated, and the level bounds were computed from the wrong values.
  The grid now comes from the fit. The bounds were never returned, so no
  previously returned table changes; they are returned now, as
  `tab_gr_lv_full`
  ([\#71](https://github.com/PhilippKronenberg/mfbdfm/issues/71)).

- [`extract_wai_data()`](https://philippkronenberg.github.io/mfbdfm/reference/extract_wai_data.md)
  warns and rebases to the first observation when the fit does not span
  the 2019Q4 base window, instead of silently returning a level index of
  all `NaN` - which is what this function’s own documented example,
  fitting from 2021, had been producing
  ([\#71](https://github.com/PhilippKronenberg/mfbdfm/issues/71)).

## mfbdfm 0.1.0

First functional version of the package, converting the WAI research
code into a proper R package
([\#9](https://github.com/PhilippKronenberg/mfbdfm/issues/9)-#19). The
package (and repo) were renamed from `waiind` to `mfbdfm` before
release, since the underlying model is a general mixed-frequency
Bayesian dynamic factor model and WAI is one application of it
([\#37](https://github.com/PhilippKronenberg/mfbdfm/issues/37)).

### Breaking changes

- `hfdfm()` is renamed
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  and its S3 class with it. There is no deprecated alias: calls to
  `hfdfm()` will fail with “could not find function”
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).
- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  no longer takes a `q` argument. It was accepted and silently ignored,
  so `hfdfm(q = 2)` returned a one-factor model without complaint. Use
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  for multi-factor estimation
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).
- Both fit classes now agree on their data components: `$data` is the
  prepared (standardized) matrix and `$data_raw` the series as supplied.
  Previously `$data` meant the prepared matrix for
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  but the raw input list for
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  so the same expression returned unrelated things – e.g.
  `length(fit$data)` gave 1250 for one and 5 for the other, with no
  error.
  **[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  is unaffected**; for
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
  `$data` changes meaning and `$data_missings` is renamed to `$data`
  ([\#50](https://github.com/PhilippKronenberg/mfbdfm/issues/50)).

### New features

- [`mfbdfm_example_inputs()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_example_inputs.md)
  builds the synthetic `inputs` bundle the analytics table builders
  expect. Their examples were previously `\dontrun{}` sketches referring
  to objects that did not exist, so `R CMD check` never executed them;
  nine topics now run and are checked. The test suite uses the same
  fixture, so the examples and the tests cannot drift onto different
  input shapes
  ([\#20](https://github.com/PhilippKronenberg/mfbdfm/issues/20)).

- [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md)
  bundles the numerical and algorithmic settings that were previously
  hard-coded inside the samplers, as an **optional** `control` argument
  on both entry points – omit it and the published behaviour is
  reproduced exactly (verified: all four `dev/baseline.rds`
  configurations identical). Covers the rotation stopping rule, the
  stationarity screen on the measurement-error autocorrelations, the
  caps on `phi`/`sigma`/`omega`, and two numerical guards.
  `dfm_control("fcast_dfm", strict = TRUE)` switches the rotation to the
  algorithm as published in the online appendix to Eckert et al.

  2025. – the **sum** of squared deviations rather than the mean
        ([\#46](https://github.com/PhilippKronenberg/mfbdfm/issues/46)).

- The rotation’s iteration caps are now finite by construction. `Inf` is
  refused: an unbounded loop has no termination guarantee. The defaults
  are safety valves rather than targets – measured convergence is 5-7
  iterations at roughly an order of magnitude per iteration, against a
  strict cap of 100. `initialize_theta_star_fcast()`, which previously
  had **no cap at all**, now has one
  ([\#46](https://github.com/PhilippKronenberg/mfbdfm/issues/46)).

- [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  sampler is now validated by simulation recovery. Data generated from a
  known `q`-factor process is recovered at the trace R-squared values
  published for this model (Eckert et al. 2025, Table 1), with the
  paper’s figure inside the 95% interval of the Monte Carlo mean in all
  three cells – 0.717 vs 0.68, 0.856 vs 0.84, and 0.408 vs 0.39 for the
  misspecified cell that serves as a negative control. Tooling and the
  committed result snapshot are in `dev/mc_recovery.R` and
  `dev/mc_results.rds`;
  [`?fcast_dfm`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  Maturity section is updated to say what is and is not established,
  since the rotation-invariant metric cannot validate the post-hoc
  rotation
  ([\#52](https://github.com/PhilippKronenberg/mfbdfm/issues/52)).

- [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  assembles the model input from a long or wide data frame, an `mts`, or
  a named list of `ts`, and can be passed straight to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  or
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  as the first argument (`flows`/`stocks` keep working unchanged). Its
  real purpose is to make the flow/stock classification inspectable:
  previously a series’ type was expressed by *which argument it was
  passed in*, so there was nowhere to check it, and misclassifying a
  lower-frequency series silently changed its temporal aggregation
  weights (a monthly series gets 7 nonzero lags as a flow against 4 as a
  stock; quarterly, 23 against 12).
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  requires `type` for exactly the series where it can change the answer
  – those below the highest frequency, since at the highest frequency
  the two sets of weights are provably identical – and
  [`print()`](https://rdrr.io/r/base/print.html) shows the resolved
  classification and frequencies before you commit to a run that takes
  minutes to hours
  ([\#56](https://github.com/PhilippKronenberg/mfbdfm/issues/56)).

- [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  also puts weekly (52) and daily (365) series onto the
  48-periods-per-year grid the models are built on, using
  [`daily2weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/daily2weekly.md).
  This is not cosmetic:
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  matches observations onto a `1/max(freq)` grid by an exact join, and a
  frequency-52 series raises `max(freq)` so that shifted *monthly*
  observations no longer land on it. On a 20-quarter / 60-month /
  260-week panel the monthly series retained only 20 of its 60
  observations, with no error or warning. The conversion is reported by
  [`message()`](https://rdrr.io/r/base/message.html), shown by
  [`print()`](https://rdrr.io/r/base/print.html), and recorded in
  `meta$frequency_in`
  ([\#56](https://github.com/PhilippKronenberg/mfbdfm/issues/56)).
  Weekly series go **via daily**: since 48 does not divide 52, mapping
  weekly points straight onto the grid gives each slot one or two of
  them – a nearest-point pick that leaves occasional empty slots and a
  few slots a year blending two weeks while the rest blend one.
  Expanding to daily first gives every slot 6-8 days and makes its value
  an overlap-weighted blend. On a linear ramp the direct route steps
  `1.5, 1.5, 1, 1, ...` against a correct constant rate of
  `52/48 = 1.083`; via daily the worst deviation falls from 0.42 to 0.18
  and the median from 0.08 to 0.04.

- [`daily2weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/daily2weekly.md)
  gains a `FUN` argument (default `mean`, so existing calls are
  unaffected) selecting how observations sharing a 48-week slot are
  combined.

- [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  estimates the multi-factor mixed-frequency dynamic factor model of
  Eckert, Kronenberg, Mikosch & Neuwirth (2025), with post-hoc rotation
  and varimax identification. This is a **different model** from
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  not a multi-factor setting of it – the two differ in identification,
  priors and how the VAR coefficients are drawn, so `fcast_dfm(q = 1)`
  is not
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).
  Marked experimental until validated by simulation recovery
  ([\#45](https://github.com/PhilippKronenberg/mfbdfm/issues/45)).

- [`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)
  makes the priors a first-class, inspectable object with a
  [`print()`](https://rdrr.io/r/base/print.html) method, and
  distinguishes the priors that carry each model’s identification from
  those that are genuinely tunable. `type` moves only the latter;
  overriding a structural prior warns
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).

- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  and
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  now honour `stochastic_volatility` and `serial_correlation`. In
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  these were previously accepted and ignored. Note
  `stochastic_volatility = FALSE` means something different in each
  model, because they pin the factor scale in different places: an
  estimated constant variance in
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  a variance fixed at one in
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).

- Both fit classes support
  [`print()`](https://rdrr.io/r/base/print.html),
  [`summary()`](https://rdrr.io/r/base/summary.html),
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html),
  [`coef()`](https://rdrr.io/r/stats/coef.html),
  [`fitted()`](https://rdrr.io/r/stats/fitted.values.html),
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) and
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html).
  [`residuals()`](https://rdrr.io/r/stats/residuals.html) returns `NA`
  for unobserved periods rather than differencing against the zeros that
  encode missingness. There is deliberately no
  [`predict()`](https://rdrr.io/r/stats/predict.html) method
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).

- Exported functions validate their inputs and report the offending
  argument
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).

### Performance

- [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  peak memory drops by about 315 MB at 500 retained draws, with
  bit-identical results. `get_nowcast_fcast()` built a full unpacked
  copy of every retained draw’s augmented-data block, read it once (one
  column per series) and then held it for the rest of the call; it now
  scatters each draw straight into the per-series matrices, indexing
  into the packed vector so no block is unpacked at all. Measured
  full-function peak 1307 MB to 992 MB at `n = 53`, `t = 1535`, `q = 2`,
  500 draws. Verified
  [`identical()`](https://rdrr.io/r/base/identical.html) against the
  previous implementation, and all four `dev/baseline.rds`
  configurations unchanged
  ([\#64](https://github.com/PhilippKronenberg/mfbdfm/issues/64)).

- [`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  estimates the peak memory of a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  fit from the data dimensions and the chain length, and
  [`dfm_workers()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  turns that into a worker count for a parallel sweep. Vintage sweeps
  are memory-bound rather than core-bound, and the failure mode is an
  opaque `CHOLMOD error 'out of memory'` hours into a run, so the worker
  count is now derived rather than guessed. Fitted to six measured fits
  (adjusted R-squared 0.98) and validated against a fit on different
  data and a different code version to within 7%. Worth knowing: peak
  memory is **linear** in the factor count `q`, not quadratic – the
  sparse Cholesky term that would make it quadratic is an order of
  magnitude smaller than the observation matrix’s working set
  ([\#64](https://github.com/PhilippKronenberg/mfbdfm/issues/64)).

- Peak memory during a fit is lower, without changing any result. All
  four `dev/baseline.rds` configurations remain identical after each of
  the changes below
  ([\#64](https://github.com/PhilippKronenberg/mfbdfm/issues/64)):

  - The observation matrix’s sparsity pattern, `Gmat_prealloc`, is built
    directly from index vectors instead of by `rbind`-ing one block per
    period. The old form allocated roughly ten times the size of the
    finished object: at the WAI’s dimensions it took the high-water mark
    from 168 MB to 285 MB to produce a 35 MB matrix, against 117 MB of
    transient allocation now. This cost is *fixed* – it does not scale
    with `length_sample` – so it set the floor under every fit
    regardless of chain length. Measured end to end on a two-factor fit
    with 200 retained draws, peak memory fell from 884 MB to 744 MB.
  - The rotation accumulates its running sums instead of materialising a
    list of per-draw matrices first, and
    [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
    releases the raw draws and the rotation matrices once identification
    is done. Both are bit-identical (`Reduce("+", ...)` sums in the same
    order as the accumulator), but be aware that **neither moved the
    measured peak** on its own – the peak was set elsewhere, by
    `Gmat_prealloc` above.

### Bug fixes

- [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  now forwards `p`, `stochastic_volatility` and `serial_correlation` to
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  instead of hard-coding the first two and ignoring nothing silently but
  documenting `stochastic_volatility` as reaching the model “without
  effect there”, which was false.
  [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)
  had exposed all of these all along, so this closes the last of the
  [\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48) parity
  gaps between the two wrappers. Defaults are unchanged (`p = 1`, both
  flags `TRUE`), so no existing result moves.
- [`output_figure_path()`](https://philippkronenberg.github.io/mfbdfm/reference/output_figure_path.md)
  creates nothing on disk again. It briefly created the directory it was
  handed, on the reasoning that the caller writes to the returned path
  immediately; that turned a path builder into a function with a side
  effect, and a caller passing a relative directory started leaving
  empty directories behind. Directory creation belongs to the two
  functions that actually write,
  [`write_table_output()`](https://philippkronenberg.github.io/mfbdfm/reference/write_table_output.md)
  and
  [`save_result_output()`](https://philippkronenberg.github.io/mfbdfm/reference/save_result_output.md),
  and to the analysis preludes.
- [`wai_sample_config()`](https://philippkronenberg.github.io/mfbdfm/reference/wai_sample_config.md)
  no longer creates its three output directories merely by being called.
  Asking it for a sample-end date used to write to the file system, and
  because its default `output_root` is a relative path, it wrote
  wherever the caller happened to be.
- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  now returns `pars$h` as a `ts` on the factor’s own index, as
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  always has. It was a bare numeric, so the same quantity carried a date
  axis from one entry point and an integer index from the other, and
  windowing it by calendar year silently matched nothing rather than
  erroring. Values are unchanged – this adds the time attribute only
  ([\#67](https://github.com/PhilippKronenberg/mfbdfm/issues/67)).
- [`dfm_memory()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  under-predicted peak memory by 27% at the chain length the sweeps
  actually use, and so
  [`dfm_workers()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md)
  handed out too many workers: 1128 MB estimated against 1538 MB
  measured at 500 retained draws. The cause is that peak memory is
  **convex** in `length_sample` – the peak per MB of retained draws
  rises from 1.35 to 3.94 across the measured range, because which phase
  binds changes with chain length – so the linear fit could not span it,
  and a least-squares line under-predicts exactly where it matters. The
  estimate is now scaled to an **upper bound** over all measured points
  instead of a best fit. This is very likely why the 2019-2020 sweep
  lost two dates to `R_Calloc` out-of-memory
  ([\#64](https://github.com/PhilippKronenberg/mfbdfm/issues/64)).
- [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)’s
  `factor`, `factor_var` and `pars$phi` were computed from a transposed
  VAR coefficient matrix when `q > 1`. The internal packer writes each
  `q x q` block column-major and the unpacker read it back row-major, so
  the two callers of the factor-drawing step disagreed about the
  orientation. **Results change for `q > 1`**; `lambda`, `sigma`, `rho`
  and all nowcasts are unaffected, as is
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
  and `q = 1` was never affected because a 1x1 block is its own
  transpose
  ([\#66](https://github.com/PhilippKronenberg/mfbdfm/issues/66)).
- [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)
  and
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  returned a fit one period short whenever the evaluation date rounded
  down. Dates travel through the workflow rounded to three decimals,
  while the series’ grid points do not: at frequency 48 the last week of
  2021 is 2021.979167, which rounds to 2021.979, and the internal
  `trim_to()` compared exactly and dropped the observation the date
  names. Silent by construction, since `trim_to()` exists so that
  [`window()`](https://rdrr.io/r/stats/window.html)’s “‘end’ value not
  changed” warning does not fire. It affected `$factor` only –
  `$nowcast` is trimmed against the target series, not the date, so
  evaluation results are unchanged. `trim_to()` now carries a tolerance
  of a tenth of a period
  ([\#65](https://github.com/PhilippKronenberg/mfbdfm/issues/65)).
- [`retrieve_nowcast()`](https://philippkronenberg.github.io/mfbdfm/reference/retrieve_nowcast.md)
  and
  [`retrieve_nowcast_var()`](https://philippkronenberg.github.io/mfbdfm/reference/retrieve_nowcast_var.md)
  failed with “object ‘ncst’ not found” for any `model` other than
  `"ar"` or `"wai"`, naming neither the argument nor the expectation.
  Now use [`match.arg()`](https://rdrr.io/r/base/match.arg.html)
  ([\#48](https://github.com/PhilippKronenberg/mfbdfm/issues/48)).
- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)’s
  `pars$h` had a trailing `NA` – it was sliced one element past the end
  of the volatility path – and was shifted one period against `factor`.
  Estimates were unaffected; only the reported value was wrong
  ([\#49](https://github.com/PhilippKronenberg/mfbdfm/issues/49)).
- [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  keeps `zoo::na.trim(is.na = "all")` for both models. The alternative
  used by the reference multi-factor implementation silently dropped the
  most recent low-frequency observation, because it compared pre-shift
  times against a grid where low-frequency observations have been
  shifted to the end of their period
  ([\#45](https://github.com/PhilippKronenberg/mfbdfm/issues/45)).
- The rotation’s two convergence loops disagreed with each other:
  `initialize_theta_star_fcast()` tested the **sum** of squared
  deviations, as the appendix specifies, while the main loop in
  `run_rotation_fcast()` tested the **mean**. The default is unchanged
  for backwards compatibility and is now documented and selectable via
  [`dfm_control()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_control.md).
  Separately, the default cap of 5 iterations was measured to sit
  *exactly* on the observed convergence point, so it can bind and
  truncate the loop on other data; a binding cap now warns, or errors
  under `strict = TRUE`
  ([\#46](https://github.com/PhilippKronenberg/mfbdfm/issues/46)).

### Converting the research scripts into a package

- [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  (originally `hfdfm()`) estimates the Bayesian mixed-frequency dynamic
  factor model behind the Swiss Weekly Activity Index, with exported
  data-preparation helpers
  [`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)
  and
  [`prepare_data()`](https://philippkronenberg.github.io/mfbdfm/reference/prepare_data.md)
  ([\#12](https://github.com/PhilippKronenberg/mfbdfm/issues/12)).
- Backcasting and real-time vintage tooling:
  [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md),
  [`run_ar()`](https://philippkronenberg.github.io/mfbdfm/reference/run_ar.md),
  [`cut_data()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data.md),
  [`cut_data_real_time()`](https://philippkronenberg.github.io/mfbdfm/reference/cut_data_real_time.md),
  [`get_real_time_gdp_vintages()`](https://philippkronenberg.github.io/mfbdfm/reference/get_real_time_gdp_vintages.md)
  (reads the vintage database shipped in `inst/extdata/`), frequency
  converters
  [`week2mon()`](https://philippkronenberg.github.io/mfbdfm/reference/week2mon.md),
  [`daily2weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/daily2weekly.md),
  [`dec2week()`](https://philippkronenberg.github.io/mfbdfm/reference/dec2week.md)
  ([\#13](https://github.com/PhilippKronenberg/mfbdfm/issues/13),
  [\#11](https://github.com/PhilippKronenberg/mfbdfm/issues/11)).
- In-sample and out-of-sample evaluation suite:
  [`get_combined_cor_table()`](https://philippkronenberg.github.io/mfbdfm/reference/get_combined_cor_table.md),
  [`get_insample_fit_table()`](https://philippkronenberg.github.io/mfbdfm/reference/get_insample_fit_table.md),
  [`get_insample_error_details()`](https://philippkronenberg.github.io/mfbdfm/reference/get_insample_error_details.md),
  the relative-error/LaTeX table pipeline,
  [`dm_test_modified()`](https://philippkronenberg.github.io/mfbdfm/reference/dm_test_modified.md),
  and
  [`wai_sample_config()`](https://philippkronenberg.github.io/mfbdfm/reference/wai_sample_config.md)
  for configuring analytics runs
  ([\#14](https://github.com/PhilippKronenberg/mfbdfm/issues/14)).
- Shipped datasets `data_ch_dataset` and `data_ch_dataset_test`
  ([\#11](https://github.com/PhilippKronenberg/mfbdfm/issues/11)).

### Bug fixes (relative to the pre-package scripts)

- [`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  no longer passes a silently ignored `extend` argument to the sampler
  ([\#13](https://github.com/PhilippKronenberg/mfbdfm/issues/13)).
- [`drop_weekly()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_weekly.md),
  [`drop_financial()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_financial.md)
  and
  [`drop_retail()`](https://philippkronenberg.github.io/mfbdfm/reference/drop_retail.md)
  now operate on their argument instead of a global variable named `dat`
  ([\#13](https://github.com/PhilippKronenberg/mfbdfm/issues/13)).
- [`save_result_output()`](https://philippkronenberg.github.io/mfbdfm/reference/save_result_output.md)
  now finds the object to save in the caller’s environment
  ([\#14](https://github.com/PhilippKronenberg/mfbdfm/issues/14)).

### Breaking changes (relative to the pre-package scripts)

- [`run_ar()`](https://philippkronenberg.github.io/mfbdfm/reference/run_ar.md)/[`run_wai_adj()`](https://philippkronenberg.github.io/mfbdfm/reference/run_wai_adj.md)
  return the fit and only write to disk when `output_dir` is given
  ([\#13](https://github.com/PhilippKronenberg/mfbdfm/issues/13)).
- The in-sample table builders require an explicit `inputs` list instead
  of reading objects from the calling environment; output-path helpers
  take their directory as an argument
  ([\#14](https://github.com/PhilippKronenberg/mfbdfm/issues/14)).
- `initialize_plots_insample_context()` and `load_analytics_packages()`
  were removed; use
  [`wai_sample_config()`](https://philippkronenberg.github.io/mfbdfm/reference/wai_sample_config.md)
  and proper imports
  ([\#14](https://github.com/PhilippKronenberg/mfbdfm/issues/14),
  [\#15](https://github.com/PhilippKronenberg/mfbdfm/issues/15)).
