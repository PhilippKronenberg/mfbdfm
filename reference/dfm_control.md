# Numerical and algorithmic settings for the samplers

Bundles the numerical and algorithmic knobs that were previously
hard-coded inside the samplers: the rotation stopping rule, the
stability bounds that reject or cap a draw, and two numerical guards.
Passing a control object is **optional** – omit it and the defaults
reproduce the published behaviour exactly.

## Usage

``` r
dfm_control(model = c("ind_dfm", "fcast_dfm"), strict = FALSE, ...)
```

## Arguments

- model:

  Character, which model the settings are for: `"ind_dfm"` or
  `"fcast_dfm"`. Determines which knobs are present, since the two
  samplers do not share all of them.

- strict:

  Logical. If `TRUE`, sets the rotation to the published algorithm –
  `rotation_criterion = "sum"`, `rotation_max_iter` raised, and failure
  to converge becomes an **error** rather than a warning. A single
  switch for "run it the way the paper specifies". Ignored by
  [`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).

- ...:

  Named overrides for individual settings, e.g.
  `rotation_criterion = "sum"` or `rho_max_tries = 20`. Naming a setting
  the chosen model does not have is an error, so a typo surfaces
  immediately.

## Value

An object of class `"dfm_control"`: a named list of settings plus
`model` and `strict`.

## What is and is not here

This holds settings that affect *how* the sampler searches, not *what
model* it fits. Priors live in
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md);
model structure is in the arguments of
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
and
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).

Deliberately absent: the numerical conditioning constants that are not
choices (the `1e-9` ridge that encodes "effectively zero"
autocorrelation when `serial_correlation = FALSE`, and the `pi - 1e-16`
domain guard on the Givens angles).

## Where the chain starts: `seed` and `starting_values`

Both default to `NULL`, which is the behaviour the package has always
had: the sampler draws its own initial state from whatever random stream
the caller happens to have. Setting either is what makes a fit
reproducible on its own terms, lets two differently-initialised chains
be compared, and lets a chain that turned out too short be continued
instead of re-run (#117).

- `seed`:

  A single whole number. `set.seed(seed)` runs at the start of the fit
  and the caller's own stream position is **restored on exit**, so a
  seeded fit does not silently move the global stream. Either way – seed
  or no seed – the fit records the state it ran under in `fit$rng`, so
  even an unseeded fit can be reproduced after the fact: `fit$rng$start`
  is the `.Random.seed` the sampler began from and `fit$rng$kind` the
  [`RNGkind()`](https://rdrr.io/r/base/Random.html) it ran under.

- `starting_values`:

  Either a named list of parameter blocks, or a previous fit of the
  **same** model, in which case its chain is continued. The block names
  are the sampler's own: `f`, `lambda`, `phi`, `sigma`, `rho`, `h`,
  `omega`, `Xmat`, `indicators`. A partial list is fine – the blocks you
  do not supply are initialised exactly as they always were – and the
  name is plural because the argument takes several values (rOpenSci
  BS2.11).

A supplied block is used as given and its random initialisation is
skipped, so a *complete* set of starting values consumes no random
numbers at all. That is what makes continuation exact rather than
approximate.

## Continuing a chain

Passing a fit as `starting_values` resumes both the parameter state
(`fit$final_state`, the sampler's last draw) and the random stream
(`fit$rng$end`, its position when the sampler finished). With
`burn_in = 0` on the second leg, two legs of `N` draws are then *the
same chain* as one run of `2N`:

    leg1 <- ind_dfm(mfbdfm_example_data, length_sample = 500, burn_in = 100,
                    control = dfm_control("ind_dfm", seed = 1))
    leg2 <- ind_dfm(mfbdfm_example_data, length_sample = 500, burn_in = 0,
                    control = dfm_control("ind_dfm", starting_values = leg1))

`leg2$draws` then holds exactly the second half of the 1000-draw run,
and `leg2$final_state` is identical to that run's. Note what the legs
are *not*: each leg's posterior means (`$nowcast`, `$factor`, ...)
summarise only its own draws, so the two have to be pooled through
`$draws` rather than averaged from the fit objects.

Two caveats, both deliberate:

- Setting `seed` **and** passing a fit asks for two different stream
  positions. `seed` wins and the fit warns, because the result is then
  two legs that are not one chain.

- For
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  the continuation is exact *in the sampler* – the final state after two
  legs is identical to the single run's – but the reported output is not
  comparable across legs. That model identifies post hoc, and the
  rotation computes its reference from the retained draws of the fit at
  hand, so each leg is rotated onto its own reference. Continue a
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  chain to extend the sampler, not to splice the rotated output.

A fit cannot be continued by the other model (the two samplers do not
share a parameter state), nor onto different data, a different `p`/`q`,
or different `stochastic_volatility`/`serial_correlation` settings: the
specification the state belongs to is recorded with it and the mismatch
is an error naming what moved.

Not applicable yet: rOpenSci BS2.9 (distinct seeds per chain by default)
and BS2.10 (a diagnostic message when identical seeds are passed)
describe multiple chains in one call, which neither entry point runs –
one call is one chain. They become relevant if a `chains` argument is
ever added.

## The rotation stopping rule

Only
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
rotates, so `rotation_*` is ignored by
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md).

Appendix E of the online appendix to Eckert et al. (2025), following
Assmann, Boysen-Hogrefe & Pape (2016), specifies convergence when the
**sum** of squared deviations between successive `theta*` falls below
`1e-9`. The implementation has always tested the **mean**, which over a
packed vector of several thousand elements is a much weaker requirement,
and additionally capped the loop at five iterations.
`rotation_criterion = "sum"` restores the published rule.

Measured on a small two-factor fit, convergence is geometric at roughly
an order of magnitude per iteration: the mean criterion converged at
iteration 5 and the sum criterion at iteration 6. Matching the paper
therefore costs about one extra iteration, not the blow-up the
difference in thresholds suggests. Note also that the default cap of 5
sits *exactly* on that convergence point, so on other data it can bind
and truncate the loop – which is why a binding cap warns.

`rotation_max_iter` and `rotation_init_max_iter` are safety valves, not
targets. They default high enough not to bind in practice (100 against
5-7 observed) while still guaranteeing the loop terminates. `Inf` is not
accepted: an unbounded loop has no termination guarantee, and a
non-converging rotation should stop and complain rather than run
forever.

## Stability bounds

`rho_max` bounds the measurement-error autocorrelation. A draw outside
it is redrawn up to `rho_max_tries` times, after which `rho_fallback` is
used. The others cap or reject a draw for numerical stability:
`phi_sum_max` and `h_max` in
[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
`omega_max` in
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md).
The measurement-error variance is not capped: `sigma_max` was removed in
\#176, as a clipped draw is not a draw from its conditional.

`h_max` (default `-2.15`) bounds the factor's log volatility under
`stochastic_volatility = TRUE`: wherever a draw of the path exceeds it,
the previous value is kept. The bound binds during COVID-19 on the Swiss
WAI panel. In March and April 2020 the volatility does not move at all,
so the chain does not sample the stated posterior there (#182).
`h_max = Inf` turns the rejection off.

## Retaining draws

Both samplers hold every retained draw in memory for the whole fit
anyway; until \#110 they were averaged and discarded when the sampler
returned, so a fit carried posterior means and no chain. These settings
decide what survives into the fit object, not what is computed – nothing
here consumes RNG, and the numbers a fit reports are identical with them
on or off.

- `keep_draws`:

  Default `TRUE`. Stores the parameter and nowcast draws in `fit$draws`
  (see
  [mfbdfm_draws](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)),
  which is what
  [`mfbdfm_diagnostics()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_diagnostics.md)
  and the trace plots read. Small: one row per retained draw and one
  column per scalar parameter, plus one column per nowcast period – a
  few hundred kilobytes for a typical chain.

