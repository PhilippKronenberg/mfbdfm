# Geweke (2004) joint-distribution test of fcast_dfm()'s sampler (#188).
#
# The same test as dev/geweke.R, for the multi-factor sampler:
#
#   marginal-conditional    parameters and factors from the prior, then the data
#   successive-conditional  one gibbs_sweep_fcast(), then new data given the
#                           state, and repeat
#
# If every conditional in the sweep is right, the two give the same joint
# distribution of (parameters, factors, data).
#
#   source("dev/geweke_fcast.R")
#   res <- geweke_fcast_run()      # about 1.7 hours on 4 cores
#   res                            # one z-score per moment
#
# Scope. Runs gibbs_sweep_fcast() itself on a panel of two weekly and two
# monthly series with q = 2 factors. The monthly series go through the collapsed
# draws (the factor draw with their latent weeks integrated out, and
# draw_low_frequency_fcast()). phi is held fixed, because draw_phi_fcast() is a
# Metropolis-Hastings step with clipping and no prior argument; stochastic
# volatility is off, so the state variance is 1, as fcast_dfm()'s identification
# has it. So this tests f, the latent data, lambda, sigma and rho.
#
# The sampler runs the model unidentified, before any rotation, and so does this
# test: the moments are of the unrotated draws. rho of a monthly series enters
# through even powers only, as the data do not identify its sign.

GEWEKE_FCAST_T <- 32L

geweke_fcast_load <- function(){
  if(!"package:mfbdfm" %in% search()) devtools::load_all(".", quiet = TRUE)
  invisible()
}

geweke_fcast_setup <- function(t = GEWEKE_FCAST_T, factor_outliers = FALSE, fat_tails = FALSE){
  inventory <- data.frame(key = c("wk1", "wk2", "mo1", "mo2"),
                          type = c("flow", "flow", "flow", "stock"),
                          freq = c(48, 48, 12, 12), stringsAsFactors = FALSE)
  n <- 4L; q <- 2L; s <- 2L*(4L - 1L); p <- 1L
  list(inventory = inventory, n = n, q = q, t = t, s = s, p = p,
       Llist = mfbdfm:::get_distributed_lags(inventory),
       Gmat_prealloc = mfbdfm:::get_gmat_prealloc(n = n, q = q, s = s, t = t),
       priors = list(lambda = list(b0 = 0, B0 = 1),
                     sigma = list(c0 = 8, d0 = 4),
                     rho = list(r0 = 0, R0 = 0.25),
                     omega = list(k0 = 3, l0 = 0.03),
                     factor_outliers = list(nu = 5),
                     kappa = list(nu = 5)),
       factor_outliers = factor_outliers, fat_tails = fat_tails,
       control = dfm_control("fcast_dfm"),
       phi = 0.6,
       observed = cbind(rep(TRUE, t), rep(TRUE, t),
                        seq_len(t) %% 4L == 0L, seq_len(t) %% 4L == 0L))
}

geweke_fcast_phi <- function(g) list(Matrix::Diagonal(x = g$phi, n = g$q))

# Parameters and factors from the prior
geweke_fcast_prior_draw <- function(g){
  pr <- g$priors; n <- g$n; q <- g$q
  ig <- function() 1/stats::rgamma(1, pr$sigma$c0/2, rate = pr$sigma$d0/2)
  tn <- function(){
    repeat{
      r <- stats::rnorm(1, pr$rho$r0, sqrt(pr$rho$R0))
      if(abs(r) < g$control$rho_max) return(r)
    }
  }
  tt <- g$t + g$s
  f <- matrix(0, tt, q)
  f[1, ] <- stats::rnorm(q)
  # with factor outliers (#189) the innovation in week i is sqrt(o_i) z_i; the
  # first period has o = 1, as in draw_factor_outliers_fcast()
  nu <- pr$factor_outliers$nu
  o <- if(isTRUE(g$factor_outliers)) c(1, 1/stats::rgamma(tt - 1, nu/2, rate = nu/2)) else rep(1, tt)
  for(i in 2:tt) f[i, ] <- g$phi*f[i - 1, ] + sqrt(o[i])*stats::rnorm(q)
  list(f = f,
       lambda = Matrix::Matrix(stats::rnorm(n*q, pr$lambda$b0, sqrt(pr$lambda$B0)), n, q),
       phi = geweke_fcast_phi(g),
       sigma = Matrix::Diagonal(x = replicate(n, ig())),
       rho = Matrix::Diagonal(x = replicate(n, tn())),
       h = matrix(0, tt, 1), omega = 0.05,
       Xmat = matrix(0, g$t, n),
       indicators = matrix(1L, tt, q),
       fo = if(isTRUE(g$factor_outliers)) o else NULL,
       kappa = if(isTRUE(g$fat_tails)) geweke_fcast_kappa(g) else NULL)
}

