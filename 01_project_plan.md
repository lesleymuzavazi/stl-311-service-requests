# St. Louis 311 Service Requests: Project Plan
Author: Lesley Muzavazi
Status: data loaded and core SQL analysis done (December 2026). Power BI dashboard in progress.

## 1. Problem statement
The City of St. Louis takes residents' service requests (potholes, trash, vacant buildings, streetlights and more)
through its Citizens' Service Bureau (CSB). This project asks: **which types of requests and which neighborhoods wait
longest for the city to close a request, and where is the open backlog growing?** The stakeholder is the CSB director,
or a city operations manager who sets service targets and decides where to send crews. The decision it supports is
where to add crews or set a service-level target, by request type and area.

Supporting questions:
1. How long does each request type take to close (median and 90th percentile days), and is that getting better or worse year over year?
2. For the same request type, which neighborhoods wait longer than the city median? (Comparing like with like removes the effect of different request mixes.)
3. How many requests are still open at the end of each month, and which city departments hold them?
4. Which addresses report the same problem again within 30 days of a request being closed (a sign the first fix did not hold)?

Why this is not a tutorial project: real, messy city data; a named decision maker; SQL work that needs date math,
CTEs and window functions (backlog by month, repeat problems, percentiles); and a local story.

## 2. Data inventory
| Item | Detail | Verified? |
|---|---|---|
| Source | City of St. Louis open data, "CSB Service Requests" (dataset page id=5) | Yes, page read Dec 29, 2026 |
| Format | Zip of CSV files, updated weekly; also an Open311 API (needs an API key, 1,000 records per call) | Yes |
| Grain | One row per service request (REQUESTID) | From field list; check in file |
| Fields (22) | REQUESTID, DATETIMEINIT, DATETIMECLOSED, DATECANCELLED, DATEINVTDONE, PRJCOMPLETEDATE, STATUS, PROBLEMCODE, PLAIN_ENGLISH_NAME_FOR_PROBLEMCODE, GROUP, DESCRIPTION, EXPLANATION, CALLERTYPE, SUBMITTO, PROBADDRESS, PROBADDTYPE, PROBCITY, PROBZIP, NEIGHBORHOOD (number), WARD (number), SRX, SRY | Yes, from the city's field list |
| Years covered | Not stated on the page | Unknown until the file is opened |
| Newest record | Not stated on the page | Unknown |
| File size | Not stated on the page | Unknown |
| License | No license or terms text on the page | Unknown; cite the city as the source |

Question to field map:
- Q1 time to close: DATETIMEINIT, DATETIMECLOSED, PLAIN_ENGLISH_NAME_FOR_PROBLEMCODE, GROUP
- Q2 neighborhood gaps: NEIGHBORHOOD (needs a lookup of the 79 neighborhood names), WARD, problem type
- Q3 backlog: DATETIMEINIT, DATETIMECLOSED, DATECANCELLED, STATUS, SUBMITTO
- Q4 repeat problems: PROBADDRESS, PROBLEMCODE, DATETIMEINIT, DATETIMECLOSED

Known limitations to check once the file is in hand:
- "Closed" may mean the paperwork was closed, not that the problem was fixed. Treat time to close as a service measure, not proof of a repair.
- Cancelled requests are included and must be separated from closed ones.
- WARD is labelled against 2010 ward boundaries. The city cut its wards from 28 to 14 in 2023, so ward numbers may mean different areas before and after. Neighborhood is the safer area for trends.
- NEIGHBORHOOD is a number; names come from a separate city list.
- Coordinates are Web Mercator (EPSG:3857), not latitude and longitude, so maps need a conversion.
- Request volume reflects who calls, not only where problems are. Low counts in an area do not mean fewer problems.

## 3. Milestones (minimum complete version first)
1. Get the data: download the zip, record years covered, newest date, row counts.
2. Load into SQLite: a raw staging table, then a cleaned table with proper dates, a status flag (closed, cancelled, open) and days to close.
3. Validation queries: duplicates on REQUESTID, close before open, missing dates, outliers.
4. Core analysis queries: Q1 to Q4 with CTEs and window functions; results saved as CSV.
5. Power BI plan: star schema (fact_request, dim_date, dim_problem, dim_neighborhood, dim_department), DAX measures, three report pages.
6. Write-up: GitHub README and portfolio project card.

Optional extensions, only after the minimum version is done: a map page, a simple forecast of monthly volume, a weather join.
