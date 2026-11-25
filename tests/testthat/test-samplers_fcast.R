test_that("the q-loading collapsed regression is the series' loadings on its aggregated factors (#188)", {
  # draw_factors_fcast() stacks f time-major, q factors within each period, so a
  # series' regression on the factors is kronecker(A, t(lambda_i)).
  inv <- data.frame(key = c("wk", "mo"), type = c("flow", "stock"), freq = c(48, 12),
                    stringsAsFactors = FALSE)
  t <- 24L; s <- 6L; q <- 3L; ix <- 2L
  Llist <- mfbdfm:::get_distributed_lags(inv)
  set.seed(188)
  Y <- matrix(0, t, 2)
  Y[, 1] <- 1
  Y[seq(4, t, by = 4), ix] <- rnorm(t/4)
  obs <- mfbdfm:::series_obs(Y, ix, Llist, t, s)
  reg <- mfbdfm:::collapsed_regression(obs, 0.4)
  f <- matrix(rnorm((t + s) * q), t + s, q)
  lam <- c(0.7, -1.2, 0.3)

  A_q <- kronecker(reg$A, Matrix::Matrix(lam, 1, q))
  expect_equal(as.numeric(A_q %*% matrix(t(f))), as.numeric(reg$A %*% (f %*% lam)),
               tolerance = 1e-12)
})

test_that("with one factor, draw_low_frequency_fcast() is draw_low_frequency() (#188)", {
  # The q-loading draw reduces to the single-factor one, which test-samplers.R
  # checks against the exact marginal: same seed, same draws.
  inv <- data.frame(key = c("wk", "mo"), type = c("flow", "stock"), freq = c(48, 12),
                    stringsAsFactors = FALSE)
  t <- 40L; s <- 6L; ix <- 2L
  Llist <- mfbdfm:::get_distributed_lags(inv)
  set.seed(170)
  f <- as.numeric(stats::arima.sim(list(ar = 0.6), t + s, sd = 0.5))
  Y <- matrix(0, t, 2)
  Y[, 1] <- 1
  Y[seq(4, t, by = 4), ix] <- rnorm(t/4)
  obs <- mfbdfm:::series_obs(Y, ix, Llist, t, s)
  priors <- list(sigma = list(c0 = 6, d0 = 2), rho = list(r0 = 0, R0 = 0.5),
                 lambda = list(b0 = 0, B0 = 1))
  control <- dfm_control("fcast_dfm")

  a <- b <- list(rho = 0.3, lambda = 0.8)
  for(i in 1:200){
    set.seed(i)
    a <- mfbdfm:::draw_low_frequency(obs, f = f, lambda = a$lambda, rho = a$rho, draw_rho = TRUE,
                                     prior_sigma = priors$sigma, prior_rho = priors$rho,
                                     prior_lambda = priors$lambda, control = control)
    set.seed(i)
    b <- mfbdfm:::draw_low_frequency_fcast(obs, f = matrix(f, ncol = 1), lambda = b$lambda,
                                           rho = b$rho, draw_rho = TRUE,
                                           prior_sigma = priors$sigma, prior_rho = priors$rho,
                                           prior_lambda = priors$lambda, control = control)
    expect_equal(c(b$rho, b$sigma, b$lambda), c(a$rho, a$sigma, a$lambda), tolerance = 1e-10)
  }
})

test_that("draw_rho_fcast() leaves the low-frequency series alone when told to (#188)", {
  n <- 2L; t <- 20L; s <- 6L; q <- 2L
  inv <- data.frame(key = c("wk", "mo"), type = c("flow", "stock"), freq = c(48, 12),
                    stringsAsFactors = FALSE)
  Llist <- mfbdfm:::get_distributed_lags(inv)
  set.seed(3)
  r <- mfbdfm:::draw_rho_fcast(Xmat = matrix(rnorm(t * n), t, n),
                               f = matrix(rnorm((t + s) * q), t + s, q),
                               n = n, t = t, s = s, sigma = Matrix::Diagonal(x = c(1, 1)),
                               lambda = Matrix::Matrix(1, n, q), Llist = Llist, inventory = inv,
                               prior = list(r0 = 0, R0 = 5), control = dfm_control("fcast_dfm"),
                               skip = 2L, rho_old = c(0.1, -0.77))
  expect_equal(Matrix::diag(r)[2], -0.77)
})

test_that("a fcast_dfm() sweep keeps the observed cells and draws every series' latent weeks (#188)", {
  data(data_ch_dataset_test, envir = environment())
  target <- "ch.seco.gdp.real.gdp.ssa"
  flows <- lapply(data_ch_dataset_test$flows[c(target, "SWISSMI", "FINANSW")],
                  stats::window, start = 2019)
  stocks <- lapply(data_ch_dataset_test$stocks[c("SWCONPRCE", "VIX")],
                   stats::window, start = 2019)
  set.seed(188)
  fit <- suppressMessages(suppressWarnings(
    fcast_dfm(flows = flows, stocks = stocks, target = target, q = 2, p = 1,
              length_sample = 8, burn_in = 4, thinning = 1, plots = FALSE)))

  X <- as.matrix(fit$final_state$Xmat)
  Y <- as.matrix(fit$data)
  obs <- Y != 0
  expect_true(all(is.finite(X)))
  expect_equal(X[obs], Y[obs], tolerance = 1e-3)
  # the quarterly target's unobserved weeks are drawn, not left at zero
  gi <- match(target, fit$inventory$key)
  expect_gt(stats::sd(X[!obs[, gi], gi]), 0)
})
