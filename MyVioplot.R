vioplot <- function(x, range = 1.5, h = NULL, ylim = NULL, names = NULL,
                    horizontal = FALSE, col = "cornflowerblue", border = "black", lty = 1,
                    lwd = 1, rectCol = "black", colMed = "white", pchMed = 19,
                    at, add = FALSE, wex = 1, drawRect = TRUE, cex.axis = 1, log = "") {
  datas <- x
  n <- length(datas)
  if (missing(at)) {
    at <- 1:n
  }
  use_log <- is.character(log) && length(log) == 1 && nzchar(log) && (
    (isTRUE(horizontal) && grepl("x", log, fixed = TRUE)) ||
      (!isTRUE(horizontal) && grepl("y", log, fixed = TRUE))
  )
  upper <- rep(NA_real_, n)
  lower <- rep(NA_real_, n)
  q1 <- rep(NA_real_, n)
  q3 <- rep(NA_real_, n)
  med <- rep(NA_real_, n)
  base <- vector(mode = "list", length = n)
  height <- vector(mode = "list", length = n)
  baserange <- c(Inf, -Inf)
  args <- list(display = "none")
  if (!(is.null(h))) {
    args <- c(args, h = h)
  }
  for (i in seq_len(n)) {
    datas[[i]] <- datas[[i]][!is.na(datas[[i]])]
    if (use_log) {
      datas[[i]] <- datas[[i]][datas[[i]] > 0]
    }
    data <- datas[[i]]
    if (length(data) < 2) next
    data.min <- min(data)
    data.max <- max(data)
    q1[i] <- quantile(data, 0.25)
    q3[i] <- quantile(data, 0.75)
    med[i] <- median(data)
    iqd <- q3[i] - q1[i]
    upper[i] <- min(q3[i] + range * iqd, data.max)
    lower[i] <- max(q1[i] - range * iqd, data.min)
    est.xlim <- c(min(lower[i], data.min), max(upper[i], data.max))

    if (use_log) {
      ldata <- log10(data)
      if (diff(range(ldata)) <= 0) {
        base[[i]] <- 10^seq(ldata[1] - 0.05, ldata[1] + 0.05, length.out = 20)
        height[[i]] <- rep(0.2 * wex, 20)
      } else {
        smout <- do.call("sm.density", c(list(ldata, xlim = range(ldata)), args))
        hscale <- 0.4 / max(smout$estimate) * wex
        base[[i]] <- 10^smout$eval.points
        height[[i]] <- smout$estimate * hscale
      }
    } else if (diff(range(data)) <= 0) {
      pad <- max(abs(data[1]) * 0.02, 0.1)
      base[[i]] <- seq(data[1] - pad, data[1] + pad, length.out = 20)
      height[[i]] <- rep(0.2 * wex, 20)
    } else {
      smout <- do.call("sm.density", c(list(data, xlim = est.xlim), args))
      hscale <- 0.4 / max(smout$estimate) * wex
      base[[i]] <- smout$eval.points
      height[[i]] <- smout$estimate * hscale
    }
    t <- range(base[[i]])
    baserange[1] <- min(baserange[1], t[1])
    baserange[2] <- max(baserange[2], t[2])
  }
  if (!add) {
    xlim <- if (n == 1) {
      at + c(-0.5, 0.5)
    } else {
      range(at) + min(diff(at)) / 2 * c(-1, 1)
    }
    if (is.null(ylim)) {
      ylim <- if (all(is.finite(baserange))) baserange else c(1, 10)
    }
  }
  if (is.null(names)) {
    label <- 1:n
  } else {
    label <- names
  }
  boxwidth <- 0.05 * wex
  if (!add) {
    plot.new()
  }
  if (!horizontal) {
    if (!add) {
      plot.window(xlim = xlim, ylim = ylim, log = log)
      axis(2, cex.axis = cex.axis)
      axis(1, at = at, labels = label, cex.axis = cex.axis)
    }
    for (i in seq_len(n)) {
      if (is.na(med[i])) next
      polygon(c(at[i] - height[[i]], rev(at[i] + height[[i]])),
        c(base[[i]], rev(base[[i]])),
        col = ifelse(length(col) > 1, col[1 + (i - 1) %% length(col)], col),
        border = border, lty = lty, lwd = lwd
      )
      if (drawRect) {
        lines(at[c(i, i)], c(lower[i], upper[i]),
          lwd = lwd,
          lty = lty
        )
        rect(at[i] - boxwidth / 2, q1[i], at[i] + boxwidth / 2,
          q3[i],
          col = rectCol
        )
        points(at[i], med[i], pch = pchMed, col = colMed)
      }
    }
  } else {
    if (!add) {
      plot.window(xlim = ylim, ylim = xlim, log = log)
      axis(1, cex.axis = cex.axis)
      axis(2, at = at, labels = label, cex.axis = cex.axis)
    }
    for (i in seq_len(n)) {
      if (is.na(med[i])) next
      polygon(c(base[[i]], rev(base[[i]])), c(
        at[i] - height[[i]],
        rev(at[i] + height[[i]])
      ),
      col = ifelse(length(col) > 1, col[1 + (i - 1) %% length(col)], col),
      border = border, lty = lty, lwd = lwd
      )
      if (drawRect) {
        lines(c(lower[i], upper[i]), at[c(i, i)],
          lwd = lwd,
          lty = lty
        )
        rect(q1[i], at[i] - boxwidth / 2, q3[i], at[i] +
          boxwidth / 2, col = rectCol)
        points(med[i], at[i], pch = pchMed, col = colMed)
      }
    }
  }
  invisible(list(
    upper = upper, lower = lower, median = med,
    q1 = q1, q3 = q3
  ))
}
