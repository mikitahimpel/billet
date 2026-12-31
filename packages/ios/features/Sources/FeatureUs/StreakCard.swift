import Design
import MomentsInterface
import ProfileInterface
import SwiftUI
import Transport
import UsInterface
import WidgetInterface
import WidgetUI

/// The top of Us: the couple's days together and the love streak as two figures of one style, with one line on what
/// today needs. Unpaired, the days give way to the wait for the partner and a way to invite them.
struct StreakCard: View {
  let store: StreakStore
  let daysTogether: Int?
  let partner: PartnerWords
  let events: EventReporter
  let takeTurn: () -> Void

  var body: some View {
    // Ticks each minute so the midnight rollover shows while the tab is open.
    TimelineView(.periodic(from: .now, by: 60)) { context in
      StreakHero(
        copy: copy(on: context.date),
        restorable: store.streak.count,
        restore: { Task { await store.restore() } },
        takeTurn: takeTurn
      ) {
        #if canImport(UIKit)
          PairToPlayButton(fullWidth: true)
        #endif
      }
    }
    .onAppear(perform: reportSeen)
  }

  private func copy(on date: Date) -> StreakCopy {
    StreakCopy(
      streak: store.streak, on: date, daysTogether: daysTogether, partner: partner,
      cat: CatProfile.name())
  }

  /// Each time Us shows the card; on a badge's day also the badge, as `day-7`.
  private func reportSeen() {
    events(.streakOpened)
    if let badge = copy(on: .now).badgeReached {
      events(.streakMilestoneSeen, detail: "day-\(badge)")
    }
  }
}

/// The hero for one moment of the streak. Paired, the days together and the streak are two figures side by side in
/// one style, numbers on one baseline and labels on another; under them today's line, with a button while today
/// waits on this phone. Unpaired, the wait for the partner takes the days' place. `invite` is the way to pair, shown
/// while unpaired.
public struct StreakHero<Invite: View>: View {
  let copy: StreakCopy
  let restorable: Int
  let restore: () -> Void
  let takeTurn: () -> Void
  let invite: Invite
  @Environment(\.dynamicTypeSize) private var typeSize

  /// - Parameter restorable: The days a restore would bring back.
  /// - Parameter takeTurn: Goes to where this phone does its part (the cat), from the line's button.
  public init(
    copy: StreakCopy, restorable: Int, restore: @escaping () -> Void,
    takeTurn: @escaping () -> Void, @ViewBuilder invite: () -> Invite
  ) {
    self.copy = copy
    self.restorable = restorable
    self.restore = restore
    self.takeTurn = takeTurn
    self.invite = invite()
  }

  public var body: some View {
    Card {
      VStack(alignment: .leading, spacing: Space.m) {
        Group {
          if let days = copy.daysTogether {
            // Side by side while both labels keep their line; one over the other at the largest sizes.
            ViewThatFits(in: .horizontal) {
              figures(days)
              VStack(alignment: .leading, spacing: Space.m) {
                figure(days, label: daysLabel(days))
                figure(copy.days, label: streakLabel)
              }
            }
          } else {
            waiting
          }
        }
        // Read out whole, today's line included, so the line itself is only the turn's button to VoiceOver.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(copy.spoken)
        .accessibilityIdentifier("usStreak")
        if let line = copy.line {
          todayLine(line)
        }
        if copy.status == .restorable {
          Button(action: restore) {
            Label("Restore \(restorable)-day streak", systemImage: "arrow.counterclockwise")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(PrimaryButtonStyle())
        }
        if !copy.isPaired {
          invite
        }
      }
    }
    .animation(Motion.spring(0.3), value: copy.days)
  }

  /// Two equal columns: the numbers share a baseline, and so do their labels.
  private func figures(_ days: Int) -> some View {
    Grid(alignment: .leading, horizontalSpacing: Space.m, verticalSpacing: Space.xxs) {
      GridRow(alignment: .lastTextBaseline) {
        number(days)
          .frame(maxWidth: .infinity, alignment: .leading)
        number(copy.days)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      GridRow(alignment: .firstTextBaseline) {
        daysLabel(days)
        streakLabel
      }
    }
  }

  private func figure(_ value: Int, label: some View) -> some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      number(value)
      label
    }
  }

  private func number(_ value: Int) -> some View {
    Text(value, format: .number)
      .font(.ourioLargeTitleDigits)
      .foregroundStyle(Ink.text)
      .contentTransition(.numericText())
      .dynamicTypeSize(...DynamicTypeSize.accessibility2)
      // A count of a thousand and more shrinks to its half of the card rather than break a digit off.
      .lineLimit(1)
      .minimumScaleFactor(Self.numberMinimumScale)
  }

  private static var numberMinimumScale: CGFloat { 0.6 }

  private func daysLabel(_ days: Int) -> some View {
    Text(days == 1 ? "day together" : "days together")
      .font(.ourioCallout)
      .foregroundStyle(Ink.textSecondary)
      .lineLimit(1)
  }

  /// The flame says how today stands, so the number beside the days stays a plain figure.
  private var streakLabel: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
      Flame(days: copy.days, state: flame)
      Text("day streak")
    }
    .font(.ourioCallout)
    .foregroundStyle(Ink.textSecondary)
    .lineLimit(1)
  }

  private var waiting: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text(Couple.waitingLine)
        .font(.ourioTitle)
        .foregroundStyle(Ink.text)
        .fixedSize(horizontal: false, vertical: true)
      Text("Your days together start when they join.")
        .font(.ourioCallout)
        .foregroundStyle(Ink.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// Its lead words in full ink, the rest quieter; with the turn's button at its end while it is this phone's turn,
  /// or over the button when the two don't fit on one row.
  private func todayLine(_ line: (lead: String, rest: String)) -> some View {
    let words =
      (Text(line.lead).font(.ourioCallout.weight(.semibold)).foregroundStyle(Ink.text)
      + Text(line.rest).font(.ourioCallout).foregroundStyle(Ink.textSecondary))
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityHidden(true)
    return Group {
      if let action = copy.turnAction {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: Space.m) {
            words
            PillButton(action, action: takeTurn).fixedSize()
          }
          VStack(alignment: .leading, spacing: Space.s) {
            words
            PillButton(action, action: takeTurn)
          }
        }
      } else {
        words
      }
    }
  }

  private var flame: Flame.State {
    if copy.status == .done { return .lit }
    return copy.turn == nil ? .unlit : .half
  }
}

// MARK: - Pieces

/// Flame that warms with the streak: orange, pink from 30 days, purple from 100. At 0 it is an outline, a flame
/// waiting to be lit; while today doesn't count yet it is quieter, less so once one partner did their part.
private struct Flame: View {
  enum State { case lit, half, unlit }

  let days: Int
  let state: State

  private var opacity: Double {
    switch state {
    case .lit: 1
    case .half: 0.85
    case .unlit: 0.65
    }
  }

  private var colors: [Color] {
    if days >= 100 { return [Color(hex: 0xD9B8FF), Color(hex: 0x8A5CFF)] }
    if days >= 30 { return [Color(hex: 0xFFB3C4), Color(hex: 0xFF5C8A)] }
    return [Color(hex: 0xFFD27A), Color(hex: 0xFF6A3D)]
  }

  var body: some View {
    Group {
      if days == 0 {
        Image(systemName: "flame")
          .foregroundStyle(Ink.textSecondary)
      } else {
        Image(systemName: "flame.fill")
          .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
          .opacity(opacity)
      }
    }
    .accessibilityHidden(true)
  }
}
