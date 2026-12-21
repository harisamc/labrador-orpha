# r-scripts/quality_assessment.R

#PSEUDOCODE:

# Assess data quality, prepare variables for analysis and report findings
# to the log file.

# 1. Assess the person table:
#    - Remove leading and trailing whitespaces.
#    - Count unique, missing and repeated patient IDs.
#    - Standardize gender values and report their distribution per patient.
#    - Derive birth years from YYYY, YYYY-MM and YYYY-MM-DD formats.
#    - Report missing and unexpected birth date formats.
#
# 2. Assess the diagnosis table:
#    - Remove leading and trailing whitespaces and treat empty values as missing.
#    - Check whether patient and encounter references exist in their
#      corresponding tables.
#    - Count recorded, missing and distinct ICD-10-GM and ORPHA codes.
#    - Validate diagnosis dates and extract calendar dates from timestamps.
#    - Report missing and invalid dates, including up to five examples.
#
# 3. Filter diagnoses by study period:
#    - Retain diagnoses recorded between 01.01.2022 and 30.06.2025 inclusive.
#    - Report diagnoses before and after the study period,
#      as well as diagnoses with missing or invalid dates.
#
# 4. Assess the encounter table:
#    - Remove leading and trailing whitespaces.
#    - Count unique, missing and repeated encounter IDs.
#    - Check whether patient references exist in the person table.
#    - Count encounters with and without a linked diagnosis.
#    - Report encounter class distribution among linked encounters,
#      provided no conflicting class assignments exist.
#
# 5. Perform quality assessments on the entire data extract.
#    Use the study-period subset for subsequent analysis in query_tables.R.


