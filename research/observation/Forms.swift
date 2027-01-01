import Foundation

/// E26. Synthetic structured target fields and independently pinned current originals.
@main enum FormsProbe {
    typealias R = SenseLintReviewCore
    typealias Pin = R.TargetOriginal

    struct Result: Encodable {
        let name: String
        let expected, byFile, byOrigin, byRecord: Bool
    }

    static func run(_ id: String, alias: String, roles: [String]) throws -> [Result] {
        func pin(_ source: String, _ role: String, _ origin: String, _ authority: String,
                 field: String = "form/v2.ref", revision: String = "r2",
                 value: String? = nil, target: String? = nil) -> Pin {
            Pin(document: .init(source: source, role: role, field: field, revision: revision, value: value ?? id),
                origin: origin, authority: authority, target: target ?? id)
        }
        let a = pin("one", roles[0], "A", "issuer")
        let b = pin("two", roles[1], "B", "receiver")
        let alternate = pin("two", roles[1], "B", "receiver", field: "partner/v1.key", value: alias)
        let stale = pin("two", roles[1], "B", "receiver", revision: "r1")
        let older = pin("archive", roles[1], "B", "receiver", revision: "r1")
        let oldForm = pin("two", roles[1], "B", "receiver", field: "form/v1.ref")
        let mirror = pin("mirror", roles[0], "A", "issuer")
        let shared = pin("two", roles[1], "B", "issuer")
        let repeated = pin("two", roles[0], "B", "receiver")
        let other = pin("one", roles[0], "A", "issuer", value: "other", target: "other")
        let wrong = pin("two", roles[1], "B", "receiver", value: "other", target: "other")
        let remapped = pin("two", roles[1], "B", "receiver", target: "other")
        let cases: [(String, Bool, [Pin], [Pin])] = [
            ("current", true, [a,b], [a,b]),
            ("registered-alias", true, [a,alternate], [a,alternate]),
            ("repeat", true, [a,b,b], [a,b]),
            ("mirror-plus-independent", true, [a,mirror,b], [a,mirror,b]),
            ("old-layout", false, [a,oldForm], [a,b]),
            ("old-revision", false, [a,stale], [a,b]),
            ("late-old", false, [a,b,stale], [a,b]),
            ("alias-not-pinned", false, [a,alternate], [a,b]),
            ("superseded", false, [a,older,b], [a,b]),
            ("two-live-revisions", false, [a,older,b], [a,older,b]),
            ("mirror-only", false, [a,mirror], [a,mirror]),
            ("same-authority", false, [a,shared], [a,shared]),
            ("missing-role", false, [a,repeated], [a,repeated]),
            ("both-wrong", false, [other,wrong], [other,wrong]),
            ("conflicting-alias", false, [a,remapped], [a,remapped]),
            ("missing-pin", false, [a,b], [a]),
            ("missing-document", false, [a], [a,b])
        ]
        var results = [Result]()
        for (name, expected, reading, registry) in cases {
            for reverse in [false, true] {
                let rows = reverse ? Array(reading.reversed()) : reading
                let documents = rows.map(\.document)
                let files = try R.sameTarget(expected: id, observed: documents.map(\.value),
                                             origins: documents.map(\.source), minimum: 2)
                let origins = try R.sameTarget(expected: id, observed: documents.map(\.value),
                                               origins: rows.map(\.origin), minimum: 2)
                let actual = try R.sameTarget(expected: id, observed: documents, originals: registry,
                                              requiredRoles: roles, minimum: 2)
                precondition(actual == expected, name)
                results.append(.init(name: "\(id)/\(name)/\(reverse ? "reverse" : "forward")",
                                     expected: expected, byFile: files, byOrigin: origins, byRecord: actual))
            }
        }
        return results
    }

    static func main() throws {
        let rows = try run("PAL-71", alias: "TRAY-701", roles: ["packing", "unloading"])
            + run("LEASE-52", alias: "UNIT-372", roles: ["renewal", "acknowledgement"])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        print(String(decoding: try encoder.encode(rows), as: UTF8.self))
    }
}
