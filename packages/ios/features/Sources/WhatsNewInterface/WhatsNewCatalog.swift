/// Every release with a What's new sheet, oldest first. A release adds an entry here and no UI
/// code. Name only what every pair can reach: nothing behind Plus, payments, Labs or a flag that
/// stays off. `WhatsNewCatalogTests` holds each entry to 3–5 items with unique ids.
public enum WhatsNewCatalog {
  public static let releases: [WhatsNewRelease] = [
    WhatsNewRelease(
      version: AppVersion(1, 1, 0),
      items: [
        WhatsNewItem(
          id: "tier-lists", symbol: "list.number", tint: .honey,
          title: "Tier lists for two",
          line: "Pick a theme, rank it on your own, then see where you agree. In the Us tab."),
        WhatsNewItem(
          id: "couple-quiz", symbol: "bubble.left.and.bubble.right.fill", tint: .blush,
          title: "Couple quiz",
          line: "Answer the same questions, then see your answers side by side. In the Us tab."),
        WhatsNewItem(
          id: "calmer-games", symbol: "gamecontroller.fill", tint: .sage,
          title: "Calmer games",
          line: "Who knows who and Draw & guess use your partner's name, and every tap feels soft."),
        WhatsNewItem(
          id: "lock-screen-widgets", symbol: "lock.iphone", tint: .lilac,
          title: "Neater Lock Screen widgets",
          line: "Days together, your streak, the cat and your partner, tidy on your Lock Screen."),
        WhatsNewItem(
          id: "clearer-pairing", symbol: "person.2.fill", tint: .blush,
          title: "Clearer pairing",
          line: "A refused code says why. Ending a pair tells your partner and keeps your notes "
            + "and photos in Settings, under Past pairs."),
      ])
  ]

  /// The newest entry this build has reached, for Settings' What's new page.
  public static func latest(upTo version: AppVersion) -> WhatsNewRelease? {
    releases.last { $0.version <= version }
  }
}
