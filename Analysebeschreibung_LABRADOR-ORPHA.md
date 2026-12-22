# Analysebeschreibung LABRADOR-ORPHA

Die Analyse zeigt für ein Datenintegrationszentrum (DIZ), wie viele Behandlungsfälle und Personen pro Jahr einen ORPHA-Kode oder einen ICD-10-GM-Kode für eine seltene Erkrankung (ICD-SE) haben. Sie prüft außerdem, wie oft im selben Fall ein passender ORPHA-Kode dokumentiert ist.

**Ablauf**  
Daten laden → Datenqualität prüfen und protokollieren → Fälle und Personen zählen → Ergebnistabellen speichern → HTML-Bericht erstellen

## Allgemeiner Pseudocode

```text
Prüfe, ob alle benötigten Dateien und Spalten vorhanden sind.
Lade die Daten, die Tracerliste und die ORPHA-Hierarchie in DuckDB.
Prüfe die Datenqualität und schreibe die Ergebnisse in die Log-Datei.

Für jede Diagnose im Studienzeitraum
    Suche den zugehörigen Fall derselben Person.
    Prüfe, ob das Diagnosedatum des Falls zwischen Fallbeginn und Fallende liegt.
    Wenn die Diagnose zum Fall passt, ordne sie dem Diagnosejahr zu.
    Andernfalls erfasse den Ausschlussgrund in der Log-Datei.

Für jedes Diagnosejahr
    Zähle alle eingeschlossenen Fälle und Personen.
    Zähle Fälle und Personen mit ORPHA-Kode und mit ICD-SE-Kode jeweils getrennt.
    Prüfe für jeden ICD-SE-Kode, ob im selben Fall ein passender ORPHA-Kode vorliegt.
    Zähle die passenden Fälle und Personen und berechne die Quote je ICD-SE-Kode.

Speichere die Ergebnisse als CSV-Dateien.
Erstelle daraus den HTML-Bericht.
```

## Ablauf in Worten

### 1. Daten laden

`main.R` steuert den Ablauf. Mit `helper_functions.R` prüft es zuerst die Dateinamen und Spaltenüberschriften. Dann lädt `load_duckdb.R` die Daten zu Personen, Behandlungsfällen und Diagnosen in eine temporäre DuckDB-Datenbank.

Zwei Dateien ergänzen die Daten des DIZ.

- `tracer_reference.xlsx` legt fest, welche ICD-SE-Kodes zu Segment 1 oder 2 gehören und welche ORPHA-Kodes jeweils dazu passen.
- `orpha_hierarchy_2026.csv` ordnet ORPHA-Subtypen der übergeordneten Erkrankung zu, sofern eine Zuordnung vorliegt.

Nur wenn `LABRADOR_USE_DUMMY_DATA=true` gesetzt ist, ersetzt `add_test_codes.R` ausgewählte ICD-Kodes und ergänzt ORPHA-Kodes in der Datenbank. Die Eingabedateien bleiben unverändert. Dies soll zum ersten Testlauf an einem DIZ gelöscht werden. 

### 2. Datenqualität prüfen

`quality_assessment.R` prüft unter anderem, ob IDs fehlen oder mehrfach vorkommen, ob sich Diagnosen mit Personen und Fällen verknüpfen lassen und wie häufig ICD- und ORPHA-Kodes fehlen. Es prüft auch die Angaben zu Geschlecht, Geburtsjahr und Diagnosedatum. Die aktuelle Analyse verwendet Geschlecht und Geburtsjahr nicht. TODO: Im Team klären, ob das nur fürs ORPHA-Dashboard relevant ist. 

Für die Auswertung bleiben Diagnosen vom **01.01.2022 bis einschließlich 30.06.2025**. Die Log-Datei zeigt, wie viele Diagnosen vor oder nach diesem Zeitraum liegen oder kein verwertbares Datum haben.

### 3. Fälle und Personen zählen

`query_tables.R` prüft für jede Diagnose, ob Person und Fallreferenz übereinstimmen und das Diagnosedatum in den Behandlungszeitraum fällt. Der erste und der letzte Behandlungstag zählen mit. Das Skript protokolliert je Jahr, wie viele Diagnosen es einschließt und aus welchen Gründen es andere ausschließt.

**Was zählt als Fall?** Eine Person mit drei Diagnosen im selben Fall zählt im jeweiligen Jahr einmal als Fall und einmal als Person. Bei zwei verschiedenen Fällen im selben Jahr zählt sie zweimal als Fall und einmal als Person.

Die Gesamtzahlen umfassen alle Fälle und Personen mit mindestens einer eingeschlossenen Diagnose. Dafür ist kein bestimmter Kode erforderlich. Für die ICD-SE-Zählung muss der ICD-Kode genau mit einem Eintrag der Tracerliste übereinstimmen.

Ein **passendes Paar** liegt vor, wenn bei derselben Person im selben Fall und Diagnosejahr ein ICD-SE-Kode und mindestens ein dazu passender ORPHA-Kode dokumentiert sind. Die Kodes dürfen in verschiedenen Diagnosezeilen stehen. Für die Paarbildung gilt die Tracerliste. Für die Auswertung nach Erkrankung fasst das Skript zusätzlich die zugeordneten ORPHA-Subtypen zusammen.

