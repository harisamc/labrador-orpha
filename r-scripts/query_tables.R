#r-scripts/query_tables.R

# PSEUDOCODE
#
# 1. Retrieve ICD-SE codes, their segment information and corresponding ORPHA codes
#    from the tracer reference tables.
#
# 2. Extract encounter start dates, end dates and encounter classes (inpatient vs outpatient).
#
# 3. For each diagnosis within the study period:
#    - Identify the corresponding encounter using patient and encounter ID.
#    - Check whether the diagnosis date falls within the encounter window.
#    - Keep eligible diagnoses and log reasons for exclusion.
#
# 4. For each ICD-SE code:
#    - Check whether an appropriate ORPHA code was recorded for the
#      same patient, encounter and diagnosis year.
#    - Mark the ICD-SE encounter as paired or unpaired.
#
# 5. For each diagnosis year, count distinct encounters and persons:
#    - Overall.
#    - With an ORPHA code.
#    - With an ICD-SE code.
#    - With an appropriate ICD-SE–ORPHA pair.
#    Additionally, count persons with at least one ICD diagnosis.
#
# 6. Calculate counts and ORPHA quotes for each ICD-SE code.
#
# 7. Count encounters and persons for each recorded ORPHA code.
#
# 8. Map ORPHA subtypes to their corresponding parent disorders
#    and count distinct encounters and persons per disorder.
#
# 9. Repeat ICD-SE counts and ORPHA quotes by encounter class.
#
# 10. Identify reference codes that never occurred during the study period.
#
# 11. Export all results as CSV files.


# # Appropriate ICD-ORPHA pairs are hardcoded
# # If more than one ORPHA code is paired with an ICD-code, it means that
# # the ORPHA Subtype of Disorder Category was added
# 
# #TODO: Extend the list
# segment_1 <- list(
#   "Q78.0" = c("666", "216828", "216820", "216812", "216804", "216796"),
#   "I78.0" = "774",
#   "G12.0" = c("70", "83420", "83419", "83418", "83330"),
#   "G36.0" = c("71211", "592869", "592856", "592850"),
#   "E84" = "586"
# )
# segment_2 <- list(
#   "E75.2" = c("324", "333", "355", "487", "646"),
#   "E85" = "693" 
# )


