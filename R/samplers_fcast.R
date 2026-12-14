# Gibbs / Metropolis-Hastings samplers for the multi-factor model of
# Eckert et al. (2025). All functions here are internal building blocks of
# fcast_dfm().
#
# These are deliberately kept separate from the single-factor samplers in
# samplers.R rather than generalized into them: the two models differ in
# their priors, in how phi is drawn (conjugate Gibbs vs Metropolis-Hastings),
# and above all in how the factors are identified (a restriction imposed
# during sampling vs a post-hoc rotation). The `_fcast` suffix marks the
# multi-factor variant throughout.

#' Run the multi-factor MCMC sampling loop
#'
#' Returns a matrix with one packed draw per row (see [list2theta_fcast()]).
#' The sampler runs *unidentified*: the factors and loadings are only
#' determined up to a `q x q` rotation, which is resolved afterwards by
#' [run_rotation_fcast()] and [run_identification_fcast()].
#'
#' @noRd
#' @importFrom stats ts time frequency rnorm runif
#' @importFrom utils txtProgressBar setTxtProgressBar
#' @importFrom graphics par title
run_sampling_fcast <- function(Ymat, q, n, t, p, s, length_sample, burn_in, thinning,
                            inventory, plots, Gmat_prealloc,
                            stochastic_volatility, serial_correlation,
                            priors = dfm_priors("fcast_dfm"),
                            control = dfm_control("fcast_dfm"),
                            verbose = TRUE,
                            start = NULL,
                            factor_outliers = FALSE,
                            fat_tails = FALSE){

  # fill in the priors whose published default is a rule in terms of t
  priors <- resolve_priors(priors, t = t, p = p)

  # preallocate chains
  chain <- matrix(NA, burn_in + thinning*length_sample, 100)

  # A fixed random subset of the augmented data, tracked below as a running
  # convergence check and read only by the `plots = TRUE` trace plot.
  #
  # Drawing it consumes the random stream, which matters for exactly one
  # reason: when a chain is continued, this single sample() would sit between
  # the two legs and they would no longer be the same chain as one long run. So
  # a fit given starting values takes the subset deterministically instead.
  # Nothing in the returned fit depends on which entries are tracked, and a
  # fit *without* starting values draws it exactly as before (#117).
  checks <- if(is.null(start)){
    sample(t*n, 100, replace = FALSE)
  } else {
    as.integer(seq(1, t*n, length.out = 100))
  }

  # preallocation of output matrices
  theta_out <- matrix(NA, length_sample, n*t+n*q+q^2*p+2*n+t+s)

  # omega is NOT packed into theta (list2theta_fcast() has no slot for it), so
  # the only way it can reach fit$draws is alongside. It sits outside the
  # rotational indeterminacy - apply_rotation_fcast() touches the lambda and phi
  # blocks only - so it is comparable across iterations exactly as drawn (#110).
  omega_out <- rep(NA_real_, length_sample)

  # preallocations of constant parameters
  Llist <- get_distributed_lags(inventory)

  # random parameter starting values.
  #
  # As in run_sampling(): a block supplied in `start` is taken as given and its
  # initialisation skipped, and because `init()`'s second argument is a promise
  # a skipped initialisation draws nothing. A complete `start` consumes no
  # random numbers, which is what makes continuing a chain exact; with
  # `start = NULL` the stream is consumed exactly as it always was (#117).
  init <- function(nm, value) if(is.null(start[[nm]])) value else start[[nm]]

  phi <- init("phi", lapply(1:p, function(px) Diagonal(x = 0.1/(1+p), n = q)))
  lambda <- init("lambda", Matrix(rnorm(n*q)*0.01, n, q))
  sigma <- init("sigma", Diagonal(x = runif(n), n = n))
  h <- init("h", matrix(0, t+s, 1))
  f <- init("f", matrix(rnorm((t+s)*q), t+s, q))
  # if serial correlation = FALSE, we set rhos to a very small number
  rho <- init("rho", if(serial_correlation){
    Diagonal(x = runif(n))
  } else {
    Diagonal(x = 1e-9, n = n)
  })
  omega <- init("omega", 0.05)
  Xmat <- init("Xmat", matrix(rnorm(t*n), t, n))
  indicators <- init("indicators",
                     matrix(replicate(q*(t+s),
                                      sample(x = 1:7, size = 1, prob = rep(1/7,7))),
                            t+s, q))
  # factor-outlier multipliers (#189): deterministic start at 1, so a fit
  # without them consumes the random stream exactly as before
  fo <- if(factor_outliers) init("fo", rep(1, t+s)) else NULL
  # fat-tail multipliers of the measurement errors (#189), likewise at 1
  kappa <- if(fat_tails) init("kappa", matrix(1, t, n)) else NULL
  kappa_inv_sum <- NULL

  # initialize progress bar; NULL when quiet, since the bar writes with cat()
  # and so cannot be silenced from outside the call (#118)
  pb <- if(verbose) txtProgressBar(style = 3) else NULL

  # what does not change between sweeps, including the tally of rho
  # stationarity-screen fallbacks, reported once after the chain
  ctx <- sweep_context_fcast(Ymat = Ymat, q = q, n = n, t = t, p = p, s = s,
                             inventory = inventory, Gmat_prealloc = Gmat_prealloc,
                             priors = priors, control = control,
                             stochastic_volatility = stochastic_volatility,
                             serial_correlation = serial_correlation,
                             factor_outliers = factor_outliers,
                             fat_tails = fat_tails)
  rho_tally <- ctx$rho_tally

  # restore the caller's graphics state once, however this function exits
  if(plots == TRUE){
    oldpar <- par(no.readonly = TRUE)
    on.exit(par(oldpar), add = TRUE)
  }

  # loop until sampling complete
  for(jx in 1:(burn_in + length_sample*thinning)){

    if(!is.null(pb)) setTxtProgressBar(pb, jx/(burn_in + length_sample * thinning))

    st <- gibbs_sweep_fcast(list(f = f, lambda = lambda, phi = phi, sigma = sigma, rho = rho,
                                 h = h, omega = omega, Xmat = Xmat, indicators = indicators,
                                 fo = fo, kappa = kappa),
                            ctx)
    f <- st$f; lambda <- st$lambda; phi <- st$phi; sigma <- st$sigma; rho <- st$rho
    h <- st$h; omega <- st$omega; Xmat <- st$Xmat; indicators <- st$indicators
    fo <- st$fo; kappa <- st$kappa

    # 4. track a fixed random subset of the augmented data as a convergence check
    check_sample <- Xmat[checks]
    if(jx == 1){
      chain[jx,] <- check_sample
    } else {
      chain[jx,] <- (chain[jx-1,]*(jx-1) + check_sample)/jx
    }

    # plot factors and stochastic volatility
    if(plots == TRUE && jx %% max(1, floor(burn_in/10)) == 0){

      pdat <- ts(cbind(f,h)[(s+1):(t+s),],
                 start = time(Ymat)[1],
                 frequency = frequency(Ymat))
      colnames(pdat) <- c(paste("Factor",1:q),"SV")
      plot(pdat, ylim = c(-2.5,1), xlab = NULL, ylab = NULL, main = NA)
      title(main = paste0("Iteration ",jx, ", (max. Eigenvalue ",
                          round(abs(eigen(companion_fcast(phi,p,q))$values[1]),4),")"),
            sub = paste0("SV process: omega ", round(omega,6)))

      # live trace plots of three tracked entries; the after-the-fact version
      # is plot(fit$draws) (#110)
      plot(coda::mcmc(chain[c(1:jx), sample(100,3,replace = FALSE)]))

    }

    # 5. start saving draws upon convergence
    if(jx > burn_in & jx %% thinning == 0){

      # with factor outliers the stored log-sd is that of exp(2h) * o, which
      # is the variance run_evaluation_fcast() redraws the factors with (#189)
      h_store <- if(is.null(fo)) h else h + 0.5*log(fo)
      theta_out[(jx - burn_in)/thinning,] <- list2theta_fcast(lambda, phi, diag(sigma), diag(rho), Xmat, h_store)
      omega_out[(jx - burn_in)/thinning] <- omega
      # E[1/kappa] per cell, the weight the evaluation phase needs (#189)
      if(!is.null(kappa)){
        kappa_inv_sum <- if(is.null(kappa_inv_sum)) 1/kappa else kappa_inv_sum + 1/kappa
      }

    }
  }

  if(!is.null(pb)) close(pb)
  warn_rho_fallback(rho_tally, control)

  # attributes rather than further return values: the rotation and
  # identification steps take the packed matrix itself, and fcast_dfm() reads
  # these off before dropping theta_out.
  #
  # `final_state` is the UNROTATED state the loop finished in, which is the
  # only state a continuation can resume from - the sampler runs unidentified,
  # so rotating it would start the next leg from a draw the next leg's own
  # rotation reference knows nothing about (#117).
  attr(theta_out, "omega") <- omega_out
  attr(theta_out, "final_state") <- list(f = f, lambda = lambda, phi = phi,
                                         sigma = sigma, rho = rho, h = h,
                                         omega = omega, Xmat = Xmat,
                                         indicators = indicators)
  if(!is.null(fo)) attr(theta_out, "final_state")$fo <- fo
  if(!is.null(kappa)){
    attr(theta_out, "final_state")$kappa <- kappa
    attr(theta_out, "kappa_eval") <- length_sample/kappa_inv_sum
  }
  return(theta_out)

}


