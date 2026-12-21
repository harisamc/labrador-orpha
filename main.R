library(readr)
library(dplyr)
library(DBI)
library(rmarkdown)
library(knitr)
library(htmltools)

source("r-scripts/helper_functions.R")
source("r-scripts/load_duckdb.R")
source("r-scripts/quality_assessment.R")
source("r-scripts/query_tables.R")
source("r-scripts/add_test_codes.R")

# Set flag for adjusting the test data to contain some rare disease codes
use_dummy_data <- TRUE

data_dir <- "./test-data"
tracer_file <- "./docs/tracer_reference.xlsx"
hierarchy_file <- "./docs/orpha_hierarchy_2026.csv"
log_file <- start_log("./output")

run_step("Check input filenames", check_input_files(data_dir), log_file)
run_step("Check CSV headers", check_input_headers(data_dir, log_file), log_file)

# Create the directory for the database
dir.create("./work", showWarnings = FALSE)
db_path <- file.path("./work", paste0(basename(dirname(log_file)), ".duckdb"))

# Analysis
run_analysis <- function() {
  con <- dbConnect(duckdb::duckdb(), dbdir = db_path)
  on.exit(dbDisconnect(con, shutdown = TRUE), add = TRUE)
  write_log(paste("Local database:", db_path), log_file)

  dbWithTransaction(con, {
    run_step("Import tracer reference", load_tracer_reference(con, tracer_file, log_file), log_file)
    run_step("Import person", load_person_duckdb(con, data_dir), log_file)
    run_step("Import encounter", load_encounter_duckdb(con, data_dir), log_file)
    run_step("Import diagnosis", load_diagnosis_duckdb(con, data_dir), log_file)
    run_step("Import ORPHA hierarchy", load_orpha_hierarchy(con, hierarchy_file, log_file),
             log_file)
    if (use_dummy_data) {
      run_step("Add synthetic ICD and ORPHA codes", add_test_codes(con, log_file), log_file)
    }
  })

  run_step("Assess person table", assess_person(con, log_file), log_file)
  run_step("Assess diagnosis table", assess_diagnosis(con, log_file), log_file)
  run_step("Apply study period", filter_study_period(con, log_file), log_file)
  run_step("Assess encounter", assess_encounter(con, log_file), log_file)
  run_step("Calculate ICD-SE-ORPHA quote", query_tables(con, log_file), log_file)
}

orpha_results <- run_analysis()

# Generate HTML report from aggregated results
run_dir <- normalizePath(dirname(log_file))

run_step(
  "Generate HTML report",
  rmarkdown::render(
    "report.Rmd",
    output_dir = run_dir,
    params = list(
      run_dir = run_dir,
      diz_name = "DIZ 1"
    ),
    quiet = TRUE
  ),
  log_file
)

write_log("Analysis complete.", log_file)

