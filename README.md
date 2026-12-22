# LABRADOR-ORPHA – Verteilte Analysen

LABRADOR-ORPHA umfasst das ORPHA-Dashboard des Forschungsdatenportals für Gesundheit (FDPG) und die verteilten deskriptiven Analysen. Dieses Repository enthält aktuell die Auswertung für ein Datenintegrationszentrum (DIZ). Jeder Standort führt die Analyse lokal aus und erhält eigene Ergebnistabellen.

Der **Auswertungszeitraum** reicht vom 01.01.2022 bis zum 30.06.2025. Das Diagnosedatum bestimmt das Jahr. Für 2025 zählen nur Januar bis Juni.

> **Stand der Auswertung:** Die mitgelieferte Konfiguration ist für synthetische Testdaten vorgesehen. Die Unterdrückung kleiner Fallzahlen ist noch offen. 

## Starten mit Docker

Voraussetzungen sind Git und eine laufende Docker-Installation mit Docker Compose. Das Image enthält R, die benötigten R-Pakete und Pandoc.

### 1. Repository herunterladen

```bash
git clone https://github.com/harisamc/labrador-orpha.git
cd labrador-orpha
mkdir -p output work
```

### 2. Starten mit Docker

Voraussetzung: Docker ist installiert und läuft.

1. Repository herunterladen und in den Projektordner wechseln.
2. Default Analyse starten:

   ```bash
   docker compose run --build --rm analysis
   ```

Das Docker-Image wird automatisch gebaut. Die Ergebnisse werden
in einem zeitgestempelten Unterordner unter `output/` gespeichert.

### 3. Analyse starten

Die Analyse liest die CSV-Dateien aus `test-data/`. Über die Umgebungsvariable `LABRADOR_USE_DUMMY_DATA` kann entschieden werden, ob synthetische ICD- und ORPHA-Kodes ergänzt werden sollen. Die CSV-Dateien bleiben unverändert. Da die ursprünglichen Testdaten keine Kodes für seltene Erkrankungen enthielten, wurden synthetische ICD- und ORPHA-Kodes ergänzt, um die Entwicklung und Überprüfung der Auswertungslogik zu ermöglichen. 

**`false` (Standard)** – die Analyse verwendet die Kodes aus den Eingabedateien.

```bash
docker compose run --rm analysis
```

**`true` (nur für synthetische Testdaten)** – das Skript ersetzt ausgewählte ICD-Kodes und ergänzt ORPHA-Kodes. Damit lassen sich auch passende Kodepaare testen.

```bash
docker compose run --rm -e LABRADOR_USE_DUMMY_DATA=true analysis
```

Die Log-Datei zeigt `Synthetic code modification`, welche Einstellung aktiv war.

### 4. Ergebnisse 

Jeder Lauf erzeugt unter `output/` einen neuen Ordner mit Zeitstempel. Öffnen Sie dort `report.html` im Browser. Die CSV-Dateien und das Protokoll liegen im selben Ordner.

| Datei | Inhalt |
| --- | --- |
| `report.html` | Tabellen 5-1 und 5-2 für einen Standort sowie Einzelansichten je Erkrankung und ICD-SE-Kode |
| `LABRADOR-ORPHA.log` | Laufzeiten, Datenqualität, Warnungen und Gründe für den Ausschluss von Diagnosen |
| `annual_counts.csv` | Fall- und Personenzahlen pro Jahr, darunter Personen mit mindestens einem ICD-Kode |
| `orpha_counts.csv` | Fälle und Personen je dokumentiertem ORPHA-Kode und Jahr |
| `orpha_disorder_counts.csv` | Fälle und Personen je Erkrankung einschließlich zugeordneter Subtypen |
| `orpha_quote.csv` | Fälle und Personen je ICD-SE-Kode, passende Paare und fallbezogene ORPHA-Quote |
| `icd_se_by_class.csv` | Fall- und Personenzahlen sowie ORPHA-Quoten nach Kontaktklasse und ICD-SE-Kode |
| `icd_se_by_class_total.csv` | Fall- und Personenzahlen sowie ORPHA-Quoten nach Kontaktklasse über alle ICD-SE-Kodes hinweg |
| `non_reported_codes.csv` | Referenzkodes ohne Vorkommen im gesamten Auswertungszeitraum |

Im Bericht bedeutet **0**, dass im betreffenden Jahr Diagnosen eingeschlossen wurden, aber kein Treffer für diese Zeile vorlag. Ein **–** bedeutet, dass es in diesem Jahr keine eingeschlossenen Diagnosen gab.

## Alternative – Start ohne Docker

Die Analyse wurde mit R 4.4.3 getestet. Für den HTML-Bericht muss Pandoc für R erreichbar sein. Öffnen Sie ein Terminal im Projektordner und installieren Sie die R-Pakete einmalig.

```bash
Rscript -e 'install.packages(c("DBI", "duckdb", "readr", "readxl", "dplyr", "knitr", "rmarkdown", "htmltools"), repos = "https://cloud.r-project.org")'
```

