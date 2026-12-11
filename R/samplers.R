# Gibbs samplers for the high-frequency dynamic factor model.
# All functions here are internal building blocks of ind_dfm().

# Seven-component normal mixture approximating the log chi-squared
# distribution (Kim, Shephard & Chib 1998; Primiceri 2005 Appendix), used by
# both draw_volatility() and draw_indicators(). Defined once here as plain
# numeric vectors rather than rebuilt as a data.frame on every call in the
# sampling loop.
NMIX_PROB <- c(0.00730,0.10556,0.00002,0.04395,0.34001,0.24566,0.25750)
NMIX_MEAN <- c(-10.12999,-3.97281,-8.56686,2.77786,0.61942,1.79518,-1.08819)
NMIX_VAR  <- c(5.79596,2.61369,5.17950,0.16735,0.64009,0.34023,1.26261)
NMIX_SD   <- sqrt(NMIX_VAR)

#' Run the MCMC sampling loop
#'
#' @noRd
#' @importFrom stats ts time frequency rnorm runif plot.ts
#' @importFrom utils txtProgressBar setTxtProgressBar
#' @importFrom graphics par
run_sampling <- function(Ymat, target, n, t, t2, p, s, length_sample, burn_in, thinning,
                         inventory, plots,Gmat_prealloc, fdat,
                         stochastic_volatility = TRUE, serial_correlation = TRUE,
                         fat_tails = FALSE,
                         time_varying_mean = FALSE,
                         factor_outliers = FALSE,
                         sv_process = "random_walk",
                         priors = dfm_priors("ind_dfm"),
                         control = dfm_control("ind_dfm"),
                         verbose = TRUE,
                         start = NULL){

  # fill in the priors whose published default is a rule in terms of t or p
  priors <- resolve_priors(priors, t = t, p = p)

  # preallocation of output matrices
  chain <- NULL # matrix(NA, burn_in + length_sample*thinning, 100)
  par_save <- list("f" = vector(mode = "list", length = length_sample),
                   "lambda" = vector(mode = "list", length = length_sample),
                   "phi" = vector(mode = "list", length = length_sample),
                   "h" = vector(mode = "list", length = length_sample),
                   "sigma" = vector(mode = "list", length = length_sample),
                   "omega" = vector(mode = "list", length = length_sample),
                   "rho" = vector(mode = "list", length = length_sample),
                   # the augmented data enter the output only as their mean, so a
                   # running sum is kept instead of every draw: one t x n matrix,
                   # not length_sample of them (7 GB at 10,000 draws on the WAI
                   # panel). Summed in draw order, it equals Reduce("+") exactly.
                   "Xmat_sum" = NULL,
                   "Xmat_n" = 0L,
                   # posterior mean of the fat-tail multipliers, as a running
                   # sum like Xmat's; NULL when fat_tails = FALSE (#180)
                   "kappa_sum" = NULL,
                   "ncast" = vector(mode = "list", length = length_sample))

  # burn-in parameter draws, kept only on request (#110). Parameters only: the
  # nowcast is a derived quantity the loop computes for retained draws, and
  # computing it for the burn-in too would change the cost of every fit for a
  # plotting convenience.
  keep_burn <- isTRUE(control$keep_draws) && isTRUE(control$keep_burn_in) &&
    burn_in > 0
  if(keep_burn){
    burn_save <- lapply(c("lambda", "phi", "h", "sigma", "omega", "rho"),
                        function(nm) vector(mode = "list", length = burn_in))
    names(burn_save) <- c("lambda", "phi", "h", "sigma", "omega", "rho")
  }

  # preallocations
  Llist <- get_distributed_lags(inventory)

  # random parameter starting values.
  #
  # Any block supplied in `start` is taken as given and its initialisation
  # below is skipped - and because `init()`'s second argument is a promise, a
  # skipped initialisation draws nothing. A complete `start` therefore consumes
  # no random numbers at all, which is what makes continuing a chain exact
  # rather than approximate; with `start = NULL` the stream is consumed exactly
  # as it always was. See dfm_control()'s "Where the chain starts" (#117).
  init <- function(nm, value) if(is.null(start[[nm]])) value else start[[nm]]

  phi <- init("phi", c(0.75,rep(0,p-1)))
  lambda <- init("lambda", Matrix(1,n,1))
  sigma <- init("sigma", Diagonal(x = runif(n), n = n))
  omega <- init("omega", 1e-2)
  h <- init("h", matrix(-5, t+s, 1))
  f <- init("f", matrix(rnorm(t+s), t+s, 1))
  # with serial_correlation = FALSE the measurement-error autocorrelations are
  # held at (effectively) zero rather than drawn; 1e-9 rather than exactly 0 to
  # avoid singularities downstream, matching fcast_dfm()
  rho <- init("rho", if(serial_correlation){
    Diagonal(x = runif(n))
  } else {
    Diagonal(x = 1e-9, n = n)
  })
  Xmat = init("Xmat", matrix(rnorm(t*n), t, n))
  indicators = init("indicators",
                    replicate(t+s, sample(x = 1:7, size = 1, prob = rep(1/7,7))))
  # the fat-tail multipliers start at 1, which consumes no random numbers, so a
  # chain with fat_tails = FALSE draws exactly the stream it always did (#180)
  kappa <- if(fat_tails) init("kappa", matrix(1, t, n)) else NULL
  # the trend starts flat at the full-sample mean and its variance at the prior
  # mean, neither of which consumes random numbers (#181)
  m <- if(time_varying_mean) init("m", matrix(0, t+s, 1)) else NULL
  omega_m <- if(time_varying_mean) init("omega_m", priors$trend$l0/(priors$trend$k0 - 1)) else NULL
  # likewise deterministic starts for the factor outliers and the stationary
  # volatility process (#182): o at 1, h's level and persistence at their prior
  # means
  o <- if(factor_outliers) init("fo", rep(1, t+s)) else NULL
  h_mu <- if(sv_process == "ar1") init("h_mu", priors$sv_ar1$mu0) else NULL
  h_phi <- if(sv_process == "ar1") init("h_phi", priors$sv_ar1$phi0) else NULL

  ctx <- sweep_context(Ymat = Ymat, target = target, n = n, t = t, t2 = t2, p = p, s = s,
                       inventory = inventory, Gmat_prealloc = Gmat_prealloc,
                       priors = priors, control = control,
                       stochastic_volatility = stochastic_volatility,
                       serial_correlation = serial_correlation,
                       fat_tails = fat_tails,
                       time_varying_mean = time_varying_mean,
                       factor_outliers = factor_outliers,
                       sv_process = sv_process)
  rho_tally <- ctx$rho_tally

  # initialize progress bar; NULL when quiet, since the bar writes with cat()
  # and so cannot be silenced from outside the call (#118)
  pb <- if(verbose) txtProgressBar(style = 3) else NULL

  # restore the caller's graphics state once, however this function exits,
  # instead of resetting it after every plotted iteration below
  if(plots == TRUE){
    oldpar <- par(no.readonly = TRUE)
    on.exit(par(oldpar), add = TRUE)
  }

  state <- list(f = f, lambda = lambda, phi = phi, sigma = sigma, rho = rho, h = h,
                omega = omega, Xmat = Xmat, indicators = indicators, kappa = kappa,
                m = m, omega_m = omega_m,
                fo = o, h_mu = h_mu, h_phi = h_phi)

  # loop until sampling complete
  for(jx in 1:(burn_in + length_sample*thinning)){

    if(!is.null(pb)) setTxtProgressBar(pb, jx/(burn_in + length_sample * thinning))

    state <- gibbs_sweep(state, ctx)
    f <- state$f; lambda <- state$lambda; phi <- state$phi; sigma <- state$sigma
    rho <- state$rho; h <- state$h; omega <- state$omega; Xmat <- state$Xmat
    indicators <- state$indicators; kappa <- state$kappa
    m <- state$m; omega_m <- state$omega_m
    o <- state$fo; h_mu <- state$h_mu; h_phi <- state$h_phi

    # 3. check convergence
    if(plots == TRUE){
      if(jx %% 1 == 0){
        par(mfrow = c(3,1))
        ix=which(inventory$key==target)
        plot(ts(as.matrix(f[(s+1):(t+s),]),
                start = time(Ymat)[1],
                frequency = frequency(Ymat)),
             ylim = c(-2.5,1),
             xlab = NULL,
             ylab = "factor",
             main = paste0("Iteration ",jx))
        plot(ts(exp(h),
                start = time(Ymat)[1] - s/frequency(Ymat),
                frequency = frequency(Ymat)),
             xlab = NULL,
             ylab = "stochastic volatility",
             main = NULL)
        plot.ts(cbind(Ymat[,ix],Xmat[,ix]),
                main = NULL,
                xlab = NULL,
                ylab = paste0("fitted ",inventory$key[ix]),
                lty = c(1,2),
                col = c("black","red"),
                plot.type="single")
      }
    }

    if(keep_burn && jx <= burn_in){

      burn_save$lambda[[jx]] <- lambda
      burn_save$phi[[jx]] <- phi
      burn_save$h[[jx]] <- h
      burn_save$sigma[[jx]] <- diag(sigma)
      burn_save$omega[[jx]] <- omega
      burn_save$rho[[jx]] <- diag(rho)

    }

    # 4 start sampling upon convergence
    if(jx > burn_in & jx %% thinning == 0){

      # save factor and parameter draws
      par_save$f[[(jx - burn_in)/thinning]] <- f
      par_save$h[[(jx - burn_in)/thinning]] <- h
      par_save$lambda[[(jx - burn_in)/thinning]] <- lambda
      par_save$phi[[(jx - burn_in)/thinning]] <- phi
      par_save$omega[[(jx - burn_in)/thinning]] <- omega
      par_save$sigma[[(jx - burn_in)/thinning]] <- diag(sigma)
      par_save$rho[[(jx - burn_in)/thinning]] <- diag(rho)
      par_save$Xmat_sum <- if(is.null(par_save$Xmat_sum)) Xmat else par_save$Xmat_sum + Xmat
      par_save$Xmat_n <- par_save$Xmat_n + 1L
      if(fat_tails){
        par_save$kappa_sum <- if(is.null(par_save$kappa_sum)) kappa else par_save$kappa_sum + kappa
        # the weight 1/kappa is what the plug-in precision of contributions,
        # news and logLik() needs, and E[1/kappa] is not 1/E[kappa]
        par_save$kappa_inv_sum <- if(is.null(par_save$kappa_inv_sum)) 1/kappa else par_save$kappa_inv_sum + 1/kappa
      }
      if(time_varying_mean){
        par_save$m[[(jx - burn_in)/thinning]] <- m
        par_save$omega_m[[(jx - burn_in)/thinning]] <- omega_m
      }
      if(factor_outliers) par_save$fo[[(jx - burn_in)/thinning]] <- o
      if(sv_process == "ar1"){
        par_save$h_mu[[(jx - burn_in)/thinning]] <- h_mu
        par_save$h_phi[[(jx - burn_in)/thinning]] <- h_phi
      }
      par_save$ncast[[(jx - burn_in)/thinning]] <- get_nowcast(Xmat_full = ts(Xmat,
                                                                     start = time(Ymat)[1],
                                                                     frequency = frequency(Ymat)),
                                                      inventory = inventory,
                                                      target = target,
                                                      flows = fdat)


      # GET NOWCAST -------------------------------------------------------------


    }
  }

  if(!is.null(pb)) close(pb)
  warn_rho_fallback(rho_tally, control)
  par_save$rho_fallback <- rho_tally$n
  par_save$rho_fallback_by_series <- rho_tally$by_series

  # a new, separately named element: everything downstream reads par_save by
  # name (ind_dfm()'s averages, pars_dist_ind()), so adding one cannot disturb
  # them
  if(keep_burn) par_save$burn <- burn_save

  # the state the loop finished in, in the sampler's own types, so handing it
  # back as `start` resumes where this chain stopped (#117). `indicators` is
  # part of it even when stochastic volatility is off, where it is never drawn:
  # a state that is complete whatever the switches say is a state that consumes
  # no random numbers on the way back in.
  par_save$final_state <- list(f = f, lambda = lambda, phi = phi,
                               sigma = sigma, rho = rho, h = h,
                               omega = omega, Xmat = Xmat,
                               indicators = indicators)
  if(fat_tails) par_save$final_state$kappa <- kappa
  if(time_varying_mean){
    par_save$final_state$m <- m
    par_save$final_state$omega_m <- omega_m
  }
  if(factor_outliers) par_save$final_state$fo <- o
  if(sv_process == "ar1"){
    par_save$final_state$h_mu <- h_mu
    par_save$final_state$h_phi <- h_phi
  }

  return(par_save)

}


