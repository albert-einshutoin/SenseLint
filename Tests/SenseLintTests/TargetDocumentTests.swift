import XCTest
@testable import SenseLint

final class TargetDocumentTests: XCTestCase {
    private typealias R = SenseLintReviewCore
    private typealias Document = R.TargetDocument
    private typealias Original = R.TargetOriginal

    private let request = Document(source: "a", role: "request", field: "intake/v2.ref", revision: "r7", value: "Q-84")
    private let report = Document(source: "b", role: "report", field: "lab/v3.lot", revision: "r4", value: "Q-84")

    private func pin(_ document: Document, _ origin: String, _ authority: String, target: String = "Q-84") -> Original {
        Original(document: document, origin: origin, authority: authority, target: target)
    }

    private func match(_ rows: [Document], _ pins: [Original], roles: [String] = ["request", "report"],
                       minimum: Int = 2) throws -> Bool {
        try R.sameTarget(expected: "Q-84", observed: rows, originals: pins, requiredRoles: roles, minimum: minimum)
    }

    func testAliasIsBoundToSourceRoleFieldAndCurrentRevision() throws {
        let alias = Document(source: "b", role: "report", field: "lab/v3.lot", revision: "r4", value: "LOT-84")
        let pins = [pin(request, "A", "buyer"), pin(alias, "B", "lab")]
        XCTAssertTrue(try match([alias, request, alias], pins))
        XCTAssertFalse(try match([request, report], pins))
        for other in [
            Document(source: "c", role: "report", field: "lab/v3.lot", revision: "r4", value: "LOT-84"),
            Document(source: "b", role: "request", field: "lab/v3.lot", revision: "r4", value: "LOT-84"),
            Document(source: "b", role: "report", field: "lab/v2.lot", revision: "r4", value: "LOT-84"),
            Document(source: "b", role: "report", field: "lab/v3.lot", revision: "r3", value: "LOT-84"),
            Document(source: "b", role: "report", field: "lab/v3.lot", revision: "r4", value: "lot-84")
        ] {
            XCTAssertFalse(try match([request, other], pins))
            XCTAssertFalse(try match([other, request, alias], pins))
        }
        let wrong = Document(source: "a", role: "request", field: "intake/v2.ref", revision: "r7", value: "LOT-84")
        for target in ["Q-84", "Q-48"] {
            XCTAssertFalse(try match([wrong, alias], [pin(wrong, "A", "buyer", target: target),
                                                       pin(alias, "B", "lab", target: "Q-48")]))
        }
    }

    func testCoverageAndIndependentSourcesCannotBeReplacedByMoreFiles() throws {
        let a = pin(request, "A", "buyer"), b = pin(report, "B", "lab")
        let mirror = Document(source: "m", role: "request", field: request.field, revision: "r7", value: "Q-84")
        let copy = pin(mirror, "A", "buyer")
        XCTAssertTrue(try match([request, report, mirror], [copy, b, a]))
        XCTAssertFalse(try match([request, request], [a, b]))
        XCTAssertFalse(try match([request, mirror], [a, copy], roles: ["request"]))
        XCTAssertFalse(try match([request, mirror], [a, pin(mirror, "M", "other")]))
        XCTAssertFalse(try match([request, report], [a, pin(report, "B", "buyer")]))
        XCTAssertFalse(try match([request, report], [a, b, copy]))
        XCTAssertFalse(try match([request, report], [a]))
        XCTAssertFalse(try match([], []))
        XCTAssertTrue(try match([request], [a], roles: ["request"], minimum: 1))
    }

    func testCorrectionNeverWinsByArrivalOrder() throws {
        let old = Document(source: "old", role: "report", field: report.field, revision: "r3", value: "Q-84")
        let copy = Document(source: "copy", role: "report", field: report.field, revision: "r4", value: "Q-84")
        let relabelled = Document(source: "copy", role: "request", field: report.field, revision: "r4", value: "Q-84")
        let a = pin(request, "A", "buyer"), b = pin(report, "B", "lab")
        let active = [a, b]
        XCTAssertTrue(try match([request, report], active))
        // All three groups meet the minimum. Only one attribute of the same root conflicts.
        for extra in [pin(old, "B", "lab"), pin(copy, "B", "other"), pin(relabelled, "B", "lab")] {
            let rows = [request, extra.document, report]
            XCTAssertFalse(try match(rows, active))
            XCTAssertFalse(try match(rows, active + [extra]))
            XCTAssertFalse(try match(rows.reversed(), [extra] + active))
        }
    }

    func testMalformedRegistryAndBounds() throws {
        func reject(_ error: ProductFailure, _ result: @autoclosure () throws -> Bool, line: UInt = #line) {
            XCTAssertThrowsError(try result(), line: line) { XCTAssertEqual($0 as? ProductFailure, error, line: line) }
        }
        let a = pin(request, "A", "buyer"), b = pin(report, "B", "lab")
        let invalid = Document(source: "c", role: "report", field: "K", revision: "r1", value: "Q-84")
        reject(.invalid, try match([invalid], []))
        reject(.invalid, try match([], [pin(invalid, "B", "lab")]))
        reject(.invalid, try match([], [pin(report, "", "lab")]))
        reject(.invalid, try match([], [pin(report, "B", " ")]))
        reject(.invalid, try match([], [a, b, b]))
        reject(.invalid, try match([], [], roles: ["report", "report"]))
        reject(.invalid, try match([], [], roles: []))
        let full = Array(repeating: request, count: 127) + [report]
        XCTAssertTrue(try match(full, [a, b]))
        reject(.limit, try match(full + [report], [a, b]))
        reject(.limit, try match([], Array(repeating: a, count: 129)))
        reject(.limit, try match([], [], roles: Array(repeating: "request", count: 129)))
    }
}
