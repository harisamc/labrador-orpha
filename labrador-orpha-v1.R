setwd("~/Documents/sdu/sdu_II/labrador-orpha/test-data")
library(readr)
library(dplyr)
library(readxl)

# 1. Zählereinheit: Personen
#
#    Wie viele Personen haben eine ORPHA-kodierte Diagnose?
#    (Quelle primäre Fragestellung; S. 23 und S. 27)
#    ___________________________________________________________________
#
#    n_orpha = Anzahl eindeutiger Personen mit passendem ORPHA-Kode
#              (disorder & subtype of disorder)
#    n_icd_code = alle Personen mit mind. 1 ICD-10-Code
#
#    Relative Häufigkeit #1 = (n_orpha / n_icd_code) * 100%


# 2. Zählereinheit: Personen
#
#    Bei wie vielen Personen ist der jeweilige ICD-SE-Kode dokumentiert?
#    (Fragestellung und Berechnung für die Segmente 1 und 2; S. 23-24)
#    ___________________________________________________________________
#
#    n_icd_se = alle Personen mit einem ICD-10-SE Code
#    n_icd_code = alle Personen mit mind. 1 ICD-10-Code
#
#    Relative Häufigkeit #2 = (n_icd_se / n_icd_code) * 100
#    ___________________________________________________________________
#
#    Beide Ausnahmesubkategorien der ICD‐10‐GM nennen wir ICD‐SE‐Kodes,
#    unterscheiden dabei aber die eindeutigen (Segment 1)
#    von den mehrdeutigen (Segment 2)
#
#    Segment 1: (Q78.0, I78.0, G12.0, G36.0, E84;
#                666 + SoD, 774, 70 + SoD, 71211 + SoD, 586). S. 16
#    Segment 2: S. 17


# 3. Zählereinheit: Behandlungsencounter
#
#    Bei welchem Anteil der Fälle mit einem bestimmten ICD-SE-Kode
#    ist zusätzlich ein passender ORPHA-Kode dokumentiert?
#
#    Für jeden ICD-SE-Kode:
#    Bei welchem Anteil der Behandlungsfälle mit diesem ICD-SE-Kode
#    ist auch ein passender ORPHA-Kode dokumentiert?
#
#    (Quelle S. 24, Formel; S. 30, Tabelle 5-1)
#
#    Für jeden ICD-SE-Kode aus Segment 1 oder 2 einzeln berechnen:
#    ___________________________________________________________________
#
#    n_encounter_icd_se = Anzahl verschiedener Fälle mit diesem ICD-SE-Kode
#
#    n_encounter_icd_se_mit_orpha = Anzahl derjenigen Fälle aus n_encounter_icd_se,
#                              bei denen zusätzlich ein laut Kodeliste
#                              passender ORPHA-Kode dokumentiert ist
#
#    ICD-SE-ORPHA-Quote = (n_encounter_icd_se_mit_orpha / n_encounter_icd_se) * 100
#    ___________________________________________________________________
#
#    Beispiel Q78.0:
#    20 Fälle mit Q78.0, davon 5 mit ORPHA:666 oder zugehörigem ORPHA-Subtyp
#    Quote für Q78.0 = (5 / 20) * 100 = 25 %


# 4. Quote je encounter_class
#
#    Wie unterscheidet sich die ICD-SE-ORPHA-Quote zwischen
#    ambulanten und stationären Behandlungsfällen? (S. 26)
#    ___________________________________________________________________
#
#    Quote ambulant = ambulante Fälle mit diesem ICD-SE-Kode und passendem ORPHA-Kode
#                     / alle ambulanten Fälle mit diesem ICD-SE-Kode
#
#    Quote stationär = stationäre Fälle mit diesem ICD-SE-Kode und passendem ORPHA-Kode
#                      / alle stationären Fälle mit diesem ICD-SE-Kode


