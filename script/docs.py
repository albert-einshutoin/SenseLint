"""Check links in local Markdown and the README's public JSON example without networking."""
import json
from pathlib import Path
import re

root = Path.cwd()
links = 0
for doc in [Path("README.md"), Path("AGENTS.md"), *sorted(Path("docs").glob("*.md"))]:
    content = doc.read_text()
    if content.count("```") % 2:
        raise ValueError(f"{doc}: unclosed code block")
    for link in re.findall(r'\]\(([^)]+)\)', content):
        if link.startswith(("https://", "http://", "mailto:")):
            continue
        path, _, anchor = link.partition("#")
        target = (doc.parent / path if path else doc).resolve()
        if not target.is_relative_to(root) or not target.exists():
            raise ValueError(f"{doc}: {link}")
        if anchor and target.suffix == ".md":
            titles = re.findall(r"^#+ (.+)$", target.read_text(), re.M)
            ids = {re.sub(r"[^\w-]", "", title.lower().strip().replace(" ", "-")) for title in titles}
            if anchor not in ids:
                raise ValueError(f"{doc}: {link}")
        if re.fullmatch(r"L\d+(-L\d+)?", anchor):
            if int(anchor.split("L")[-1]) > len(target.read_text().splitlines()):
                raise ValueError(f"{doc}: {link}")
        links += 1

request = json.loads(Path("examples/request.jsonl").read_text())
case = json.loads(Path("contracts/v1/cases.json").read_text())[0]
reply = json.loads(Path("README.md").read_text().split("```json\n", 1)[1].split("\n```", 1)[0])
expected = {k:request[k] for k in ("schema", "scopeRef", "requestId", "workId")}
if request["input"] != case["input"] or reply != dict(expected, expectedRevision=request["revision"], output=case["output"]):
    raise ValueError("README example differs from first contract case")
print(f"Checked {links} local links and README example")
