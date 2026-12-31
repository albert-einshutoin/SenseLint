import Foundation
import XCTest
@testable import SenseLint

final class FactValidationTests: XCTestCase {
    private let context = ProductContext(requestId: "test", scopeRef: "scope", workId: "work", revision: "v1")
    private let fact = FactValidation.Fact(id: "f1", subject: "contract", relation: "billing_contact",
                                           target: "p1", targetType: "person", certainty: "confirmed", evidenceRef: "s1")

    private func input(_ facts: [FactValidation.Fact], coverage: String = "complete") -> FactValidation.Input {
        .init(packRef: "contacts/v1", subject: "contract", coverage: coverage, facts: facts)
    }

    private func reject(_ request: FactValidation.Input, _ reply: FactValidation.Output,
                        as failure: ProductFailure = .invalid, line: UInt = #line) throws {
        let data = try ProductWire.encode(ProductWire.Response(
            schema: FactValidation.schema, requestId: context.requestId, scopeRef: context.scopeRef,
            workId: context.workId, expectedRevision: context.revision, output: reply, error: nil))
        let port = ProductPort<FactValidation> { _ in data }
        XCTAssertThrowsError(try port.call(request, context: context), line: line) {
            XCTAssertEqual($0 as? ProductFailure, failure, line: line)
        }
    }

    func testViolationsPrecedeCoverageInEveryRowOrder() throws {
        var second = fact
        second.id = "f2"
        second.target = "p2"
        second.evidenceRef = "s0"
        var third = fact
        third.id = "f3"
        let orders = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
        for (reason, kind, relation) in [("conflict", "person", "billing_contact"),
                                        ("type_mismatch", "document", "billing_contact"),
                                        ("wrong_relation", "document", "contact")] {
            second.targetType = kind
            third.relation = relation
            let rows = [fact, second, third]
            let expected = FactValidation.Output(status: "invalid", reason: reason, typedFactIds: [],
                                                 candidates: ["p1", "p2"], evidenceRefs: ["s0", "s1"])
            for coverage in ["unknown", "partial", "complete"] {
                for order in orders {
                    let request = input(order.map { rows[$0] }, coverage: coverage)
                    XCTAssertEqual(try FactValidation.evaluate(request), expected)
                }
            }
        }
    }

    func testConfirmationRequiresCoverageAndOneTargetButKeepsEveryConfirmedID() throws {
        var earlier = fact
        earlier.id = "F10"
        var mention = fact
        mention.id = "f0"
        mention.evidenceRef = "!ref"
        for certainty in ["explicit", "inferred"] {
            mention.certainty = certainty
            mention.target = fact.target
            let same = input([fact, mention, earlier])
            let expected = FactValidation.Output(status: "valid", reason: "confirmed",
                                                 typedFactIds: ["F10", "f1"], candidates: ["p1"],
                                                 evidenceRefs: ["!ref", "s1"])
            XCTAssertEqual(try FactValidation.evaluate(same), expected)
            var reordered = expected
            reordered.typedFactIds.reverse()
            try reject(same, reordered)
            reordered = expected
            reordered.evidenceRefs.reverse()
            try reject(same, reordered, as: .denied)

            mention.target = "p09"
            for coverage in ["partial", "unknown", "complete"] {
                let different = input([mention, earlier, fact], coverage: coverage)
                let unresolved = FactValidation.Output(status: "unresolved",
                    reason: coverage == "complete" ? "ambiguous" : "incomplete",
                    typedFactIds: [], candidates: ["p09", "p1"], evidenceRefs: ["!ref", "s1"])
                XCTAssertEqual(try FactValidation.evaluate(different), unresolved)
                var forged = unresolved
                forged.candidates.reverse()
                try reject(different, forged, as: .denied)
            }
        }
    }

    func testLastFactCanOverrideEarlierRowsAtLimit() throws {
        var rows = (0..<128).map { i in
            var row = fact
            row.id = "f\(i)"
            return row
        }
        rows[127].target = "other"
        XCTAssertEqual(try FactValidation.evaluate(input(rows, coverage: "partial")).reason, "conflict")
        rows[1].id = rows[0].id
        rows[127].subject = "outside"
        XCTAssertThrowsError(try FactValidation.evaluate(input(rows))) {
            XCTAssertEqual($0 as? ProductFailure, .denied)
        }
        rows[127].evidenceRef = ""
        XCTAssertThrowsError(try FactValidation.evaluate(input(rows))) {
            XCTAssertEqual($0 as? ProductFailure, .invalid)
        }
    }

    func testWireRejectsHiddenSecondTargetBeforeDictionaryConversion() throws {
        let request = ProductWire.Request(schema: FactValidation.schema, requestId: "r", scopeRef: "s",
                                          workId: "w", revision: "1", input: input([fact]))
        let line = String(decoding: try ProductWire.encode(request), as: UTF8.self)
        let target = #""target":"p1""#
        XCTAssertTrue(line.contains(target))
        for replacement in [#""target":"p2","target":"p1""#,
                            #""\u0074arget":"p2","target":"p1""#,
                            #""other":"p2","target":"p1""#] {
            let raw = line.replacingOccurrences(of: target, with: replacement)
            let response = Product.respond(Data(raw.utf8))
            let reply = try ProductWire.decode(ProductWire.Response<FactValidation.Output>.self, from: response)
            XCTAssertNil(reply.output)
            XCTAssertEqual(reply.error?.code, .invalid)
        }
    }

