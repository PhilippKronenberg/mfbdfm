#' Build an inventory of the model input series
#'
#' Combines the flow and stock series lists into a data frame describing
#' each series: its name, type, frequency, and the mean and standard
#' deviation used for standardization in [prepare_data()].
#'
#' @param flows Named list of `ts` objects treated as flow variables, or
#'   `NULL` for a model with no flow variables.
#' @param stocks Named list of `ts` objects treated as stock variables, or
#'   `NULL` for a model with no stock variables.
#' @param scale_exclude `NULL`, or `c(from, to)` in decimal years: the
#'   observations dated in `[from, to)` are left out of `mean` and `sd`, though
#'   not out of the data (#190). See `scale_exclude` in [dfm_control()].
#'
#' @return A data frame with one row per series and columns `key` (series
#'   name), `type` (factor, `"flow"` or `"stock"`), `freq` (observations
#'   per year), `mean` and `sd` (moments of the raw series, NA-removed).
#'
#' @examples
#' data(data_ch_dataset_test)
#' inv <- create_inventory(flows = data_ch_dataset_test$flows,
#'                         stocks = data_ch_dataset_test$stocks)
#' head(inv)
#' # the same moments without 2020 to mid-2021
#' head(create_inventory(flows = data_ch_dataset_test$flows,
#'                       stocks = data_ch_dataset_test$stocks,
#'                       scale_exclude = c(2020, 2021.5)))
#'
#' @family data preparation functions
#' @importFrom stats frequency sd time
#' @export
create_inventory <- function(flows, stocks, scale_exclude = NULL){

  # the values the moments are taken over: all of them, or all outside the
  # excluded window. A series with nothing left outside it keeps all.
  kept <- function(x){
    if(is.null(scale_exclude)) return(x)
    tt <- as.numeric(time(x))
    keep <- !(tt >= scale_exclude[1] & tt < scale_exclude[2])
    v <- as.numeric(x)[keep]
    if(sum(!is.na(v)) < 2) x else v
  }
  mom_mean <- function(x) mean(kept(x), na.rm = TRUE)
  mom_sd <- function(x) sd(kept(x), na.rm = TRUE)

  # construct inventory of time series. Each block is skipped entirely when
  # that side is NULL, so a model can be specified with flows only or stocks
  # only; rbind() drops NULL arguments, so the non-NULL block is returned
  # unchanged and the both-supplied case is byte-for-byte as before.
  if(is.null(flows)){
    df_flows <- NULL
  } else {
    df_flows <- data.frame("key" = as.character(names(flows)),
                           "type" = factor("flow", levels = c("stock","flow")),
                           "freq" = sapply(flows, frequency),
                           "mean" = sapply(flows, mom_mean),
                           "sd" = sapply(flows, mom_sd),
                           stringsAsFactors = FALSE,
                           row.names = NULL)
  }

  if(is.null(stocks)){
    df_stocks <- NULL
  } else {
    df_stocks <- data.frame("key" = names(stocks),
                            "type" = factor("stock", levels = c("stock","flow")),
                            "freq" = sapply(stocks, frequency),
                            "mean" = sapply(stocks, mom_mean),
                            "sd" = sapply(stocks, mom_sd),
                            stringsAsFactors = FALSE,
                            row.names = NULL)
  }

  inventory <- rbind(df_flows, df_stocks)

  # remove NULL entires
  if(length(which(inventory$key == "") > 0)) inventory <- inventory[-which(inventory$key == ""),]

  return(inventory)

}


#' Standardize and align mixed-frequency series into one matrix
#'
#' Standardizes each series using the moments from the inventory, aligns
#' all series on the highest-frequency time grid, and returns a single
#' multivariate `ts` matrix in which missing observations are encoded as
#' zero (as expected by the [ind_dfm()] sampler).
#'
#' @param flows Named list of `ts` objects treated as flow variables.
#' @param stocks Named list of `ts` objects treated as stock variables.
#' @param inventory Data frame from [create_inventory()].
#' @param target Character, name of the target series (currently unused
#'   here; kept for interface stability).
#' @param fill Value written into the unobserved cells of the aligned matrix.
#'   The default `0` is what the samplers expect and encodes "missing". Pass
#'   `NA` to keep the missingness mask instead, which is what
#'   [select_factors()] needs and no model fit does.
#'
#' @return A multivariate `ts` at the highest input frequency with one
#'   column per series; missing values are encoded as `fill` (`0` by
#'   default).
#'
#' @examples
#' data(data_ch_dataset_test)
#' inv <- create_inventory(flows = data_ch_dataset_test$flows,
#'                         stocks = data_ch_dataset_test$stocks)
#' Ymat <- prepare_data(flows = data_ch_dataset_test$flows,
#'                      stocks = data_ch_dataset_test$stocks,
#'                      inventory = inv,
#'                      target = "ch.seco.gdp.real.gdp.ssa")
#' dim(Ymat)
#'
#' @family data preparation functions
#' @importFrom dplyr left_join
#' @importFrom zoo na.trim
#' @importFrom stats ts time frequency
#' @export
prepare_data <- function(flows, stocks, inventory, target, fill = 0){

  data <- c(flows, stocks)

  # standardize data
  data_std <- lapply(inventory$key, function(ix){

    (data[[ix]] - inventory[which(inventory$key == ix),"mean"])/
      inventory[which(inventory$key == ix),"sd"]

  }); names(data_std) <- inventory$key

  # adjust time periods
  freq_max <- max(sapply(data, frequency))

  data_adj <- lapply(inventory$key, function(ix){

    tim <- time(data_std[[ix]]) + (freq_max/frequency(data_std[[ix]]) - 1)/freq_max
    out <- as.data.frame(cbind(round(tim,5), data_std[[ix]]))
    colnames(out) <- c("time",ix)

    return(out)

  }); names(data_adj) <- inventory$key

  # coerce to sparse matrix
  idx = data.frame("time" = round(seq(1900, 2100, 1/freq_max),5))

  dfs <- lapply(data_adj, function(fx){

    tab <- left_join(idx, fx, by = "time")
    tab[,-1]

  })

  dfs <- do.call(cbind,dfs)
  colnames(dfs) <- inventory$key
  dfts <- ts(dfs, start = 1900, frequency = max(sapply(data, function(x) frequency(x))))
  dfts <- na.trim(dfts, is.na = "all")

  dfts[which(is.na(dfts))] <- fill

  return(dfts)

}


