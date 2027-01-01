"""Score the synthetic decision probe. Missing observations never become zero seconds."""
import json
import sys


def score(rows, method):
    def choice(row):
        return row["values"].get(method)

    reused = [r for r in rows if choice(r) is not None]
    wrong = [r for r in reused if choice(r) != r["expected"]]
    # The mock host asks once per eligible question if no answer was reused.
    eligible = [r for r in rows if "start" in r]
    asked = [r for r in eligible if choice(r) is None]
    known = [r for r in eligible if r["expected"] is not None]
    repeated = [r for r in known if choice(r) is None]
    seconds = [r["end"] - r["start"] for r in asked if r["end"] is not None]
    return dict(attempts=len(rows), reused=len(reused), wrong=len(wrong),
                wrongPerReuse=len(wrong) / len(reused) if reused else None,
                alreadyAnswered=len(known), reasked=len(repeated), asked=len(asked),
                syntheticSeconds=sum(seconds) if seconds else None,
                missingDurations=len(asked) - len(seconds), realInterventionSeconds=None)


if __name__ == "__main__":
    samples = json.load(sys.stdin)
    assert len(samples) == len({(r["name"], r["reverse"]) for r in samples}) == 50
    assert all(r["values"].get("decision") == r["expected"] for r in samples)
    assert all("end" not in r or r["end"] is None or r["end"] >= r["start"] for r in samples)
    print(json.dumps({m: score(samples, m) for m in
                      ("no-reuse", "any-event", "last-explicit", "vocabulary", "decision")}, indent=2))
