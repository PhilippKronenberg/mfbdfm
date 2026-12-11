# Checks on a fit's published quantities, for use before publishing (#172).
#
# mfbdfm_diagnostics() judges parameters. This judges what a reader sees. A clean
# parameter table does not certify a nowcast: on the real panel, a fit with most
# parameters clean had a nowcast effective sample size below 10.


#' Rank-normalise a chain (Vehtari et al. 2021)
#'
#' @noRd
rank_normal <- function(x){
  stats::qnorm((rank(x, ties.method = "average") - 3/8)/(length(x) + 1/4))
}


#' Effective sample size of a rank-normalised chain
#'
#' @noRd
ess_rank <- function(x){
  if(stats::sd(x) < 1e-12) return(NA_real_)
  as.numeric(coda::effectiveSize(coda::mcmc(rank_normal(x))))
}


#' Split R-hat of a rank-normalised chain
#'
#' One chain cut in half, so it detects drift within the chain and not two chains
#' settling in different places.
#'
#' @noRd
rhat_split <- function(x){
  if(stats::sd(x) < 1e-12) return(NA_real_)
  z <- rank_normal(x)
  n <- floor(length(z)/2)
  a <- z[seq_len(n)]
  b <- z[length(z) - n + seq_len(n)]
  W <- (stats::var(a) + stats::var(b))/2
  B <- n*stats::var(c(mean(a), mean(b)))
  sqrt(((n - 1)/n*W + B/n)/W)
}


