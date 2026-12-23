# Statistical helpers, colorblind-safe palettes, journal dimension presets,
# pairwise significance testing, figure legends, reproducible R export, and JSON presets.

BOXPLOTR_PALETTES <- list(
  okabe_ito = c("#E69F00", "#56B4E9", "#009E73", "#F0E442", "#0072B2", "#D55E00", "#CC79A7", "#999999"),
  viridis = c("#440154", "#3B528B", "#21918C", "#5EC962", "#FDE725", "#2C728E", "#472D7B", "#8FD744"),
  paul_tol_bright = c("#4477AA", "#EE6677", "#228833", "#CCBB44", "#66CCEE", "#AA3377", "#BBBBBB"),
  paul_tol_muted = c("#332288", "#88CCEE", "#44AA99", "#117733", "#999933", "#DDCC77", "#CC6677", "#882255", "#AA4499"),
  grayscale = c("#E2E8F0", "#94A3B8", "#64748B", "#475569", "#334155", "#0F172A")
)

BOXPLOTR_SIZE_PRESETS <- list(
  custom = list(label = "Custom (manual px)", width = 750, height = 550, width_in = 750 / 72, height_in = 550 / 72),
  nature_single = list(label = "Nature single column (89 x 75 mm)", width = 460, height = 390, width_in = 89 / 25.4, height_in = 75 / 25.4),
  nature_double = list(label = "Nature double column (183 x 115 mm)", width = 880, height = 555, width_in = 183 / 25.4, height_in = 115 / 25.4),
  science_single = list(label = "Science single column (90 x 75 mm)", width = 465, height = 390, width_in = 90 / 25.4, height_in = 75 / 25.4),
  science_double = list(label = "Science double column (180 x 115 mm)", width = 865, height = 555, width_in = 180 / 25.4, height_in = 115 / 25.4),
  slide_16_9 = list(label = "Presentation 16:9 (960 x 540 px)", width = 960, height = 540, width_in = 10, height_in = 5.625),
  square = list(label = "Square figure (650 x 650 px)", width = 650, height = 650, width_in = 6.5, height_in = 6.5)
)

boxplotr_palette_colors <- function(palette_name, n = 5) {
  n <- max(1L, as.integer(n))
  if (is.null(palette_name) || !nzchar(palette_name) || identical(palette_name, "custom")) {
    return(NULL)
  }
  if (palette_name %in% names(BOXPLOTR_PALETTES)) {
    base_cols <- BOXPLOTR_PALETTES[[palette_name]]
    return(rep(base_cols, length.out = n))
  }
  brewer_map <- c(
    brewer_set2 = "Set2",
    brewer_dark2 = "Dark2",
    brewer_paired = "Paired"
  )
  if (palette_name %in% names(brewer_map)) {
    pal_name <- unname(brewer_map[[palette_name]])
    max_n <- RColorBrewer::brewer.pal.info[pal_name, "maxcolors"]
    base_cols <- RColorBrewer::brewer.pal(max(3L, min(n, max_n)), pal_name)
    return(rep(base_cols, length.out = n))
  }
  NULL
}

boxplotr_parse_colours <- function(col_strings, n = NULL, default = "grey") {
  if (is.null(col_strings) || length(col_strings) == 0) {
    cols <- c(default)
  } else {
    joined <- paste(as.character(col_strings), collapse = ",")
    if (!nzchar(trimws(joined))) {
      cols <- c(default)
    } else {
      cols <- gsub("\\s", "", strsplit(joined, ",", fixed = TRUE)[[1]])
      cols <- cols[nzchar(cols)]
      cols <- gsub("^0x", "#", cols, ignore.case = TRUE)
      if (length(cols) == 0) cols <- c(default)
    }
  }
  if (!is.null(n) && n > 0) {
    cols <- rep(cols, length.out = as.integer(n))
  }
  cols
}

