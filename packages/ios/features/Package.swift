// swift-tools-version: 6.2
import Foundation
import PackageDescription

#if os(Linux)
  // Linux has none of Apple's UI, graphics or Keychain frameworks. A file that imports one is left
  // out there, and so are the targets in `appleOnly`, so the rest builds and tests on a Linux box
  // (AGENTS.md, "Run on the pc").
  func leaveOutAppleOnly(_ package: Package, targets appleOnly: Set<String>) {
    let frameworks: Set<String> = [
      "SwiftUI", "UIKit", "CoreGraphics", "QuartzCore", "ImageIO", "CoreText",
      "UniformTypeIdentifiers", "Security", "OSLog", "simd", "ActivityKit", "WidgetKit",
      "AppIntents", "AuthenticationServices", "StoreKit", "RealityKit", "Combine",
    ]
    func isAppleOnly(_ text: String) -> Bool {
      text.contains("URLProtocol")
        || text.split(separator: "\n").contains { line in
          let words = line.replacingOccurrences(of: "@testable ", with: "")
            .replacingOccurrences(of: "@preconcurrency ", with: "").split(separator: " ")
          return (line.first == "i" || line.first == "@")
            && words.count > 1 && words[0] == "import" && frameworks.contains(String(words[1]))
        }
    }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    package.targets.removeAll { appleOnly.contains($0.name) }
    package.products.removeAll { appleOnly.contains($0.name) }
    for target in package.targets {
      let directory = target.path ?? "\(target.type == .test ? "Tests" : "Sources")/\(target.name)"
      let base = root.appending(path: directory, directoryHint: .isDirectory)
      let files = FileManager.default.enumerator(atPath: base.path)?.compactMap { $0 as? String }
      target.exclude += (files ?? []).filter { path in
        path.hasSuffix(".swift")
          && (try? String(contentsOf: base.appending(path: path), encoding: .utf8))
            .map(isAppleOnly) == true
      }
    }
  }
#endif

// The top layer: nothing depends on this package except the apps.

// Where each module from a lower layer lives. Names not listed here are targets of this package.
let packageOf = [
  "Wire": "contracts",
  "BilletKit": "core", "DesignSystem": "core", "Ink": "core", "Transport": "core",
  "Persistence": "core", "Delivery": "core",
  "Pet": "pet", "PetScene": "pet",
  "Design": "design",
  "Payments": "payments",
]

func dependencies(_ names: [String]) -> [Target.Dependency] {
  names.map { name in
    packageOf[name].map { .product(name: name, package: $0) } ?? .target(name: name)
  }
}

let features = ["FeaturePairing", "FeatureCanvas", "FeatureMoments"]

let featureDependencies = ["BilletKit", "Wire", "Ink", "DesignSystem", "Transport", "Persistence"]

let widgetBridge: Target = .target(
  name: "WidgetBridge",
  dependencies: dependencies(["DesignSystem", "Delivery", "Persistence", "Pet"])
)

