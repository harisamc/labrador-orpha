#orpha-hierarchy-mapping/build_orpha_hierarchy.R

library(xml2)
library(readr)
# Run once from the project root to rebuild the lookup. Requires xml2 and readr.
# Source: Orphanet (c) 2026, CC BY 4.0, https://creativecommons.org/licenses/by/4.0/
# https://www.orphacode.org/pack-nomenclature/
# Put the extracted ORPHAnomenclature_en_2026.xml in docs/.
# This extracts selected fields. No ICD mapping or clinical exclusions are applied.
xml <- xml2::read_xml("docs/ORPHAnomenclature_en_2026.xml")
stopifnot(startsWith(xml2::xml_attr(xml, "ExtractionDate"), "2026-06-23"))
records <- xml2::xml_find_all(xml, "/JDBOR/DisorderList/Disorder")
field <- function(path) xml2::xml_text(xml2::xml_find_first(records, path))

# Aggregation is for reporting. Inactive codes may point to a replacement.
# Only keep an explicit, applicable target. Leave other targets blank.
target <- "./AggregationLevelSection/AggregationLevelList/AggregationLevel[AggregationLevelStatus='Applicable']/OrphaCode"
stopifnot(all(xml2::xml_find_num(records, paste0("count(", target, ")")) <= 1))
lookup <- data.frame(
  ORPHACODE = field("./OrphaCode"),
  ORPHACODE_TEXT = field("./Name"),
  ORDO_LEVEL = field("./ClassificationLevel/Name"),
  STATUS = field("./Totalstatus"),
  DISORDER_ORPHACODE = field(target),
  SOURCE_DATE = "2026-06-23"
)
stopifnot(!anyDuplicated(lookup$ORPHACODE))
parent <- match(lookup$DISORDER_ORPHACODE, lookup$ORPHACODE)
stopifnot(all(lookup$ORDO_LEVEL[parent[!is.na(lookup$DISORDER_ORPHACODE)]] == "Disorder"))
lookup$DISORDER_TEXT <- lookup$ORPHACODE_TEXT[parent]
readr::write_csv(lookup, "docs/orpha_hierarchy_2026.csv", na = "")
