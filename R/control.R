#' Numerical and algorithmic settings for the samplers
#'
#' Bundles the numerical and algorithmic knobs that were previously hard-coded
#' inside the samplers: the rotation stopping rule, the stability bounds that
#' reject or cap a draw, and two numerical guards. Passing a control object is
#' **optional** -- omit it and the defaults reproduce the published behaviour
#' exactly.
#'
#' @details
#' # What is and is not here
#'
#' This holds settings that affect *how* the sampler searches, not *what model*
#' it fits. Priors live in [dfm_priors()]; model structure is in the arguments
#' of [ind_dfm()] and [fcast_dfm()].
#'
#' Deliberately absent: the numerical conditioning constants that are not
#' choices (the `1e-9` ridge that encodes "effectively zero" autocorrelation
#' when `serial_correlation = FALSE`, and the `pi - 1e-16` domain guard on the
#' Givens angles).
#'
#' # Where the chain starts: `seed` and `starting_values`
#'
#' Both default to `NULL`, which is the behaviour the package has always had:
#' the sampler draws its own initial state from whatever random stream the
#' caller happens to have. Setting either is what makes a fit reproducible on
#' its own terms, lets two differently-initialised chains be compared, and lets
#' a chain that turned out too short be continued instead of re-run (#117).
#'
#' \describe{
#'   \item{`seed`}{A single whole number. `set.seed(seed)` runs at the start of
#'     the fit and the caller's own stream position is **restored on exit**, so
#'     a seeded fit does not silently move the global stream. Either way --
#'     seed or no seed -- the fit records the state it ran under in `fit$rng`,
#'     so even an unseeded fit can be reproduced after the fact:
#'     `fit$rng$start` is the `.Random.seed` the sampler began from and
#'     `fit$rng$kind` the [RNGkind()] it ran under.}
#'   \item{`starting_values`}{Either a named list of parameter blocks, or a
#'     previous fit of the **same** model, in which case its chain is
#'     continued. The block names are the sampler's own:
#'     `f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`,
#'     `indicators`. A partial list is fine -- the blocks you do not supply are
#'     initialised exactly as they always were -- and the name is plural
#'     because the argument takes several values (rOpenSci BS2.11).}
#' }
#'
#' A supplied block is used as given and its random initialisation is skipped,
#' so a *complete* set of starting values consumes no random numbers at all.
#' That is what makes continuation exact rather than approximate.
#'
#' # Continuing a chain
#'
#' Passing a fit as `starting_values` resumes both the parameter state
#' (`fit$final_state`, the sampler's last draw) and the random stream
#' (`fit$rng$end`, its position when the sampler finished). With `burn_in = 0`
#' on the second leg, two legs of `N` draws are then *the same chain* as one run
#' of `2N`:
#'
#' ```r
#' leg1 <- ind_dfm(mfbdfm_example_data, length_sample = 500, burn_in = 100,
#'                 control = dfm_control("ind_dfm", seed = 1))
#' leg2 <- ind_dfm(mfbdfm_example_data, length_sample = 500, burn_in = 0,
#'                 control = dfm_control("ind_dfm", starting_values = leg1))
#' ```
#'
#' `leg2$draws` then holds exactly the second half of the 1000-draw run, and
#' `leg2$final_state` is identical to that run's. Note what the legs are *not*:
#' each leg's posterior means (`$nowcast`, `$factor`, ...) summarise only its
#' own draws, so the two have to be pooled through `$draws` rather than
#' averaged from the fit objects.
#'
#' Two caveats, both deliberate:
#'
#' \itemize{
#'   \item Setting `seed` **and** passing a fit asks for two different stream
#'     positions. `seed` wins and the fit warns, because the result is then two
#'     legs that are not one chain.
#'   \item For [fcast_dfm()] the continuation is exact *in the sampler* -- the
#'     final state after two legs is identical to the single run's -- but the
#'     reported output is not comparable across legs. That model identifies post
#'     hoc, and the rotation computes its reference from the retained draws of
#'     the fit at hand, so each leg is rotated onto its own reference.
#'     Continue a `fcast_dfm()` chain to extend the sampler, not to splice the
#'     rotated output.
#' }
#'
#' A fit cannot be continued by the other model (the two samplers do not share a
#' parameter state), nor onto different data, a different `p`/`q`, or different
#' `stochastic_volatility`/`serial_correlation` settings: the specification the
#' state belongs to is recorded with it and the mismatch is an error naming what
#' moved.
#'
#' Not applicable yet: rOpenSci BS2.9 (distinct seeds per chain by default) and
#' BS2.10 (a diagnostic message when identical seeds are passed) describe
#' multiple chains in one call, which neither entry point runs -- one call is one
#' chain. They become relevant if a `chains` argument is ever added.
#'
#' # The rotation stopping rule
#'
#' Only [fcast_dfm()] rotates, so `rotation_*` is ignored by [ind_dfm()].
#'
#' Appendix E of the online appendix to Eckert et al. (2025), following Assmann,
#' Boysen-Hogrefe & Pape (2016), specifies convergence when the **sum** of
#' squared deviations between successive `theta*` falls below `1e-9`. The
#' implementation has always tested the **mean**, which over a packed vector of
#' several thousand elements is a much weaker requirement, and additionally
#' capped the loop at five iterations. `rotation_criterion = "sum"` restores the
#' published rule.
#'
#' Measured on a small two-factor fit, convergence is geometric at roughly an
#' order of magnitude per iteration: the mean criterion converged at iteration 5
#' and the sum criterion at iteration 6. Matching the paper therefore costs
#' about one extra iteration, not the blow-up the difference in thresholds
#' suggests. Note also that the default cap of 5 sits *exactly* on that
#' convergence point, so on other data it can bind and truncate the loop -- which
#' is why a binding cap warns.
#'
#' `rotation_max_iter` and `rotation_init_max_iter` are safety valves, not
#' targets. They default high enough not to bind in practice (100 against 5-7
#' observed) while still guaranteeing the loop terminates. `Inf` is not accepted:
#' an unbounded loop has no termination guarantee, and a non-converging rotation
#' should stop and complain rather than run forever.
#'
#' # Stability bounds
#'
#' `rho_max` bounds the measurement-error autocorrelation. A draw outside it is
#' redrawn up to `rho_max_tries` times, after which `rho_fallback` is used. The
#' others cap or reject a draw for numerical stability: `phi_sum_max` and
#' `h_max` in [ind_dfm()], `omega_max` in [fcast_dfm()]. The measurement-error
#' variance is not capped: `sigma_max` was removed in #176, as a clipped draw is
#' not a draw from its conditional.
#'
#' `h_max` (default `-2.15`) bounds the factor's log volatility under
#' `stochastic_volatility = TRUE`: wherever a draw of the path exceeds it, the
#' previous value is kept. The bound binds during COVID-19 on the Swiss WAI
#' panel. In March and April 2020 the volatility does not move at all, so the
#' chain does not sample the stated posterior there (#182). `h_max = Inf` turns
#' the rejection off.
#'
#' # Retaining draws
#'
#' Both samplers hold every retained draw in memory for the whole fit anyway;
#' until #110 they were averaged and discarded when the sampler returned, so a
#' fit carried posterior means and no chain. These settings decide what survives
#' into the fit object, not what is computed -- nothing here consumes RNG, and
#' the numbers a fit reports are identical with them on or off.
#'
#' \describe{
#'   \item{`keep_draws`}{Default `TRUE`. Stores the parameter and nowcast draws
#'     in `fit$draws` (see [mfbdfm_draws]), which is what
#'     [mfbdfm_diagnostics()] and the trace plots read. Small: one row per
#'     retained draw and one column per scalar parameter, plus one column per
#'     nowcast period -- a few hundred kilobytes for a typical chain.}
#'   \item{`keep_factor_draws`}{Default `FALSE`, because this is the one large
#'     component: `length_sample x (t+s) x q` doubles, which at 1000 draws of a
#'     weekly 30-year sample is of the order of 10 MB per factor. On for the
#'     posterior of any functional of the factor path.}
#'   \item{`keep_burn_in`}{Default `FALSE`, **[ind_dfm()] only**. Retains the
#'     burn-in *parameter* draws as well, so a trace plot can show the chain
#'     settling rather than starting at the first kept draw.}
#'   \item{`keep_paths`}{Default `200`, **[ind_dfm()] only**. How many whole
#'     volatility paths to store, evenly spaced along the retained draws, for
#'     [mfbdfm_exact()]. That function can use at most this many parameter
#'     draws. A path is `t+s` doubles, about 15 KB on a 36-year weekly panel, so
#'     200 cost about 3 MB. Keeping all 20,000 draws of a long chain would cost
#'     about 300 MB, and at 1 to 2 seconds per draw [mfbdfm_exact()] would take
#'     hours. Parameter draws thinned this far apart are close to independent,
#'     so a few hundred carry nearly all the information.}
#' }
#'
#' `keep_burn_in` is absent from [fcast_dfm()] deliberately, rather than
#' accepted and ignored. That model identifies post hoc: a draw is comparable
#' with other draws only after the rotation step has mapped it onto a
#' reference computed from the *retained* draws, and a burn-in draw has no such
#' reference. Rotating the burn-in too would either move that reference -- and so
#' change the results -- or cost an extra optimisation per burn-in draw, while
#' storing it unrotated would put a non-comparable series on a trace plot. Naming
#' a setting the chosen model does not have is an error, as with `phi_sum_max`
#' and `omega_max`; the parity rule is about the same *concept* in both models,
#' and this concept does not exist there.
#'
#' # Standardisation
#'
#' Both models standardise every series by its own mean and standard deviation
#' before fitting ([create_inventory()]). `scale_exclude`, default `NULL`,
#' leaves a period out of those two moments: `c(2020, 2021.5)` computes them
#' without January 2020 to June 2021, so the COVID-19 swings do not set the
#' scale that every other period is measured in. The data in that period are
#' still used for estimation. `NULL` reproduces earlier fits exactly; the
#' published WAI uses `c(2020, 2021.5)` (#190).
#'
#' # Verbosity
#'
#' `verbose = FALSE` silences both the progress `message()`s and the
#' `utils::txtProgressBar`. The progress bar writes with `cat()`, so
#' `suppressMessages()` alone does not quieten a fit -- which is why this is a
#' setting rather than something a caller can arrange from outside. Use it for
#' scripted sweeps and for the worker processes planned by [dfm_workers()].
#'
#' # Muffling one warning but not the others
#'
#' The warnings a fit can raise repeatedly over a sweep carry their own
#' condition classes, so a single kind can be suppressed without hiding the
#' rest:
#'
#' \describe{
#'   \item{`mfbdfm_warning_rho_fallback`}{the measurement-error autocorrelation
#'     hit `rho_max_tries` redraws for at least one series and `rho_fallback`
#'     was substituted. Raised once per fit, with the number of substitutions.}
#'   \item{`mfbdfm_warning_rotation_cap`}{the [fcast_dfm()] rotation (or its
#'     initialisation) stopped on its iteration cap rather than on convergence.}
#'   \item{`mfbdfm_warning_fit_failed`}{a fit failed and
#'     [run_fcast()]`(on_error = "warn")` turned the error into a warning.}
#'   \item{`mfbdfm_warning_dropped_series`}{at least one input series was
#'     constant or entirely missing, so it could not be standardized, and was
#'     dropped before fitting. Raised once per fit, naming every series
#'     dropped -- and once per [select_factors()] call, which screens the same
#'     way before computing the criteria.}
#'   \item{`mfbdfm_warning_collinear`}{two or more input series are
#'     near-perfectly correlated on their overlapping observed span. Raised
#'     once per fit, naming the pairs. Muffle it once you have decided the
#'     duplication is intended -- see the "Near-collinear input series"
#'     section of [mfbdfm_data()] for what it costs you if it is not.}
#' }
#'
#' All of them also inherit from `mfbdfm_warning`. To muffle one:
#'
#' ```r
#' withCallingHandlers(
#'   fcast_dfm(flows = flows, stocks = stocks, target = target),
#'   mfbdfm_warning_rho_fallback = function(w) invokeRestart("muffleWarning")
#' )
#' ```
#'
#' Substituting `mfbdfm_warning` for the class name muffles all of them.
#'
#' @param model Character, which model the settings are for: `"ind_dfm"` or
#'   `"fcast_dfm"`. Determines which knobs are present, since the two samplers
#'   do not share all of them.
#' @param strict Logical. If `TRUE`, sets the rotation to the published
#'   algorithm -- `rotation_criterion = "sum"`, `rotation_max_iter` raised, and
#'   failure to converge becomes an **error** rather than a warning. A single
#'   switch for "run it the way the paper specifies". Ignored by [ind_dfm()].
#' @param ... Named overrides for individual settings, e.g.
#'   `rotation_criterion = "sum"` or `rho_max_tries = 20`. Naming a setting the
#'   chosen model does not have is an error, so a typo surfaces immediately.
#'
#' @return An object of class `"dfm_control"`: a named list of settings plus
#'   `model` and `strict`.
#'
#' @examples
#' dfm_control("fcast_dfm")
#'
#' # the published rotation rule
#' dfm_control("fcast_dfm", strict = TRUE)
#'
#' # or one setting at a time
#' dfm_control("fcast_dfm", rotation_criterion = "sum", rotation_tol = 1e-10)
#' dfm_control("ind_dfm", rho_max_tries = 20)
#'
#' # silence the messages and the progress bar
#' dfm_control("ind_dfm", verbose = FALSE)
#'
#' # keep the factor-path draws too, and the burn-in, for trace plots
#' dfm_control("ind_dfm", keep_factor_draws = TRUE, keep_burn_in = TRUE)
#'
#' # a reproducible fit, and one started from an explicit factor path
#' dfm_control("ind_dfm", seed = 2026)
#' dfm_control("ind_dfm", starting_values = list(phi = 0.5))
#'
#' @references
#' Assmann, C., Boysen-Hogrefe, J., & Pape, M. (2016). Bayesian analysis of
#' static and dynamic factor models with an unknown number of factors, and
#' structural instability. *Journal of Applied Econometrics*, 31(8), 1518-1533.
#'
#' Eckert, F., Kronenberg, P., Mikosch, H., & Neuwirth, S. (2025).
#' Tracking economic activity with alternative high-frequency data.
#' *Journal of Applied Econometrics*, 40(3), 270-290.
#' \doi{10.1002/jae.3104}
#'
#' @seealso [ind_dfm()], [fcast_dfm()], [dfm_priors()], [mfbdfm_draws]
#' @family model specification
#' @export
dfm_control <- function(model = c("ind_dfm", "fcast_dfm"),
                        strict = FALSE, ...){

  model <- match.arg(model)

  if(!is.logical(strict) || length(strict) != 1 || is.na(strict)){
    stop("`strict` must be TRUE or FALSE.", call. = FALSE)
  }

  out <- control_defaults(model)

  if(strict){
    if(model == "ind_dfm"){
      warning("`strict` only affects the rotation, which `ind_dfm()` does not ",
              "use; it is ignored here.", call. = FALSE)
    } else {
      out$rotation_criterion <- "sum"
      out$rotation_max_iter <- ROTATION_MAX_ITER_STRICT
      out$rotation_on_failure <- "error"
    }
  }

  overrides <- list(...)
  if(length(overrides)){
    if(is.null(names(overrides)) || any(!nzchar(names(overrides)))){
      stop("Overrides in `...` must all be named, e.g. ",
           "`dfm_control(\"fcast_dfm\", rotation_tol = 1e-10)`.", call. = FALSE)
    }
    if("sigma_max" %in% names(overrides) && model == "ind_dfm"){
      stop("`sigma_max` was removed (#176): the measurement-error variance is no ",
           "longer capped, as a clipped draw is not a draw from its conditional ",
           "distribution. Drop the setting.", call. = FALSE)
    }
    unknown <- setdiff(names(overrides), names(out))
    if(length(unknown)){
      stop("Unknown control setting", if(length(unknown) > 1) "s" else "", " for ",
           model, "(): ", paste(sQuote(unknown), collapse = ", "), ".\n",
           "  Available: ", paste(names(out), collapse = ", "), ".", call. = FALSE)
    }
    out[names(overrides)] <- overrides
  }

  ctrl <- structure(c(out, list(model = model, strict = strict)),
                    class = "dfm_control")

  validate_control(ctrl)

  ctrl

}


