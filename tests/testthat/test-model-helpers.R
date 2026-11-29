test_that("create_inventory describes series correctly", {
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)

  expect_equal(nrow(inv), 4)
  expect_setequal(inv$key, c("gdp", "m1", "w1", "s1"))
  expect_equal(inv$freq[inv$key == "gdp"], 4)
  expect_equal(inv$freq[inv$key == "w1"], 48)
  expect_equal(as.character(inv$type[inv$key == "s1"]), "stock")
  expect_equal(as.character(inv$type[inv$key == "gdp"]), "flow")
  expect_equal(inv$mean[inv$key == "gdp"], mean(dat$flows$gdp), tolerance = 1e-12)
  expect_equal(inv$sd[inv$key == "w1"], sd(dat$flows$w1), tolerance = 1e-12)
})

test_that("prepare_data aligns, standardizes, and zero-encodes missings", {
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)
  Ymat <- prepare_data(flows = dat$flows, stocks = dat$stocks,
                       inventory = inv, target = "gdp")

  expect_s3_class(Ymat, "ts")
  expect_equal(frequency(Ymat), 48)
  expect_equal(colnames(Ymat), inv$key)
  expect_false(anyNA(Ymat))

  # weekly series is standardized: mean ~0, sd ~1 on its observed entries
  w1_col <- Ymat[, "w1"]
  expect_equal(mean(w1_col[w1_col != 0]), 0, tolerance = 1e-8)
  expect_equal(sd(w1_col[w1_col != 0]), 1, tolerance = 1e-2)

  # quarterly series only has a non-zero entry once per 12 weekly periods
  gdp_col <- Ymat[, "gdp"]
  expect_lte(sum(gdp_col != 0), length(dat$flows$gdp))
})

test_that("prepare_data keeps the final low-frequency observation", {
  # Regression guard for the trim in prepare_data(), which is
  # zoo::na.trim(is.na = "all") deliberately. The reference multi-factor
  # implementation trimmed with window(start = min(raw times), end = max(raw
  # times)) instead, and that variant silently drops the most recent quarterly
  # observation: prepare_data() shifts a low-frequency observation to the *end*
  # of its period, while the raw times window() would be handed are pre-shift.
  #
  # The shape of this fixture is the entire point of the test, so do not
  # "simplify" it. The weekly series must stop at or before the quarterly
  # series' *raw* end, so that the latest raw time anywhere in the inputs
  # (2015.75) falls short of the quarterly series' *shifted* end
  # (2015.75 + 11/48). On the shipped dataset the weekly series run past that
  # point and the two rules coincide -- which is exactly why the bug went
  # unnoticed there, and why make_synth_dat() cannot be used here.
  gdp <- stats::ts(seq(0.1, 0.8, by = 0.1), start = c(2014, 1), frequency = 4)
  w1 <- stats::ts(sin(seq_len(85)), start = c(2014, 1), frequency = 48)

  # the premise the discrimination rests on: no series reaches the shifted end
  shifted_end <- 2015.75 + 11 / 48
  expect_lt(max(time(gdp)), shifted_end)
  expect_lt(max(time(w1)), shifted_end)

  inv <- create_inventory(flows = list(gdp = gdp, w1 = w1), stocks = NULL)
  Ymat <- prepare_data(flows = list(gdp = gdp, w1 = w1), stocks = NULL,
                       inventory = inv, target = "gdp")

  # the trimmed matrix must extend to the shifted end, and every quarterly
  # observation must survive -- the window() variant loses the last one
  expect_equal(max(time(Ymat)), shifted_end, tolerance = 1e-6)
  expect_equal(sum(Ymat[, "gdp"] != 0), length(gdp))
  expect_equal(unname(Ymat[nrow(Ymat), "gdp"]),
               (gdp[length(gdp)] - mean(gdp)) / sd(gdp),
               tolerance = 1e-12)
})

test_that("distributed lag and system matrices have the right dimensions", {
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)

  k <- max(inv$freq) / min(inv$freq) # 12
  s <- 2 * (k - 1)                   # 22
  Llist <- mfbdfm:::get_distributed_lags(inv)

  expect_length(Llist, s + 1)
  expect_named(Llist, as.character(0:s))
  expect_equal(dim(Llist[["0"]]), c(nrow(inv), nrow(inv)))

  # flow weights sum to the frequency ratio, stock weights average to 1
  wsum <- Reduce(`+`, lapply(Llist, Matrix::diag))
  expected <- ifelse(inv$type == "flow", max(inv$freq) / inv$freq, 1)
  expect_equal(unname(wsum), unname(expected), tolerance = 1e-12)

  n <- nrow(inv); t <- 100; f <- matrix(rnorm(t + s), t + s, 1)
  rho <- Matrix::Diagonal(x = runif(n)); lambda <- Matrix::Matrix(1, n, 1)
  Zmat <- mfbdfm:::get_zmat(f = f, n = n, t = t, s = s, Llist = Llist, rho = rho)
  expect_equal(dim(Zmat), c(n * (t - 1), n))
})