#' Quality checks on a fit's published quantities
#'
#' Measures the mixing and the precision of what is actually published, which
#' parameter diagnostics do not. Meant as a gate: if a check fails, keep the
#' last publication and investigate, rather than lowering the bar.
#'
#' @details
#' For the latest unobserved nowcast (annualised percentage points), the latest
#' weekly value and the mean of the latest 13 weeks. For an [ind_dfm()] fit the
#' weekly value is the factor; for a [fcast_dfm()] fit it is the target's weekly
#' common component, the target's loadings times the factors, on the same
#' published scale, which no rotation changes. With `extend_to`, "latest" means
#' the latest *observed* week and the latest quarter in `fit$nowcast`, not the
#' forecast beyond them:
#'
#' \describe{
#'   \item{`ess`}{Rank-normalised effective sample size, at least `ess_min`.}
#'   \item{`mcse`}{Monte Carlo error of the mean, `sd / sqrt(ess)`, at most
#'     `mcse_max`.}
#'   \item{`rhat`}{Split R-hat from one chain cut in half, at most `rhat_max`.}
#' }
#'
#' And for the fit as a whole:
#'
#' \describe{
#'   \item{`anchor`}{An [ind_dfm()] nowcast reproduces the observed target, largest
#'     absolute difference at most `anchor_max`.}
#'   \item{`rho_fallback`}{How often `rho` was forced to `rho_fallback` rather than
#'     drawn, at most `fallback_max` of the draws per series. An [ind_dfm()] fit.}
#'   \item{`parameters`}{The smallest effective sample size among the identified
#'     parameters, at least `param_ess_min`.}
#'   \item{`exact`}{With `exact`, the chain's latest nowcast differs from
#'     [mfbdfm_exact()]'s by at most `exact_z` joint Monte Carlo errors.}
#'   \item{`unexplained`}{With `unexplained`, the part of a revision the news
#'     decomposition leaves unexplained is at most `unexplained_max`.}
#' }
#'
#' The default limits follow Vehtari et al. (2021) for ESS and R-hat. The limit on
#' the Monte Carlo error is a judgement about one-decimal communication: `mcse_max`
#' of 0.10 means that two runs differ by about 0.14 (one standard deviation).
#'
#' @param fit A fitted model carrying its draws, the default.
#' @param exact Optional result of [mfbdfm_exact()] on `fit`.
#' @param unexplained Optional single number: the published revision minus the
#'   sum of its news, in annualised points.
#' @param ess_min,mcse_max,rhat_max,anchor_max,fallback_max,param_ess_min,exact_z,unexplained_max
#'   The limits, see Details.
#'
#' @return A data frame of class `"mfbdfm_quality"` with columns `check`, `value`,
#'   `limit`, `pass`. A check that does not apply here is left out. `pass` is `NA`
#'   for one that cannot be judged, such as a constant chain. The attribute `pass`
#'   is `TRUE` only if no row has `pass` of `FALSE`.
#'
#' @references
#' Vehtari, A., Gelman, A., Simpson, D., Carpenter, B., & Burkner, P.-C. (2021).
#' Rank-normalization, folding, and localization: An improved R-hat for assessing
#' convergence of MCMC. *Bayesian Analysis*, 16(2), 667-718.
#' \doi{10.1214/20-BA1221}
#'
#' @seealso [mfbdfm_quality_chains()] for several chains of one model,
#'   [mfbdfm_diagnostics()] for every parameter, [mfbdfm_exact()].
#'
#' @examples
#' \donttest{
#' data(mfbdfm_example_data)
#' set.seed(1)
#' fit <- ind_dfm(mfbdfm_example_data, length_sample = 200, burn_in = 50)
#' q <- mfbdfm_quality(fit)
#' q
#' attr(q, "pass")
#' }
#'
#' @family model functions
#' @export
mfbdfm_quality <- function(fit, exact = NULL, unexplained = NULL,
                           ess_min = 400, mcse_max = 0.10, rhat_max = 1.01,
                           anchor_max = 1e-3, fallback_max = 0.01,
                           param_ess_min = 100, exact_z = 3, unexplained_max = 0.5){

  if(!inherits(fit, c("ind_dfm", "fcast_dfm"))){
    stop("`fit` must be a fitted model from ind_dfm() or fcast_dfm(), not an object ",
         "of class ", paste(class(fit), collapse = "/"), ".", call. = FALSE)
  }
  d <- fit$draws
  if(is.null(d)){
    stop("`fit` carries no draws. Refit it with `keep_draws = TRUE`, the default.",
         call. = FALSE)
  }
  if(!is.null(exact) && !inherits(exact, "mfbdfm_exact")){
    stop("`exact` must come from mfbdfm_exact(), not an object of class ",
         paste(class(exact), collapse = "/"), ".", call. = FALSE)
  }
  if(!is.null(unexplained) && (!is.numeric(unexplained) || length(unexplained) != 1L ||
                               is.na(unexplained))){
    stop("`unexplained` must be a single number or NULL.", call. = FALSE)
  }

  rows <- list()
  add <- function(check, value, limit, pass){
    rows[[length(rows) + 1L]] <<- data.frame(check = check, value = as.numeric(value),
                                             limit = as.numeric(limit), pass = pass,
                                             stringsAsFactors = FALSE)
  }
  judge <- function(ok) if(length(ok) != 1L || is.na(ok)) NA else ok

  chain_checks <- function(label, x){
    e <- ess_rank(x)
    m <- if(is.na(e)) NA_real_ else stats::sd(x)/sqrt(e)
    r <- rhat_split(x)
    add(paste0(label, ": ess"), e, ess_min, judge(e >= ess_min))
    add(paste0(label, ": mcse"), m, mcse_max, judge(m <= mcse_max))
    add(paste0(label, ": rhat"), r, rhat_max, judge(r <= rhat_max))
  }

  # the latest quarter the chain actually has to estimate. Only among the quarters
  # the fit publishes: a fit padded with `extend_to` also carries draws for the
  # quarters beyond, and `run_wai_adj()` trims those off `fit$nowcast`, so
  # grading them would grade a forecast and compare it with an exact estimate of
  # a different quarter.
  NC <- d$nowcast
  latent <- which(apply(NC, 2, stats::sd)*400 > 1e-3)
  latent <- latent[latent <= length(fit$nowcast)]
  # and not past the quarter of the last week with data: fcast_dfm() keeps the
  # quarters that `extend` adds in fit$nowcast, and those are forecasts (#188)
  latent <- latent[as.numeric(stats::time(fit$nowcast))[latent] <= last_data_time(fit) + 1e-9]
  nc_col <- if(length(latent)) max(latent) else NA_integer_
  if(!is.na(nc_col)) chain_checks("latest nowcast", NC[, nc_col]*400)

  if(!is.null(d$factor_recent)){
    chain_checks("latest week", d$factor_recent[, ncol(d$factor_recent)])
    chain_checks("latest 13 weeks", rowMeans(d$factor_recent))
  }

  if(inherits(fit, "ind_dfm")){

    target <- stats::na.omit(fit$data_raw[[fit$target]])
    n_obs <- min(length(target), length(fit$nowcast))
    gap <- max(abs(as.numeric(fit$nowcast)[seq_len(n_obs)] - as.numeric(target)[seq_len(n_obs)]))
    add("anchor", gap, anchor_max, judge(gap <= anchor_max))

    # per series, as documented: a panel average would let one series fall back
    # on every draw while 46 others never do. A fit made before the count per
    # series existed falls back to the average.
    by <- fit$internal$rho_fallback_by_series
    if(length(by)){
      share <- max(by)/nrow(NC)
      add("rho_fallback", share, fallback_max, judge(share <= fallback_max))
    } else if(!is.null(fit$internal$rho_fallback)){
      share <- fit$internal$rho_fallback/(nrow(NC)*nrow(fit$inventory))
      add("rho_fallback", share, fallback_max, judge(share <= fallback_max))
    }

  }

  P <- d$parameters
  if(d$info$n_burn_in > 0) P <- P[-seq_len(d$info$n_burn_in), , drop = FALSE]
  P <- P[, setdiff(colnames(P), d$info$unidentified), drop = FALSE]
  ess_all <- apply(P, 2, ess_rank)
  worst <- suppressWarnings(min(ess_all, na.rm = TRUE))
  add("parameters: smallest ess", worst, param_ess_min, judge(worst >= param_ess_min))

  if(!is.null(exact) && !is.na(nc_col)){
    x <- NC[, nc_col]*400
    e <- ess_rank(x)
    pos <- min(nc_col, length(exact$nowcast))
    se <- sqrt((stats::sd(x)^2/e) + (exact$mcse_nowcast[pos]*400)^2)
    z <- abs(mean(x) - exact$nowcast[pos]*400)/se
    add("chain vs exact: |z|", z, exact_z, judge(z <= exact_z))
  }

  if(!is.null(unexplained)){
    add("unexplained revision", abs(unexplained), unexplained_max,
        judge(abs(unexplained) <= unexplained_max))
  }

  out <- do.call(rbind, rows)
  structure(out, class = c("mfbdfm_quality", "data.frame"),
            pass = !any(out$pass %in% FALSE))

}


