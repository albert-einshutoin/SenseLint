import Foundation

/// E27. Synthetic host replay. No messages, people, external runners or approvals.
@main enum DecisionProbe {
    typealias R = SenseLintReviewCore
    typealias Record = R.DecisionRecord
    static let now = "2026-12-25T00:00:00Z", end = "2026-12-30T00:00:00Z"
    static let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "req")
    static let current = ["actor": "person", "location": "reply", "policy": "v1"]
    static let yes = "followers"

    struct Trial {
        let name: String
        let records: [Record]
        let expected: String?
        var complete = true
        var proof = true
        var standing = R.Standing.verified
        var premises = current
        // Only these fixtures model a human review opportunity. An absent end is missing.
        var intervention: (start: Int, end: Int?)?
    }

    static func event(_ id: String, _ state: Record.State) -> Record {
        Record(id: id, subject: "thread", questionRef: "audience", evidenceRef: "source-" + id, state: state)
    }

    static func trials() -> [Trial] {
        let a = event("a", .explicit(value: yes, premises: current, validFrom: now, validUntil: end))
        let b = event("b", .explicit(value: "none", premises: current, validFrom: now, validUntil: end))
        let old = event("old", .explicit(value: "none", premises: current,
                                         validFrom: "2026-12-20T00:00:00Z", validUntil: now))
        let open = event("open", .undecided)
        let reading = event("read", .read)
        var samples: [Trial] = [
            .init(name: "current", records: [a], expected: yes, intervention: (10, 22)),
            .init(name: "redelivered", records: [a,a,a], expected: yes, intervention: (20, 40)),
            .init(name: "read-after", records: [a,reading], expected: yes, intervention: (30, nil)),
            .init(name: "explicit-refusal", records: [b], expected: "none", intervention: (40, 51)),
            .init(name: "no-record", records: [], expected: nil, intervention: (10, nil)),
            .init(name: "open", records: [open], expected: nil, intervention: (20, 49)),
            .init(name: "reopened", records: [a,open], expected: nil, intervention: (30, 80)),
            .init(name: "in-review", records: [a,event("review", .pendingReview)], expected: nil),
            .init(name: "replaced", records: [a,event("archive", .superseded)], expected: nil),
            .init(name: "parallel", records: [a,b], expected: nil, intervention: (40, 82)),
            .init(name: "incomplete", records: [a], expected: nil, complete: false),
            .init(name: "unverified", records: [a], expected: nil, proof: false),
            .init(name: "unknown-authority", records: [a], expected: nil, standing: .unknown),
            .init(name: "expired", records: [old], expected: nil),
            .init(name: "expired-correction", records: [old,a], expected: nil),
            .init(name: "unknown-premises", records: [a], expected: nil, premises: [:])
        ]
        for (name, state) in [("read", Record.State.read), ("handled", .handled), ("inferred", .inferred),
                              ("approval", .approval), ("executed", .executed), ("completed", .completed)] {
            samples.append(.init(name: name, records: [event(name, state)], expected: nil))
        }
        for (key, value) in [("actor", "agent"), ("location", "channel"), ("policy", "v2")] {
            var changed = current
            changed[key] = value
            samples.append(.init(name: key, records: [a], expected: nil, premises: changed))
        }
        return samples
    }

    static func replay(_ sample: Trial, reverse: Bool) throws -> [String: String] {
        let records = reverse ? Array(sample.records.reversed()) : sample.records
        var entries = [R.Entry](), rows = [R.Snapshot.Row](), sources = [R.Snapshot.Source]()
        var seen = Set<String>(), last: String?
        for r in records {
            guard case let .explicit(value, _, start, finish) = r.state else { continue }
            last = value
            guard seen.insert(r.id).inserted else { continue }
            if sample.proof {
                entries.append((r.id, r.subject, r.questionRef, value, r.evidenceRef, sample.standing, [], []))
            }
            let fact = FactValidation.Fact(id: r.id, subject: r.subject, relation: r.questionRef, target: value,
                                           targetType: "answer", certainty: "confirmed", evidenceRef: r.evidenceRef)
            rows.append(.init(fact: fact, basis: .checkedOriginal, observedAt: start, validFrom: start, validUntil: finish))
            sources.append(.init(id: r.evidenceRef, kind: .original, parent: nil, withdrawnAt: nil))
        }
        let review = R(scopeRef: "s", workId: "w", sourceRevision: "ledger", complete: sample.complete, entries: entries)
        let vocabulary = R.Vocabulary(namespace: "policy", revision: "v1", subjectType: "thread",
            rules: [.init(relation: "audience", targetType: "answer", minCount: 1, maxCount: 1, minOrigins: 1)])
        let snapshot = R.Snapshot(context: context, namespace: "policy", vocabularyRevision: "v1",
            sourceRevision: "ledger", subject: "thread", subjectType: "thread", rows: rows, sources: sources)
        let previous = try review.assess(snapshot, vocabulary: vocabulary, context: context,
            subject: "thread", currentSourceRevision: "ledger", at: now)
        let result = try review.assessDecision(context: context, currentSourceRevision: "ledger",
            subject: "thread", questionRef: "audience", currentPremises: sample.premises, at: now, records: records)
        var values = [String: String]()
        // Controls only. No Cookout or Skills implementation makes these reuse decisions.
        if !records.isEmpty { values["any-event"] = last ?? yes }
        values["last-explicit"] = last
        if let id = previous.typedFactIds.first {
            values["vocabulary"] = rows.first { $0.fact.id == id }?.fact.target
        }
        if case let .reusable(value, _) = result { values["decision"] = value }
        precondition(values["decision"] == sample.expected, sample.name)
        return values
    }

    static func main() throws {
        var output = [[String: Any]]()
        for sample in trials() {
            for reverse in [false, true] {
                var row: [String: Any] = ["name": sample.name, "reverse": reverse,
                    "values": try replay(sample, reverse: reverse), "expected": sample.expected as Any]
                if let trace = sample.intervention {
                    row["start"] = trace.start
                    row["end"] = trace.end as Any
                }
                output.append(row)
            }
        }
        print(String(decoding: try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]),
                     as: UTF8.self))
    }
}
