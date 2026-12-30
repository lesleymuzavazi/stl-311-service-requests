"""Load the city's CSB service request CSVs into a SQLite staging table, all columns as text.
Usage: python3 load_raw.py <db_path> <csv> [<csv> ...]
Author: Lesley Muzavazi
"""
import csv, sqlite3, sys, os

db, files = sys.argv[1], sys.argv[2:]
con = sqlite3.connect(db)
con.execute("DROP TABLE IF EXISTS stg_csb_raw")
header = None
for f in files:
    with open(f, newline="", encoding="cp1252", errors="replace") as fh:  # city files are Windows-1252, not UTF-8
        r = csv.reader(fh)
        h = next(r)
        if header is None:
            header = h
            cols = ", ".join(f'"{c}" TEXT' for c in header)
            con.execute(f'CREATE TABLE stg_csb_raw ({cols}, source_file TEXT)')
        assert h == header, f"header differs in {f}"
        ph = ", ".join("?" * (len(header) + 1))
        n = 0
        batch = []
        for row in r:
            if len(row) != len(header):
                raise ValueError(f"{f}: row with {len(row)} fields: {row[:3]}")
            batch.append(row + [os.path.basename(f)])
            if len(batch) == 10000:
                con.executemany(f"INSERT INTO stg_csb_raw VALUES ({ph})", batch); n += len(batch); batch = []
        con.executemany(f"INSERT INTO stg_csb_raw VALUES ({ph})", batch); n += len(batch)
        print(f, n, "rows")
con.commit()
print("total", con.execute("SELECT COUNT(*) FROM stg_csb_raw").fetchone()[0])
