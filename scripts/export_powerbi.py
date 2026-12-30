"""Export the cleaned SQLite tables to CSV files for Power BI.
Usage: python3 export_powerbi.py <db_path> <out_dir>
Writes fact_requests.csv (with latitude and longitude converted from Web Mercator) and dim_problem.csv
(one row per problem code, with the citywide median days to close for its request type).
Author: Lesley Muzavazi
"""
import csv, math, sqlite3, sys

db, d = sys.argv[1], sys.argv[2]
con = sqlite3.connect(db)
R = 6378137.0  # Web Mercator (EPSG:3857) earth radius in meters

def to_lat_lon(x, y):
    if x is None or y is None:
        return None, None
    lon = x / R * 180 / math.pi
    lat = (2 * math.atan(math.exp(y / R)) - math.pi / 2) * 180 / math.pi
    if not (38.4 < lat < 38.9 and -90.5 < lon < -90.1):  # outside a box around the city
        return None, None
    return round(lat, 6), round(lon, 6)

cols = ["request_id", "created_at", "created_date", "closed_at", "cancelled_at", "status_raw",
        "status_group", "problem_code", "department", "caller_type", "neighborhood_id", "ward",
        "zip", "is_logging_only", "days_to_close", "x_web_mercator", "y_web_mercator"]
with open(f"{d}/fact_requests.csv", "w", newline="", encoding="utf-8") as fh:
    w = csv.writer(fh)
    w.writerow(cols[:-2] + ["latitude", "longitude"])
    for r in con.execute("SELECT " + ",".join(cols) + " FROM csb_requests ORDER BY request_id"):
        w.writerow(list(r[:-2]) + list(to_lat_lon(r[-2], r[-1])))

rows = con.execute("""
WITH ranked AS (
    SELECT problem_type, days_to_close,
           ROW_NUMBER() OVER (PARTITION BY problem_type ORDER BY days_to_close) AS rn,
           COUNT(*)     OVER (PARTITION BY problem_type) AS n
    FROM v_closed_requests),
tm AS (SELECT problem_type, MIN(CASE WHEN rn >= 0.5 * n THEN days_to_close END) AS med
       FROM ranked GROUP BY problem_type)
SELECT DISTINCT r.problem_code, r.problem_type, r.request_group, r.parent_category, r.top_category,
       ROUND(tm.med, 4)
FROM csb_requests r LEFT JOIN tm ON tm.problem_type = r.problem_type
ORDER BY 1""").fetchall()
with open(f"{d}/dim_problem.csv", "w", newline="", encoding="utf-8") as fh:
    w = csv.writer(fh)
    w.writerow(["problem_code", "problem_type", "request_group", "parent_category", "top_category", "type_median_days"])
    w.writerows(rows)
