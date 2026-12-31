import Foundation
import XCTest
@testable import SenseLint

final class ContractTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func testPublicAPIAndExchange() throws {
        let data = try Data(contentsOf: root.appendingPathComponent("contracts/v1/cases.json"))
        let cases = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertFalse(cases.isEmpty)
        for (index, sample) in cases.enumerated() {
            let name = try XCTUnwrap(sample["name"] as? String)
            let ids: [String: Any] = [
                "schema": "ontology/validate/v1", "requestId": name, "scopeRef": "scope", "workId": "work"
            ]
            var request = ids
            request["revision"] = "v1"
            request["input"] = try XCTUnwrap(sample["input"])
            if index == 0 {
                let example = try Data(contentsOf: root.appendingPathComponent("examples/request.jsonl"))
                XCTAssertEqual(try JSONSerialization.jsonObject(with: example) as? NSDictionary,
                               request as NSDictionary)
            }
            let data = try JSONSerialization.data(withJSONObject: request)
            let input = try ProductWire.decode(ProductWire.Request<FactValidation.Input>.self, from: data).input
            let context = ProductContext(requestId: name, scopeRef: "scope", workId: "work", revision: "v1")
            let port = ProductPort<FactValidation> { Product.respond($0) }
            var expected = ids
            expected["expectedRevision"] = "v1"
            if let code = sample["error"] as? String {
                expected["error"] = ["code": code, "reason": code]
                XCTAssertThrowsError(try port.call(input, context: context), name) {
                    XCTAssertEqual(($0 as? ProductFailure)?.rawValue, code, name)
                }
            } else {
                expected["output"] = try XCTUnwrap(sample["output"])
                let output = try port.call(input, context: context)
                let result = try JSONSerialization.jsonObject(with: ProductWire.encode(output))
                XCTAssertEqual(result as? NSDictionary, sample["output"] as? NSDictionary, name)
            }
            let reply = Product.respond(data)
            XCTAssertEqual(try JSONSerialization.jsonObject(with: reply) as? NSDictionary,
                           expected as NSDictionary, name)
        }
    }
}