#' What one multi-factor sweep needs that does not change between sweeps
#'
#' @noRd
sweep_context_fcast <- function(Ymat, q, n, t, p, s, inventory, Gmat_prealloc, priors,
                                control, stochastic_volatility, serial_correlation,
                                factor_outliers = FALSE, fat_tails = FALSE){

  Llist <- get_distributed_lags(inventory)
  # every series below the highest frequency, the target included: they enter
  # the factor draw through their own observations, latent weeks integrated out
  low_ix <- which(inventory$freq < max(inventory$freq))

  list(Ymat = Ymat, q = q, n = n, t = t, p = p, s = s, inventory = inventory,
       Gmat_prealloc = Gmat_prealloc, Llist = Llist,
       low_ix = low_ix,
       low_obs = lapply(low_ix, function(ix) series_obs(Ymat, ix, Llist, t, s)),
       priors = priors, control = control,
       stochastic_volatility = stochastic_volatility,
       serial_correlation = serial_correlation,
       factor_outliers = factor_outliers,
       fat_tails = fat_tails,
       # for each low-frequency series, the observation period each week belongs
       # to, as in run_sampling(): weeks up to the first observation are period
       # 1, weeks after the last are NA (#189)
       low_period = lapply(low_ix, function(ix){
         tau <- which(Ymat[, ix] != 0)
         j <- findInterval(seq_len(t), tau, left.open = TRUE) + 1L
         j[j > length(tau)] <- NA_integer_
         j
       }),
       # the series whose multipliers are drawn per week (#189)
       kappa_weekly_ix = setdiff(seq_len(n), low_ix),
       # tally of rho stationarity-screen fallbacks, reported once after the chain
       rho_tally = new_rho_tally(inventory$key))

}


