import ProfileInterface

/// The words of an offer's card and its how-to. iOS has no way for an app to add a widget, so the
/// how-to walks the system's own gestures, named as iOS 26 names them.
public struct WidgetOfferCopy: Equatable, Sendable {
  public let title: String
  public let text: String
  public let action: String
  public let sheetTitle: String
  public let steps: [String]
  public let footer: String

  /// The app's name in the system's widget gallery.
  static let appName = "Ourio"
  /// The gallery's names of the widgets each offer points at (`configurationDisplayName`).
  static let drawingWidget = "Drawing"
  static let noteWidget = "Note"
  static let catWidget = "Mochi"

  /// The goal's card is the cat speaking, in the first person: no pronoun to choose.
  public init(_ shown: WidgetOfferShown, partner: PartnerWords) {
    action = "Show me how"
    switch shown {
    case .partnerNews(let kind):
      let thing = Self.thing(kind)
      let widget = Self.widget(kind)
      title = "Put \(partner.possessive) \(thing) on your Lock Screen"
      text = "See the next one the moment it’s sent, without opening the app."
      sheetTitle = "On your Lock Screen"
      steps = [
        "Touch and hold your Lock Screen until Customize appears.",
        "Tap Customize, then Lock Screen.",
        "Tap the space under the clock.",
        "Find \(Self.appName) and tap \(widget).",
        "Tap Done.",
      ]
      footer = "iPhone lets only you add widgets, so it takes these few taps once."
    case .goal:
      title = "Room for me on your Home Screen?"
      text = "You asked for widgets. I’d keep you company there, with how you two are doing."
      sheetTitle = "On your Home Screen"
      steps = [
        "Touch and hold an empty spot on your Home Screen.",
        "Tap Edit, then Add Widget.",
        "Search for \(Self.appName) and choose \(Self.catWidget).",
        "Pick a size, tap Add Widget, then Done.",
      ]
      footer = "Settings, Widget gallery shows every one \(Self.appName) makes."
    }
  }

  private static func thing(_ kind: PartnerArrival.Kind) -> String {
    switch kind {
    case .drawing: "drawings"
    case .note: "notes"
    }
  }

  private static func widget(_ kind: PartnerArrival.Kind) -> String {
    switch kind {
    case .drawing: drawingWidget
    case .note: noteWidget
    }
  }
}
