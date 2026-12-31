"""Stage only the local, unsigned CLI and its public contract."""
import hashlib
import io
import os
from pathlib import Path
import platform
import re
import sys
import tarfile

cli = Path(sys.argv[1])
version = Path("VERSION").read_text().strip()
if not re.fullmatch(r"\d+\.\d+\.\d+(?:-dev)?", version) or platform.system() != "Darwin":
    raise SystemExit("Expected a macOS build with a valid VERSION")
files = [cli, *map(Path, ("VERSION", "LICENSE", "README.md", "docs/contract.md",
                         "examples/request.jsonl", "contracts/v1/schema.json", "contracts/v1/cases.json"))]
members = {"bin/senselint" if p == cli else str(p): p for p in files}
data = io.BytesIO()
with tarfile.open(fileobj=data, mode="w:gz") as tar:
    for name, path in members.items():
        if not path.is_file() or path.is_symlink():
            raise ValueError(path)
        info = tarfile.TarInfo(name)
        info.size = path.stat().st_size
        info.mode = 0o755 if path == cli else 0o644
        with path.open("rb") as source:
            tar.addfile(info, source)
data.seek(0)
with tarfile.open(fileobj=data, mode="r:gz") as tar:
    if tar.getnames() != list(members) or tar.getmember("bin/senselint").mode != 0o755:
        raise ValueError("unexpected archive layout")
    for name, path in members.items():
        if tar.extractfile(name).read() != path.read_bytes():
            raise ValueError(name)
print(f"Checked {len(members)} archive entries for {version}")
if sys.argv[2:] == []:
    dest = Path(os.environ.get("DIST", "dist"))
    dest.mkdir(parents=True, exist_ok=True)
    archive = dest / f"senselint-{version}-macos-{platform.machine()}.tar.gz"
    checksum = archive.with_suffix(".gz.sha256")
    if checksum.exists():
        raise FileExistsError(checksum)
    with archive.open("xb") as out:
        out.write(data.getvalue())
    with checksum.open("x") as out:
        out.write(f"{hashlib.sha256(data.getvalue()).hexdigest()}  {archive.name}\n")
    print(archive, checksum)
elif sys.argv[2:] != ["--check"]:
    raise SystemExit("expected CLI [--check]")