- `keep_factor_draws`:

  Default `FALSE`, because this is the one large component:
  `length_sample x (t+s) x q` doubles, which at 1000 draws of a weekly
  30-year sample is of the order of 10 MB per factor. On for the
  posterior of any functional of the factor path.

- `keep_burn_in`:

  Default `FALSE`,
  **[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  only**. Retains the burn-in *parameter* draws as well, so a trace plot
  can show the chain settling rather than starting at the first kept
  draw.

- `keep_paths`:

  Default `200`,
  **[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md)
  only**. How many whole volatility paths to store, evenly spaced along
  the retained draws, for
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md).
  That function can use at most this many parameter draws. A path is
  `t+s` doubles, about 15 KB on a 36-year weekly panel, so 200 cost
  about 3 MB. Keeping all 20,000 draws of a long chain would cost about
  300 MB, and at 1 to 2 seconds per draw
  [`mfbdfm_exact()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_exact.md)
  would take hours. Parameter draws thinned this far apart are close to
  independent, so a few hundred carry nearly all the information.

`keep_burn_in` is absent from
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
deliberately, rather than accepted and ignored. That model identifies
post hoc: a draw is comparable with other draws only after the rotation
step has mapped it onto a reference computed from the *retained* draws,
and a burn-in draw has no such reference. Rotating the burn-in too would
either move that reference – and so change the results – or cost an
extra optimisation per burn-in draw, while storing it unrotated would
put a non-comparable series on a trace plot. Naming a setting the chosen
model does not have is an error, as with `phi_sum_max` and `omega_max`;
the parity rule is about the same *concept* in both models, and this
concept does not exist there.

## Standardisation

Both models standardise every series by its own mean and standard
deviation before fitting
([`create_inventory()`](https://philippkronenberg.github.io/mfbdfm/reference/create_inventory.md)).
`scale_exclude`, default `NULL`, leaves a period out of those two
moments: `c(2020, 2021.5)` computes them without January 2020 to June
2021, so the COVID-19 swings do not set the scale that every other
period is measured in. The data in that period are still used for
estimation. `NULL` reproduces earlier fits exactly; the published WAI
uses `c(2020, 2021.5)` (#190).

## Verbosity

`verbose = FALSE` silences both the progress
[`message()`](https://rdrr.io/r/base/message.html)s and the
[`utils::txtProgressBar`](https://rdrr.io/r/utils/txtProgressBar.html).
The progress bar writes with [`cat()`](https://rdrr.io/r/base/cat.html),
so [`suppressMessages()`](https://rdrr.io/r/base/message.html) alone
does not quieten a fit – which is why this is a setting rather than
something a caller can arrange from outside. Use it for scripted sweeps
and for the worker processes planned by
[`dfm_workers()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_memory.md).

