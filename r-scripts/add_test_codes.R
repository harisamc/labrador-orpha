# r-scripts/add_test_codes.R

# Call inside load_tables(), after importing diagnosis, within dbWithTransaction()
# Only the current run's DuckDB table changes. The source CSVs stay untouched
add_test_codes <- function(con, log_file) {
  # Each row identifies a specific diagnosis in the MII example dataset
  # Columns: patient number, diagnosis number, original ICD, test ICD, test ORPHA
  changes <- tibble::tribble(
    ~patient_no, ~diagnosis_no, ~original, ~icd,    ~orpha,
    30,          1,             "C16.9",   "Q78.0", "666",
     9,          1,             "N83.2",   "Q78.0", NA_character_,
     7,          1,             "J20.9",   "Q78.0", "774", # deliberate mismatch
     8,          1,             "I25.9",   "I78.0", "774",
     5,          1,             "N80.1",   "G12.0", "83420",
     6,          1,             "K29.5",   "G36.0", NA_character_,
     3,          1,             "C21.8",   "E84.0",   "586",
     4,          1,             "C16.9",   "E75.2", "324",
     1,          1,             "B05.3",   "Q78.0", NA_character_,
     1,          2,             "H67.1",   "H67.1", "216828", # same encounter as above
     2,          1,             "C34.1",   "E85",   "693"
  )

  write_log("TEST MODE | Applying synthetic codes to the local DuckDB database.", log_file)
  sql <- "
    UPDATE diagnosis
    SET Condition_code_codingIcd10gm_code = ?,
        Condition_code_codingOrphanet_code = ?
    WHERE id = ?
      AND Condition_code_codingIcd10gm_code = ?
      AND Condition_code_codingOrphanet_code IS NULL"

  for (i in seq_len(nrow(changes))) {
    id <- paste0("mii-exa-test-data-patient-", changes$patient_no[i],
                 "-diagnose-", changes$diagnosis_no[i])
    n <- DBI::dbExecute(con, sql, params = list(
      changes$icd[i], changes$orpha[i], id, changes$original[i]
    ))
    if (n != 1L) stop("Unexpected test data at example ", i, ". Aborting import.")
  }
  write_log("TEST MODE | 10 ICD replacements, 8 ORPHA values added. Synthetic results only.", log_file)
  invisible(TRUE)
}