test_that("the loading regressor and the factor regressor describe one equation (#166)", {
  # Z %*% lambda and G %*% f are the same fitted values, once written as linear
  # in the loadings and once as linear in the factor. get_zmat() once had two
  # lag indices swapped, which a check of its dimensions could not see.
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)
  n <- nrow(inv); t <- 60
  s <- 2 * (max(inv$freq) / min(inv$freq) - 1)
  Llist <- mfbdfm:::get_distributed_lags(inv)

  set.seed(166)
  rho <- Matrix::Diagonal(x = runif(n, -0.9, 0.9))
  gmat <- function(lambda){
    mfbdfm:::get_gmat(mfbdfm:::get_gmat_prealloc(n = n, q = 1, s = s, t = t),
                      Llist = Llist, rho = rho, lambda = lambda, s = s, t = t, n = n)
  }

  f <- matrix(rnorm(t + s), t + s, 1)
  lambda <- Matrix::Matrix(rnorm(n), n, 1)
  Zmat <- mfbdfm:::get_zmat(f = f, n = n, t = t, s = s, Llist = Llist, rho = rho)
  expect_equal(as.numeric(Zmat %*% lambda), as.numeric(gmat(lambda) %*% f),
               tolerance = 1e-12)

  # the multi-factor form: the fitted values add up over the factors
  f2 <- matrix(rnorm(2 * (t + s)), t + s, 2)
  lambda2 <- matrix(rnorm(2 * n), n, 2)
  Z2 <- mfbdfm:::get_zmat_fcast(f = f2, n = n, t = t, s = s, Llist = Llist, rho = rho)
  by_factor <- lapply(1:2, function(k){
    as.numeric(gmat(Matrix::Matrix(lambda2[, k], n, 1)) %*% f2[, k])
  })
  expect_equal(as.numeric(Z2 %*% as.vector(lambda2)), by_factor[[1]] + by_factor[[2]],
               tolerance = 1e-12)
})

test_that("prepare_data(fill = NA) keeps the missingness mask", {
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)
  zero <- prepare_data(flows = dat$flows, stocks = dat$stocks,
                       inventory = inv, target = "gdp")
  na <- prepare_data(flows = dat$flows, stocks = dat$stocks,
                     inventory = inv, target = "gdp", fill = NA)

  expect_equal(dim(na), dim(zero))
  expect_true(anyNA(na))
  # the two agree everywhere the zero-coded version is not a missing marker
  expect_equal(which(is.na(na)), which(zero == 0))
  expect_equal(na[!is.na(na)], zero[zero != 0])
})

test_that("the prepared data does not depend on the units of the inputs (BS7.4a)", {
  # BS7.4a asks what any assumption about input scales implies. The assumption
  # here is that there is none: every series is standardized by its own mean
  # and sd, so an affine change of units in ANY input leaves the estimation
  # problem identical, and the target's own two moments are the entire route by
  # which the nowcast gets back onto the input scale.
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)
  Ymat <- prepare_data(flows = dat$flows, stocks = dat$stocks,
                       inventory = inv, target = "gdp")

  for (key in c("m1", "gdp")) {              # a predictor, and the target
    rescaled <- dat
    where <- if (key %in% names(dat$flows)) "flows" else "stocks"
    rescaled[[where]][[key]] <- dat[[where]][[key]] * 1000 + 50

    inv2 <- create_inventory(flows = rescaled$flows, stocks = rescaled$stocks)
    Y2 <- prepare_data(flows = rescaled$flows, stocks = rescaled$stocks,
                       inventory = inv2, target = "gdp")

    # same problem, to floating point: a*x + b standardizes to (x - mean)/sd
    expect_equal(as.matrix(Y2), as.matrix(Ymat), tolerance = 1e-10)
    expect_identical(stats::tsp(Y2), stats::tsp(Ymat))

    # the units live entirely in the inventory, which is what de-standardizes
    # the output again
    expect_equal(inv2$sd[inv2$key == key], inv$sd[inv$key == key] * 1000)
    expect_equal(inv2$mean[inv2$key == key], inv$mean[inv$key == key] * 1000 + 50)
    # and no other series is touched
    others <- setdiff(inv$key, key)
    expect_equal(inv2$sd[match(others, inv2$key)], inv$sd[match(others, inv$key)])
  }
})


