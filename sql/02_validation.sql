-- Validation checks. Each query should be read before trusting the analysis.
-- Author: Lesley Muzavazi

-- V1. Raw rows versus unique requests (expect raw > unique because of repeated rows)
SELECT (SELECT COUNT(*) FROM stg_csb_raw)                    AS raw_rows,
       (SELECT COUNT(DISTINCT REQUESTID) FROM stg_csb_raw)   AS unique_ids_raw,
       (SELECT COUNT(*) FROM csb_requests)                   AS cleaned_rows;

-- V2. Date range covered by each source file
SELECT source_file, MIN(created_at) AS first_request, MAX(created_at) AS last_request, COUNT(*) AS requests
FROM csb_requests GROUP BY source_file;

-- V3. Status mix
SELECT status_group, COUNT(*) AS requests,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM csb_requests GROUP BY status_group ORDER BY requests DESC;

-- V4. Closed requests with a missing close date or a close before open (should be near zero)
SELECT SUM(status_group = 'Closed' AND closed_at IS NULL) AS closed_no_date,
       SUM(days_to_close < 0)                             AS closed_before_open
FROM csb_requests;

-- V5. Missing or invalid area codes
SELECT SUM(neighborhood_id IS NULL) AS no_neighborhood,
       SUM(ward IS NULL)            AS no_ward,
       SUM(department IS NULL)      AS no_department,
       COUNT(*)                     AS total
FROM csb_requests;

-- V6. Neighborhood codes that do not match the lookup (should be 0)
SELECT COUNT(*) AS unmatched
FROM csb_requests r LEFT JOIN dim_neighborhood n ON n.neighborhood_id = r.neighborhood_id
WHERE r.neighborhood_id IS NOT NULL AND n.neighborhood_id IS NULL;

-- V7. Logging-only requests closed within one minute (confirms the city's note)
SELECT COUNT(*) AS logging_requests,
       SUM(days_to_close * 1440 < 1) AS closed_within_1_minute
FROM csb_requests WHERE is_logging_only = 1;
