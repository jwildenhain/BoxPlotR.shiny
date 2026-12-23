# Unified plotting engine for BoxPlotR v2.2 (Modern ggplot2 + Classic Base R)
# Supports boxplot, violin (+ optional nested boxplot), beanplot, and raincloud plots,
# pairwise significance brackets, paired lines, reference lines, colorblind palettes,
# per-group point colors, accurate transparency, variable widths, label rotation,
# minimum-n point fallback, grouped/dodged tidy data, and transparent/unfilled exports.

boxplotr_compute_brackets <- function(pw_tests, max_y, min_y, log_scale = FALSE,
                                      only_significant = TRUE, label_type = "stars",
                                      has_n_labels = FALSE) {
  if (is.null(pw_tests) || is.null(pw_tests$pairwise) || nrow(pw_tests$pairwise) == 0) {
    return(NULL)
  }
  df <- pw_tests$pairwise[!is.na(pw_tests$pairwise$p_adj), , drop = FALSE]
  if (isTRUE(only_significant)) {
    df <- df[df$p_adj < 0.05, , drop = FALSE]
  }
  if (nrow(df) == 0) return(NULL)
  # Order shorter spans first for neat stacking, cap at 15 brackets to preserve legibility
  df$span <- abs(df$Index2 - df$Index1)
  df <- df[order(df$span, df$Index1), , drop = FALSE]
  if (nrow(df) > 15) df <- df[seq_len(15), , drop = FALSE]

  df$display_label <- if (identical(label_type, "p_value")) df$Label else df$Significance

  if (isTRUE(log_scale)) {
    safe_min <- max(1e-10, min_y)
    safe_max <- max(safe_min * 10, max_y)
    log_min <- log10(safe_min)
    log_max <- log10(safe_max)
    log_span <- max(0.5, log_max - log_min)
    base_y <- log_max + log_span * (if (isTRUE(has_n_labels)) 0.14 else 0.06)
    step <- log_span * 0.10
    tick <- log_span * 0.025
    y_line_log <- base_y + (seq_len(nrow(df)) - 1) * step
    df$y_line <- 10^y_line_log
    df$y_tip <- 10^(y_line_log - tick)
    df$y_text <- 10^(y_line_log + tick * 0.9)
    top_limit <- 10^(max(y_line_log) + step * 0.85)
  } else {
    span <- max(1e-6, max_y - min_y)
    base_y <- max_y + span * (if (isTRUE(has_n_labels)) 0.13 else 0.06)
    step <- span * 0.095
    tick <- span * 0.022
    df$y_line <- base_y + (seq_len(nrow(df)) - 1) * step
    df$y_tip <- df$y_line - tick
    df$y_text <- df$y_line + tick * 0.75
    top_limit <- max(df$y_line) + step * 0.85
  }
  list(brackets = df, top_limit = top_limit)
}

boxplotr_hover_info <- function(plot_data, bp_stats, hover, orientation = FALSE) {
  if (is.null(hover) || is.null(plot_data) || ncol(plot_data) == 0) {
    return(NULL)
  }
  hx <- hover$x
  hy <- hover$y
  if (is.null(hx) || is.null(hy) || !is.finite(hx) || !is.finite(hy)) {
    return(NULL)
  }
  group_pos <- if (isTRUE(orientation)) hy else hx
  val_pos <- if (isTRUE(orientation)) hx else hy
  idx <- as.integer(round(group_pos))
  if (is.na(idx) || idx < 1L || idx > ncol(plot_data)) {
    return(NULL)
  }
  col_name <- colnames(plot_data)[idx]
  col_vals <- plot_data[[idx]]
  valid_rows <- which(!is.na(col_vals))
  if (length(valid_rows) == 0) return(NULL)
  valid_vals <- col_vals[valid_rows]
  nearest_i <- which.min(abs(valid_vals - val_pos))
  nearest_val <- valid_vals[nearest_i]
  nearest_row <- valid_rows[nearest_i]

  lower_w <- bp_stats$stats[1, idx]
  q1 <- bp_stats$stats[2, idx]
  med <- bp_stats$stats[3, idx]
  q3 <- bp_stats$stats[4, idx]
  upper_w <- bp_stats$stats[5, idx]
  is_outlier <- (nearest_val < lower_w) || (nearest_val > upper_w)

  list(
    group = col_name,
    n = as.integer(bp_stats$n[idx]),
    median = med,
    q1 = q1,
    q3 = q3,
    iqr = q3 - q1,
    mean = mean(valid_vals),
    nearest_value = nearest_val,
    nearest_row = nearest_row,
    is_outlier = is_outlier
  )
}