# Cap for the strict rotation. Measured convergence is 5-7 iterations at roughly
# an order of magnitude per iteration, so this is >10x headroom: high enough not
# to bind, finite so the loop is guaranteed to terminate.
ROTATION_MAX_ITER_STRICT <- 100


#' Default settings per model
#'
#' Every value here is the literal that was previously hard-coded at the
#' corresponding call site, so omitting `control` reproduces the published
#' behaviour exactly. Do not "improve" a default without regenerating
#' dev/baseline.rds and saying why.
#'
#' @noRd
control_defaults <- function(model){

  shared <- list(
    # draw_rho / draw_rho_fcast stationarity screen
    rho_max = 0.99,
    rho_max_tries = 10,
    rho_fallback = 0.98,
    # jitter added after gamma/normal draws to avoid exact zeros and singular
    # matrices; the "+ 1e-9" at the draw sites
    jitter = 1e-9,
    # offset in log(err^2 + offset) for the Kim-Shephard-Chib mixture step
    sv_offset = 0.001,
    # progress messages and the txtProgressBar; TRUE reproduces the long-standing
    # behaviour, which had no way to turn either off (#118)
    verbose = TRUE,
    # retained draws (#110). Both samplers hold every draw in memory anyway, so
    # these decide what survives into the fit object, not what is computed.
    keep_draws = TRUE,
    keep_factor_draws = FALSE,
    # where the chain starts (#117). NULL for both means "exactly as before":
    # the sampler draws its own initial state from whatever stream the caller
    # has, which is why a default fit is bit-identical to a pre-#117 one.
    seed = NULL,
    starting_values = NULL,
    # a period left out of each series' standardisation moments, c(from, to)
    # in decimal years, half-open (#190); NULL = the whole series, as before
    scale_exclude = NULL
  )

  if(model == "ind_dfm"){
    c(shared,
      list(phi_sum_max = 0.9,     # draw_phi rejects and keeps the previous draw
           # draw_volatility keeps the previous h where a draw exceeds this
           # log-sd bound; Inf switches the rejection off (#182)
           h_max = -2.15,
           # ind_dfm only; see ?dfm_control for why fcast_dfm cannot have it
           keep_burn_in = FALSE,
           # whole volatility paths kept for mfbdfm_exact() (#171, #202)
           keep_paths = 200))
  } else {
    c(shared,
      list(omega_max = 1,         # draw_omega_fcast cap
           rotation_criterion = "mean",
           rotation_tol = 1e-9,
           rotation_max_iter = 5,
           rotation_init_tol = 1e-9,
           # the init loop was previously uncapped and so had no termination
           # guarantee; 100 against 7 observed leaves it effectively unbounded
           rotation_init_max_iter = 100,
           rotation_on_failure = "warning"))
  }

}


