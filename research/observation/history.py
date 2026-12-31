"""Freeze only grouped product IDs, distinct indication keys, source rows and dates."""
import csv
from datetime import datetime
from hashlib import sha256
from pathlib import Path
import sys

from bs4 import BeautifulSoup


# Separate FDA notice and Federal Register dates transcribed in docs/authority.md.
NOTICES = {
    "c37": ("2020-09-04", "2023-08-09", "converted"),
    "w16": ("2021-02-05", "2022-05-31", "withdrawn"),
    "w17": ("2021-02-05", "2022-05-31", "withdrawn"),
    "w32": ("2008-02-22", "2011-11-18", "withdrawn"),
}


def extract(folder):
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["record", "product", "indication", "start", "end", "asof", "state"])
    products = {}
    seen = set()
    for table, count, state in [("verified-clinical-benefit", 130, "converted"),
                                ("withdrawn", 36, "withdrawn"), ("ongoing", 58, "open")]:
        html = BeautifulSoup((Path(folder)/f"{table}.html").read_text(), "html.parser")
        asof = html.time["datetime"][:10]
        rows = html.table.find_all("tr")[1:]
        if len(rows) != count or len(html.find_all("table")) != 1:
            raise ValueError("review changed source")
        for index, row in enumerate(rows, 1):
            name, indication, start, final, *rest = [" ".join(c.stripped_strings) for c in row.find_all("td")]
            if bool(rest) != (state == "open"):
                raise ValueError("unexpected columns")
            product = products.setdefault(name.split(" (")[0].upper(), f"p{len(products)}")
            key = sha256(indication.encode()).hexdigest()[:16]
            first = datetime.strptime(start, "%m/%d/%Y").date().isoformat()
            end = "" if rest else datetime.strptime(final, "%m/%d/%Y").date().isoformat()
            if not first <= (end or asof) <= asof or (product, key, first) in seen:
                raise ValueError((state, index))
            seen.add((product, key, first))
            record = state[0]+str(index)
            if record in NOTICES and NOTICES[record] != (first, end, state):
                raise ValueError("notice disagrees with registry", record)
            writer.writerow([record, product, key, first, end, asof, state])


if __name__ == "__main__":
    extract(sys.argv[1])
