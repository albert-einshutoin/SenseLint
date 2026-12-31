import Foundation

// Two v1 frames per case. Unexpected errors must fail the comparison.
@main enum ObservationProbe {
    static func main() throws {
        while let line = readLine() {
            guard let observed = readLine() else { throw ProductFailure.invalid }
            let request = Data(line.utf8)
            do {
                let facts = try Product.confirmedFacts(request: request, response: Product.respond(request),
                                                       observation: Data(observed.utf8))
                print(facts.isEmpty ? "none" : "confirmed")
            } catch let error as ProductFailure {
                print(error.rawValue)
            }
        }
    }
}