#' Validate a control object
#'
#' @noRd
validate_control <- function(ctrl){

  pos_num <- function(nm, upper = Inf){
    v <- ctrl[[nm]]
    if(is.null(v)) return(invisible())
    if(!is.numeric(v) || length(v) != 1 || is.na(v) || v <= 0 || v > upper){
      stop("`", nm, "` must be a single number in (0, ",
           if(is.infinite(upper)) "Inf" else upper, "], not ",
           deparse(v), ".", call. = FALSE)
    }
  }
  count <- function(nm){
    v <- ctrl[[nm]]
    if(is.null(v)) return(invisible())
    if(!is.numeric(v) || length(v) != 1 || !is.finite(v) || v < 1 || v != round(v)){
      stop("`", nm, "` must be a single finite whole number >= 1, not ",
           deparse(v), ".\n",
           "  `Inf` is not accepted: an unbounded loop has no termination ",
           "guarantee. Use a high finite value instead.", call. = FALSE)
    }
  }

  flag <- function(nm){
    v <- ctrl[[nm]]
    if(is.null(v)) return(invisible())
    if(!is.logical(v) || length(v) != 1 || is.na(v)){
      stop("`", nm, "` must be TRUE or FALSE, not ", deparse(v), ".",
           call. = FALSE)
    }
  }

  flag("verbose")
  flag("keep_draws")
  flag("keep_factor_draws")
  flag("keep_burn_in")
  pos_num("rho_max", upper = 1)
  pos_num("rho_fallback", upper = 1)
  pos_num("jitter")
  pos_num("sv_offset")
  pos_num("phi_sum_max")
  if(!is.null(ctrl$h_max) &&
     (!is.numeric(ctrl$h_max) || length(ctrl$h_max) != 1 || is.na(ctrl$h_max) ||
      ctrl$h_max == -Inf)){
    stop("`h_max` must be a single number (a bound on the factor's log-sd), ",
         "or Inf for no bound, not ", deparse(ctrl$h_max), ".", call. = FALSE)
  }
  pos_num("omega_max")
  pos_num("rotation_tol")
  pos_num("rotation_init_tol")
  count("keep_paths")
  count("rho_max_tries")
  count("rotation_max_iter")
  count("rotation_init_max_iter")

  se <- ctrl$scale_exclude
  if(!is.null(se) && (!is.numeric(se) || length(se) != 2 || any(!is.finite(se)) ||
                      se[1] >= se[2])){
    stop("`scale_exclude` must be NULL or c(from, to) in decimal years with ",
         "from < to, not ", deparse(se), ".", call. = FALSE)
  }

  if(!is.null(ctrl$rho_fallback) && ctrl$rho_fallback >= ctrl$rho_max){
    stop("`rho_fallback` (", ctrl$rho_fallback, ") must be smaller than ",
         "`rho_max` (", ctrl$rho_max, "), or the fallback draw would itself ",
         "fail the stationarity screen and the loop would never exit.",
         call. = FALSE)
  }

  # `seed` is checked here; `starting_values` only for its shape, because the
  # dimensions it has to match are not known until the data has been prepared.
  # The entry points finish the job via resolve_starting_values() (#117).
  if(!is.null(ctrl$seed) &&
     (!is.numeric(ctrl$seed) || length(ctrl$seed) != 1 ||
      !is.finite(ctrl$seed) || ctrl$seed != round(ctrl$seed))){
    stop("`seed` must be a single finite whole number, or NULL to use ",
         "whatever random stream the caller has, not ", deparse(ctrl$seed), ".",
         call. = FALSE)
  }

  # the elided marker is accepted here so a control object read back off a fit
  # still validates; resolve_starting_values() is where it is refused, with an
  # explanation of what to pass instead (#119)
  if(!is.null(ctrl$starting_values) &&
     !is.list(ctrl$starting_values) &&
     !inherits(ctrl$starting_values, "mfbdfm_elided") &&
     !inherits(ctrl$starting_values, c("ind_dfm", "fcast_dfm"))){
    stop("`starting_values` must be a named list of parameter blocks, a ",
         "previous fit to continue, or NULL, not a ",
         class(ctrl$starting_values)[1], ".", call. = FALSE)
  }

  if(inherits(ctrl$starting_values, c("ind_dfm", "fcast_dfm")) &&
     !is.null(ctrl$model) && !inherits(ctrl$starting_values, ctrl$model)){
    stop("`starting_values` is a ", class(ctrl$starting_values)[1],
         " fit but the control object is for ", ctrl$model,
         "(). A chain can only be continued by the model that produced it.",
         call. = FALSE)
  }

  if(!is.null(ctrl$rotation_criterion) &&
     !identical(ctrl$rotation_criterion, "mean") &&
     !identical(ctrl$rotation_criterion, "sum")){
    stop("`rotation_criterion` must be \"mean\" or \"sum\", not ",
         deparse(ctrl$rotation_criterion), ".", call. = FALSE)
  }

  if(!is.null(ctrl$rotation_on_failure) &&
     !ctrl$rotation_on_failure %in% c("warning", "error", "ignore")){
    stop("`rotation_on_failure` must be \"warning\", \"error\" or \"ignore\", ",
         "not ", deparse(ctrl$rotation_on_failure), ".", call. = FALSE)
  }

  invisible(TRUE)

}