#' One sweep of the multi-factor Gibbs sampler
#'
#' A function of its own, as [gibbs_sweep()] is for [ind_dfm()], so that
#' `dev/geweke_fcast.R` tests the sampler's actual sequence of draws.
#'
#' @param state `f`, `lambda`, `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`,
#'   `indicators`, in the sampler's own types.
#' @param ctx From [sweep_context_fcast()].
#'
#' @return `state`, updated.
#'
#' @noRd
gibbs_sweep_fcast <- function(state, ctx){

  f <- state$f; lambda <- state$lambda; phi <- state$phi; sigma <- state$sigma
  rho <- state$rho; h <- state$h; omega <- state$omega; Xmat <- state$Xmat
  indicators <- state$indicators
  # factor-outlier multipliers (#189), NULL without them
  o <- if(isTRUE(ctx$factor_outliers)) state$fo else NULL
  # measurement-error multipliers (#189), t x n, NULL without fat tails; every
  # draw below then runs its Gaussian code
  kappa <- if(isTRUE(ctx$fat_tails)) state$kappa else NULL
  Ymat <- ctx$Ymat; q <- ctx$q; n <- ctx$n; t <- ctx$t; p <- ctx$p; s <- ctx$s
  Llist <- ctx$Llist; inventory <- ctx$inventory; priors <- ctx$priors
  control <- ctx$control; Gmat_prealloc <- ctx$Gmat_prealloc

  Gmat <- get_gmat(Gmat_prealloc, Llist, rho, lambda, s, t, n)

  # 0. augment data
  Xmat <- draw_augmented_data_fcast(Ymat, Gmat, f, rho, sigma, n, t, return_sample = TRUE,
                                    kappa = kappa)

  # 1. draw factors (conditional on model parameters). The factors and the
  # low-frequency series' unobserved weeks are one grouped draw (#169 for
  # ind_dfm(), #188 here): f from those series' actual observations, with the
  # weeks integrated out, and then the weeks given f. Conditioning f on imputed
  # weeks instead is what froze the nowcast: each pinned the other, for an
  # effective sample size of about 6 per 1,000 draws on the WAI panel.
  lam <- as.matrix(lambda)
  rh <- diag(rho)
  sg <- diag(sigma)
  regs <- lapply(seq_along(ctx$low_ix), function(j){
    ix <- ctx$low_ix[j]
    obs <- ctx$low_obs[[j]]
    reg <- collapsed_regression(obs, rh[ix])
    # fat tails: observation j's error variance is sigma * w_j * kappa_j, and
    # its multiplier sits in every week of its period, so in the cell at its
    # own date (#189)
    w <- if(is.null(kappa)) reg$w else reg$w * kappa[obs$tau, ix]
    # the q loadings in f's time-major order: column (tau - 1) q + k
    list(A = kronecker(reg$A, Matrix(lam[ix, ], 1, q)), r = reg$r, w = w,
         sigma = rep(sg[ix], length(reg$r)))
  })
  # stacked into one regression: the series' observations are independent given
  # f, so this is the same posterior with one sparse product instead of one per
  # series
  if(length(regs)){
    regs <- list(list(A = do.call(rbind, lapply(regs, `[[`, "A")),
                      r = unlist(lapply(regs, function(g) as.numeric(g$r))),
                      w = unlist(lapply(regs, `[[`, "w")),
                      sigma = unlist(lapply(regs, `[[`, "sigma"))))
  }
  # with factor outliers the innovation variance is exp(2h) * o (#189)
  f <- draw_factors_fcast(Xmat = Xmat, Gmat = Gmat, n = n, q = q, p = p, s = s, t = t,
                          lambda = lambda, phi = phi, sigma = sigma,
                          h = if(is.null(o)) h else h + 0.5*log(o), rho = rho,
                          collapsed_ix = ctx$low_ix, collapsed = regs, kappa = kappa)
  Xmat <- draw_low_latent_fcast(Xmat, Gmat, f, rho, sigma, ctx, kappa = kappa)

  # 2. draw stochastic volatility. The indicators are drawn directly before h,
  # from the current f: Del Negro & Primiceri (2015), Algorithm 2.
  #
  # With factor outliers (#189) o is drawn first, given f and h, and the
  # indicators and h then see the innovations divided by sqrt(o), as in
  # ind_dfm() (#182): a week's extreme common shock is carried by o.
  if(!is.null(o)){
    o <- draw_factor_outliers_fcast(f = f, phi = phi, h = h, p = p, q = q, s = s, t = t,
                                    nu = priors$factor_outliers$nu)
  }
  if(ctx$stochastic_volatility){

    indicators <- draw_indicators_fcast(h, f, phi, n, p, q, s, t, control, o = o)
    h <- draw_volatility_fcast(f = f, phi = phi, n = n, q = q, p = p, s = s, t = t,
                               omega = omega, indicators = indicators, Ymat = Ymat,
                               control = control, o = o)

  }
  h_eff <- if(is.null(o)) h else h + 0.5*log(o)

  # 3. draw model parameters (conditional on factors and volatility)
  Zmat <- get_zmat_fcast(f = f, n = n, t = t, s = s, Llist = Llist, rho = rho)
  lambda <- draw_lambda_fcast(Xmat = Xmat, Ymat = Ymat, Zmat = Zmat, sigma = sigma,
                              rho = rho, n = n, q = q, t = t, inventory = inventory,
                              prior = priors$lambda, kappa = kappa)

  # sigma conditions on the lambda just drawn
  Gmat <- get_gmat(Gmat_prealloc, Llist, rho, lambda, s, t, n)
  sigma <- draw_sigma_fcast(Xmat = Xmat, Ymat = Ymat, Gmat = Gmat, f = f, n = n, t = t,
                            inventory = inventory, rho = rho, sigma = sigma,
                            prior = priors$sigma, control = control, kappa = kappa)

  # the weekly series' multipliers, given the sigma just drawn (#189), with
  # ind_dfm()'s draw_kappa() on the stacked factors
  if(!is.null(kappa)){
    Xt <- Xmat[-1, , drop = FALSE] - Xmat[-nrow(Xmat), , drop = FALSE] %*% rho
    Xv <- t(as.matrix(Xt))
    dim(Xv) <- c(n*(t-1), 1)
    kappa <- draw_kappa(Xvec_tilde = Xv, Gmat = Gmat, f = matrix(t(f)), n = n, t = t,
                        x1 = Xmat[1, ], sigma = sigma, kappa = kappa,
                        ix = ctx$kappa_weekly_ix, nu = priors$kappa$nu)
  }
  phi <- draw_phi_fcast(f = f, h = h_eff, p = p, q = q, t = t, s = s, phi_old = phi)

  # omega (the variance of h's own innovations) exists solely to draw the
  # volatility PATH, so it is pointless when stochastic volatility is off.
  if(ctx$stochastic_volatility) omega <- draw_omega_fcast(h, t, p, s, omega_old = omega,
                                                          prior = priors$omega, control = control)

  if(ctx$serial_correlation){
    rho <- draw_rho_fcast(Xmat = Xmat, f = f, n = n, t = t, s = s, sigma = sigma,
                          lambda = lambda, Llist = Llist, inventory = inventory,
                          prior = priors$rho, control = control, tally = ctx$rho_tally,
                          skip = ctx$low_ix, rho_old = diag(rho), kappa = kappa)
  }

  # 4. Low-frequency series: rho, sigma and lambda again, this time from the
  # observations themselves, with their latent weeks integrated out (#170 for
  # ind_dfm()). Given imputed weekly errors rho can only take tiny steps, as the
  # data identify it through rho^4 (monthly) or rho^12 (quarterly) alone. Their
  # weeks are then redrawn given the new parameters, so the state stays a draw
  # from the joint conditional.
  if(length(ctx$low_ix)){
    lam <- as.matrix(lambda)
    sg <- diag(sigma)
    rh <- diag(rho)
    for(j in seq_along(ctx$low_ix)){
      ix <- ctx$low_ix[j]
      obs <- ctx$low_obs[[j]]
      k_obs <- if(!is.null(kappa)) kappa[obs$tau, ix] else NULL
      draw <- draw_low_frequency_fcast(obs, f = f, lambda = lam[ix, ], rho = rh[ix],
                                       draw_rho = ctx$serial_correlation,
                                       prior_sigma = priors$sigma, prior_rho = priors$rho,
                                       prior_lambda = priors$lambda, control = control,
                                       kappa = k_obs, nu = priors$kappa$nu)
      lam[ix, ] <- draw$lambda
      sg[ix] <- draw$sigma
      rh[ix] <- draw$rho
      if(!is.null(kappa)){
        # weeks after the last observation are informed by nothing once the
        # latent weeks are integrated out, so theirs come from the prior
        per <- ctx$low_period[[j]]
        kc <- draw$kappa[per]
        miss <- is.na(per)
        kc[miss] <- 1/rgamma(sum(miss), shape = priors$kappa$nu/2, rate = priors$kappa$nu/2)
        kappa[, ix] <- kc
      }
    }
    lambda <- Matrix(lam)
    sigma <- Diagonal(x = sg)
    rho <- Diagonal(x = rh)
    Gmat <- get_gmat(Gmat_prealloc, Llist, rho, lambda, s, t, n)
    Xmat <- draw_low_latent_fcast(Xmat, Gmat, f, rho, sigma, ctx, kappa = kappa)
  }

  out <- list(f = f, lambda = lambda, phi = phi, sigma = sigma, rho = rho, h = h,
              omega = omega, Xmat = Xmat, indicators = indicators)
  if(!is.null(o)) out$fo <- o
  if(!is.null(kappa)) out$kappa <- kappa
  out

}


