import XCTest
@testable import SenseLint

final class DecisionTests: XCTestCase {
    private typealias Review = SenseLintReviewCore
    private typealias Record = Review.DecisionRecord
    private let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "req")
    private let now = "2026-12-25T00:00:00Z"
    private let end = "2026-12-30T00:00:00Z"
    private let current = ["actor": "person", "location": "reply", "policy": "v1"]
    private let reuse = Review.DecisionAssessment.reusable(value: "followers", evidenceRefs: ["board"])

    private func record(_ id: String = "d", _ state: Record.State? = nil, source: String = "board",
                        subject: String = "thread", question: String = "audience") -> Record {
        Record(id: id, subject: subject, questionRef: question, evidenceRef: source,
               state: state ?? .explicit(value: "followers", premises: current, validFrom: now, validUntil: end))
    }

    private func proof(_ id: String = "d", value: String = "followers", source: String = "board",
                       standing: Review.Standing = .verified) -> Review.Entry {
        (id, "thread", "audience", value, source, standing, [], [])
    }

    private func assess(_ records: [Record], _ entries: [Review.Entry], complete: Bool = true,
                        premises: [String: String]? = nil, time: String? = nil,
                        revision: String = "ledger") throws -> Review.DecisionAssessment {
        let review = Review(scopeRef: "s", workId: "w", sourceRevision: revision, complete: complete, entries: entries)
        return try review.assessDecision(context: context, currentSourceRevision: "ledger", subject: "thread",
            questionRef: "audience", currentPremises: premises ?? current, at: time ?? now, records: records)
    }

    private func reject(_ failure: ProductFailure, _ result: @autoclosure () throws -> Review.DecisionAssessment,
                        line: UInt = #line) {
        XCTAssertThrowsError(try result(), line: line) { XCTAssertEqual($0 as? ProductFailure, failure, line: line) }
    }

    func testReceiptsAndActionsCannotMakeOrAmendDecisions() throws {
        for state in [Record.State.read, .handled, .inferred, .approval, .executed, .completed] {
            let signal = record("s", state)
            XCTAssertEqual(try assess([signal, signal], []), .unresolved)
            XCTAssertEqual(try assess([signal, record()], [proof()]), reuse)
        }
        for state in [Record.State.undecided, .pendingReview] {
            XCTAssertEqual(try assess([record(), record("open", state)], [proof()]), .unresolved)
        }
        XCTAssertEqual(try assess([], []), .unresolved)
    }

    func testOneQuestionAndCurrentIndependentEvidence() throws {
        let rows = [record()]
        XCTAssertEqual(try assess(rows, [proof()]), reuse)
        XCTAssertEqual(try assess(rows, []), .unresolved)
        XCTAssertEqual(try assess(rows, [proof(), proof("extra")]), .unresolved)
        XCTAssertEqual(try assess(rows, [proof()], complete: false), .unresolved)
        XCTAssertEqual(try assess(rows, [proof(standing: .unknown)]), .unresolved)
        var disputed = proof()
        disputed.objections = ["appeal"]
        XCTAssertEqual(try assess(rows, [disputed]), .unresolved)
        disputed.cleared = ["appeal"]
        XCTAssertEqual(try assess(rows, [disputed]), reuse)
        reject(.stale, try assess(rows, [proof()], revision: "previous"))
        reject(.denied, try assess(rows, [proof(standing: .withdrawn)]))
        reject(.denied, try assess(rows, [proof(standing: .forbidden)]))
        reject(.denied, try assess(rows, [proof(value: "everyone")]))
        reject(.denied, try assess(rows, [proof(source: "copy")]))
        reject(.denied, try assess([record(subject: "channel")], [proof()]))
        reject(.denied, try assess([record(question: "approval")], [proof()]))
    }

    func testExpiredPremisesNeverReviveAnOlderAnswer() throws {
        for delta in [["actor": "agent"], ["location": "channel"], ["policy": "v2"], ["new": "key"]] {
            let changed = current.merging(delta) { _, new in new }
            XCTAssertEqual(try assess([record()], [proof()], premises: changed), .invalidated(ids: ["d"]))
        }
        XCTAssertEqual(try assess([record()], [proof()], premises: [:]), .unresolved)
        XCTAssertEqual(try assess([record()], [proof()], time: end), .invalidated(ids: ["d"]))
        XCTAssertEqual(try assess([record()], [proof()], time: "2026-12-24T23:59:59Z"), .invalidated(ids: ["d"]))
        let changed = record("z", .explicit(value: "none", premises: ["policy": "old"], validFrom: now, validUntil: end))
        let archived = record("a", .superseded)
        let entries = [proof(), proof("z", value: "none")]
        for rows in [[record(), archived, changed], [changed, record(), archived]] {
            XCTAssertEqual(try assess(rows, entries), .invalidated(ids: ["a", "z"]))
        }
        reject(.denied, try assess([changed], [proof("z", value: "other")]))
    }

    func testConflictsPrecedeIncompleteSearchAndOrderDoesNotChooseAWinner() throws {
        let other = record("b", .explicit(value: "none", premises: current, validFrom: now, validUntil: end))
        let entries = [proof(), proof("b", value: "none")]
        for rows in [[record(), other], [other, record(), other, record("u", .undecided)]] {
            XCTAssertEqual(try assess(rows, entries), .conflict)
            XCTAssertEqual(try assess(rows, entries.reversed(), complete: false), .conflict)
        }
        reject(.denied, try assess([record(), other, record("late", .read, subject: "other")], entries))
    }

    func testRedeliveryDoesNotMultiplySupportOrHideTampering() throws {
        XCTAssertEqual(try assess([record(), record()], [proof()]), reuse)
        let rows = [record("a", source: "archive"), record(), record("b")]
        let result = try assess(rows, [proof(), proof("a", source: "archive"), proof("b")])
        XCTAssertEqual(result, .reusable(value: "followers", evidenceRefs: ["archive", "board"]))
        reject(.denied, try assess([record(), record("d", .read)], [proof()]))
        reject(.invalid, try assess([record(), record("d", .read, source: "K")], [proof()]))
        reject(.invalid, try assess([record()], [proof(), proof()]))
    }

    func testReassessmentAfterSavedDecisionAndSourceChanges() throws {
        let saved = record()
        XCTAssertEqual(try assess([saved], [proof()]), reuse)

        // The caller must reassess with the independently refreshed source and target.
        reject(.stale, try assess([saved], [proof()], revision: "old-ledger"))
        reject(.denied, try assess([saved], [proof(source: "corrected-board")]))
        reject(.denied, try assess([record(subject: "another-thread")], [proof()]))
        reject(.denied, try assess([record(question: "another-question")], [proof()]))
        XCTAssertEqual(try assess([saved], [proof()], premises: current.merging(["policy": "v2"]) { _, new in new }),
                       .invalidated(ids: ["d"]))
        XCTAssertEqual(try assess([saved], [proof()], time: end), .invalidated(ids: ["d"]))
        XCTAssertEqual(try assess([saved], [proof()], complete: false), .unresolved)

        let alterations = [
            record("d", .explicit(value: "none", premises: current, validFrom: now, validUntil: end)),
            record("d", .explicit(value: "followers", premises: ["policy": "v2"], validFrom: now, validUntil: end)),
            record("d", .explicit(value: "followers", premises: current, validFrom: now, validUntil: "2027-01-01T00:00:00Z"))
        ]
        for altered in alterations {
            for rows in [[saved, altered], [altered, saved]] {
                reject(.denied, try assess(rows, [proof()]))
            }
        }
        XCTAssertEqual(try assess([saved, record("replacement", .superseded)], [proof()]),
                       .invalidated(ids: ["replacement"]))
        reject(.denied, try assess([saved], [proof(standing: .withdrawn)]))
    }

    func testMalformedEventsAndBounds() throws {
        let signal = record("x", .read)
        XCTAssertEqual(try assess(Array(repeating: signal, count: 128), []), .unresolved)
        reject(.limit, try assess(Array(repeating: signal, count: 129), []))
        reject(.invalid, try assess([], [], time: "2026-02-30T00:00:00Z"))
        reject(.invalid, try assess([], [], premises: ["actor": ""]))
        let bad = record("d", .explicit(value: "v", premises: current, validFrom: now, validUntil: now))
        reject(.invalid, try assess([bad], []))
        let many = Dictionary(uniqueKeysWithValues: (0..<128).map { ("p\($0)", "v") })
        let full = record("d", .explicit(value: "followers", premises: many, validFrom: now, validUntil: end))
        XCTAssertEqual(try assess([full], [proof()], premises: many), reuse)
        reject(.limit, try assess([full, record("b")], []))
    }
}
