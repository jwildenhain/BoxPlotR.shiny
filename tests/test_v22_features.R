library(testthat)
library(shiny)
library(ggplot2)
library(RColorBrewer)
library(beeswarm)
library(vioplot)
library(beanplot)
library(readxl)
library(sm)

test_file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
test_root <- if (length(test_file_arg)) {
  file.path(dirname(normalizePath(sub("^--file=", "", test_file_arg[[1]]))), "..")
} else {
  ".."
}

source(file.path(test_root, "BoxPlotR_data.R"))
source(file.path(test_root, "MyVioplot.R"))
source(file.path(test_root, "boxplot_stats_Function.R"))
source(file.path(test_root, "BoxPlotR_functions.R"))
source(file.path(test_root, "BoxPlotR_stats.R"))
source(file.path(test_root, "BoxPlotR_plot.R"))

context("BoxPlotR v2.2 Operational Qualification Tests")

test_that("delimiter auto-detection identifies tab, comma, and semicolon pasted tables", {
  expect_equal(boxplotr_detect_sep("A\tB\tC\n1\t2\t3\n4\t5\t6"), "\t")
  expect_equal(boxplotr_detect_sep("A,B,C\n1,2,3\n4,5,6"), ",")
  expect_equal(boxplotr_detect_sep("A;B;C\n1;2;3\n4;5;6"), ";")
})

test_that("long-format tidy conversion handles groups, unequal sizes, subgroups, and errors", {
  df_long <- data.frame(
    Condition = c("Ctrl", "Ctrl", "Ctrl", "Drug", "Drug"),
    Measurement = c(10, 12, 14, 20, 24),
    Batch = c("B1", "B2", "B1", "B1", "B2"),
    stringsAsFactors = FALSE
  )
  wide <- boxplotr_long_to_wide(df_long, "Condition", "Measurement")
  expect_equal(colnames(wide), c("Ctrl", "Drug"))
  expect_equal(nrow(wide), 3)
  expect_true(is.na(wide$Drug[3]))
  expect_equal(mean(wide$Drug, na.rm = TRUE), 22)

  wide_sub <- boxplotr_long_to_wide(df_long, "Condition", "Measurement", subgroup_col = "Batch")
  expect_equal(colnames(wide_sub), c("Ctrl | B1", "Ctrl | B2", "Drug | B1", "Drug | B2"))
  expect_false(is.null(attr(wide_sub, "subgroup_meta")))

  bad_long <- data.frame(G = c("A", "B"), V = c("1", "oops"), stringsAsFactors = FALSE)
  expect_error(boxplotr_long_to_wide(bad_long, "G", "V"), "Non-numeric")
})

test_that("Excel sheet enumeration and reading work cleanly", {
  xlsx_path <- file.path(test_root, "Boxplot_testData3.xlsx")
  sheets <- boxplotr_read_excel_sheets(xlsx_path)
  expect_true(length(sheets) >= 1)
  df <- boxplotr_read_excel(xlsx_path, sheet = sheets[1])
  expect_true(is.data.frame(df) && ncol(df) >= 2 && nrow(df) >= 2)
})

test_that("group subsetting and ordering modes work accurately", {
  d <- data.frame(
    Mid = c(10, 11, 12),
    High = c(30, 31, 32),
    Low = c(1, 2, 3),
    check.names = FALSE
  )
  expect_equal(colnames(boxplotr_apply_groups(d, order_mode = "median_asc")), c("Low", "Mid", "High"))
  expect_equal(colnames(boxplotr_apply_groups(d, order_mode = "median_desc")), c("High", "Mid", "Low"))
  expect_equal(colnames(boxplotr_apply_groups(d, order_mode = "mean_asc")), c("Low", "Mid", "High"))
  expect_equal(colnames(boxplotr_apply_groups(d, order_mode = "alpha_asc")), c("High", "Low", "Mid"))
  expect_equal(colnames(boxplotr_apply_groups(d, order_mode = "alpha_desc")), c("Mid", "Low", "High"))
  expect_equal(colnames(boxplotr_apply_groups(d, selected_groups = c("High", "Low"), order_mode = "custom", custom_order = c("High", "Low"))), c("High", "Low"))
})

