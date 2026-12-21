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

# Local defaults can be overridden by Docker or GitHub Actions
data_dir <- Sys.getenv("LABRADOR_DATA_DIR", "./test-data")
output_dir <- Sys.getenv("LABRADOR_OUTPUT_DIR", "./output")
work_dir <- Sys.getenv("LABRADOR_WORK_DIR", "./work")
diz_name <- Sys.getenv("LABRADOR_DIZ_NAME", "DIZ 1")

# Set flag for adjusting the test data to contain some rare disease codes
use_dummy_data <- tolower(Sys.getenv("LABRADOR_USE_DUMMY_DATA", "false")) == "true"
if (use_dummy_data) source("r-scripts/add_test_codes.R")

tracer_file <- "./docs/tracer_reference.xlsx"
hierarchy_file <- "./docs/orpha_hierarchy_2026.csv"
log_file <- start_log(output_dir)

run_step("Check input filenames", check_input_files(data_dir), log_file)
run_step("Check CSV headers", check_input_headers(data_dir, log_file), log_file)

# Create the directory for the database
dir.create(work_dir, recursive = TRUE, showWarnings = FALSE)
if (!dir.exists(work_dir)) stop("Cannot create working directory: ", work_dir)

# Analysis
run_analysis <- function() {
  # Use a new folder for this run so other databases are never deleted.
  db_dir <- tempfile("labrador-", tmpdir = work_dir)
  if (!dir.create(db_dir)) stop("Cannot create database folder: ", db_dir)
  db_path <- file.path(db_dir, "analysis.duckdb")
  
  con <- NULL
  on.exit({
    if (!is.null(con)) dbDisconnect(con, shutdown = TRUE)
    if (unlink(db_dir, recursive = TRUE, expand = FALSE) != 0) {
      write_log(paste("WARNING | Could not remove database folder:", db_dir), log_file)
    }
  }, add = TRUE)
  
  con <- dbConnect(duckdb::duckdb(), dbdir = db_path)
  write_log(paste("Temporary database:", db_path), log_file)
  write_log(paste("Synthetic code modification:", use_dummy_data), log_file)
  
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
    intermediates_dir = tempdir(),
    params = list(
      run_dir = run_dir,
      diz_name = diz_name
    ),
    quiet = TRUE
  ),
  log_file
)

write_log("Analysis complete.", log_file)