boxplotr_parse_ref_lines <- function(ref_str) {
  empty <- data.frame(value = numeric(0), label = character(0), stringsAsFactors = FALSE)
  if (is.null(ref_str) || length(ref_str) == 0 || !nzchar(trimws(ref_str))) {
    return(empty)
  }
  tokens <- unlist(strsplit(gsub("\r\n?", "\n", as.character(ref_str)), "[,\n]+"))
  tokens <- trimws(tokens)
  tokens <- tokens[nzchar(tokens)]
  if (length(tokens) == 0) return(empty)

  vals <- numeric(0)
  labs <- character(0)
  for (tok in tokens) {
    parts <- strsplit(tok, ":", fixed = TRUE)[[1]]
    v <- suppressWarnings(as.numeric(trimws(parts[1])))
    if (!is.na(v) && is.finite(v)) {
      lbl <- if (length(parts) >= 2) trimws(paste(parts[-1], collapse = ":")) else ""
      vals <- c(vals, v)
      labs <- c(labs, lbl)
    }
  }
  data.frame(value = vals, label = labs, stringsAsFactors = FALSE)
}

boxplotr_summary_stats <- function(data, bp_stats, add_means = FALSE,
                                   ci_level = 95, expanded = FALSE) {
  n_cols <- ncol(data)
  base_mat <- rbind(
    matrix(bp_stats$stats[c(5, 4, 3, 2, 1), ], nrow = 5, ncol = n_cols),
    as.numeric(bp_stats$n)
  )
  rnames <- c(
    "Upper whisker", "3rd quartile", "Median", "1st quartile",
    "Lower whisker", "Nr. of data points"
  )

  if (isTRUE(add_means)) {
    means <- colMeans(data, na.rm = TRUE)
    base_mat <- rbind(base_mat, means)
    rnames <- c(rnames, "Mean")
  }

  if (isTRUE(expanded)) {
    mins <- vapply(data, function(x) min(x, na.rm = TRUE), numeric(1))
    maxs <- vapply(data, function(x) max(x, na.rm = TRUE), numeric(1))
    iqrs <- as.numeric(bp_stats$stats[4, ] - bp_stats$stats[2, ])
    sds <- vapply(data, function(x) sd(x, na.rm = TRUE), numeric(1))
    ns <- as.numeric(bp_stats$n)
    sems <- ifelse(ns > 1, sds / sqrt(ns), NA_real_)
    outlier_counts <- vapply(seq_len(n_cols), function(i) {
      sum(bp_stats$group == i)
    }, numeric(1))

    base_mat <- rbind(base_mat, mins, maxs, iqrs, sds, sems, outlier_counts)
    rnames <- c(rnames, "Min", "Max", "IQR", "SD", "SEM", "Outliers (n)")

    if (isTRUE(add_means)) {
      means <- colMeans(data, na.rm = TRUE)
      ci_lower <- rep(NA_real_, n_cols)
      ci_upper <- rep(NA_real_, n_cols)
      for (i in seq_len(n_cols)) {
        if (!is.na(ns[i]) && ns[i] > 1 && !is.na(sems[i])) {
          t_val <- qt((1 + as.numeric(ci_level) / 100) / 2, df = ns[i] - 1)
          ci_lower[i] <- means[i] - t_val * sems[i]
          ci_upper[i] <- means[i] + t_val * sems[i]
        }
      }
      base_mat <- rbind(base_mat, ci_lower, ci_upper)
      rnames <- c(
        rnames,
        paste0("Mean CI lower (", ci_level, "%)"),
        paste0("Mean CI upper (", ci_level, "%)")
      )
    }
  }

  rownames(base_mat) <- rnames
  colnames(base_mat) <- colnames(data)
  base_mat
}