boxplotr_render_plot <- function(plot_data, cfg, bp_stats = NULL, pw_tests = NULL,
                                 transparent_background = FALSE,
                                 unfilled_shapes = FALSE) {
  nr_of_samples <- ncol(plot_data)
  my_range <- switch(as.character(cfg$whisker_type), "0" = -1.5, "1" = 0, 5)

  # Enforce strictly positive observations on log scale to prevent NaN/Inf crashes
  if (isTRUE(cfg$log_scale)) {
    all_vals <- unlist(plot_data, use.names = FALSE)
    pos_vals <- all_vals[!is.na(all_vals) & all_vals > 0]
    if (length(pos_vals) == 0) {
      boxplotr_input_error(
        "Log scale requires strictly positive values (> 0). Disable log scale or use positive observations."
      )
    }
    if (any(!is.na(all_vals) & all_vals <= 0)) {
      for (i in seq_len(nr_of_samples)) {
        v <- plot_data[[i]]
        v[!is.na(v) & v <= 0] <- NA_real_
        plot_data[[i]] <- v
      }
      bp_stats <- NULL
    }
  }

  if (is.null(bp_stats)) {
    bp_stats <- boxplot(plot_data, na.rm = TRUE, range = my_range, plot = FALSE)
  }

  # Resolve colours (palette overrides custom text when chosen)
  pal_cols <- boxplotr_palette_colors(cfg$color_palette, nr_of_samples)
  if (!is.null(pal_cols)) {
    my_colours <- pal_cols
    my_colours_2 <- pal_cols
  } else {
    my_colours <- boxplotr_parse_colours(cfg$my_colours_val, n = nr_of_samples, default = "light grey")
    my_colours_2 <- boxplotr_parse_colours(cfg$my_other_colours_val, n = nr_of_samples, default = "light grey")
  }
  point_colors <- boxplotr_parse_colours(cfg$point_colors_val, n = nr_of_samples, default = "black")

  # Minimum number of data points fallback (shared across BOTH engines!)
  plot_data_m <- plot_data
  not_plot_points <- seq_len(nr_of_samples)
  plot_points <- integer(0)
  if (isTRUE(cfg$plot_data_points)) {
    nr_needed <- max(4, as.numeric(cfg$nr_of_data_points))
    not_plot_points <- integer(0)
    for (i in seq_len(nr_of_samples)) {
      if (sum(!is.na(plot_data[[i]])) < nr_needed) {
        plot_data_m[[i]] <- NA_real_
        plot_points <- c(plot_points, i)
      } else {
        not_plot_points <- c(not_plot_points, i)
      }
    }
  }

  ref_lines <- boxplotr_parse_ref_lines(cfg$ref_lines_val)
  if (isTRUE(cfg$log_scale) && nrow(ref_lines) > 0) {
    ref_lines <- ref_lines[ref_lines$value > 0, , drop = FALSE]
  }
  data_range <- range(plot_data, na.rm = TRUE)
  if (nrow(ref_lines) > 0) {
    data_range <- range(c(data_range, ref_lines$value), na.rm = TRUE)
  }
  min_pos <- suppressWarnings(min(unlist(plot_data)[unlist(plot_data) > 0], na.rm = TRUE))
  if (!is.finite(min_pos)) min_pos <- 1e-6

  bracket_info <- NULL
  if (isTRUE(cfg$show_sig) && !is.null(pw_tests)) {
    bracket_info <- boxplotr_compute_brackets(
      pw_tests = pw_tests,
      max_y = data_range[2],
      min_y = if (isTRUE(cfg$log_scale)) min_pos else data_range[1],
      log_scale = isTRUE(cfg$log_scale),
      only_significant = isTRUE(cfg$sig_only_significant),
      label_type = cfg$sig_label_type,
      has_n_labels = isTRUE(cfg$show_nr_of_points)
    )
  }

  # Parse manual axis limits (guard against non-positive lower limit on log scale)
  lims <- NULL
  if (!isTRUE(cfg$my_orientation) && nzchar(trimws(cfg$ylimit_val))) {
    parts <- suppressWarnings(as.numeric(gsub("\\s", "", strsplit(cfg$ylimit_val, ",")[[1]])))
    if (length(parts) >= 2 && all(is.finite(parts[1:2])) && parts[1] < parts[2]) {
      lims <- parts[1:2]
    }
  } else if (isTRUE(cfg$my_orientation) && nzchar(trimws(cfg$xlimit_val))) {
    parts <- suppressWarnings(as.numeric(gsub("\\s", "", strsplit(cfg$xlimit_val, ",")[[1]])))
    if (length(parts) >= 2 && all(is.finite(parts[1:2])) && parts[1] < parts[2]) {
      lims <- parts[1:2]
    }
  }
  if (!is.null(lims) && isTRUE(cfg$log_scale)) {
    if (lims[2] <= 0) {
      lims <- NULL
    } else if (lims[1] <= 0) {
      lims[1] <- min(min_pos * 0.5, lims[2] / 10)
    }
  }

  # ==================== MODERN GGPLOT2 ENGINE ====================
  if (identical(cfg$plot_engine, "ggplot")) {
    library(ggplot2)

    df_long <- data.frame(
      Value = unlist(plot_data, use.names = FALSE),
      Group = factor(rep(colnames(plot_data), each = nrow(plot_data)), levels = colnames(plot_data)),
      RowID = rep(seq_len(nrow(plot_data)), times = nr_of_samples)
    )
    df_long <- df_long[!is.na(df_long$Value), , drop = FALSE]

    df_long_valid <- df_long[as.integer(df_long$Group) %in% not_plot_points, , drop = FALSE]
    df_long_small <- df_long[as.integer(df_long$Group) %in% plot_points, , drop = FALSE]

    subgroup_meta <- attr(plot_data, "subgroup_meta")
    subgroup_name <- attr(plot_data, "subgroup_name")
    use_subgroups <- !is.null(subgroup_meta) && nrow(subgroup_meta) == nr_of_samples

    plot_colours <- if (cfg$plot_type == "0") my_colours else my_colours_2
    names(plot_colours) <- colnames(plot_data)
    names(point_colors) <- colnames(plot_data)
    if (isTRUE(unfilled_shapes)) plot_colours[] <- NA_character_

    # Prepare summary stats dataframe for boxes / violin+box / raincloud
    notchlower_val <- bp_stats$conf[1, ]
    notchupper_val <- bp_stats$conf[2, ]
    if (isTRUE(cfg$log_scale)) {
      notchlower_val <- log10(pmax(1e-10, notchlower_val))
      notchupper_val <- log10(pmax(1e-10, notchupper_val))
    }
    ns <- as.numeric(bp_stats$n)
    max_sqrt_n <- max(sqrt(pmax(1, ns)))
    box_widths <- if (isTRUE(cfg$my_varwidth) && max_sqrt_n > 0) {
      0.70 * sqrt(pmax(1, ns)) / max_sqrt_n
    } else {
      rep(0.60, nr_of_samples)
    }

    df_stats <- data.frame(
      Group = factor(bp_stats$names, levels = colnames(plot_data)),
      ymin = bp_stats$stats[1, ],
      lower = bp_stats$stats[2, ],
      middle = bp_stats$stats[3, ],
      upper = bp_stats$stats[4, ],
      ymax = bp_stats$stats[5, ],
      notchlower = notchlower_val,
      notchupper = notchupper_val,
      box_width = box_widths,
      n = ns
    )
    df_stats_valid <- df_stats[not_plot_points, , drop = FALSE]

    # Base ggplot with complete x-axis factor levels so small-n columns stay aligned
    p <- ggplot(df_stats, aes(x = Group)) +
      scale_x_discrete(drop = FALSE)

    # Reference lines behind geoms
    if (nrow(ref_lines) > 0) {
      for (r_i in seq_len(nrow(ref_lines))) {
        rv <- ref_lines$value[r_i]
        rl <- ref_lines$label[r_i]
        if (!isTRUE(cfg$log_scale) || rv > 0) {
          p <- p + geom_hline(
            yintercept = rv, linetype = "dashed",
            color = "#dc2626", linewidth = 0.6, alpha = 0.85
          )
          if (nzchar(rl)) {
            p <- p + annotate(
              "text", x = nr_of_samples + 0.45, y = rv, label = rl,
              hjust = 1, vjust = -0.4, size = 3.2, color = "#b91c1c", fontface = "italic"
            )
          }
        }
      }
    }

    # Main geometry
    if (cfg$plot_type == "0") { # Boxplot
      if (nrow(df_stats_valid) > 0) {
        if (isTRUE(cfg$my_varwidth)) {
          p <- p + suppressWarnings(geom_boxplot(
            data = df_stats_valid,
            aes(
              x = Group, fill = Group,
              ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax,
              notchlower = notchlower, notchupper = notchupper, width = box_width
            ),
            stat = "identity",
            notch = isTRUE(cfg$my_notch)
          ))
        } else {
          p <- p + suppressWarnings(geom_boxplot(
            data = df_stats_valid,
            aes(
              x = Group, fill = Group,
              ymin = ymin, lower = lower, middle = middle, upper = upper, ymax = ymax,
              notchlower = notchlower, notchupper = notchupper
            ),
            stat = "identity",
            notch = isTRUE(cfg$my_notch),
            width = 0.6
          ))
        }
      }

      # Outliers matching active whiskers
      df_outliers <- df_long_valid
      if (nrow(df_outliers) > 0) {
        df_outliers$ymin <- df_stats$ymin[match(df_outliers$Group, df_stats$Group)]
        df_outliers$ymax <- df_stats$ymax[match(df_outliers$Group, df_stats$Group)]
        df_outliers <- df_outliers[df_outliers$Value < df_outliers$ymin | df_outliers$Value > df_outliers$ymax, , drop = FALSE]
      }
      if (!isTRUE(cfg$show_data_points) && nrow(df_outliers) > 0) {
        p <- p + geom_point(
          data = df_outliers,
          aes(x = Group, y = Value),
          color = "black", size = 1.5, shape = 19, inherit.aes = FALSE
        )
      }
    } else if (cfg$other_plot_type == "0") { # Violin (+ optional nested boxplot)
      if (nrow(df_long_valid) > 0) {
        p <- p + geom_violin(
          data = df_long_valid,
          aes(x = Group, y = Value, fill = Group),
          color = cfg$violin_border, width = 0.8
        )
        if (isTRUE(cfg$violin_add_box) && nrow(df_stats_valid) > 0) {
          p <- p + geom_boxplot(
            data = df_stats_valid,
            aes(
              x = Group, ymin = ymin, lower = lower, middle = middle,
              upper = upper, ymax = ymax
            ),
            stat = "identity", width = 0.15,
            fill = if (isTRUE(unfilled_shapes)) NA else "white",
            color = "#0f172a", linewidth = 0.5, inherit.aes = FALSE
          )
        }
      }
    } else if (cfg$other_plot_type == "1") { # Beanplot
      if (nrow(df_long_valid) > 0) {
        center_fun <- if (cfg$bean_plot_median_mean == 0) "median" else "mean"
        p <- p + geom_violin(
          data = df_long_valid,
          aes(x = Group, y = Value, fill = Group),
          color = cfg$bean_border, width = 0.8, alpha = 0.7
        ) +
          stat_summary(
            data = df_long_valid,
            aes(x = Group, y = Value),
            fun = center_fun,
            geom = "crossbar",
            width = 0.4,
            color = "black",
            linewidth = 0.5,
            inherit.aes = FALSE
          ) +
          geom_segment(
            data = df_long_valid,
            aes(
              x = as.numeric(Group) - 0.15,
              xend = as.numeric(Group) + 0.15,
              y = Value, yend = Value
            ),
            color = "#1e293b", linewidth = 0.4, alpha = 0.4, inherit.aes = FALSE
          )
      }
    } else { # Raincloud plot (half-violin + slim boxplot + jittered cloud)
      poly_list <- lapply(not_plot_points, function(i) {
        vals <- na.omit(plot_data[[i]])
        if (isTRUE(cfg$log_scale)) vals <- vals[vals > 0]
        if (length(vals) < 2) return(NULL)
        if (isTRUE(cfg$log_scale)) {
          lv <- log10(vals)
          if (diff(range(lv)) <= 0) {
            y_pts <- 10^seq(lv[1] - 0.05, lv[1] + 0.05, length.out = 20)
            w_scaled <- rep(0.22, 20)
          } else {
            d <- stats::density(lv, from = min(lv), to = max(lv))
            max_d <- max(d$y)
            if (!is.finite(max_d) || max_d <= 0) return(NULL)
            y_pts <- 10^d$x
            w_scaled <- (d$y / max_d) * 0.36
          }
        } else {
          if (diff(range(vals)) <= 0) {
            pad <- max(abs(vals[1]) * 0.02, 0.1)
            y_pts <- seq(vals[1] - pad, vals[1] + pad, length.out = 20)
            w_scaled <- rep(0.22, 20)
          } else {
            d <- stats::density(vals, from = min(vals), to = max(vals))
            max_d <- max(d$y)
            if (!is.finite(max_d) || max_d <= 0) return(NULL)
            y_pts <- d$x
            w_scaled <- (d$y / max_d) * 0.36
          }
        }
        data.frame(
          Group = factor(colnames(plot_data)[i], levels = colnames(plot_data)),
          x = c(i + 0.08, i + 0.08 + w_scaled, i + 0.08),
          y = c(y_pts[1], y_pts, y_pts[length(y_pts)])
        )
      })
      df_polys <- do.call(rbind, poly_list)
      if (!is.null(df_polys) && nrow(df_polys) > 0) {
        p <- p + geom_polygon(
          data = df_polys,
          aes(x = x, y = y, group = Group, fill = Group),
          color = cfg$violin_border, alpha = if (isTRUE(unfilled_shapes)) 1 else 0.78,
          linewidth = 0.45, inherit.aes = FALSE
        )
      }
      if (nrow(df_stats_valid) > 0) {
        p <- p + geom_boxplot(
          data = df_stats_valid,
          aes(
            x = Group, ymin = ymin, lower = lower, middle = middle,
            upper = upper, ymax = ymax
          ),
          stat = "identity", width = 0.13,
          fill = if (isTRUE(unfilled_shapes)) NA else "white",
          color = "#0f172a", linewidth = 0.5, inherit.aes = FALSE
        )
      }
      if (nrow(df_long_valid) > 0) {
        pt_trans <- max(0.01, min(1, 1 - (as.numeric(cfg$point_transparency) / 100)))
        pt_sz <- max(0.5, as.numeric(cfg$point_size) / 10)
        # Deterministic reproducible jitter offsets per group for clean raindrop cloud
        rng_offsets <- vapply(seq_len(nrow(df_long_valid)), function(idx) {
          (((idx * 2654435761) %% 1000) / 1000 - 0.5) * 0.18
        }, numeric(1))
        df_cloud <- df_long_valid
        df_cloud$x_cloud <- as.numeric(df_cloud$Group) - 0.24 + rng_offsets
        p <- p + geom_point(
          data = df_cloud,
          aes(x = x_cloud, y = Value, color = Group),
          size = pt_sz, alpha = pt_trans, inherit.aes = FALSE
        )
      }
    }

    p <- p + scale_fill_manual(values = plot_colours, na.value = NA, drop = FALSE)

    # Paired connecting lines
    if (isTRUE(cfg$paired_lines) && nr_of_samples >= 2 && nrow(df_long) > 0) {
      p <- p + geom_line(
        data = df_long,
        aes(x = Group, y = Value, group = RowID),
        color = "#64748b", alpha = 0.35, linewidth = 0.45, inherit.aes = FALSE
      )
    }

    # Raw data points overlay (or small-n fallback points)
    is_raincloud <- (cfg$plot_type == "1" && cfg$other_plot_type == "2")
    pts_to_draw <- if (isTRUE(cfg$show_data_points) && !is_raincloud) {
      df_long
    } else if (nrow(df_long_small) > 0) {
      df_long_small
    } else {
      NULL
    }
    if ((is_raincloud && nrow(df_long_valid) > 0) || (!is.null(pts_to_draw) && nrow(pts_to_draw) > 0)) {
      p <- p + scale_color_manual(values = point_colors, drop = FALSE)
    }
    if (!is.null(pts_to_draw) && nrow(pts_to_draw) > 0) {
      pt_trans <- max(0.01, min(1, 1 - (as.numeric(cfg$point_transparency) / 100)))
      pt_sz <- max(0.4, as.numeric(cfg$point_size) / 10)
      if (cfg$datapoint_type == 1) {
        p <- p + geom_jitter(
          data = pts_to_draw,
          aes(x = Group, y = Value, color = Group),
          width = 0.05, height = 0, size = pt_sz, alpha = pt_trans, inherit.aes = FALSE
        )
      } else if (cfg$datapoint_type == 2) {
        p <- p + geom_jitter(
          data = pts_to_draw,
          aes(x = Group, y = Value, color = Group),
          width = 0.2, height = 0, size = pt_sz, alpha = pt_trans, inherit.aes = FALSE
        )
      } else {
        p <- p + geom_point(
          data = pts_to_draw,
          aes(x = Group, y = Value, color = Group),
          size = pt_sz, alpha = pt_trans, inherit.aes = FALSE
        )
      }
    }

    # Means and Mean CIs
    if (isTRUE(cfg$add_means) && cfg$plot_type == "0") {
      p <- p + stat_summary(
        data = df_long,
        aes(x = Group, y = Value),
        fun = mean, geom = "point", shape = 18, size = 4,
        color = "red", inherit.aes = FALSE
      )
      if (isTRUE(cfg$add_mean_ci)) {
        ci_level_num <- as.numeric(cfg$mean_ci)
        ci_fun <- function(x) {
          n <- sum(!is.na(x))
          if (n <= 1) return(c(ymin = NA, ymax = NA))
          se <- sd(x, na.rm = TRUE) / sqrt(n)
          t_val <- qt((1 + ci_level_num / 100) / 2, df = n - 1)
          me <- t_val * se
          m <- mean(x, na.rm = TRUE)
          lo <- m - me
          if (isTRUE(cfg$log_scale) && (!is.finite(lo) || lo <= 0)) {
            lo <- min_pos * 0.5
          }
          c(ymin = lo, ymax = m + me)
        }
        p <- p + stat_summary(
          data = df_long,
          aes(x = Group, y = Value),
          fun.data = ci_fun, geom = "errorbar", width = 0.2,
          color = "red", linewidth = 0.8, inherit.aes = FALSE
        )
      }
    }

    # Display n counts (fixed for negative values!)
    if (isTRUE(cfg$show_nr_of_points)) {
      nr_points <- as.integer(bp_stats$n)
      if (isTRUE(cfg$log_scale)) {
        log_span <- max(0.5, log10(max(min_pos * 10, data_range[2])) - log10(min_pos))
        y_n <- 10^(log10(max(min_pos, data_range[2])) + 0.05 * log_span)
      } else {
        span <- max(1e-6, diff(data_range))
        y_n <- data_range[2] + 0.05 * span
      }
      df_labels <- data.frame(
        Group = factor(colnames(plot_data), levels = colnames(plot_data)),
        y_pos = y_n,
        label = paste0("n=", nr_points)
      )
      p <- p + geom_text(
        data = df_labels,
        aes(x = Group, y = y_pos, label = label),
        inherit.aes = FALSE,
        size = max(2.5, as.numeric(cfg$cex_axis) * 0.32),
        color = "#475569",
        vjust = if (isTRUE(cfg$my_orientation)) 0.5 else 0,
        hjust = if (isTRUE(cfg$my_orientation)) 0 else 0.5
      )
    }

    # Pairwise significance brackets
    if (!is.null(bracket_info) && nrow(bracket_info$brackets) > 0) {
      bk <- bracket_info$brackets
      p <- p +
        geom_segment(
          data = bk,
          aes(x = Index1, xend = Index2, y = y_line, yend = y_line),
          color = "#1e293b", linewidth = 0.5, inherit.aes = FALSE
        ) +
        geom_segment(
          data = bk,
          aes(x = Index1, xend = Index1, y = y_tip, yend = y_line),
          color = "#1e293b", linewidth = 0.5, inherit.aes = FALSE
        ) +
        geom_segment(
          data = bk,
          aes(x = Index2, xend = Index2, y = y_tip, yend = y_line),
          color = "#1e293b", linewidth = 0.5, inherit.aes = FALSE
        ) +
        geom_text(
          data = bk,
          aes(x = (Index1 + Index2) / 2, y = y_text, label = display_label),
          color = "#0f172a", size = 3.6, fontface = "bold",
          vjust = if (isTRUE(cfg$my_orientation)) 0.5 else 0,
          hjust = if (isTRUE(cfg$my_orientation)) 0 else 0.5,
          inherit.aes = FALSE
        )
    }

    # Scale & limits
    if (isTRUE(cfg$log_scale)) {
      p <- p + scale_y_log10()
    }

    # Expand upper limit smoothly when brackets or n labels are shown and no manual limits set
    eff_lims <- lims
    if (is.null(eff_lims) && !is.null(bracket_info)) {
      low_lim <- if (isTRUE(cfg$log_scale)) min_pos * 0.9 else data_range[1] - 0.04 * max(1e-6, diff(data_range))
      eff_lims <- c(low_lim, bracket_info$top_limit)
    }

    if (isTRUE(cfg$my_orientation)) {
      p <- p + coord_flip(ylim = eff_lims)
    } else if (!is.null(eff_lims)) {
      p <- p + coord_cartesian(ylim = eff_lims)
    }

    # Labels
    p <- p + labs(
      title = cfg$my_title,
      subtitle = cfg$my_subtitle,
      x = cfg$my_xlab,
      y = cfg$my_ylab
    )

    # Style guides
    style_font <- "sans"
    bg_fill <- "white"
    panel_bg_fill <- "white"
    grid_color <- "#e2e8f0"
    axis_line_color <- "#475569"
    plot_title_hjust <- 0.5

    if (identical(cfg$style_guide, "nature")) {
      style_font <- "sans"
    } else if (identical(cfg$style_guide, "science")) {
      style_font <- "serif"
    } else if (identical(cfg$style_guide, "economist")) {
      style_font <- "sans"
      bg_fill <- "#e4eef2"
      panel_bg_fill <- "#e4eef2"
      grid_color <- "white"
      axis_line_color <- "#1e293b"
      plot_title_hjust <- 0
    } else if (identical(cfg$style_guide, "ft")) {
      style_font <- "serif"
      bg_fill <- "#fff1e5"
      panel_bg_fill <- "#fff1e5"
      grid_color <- "#e2d6ca"
      axis_line_color <- "#1e293b"
      plot_title_hjust <- 0
    }
    if (isTRUE(transparent_background)) {
      bg_fill <- "transparent"
      panel_bg_fill <- "transparent"
    }

    x_text_el <- if (isTRUE(cfg$xaxis_label_angle) && !isTRUE(cfg$my_orientation)) {
      element_text(size = cfg$cex_axis * 1.1, angle = 45, hjust = 1, vjust = 1)
    } else {
      element_text(size = cfg$cex_axis * 1.1)
    }
    y_text_el <- if (isTRUE(cfg$xaxis_label_angle) && isTRUE(cfg$my_orientation)) {
      element_text(size = cfg$cex_axis * 1.1, angle = 45, hjust = 1)
    } else {
      element_text(size = cfg$cex_axis * 1.1)
    }

    p <- p + theme_minimal(base_family = style_font) +
      theme(
        plot.title = element_text(size = cfg$cex_title * 1.5, face = "bold", hjust = plot_title_hjust),
        plot.subtitle = element_text(size = cfg$cex_title * 1.1, hjust = plot_title_hjust, color = "#475569"),
        axis.title.x = element_text(size = cfg$cex_axislabel * 1.2),
        axis.title.y = element_text(size = cfg$cex_axislabel * 1.2),
        axis.text.x = x_text_el,
        axis.text.y = y_text_el,
        legend.position = "none",
        panel.background = element_rect(fill = panel_bg_fill, color = NA),
        plot.background = element_rect(fill = bg_fill, color = NA),
        axis.line = element_line(color = axis_line_color, linewidth = 0.6),
        axis.ticks = element_line(color = axis_line_color, linewidth = 0.6)
      )

    if (cfg$add_grid == 0) {
      p <- p + theme(panel.grid.major = element_blank(), panel.grid.minor = element_blank())
    } else if (cfg$add_grid == 2) {
      p <- p + theme(panel.grid.major.y = element_blank(), panel.grid.minor = element_blank(), panel.grid.major.x = element_line(color = grid_color))
    } else if (cfg$add_grid == 3) {
      p <- p + theme(panel.grid.major.x = element_blank(), panel.grid.minor = element_blank(), panel.grid.major.y = element_line(color = grid_color))
    } else {
      p <- p + theme(panel.grid.major = element_line(color = grid_color), panel.grid.minor = element_blank())
    }

    print(p)
    return(invisible(p))
  }

  # ==================== CLASSIC BASE R ENGINE ====================
  bg_fill <- "white"
  style_font <- ""
  if (identical(cfg$style_guide, "nature")) {
    style_font <- "sans"
  } else if (identical(cfg$style_guide, "science")) {
    style_font <- "serif"
  } else if (identical(cfg$style_guide, "economist")) {
    style_font <- "sans"
    bg_fill <- "#e4eef2"
  } else if (identical(cfg$style_guide, "ft")) {
    style_font <- "serif"
    bg_fill <- "#fff1e5"
  }
  if (isTRUE(transparent_background)) bg_fill <- "transparent"

  bottom_mar <- if (isTRUE(cfg$xaxis_label_angle) && !isTRUE(cfg$my_orientation)) 7.5 else 5
  left_mar <- if (isTRUE(cfg$my_orientation)) 8 else 5.5
  if (nzchar(style_font)) {
    par(mar = c(bottom_mar, left_mar, 4, 2), bg = bg_fill, family = style_font)
  } else {
    par(mar = c(bottom_mar, left_mar, 4, 2), bg = bg_fill)
  }

  bean_colours <- if (length(my_colours_2) > 1) as.list(my_colours_2) else my_colours_2
  if (isTRUE(unfilled_shapes)) {
    my_colours[] <- NA_character_
    my_colours_2[] <- NA_character_
    bean_colours <- lapply(bean_colours, function(colour) {
      if (length(colour) == 1) colour <- rep(colour, 4)
      colour[1] <- NA_character_
      colour
    })
  }

  point_t <- max(0.01, min(1, 1 - (as.numeric(cfg$point_transparency) / 100)))
  point_c <- if (point_t < 1) {
    rgb(t(col2rgb(point_colors)), alpha = 255 * point_t, maxColorValue = 255)
  } else {
    point_colors
  }

  my_log <- if (isTRUE(cfg$log_scale)) (if (isTRUE(cfg$my_orientation)) "x" else "y") else ""

  # Shared axis range (accounting for n labels and significance brackets)
  shared_lim <- if (all(is.na(plot_data))) {
    NULL
  } else {
    r <- data_range
    if (isTRUE(cfg$log_scale)) {
      r[1] <- max(min_pos, r[1])
      upper <- if (!is.null(bracket_info)) {
        bracket_info$top_limit
      } else if (isTRUE(cfg$show_nr_of_points)) {
        r[2] * (10^(max(0.5, diff(log10(c(r[1], r[2])))) * 0.15))
      } else {
        r[2]
      }
      c(r[1], upper)
    } else {
      span <- max(1e-6, diff(r))
      upper <- if (!is.null(bracket_info)) {
        bracket_info$top_limit
      } else if (isTRUE(cfg$show_nr_of_points)) {
        r[2] + span * 0.15
      } else {
        r[2]
      }
      lower <- if (isTRUE(cfg$show_nr_of_points) || !is.null(bracket_info)) r[1] - span * 0.04 else r[1]
      c(lower, upper)
    }
  }
  vals_lim <- if (!is.null(lims)) lims else shared_lim
  my_range <- switch(as.character(cfg$whisker_type), "0" = -1.5, "1" = 0, 5)
  par(las = if (isTRUE(cfg$xaxis_label_angle)) 2 else 1)

  if (cfg$plot_type == "0") { # Boxplot
    boxplot(
      plot_data_m,
      main = cfg$my_title, sub = cfg$my_subtitle,
      xlab = cfg$my_xlab, ylab = cfg$my_ylab,
      col = my_colours, horizontal = isTRUE(cfg$my_orientation),
      varwidth = isTRUE(cfg$my_varwidth), notch = isTRUE(cfg$my_notch),
      outline = !isTRUE(cfg$show_data_points),
      range = my_range, log = my_log,
      ylim = if (!isTRUE(cfg$my_orientation)) vals_lim else NULL,
      xlim = if (isTRUE(cfg$my_orientation)) vals_lim else NULL,
      las = if (isTRUE(cfg$xaxis_label_angle)) 2 else 1,
      frame.plot = FALSE,
      cex.main = cfg$cex_title / 10,
      cex.lab = cfg$cex_axislabel / 10,
      cex.axis = cfg$cex_axis / 10
    )
  } else if (cfg$other_plot_type == "0") { # Violin (+ optional nested box)
    if (length(not_plot_points) > 0) {
      vioplot(
        as.list(data.frame(plot_data_m, check.names = FALSE)),
        col = my_colours_2,
        horizontal = isTRUE(cfg$my_orientation),
        border = cfg$violin_border,
        cex.axis = cfg$cex_axis / 10,
        ylim = vals_lim,
        names = colnames(plot_data_m),
        log = my_log,
        drawRect = !isTRUE(cfg$violin_add_box)
      )
      if (isTRUE(cfg$violin_add_box)) {
        boxplot(
          plot_data_m,
          add = TRUE, axes = FALSE, outline = FALSE,
          boxwex = 0.18,
          col = if (isTRUE(unfilled_shapes)) NA else "white",
          border = "#0f172a",
          horizontal = isTRUE(cfg$my_orientation),
          range = my_range
        )
      }
    } else {
      plot(
        1, type = "n", axes = FALSE, xlab = "", ylab = "",
        xlim = if (isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
        ylim = if (!isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
        log = my_log
      )
      axis(if (isTRUE(cfg$my_orientation)) 1 else 2, cex.axis = cfg$cex_axis / 10)
      axis(if (isTRUE(cfg$my_orientation)) 2 else 1, at = seq_len(nr_of_samples), labels = colnames(plot_data), cex.axis = cfg$cex_axis / 10)
    }
    title(
      main = cfg$my_title, sub = cfg$my_subtitle,
      xlab = cfg$my_xlab, ylab = cfg$my_ylab,
      cex.main = cfg$cex_title / 10, cex.lab = cfg$cex_axislabel / 10
    )
  } else if (cfg$other_plot_type == "1") { # Bean plot
    my_beanplot_center <- if (cfg$bean_plot_median_mean == 0) "median" else "mean"
    bean_valid_idx <- not_plot_points[vapply(not_plot_points, function(i) {
      sum(!is.na(plot_data_m[[i]])) >= 2
    }, logical(1))]
    if (length(bean_valid_idx) > 0) {
      bean_df <- data.frame(plot_data_m[, bean_valid_idx, drop = FALSE], check.names = FALSE)
      has_constant <- any(vapply(bean_df, function(col) {
        vals <- na.omit(col)
        length(unique(vals)) < 2
      }, logical(1)))
      bean_bw <- if (has_constant) {
        if (isTRUE(cfg$log_scale)) 0.15 else max(0.2, diff(range(bean_df, na.rm = TRUE)) * 0.08)
      } else {
        "SJ-dpi"
      }
      run_bean <- function(bw_arg) {
        beanplot(
          bean_df,
          at = bean_valid_idx,
          bw = bw_arg,
          xlim = c(0.5, nr_of_samples + 0.5),
          ylim = vals_lim,
          col = bean_colours,
          horizontal = isTRUE(cfg$my_orientation),
          border = cfg$bean_border,
          what = c(1, 1, 1, as.logical(cfg$bean_plot_median_mean)),
          cex.axis = cfg$cex_axis / 10,
          overallline = my_beanplot_center,
          names = colnames(plot_data)[bean_valid_idx],
          frame.plot = FALSE,
          log = my_log
        )
      }
      tryCatch(
        run_bean(bean_bw),
        error = function(e) {
          fallback_bw <- if (isTRUE(cfg$log_scale)) 0.2 else max(0.2, diff(range(bean_df, na.rm = TRUE)) * 0.1)
          run_bean(fallback_bw)
        }
      )
      axis(
        if (isTRUE(cfg$my_orientation)) 2 else 1,
        at = seq_len(nr_of_samples),
        labels = colnames(plot_data),
        cex.axis = cfg$cex_axis / 10
      )
    } else {
      plot(
        1, type = "n", axes = FALSE, xlab = "", ylab = "",
        xlim = if (isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
        ylim = if (!isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
        log = my_log
      )
      axis(if (isTRUE(cfg$my_orientation)) 1 else 2, cex.axis = cfg$cex_axis / 10)
      axis(if (isTRUE(cfg$my_orientation)) 2 else 1, at = seq_len(nr_of_samples), labels = colnames(plot_data), cex.axis = cfg$cex_axis / 10)
    }
    title(
      main = cfg$my_title, sub = cfg$my_subtitle,
      xlab = cfg$my_xlab, ylab = cfg$my_ylab,
      cex.main = cfg$cex_title / 10, cex.lab = cfg$cex_axislabel / 10
    )
  } else { # Classic Raincloud plot
    plot(
      1, type = "n", axes = FALSE, xlab = "", ylab = "",
      xlim = if (isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
      ylim = if (!isTRUE(cfg$my_orientation)) vals_lim else c(0.5, nr_of_samples + 0.5),
      log = my_log
    )
    axis(if (isTRUE(cfg$my_orientation)) 1 else 2, cex.axis = cfg$cex_axis / 10)
    axis(if (isTRUE(cfg$my_orientation)) 2 else 1, at = seq_len(nr_of_samples), labels = colnames(plot_data), cex.axis = cfg$cex_axis / 10)
    for (i in not_plot_points) {
      vals <- na.omit(plot_data[[i]])
      if (isTRUE(cfg$log_scale)) vals <- vals[vals > 0]
      if (length(vals) >= 2) {
        if (isTRUE(cfg$log_scale)) {
          lv <- log10(vals)
          if (diff(range(lv)) <= 0) {
            y_pts <- 10^seq(lv[1] - 0.05, lv[1] + 0.05, length.out = 20)
            w_sc <- rep(0.22, 20)
          } else {
            d <- stats::density(lv, from = min(lv), to = max(lv))
            y_pts <- 10^d$x
            w_sc <- (d$y / max(d$y)) * 0.36
          }
        } else if (diff(range(vals)) <= 0) {
          pad <- max(abs(vals[1]) * 0.02, 0.1)
          y_pts <- seq(vals[1] - pad, vals[1] + pad, length.out = 20)
          w_sc <- rep(0.22, 20)
        } else {
          d <- stats::density(vals, from = min(vals), to = max(vals))
          y_pts <- d$x
          w_sc <- (d$y / max(d$y)) * 0.36
        }
        xs <- c(i + 0.08, i + 0.08 + w_sc, i + 0.08)
        ys <- c(y_pts[1], y_pts, y_pts[length(y_pts)])
        if (isTRUE(cfg$my_orientation)) {
          polygon(ys, xs, col = my_colours_2[i], border = cfg$violin_border)
        } else {
          polygon(xs, ys, col = my_colours_2[i], border = cfg$violin_border)
        }
      }
      if (length(vals) >= 1) {
        offs <- (((seq_along(vals) * 2654435761) %% 1000) / 1000 - 0.5) * 0.16
        if (isTRUE(cfg$my_orientation)) {
          points(vals, i - 0.24 + offs, col = point_c[i], pch = 16, cex = cfg$point_size / 10)
        } else {
          points(i - 0.24 + offs, vals, col = point_c[i], pch = 16, cex = cfg$point_size / 10)
        }
      }
    }
    if (length(not_plot_points) > 0) {
      boxplot(
        plot_data_m,
        add = TRUE, axes = FALSE, outline = FALSE,
        boxwex = 0.14,
        col = if (isTRUE(unfilled_shapes)) NA else "white",
        border = "#0f172a",
        horizontal = isTRUE(cfg$my_orientation),
        range = my_range
      )
    }
    title(
      main = cfg$my_title, sub = cfg$my_subtitle,
      xlab = cfg$my_xlab, ylab = cfg$my_ylab,
      cex.main = cfg$cex_title / 10, cex.lab = cfg$cex_axislabel / 10
    )
  }

  # Grid
  if (cfg$add_grid == 1) {
    grid()
  } else if (cfg$add_grid == 2) {
    grid(nx = NULL, ny = NA)
  } else if (cfg$add_grid == 3) {
    grid(nx = NA, ny = NULL)
  }

  # Reference lines
  if (nrow(ref_lines) > 0) {
    for (r_i in seq_len(nrow(ref_lines))) {
      rv <- ref_lines$value[r_i]
      rl <- ref_lines$label[r_i]
      if (!isTRUE(cfg$log_scale) || rv > 0) {
        if (isTRUE(cfg$my_orientation)) {
          abline(v = rv, lty = 2, col = "#dc2626", lwd = 1.2)
          if (nzchar(rl)) text(x = rv, y = nr_of_samples + 0.4, labels = rl, pos = 4, col = "#b91c1c", cex = 0.8)
        } else {
          abline(h = rv, lty = 2, col = "#dc2626", lwd = 1.2)
          if (nzchar(rl)) text(x = nr_of_samples + 0.4, y = rv, labels = rl, pos = 3, col = "#b91c1c", cex = 0.8, adj = 1)
        }
      }
    }
  }

  # Paired connecting lines
  if (isTRUE(cfg$paired_lines) && nr_of_samples >= 2) {
    line_col <- rgb(100, 116, 139, alpha = 95, maxColorValue = 255)
    for (r in seq_len(nrow(plot_data))) {
      for (c_i in seq_len(nr_of_samples - 1)) {
        v1 <- plot_data[r, c_i]
        v2 <- plot_data[r, c_i + 1]
        if (is.finite(v1) && is.finite(v2)) {
          if (isTRUE(cfg$my_orientation)) {
            segments(v1, c_i, v2, c_i + 1, col = line_col, lwd = 0.9)
          } else {
            segments(c_i, v1, c_i + 1, v2, col = line_col, lwd = 0.9)
          }
        }
      }
    }
  }

  # Means & CIs
  if (isTRUE(cfg$add_means) && cfg$plot_type == "0") {
    boxplot_means <- colMeans(plot_data, na.rm = TRUE)
    if (isTRUE(cfg$my_orientation)) {
      points(boxplot_means, seq_along(boxplot_means), pch = 18, col = "red", cex = 1.4)
    } else {
      points(seq_along(boxplot_means), boxplot_means, pch = 18, col = "red", cex = 1.4)
    }
    if (isTRUE(cfg$add_mean_ci)) {
      for (i in seq_along(plot_data)) {
        my_sample <- na.omit(plot_data[[i]])
        n <- length(my_sample)
        if (n > 1) {
          standard_error <- sd(my_sample) / sqrt(n)
          t_value <- qt((1 + as.numeric(cfg$mean_ci) / 100) / 2, df = n - 1)
          margin_error <- t_value * standard_error
          lower_ci <- boxplot_means[i] - margin_error
          if (isTRUE(cfg$log_scale) && (!is.finite(lower_ci) || lower_ci <= 0)) {
            lower_ci <- min_pos * 0.5
          }
          upper_ci <- boxplot_means[i] + margin_error
          if (isTRUE(cfg$my_orientation)) {
            lines(c(lower_ci, upper_ci), c(i, i), col = "red", lwd = 2)
            lines(c(lower_ci, lower_ci), c(i - 0.1, i + 0.1), col = "red", lwd = 2)
            lines(c(upper_ci, upper_ci), c(i - 0.1, i + 0.1), col = "red", lwd = 2)
          } else {
            lines(c(i, i), c(lower_ci, upper_ci), col = "red", lwd = 2)
            lines(c(i - 0.1, i + 0.1), c(lower_ci, lower_ci), col = "red", lwd = 2)
            lines(c(i - 0.1, i + 0.1), c(upper_ci, upper_ci), col = "red", lwd = 2)
          }
        }
      }
    }
  }

  # Sample counts
  if (isTRUE(cfg$show_nr_of_points)) {
    nr_points <- bp_stats$n
    if (isTRUE(cfg$my_orientation)) {
      pos_x <- if (isTRUE(cfg$log_scale)) 10^par("usr")[2] else par("usr")[2]
      text(x = pos_x, y = seq_along(nr_points), labels = paste0("n=", nr_points), pos = 2, cex = 0.85, col = "#475569")
    } else {
      pos_y <- if (isTRUE(cfg$log_scale)) 10^par("usr")[4] else par("usr")[4]
      text(x = seq_along(nr_points), y = pos_y, labels = paste0("n=", nr_points), pos = 1, cex = 0.85, col = "#475569")
    }
  }

  # Pairwise significance brackets in Classic R
  if (!is.null(bracket_info) && nrow(bracket_info$brackets) > 0) {
    bk <- bracket_info$brackets
    for (b_i in seq_len(nrow(bk))) {
      x1 <- bk$Index1[b_i]
      x2 <- bk$Index2[b_i]
      yl <- bk$y_line[b_i]
      yt <- bk$y_tip[b_i]
      y_txt <- bk$y_text[b_i]
      lbl <- bk$display_label[b_i]
      if (isTRUE(cfg$my_orientation)) {
        segments(yl, x1, yl, x2, col = "#1e293b", lwd = 1.2)
        segments(yt, x1, yl, x1, col = "#1e293b", lwd = 1.2)
        segments(yt, x2, yl, x2, col = "#1e293b", lwd = 1.2)
        text(x = y_txt, y = (x1 + x2) / 2, labels = lbl, col = "#0f172a", cex = 0.9, font = 2, pos = 4)
      } else {
        segments(x1, yl, x2, yl, col = "#1e293b", lwd = 1.2)
        segments(x1, yt, x1, yl, col = "#1e293b", lwd = 1.2)
        segments(x2, yt, x2, yl, col = "#1e293b", lwd = 1.2)
        text(x = (x1 + x2) / 2, y = y_txt, labels = lbl, col = "#0f172a", cex = 0.9, font = 2, pos = 3)
      }
    }
  }

  # Raw data points overlay (or small-n fallback points)
  is_raincloud <- (cfg$plot_type == "1" && cfg$other_plot_type == "2")
  if ((isTRUE(cfg$show_data_points) && !is_raincloud) || length(plot_points) > 0) {
    plot_data_pts <- plot_data
    if ((!isTRUE(cfg$show_data_points) || is_raincloud) && length(plot_points) > 0) {
      plot_data_pts[, not_plot_points] <- NA_real_
    }
    if (cfg$datapoint_type == 1) {
      beeswarm(
        plot_data_pts, add = TRUE, col = point_c,
        horizontal = isTRUE(cfg$my_orientation),
        cex = cfg$point_size / 10, pch = 16
      )
    } else {
      jittered_points(
        plot_data_pts,
        my_horizontal = isTRUE(cfg$my_orientation),
        point_type = cfg$datapoint_type,
        point_colors = point_colors,
        point_transparency = cfg$point_transparency,
        point_size = cfg$point_size / 10
      )
    }
  }
  invisible(NULL)
}