#' Preallocated sparsity pattern for the Gmat builder
#'
#' The block-diagonal band of ones that [get_gmat()] fills in. Shared by both
#' model entry points: `ind_dfm()` is the `q = 1` case.
#'
#' @details
#' Built directly from index vectors rather than as
#'
#'     t(do.call(rbind, lapply(1:(t-1), function(tx)
#'       cbind(Matrix(0, n, q*(tx-1)), Matrix(1, n, q*(s+2)),
#'             Matrix(0, n, q*(t-tx-1))))))
#'
#' which allocates `t-1` intermediate blocks and rbinds them. At the WAI's
#' dimensions that peaked at 417 MB to produce a 35 MB result; this form peaks
#' at 229 MB. The cost is fixed -- it does not scale with `length_sample` -- so
#' it set the floor under every fit regardless of chain length.
#'
#' Block `tx` fills rows `q*(tx-1) + 1:(q*(s+2))` and columns
#' `(tx-1)*n + 1:n` of the transposed result, entirely with ones. Verified
#' `identical()` to the old construction across several `(n, q, s, t)`.
#'
#' Same technique as [get_zmat()]'s rewrite in #44, and the same caution
#' applies: this is the documented `sparseMatrix()` API, not the `new()`
#' internals.
#'
#' @noRd
get_gmat_prealloc <- function(n, q, s, t){

  rb <- q * (s + 2)          # rows per block
  nb <- t - 1                # number of blocks

  i <- rep(rep.int(seq_len(rb), n), nb) +
    rep(q * (seq_len(nb) - 1L), each = rb * n)
  j <- rep(rep(seq_len(n), each = rb), nb) +
    rep((seq_len(nb) - 1L) * n, each = rb * n)

  sparseMatrix(i = i, j = j, x = 1, dims = c(q * (t + s), nb * n))

}


#' Distributed lag matrices for the temporal aggregation rule
#'
#' @noRd
get_distributed_lags <- function(inventory){

  # frequencies
  k <- max(inventory$freq)/min(inventory$freq) # Redundant, can be imported from previous function
  s <- 2*(k - 1) #  Redundant, can be imported from previous function

  lmat <- matrix(0, nrow(inventory), s+1)
  freqs <- inventory$freq

  for(ix in 1:nrow(lmat)){

    if(inventory[ix,"type"] == "flow"){

      a <- max(freqs)/freqs[ix]
      b <- c(1:a,a:1)[-a]/a
      lmat[ix,1:length(b)] <- b

    } else {

      a <- max(freqs)/freqs[ix]
      b <- rep(1/a, a)
      lmat[ix,1:length(b)] <- b

    }
  }

  # distributed lag matrices
  out <- lapply(1:ncol(lmat), function(sx) Diagonal(x = lmat[,sx]))
  names(out) <- as.character(0:s)

  return(out)

}