boxplotr_summary_list <- function(data, bp_stats, ci_level = 95) {
  n_cols <- ncol(data)
  groups <- vector("list", n_cols)
  names(groups) <- colnames(data)
  for (i in seq_len(n_cols)) {
    x <- na.omit(data[[i]])
    n <- length(x)
    m <- if (n > 0) mean(x) else NA_real_
    s <- if (n > 1) sd(x) else NA_real_
    sem <- if (n > 1) s / sqrt(n) else NA_real_
    ci_low <- NA_real_
    ci_high <- NA_real_
    if (n > 1 && !is.na(sem)) {
      t_val <- qt((1 + as.numeric(ci_level) / 100) / 2, df = n - 1)
      ci_low <- m - t_val * sem
      ci_high <- m + t_val * sem
    }
    groups[[i]] <- list(
      n = as.integer(bp_stats$n[i]),
      min = if (n > 0) min(x) else NA_real_,
      lower_whisker = unname(bp_stats$stats[1, i]),
      q1 = unname(bp_stats$stats[2, i]),
      median = unname(bp_stats$stats[3, i]),
      q3 = unname(bp_stats$stats[4, i]),
      upper_whisker = unname(bp_stats$stats[5, i]),
      max = if (n > 0) max(x) else NA_real_,
      iqr = unname(bp_stats$stats[4, i] - bp_stats$stats[2, i]),
      mean = m,
      sd = s,
      sem = sem,
      mean_ci_lower = ci_low,
      mean_ci_upper = ci_high,
      outliers_count = as.integer(sum(bp_stats$group == i))
    )
  }
  groups
}

boxplotr_p_stars <- function(p) {
  vapply(p, function(val) {
    if (is.na(val)) return("NA")
    if (val < 1e-4) return("****")
    if (val < 1e-3) return("***")
    if (val < 1e-2) return("**")
    if (val < 0.05) return("*")
    "ns"
  }, character(1))
}

boxplotr_format_p <- function(p) {
  vapply(p, function(val) {
    if (is.na(val)) return("NA")
    if (val < 1e-4) return("p < 0.0001")
    sprintf("p = %.4g", val)
  }, character(1))
}