test_that("colorblind-safe palettes and colour recycling never produce NAs", {
  for (pal in c("okabe_ito", "viridis", "paul_tol_bright", "paul_tol_muted", "brewer_set2", "brewer_dark2", "brewer_paired", "grayscale")) {
    cols <- boxplotr_palette_colors(pal, 12)
    expect_equal(length(cols), 12)
    expect_false(any(is.na(cols)))
  }
  recycled <- boxplotr_parse_colours("red, blue", n = 5)
  expect_equal(recycled, c("red", "blue", "red", "blue", "red"))
})

test_that("expanded summary statistics and pairwise significance tests match base R stats", {
  d <- data.frame(
    Ctrl = c(1, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6),
    Low  = c(3, 4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5, 8),
    High = c(15, 16, 17, 18, 19, 20, 21, 22, 23, 50)
  )
  bp <- boxplot(d, range = -1.5, plot = FALSE)
  mat <- boxplotr_summary_stats(d, bp, add_means = TRUE, ci_level = 95, expanded = TRUE)
  expect_true(all(c("Median", "Mean", "Min", "Max", "IQR", "SD", "SEM", "Outliers (n)", "Mean CI lower (95%)", "Mean CI upper (95%)") %in% rownames(mat)))
  expect_equal(unname(mat["Outliers (n)", "High"]), 1)

  pw_w <- boxplotr_pairwise_tests(d, method = "wilcox", p_adjust = "BH", paired = FALSE)
  expect_false(is.null(pw_w$omnibus))
  expect_equal(pw_w$omnibus$method, "Kruskal-Wallis")
  expect_lt(pw_w$omnibus$p_value, 0.001)
  expect_equal(nrow(pw_w$pairwise), 3)
  expected_p <- suppressWarnings(wilcox.test(d$Ctrl, d$High, exact = FALSE)$p.value)
  row_ch <- pw_w$pairwise[pw_w$pairwise$Group1 == "Ctrl" & pw_w$pairwise$Group2 == "High", ]
  expect_equal(row_ch$p_raw, expected_p, tolerance = 1e-12)
  expect_true(row_ch$Significance %in% c("***", "****", "**", "*"))

  pw_t <- boxplotr_pairwise_tests(d, method = "t_test", p_adjust = "bonferroni", paired = TRUE)
  expect_equal(pw_t$omnibus$method, "Repeated-measures ANOVA")
  expect_equal(unique(pw_t$pairwise$Test), "Paired t-test")

  pw_wp <- boxplotr_pairwise_tests(d, method = "wilcox", p_adjust = "holm", paired = TRUE)
  expect_equal(pw_wp$omnibus$method, "Friedman (paired)")
  expect_equal(pw_wp$omnibus$p_value, unname(stats::friedman.test(as.matrix(d))$p.value), tolerance = 1e-12)
  expect_equal(unique(pw_wp$pairwise$Test), "Wilcoxon signed-rank")

  # Verify all 4 p-adjustment methods match stats::pairwise.wilcox.test & stats::pairwise.t.test
  df_l <- data.frame(Value = unlist(d, use.names = FALSE), Group = factor(rep(colnames(d), each = nrow(d)), levels = colnames(d)))
  for (adj in c("BH", "holm", "bonferroni", "none")) {
    pw_check <- boxplotr_pairwise_tests(d, method = "wilcox", p_adjust = adj, paired = FALSE)
    ref_mat <- suppressWarnings(stats::pairwise.wilcox.test(df_l$Value, df_l$Group, p.adjust.method = adj, exact = FALSE))$p.value
    for (r in seq_len(nrow(pw_check$pairwise))) {
      expect_equal(pw_check$pairwise$p_adj[r], ref_mat[pw_check$pairwise$Group2[r], pw_check$pairwise$Group1[r]], tolerance = 1e-12)
    }
    pt_check <- boxplotr_pairwise_tests(d, method = "t_test", p_adjust = adj, paired = FALSE)
    ref_tmat <- stats::pairwise.t.test(df_l$Value, df_l$Group, p.adjust.method = adj, pool.sd = FALSE)$p.value
    for (r in seq_len(nrow(pt_check$pairwise))) {
      expect_equal(pt_check$pairwise$p_adj[r], ref_tmat[pt_check$pairwise$Group2[r], pt_check$pairwise$Group1[r]], tolerance = 1e-12)
    }
  }
})