#' Accept a control object, a plain list, or NULL
#'
#' Called by the exported entry points so `control` can be omitted entirely.
#'
#' @noRd
resolve_control <- function(control, model){

  if(is.null(control)) return(dfm_control(model))

  if(inherits(control, "dfm_control")){
    if(!identical(control$model, model)){
      stop("`control` was built for ", control$model, "() but passed to ",
           model, "(). Use dfm_control(\"", model, "\", ...).", call. = FALSE)
    }
    # an object built before #176, e.g. one stored in an older fit
    if(!is.null(control$sigma_max)){
      warning("`control` carries `sigma_max`, which was removed (#176): the ",
              "measurement-error variance is no longer capped. The setting is ignored.",
              call. = FALSE)
      control$sigma_max <- NULL
    }
    validate_control(control)
    return(control)
  }

  if(is.list(control)) return(do.call(dfm_control, c(list(model), control)))

  stop("`control` must be a `dfm_control` object from dfm_control(), a named ",
       "list of settings, or NULL, not a ", class(control)[1], ".",
       call. = FALSE)

}


#' Record the specification a fit actually ran under
#'
#' BS5.2 asks that the prior specification come back with the fit, and the same
#' argument applies to the numerical settings. `$call` is not that record: it
#' says `priors = p` as written, which is unresolvable once `p` is gone, and
#' says nothing at all when the defaults were used -- the common case. Both
#' entry points call this once, so the two cannot drift apart (#119).
#'
#' `priors` is stored **resolved**: the data-dependent entries [dfm_priors()]
#' holds as `NULL` are filled in with the numbers this sample implies, so the
#' fit records what the sampler used rather than the rule it followed. The
#' arithmetic is [resolve_priors()]'s own, called with the same `t` and `p` the
#' sampler was given, and it is idempotent -- this consumes no RNG and changes
#' nothing the sampler did.
#'
#' `control$starting_values` is replaced by a marker rather than stored. It is
#' either a whole previous fit or a full set of parameter blocks, so keeping it
#' would nest one fit inside the next and a chain continued k times would
#' serialise O(k^2) fits. Where the chain started is already recorded by
#' `$rng$start`, and the state it reached by `$final_state`.
#'
#' @noRd
fit_specification <- function(priors, control, t, p){

  if(!is.null(control$starting_values)){
    control$starting_values <- elided_starting_values(control$starting_values)
  }

  list(priors = resolve_priors(priors, t = t, p = p),
       control = control)

}


