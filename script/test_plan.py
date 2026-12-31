import subprocess
import unittest
from unittest.mock import patch

from script.plan import plan, select


class PlanTests(unittest.TestCase):
    def test_only_known_modified_docs_can_be_selected(self):
        doc = b"M\0docs/design.md\0"
        self.assertEqual(select(doc + b"M\0README.md\0"), "docs")
        for change in (b"", b"M\0README.md", b"M\0", b"M\0\xff\0", b"M\0new\npath\0",
                       b"R100\0README.md\0docs/proof.md\0", b"C100\0README.md\0docs/design.md\0",
                       b"D\0README.md\0", b"T\0README.md\0", b"A\0docs/proof.md\0"):
            self.assertEqual(select(change), "ci", change)
        for path in ("Makefile", "Package.swift", "docs/contract.md", "AGENTS.md", "Tests/new.swift",
                     "Sources/SenseLint/Product.swift", ".github/workflows/ci.yml", "contracts/v1/schema.json"):
            self.assertEqual(select(doc + b"M\0" + path.encode() + b"\0"), "ci")

    @patch("script.plan.subprocess.check_output")
    def test_unknown_base_or_failed_diff_runs_all(self, diff):
        self.assertEqual(plan(""), "ci")
        self.assertEqual(plan("--anything"), "ci")
        diff.assert_not_called()
        diff.side_effect = subprocess.CalledProcessError(1, "git")
        self.assertEqual(plan("a" * 40), "ci")
