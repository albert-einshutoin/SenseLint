import Foundation

// Only the research harness constructs host attestations from synthetic JSON.
@main enum Replay {
    struct Pair: Decodable {
        let request, observation, scopeRef, workId, sourceRevision, current: String
        let complete: Bool
        let id, subject, relation, target, evidenceRef, standing: String
        let objections, cleared: [String]
        let devices: [Device]?
    }

    struct Original: Decodable {
        let id, subject, relation, target, evidenceRef, basis: String
    }

    struct Device: Decodable {
        let device, round, version, standing: String
        let complete: Bool
        let objections, cleared: [String]
        let original: Original?
    }

    static func main() throws {
        let baseline = CommandLine.arguments.contains("--base")
        let reconnect = CommandLine.arguments.contains("--reconnect")
        while let line = readLine() {
            let p = try JSONDecoder().decode(Pair.self, from: Data(line.utf8))
            let q = Data(p.request.utf8), o = Data(p.observation.utf8)
            guard let state = SenseLintReview.Standing(rawValue: p.standing) else { throw ProductFailure.invalid }
            let review = SenseLintReview(scopeRef: p.scopeRef, workId: p.workId, sourceRevision: p.sourceRevision,
                complete: p.complete, entries: [(p.id, p.subject, p.relation, p.target, p.evidenceRef,
                                                 state, p.objections, p.cleared)])
            let response = Product.respond(q)
            do {
                let rows: [(id: String, target: String, evidenceRef: String)]
                if reconnect {
                    guard let devices = p.devices else { throw ProductFailure.invalid }
                    let reports: [SenseLintReview.Witness] = try devices.map { d in
                        guard let state = SenseLintReview.Standing(rawValue: d.standing) else {
                            throw ProductFailure.invalid
                        }
                        let check = SenseLintReview(scopeRef: p.scopeRef, workId: p.workId, sourceRevision: d.version,
                            complete: d.complete, entries: [(p.id, p.subject, p.relation, p.target, p.evidenceRef,
                                                           state, d.objections, d.cleared)])
                        let originals: [SenseLintReview.Original] = try d.original.map {
                            guard let basis = SenseLintReview.Basis(rawValue: $0.basis) else {
                                throw ProductFailure.invalid
                            }
                            return [($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, basis)]
                        } ?? []
                        return (d.device, d.round, check, originals)
                    }
                    rows = try Product.reconciledFacts(request: q, response: response, observation: o,
                        currentSourceRevision: p.current, requiredDevices: ["A","B"], round: "r2", witnesses: reports)
                } else if baseline {
                    rows = try Product.confirmedFacts(request: q, response: response, observation: o)
                } else {
                    rows = try Product.reviewedFacts(request: q, response: response, observation: o,
                                                     review: review, currentSourceRevision: p.current)
                }
                if rows.isEmpty { print("hold") }
                else if rows.count == 1 { print("grant", rows[0].id, rows[0].target, rows[0].evidenceRef) }
                else { throw ProductFailure.invalid }
            } catch ProductFailure.uncertain { print("hold") }
              catch ProductFailure.denied { print("stop") }
              catch ProductFailure.stale { print("stop") }
            fflush(nil)
        }
    }
}
