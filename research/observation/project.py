"""Extract only QPACK field names, table indices and matching IANA registration features."""
from collections import defaultdict
import csv
from pathlib import Path
import re
import sys


def project(fields, rfc):
    registry = {}
    with Path(fields).open(encoding="utf8", newline="") as stream:
        for row in csv.DictReader(stream):
            name = row["Field Name"]
            if not name.isascii() or name.lower() in registry:
                raise ValueError(name)
            registry[name.lower()] = name, row["Status"]
    text = Path(rfc).read_text(encoding="utf8")
    table = text.split("Appendix A.  Static Table\n")[-1].split("Appendix B.")[0]
    indices = defaultdict(list)
    rows = re.findall(r"^   \| (\d+) +\| ([a-z:\-0-9]+) +\|", table, flags=re.M)
    if [int(i) for i, name in rows] != list(range(99)):
        raise ValueError("unexpected RFC 9204 static table")
    for i, key in rows:
        if not key.startswith(":"):
            indices[key].append(i)
    output = csv.writer(sys.stdout, lineterminator="\n")
    output.writerow(["field", "indices", "registered", "status"])
    for key in sorted(indices):
        output.writerow([key, " ".join(indices[key]), *registry.get(key, ("", ""))])


if __name__ == "__main__":
    project(*sys.argv[1:])
