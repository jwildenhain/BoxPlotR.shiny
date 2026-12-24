# Input errors are safe, actionable messages, never raw parser errors or values.
boxplotr_input_error <- function(message) {
  stop(structure(list(message = message, call = NULL),
                 class = c("boxplotr_input_error", "error", "condition")))
}

boxplotr_detect_sep <- function(text) {
  if (is.null(text) || !nzchar(trimws(text))) {
    return(",")
  }
  lines <- strsplit(gsub("\r\n?", "\n", text), "\n", fixed = TRUE)[[1]]
  lines <- lines[nzchar(trimws(lines))]
  if (length(lines) == 0) {
    return(",")
  }
  sample_lines <- head(lines, 10)
  candidates <- c("\t", ",", ";")
  best_sep <- ","
  best_score <- -1
  for (sep in candidates) {
    counts <- vapply(sample_lines, function(line) {
      lengths(strsplit(paste0(line, sep), sep, fixed = TRUE)) - 1L
    }, integer(1))
    if (counts[1] >= 1) {
      consistent <- sum(counts == counts[1]) / length(counts)
      # Prefer consistent multi-column delimiters; tabs get slight tie-break priority
      score <- consistent * 100 + min(counts[1], 50) + if (sep == "\t") 2 else 0
      if (score > best_score) {
        best_score <- score
        best_sep <- sep
      }
    }
  }
  best_sep
}

boxplotr_read <- function(...) {
  tryCatch(read.table(...), error = function(e) {
    boxplotr_input_error(paste(
      "Unable to read the table. Check the selected separator,",
      "use one sample per column, and put sample names in the first row."
    ))
  })
}

boxplotr_read_excel_sheets <- function(path) {
  tryCatch(
    readxl::excel_sheets(path),
    error = function(e) {
      boxplotr_input_error(
        "Unable to inspect the Excel workbook. Upload a valid .xls or .xlsx file."
      )
    }
  )
}

boxplotr_read_excel <- function(path, sheet = 1) {
  tryCatch(
    as.data.frame(readxl::read_excel(path, sheet = sheet), check.names = FALSE),
    error = function(e) {
      boxplotr_input_error(
        "Unable to read the Excel sheet. Use a valid .xls or .xlsx file with sample names in the first row."
      )
    }
  )
}

boxplotr_check_group_count <- function(n) {
  if (n > 100L) {
    boxplotr_input_error("Data is limited to 100 groups, including group/subgroup combinations.")
  }
}

boxplotr_long_to_wide <- function(df, group_col, value_col, subgroup_col = NULL) {
  if (!is.data.frame(df) || nrow(df) == 0 || ncol(df) < 2) {
    boxplotr_input_error(
      "Long-format data requires at least a group column and a numeric value column."
    )
  }
  if (is.null(group_col) || !nzchar(group_col) || !(group_col %in% colnames(df))) {
    boxplotr_input_error("Select a valid grouping column for long-format data.")
  }
  if (is.null(value_col) || !nzchar(value_col) || !(value_col %in% colnames(df))) {
    boxplotr_input_error("Select a valid numeric value column for long-format data.")
  }
  if (identical(group_col, value_col)) {
    boxplotr_input_error("Group column and value column must be different.")
  }

  raw_vals <- df[[value_col]]
  if (inherits(raw_vals, c("Date", "POSIXt", "difftime"))) {
    boxplotr_input_error("Value column must contain numeric measurements, not dates.")
  }
  if (!is.numeric(raw_vals)) {
    val_chr <- trimws(as.character(raw_vals))
    non_empty <- !is.na(val_chr) & nzchar(val_chr) & toupper(val_chr) != "NA"
    parsed <- suppressWarnings(as.numeric(val_chr))
    if (any(non_empty & is.na(parsed))) {
      boxplotr_input_error(
        "Non-numeric values in the selected value column. Keep only numeric measurements, blank cells, or NA."
      )
    }
    raw_vals <- parsed
  }
  if (any(!is.finite(raw_vals) & !is.na(raw_vals))) {
    boxplotr_input_error("Infinite values cannot be plotted. Replace them with finite numbers or NA.")
  }

  groups <- trimws(as.character(df[[group_col]]))
  valid_group <- !is.na(groups) & nzchar(groups)
  if (!any(valid_group)) {
    boxplotr_input_error("No non-empty group labels found in the grouping column.")
  }

  use_subgroup <- !is.null(subgroup_col) && nzchar(subgroup_col) &&
    subgroup_col != "none" && (subgroup_col %in% colnames(df)) &&
    !identical(subgroup_col, value_col) && !identical(subgroup_col, group_col)

  if (use_subgroup) {
    subgroups <- trimws(as.character(df[[subgroup_col]]))
    valid_group <- valid_group & !is.na(subgroups) & nzchar(subgroups)
    if (!any(valid_group)) {
      boxplotr_input_error("No valid group/subgroup pairs found.")
    }
    # Numeric pair identifiers cannot collide with arbitrary user labels.
    g <- groups[valid_group]
    s <- subgroups[valid_group]
    combined <- paste(match(g, unique(g)), match(s, unique(s)), sep = ":")
    pair_keys <- unique(combined)
    boxplotr_check_group_count(length(pair_keys))
    first <- match(pair_keys, combined)
    unique_keys <- make.unique(paste(g[first], s[first], sep = " | "))
    vals_use <- raw_vals[valid_group]
    split_vals <- split(vals_use, factor(combined, levels = pair_keys))
    key_meta <- data.frame(
      Column = unique_keys,
      Group = g[first],
      Subgroup = s[first],
      stringsAsFactors = FALSE
    )
  } else {
    unique_keys <- unique(groups[valid_group])
    boxplotr_check_group_count(length(unique_keys))
    vals_use <- raw_vals[valid_group]
    split_vals <- split(vals_use, factor(groups[valid_group], levels = unique_keys))
    key_meta <- NULL
  }

  max_len <- max(vapply(split_vals, length, integer(1)))
  if (max_len == 0) {
    boxplotr_input_error("No observations found. Add numeric values below the sample names.")
  }
  cols <- lapply(split_vals, function(v) {
    if (length(v) < max_len) c(v, rep(NA_real_, max_len - length(v))) else v
  })
  wide <- as.data.frame(cols, check.names = FALSE, stringsAsFactors = FALSE)
  colnames(wide) <- unique_keys
  wide <- boxplotr_numeric_data(wide)
  if (!is.null(key_meta)) {
    attr(wide, "subgroup_meta") <- key_meta
    attr(wide, "subgroup_name") <- subgroup_col
  }
  wide
}

