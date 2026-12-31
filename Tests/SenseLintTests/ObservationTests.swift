import Foundation
import XCTest
@testable import SenseLint

final class ObservationTests: XCTestCase {
    private typealias K = FactValidation
    private let first = K.Fact(id: "a", subject: "s", relation: "billing_contact", target: "p",
                               targetType: "person", certainty: "confirmed", evidenceRef: "z")
    private let second = K.Fact(id: "b", subject: "s", relation: "billing_contact", target: "p",
                                targetType: "person", certainty: "inferred", evidenceRef: "e")

    private func frame(_ facts: [K.Fact], coverage: String = "complete", scope: String = "A",
                       revision: String = "2", work: String = "w", request: String = "r") throws -> Data {
        let input = K.Input(packRef: "contacts/v1", subject: "s", coverage: coverage, facts: facts)
        return try ProductWire.encode(ProductWire.Request(schema: K.schema, requestId: request,
            scopeRef: scope, workId: work, revision: revision, input: input))
    }

    private func reject(_ request: Data, _ observation: Data, _ failure: ProductFailure,
                        response: Data? = nil, line: UInt = #line) {
        XCTAssertThrowsError(try Product.confirmedFacts(request: request,
            response: response ?? Product.respond(request), observation: observation), line: line) {
            XCTAssertEqual($0 as? ProductFailure, failure, line: line)
        }
    }

    func testExtractsOnlyConfirmedRowsByIDAndRejectsSourceSwap() throws {
        var third = first
        third.id = "c"
        third.evidenceRef = "e"
        let request = try frame([third, first, second])
        let response = Product.respond(request)
        let rows = try Product.confirmedFacts(request: request, response: response,
                                               observation: frame([first, second, third]))
        XCTAssertEqual(rows.map(\.id), ["a", "c"])
        XCTAssertEqual(rows.map(\.target), ["p", "p"])
        XCTAssertEqual(rows.map(\.evidenceRef), ["z", "e"])
        var a = first, b = second
        swap(&a.evidenceRef, &b.evidenceRef)
        let swapped = try frame([third, a, b])
        let originalOutput = try ProductWire.decode(ProductWire.Response<K.Output>.self, from: response).output
        let swappedOutput = try ProductWire.decode(ProductWire.Response<K.Output>.self, from: Product.respond(swapped)).output
        XCTAssertEqual(originalOutput, swappedOutput)
        reject(swapped, request, .denied, response: response)
    }

    func testIncompleteOrMismatchedObservationCannotGrantFacts() throws {
        let request = try frame([first, second])
        reject(request, try frame([first]), .uncertain)
        reject(try frame([first]), request, .uncertain)
        reject(request, try frame([first, first]), .invalid)
        for coverage in ["partial", "unknown"] {
            let partial = try frame([first, second], coverage: coverage)
            reject(request, partial, .uncertain)
            XCTAssertTrue(try Product.confirmedFacts(request: partial, response: Product.respond(partial),
                                                      observation: partial).isEmpty)
        }
        var other = second
        other.target = "q"
        other.certainty = "confirmed"
        let conflict = try frame([first, other])
        reject(try frame([first]), conflict, .uncertain)
        reject(request, conflict, .denied)
        XCTAssertTrue(try Product.confirmedFacts(request: conflict, response: Product.respond(conflict),
                                                 observation: conflict).isEmpty)
        for key in [\K.Fact.target, \.subject, \.targetType, \.relation, \.evidenceRef] {
            var row = second
            row[keyPath: key] = "different"
            reject(request, try frame([row], coverage: "unknown"), .denied)
        }
        var changed = second
        changed.certainty = "explicit"
        reject(request, try frame([first, changed]), .denied)
        changed.id = "c"
        reject(request, try frame([first, changed]), .uncertain)
    }

