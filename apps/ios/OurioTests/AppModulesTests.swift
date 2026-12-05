import Foundation
import Testing
import Wire
@testable import Billet

struct AppModulesTests {
    @Test func eachModuleIsRegisteredOnce() {
        let keys = AppModules.all.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test func noModuleEventTakesACoreNameOrAnotherModulesName() {
        let names = AppModules.events.map(\.rawValue)
        #expect(Set(names).count == names.count)
        #expect(names.allSatisfy { ClientEventName(rawValue: $0) == nil })
    }

    @Test func theSavedQueueDecodesEveryModuleEvent() throws {
        let decoder = AppModules.eventDecoder()
        for name in AppModules.events {
            let detail = name.rule.required ? "a" : nil
            let saved = try JSONEncoder().encode([ClientEvent(name, detail: detail)])
            #expect(try decoder.decode([ClientEvent].self, from: saved).map(\.name) == [name])
        }
        let core = try JSONEncoder().encode([ClientEvent(.appOpened)])
        #expect(try decoder.decode([ClientEvent].self, from: core) == [ClientEvent(.appOpened)])
    }
}