    func testExchangeCannotRewriteDecisionOrReason() throws {
        let single = input([fact])
        var result = try FactValidation.evaluate(single)
        result.reason = "unconfirmed"
        try reject(single, result)
        result.status = "unresolved"
        result.typedFactIds = []
        try reject(single, result)

        for coverage in ["unknown", "partial"] {
            let incomplete = input([fact], coverage: coverage)
            try reject(incomplete, FactValidation.evaluate(single))
            try reject(incomplete, result)
        }
        var other = fact
        other.id = "f2"
        other.target = "p2"
        let conflict = input([fact, other])
        other.certainty = "inferred"
        let ambiguous = input([fact, other])
        try reject(conflict, FactValidation.evaluate(ambiguous))
        try reject(ambiguous, FactValidation.evaluate(conflict))
        other.targetType = "document"
        try reject(input([fact, other]), FactValidation.evaluate(ambiguous))
        other.relation = "contact"
        try reject(input([fact, other]), FactValidation.evaluate(ambiguous))
    }

    func testExchangeMustReturnExactFactsCandidatesAndEvidence() throws {
        var other = fact
        other.id = "f2"
        other.evidenceRef = "s2"
        other.certainty = "inferred"
        let request = input([other, fact])
        var result = try FactValidation.evaluate(request)
        result.typedFactIds = ["f2"]
        try reject(request, result)
        result.typedFactIds = ["f1"]
        result.evidenceRefs = ["s1"]
        try reject(request, result, as: .denied)
        result.evidenceRefs = ["s1", "s2"]
        other.target = "p2"
        try reject(input([fact, other]), result, as: .denied)
        let ambiguous = input([fact, other])
        result = try FactValidation.evaluate(ambiguous)
        result.typedFactIds = ["f1"]
        try reject(ambiguous, result)
        result.typedFactIds = []
        result.evidenceRefs = ["s1", "invented"]
        try reject(ambiguous, result, as: .denied)
    }

    func testExchangeRequiresASCIIIdentifiersAndCurrentRevision() throws {
        let request = input([fact])
        let expected = try FactValidation.evaluate(request)
        let key = ProductContext(requestId: "K", scopeRef: "scope", workId: "work", revision: "v1")
        // Swift treats the Kelvin sign and K as equal, but only K is a v1 identifier.
        for (id, revision, failure) in [("\u{212A}", "v1", ProductFailure.invalid),
                                        ("other", "v1", .denied), ("K", "v0", .stale)] {
            let data = try ProductWire.encode(ProductWire.Response(
                schema: FactValidation.schema, requestId: id, scopeRef: key.scopeRef,
                workId: key.workId, expectedRevision: revision, output: expected, error: nil))
            let port = ProductPort<FactValidation> { _ in data }
            XCTAssertThrowsError(try port.call(request, context: key)) {
                XCTAssertEqual($0 as? ProductFailure, failure)
            }
        }
    }

    func testInvalidFactsNeverReachExchange() throws {
        var foreign = fact
        foreign.subject = "other"
        let port = ProductPort<FactValidation> { _ in
            XCTFail("Invalid request reached exchange")
            throw ProductFailure.unavailable
        }
        for (request, failure) in [(input([fact, foreign]), ProductFailure.denied), (input([fact, fact]), .invalid)] {
            for adapter in [ProductPort<FactValidation>(), port] {
                XCTAssertThrowsError(try adapter.call(request, context: context)) {
                    XCTAssertEqual($0 as? ProductFailure, failure)
                }
            }
        }
        var duplicate = fact
        duplicate.certainty = "inferred"
        let result = try FactValidation.evaluate(input([fact]))
        XCTAssertThrowsError(try FactValidation.verify(result, for: input([fact, duplicate]))) {
            XCTAssertEqual($0 as? ProductFailure, .invalid)
        }
    }

    func testTypedInputsRequireKnownVocabularyEvidenceAndBoundedFacts() throws {
        var badPack = input([fact])
        badPack.packRef = "contacts/v2"
        var missing = fact
        missing.evidenceRef = ""
        var unknown = fact
        unknown.id = "f2"
        unknown.certainty = "likely"
        let facts = (0..<128).map { index in
            var row = fact
            row.id = "row-\(index)"
            return row
        }
        XCTAssertEqual(try FactValidation.evaluate(input(facts)).typedFactIds.count, 128)
        for (request, failure) in [(badPack, ProductFailure.invalid), (input([missing]), .invalid),
                                   (input([fact, unknown]), .invalid), (input(facts + [fact]), .limit)] {
            XCTAssertThrowsError(try FactValidation.evaluate(request)) {
                XCTAssertEqual($0 as? ProductFailure, failure)
            }
        }
    }
}