#' Draw the factor-outlier multipliers (multi-factor)
#'
#' The q factors' innovation in week `t` is `exp(h_t) * sqrt(o_t) * z_t`, one
#' `o_t ~ IG(nu/2, nu/2)` shared by the factors, so given f, phi and h,
#' `o_t | . ~ IG((nu + q)/2, (nu + sum_k e_tk^2 exp(-2 h_t))/2)`. The first `p`
#' periods have no residual and keep `o = 1` (#189).
#'
#' @noRd
#' @importFrom stats rgamma
draw_factor_outliers_fcast <- function(f, phi, h, p, q, s, t, nu){

  err <- f[seq(1+p,t+s),,drop=FALSE] - Reduce('+', lapply(1:p, function(px){
    f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% as.matrix(phi[[px]])}))
  e2 <- rowSums(err^2) * exp(-2*as.numeric(h)[seq(1+p, t+s)])
  c(rep(1, p), 1/rgamma(length(e2), shape = (nu + q)/2, rate = (nu + e2)/2))

}


#' Redraw the low-frequency series' latent weeks given the factors
#'
#' Observed cells are held at their values, as in
#' [draw_augmented_data_fcast()].
#'
#' @noRd
draw_low_latent_fcast <- function(Xmat, Gmat, f, rho, sigma, ctx, kappa = NULL){

  if(!length(ctx$low_ix)) return(Xmat)
  gf <- as.numeric(Gmat %*% matrix(t(f)))
  dim(gf) <- c(ctx$n, ctx$t - 1)
  rh <- diag(rho)
  sg <- diag(sigma)
  for(j in seq_along(ctx$low_ix)){
    ix <- ctx$low_ix[j]
    Xmat[, ix] <- draw_series_latent(ctx$low_obs[[j]], gf[ix, ], rh[ix], sg[ix], ctx$t,
                                     kv = if(is.null(kappa)) NULL else kappa[, ix])
  }
  Xmat

}


