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
}