#' @rdname mfbdfm_quality
#' @method print mfbdfm_quality
#' @param x An object from `mfbdfm_quality()`.
#' @param ... Ignored.
#' @export
print.mfbdfm_quality <- function(x, ...){

  cat("Quality checks:", if(isTRUE(attr(x, "pass"))) "PASS" else "FAIL", "\n")
  for(i in seq_len(nrow(x))){
    cat(sprintf("  %-4s %-28s %10s   limit %s\n",
                if(is.na(x$pass[i])) "n/a" else if(x$pass[i]) "ok" else "FAIL",
                x$check[i], format(signif(x$value[i], 4)), format(x$limit[i])))
  }
  invisible(x)

}


#' Split R-hat over several chains, rank-normalised (Vehtari et al. 2021)
#'
#' Each chain cut in half, all draws rank-normalised together.
#' @noRd
rhat_chains <- function(L){
  n <- min(lengths(L))
  if(n < 4L) return(NA_real_)
  L <- lapply(L, function(v) v[seq_len(n)])
  x <- unlist(L)
  if(stats::sd(x) < 1e-12) return(NA_real_)
  Z <- matrix(rank_normal(x), n)
  h <- floor(n/2)
  S <- cbind(Z[seq_len(h), , drop = FALSE], Z[n - h + seq_len(h), , drop = FALSE])
  W <- mean(apply(S, 2, stats::var))
  B <- h*stats::var(colMeans(S))
  sqrt(((h - 1)/h*W + B/h)/W)
}