#' What does not change between sweeps
#'
#' Sparse structures that depend only on the fixed data and dimensions, not on
#' any sampled parameter, so they are computed once rather than on every
#' iteration.
#'
#' @noRd
sweep_context <- function(Ymat, target, n, t, t2, p, s, inventory, Gmat_prealloc,
                          priors, control, stochastic_volatility, serial_correlation,
                          fat_tails = FALSE, time_varying_mean = FALSE,
                          factor_outliers = FALSE, sv_process = "random_walk"){

  Smat <- Diagonal(x = sapply(1:t, function(tx) as.integer(Ymat[tx,] != 0)))
  V1 <- solve(Diagonal(x = 1e-9, n = t*n))
  StV1S <- t(Smat) %*% (t(Smat) %*% V1 %*% Smat) %*% Smat
  Yvec <- t(Ymat)
  dim(Yvec) <- c(n*t, 1)
  StV1SY <- t(Smat) %*% (t(Smat) %*% V1 %*% Smat) %*% Yvec

  N <- cbind(rbind(Matrix(0,1,t+s-1),
                   kronecker(Diagonal(t+s-1), -1)),
             Matrix(0, t+s,1)) + Diagonal(n = (t+s))
  N <- N[-1,] # diffuse (improper) prior distribution
  NtN <- t(N) %*% N

  Llist <- get_distributed_lags(inventory)
  low_ix <- which(inventory$freq < max(inventory$freq) & inventory$key != target)

  list(Gmat_prealloc = Gmat_prealloc, Llist = Llist,
       low_ix = low_ix,
       low_obs = lapply(low_ix, function(ix) series_obs(Ymat, ix, Llist, t, s)),
       # for each low-frequency series, the observation period each week belongs
       # to: weeks up to the first observation are period 1, weeks after the
       # last are NA (#180)
       low_period = lapply(low_ix, function(ix){
         tau <- which(Ymat[, ix] != 0)
         j <- findInterval(seq_len(t), tau, left.open = TRUE) + 1L
         j[j > length(tau)] <- NA_integer_
         j
       }),
       inventory = inventory, target = target, n = n, t = t, t2 = t2, p = p, s = s,
       StV1S = StV1S, StV1SY = StV1SY, NtN = NtN, priors = priors, control = control,
       target_obs = series_obs(Ymat, which(inventory$key == target), Llist, t, s),
       # tally of rho stationarity-screen fallbacks, reported once after the chain
       rho_tally = new_rho_tally(inventory$key),
       stochastic_volatility = stochastic_volatility,
       serial_correlation = serial_correlation,
       fat_tails = fat_tails,
       time_varying_mean = time_varying_mean,
       # the target's distributed lag at every week, t x (t+s): maps the trend
       # onto the weeks of the target's own scale (#181)
       target_lag = if(time_varying_mean) target_lag_matrix(Ymat, which(inventory$key == target), Llist, t, s),
       factor_outliers = factor_outliers,
       sv_process = sv_process,
       # weekly series that get one fat-tail multiplier per week; the
       # low-frequency ones get one per observation period instead, drawn in
       # draw_low_frequency(), and the target none (#180)
       kappa_weekly_ix = setdiff(seq_len(n), c(low_ix, which(inventory$key == target))))

}


#' One series' observations and how they load on the factor
#'
#' @return A list with the observation rows `tau`, their values `y`, their gaps
#'   `g` (the first counted from period 1), the series' index `ix`, and sparse
#'   matrices mapping `f` to the aggregated factor: `B` at `tau`, `B1` at
#'   period 1.
#'
#' @noRd
series_obs <- function(Ymat, ix, Llist, t, s){

  tau <- which(Ymat[, ix] != 0)
  w <- vapply(Llist, function(m) diag(m)[ix], numeric(1))
  lags <- which(w != 0) - 1L

  row_of <- function(tx, rw){
    list(i = rep(rw, length(lags)), j = tx + s - lags, x = w[lags + 1L])
  }
  rows <- Map(row_of, tau, seq_along(tau))
  B <- sparseMatrix(i = unlist(lapply(rows, `[[`, "i")),
                    j = unlist(lapply(rows, `[[`, "j")),
                    x = unlist(lapply(rows, `[[`, "x")),
                    dims = c(length(tau), t + s))
  first <- row_of(1L, 1L)

  list(ix = ix, tau = tau, y = Ymat[tau, ix], g = c(tau[1] - 1L, diff(tau)), B = B,
       B1 = sparseMatrix(i = first$i, j = first$j, x = first$x, dims = c(1L, t + s)))

}