boxplotr_pairwise_tests <- function(data, method = "wilcox",
                                    p_adjust = "BH", paired = FALSE) {
  empty_df <- data.frame(
    Group1 = character(0), Group2 = character(0),
    Index1 = integer(0), Index2 = integer(0),
    Test = character(0), Statistic = numeric(0),
    p_raw = numeric(0), p_adj = numeric(0),
    Significance = character(0), Label = character(0),
    stringsAsFactors = FALSE
  )
  if (is.null(data) || !is.data.frame(data) || ncol(data) < 2) {
    return(list(omnibus = NULL, pairwise = empty_df, method = method, p_adjust = p_adjust, paired = paired))
  }

  valid_methods <- c("wilcox", "t_test")
  if (!(method %in% valid_methods)) method <- "wilcox"
  valid_adj <- c("BH", "holm", "bonferroni", "none")
  if (!(p_adjust %in% valid_adj)) p_adjust <- "BH"

  k <- ncol(data)
  col_names <- colnames(data)

  # Omnibus test for >= 3 groups (uses repeated-measures tests when paired = TRUE)
  omnibus <- NULL
  if (k >= 3) {
    if (isTRUE(paired)) {
      complete_idx <- stats::complete.cases(data)
      if (sum(complete_idx) >= 2) {
        complete_mat <- as.matrix(data[complete_idx, , drop = FALSE])
        omnibus <- tryCatch({
          if (method == "wilcox") {
            res <- stats::friedman.test(complete_mat)
            list(method = "Friedman (paired)", statistic = unname(as.numeric(res$statistic)), p_value = unname(as.numeric(res$p.value)))
          } else {
            n_blk <- nrow(complete_mat)
            df_rm <- data.frame(
              Value = as.numeric(complete_mat),
              Group = factor(rep(col_names, each = n_blk), levels = col_names),
              Subject = factor(rep(seq_len(n_blk), times = k))
            )
            fit <- summary(stats::aov(Value ~ Group + Error(Subject), data = df_rm))
            within_tbl <- fit[["Error: Within"]][[1]]
            list(
              method = "Repeated-measures ANOVA",
              statistic = unname(as.numeric(within_tbl["Group", "F value"])),
              p_value = unname(as.numeric(within_tbl["Group", "Pr(>F)"]))
            )
          }
        }, error = function(e) NULL)
      }
    } else {
      df_long <- data.frame(
        Value = unlist(data, use.names = FALSE),
        Group = factor(rep(col_names, each = nrow(data)), levels = col_names)
      )
      df_long <- na.omit(df_long)
      if (nrow(df_long) >= 3 && length(unique(df_long$Group)) >= 2) {
        omnibus <- tryCatch({
          if (method == "wilcox") {
            res <- stats::kruskal.test(Value ~ Group, data = df_long)
            list(method = "Kruskal-Wallis", statistic = unname(as.numeric(res$statistic)), p_value = unname(as.numeric(res$p.value)))
          } else {
            res <- stats::oneway.test(Value ~ Group, data = df_long, var.equal = FALSE)
            list(method = "Welch ANOVA", statistic = unname(as.numeric(res$statistic)), p_value = unname(as.numeric(res$p.value)))
          }
        }, error = function(e) NULL)
      }
    }
  }

  pairs <- utils::combn(seq_len(k), 2, simplify = FALSE)
  rows <- lapply(pairs, function(pair) {
    i <- pair[1]
    j <- pair[2]
    if (isTRUE(paired)) {
      ok <- !is.na(data[[i]]) & !is.na(data[[j]])
      x <- data[[i]][ok]
      y <- data[[j]][ok]
    } else {
      x <- na.omit(data[[i]])
      y <- na.omit(data[[j]])
    }
    test_label <- if (method == "wilcox") {
      if (isTRUE(paired)) "Wilcoxon signed-rank" else "Mann-Whitney U"
    } else {
      if (isTRUE(paired)) "Paired t-test" else "Welch t-test"
    }

    if (length(x) < 2 || length(y) < 2) {
      return(data.frame(
        Group1 = col_names[i], Group2 = col_names[j],
        Index1 = i, Index2 = j,
        Test = test_label, Statistic = NA_real_, p_raw = NA_real_,
        stringsAsFactors = FALSE
      ))
    }

    res <- tryCatch({
      if (method == "wilcox") {
        suppressWarnings(stats::wilcox.test(x, y, paired = isTRUE(paired), exact = FALSE))
      } else {
        stats::t.test(x, y, paired = isTRUE(paired), var.equal = FALSE)
      }
    }, error = function(e) list(statistic = NA_real_, p.value = NA_real_))

    data.frame(
      Group1 = col_names[i], Group2 = col_names[j],
      Index1 = i, Index2 = j,
      Test = test_label,
      Statistic = unname(as.numeric(res$statistic)),
      p_raw = unname(as.numeric(res$p.value)),
      stringsAsFactors = FALSE
    )
  })

  pw <- do.call(rbind, rows)
  pw$p_adj <- stats::p.adjust(pw$p_raw, method = p_adjust)
  pw$Significance <- boxplotr_p_stars(pw$p_adj)
  pw$Label <- boxplotr_format_p(pw$p_adj)

  list(
    omnibus = omnibus,
    pairwise = pw,
    method = method,
    p_adjust = p_adjust,
    paired = isTRUE(paired)
  )
}

