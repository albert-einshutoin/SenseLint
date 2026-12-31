import Foundation
import XCTest
@testable import SenseLint

final class ReconnectionTests: XCTestCase {
    typealias R = SenseLintReview
    let row: R.Original = ("a", "contract", "billing_contact", "ID-101", "page1-r2", .verifiedOriginal)
    private func witness(_ id: String, state: R.Standing = .verified, version: String = "src",
                         objections: [String] = [], cleared: [String] = []) -> R.Witness {
        let entry: R.Entry = (row.id, row.subject, row.relation, row.target, row.evidenceRef,
                              state, objections, cleared)
        return (id, "round2", R(scopeRef: "scope", workId: "w", sourceRevision: version,
              complete: true, entries: [entry]), [row])
    }

    private func check(_ witnesses: [R.Witness], _ expected: ProductFailure? = nil,
                       devices: [String] = ["A","B"], line: UInt = #line) throws {
        let fact = FactValidation.Fact(id: row.id, subject: row.subject, relation: row.relation,
            target: row.target, targetType: "person", certainty: "confirmed", evidenceRef: row.evidenceRef)
        let input = FactValidation.Input(packRef: "contacts/v1", subject: row.subject, coverage: "complete",
                                         facts: [fact])
        let req = try ProductWire.encode(ProductWire.Request(schema: FactValidation.schema, requestId: "r",
            scopeRef: "scope", workId: "w", revision: "2", input: input))
        let response = Product.respond(req)
        for order in [witnesses, Array(witnesses.reversed())] {
            do {
                let facts = try Product.reconciledFacts(request: req, response: response, observation: req,
                    currentSourceRevision: "src", requiredDevices: devices, round: "round2", witnesses: order)
                XCTAssertNil(expected, line: line)
                XCTAssertEqual(facts.map(\.target), [row.target], line: line)
            } catch {
                XCTAssertNotNil(expected, line: line)
                XCTAssertEqual(error as? ProductFailure, expected, line: line)
            }
        }
    }

    func testReconnectionRequiresExactRosterAndFreshRound() throws {
        let a = witness("A")
        var b = witness("B")
        try check([a], .uncertain)
        try check([], .invalid, devices: [])
        try check([a,a], .invalid)
        try check([a,b], .invalid, devices: ["A","A"])
        try check([a,b,witness("C")], .denied)
        try check([a,witness("B", version: "earlier")], .stale)
        b.round = "round1"
        try check([a,b], .stale)
        try check([a,witness("B")])
    }

    func testKnownWithdrawalWinsOverOfflineStaleOrUnknownPeer() throws {
        for state in [R.Standing.withdrawn, .forbidden] {
            let b = witness("B", state: state)
            try check([b], .denied)
            try check([witness("A", state: .unknown), b], .denied)
            try check([witness("A", version: "old"), b], .denied)
        }
        try check([witness("A"),witness("B",state: .unknown)], .uncertain)
    }

    func testClosedButDifferentObjectionHistoriesCannotConvergeImplicitly() throws {
        let a = witness("A", objections: ["n","m"], cleared: ["n","m"])
        try check([a,witness("B")], .uncertain)
        try check([a,witness("B", objections: ["m","n"], cleared: ["n"])], .uncertain)
        try check([a,witness("B", objections: ["n"], cleared: ["m"])], .denied)
        try check([a,witness("B", objections: ["m","n"], cleared: ["m","n"])])
    }

    func testExtractedCellRequiresOriginalBindingEvenIfReplicasAgree() throws {
        var a = witness("A"), b = witness("B")
        for basis in [R.Basis.unknown, .table, .ocr] {
            a.originals[0].basis = basis
            b.originals[0].basis = basis
            try check([a,b], .uncertain)
            a.originals = [row]
            try check([a,b], .uncertain)
        }
        a.originals = []
        b.originals = []
        try check([a,b], .uncertain)
        a.originals = [row]
        try check([a,b], .uncertain)
        var other = row
        other.target = "ID-1O1"
        b.originals = [other]
        try check([a,b], .denied)
        other = row
        other.relation = "contact"
        b.originals = [other]
        try check([a,b], .denied)
        other = row
        other.evidenceRef = "page1-r1"
        b.originals = [other]
        try check([a,b], .denied)
        b.originals = [row,row]
        try check([a,b], .invalid)
        b.originals = Array(repeating: row, count: 129)
        try check([a,b], .limit)
        b.originals = [row]
        try check([a,b])
    }

    func testDeviceBudgetAndIdentifierValidation() throws {
        let ids = (0..<16).map { "d\($0)" }
        let reports = ids.map { witness($0) }
        try check(reports, devices: ids)
        try check(reports, .limit, devices: ids+["more"])
        try check(reports + [witness("more")], .limit, devices: ids)
        try check([witness("K")], .invalid, devices: ["K"])
    }
}