#' A series' likelihood at its observation dates, latent weeks integrated out
#'
#' An AR(1) error observed `g` periods apart satisfies
#' `e[tau_j] | e[tau_{j-1}] ~ N(rho^g e[tau_{j-1}], sigma w)`, with
#' `w = (1 - rho^(2g)) / (1 - rho^2)`. In terms of the fitted values `lambda * B f`
#' that is linear in `f`. Period 1 has mean zero rather than the fitted value (see
#' the first block of `Kmat` in [draw_augmented_data()]), so the first observation
#' has mean `lambda (B[1,] - rho^g B1) f`, with `g` the distance from period 1 and
#' `w` taken over `g + 1` periods. That reduces to mean zero if period 1 is itself
#' observed.
#'
#' @return A list with `A`, `r` and `w` of the regression of `r` on `lambda * A f`,
#'   with errors of variance `sigma * w`.
#'
#' @noRd
collapsed_regression <- function(obs, rho){

  rg <- rho^obs$g
  w <- skip_weights(rho, obs$g)
  w[1] <- skip_weights(rho, obs$g[1] + 1L)

  B_lag <- rbind(obs$B1, obs$B[-nrow(obs$B), , drop = FALSE])
  A <- obs$B - Diagonal(x = rg) %*% B_lag
  r <- obs$y - rg * c(0, obs$y[-length(obs$y)])

  list(A = A, r = r, w = w)

}


#' `sum(rho^(2 * 0:(g-1)))`, stable for `rho` near zero
#'
#' @noRd
skip_weights <- function(rho, g){

  rr <- rho^2
  if(rr < 1e-12) return(rep(1, length(g)))
  (1 - rr^g)/(1 - rr)

}


#' Redraw one series' latent cells given the factor and its parameters
#'
#' Observed cells are held at their value by the same `1e-9` variance that
#' [draw_augmented_data()] uses.
#'
#' @noRd
#' @importFrom stats rnorm
draw_series_latent <- function(obs, gf_ix, rho, sigma, t, kv = NULL){

  K <- Diagonal(n = t) + bandSparse(t, t, k = -1L, diagonals = list(rep(-rho, t - 1L)))
  mask <- numeric(t)
  mask[obs$tau] <- 1e9
  yv <- numeric(t)
  yv[obs$tau] <- obs$y * 1e9

  if(is.null(kv)){
    P <- forceSymmetric(crossprod(K)/sigma + Diagonal(x = mask))
    b <- as.numeric(crossprod(K, c(0, gf_ix))/sigma) + yv
  } else {
    # fat tails (#189): week t's innovation has variance sigma * kv[t]
    D <- Diagonal(x = 1/(sigma * kv))
    P <- forceSymmetric(crossprod(K, D %*% K) + Diagonal(x = mask))
    b <- as.numeric(crossprod(K, D %*% c(0, gf_ix))) + yv
  }

  as.numeric(solve(P, b) + solve(chol(P), rnorm(t)))

}


#' Draw a low-frequency series' rho, sigma and lambda, latent weeks integrated out
#'
#' In this order, each from the distribution with everything drawn before it
#' integrated in and the latent weeks integrated out:
#'
#' 1. `rho | lambda, f, y`, with `sigma` integrated out analytically as well. One
#'    dimension, so an independence Metropolis step whose proposal is a
#'    histogram of the density on a grid: the grid only has to be good enough to
#'    accept often, because the accept step makes the draw exact. It can cross
#'    zero freely, where the conditional on imputed errors could not.
#' 2. `sigma | rho, lambda, f, y`.
#' 3. `lambda | rho, sigma, f, y`.
#'
#' See [collapsed_regression()] for the likelihood.
#'
#' @noRd
#' @importFrom stats rgamma rnorm runif
draw_low_frequency <- function(obs, f, lambda, rho, draw_rho, prior_sigma, prior_rho,
                               prior_lambda, control, grid_size = 401L,
                               kappa = NULL, nu = NULL){

  m <- length(obs$y)
  c0 <- prior_sigma$c0
  d0 <- prior_sigma$d0
  # fat tails (#180): observation j's error has variance sigma * w_j * kappa_j.
  # kappa enters every sum below as a weight 1/kappa_j; its log does not depend
  # on rho, so the density's log(w) term is unchanged. With kappa = NULL every
  # line is exactly the Gaussian one.
  fat <- !is.null(kappa)
  ik <- if(fat) 1/kappa else 1

  # the errors at the observation dates, and what each one follows: period 1's
  # is -lambda * B1 f, as period 1 has mean zero rather than the fitted value
  fb <- as.numeric(obs$B %*% f)
  fb1 <- as.numeric(obs$B1 %*% f)
  e <- obs$y - lambda * fb
  e0 <- c(-lambda * fb1, e[-m])

  gaps <- obs$g
  first <- seq_len(m) == 1L
  rs <- collapsed_rho_sigma(e, e0, gaps, first, rho, draw_rho, c0, d0, prior_rho, control,
                            grid_size = grid_size, ik = ik, fat = fat)
  rho <- rs$rho
  sigma <- rs$sigma

  # collapsed_regression(), on plain vectors: this runs once per series per sweep
  rg <- rho^gaps
  w <- skip_weights(rho, gaps + as.integer(first))
  x <- fb - rg * c(fb1, fb[-m])
  r <- obs$y - rg * c(0, obs$y[-m])
  if(fat) w <- w * kappa
  prec <- 1/prior_lambda$B0 + sum(x^2/w)/sigma
  mu <- (prior_lambda$b0/prior_lambda$B0 + sum(x*r/w)/sigma)/prec
  lambda <- mu + rnorm(1)/sqrt(prec)

  # 4. kappa | lambda, rho, sigma, f, y: one per observation, conjugate
  if(fat){
    w0 <- w / kappa
    kappa <- 1/rgamma(m, shape = (nu + 1)/2, rate = (nu + (r - lambda*x)^2/(sigma*w0))/2)
  }

  list(lambda = lambda, sigma = sigma, rho = rho, kappa = kappa)

}


#' rho and then sigma of a low-frequency series, latent weeks integrated out
#'
#' Steps 1 and 2 of [draw_low_frequency()], shared with
#' [draw_low_frequency_fcast()]: they need only the errors at the observation
#' dates, `e`, and what each follows, `e0`, whatever the number of factors.
#'
#' @param ik Fat-tail weights `1/kappa` per observation, or 1.
#'
#' @noRd
#' @importFrom stats rgamma runif
collapsed_rho_sigma <- function(e, e0, gaps, first, rho, draw_rho, c0, d0, prior_rho,
                                control, grid_size = 401L, ik = 1, fat = FALSE){

  m <- length(e)

  # sufficient statistics per distinct gap, so that the density costs one
  # evaluation per gap and not one per observation
  key <- paste(gaps, first)
  groups <- split(seq_len(m), key)
  stats_g <- lapply(groups, function(idx){
    if(fat){
      k <- ik[idx]
      return(list(g = gaps[idx[1]], w_g = gaps[idx[1]] + as.integer(first[idx[1]]), n = length(idx),
                  s11 = sum(k * e[idx]^2), s10 = sum(k * e[idx] * e0[idx]), s00 = sum(k * e0[idx]^2)))
    }
    list(g = gaps[idx[1]], w_g = gaps[idx[1]] + as.integer(first[idx[1]]), n = length(idx),
         s11 = sum(e[idx]^2), s10 = sum(e[idx] * e0[idx]), s00 = sum(e0[idx]^2))
  })

  rss_of <- function(r){
    rss <- numeric(length(r))
    logw <- numeric(length(r))
    rr <- r^2
    for(st in stats_g){
      rp <- r^st$g
      w <- (1 - rr^st$w_g)/(1 - rr)
      w[rr < 1e-12] <- 1
      rss <- rss + (st$s11 - 2*rp*st$s10 + rp^2*st$s00)/w
      logw <- logw + st$n*log(w)
    }
    list(rss = rss, logw = logw)
  }

  log_post <- function(r){
    q <- rss_of(r)
    -(r - prior_rho$r0)^2/(2*prior_rho$R0) - 0.5*q$logw - 0.5*(c0 + m)*log(d0 + q$rss)
  }

  if(draw_rho){

    # A prior narrower than a cell would fall between the grid points, so it gets
    # points of its own. Every cell keeps a floor of mass: a cell the density has
    # underflowed in could never be left again, as the step back would have
    # probability zero, and the chain would stay at its starting value.
    edges <- seq(-control$rho_max, control$rho_max, length.out = grid_size)
    prior_sd <- sqrt(prior_rho$R0)
    if(prior_sd < edges[2] - edges[1]){
      near <- prior_rho$r0 + prior_sd*seq(-8, 8, length.out = 65L)
      edges <- sort(unique(c(edges, near[abs(near) < control$rho_max])))
    }
    width <- diff(edges)
    lp <- log_post(edges)
    dens <- exp(lp - max(lp))
    mass <- width*(dens[-1] + dens[-length(edges)])/2
    mass <- mass/sum(mass)
    mass <- 0.999*mass + 0.001*width/sum(width)

    # inverse CDF in the grid's own order, not sample.int(prob = mass): that
    # sorts the masses first, so two near-equal cells (+rho and -rho, when the
    # data see rho only through an even power) swap places under rounding noise
    # and the same uniform picks a different cell (#188, G5.9a)
    cell <- min(findInterval(runif(1), cumsum(mass)) + 1L, length(mass))
    proposal <- edges[cell] + width[cell]*runif(1)

    old_cell <- findInterval(rho, edges, all.inside = TRUE)
    log_alpha <- log_post(proposal) - log_post(rho) +
      log(mass[old_cell]/width[old_cell]) - log(mass[cell]/width[cell])

    if(log(runif(1)) < log_alpha) rho <- proposal

  }

  rss <- rss_of(rho)$rss
  # not capped (#176): a clipped draw is not a draw from this conditional
  sigma <- 1/rgamma(1, shape = (c0 + m)/2, rate = (d0 + rss)/2) + control$jitter

  list(rho = rho, sigma = sigma)

}