boxplotr_figure_legend <- function(stats, plot_type = "0", other_plot_type = "0",
                                   whisker_type = 0, add_means = FALSE,
                                   add_mean_ci = FALSE, mean_ci_val = 95,
                                   my_varwidth = FALSE, my_notch = FALSE,
                                   show_data_points = FALSE, datapoint_type = 0,
                                   bean_plot_center_type = 0,
                                   violin_add_box = FALSE,
                                   log_scale = FALSE,
                                   paired_lines = FALSE,
                                   ref_lines = NULL,
                                   pw_tests = NULL,
                                   show_sig = FALSE) {
  if (plot_type == "0") {
    fl <- paste0(
      "Center lines show the medians; box limits indicate the 25th and 75th ",
      "percentiles as determined by R software"
    )
    if (whisker_type == 0) {
      fl <- paste0(
        fl,
        "; whiskers extend 1.5 times the interquartile range from the 25th and ",
        "75th percentiles, outliers are represented by dots"
      )
    } else if (whisker_type == 1) {
      fl <- paste0(fl, "; whiskers extend to minimum and maximum values")
    } else {
      fl <- paste0(
        fl,
        "; whiskers extend to 5th and 95th percentiles, outliers are represented by dots"
      )
    }
    if (isTRUE(my_notch)) {
      fl <- paste0(
        fl,
        "; notches indicate approximate 95% confidence intervals around the medians (+/-1.58 x IQR / sqrt(n))"
      )
    }
    if (isTRUE(add_means)) {
      fl <- paste0(fl, "; red diamonds represent sample means")
      if (isTRUE(add_mean_ci)) {
        fl <- paste0(
          fl, "; error bars indicate ", mean_ci_val,
          "% confidence intervals of the means"
        )
      }
    }
    if (isTRUE(my_varwidth)) {
      fl <- paste0(
        fl, "; width of the boxes is proportional to the square root of the sample size"
      )
    }
  } else {
    if (other_plot_type == "0") {
      fl <- paste0(
        "Polygons represent kernel density estimates of data distributions",
        if (isTRUE(violin_add_box)) {
          " with nested box plots showing medians and 25th-75th percentiles"
        } else {
          "; inner markers indicate medians, 25th-75th percentiles, and 1.5 x IQR whiskers"
        }
      )
    } else if (other_plot_type == "1") {
      center_label <- if (bean_plot_center_type == 0) "median" else "mean"
      fl <- paste0(
        "Black lines show the ", center_label,
        "s; individual strokes represent data observations; ",
        "polygons represent kernel density estimates"
      )
    } else {
      fl <- paste0(
        "Raincloud plots combine half-violin kernel density estimates, ",
        "nested box plots (medians and 25th-75th percentiles), and jittered raw observations"
      )
    }
  }

  if (isTRUE(show_data_points) && !(plot_type == "1" && other_plot_type == "2")) {
    pt_label <- switch(as.character(datapoint_type),
      "1" = "beeswarm points",
      "2" = "jittered points",
      "points"
    )
    fl <- paste0(fl, "; individual observations are overlaid as ", pt_label)
  }

  if (isTRUE(paired_lines)) {
    fl <- paste0(fl, "; grey lines connect paired observations across groups")
  }

  if (!is.null(ref_lines) && nrow(ref_lines) > 0) {
    vals_txt <- paste(ref_lines$value, collapse = ", ")
    fl <- paste0(fl, "; dashed reference line(s) are shown at ", vals_txt)
  }

  if (isTRUE(log_scale)) {
    fl <- paste0(fl, "; the numeric axis is displayed on a log10 scale")
  }

  if (isTRUE(show_sig) && !is.null(pw_tests) && nrow(pw_tests$pairwise) > 0) {
    test_name <- unique(pw_tests$pairwise$Test)[1]
    adj_name <- switch(pw_tests$p_adjust,
      "BH" = "Benjamini-Hochberg FDR",
      "holm" = "Holm",
      "bonferroni" = "Bonferroni",
      "unadjusted"
    )
    omni_txt <- ""
    if (!is.null(pw_tests$omnibus) && !is.na(pw_tests$omnibus$p_value)) {
      omni_txt <- paste0(
        " (omnibus ", pw_tests$omnibus$method, " ",
        boxplotr_format_p(pw_tests$omnibus$p_value), ")"
      )
    }
    fl <- paste0(
      fl, "; pairwise comparisons were performed using ", test_name,
      " tests with ", adj_name, " p-value adjustment", omni_txt,
      " (* p < 0.05, ** p < 0.01, *** p < 0.001, **** p < 0.0001)"
    )
  }

  n_vals <- stats$n
  n_str <- if (length(unique(n_vals)) == 1) {
    paste0(n_vals[1], " per group")
  } else {
    paste(n_vals, collapse = ", ")
  }
  paste0(fl, ". n = ", n_str, " sample points.")
}

boxplotr_export_preset <- function(cfg) {
  jsonlite::toJSON(cfg, auto_unbox = TRUE, pretty = TRUE)
}