let tests: [(name: String, dependencies: [String])] = [
  ("FeatureCanvasTests", ["FeatureCanvas", "Wire"]),
  ("FeaturePairingTests", ["FeaturePairing", "Transport", "Wire"]),
  ("FeatureMomentsTests", ["FeatureMoments", "MomentsInterface", "Transport", "Wire"]),
  ("WidgetInterfaceTests", ["WidgetInterface", "MoodInterface", "ProfileInterface"]),
  ("WidgetBridgeTests", ["Delivery", "Persistence", "Pet", "WidgetBridge"]),
  ("FeatureGamesTests", ["FeatureGames", "GamesInterface", "Pet", "Transport", "Wire"]),
  ("RoomInterfaceTests", ["RoomInterface", "KitchenInterface", "Pet", "Wire"]),
  ("FeatureInboxTests", ["Design", "FeatureInbox", "ProfileInterface", "Transport", "Wire"]),
  ("FeatureMoodTests", ["FeatureMood", "MoodInterface", "Transport", "Wire"]),
  ("FeatureMischiefTests", ["FeatureMischief", "MischiefInterface", "Wire"]),
  ("ProfileInterfaceTests", ["ProfileInterface", "Pet"]),
  ("DecorInterfaceTests", ["DecorInterface"]),
  ("UsInterfaceTests", ["UsInterface", "Persistence", "Wire"]),
  ("SchoolInterfaceTests", ["SchoolInterface"]),
  ("FeatureSchoolTests", ["FeatureSchool", "SchoolInterface", "BilletKit", "Transport", "Wire"]),
  ("FeatureRaidTests", ["FeatureRaid", "RaidInterface", "DecorInterface", "BilletKit"]),
  ("FoldInterfaceTests", ["FoldInterface", "Wire"]),
  ("FeatureFoldTests", ["FeatureFold", "FoldInterface", "BilletKit", "Wire"]),
  ("PackInterfaceTests", ["PackInterface"]),
  ("FeaturePackTests", ["FeaturePack", "PackInterface", "BilletKit"]),
  ("PuzzlesInterfaceTests", ["PuzzlesInterface"]),
  ("KitchenInterfaceTests", ["KitchenInterface"]),
  ("FeatureKitchenTests", ["FeatureKitchen", "KitchenInterface", "PuzzlesInterface", "BilletKit"]),
  (
    "FeaturePuzzlesTests",
    ["FeaturePuzzles", "PuzzlesInterface", "BilletKit", "Transport", "Wire"]
  ),
  ("StoryInterfaceTests", ["StoryInterface"]),
  ("FeatureStoryTests", ["FeatureStory", "StoryInterface", "BilletKit", "Transport", "Wire"]),
  ("FeatureDecorTests", ["FeatureDecor", "DecorInterface", "Persistence", "Transport", "Wire"]),
  ("QuizInterfaceTests", ["QuizInterface", "BilletKit", "Wire"]),
  ("RecapInterfaceTests", ["RecapInterface", "BilletKit", "Wire"]),
  ("TiersInterfaceTests", ["TiersInterface", "BilletKit", "Wire"]),
  ("DrawInterfaceTests", ["DrawInterface", "BilletKit", "Wire"]),
  ("WhatsNewInterfaceTests", ["WhatsNewInterface", "BilletKit"]),
  (
    "WidgetOffersInterfaceTests",
    ["WidgetOffersInterface", "BilletKit", "ProfileInterface", "Wire"]
  ),
]

let usTests: Target = .testTarget(
  name: "FeatureUsTests",
  dependencies: dependencies([
    "FeatureUs", "UsInterface", "ProfileInterface", "Transport", "Persistence", "Wire",
  ]),
  swiftSettings: [.defaultIsolation(MainActor.self)])

let shopTests: Target = .testTarget(
  name: "FeatureShopTests",
  dependencies: dependencies([
    "FeatureShop", "ShopInterface", "ProfileInterface", "Payments", "Persistence", "Transport",
    "Wire",
  ]),
  swiftSettings: [.defaultIsolation(MainActor.self)])

let onboardingTests: Target = .testTarget(
  name: "FeatureOnboardingTests",
  dependencies: dependencies([
    "FeatureOnboarding", "ProfileInterface", "RoomInterface", "Pet", "Persistence", "Transport",
    "WidgetInterface", "Wire",
  ]))

// Moved from the app, which builds with Xcode's approachable concurrency: a
// nonisolated async method runs on its caller's actor, so the app's stores can call it from the UI.
let fromTheApp: [SwiftSetting] = [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]

// What the app's server session builds on: the clients and syncs of the pair's room, over Foundation only.
// Moved from the app, so it keeps the app's default of main-actor isolation.
let serverSync: Target = .target(
  name: "ServerSync",
  dependencies: dependencies([
    "BilletKit", "DrawInterface", "MomentsInterface", "Payments", "Persistence", "ShopInterface",
    "Transport", "UsInterface", "Wire",
  ]),
  swiftSettings: fromTheApp + [.defaultIsolation(MainActor.self)])