boxplotr_numeric_data <- function(data) {
  if (!is.data.frame(data) || ncol(data) == 0 || nrow(data) == 0) {
    boxplotr_input_error("No observations found. Add numeric values below the sample names.")
  }
  boxplotr_check_group_count(ncol(data))
  # Do not silently coerce text, discard columns or change scientific values.
  numeric_columns <- vapply(data, function(x) is.numeric(x) &&
    !inherits(x, c("Date", "POSIXt", "difftime")), logical(1))
  empty_columns <- vapply(data, function(x) all(is.na(x)), logical(1))
  bad <- which(!numeric_columns & !empty_columns)
  if (length(bad)) {
    boxplotr_input_error(paste0(
      "Non-numeric values in column(s) ", paste(head(bad, 10), collapse = ", "),
      ". Check the separator and decimal point; keep sample names only in the first row. ",
      "Use blank cells or NA for missing values."
    ))
  }
  if (any(empty_columns)) {
    boxplotr_input_error(paste0(
      "No observations in column(s) ", paste(head(which(empty_columns), 10), collapse = ", "),
      ". Add numeric values or remove empty columns."
    ))
  }
  if (any(vapply(data, function(x) any(!is.finite(x) & !is.na(x)), logical(1)))) {
    boxplotr_input_error("Infinite values cannot be plotted. Replace them with finite numbers or NA.")
  }
  data
}

boxplotr_apply_groups <- function(data, selected_groups = NULL,
                                  order_mode = "original", custom_order = NULL) {
  if (is.null(data) || !is.data.frame(data) || ncol(data) == 0) {
    return(data)
  }
  meta <- attr(data, "subgroup_meta")
  meta_name <- attr(data, "subgroup_name")

  cols <- colnames(data)
  if (!is.null(selected_groups) && length(selected_groups) > 0) {
    keep <- selected_groups[selected_groups %in% cols]
    if (length(keep) == 0) {
      boxplotr_input_error("Select at least one group to plot.")
    }
    data <- data[, keep, drop = FALSE]
    cols <- colnames(data)
  }

  ord <- seq_len(ncol(data))
  if (identical(order_mode, "median_asc")) {
    meds <- vapply(data, function(x) median(x, na.rm = TRUE), numeric(1))
    ord <- order(meds, decreasing = FALSE, na.last = TRUE)
  } else if (identical(order_mode, "median_desc")) {
    meds <- vapply(data, function(x) median(x, na.rm = TRUE), numeric(1))
    ord <- order(meds, decreasing = TRUE, na.last = TRUE)
  } else if (identical(order_mode, "mean_asc")) {
    mns <- vapply(data, function(x) mean(x, na.rm = TRUE), numeric(1))
    ord <- order(mns, decreasing = FALSE, na.last = TRUE)
  } else if (identical(order_mode, "mean_desc")) {
    mns <- vapply(data, function(x) mean(x, na.rm = TRUE), numeric(1))
    ord <- order(mns, decreasing = TRUE, na.last = TRUE)
  } else if (identical(order_mode, "alpha_asc")) {
    ord <- order(cols, decreasing = FALSE)
  } else if (identical(order_mode, "alpha_desc")) {
    ord <- order(cols, decreasing = TRUE)
  } else if (identical(order_mode, "custom") && !is.null(custom_order) && length(custom_order) > 0) {
    valid_custom <- custom_order[custom_order %in% cols]
    remaining <- setdiff(cols, valid_custom)
    ord <- match(c(valid_custom, remaining), cols)
  }

  out <- data[, ord, drop = FALSE]
  if (!is.null(meta)) {
    meta <- meta[match(colnames(out), meta$Column), , drop = FALSE]
    attr(out, "subgroup_meta") <- meta
    attr(out, "subgroup_name") <- meta_name
  }
  out
}