boxplotr_parse_preset <- function(json_str) {
  if (is.null(json_str) || !nzchar(trimws(json_str))) {
    boxplotr_input_error("Preset file is empty.")
  }
  parsed <- tryCatch(
    jsonlite::fromJSON(json_str, simplifyVector = TRUE),
    error = function(e) boxplotr_input_error("Invalid JSON preset file.")
  )
  if (!is.list(parsed)) {
    boxplotr_input_error("Preset JSON must be a key-value object.")
  }
  allowed <- c(
    "plotType", "otherPlotType", "plotEngine", "styleGuide", "colorPalette",
    "myColours", "myOtherPlotColours", "violinBorder", "beanBorder",
    "beanPlotMedianMean", "violinAddBox", "plotDataPoints", "nrOfDataPoints",
    "showDataPoints", "datapointType", "pointTransparency", "pointSize",
    "pointColors", "showNrOfPoints", "whiskerDefinition", "whiskerType",
    "addMeans", "addMeanCI", "meanCI", "myVarwidth", "myNotch",
    "pairedLines", "refLines", "showSig", "sigTest", "sigAdjust",
    "sigLabelType", "sigOnlySignificant", "sigPaired",
    "labelsTitle", "xaxisLabelAngle", "myXlab", "myYlab", "myTitle",
    "mySubtitle", "sizePreset", "myHeight", "myWidth", "exportDpi",
    "fontSizes", "cexTitle", "cexAxislabel", "cexAxis", "myOrientation",
    "ylimit", "xlimit", "logScale", "addGrid", "groupOrder",
    "transparentBackground", "unfilledShapes", "expandedStats"
  )
  parsed[intersect(names(parsed), allowed)]
}