#' One sweep of the Gibbs sampler
#'
#' A function of its own so that `dev/geweke.R` can test the sampler's actual
#' sequence of draws rather than a copy of it.
#'
#' @param state The sampler's current state, in its own types: `f`, `lambda`,
#'   `phi`, `sigma`, `rho`, `h`, `omega`, `Xmat`, `indicators`.
#' @param ctx What does not change between sweeps; see [run_sampling()].
#'
#' @return `state`, updated.
#'
#' @noRd
gibbs_sweep <- function(state, ctx){

  f <- state$f; lambda <- state$lambda; phi <- state$phi; sigma <- state$sigma
  rho <- state$rho; h <- state$h; omega <- state$omega; indicators <- state$indicators
  # NULL unless fat_tails = TRUE; every draw below then runs its Gaussian code
  kappa <- if(isTRUE(ctx$fat_tails)) state$kappa else NULL
  # NULL unless time_varying_mean = TRUE (#181)
  tvm <- isTRUE(ctx$time_varying_mean)
  m <- if(tvm) state$m else NULL
  omega_m <- if(tvm) state$omega_m else NULL

  n <- ctx$n; t <- ctx$t; t2 <- ctx$t2; p <- ctx$p; s <- ctx$s
  Llist <- ctx$Llist; inventory <- ctx$inventory; target <- ctx$target
  priors <- ctx$priors; control <- ctx$control

  Gmat <- get_gmat(ctx$Gmat_prealloc, Llist, rho, lambda, s, t, n)

  # 0. augment data
  Xmat <- draw_augmented_data(Gmat = Gmat, f = f, rho = rho, sigma = sigma, n = n, t = t,
                              StV1S = ctx$StV1S, StV1SY = ctx$StV1SY, return_sample = TRUE,
                              kappa = kappa)

  # quasi-differenced data used identically by draw_factors/draw_lambda/draw_sigma
  # below (Xmat and rho are unchanged across these three calls) - compute once
  Xmat_tilde <- Xmat[-1,] - Xmat[-nrow(Xmat),] %*% rho
  Xvec_tilde <- t(Xmat_tilde)
  dim(Xvec_tilde) <- c(n*(t-1),1)

  # 1. draw factors (conditional on model parameters). The factor and the
  # target's unobserved weeks are one grouped draw: f from the target's actual
  # observations, with those weeks integrated out, and then those weeks given f.
  # Conditioning f on them instead is what froze the nowcast: with sigma_target
  # about 1e-3 each pins the other, for an autocorrelation time of about 4200.
  obs <- ctx$target_obs
  tx <- obs$ix
  target_reg <- collapsed_regression(obs, diag(rho)[tx])
  target_reg$lambda <- as.numeric(lambda)[tx]
  target_reg$sigma <- diag(sigma)[tx]

  # With a time-varying mean (#181) the target loads on f + m, and the two are
  # one draw: given the target's observations they are almost perfectly
  # negatively correlated, so drawing one given the other would freeze.
  f <- draw_factors(Xvec_tilde = Xvec_tilde,
                    Gmat = Gmat,
                    n = n,
                    p = p,
                    s = s,
                    t = t,
                    t2 = t2,
                    phi = phi,
                    sigma = sigma,
                    # with factor outliers the innovation variance is exp(2h) * o (#182)
                    h = if(isTRUE(ctx$factor_outliers)) h + 0.5*log(state$fo) else h,
                    collapsed_ix = tx,
                    collapsed = list(target_reg),
                    kappa = kappa,
                    trend = if(tvm) list(omega_m = omega_m, V0 = priors$trend$V0,
                                         NtN = ctx$NtN))
  if(tvm){
    m <- f$m
    f <- f$f
  }

  # draw_factors() does not condition on the rows past t2, so they are redrawn
  # given the new f before anything below uses them.
  if(t2 < t){
    Xmat <- draw_horizon_rows(Xmat, Gmat = Gmat, f = f, rho = rho, sigma = sigma,
                              n = n, t = t, t2 = t2, kappa = kappa)
  }

  gf <- as.numeric(Gmat %*% f)
  dim(gf) <- c(n, t - 1)
  # the trend's share of the target at every week, and the same quasi-differenced
  lm_tx <- if(tvm) as.numeric(ctx$target_lag %*% m) else 0
  gm_tx <- if(tvm) lm_tx[-1] - diag(rho)[tx] * lm_tx[-t] else 0
  Xmat[, tx] <- draw_series_latent(obs, gf[tx,] + gm_tx, diag(rho)[tx], diag(sigma)[tx], t)

  # Every draw below sees the target net of its trend, which is the cycle the
  # factor explains; `Xmat` itself, which carries the nowcast, keeps it.
  # The first row is the exception: the model gives it mean zero, with neither
  # the factor nor the trend in it, so draw_sigma() and draw_kappa() score it
  # from `Xmat_state` (#181).
  Xmat_state <- Xmat
  if(tvm) Xmat[, tx] <- Xmat[, tx] - lm_tx

  Xmat_tilde <- Xmat[-1,] - Xmat[-nrow(Xmat),] %*% rho
  Xvec_tilde <- t(Xmat_tilde)
  dim(Xvec_tilde) <- c(n*(t-1),1)

  # 2. draw the factor-innovation variance: a full stochastic volatility path,
  #    or - when it is switched off - a single constant variance, still
  #    estimated (the factor's scale is pinned by lambda[target] = 1, so the
  #    variance is the free parameter the data determines; see CLAUDE.md,
  #    "Scale identification"). Both write into `h` as log-sd, so everything
  #    downstream (draw_factors, draw_phi) is unchanged.
  #
  #    The indicators are drawn directly before h, from the current f, with
  #    nothing drawn in between: they are the auxiliary variables of the
  #    Kim-Shephard-Chib step, not a block of their own. Del Negro & Primiceri
  #    (2015), Algorithm 2.
  #
  #    With factor outliers (#182) the innovation is exp(h) * sqrt(o) * z: o is
  #    drawn first, given f and h, and h then sees the innovations divided by
  #    sqrt(o), so a single extreme week is carried by o rather than by h.
  o <- if(isTRUE(ctx$factor_outliers)) state$fo else NULL
  if(!is.null(o)){
    o <- draw_factor_outliers(f = f, phi = phi, h = h, p = p, s = s, t = t,
                              nu = priors$factor_outliers$nu)
  }
  ar1 <- if(identical(ctx$sv_process, "ar1")) list(mu = state$h_mu, phi = state$h_phi) else NULL
  if(ctx$stochastic_volatility){
    indicators <- draw_indicators(h, f, phi, n, p, s, t, control, o = o)
    h <- draw_volatility(f = f,
                         phi = phi,
                         n = n,
                         p = p,
                         s = s,
                         t = t,
                         omega = omega,
                         indicators = indicators,
                         h_old = h,
                         NtN = ctx$NtN,
                         control = control,
                         o = o,
                         ar1 = ar1)
  } else {
    h <- draw_factor_variance(f = f, phi = phi, p = p, s = s, t = t,
                              prior = priors$factor_var, control = control, o = o)
  }
  # the factor-innovation log-sd the factor and phi draws see: exp(2*h_eff) is
  # the variance exp(2*h) * o
  h_eff <- if(is.null(o)) h else h + 0.5*log(o)

  # 3. draw model parameters (conditional on factors and volatility)
  Zmat <- get_zmat(f = f, n = n, t = t, s = s, Llist = Llist, rho = rho)
  lambda <- draw_lambda(Xvec_tilde = Xvec_tilde,
                        Zmat = Zmat,
                        sigma = sigma,
                        n = n, t = t,
                        inventory = inventory,
                        target = target,
                        prior = priors$lambda,
                        kappa = kappa)

  # sigma conditions on the lambda just drawn
  Gmat <- get_gmat(ctx$Gmat_prealloc, Llist, rho, lambda, s, t, n)
  sigma <- draw_sigma(Xvec_tilde = Xvec_tilde, Gmat = Gmat, f = f, n = n, t = t,
                      x1 = Xmat_state[1,], inventory = inventory, target = target, sigma = sigma,
                      prior_target = priors$sigma_target,
                      prior_other = priors$sigma_other, control = control,
                      kappa = kappa)

  # the weekly series' fat-tail multipliers, given the sigma just drawn (#180)
  if(!is.null(kappa)){
    kappa <- draw_kappa(Xvec_tilde = Xvec_tilde, Gmat = Gmat, f = f, n = n, t = t,
                        x1 = Xmat_state[1,], sigma = sigma, kappa = kappa,
                        ix = ctx$kappa_weekly_ix, nu = priors$kappa$nu)
  }
  phi <- draw_phi(f = f, h = h_eff, p = p, t = t, phi_old = phi, prior = priors$phi, control = control)

  # omega (the variance of h's own innovations) exists solely to draw a
  # volatility PATH; with a constant variance it is meaningless.
  if(ctx$stochastic_volatility) omega <- draw_omega(h = h, t = t, s = s, p = p,
                                                    prior = priors$omega, control = control,
                                                    ar1 = ar1)

  # the level and persistence of a stationary volatility process (#182)
  if(!is.null(ar1) && ctx$stochastic_volatility){
    ar1 <- draw_sv_ar1(h = h, omega = omega, mu = ar1$mu, phi_h = ar1$phi,
                       prior = priors$sv_ar1)
  }

  # the variance of the trend's weekly steps, given the trend (#181)
  if(tvm) omega_m <- draw_trend_variance(m, prior = priors$trend)

  if(ctx$serial_correlation){
    rho <- draw_rho(Xmat = Xmat, f = f,  n = n, t = t, s = s, sigma = sigma,
                    lambda = lambda, Llist = Llist, inventory = inventory, target = target,
                    prior_target = priors$rho_target, prior_other = priors$rho_other,
                    control = control, tally = ctx$rho_tally,
                    skip = ctx$low_ix, rho_old = diag(rho), kappa = kappa)
  }

  # Low-frequency series: rho, sigma and lambda again, this time from the
  # observations themselves, with their latent weeks integrated out. Given imputed
  # weekly errors rho can only take tiny steps, because the data identify it
  # through rho^4 alone. Nothing below uses this sweep's Xmat for these series, and
  # the next sweep starts by redrawing it, so this is a grouped draw of these
  # parameters and those weeks and needs no further step.
  if(length(ctx$low_ix)){
    lam <- as.numeric(lambda)
    sig <- diag(sigma)
    rh <- diag(rho)
    fv <- as.numeric(f)
    for(j in seq_along(ctx$low_ix)){
      ix <- ctx$low_ix[j]
      obs <- ctx$low_obs[[j]]
      # observation j's multiplier sits in every week of its period, so the
      # cell at its own date holds it
      k_obs <- if(!is.null(kappa)) kappa[obs$tau, ix] else NULL
      draw <- draw_low_frequency(obs, f = fv, lambda = lam[ix], rho = rh[ix],
                                 draw_rho = ctx$serial_correlation,
                                 prior_sigma = priors$sigma_other,
                                 prior_rho = priors$rho_other,
                                 prior_lambda = priors$lambda, control = control,
                                 kappa = k_obs, nu = priors$kappa$nu)
      lam[ix] <- draw$lambda
      sig[ix] <- draw$sigma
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
    lambda <- Matrix(lam, n, 1)
    sigma <- Diagonal(x = sig)
    rho <- Diagonal(x = rh)
  }

  out <- list(f = f, lambda = lambda, phi = phi, sigma = sigma, rho = rho, h = h,
              omega = omega, Xmat = Xmat_state, indicators = indicators)
  if(!is.null(kappa)) out$kappa <- kappa
  if(tvm){
    out$m <- m
    out$omega_m <- omega_m
  }
  if(!is.null(o)) out$fo <- o
  if(!is.null(ar1)){ out$h_mu <- ar1$mu; out$h_phi <- ar1$phi }
  out

}


#' Draw the latent factor conditional on model parameters
#'
#' @noRd
#' @importFrom stats rnorm
draw_factors <- function(Xvec_tilde, Gmat, n, p, s, t, t2, phi, sigma, h, return_sample = TRUE,
                         collapsed_ix = integer(), collapsed = list(), kappa = NULL,
                         trend = NULL){

  # See section 2.5 Estimation
  H <- Reduce("+",lapply(1:p, function(px){

    cbind(rbind(Matrix(0,px,(t+s-px)),
                kronecker(Diagonal(t+s-px), -phi[px])),
          Matrix(0,(t+s),px))

  })) + Diagonal(n = (t+s))

  V <- Diagonal(x = exp(2*h))
  F0 <- t(H) %*% solve(V) %*% H

  # define selection vector such that latent data in forecast horizon has no more impact on factor
  Svec <- c(rep(1,t2-1),rep(0,t-t2))

  # series in collapsed_ix enter through their own observations below instead
  sigma_inv <- 1/diag(sigma)
  sigma_inv[collapsed_ix] <- 0
  Svec_sigma_inv <- if(is.null(kappa)){
    Diagonal(x = Svec) %x% Diagonal(x = sigma_inv)
  } else {
    # rows 2..t, stacked series within week, each over sigma_i * kappa_it (#180)
    Diagonal(x = rep(Svec, each = n) * as.numeric(sigma_inv / t(kappa[-1, , drop = FALSE])))
  }

  # Calculate conditional posterior of the factors
  F1 <- F0 + t(Gmat) %*% Svec_sigma_inv %*% Gmat
  rhs <- t(Gmat) %*% Svec_sigma_inv %*% Xvec_tilde

  if(!is.null(trend)) return(draw_factor_and_trend(F1, rhs, collapsed, trend, t, s,
                                                    return_sample))

  for(reg in collapsed){
    A_w <- reg$lambda * t(reg$A) %*% Diagonal(x = 1/(reg$sigma * reg$w))
    F1 <- F1 + reg$lambda * A_w %*% reg$A
    rhs <- rhs + A_w %*% reg$r
  }

  F1 <- forceSymmetric(F1)
  f1 <- solve(F1, rhs)

  if(return_sample){

    f <- as.matrix(f1 + solve(chol(F1), rnorm((t+s))))

  } else {

    f <- as.matrix(f1)

  }

  return(f)

}



#' Draw the factor and the trend jointly
#'
#' With `ind_dfm(time_varying_mean = TRUE)` (#181) the target loads on `f + m`,
#' `m` a random walk with `m[1] ~ N(0, V0)` and steps of variance `omega_m`. The
#' series in `collapsed` (the target only) enter through `f + m`, everything
#' else through `f` alone, which is already in `F1` and `rhs`. Given the
#' target's observations `f` and `m` are close to perfectly negatively
#' correlated, so they are one Gaussian draw of length `2(t+s)`. Ordered
#' `f[1], m[1], f[2], m[2], ...`, its precision stays banded.
#'
#' @return A list with `f` and `m`, each a `(t+s) x 1` matrix.
#'
#' @noRd
#' @importFrom stats rnorm
draw_factor_and_trend <- function(F1, rhs, collapsed, trend, t, s, return_sample = TRUE){

  nT <- t + s
  Pfm <- Matrix(0, nT, nT, sparse = TRUE)
  Pmm <- trend$NtN/trend$omega_m
  Pmm[1, 1] <- Pmm[1, 1] + 1/trend$V0
  rhs_m <- Matrix(0, nT, 1, sparse = TRUE)

  for(reg in collapsed){
    AtW <- t(reg$A) %*% Diagonal(x = 1/(reg$sigma * reg$w))
    AtWA <- AtW %*% reg$A
    AtWr <- AtW %*% reg$r
    F1 <- F1 + reg$lambda^2 * AtWA
    Pfm <- Pfm + reg$lambda * AtWA
    Pmm <- Pmm + AtWA
    rhs <- rhs + reg$lambda * AtWr
    rhs_m <- rhs_m + AtWr
  }

  perm <- as.vector(rbind(seq_len(nT), nT + seq_len(nT)))
  P <- rbind(cbind(F1, Pfm), cbind(t(Pfm), Pmm))[perm, perm]
  P <- forceSymmetric(P)
  b <- rbind(rhs, rhs_m)[perm, , drop = FALSE]

  z <- solve(P, b)
  if(return_sample) z <- z + solve(chol(P), rnorm(2*nT))

  zz <- numeric(2*nT)
  zz[perm] <- as.numeric(z)
  list(f = matrix(zz[seq_len(nT)], nT, 1), m = matrix(zz[nT + seq_len(nT)], nT, 1))

}


#' The target's distributed lag at every week
#'
#' Row `tx` maps the `t+s` weekly states to the target's aggregate at week `tx`,
#' the same weights [series_obs()] uses at the observation dates (#181).
#'
#' @noRd
target_lag_matrix <- function(Ymat, ix, Llist, t, s){

  w <- vapply(Llist, function(m) diag(m)[ix], numeric(1))
  lags <- which(w != 0) - 1L
  sparseMatrix(i = rep(seq_len(t), each = length(lags)),
               j = as.vector(outer(s - lags, seq_len(t), "+")),
               x = rep(w[lags + 1L], t),
               dims = c(t, t + s))

}


#' Draw the variance of the trend's weekly steps
#'
#' Conjugate: `omega_m | m ~ IG(k0 + (T-1)/2, l0 + sum(diff(m)^2)/2)` (#181).
#'
#' @noRd
#' @importFrom stats rgamma
draw_trend_variance <- function(m, prior){

  dm <- diff(as.numeric(m))
  1/rgamma(1, shape = prior$k0 + length(dm)/2, rate = prior$l0 + sum(dm^2)/2)

}


#' Draw the stochastic volatility path
#'
#' @noRd
#' @importFrom stats rnorm
draw_volatility <- function(f, phi, n, p, s, t, omega, indicators, h_old, NtN, control,
                            o = NULL, ar1 = NULL){

  #  See appendix A.2 Stochastic Volatility
  err <- c(rep(0,p),f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
    f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[px]})))
  # with factor outliers h sees the innovations net of their multipliers (#182)
  if(!is.null(o)) err <- err / sqrt(o)

  # qs <- quantile(err, probs = c(0.05,0.95))
  # err[which(err<qs[1])] <- qs[1]
  # err[which(err>qs[2])] <- qs[2]

  w <- log(err^2 + control$sv_offset)

  W <- Diagonal(x = 2, n = t+s)

  # Diagonal(x = rep(omega,t+s-1)) is omega*I, so its solve() is exactly I/omega;
  # NtN = crossprod(N) for the (parameter-independent) first-difference operator
  # N is precomputed once in run_sampling() rather than rebuilt every iteration
  Q0 <- NtN / omega # precision matrix
  if(!is.null(ar1)){
    # stationary AR(1) around the level ar1$mu (#182): a proper prior with
    # precision P/omega, P tridiagonal with 1 at both ends, 1 + phi^2 inside and
    # -phi off the diagonal, the first period drawn from the stationary
    # distribution N(mu, omega/(1 - phi^2))
    m <- t+s
    ph <- ar1$phi
    P <- bandSparse(m, k = c(0, 1), symmetric = TRUE,
                    diagonals = list(c(1, rep(1 + ph^2, m - 2), 1), rep(-ph, m - 1)))
    Q0 <- P / omega
    b0 <- Q0 %*% rep(ar1$mu, m)
  }

  # simulate from approximated chi-loq square distribution using the
  # log chi-squared normal-mixture constants defined at the top of this file
  nx <- indicators
  xi = Diagonal(x = NMIX_VAR[nx])
  mu <- Matrix(NMIX_MEAN[nx] - 1.2704,t+s,1)

  # Calculate conditional posterior of the stochastic volatility (Appendix A.2)
  Q1 <-  forceSymmetric(Q0 + t(W) %*% solve(xi) %*% W)
  rhs <- t(W) %*% solve(xi) %*% (w - mu)
  if(!is.null(ar1)) rhs <- rhs + b0
  q1 <- solve(Q1, rhs)

  h <- as.matrix(q1 + solve(chol(Q1), rnorm((t+s))) + control$jitter)

  # numerical stability, discard draws that are above the upper bound. This is a
  # rejection, not a draw from the conditional; it binds over COVID-19 (#182).
  ubound <- control$h_max
  if(is.finite(ubound)) h[which(h > ubound)] <- h_old[which(h > ubound)]

  return(h)

}