**ICD-SE-ORPHA-Quote je Kode und Jahr** = 100 × Fälle mit diesem ICD-SE-Kode und passendem ORPHA-Kode / alle Fälle mit diesem ICD-SE-Kode.

Wenn 5 von 20 Fällen mit Q78.0 einen passenden ORPHA-Kode haben, beträgt die Quote 25 %.

### 4. Ergebnisse speichern und Bericht erstellen

Für jeden Lauf legt `main.R` einen eigenen Unterordner in `output/` an. `query_tables.R` speichert sechs CSV-Dateien. Anschließend schließt `main.R` die Datenbank, entfernt den temporären Datenbankordner und erstellt mit `report.Rmd` den HTML-Bericht.

| Datei | Inhalt |
|---|---|
| `LABRADOR-ORPHA.log` | Ablauf, Laufzeiten, Qualitätsprüfungen und Ausschlussgründe |
| `annual_counts.csv` | Fälle und Personen pro Jahr, insgesamt und nach Kodierung |
| `orpha_quote.csv` | Fälle, Personen, passende Paare und fallbezogene Quote je ICD-SE-Kode und Jahr |
| `orpha_counts.csv` | Fälle und Personen je einzelnem ORPHA-Kode und Jahr |
| `orpha_disorder_counts.csv` | Fälle und Personen je Erkrankung und Jahr einschließlich zugeordneter Subtypen |
| `icd_se_by_class.csv` | ICD-SE-Auswertung nach Kontaktklasse, etwa ambulant oder stationär |
| `non_reported_codes.csv` | Referenzkodes ohne Vorkommen im gesamten Auswertungszeitraum |
| `report.html` | Jahresübersicht nach den Tabellen 5-1 und 5-2 des Studienprotokolls sowie Details je Erkrankung und ICD-SE-Kode |

Im Bericht bedeutet **0**, dass es in diesem Jahr eingeschlossene Diagnosen gab, aber keinen Treffer für die jeweilige Zeile. Ein **–** bedeutet, dass es im ausgewerteten Teil des Jahres keine eingeschlossenen Diagnosen gab.


## Technische Abhängigkeiten

Für den Start mit Docker Compose enthält das Docker-Image bereits R, die benötigten R-Pakete und Pandoc.

| Abhängigkeit | Aufgabe |
|---|---|
| Docker und Docker Compose | Starten die Analyse und verbinden den Container mit den lokalen Ordnern für Eingaben, Ergebnisse und temporäre Daten. |
| R 4.4.3 | Führt die Analyseskripte aus. Diese Version verwenden das Docker-Image und die CI. |
| `DBI` und `duckdb` | Stellen die Datenbankverbindung her, laden die CSV-Daten und führen die SQL-Abfragen aus. |
| `readr` | Liest die CSV-Kopfzeilen und die ORPHA-Hierarchie ein. |
| `readxl` | Liest die beiden Tabellenblätter der Tracerliste ein. |
| `dplyr` | Stellt Funktionen zur Datenverarbeitung in R bereit. Die Zählungen erfolgen in DuckDB. |
| `rmarkdown`, `knitr`, `htmltools` und Pandoc | Erstellen aus den Ergebnistabellen und der Vorlage `report.Rmd` den HTML-Bericht. |
| `xml2` (optional) | Wird nur benötigt, um die ORPHA-Hierarchie aus der XML-Datei neu zu erstellen. |

## To-do-Liste

### Datenschutz und kleine Fallzahlen

- [ ] **k-Anonymität klären.** Klären, für welche Merkmalskombinationen k-Anonymität gelten soll und wie viele unterschiedliche Personen jede Gruppe mindestens umfassen muss.
- [ ] **Kleine Zahlen behandeln.** Festlegen, ab welcher Fall- bzw. Personenzahl ein Wert ausgewiesen werden darf und wie unterdrückte Werte gekennzeichnet werden. Sie müssen von einer echten Null und von fehlenden Jahresdaten unterscheidbar sein.
- [ ] **Ausgaben prüfen.** Die vereinbarten Regeln auf CSV-Dateien, HTML-Bericht und Logdatei anwenden. Prüfen, ob sich unterdrückte Werte aus Summen, anderen Tabellen oder Prozentangaben zurückrechnen lassen.

### Geschlecht und Geburtsjahr

Die Qualitätsprüfung berücksichtigt bereits das Geschlecht und leitet das Geburtsjahr ab. Die Ergebnistabellen enthalten bislang keine Aufschlüsselung nach diesen Merkmalen.

- [ ] **Geschlecht.** Im Team klären, welche Ergebnisse nach Geschlecht ausgewertet werden sollen und wie fehlende oder widersprüchliche Angaben berücksichtigt werden.
- [ ] **Geburtsjahr und Alter.** Entscheiden, ob das Geburtsjahr für eine Auswertung nach Altersgruppen genutzt werden soll. Falls ja, die Altersgruppen und den Bezugszeitpunkt festlegen, etwa die erste passende Diagnose im jeweiligen Jahr.

