import Foundation

/// E23. The article projections are signals only. No haro instance, model, or approval is involved.
@main enum LearningProbe {
    typealias R = SenseLintReviewCore
    static let context = ProductContext(requestId: "r", scopeRef: "scope", workId: "work", revision: "request")
    static func row(_ id: String, _ source: String, check: Bool = false) -> R.Entry {
        (id, "failure", check ? "independent_check" : "failure_observation", "cause", source, .verified, [], [])
    }

    // Control: identify a document with two fixed, independently specified rows.
    // A v1 document has no report/check distinction and cannot represent a rule change.
    static func stage(_ review: R) throws -> String {
        let input = FactValidation.Input(packRef: "meetings/v1", subject: "failure", coverage: "complete",
            facts: review.entries.map { entry in
                .init(id: entry.id, subject: entry.subject, relation: "meeting_document", target: entry.target,
                      targetType: "document", certainty: "confirmed", evidenceRef: entry.evidenceRef)
            })
        let originals: [R.Original] = input.facts.map { ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, true) }
        let ledger = R(scopeRef: review.scopeRef, workId: review.workId, sourceRevision: review.sourceRevision,
            complete: review.complete, entries: review.entries.map { entry in
                var projected = entry
                projected.relation = "meeting_document"
                return projected
            })
        let required = R.StageRequirement(context: context, packRef: "meetings/v1", subject: "failure", target: "cause",
                                          rows: [("o", "screen"), ("c", "log")])
        let facts = try R.stageFacts(for: input, output: FactValidation.evaluate(input), observed: input, context: context,
            currentSourceRevision: "now", requiredDevices: ["d"], round: "t",
            witnesses: [("d", "t", ledger, originals)], requirement: required)
        return facts.isEmpty ? "empty" : "signal"
    }

    static func replay(_ review: R, _ purpose: R.LearningPurpose) throws -> [String: String] {
        func status(_ test: () throws -> String) throws -> String {
            do { return try test() } catch let failure as ProductFailure { return failure.rawValue }
        }
        let matches = review.entries.filter { $0.subject == "failure" && $0.target == "cause" }
        let reports = matches.filter { $0.relation == "failure_observation" }
        let corroborated = matches.contains { check in
            check.relation == "independent_check" && check.standing == .verified
                && reports.contains { $0.evidenceRef != check.evidenceRef && $0.standing == .verified }
        }
        let local = try status {
            switch try review.assessLearning(context: context, currentSourceRevision: "now",
                                             failureRef: "failure", causeRef: "cause", purpose: purpose) {
            case .hypothesis: return "hypothesis"
            case .ruleChangeRequiresApproval: return "proposal"
            case .knownIssue(let refs): return refs.joined(separator: ",")
            }
        }
        return ["stage": try status { try stage(review) },
                "repeat": matches.count >= 2 ? "signal" : "stop",
                "crossCheck": corroborated ? "signal" : "stop", "local": local]
    }

    static func main() throws {
        let o = row("o", "screen"), c = row("c", "log", check: true)
        let another = row("a", "code", check: true)
        var revoked = row("replay", "screen")
        revoked.standing = .withdrawn
        var disputed = c
        disputed.objections = ["objection"]
        var resolved = disputed
        resolved.cleared = ["objection"]
        var conflict = another
        conflict.target = "other"
        var unverified = another
        unverified.standing = .unknown
        var foreign = another
        foreign.subject = "other"
        var results = [String: [String: String]]()

        func run(_ name: String, _ expected: String, _ entries: [R.Entry], purpose: R.LearningPurpose = .diagnosis,
                 complete: Bool = true, version: String = "now") throws {
            var sample = [String: String]()
            for order in [entries, Array(entries.reversed())] {
                let review = R(scopeRef: "scope", workId: "work", sourceRevision: version,
                               complete: complete, entries: order)
                let current = try replay(review, purpose)
                precondition(current["local"] == expected && (sample.isEmpty || sample == current), name)
                sample = current
            }
            sample["expected"] = expected
            sample["purpose"] = purpose == .diagnosis ? "diagnosis" : "ruleChange"
            results[name] = sample
        }
        try run("independent", "log,screen", [o, c])
        try run("different-check", "code,screen", [o, another])
        try run("duplicate-check", "log,screen", [o, c, row("copy", "log", check: true)])
        try run("cleared", "log,screen", [o, resolved])
        try run("two-checks", "code,log,screen", [o, c, another])
        try run("empty", "hypothesis", [])
        try run("report-only", "hypothesis", [o])
        try run("check-only", "hypothesis", [c])
        try run("same-origin", "hypothesis", [o, row("c", "screen", check: true)])
        try run("same-origin-128", "hypothesis", (0..<128).map { row("r\($0)", "screen") })
        try run("two-reports", "hypothesis", [o, row("c", "log")])
        try run("second-hand", "hypothesis", [o, c, row("copy", "log")])
        try run("no-report", "hypothesis", [row("o", "screen", check: true), c])
        try run("unverified-extra", "hypothesis", [o, c, unverified])
        try run("open-objection", "hypothesis", [o, disputed])
        try run("incomplete", "hypothesis", [o, c], complete: false)
        try run("stale", "stale", [o, c], version: "old")
        try run("withdrawn-copy", "denied", [o, c, revoked])
        try run("contradiction", "denied", [o, c, conflict])
        try run("other-failure", "denied", [o, c, foreign])
        try run("duplicate-id", "invalid", [o, c, c])
        try run("proposal", "proposal", [o, c], purpose: .ruleChange)
        try run("proposal-no-evidence", "proposal", [], purpose: .ruleChange)
        try run("proposal-withdrawn", "denied", [o, c, revoked], purpose: .ruleChange)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(results), as: UTF8.self))
    }
}
