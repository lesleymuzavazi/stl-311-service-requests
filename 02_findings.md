# St. Louis 311 Requests: What the Data Covers and First Findings
Author: Lesley Muzavazi. Data as of 6:00 AM on December 29, 2026. Every number here comes from the queries in `sql/03_analysis.sql`; the result files are in `results/`.

## The question
Which request types and neighborhoods wait longest for the city to close a 311 request, and is the open backlog growing?
Stakeholder: the Citizens' Service Bureau director or a city operations manager deciding where to add crews and which service targets to set.

## What the data covers
- Source: City of St. Louis open data, CSB Service Requests, files 2025.csv and 2026.csv (downloaded December 29, 2026).
- 254,977 rows, which is 235,943 unique requests. The files repeat 19,034 rows (some requests appear up to 21 times), so step 1 keeps one row per request ID.
- Requests created from January 1, 2025 to December 29, 2026.
- 244 request types, 61 departments, 79 residential neighborhoods plus 9 parks and cemeteries, 14 wards.
- 28 columns (6 more than the city's field list: GRANDPARENT_ID, GRANDPARENT_NODE, PARENT_ID, PARENT_NODE, PROBLEMSID, PUBLICRESOLUTION).
- Status: 194,606 closed (82.5%), 25,682 cancelled (10.9%), 15,655 still open (6.6%).
- 4,910 nuisance complaints are a "logging" service that the city closes automatically on submit (4,399 closed within one minute), so they are left out of every response-time number.

## Data problems found and how they were handled
| Problem | Handling |
|---|---|
| Files are Windows-1252 text, not UTF-8 | Read with the right encoding |
| 19,034 repeated rows | Keep one row per REQUESTID (ROW_NUMBER) |
| Nuisance complaints close themselves | Flag `is_logging_only` and exclude from timing |
| 1,707 requests have no plain-English type name | Use the short problem code instead |
| Neighborhood and ward have typos ('0', 'P', '56o', '08MEN'S LOCKER ROOM') | Keep only valid codes; 2,492 requests have no neighborhood |
| 2 requests close before they open | Excluded from timing |
| 386 map points fall outside the city | Latitude and longitude left blank |
| No requests from before 2025 | Backlog counts only include 2025 and later requests (see finding 4) |

## First findings
1. **Most requests close fast, a few wait months.** Citywide, half of closed requests close within 3.9 days, but 1 in 10 takes 57.7 days or more (189,943 closed requests).
2. **Inspections are the slowest work.** Sidewalk, ramp and curb inspections take a median of 171.8 days, only 7.4% close within 30 days, and 1,172 are still open. City tree inspections close within 30 days only 23.8% of the time, with 1,566 still open. Snow and ice requests and missed trash pickups close almost entirely within 30 days.
3. **Service got a little faster in 2026.** Comparing the same window each year (January 1 to November 29), the share of requests closed within 30 days rose from 76.3% to 78.5%. Graffiti improved most (30.9% to 65.3%), then abandoned vehicles (55.5% to 72.9%) and water problems (76.7% to 91.9%). Weeds and grass got worse (78.4% to 65.2%) while those requests rose from 6,073 to 7,932.
4. **The backlog is not growing once you count it fairly.** A simple month-end count of open requests rose from 11,804 in February 2026 to 16,887 in September 2026, but that is partly because the data has no pre-2025 requests, so the count can only pile up over time. Counting only requests created in the previous 365 days, the backlog went from 12,502 (December 2025) to 11,191 (November 2026), with a peak of 13,076 in August 2026.
5. **Old open requests sit with two departments.** Of 15,504 open requests today, 11,666 are over 90 days old and 4,786 are over a year old. Forestry holds 4,494 open (1,616 over a year) and the Street Department 4,514 (1,096 over a year).
6. **Some neighborhoods wait longer for the same work.** For each request, compare its close time with the citywide median for the same request type. Citywide, about half should be slower. Across the 74 neighborhoods with 500 or more closed requests, the share slower than the median runs from 36.9% in Patch to 61.7% in DeBaliviere Place. The fastest five are all on the south side (Patch, Carondelet, Boulevard Heights, Bevo Mill, Holly Hills). The slowest five are DeBaliviere Place, Visitation Park, Academy, Skinker DeBaliviere and Shaw.
7. **Missed trash pickups come back.** 12.8% of "trash container not emptied" requests (1,965 of 15,328) were followed by a new request at the same address within 30 days of the first one closing. Illegal dumping reports (12.6%) and animal law complaints (10.2%) follow.

## Limits to say out loud in an interview
- "Closed" means the city closed the ticket. It does not prove the problem was fixed.
- Finding 6 describes a pattern. It does not explain why: crew locations, the exact problem within a type, or how requests are reported could all play a part.
- Request counts show who reports problems, not where problems are.
- Closed-only medians can look better than reality when slow requests are still open. That is why the year comparison uses a 30-day close rate on requests old enough to have had 30 days.
- The SQL percentiles use the nearest-rank method. Power BI's PERCENTILE.INC interpolates, so p90 values can differ slightly.
