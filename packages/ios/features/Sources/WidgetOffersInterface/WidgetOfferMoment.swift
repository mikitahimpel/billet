import Foundation
import Wire

/// What Home knows once it has settled after coming to the front, and which offer, if any, it may
/// show then.
public struct WidgetOfferMoment: Equatable, Sendable {
  /// Paired: an unpaired Home has its own card, and there is no partner news to show.
  public var paired: Bool
  /// The kinds on the Home and Lock Screen now; nil when WidgetKit could not say, and then no
  /// offer is made.
  public var widgets: Set<WidgetKindDetail>?
  /// The partner's newest drawing or note on this phone.
  public var news: PartnerArrival?
  /// The onboarding's goals included `widgets`.
  public var asked: Bool
  /// When this account's onboarding began.
  public var accountStart: Date?
  /// Another offer (the notification primer, a Plus card) has this open.
  public var otherOffer: Bool
  public var now: Date
  public var calendar: Calendar

  public init(
    paired: Bool, widgets: Set<WidgetKindDetail>?, news: PartnerArrival?, asked: Bool,
    accountStart: Date?, otherOffer: Bool, now: Date, calendar: Calendar = .current
  ) {
    self.paired = paired
    self.widgets = widgets
    self.news = news
    self.asked = asked
    self.accountStart = accountStart
    self.otherOffer = otherOffer
    self.now = now
    self.calendar = calendar
  }

  /// News older than this is no longer the moment it arrived: someone who opens the app the next
  /// evening still sees the offer, someone back after a week does not.
  public static let newsFreshness: TimeInterval = 48 * 3600
  /// The goal offer waits until this many calendar days after the account began: the first day
  /// is onboarding's own, where the widget page already asked.
  public static let goalDelayDays = 1

  /// The offer to show now, given those already `done`. The partner's news comes first: it is the
  /// moment the widget has something of theirs to show. The goal's offer is for someone who has
  /// had none, so either offer stands for it.
  public func pick(done: Set<WidgetOffer>) -> WidgetOfferShown? {
    guard paired, !otherOffer, let widgets else { return nil }
    if !done.contains(.partnerNews), let news, isFresh(news),
      !widgets.contains(where: \.showsPartnerNews)
    {
      return .partnerNews(news.kind)
    }
    if done.isEmpty, asked, widgets.isEmpty, isGoalDay() {
      return .goal
    }
    return nil
  }

  /// A send time a little ahead of this phone's clock is fresh too: the server stamped it.
  private func isFresh(_ news: PartnerArrival) -> Bool {
    now.timeIntervalSince(news.at) <= Self.newsFreshness
  }

  private func isGoalDay() -> Bool {
    guard let accountStart else { return false }
    let start = calendar.startOfDay(for: accountStart)
    let today = calendar.startOfDay(for: now)
    let days = calendar.dateComponents([.day], from: start, to: today).day ?? 0
    return days >= Self.goalDelayDays
  }
}