test_that("reference line parser handles labelled and unlabelled values", {
  rl <- boxplotr_parse_ref_lines("0:Baseline, 50:LOD\n100")
  expect_equal(rl$value, c(0, 50, 100))
  expect_equal(rl$label, c("Baseline", "LOD", ""))
})

test_that("figure legend uses red diamonds and reflects notches, points, log scale, and p-values", {
  d <- data.frame(A = c(1, 2, 3, 4, 5, 6), B = c(10, 11, 12, 13, 14, 15))
  bp <- boxplot(d, range = -1.5, plot = FALSE)
  pw <- boxplotr_pairwise_tests(d, method = "wilcox", p_adjust = "BH")
  fl <- boxplotr_figure_legend(
    stats = bp, plot_type = "0", whisker_type = 0,
    add_means = TRUE, add_mean_ci = TRUE, mean_ci_val = 95,
    my_varwidth = TRUE, my_notch = TRUE, show_data_points = TRUE,
    datapoint_type = 2, log_scale = TRUE, paired_lines = TRUE,
    ref_lines = boxplotr_parse_ref_lines("5:Ref"),
    pw_tests = pw, show_sig = TRUE
  )
  expect_false(grepl("crosses", fl, ignore.case = TRUE))
  expect_true(grepl("red diamonds", fl))
  expect_true(grepl("notches", fl))
  expect_true(grepl("jittered points", fl))
  expect_true(grepl("paired observations", fl))
  expect_true(grepl("log10 scale", fl))
  expect_true(grepl("Mann-Whitney U", fl))
})

test_that("v2.1 parity fixes work in ggplot2 (varwidth, rotate labels, min-n fallback, negative n=, multi pointColors)", {
  d <- data.frame(
    Small = c(-50, -45, -40, rep(NA, 37)),
    Large = seq(-30, -10, length.out = 40)
  )
  bp <- boxplot(d, range = -1.5, plot = FALSE)
  cfg <- list(
    plot_engine = "ggplot", plot_type = "0", other_plot_type = "0",
    violin_add_box = FALSE, bean_plot_median_mean = 0, whisker_type = 0,
    my_varwidth = TRUE, my_notch = FALSE, show_data_points = TRUE,
    datapoint_type = 2, add_means = TRUE, add_mean_ci = TRUE, mean_ci = 95,
    log_scale = FALSE, my_orientation = FALSE, add_grid = 0,
    show_nr_of_points = TRUE, style_guide = "nature", color_palette = "okabe_ito",
    plot_data_points = FALSE, nr_of_data_points = 5, xaxis_label_angle = TRUE,
    paired_lines = FALSE, ref_lines_val = "-25:Cutoff", show_sig = FALSE,
    sig_label_type = "stars", sig_only_significant = TRUE,
    cex_title = 14, cex_axislabel = 12, cex_axis = 10,
    my_title = "Parity Test", my_subtitle = "Sub", my_xlab = "G", my_ylab = "Y",
    ylimit_val = "", xlimit_val = "",
    my_colours_val = "grey", my_other_colours_val = "grey",
    point_colors_val = "#111111, #cc0000", violin_border = "grey", bean_border = "grey",
    point_transparency = 40, point_size = 10
  )
  pdf(file = NULL)
  on.exit(dev.off(), add = TRUE)
  p <- boxplotr_render_plot(d, cfg, bp_stats = bp)
  expect_s3_class(p, "ggplot")
  expect_equal(p$theme$axis.text.x$angle, 45)

  built <- ggplot_build(p)
  # Find boxplot layer (has lower/upper/xmin/xmax)
  bp_layer <- Filter(function(df) all(c("lower", "upper", "xmin", "xmax") %in% names(df)), built$data)[[1]]
  widths <- bp_layer$xmax - bp_layer$xmin
  expect_gt(widths[2], widths[1] * 2.5) # sqrt(40)/sqrt(3) ~ 3.65

  # Verify n= label on all-negative data sits ABOVE max(d) = -10
  text_layers <- Filter(function(df) "label" %in% names(df) && any(grepl("^n=", df$label)), built$data)
  expect_true(length(text_layers) >= 1)
  expect_true(all(text_layers[[1]]$y > max(d, na.rm = TRUE)))

  # Minimum-n fallback in ggplot2: Small (n=3 < 5) should have no box
  cfg$plot_data_points <- TRUE
  cfg$nr_of_data_points <- 5
  p_min <- boxplotr_render_plot(d, cfg, bp_stats = bp)
  built_min <- ggplot_build(p_min)
  bp_layer_min <- Filter(function(df) all(c("lower", "upper") %in% names(df)), built_min$data)[[1]]
  expect_equal(nrow(bp_layer_min), 1)
})

