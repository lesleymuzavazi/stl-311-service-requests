"""Create dim_neighborhood in the SQLite database from data/neighborhoods.csv.
Usage: python3 load_neighborhoods.py <db_path> <neighborhoods_csv>
Codes 80-88 are parks and cemeteries. Author: Lesley Muzavazi
"""
import csv, sqlite3, sys
con = sqlite3.connect(sys.argv[1])
con.execute("DROP TABLE IF EXISTS dim_neighborhood")
con.execute("CREATE TABLE dim_neighborhood (neighborhood_id INTEGER PRIMARY KEY, neighborhood_name TEXT, is_park_or_cemetery INTEGER)")
rows = [(int(r["neighborhood_id"]), r["neighborhood_name"], int(int(r["neighborhood_id"]) >= 80))
        for r in csv.DictReader(open(sys.argv[2], encoding="utf-8"))]
con.executemany("INSERT INTO dim_neighborhood VALUES (?, ?, ?)", rows)
con.commit()
print(len(rows), "neighborhoods")