# Assesses person: patients IDs (p), gender (g) and birth date (dob) completeness
# derives birth year and reports to log
assess_person <- function(con, log_file) {
  dbExecute(con, "
    CREATE TEMP VIEW person_clean AS
    SELECT NULLIF(trim(id), '') AS pid,
           CASE lower(NULLIF(trim(Patient_gender), ''))
             WHEN 'male' THEN 'male'
             WHEN 'female' THEN 'female'
             ELSE CASE WHEN NULLIF(trim(Patient_gender), '') IS NOT NULL THEN 'other' END
           END AS gender,
           NULLIF(trim(Patient_birthDate), '') AS dob
    FROM person")

  # Keep the birth-year rule for YYYY, YYYY-MM and YYYY-MM-DD
  dbExecute(con, "
    CREATE TEMP VIEW person_assessed AS
    SELECT *, CASE WHEN regexp_full_match(dob, '[0-9]{4}(-(0[1-9]|1[0-2])(-[0-9]{2})?)?')
                   THEN CAST(left(dob, 4) AS INTEGER) END AS birth_year
    FROM person_clean")

  p <- dbGetQuery(con, "
    SELECT count(*) AS total, count(*) - count(pid) AS missing_id,
           count(birth_year) AS derived, count(*) - count(dob) AS absent,
           count(dob) - count(birth_year) AS unexpected
    FROM person_assessed")

  g <- dbGetQuery(con, "
    WITH patients AS (
      SELECT pid, count(*) AS n,
             CASE WHEN count(DISTINCT gender) > 1 THEN 'other'
                  ELSE min(gender) END AS gender_group
      FROM person_clean WHERE pid IS NOT NULL GROUP BY pid
    )
    SELECT count(*) AS ids, count(*) FILTER (WHERE n > 1) AS repeated,
           count(*) FILTER (WHERE gender_group = 'male') AS male,
           count(*) FILTER (WHERE gender_group = 'female') AS female,
           count(*) FILTER (WHERE gender_group = 'other') AS other,
           count(*) - count(gender_group) AS absent
    FROM patients")

  write_log(paste("Person | loaded rows:", p$total, "| unique patient IDs:", g$ids,
                  "| rows missing ID:", p$missing_id, "| IDs with multiple rows:", g$repeated), log_file)
  write_log(paste("Person | gender by patient | male:", g$male, "| female:", g$female,
                  "| other:", g$other, "| missing:", g$absent), log_file)
  write_log(paste("Person | birth year derived:", p$derived, "| missing:", p$absent,
                  "| unexpected format:", p$unexpected), log_file)
}

# Assesses diagnoses: 
# handles whitespaces, selects diagnosis date, counts ids, encounters and diagnoses; 
# reports to log
#TODO: what to do with unexpected diagnosis dates?
assess_diagnosis <- function(con, log_file) {
  # Validate the timestamp but keep the site's calendar day without timezone conversion
  dbExecute(con, "
    CREATE TEMP TABLE diagnosis_assessed AS
    WITH cleaned AS (
      SELECT NULLIF(trim(patient), '') AS patient,
             NULLIF(trim(Condition_encounter_reference), '') AS encounter_ref,
             NULLIF(trim(Condition_code_codingIcd10gm_code), '') AS icd,
             NULLIF(trim(Condition_code_codingOrphanet_code), '') AS orpha,
             NULLIF(trim(Condition_recordedDate), '') AS raw_date
      FROM diagnosis
    )
    SELECT *, CASE WHEN regexp_full_match(raw_date,
      '[0-9]{4}-[0-9]{2}-[0-9]{2}([T ]([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9]([.][0-9]+)?)?(Z|[+-]([01][0-9]|2[0-3]):?[0-5][0-9])?)?')
      THEN try_cast(left(raw_date, 10) AS DATE) END AS diagnosis_date
    FROM cleaned")

  # Check each reference separately; the analysis below requires both to match
  d <- dbGetQuery(con, "
    SELECT count(*) AS total, count(p.patient) AS known,
           count(DISTINCT p.patient) AS patients,
           count(d.patient) - count(p.patient) AS unknown_patient,
           count(*) - count(d.patient) AS missing_patient,
           count(e.encounter_ref) AS linked,
           count(*) - count(d.encounter_ref) AS missing_ref,
           count(d.encounter_ref) - count(e.encounter_ref) AS unknown_ref,
           count(icd) AS icds, count(DISTINCT icd) AS unique_icd,
           count(orpha) AS orphas, count(DISTINCT orpha) AS unique_orpha,
           count(diagnosis_date) FILTER (WHERE length(raw_date) = 10) AS dates,
           count(diagnosis_date) FILTER (WHERE length(raw_date) > 10) AS stamps,
           count(*) - count(raw_date) AS missing_date,
           count(raw_date) - count(diagnosis_date) AS invalid
    FROM diagnosis_assessed d
    LEFT JOIN (SELECT DISTINCT trim(patient) AS patient FROM person) p ON d.patient = p.patient
    LEFT JOIN (SELECT DISTINCT trim(Condition_encounter_reference) AS encounter_ref FROM encounter) e
      ON d.encounter_ref = e.encounter_ref")

  write_log(paste("Diagnosis | known patient:", d$known, "| unknown:", d$unknown_patient,
                  "| missing:", d$missing_patient, "| unique patients:", d$patients), log_file)
  write_log(paste("Diagnosis |", d$linked, "of", d$total, "rows link to an encounter",
                  "| missing reference:", d$missing_ref, "| unknown reference:", d$unknown_ref), log_file)
  write_log(paste("Diagnosis | ICD-10-GM | filled:", d$icds, "| missing:", d$total - d$icds,
                  "| distinct:", d$unique_icd), log_file)
  write_log(paste("Diagnosis | ORPHA | filled:", d$orphas, "| missing:", d$total - d$orphas,
                  "| distinct:", d$unique_orpha), log_file)
  write_log(paste("Diagnosis | date only:", d$dates, "| timestamp:", d$stamps,
                  "| missing:", d$missing_date, "| invalid:", d$invalid), log_file)
# Reports unexpected
  examples <- dbGetQuery(con, "
    SELECT DISTINCT raw_date FROM diagnosis_assessed
    WHERE diagnosis_date IS NULL AND regexp_full_match(raw_date, '[0-9TZtz/:+., -]{1,40}')
    ORDER BY raw_date LIMIT 5")
  if (nrow(examples)) {
    write_log(paste("Unexpected date examples:", paste(examples$raw_date, collapse = ", ")), log_file)
  }
}

# Filter the study period: 01.01.2022 - 30.06.2025
# TODO: Is this already defined in the data definition? If so, delete section. 
filter_study_period <- function(con, log_file) {
  dbExecute(con, "
    CREATE TEMP VIEW diagnosis_study AS
    SELECT * FROM diagnosis_assessed
    WHERE diagnosis_date >= DATE '2022-01-01' AND diagnosis_date < DATE '2025-07-01'")

  x <- dbGetQuery(con, "
    SELECT (SELECT count(*) FROM diagnosis_study) AS included,
           count(*) FILTER (WHERE diagnosis_date < DATE '2022-01-01') AS early,
           count(*) FILTER (WHERE diagnosis_date >= DATE '2025-07-01') AS late,
           count(*) - count(diagnosis_date) AS unusable
    FROM diagnosis_assessed")
  write_log(paste("Study period | included:", x$included, "| before start:", x$early,
                  "| after end:", x$late, "| unusable date:", x$unusable), log_file)
}


# Assess encounter: handle whitespaces, counts unique, missing and repeated encounter IDs (eid)
# checks linkage to patients and diagnoses, reports encounter class counts for encounters
# with a diagnosis
#TODO: check dates
assess_encounter <- function(con, log_file) {
  dbExecute(con, "
    CREATE TEMP VIEW encounter_clean AS
    SELECT NULLIF(trim(id), '') AS eid, NULLIF(trim(patient), '') AS patient,
           NULLIF(trim(Condition_encounter_reference), '') AS encounter_ref,
           NULLIF(trim(Encounter_class_code), '') AS class_code
    FROM encounter")

  e <- dbGetQuery(con, "
    SELECT count(*) AS total, count(DISTINCT eid) AS ids, count(*) - count(eid) AS missing_id,
           (SELECT count(*) FROM (SELECT eid FROM encounter_clean
             WHERE eid IS NOT NULL GROUP BY eid HAVING count(*) > 1)) AS repeated,
           count(p.patient) AS linked, count(*) - count(e.patient) AS missing_patient,
           count(e.patient) - count(p.patient) AS unknown_patient
    FROM encounter_clean e
    LEFT JOIN (SELECT DISTINCT trim(patient) AS patient FROM person) p ON p.patient = e.patient")
  write_log(paste("Encounter | loaded rows:", e$total, "| unique IDs:", e$ids,
                  "| rows missing ID:", e$missing_id, "| repeated IDs:", e$repeated), log_file)
  write_log(paste("Encounter | known patient:", e$linked, "| missing:", e$missing_patient,
                  "| unknown:", e$unknown_patient), log_file)


  classes <- dbGetQuery(con, "
    WITH linked AS (
      SELECT DISTINCT eid, class_code FROM encounter_clean
      WHERE eid IS NOT NULL AND encounter_ref IN (SELECT encounter_ref FROM diagnosis_assessed)
    )
    SELECT coalesce(class_code, 'missing') AS label, count(*) AS n,
           (SELECT count(DISTINCT eid) FROM linked) AS ids
    FROM linked GROUP BY class_code ORDER BY label")
  n <- if (nrow(classes)) classes$ids[1] else 0
  write_log(paste("Encounter | unique encounters with diagnosis:", n,
                  "| without diagnosis:", e$ids - n), log_file)
  if (sum(classes$n) > n) {
    write_log("Encounter | Class distribution skipped because a linked ID has conflicting classes.", log_file)
  } else if (n > 0) {
    write_log(paste("Encounter | class among linked encounters |",
                    paste(classes$label, classes$n, sep = ": ", collapse = " | ")), log_file)
  }
}
