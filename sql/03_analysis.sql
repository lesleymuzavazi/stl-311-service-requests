-- St. Louis 311 requests: core analysis queries
-- Author: Lesley Muzavazi
-- Dialect: SQLite 3.45
-- Data: City of St. Louis CSB service requests created Jan 1, 2025 to Dec 29, 2026 (as of 06:00 on Dec 29, 2026).
--
-- Why a "30-day close rate" and not only a median:
-- A request opened last week has had little time to close, and a slow request that is still open
-- never appears among closed requests. Comparing medians of closed requests across periods would
-- flatter recent months. So for comparisons we only use requests old enough to have had a full
-- 30 days (created on or before Nov 29, 2026) and ask what share closed within 30 days.

-- Q0. Headline counts
SELECT COUNT(*)                                             AS requests,
       SUM(status_group = 'Closed')                         AS closed,
       SUM(status_group = 'Cancelled')                      AS cancelled,
       SUM(status_group = 'Open')                           AS still_open,
       SUM(is_logging_only)                                 AS logging_only,
       COUNT(DISTINCT problem_type)                         AS problem_types,
       COUNT(DISTINCT department)                           AS departments
FROM csb_requests;

-- Q1. Time to close by request type (types with at least 1,000 requests)
--     Median and 90th percentile come from ROW_NUMBER over each type's sorted close times.
WITH closed AS (
    SELECT problem_type, days_to_close,
           ROW_NUMBER() OVER (PARTITION BY problem_type ORDER BY days_to_close) AS rn,
           COUNT(*)     OVER (PARTITION BY problem_type)                        AS n
    FROM v_closed_requests
),
pct AS (
    SELECT problem_type, n AS closed_requests,
           MIN(CASE WHEN rn >= 0.5 * n THEN days_to_close END) AS median_days,
           MIN(CASE WHEN rn >= 0.9 * n THEN days_to_close END) AS p90_days
    FROM closed GROUP BY problem_type, n
),
eligible AS (   -- old enough to have had 30 days, not cancelled, not logging-only
    SELECT problem_type,
           COUNT(*) AS eligible_requests,
           SUM(status_group = 'Closed' AND days_to_close BETWEEN 0 AND 30) AS closed_within_30d
    FROM csb_requests
    WHERE status_group <> 'Cancelled' AND is_logging_only = 0
      AND created_at <= '2026-11-29 06:00:00'
    GROUP BY problem_type
),
opened AS (
    SELECT problem_type, COUNT(*) AS requests,
           SUM(status_group = 'Open') AS still_open
    FROM csb_requests WHERE is_logging_only = 0 GROUP BY problem_type
)
SELECT o.problem_type, o.requests, p.closed_requests,
       ROUND(p.median_days, 1) AS median_days,
       ROUND(p.p90_days, 1)    AS p90_days,
       ROUND(100.0 * e.closed_within_30d / e.eligible_requests, 1) AS pct_closed_within_30d,
       o.still_open
FROM opened o
JOIN pct p      ON p.problem_type = o.problem_type
JOIN eligible e ON e.problem_type = o.problem_type
WHERE o.requests >= 1000
ORDER BY median_days DESC;

-- Q2. Year over year: same calendar window (Jan 1 to Nov 29) each year, 30-day close rate by top category
WITH base AS (
    SELECT parent_category,
           CAST(strftime('%Y', created_at) AS INTEGER) AS yr,
           status_group, days_to_close
    FROM csb_requests
    WHERE status_group <> 'Cancelled' AND is_logging_only = 0
      AND strftime('%m-%d %H:%M:%S', created_at) <= '11-29 06:00:00'
),
agg AS (
    SELECT parent_category, yr, COUNT(*) AS requests,
           100.0 * SUM(status_group = 'Closed' AND days_to_close BETWEEN 0 AND 30) / COUNT(*) AS pct30
    FROM base GROUP BY parent_category, yr
)
SELECT a25.parent_category,
       a25.requests AS requests_2025, a26.requests AS requests_2026,
       ROUND(a25.pct30, 1) AS pct_closed_30d_2025,
       ROUND(a26.pct30, 1) AS pct_closed_30d_2026,
       ROUND(a26.pct30 - a25.pct30, 1) AS change_pts
FROM agg a25 JOIN agg a26 ON a26.parent_category = a25.parent_category AND a26.yr = 2026
WHERE a25.yr = 2025 AND a25.requests >= 1000
ORDER BY change_pts;

-- Q2b. Citywide 30-day close rate, same window each year
SELECT CAST(strftime('%Y', created_at) AS INTEGER) AS yr, COUNT(*) AS requests,
       ROUND(100.0 * SUM(status_group = 'Closed' AND days_to_close BETWEEN 0 AND 30) / COUNT(*), 1) AS pct_closed_within_30d
FROM csb_requests
WHERE status_group <> 'Cancelled' AND is_logging_only = 0
  AND strftime('%m-%d %H:%M:%S', created_at) <= '11-29 06:00:00'
GROUP BY yr;

