# Power BI Plan: St. Louis 311 Service Dashboard
Author: Lesley Muzavazi. You build this in Power BI Desktop; nothing here has been run in Power BI yet, so check each measure against the expected value listed beside it. The expected values were recomputed in Python from these files on Dec 29, 2026.

## Files to load (in `data/`)
- `fact_requests_csv.zip` → unzip to `fact_requests.csv` (235,943 rows, one per request)
- `dim_problem.csv` (283 problem codes, with the citywide median days for each request type)
- `neighborhoods.csv` (88 neighborhood codes and names)
- `results/Q6.csv` (51 request types, repeat requests). Leave this table unconnected to the model, so slicers do not change it.

## Power Query steps
1. fact_requests: set types. created_at, closed_at, cancelled_at = Date/Time; created_date = Date; days_to_close, latitude, longitude = Decimal; request_id, neighborhood_id, ward, is_logging_only = Whole number. Empty text becomes null.
2. neighborhoods: add `Area Type` = if neighborhood_id >= 80 then "Park or cemetery" else "Neighborhood".
3. dim_problem: types as text, type_median_days = Decimal.
4. problem_code: apply Trim in both fact_requests and dim_problem ("Critical Sign" has two trailing spaces in both files). Do it in both tables so the keys are sure to match.
5. Date table (DAX, below), marked as a date table.

## Model (star schema)
- fact_requests[problem_code] → dim_problem[problem_code] (many to one, single direction)
- fact_requests[neighborhood_id] → neighborhoods[neighborhood_id] (many to one)
- fact_requests[created_date] → dim_date[Date] (many to one)
Join check: every problem code and neighborhood ID in the fact table has a match, and both dimension keys are unique. 2,492 requests have no neighborhood ID (1,425 of the closed requests) and fall under a blank neighborhood.

Grain: one row per request. Every measure counts requests, so there is no fan-out.

## Calculated columns (fact_requests)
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

Median method: `type_median_days` takes the lower of the two middle values when a type has an even count, while DAX MEDIAN averages them. A few small types will differ slightly in a visual. Neighborhood results do not change.

```DAX
Age Bucket =
VAR Age = DATE ( 2026, 12, 29 ) + TIME ( 6, 0, 0 ) - fact_requests[created_at]
RETURN
IF ( fact_requests[status_group] = "Open" && fact_requests[is_logging_only] = 0,
    SWITCH ( TRUE (),
        Age < 30, "1. Under 30 days",
        Age < 90, "2. 30-89 days",
        Age < 180, "3. 90-179 days",
        Age < 365, "4. 180-364 days",
        "5. 1 year or more" ) )
-- Open Now by bucket: 1,963 / 1,875 / 2,988 / 3,892 / 4,786

Department Group =                       -- merges a duplicate name and hides tiny or mistyped departments
VAR Dept = fact_requests[department]
VAR DeptRows =
    CALCULATE ( COUNTROWS ( fact_requests ), ALLEXCEPT ( fact_requests, fact_requests[department] ) )
RETURN
SWITCH ( TRUE (),
    ISBLANK ( Dept ), "Not recorded",
    Dept = "Board of Public Service", "BD OF PUB SVC",
    DeptRows < 10, "Other",
    Dept )
-- Requests: Other 43, Not recorded 216, BD OF PUB SVC 131
```

## Date table
```DAX
dim_date =
ADDCOLUMNS (
    CALENDAR ( DATE ( 2025, 1, 1 ), DATE ( 2026, 12, 31 ) ),
    "Year", YEAR ( [Date] ),
    "Month", FORMAT ( [Date], "mmm yyyy" ),
    "Month Start", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 ),
    "Month Day", MONTH ( [Date] ) * 100 + DAY ( [Date] )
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

For the year comparison in SQL (Q2b: 76.3% in 2025, 78.5% in 2026), put `30-Day Close Rate` in a visual by dim_date[Year] and add the visual-level filter `Month Day` is less than or equal to 1129. Without that filter, 2025 shows 76.6% because it includes December.

```DAX
Open Now =
CALCULATE ( [Requests], fact_requests[status_group] = "Open", fact_requests[is_logging_only] = 0 )   -- SQL: 15,504

Pct Still Open = DIVIDE ( [Open Now], [Open Now] + [Closed Requests] )   -- 7.5% overall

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
Why REMOVEFILTERS: the date axis filters requests by created date, but a request opened in March can still be open in August. The measure clears the date filter and rebuilds it from the end of the period. Show it from December 2025 (12,502) to November 2026 (11,191). Leave out December 2026, because the data stops on the 29th.

```DAX
Pct Slower Than Type Median =
DIVIDE ( SUM ( fact_requests[Slower Than Type Median] ), [Closed Requests] )   -- Patch 36.9%, DeBaliviere Place 61.7%
```

## Report pages (one message per page)
1. **Overview: "How fast does the city close requests?"** Cards: Response Requests, Median Days to Close, 30-Day Close Rate, Open Now, Open Over 1 Year. Line: Response Requests by month (one line). Bar: top 10 request_group by Response Requests. Column: 30-Day Close Rate by year, with the Month Day filter. Do not use top_category: 49% of requests fall in its catch-all value, "Citizen Requests".
2. **Request types: "Which work waits longest?"** Bar chart of problem_type by 30-Day Close Rate, lowest first (visual-level filter: Requests With 30 Days >= 1,000). Tooltip: Median Days to Close, P90, Pct Still Open. Slicer: Department Group. Expected at the top: sidewalk inspections 7.4%, city tree inspections 23.8%, sewer lateral 33.0%. Why not rank by the median: it only covers closed requests, so types with many open requests look faster than they are.
3. **Neighborhoods: "Who waits longer for the same work?"** Bar of Pct Slower Than Type Median by neighborhood (Area Type = Neighborhood, Closed Requests >= 500, which leaves 74 neighborhoods), with a 50% reference line. Map: one bubble per neighborhood at its average latitude and longitude, sized by Closed Requests, colored by Pct Slower Than Type Median, with the same filters.
4. **Backlog: "Where are the old open requests?"** Line of Open at Period End (Last 365 Days), Dec 2025 to Nov 2026. Stacked bar of Open Now by Department Group with Age Bucket. Table of repeat requests from Q6. Label pct_repeat as "Repeats as % of all requests", because its denominator includes requests that have not closed.

Design: one accent color for "slower" and gray for everything else, KPI cards at the top, and a footer with "Source: City of St. Louis CSB Service Requests, data as of Dec 29, 2026. Requests with no neighborhood recorded are left out of the neighborhood page. Analysis by Lesley Muzavazi."