#' Quality checks across several chains of one model
#'
#' What one chain cannot show: whether independent chains of the same model on
#' the same data agree. Run before publishing a model whose single chain could
#' have settled somewhere the others do not, and in particular for
#' [fcast_dfm()], where each chain identifies its factors by its own rotation.
#'
#' @details
#' For the latest unobserved nowcast, the latest week and the latest 13 weeks
#' (as in [mfbdfm_quality()]), pooled over all chains:
#'
#' \describe{
#'   \item{`rhat`}{Split R-hat across the chains, rank-normalised, at most
#'     `rhat_max`. This is the check that catches chains settling in different
#'     places, which a split R-hat within one chain cannot.}
#'   \item{`ess`}{The chains' effective sample sizes added up, at least `ess_min`.}
#'   \item{`mcse`}{Monte Carlo error of the pooled mean, at most `mcse_max`.}
#' }
#'
#' And for the chains as a whole:
#'
#' \describe{
#'   \item{`parameters`}{The largest split R-hat and the smallest pooled
#'     effective sample size among the identified parameters that compare across
#'     chains. For a [fcast_dfm()] fit the loadings and VAR coefficients are left
#'     out: each chain is rotated to its own reference, so they need not agree
#'     even when the chains do.}
#'   \item{`factors`}{Each chain's factors matched to the first chain's by the
#'     largest absolute correlation of their posterior means: the smallest of
#'     those correlations, at least `factor_cor_min`. For [fcast_dfm()] this
#'     says whether the chains find the same factors, up to order and sign.}
#' }
#'
#' @param fits A list of at least two fits of the same class, carrying their
#'   draws, of the same model on the same data with different seeds.
#' @param ess_min,mcse_max,rhat_max,param_ess_min The limits, as in
#'   [mfbdfm_quality()], applied to the pooled draws.
#' @param factor_cor_min Limit for `factors`, see Details.
#'
#' @return A data frame of class `"mfbdfm_quality"`, as from [mfbdfm_quality()].
#'
#' @seealso [mfbdfm_quality()] for one chain.
#'
#' @examples
#' \donttest{
#' data(mfbdfm_example_data)
#' fits <- lapply(1:2, function(seed){
#'   set.seed(seed)
#'   ind_dfm(mfbdfm_example_data, length_sample = 200, burn_in = 50)
#' })
#' mfbdfm_quality_chains(fits)
#' }
#'
#' @family model functions
#' @export
mfbdfm_quality_chains <- function(fits, ess_min = 400, mcse_max = 0.10, rhat_max = 1.01,
                                  param_ess_min = 100, factor_cor_min = 0.95){

  if(!is.list(fits) || inherits(fits, c("ind_dfm", "fcast_dfm")) || length(fits) < 2L){
    stop("`fits` must be a list of at least two fits, one per chain.", call. = FALSE)
  }
  cls <- vapply(fits, function(f) class(f)[1], "")
  if(!all(cls %in% c("ind_dfm", "fcast_dfm")) || length(unique(cls)) != 1L){
    stop("`fits` must all come from ind_dfm(), or all from fcast_dfm(), not ",
         paste(unique(cls), collapse = "/"), ".", call. = FALSE)
  }
  if(any(vapply(fits, function(f) is.null(f$draws), TRUE))){
    stop("Every fit in `fits` must carry its draws: refit with `keep_draws = TRUE`.",
         call. = FALSE)
  }
  D <- lapply(fits, `[[`, "draws")
  if(length(unique(lapply(D, function(d) colnames(d$nowcast)))) != 1L ||
     length(unique(lapply(fits, function(f) f$inventory$key))) != 1L){
    stop("`fits` must be the same model on the same data: their series or ",
         "nowcast periods differ.", call. = FALSE)
  }
  is_fcast <- cls[1] == "fcast_dfm"

  rows <- list()
  add <- function(check, value, limit, pass){
    rows[[length(rows) + 1L]] <<- data.frame(check = check, value = as.numeric(value),
                                             limit = as.numeric(limit), pass = pass,
                                             stringsAsFactors = FALSE)
  }
  judge <- function(ok) if(length(ok) != 1L || is.na(ok)) NA else ok
  pooled <- function(label, L){
    e <- sum(vapply(L, ess_rank, 0))
    x <- unlist(L)
    m <- if(is.na(e)) NA_real_ else stats::sd(x)/sqrt(e)
    r <- rhat_chains(L)
    add(paste0(label, ": rhat"), r, rhat_max, judge(r <= rhat_max))
    add(paste0(label, ": ess"), e, ess_min, judge(e >= ess_min))
    add(paste0(label, ": mcse"), m, mcse_max, judge(m <= mcse_max))
  }

  NC1 <- D[[1]]$nowcast
  latent <- which(apply(NC1, 2, stats::sd)*400 > 1e-3)
  latent <- latent[latent <= length(fits[[1]]$nowcast)]
  latent <- latent[as.numeric(stats::time(fits[[1]]$nowcast))[latent] <= last_data_time(fits[[1]]) + 1e-9]
  if(length(latent)){
    j <- max(latent)
    pooled("latest nowcast", lapply(D, function(d) d$nowcast[, j]*400))
  }
  if(all(vapply(D, function(d) !is.null(d$factor_recent), TRUE))){
    pooled("latest week", lapply(D, function(d) d$factor_recent[, ncol(d$factor_recent)]))
    pooled("latest 13 weeks", lapply(D, function(d) rowMeans(d$factor_recent)))
  }

  P <- lapply(D, function(d){
    M <- d$parameters
    if(!is.null(d$info$n_burn_in) && d$info$n_burn_in > 0) M <- M[-seq_len(d$info$n_burn_in), , drop = FALSE]
    keep <- setdiff(colnames(M), d$info$unidentified)
    if(is_fcast) keep <- keep[!grepl("^lambda\\[|^phi", keep)]
    M[, keep, drop = FALSE]
  })
  common <- Reduce(intersect, lapply(P, colnames))
  if(length(common)){
    rh <- vapply(common, function(nm) rhat_chains(lapply(P, function(M) M[, nm])), 0)
    es <- vapply(common, function(nm) sum(vapply(P, function(M) ess_rank(M[, nm]), 0)), 0)
    worst_r <- suppressWarnings(max(rh, na.rm = TRUE))
    worst_e <- suppressWarnings(min(es, na.rm = TRUE))
    add("parameters: largest rhat", worst_r, rhat_max, judge(worst_r <= rhat_max))
    add("parameters: smallest ess", worst_e, param_ess_min, judge(worst_e >= param_ess_min))
  }

  F1 <- as.matrix(fits[[1]]$factor)
  worst_c <- Inf
  for(k in seq_along(fits)[-1]){
    Fk <- as.matrix(fits[[k]]$factor)
    n_f <- min(nrow(F1), nrow(Fk))
    C <- abs(stats::cor(F1[seq_len(n_f), , drop = FALSE], Fk[seq_len(n_f), , drop = FALSE]))
    C[is.na(C)] <- 0
    for(r in seq_len(ncol(C))){
      w <- which(C == max(C), arr.ind = TRUE)[1, ]
      worst_c <- min(worst_c, C[w[1], w[2]])
      C[w[1], ] <- -1
      C[, w[2]] <- -1
    }
  }
  add("factors: smallest matched |corr|", worst_c, factor_cor_min, judge(worst_c >= factor_cor_min))

  out <- do.call(rbind, rows)
  structure(out, class = c("mfbdfm_quality", "data.frame"),
            pass = !any(out$pass %in% FALSE))

}


#' Time of the last week with any observation
#'
#' `fit$data` is the prepared panel, zeros where a value is missing, and runs on
#' past the data when the fit was extended. `Inf` when the fit carries no data,
#' so that nothing is excluded (#188).
#'
#' @noRd
last_data_time <- function(fit){
  Y <- fit$data
  if(is.null(Y)) return(Inf)
  M <- as.matrix(Y)
  r <- which(rowSums(M != 0 & !is.na(M)) > 0)
  if(!length(r)) return(Inf)
  as.numeric(stats::time(Y))[max(r)]
}