let serverSyncTests: Target = .testTarget(
  name: "ServerSyncTests",
  dependencies: dependencies(["BilletKit", "ServerSync", "Payments", "Transport", "Wire"]),
  swiftSettings: [.defaultIsolation(MainActor.self)])

let games: Target = .target(
  name: "FeatureGames",
  dependencies: dependencies(["GamesInterface", "BilletKit", "Pet", "Transport", "Wire"]))

let inbox: Target = .target(
  name: "FeatureInbox",
  dependencies: dependencies([
    "BilletKit", "Design", "MischiefInterface", "ProfileInterface", "Transport", "Wire",
  ]))
let decorInterface: Target = .target(name: "DecorInterface", dependencies: dependencies(["Pet"]))
let decor: Target = .target(
  name: "FeatureDecor",
  dependencies: dependencies(["DecorInterface", "BilletKit", "Persistence", "Transport", "Wire"]))
let mischiefInterface: Target = .target(name: "MischiefInterface")
let mischief: Target = .target(
  name: "FeatureMischief",
  dependencies: dependencies(["MischiefInterface", "BilletKit", "Wire"]))
let moodInterface: Target = .target(name: "MoodInterface", dependencies: dependencies(["Wire"]))
let profileInterface: Target = .target(
  name: "ProfileInterface", dependencies: dependencies(["Persistence", "Pet"]))
let shopInterface: Target = .target(
  name: "ShopInterface", dependencies: dependencies(["Persistence", "Wire"]),
  swiftSettings: fromTheApp)

let usInterface: Target = .target(
  name: "UsInterface", dependencies: dependencies(["Persistence", "ProfileInterface", "Wire"]),
  swiftSettings: fromTheApp)
// Moved from the app, so it keeps the app's default of main-actor isolation.
let us: Target = .target(
  name: "FeatureUs",
  dependencies: dependencies([
    "UsInterface", "MomentsInterface", "ProfileInterface", "WidgetInterface", "WidgetUI",
    "BilletKit", "Design", "DesignSystem", "Ink", "Persistence",
    "Pet", "Transport", "WidgetBridge", "Wire",
  ]),
  swiftSettings: fromTheApp + [.defaultIsolation(MainActor.self)])
let momentsInterface: Target = .target(
  name: "MomentsInterface", dependencies: dependencies(["Persistence", "Wire"]),
  swiftSettings: fromTheApp)
// What the widgets show and the App Group files they share with the app and the other extensions.
let widgetInterface: Target = .target(
  name: "WidgetInterface",
  dependencies: dependencies([
    "MoodInterface", "Persistence", "ProfileInterface", "UsInterface", "Wire",
  ]),
  swiftSettings: fromTheApp)
// The views the widgets and the app both draw.
let widgetUI: Target = .target(
  name: "WidgetUI",
  dependencies: dependencies([
    "Design", "DrawInterface", "Ink", "MomentsInterface", "ProfileInterface", "UsInterface",
    "WidgetInterface", "Wire",
  ]),
  swiftSettings: fromTheApp)
let drawInterface: Target = .target(
  name: "DrawInterface", dependencies: dependencies(["BilletKit", "Persistence", "Wire"]))
let mood: Target = .target(
  name: "FeatureMood", dependencies: dependencies(["MoodInterface", "Transport", "Wire"]))
// Moved from the app, so it keeps the app's default of main-actor isolation.
let shop: Target = .target(
  name: "FeatureShop",
  dependencies: dependencies([
    "ShopInterface", "BilletKit", "DecorInterface", "Design", "KitchenInterface",
    "MomentsInterface",
    "Payments",
    "Persistence", "Pet", "PetScene", "ProfileInterface", "Transport", "UsInterface",
    "WidgetBridge",
    "WidgetUI",
    "Wire",
  ]),
  swiftSettings: fromTheApp + [.defaultIsolation(MainActor.self)]
)

