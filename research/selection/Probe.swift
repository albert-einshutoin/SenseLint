// Standalone experiment. Compile alongside the unchanged library, outside SwiftPM.
import Foundation

typealias Ref = FactValidation
typealias Request = ProductWire.Request<Ref.Input>

enum Fused: ProductKernel {
    static let schema = Ref.schema
    static func validateInput(_ x: Ref.Input) throws { try Ref.validateInput(x) }
    static func verify(_ y: Ref.Output, for x: Ref.Input) throws { try Ref.verify(y, for: x) }

    @inline(never)
    static func evaluate(_ x: Ref.Input) throws -> Ref.Output {
        try x.validate()
        let meeting = x.packRef == "meetings/v1"
        let relation = meeting ? "meeting_document" : "billing_contact"
        let type = meeting ? "document" : "person"
        var ids = Set<String>(), targets = Set<String>(), refs = Set<String>()
        var confirmed = [String]()
        var first: String?
        var conflict = false, wrong = false, mismatch = false
        for f in x.facts {
            guard f.subject == x.subject else { throw ProductFailure.denied }
            ids.insert(f.id)
            targets.insert(f.target)
            refs.insert(f.evidenceRef)
            if f.relation != relation { wrong = true }
            if f.targetType != type { mismatch = true }
            if f.certainty == "confirmed" {
                confirmed.append(f.id)
                if let first { if first != f.target { conflict = true } }
                else { first = f.target }
            }
        }
        // A foreign subject later in the input takes precedence over a duplicate.
        try ProductWire.require(ids.count == x.facts.count)
        let decision: (String, String)
        if wrong { decision = ("invalid", "wrong_relation") }
        else if mismatch { decision = ("invalid", "type_mismatch") }
        else if conflict { decision = ("invalid", "conflict") }
        else if x.coverage != "complete" { decision = ("unresolved", "incomplete") }
        else if targets.isEmpty { decision = ("unresolved", "missing") }
        else if targets.count > 1 { decision = ("unresolved", "ambiguous") }
        else if first == nil { decision = ("unresolved", "unconfirmed") }
        else { decision = ("valid", "confirmed") }
        return Ref.Output(status: decision.0, reason: decision.1,
                          typedFactIds: decision.0 == "valid" ? confirmed.sorted() : [],
                          candidates: targets.sorted(), evidenceRefs: refs.sorted())
    }
}

@inline(never)
func reference(_ x: Ref.Input) throws -> Ref.Output { try Ref.evaluate(x) }

@inline(never)
func decode(_ data: Data) throws -> Request { try ProductWire.decode(Request.self, from: data) }

// Only for the restricted fixtures checked by run.py. This is not a wire format.
@inline(never)
func project(_ x: Ref.Input) -> String {
    var fields = [x.packRef, x.subject, x.coverage]
    for f in x.facts {
        fields += [f.id, f.subject, f.relation, f.target, f.targetType, f.certainty, f.evidenceRef]
    }
    return fields.joined(separator: "\t")
}

func measure(_ count: Int, _ operation: () throws -> Int) rethrows {
    for _ in 0..<3 { _ = try operation() }
    var total = 0
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<count { total += try operation() }
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    print(count, elapsed, total)
}

@main
enum Probe {
    static func main() throws {
        let mode = CommandLine.arguments[1]
        while let line = readLine() {
            let data = Data(line.utf8)
            if mode == "raw" {
                print(String(decoding: Product.respond(data), as: UTF8.self))
                continue
            }
            let x = try decode(data).input
            let count = 8192 / max(8, x.facts.count)
            switch mode {
            case "ref", "fuse":
                let evaluate = mode == "ref" ? reference : Fused.evaluate
                try measure(count) {
                    let y = try evaluate(x)
                    return y.reason.utf8.count + y.candidates.count + y.evidenceRefs.count + y.typedFactIds.count
                }
            case "decode":
                try measure(count / 8) { try decode(data).input.facts.count }
            case "project":
                measure(count) { project(x).utf8.count }
            case "wire":
                measure(count / 8) { Product.respond(data).count }
            case "wire-fuse":
                try measure(count / 8) { try ProductWire.respond(Fused.self, to: data).count }
            case "check":
                for evaluate in [reference, Fused.evaluate] {
                    do {
                        print(String(decoding: try ProductWire.encode(evaluate(x)), as: UTF8.self))
                    } catch let failure as ProductFailure {
                        print(String(decoding: try ProductWire.encode(failure), as: UTF8.self))
                    }
                }
                print(String(decoding: Product.respond(data), as: UTF8.self))
                print(String(decoding: try ProductWire.respond(Fused.self, to: data), as: UTF8.self))
                print(project(x))
            default: fatalError("unknown mode")
            }
        }
    }
}