-- Q3. Neighborhoods compared like with like.
--     For each closed request, is it slower than the citywide median for the SAME request type?
--     Citywide, about half of requests are slower than their type's median. A neighborhood well above
--     50 percent waits longer than its mix of requests would predict. Residential neighborhoods (1-79) only.
WITH ranked AS (
    SELECT problem_type, days_to_close,
           ROW_NUMBER() OVER (PARTITION BY problem_type ORDER BY days_to_close) AS rn,
           COUNT(*)     OVER (PARTITION BY problem_type)                        AS n
    FROM v_closed_requests
),
type_median AS (
    SELECT problem_type, MIN(CASE WHEN rn >= 0.5 * n THEN days_to_close END) AS median_days
    FROM ranked GROUP BY problem_type
)
SELECT n.neighborhood_name, c.neighborhood_id,
       COUNT(*) AS closed_requests,
       ROUND(100.0 * SUM(c.days_to_close > t.median_days) / COUNT(*), 1) AS pct_slower_than_type_median,
       ROUND(AVG(c.days_to_close - t.median_days), 1) AS avg_days_vs_type_median
FROM v_closed_requests c
JOIN type_median t     ON t.problem_type = c.problem_type
JOIN dim_neighborhood n ON n.neighborhood_id = c.neighborhood_id
WHERE n.is_park_or_cemetery = 0
GROUP BY n.neighborhood_name, c.neighborhood_id
HAVING COUNT(*) >= 500
ORDER BY pct_slower_than_type_median DESC;

-- Q4. Month-end open backlog (requests created since Jan 1, 2025 only; see note in README)
WITH RECURSIVE month_end(d) AS (
    SELECT '2025-01-31 23:59:59'
    UNION ALL
    SELECT datetime(date(d, '+1 day', '+1 month', '-1 day'), '23:59:59')
    FROM month_end WHERE d < '2026-11-30'
)
SELECT date(m.d) AS month_end,
       SUM(r.created_at <= m.d) AS created_to_date,
       SUM(r.created_at <= m.d
           AND (r.closed_at IS NULL OR r.closed_at > m.d)
           AND (r.cancelled_at IS NULL OR r.cancelled_at > m.d)) AS open_at_month_end
FROM month_end m CROSS JOIN csb_requests r
WHERE r.is_logging_only = 0
GROUP BY m.d ORDER BY m.d;

-- Q4b. A fairer backlog trend: at each month end, open requests that were created in the
--      previous 365 days. Because the data starts on Jan 1, 2025, this window is complete for
--      every month end from Dec 2025 on, so these months can be compared with each other.
WITH RECURSIVE month_end(d) AS (
    SELECT '2025-12-31 23:59:59'
    UNION ALL
    SELECT datetime(date(d, '+1 day', '+1 month', '-1 day'), '23:59:59')
    FROM month_end WHERE d < '2026-11-30'
)
SELECT date(m.d) AS month_end,
       SUM(r.created_at > datetime(m.d, '-365 days')
           AND (r.closed_at IS NULL OR r.closed_at > m.d)
           AND (r.cancelled_at IS NULL OR r.cancelled_at > m.d)) AS open_created_last_365d
FROM month_end m
JOIN csb_requests r ON r.created_at <= m.d AND r.created_at > datetime(m.d, '-365 days')
WHERE r.is_logging_only = 0
GROUP BY m.d ORDER BY m.d;

-- Q5. Open requests today (Dec 29, 2026) by department and age
SELECT COALESCE(department, '(none)') AS department,
       COUNT(*) AS open_requests,
       SUM(julianday('2026-12-29 06:00:00') - julianday(created_at) > 90)  AS open_over_90_days,
       SUM(julianday('2026-12-29 06:00:00') - julianday(created_at) > 365) AS open_over_1_year,
       ROUND(julianday('2026-12-29 06:00:00') - julianday(MIN(created_at)), 0) AS oldest_days
FROM csb_requests
WHERE status_group = 'Open' AND is_logging_only = 0
GROUP BY department
ORDER BY open_requests DESC;

-- Q6. Repeat problems: a new request for the same address and problem code
--     within 30 days after the previous request there was closed.
WITH seq AS (
    SELECT request_id, address, problem_code, problem_type, created_at, closed_at,
           LAG(closed_at)  OVER w AS prev_closed_at,
           LAG(created_at) OVER w AS prev_created_at
    FROM csb_requests
    WHERE address IS NOT NULL AND is_logging_only = 0 AND status_group <> 'Cancelled'
    WINDOW w AS (PARTITION BY address, problem_code ORDER BY created_at)
),
flagged AS (
    SELECT problem_type,
           CASE WHEN prev_closed_at IS NOT NULL
                     AND created_at > prev_closed_at
                     AND julianday(created_at) - julianday(prev_closed_at) <= 30 THEN 1 ELSE 0 END AS is_repeat_after_close,
           CASE WHEN prev_created_at IS NOT NULL
                     AND (prev_closed_at IS NULL OR created_at < prev_closed_at) THEN 1 ELSE 0 END AS is_duplicate_while_open
    FROM seq
)
SELECT problem_type, COUNT(*) AS requests,
       SUM(is_repeat_after_close) AS repeats_within_30d_of_close,
       ROUND(100.0 * SUM(is_repeat_after_close) / COUNT(*), 1) AS pct_repeat,
       SUM(is_duplicate_while_open) AS duplicates_while_open
FROM flagged
GROUP BY problem_type
HAVING COUNT(*) >= 1000
ORDER BY pct_repeat DESC;

-- Q7. Monthly volume by top-level category (for the dashboard trend line)
SELECT strftime('%Y-%m', created_at) AS month, top_category, COUNT(*) AS requests
FROM csb_requests
WHERE is_logging_only = 0
GROUP BY month, top_category
ORDER BY month, requests DESC;