test_that("target_period_rows matches the old modulo rule where it worked (#147)", {
  dat <- make_synth_dat()
  inv <- create_inventory(flows = dat$flows, stocks = dat$stocks)
  Ymat <- prepare_data(flows = dat$flows, stocks = dat$stocks,
                       inventory = inv, target = "gdp")

  tt <- stats::time(Ymat)
  freq_max <- max(inv$freq)

  for (fq in sort(unique(inv$freq))) {
    old <- which(round(tt + 1/freq_max, 3) %% (1/fq) == 0)
    new <- mfbdfm:::target_period_rows(tt, freq_max, fq)

    # every series is observed on its own grid, so the count is fixed by the
    # panel's length - the old rule returned nothing at all unless 1/fq was
    # exactly representable, which is the bug
    expect_equal(length(new), length(seq(1, length(tt), by = freq_max/fq)))

    # and where the float modulo did produce an answer (fq = 4), it is the
    # same one: the fix is behaviour-preserving for a quarterly target
    if (length(old) > 0) expect_identical(as.integer(new), as.integer(old))
  }
})


test_that("get_gmat has no middle lag blocks for a single-frequency panel (#147)", {
  # s = 0 made lapply((s-1):0, ...) read Llist[["-1"]], i.e. NULL, and
  # rho %*% NULL recursed in Matrix's dispatch rather than erroring
  n <- 3L
  inv <- data.frame(key = c("a", "b", "c"),
                    type = factor(c("flow", "flow", "stock"),
                                  levels = c("stock", "flow")),
                    freq = rep(12, n), stringsAsFactors = FALSE)
  Llist <- mfbdfm:::get_distributed_lags(inv)
  expect_named(Llist, "0")

  t <- 10L
  Gmat <- mfbdfm:::get_gmat(mfbdfm:::get_gmat_prealloc(n = n, q = 1, s = 0, t = t),
                            Llist = Llist,
                            rho = Matrix::Diagonal(x = rep(0.3, n)),
                            lambda = matrix(1, n, 1),
                            s = 0, t = t, n = n)

  # q*(t+s) rows by n*(t-1) columns, transposed by get_gmat()
  expect_equal(dim(Gmat), c(n*(t - 1L), t))
  expect_true(all(is.finite(as.matrix(Gmat))))
})

test_that("create_inventory() can leave a period out of the moments (#190)", {
  data(data_ch_dataset_test, envir = environment())
  fl <- data_ch_dataset_test$flows[1:3]
  a <- create_inventory(flows = fl, stocks = NULL)
  b <- create_inventory(flows = fl, stocks = NULL, scale_exclude = c(2020, 2021.5))
  expect_identical(a[, c("key", "type", "freq")], b[, c("key", "type", "freq")])
  x <- fl[[1]]; tt <- as.numeric(time(x)); keep <- !(tt >= 2020 & tt < 2021.5)
  expect_equal(b$sd[1], stats::sd(as.numeric(x)[keep], na.rm = TRUE))
  expect_equal(b$mean[1], mean(as.numeric(x)[keep], na.rm = TRUE))
  # NULL is the whole series, exactly
  expect_identical(a, create_inventory(flows = fl, stocks = NULL, scale_exclude = NULL))
  expect_error(dfm_control("ind_dfm", scale_exclude = c(2021, 2020)), "scale_exclude")
  expect_error(dfm_control("fcast_dfm", scale_exclude = 2020), "scale_exclude")
})

test_that("ind_dfm() standardises with scale_exclude and still runs (#190)", {
  set.seed(190)
  fit <- suppressMessages(ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5,
                                  control = dfm_control("ind_dfm", verbose = FALSE,
                                                        scale_exclude = c(2020, 2021.5))))
  inv <- create_inventory(flows = mfbdfm_example_data$flows, stocks = mfbdfm_example_data$stocks,
                          scale_exclude = c(2020, 2021.5))
  expect_equal(fit$inventory$sd, inv$sd[match(fit$inventory$key, inv$key)])
  expect_true(all(is.finite(fit$nowcast)))
})