query_tables <- function(con, log_file) {
  dbExecute(con, "
    CREATE TEMP VIEW tracers AS
    SELECT DISTINCT SEGMENT AS segment, trim(ICD10GM_CODE) AS icd
    FROM tracer_icd")

  dbExecute(con, "
    CREATE TEMP VIEW pairs AS
    SELECT DISTINCT trim(ICD10GM_CODE) AS icd, trim(ORPHACODE) AS orpha
    FROM tracer_orpha")

  write_log("ICD-SE source: tracer_icd and tracer_orpha | ORPHA totals include all recorded codes", log_file)

  # Compare calendar dates as recorded at the site, including both endpoints
  # TODO: Handle date cases where dates are in unexpected formats
  dbExecute(con, "
    CREATE TEMP VIEW periods AS
    SELECT NULLIF(trim(patient), '') AS patient,
           NULLIF(trim(Condition_encounter_reference), '') AS ref,
           try_cast(left(trim(Encounter_period_start), 10) AS DATE) AS first_day,
           try_cast(left(trim(Encounter_period_end), 10) AS DATE) AS last_day,
           NULLIF(upper(trim(Encounter_class_code)), '') AS class_code
    FROM encounter WHERE NULLIF(trim(id), '') IS NOT NULL")

  # EXISTS asks whether periods contains at least one row with the same patient, 
  # encounter ref, and a date window containing a diagnosis date (check if diag date falls within
  # encounter window)
  dbExecute(con, "
    CREATE TEMP TABLE checked_dx AS
    SELECT year(d.diagnosis_date) AS yr, d.patient, d.encounter_ref AS ref, d.icd,
           NULLIF(trim(regexp_replace(d.orpha, '^ORPHA:', '', 'i')), '') AS orpha,
           CASE
             WHEN EXISTS (SELECT 1 FROM periods e
               WHERE e.patient = d.patient AND e.ref = d.encounter_ref
                 AND d.diagnosis_date BETWEEN e.first_day AND e.last_day)
               THEN 'included'
             WHEN EXISTS (SELECT 1 FROM periods e
               WHERE e.patient = d.patient AND e.ref = d.encounter_ref
                 AND e.first_day <= e.last_day)
               THEN 'outside encounter'
             WHEN EXISTS (SELECT 1 FROM periods e
               WHERE e.patient = d.patient AND e.ref = d.encounter_ref)
               THEN 'missing or invalid encounter dates'
             ELSE 'no matching patient and encounter'
           END AS reason
    FROM diagnosis_study d")

  checks <- dbGetQuery(con, "
    SELECT yr, reason, count(*) AS n FROM checked_dx
    GROUP BY yr, reason ORDER BY yr, reason")
  for (i in seq_len(nrow(checks))) {
    write_log(paste("Diagnosis rows |", checks$yr[i], "|", checks$reason[i], "|", checks$n[i]), log_file)
  }

  dbExecute(con, "
    CREATE TEMP VIEW annual_dx AS
    SELECT yr, patient, ref, icd, orpha FROM checked_dx WHERE reason = 'included'")

  # An ICD-SE code is marked as paired if the mapped ORPHA code is recorded
  # for the same patient, encounter, and diagnosis year
  dbExecute(con, "
    CREATE TEMP TABLE icd_cases AS
    WITH matches AS (
      SELECT DISTINCT yr, patient, ref, p.icd
      FROM annual_dx d JOIN pairs p ON d.orpha = p.orpha
      WHERE ref IS NOT NULL
    )
    SELECT DISTINCT d.yr, d.patient, d.ref, d.icd, m.ref IS NOT NULL AS paired
    FROM annual_dx d JOIN tracers t ON t.icd = d.icd
    LEFT JOIN matches m ON d.yr = m.yr AND d.patient = m.patient
                       AND d.ref = m.ref AND d.icd = m.icd")

  # Count all eligible persons before filtering for any codes.
  # Keep the general ICD denominator separate in case some persons have no ICD.
  # Calculate annual counts of distinct encounters and persons overall,
  # with ORPHA codes, with ICD-SE codes, and with matching ICD-SE–ORPHA pairs
  annual <- dbGetQuery(con, "
  WITH diagnosis_counts AS (
    SELECT
      yr,
      COUNT(DISTINCT ref) AS total_encounters,
      COUNT(DISTINCT patient) AS total_persons,
      COUNT(DISTINCT patient) FILTER (WHERE NULLIF(trim(icd), '') IS NOT NULL) AS persons_with_icd,
      COUNT(DISTINCT ref) FILTER (WHERE orpha IS NOT NULL) AS orpha_encounters,
      COUNT(DISTINCT patient) FILTER (WHERE orpha IS NOT NULL) AS orpha_persons
    FROM annual_dx
    GROUP BY yr
  ),
  tracer_counts AS (
    SELECT
      yr,
      COUNT(DISTINCT ref) AS icd_se_encounters,
      COUNT(DISTINCT patient) AS icd_se_persons,
      COUNT(DISTINCT ref) FILTER (WHERE paired) AS paired_encounters,
      COUNT(DISTINCT patient) FILTER (WHERE paired) AS paired_persons
    FROM icd_cases
    GROUP BY yr
  )
  SELECT
    yr AS study_year,
    COALESCE(total_encounters, 0) AS total_encounters,
    COALESCE(total_persons, 0) AS total_persons,
    COALESCE(persons_with_icd, 0) AS persons_with_icd,
    COALESCE(orpha_encounters, 0) AS orpha_encounters,
    COALESCE(orpha_persons, 0) AS orpha_persons,
    COALESCE(icd_se_encounters, 0) AS icd_se_encounters,
    COALESCE(icd_se_persons, 0) AS icd_se_persons,
    COALESCE(paired_encounters, 0) AS paired_encounters,
    COALESCE(paired_persons, 0) AS paired_persons
  FROM diagnosis_counts
  LEFT JOIN tracer_counts USING (yr)
  WHERE total_encounters > 0 OR total_persons > 0
  ORDER BY yr")

  # Group only observed codes, keep encounters with a 0% quote
  orpha_quote <- dbGetQuery(con, "
    SELECT c.yr AS diagnosis_year, t.segment, t.icd AS icd10gm_code,
           count(DISTINCT c.ref) AS n_encounter_icd_se,
           count(DISTINCT c.patient) AS n_person_icd_se,
           count(DISTINCT c.ref) FILTER (WHERE paired) AS n_encounter_icd_se_mit_orpha,
           count(DISTINCT c.patient) FILTER (WHERE paired) AS n_person_icd_se_mit_orpha,
           round(100.0 * n_encounter_icd_se_mit_orpha / nullif(n_encounter_icd_se,0),2) AS orpha_quote_pct
    FROM icd_cases c JOIN tracers t ON t.icd = c.icd
    GROUP BY c.yr, t.segment, t.icd ORDER BY c.yr, t.segment, t.icd")

  by_orpha <- dbGetQuery(con, "
    SELECT yr AS diagnosis_year, orpha AS orphacode,
           count(DISTINCT ref) AS encounters, count(DISTINCT patient) AS persons
    FROM annual_dx WHERE orpha IS NOT NULL
    GROUP BY yr, orpha ORDER BY yr, orpha")

  # Count distinct encounters and persons per ORPHA disorder,
  # including its associated subtypes
  by_disorder <- dbGetQuery(con, "
    SELECT d.yr AS diagnosis_year, h.DISORDER_ORPHACODE AS disorder_orphacode,
           h.DISORDER_TEXT AS disorder_text,
           count(DISTINCT d.ref) AS encounters, count(DISTINCT d.patient) AS persons
    FROM annual_dx d JOIN orpha_hierarchy h ON d.orpha = h.ORPHACODE
    WHERE h.DISORDER_ORPHACODE IS NOT NULL
    GROUP BY d.yr, h.DISORDER_ORPHACODE, h.DISORDER_TEXT
    ORDER BY d.yr, h.DISORDER_ORPHACODE")

  # Studienprotokoll Table 5-2. Give each encounter one class (AMB vs IMP), even if rows repeat.
  # Keep all reported classes
  dbExecute(con, "
    CREATE TEMP VIEW encounter_classes AS
    SELECT patient, ref,
           CASE WHEN count(DISTINCT class_code) > 1 THEN 'CONFLICT'
                ELSE coalesce(min(class_code), 'UNKNOWN')
           END AS encounter_class
    FROM periods
    GROUP BY patient, ref")
  # Count distinct encounters and persons by diagnosis year and encounter class,
  # both per ICD-SE code and across all ICD-SE codes ("ALL").
  # Calculate the corresponding counts with matching ORPHA codes and ORPHA quotes.
  # Overall counts are exported separately to avoid double counting across tracers.
  by_class <- dbGetQuery(con, "
    WITH classified AS (
      SELECT c.yr, c.patient, c.ref, t.segment, c.icd, c.paired, e.encounter_class
      FROM icd_cases c JOIN encounter_classes e USING (patient, ref)
      JOIN tracers t ON c.icd = t.icd
    ),
    cases AS (
      SELECT * FROM classified
      UNION ALL
      SELECT yr, patient, ref, NULL, 'ALL', paired, encounter_class FROM classified
    )
    SELECT c.yr AS diagnosis_year, c.encounter_class, c.segment, c.icd AS icd10gm_code,
           count(DISTINCT c.ref) AS n_encounter_icd_se,
           count(DISTINCT c.patient) AS n_person_icd_se,
           count(DISTINCT c.ref) FILTER (WHERE paired) AS n_encounter_icd_se_mit_orpha,
           count(DISTINCT c.patient) FILTER (WHERE paired) AS n_person_icd_se_mit_orpha,
           round(100.0 * n_encounter_icd_se_mit_orpha / nullif(n_encounter_icd_se,0),2) AS orpha_quote_pct
    FROM cases c
    GROUP BY c.yr, c.encounter_class, c.segment, c.icd
    ORDER BY c.yr, c.encounter_class, c.segment NULLS FIRST, c.icd")

  # Count which reference codes never occurre across the entire study
  # Compare with the small result tables, without scanning diagnoses again.
  reference <- dbGetQuery(con, "
    SELECT DISTINCT p.orpha, h.DISORDER_ORPHACODE AS disorder_code
    FROM pairs p LEFT JOIN orpha_hierarchy h ON h.ORPHACODE = p.orpha")
  icds <- dbGetQuery(con, "SELECT icd FROM tracers")$icd

  missing_codes <- function(type, expected, observed) {
    absent <- sort(setdiff(expected, observed), na.last = NA)
    write_log(sprintf("%s | %d reference codes with no occurrence in the study period",
                      type, length(absent)), log_file)
    data.frame(code_type = rep(type, length(absent)), code = absent)
  }

  non_reported <- rbind(
    missing_codes("ICD-SE", icds, orpha_quote$icd10gm_code),
    missing_codes("ORPHA", reference$orpha, by_orpha$orphacode),
    missing_codes("DISORDER", reference$disorder_code, by_disorder$disorder_orphacode)
  )
  save_counts <- function(data, filename) {
    path <- file.path(dirname(log_file), filename)
    write.csv2(data, path, row.names = FALSE, na = "NA")
    write_log(paste("Saved", path), log_file)
  }
  
  save_counts(annual, "annual_counts.csv")
  save_counts(orpha_quote, "orpha_quote.csv")
  save_counts(by_orpha, "orpha_counts.csv")
  save_counts(by_disorder, "orpha_disorder_counts.csv")
  save_counts(non_reported, "non_reported_codes.csv")
  # Counts per ICD-SE code and encounter class
  save_counts(
    subset(by_class, icd10gm_code != "ALL"),
    "icd_se_by_class.csv"
  )
  
  # Overall distinct counts per encounter class across all ICD-SE codes
  save_counts(
    subset(by_class, icd10gm_code == "ALL",
           select = -c(segment, icd10gm_code)),
    "icd_se_by_class_total.csv"
  )
  #browser()  # Pause execution to inspect intermediate tables
  #orpha_quote
}
