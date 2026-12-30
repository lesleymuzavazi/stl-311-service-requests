-- St. Louis 311 (Citizens' Service Bureau) requests: cleaning step
-- Author: Lesley Muzavazi
-- Dialect: SQLite 3.45 (window functions need SQLite 3.25 or newer)
-- Input:  stg_csb_raw (every CSV column loaded as text, one row per CSV line)
-- Output: csb_requests (one row per request, typed columns, flags)

DROP TABLE IF EXISTS csb_requests;

CREATE TABLE csb_requests AS
WITH ranked AS (
    -- The city files repeat some requests (19,034 extra rows). Most copies are identical;
    -- the rest differ only in caller type. Keep one row per REQUESTID, preferring a row
    -- that has a caller type, then the last copy in the file.
    SELECT r.*,
           ROW_NUMBER() OVER (
               PARTITION BY REQUESTID
               ORDER BY (CALLERTYPE <> '') DESC, rowid DESC
           ) AS rn
    FROM stg_csb_raw AS r
)
SELECT
    CAST(REQUESTID AS INTEGER)                                   AS request_id,
    datetime(DATETIMEINIT)                                       AS created_at,
    date(DATETIMEINIT)                                           AS created_date,
    CASE WHEN STATUS = 'CLOSED' AND DATETIMECLOSED <> ''
         THEN datetime(DATETIMECLOSED) END                       AS closed_at,
    CASE WHEN DATECANCELLED <> '' THEN datetime(DATECANCELLED) END AS cancelled_at,
    NULLIF(STATUS, '')                                           AS status_raw,
    CASE WHEN STATUS = 'CLOSED' THEN 'Closed'
         WHEN STATUS = 'CANCEL' THEN 'Cancelled'
         ELSE 'Open' END                                         AS status_group,
    PROBLEMCODE                                                  AS problem_code,
    -- 1,707 requests have no plain-English name; fall back to the short problem code.
    COALESCE(NULLIF(TRIM(PLAIN_ENGLISH_NAME_FOR_PROBLEMCODE), ''), PROBLEMCODE) AS problem_type,
    "GROUP"                                                      AS request_group,
    PARENT_NODE                                                  AS parent_category,
    GRANDPARENT_NODE                                             AS top_category,
    -- SUBMITTO looks like 'STREET DIVISION, 514' or 'REFUSE,'. Keep the department name.
    NULLIF(TRIM(CASE WHEN instr(SUBMITTO, ',') > 0
                     THEN substr(SUBMITTO, 1, instr(SUBMITTO, ',') - 1)
                     ELSE SUBMITTO END), '')                     AS department,
    NULLIF(CALLERTYPE, '')                                       AS caller_type,
    -- Neighborhood codes 1-79 are neighborhoods, 80-88 are parks and cemeteries.
    -- Anything else ('', '0', 'P', typed names) becomes NULL.
    CASE WHEN NEIGHBORHOOD <> '' AND NEIGHBORHOOD NOT GLOB '*[^0-9]*'
              AND CAST(NEIGHBORHOOD AS INTEGER) BETWEEN 1 AND 88
         THEN CAST(NEIGHBORHOOD AS INTEGER) END                  AS neighborhood_id,
    -- The city has 14 wards since 2023. Other values are typing errors.
    CASE WHEN WARD <> '' AND WARD NOT GLOB '*[^0-9]*'
              AND CAST(WARD AS INTEGER) BETWEEN 1 AND 14
         THEN CAST(WARD AS INTEGER) END                          AS ward,
    NULLIF(TRIM(PROBADDRESS), '')                                AS address,
    NULLIF(PROBZIP, '')                                          AS zip,
    CAST(NULLIF(SRX, '') AS REAL)                                AS x_web_mercator,
    CAST(NULLIF(SRY, '') AS REAL)                                AS y_web_mercator,
    -- The city says nuisance complaints are a logging service that closes itself on submit,
    -- so they are not real response times.
    CASE WHEN "GROUP" = 'Nuisance Complaint' THEN 1 ELSE 0 END   AS is_logging_only,
    CASE WHEN STATUS = 'CLOSED' AND DATETIMECLOSED <> ''
         THEN ROUND(julianday(DATETIMECLOSED) - julianday(DATETIMEINIT), 4) END AS days_to_close,
    source_file
FROM ranked
WHERE rn = 1;

CREATE UNIQUE INDEX ix_req_id ON csb_requests (request_id);
CREATE INDEX ix_req_type ON csb_requests (problem_type);
CREATE INDEX ix_req_addr ON csb_requests (address, problem_code, created_at);

-- A request is usable for response-time analysis when it closed, is not a logging-only
-- service, and does not close before it opened.
DROP VIEW IF EXISTS v_closed_requests;
CREATE VIEW v_closed_requests AS
SELECT *
FROM csb_requests
WHERE status_group = 'Closed'
  AND is_logging_only = 0
  AND days_to_close >= 0;