#' A low-frequency series' rho, sigma and q loadings, latent weeks integrated out
#'
#' [draw_low_frequency()] for `q` factors: rho and sigma by the shared
#' [collapsed_rho_sigma()], then the loadings from their normal conditional, a
#' regression on the `q` quasi-differenced aggregated factors.
#'
#' @param f The factors, `(t + s) x q`.
#' @param lambda The series' `q` loadings.
#'
#' @noRd
#' @importFrom stats rnorm
draw_low_frequency_fcast <- function(obs, f, lambda, rho, draw_rho, prior_sigma, prior_rho,
                                     prior_lambda, control, grid_size = 401L,
                                     kappa = NULL, nu = NULL){

  m <- length(obs$y)
  q <- length(lambda)
  # fat tails (#189), as in draw_low_frequency(): observation j's error has
  # variance sigma * w_j * kappa_j
  fat <- !is.null(kappa)
  ik <- if(fat) 1/kappa else 1
  fb <- as.matrix(obs$B %*% f)                  # m x q
  fb1 <- as.numeric(as.matrix(obs$B1 %*% f))    # q
  e <- obs$y - as.numeric(fb %*% lambda)
  e0 <- c(-sum(fb1 * lambda), e[-m])

  gaps <- obs$g
  first <- seq_len(m) == 1L
  rs <- collapsed_rho_sigma(e, e0, gaps, first, rho, draw_rho, prior_sigma$c0, prior_sigma$d0,
                            prior_rho, control, grid_size = grid_size, ik = ik, fat = fat)
  rho <- rs$rho
  sigma <- rs$sigma

  rg <- rho^gaps
  w <- skip_weights(rho, gaps + as.integer(first))
  x <- fb - rg * rbind(fb1, fb[-m, , drop = FALSE])
  r <- obs$y - rg * c(0, obs$y[-m])
  if(fat) w <- w * kappa
  xw <- x / w
  prec <- diag(1/prior_lambda$B0, q) + crossprod(xw, x)/sigma
  rhs <- prior_lambda$b0/prior_lambda$B0 + as.numeric(crossprod(xw, r))/sigma
  R <- chol(prec)
  mu <- backsolve(R, forwardsolve(t(R), rhs))
  lambda <- mu + backsolve(R, rnorm(q))

  # kappa | lambda, rho, sigma, f, y: one per observation, conjugate
  if(fat){
    w0 <- w / kappa
    u <- r - as.numeric(x %*% lambda)
    kappa <- 1/rgamma(m, shape = (nu + 1)/2, rate = (nu + u^2/(sigma*w0))/2)
  }

  list(lambda = as.numeric(lambda), sigma = sigma, rho = rho, kappa = kappa)

}


#' Draw the latent factors (multi-factor)
#'
#' @noRd
#' @importFrom stats rnorm
draw_factors_fcast <- function(Xmat, Gmat, n, q, p, s, t, lambda, phi, sigma, h, rho,
                            return_sample = TRUE, collapsed_ix = integer(),
                            collapsed = list(), kappa = NULL){

  # See section 2.5 Estimation
  Xmat_tilde <- Xmat[-1,] - Xmat[-nrow(Xmat),] %*% rho
  Xvec_tilde <- t(Xmat_tilde)
  dim(Xvec_tilde) <- c(n*(t-1),1)

  H <- Reduce("+",lapply(1:p, function(px){

    cbind(rbind(Matrix(0,q*px,q*(t+s-px)),
                kronecker(Diagonal(t+s-px), -phi[[px]])),
          Matrix(0,q*(t+s),q*px))

  })) + Diagonal(n = q*(t+s))

  # one volatility path shared by all q factors, hence rep(h, each = q)
  V <- Diagonal(x = exp(2*rep(h, each = q)))
  F0 <- t(H) %*% solve(V) %*% H

  # Calculate conditional posterior of the factors. Series in collapsed_ix enter
  # through their own observations below instead (each regression's A carries
  # the series' q loadings already).
  # fat tails (#189): rows 2..t, series within week, each over sigma_i * kappa_it
  W_kappa <- function(sigma_inv){
    if(is.null(kappa)) Diagonal(n = t-1) %x% Diagonal(x = sigma_inv)
    else Diagonal(x = as.numeric(sigma_inv / t(kappa[-1, , drop = FALSE])))
  }
  if(length(collapsed_ix)){
    sigma_inv <- 1/diag(sigma)
    sigma_inv[collapsed_ix] <- 0
    # The collapsed series' rows carry weight exactly zero, so they are dropped
    # before the products rather than multiplied by zero (#200). They are the
    # wide rows of Gmat, a distributed lag over a month or a quarter for each of
    # the q factors, so on the WAI panel they hold most of its non-zeros, and
    # multiplying them was a large share of a draw. The rows kept are summed in
    # the same order as before, so the result is unchanged.
    w <- if(is.null(kappa)) rep(sigma_inv, t-1) else as.numeric(sigma_inv / t(kappa[-1, , drop = FALSE]))
    keep <- which(w != 0)
    Gk <- Gmat[keep, , drop = FALSE]
    GtW <- t(Gk) %*% Diagonal(x = w[keep])
    F1 <- F0 + GtW %*% Gk
    rhs <- GtW %*% Xvec_tilde[keep, , drop = FALSE]
    for(reg in collapsed){
      A_w <- t(reg$A) %*% Diagonal(x = 1/(reg$sigma * reg$w))
      F1 <- F1 + A_w %*% reg$A
      rhs <- rhs + A_w %*% reg$r
    }
    F1 <- forceSymmetric(F1)
    f1 <- solve(F1, rhs)
  } else {
    # t(Gmat) %*% W once, for both products (#200); this branch runs once per
    # kept draw in run_evaluation_fcast()
    W <- if(is.null(kappa)) Diagonal(n = t-1) %x% solve(sigma) else W_kappa(1/diag(sigma))
    GtW <- t(Gmat) %*% W
    F1 <- forceSymmetric(F0 + GtW %*% Gmat)
    f1 <- solve(F1, GtW %*% Xvec_tilde)
  }

  if(return_sample){

    f <- f1 + solve(chol(F1), rnorm(q*(t+s)))

  } else {

    f <- f1

  }

  dim(f) <- c(q,t+s)
  as.matrix(t(f))

}


