# Input errors are safe, actionable messages, never raw parser errors or values.
boxplotr_input_error <- function(message) {
  stop(structure(list(message = message, call = NULL),
                 class = c("boxplotr_input_error", "error", "condition")))
}

boxplotr_read <- function(...) {
  tryCatch(read.table(...), error = function(e) {
    boxplotr_input_error(paste(
      "Unable to read the table. Check the selected separator,",
      "use one sample per column, and put sample names in the first row."
    ))
  })
}

boxplotr_numeric_data <- function(data) {
  if (!is.data.frame(data) || ncol(data) == 0 || nrow(data) == 0) {
    boxplotr_input_error("No observations found. Add numeric values below the sample names.")
  }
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