test_that("all plot types (boxplot, violin+box, beanplot, raincloud) and overlays render in both engines", {
  d <- data.frame(
    Ctrl = c(10, 12, 13, 14, 15, 16, 18, 20),
    Mid  = c(15, 17, 19, 20, 21, 22, 24, 26),
    High = c(40, 42, 44, 46, 48, 50, 52, 95)
  )
  bp <- boxplot(d, range = -1.5, plot = FALSE)
  pw <- boxplotr_pairwise_tests(d, method = "wilcox", p_adjust = "BH")

  combos <- list(
    list(pt = "0", opt = "0", vab = FALSE),
    list(pt = "1", opt = "0", vab = TRUE),
    list(pt = "1", opt = "1", vab = FALSE),
    list(pt = "1", opt = "2", vab = FALSE)
  )

  for (eng in c("ggplot", "classic")) {
    for (orient in c(FALSE, TRUE)) {
      for (cmb in combos) {
        cfg <- list(
          plot_engine = eng, plot_type = cmb$pt, other_plot_type = cmb$opt,
          violin_add_box = cmb$vab, bean_plot_median_mean = 0, whisker_type = 0,
          my_varwidth = TRUE, my_notch = FALSE, show_data_points = TRUE,
          datapoint_type = 2, add_means = TRUE, add_mean_ci = TRUE, mean_ci = 95,
          log_scale = FALSE, my_orientation = orient, add_grid = 3,
          show_nr_of_points = TRUE, style_guide = "economist", color_palette = "okabe_ito",
          plot_data_points = FALSE, nr_of_data_points = 5, xaxis_label_angle = TRUE,
          paired_lines = TRUE, ref_lines_val = "25:Threshold", show_sig = TRUE,
          sig_label_type = "stars", sig_only_significant = TRUE,
          cex_title = 14, cex_axislabel = 12, cex_axis = 10,
          my_title = "Matrix", my_subtitle = "OQ", my_xlab = "X", my_ylab = "Y",
          ylimit_val = "", xlimit_val = "",
          my_colours_val = "#0072B2, #E69F00", my_other_colours_val = "#0072B2, #E69F00",
          point_colors_val = "#111111, #cc0000", violin_border = "black", bean_border = "black",
          point_transparency = 35, point_size = 10
        )
        tmp_pdf <- tempfile(fileext = ".pdf")
        grDevices::cairo_pdf(tmp_pdf, width = 7, height = 5, bg = "transparent")
        boxplotr_render_plot(d, cfg, bp_stats = bp, pw_tests = pw, transparent_background = TRUE, unfilled_shapes = TRUE)
        dev.off()
        expect_true(file.exists(tmp_pdf) && file.info(tmp_pdf)$size > 500)
        unlink(tmp_pdf)
      }
    }
  }
})

