import Foundation
import Testing
import Wire

@testable import TiersInterface

/// Reads tier lists' contract, so a route or an event changed there fails here.
@Suite struct TiersContractTests {
  static func contract() throws -> String {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root = root.deletingLastPathComponent() }
    let file = root.appending(path: "packages/contracts/tiers/src/tiers-contract.ts")
    return try String(contentsOf: file, encoding: .utf8)
  }

  @Test func everyRouteIsMirrored() throws {
    let pattern = #/(\w+): \{ method: "(GET|POST|PUT|DELETE)", path: "([^"]+)" \}/#
    var contract: [String: TiersRoute] = [:]
    for match in try Self.contract().matches(of: pattern) {
      let method = try #require(TiersRoute.Method(rawValue: String(match.2)))
      contract[String(match.1)] = TiersRoute(method, String(match.3))
    }
    #expect(
      contract == [
        "getTiers": TiersRoutes.getTiers,
        "startTierGame": TiersRoutes.startTierGame,
        "getTierGame": TiersRoute(.get, TiersRoutes.getTierGamePrefix + "*"),
        "saveTierList": TiersRoutes.saveTierList,
        "dropTierGame": TiersRoutes.dropTierGame,
        "getTierLibrary": TiersRoutes.getTierLibrary,
        "saveOwnTheme": TiersRoutes.saveOwnTheme,
        "deleteOwnTheme": TiersRoutes.deleteOwnTheme,
        "saveTogether": TiersRoutes.saveTogether,
      ])
  }

  @Test func everyEventIsMirroredWithItsRule() throws {
    let pattern = #/(Tiers\w+):\s*\{\s*rule:\s*\{([^}]*)\}/#
    var contract: [String: ClientEventRule] = [:]
    for match in try Self.contract().matches(of: pattern) {
      let body = match.2
      let detail: ClientEventRule.Detail = body.contains(#"detail: "id""#) ? .id : .none
      contract[String(match.1)] = ClientEventRule(
        detail: detail, required: body.contains("required: true"),
        value: body.contains("value: true"))
    }
    #expect(contract.count == 7)
    #expect(
      contract == Dictionary(uniqueKeysWithValues: TiersEvents.all.map { ($0.rawValue, $0.rule) }))
  }

  @Test func noEventTakesACoreName() {
    #expect(TiersEvents.all.allSatisfy { ClientEventName(rawValue: $0.rawValue) == nil })
  }
}
