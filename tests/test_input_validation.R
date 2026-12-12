library(testthat)
test_file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
test_root <- if (length(test_file_arg)) {
  file.path(dirname(normalizePath(sub("^--file=", "", test_file_arg[[1]]))), "..")
} else {
  ".."
}
source(file.path(test_root, "BoxPlotR_data.R"))
test_that("numeric data and missing values retain their exact values", {
  d <- data.frame(A = c(1, NA, 3), B = c(2, 4, 6))
  expect_identical(boxplotr_numeric_data(d), d)
  for (separator in c(",", "\t", ";")) {
    txt <- paste(c(paste("A", "B", sep=separator), paste(1, 2, sep=separator),
                   paste(3, 4, sep=separator)), collapse="\n")
    expect_equal(boxplotr_numeric_data(boxplotr_read(text=txt, sep=separator, header=TRUE)),
                 data.frame(A=c(1L,3L), B=c(2L,4L)))
  }
})
test_that("invalid observations fail before reaching statistics or plots", {
  expect_error(boxplotr_numeric_data(data.frame(A=c("1","PRIVATE_VALUE"))), "Non-numeric values in column\\(s\\) 1")
  expect_error(boxplotr_numeric_data(data.frame(A=as.Date("2026-01-01"))), "Non-numeric")
  expect_error(boxplotr_numeric_data(data.frame(A=c(NA,NA))), "No observations in column")
  expect_error(boxplotr_numeric_data(data.frame(A=numeric())), "No observations found")
  expect_error(boxplotr_numeric_data(data.frame(A=c(1,Inf))), "Infinite values")
  expect_error(boxplotr_read(text="",header=TRUE), "Unable to read the table")
})
test_that("Shiny validation errors are recoverable after correcting input", {
  shiny::testServer(function(input,output,session) {
    d <- shiny::reactive(tryCatch(boxplotr_numeric_data(input$data),
      boxplotr_input_error=function(e) shiny::validate(shiny::need(FALSE,conditionMessage(e)))))
    output$result <- shiny::renderText(mean(d()$A,na.rm=TRUE))
  }, {
    session$setInputs(data=data.frame(A=c("1","bad")))
    expect_error(output$result, "Non-numeric", class="shiny.silent.error")
    session$setInputs(data=data.frame(A=c(1,3)))
    expect_equal(output$result,"2")
  })
})