Für die unveränderten Eingabedaten genügt `Rscript main.R`. Für einen Test mit ergänzten Kodes verwenden Sie unter macOS oder Linux folgenden Befehl.

```bash
LABRADOR_USE_DUMMY_DATA=true Rscript main.R
```

## Ordner und Einstellungen

Beim direkten Start mit R liest `main.R` die folgenden Umgebungsvariablen. Docker Compose verbindet die lokalen Ordner mit den angegebenen Pfaden im Container.

| Variable | Standard beim Start mit R | Im Container |
| --- | --- | --- |
| `LABRADOR_DATA_DIR` | `./test-data` | `/data` (nur lesbar) |
| `LABRADOR_OUTPUT_DIR` | `./output` | `/output` |
| `LABRADOR_WORK_DIR` | `./work` | `/work` |
| `LABRADOR_DIZ_NAME` | `DIZ 1` | `DIZ Test` |
| `LABRADOR_USE_DUMMY_DATA` | `false` | `false` |

Die aktuelle `compose.yaml` legt die lokalen Ordner direkt unter `volumes` fest. Eine `.env`-Datei ist für den Testlauf nicht erforderlich. Der Container läuft mit Benutzer- und Gruppen-ID 1000 und benötigt Schreibrechte für `output/` und `work/`. Nach der Auswertung schließt das Skript DuckDB und entfernt den temporären Datenbankordner dieses Laufs.

## Eingabedaten und Referenztabellen

Das Skript prüft vor dem Import die Dateinamen und die erforderlichen Spalten der drei CSV-Dateien.

| Datei | Inhalt |
| --- | --- |
| `Patient _ Patientin pseudonymisiert.csv` | Personen-ID, Geschlecht und Geburtsdatum |
| `Fall - Kontakt mit einer Gesundheitseinrichtung.csv` | Fall-ID, Person, Kontaktklasse, Beginn und Ende des Falls |
| `Diagnose.csv` | Personen- und Fallreferenz, ICD-10-GM-Kode, ORPHA-Kode und Diagnosedatum |

Die [Tracerliste](docs/tracer_reference.xlsx) enthält zwei Tabellenblätter. `tracer_icd` ordnet die ICD-SE-Kodes den Segmenten 1 und 2 zu. `tracer_orpha` enthält die passenden ICD-ORPHA-Paare. Ein ICD-Kode zählt als ICD-SE, wenn er genau mit einem Eintrag der Tracerliste übereinstimmt.

Die [ORPHA-Hierarchie](docs/orpha_hierarchy_2026.csv) ordnet Subtypen der übergeordneten Erkrankung zu. Diese Zuordnung dient der Auswertung nach Erkrankung. Welche Paare für die Quote zählen, legt die Tracerliste fest. Beispiel: ORPHA:666 als Disorder beinhaltet mehrere Subtype of Disorder ORPHA:codes wie ORPHA:...

## Analysebeschreibung

Die [Analysebeschreibung](Analysebeschreibung_LABRADOR-ORPHA.md) erläutert den Ablauf, die Datenprüfung und die Abhängigkeiten. Die [Zählregeln](docs/LABRADOR-ORPHA_Zaehlregeln.html) enthalten die SQL-Abfragen zu den einzelnen Kennzahlen. Öffnen Sie die HTML-Datei lokal im Browser und klicken Sie auf eine Kennzahl.

## Fragestellungen

Die Seitenangaben beziehen sich auf das [Studienprotokoll](docs/labrador-orpha_sp.pdf). In die Jahresauswertung gehen nur Diagnosen ein, die derselben Person und demselben Fall zugeordnet sind und zwischen Fallbeginn und Fallende liegen. Beide Grenztage zählen mit.

### 1. Wie viele Personen haben eine ORPHA-kodierte Diagnose? (S. 23 und 27)

Pro Erkrankung und Jahr zählt jede Person einmal, auch wenn mehrere zugehörige Subtypen dokumentiert sind. Eine Person kann bei mehreren Erkrankungen vorkommen. Für die Gesamtzahl zählt sie pro Jahr einmal.

### 2. Wie viele Personen haben eine ICD-SE-Diagnose? (S. 23–24)

Für jeden ICD-SE-Kode zählt jede Person mit mindestens einer entsprechenden Diagnose im Jahr einmal.

| Segment | Bedeutung | Beispiel |
| --- | --- | --- |
| 1 | Der ICD-SE-Kode bezeichnet eine bestimmte seltene Erkrankung. | Q78.0 |
| 2 | Der ICD-SE-Kode umfasst mehrere seltene Erkrankungen. | E75.2 |

Für die relativen Häufigkeiten der Fragen 1 und 2 ist als Nenner die Zahl der Personen mit mindestens einer ICD-10-GM-Diagnose vorgesehen. Die Spalte `persons_with_icd` enthält diesen Wert. Die beiden Prozentwerte werden derzeit nicht separat ausgegeben. Vor der Berechnung ist zu klären, wie Personen mit ausschließlich ORPHA-kodierten Diagnosen im Zähler behandelt werden.

