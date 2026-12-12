library(shiny)
library(testthat)
test_file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
test_root <- if (length(test_file_arg)) {
  file.path(dirname(normalizePath(sub("^--file=", "", test_file_arg[[1]]))), "..")
} else {
  ".."
}
withr::with_dir(test_root, {
server <- source('server.R')$value
inputs <- jsonlite::fromJSON('tests/fixtures/default_inputs.json',simplifyVector=FALSE)
inputs$pointSize <- 10; inputs$pointTransparency <- 50
shiny::testServer(server, {
 do.call(session$setInputs,inputs)
 expect_true(nchar(output$boxplotStatsTable)>100)
 expect_true(!is.null(output$boxPlot$src))
 session$setInputs(dataInput='3', myData='A,B\n1,no\n3,4', fileSepP='1')
 expect_error(output$boxPlot,'Non-numeric',class='shiny.silent.error')
 expect_error(output$boxplotStatsTable,'Non-numeric',class='shiny.silent.error')
 session$setInputs(myData='A,B\n1,2\n2,4\n3,6\n4,8\n5,10')
 expect_true(grepl('3.00',output$boxplotStatsTable,fixed=TRUE))
 for (engine in c('classic','ggplot')) {
  session$setInputs(plotEngine=engine,showDataPoints=TRUE,addMeans=TRUE)
  expect_true(!is.null(output$boxPlot$src))
 }
 session$setInputs(myData='A,B\n1,NA\n2,NA')
 expect_error(output$boxPlot,'No observations in column',class='shiny.silent.error')
 session$setInputs(dataInput='1',sampleData='3',logScale=TRUE)
 expect_true(!is.null(output$boxPlot$src))
 upload <- tempfile(fileext='.csv')
 writeLines(c('A,B','1,bad','2,4'),upload)
 session$setInputs(dataInput='2',fileSepDF='1',upload=list(name='test.csv',datapath=upload))
 expect_error(output$boxPlot,'Non-numeric',class='shiny.silent.error')
 valid_upload <- tempfile(fileext='.csv')
 writeLines(c('A,B','1,2','2,4','3,6'),valid_upload)
 session$setInputs(upload=list(name='corrected.csv',datapath=valid_upload))
 expect_true(!is.null(output$boxPlot$src))
 unlink(c(upload,valid_upload))
})
cat('PASS full Shiny server: plot, pasted/file input validation and recovery, both engines, Excel example/log scale\n')
})