#' Draw a single constant factor-innovation variance
#'
#' Used in place of [draw_volatility()] when `stochastic_volatility = FALSE`.
#'
#' Switching stochastic volatility off here cannot mean "fix the variance":
#' the factor's scale is already pinned by the identifying restriction
#' `lambda[target] = 1`, so the innovation variance is the free parameter the
#' data determines, and imposing a value would fight the anchoring. (This is
#' the opposite of `fcast_dfm()`, whose loadings are unrestricted and whose
#' variance therefore *carries* the identification and is fixed at 1. See
#' CLAUDE.md, "Scale identification".)
#'
#' So the variance is still estimated, just constant over time. With
#' `eps_t ~ N(0, sigma_f^2)` in the factor state equation and an inverse-gamma
#' prior, the conditional posterior is conjugate:
#' `sigma_f^2 | . ~ IG((c0 + N)/2, (d0 + sum(v^2))/2)`, where `v` are the state
#' equation residuals.
#'
#' The result is returned on the same log-sd scale that [draw_volatility()]
#' uses, i.e. `h = 0.5 * log(sigma_f^2)` repeated over all periods, so that
#' `exp(2*h) == sigma_f^2` and every downstream consumer of `h`
#' ([draw_factors()], [draw_phi()]) works unchanged.
#'
#' @noRd
#' @importFrom stats rgamma
draw_factor_variance <- function(f, phi, p, s, t, prior, control, o = NULL){

  # residuals of the factor state equation, computed exactly as in
  # draw_volatility(); the first p entries are the zero padding it also uses
  err <- c(rep(0,p), f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
    f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[px]})))
  # net of the factor-outlier multipliers (#182)
  if(!is.null(o)) err <- err / sqrt(o)
  v <- err[(p+1):(t+s)]

  # uninformative prior; see dfm_priors()
  c0 <- prior$c0
  d0 <- prior$d0

  c1 <- c0 + length(v)
  d1 <- d0 + sum(v^2)

  sigma_f2 <- 1/rgamma(n = 1, shape = c1/2, rate = d1/2) + control$jitter

  matrix(0.5 * log(sigma_f2), t+s, 1)

}