#' Regressor matrix for the factor loading draw
#'
#' @details
#' Every `Llist` entry and `rho` are diagonal (see [get_distributed_lags()]),
#' so each `aux` term below is diagonal too, and therefore every `n x n`
#' block of the result is diagonal: the whole `((t-1)*n) x n` matrix holds
#' only `(t-1)*n` nonzeros, one per row. Rather than forming `s+2` Kronecker
#' products of that full size and summing them (which dominated sampler
#' runtime), the block diagonals are accumulated into a small dense
#' `(t-1) x n` matrix and the sparse result is assembled directly from it.
#'
#' The accumulation deliberately runs in the same `sx` order, with the same
#' per-element multiply-then-add sequence, as the original
#' `Reduce("+", lapply(...))` - floating-point addition is not associative,
#' so preserving that order is what keeps the result bit-identical.
#'
#' @noRd
get_zmat <- function(f, n, t, s, Llist, rho){

  fv <- as.numeric(f)
  rd <- diag(rho)
  tm1 <- t - 1

  # accumulate the block diagonals: cmat[i, j] is the (j, j) entry of block i
  cmat <- NULL
  for(sx in 0:(s+1)){

    if(sx == 0){
      a <- diag(Llist[[as.character(0)]])
    } else if(sx == s+1){
      a <- -rd * diag(Llist[[as.character(s)]])
    } else {
      # The coefficient on lag sx of the quasi-differenced measurement equation,
      # as in get_gmat(). The paper's code had the two indices swapped (#166).
      a <- diag(Llist[[as.character(sx)]]) - rd * diag(Llist[[as.character(sx-1)]])
    }

    term <- outer(fv[seq(from = 2+s-sx, to = t+s-sx)], a)
    cmat <- if(is.null(cmat)) term else cmat + term

  }

  # assemble the sparse matrix in one shot. Column j holds the (j, j) entry of
  # every block, i.e. rows (i-1)*n + j for i = 1..t-1, so the values in
  # column-major order are exactly as.vector(cmat). sparseMatrix() is used in
  # preference to new("dgCMatrix", ...) because ?sparseMatrix recommends it
  # over constructing slots directly; it returns an identical object here and
  # the extra cost is a fraction of a percent of sampler runtime.
  sparseMatrix(i = rep(seq.int(1L, by = n, length.out = tm1), times = n) +
                 rep(seq.int(0L, n - 1L), each = tm1),
               j = rep(seq_len(n), each = tm1),
               x = as.vector(cmat),
               dims = c(tm1 * n, n))

}


#' Observation matrix linking factors to the data
#'
#' @noRd
get_gmat <- function(Gmat_prealloc, Llist, rho, lambda, s, t, n){

  # rev(seq_len(s) - 1), not (s-1):0: the two agree for every s >= 1, but for a
  # single-frequency panel (s = 0) the colon form counts *up* to c(-1, 0) and
  # reads Llist[["-1"]], i.e. NULL, which sends Matrix's %*% dispatch into
  # unbounded recursion rather than erroring (#147). Here it is empty, and
  # do.call(cbind, list()) is NULL, which cbind() drops.
  aux <- cbind(-rho %*% Llist[[as.character(s)]] %*% lambda,
               do.call(cbind, lapply(rev(seq_len(s) - 1), function(sx){
                 (Llist[[as.character(sx+1)]] - rho %*% Llist[[as.character(sx)]]) %*% lambda})),
               Llist[[as.character(0)]] %*% lambda)


  Gmat_prealloc@x <- rep(as.vector(t(aux)),t-1)
  # The preallocated band gives every series all s + 2 lag blocks, but a weekly
  # series fills only two of them (and a monthly one about eight of the 24 at
  # the WAI's s), so most stored entries are zeros. drop0() removes them before
  # every product that uses Gmat has to walk past them: on the WAI panel at
  # q = 4 that was most of a fcast_dfm() draw (#200). A stored zero adds
  # nothing to any sum, so the results do not change.
  t(drop0(Gmat_prealloc))


}


#' Rows of the prepared panel that hold a series' period-end observations
#'
#' [prepare_data()] shifts every observation to the last high-frequency slot of
#' its own period, so a series of frequency `freq` is observed only on the rows
#' where `tt + 1/freq_max` falls on its period grid.
#'
#' @details
#' The test is done in integer periods with a tolerance rather than as
#' `round(tt + 1/freq_max, 3) %% (1/freq) == 0`. That form demands an exact
#' zero out of a floating-point modulo, which only materialises when `1/freq`
#' is exactly representable: a quarterly target (`1/4`) works, a monthly one
#' (`1/12`) does not, and the comparison then silently selects no rows at all
#' (#147). Multiplying by `freq` instead puts the quantity on an integer scale
#' where a tolerance is meaningful.
#'
#' @noRd
target_period_rows <- function(tt, freq_max, freq){

  x <- (as.numeric(tt) + 1/freq_max) * freq
  which(abs(x - round(x)) < 1e-6)

}


#' Extract the target series nowcast from the augmented dataset
#'
#' @noRd
#' @importFrom stats ts time frequency
get_nowcast <- function(Xmat_full, inventory, target, flows){

  # get the entry where GDP is usually recorded
  freq_max <- max(inventory$freq)
  freq <- frequency(flows[[target]])
  tt <- as.numeric(time(Xmat_full))
  idx <- target_period_rows(tt = tt, freq_max = freq_max, freq = freq)
  target_fit <- Xmat_full[idx, which(inventory$key==target)]

  # rescale
  target_rescaled <- (target_fit * inventory[which(inventory$key == target),"sd"]) +
    inventory[which(inventory$key == target),"mean"]

  # The values run over the panel's target periods, which start with the
  # panel's earliest series, not with the target. Dated from the first row read,
  # by mfbdfm_contributions()'s rule: the period-end slot prepare_data() shifts
  # an observation to, less that shift (#186).
  shift <- (freq_max/freq - 1)/freq_max
  out <- ts(target_rescaled,
            start = round((tt[idx[1]] - shift)*freq)/freq,
            frequency = freq)

  return(out)

}
