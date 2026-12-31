import Foundation

/// E22. Synthetic host state shared by two source-based projections and the real Swift kernels.
@main enum Stages {
    typealias K = FactValidation
    typealias Review = SenseLintReviewCore
    static let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "2")
    static let expected = Review.StageRequirement(context: context, packRef: "contacts/v1", subject: "c",
        target: "p", rows: [("a", "A"), ("b", "B")])

    struct Sample {
        var input = K.Input(packRef: "contacts/v1", subject: "c", coverage: "complete",
            facts: expected.rows.map { K.Fact(id: $0.id, subject: "c", relation: "billing_contact",
                target: "p", targetType: "person", certainty: "confirmed", evidenceRef: $0.evidenceRef) })
        var request = context
        var source = "v", round = "t"
        var standing = Review.Standing.verified
        var original = true, device = true
        var label = "approved"

        // Noodle compact order projection: one order, no prompts, only billing_contact registered.
        // A surviving order is a scheduling signal. Neither projection verifies a business fact.
        func projections() -> [String: String] {
            let keys = input.facts.map { $0.relation.trimmingCharacters(in: .whitespacesAndNewlines) }
            let kept = keys.filter { $0 == "billing_contact" }.count
            let order = keys.contains("") ? "reject" :
                (input.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || kept == 0 ? "drop" : "match")

            // TAKT fixed branches. Label selection is supplied, not inferred by a judge.
            let branches = expected.rows.map { row in
                input.facts.first { $0.id == row.id }?.certainty == "confirmed"
            }
            func match(_ ok: Bool) -> String { ok ? "match" : "no_match" }
            let when = input.coverage == "unknown" ? "missing_state" : match(input.coverage == "complete")
            func ordered(_ rules: [(label: String, guarded: Bool)]) -> String {
                let labels = Set(rules.map(\.label))
                let selected = labels.count == 1 ? rules[0].label : label
                for rule in rules where rule.label == selected {
                    if rule.guarded && when == "missing_state" { return "missing_state" }
                    if rule.guarded && when != "match" { continue }
                    return selected == "approved" ? "match" : "other_rule"
                }
                return "no_match"
            }
            let yes = ("approved", false), gated = ("approved", true), no = ("needs_fix", false)
            return ["order": order, "singleLabel": ordered([yes]), "selectedLabel": ordered([yes, no]),
                    "when": when, "labelAndWhen": ordered([gated, no]),
                    "guardThenSameLabel": ordered([gated, yes]),
                    "all": match(branches.allSatisfy { $0 }), "any": match(branches.contains(true))]
        }

        func check(_ mode: String) throws -> String {
            do {
                let output = try K.evaluate(input)
                if mode == "v1" { return output.status == "valid" ? "match" : output.reason }
                let review = Review(scopeRef: request.scopeRef, workId: request.workId, sourceRevision: source,
                    complete: true, entries: input.facts.map {
                        ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, standing, [], [])
                    })
                let originals: [Review.Original] = input.facts.map {
                    ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, original)
                }
                let reports: [Review.Witness] = device ? [("d", round, review, originals)] : []
                let facts: [K.Fact]
                if mode == "E21" {
                    facts = try Review.reconciledFacts(for: input, output: output, observed: input, context: request,
                        currentSourceRevision: "v", requiredDevices: ["d"], round: "t", witnesses: reports)
                } else {
                    facts = try Review.stageFacts(for: input, output: output, observed: input, context: request,
                        currentSourceRevision: "v", requiredDevices: ["d"], round: "t", witnesses: reports,
                        requirement: expected)
                    if !facts.isEmpty {
                        precondition(facts.map(\.id) == ["a", "b"] && facts.map(\.evidenceRef) == ["A", "B"]
                                     && facts.allSatisfy { $0.target == "p" })
                    }
                }
                return facts.isEmpty ? output.reason : "match"
            } catch let failure as ProductFailure {
                return failure.rawValue
            }
        }
    }

    static func main() throws {
        // Hand-labelled expectations for one specific consuming stage, before executing the probes.
        let cases: [(String, String, (inout Sample) -> Void)] = [
            ("all-present", "match", { _ in }),
            ("reverse", "match", { $0.input.facts.reverse() }),
            ("different-label", "match", { $0.label = "needs_fix" }),
            ("extra-support", "match", { var c = $0.input.facts[0]; c.id = "c"; $0.input.facts.append(c) }),
            ("no-rows", "missing", { $0.input.facts = [] }),
            ("missing-b", "uncertain", { $0.input.facts.removeLast() }),
            ("inferred-b", "uncertain", { $0.input.facts[1].certainty = "inferred" }),
            ("explicit-b", "uncertain", { $0.input.facts[1].certainty = "explicit" }),
            ("different-row", "uncertain", { $0.input.facts[1].id = "other" }),
            ("swapped", "denied", { $0.input.facts[0].evidenceRef = "B"; $0.input.facts[1].evidenceRef = "A" }),
            ("different-source", "denied", { $0.input.facts[1].evidenceRef = "b" }),
            ("different-subject", "denied", {
                $0.input.subject = "other"
                for i in $0.input.facts.indices { $0.input.facts[i].subject = "other" }
            }),
            ("different-target", "denied", { for i in $0.input.facts.indices { $0.input.facts[i].target = "q" } }),
            ("other-pack", "denied", {
                $0.input.packRef = "meetings/v1"
                for i in $0.input.facts.indices {
                    $0.input.facts[i].relation = "meeting_document"
                    $0.input.facts[i].targetType = "document"
                }
            }),
            ("other-request", "denied", { $0.request = .init(requestId: "x", scopeRef: "s", workId: "w", revision: "2") }),
            ("old-request", "stale", { $0.request = .init(requestId: "r", scopeRef: "s", workId: "w", revision: "1") }),
            ("old-source", "stale", { $0.source = "old" }),
            ("old-round", "stale", { $0.round = "old" }),
            ("withdrawn", "denied", { $0.standing = .withdrawn }),
            ("authority-unknown", "uncertain", { $0.standing = .unknown }),
            ("not-original", "uncertain", { $0.original = false }),
            ("offline", "uncertain", { $0.device = false }),
            ("partial", "incomplete", { $0.input.coverage = "partial" }),
            ("unknown", "incomplete", { $0.input.coverage = "unknown" }),
            ("conflict", "conflict", { $0.input.facts[1].target = "q" }),
            ("wrong-type", "type_mismatch", { $0.input.facts[1].targetType = "document" }),
            ("mixed-role", "wrong_relation", { $0.input.facts[1].relation = "contact" }),
            ("padded-role", "invalid", { $0.input.facts[1].relation = " billing_contact " }),
            ("missing-role", "invalid", { $0.input.facts[1].relation = "" }),
            ("duplicate", "invalid", { $0.input.facts[1].id = "a" })
        ]
        var results = [String: [String: String]]()
        var counts = [String: [String: Int]]()
        for (name, oracle, change) in cases {
            var sample = Sample()
            change(&sample)
            var signals = sample.projections()
            for mode in ["v1", "E21", "E22"] { signals[mode] = try sample.check(mode) }
            precondition(results[name] == nil && signals["E22"] == oracle, name)
            for (method, status) in signals {
                let bucket = (oracle == "match" ? "positive" : "negative") + (status == "match" ? "Hit" : "Stop")
                counts[method, default: [:]][bucket, default: 0] += 1
            }
            signals["expected"] = oracle
            results[name] = signals
        }
        struct Report: Encodable {
            let counts: [String: [String: Int]]
            let examples: [String: [String: String]]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(Report(counts: counts, examples: results)), as: UTF8.self))
    }
}