# 5. Wie verteilen sich die Personen mit einer bestimmten seltenen Erkrankung
#    nach Alter, Geschlecht und Bundesland des Wohnorts?
#
#    Auswertung je ORPHA-Disorder (S. 23) bzw. je ICD-SE-Kode (S. 24),
#    sofern die encounterzahlen ausreichen.



# Data Preparation
# Load diagnosis table and select needed elements
diagnosis <- read_csv("./test-data/Diagnose.csv", col_select = c(
  id, patient, Condition_encounter_reference,
  Condition_code_codingIcd10gm_code, Condition_code_codingOrphanet_code
))

# Load Anlage 1 containing ICD10GM_CODE and ORPHACODE_TEXT
anlage_1 <- read_excel("./docs/labrador-orpha_an_1.xlsx")

# Start issue #1: 
# The test data are lacking SE and ORPHA codes
# Solution #1: 
# Pick 10 distinct ICD-SE codes from the anlage_1 list
# and add them to the test data
# Perform statistics based on added codes

# Handle white spaces 
codes <- trimws(as.character(anlage_1$ICD10GM_CODE))
# Select the first 10 diagnosis rows with an encounter reference
ref <- diagnosis$Condition_encounter_reference
rows <- which(!is.na(ref) & ref != "")[1:10]
# Select the first 10
rows <- rows[1:10]
# Replace the ICD code for the 10 first rows
diagnosis$Condition_code_codingIcd10gm_code[rows] <- codes[1:10]
# End issue #1

#n=diagnosis |>
#  distinct(patient, id) |>
#  count(patient, name = "n_diagnoses")

# Table Diagnose contains the column 'patient' in the format:
# Patient/mii-exa-test-data-patient-X
# To combine tables Diagnose and Patient _ Patientin pseudonymisiert, match the column patient
# TODO add birth year
# There are 50 unique pats; 
# Load Patient table, select elements, prepare link
person <- read_csv("./test-data/Patient _ Patientin pseudonymisiert.csv",
                   col_select = c(id, Patient_gender)) |>
  transmute(id, patient = paste0("Patient/", id), Patient_gender) |>
  distinct()

# Load encounter table, select elements, match the patient column
# Condition_encounter_reference as link
encounter <- read_csv("./test-data/Fall - Kontakt mit einer Gesundheitseinrichtung.csv",
                 col_select = c(id, patient, Encounter_class_code)) |>
  transmute(id, patient, Condition_encounter_reference = paste0("Encounter/", id),
            Encounter_class_code, id) |>
  distinct()

# Merge tables
# Condition_encounter_reference as link
joined_tables <- diagnosis |>
  left_join(person, by = "patient", relationship = "many-to-one") |>
  left_join(encounter, by = c("patient", "Condition_encounter_reference"),
            relationship = "many-to-one")



# Data analysis

# 1. Wie viele Personen haben eine ORPHA-kodierte Diagnose? 
# Remove potential white spaces and convert to character
orpha_code <- trimws(as.character(joined_tables$Condition_code_codingOrphanet_code))
# Identify which indices are not NA
has_orpha <- !is.na(orpha_code) & orpha_code != ""
# Count the non-NA codes
n_orpha <- length(unique(na.omit(joined_tables$patient[has_orpha])))
# 0 patients have an ORPHA code 
# TODO: add some for testing purposes

# Remove potential white spaces and convert to character
icd_code = trimws(as.character(joined_tables$Condition_code_codingIcd10gm_code))

# Identify which indices have are not NA
has_icd = !is.na(icd_code) & icd_code != ""
# Count the non-NA codes
n_icd_code = length(unique(na.omit(joined_tables$patient[has_icd])))
# 27 patients have at least one ICD code

# Calculate the relative frequency
rel_orpha_pct = 100 * (n_orpha/n_icd_code) # 0%