#' Draw the (common) stochastic volatility path (multi-factor)
#'
#' @noRd
#' @importFrom stats rnorm quantile
draw_volatility_fcast <- function(f, phi, n, q, p, s, t, omega, indicators, Ymat, control,
                                  o = NULL){

  #  See appendix A.2 Stochastic Volatility
  err <- rbind(matrix(0,p,q),
               f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
                 f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[[px]]})))
  # net of the factor-outlier multipliers, as in draw_indicators_fcast() (#189)
  if(!is.null(o)) err <- as.matrix(err) / sqrt(o)

  w <- log(matrix(t(err))^2 + control$sv_offset)

  # maps the single volatility path onto all q factor errors
  W <- Diagonal(n = (t+s)) %x% Matrix(2,q,1)

  N <- cbind(rbind(Matrix(0,1,t+s-1),
                   kronecker(Diagonal(t+s-1), -1)),
             Matrix(0, t+s,1)) + Diagonal(n = (t+s))

  Q0 <- t(N) %*% solve(Diagonal(x = rep(omega,t+s))) %*% N # precision matrix

  # simulate from approximated chi-log square distribution using the mixture
  # constants defined in samplers.R
  nx <- indicators
  xi <- Diagonal(x = NMIX_VAR[nx])
  mu <- Matrix(NMIX_MEAN[nx] - 1.2704, q*(t+s), 1)

  # Calculate conditional posterior of the stochastic volatility (Appendix A.2)
  Q1 <- forceSymmetric(Q0 + t(W) %*% solve(xi) %*% W)
  q1 <- solve(Q1, t(W) %*% solve(xi) %*% (w - mu))

  h <- as.matrix(q1 + solve(chol(Q1), rnorm((t+s))) + control$jitter)

  # center and scale volatility which is necessary for identification
  h <- (h - quantile(h)[2]) * (0.01 / (quantile(h)[4] - quantile(h)[2]))

  return(h)

}


#' Draw the mixture indicators (multi-factor)
#'
#' @noRd
#' @importFrom stats dnorm
draw_indicators_fcast <- function(h, f, phi, n, p, q, s, t, control, o = NULL){

  #  See appendix A.2 Stochastic Volatility
  err <- rbind(matrix(0,p,q),
               f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
                 f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[[px]]})))
  # net of the factor-outlier multipliers (#189)
  if(!is.null(o)) err <- as.matrix(err) / sqrt(o)

  w <- log(matrix(t(err))^2 + control$sv_offset)

  # component densities as a (q*(t+s)) x 7 matrix, built with one vectorized
  # dnorm() call per mixture component. h is indexed by ceiling(tx/q) because
  # the single volatility path is shared across the q factors.
  wv <- as.numeric(w)
  base_mean <- 2 * as.numeric(h)[ceiling(seq_len(q*(t+s))/q)]
  dens <- vapply(seq_len(7), function(px){
    NMIX_PROB[px] * dnorm(x = wv, mean = base_mean + NMIX_MEAN[px] - 1.2704, sd = NMIX_SD[px])
  }, numeric(q*(t+s)))

  vapply(seq_len(q*(t+s)), function(tx){
    sample(x = 1:7, size = 1, prob = dens[tx,])
  }, integer(1))

}


#' Draw the augmented (latent) dataset (multi-factor)
#'
#' @noRd
#' @importFrom stats rnorm
draw_augmented_data_fcast <- function(Ymat, Gmat, f, rho, sigma, n, t, return_sample = TRUE,
                                      kappa = NULL){

  Yvec <- t(Ymat)
  dim(Yvec) <- c(n*t,1)

  # propose dataset
  Smat <- Diagonal(x = sapply(1:t, function(tx) as.integer(Ymat[tx,] != 0)))
  Kmat <- cbind(rbind(Matrix(0,n, n*(t-1)),
                      kronecker(Diagonal(t-1), -rho)),
                Matrix(0,(t)*n,n)) + Diagonal(n = n*t)

  # the innovations' precision, series within week; with fat tails each cell
  # over sigma_i * kappa_ti (#189)
  Sigma_inv <- if(is.null(kappa)){
    solve(Diagonal(n = t) %x% sigma)
  } else {
    Diagonal(x = as.numeric(1/(Matrix::diag(sigma) * t(kappa))))
  }
  P0 <- t(Kmat) %*% Sigma_inv %*% Kmat

  V1 <- solve(Diagonal(x = 1e-9, n = t*n))

  # Calculate conditional posterior of the factors, see Appendix A.3
  P1 <- forceSymmetric(P0 + t(Smat) %*% (t(Smat) %*% V1 %*% Smat) %*% Smat)
  p1 <- solve(P1, t(Kmat) %*% Sigma_inv %*%
                rbind(Matrix(0,n,1), Gmat %*% matrix(t(f))) +
                t(Smat) %*% (t(Smat) %*% V1 %*% Smat) %*% Yvec)

  Xvec <- as.matrix(p1 + solve(chol(P1), rnorm((t*n))))

  dim(Xvec) <- c(n,t)
  t(Xvec)

}


