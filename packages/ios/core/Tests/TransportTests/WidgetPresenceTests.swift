import Testing
import Wire

@testable import Transport

@Suite struct WidgetPresenceTests {
  @Test func theFirstLookCountsEveryFamilyAsAdded() {
    let events = WidgetPresence.events(seen: nil, now: ["system-small", "accessory-inline"])
    #expect(
      events == [
        ClientEvent(.widgetAdded, detail: "accessory-inline"),
        ClientEvent(.widgetAdded, detail: "system-small"),
      ])
  }

  @Test func onlyChangesAreCounted() {
    let events = WidgetPresence.events(
      seen: ["system-small", "system-medium"], now: ["system-small", "system-large"])
    #expect(
      events == [
        ClientEvent(.widgetAdded, detail: "system-large"),
        ClientEvent(.widgetRemoved, detail: "system-medium"),
      ])
  }

  @Test func nothingChangedCountsNothing() {
    #expect(WidgetPresence.events(seen: ["system-small"], now: ["system-small"]).isEmpty)
    #expect(WidgetPresence.events(seen: [], now: []).isEmpty)
  }

  @Test func kindsAreCountedApartFromFamilies() {
    let events = WidgetPresence.kindEvents(seen: [.cat, .lockUs], now: [.cat, .drawing])
    #expect(
      events == [
        ClientEvent(.widgetKindAdded, detail: "drawing"),
        ClientEvent(.widgetKindRemoved, detail: "lock-us"),
      ])
    #expect(WidgetPresence.kindEvents(seen: nil, now: [.note]).count == 1)
  }

  @Test(arguments: [
    ("com.ourio.app.cat", WidgetKindDetail.cat),
    ("com.ourio.app.lock.partner", .lockPartner),
    ("com.ourio.app.drawing", .drawing),
    ("com.ourio.app.lock.weather", .other),
    ("com.example.cat", .other),
  ])
  func aKindIsNamedFromItsWidgetKitKind(kind: String, detail: WidgetKindDetail) {
    #expect(WidgetKindDetail(kind: kind) == detail)
  }

  @Test func everyKindIsAValidDetail() {
    for detail in WidgetKindDetail.allCases {
      #expect(ClientEvent(.widgetKindAdded, detail: detail.rawValue).problem == nil)
    }
  }
}
