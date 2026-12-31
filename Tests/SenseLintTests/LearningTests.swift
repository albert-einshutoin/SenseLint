import XCTest
@testable import SenseLint

final class LearningTests: XCTestCase {
    private typealias Review = SenseLintReviewCore
    private let observation: Review.Entry = ("o", "failure", "failure_observation", "cause", "screen", .verified, [], [])
    private let check: Review.Entry = ("c", "failure", "independent_check", "cause", "log", .verified, [], [])

    private func assess(_ rows: [Review.Entry], purpose: Review.LearningPurpose = .diagnosis,
                        complete: Bool = true, revision: String = "now", scope: String = "s") throws -> Review.Learning {
        let review = Review(scopeRef: scope, workId: "w", sourceRevision: revision, complete: complete, entries: rows)
        return try review.assessLearning(context: .init(requestId: "r", scopeRef: "s", workId: "w", revision: "v"),
            currentSourceRevision: "now", failureRef: "failure", causeRef: "cause", purpose: purpose)
    }

    private func reject(_ failure: ProductFailure, _ result: @autoclosure () throws -> Review.Learning, line: UInt = #line) {
        XCTAssertThrowsError(try result(), line: line) {
            XCTAssertEqual($0 as? ProductFailure, failure, line: line)
        }
    }

    func testCorroborationRequiresANonReportedOrigin() throws {
        var copy = check
        copy.evidenceRef = observation.evidenceRef
        var second = observation
        second.id = "second"
        second.evidenceRef = "log"
        for incomplete in [[], [observation], [check], [observation, copy],
                           [observation, second], [observation, second, check]] {
            XCTAssertEqual(try assess(incomplete), .hypothesis)
        }
        var again = check
        again.id = "copy"
        for rows in [[observation, check], [check, observation, again], [again, check, observation]] {
            XCTAssertEqual(try assess(rows), .knownIssue(evidenceRefs: ["log", "screen"]))
        }
    }

    func testNoApprovalOrFactFromAProposal() throws {
        for rows in [[], [observation], [observation, check]] {
            XCTAssertEqual(try assess(rows, purpose: .ruleChange), .ruleChangeRequiresApproval)
        }
        var wrong = check
        wrong.id = "wrong"
        wrong.target = "other"
        reject(.denied, try assess([observation, check, wrong], purpose: .ruleChange))
    }

    func testCheckEveryRowBeforeCollapsingOrigins() throws {
        var extra = check
        extra.id = "repeat"
        for state in [Review.Standing.withdrawn, .forbidden] {
            extra.standing = state
            reject(.denied, try assess([observation, check, extra]))
            reject(.denied, try assess([extra, check, observation], purpose: .ruleChange))
        }
        extra.standing = .unknown
        XCTAssertEqual(try assess([observation, check, extra]), .hypothesis)
        extra.standing = .verified
        extra.objections = ["contradiction"]
        XCTAssertEqual(try assess([observation, check, extra]), .hypothesis)
        extra.cleared = ["other"]
        reject(.denied, try assess([observation, check, extra]))
        extra.cleared = extra.objections
        XCTAssertEqual(try assess([observation, check, extra]), .knownIssue(evidenceRefs: ["log", "screen"]))
        for key in [\Review.Entry.subject, \.target, \.relation] {
            var changed = extra
            changed[keyPath: key] = "other"
            reject(.denied, try assess([observation, check, changed], complete: false))
        }
    }

    func testReviewScopeFreshnessAndBudget() throws {
        let rows = [observation, check]
        XCTAssertEqual(try assess(rows, complete: false), .hypothesis)
        reject(.denied, try assess(rows, scope: "other"))
        reject(.stale, try assess(rows, revision: "old"))
        reject(.invalid, try assess(rows + [check]))
        var malformed = check
        malformed.evidenceRef = "K"
        reject(.invalid, try assess([observation, malformed]))
        let copies = (0..<128).map { n in
            var row = observation
            row.id = "o\(n)"
            return row
        }
        XCTAssertEqual(try assess(copies), .hypothesis)
        reject(.limit, try assess(copies + [check]))
    }
}
