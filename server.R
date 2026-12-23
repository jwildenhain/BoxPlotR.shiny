options(shiny.maxRequestSize = 200 * 1024^2)
# Shiny's default is FALSE, which returns raw R error text to the browser.
# Full traces remain available in the app log under /var/log/shiny-server/.
options(shiny.sanitize.errors = TRUE)

suppressPackageStartupMessages({
  library(RColorBrewer)
  library(beeswarm)
  library(vioplot)
  library(beanplot)
  library(readxl)
  library(ggplot2)
})

source("BoxPlotR_data.R")
source("MyVioplot.R")
source("boxplot_stats_Function.R")
source("BoxPlotR_functions.R")
source("BoxPlotR_stats.R")
source("BoxPlotR_plot.R")

# Pre-load example datasets so they don't hit the disk constantly
sample_data_1_cache <- read.table(
  "Boxplot_testData2.csv",
  sep = ",", header = TRUE, fill = TRUE,
  check.names = FALSE
)
sample_data_2_cache <- read.table(
  "Boxplot_testData.txt",
  sep = ",", header = TRUE,
  check.names = FALSE
)
sample_data_3_cache <- as.data.frame(
  readxl::read_excel("Boxplot_testData3.xlsx"),
  check.names = FALSE
)
sample_data_4_long_cache <- data.frame(
  Condition = rep(c("Vehicle", "Low Dose", "High Dose", "Rescue"), each = 15),
  Response = c(
    10.2, 9.8, 11.1, 10.5, 9.4, 10.9, 11.4, 9.9, 10.1, 10.6, 9.7, 10.8, 11.0, 9.5, 10.3,
    13.1, 12.6, 14.0, 13.4, 12.2, 13.8, 14.5, 12.9, 13.3, 13.7, 12.5, 13.9, 14.2, 12.8, 13.5,
    18.4, 17.9, 19.6, 18.8, 17.2, 19.1, 20.3, 18.1, 18.5, 19.0, 17.6, 19.4, 19.8, 17.8, 18.9,
    11.5, 10.9, 12.2, 11.8, 10.4, 12.0, 12.6, 11.1, 11.4, 11.9, 10.8, 12.1, 12.4, 10.7, 11.6
  ),
  Batch = rep(c("Batch A", "Batch B", "Batch A"), times = 20),
  stringsAsFactors = FALSE
)

# Keep backward-compatible helper name
parse_colours <- function(col_strings) {
  boxplotr_parse_colours(col_strings)
}

safe_val <- function(x, default) {
  if (is.null(x) || length(x) == 0) default else x
}

safe_flag <- function(x, default = FALSE) {
  if (is.null(x) || length(x) == 0 || is.na(x[1])) default else isTRUE(x[1])
}

safe_num <- function(x, default) {
  if (is.null(x) || length(x) == 0) return(default)
  v <- suppressWarnings(as.numeric(x[1]))
  if (is.na(v) || !is.finite(v)) default else v
}

