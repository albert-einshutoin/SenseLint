import Foundation

/// A local attestation from the host. No review fields are accepted on the v1 wire.
public struct SenseLintReview: Sendable {
    public enum Standing: String, Sendable { case verified, unknown, forbidden, withdrawn }
    public typealias Entry = (id: String, subject: String, relation: String, target: String,
                              evidenceRef: String, standing: Standing, objections: [String], cleared: [String])
    /// Only a separate check of the source row and column can establish verifiedOriginal.
    public enum Basis: String, Sendable { case verifiedOriginal, table, ocr, unknown }
    public typealias Original = (id: String, subject: String, relation: String, target: String,
                                 evidenceRef: String, basis: Basis)
    public typealias Witness = (device: String, round: String, review: SenseLintReview, originals: [Original])

    /// The host fixes the expected context and source rows independently of the v1 messages.
    public struct StageRequirement: Sendable {
        fileprivate let core: SenseLintReviewCore.StageRequirement

        public init(requestId: String, scopeRef: String, workId: String, revision: String,
                    packRef: String, subject: String, target: String?, rows: [(id: String, evidenceRef: String)]) {
            let context = ProductContext(requestId: requestId, scopeRef: scopeRef, workId: workId, revision: revision)
            core = .init(context: context, packRef: packRef, subject: subject, target: target, rows: rows)
        }
    }

    private let scopeRef, workId, sourceRevision: String
    private let complete: Bool
    private let entries: [Entry]

    /// Cleared IDs must come from authorized resolutions for this exact claim and version.
    public init(scopeRef: String, workId: String, sourceRevision: String, complete: Bool, entries: [Entry]) {
        self.scopeRef = scopeRef
        self.workId = workId
        self.sourceRevision = sourceRevision
        self.complete = complete
        self.entries = entries
    }

    fileprivate func kernelReview() throws -> SenseLintReviewCore {
        try ProductWire.bound(entries.count <= 128)
        return SenseLintReviewCore(scopeRef: scopeRef, workId: workId, sourceRevision: sourceRevision,
                                   complete: complete, entries: entries.map { entry in
            let state: SenseLintReviewCore.Standing = switch entry.standing {
            case .verified: .verified
            case .unknown: .unknown
            case .forbidden: .forbidden
            case .withdrawn: .withdrawn
            }
            return (entry.id, entry.subject, entry.relation, entry.target, entry.evidenceRef,
                    state, entry.objections, entry.cleared)
        })
    }
}

public enum Product {
    public static let maxBytes = ProductWire.maxBytes

    /// Local host inputs, never a v1 exchange. Do not accept the vocabulary or source metadata from a model.
    public static func assess(snapshot: Data, vocabulary: Data, review: SenseLintReview,
                              requestId: String, scopeRef: String, workId: String, revision: String,
                              subject: String, currentSourceRevision: String, at time: String) throws -> Data {
        let context = ProductContext(requestId: requestId, scopeRef: scopeRef, workId: workId, revision: revision)
        let pack = try ProductWire.decode(SenseLintReviewCore.Vocabulary.self, from: vocabulary)
        let records = try ProductWire.decode(SenseLintReviewCore.Snapshot.self, from: snapshot)
        let result = try review.kernelReview().assess(records, vocabulary: pack, context: context,
            subject: subject, currentSourceRevision: currentSourceRevision, at: time)
        return try ProductWire.encode(result)
    }

    /// Compare the domain rules without changing the current version or migrating observations.
    public static func vocabularyChanges(from previous: Data, to next: Data) throws -> Data {
        let old = try ProductWire.decode(SenseLintReviewCore.Vocabulary.self, from: previous)
        let new = try ProductWire.decode(SenseLintReviewCore.Vocabulary.self, from: next)
        return try ProductWire.encode(new.changes(from: old))
    }

    /// Bind a v1 reply to an independently retained, host-verified observation in the same request context.
    /// An empty result grants no facts. Discard the entire decision on any error.
    public static func confirmedFacts(request: Data, response: Data, observation: Data) throws
        -> [(id: String, target: String, evidenceRef: String)] {
        try checkedFacts(request: request, response: response, observation: observation) { input, output, rows, _ in
            try FactValidation.confirmedFacts(for: input, output: output, observed: rows)
        }
    }