#' A stand-in for starting values that are not stored with the fit
#'
#' Classed so `print.dfm_control()` can render it as the note it is, and so
#' `resolve_starting_values()` can refuse it with an explanation rather than
#' with a type error.
#'
#' @noRd
elided_starting_values <- function(x){

  what <- if(inherits(x, "ind_dfm") || inherits(x, "fcast_dfm")){
    paste0(class(x)[1], " fit")
  } else {
    "parameter blocks"
  }

  structure(paste0("<", what, ", not stored>"), class = "mfbdfm_elided")

}


#' Print a dfm_control object
#'
#' @param x An object of class `"dfm_control"` from [dfm_control()].
#' @param ... Ignored, present for compatibility with the [print()] generic.
#'
#' @return `x`, invisibly.
#'
#' @examples
#' dfm_control("fcast_dfm", strict = TRUE)
#'
#' @method print dfm_control
#' @export
print.dfm_control <- function(x, ...){

  defaults <- control_defaults(x$model)
  meta <- c("model", "strict")
  nms <- setdiff(names(x), meta)

  cat("Control settings for ", x$model, "()",
      if(isTRUE(x$strict)) "  [strict: published rotation rule]" else "", "\n\n",
      sep = "")

  # NULL is a legitimate value for `seed`/`starting_values` and a fit is a
  # legitimate value for the latter, neither of which format() can render
  show <- function(v){
    if(is.null(v)) return("NULL")
    # the marker a fit stores in place of its starting values (#119); printed
    # bare, since it is a note about what is absent rather than a value
    if(inherits(v, "mfbdfm_elided")) return(unclass(v))
    if(inherits(v, "ind_dfm") || inherits(v, "fcast_dfm")){
      return(paste0("<", class(v)[1], " fit>"))
    }
    if(is.list(v)) return(paste0("<", paste(names(v), collapse = ","), ">"))
    if(is.character(v)) return(paste0("\"", v, "\""))
    format(v)
  }

  for(nm in nms){
    v <- x[[nm]]
    changed <- !identical(v, defaults[[nm]])
    cat(sprintf("  %-24s %-10s%s\n", nm, show(v),
                if(changed) sprintf("  (default %s)", show(defaults[[nm]]))
                else ""))
  }

  if(identical(x$rotation_criterion, "mean")){
    cat("\n  Note: rotation_criterion \"mean\" is weaker than the published rule.\n",
        "  dfm_control(\"fcast_dfm\", strict = TRUE) matches Eckert et al. (2025).\n",
        sep = "")
  }

  invisible(x)

}


