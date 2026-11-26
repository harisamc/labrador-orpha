# LABRADOR-ORPHA – Verteilte Analysen

LABRADOR-ORPHA hat zwei Ziele:<br>
(i) ein ORPHA-Dashboard zu erstellen (Zuständigkeit FDPG);<br>
(ii) verteilte deskriptive Analysen durchzuführen.<br>

Dieses Repository soll die verteilten Analysen beschreiben. Zunächst soll ein Skript für die Auswertung an einem DIZ-Standort (Charité) entwickelt werden.

**Auswertungszeitraum:** 01.01.2022 bis 30.06.2025. Für Jahresergebnisse wird anhand des Diagnosedatums innerhalb jedes Kalenderjahres neu gezählt. Das Ergebnis für 2025 umfasst Januar bis Juni. Alle Zähler und Nenner beziehen sich auf denselben Standort und Zeitraum. Bei einem Nenner von 0 soll der Prozentwert `NA` sein [**TODO:** issue handling].

## Fragestellungen

Die Seitenangaben beziehen sich auf das [Studienprotokoll LABRADOR-ORPHA](<./labrador-orpha_sp.pdf>).

### 1. Wie viele Personen haben eine ORPHA-kodierte Diagnose? (S. 23 und 27)

Für jede Erkrankung zählt `n_orpha` alle Personen mit dem ORPHA-Kode (ORPHA: „Disorder“ & „Disorder Subtype“). Eine Person mit X ORPHA-Codes Kodes soll X-mal zählt werden [**TODO:** issue handling]. Der Nenner `n_icd_code` umfasst alle Personen mit mindestens einer beliebigen ICD-10-GM-Diagnose.

`rel_orpha_pct = 100 * n_orpha / n_icd_code`

### 2. Wie viele Personen haben den jeweiligen ICD-SE-Kode? (S. 23–24)

Für jeden ICD-SE-Kode der Datensatztabelle (`labrador-orpha_dst.xlsx`) zählt `n_icd_se` alle Personen, bei denen dieser Kode mindestens einmal dokumentiert ist. Der Nenner ist derselbe wie in Frage 1.

Das `Segment` gibt an, ob ein ICD-SE-Kode für eine oder mehrere seltene Erkrankungen steht.

| `segment` | Bedeutung | Beispiel |
| --- | --- | --- |
| 1 | Der ICD-SE-Kode bezeichnet genau eine seltene Erkrankung. | Q78.0 (Osteogenesis imperfecta) |
| 2 | Der ICD-SE-Kode umfasst mehrere, ausschließlich seltene Erkrankungen. | E75.2 |

`rel_icd_se_pct = 100 * n_icd_se / n_icd_code`

### 3. Wie oft ist im selben Behandlungsfall ein passender ORPHA-Kode dokumentiert? (S. 24 und 30)

- `n_fall_icd_se` zählt alle Behandlungsfälle mit dem jeweiligen ICD-SE-Kode.
- `n_fall_icd_se_mit_orpha` zählt diejenigen dieser Fälle, in denen zusätzlich mindestens ein laut Kodeliste passender ORPHA-Kode dokumentiert ist.

Jede Fall-ID zählt pro ICD-SE-Kode einmal. Haben beispielsweise 20 Fälle den Kode Q78.0 und 5 davon zusätzlich einen passenden ORPHA-Kode, beträgt die Quote 25%.

`quote_icd_se_orpha_pct = 100 * n_fall_icd_se_mit_orpha / n_fall_icd_se`

### 4. Wie unterscheidet sich die Quote in 3. zwischen ambulanten und stationären Fällen? (S. 26)

Die `fallklasse` wird aus `Encounter_class_code` abgeleitet (AMB vs. IMP). Teilstationäre Fälle zählen zur stationären Gruppe (IMP). Für jeden ICD-SE-Kode wird die Quote aus Frage 3 zweimal berechnet, jeweils mit Zähler und Nenner aus derselben Fallklasse.