// Moved from the app, so it keeps the app's default of main-actor isolation.
let onboarding: Target = .target(
  name: "FeatureOnboarding",
  dependencies: dependencies(
    featureDependencies + [
      "Design", "MomentsInterface", "Pet", "ProfileInterface", "RoomInterface", "UsInterface",
      "WidgetInterface", "WidgetUI",
    ]),
  swiftSettings: [.defaultIsolation(MainActor.self)]
)

// The room itself is in the app, where RealityKit is.
let gamesInterface: Target = .target(
  name: "GamesInterface", dependencies: dependencies(["Pet", "Wire"]))
let roomInterface: Target = .target(
  name: "RoomInterface",
  dependencies: dependencies([
    "GamesInterface", "DecorInterface", "MischiefInterface", "SchoolInterface", "KitchenInterface",
    "Pet", "BilletKit", "Wire",
  ]))

let raidInterface: Target = .target(name: "RaidInterface")
let raid: Target = .target(
  name: "FeatureRaid",
  dependencies: dependencies(["RaidInterface", "DecorInterface", "BilletKit"]))
let foldInterface: Target = .target(
  name: "FoldInterface", dependencies: dependencies(["BilletKit", "Wire"]))
let fold: Target = .target(
  name: "FeatureFold", dependencies: dependencies(["FoldInterface", "BilletKit", "Wire"]))
let packInterface: Target = .target(
  name: "PackInterface", dependencies: dependencies(["BilletKit"]))
let pack: Target = .target(
  name: "FeaturePack", dependencies: dependencies(["PackInterface", "BilletKit"]))
// Sudoku for two and A way up: one move log per round in the pair's room (docs/pair-puzzles.md).
let puzzlesInterface: Target = .target(name: "PuzzlesInterface")
let puzzles: Target = .target(
  name: "FeaturePuzzles",
  dependencies: dependencies(["PuzzlesInterface", "BilletKit", "Transport", "Wire"]))
// Cooking in the kitchen (docs/kitchen-cooking.md): foods, recipes and dishes in the interface; the
// minigames' rules, the cooking and table machines in the feature, all Foundation only.
let kitchenInterface: Target = .target(name: "KitchenInterface")
let kitchen: Target = .target(
  name: "FeatureKitchen",
  dependencies: dependencies(["KitchenInterface", "PuzzlesInterface", "BilletKit"]))
let schoolInterface: Target = .target(name: "SchoolInterface")
let school: Target = .target(
  name: "FeatureSchool",
  dependencies: dependencies(["SchoolInterface", "BilletKit", "Transport", "Wire"]))

// Episodes are data: JSON files in Resources, checked by `EpisodeCatalogTests`.
let storyInterface: Target = .target(
  name: "StoryInterface", resources: [.process("Resources")])
let story: Target = .target(
  name: "FeatureStory",
  dependencies: dependencies(["StoryInterface", "BilletKit", "Transport", "Wire"]))

// The couple quiz in the Us tab (docs/plus-pair.md): the machine and its words in the interface,
// so they test on Linux; the model and the views in the feature.
let quizInterface: Target = .target(
  name: "QuizInterface", dependencies: dependencies(["BilletKit", "Wire"]))
let quiz: Target = .target(
  name: "FeatureQuiz",
  dependencies: dependencies(["QuizInterface", "BilletKit", "Design", "Transport", "Wire"]))

// The weekly recap in the Us tab (docs/weekly-recap.md): the machine and its words in the
// interface, so they test on Linux; the model and the views in the feature.
let recapInterface: Target = .target(
  name: "RecapInterface", dependencies: dependencies(["BilletKit", "Wire"]))
let recap: Target = .target(
  name: "FeatureRecap",
  dependencies: dependencies(["RecapInterface", "BilletKit", "Design", "Transport", "Wire"]))

// Tier lists for two, the first feature module (docs/modules.md, docs/tier-lists.md): the wire
// types, the routes, the board and the machine in the interface, so they test on Linux; the
// client, the model and the views in the feature.
let tiersInterface: Target = .target(
  name: "TiersInterface", dependencies: dependencies(["BilletKit", "Wire"]))
let tiers: Target = .target(
  name: "FeatureTiers",
  dependencies: dependencies(["TiersInterface", "BilletKit", "Design", "Transport", "Wire"]))