# Fat-tail multipliers from the prior (#189): one per weekly cell, and one per
# observation period of a monthly series, shared by its weeks
geweke_fcast_kappa <- function(g){
  nu <- g$priors$kappa$nu
  ig <- function(m) 1/stats::rgamma(m, nu/2, rate = nu/2)
  k <- matrix(ig(g$t*g$n), g$t, g$n)
  for(ix in which(g$inventory$freq < max(g$inventory$freq))){
    tau <- which(g$observed[, ix])
    per <- findInterval(seq_len(g$t), tau, left.open = TRUE) + 1L
    kp <- ig(length(tau))
    k[, ix] <- kp[per]
  }
  k
}

# All of the latent data given the state, from the measurement equation. The
# first row has mean zero, as in draw_augmented_data_fcast().
geweke_fcast_simulate_x <- function(state, g){
  n <- g$n; t <- g$t
  G <- mfbdfm:::get_gmat(g$Gmat_prealloc, g$Llist, state$rho, state$lambda, g$s, t, n)
  gf <- as.numeric(G %*% matrix(t(state$f)))
  dim(gf) <- c(n, t - 1)
  rd <- Matrix::diag(state$rho)
  sd_v <- sqrt(Matrix::diag(state$sigma))
  k <- if(is.null(state$kappa)) matrix(1, t, n) else state$kappa
  X <- matrix(0, t, n)
  X[1, ] <- sd_v*sqrt(k[1, ])*stats::rnorm(n)
  for(tx in 2:t) X[tx, ] <- gf[, tx - 1] + rd*X[tx - 1, ] + sd_v*sqrt(k[tx, ])*stats::rnorm(n)
  X
}

geweke_fcast_context <- function(X, g){
  Y <- X
  Y[!g$observed] <- 0
  mfbdfm:::sweep_context_fcast(Ymat = Y, q = g$q, n = g$n, t = g$t, p = g$p, s = g$s,
                               inventory = g$inventory, Gmat_prealloc = g$Gmat_prealloc,
                               priors = g$priors, control = g$control,
                               stochastic_volatility = FALSE, serial_correlation = TRUE,
                               factor_outliers = isTRUE(g$factor_outliers),
                               fat_tails = isTRUE(g$fat_tails))
}

# The moments compared
geweke_fcast_moments <- function(state, g){
  L <- as.matrix(state$lambda); v <- Matrix::diag(state$sigma); r <- Matrix::diag(state$rho)
  f <- state$f; tt <- nrow(f)
  cc <- L %*% f[tt, ]                 # each series' common component in the last week
  c(l_wk1 = L[1, 1], l_mo1 = L[3, 1], l2_wk1 = sum(L[1, ]^2), l2_wk2 = sum(L[2, ]^2),
    l2_mo1 = sum(L[3, ]^2), l2_mo2 = sum(L[4, ]^2),
    lx_wk1_mo1 = sum(L[1, ] * L[3, ]), lx_mo1_mo2 = sum(L[3, ] * L[4, ]),
    sigma_wk1 = v[1], sigma_wk2 = v[2], sigma_mo1 = v[3], sigma_mo2 = v[4],
    rho_wk1 = r[1], rho_wk1_2 = r[1]^2, rho_mo1_2 = r[3]^2, rho_mo2_2 = r[4]^2, rho_mo1_4 = r[3]^4,
    sigmaRho_mo1 = v[3]*r[3]^2,
    f_var = mean(f^2), f_last2 = sum(f[tt, ]^2), f12 = mean(f[, 1]*f[, 2]),
    cc_wk1 = cc[1], cc_mo1 = cc[3], cc2_wk1 = cc[1]^2, cc2_mo1 = cc[3]^2,
    if(isTRUE(g$factor_outliers)){
      o <- state$fo
      c(o_log = mean(log(o[-1])), o_inv = mean(1/o[-1]), o_last = log(o[tt]),
        f_last_o = sum(f[tt, ]^2)/o[tt])
    },
    if(isTRUE(g$fat_tails)){
      k <- state$kappa
      c(k_log_wk = mean(log(k[, 1:2])), k_inv_wk = mean(1/k[, 1:2]),
        k_log_mo = mean(log(k[g$observed[, 3], 3:4])), k_last_mo1 = log(k[g$t, 3]),
        sigK_wk1 = Matrix::diag(state$sigma)[1]*mean(k[, 1]))
    })
}