    func testObservationAndReplyContextsAndFailures() throws {
        let facts = [first, second]
        let request = try frame(facts)
        for wrong in [try frame(facts, scope: "B"), try frame(facts, work: "other"),
                      try frame(facts, request: "other")] {
            reject(request, wrong, .denied)
            reject(request, request, .denied, response: Product.respond(wrong))
        }
        let stale = try frame(facts, revision: "1")
        reject(request, stale, .stale)
        reject(request, request, .stale, response: Product.respond(stale))
        reject(request, request, .invalid, response: Product.respond(try frame([first, first])))
        var inferred = first
        inferred.certainty = "inferred"
        reject(request, request, .invalid, response: Product.respond(try frame([inferred, second])))
        reject(request, Data(#"{"bad":1}"#.utf8), .invalid)
        reject(request, Data(repeating: 0, count: Product.maxBytes + 1), .limit)
    }

    func testObservationIndexPreservesValidationOrderAtLimit() throws {
        var rows = (0..<128).map { i in
            var fact = first
            fact.id = "row-\(i)"
            return fact
        }
        let request = try frame(rows)
        let observed = try frame(rows.reversed())
        let confirmed = try Product.confirmedFacts(request: request, response: Product.respond(request),
                                                    observation: observed)
        XCTAssertEqual(confirmed.map(\.id), rows.map(\.id).sorted())
        rows[1].id = rows[0].id
        rows[1].certainty = "inferred"
        reject(request, try frame(rows), .invalid)
        rows[127].subject = "outside"
        reject(request, try frame(rows), .denied)
        rows[127].evidenceRef = ""
        reject(request, try frame(rows), .invalid)
    }

    func testTypedAndExchangedRepliesRejectUnicodeAliasesOfASCIIIdentifiers() throws {
        var row = first
        row.id = "Key"
        row.target = "Key"
        row.evidenceRef = "Key"
        let input = K.Input(packRef: "contacts/v1", subject: "s", coverage: "complete", facts: [row])
        let request = try frame([row])
        for field in [\K.Output.typedFactIds, \.candidates, \.evidenceRefs] {
            var forged = try K.evaluate(input)
            forged[keyPath: field] = ["\u{212A}ey"]  // Kelvin sign compares equal to ASCII K in Swift.
            let response = try ProductWire.encode(ProductWire.Response(schema: K.schema, requestId: "r",
                scopeRef: "A", workId: "w", expectedRevision: "2", output: forged, error: nil))
            reject(request, request, .invalid, response: response)
            XCTAssertThrowsError(try K.confirmedFacts(for: input, output: forged, observed: input)) {
                XCTAssertEqual($0 as? ProductFailure, .invalid)
            }
        }
    }

    func testKernelRechecksAnOutputEvenWithoutAnExchange() throws {
        let input = K.Input(packRef: "contacts/v1", subject: "s", coverage: "complete", facts: [first, second])
        var forged = try K.evaluate(input)
        forged.typedFactIds = [second.id]
        XCTAssertThrowsError(try K.confirmedFacts(for: input, output: forged, observed: input)) {
            XCTAssertEqual($0 as? ProductFailure, .invalid)
        }
        var incomplete = input
        incomplete.coverage = "unknown"
        let result = try K.evaluate(incomplete)
        XCTAssertTrue(try K.confirmedFacts(for: incomplete, output: result, observed: incomplete).isEmpty)
    }

    private func evidence(_ row: K.Fact) -> SenseLintReview.Entry {
        (row.id, row.subject, row.relation, row.target, row.evidenceRef, .verified, [], [])
    }

    private func review(_ entries: [SenseLintReview.Entry], failure: ProductFailure? = nil,
                        scope: String = "A", work: String = "w", complete: Bool = true,
                        revision: String = "src2", line: UInt = #line) throws {
        let request = try frame([first, second])
        let snapshot = SenseLintReview(scopeRef: scope, workId: work, sourceRevision: revision,
                                       complete: complete, entries: entries)
        do {
            let rows = try Product.reviewedFacts(request: request, response: Product.respond(request),
                observation: frame([second, first]), review: snapshot, currentSourceRevision: "src2")
            XCTAssertNil(failure, line: line)
            XCTAssertEqual(rows.map(\.id), ["a"], line: line)
        } catch {
            XCTAssertNotNil(failure, line: line)
            XCTAssertEqual(error as? ProductFailure, failure, line: line)
        }
    }

    func testHostReviewBindsEachObjectionToItsOwnRowAndRechecksAfterRecovery() throws {
        var a = evidence(first), b = evidence(second)
        a.objections = ["n1", "n2"]
        a.cleared = ["n2"]
        try review([a, b], failure: .uncertain)
        b.cleared = ["n1"]
        try review([b, a], failure: .denied)
        b.cleared = []
        a.cleared.append("n1")
        try review([a, b])
        a.standing = .unknown
        try review([a, b], failure: .uncertain)
        for disposition in [SenseLintReview.Standing.withdrawn, .forbidden] {
            b.standing = disposition
            try review([a, b], failure: .denied, complete: false)
            try review([b, a], failure: .denied)
        }
        try review([evidence(second), evidence(first)])
    }

    func testReviewDoesNotAdoptAnEarlierScopeVersionOrUnobservedCandidate() throws {
        let entries = [evidence(first), evidence(second)]
        try review(entries, failure: .denied, scope: "other")
        try review(entries, failure: .denied, work: "other")
        try review(entries, failure: .stale, revision: "src1")
        try review(entries, failure: .uncertain, complete: false)
        try review([entries[0]], failure: .uncertain)
        var extra = evidence(second)
        extra.id = "c"
        try review(entries + [extra], failure: .uncertain)
        for key in [\K.Fact.subject, \.relation, \.target, \.evidenceRef] {
            var changed = second
            changed[keyPath: key] = "other"
            try review([evidence(changed), entries[0]], failure: .denied, complete: false)
        }
    }

    func testHostReviewRejectsDuplicateAndOverBudgetEvidence() throws {
        var a = evidence(first), b = evidence(second)
        try review([a, a], failure: .invalid)
        try review(Array(repeating: a, count: 129), failure: .limit)
        a.objections = ["n", "n"]
        try review([a, b], failure: .invalid)
        a.objections = ["K"]
        try review([a, b], failure: .invalid)
        a.objections = (0..<128).map { "n\($0)" }
        a.cleared = a.objections.reversed()
        try review([a, b])
        b.objections = ["more"]
        try review([a, b], failure: .limit)
    }

    func testReviewMismatchIsNotHiddenByMissingObservation() throws {
        let request = try frame([first, second])
        var wrong = evidence(first)
        wrong.target = "q"
        let snapshot = SenseLintReview(scopeRef: "A", workId: "w", sourceRevision: "src2",
                                       complete: false, entries: [wrong])
        XCTAssertThrowsError(try Product.reviewedFacts(request: request, response: Product.respond(request),
            observation: frame([first]), review: snapshot, currentSourceRevision: "src2")) {
            XCTAssertEqual($0 as? ProductFailure, .denied)
        }
    }
}
