"""Build E19's historical controls from the pinned changes in memory, never in Sources."""
from hashlib import sha256
from pathlib import Path
import subprocess
import sys


def sources():
    # E19 predates the optional host review. Its typed probe needs no Product facade.
    current = Path("Sources/SenseLint/FactValidation.swift").read_text().split("\n/// Host-attested,")[0]
    yield "AFTER", current, "aaaef32fd53c23d8cc2e73260b501dfbe21d0402d8774adc695d38fb090e791a"
    checked = current.replace("private static func validateRows(", "static func validateInput(")
    checked = checked.replace("""    }

    static func validateInput(_ input: Input) throws {
        try validateRows(input)
        guard input.facts.count > 1 else { return }
""", "")
    checked = checked.replace("""        try validateRows(observed)
        let rows = try Dictionary(observed.facts.lazy.map { ($0.id, $0) },
                                  uniquingKeysWith: { _, _ in throw ProductFailure.invalid })""",
                              "        try validateInput(observed)")
    checked = checked.replace("        var missing = false",
                              """        let rows = Dictionary(uniqueKeysWithValues: observed.facts.map { ($0.id, $0) })
        var missing = false""")
    yield "SAFE", checked, "85012b54b6eb78fe9904498bc0d82a13d6875260853cc41bdf5bf7b72d7a82a3"
    old = checked.replace("""        // Typed callers can bypass ProductPort. Swift compares some non-ASCII IDs equal to ASCII.
        try output.validate()
""", "")
    yield "BEFORE", old, "5660977588a8b52f31ca7b2476fde6d860f99c2532f80c94aa86be9ab2030599"


if __name__ == "__main__":
    target = Path(sys.argv[1])
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    files = ["-" if f.name == "FactValidation.swift" else f for f in sorted(Path("Sources/SenseLint").glob("*.swift"))
             if f.name != "Product.swift"]
    for name, src, expected in sources():
        if sha256(src.encode()).hexdigest() != expected:
            raise ValueError("E19 source changed: " + name)
        subprocess.run(["swiftc", "-O", "-j", "1", "-swift-version", "6", "-whole-module-optimization",
                        "-parse-as-library", "-sdk", sdk, "-module-cache-path", target/"modules", *files,
                        "research/observation/Timed.swift", "-o", target/name],
                       input=src, text=True, check=True, timeout=180)
