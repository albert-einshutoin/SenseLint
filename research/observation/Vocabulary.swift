import Foundation

/// Synthetic host. In production the source graph and review must be obtained independently.
@main enum VocabularyProbe {
    typealias Review = SenseLintReviewCore
    struct Trial: Decodable {
        let vocabulary, snapshot: String
        let complete: Bool
        let objection, unknown: Bool
    }

    static func main() throws {
        while let line = readLine() {
            let trial = try JSONDecoder().decode(Trial.self, from: Data(line.utf8))
            let records = Data(trial.snapshot.utf8)
            let snapshot = try ProductWire.decode(Review.Snapshot.self, from: records)
            let entries: [SenseLintReview.Entry] = snapshot.rows.map { row in
                let fact = row.fact
                return (fact.id, fact.subject, fact.relation, fact.target, fact.evidenceRef,
                        trial.unknown ? .unknown : .verified, trial.objection ? ["dispute"] : [], [])
            }
            let review = SenseLintReview(scopeRef: "s", workId: "w", sourceRevision: "ledger",
                                         complete: trial.complete, entries: entries)
            var baseline = "outside_v1"
            if ["contacts", "meetings"].contains(snapshot.namespace) {
                let old = FactValidation.Input(packRef: snapshot.namespace + "/v1", subject: "item",
                    coverage: trial.complete ? "complete" : "partial", facts: snapshot.rows.map(\.fact))
                baseline = try FactValidation.evaluate(old).status
            }
            do {
                let result = try Product.assess(snapshot: records, vocabulary: Data(trial.vocabulary.utf8), review: review,
                    requestId: "r", scopeRef: "s", workId: "w", revision: "req", subject: "item",
                    currentSourceRevision: "ledger", at: "2026-12-01T00:00:00Z")
                print(baseline, String(decoding: result, as: UTF8.self))
            } catch ProductFailure.stale {
                print(baseline, #"{"status":"stale","typedFactIds":[]}"#)
            }
        }
    }
}