## Muffling one warning but not the others

The warnings a fit can raise repeatedly over a sweep carry their own
condition classes, so a single kind can be suppressed without hiding the
rest:

- `mfbdfm_warning_rho_fallback`:

  the measurement-error autocorrelation hit `rho_max_tries` redraws for
  at least one series and `rho_fallback` was substituted. Raised once
  per fit, with the number of substitutions.

- `mfbdfm_warning_rotation_cap`:

  the
  [`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md)
  rotation (or its initialisation) stopped on its iteration cap rather
  than on convergence.

- `mfbdfm_warning_fit_failed`:

  a fit failed and
  [`run_fcast()`](https://philippkronenberg.github.io/mfbdfm/reference/run_fcast.md)`(on_error = "warn")`
  turned the error into a warning.

- `mfbdfm_warning_dropped_series`:

  at least one input series was constant or entirely missing, so it
  could not be standardized, and was dropped before fitting. Raised once
  per fit, naming every series dropped – and once per
  [`select_factors()`](https://philippkronenberg.github.io/mfbdfm/reference/select_factors.md)
  call, which screens the same way before computing the criteria.

- `mfbdfm_warning_collinear`:

  two or more input series are near-perfectly correlated on their
  overlapping observed span. Raised once per fit, naming the pairs.
  Muffle it once you have decided the duplication is intended – see the
  "Near-collinear input series" section of
  [`mfbdfm_data()`](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_data.md)
  for what it costs you if it is not.

All of them also inherit from `mfbdfm_warning`. To muffle one:

    withCallingHandlers(
      fcast_dfm(flows = flows, stocks = stocks, target = target),
      mfbdfm_warning_rho_fallback = function(w) invokeRestart("muffleWarning")
    )

Substituting `mfbdfm_warning` for the class name muffles all of them.

## References

Assmann, C., Boysen-Hogrefe, J., & Pape, M. (2016). Bayesian analysis of
static and dynamic factor models with an unknown number of factors, and
structural instability. *Journal of Applied Econometrics*, 31(8),
1518-1533.

Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025). Tracking
economic activity with alternative high-frequency data. *Journal of
Applied Econometrics*, 40(3), 270-290.
[doi:10.1002/jae.3104](https://doi.org/10.1002/jae.3104)

## See also

[`ind_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/ind_dfm.md),
[`fcast_dfm()`](https://philippkronenberg.github.io/mfbdfm/reference/fcast_dfm.md),
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md),
[mfbdfm_draws](https://philippkronenberg.github.io/mfbdfm/reference/mfbdfm_draws.md)

Other model specification:
[`dfm_priors()`](https://philippkronenberg.github.io/mfbdfm/reference/dfm_priors.md)

## Examples

``` r
dfm_control("fcast_dfm")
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

# the published rotation rule
dfm_control("fcast_dfm", strict = TRUE)
#> Control settings for fcast_dfm()  [strict: published rotation rule]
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
#>   rotation_criterion       "sum"       (default "mean")
#>   rotation_tol             1e-09     
#>   rotation_max_iter        100         (default 5)
#>   rotation_init_tol        1e-09     
#>   rotation_init_max_iter   100       
#>   rotation_on_failure      "error"     (default "warning")

# or one setting at a time
dfm_control("fcast_dfm", rotation_criterion = "sum", rotation_tol = 1e-10)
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
#>   rotation_criterion       "sum"       (default "mean")
#>   rotation_tol             1e-10       (default 1e-09)
#>   rotation_max_iter        5         
#>   rotation_init_tol        1e-09     
#>   rotation_init_max_iter   100       
#>   rotation_on_failure      "warning" 
dfm_control("ind_dfm", rho_max_tries = 20)
#> Control settings for ind_dfm()
#> 
#>   rho_max                  0.99      
#>   rho_max_tries            20          (default 10)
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

# silence the messages and the progress bar
dfm_control("ind_dfm", verbose = FALSE)
#> Control settings for ind_dfm()
#> 
#>   rho_max                  0.99      
#>   rho_max_tries            10        
#>   rho_fallback             0.98      
#>   jitter                   1e-09     
#>   sv_offset                0.001     
#>   verbose                  FALSE       (default TRUE)
#>   keep_draws               TRUE      
#>   keep_factor_draws        FALSE     
#>   seed                     NULL      
#>   starting_values          NULL      
#>   scale_exclude            NULL      
#>   phi_sum_max              0.9       
#>   h_max                    -2.15     
#>   keep_burn_in             FALSE     
#>   keep_paths               200       

# keep the factor-path draws too, and the burn-in, for trace plots
dfm_control("ind_dfm", keep_factor_draws = TRUE, keep_burn_in = TRUE)
#> Control settings for ind_dfm()
#> 
#>   rho_max                  0.99      
#>   rho_max_tries            10        
#>   rho_fallback             0.98      
#>   jitter                   1e-09     
#>   sv_offset                0.001     
#>   verbose                  TRUE      
#>   keep_draws               TRUE      
#>   keep_factor_draws        TRUE        (default FALSE)
#>   seed                     NULL      
#>   starting_values          NULL      
#>   scale_exclude            NULL      
#>   phi_sum_max              0.9       
#>   h_max                    -2.15     
#>   keep_burn_in             TRUE        (default FALSE)
#>   keep_paths               200       

# a reproducible fit, and one started from an explicit factor path
dfm_control("ind_dfm", seed = 2026)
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
#>   seed                     2026        (default NULL)
#>   starting_values          NULL      
#>   scale_exclude            NULL      
#>   phi_sum_max              0.9       
#>   h_max                    -2.15     
#>   keep_burn_in             FALSE     
#>   keep_paths               200       
dfm_control("ind_dfm", starting_values = list(phi = 0.5))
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
#>   starting_values          <phi>       (default NULL)
#>   scale_exclude            NULL      
#>   phi_sum_max              0.9       
#>   h_max                    -2.15     
#>   keep_burn_in             FALSE     
#>   keep_paths               200       
```