- `quote_ambulant_pct` berücksichtigt nur ambulante Fälle.
- `quote_stationaer_pct` berücksichtigt stationäre einschließlich teilstationärer Fälle.

### 5. Wie verteilen sich die Personen nach Alter, Geschlecht und Bundesland? (S. 23–24) - ORPHA-Dashboard [**TODO:** TBD]

Bei ausreichenden Fallzahlen wird für jede Diagnosegruppe aus Frage 1 oder 2 eine eigene Verteilung je Merkmal berechnet. Die Merkmale sind `altersgruppe`, `geschlecht` und `bundesland` des Wohnorts.

- `n_personen_diagnose` zählt alle Personen in der jeweiligen Diagnosegruppe.
- `n_personen_gruppe` zählt die Personen in einer Kategorie des Merkmals. Fehlende Angaben sollen als eigene Kategorie ausgewiesen werden. [**TODO:** issue handling].

## Jahrestabellen für die Standortauswertung

Die Tabellen sind Vorlagen für einen DIZ-Standort. `N` steht für die noch zu berechnende Anzahl. Die Zuordnung zum Jahr erfolgt anhand des Diagnosedatums. Die Spalte für 2025 umfasst Januar bis Juni.

## Ergebnistabellen - Struktur: Tabelle 5-1. Fälle und Personen am DIZ-Standort nach Jahr (S. 29-32)

| Ergebnisgröße | Beschreibung | 2022 | 2023 | 2024 | 2025 (Jan.–Jun.) |
| --- | --- | ---: | ---: | ---: | ---: |
| Fälle | Alle Behandlungsfälle im Datenbestand | N | N | N | N |
| Personen | Alle Personen im Datenbestand | N | N | N | N |
| ORPHA-kodierte Fälle | Fälle mit ORPHA-Kode, insgesamt und je ORPHA-Disorder-Kode | N | N | N | N |
| ORPHA-kodierte Personen | Personen mit ORPHA-Kode, insgesamt und je ORPHA-Disorder-Kode | N | N | N | N |
| ICD-SE-Fälle | Fälle mit ICD-SE-Tracerdiagnose, insgesamt und je ICD-SE-Kode | N | N | N | N |
| Personen mit ICD-SE | Personen mit ICD-SE-Tracerdiagnose, insgesamt und je ICD-SE-Kode | N | N | N | N |
| ICD-SE-Fälle mit passendem ORPHA-Kode | Fälle mit ICD-SE-Tracerdiagnose und passendem ORPHA-Kode im selben Fall, insgesamt und je ICD-SE-Kode | N | N | N | N |
| Personen mit ORPHA-kodierter ICD-SE-Diagnose | Personen mit ICD-SE-Tracerdiagnose und passendem ORPHA-Kode, insgesamt und je ICD-SE-Kode | N | N | N | N |

### Tabelle 5-2. Ambulante und stationäre ICD-SE-Fälle nach Jahr

Gezählt werden Behandlungsfälle. Jede Zeile wird insgesamt und je ICD-SE-Kode ausgewertet. Teilstationäre Fälle zählen zur stationären Gruppe.

| Ergebnisgröße | 2022 | 2023 | 2024 | 2025 (Jan.–Jun.) |
| --- | ---: | ---: | ---: | ---: |
| Alle Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |
| Ambulante Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |
| Stationäre Fälle mit ICD-SE-Tracerdiagnose | N | N | N | N |

## Hypothesen zur ICD-SE-ORPHA-Quote (S. 26)

- **Stationär:** Mit zunehmender ORPHA-Kodierung und Übermittlung an die DIZ steigt die Quote im vierten Quartal 2025 auf über 50 %.
- **Ambulant:** Die Quote steigt langsamer und bleibt bis Ende 2025 unter 50 %.

Die Prüfung beider Hypothesen erfordert Daten bis zum 31.12.2025. Der aktuelle Auswertungszeitraum endet am 30.06.2025.

## Issue Handling

**TODO:**