test_that("hover inspector identifies group summary and outliers accurately", {
  d <- data.frame(A = c(1, 2, 3, 4, 5, 6, 100), B = c(10, 11, 12, 13, 14, 15, 16))
  bp <- boxplot(d, range = -1.5, plot = FALSE)
  info_out <- boxplotr_hover_info(d, bp, list(x = 1.05, y = 99), orientation = FALSE)
  expect_equal(info_out$group, "A")
  expect_equal(info_out$nearest_value, 100)
  expect_equal(info_out$nearest_row, 7)
  expect_true(info_out$is_outlier)

  info_in <- boxplotr_hover_info(d, bp, list(x = 13.1, y = 2.0), orientation = TRUE)
  expect_equal(info_in$group, "B")
  expect_equal(info_in$nearest_value, 13)
  expect_false(info_in$is_outlier)
})

test_that("reproducible R script export executes cleanly in a child R process", {
  d <- data.frame(Ctrl = c(1, 2, 3, 4, 5), Drug = c(6, 7, 8, 9, 10))
  cfg <- list(
    plot_type = "0", other_plot_type = "0", whisker_type = 0,
    my_varwidth = TRUE, my_notch = FALSE, show_data_points = TRUE,
    datapoint_type = 2, point_transparency = 40, point_size = 10,
    add_means = TRUE, paired_lines = TRUE, log_scale = FALSE,
    my_orientation = FALSE, xaxis_label_angle = TRUE,
    violin_border = "grey", bean_border = "grey", violin_add_box = FALSE,
    bean_plot_median_mean = 0,
    my_title = "Repro", my_subtitle = "Test", my_xlab = "G", my_ylab = "Val",
    plot_colours = c("#E69F00", "#56B4E9"), point_colors = c("#000000", "#000000"),
    ref_lines = boxplotr_parse_ref_lines("5:Mid"),
    transparent_background = FALSE, unfilled_shapes = FALSE
  )
  script_txt <- boxplotr_generate_r_script(d, cfg)
  tmp_r <- tempfile(fileext = ".R")
  tmp_out <- tempfile(fileext = ".pdf")
  writeLines(c(sprintf("pdf(%s)", deparse(tmp_out)), script_txt, "dev.off()"), tmp_r)
  status <- system2("Rscript", tmp_r, stdout = FALSE, stderr = FALSE)
  expect_equal(status, 0)
  expect_true(file.exists(tmp_out) && file.info(tmp_out)$size > 500)
  unlink(c(tmp_r, tmp_out))
})

test_that("JSON preset serialization round-trips safely and rejects malformed JSON", {
  preset_str <- boxplotr_export_preset(list(plotEngine = "ggplot", colorPalette = "okabe_ito", showSig = TRUE, unknownField = "drop_me"))
  parsed <- boxplotr_parse_preset(preset_str)
  expect_equal(parsed$plotEngine, "ggplot")
  expect_equal(parsed$colorPalette, "okabe_ito")
  expect_true(parsed$showSig)
  expect_null(parsed$unknownField)
  expect_error(boxplotr_parse_preset("{not valid json"), "Invalid JSON")
})