shinyServer(function(input, output, session) {
  observe({
    if (safe_num(input$clearText_button, 0) == 0) {
      return()
    }
    isolate({
      updateTextInput(session, "myData", label = NULL, value = "")
    })
  })

  # *** Update Excel sheet selector when an Excel file is uploaded ***
  observeEvent(input$upload, {
    in_file <- input$upload
    if (is.null(in_file)) return()
    ext <- tolower(tools::file_ext(in_file$name))
    if (ext %in% c("xls", "xlsx")) {
      sheets <- tryCatch(boxplotr_read_excel_sheets(in_file$datapath), error = function(e) character(0))
      if (length(sheets) > 0) {
        updateSelectInput(session, "excelSheet", choices = sheets, selected = sheets[1])
      }
    }
  })

  output$isExcelUpload <- reactive({
    in_file <- input$upload
    if (is.null(in_file)) return(FALSE)
    tolower(tools::file_ext(in_file$name)) %in% c("xls", "xlsx")
  })
  outputOptions(output, "isExcelUpload", suspendWhenHidden = FALSE)

  # *** Auto-select long format when Example 4 is chosen ***
  observeEvent(input$sampleData, {
    if (identical(as.character(input$dataInput), "1") && identical(as.character(input$sampleData), "4")) {
      updateRadioButtons(session, "dataFormat", selected = "long")
    } else if (identical(as.character(input$dataInput), "1") && as.character(input$sampleData) %in% c("1", "2", "3")) {
      updateRadioButtons(session, "dataFormat", selected = "wide")
    }
  }, ignoreInit = TRUE)

  # *** Preset Style Guides Observer ***
  observeEvent(input$styleGuide, {
    sg <- safe_val(input$styleGuide, "none")
    if (sg == "none") return()
    updateSelectInput(session, "colorPalette", selected = "custom")

    if (sg == "nature") {
      updateTextInput(session, "myColours", value = "light grey, white")
      updateTextInput(session, "myOtherPlotColours", value = "light grey, white")
      updateRadioButtons(session, "addGrid", selected = "0")
      updateCheckboxInput(session, "fontSizes", value = TRUE)
      updateNumericInput(session, "cexTitle", value = 14)
      updateNumericInput(session, "cexAxislabel", value = 12)
      updateNumericInput(session, "cexAxis", value = 10)
      updateTextInput(session, "violinBorder", value = "grey")
      updateTextInput(session, "beanBorder", value = "grey")
      updateTextInput(session, "pointColors", value = "black")
    } else if (sg == "science") {
      updateTextInput(session, "myColours", value = "#0A2540, #FF6B6B, #4D96FF, #6BCB77, #F9D976")
      updateTextInput(session, "myOtherPlotColours", value = "#0A2540, #FF6B6B, #4D96FF")
      updateRadioButtons(session, "addGrid", selected = "0")
      updateCheckboxInput(session, "fontSizes", value = TRUE)
      updateNumericInput(session, "cexTitle", value = 14)
      updateNumericInput(session, "cexAxislabel", value = 12)
      updateNumericInput(session, "cexAxis", value = 10)
      updateTextInput(session, "violinBorder", value = "black")
      updateTextInput(session, "beanBorder", value = "black")
      updateTextInput(session, "pointColors", value = "black")
    } else if (sg == "economist") {
      updateTextInput(session, "myColours", value = "#005A9C, #7D7D7D, #E50011, #FFD100, #00A4E4")
      updateTextInput(session, "myOtherPlotColours", value = "#005A9C, #7D7D7D, #E50011")
      updateRadioButtons(session, "addGrid", selected = "3")
      updateCheckboxInput(session, "fontSizes", value = TRUE)
      updateNumericInput(session, "cexTitle", value = 16)
      updateNumericInput(session, "cexAxislabel", value = 12)
      updateNumericInput(session, "cexAxis", value = 11)
      updateTextInput(session, "violinBorder", value = "white")
      updateTextInput(session, "beanBorder", value = "white")
      updateTextInput(session, "pointColors", value = "#E50011")
    } else if (sg == "ft") {
      updateTextInput(session, "myColours", value = "#0F5499, #990F3D, #3F3F3F, #D9A752, #5C88BF")
      updateTextInput(session, "myOtherPlotColours", value = "#0F5499, #990F3D, #3F3F3F")
      updateRadioButtons(session, "addGrid", selected = "3")
      updateCheckboxInput(session, "fontSizes", value = TRUE)
      updateNumericInput(session, "cexTitle", value = 16)
      updateNumericInput(session, "cexAxislabel", value = 12)
      updateNumericInput(session, "cexAxis", value = 11)
      updateTextInput(session, "violinBorder", value = "#1e293b")
      updateTextInput(session, "beanBorder", value = "#1e293b")
      updateTextInput(session, "pointColors", value = "#990F3D")
    }
  })

  # *** Journal Dimension Presets Observer ***
  observeEvent(input$sizePreset, {
    preset_id <- safe_val(input$sizePreset, "custom")
    if (preset_id != "custom" && preset_id %in% names(BOXPLOTR_SIZE_PRESETS)) {
      pr <- BOXPLOTR_SIZE_PRESETS[[preset_id]]
      updateNumericInput(session, "myWidth", value = pr$width)
      updateNumericInput(session, "myHeight", value = pr$height)
    }
  }, ignoreInit = TRUE)

  # *** Append color from quick native color picker ***
  observeEvent(input$addPickedColor, {
    picked <- safe_val(input$quickColorPicker, "#0284c7")
    if (!nzchar(picked)) return()
    target_id <- if (identical(safe_val(input$plotType, "0"), "0")) "myColours" else "myOtherPlotColours"
    current <- trimws(safe_val(input[[target_id]], ""))
    new_val <- if (nzchar(current)) paste0(current, ", ", picked) else picked
    updateTextInput(session, target_id, value = new_val)
    updateSelectInput(session, "colorPalette", selected = "custom")
  })

  # *** Palette Swatch Preview ***
  output$paletteSwatches <- renderUI({
    pal <- safe_val(input$colorPalette, "custom")
    cols <- boxplotr_palette_colors(pal, 6)
    if (is.null(cols)) return(NULL)
    div(
      class = "palette-swatches",
      role = "img",
      `aria-label` = paste("Palette colours:", paste(cols, collapse = ", ")),
      lapply(cols, function(hex) {
        tags$span(
          class = "palette-swatch",
          style = paste0("background:", hex, ";"),
          title = hex
        )
      })
    )
  })

  # *** Import Settings Preset JSON ***
  observeEvent(input$uploadPresetJSON, {
    in_file <- input$uploadPresetJSON
    if (is.null(in_file)) return()
    tryCatch({
      txt <- paste(readLines(in_file$datapath, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
      preset <- boxplotr_parse_preset(txt)
      cb_keys <- c(
        "plotDataPoints", "showDataPoints", "showNrOfPoints", "whiskerDefinition",
        "addMeans", "addMeanCI", "myVarwidth", "myNotch", "violinAddBox",
        "pairedLines", "showSig", "sigOnlySignificant", "sigPaired",
        "labelsTitle", "xaxisLabelAngle", "fontSizes", "logScale",
        "transparentBackground", "unfilledShapes", "expandedStats"
      )
      num_keys <- c("nrOfDataPoints", "myHeight", "myWidth", "cexTitle", "cexAxislabel", "cexAxis")
      slider_keys <- c("pointTransparency", "pointSize")
      radio_keys <- c(
        "plotType", "otherPlotType", "plotEngine", "beanPlotMedianMean",
        "datapointType", "whiskerType", "meanCI", "sigLabelType",
        "myOrientation", "addGrid"
      )
      sel_keys <- c("styleGuide", "colorPalette", "sigTest", "sigAdjust", "sizePreset", "exportDpi", "groupOrder")
      txt_keys <- c(
        "myColours", "myOtherPlotColours", "violinBorder", "beanBorder",
        "pointColors", "refLines", "myXlab", "myYlab", "myTitle", "mySubtitle",
        "ylimit", "xlimit"
      )
      for (k in names(preset)) {
        v <- preset[[k]]
        if (k %in% cb_keys) updateCheckboxInput(session, k, value = isTRUE(v))
        else if (k %in% num_keys) updateNumericInput(session, k, value = as.numeric(v))
        else if (k %in% slider_keys) updateSliderInput(session, k, value = as.numeric(v))
        else if (k %in% radio_keys) updateRadioButtons(session, k, selected = as.character(v))
        else if (k %in% sel_keys) updateSelectInput(session, k, selected = as.character(v))
        else if (k %in% txt_keys) updateTextInput(session, k, value = as.character(v))
      }
      showNotification("Settings preset applied.", type = "message", duration = 3)
    }, error = function(e) {
      showNotification(conditionMessage(e), type = "error", duration = 5)
    })
  })

  # *** Raw table reader (before wide/long normalization & group subsetting) ***
  raw_table <- reactive({
    data_in <- safe_val(input$dataInput, "1")
    if (data_in == 1) {
      sd <- safe_val(input$sampleData, "1")
      if (sd == 1) {
        return(sample_data_1_cache)
      } else if (sd == 2) {
        return(sample_data_2_cache)
      } else if (sd == 3) {
        return(sample_data_3_cache)
      } else {
        return(sample_data_4_long_cache)
      }
    } else if (data_in == 2) {
      in_file <- input$upload
      if (is.null(in_file)) return(NULL)
      ext <- tolower(tools::file_ext(in_file$name))
      if (ext %in% c("xls", "xlsx")) {
        sheet_choice <- safe_val(input$excelSheet, "")
        sheet_arg <- if (nzchar(sheet_choice)) sheet_choice else 1
        return(boxplotr_read_excel(in_file$datapath, sheet = sheet_arg))
      } else {
        sep_choice <- safe_val(input$fileSepDF, "1")
        my_sep <- if (identical(sep_choice, "auto")) {
          preview_txt <- paste(readLines(in_file$datapath, n = 15, warn = FALSE), collapse = "\n")
          boxplotr_detect_sep(preview_txt)
        } else {
          switch(as.character(sep_choice), "1" = ",", "2" = "\t", "3" = ";", "4" = "", ",")
        }
        return(boxplotr_read(
          in_file$datapath,
          sep = my_sep, header = TRUE, fill = TRUE, check.names = FALSE
        ))
      }
    } else {
      pasted <- input$myData
      if (is.null(pasted) || !nzchar(trimws(pasted))) return(NULL)
      sep_choice <- safe_val(input$fileSepP, "auto")
      my_sep <- if (identical(sep_choice, "auto")) {
        boxplotr_detect_sep(pasted)
      } else {
        switch(as.character(sep_choice), "1" = ",", "2" = "\t", "3" = ";", ",")
      }
      return(boxplotr_read(
        text = pasted, sep = my_sep, header = TRUE, fill = TRUE, check.names = FALSE
      ))
    }
  })

  # *** Keep long-format column selectors synced with raw_table columns ***
  observe({
    df <- tryCatch(raw_table(), error = function(e) NULL)
    if (is.null(df) || !is.data.frame(df) || ncol(df) == 0) return()
    cols <- colnames(df)
    num_flags <- vapply(df, is.numeric, logical(1))
    default_grp <- if (any(!num_flags)) cols[which(!num_flags)[1]] else cols[1]
    default_val <- if (any(num_flags)) cols[which(num_flags)[1]] else cols[min(2, length(cols))]

    cur_grp <- isolate(input$longGroupCol)
    cur_val <- isolate(input$longValueCol)
    cur_sub <- isolate(input$longSubgroupCol)

    updateSelectInput(
      session, "longGroupCol", choices = cols,
      selected = if (!is.null(cur_grp) && cur_grp %in% cols) cur_grp else default_grp
    )
    updateSelectInput(
      session, "longValueCol", choices = cols,
      selected = if (!is.null(cur_val) && cur_val %in% cols && cur_val != default_grp) cur_val else default_val
    )
    sub_choices <- c("None" = "none", stats::setNames(cols, cols))
    updateSelectInput(
      session, "longSubgroupCol", choices = sub_choices,
      selected = if (!is.null(cur_sub) && cur_sub %in% c("none", cols)) cur_sub else "none"
    )
  })

  # *** Wide normalized numeric matrix (before group subset/reorder) ***
  data_wide <- reactive({
    tryCatch({
      df <- raw_table()
      if (is.null(df)) return(NULL)
      fmt <- safe_val(input$dataFormat, "wide")
      if (identical(fmt, "long")) {
        cols <- colnames(df)
        num_flags <- vapply(df, is.numeric, logical(1))
        grp_col <- safe_val(input$longGroupCol, "")
        if (!nzchar(grp_col) || !(grp_col %in% cols)) {
          grp_col <- if (any(!num_flags)) cols[which(!num_flags)[1]] else cols[1]
        }
        val_col <- safe_val(input$longValueCol, "")
        if (!nzchar(val_col) || !(val_col %in% cols) || identical(val_col, grp_col)) {
          val_candidates <- setdiff(cols[num_flags], grp_col)
          val_col <- if (length(val_candidates) > 0) val_candidates[1] else setdiff(cols, grp_col)[1]
        }
        sub_col <- safe_val(input$longSubgroupCol, "none")
        return(boxplotr_long_to_wide(df, grp_col, val_col, subgroup_col = sub_col))
      }
      boxplotr_numeric_data(df)
    }, boxplotr_input_error = function(e) {
      shiny::validate(shiny::need(FALSE, conditionMessage(e)))
    })
  })

  # *** Sync group selector when underlying data columns change ***
  observe({
    df <- tryCatch(data_wide(), error = function(e) NULL)
    if (is.null(df) || !is.data.frame(df)) return()
    cols <- colnames(df)
    updateSelectizeInput(session, "selectedGroups", choices = cols, selected = cols)
  })

  # *** Active plotting data matrix (after group subsetting and reordering) ***
  data_m <- reactive({
    df <- data_wide()
    if (is.null(df)) return(NULL)
    tryCatch({
      sel <- input$selectedGroups
      # Only filter if user actually has a matching selection for the current dataset
      if (!is.null(sel) && length(sel) > 0 && any(sel %in% colnames(df))) {
        sel_use <- sel[sel %in% colnames(df)]
      } else {
        sel_use <- NULL
      }
      ord_mode <- safe_val(input$groupOrder, "original")
      boxplotr_apply_groups(
        df,
        selected_groups = sel_use,
        order_mode = ord_mode,
        custom_order = sel_use
      )
    }, boxplotr_input_error = function(e) {
      shiny::validate(shiny::need(FALSE, conditionMessage(e)))
    })
  })

  # *** Determine extent of whisker range ***
  my_range <- reactive({
    wt <- safe_num(input$whiskerType, 0)
    if (wt == 0) {
      -1.5
    } else if (wt == 1) {
      0
    } else {
      5
    }
  })

  # *** Get boxplot statistics ***
  boxplot_stats <- reactive({
    df <- data_m()
    if (is.null(df)) return(NULL)
    boxplot(df, na.rm = TRUE, range = my_range(), plot = FALSE)
  })

  # *** Pairwise statistical significance tests ***
  pairwise_stats <- reactive({
    df <- data_m()
    if (is.null(df) || !safe_flag(input$showSig, FALSE)) return(NULL)
    boxplotr_pairwise_tests(
      df,
      method = safe_val(input$sigTest, "wilcox"),
      p_adjust = safe_val(input$sigAdjust, "BH"),
      paired = safe_flag(input$sigPaired, FALSE)
    )
  })

  # *** Collect current plot config safely ***
  current_plot_cfg <- reactive({
    list(
      plot_engine = safe_val(input$plotEngine, "classic"),
      plot_type = as.character(safe_val(input$plotType, "0")),
      other_plot_type = as.character(safe_val(input$otherPlotType, "0")),
      violin_add_box = safe_flag(input$violinAddBox, FALSE),
      bean_plot_median_mean = safe_num(input$beanPlotMedianMean, 0),
      whisker_type = safe_num(input$whiskerType, 0),
      my_varwidth = safe_flag(input$myVarwidth, FALSE),
      my_notch = safe_flag(input$myNotch, FALSE),
      show_data_points = safe_flag(input$showDataPoints, FALSE),
      datapoint_type = safe_num(input$datapointType, 0),
      add_means = safe_flag(input$addMeans, FALSE),
      add_mean_ci = safe_flag(input$addMeanCI, FALSE),
      mean_ci = safe_num(input$meanCI, 95),
      log_scale = safe_flag(input$logScale, FALSE),
      my_orientation = (safe_num(input$myOrientation, 0) == 1),
      add_grid = safe_num(input$addGrid, 0),
      show_nr_of_points = safe_flag(input$showNrOfPoints, FALSE),
      style_guide = safe_val(input$styleGuide, "none"),
      color_palette = safe_val(input$colorPalette, "custom"),
      plot_data_points = safe_flag(input$plotDataPoints, FALSE),
      nr_of_data_points = safe_num(input$nrOfDataPoints, 5),
      xaxis_label_angle = safe_flag(input$xaxisLabelAngle, FALSE),
      paired_lines = safe_flag(input$pairedLines, FALSE),
      ref_lines_val = safe_val(input$refLines, ""),
      show_sig = safe_flag(input$showSig, FALSE),
      sig_label_type = safe_val(input$sigLabelType, "stars"),
      sig_only_significant = safe_flag(input$sigOnlySignificant, TRUE),
      cex_title = safe_num(input$cexTitle, 14),
      cex_axislabel = safe_num(input$cexAxislabel, 14),
      cex_axis = safe_num(input$cexAxis, 12),
      my_title = safe_val(input$myTitle, ""),
      my_subtitle = safe_val(input$mySubtitle, ""),
      my_xlab = safe_val(input$myXlab, ""),
      my_ylab = safe_val(input$myYlab, ""),
      ylimit_val = safe_val(input$ylimit, ""),
      xlimit_val = safe_val(input$xlimit, ""),
      my_colours_val = safe_val(input$myColours, "light grey, white"),
      my_other_colours_val = safe_val(input$myOtherPlotColours, "light grey, white"),
      point_colors_val = safe_val(input$pointColors, "black"),
      violin_border = safe_val(input$violinBorder, "grey"),
      bean_border = safe_val(input$beanBorder, "grey"),
      point_transparency = safe_num(input$pointTransparency, 50),
      point_size = safe_num(input$pointSize, 10)
    )
  })

  # *** Export physical dimensions (respects journal presets) ***
  export_dims_inches <- function() {
    preset_id <- safe_val(input$sizePreset, "custom")
    if (preset_id != "custom" && preset_id %in% names(BOXPLOTR_SIZE_PRESETS)) {
      pr <- BOXPLOTR_SIZE_PRESETS[[preset_id]]
      return(list(w = pr$width_in, h = pr$height_in))
    }
    list(
      w = max(2, safe_num(input$myWidth, 750) / 72),
      h = max(2, safe_num(input$myHeight, 550) / 72)
    )
  }

  generate_box_plot <- function(plot_data, transparent_background = FALSE, unfilled_shapes = FALSE) {
    boxplotr_render_plot(
      plot_data = plot_data,
      cfg = current_plot_cfg(),
      bp_stats = boxplot_stats(),
      pw_tests = pairwise_stats(),
      transparent_background = transparent_background,
      unfilled_shapes = unfilled_shapes
    )
  }

  ## *** Data in table ***
  output$filetable <- renderTable({
    df <- data_m()
    if (is.null(df)) return(NULL)
    if (nrow(df) < 500) df else df[1:100, , drop = FALSE]
  })

  # *** Boxplot ***
  output$boxPlot <- renderPlot(
    {
      df <- data_m()
      if (is.null(df)) return(NULL)
      tryCatch(
        generate_box_plot(df),
        boxplotr_input_error = function(e) {
          shiny::validate(shiny::need(FALSE, conditionMessage(e)))
        }
      )
    },
    height = function() safe_num(input$myHeight, 550),
    width = function() safe_num(input$myWidth, 750)
  )

  # *** Interactive hover / outlier inspection bar ***
  output$hoverInfoCard <- renderUI({
    df <- data_m()
    st <- boxplot_stats()
    if (is.null(df) || is.null(st)) return(NULL)
    info <- boxplotr_hover_info(df, st, input$plot_hover, orientation = (safe_num(input$myOrientation, 0) == 1))
    if (is.null(info)) {
      return(div(
        class = "hover-inspector muted",
        "Hover over any group on the plot to inspect exact median, IQR, mean, and nearest observation / outlier."
      ))
    }
    div(
      class = "hover-inspector active",
      tags$strong(info$group),
      tags$span(class = "hover-chip", sprintf("n = %d", info$n)),
      tags$span(class = "hover-chip", sprintf("Median = %.4g", info$median)),
      tags$span(class = "hover-chip", sprintf("IQR = %.4g (Q1 %.4g – Q3 %.4g)", info$iqr, info$q1, info$q3)),
      tags$span(class = "hover-chip", sprintf("Mean = %.4g", info$mean)),
      tags$span(
        class = if (isTRUE(info$is_outlier)) "hover-chip outlier" else "hover-chip",
        sprintf(
          "Nearest obs (row %d) = %.4g%s",
          info$nearest_row, info$nearest_value,
          if (isTRUE(info$is_outlier)) " [Outlier]" else ""
        )
      )
    )
  })

  ## *** Download EPS file ***
  output$downloadPlotEPS <- downloadHandler(
    filename = function() "Boxplot.eps",
    content = function(file) {
      dims <- export_dims_inches()
      postscript(file, horizontal = FALSE, onefile = FALSE, paper = "special", width = dims$w, height = dims$h)
      on.exit(dev.off(), add = TRUE)
      generate_box_plot(data_m())
    },
    contentType = "application/postscript"
  )

  ## *** Download PDF file ***
  output$downloadPlotPDF <- downloadHandler(
    filename = function() "Boxplot.pdf",
    content = function(file) {
      dims <- export_dims_inches()
      grDevices::cairo_pdf(
        file, width = dims$w, height = dims$h,
        bg = if (safe_flag(input$transparentBackground, FALSE)) "transparent" else "white"
      )
      on.exit(dev.off(), add = TRUE)
      generate_box_plot(data_m(), safe_flag(input$transparentBackground, FALSE), safe_flag(input$unfilledShapes, FALSE))
    },
    contentType = "application/pdf"
  )

  ## *** Download SVG file ***
  output$downloadPlotSVG <- downloadHandler(
    filename = function() "Boxplot.svg",
    content = function(file) {
      dims <- export_dims_inches()
      svg(
        file, width = dims$w, height = dims$h,
        bg = if (safe_flag(input$transparentBackground, FALSE)) "transparent" else "white"
      )
      on.exit(dev.off(), add = TRUE)
      generate_box_plot(data_m(), safe_flag(input$transparentBackground, FALSE), safe_flag(input$unfilledShapes, FALSE))
    },
    contentType = "image/svg+xml"
  )

  ## *** Download High-DPI PNG file ***
  output$downloadPlotPNG <- downloadHandler(
    filename = function() paste0("Boxplot_", safe_num(input$exportDpi, 300), "dpi.png"),
    content = function(file) {
      dims <- export_dims_inches()
      dpi <- safe_num(input$exportDpi, 300)
      grDevices::png(
        file, width = dims$w, height = dims$h, units = "in", res = dpi,
        bg = if (safe_flag(input$transparentBackground, FALSE)) "transparent" else "white"
      )
      on.exit(dev.off(), add = TRUE)
      generate_box_plot(data_m(), safe_flag(input$transparentBackground, FALSE), safe_flag(input$unfilledShapes, FALSE))
    },
    contentType = "image/png"
  )

  ## *** Download High-DPI TIFF file ***
  output$downloadPlotTIFF <- downloadHandler(
    filename = function() paste0("Boxplot_", safe_num(input$exportDpi, 300), "dpi.tiff"),
    content = function(file) {
      dims <- export_dims_inches()
      dpi <- safe_num(input$exportDpi, 300)
      grDevices::tiff(
        file, width = dims$w, height = dims$h, units = "in", res = dpi,
        compression = "lzw", bg = "white"
      )
      on.exit(dev.off(), add = TRUE)
      generate_box_plot(data_m(), FALSE, safe_flag(input$unfilledShapes, FALSE))
    },
    contentType = "image/tiff"
  )

  ## *** Download standalone reproducible R script ***
  output$downloadRScript <- downloadHandler(
    filename = function() "BoxPlotR_reproducible.R",
    content = function(file) {
      df <- data_m()
      cfg <- current_plot_cfg()
      pal_cols <- boxplotr_palette_colors(cfg$color_palette, ncol(df))
      cfg$plot_colours <- if (!is.null(pal_cols)) {
        pal_cols
      } else if (cfg$plot_type == "0") {
        boxplotr_parse_colours(cfg$my_colours_val, n = ncol(df), default = "light grey")
      } else {
        boxplotr_parse_colours(cfg$my_other_colours_val, n = ncol(df), default = "light grey")
      }
      cfg$point_colors <- boxplotr_parse_colours(cfg$point_colors_val, n = ncol(df), default = "black")
      cfg$ref_lines <- boxplotr_parse_ref_lines(cfg$ref_lines_val)
      cfg$transparent_background <- safe_flag(input$transparentBackground, FALSE)
      cfg$unfilled_shapes <- safe_flag(input$unfilledShapes, FALSE)
      writeLines(boxplotr_generate_r_script(df, cfg), file, useBytes = TRUE)
    },
    contentType = "text/plain"
  )

  ## *** Save Settings Preset as JSON ***
  output$downloadPresetJSON <- downloadHandler(
    filename = function() "BoxPlotR_preset.json",
    content = function(file) {
      keys <- c(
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
      state <- stats::setNames(lapply(keys, function(k) input[[k]]), keys)
      state <- Filter(Negate(is.null), state)
      writeLines(boxplotr_export_preset(state), file, useBytes = TRUE)
    },
    contentType = "application/json"
  )

  # *** Output boxplot statistics in table below plot ***
  stats_matrix_reactive <- reactive({
    df <- data_m()
    st <- boxplot_stats()
    if (is.null(df) || is.null(st)) return(NULL)
    boxplotr_summary_stats(
      df, st,
      add_means = safe_flag(input$addMeans, FALSE),
      ci_level = safe_num(input$meanCI, 95),
      expanded = safe_flag(input$expandedStats, TRUE)
    )
  })

  output$boxplotStatsTable <- renderTable(
    {
      stats_matrix_reactive()
    },
    rownames = TRUE
  )

  output$downloadStatsCSV <- downloadHandler(
    filename = function() "BoxPlotR_statistics.csv",
    content = function(file) {
      mat <- stats_matrix_reactive()
      write.csv(mat, file, row.names = TRUE)
    },
    contentType = "text/csv"
  )

  # *** Pairwise statistical tests output card & download ***
  output$pairwiseStatsTable <- renderTable({
    pw <- pairwise_stats()
    if (is.null(pw) || nrow(pw$pairwise) == 0) return(NULL)
    tbl <- pw$pairwise[, c("Group1", "Group2", "Test", "Statistic", "p_raw", "p_adj", "Significance"), drop = FALSE]
    tbl$Statistic <- round(tbl$Statistic, 4)
    tbl$p_raw <- signif(tbl$p_raw, 4)
    tbl$p_adj <- signif(tbl$p_adj, 4)
    colnames(tbl) <- c("Group 1", "Group 2", "Test", "Statistic", "p (raw)", paste0("p (", pw$p_adjust, ")"), "Sig.")
    tbl
  })

  output$pairwiseStatsCard <- renderUI({
    pw <- pairwise_stats()
    if (is.null(pw) || nrow(pw$pairwise) == 0) return(NULL)
    omni_banner <- if (!is.null(pw$omnibus) && !is.na(pw$omnibus$p_value)) {
      p(
        class = "omnibus-summary",
        strong(paste0("Omnibus ", pw$omnibus$method, ": ")),
        sprintf("statistic = %.4g, %s", pw$omnibus$statistic, boxplotr_format_p(pw$omnibus$p_value))
      )
    } else {
      NULL
    }
    log_note <- if (safe_flag(input$logScale, FALSE) && identical(pw$method, "t_test")) {
      p(
        style = "font-size:12.5px !important; color:#64748b !important; margin-top:8px;",
        "Note: Parametric t-test / ANOVA p-values are computed on the original (untransformed) input scale. Rank-based tests (Mann-Whitney U / Kruskal-Wallis / Friedman) are invariant to logarithmic scaling."
      )
    } else {
      NULL
    }
    div(
      class = "table-card",
      style = "margin-top: 20px;",
      div(
        class = "card-header-row",
        h4("Pairwise Statistical Comparisons"),
        downloadButton("downloadPairwiseCSV", "Download p-values (.CSV)")
      ),
      omni_banner,
      tableOutput("pairwiseStatsTable"),
      log_note
    )
  })

  output$downloadPairwiseCSV <- downloadHandler(
    filename = function() "BoxPlotR_pairwise_tests.csv",
    content = function(file) {
      pw <- pairwise_stats()
      if (is.null(pw)) {
        write.csv(data.frame(), file, row.names = FALSE)
      } else {
        write.csv(pw$pairwise, file, row.names = FALSE)
      }
    },
    contentType = "text/csv"
  )

  # *** Print figure legend ***
  output$FigureLegend <- renderPrint({
    df <- data_m()
    st <- boxplot_stats()
    if (is.null(df) || is.null(st)) return(invisible())
    cfg <- current_plot_cfg()
    fl <- boxplotr_figure_legend(
      stats = st,
      plot_type = cfg$plot_type,
      other_plot_type = cfg$other_plot_type,
      whisker_type = cfg$whisker_type,
      add_means = cfg$add_means,
      add_mean_ci = cfg$add_mean_ci,
      mean_ci_val = cfg$mean_ci,
      my_varwidth = cfg$my_varwidth,
      my_notch = cfg$my_notch,
      show_data_points = cfg$show_data_points,
      datapoint_type = cfg$datapoint_type,
      bean_plot_center_type = cfg$bean_plot_median_mean,
      violin_add_box = cfg$violin_add_box,
      log_scale = cfg$log_scale,
      paired_lines = cfg$paired_lines,
      ref_lines = boxplotr_parse_ref_lines(cfg$ref_lines_val),
      pw_tests = pairwise_stats(),
      show_sig = cfg$show_sig
    )
    cat(fl, "\n")
  })

  # *** Download boxplot data in csv format ***
  output$downloadBoxplotData <- downloadHandler(
    filename = function() "BoxplotData.csv",
    content = function(file) {
      write.csv(data_m(), file, row.names = FALSE)
    }
  )
})
