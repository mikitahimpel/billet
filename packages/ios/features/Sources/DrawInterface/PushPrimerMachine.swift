import BilletKit
import Foundation

/// The card on Home that offers notifications right after the partner did something for this
/// phone's person, while the system has not asked yet. It only ever answers a partner's act and is
/// never a screen of its own; the system dialog comes after "Turn on" only.
public enum PushPrimerMachine: Machine {
  /// Between two offers. The partner acts most days, so every few days keeps the card a reminder
  /// at a moment it makes sense, not a nag.
  public static let cooldown: TimeInterval = 3 * 24 * 3600

  /// What the system says about alerts on this phone.
  public enum Permission: Equatable, Sendable {
    case notDetermined
    /// "Don't allow", or switched off in Settings: never offered again.
    case denied
    case allowed
  }

  /// What the partner did, as the card words it.
  public enum Reason: Equatable, Sendable {
    /// A deed worded by the app, such as "Ilya fed Mochi".
    case cared(deed: String)
    /// A note, a drawing, a photo or anything else that reached the Inbox.
    case sent
  }

  public struct Offer: Equatable, Sendable {
    /// Mid-sentence: "Ilya", "your partner".
    public let partner: String
    /// At the start of a sentence: "Ilya", "Your partner".
    public let partnerAtStart: String
    public let reason: Reason

    public init(partner: String, partnerAtStart: String? = nil, reason: Reason) {
      self.partner = partner
      self.partnerAtStart = partnerAtStart ?? partner
      self.reason = reason
    }
  }

  /// What is known when the partner acts: the permission, the last offer and the time.
  public struct Moment: Equatable, Sendable {
    public let permission: Permission
    public let lastOffered: Date?
    public let now: Date
    /// Home shows one offer per open; false when another card took it.
    public let slotFree: Bool

    public init(permission: Permission, lastOffered: Date?, now: Date, slotFree: Bool = true) {
      self.permission = permission
      self.lastOffered = lastOffered
      self.now = now
      self.slotFree = slotFree
    }
  }

  public enum State: Equatable, Sendable {
    /// No card; the next partner's act may bring one.
    case watching
    case offering(Offer)
    /// The system dialog is up.
    case asking
    /// Nothing more this launch: the permission is decided or the card was turned down.
    case done

    public static let initial = State.watching
  }

  public enum Event: Equatable, Sendable {
    case partnerActed(Offer, Moment)
    case turnOnTapped
    case notNowTapped
    /// The system dialog was answered.
    case answered(Permission)
    /// The app left the front with the card still up.
    case backgrounded
  }

  public enum Output: Equatable, Sendable {
    /// The card counts as offered from the moment it shows, whatever is tapped.
    case rememberOffer(Date)
    case askSystem
  }

  /// Only while the system has not asked, and not within `cooldown` of the last offer.
  public static func mayOffer(_ moment: Moment) -> Bool {
    guard moment.permission == .notDetermined else { return false }
    guard let last = moment.lastOffered else { return true }
    return moment.now.timeIntervalSince(last) >= cooldown
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .watching:
      switch event {
      case .partnerActed(let offer, let moment): return acted(offer, moment)
      // Rejected: no card is up to tap, and nothing was asked.
      case .turnOnTapped, .notNowTapped, .answered, .backgrounded: return unchanged
      }

    case .offering:
      switch event {
      case .turnOnTapped: return (.asking, [.askSystem])
      case .notNowTapped, .backgrounded: return (.done, [])
      // Rejected: one card at a time; nothing was asked yet.
      case .partnerActed, .answered: return unchanged
      }

    case .asking:
      switch event {
      case .answered: return (.done, [])
      // Rejected: the dialog is up; the app only goes inactive under it.
      case .partnerActed, .turnOnTapped, .notNowTapped, .backgrounded: return unchanged
      }

    case .done:
      switch event {
      // Rejected: nothing brings the card back this launch.
      case .partnerActed, .turnOnTapped, .notNowTapped, .answered, .backgrounded: return unchanged
      }
    }
  }

  private static func acted(_ offer: Offer, _ moment: Moment) -> (State, [Output]) {
    if mayOffer(moment) {
      // Another card has this open: skipped, not counted, so a later act may still bring it.
      guard moment.slotFree else { return (.watching, []) }
      return (.offering(offer), [.rememberOffer(moment.now)])
    }
    switch moment.permission {
    // Within the cooldown: a later act this launch may still bring it.
    case .notDetermined: return (.watching, [])
    case .denied, .allowed: return (.done, [])
    }
  }
}

extension PushPrimerMachine.State {
  /// The card on screen.
  public var offer: PushPrimerMachine.Offer? {
    switch self {
    case .offering(let offer): offer
    case .watching, .asking, .done: nil
    }
  }
}

public typealias PushPrimerStore = Store<PushPrimerMachine>

/// Where the last offer is kept. The app backs it with the app group's preferences; tests with a
/// variable.
public struct PushPrimerMemory: Sendable {
  public var lastOffered: @Sendable () -> Date?
  public var saveOffer: @Sendable (Date) -> Void

  public init(
    lastOffered: @escaping @Sendable () -> Date?, saveOffer: @escaping @Sendable (Date) -> Void
  ) {
    self.lastOffered = lastOffered
    self.saveOffer = saveOffer
  }
}

extension Store where M == PushPrimerMachine {
  /// `ask` shows the system dialog and answers what it left.
  public static func pushPrimer(
    memory: PushPrimerMemory, ask: @escaping @Sendable () async -> PushPrimerMachine.Permission
  ) -> PushPrimerStore {
    PushPrimerStore(initial: .initial) { output in
      switch output {
      case .rememberOffer(let date):
        memory.saveOffer(date)
        return nil
      case .askSystem:
        return .answered(await ask())
      }
    }
  }

  /// The partner acted. `mayOffer` is Home's gate for its one offer per open; it is asked only
  /// when the rules would show the card, since saying yes claims the slot.
  public func partnerActed(
    _ offer: PushPrimerMachine.Offer, _ moment: PushPrimerMachine.Moment,
    mayOffer: () -> Bool = { true }
  ) {
    let ruled = PushPrimerMachine.mayOffer(moment) && state == .watching
    let slotFree = ruled ? mayOffer() : true
    let gated = PushPrimerMachine.Moment(
      permission: moment.permission, lastOffered: moment.lastOffered, now: moment.now,
      slotFree: slotFree)
    send(.partnerActed(offer, gated))
  }
}
