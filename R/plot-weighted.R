#' Plot every series multiplied by its factor loading
#'
#' Small multiples of `lambda_i * x_it`: each standardised series times its
#' loading on a factor, one panel per series, ordered by the size of the
#' loading. Because every series is standardised before fitting, the panels
#' share one scale, so the figure shows which series move with the factor and
#' how strongly: a series with a large loading and large swings is one the
#' factor follows closely, a series with a loading near zero draws a flat line.
#' The factor itself is drawn in grey behind each panel for reference.
#'
#' Only observed values are drawn (a monthly series is a point per month, at
#' the week its month ends), and the panels share one y range, cut at the
#' `clip` quantiles of all plotted values so that a few extreme weeks (the
#' COVID-19 swings) do not flatten every other period.
#'
#' The figure is meant for inspecting a fit, not for publication on the WAI
#' website.
#'
#' @param fit A fit from [ind_dfm()] or [fcast_dfm()].
#' @param factor Which factor's loadings to use. Only `1` for [ind_dfm()].
#' @param labels Optional named character vector of display names, named by
#'   series key; series without one keep their key.
#' @param from,to Optional start and end of the plotted period, in decimal
#'   years.
#' @param clip Two quantiles, of all plotted values, that set the shared y
#'   range; `NULL` shows the full range.
#' @param ncol Number of panel columns.
#' @param show_factor Draw the (standardised) factor in grey behind each panel.
#' @param file Optional path of a PDF to save the figure to. Its height grows
#'   with the number of panels.
#' @param width Width of the PDF in inches; the height follows from the number
#'   of panel rows.
#'
#' @return The ggplot object, invisibly when `file` is given.
#'
#' @examples
#' \donttest{
#' data(mfbdfm_example_data)
#' fit <- ind_dfm(mfbdfm_example_data, length_sample = 20, burn_in = 5)
#' p <- mfbdfm_plot_weighted(fit)
#' mfbdfm_plot_weighted(fit, file = tempfile(fileext = ".pdf"))
#' }
#' @importFrom ggplot2 ggplot aes geom_line geom_point geom_hline facet_wrap
#'   labs coord_cartesian theme_minimal theme element_text ggsave
#' @importFrom rlang .data
#' @importFrom stats quantile time
#' @export
mfbdfm_plot_weighted <- function(fit, factor = 1, labels = NULL, from = NULL,
                                 to = NULL, clip = c(0.005, 0.995), ncol = 4,
                                 show_factor = TRUE, file = NULL, width = 11){

  if(!inherits(fit, c("ind_dfm", "fcast_dfm")))
    stop("`fit` must be a fit from ind_dfm() or fcast_dfm().", call. = FALSE)
  lambda <- as.matrix(fit$pars$lambda)
  if(!(is.numeric(factor) && length(factor) == 1L && factor %in% seq_len(ncol(lambda))))
    stop("`factor` must be one of 1 to ", ncol(lambda), ".", call. = FALSE)
  if(!is.null(clip) && !(is.numeric(clip) && length(clip) == 2L &&
                         all(clip >= 0 & clip <= 1) && clip[1] < clip[2]))
    stop("`clip` must be NULL or two increasing quantiles in [0, 1].", call. = FALSE)
  if(!is.null(file) && !(is.character(file) && length(file) == 1L))
    stop("`file` must be NULL or a single path.", call. = FALSE)

  Y <- as.matrix(fit$data)
  Y[Y == 0] <- NA_real_                     # 0 encodes "not observed"
  tt <- as.numeric(time(fit$data))
  keys <- fit$inventory$key
  lam <- lambda[, factor]

  keep_t <- rep(TRUE, length(tt))
  if(!is.null(from)) keep_t <- keep_t & tt >= from
  if(!is.null(to)) keep_t <- keep_t & tt <= to

  name <- keys
  if(!is.null(labels)){
    hit <- keys %in% names(labels)
    name[hit] <- unname(labels[keys[hit]])
  }
  panel <- sprintf("%s (loading %.2f)", name, lam)
  ord <- order(-abs(lam))

  rows <- lapply(seq_along(keys), function(i){
    ok <- keep_t & !is.na(Y[, i])
    if(!any(ok)) return(NULL)
    data.frame(time = tt[ok], value = lam[i] * Y[ok, i], panel = panel[i],
               stringsAsFactors = FALSE)
  })
  d <- do.call(rbind, rows)
  if(is.null(d)) stop("no observed values in the chosen period.", call. = FALSE)
  d$panel <- factor(d$panel, levels = panel[ord])

  pal <- mfbdfm_pal()
  p <- ggplot(d, aes(x = .data$time, y = .data$value))

  if(isTRUE(show_factor)){
    f <- fit_factor_state(fit)
    s <- if(is.null(f)) 0L else nrow(f) - nrow(Y)
    if(!is.null(f) && s >= 0L){
      fv <- f[seq_len(nrow(Y)) + s, factor]
      fd <- data.frame(time = tt[keep_t], value = fv[keep_t])
      fd <- fd[rep(seq_len(nrow(fd)), length(keys)), ]
      fd$panel <- factor(rep(panel, each = sum(keep_t)), levels = panel[ord])
      p <- p + geom_line(data = fd, colour = "grey75", linewidth = 0.3)
    }
  }

  p <- p +
    geom_hline(yintercept = 0, colour = pal[["reference"]], linewidth = 0.3) +
    geom_line(colour = pal[["estimate"]], linewidth = 0.4) +
    facet_wrap(ggplot2::vars(.data$panel), ncol = ncol) +
    labs(x = NULL, y = "loading x standardised series",
         title = sprintf("Series weighted by their loading on factor %d", factor),
         subtitle = if(isTRUE(show_factor)) "grey: the factor (standardised)") +
    theme_minimal(base_size = 8) +
    theme(strip.text = element_text(size = 6.5, hjust = 0))

  if(!is.null(clip)){
    lim <- quantile(d$value, clip, na.rm = TRUE, names = FALSE)
    p <- p + coord_cartesian(ylim = lim)
  }

  if(!is.null(file)){
    nrow_panels <- ceiling(length(keys) / ncol)
    ggsave(file, p, width = width, height = 1.2 + 1.5 * nrow_panels,
           device = grDevices::pdf, limitsize = FALSE)
    return(invisible(p))
  }
  p

}