test_that("full Shiny server exercises v2.2 features and all download handlers", {
  withr::with_dir(test_root, {
    server <- source("server.R")$value
    inputs <- jsonlite::fromJSON("tests/fixtures/default_inputs.json", simplifyVector = FALSE)
    inputs$pointSize <- 10
    inputs$pointTransparency <- 50
    shiny::testServer(server, {
      do.call(session$setInputs, inputs)
      # Switch to tidy long format sample 4 + raincloud + significance + Okabe-Ito
      session$setInputs(
        dataInput = "1", sampleData = "4", dataFormat = "long",
        longGroupCol = "Condition", longValueCol = "Response", longSubgroupCol = "none",
        groupOrder = "median_asc", plotEngine = "ggplot",
        plotType = "1", otherPlotType = "2", colorPalette = "okabe_ito",
        showSig = TRUE, sigTest = "wilcox", sigAdjust = "BH",
        sigLabelType = "stars", sigOnlySignificant = TRUE,
        expandedStats = TRUE, exportDpi = 150, sizePreset = "nature_single",
        plot_hover = list(x = 1.0, y = 10.2)
      )
      expect_true(!is.null(output$boxPlot$src))
      expect_true(grepl("SD", output$boxplotStatsTable, fixed = TRUE))
      expect_true(grepl("Kruskal-Wallis", paste(output$pairwiseStatsCard$html, collapse = " "), fixed = TRUE))
      expect_true(grepl("Vehicle", paste(output$hoverInfoCard$html, collapse = " "), fixed = TRUE))
      expect_true(grepl("Raincloud", output$FigureLegend, fixed = TRUE))

      # Verify download handlers produce valid files
      png_path <- output$downloadPlotPNG
      expect_true(file.exists(png_path))
      expect_equal(readBin(png_path, "raw", 4), as.raw(c(0x89, 0x50, 0x4e, 0x47)))

      tiff_path <- output$downloadPlotTIFF
      expect_true(file.exists(tiff_path) && file.info(tiff_path)$size > 500)

      pdf_path <- output$downloadPlotPDF
      expect_true(startsWith(rawToChar(readBin(pdf_path, "raw", 4)), "%PDF"))

      svg_path <- output$downloadPlotSVG
      expect_true(grepl("<svg", paste(readLines(svg_path, warn = FALSE), collapse = ""), fixed = TRUE))

      r_path <- output$downloadRScript
      expect_true(grepl("library\\(ggplot2\\)", paste(readLines(r_path, warn = FALSE), collapse = "\n")))

      stats_csv <- output$downloadStatsCSV
      expect_true(grepl("Median", paste(readLines(stats_csv, warn = FALSE), collapse = "\n"), fixed = TRUE))

      pw_csv <- output$downloadPairwiseCSV
      expect_true(grepl("p_adj", paste(readLines(pw_csv, warn = FALSE), collapse = "\n"), fixed = TRUE))

      preset_json <- output$downloadPresetJSON
      parsed_preset <- jsonlite::fromJSON(paste(readLines(preset_json, warn = FALSE), collapse = "\n"))
      expect_equal(parsed_preset$colorPalette, "okabe_ito")
    })
  })
})