#' Draw the factor loadings (multi-factor, unrestricted)
#'
#' No identifying restriction is imposed here - that is what makes the
#' post-hoc rotation in [run_rotation_fcast()] necessary.
#'
#' @noRd
#' @importFrom stats rnorm
draw_lambda_fcast <- function(Xmat, Ymat, Zmat, sigma, rho, n, q, t, inventory, prior,
                              kappa = NULL){

  # See appendix A.4 Conditional distributions of Remaining Parameters: Factor Loadings
  Xmat_tilde <- Xmat[-1,] - Xmat[-nrow(Xmat),] %*% rho
  Xvec_tilde <- t(Xmat_tilde)
  dim(Xvec_tilde) <- c(n*(t-1),1)

  # uninformative priors
  # STRUCTURAL: the loadings must stay diffuse for the post-hoc rotation to
  # identify the model; see dfm_priors()
  b0 <- Matrix(prior$b0,n*q,1)
  B0 <- Diagonal(x = prior$B0, n = n*q)

  # Conditional posterior distribution of the factor loadings lambda; with fat
  # tails each cell of rows 2..t is weighted by 1/(sigma_i * kappa_it) (#189)
  W <- if(is.null(kappa)){
    Diagonal(t-1) %x% solve(sigma)
  } else {
    Diagonal(x = as.numeric((1/diag(sigma)) / t(kappa[-1, , drop = FALSE])))
  }
  B1 <- solve(B0) + t(Zmat) %*% W %*% Zmat
  b1 <- solve(B1, solve(B0) %*% b0 + t(Zmat) %*% W %*% Xvec_tilde)

  lambda <- b1 + solve(chol(forceSymmetric(B1)),rnorm(n*q))
  dim(lambda) <- c(n,q)

  return(lambda)

}


#' Draw the measurement error variances (multi-factor)
#'
#' @noRd
#' @importFrom stats rgamma
draw_sigma_fcast <- function(Xmat, Ymat, Gmat, f, n, t, inventory, rho, sigma, prior, control,
                             kappa = NULL){
  # See appendix A.4: Measurement Error Covariance Matrix

  Xmat_tilde <- Xmat[-1,] - Xmat[-nrow(Xmat),] %*% rho
  Xvec_tilde <- t(Xmat_tilde)
  dim(Xvec_tilde) <- c(n*(t-1),1)

  # get errors
  Xfit <- Gmat %*% matrix(t(f))
  U <- Xvec_tilde - Xfit
  dim(U) <- c(n,t-1)
  U <- t(U)

  # draw measurement equation variance
  Diagonal(x = sapply(1:n, function(ix){

    # this prior choice is uninformative
    c0 <- prior$c0
    d0 <- prior$d0

    # posterior
    # t observations: the t-1 quasi-differenced rows and the first row, which
    # has mean zero, as in draw_sigma()
    c1 <- c0 + t
    d1 <- if(is.null(kappa)){
      d0 + t(U[,ix]) %*% U[,ix] + Xmat[1,ix]^2
    } else {
      # each squared error over its multiplier (#189)
      d0 + sum(U[,ix]^2 / kappa[-1, ix]) + Xmat[1,ix]^2 / kappa[1, ix]
    }

    # sample from inverse gamma distribution
    1/rgamma(n = 1,
             shape = c1/2,
             rate = d1/2) + control$jitter # add tiny amount of noise to avoid singularities

  }))

}


#' Draw the serial correlation of measurement errors (multi-factor)
#'
#' @noRd
#' @importFrom stats rnorm
draw_rho_fcast <- function(Xmat, f, n, t, s, sigma, lambda, Llist, inventory, prior, control,
                           tally = NULL, skip = integer(), rho_old = NULL, kappa = NULL){

  # See appendix A.4: Autocorrelation of Measurement Errors
  Xfit <- Reduce("+", lapply(0:s, function(sx){

    f[seq(from = 1+s-sx, to = t+s-sx),] %*% t(Llist[[as.character(sx)]] %*% lambda)

  }))

  E <- Xmat - Xfit

  Diagonal(x = sapply(1:n, function(nx){

    # drawn by draw_low_frequency_fcast() instead, from their observations
    if(nx %in% skip) return(rho_old[nx])

    # prior
    r0 <- prior$r0
    R0 <- prior$R0

    # posterior; with fat tails the innovation at week t is over sigma * kappa_t (#189)
    if(is.null(kappa)){
      R1 <- solve(solve(R0) + solve(sigma[nx,nx]) * t(E[-nrow(E),nx]) %*% E[-nrow(E),nx])
      r1 <- R1 %*% (solve(R0) %*% r0 + solve(sigma[nx,nx]) %*% t(E[-nrow(E),nx]) %*% E[-1,nx])
    } else {
      ik <- 1/kappa[-1, nx]
      R1 <- 1/(1/R0 + sum(ik * E[-nrow(E),nx]^2)/sigma[nx,nx])
      r1 <- R1 * (r0/R0 + sum(ik * E[-nrow(E),nx] * E[-1,nx])/sigma[nx,nx])
    }

    # Initialize stationarity check
    check <- FALSE
    count <- 0
    while(!check){

      # draw rho_i
      rho_i <- rnorm(1, r1, sqrt(R1)) + control$jitter # avoid exact zeros
      count <- count + 1

      # run checks
      # Counted, not warned about here: this runs inside the per-iteration
      # loop, so a warning would fire once per series per draw.
      # run_sampling_fcast() reports the total once the chain is done (#118).
      if(count > control$rho_max_tries){
        rho_i <- control$rho_fallback
        count_rho_fallback(tally, nx)
      }
      check <- abs(rho_i) < control$rho_max

    }

    return(rho_i)

  }))

}