geweke_fcast_n <- function(g) length(geweke_fcast_moments(geweke_fcast_prior_draw(g), g))

geweke_fcast_marginal <- function(draws, g){
  m <- geweke_fcast_n(g)
  t(vapply(seq_len(draws), function(i) geweke_fcast_moments(geweke_fcast_prior_draw(g), g), numeric(m)))
}

geweke_fcast_successive <- function(sweeps, g){
  state <- geweke_fcast_prior_draw(g)
  out <- matrix(NA_real_, sweeps, geweke_fcast_n(g))
  for(i in seq_len(sweeps)){
    ctx <- geweke_fcast_context(geweke_fcast_simulate_x(state, g), g)
    state <- mfbdfm:::gibbs_sweep_fcast(state, ctx)
    state$phi <- geweke_fcast_phi(g)    # held fixed: conditioned on, in both simulators
    out[i, ] <- geweke_fcast_moments(state, g)
  }
  colnames(out) <- names(geweke_fcast_moments(state, g))
  out
}

geweke_fcast_se <- function(x, batches = 40L){
  b <- floor(seq_along(x)/(length(x) + 1)*batches)
  stats::sd(tapply(x, b, mean))/sqrt(batches)
}

#' @param patch Called in each worker before sampling, e.g. to swap in a known
#'   wrong function as a negative control.
geweke_fcast_run <- function(sweeps = 20000L, draws = 200000L, chains = 4L, burn = 500L,
                             patch = NULL, seed = 2026L, factor_outliers = FALSE,
                             fat_tails = FALSE){

  cl <- parallel::makeCluster(chains)
  on.exit(parallel::stopCluster(cl))
  parallel::clusterSetRNGStream(cl, seed)
  wd <- getwd()
  parallel::clusterExport(cl, c("patch", "wd", "sweeps", "draws", "burn", "factor_outliers", "fat_tails"),
                          envir = environment())
  parallel::clusterEvalQ(cl, {
    setwd(wd)
    suppressMessages(devtools::load_all(".", quiet = TRUE))
    source("dev/geweke_fcast.R")
    if(is.function(patch)) patch()
    NULL
  })
  res <- parallel::parLapply(cl, seq_len(chains), function(i){
    g <- geweke_fcast_setup(factor_outliers = factor_outliers, fat_tails = fat_tails)
    list(succ = geweke_fcast_successive(sweeps + burn, g)[-seq_len(burn), ],
         marg = geweke_fcast_marginal(draws, g))
  })

  se_chain <- sapply(res, function(r) apply(r$succ, 2, geweke_fcast_se))
  mean_succ <- rowMeans(sapply(res, function(r) colMeans(r$succ)))
  se_succ <- sqrt(rowSums(se_chain^2))/chains
  marg <- do.call(rbind, lapply(res, `[[`, "marg"))
  mean_marg <- colMeans(marg)
  se_marg <- apply(marg, 2, stats::sd)/sqrt(nrow(marg))
  z <- (mean_succ - mean_marg)/sqrt(se_succ^2 + se_marg^2)

  out <- data.frame(moment = names(z), marginal = round(mean_marg, 4),
                    successive = round(mean_succ, 4), se = round(se_succ, 4),
                    z = round(z, 2), row.names = NULL)
  attr(out, "max_abs_z") <- max(abs(z))
  out

}

# The paper's get_zmat_fcast(), with the two distributed-lag indices swapped
# (#166): a known wrong conditional for lambda, the negative control.
use_paper_zmat_fcast <- function(){
  ns <- asNamespace("mfbdfm")
  wrong <- function(f, n, t, s, Llist, rho){
    Reduce("+", lapply(0:(s+1), function(sx){
      if(sx == 0){
        aux <- Llist[[as.character(0)]]
      } else if(sx == s+1){
        aux <- -rho %*% Llist[[as.character(s)]]
      } else {
        aux <- Llist[[as.character(sx-1)]] - rho %*% Llist[[as.character(sx)]]
      }
      f[seq(from = 2+s-sx, to = t+s-sx), ] %x% aux
    }))
  }
  unlockBinding("get_zmat_fcast", ns)
  assign("get_zmat_fcast", wrong, envir = ns)
  lockBinding("get_zmat_fcast", ns)
  invisible()
}