#' Draw the mixture indicators for the log chi-squared approximation
#'
#' @noRd
#' @importFrom stats dnorm
draw_indicators <- function(h, f, phi, n, p, s, t, control, o = NULL){

  #  See appendix A.2 Stochastic Volatility
  err <- c(rep(0,p),f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
    f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[px]})))
  # net of the factor-outlier multipliers, as in draw_volatility() (#182)
  if(!is.null(o)) err <- err / sqrt(o)

  w <- log(err^2 + control$sv_offset)

  # component densities as a (t+s) x 7 matrix, built with one vectorized dnorm()
  # call per mixture component instead of (t+s)*7 scalar calls - dnorm is fully
  # vectorized, so the scalar version paid ~4900 R-level call overheads per
  # iteration for no reason
  base_mean <- 2 * as.numeric(h)
  wv <- as.numeric(w)
  dens <- vapply(seq_len(7), function(px){
    NMIX_PROB[px] * dnorm(x = wv, mean = base_mean + NMIX_MEAN[px] - 1.2704, sd = NMIX_SD[px])
  }, numeric(t+s))

  # the per-period sample() calls are deliberately kept as a loop in the same
  # order as before: this consumes the RNG stream identically, so output stays
  # bit-identical to the pre-vectorization implementation
  probs <- vapply(seq_len(t+s), function(tx){
    sample(x = 1:7, size = 1, prob = dens[tx,])
  }, integer(1))

  return(probs)
}


