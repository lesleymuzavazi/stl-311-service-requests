# Power BI Plan: St. Louis 311 Service Dashboard
Author: Lesley Muzavazi. Build plan for Power BI Desktop. Each measure lists the SQL result it should match.

## Files to load (in `data/`)
- `fact_requests_csv.zip` → unzip to `fact_requests.csv` (235,943 rows, one per request)
- `dim_problem.csv` (283 problem codes, with the citywide median days for each request type)
- `neighborhoods.csv` (88 neighborhood codes and names)

## Power Query steps
1. fact_requests: set types. created_at, closed_at, cancelled_at = Date/Time; created_date = Date; days_to_close, latitude, longitude = Decimal; request_id, neighborhood_id, ward, is_logging_only = Whole number. Empty text becomes null.
2. neighborhoods: add `Area Type` = if neighborhood_id >= 80 then "Park or cemetery" else "Neighborhood".
3. dim_problem: types as text, type_median_days = Decimal.
4. Date table (DAX, below), marked as a date table.

## Model (star schema)
- fact_requests[problem_code] → dim_problem[problem_code] (many to one, single direction)
- fact_requests[neighborhood_id] → neighborhoods[neighborhood_id] (many to one)
- fact_requests[created_date] → dim_date[Date] (many to one)
Grain: one row per request. Every measure counts requests, so there is no fan-out.

## Calculated column (fact_requests)
```DAX
Slower Than Type Median =
IF (
    fact_requests[status_group] = "Closed"
        && fact_requests[is_logging_only] = 0
        && fact_requests[days_to_close] >= 0,
    IF ( fact_requests[days_to_close] > RELATED ( dim_problem[type_median_days] ), 1, 0 )
)
```
Why a column and not a measure: it compares each row with its own type's median, which is a row-level fact. The percentage that uses it is a measure.

## Date table
```DAX
dim_date =
ADDCOLUMNS (
    CALENDAR ( DATE ( 2025, 1, 1 ), DATE ( 2026, 12, 31 ) ),
    "Year", YEAR ( [Date] ),
    "Month", FORMAT ( [Date], "mmm yyyy" ),
    "Month Start", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 )
)
```
Sort Month by Month Start.

## Measures (check against SQL)
```DAX
Requests = COUNTROWS ( fact_requests )

Response Requests =                      -- excludes self-closing nuisance complaints
CALCULATE ( [Requests], fact_requests[is_logging_only] = 0 )

Closed Requests =
CALCULATE ( [Requests],
    fact_requests[status_group] = "Closed",
    fact_requests[is_logging_only] = 0,
    fact_requests[days_to_close] >= 0 )   -- SQL: 189,943

Median Days to Close =
CALCULATE ( MEDIAN ( fact_requests[days_to_close] ),
    fact_requests[status_group] = "Closed",
    fact_requests[is_logging_only] = 0,
    fact_requests[days_to_close] >= 0 )   -- SQL: 3.9

P90 Days to Close =
CALCULATE ( PERCENTILE.INC ( fact_requests[days_to_close], 0.9 ),
    fact_requests[status_group] = "Closed",
    fact_requests[is_logging_only] = 0,
    fact_requests[days_to_close] >= 0 )   -- SQL: 57.7 (small differences expected)

Requests With 30 Days =                  -- old enough to judge, not cancelled
VAR Cutoff = DATE ( 2026, 11, 29 ) + TIME ( 6, 0, 0 )
RETURN
CALCULATE ( [Requests],
    fact_requests[status_group] <> "Cancelled",
    fact_requests[is_logging_only] = 0,
    fact_requests[created_at] <= Cutoff )

Closed Within 30 Days =
VAR Cutoff = DATE ( 2026, 11, 29 ) + TIME ( 6, 0, 0 )
RETURN
CALCULATE ( [Requests],
    fact_requests[status_group] = "Closed",
    fact_requests[is_logging_only] = 0,
    fact_requests[days_to_close] >= 0,
    fact_requests[days_to_close] <= 30,
    fact_requests[created_at] <= Cutoff )

30-Day Close Rate = DIVIDE ( [Closed Within 30 Days], [Requests With 30 Days] )
```
Filter context lesson: do not write `Closed Within 30 Days` as `CALCULATE([Requests With 30 Days], status_group = "Closed")`. The inner measure's own filter on status_group (not Cancelled) would replace the outer one, and open requests would be counted as closed. Each measure sets its own filters on the same column, and the innermost filter on a column wins.

For the year comparison in SQL (Q2b: 76.3% in 2025, 78.5% in 2026), put `30-Day Close Rate` in a visual sliced by dim_date[Year] and filter the date table to January 1 through November 29 of each year.

```DAX
Open Now =
CALCULATE ( [Requests], fact_requests[status_group] = "Open", fact_requests[is_logging_only] = 0 )   -- SQL: 15,504

Open Over 1 Year =
VAR AsOf = DATE ( 2026, 12, 29 ) + TIME ( 6, 0, 0 )
RETURN
CALCULATE ( [Open Now], fact_requests[created_at] < AsOf - 365 )   -- SQL: 4,786

Open at Period End (Last 365 Days) =     -- the fair backlog trend, SQL Q4b
VAR EndDT = MAX ( dim_date[Date] ) + 1
RETURN
CALCULATE ( [Requests],
    REMOVEFILTERS ( dim_date ),
    fact_requests[is_logging_only] = 0,
    fact_requests[created_at] < EndDT,
    fact_requests[created_at] >= EndDT - 365,
    OR ( ISBLANK ( fact_requests[closed_at] ), fact_requests[closed_at] >= EndDT ),
    OR ( ISBLANK ( fact_requests[cancelled_at] ), fact_requests[cancelled_at] >= EndDT ) )
```
Why REMOVEFILTERS: the date axis filters requests by created date, but a request opened in March can still be open in August. The measure clears the date filter and rebuilds it from the end of the period. Show it from December 2025 on (Nov 2026 in SQL: 11,191).

```DAX
Pct Slower Than Type Median =
DIVIDE ( SUM ( fact_requests[Slower Than Type Median] ), [Closed Requests] )   -- Patch 36.9%, DeBaliviere Place 61.7%
```

## Report pages (one message per page)
1. **Overview: "How fast does the city close requests?"** Cards: Response Requests, Median Days to Close, 30-Day Close Rate, Open Now, Open Over 1 Year. Line: monthly requests by top_category. Column: 30-Day Close Rate by year.
2. **Request types: "Which work waits longest?"** Bar chart of request types by Median Days to Close (types with 1,000+ requests, use a visual-level filter on Requests), with P90 and 30-Day Close Rate in the tooltip. Slicer: department.
3. **Neighborhoods: "Who waits longer for the same work?"** Bar of Pct Slower Than Type Median by neighborhood (Area Type = Neighborhood, Closed Requests >= 500), with a 50% reference line. Map visual using latitude and longitude, colored by Slower Than Type Median.
4. **Backlog: "Where are the old open requests?"** Line of Open at Period End (Last 365 Days) from Dec 2025. Stacked bar of Open Now by department with age buckets. Table of repeat requests from SQL Q6 (import results/Q6.csv as its own table).

Design: one accent color for "slower" and gray for everything else, KPI cards at the top, and a footer with "Source: City of St. Louis CSB Service Requests, data as of Dec 29, 2026. Analysis by Lesley Muzavazi."
