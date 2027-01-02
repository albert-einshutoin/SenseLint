import Foundation
import XCTest
@testable import SenseLint

final class VocabularyTests: XCTestCase {
    private typealias R = SenseLintReviewCore
    private typealias Pack = R.Vocabulary
    private typealias S = R.Snapshot
    private let now = "2026-12-01T00:00:00Z"
    private let later = "2026-12-02T00:00:00Z"
    private let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "req")

    private func pack(_ revision: String = "v1", minimum: Int = 1, maximum: Int = 1,
                      origins: Int = 1, extra: Int? = nil, type: String = "report") -> Pack {
        var rules = [Pack.Rule(relation: "inspection", targetType: type, minCount: minimum,
                               maxCount: maximum, minOrigins: origins)]
        if let extra {
            rules.append(.init(relation: "inspector", targetType: "person", minCount: extra, maxCount: 1, minOrigins: 1))
        }
        return Pack(namespace: "warehouse", revision: revision, subjectType: "lot", rules: rules)
    }

    private func row(_ id: String, _ source: String, target: String = "x", basis: S.Row.Basis = .checkedOriginal,
                     relation: String = "inspection", type: String = "report", until: String? = nil,
                     certainty: String = "confirmed") -> S.Row {
        let fact = FactValidation.Fact(id: id, subject: "lot1", relation: relation, target: target,
            targetType: type, certainty: certainty, evidenceRef: source)
        return S.Row(fact: fact, basis: basis, observedAt: now, validFrom: now, validUntil: until ?? later)
    }

    private func source(_ id: String, parent: String? = nil, withdrawn: String? = nil) -> S.Source {
        .init(id: id, kind: parent == nil ? .original : .copy, parent: parent, withdrawnAt: withdrawn)
    }

    private func snapshot(_ rows: [S.Row], _ sources: [S.Source], revision: String = "v1") -> S {
        S(context: context, namespace: "warehouse", vocabularyRevision: revision, sourceRevision: "ledger",
          subject: "lot1", subjectType: "lot", rows: rows, sources: sources)
    }

    private func assess(_ rows: [S.Row], _ sources: [S.Source], rules: Pack? = nil, at: String? = nil,
                        complete: Bool = true, missing: Bool = false, revision: String = "v1") throws -> R.Assessment {
        let entries: [R.Entry] = rows.dropLast(missing ? 1 : 0).map {
            let f = $0.fact
            return (f.id, f.subject, f.relation, f.target, f.evidenceRef, .verified, [], [])
        }
        let review = R(scopeRef: "s", workId: "w", sourceRevision: "ledger", complete: complete, entries: entries)
        return try review.assess(snapshot(rows, sources, revision: revision), vocabulary: rules ?? pack(), context: context,
                                 subject: "lot1", currentSourceRevision: "ledger", at: at ?? now)
    }

    private func reject<T>(_ error: ProductFailure, _ result: @autoclosure () throws -> T, line: UInt = #line) {
        XCTAssertThrowsError(try result(), line: line) { XCTAssertEqual($0 as? ProductFailure, error, line: line) }
    }

    func testPinnedTargetRequiresEveryObservationAndDistinctOrigins() throws {
        XCTAssertTrue(try R.sameTarget(expected: "x", observed: ["x"], origins: ["A"], minimum: 1))
        XCTAssertFalse(try R.sameTarget(expected: "x", observed: [], origins: [], minimum: 1))
        XCTAssertFalse(try R.sameTarget(expected: "x", observed: ["x"], origins: ["A"], minimum: 2))
        XCTAssertFalse(try R.sameTarget(expected: "x", observed: ["x", "x"], origins: ["A", "A"], minimum: 2))
        XCTAssertTrue(try R.sameTarget(expected: "x", observed: ["x", "x", "x"], origins: ["A", "B", "A"], minimum: 2))
        for ids in [["x", "X"], ["X", "x"], ["X", "X"]] {
            XCTAssertFalse(try R.sameTarget(expected: "x", observed: ids, origins: ["A", "B"], minimum: 2))
        }
        // A later conflicting row cannot disappear after deduplication or reaching the threshold.
        XCTAssertFalse(try R.sameTarget(expected: "x", observed: ["x", "x", "y"], origins: ["A", "B", "A"], minimum: 2))
    }

    func testPinnedTargetRejectsMalformedPairsEvenOnMismatchOrShortage() throws {
        for minimum in [Int.min, 0, 129, Int.max] {
            reject(.invalid, try R.sameTarget(expected: "x", observed: [], origins: [], minimum: minimum))
        }
        reject(.invalid, try R.sameTarget(expected: "x", observed: [], origins: ["A"], minimum: 1))
        reject(.invalid, try R.sameTarget(expected: "x", observed: ["x"], origins: [], minimum: 1))
        for bad in ["", "x ", "\n", "K", String(repeating: "x", count: 257)] {
            reject(.invalid, try R.sameTarget(expected: bad, observed: [], origins: [], minimum: 1))
            reject(.invalid, try R.sameTarget(expected: "K", observed: ["y", bad], origins: ["A", "B"], minimum: 2))
            reject(.invalid, try R.sameTarget(expected: "x", observed: ["y", "x"], origins: ["A", bad], minimum: 3))
        }
        let id = String(repeating: "x", count: 256)
        let ids = Array(repeating: id, count: 128), sources = (0..<128).map(String.init)
        XCTAssertTrue(try R.sameTarget(expected: id, observed: ids, origins: sources, minimum: 128))
        reject(.limit, try R.sameTarget(expected: id, observed: ids + [id], origins: sources + ["A"], minimum: 128))
    }

    func testPinAfterVocabularyReviewUsesOnlyActiveOriginals() throws {
        let rules = pack(origins: 2)
        let originals = [source("A"), source("B")]
        let rows = [row("a", "A"), row("b", "B")]
        func matches(_ input: [S.Row], _ sources: [S.Source], at: String? = nil) throws -> Bool {
            let result = try assess(input, sources, rules: rules, at: at)
            let confirmed = Set(result.typedFactIds)
            let facts = input.map(\.fact).filter { confirmed.contains($0.id) }
            return try R.sameTarget(expected: "x", observed: facts.map(\.target),
                                    origins: facts.map(\.evidenceRef), minimum: rules.rules[0].minOrigins)
        }
        XCTAssertTrue(try matches(rows, originals))
        let other = [row("a", "A", target: "y"), row("b", "B", target: "y")]
        XCTAssertEqual(try assess(other, originals, rules: rules).status, "valid")
        XCTAssertFalse(try matches(other, originals))
        XCTAssertFalse(try matches([rows[0], other[1]], originals))
        XCTAssertFalse(try matches(rows, [source("A"), source("B", parent: "A")]))
        XCTAssertFalse(try matches(rows, [source("A", withdrawn: now), source("B")]))
        XCTAssertFalse(try matches(rows, originals, at: later))
        for basis in [S.Row.Basis.ai, .extraction] {
            XCTAssertFalse(try matches([rows[0], row("b", "B", basis: basis)], originals))
        }
    }

    func testAIAndCopiesCannotConfirmOrInflateSupport() throws {
        let ai = S.Source(id: "model", kind: .ai, parent: nil, withdrawnAt: nil)
        for candidate in [row("a", "A", basis: .ai), row("a", "model"), row("a", "C"),
                          row("a", "A", basis: .extraction), row("a", "A", certainty: "explicit")] {
            let result = try assess([candidate], [source("A"), source("C", parent: "A"), ai])
            XCTAssertEqual(result.status, "unresolved")
            XCTAssertEqual(result.hypothesisIds, ["a"])
            XCTAssertTrue(result.typedFactIds.isEmpty)
        }
        let sources = [source("A"), source("B"), source("C", parent: "A")]
        let partial = [row("1", "A"), row("2", "A"), row("3", "C"), row("4", "B", basis: .ai)]
        let rules = pack(origins: 2)
        XCTAssertEqual(try assess(partial, sources, rules: rules).issues.map(\.reason), ["insufficient_origins"])
        let full = partial + [row("5", "B")]
        let result = try assess(full, sources, rules: rules)
        XCTAssertEqual(result.typedFactIds, ["1", "2", "5"])
        XCTAssertEqual(result.hypothesisIds, ["3", "4"])
        XCTAssertEqual(try assess(full.reversed(), sources.reversed(), rules: rules), result)
        let ambiguous = try assess(full + [row("6", "A", target: "y", basis: .ai)], sources, rules: rules)
        XCTAssertEqual(ambiguous.issues.map(\.reason), ["unconfirmed_target"])
        XCTAssertTrue(ambiguous.typedFactIds.isEmpty)
    }

    func testDistinctTargetsAndAllRequiredRelations() throws {
        let sources = [source("A"), source("B")]
        let rows = [row("one", "A"), row("two", "B", target: "y")]
        XCTAssertEqual(try assess(rows, sources, rules: pack(minimum: 2, maximum: 2, extra: 0)).status, "valid")
        let conflict = try assess(rows, sources, complete: false)
        XCTAssertEqual(conflict.status, "invalid")
        XCTAssertEqual(conflict.issues.map(\.reason), ["conflict", "incomplete"])
        let missing = try assess(rows, sources, rules: pack(maximum: 2, extra: 1))
        XCTAssertEqual(missing.issues.map(\.relation), ["inspector"])
        XCTAssertTrue(missing.typedFactIds.isEmpty)
        let inspector = row("i", "B", target: "p", relation: "inspector", type: "person")
        XCTAssertEqual(try assess(rows + [inspector], sources, rules: pack(maximum: 2, extra: 1)).status, "valid")
        XCTAssertEqual(try assess([inspector], sources).issues.first?.reason, "wrong_relation")
        XCTAssertEqual(try assess([row("p", "A", type: "person")], sources).issues.first?.reason, "type_mismatch")
        XCTAssertEqual(try assess(rows, sources, missing: true).status, "unresolved")
    }

    func testTimeAndTransitiveWithdrawalAreScoped() throws {
        let rows = [row("a", "A"), row("b", "B"), row("c", "C"), row("d", "D")]
        let sources = [source("A", withdrawn: "2026-12-01T12:00:00Z"), source("B", parent: "A"),
                       source("C", parent: "B"), source("D")]
        XCTAssertEqual(try assess(rows, sources).typedFactIds, ["a", "d"])
        let revoked = try assess(rows, sources, at: "2026-12-01T12:00:00Z")
        XCTAssertEqual(revoked.withdrawnFactIds, ["a", "b", "c"])
        XCTAssertEqual(revoked.issues.first?.reason, "withdrawn")
        XCTAssertEqual(revoked.typedFactIds, [])
        let end = try assess(rows, sources, at: later)
        XCTAssertEqual(end.inactiveFactIds, ["a", "b", "c", "d"])
        XCTAssertEqual(end.issues.map(\.reason), ["missing_required"])
        let wrong = try assess([row("bad", "D", type: "old")], sources, at: later)
        XCTAssertEqual(wrong.status, "invalid")
        reject(.stale, try assess(rows, sources, at: "2026-11-30T23:59:59Z"))
        reject(.invalid, try assess([row("a", "A", until: now)], sources))
        reject(.invalid, try assess(rows, sources, at: "2026-02-30T00:00:00Z"))
    }

    func testClosedProvenanceAndLimits() throws {
        let rows = [row("a", "A")]
        reject(.invalid, try assess(rows, [source("A"), source("A")]))
        reject(.invalid, try assess(rows + rows, [source("A")]))
        reject(.invalid, try assess(rows, [source("A", parent: "B"), source("B", parent: "A")]))
        let missing = try assess(rows, [source("A", parent: "missing")])
        XCTAssertEqual(missing.status, "unresolved")
        XCTAssertEqual(missing.issues.first?.reason, "missing_parent")
        let mixed = try assess(rows, [source("A", withdrawn: now), source("B", parent: "missing")])
        XCTAssertEqual(mixed.status, "invalid")
        XCTAssertTrue(mixed.issues.map(\.reason).starts(with: ["withdrawn", "missing_parent"]))
        reject(.invalid, try assess(rows, [source("K")]))
        reject(.limit, try assess(rows, (0...128).map { source("\($0)") }))
        let chain = [source("A")] + (1...8).map { source("\($0)", parent: $0 == 1 ? "A" : "\($0-1)") }
        XCTAssertEqual(try assess(rows, chain).status, "valid")
        reject(.limit, try assess(rows, chain + [source("9", parent: "8")]))
        reject(.limit, try assess(Array(repeating: rows[0], count: 129), [source("A")], missing: true))
        XCTAssertEqual(try assess(rows, []).issues.first?.reason, "missing_evidence")
        reject(.invalid, try assess(rows, [source("A")], rules: pack(minimum: 2, maximum: 1)))
        reject(.invalid, try assess(rows, [source("A")], rules: pack(minimum: 2, maximum: 2, origins: 65)))
    }

    func testDiffDoesNotMigrateEvenCompatibleSnapshots() throws {
        let original = pack()
        let relaxed = pack("v2", maximum: 2, extra: 0)
        let diff = try relaxed.changes(from: original)
        XCTAssertTrue(diff.backwardCompatible)
        XCTAssertEqual(diff.changed, ["inspection"])
        XCTAssertEqual(diff.added, ["inspector"])
        XCTAssertEqual(try original.changes(from: relaxed).removed, ["inspector"])
        for stricter in [pack("v2", origins: 2), pack("v2", extra: 1), pack("v2", type: "file")] {
            XCTAssertFalse(try stricter.changes(from: original).backwardCompatible)
        }
        reject(.invalid, try pack(maximum: 2).changes(from: original))
        reject(.stale, try assess([row("a", "A")], [source("A")], rules: relaxed))
        let other = Pack(namespace: "other", revision: "v2", subjectType: "lot", rules: original.rules)
        reject(.denied, try other.changes(from: original))
        let duplicate = Pack(namespace: "warehouse", revision: "v2", subjectType: "lot", rules: original.rules + original.rules)
        reject(.invalid, try duplicate.changes(from: original))
    }

    func testReobservingAnOriginRuleChangeAltersTheAffectedDecision() throws {
        let update = pack("v2", origins: 2)
        let one = [row("a", "A")], sources = [source("A"), source("B")]
        XCTAssertEqual(try assess(one, sources).typedFactIds, ["a"])
        XCTAssertFalse(try update.changes(from: pack()).backwardCompatible)
        let result = try assess(one, sources, rules: update, revision: "v2")
        XCTAssertEqual(result.issues.first?.reason, "insufficient_origins")
        let both = one + [row("b", "B")]
        XCTAssertEqual(try assess(both, sources, rules: update, revision: "v2").typedFactIds, ["a", "b"])
    }

    func testCorrectValueDoesNotMaskUnverifiedRouteOrRuleChange() throws {
        let originals = [source("A"), source("B"), source("copy", parent: "A")]
        let approved = [row("a", "A"), row("b", "B")]
        let rules = pack(origins: 2)
        XCTAssertEqual(try assess(approved, originals, rules: rules).typedFactIds, ["a", "b"])
        for alternative in [row("b", "B", basis: .ai), row("b", "B", basis: .extraction), row("b", "copy")] {
            let result = try assess([approved[0], alternative], originals, rules: rules)
            XCTAssertTrue(result.typedFactIds.isEmpty)
            XCTAssertEqual(result.status, "unresolved")
        }
        let contradiction = try assess(approved + [row("c", "A", target: "y")], originals, rules: rules)
        XCTAssertEqual(contradiction.status, "invalid")
        XCTAssertTrue(contradiction.typedFactIds.isEmpty)

        let stricter = pack("v2", origins: 2)
        XCTAssertFalse(try stricter.changes(from: pack()).backwardCompatible)
        reject(.stale, try assess([approved[0]], originals, rules: stricter))
        let reevaluated = try assess([approved[0]], originals, rules: stricter, revision: "v2")
        XCTAssertEqual(reevaluated.status, "unresolved")
        XCTAssertEqual(reevaluated.issues.first?.reason, "insufficient_origins")
        XCTAssertTrue(reevaluated.typedFactIds.isEmpty)
    }

    func testLocalFacadeRejectsTamperingAndDoesNotExtendV1() throws {
        let snap = try ProductWire.encode(snapshot([row("a", "A")], [source("A")]))
        let rules = try ProductWire.encode(pack())
        let review = SenseLintReview(scopeRef: "s", workId: "w", sourceRevision: "ledger", complete: true,
            entries: [("a", "lot1", "inspection", "x", "A", .verified, [], [])])
        func check(_ data: Data, request: String = "r", version: String = "ledger") throws -> R.Assessment {
            let result = try Product.assess(snapshot: data, vocabulary: rules, review: review,
                requestId: request, scopeRef: "s", workId: "w", revision: "req",
                subject: "lot1", currentSourceRevision: version, at: now)
            return try ProductWire.decode(R.Assessment.self, from: result)
        }
        XCTAssertEqual(try check(snap).typedFactIds, ["a"])
        reject(.denied, try check(snap, request: "different"))
        reject(.stale, try check(snap, version: "old"))
        for prefix in [#"{"subject":"lot1","#, #"{"extra":1,"#] {
            reject(.invalid, try check(Data(prefix.utf8) + snap.dropFirst()))
        }
        let text = String(decoding: snap, as: UTF8.self)
        reject(.denied, try check(Data(text.replacingOccurrences(of: #""target":"x""#, with: #""target":"y""#).utf8)))
        let diff = try Product.vocabularyChanges(from: rules, to: ProductWire.encode(pack("v2", extra: 1)))
        XCTAssertFalse(try ProductWire.decode(Pack.Difference.self, from: diff).backwardCompatible)
        XCTAssertThrowsError(try FactValidation.Input(packRef: "warehouse", subject: "lot1",
                                                       coverage: "complete", facts: []).validate())
    }
}