#' Draw the augmented (latent) dataset
#'
#' @noRd
#' @importFrom stats rnorm
draw_augmented_data <- function(Gmat, f, rho, sigma, n, t, StV1S, StV1SY, return_sample = TRUE,
                                kappa = NULL){

  # StV1S/StV1SY are the "propose dataset" mask terms (originally
  # t(Smat) %*% (t(Smat) %*% V1 %*% Smat) %*% Smat and ...%*% Yvec) - these
  # depend only on Ymat/n/t, not on any sampled parameter, so they are
  # precomputed once in run_sampling() instead of rebuilt every iteration
  Kmat <- cbind(rbind(Matrix(0,n, n*(t-1)),
                      kronecker(Diagonal(t-1), -rho)),
                Matrix(0,(t)*n,n)) + Diagonal(n = n*t)

  # solve(Diagonal(n = t) %x% sigma) == Diagonal(n = t) %x% solve(sigma)
  # (Kronecker product of invertible matrices), avoiding a solve() on the
  # full (t*n)x(t*n) matrix in favor of one on the much smaller n x n sigma
  sigma_inv <- solve(sigma)
  Dt_sigma_inv <- if(is.null(kappa)){
    Diagonal(n = t) %x% sigma_inv
  } else {
    # per cell 1/(sigma_i * kappa_it), series within week (#180)
    Diagonal(x = as.numeric(diag(sigma_inv) / t(kappa)))
  }

  P0 <- t(Kmat) %*% Dt_sigma_inv %*% Kmat

  # Calculate conditional posterior of the factors, see Appendix A.3
  P1 <-  forceSymmetric(P0 + StV1S)
  p1 <- solve(P1, t(Kmat) %*% Dt_sigma_inv %*% rbind(Matrix(0,n,1),Gmat %*% f) + StV1SY)

  Xvec <- as.matrix(p1 + solve(chol(P1), rnorm((t*n))))

  dim(Xvec) <- c(n,t)
  Xmat <- t(Xvec)

  return(Xmat)

}


#' Redraw the rows past the end of the data, given the factor
#'
#' With `extend_to`, [draw_factors()] drops these rows from the factor's
#' conditional. Together with this draw that is one grouped draw of the factor
#' and those rows, given the rest. Nothing is observed there, so it is a forward
#' simulation of the measurement equation.
#'
#' @noRd
#' @importFrom stats rnorm
draw_horizon_rows <- function(Xmat, Gmat, f, rho, sigma, n, t, t2, kappa = NULL){

  gf <- as.numeric(Gmat %*% f)
  dim(gf) <- c(n, t - 1)
  rd <- diag(rho)
  sd_v <- sqrt(diag(sigma))

  for(tx in (t2 + 1):t){
    sd_tx <- if(is.null(kappa)) sd_v else sd_v * sqrt(kappa[tx, ])
    Xmat[tx,] <- gf[, tx - 1] + rd * Xmat[tx - 1,] + sd_tx * rnorm(n)
  }

  Xmat

}


#' Draw the factor loadings
#'
#' @noRd
#' @importFrom stats rnorm
draw_lambda <- function(Xvec_tilde, Zmat, sigma, n, t, inventory, target, prior, kappa = NULL){

  # See appendix A.4 Conditional distributions of Remaining Parameters: Factor Loadings

  # uninformative priors (see dfm_priors())
  b0 <- Matrix(prior$b0,n,1)
  B0 <- Diagonal(x = prior$B0, n = n)

  # solve(sigma) and its Kronecker product with Diagonal(t-1) are otherwise
  # computed twice (once for B1, once for b1) for the same result
  Z_sigma_inv <- if(is.null(kappa)){
    t(Zmat) %*% (Diagonal(t-1) %x% solve(sigma))
  } else {
    t(Zmat) %*% Diagonal(x = as.numeric((1/diag(sigma)) / t(kappa[-1, , drop = FALSE])))
  }

  # Conditional posterior distribution of the factor loadings lambda
  B1 <- solve(B0) + Z_sigma_inv %*% Zmat
  b1 <- solve(B1, solve(B0) %*% b0 + Z_sigma_inv %*% Xvec_tilde)

  lambda <- b1 + solve(chol(forceSymmetric(B1)),rnorm(n))

  # imposing identifying restriction
  lambda[which(inventory$key == target)] <- 1

  return(lambda)

}


#' Draw the measurement error variances
#'
#' @noRd
#' @importFrom stats rgamma
draw_sigma <- function(Xvec_tilde, Gmat, f, n, t, x1, inventory, target, sigma, control,
                       prior_target, prior_other, kappa = NULL){
  # See appendix A.4 Conditional distributions of Remaining Parameters: Measurement Error Covariance Matrix

  # get errors
  Xfit <- Gmat %*% f
  U <- Xvec_tilde - Xfit
  dim(U) <- c(n,t-1)
  U <- t(U)

  # draw measurement equation variance
  sigma = Diagonal(x = sapply(1:n, function(ix){

    if(ix == which(inventory$key == target)){

      # STRUCTURAL: the prior choice for the target variable shrinks the
      # measurement error variance strongly towards zero. This ensures that the
      # high frequency factor is approximatively coherent with the low frequency
      # target variable - i.e. it *is* the identification, not a tuning knob.
      # Defaults to c0 = t, d0 = t * 1e-3; see dfm_priors().

      c0 <- prior_target$c0
      d0 <- prior_target$d0

    } else {

      # this prior choice is uninformative

      c0 <- prior_other$c0
      d0 <- prior_other$d0

    }

    # t observations: the t-1 quasi-differenced rows and the first row, which
    # has mean zero (see the first block of Kmat in draw_augmented_data())
    c1 <- c0 + t
    d1 <- if(is.null(kappa)){
      d0 + t(U[,ix]) %*% U[,ix] + x1[ix]^2
    } else {
      d0 + sum(U[,ix]^2 / kappa[-1, ix]) + x1[ix]^2 / kappa[1, ix]
    }

    # sample from inverse gamma distribution
    1/rgamma(n = 1,
             shape = c1/2,
             rate = d1/2) + control$jitter # avoid singularities

  }))

  # Not capped (#176). It was clipped at a sigma_max of 5, so the chain did not
  # target the stated posterior wherever the cap bound; the Geweke test showed it.
  return(sigma)

}


#' Draw the weekly series' fat-tail multipliers
#'
#' With `kappa_it ~ IG(nu/2, nu/2)` the innovation of series `i`'s measurement
#' error at week `t`, `N(0, sigma_i kappa_it)`, is Student-t with `nu` degrees of
#' freedom marginally, and the conditional is conjugate:
#' `kappa_it | . ~ IG((nu + 1)/2, (nu + u_it^2/sigma_i)/2)`, `u` the
#' quasi-differenced residual (the first row: `x1`, which has mean zero). Only
#' the columns in `ix` are drawn; the target's stay at 1 and the low-frequency
#' series' are drawn by [draw_low_frequency()] (#180).
#'
#' @noRd
#' @importFrom stats rgamma
draw_kappa <- function(Xvec_tilde, Gmat, f, n, t, x1, sigma, kappa, ix, nu){

  if(!length(ix)) return(kappa)
  U <- Xvec_tilde - Gmat %*% f
  dim(U) <- c(n, t - 1)
  U2 <- rbind(x1^2, t(as.matrix(U))^2)[, ix, drop = FALSE]
  sig <- diag(sigma)[ix]
  rate <- (nu + sweep(U2, 2, sig, "/"))/2
  kappa[, ix] <- 1/rgamma(length(rate), shape = (nu + 1)/2, rate = as.numeric(rate))
  kappa

}