test_that("exhaustive log-scale and settings permutation matrix passes across both engines and edge datasets", {
  d_pos <- as.data.frame(readxl::read_excel(file.path(test_root, "Boxplot_testData3.xlsx")), check.names = FALSE)
  d_neg <- read.table(file.path(test_root, "Boxplot_testData2.csv"), sep = ",", header = TRUE, fill = TRUE, check.names = FALSE)
  d_const <- data.frame(Const = c(5, 5, 5, 5, 5), Norm = c(1, 2, 3, 4, 5))
  d_one <- data.frame(OnlyOne = c(2, 4, 8, 16, 32, 64))
  d_small <- data.frame(Tiny = c(10, 20, 30, NA, NA, NA), Big = c(5, 15, 25, 35, 45, 55))
  d_allneg <- data.frame(NegA = c(-10, -20, -30, -40), NegB = c(-5, -15, -25, -35))

  make_cfg <- function(...) {
    base <- list(
      plot_engine = "ggplot", plot_type = "0", other_plot_type = "0",
      violin_add_box = FALSE, bean_plot_median_mean = 0, whisker_type = 0,
      my_varwidth = FALSE, my_notch = FALSE, show_data_points = FALSE,
      datapoint_type = 0, add_means = FALSE, add_mean_ci = FALSE, mean_ci = 95,
      log_scale = TRUE, my_orientation = FALSE, add_grid = 1,
      show_nr_of_points = TRUE, style_guide = "none", color_palette = "okabe_ito",
      plot_data_points = FALSE, nr_of_data_points = 5, xaxis_label_angle = TRUE,
      paired_lines = TRUE, ref_lines_val = "0:Zero, 10:Ten", show_sig = TRUE,
      sig_label_type = "stars", sig_only_significant = FALSE,
      cex_title = 14, cex_axislabel = 12, cex_axis = 10,
      my_title = "Log Matrix", my_subtitle = "Permutations", my_xlab = "X", my_ylab = "Y",
      ylimit_val = "", xlimit_val = "",
      my_colours_val = "light grey, white", my_other_colours_val = "light grey, white",
      point_colors_val = "black, red", violin_border = "grey", bean_border = "grey",
      point_transparency = 50, point_size = 10
    )
    ov <- list(...)
    for (nm in names(ov)) base[[nm]] <- ov[[nm]]
    base
  }

  run_case <- function(data, cfg) {
    tmp <- tempfile(fileext = ".pdf")
    on.exit(unlink(tmp), add = TRUE)
    grDevices::cairo_pdf(tmp, width = 7, height = 5)
    on.exit(dev.off(), add = TRUE)
    rng <- switch(as.character(cfg$whisker_type), "0" = -1.5, "1" = 0, 5)
    bp <- boxplot(data, na.rm = TRUE, range = rng, plot = FALSE)
    pw <- if (isTRUE(cfg$show_sig)) boxplotr_pairwise_tests(data, method = "wilcox", p_adjust = "BH") else NULL
    boxplotr_render_plot(data, cfg, bp_stats = bp, pw_tests = pw)
    TRUE
  }

  # 1. Multi-order-of-magnitude log_scale=TRUE matrix:
  # 2 engines x 2 orientations x 5 plot modes x 3 whisker definitions x 3 point types = 180 cases
  count <- 0L
  for (eng in c("ggplot", "classic")) {
    for (orient in c(FALSE, TRUE)) {
      for (pt_case in list(
        list(pt = "0", opt = "0", vab = FALSE),
        list(pt = "1", opt = "0", vab = FALSE),
        list(pt = "1", opt = "0", vab = TRUE),
        list(pt = "1", opt = "1", vab = FALSE),
        list(pt = "1", opt = "2", vab = FALSE)
      )) {
        for (wt in c(0, 1, 2)) {
          for (dp in c(0, 1, 2)) {
            cfg <- make_cfg(
              plot_engine = eng, my_orientation = orient,
              plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab,
              whisker_type = wt, my_notch = TRUE, my_varwidth = TRUE,
              show_data_points = TRUE, datapoint_type = dp,
              add_means = TRUE, add_mean_ci = TRUE, log_scale = TRUE
            )
            expect_true(run_case(d_pos, cfg))
            count <- count + 1L
          }
        }
      }
    }
  }
  expect_equal(count, 180L)

  # 2. Style guides + custom limits (including non-positive lower limit clamped on log scale)
  for (eng in c("ggplot", "classic")) {
    for (sg in c("none", "nature", "science", "economist", "ft")) {
      expect_true(run_case(d_pos, make_cfg(plot_engine = eng, style_guide = sg, ylimit_val = "0,100000", log_scale = TRUE)))
      expect_true(run_case(d_pos, make_cfg(plot_engine = eng, style_guide = sg, my_orientation = TRUE, xlimit_val = "-5,100000", log_scale = TRUE)))
    }
  }

  # 3. Edge datasets on linear AND log scale across all plot types & both engines
  for (eng in c("ggplot", "classic")) {
    for (ls in c(FALSE, TRUE)) {
      for (pt_case in list(
        list(pt = "0", opt = "0", vab = FALSE),
        list(pt = "1", opt = "0", vab = TRUE),
        list(pt = "1", opt = "1", vab = FALSE),
        list(pt = "1", opt = "2", vab = FALSE)
      )) {
        neg_cfg <- make_cfg(plot_engine = eng, log_scale = ls, plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab, my_notch = TRUE, add_means = TRUE, add_mean_ci = TRUE, show_data_points = TRUE, datapoint_type = 1)
        if (ls) {
          expect_error(run_case(d_neg, neg_cfg), "strictly positive", class = "boxplotr_input_error")
        } else {
          expect_true(run_case(d_neg, neg_cfg))
        }
        expect_true(run_case(d_const, make_cfg(plot_engine = eng, log_scale = ls, plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab, my_notch = TRUE, add_means = TRUE, add_mean_ci = TRUE)))
        expect_true(run_case(d_one, make_cfg(plot_engine = eng, log_scale = ls, plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab, my_notch = TRUE, add_means = TRUE, add_mean_ci = TRUE)))
        expect_true(run_case(d_small, make_cfg(plot_engine = eng, log_scale = ls, plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab, plot_data_points = TRUE, nr_of_data_points = 5)))
        expect_true(run_case(d_small[, 1, drop = FALSE], make_cfg(plot_engine = eng, log_scale = ls, plot_type = pt_case$pt, other_plot_type = pt_case$opt, violin_add_box = pt_case$vab, plot_data_points = TRUE, nr_of_data_points = 5)))
      }
    }
    # All-negative data with log_scale=TRUE must fail cleanly with boxplotr_input_error
    expect_error(
      run_case(d_allneg, make_cfg(plot_engine = eng, log_scale = TRUE)),
      "strictly positive",
      class = "boxplotr_input_error"
    )
  }
})

