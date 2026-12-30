"""Run a .sql file of statements against the SQLite database and print each SELECT result.
Usage: python3 run_sql.py <db_path> <sql_file> [<results_dir>]
If results_dir is given, each SELECT preceded by a '-- Qn.' comment is also saved as results_dir/Qn.csv.
Author: Lesley Muzavazi
"""
import csv, os, re, sqlite3, sys

db, path = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else None
con = sqlite3.connect(db)
text = open(path, encoding="utf-8").read()
# A statement ends at a non-comment line that ends with a semicolon.
stmts, buf = [], []
for line in text.splitlines():
    buf.append(line)
    if not line.strip().startswith("--") and line.rstrip().endswith(";"):
        stmts.append("\n".join(buf).rstrip().rstrip(";")); buf = []
if "".join(buf).strip():
    stmts.append("\n".join(buf))
for s in stmts:
    body = "\n".join(l for l in s.splitlines() if not l.strip().startswith("--")).strip()
    if not body:
        continue
    m = re.search(r"--\s*([A-Z]+\d+[a-z]?)\.", s)
    cur = con.execute(body)
    if cur.description:
        cols = [d[0] for d in cur.description]
        rows = cur.fetchall()
        tag = m.group(1) if m else "query"
        print(f"\n== {tag} ({len(rows)} rows)")
        print(" | ".join(cols))
        for r in rows[:40]:
            print(" | ".join("" if v is None else str(v) for v in r))
        if out and m:
            os.makedirs(out, exist_ok=True)
            with open(os.path.join(out, f"{tag}.csv"), "w", newline="", encoding="utf-8") as fh:
                w = csv.writer(fh); w.writerow(cols); w.writerows(rows)
con.commit()