#' Draw the VAR coefficients by Metropolis-Hastings (multi-factor)
#'
#' Unlike the conjugate Gibbs step used by the single-factor model, the
#' multi-factor VAR coefficients are updated one at a time with a Beta
#' random-walk proposal, rejecting draws that would make the companion_fcast
#' matrix non-stationary (or a diagonal element negative).
#'
#' @noRd
#' @importFrom stats rbeta runif
#' @importFrom methods as
draw_phi_fcast <- function(f, h, p, q, t, s, phi_old){

  # dependent variable
  m <- matrix(t(f[(1+p):nrow(f),]))

  # construct independent variables
  Mx <- do.call(cbind, lapply(c(1:p), function(px) f[c((p+1-px):(t+s-px)),]))
  M <- as(kronecker(Matrix(1,t+s-p,1), kronecker(Diagonal(q), Matrix(1,1,q*p))), "TsparseMatrix")
  M@x <- as.vector(t(Mx[rep(1:nrow(Mx), each = q),]))

  # covariance matrix
  V <- Diagonal(x = exp(2*rep(h[(1+p):(nrow(h)),], each = q)))

  diag_elements <- list2vec_fcast(lapply(1:p, function(px) diag(q)))

  # propose coefficients
  a_old <- list2vec_fcast(phi_old) # old vector
  a_new <- list2vec_fcast(phi_old) # proposal

  # draw proposals for each autoregressive coefficient and evaluate
  for(ix in 1:(p*q^2)){

    # propose new coefficient from random walk
    if(diag_elements[ix] == 1){
      a_new[ix] <- (rbeta(1,p^2,p^2)-0.5)*2
    } else {
      a_new[ix] <- (rbeta(1,(p*q)^2,(p*q)^2)-0.5)*2
    }

    # get fitted values and errors
    err_new <- m - M %*% a_new
    err_old <- m - M %*% a_old

    # evaluate density
    cj <- -0.5 * (t(err_new) %*% solve(V) %*% err_new)/t
    dj <- -0.5 * (t(err_old) %*% solve(V) %*% err_old)/t

    # we accept the proposal according to the following acceptance probability
    lratio <- min(exp(cj-dj), 1)

    # check if its finite, otherwise set to one (accept new draw)
    if(!is.finite(lratio)) lratio <- 1

    # stationarity check
    a_check <- a_new
    dim(a_check) <- c(q*p,q)
    stat_check <- abs(eigen(companion_fcast(vec2list_fcast(a_check, p, q), p, q))$values)[1] > 1

    # positivity check
    pos_check <- ((a_new[ix] < 0) & (diag_elements[ix] == 1))

    # we reject the proposed value if the likelihood ratio is lower than a
    # uniformly drawn value, or the new phi is not stationary
    if((runif(1) > lratio) | stat_check | pos_check){

      a_new[ix] <- a_old[ix]

    }
  }

  dim(a_new) <- c(q*p,q)
  vec2list_fcast(a_new, p, q)

}


#' Draw the stochastic volatility state equation variance (multi-factor)
#'
#' @noRd
#' @importFrom stats rgamma
draw_omega_fcast <- function(h, t, p, s, omega_old, prior, control){

  # lag-1 differences of the volatility path from period s+1 on. max(s, 1) and
  # not s: for a single-frequency panel (s = 0) the second index would be
  # 0:(nrow(h)-1), from which R drops the zero, so the two operands differed in
  # length by one and the subtraction recycled with a warning (#147). Identical
  # to h[(s+1):N] - h[s:(N-1)] for every s >= 1.
  lo <- max(s, 1L)
  m <- matrix(h[(lo+1):nrow(h),] - h[lo:(nrow(h)-1),])

  # this prior choice is uninformative
  c0 <- prior$c0
  d0 <- prior$d0

  # posterior
  c1 <- c0 + t
  d1 <- d0 + t(m) %*% m

  # sample from inverse gamma distribution
  omega <- 1/rgamma(n = 1,
                    shape = c1/2,
                    rate = d1/2) + control$jitter # add tiny amount of noise to avoid singularities

  if(omega > control$omega_max) omega <- control$omega_max

  return(omega)

}


#' Regressor matrix for the multi-factor loading draw
#'
#' The single-factor [get_zmat()] is specialized to `q = 1` (see #43); this
#' is the general form, built the same way (#200): every `aux` term is
#' diagonal, so block `(i, k)` of the `((t-1)*n) x (n*q)` result is diagonal,
#' and the block diagonals are accumulated in a dense `(t-1) x n` matrix per
#' factor instead of summing `s + 2` Kronecker products of the full size. The
#' sum runs in the same `sx` order with the same multiply-then-add per element
#' as the old `Reduce("+", lapply(..., f %x% aux))`, which keeps the result
#' bit-identical.
#'
#' @noRd
get_zmat_fcast <- function(f, n, t, s, Llist, rho){

  q <- ncol(f)
  rd <- diag(rho)
  tm1 <- t - 1

  # the coefficient on each lag, as in get_zmat() (#166 on the index order)
  a <- lapply(0:(s+1), function(sx){
    if(sx == 0) diag(Llist[[as.character(0)]])
    else if(sx == s+1) -rd * diag(Llist[[as.character(s)]])
    else diag(Llist[[as.character(sx)]]) - rd * diag(Llist[[as.character(sx-1)]])
  })

  x <- unlist(lapply(seq_len(q), function(k){
    cmat <- NULL
    for(sx in 0:(s+1)){
      term <- outer(f[seq(from = 2+s-sx, to = t+s-sx), k], a[[sx + 1]])
      cmat <- if(is.null(cmat)) term else cmat + term
    }
    as.vector(cmat)
  }))

  # column (k-1) n + j holds the (j, j) entry of every block of factor k
  ii <- rep(seq.int(1L, by = n, length.out = tm1), times = n) + rep(seq.int(0L, n - 1L), each = tm1)
  sparseMatrix(i = rep(ii, q),
               j = rep(seq_len(n*q), each = tm1),
               x = x,
               dims = c(tm1 * n, n * q))

}