// The sheet after an update (What's new): versions, the releases as data and the machine in the
// interface, so they test on Linux; the views in the feature.
let whatsNewInterface: Target = .target(
  name: "WhatsNewInterface", dependencies: dependencies(["BilletKit"]))
let whatsNew: Target = .target(
  name: "FeatureWhatsNew", dependencies: dependencies(["WhatsNewInterface", "Design"]))

// The offers to put a widget on screen (docs/widgets.md): the rules and the machine in the
// interface, so they test on Linux; the card and the how-to in the feature.
let widgetOffersInterface: Target = .target(
  name: "WidgetOffersInterface",
  dependencies: dependencies(["BilletKit", "ProfileInterface", "Wire"]))
let widgetOffers: Target = .target(
  name: "FeatureWidgetOffers",
  dependencies: dependencies(["WidgetOffersInterface", "Design", "DrawInterface", "WidgetUI"]))

let products =
  features + [
    "StoryInterface", "FeatureStory", "SchoolInterface", "FeatureSchool",
    "FeatureOnboarding",
    "WidgetBridge", "FeatureGames", "GamesInterface", "RoomInterface", "ShopInterface",
    "FeatureShop", "FeatureInbox", "MoodInterface", "FeatureMood", "DrawInterface",
    "ProfileInterface", "UsInterface", "MomentsInterface", "WidgetInterface", "WidgetUI",
    "DecorInterface", "FeatureDecor", "FeatureUs", "ServerSync", "MischiefInterface",
    "FeatureMischief", "RaidInterface", "FeatureRaid", "FoldInterface", "FeatureFold",
    "PackInterface", "FeaturePack", "PuzzlesInterface", "FeaturePuzzles", "QuizInterface",
    "FeatureQuiz", "TiersInterface", "FeatureTiers", "WhatsNewInterface", "FeatureWhatsNew",
    "WidgetOffersInterface", "FeatureWidgetOffers", "KitchenInterface", "FeatureKitchen",
    "RecapInterface", "FeatureRecap",
  ]

let package = Package(
  name: "BilletFeatures",
  platforms: [.iOS(.v18), .macOS(.v15)],
  products: products.map { .library(name: $0, targets: [$0]) },
  dependencies: [
    .package(path: "../contracts"),
    .package(path: "../core"),
    .package(path: "../design"),
    .package(path: "../pet"),
    .package(path: "../payments"),
  ],
  targets: features.map { .target(name: $0, dependencies: dependencies(featureDependencies)) }
    + [
      widgetBridge, games, gamesInterface, roomInterface, shopInterface, shop, inbox, moodInterface,
      mood, drawInterface, profileInterface, usInterface, momentsInterface, widgetInterface,
      widgetUI,
      decorInterface, decor, us, onboarding, serverSync, storyInterface, story, schoolInterface,
      school, mischiefInterface,
      mischief, raidInterface, raid, foldInterface, fold, packInterface, pack,
      puzzlesInterface, puzzles, quizInterface, quiz, tiersInterface, tiers, whatsNewInterface,
      whatsNew, widgetOffersInterface, widgetOffers, kitchenInterface, kitchen, recapInterface,
      recap,
    ]
    + tests.map { .testTarget(name: $0.name, dependencies: dependencies($0.dependencies)) }
    + [usTests, shopTests, onboardingTests, serverSyncTests],
  swiftLanguageModes: [.v6]
)

#if os(Linux)
  leaveOutAppleOnly(
    package,
    targets: [
      "FeatureCanvas", "FeatureCanvasTests", "FeatureInbox", "FeatureInboxTests",
      "FeatureOnboardingTests", "FeatureOnboarding",
      "WidgetBridge", "WidgetBridgeTests", "WidgetUI", "FeatureUs", "FeatureUsTests", "FeatureShop",
      "FeatureShopTests", "FeatureQuiz", "FeatureTiers", "FeatureWhatsNew", "FeatureWidgetOffers",
      "FeatureRecap",
    ])
#endif