boxplotr_generate_r_script <- function(data, cfg) {
  # Build a clean, standalone, runnable R/ggplot2 script reproducing the figure
  col_defs <- vapply(seq_len(ncol(data)), function(i) {
    vals <- paste(ifelse(is.na(data[[i]]), "NA", format(data[[i]], digits = 12, trim = TRUE)), collapse = ", ")
    paste0("  ", deparse(colnames(data)[i]), " = c(", vals, ")")
  }, character(1))

  plot_type <- if (identical(cfg$plot_type, "0")) "boxplot" else {
    switch(as.character(cfg$other_plot_type), "0" = "violin", "1" = "beanplot", "raincloud")
  }
  cols_vec <- paste(vapply(cfg$plot_colours, deparse, character(1)), collapse = ", ")
  pt_cols_vec <- paste(vapply(cfg$point_colors, deparse, character(1)), collapse = ", ")
  whisker_coef <- switch(as.character(cfg$whisker_type), "0" = -1.5, "1" = 0, 5)

  lines <- c(
    "# Reproducible R script generated by BoxPlotR v2.2",
    "# Required packages: ggplot2",
    "library(ggplot2)",
    "",
    "# 1. Data (wide format: one sample per column)",
    "plot_data <- data.frame(",
    paste(col_defs, collapse = ",\n"),
    "  , check.names = FALSE",
    ")",
    "",
    "df_long <- data.frame(",
    "  Value = unlist(plot_data, use.names = FALSE),",
    "  Group = factor(rep(colnames(plot_data), each = nrow(plot_data)), levels = colnames(plot_data)),",
    "  RowID = rep(seq_len(nrow(plot_data)), times = ncol(plot_data))",
    ")",
    "df_long <- df_long[!is.na(df_long$Value), ]",
    "",
    "# 2. BoxPlotR custom whisker calculation (Tukey / Spear / Altman)",
    "compute_bp_stats <- function(x, coef) {",
    "  x <- x[!is.na(x)]",
    "  n <- length(x)",
    "  st <- stats::fivenum(x)",
    "  iqr <- diff(st[c(2, 4)])",
    "  if (coef < 0) {",
    "    out <- x < (st[2] + coef * iqr) | x > (st[4] - coef * iqr)",
    "    if (any(out)) st[c(1, 5)] <- range(x[!out])",
    "  } else if (coef > 0) {",
    "    st <- unname(stats::quantile(x, c(coef / 100, 0.25, 0.5, 0.75, 1 - coef / 100)))",
    "  }",
    "  conf <- st[3] + c(-1.58, 1.58) * iqr / sqrt(n)",
    "  list(stats = st, n = n, conf = conf)",
    "}",
    paste0("whisker_coef <- ", whisker_coef),
    "st_list <- lapply(plot_data, compute_bp_stats, coef = whisker_coef)",
    "ns <- vapply(st_list, `[[`, numeric(1), 'n')",
    "df_stats <- data.frame(",
    "  Group = factor(colnames(plot_data), levels = colnames(plot_data)),",
    "  ymin = vapply(st_list, function(s) s$stats[1], numeric(1)),",
    "  lower = vapply(st_list, function(s) s$stats[2], numeric(1)),",
    "  middle = vapply(st_list, function(s) s$stats[3], numeric(1)),",
    "  upper = vapply(st_list, function(s) s$stats[4], numeric(1)),",
    "  ymax = vapply(st_list, function(s) s$stats[5], numeric(1)),",
    "  notchlower = vapply(st_list, function(s) s$conf[1], numeric(1)),",
    "  notchupper = vapply(st_list, function(s) s$conf[2], numeric(1)),",
    "  n = ns,",
    "  box_width = if (max(ns) > 0) 0.65 * sqrt(ns) / max(sqrt(ns)) else 0.65",
    ")",
    paste0("plot_colours <- c(", cols_vec, ")"),
    paste0("point_colors <- c(", pt_cols_vec, ")"),
    ""
  )

  if (isTRUE(cfg$log_scale)) {
    lines <- c(
      lines,
      "df_stats$notchlower <- log10(pmax(1e-10, df_stats$notchlower))",
      "df_stats$notchupper <- log10(pmax(1e-10, df_stats$notchupper))",
      ""
    )
  }

  if (plot_type == "boxplot") {
    lines <- c(
      lines,
      "p <- ggplot(df_stats, aes(x = Group, fill = Group)) +",
      if (isTRUE(cfg$my_varwidth)) {
        paste0(
          "  suppressWarnings(geom_boxplot(aes(ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax, notchlower = notchlower, notchupper = notchupper, width = box_width), stat = 'identity', notch = ",
          if (isTRUE(cfg$my_notch)) "TRUE" else "FALSE", "))"
        )
      } else {
        paste0(
          "  suppressWarnings(geom_boxplot(aes(ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax, notchlower = notchlower, notchupper = notchupper), stat = 'identity', width = 0.6, notch = ",
          if (isTRUE(cfg$my_notch)) "TRUE" else "FALSE", "))"
        )
      }
    )
  } else if (plot_type == "violin") {
    lines <- c(
      lines,
      "p <- ggplot(df_long, aes(x = Group, y = Value, fill = Group)) +",
      paste0("  geom_violin(color = ", deparse(cfg$violin_border), ", width = 0.8)")
    )
    if (isTRUE(cfg$violin_add_box)) {
      lines <- c(
        lines,
        "p <- p + geom_boxplot(data = df_stats, aes(x = Group, ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax), stat = 'identity', width = 0.16, fill = 'white', color = '#0f172a', inherit.aes = FALSE)"
      )
    }
  } else if (plot_type == "beanplot") {
    lines <- c(
      lines,
      "p <- ggplot(df_long, aes(x = Group, y = Value, fill = Group)) +",
      paste0("  geom_violin(color = ", deparse(cfg$bean_border), ", width = 0.8, alpha = 0.7) +"),
      paste0("  stat_summary(fun = ", deparse(if (cfg$bean_plot_median_mean == 0) "median" else "mean"), ", geom = 'crossbar', width = 0.4, color = 'black') +"),
      "  geom_segment(aes(x = as.numeric(Group) - 0.15, xend = as.numeric(Group) + 0.15, y = Value, yend = Value), color = '#1e293b', linewidth = 0.4, alpha = 0.4)"
    )
  } else {
    lines <- c(
      lines,
      "half_polys <- do.call(rbind, lapply(seq_len(ncol(plot_data)), function(i) {",
      "  v <- na.omit(plot_data[[i]])",
      "  if (length(v) < 2) return(NULL)",
      "  d <- stats::density(v, from = min(v), to = max(v))",
      "  data.frame(Group = factor(colnames(plot_data)[i], levels = colnames(plot_data)),",
      "             x = c(i + 0.06, i + 0.06 + (d$y / max(d$y)) * 0.36, i + 0.06),",
      "             y = c(min(d$x), d$x, max(d$x)))",
      "}))",
      "p <- ggplot(df_long, aes(x = Group, y = Value, fill = Group)) +",
      "  geom_polygon(data = half_polys, aes(x = x, y = y, group = Group, fill = Group), color = '#334155', alpha = 0.75, inherit.aes = FALSE) +",
      "  geom_boxplot(data = df_stats, aes(x = Group, ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax), stat = 'identity', width = 0.14, inherit.aes = FALSE, fill = 'white', color = '#0f172a') +",
      "  geom_point(aes(x = as.numeric(Group) - 0.22 + stats::runif(nrow(df_long), -0.09, 0.09), y = Value), color = point_colors[1], alpha = 0.6, size = 1.4, inherit.aes = FALSE)"
    )
  }

  lines <- c(
    lines,
    paste0(
      "p <- p + scale_fill_manual(values = ",
      if (isTRUE(cfg$unfilled_shapes)) "rep(NA_character_, ncol(plot_data))" else "plot_colours",
      ", na.value = NA)"
    )
  )

  if (isTRUE(cfg$paired_lines)) {
    lines <- c(
      lines,
      "p <- p + geom_line(data = df_long, aes(x = Group, y = Value, group = RowID), color = '#64748b', alpha = 0.35, linewidth = 0.45, inherit.aes = FALSE)"
    )
  }

  if (isTRUE(cfg$show_data_points) && plot_type != "raincloud") {
    pt_alpha <- round(1 - (as.numeric(cfg$point_transparency) / 100), 3)
    pt_sz <- as.numeric(cfg$point_size) / 10
    jit_w <- if (cfg$datapoint_type == 1) 0.05 else if (cfg$datapoint_type == 2) 0.2 else 0
    lines <- c(
      lines,
      paste0(
        "p <- p + geom_jitter(data = df_long, aes(x = Group, y = Value, color = Group), width = ",
        jit_w, ", height = 0, size = ", pt_sz, ", alpha = ", pt_alpha, ", inherit.aes = FALSE) +",
        " scale_color_manual(values = point_colors)"
      )
    )
  }

  if (isTRUE(cfg$add_means) && plot_type == "boxplot") {
    lines <- c(
      lines,
      "p <- p + stat_summary(data = df_long, aes(x = Group, y = Value), fun = mean, geom = 'point', shape = 18, size = 4, color = 'red', inherit.aes = FALSE)"
    )
  }

  if (!is.null(cfg$ref_lines) && nrow(cfg$ref_lines) > 0) {
    for (r_i in seq_len(nrow(cfg$ref_lines))) {
      lines <- c(
        lines,
        paste0("p <- p + geom_hline(yintercept = ", cfg$ref_lines$value[r_i], ", linetype = 'dashed', color = '#dc2626', linewidth = 0.6)")
      )
    }
  }

  if (isTRUE(cfg$log_scale)) {
    lines <- c(lines, "p <- p + scale_y_log10()")
  }
  if (isTRUE(cfg$my_orientation)) {
    lines <- c(lines, "p <- p + coord_flip()")
  }

  bg_val <- if (isTRUE(cfg$transparent_background)) "transparent" else "white"
  lines <- c(
    lines,
    paste0(
      "p <- p + labs(title = ", deparse(cfg$my_title),
      ", subtitle = ", deparse(cfg$my_subtitle),
      ", x = ", deparse(cfg$my_xlab),
      ", y = ", deparse(cfg$my_ylab), ") +"
    ),
    "  theme_minimal() +",
    paste0(
      "  theme(legend.position = 'none', plot.background = element_rect(fill = ",
      deparse(bg_val), ", color = NA), panel.background = element_rect(fill = ",
      deparse(bg_val), ", color = NA)",
      if (isTRUE(cfg$xaxis_label_angle)) ", axis.text.x = element_text(angle = 45, hjust = 1)" else "",
      ")"
    ),
    "",
    "# 3. Display or save",
    "print(p)",
    "# ggsave('Boxplot.pdf', p, width = 8, height = 6, device = grDevices::cairo_pdf)"
  )
  paste(lines, collapse = "\n")
}