    /// Require a fresh host review in addition to the original v1 observation.
    public static func reviewedFacts(request: Data, response: Data, observation: Data,
                                     review: SenseLintReview, currentSourceRevision: String) throws
        -> [(id: String, target: String, evidenceRef: String)] {
        try checkedFacts(request: request, response: response, observation: observation) { input, output, rows, context in
            try review.kernelReview().reviewedFacts(for: input, output: output, observed: rows,
                                                    context: context, currentSourceRevision: currentSourceRevision)
        }
    }

    /// Reject partial or stale device reports. The host supplies a new read round on reconnect.
    public static func reconciledFacts(request: Data, response: Data, observation: Data,
                                       currentSourceRevision: String, requiredDevices: [String],
                                       round: String, witnesses: [SenseLintReview.Witness]) throws
        -> [(id: String, target: String, evidenceRef: String)] {
        try checkedFacts(request: request, response: response, observation: observation) { input, output, rows, context in
            try SenseLintReviewCore.reconciledFacts(for: input, output: output, observed: rows, context: context,
                currentSourceRevision: currentSourceRevision, requiredDevices: requiredDevices, round: round,
                witnesses: kernelWitnesses(witnesses))
        }
    }

    /// Return only the required rows, and only if all are confirmed after full reconciliation.
    public static func stageFacts(request: Data, response: Data, observation: Data,
                                  currentSourceRevision: String, requiredDevices: [String], round: String,
                                  witnesses: [SenseLintReview.Witness], requirement: SenseLintReview.StageRequirement) throws
        -> [(id: String, target: String, evidenceRef: String)] {
        try checkedFacts(request: request, response: response, observation: observation) { input, output, rows, context in
            try SenseLintReviewCore.stageFacts(for: input, output: output, observed: rows, context: context,
                currentSourceRevision: currentSourceRevision, requiredDevices: requiredDevices, round: round,
                witnesses: kernelWitnesses(witnesses), requirement: requirement.core)
        }
    }

    private static func kernelWitnesses(_ witnesses: [SenseLintReview.Witness]) throws -> [SenseLintReviewCore.Witness] {
        try ProductWire.bound(witnesses.count <= SenseLintReviewCore.maxDevices)
        return try witnesses.map { witness in
            try ProductWire.bound(witness.originals.count <= 128)
            let originals: [SenseLintReviewCore.Original] = witness.originals.map {
                ($0.id, $0.subject, $0.relation, $0.target, $0.evidenceRef, $0.basis == .verifiedOriginal)
            }
            return (witness.device, witness.round, try witness.review.kernelReview(), originals)
        }
    }

    private static func checkedFacts(request: Data, response: Data, observation: Data,
                                     check: (FactValidation.Input, FactValidation.Output, FactValidation.Input,
                                             ProductContext) throws -> [FactValidation.Fact]) throws
        -> [(id: String, target: String, evidenceRef: String)] {
        typealias Request = ProductWire.Request<FactValidation.Input>
        func frame(_ data: Data) throws -> (ProductContext, FactValidation.Input) {
            let message = try ProductWire.decode(Request.self, from: data)
            guard message.schema == FactValidation.schema else { throw ProductFailure.unsupported }
            let context = ProductContext(requestId: message.requestId, scopeRef: message.scopeRef,
                                         workId: message.workId, revision: message.revision)
            try context.validate()
            return (context, message.input)
        }
        let (context, input) = try frame(request)
        let (source, rows) = try frame(observation)
        guard context.scopeRef == source.scopeRef, context.workId == source.workId,
              context.requestId == source.requestId else { throw ProductFailure.denied }
        guard context.revision == source.revision else { throw ProductFailure.stale }
        let output = try ProductPort<FactValidation> { _ in response }.call(input, context: context)
        let facts = try check(input, output, rows, context)
        return facts.map { ($0.id, $0.target, $0.evidenceRef) }
    }

    public static func respond(_ request: Data) -> Data {
        do {
            return try ProductWire.respond(FactValidation.self, to: request)
        } catch ProductFailure.limit {
            return Data(#"{"transportError":"limit"}"#.utf8)
        } catch {
            return Data(#"{"transportError":"invalid"}"#.utf8)
        }
    }
}