#' Raise a warning carrying an mfbdfm condition class
#'
#' The warnings a fit can raise repeatedly over a sweep get their own class so a
#' caller can muffle one kind and keep the rest (BS2.14). Every class also
#' inherits from `"mfbdfm_warning"`, so the whole family can be muffled at once.
#' Documented for users under [dfm_control()].
#'
#' @noRd
mfbdfm_warn <- function(message, class){

  rlang::warn(message, class = c(class, "mfbdfm_warning"))

}


#' Warn once per fit that the rho stationarity screen fell back
#'
#' `draw_rho()`/`draw_rho_fcast()` substitute `control$rho_fallback` after
#' `control$rho_max_tries` rejected draws, which until #118 happened in complete
#' silence -- the original code had a commented-out `print()` there. Warning
#' inside the draw would fire once per series per MCMC iteration, so the samplers
#' tally the substitutions in an environment and report the total once, after the
#' chain has finished.
#'
#' @noRd
warn_rho_fallback <- function(tally, control){

  n_fallback <- tally$n
  if(!is.numeric(n_fallback) || n_fallback < 1) return(invisible(NULL))

  by <- tally$by_series
  where <- if(length(by) && any(by > 0)){
    hit <- sort(by[by > 0], decreasing = TRUE)
    shown <- utils::head(hit, 5)
    paste0(" By series: ", paste0(names(shown), " (", shown, ")", collapse = ", "),
           if(length(hit) > length(shown)) paste0(" and ", length(hit) - length(shown), " more") else "",
           ".")
  } else ""

  mfbdfm_warn(
    paste0("The measurement-error autocorrelation hit the stationarity screen ",
           n_fallback, " time", if(n_fallback > 1) "s" else "", " during ",
           "sampling and was set to `rho_fallback` (", control$rho_fallback,
           ") instead of drawn.", where, " Those draws are not from the posterior; if the ",
           "count is large relative to the number of iterations, treat `rho` ",
           "as unreliable. Raise `rho_max_tries` or `rho_max` in ",
           "dfm_control() to screen less aggressively."),
    "mfbdfm_warning_rho_fallback")

}


#' A fresh tally environment for the rho fallback counter
#'
#' An environment rather than a counter in the sampler's own frame because the
#' increment happens inside the `sapply()` closure in `draw_rho()`. With `keys`
#' it also counts per series, so a fallback rate can be traced to the series
#' that causes it rather than averaged over the panel.
#'
#' @noRd
new_rho_tally <- function(keys = NULL){

  e <- new.env(parent = emptyenv())
  e$n <- 0L
  e$by_series <- if(is.null(keys)) NULL else stats::setNames(integer(length(keys)), keys)
  e

}

#' Count one fallback, for series `ix`
#'
#' @noRd
count_rho_fallback <- function(tally, ix){

  if(is.null(tally)) return(invisible(NULL))
  tally$n <- tally$n + 1L
  if(!is.null(tally$by_series)) tally$by_series[ix] <- tally$by_series[ix] + 1L
  invisible(NULL)

}