# 2. Wie viele Personen haben den jeweiligen ICD-SE-Kode?
# Identify how many patients have an ICD-SE
icd_se_index <- diagnosis$Condition_code_codingIcd10gm_code %in% anlage_1$ICD10GM_CODE
# Subset
n_icd_se <- length(unique(na.omit(diagnosis$patient[icd_se_index])))
# There are 9 patients who have at least one ICD-SE

# Relative frequency
rel_icd_se_pct = 100 * (n_icd_se/n_icd_code) # 33%

# 3.Wie oft ist im selben Behandlungsfall ein passender ORPHA-Kode dokumentiert?
# Encounter.class: AMB (ambulant) | IMP (stationär)
# Encounter.class == "IMP" ⇒ Encounter.type ∈ {"normalstationaer", "intensivstationaer", …}
# Source: https://medizininformatik-initiative.github.io/kerndatensatz-basis/2026.0.0/de/StructureDefinition-mii-pr-encounter-kontakt-gesundheitseinrichtung.html?utm_source=chatgpt.com

# Identify encounters with an ICD_SE from the anlage_1 list
encounter_refs <- diagnosis$Condition_encounter_reference[icd_se_index]
# Check
n_encounter_icd_se <- length(unique(encounter_refs[!is.na(encounter_refs) & encounter_refs != ""]))

# Look up the expected ORPHA code for each diagnosis using its ICD code
# icd_code
anlage_1_row <- match(icd_code, trimws(as.character(anlage_1$ICD10GM_CODE)))
expected_orpha <- trimws(as.character(anlage_1$OPRHACODE[anlage_1_row]))

# Compare with the ORPHA code actually documented 
observed_orpha <- trimws(as.character(diagnosis$Condition_code_codingOrphanet_code))
# Check for matches: SE & ORPHA
has_match <- !is.na(expected_orpha) & expected_orpha != "" &
  !is.na(observed_orpha) & observed_orpha == expected_orpha

# Count each matching encounter once
encounter_refs_mit_orpha <- diagnosis$Condition_encounter_reference[has_match]
n_encounter_icd_se_mit_orpha <- length(unique(
  encounter_refs_mit_orpha[!is.na(encounter_refs_mit_orpha) & encounter_refs_mit_orpha != ""]
))

# Relative frequency
quote_icd_se_orpha_pct = 100 * (n_encounter_icd_se_mit_orpha / n_encounter_icd_se) # 0%

# 4. Wie unterscheidet sich die Quote (Fragestellung 3) zwischen ambulanten und stationären Fällen? 
#ref <- diagnose$Condition_encounter_reference
ref
class <- encounter$Encounter_class_code[match(ref, encounter$Condition_encounter_reference)]

# Which encounter_class is observed for the anlage_1 SE codes?
table(class[icd_se_index], useNA = "ifany") # IMP 10

encounter_class <- rep(NA_character_, length(class))
encounter_class[class %in% "AMB"] <- "ambulant"
encounter_class[class %in% "IMP"] <- "stationär"

# Function to count encounters
count_encounters <- function(index) {
  ok <- index & !is.na(ref) & ref != "" & !is.na(encounter_class)
  
  encounter <- unique(data.frame(
    icd_se    = factor(icd_code[ok], levels = codes),
    encounter_class = factor(encounter_class[ok], levels = c("ambulant", "stationär")),
    encounter_id    = ref[ok]
  ))
  table(encounter$icd_se, encounter$encounter_class)
  #print(encounter)
}

denominator  <- count_encounters(icd_se_index)
numerator <- count_encounters(has_match)

res <- as.data.frame(denominator, responseName = "n_encounter_icd_se")
names(res)[1:2] <- c("icd_se", "encounter_class")
res$n_encounter_icd_se_mit_orpha <- as.integer(numerator)
res$quote_pct <- with(res, ifelse(
  n_encounter_icd_se > 0,
  100 * n_encounter_icd_se_mit_orpha / n_encounter_icd_se,
  NA_real_
))


res[res$icd_se == codes[1], ]