#' Draw the serial correlation of measurement errors
#'
#' @noRd
#' @importFrom stats rnorm
draw_rho <- function(Xmat, f, n, t, s, sigma, lambda, Llist, inventory, target,
                    control,
                     prior_target, prior_other, tally = NULL,
                     skip = integer(), rho_old = NULL, kappa = NULL){

  # See appendix A.4 Conditional distributions of Remaining Parameters: Autocorrelation of Measurement Errors
  # construct auxiliary matrix

  # Every Llist entry is diagonal, so Llist[[sx]] %*% lambda is an elementwise
  # product and each term of the sum is an outer product - accumulate them as
  # plain dense matrices instead of building s+1 Matrix objects and folding
  # them with Matrix arithmetic. Runs in the same sx order, with the same
  # per-element multiply-then-add sequence, as the original left-folding
  # Reduce(): floating-point addition is not associative, so that ordering is
  # what keeps the result bit-identical.
  fv <- as.numeric(f)
  lam <- as.numeric(lambda)

  Xfit <- NULL
  for(sx in 0:s){

    a <- diag(Llist[[as.character(sx)]]) * lam
    term <- outer(fv[seq(from = 1+s-sx, to = t+s-sx)], a)
    Xfit <- if(is.null(Xfit)) term else Xfit + term

  }

  E <- Xmat - Xfit

  # hoisted out of the per-series loop below, where each was recomputed for
  # every one of the n series: the target lookup rescanned inventory$key, the
  # measurement variances went through ddiMatrix `[` dispatch, and the lagged
  # and led blocks of E were re-sliced by negative indexing on every use
  target_ix <- which(inventory$key == target)
  sigma_d <- diag(sigma)
  nr <- nrow(E)
  Elag <- E[-nr, , drop = FALSE]
  Elead <- E[-1, , drop = FALSE]

  rho <- Diagonal(x = sapply(1:n, function(nx){

    # drawn by draw_low_frequency() instead
    if(nx %in% skip) return(rho_old[nx])

    if(nx == target_ix){

      # STRUCTURAL: shrinking the target's serial correlation to zero is part
      # of the anchoring; see dfm_priors()
      r0 = prior_target$r0
      R0 = prior_target$R0

    } else {

      r0 = prior_other$r0
      R0 = prior_other$R0
    }

    elag <- Elag[,nx]
    inv_sigma <- 1/sigma_d[nx]

    # The two lines below deliberately keep the original association. `%*%`
    # binds tighter than `*`, so in R1 the 1/sigma scaling is applied AFTER
    # the elag'elag dot product, whereas r1's original
    # solve(sigma) %*% t(elag) %*% elead associates left to right and so
    # scales t(elag) BEFORE dotting it with elead. In floating point those
    # are not interchangeable, so both forms are preserved verbatim.
    if(is.null(kappa)){
      R1 = 1/(1/R0 + inv_sigma * (t(elag) %*% elag))
      r1 = R1 %*% ((1/R0) * r0 + (inv_sigma * t(elag)) %*% Elead[,nx])
    } else {
      # the innovation at week t has variance sigma * kappa_t (#180)
      ik <- 1/kappa[-1, nx]
      R1 = 1/(1/R0 + inv_sigma * sum(ik * elag^2))
      r1 = R1 * ((1/R0) * r0 + inv_sigma * sum(ik * elag * Elead[,nx]))
    }


    # Initialize stationarity check
    check <- FALSE
    count <- 0
    while(!check){

      # draw rho_i
      rho_i = rnorm(1, r1, sqrt(R1)) + control$jitter # avoid exact zeros
      count <- count + 1

      # run checks
      if(count > control$rho_max_tries) {
        rho_i <- control$rho_fallback
        # Counted, not warned about here: this runs inside the per-iteration
        # loop, so a warning would fire once per series per draw. run_sampling()
        # reports the total once the chain is done (#118).
        count_rho_fallback(tally, nx)
      }
      check = abs(rho_i) < control$rho_max

    }

    return(rho_i)

  }))
}


#' Draw the autoregressive coefficients of the factor
#'
#' @noRd
#' @importFrom stats rnorm
draw_phi = function(f, h, p, t, phi_old, prior, control){
  # See appendix A.4 Conditional distributions of Remaining Parameters: Autoregressive Coefficients

  m = f[(p+1):(nrow(f)),]
  M = do.call(cbind, lapply(c(1:p), function(px) f[c((1+p-px):(nrow(f)-px)),]))

  V <- Diagonal(x = exp(2*h[(1+p):(nrow(h)),]))

  # uninformative prior; A0 defaults to 0.12/(lag^2), see dfm_priors()
  a0 <- matrix(rep(prior$a0, p))
  A0 <- Diagonal(x = prior$A0, n = p)

  # distribution parameters
  A1 <- solve(solve(A0) + t(M) %*% solve(V) %*% M) # Formula (26)
  a1 <- A1 %*% (solve(A0) %*% a0 + t(M) %*% solve(V) %*% m) # Formula (27)

  # draw phi
  phi <- as.numeric(a1 + t(rnorm(p,0,1) %*% chol(forceSymmetric(A1))))

  # discard draw if not stationary or negatively autocorrelated
  phi[which(phi < 0)] <- 0
  if(sum(phi) > control$phi_sum_max | sum(diff(phi) > 0) > 0){

    phi <-  phi_old
  # repeat {
  #   phi <- as.numeric(a1 + t(rnorm(p,0,1) %*% chol(forceSymmetric(A1))))
  #   phi[phi < 0] <- 0
  #
  #   if(sum(phi) <= 0.95 && sum(diff(phi) > 0) == 0) break
  }

  return(phi)

}


#' Draw the stochastic volatility state equation variance
#'
#' @noRd
#' @importFrom stats rgamma
draw_omega <- function(h, t, s, p, prior, control, ar1 = NULL){
  # See appendix A.4 Conditional distributions of Remaining Parameters: Stochastic Volatility Variance
  v <- h[2:nrow(h),] - h[seq(from = 1, nrow(h)-1),,drop=FALSE]
  if(!is.null(ar1)){
    # stationary AR(1) (#182): t+s innovations, the first scaled to the
    # stationary variance, so the count in k1 below is exact
    x <- as.numeric(h) - ar1$mu
    v <- c(sqrt(1 - ar1$phi^2) * x[1], x[-1] - ar1$phi * x[-length(x)])
  }

  # informative prior; defaults to k0 = t, l0 = t * 1e-2, see dfm_priors()
  k0 <- prior$k0
  l0 <- prior$l0

  # parametrize posterior
  k1 <- k0 + t + s
  l1 <- l0 + as.numeric(t(v) %*% v)

  # sample stochastic volatility state equation error variance
  omega = 1/rgamma(n = 1,
                   shape = 0.5 * k1,
                   rate = 0.5 * l1) + control$jitter # avoid singularity

  # if(omega > 0.1)  omega <- 0.1

  return(omega)

}


#' Draw the factor-outlier multipliers
#'
#' With `factor_outliers = TRUE` the factor innovation is
#' `exp(h_t) * sqrt(o_t) * z_t`, `o_t ~ IG(nu/2, nu/2)`, so it is Student-t
#' given the volatility path (Antolin-Diaz, Drechsel and Petrella 2024). The
#' conditional is conjugate:
#' `o_t | . ~ IG((nu + 1)/2, (nu + e_t^2 exp(-2 h_t))/2)`, `e` the state-equation
#' residual. The first `p` periods have no residual and keep `o = 1` (#182).
#'
#' @noRd
#' @importFrom stats rgamma
draw_factor_outliers <- function(f, phi, h, p, s, t, nu){

  err <- f[seq(1+p,t+s),] - Reduce('+', lapply(1:p, function(px){
    f[seq(from = 1+p-px, t+s-px),,drop=FALSE] %*% phi[px]}))
  e2 <- as.numeric(err)^2 * exp(-2*as.numeric(h)[seq(1+p, t+s)])
  c(rep(1, p), 1/rgamma(length(e2), shape = (nu + 1)/2, rate = (nu + e2)/2))

}


#' Draw the level and persistence of a stationary volatility process
#'
#' With `sv_process = "ar1"`, `h_t - mu = phi_h (h_{t-1} - mu) + eta_t`,
#' `eta_t ~ N(0, omega)`, and `h_1` from the stationary distribution. `mu`
#' has a normal prior `N(mu0, M0)` and is conjugate. `phi_h` has a normal
#' prior `N(phi0, Phi0)` truncated to `(-1, 1)`: it is proposed from the
#' conjugate conditional of the transitions, and the stationary density of
#' `h_1` enters as a Metropolis-Hastings correction (#182).
#'
#' @return `list(mu, phi)`.
#'
#' @noRd
#' @importFrom stats rnorm runif
draw_sv_ar1 <- function(h, omega, mu, phi_h, prior){

  h <- as.numeric(h)
  m <- length(h)

  # mu given phi_h
  a <- 1 - phi_h
  prec <- 1/prior$M0 + ((1 - phi_h^2) + (m - 1)*a^2)/omega
  num <- prior$mu0/prior$M0 +
    ((1 - phi_h^2)*h[1] + a*sum(h[-1] - phi_h*h[-m]))/omega
  mu <- rnorm(1, num/prec, sqrt(1/prec))

  # phi_h given mu
  x <- h - mu
  xl <- x[-m]; xc <- x[-1]
  pp <- 1/prior$Phi0 + sum(xl^2)/omega
  pm <- (prior$phi0/prior$Phi0 + sum(xl*xc)/omega)/pp
  prop <- rnorm(1, pm, sqrt(1/pp))
  if(abs(prop) < 1){
    log_init <- function(ph) 0.5*log(1 - ph^2) - (1 - ph^2)*x[1]^2/(2*omega)
    if(log(runif(1)) < log_init(prop) - log_init(phi_h)) phi_h <- prop
  }

  list(mu = mu, phi = phi_h)

}
