import DecorInterface
import Foundation
import MomentsInterface
import Payments
import Wire

/// What the Plus sheet says about money: what is charged, how much, how often and from when. The
/// amount billed is in the button or the line right under it, never smaller than the trial.
enum PlusTerms {
  static func planName(_ plan: PlusCatalog.Plan) -> String {
    switch plan {
    case .monthly: "Monthly"
    case .yearly: "Yearly"
    }
  }

  static func planName(_ plan: PlusPlan) -> String {
    switch plan {
    case .monthly: "Monthly"
    case .yearly: "Yearly"
    }
  }

  static func price(_ offer: PlusOffer) -> String {
    switch offer.plan {
    case .monthly: "\(offer.displayPrice) a month"
    case .yearly: "\(offer.displayPrice) a year"
    }
  }

  static func trialChip(_ days: Int) -> String {
    days == 7 ? "First week free" : "First \(days) days free"
  }

  static func planLine(_ offer: PlusOffer) -> String {
    switch offer.plan {
    case .monthly: "A parcel each month you pay."
    case .yearly where offer.trialDays > 0:
      "Twelve parcels a year, the first with the first payment."
    case .yearly: "Twelve parcels, one a month."
    }
  }

  static func button(_ offer: PlusOffer) -> String {
    offer.trialDays > 0 ? "Start the free week" : "Subscribe for \(price(offer))"
  }

  /// The full terms under the button. With a trial: the day the first charge comes and its
  /// amount, and that nothing is charged on a cancel before it.
  static func terms(_ offer: PlusOffer, today: Date, calendar: Calendar = .current) -> String {
    let renews =
      switch offer.plan {
      case .monthly: "Renews each month until you cancel."
      case .yearly: "Renews each year until you cancel."
      }
    let cancel = "Cancel any time in Settings > your name > Subscriptions; what you chose stays."
    guard offer.trialDays > 0,
      let charge = calendar.date(byAdding: .day, value: offer.trialDays, to: today)
    else { return "\(renews) \(cancel)" }
    let day = charge.formatted(.dateTime.day().month(.wide))
    return "Free for \(offer.trialDays) days, then \(price(offer)) from \(day). "
      + "Your first parcel comes with that payment; cancel before \(day) and nothing is charged. "
      + "\(renews) \(cancel)"
  }

  static func day(_ iso: String) -> String? {
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = parser.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else {
      return nil
    }
    return date.formatted(.dateTime.day().month(.abbreviated))
  }
}

/// The perks as the sheet says them, from the limits the room and the wall keep.
enum PlusPerkCopy {
  static var roomLine: String {
    "New pieces settle into the room by themselves up to \(DecorLayout.plusMaxPlaced), not "
      + "\(DecorLayout.maxPlaced), and the wall holds \(MomentWall.plusSlots) photos, not "
      + "\(MomentWall.freeSlots)."
  }
}

extension PlusState {
  var isTrial: Bool {
    if case .trial = self { true } else { false }
  }
}
