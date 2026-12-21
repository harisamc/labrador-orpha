# r-scripts/load_duckdb.R

# PSEUDOCODE:

# Load data and reference tables into DuckDB.
#
# 1. Read source CSV columns as text to preserve identifiers and leading zeroes.
#    Treat empty fields and 'NA' as missing values.
#
# 2. Load the person table:
#    - Select patient ID, gender and date of birth.
#    - Construct patient references using the 'Patient/' prefix.
#    - Remove duplicate rows.
#
# 3. Load the encounter table:
#    - Select encounter ID, patient reference, encounter class and period.
#    - Construct encounter references using the 'Encounter/' prefix.
#    - Remove duplicate rows.
#
# 4. Load the diagnosis table:
#    - Select diagnosis ID, patient and encounter references,
#      ICD-10-GM code, ORPHA code and diagnosis date.
#    - Retain duplicate rows for subsequent quality assessment.
#
# 5. Load the tracer reference Excel file into two tables (coming from two sheets):
#    - tracer_icd: ICD-SE codes and their segment assignments.
#    - tracer_orpha: Corresponding ICD-SE–ORPHA code pairs.
#
# 6. Load the ORPHA hierarchy reference CSV:
#    - Associate ORPHA codes with their corresponding disorder codes
#      for subsequent disorder-level aggregation.
#
# 7. Check that reference files exist before importing them
#    and log the column names of the imported reference tables.

# Read source columns as text so identifiers retain leading zeroes
csv_source_duckdb <- function(con, data_dir, filename) {
  path <- normalizePath(file.path(data_dir, filename), mustWork = TRUE)
  paste0("read_csv(", DBI::dbQuoteString(con, path),
         ", header = true, delim = ',', quote = '\"', escape = '\"',
            all_varchar = true, nullstr = ['', 'NA'])")
}

# TODO Consult on issues with gender and birth date
load_person_duckdb <- function(con, data_dir = "./test-data") {
  csv <- csv_source_duckdb(con, data_dir, "Patient _ Patientin pseudonymisiert.csv")
  # Concatenation with a missing id yields a missing reference
  sql <- paste(
    "CREATE TABLE person AS
     SELECT DISTINCT id,
            'Patient/' || id AS patient,
            Patient_gender,
            Patient_birthDate
     FROM", csv)
  DBI::dbExecute(con, sql)
  invisible("person")
}

# TODO Consult on issues loading encounter table
load_encounter_duckdb <- function(con, data_dir = "./test-data") {
  csv <- csv_source_duckdb(con, data_dir, "Fall - Kontakt mit einer Gesundheitseinrichtung.csv")
  sql <- paste(
    "CREATE TABLE encounter AS
     SELECT DISTINCT id,
            patient,
            'Encounter/' || id AS Condition_encounter_reference,
            Encounter_class_code, Encounter_period_start, Encounter_period_end
     FROM", csv)
  DBI::dbExecute(con, sql)
  invisible("encounter")
}

#TODO Counsult on issues loading diagnosis table
load_diagnosis_duckdb <- function(con, data_dir = "./test-data") {
  csv <- csv_source_duckdb(con, data_dir, "Diagnose.csv")
  # Keep all diagnosis rows, including duplicates, for quality assessment.
  sql <- paste(
    "CREATE TABLE diagnosis AS
     SELECT id, patient, Condition_encounter_reference,
            Condition_code_codingIcd10gm_code,
            Condition_code_codingOrphanet_code,
            Condition_recordedDate
     FROM", csv)
  DBI::dbExecute(con, sql)
  invisible("diagnosis")
}

load_tracer_reference <- function(con, path, log_file) {
  if (!file.exists(path)) stop("Tracer file not found: ", path, call. = FALSE)
  for (sheet in c("tracer_icd", "tracer_orpha")) {
    data <- readxl::read_excel(path, sheet = sheet, col_types = "text")
    if (sheet == "tracer_icd") data$SEGMENT <- as.integer(data$SEGMENT)
    DBI::dbWriteTable(con, sheet, data)
    write_log(paste("Loaded", sheet, "| columns:", paste(names(data), collapse = ", ")), log_file)
  }
  invisible(TRUE)
}

# Load ORPHA codes and their corresponding parent disorders
load_orpha_hierarchy <- function(con, path, log_file) {
  
  if (!file.exists(path)) {
    stop("ORPHA hierarchy file not found: ", path, call. = FALSE)
  }
  
  hierarchy <- readr::read_csv(path, col_types = cols(.default = col_character()))
  
  DBI::dbWriteTable(con, "orpha_hierarchy", hierarchy)
  
  write_log(paste("Loaded orpha_hierarchy | columns:",
                  paste(names(hierarchy), collapse = ", ")), log_file)
  
  invisible(TRUE)
}
