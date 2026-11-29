import Testing

@testable import WidgetBridge

@Suite struct GameModeTests {
  @Test(arguments: GameMode.allCases)
  func offWhenTheServerSaysNothing(mode: GameMode) {
    #expect(!mode.isOn(in: RemoteFlags()))
  }

  @Test(arguments: GameMode.allCases)
  func theServerTurnsItOn(mode: GameMode) {
    #expect(mode.isOn(in: RemoteFlags(assignments: [mode.experiment.key: "on"])))
  }

  @Test func aSwitchedModeBeatsTheServer() {
    let server = RemoteFlags(assignments: ["mischief": "on", "story": "off"])
    let flags = server.overriding([.mischief: false, .story: true])
    #expect(!GameMode.mischief.isOn(in: flags))
    #expect(GameMode.story.isOn(in: flags))
  }

  @Test func aModeLeftOutKeepsTheServersVariant() {
    let server = RemoteFlags(assignments: ["cat-school": "on", "room-lighting": "fairy-lights"])
    let flags = server.overriding([.mischief: true])
    #expect(GameMode.catSchool.isOn(in: flags))
    #expect(flags.variant(of: Experiments.roomLighting) == "fairy-lights")
  }

  @Test func noSwitchesChangeNothing() {
    let server = RemoteFlags(assignments: ["mischief": "on"])
    #expect(server.overriding([:]) == server)
  }
}
