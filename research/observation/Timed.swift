import Foundation

// E19. Same two JSON frames as E18. Time preparation and the typed decision separately.
@main enum Timed {
    typealias K = FactValidation
    typealias Frame = ProductWire.Request<K.Input>

    static func main() throws {
        while let line = readLine() {
            guard let other = readLine() else { throw ProductFailure.invalid }
            let request = Data(line.utf8), observation = Data(other.utf8)
            let start = DispatchTime.now().uptimeNanoseconds
            let q = try ProductWire.decode(Frame.self, from: request)
            let o = try ProductWire.decode(Frame.self, from: observation)
            let ready = DispatchTime.now().uptimeNanoseconds
            guard q.schema == K.schema, q.schema == o.schema, q.requestId == o.requestId,
                  q.scopeRef == o.scopeRef, q.workId == o.workId, q.revision == o.revision else {
                throw ProductFailure.invalid
            }
            let result = try K.evaluate(q.input)
            let checked: String
            do {
                let rows = try K.confirmedFacts(for: q.input, output: result, observed: o.input)
                checked = rows.isEmpty ? "none" : "confirmed"
            } catch let error as ProductFailure {
                checked = error.rawValue
            }
            let end = DispatchTime.now().uptimeNanoseconds
            print(result.reason, checked, ready - start, end - ready)
        }
    }
}
