# r-scripts/helper_functions.R

# PSEUDOCODE:

# Helper functions for logging, input validation and execution monitoring.
#
# 1. Create a separate timestamped output directory and log file for each run.
#
# 2. Write timestamped messages to the log file and console.
#
# 3. Define the expected input CSV filenames and required columns.
#
# 4. Check whether the input directory is accessible and all required
#    CSV files are present.
#
# 5. Check CSV headers for missing or duplicated required columns.
#    Stop execution if any requirements are not met.
#
# 6. Execute individual analysis steps using run_step():
#    - Log the start of each step.
#    - Record warnings and errors.
#    - Measure execution time.
#    - Report table dimensions if the result is a dataframe.
#    - Return the result upon successful execution.


# Write one timestamped entry to the log file and the console.
write_log <- function(text, log_file) {
  timestamp <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")
  entry <- paste(timestamp, text, sep = " | ")
  if (startsWith(text, "DONE")) {
    entry <- paste0(entry, "\n")
  }
  
  cat(entry, "\n", file = log_file, append = TRUE, sep = "")
  message(entry)
}

# Create a separate output folder and log file for this run.
start_log <- function(output_dir) {
  if (!dir.exists(output_dir) && !dir.create(output_dir, recursive = TRUE)) {
    stop("Could not create output folder: ", output_dir, call. = FALSE)
  }
  
  timestamp <- format(Sys.time(), "%Y-%m-%d_%H-%M-%S")
  run_dir <- tempfile(pattern = paste0(timestamp, "_"), tmpdir = output_dir)
  
  if (!dir.create(run_dir)) {
    stop("Could not create run folder: ", run_dir, call. = FALSE)
  }
  
  log_file <- file.path(run_dir, "LABRADOR-ORPHA.log")
  write_log(paste("Run started. Log file:", log_file, "\n"), log_file)
  
  log_file
}


# Define the required CSV filenames and the columns used by each loader.
input_schema <- function() {
  list(
    "Patient _ Patientin pseudonymisiert.csv" = c(
      "id",
      "Patient_gender",
      "Patient_birthDate"
    ),
    "Fall - Kontakt mit einer Gesundheitseinrichtung.csv" = c(
      "id",
      "patient",
      "Encounter_class_code",
      "Encounter_period_start",
      "Encounter_period_end"
    ),
    "Diagnose.csv" = c(
      "id",
      "patient",
      "Condition_encounter_reference",
      "Condition_code_codingIcd10gm_code",
      "Condition_code_codingOrphanet_code",
      "Condition_recordedDate"
    )
  )
}


# Check that all required files are present before reading any CSV headers.
check_input_files <- function(data_dir) {
  expected <- names(input_schema())
  
  if (!dir.exists(data_dir)) {
    stop(
      "Input folder does not exist: ", data_dir,
      "\nWorking directory: ", getwd(),
      call. = FALSE
    )
  }
  
  if (file.access(data_dir, 4) != 0) {
    stop("Cannot read input folder: ", data_dir, call. = FALSE)
  }
  
  entries <- list.files(data_dir, all.files = TRUE, no.. = TRUE)
  found <- entries[file_test("-f", file.path(data_dir, entries))]
  missing <- setdiff(expected, found)
  
  if (length(missing) > 0) {
    found_text <- if (length(found) > 0) {
      paste(found, collapse = "\n  ")
    } else {
      "(none)"
    }
    
    stop(
      "Missing input files in ", data_dir, ":\n  ",
      paste(missing, collapse = "\n  "),
      "\nFiles actually found:\n  ", found_text,
      call. = FALSE
    )
  }
  
  invisible(TRUE)
}


# Log the original CSV headers and check them against the required columns
check_input_headers <- function(data_dir, log_file) {
  schema <- input_schema()
  problems <- character()
  
  for (filename in names(schema)) {
    header <- read_csv(
      file.path(data_dir, filename),
      n_max = 0,
      name_repair = "minimal",
      show_col_types = FALSE
    )
    
    actual <- names(header)
    required <- schema[[filename]]
    missing <- setdiff(required, actual)
    repeated <- intersect(required, actual[duplicated(actual)])
    
    if (length(missing) == 0 && length(repeated) == 0) {
      write_log(sprintf(
        "%s | All required columns present: %s",
        filename, paste(required, collapse = ", ")
      ), log_file)
    }
    
    if (length(missing) > 0) {
      problems <- c(problems, sprintf(
        "%s | Required column(s) not found: %s. Check the CSV header.",
        filename, paste(missing, collapse = ", ")
      ))
    }
    
    if (length(repeated) > 0) {
      problems <- c(problems, sprintf(
        "%s | Required column(s) appear more than once: %s. Check the CSV header.",
        filename, paste(repeated, collapse = ", ")
      ))
    }
  }
  
  if (length(problems) > 0) {
    stop(paste(problems, collapse = "\n"), call. = FALSE)
  }
  
  invisible(TRUE)
}

# Run a step, log its outcome, and return its result
# Run a step, measure execution time, log its outcome and return its result
run_step <- function(label, action, log_file) {
  write_log(paste("START", label), log_file)
  
  start_time <- Sys.time()
  
  result <- tryCatch(
    withCallingHandlers(
      force(action),
      warning = function(w) {
        write_log(paste("WARNING", label, "-", conditionMessage(w)), log_file)
        invokeRestart("muffleWarning")
      }
    ),
    error = function(e) {
      write_log(paste("ERROR", label, "-", conditionMessage(e)), log_file)
      stop(e)
    }
  )
  
  elapsed <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
  
  if (is.data.frame(result)) {
    write_log(sprintf("DONE %s | %d rows x %d columns | %.3f seconds",
                      label, nrow(result), ncol(result), elapsed), log_file)
  } else {
    write_log(sprintf("DONE %s | %.3f seconds",
                      label, elapsed), log_file)
  }
  
  result
}