### 3. Wie oft ist im selben Fall ein passender ORPHA-Kode dokumentiert? (S. 24 und 30)

Beide Kodes müssen für dieselbe Person im selben Fall und Diagnosejahr vorliegen. Sie dürfen in verschiedenen Diagnosezeilen stehen. Jeder Fall zählt je ICD-SE-Kode und Jahr einmal.

**ICD-SE-ORPHA-Quote** = 100 × Fälle mit diesem ICD-SE-Kode und passendem ORPHA-Kode / alle Fälle mit diesem ICD-SE-Kode.

Haben 5 von 20 Fällen mit Q78.0 zusätzlich einen passenden ORPHA-Kode, beträgt die Quote 25 %. Die CSV enthält nur beobachtete Kombinationen von Jahr und ICD-SE-Kode.

### 4. Wie unterscheidet sich die Quote zwischen ambulanten und stationären Fällen? (S. 26)

Zähler und Nenner beziehen sich jeweils auf dieselbe Kontaktklasse. Der Bericht zeigt ambulante (`AMB`) und stationäre Fälle (`IMP`). Teilstationäre Fälle lassen sich anhand von `IMP` allein nicht getrennt erkennen. Die Gesamtzahl umfasst auch andere Kontaktklassen.

### 5. Wie verteilen sich die Personen nach Alter, Geschlecht und Bundesland? (S. 23–24)

Diese Auswertung ist offen. Die Qualitätsprüfung berücksichtigt bereits Geschlecht und Geburtsjahr. Das Bundesland des Wohnorts wird derzeit nicht eingelesen.

## Jahrestabellen für einen DIZ-Standort

Die Vorlagen zeigen den Aufbau des Berichts. `N` steht für die jeweilige Anzahl.

### Tabelle 5-1. Fälle und Personen nach Diagnosejahr

| Ergebnisgröße | Beschreibung | 2022 | 2023 | 2024 | 2025 (Jan.–Jun.) |
| --- | --- | ---: | ---: | ---: | ---: |
| Fälle | Fälle mit mindestens einer eingeschlossenen Diagnose | N | N | N | N |
| Personen | Personen mit mindestens einer eingeschlossenen Diagnose | N | N | N | N |
| ORPHA-kodierte Fälle | Fälle mit ORPHA-Kode, insgesamt und je ORPHA-Disorder-Kode | N | N | N | N |
| ORPHA-kodierte Personen | Personen mit ORPHA-Kode, insgesamt und je ORPHA-Disorder-Kode | N | N | N | N |
| ICD-SE-Fälle | Fälle mit ICD-SE-Tracerdiagnose, insgesamt und je ICD-SE-Kode | N | N | N | N |
| Personen mit ICD-SE | Personen mit ICD-SE-Tracerdiagnose, insgesamt und je ICD-SE-Kode | N | N | N | N |
| ICD-SE-Fälle mit passendem ORPHA-Kode | Fälle mit ICD-SE-Tracerdiagnose und passendem ORPHA-Kode im selben Fall, insgesamt und je ICD-SE-Kode | N | N | N | N |
| Personen mit ORPHA-kodierter ICD-SE-Diagnose | Personen mit ICD-SE-Tracerdiagnose und passendem ORPHA-Kode, insgesamt und je ICD-SE-Kode | N | N | N | N |

### Tabelle 5-2. Ambulante und stationäre ICD-SE-Fälle nach Jahr

Gezählt werden Behandlungsfälle. Jede Zeile wird insgesamt und je ICD-SE-Kode ausgewertet.

| Ergebnisgröße | 2022 | 2023 | 2024 | 2025 (Jan.–Jun.) |
| --- | ---: | ---: | ---: | ---: |
| Alle Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |
| Ambulante Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |
| Stationäre Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |

## Hypothesen zur ICD-SE-ORPHA-Quote (S. 26)

- **Stationär:** Mit zunehmender ORPHA-Kodierung und Übermittlung an die DIZ steigt die Quote im vierten Quartal 2025 auf über 50 %.
- **Ambulant:** Die Quote steigt langsamer und bleibt bis Ende 2025 unter 50 %.

Die Prüfung beider Hypothesen erfordert Daten bis zum 31.12.2025. Der aktuelle Auswertungszeitraum endet am 30.06.2025.

## Datenschutz und offene Punkte

Die aktuelle Version gibt auch kleine Fall- und Personenzahlen aus. Eine k-Anonymisierung ist noch nicht umgesetzt. Vor einer Weitergabe sind Schwellenwerte und Regeln für CSV-Dateien, Bericht und Protokoll festzulegen. Das Protokoll kann Beispiele für fehlerhafte Datumsangaben enthalten.

Ergänzende Aufgaben stehen in der [To-do-Liste der Analysebeschreibung](Analysebeschreibung_LABRADOR-ORPHA.md#to-do-liste). Bitte verwenden Sie für öffentliche Fehlermeldungen ausschließlich synthetische Beispiele.
