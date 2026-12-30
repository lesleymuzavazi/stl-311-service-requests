# St. Louis 311 Service Requests: Where Do Residents Wait Longest?
Author: Lesley Muzavazi

Which City of St. Louis 311 requests and neighborhoods wait longest for the city to close a request, and is the open backlog growing? This project answers that for a city operations manager using 235,943 public service requests from January 1, 2025 to December 29, 2026.

## Data
City of St. Louis open data, Citizens' Service Bureau (CSB) Service Requests: https://www.stlouis-mo.gov/data/datasets/dataset.cfm?id=5
Neighborhood names: https://www.stlouis-mo.gov/data/vocabularies/vocabulary.cfm?id=1
The raw yearly CSV files and the cleaned request table are not stored here. Download `csb.zip` from the city page, unzip the 2025 and 2026 files, and run the steps below to rebuild everything.

## Tools
SQLite 3.45 (SQL with CTEs and window functions), Python 3 (loading and export), Power BI Desktop with DAX.

## Repository layout
```
01_project_plan.md     question, stakeholder, data inventory, milestones
02_findings.md         what the data covers, data problems, first findings, limits
03_powerbi_plan.md     model, DAX measures and report pages
scripts/load_raw.py    loads the city CSVs into a staging table (all text)
scripts/run_sql.py     runs a .sql file and saves tagged results as CSV
scripts/export_powerbi.py  exports clean CSVs for Power BI
sql/01_clean.sql       one row per request, typed columns, flags
sql/02_validation.sql  checks to read before trusting results
sql/03_analysis.sql    close times, year comparison, neighborhoods, backlog, repeats
results/               CSV output of every validation and analysis query
data/                  neighborhoods.csv and dim_problem.csv (the request table is rebuilt by the scripts)
```

## Reproduce
```bash
python3 scripts/load_raw.py stl311.db 2025.csv 2026.csv
python3 scripts/load_neighborhoods.py stl311.db data/neighborhoods.csv
python3 scripts/run_sql.py stl311.db sql/01_clean.sql
python3 scripts/run_sql.py stl311.db sql/02_validation.sql results
python3 scripts/run_sql.py stl311.db sql/03_analysis.sql results
python3 scripts/export_powerbi.py stl311.db data
```

## Key findings
See `02_findings.md`. Independent analysis of public data; not a City of St. Louis project.

## Copyright
© 2026 Lesley Muzavazi. All rights reserved. The SQL, scripts, write-ups and dashboard design in this repository are shared so employers can review my work. They may not be copied, republished or presented as someone else's work without my written permission. The underlying 311 request data belongs to the City of St. Louis.
