import Foundation
import XCTest
@testable import SenseLint

final class StageTests: XCTestCase {
    private typealias R = SenseLintReview
    private typealias Row = (id: String, evidenceRef: String)
    private let a = FactValidation.Fact(id: "a", subject: "c", relation: "billing_contact", target: "p",
                                        targetType: "person", certainty: "confirmed", evidenceRef: "A")
    private let b = FactValidation.Fact(id: "b", subject: "c", relation: "billing_contact", target: "p",
                                        targetType: "person", certainty: "confirmed", evidenceRef: "B")

    private func check(_ facts: [FactValidation.Fact], rows: [Row] = [("a", "A"), ("b", "B")],
                       target: String? = "p", requestId: String = "r", scope: String = "s", work: String = "w",
                       revision: String = "2", pack: String = "contacts/v1", subject: String = "c",
                       withdrawn: String? = nil, response: Data? = nil) throws -> [String] {
        let requirement = R.StageRequirement(requestId: requestId, scopeRef: scope, workId: work, revision: revision,
                                              packRef: pack, subject: subject, target: target, rows: rows)
        func frame(_ input: [FactValidation.Fact]) throws -> Data {
            try ProductWire.encode(ProductWire.Request(schema: FactValidation.schema, requestId: "r",
                scopeRef: "s", workId: "w", revision: "2",
                input: FactValidation.Input(packRef: "contacts/v1", subject: "c", coverage: "complete", facts: input)))
        }
        let request = try frame(facts)
        let review = R(scopeRef: "s", workId: "w", sourceRevision: "v", complete: true, entries: facts.map {
            ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, $0.id == withdrawn ? .withdrawn : .verified, [], [])
        })
        let originals: [R.Original] = facts.map {
            ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, .verifiedOriginal)
        }
        return try Product.stageFacts(request: request, response: response ?? Product.respond(request),
            observation: frame(facts.reversed()), currentSourceRevision: "v", requiredDevices: ["d"], round: "t",
            witnesses: [("d", "t", review, originals)], requirement: requirement).map(\.id)
    }

    private func reject(_ failure: ProductFailure, _ result: @autoclosure () throws -> [String], line: UInt = #line) {
        XCTAssertThrowsError(try result(), line: line) {
            XCTAssertEqual($0 as? ProductFailure, failure, line: line)
        }
    }

    func testPinnedRowsAreConjunctiveAndBoundByID() throws {
        XCTAssertEqual(try check([b, a], target: nil), ["a", "b"])
        XCTAssertEqual(try check([a, b], rows: [("b", "B")]), ["b"])
        reject(.denied, try check([a, b], rows: [("a", "B"), ("b", "A")]))
        reject(.uncertain, try check([a]))
        var unconfirmed = b
        unconfirmed.certainty = "inferred"
        reject(.uncertain, try check([a, unconfirmed]))
        reject(.denied, try check([a, unconfirmed], rows: [("a", "A"), ("b", "b")]))
        reject(.invalid, try check([a, b], response: Data("{}".utf8)))
    }

    func testNeverFilterBeforeValidatingTheWholeObservation() throws {
        var other = b
        other.target = "q"
        XCTAssertTrue(try check([a, other], rows: [("a", "A")]).isEmpty)
        other = b
        other.relation = "contact"
        XCTAssertTrue(try check([a, other], rows: [("a", "A")]).isEmpty)
        reject(.denied, try check([a, b], rows: [("a", "A")], withdrawn: "b"))
    }

    func testSelfConsistentMessagesCannotOverrideExpectedContextOrRole() {
        reject(.denied, try check([a, b], requestId: "other"))
        reject(.denied, try check([a, b], scope: "other"))
        reject(.denied, try check([a, b], work: "other"))
        reject(.stale, try check([a, b], revision: "3"))
        reject(.denied, try check([a, b], pack: "meetings/v1"))
        reject(.denied, try check([a, b], subject: "other"))
        reject(.denied, try check([a, b], target: "other"))
    }

    func testRequirementBoundsAndIdentifiers() throws {
        reject(.invalid, try check([a, b], rows: []))
        reject(.invalid, try check([a, b], rows: [("a", "A"), ("a", "B")]))
        reject(.invalid, try check([a, b], rows: [("a", "K")]))
        reject(.invalid, try check([a, b], target: ""))
        let facts = (0..<128).map { index in
            var row = a
            row.id = "row\(index)"
            return row
        }
        let rows = facts.map { ($0.id, $0.evidenceRef) }
        XCTAssertEqual(try check(facts, rows: rows), facts.map(\.id).sorted())
        reject(.limit, try check(facts, rows: rows + [("more", "A")]))
    }

    func testArtifactCriteriaNeedContextAndEvidenceBeyondRowCount() throws {
        var inferred = b
        inferred.certainty = "inferred"
        var conflicting = b
        conflicting.target = "q"
        // Same row-count baseline sees both required IDs in each of these five unsafe cases.
        let unsafe = [[a, inferred], [a, conflicting], [a, b], [a, b], [a, b]]
        XCTAssertEqual(unsafe.filter { Set($0.map(\.id)) == Set(["a", "b"]) }.count, 5)
        XCTAssertEqual(try check([a, b]), ["a", "b"])
        reject(.uncertain, try check([a]))
        reject(.uncertain, try check(unsafe[0]))
        XCTAssertTrue(try check(unsafe[1]).isEmpty)
        reject(.denied, try check(unsafe[2], rows: [("a", "B"), ("b", "A")]))
        reject(.denied, try check(unsafe[3], work: "other"))
        reject(.denied, try check(unsafe[4], withdrawn: "b"))
    }
}
