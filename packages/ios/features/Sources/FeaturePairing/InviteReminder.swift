import Foundation

/// The local reminders an account without a partner gets, when notifications are already allowed:
/// the evening of the first, third and seventh day after it was first seen unpaired, and none after.
/// Only the next one is ever pending, planned again each time the app leaves the front, so a day the
/// person opened the app after its evening moves on to the next.
public enum InviteReminder {
  public static let id = "invite-waiting"
  /// The notification's thread, which `PushOpened` reports when it is tapped.
  public static let thread = "invite"
  static let hour = 19
  static let days = [1, 3, 7]

  /// `since` is `CatAskMemory.since`. Nil once the last reminder's evening has passed.
  public static func next(since: Int, now: Date, calendar: Calendar = .current) -> Date? {
    let today = calendar.startOfDay(for: now)
    let elapsed = CatAsk.day(of: now, calendar: calendar) - since
    for offset in days where offset >= elapsed {
      guard let day = calendar.date(byAdding: .day, value: offset - elapsed, to: today),
        let evening = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
        evening > now
      else { continue }
      return evening
    }
    return nil
  }

  /// `cat` is the cat's name, `partner` `PartnerWords.subject`.
  public static func title(cat: String) -> String {
    String(localized: "\(cat) is waiting by the door")
  }

  public static func body(partner: String) -> String {
    String(localized: "Send \(partner) your invite link. It takes one tap.")
  }
}