test_that("long-format numeric text accepts missing values without masking invalid text", {
  d <- data.frame(G = c("A", "A", "A", "B", "B", "B"),
                  V = c("1", NA_character_, "", "2", "NA", " 3 "))
  wide <- boxplotr_long_to_wide(d, "G", "V")
  expect_equal(wide$A, c(1, NA_real_, NA_real_))
  expect_equal(wide$B, c(2, NA_real_, 3))
  d$V[2] <- "invalid"
  expect_error(boxplotr_long_to_wide(d, "G", "V"), "Non-numeric", class = "boxplotr_input_error")
})

test_that("subgroup identities do not depend on display label separators", {
  d <- data.frame(G = c("A | B", "A", "A | B", "A"),
                  S = c("C", "B | C", "C", "B | C"), V = c(1, 100, 2, 200))
  wide <- boxplotr_long_to_wide(d, "G", "V", "S")
  expect_equal(ncol(wide), 2)
  expect_equal(wide[[1]], c(1, 2))
  expect_equal(wide[[2]], c(100, 200))
  expect_equal(anyDuplicated(names(wide)), 0L)
  meta <- attr(wide, "subgroup_meta")
  expect_equal(meta$Column, names(wide))
  expect_equal(meta$Group, c("A | B", "A"))
  expect_equal(meta$Subgroup, c("C", "B | C"))
})

test_that("normalized group limits cover wide, long and subgroup inputs", {
  d <- data.frame(G = paste0("G", seq_len(100)), V = seq_len(100))
  expect_equal(ncol(boxplotr_long_to_wide(d, "G", "V")), 100)
  too_many <- rbind(d, data.frame(G = "G101", V = 101))
  expect_error(boxplotr_long_to_wide(too_many, "G", "V"), "100 groups", class = "boxplotr_input_error")
  too_many$S <- too_many$G
  too_many$G <- "one group"
  expect_error(boxplotr_long_to_wide(too_many, "G", "V", "S"), "100 groups", class = "boxplotr_input_error")
  expect_error(boxplotr_numeric_data(as.data.frame(matrix(1, nrow = 2, ncol = 101))), "100 groups")
})

test_that("log scale rejects nonpositive observations rather than changing sample statistics", {
  for (eng in c("classic", "ggplot")) {
    for (bad in c(-100, 0)) {
      d <- data.frame(A = c(bad, 1, 3), B = c(10, 20, 30))
      bp <- boxplot(d, plot = FALSE)
      expect_equal(bp$n[1], 3)
      expect_error(boxplotr_render_plot(d, list(plot_engine = eng, log_scale = TRUE, whisker_type = 0), bp),
                   "strictly positive", class = "boxplotr_input_error")
      expect_equal(d$A, c(bad, 1, 3))
    }
  }
})
