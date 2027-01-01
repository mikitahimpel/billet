import Design
import SwiftUI
import Wire

/// The Inbox: what happened in the pair lately, grouped by day, newest first. Opening it marks
/// everything read for this person; rows that were new stay marked until it is opened again. A row
/// with a target opens it.
///
/// The app draws what only it knows: each actor's avatar, a mood's face, and the delivery notice
/// above the list.
public struct InboxView<Avatar: View, Face: View, Notice: View>: View {
  let model: InboxModel
  let names: InboxLine.Names
  /// Called with a row's target after the sheet has closed.
  let open: (ActivityTarget) -> Void
  let avatar: (ActivityActor) -> Avatar
  let face: (CheckInMood) -> Face
  let notice: (EdgeInsets) -> Notice
  /// Whether this phone is paired already, so an empty Inbox never says the partner has yet to join.
  let isPaired: Bool
  /// False for a model that was opened already, as the gallery's.
  let opensModel: Bool
  /// The clock the days and the "4 minutes ago" lines are read against.
  let now: () -> Date
  /// Starts pairing, while this phone could invite a partner; the empty Inbox then offers it rather than leaving the
  /// person at a dead end.
  let invite: (() -> Void)?

  @Environment(\.dismiss) private var dismiss

  public init(
    model: InboxModel, names: InboxLine.Names, isPaired: Bool = false, opensModel: Bool = true,
    now: @escaping () -> Date = { .now }, invite: (() -> Void)? = nil,
    open: @escaping (ActivityTarget) -> Void,
    @ViewBuilder avatar: @escaping (ActivityActor) -> Avatar,
    @ViewBuilder face: @escaping (CheckInMood) -> Face,
    @ViewBuilder notice: @escaping (EdgeInsets) -> Notice
  ) {
    self.model = model
    self.names = names
    self.open = open
    self.avatar = avatar
    self.face = face
    self.notice = notice
    self.isPaired = isPaired
    self.opensModel = opensModel
    self.now = now
    self.invite = invite
  }

  public var body: some View {
    let layout = InboxLayout(model.sheet)
    BilletSheet("Inbox", size: layout.size, scrolls: layout.scrolls) {
      content
    }
    .task { if opensModel { await model.open() } }
  }

  @ViewBuilder private var content: some View {
    switch model.sheet {
    case .idle, .loading:
      placeholderList
    case .unpaired:
      InboxCentred {
        EmptyState(
          symbol: "tray", title: "Nothing here yet",
          text: isPaired
            ? "What you both do with \(names.cat) shows up here."
            : "Once your partner joins, what you both do with \(names.cat) shows up here."
        ) {
          if let invite, !isPaired {
            PrimaryButton("Invite your partner", action: invite)
              .accessibilityIdentifier("inboxInvite")
          }
        }
      }
    case .failed:
      InboxCentred {
        ErrorState("Couldn't load the Inbox", text: "Check your connection and try again.") {
          Task { await model.open() }
        }
      }
    case .loaded(let page) where page.items.isEmpty:
      InboxCentred {
        EmptyState(
          symbol: "tray", title: "All quiet",
          text: "Feeding \(names.cat), notes and gifts from you two will show up here.")
      }
      .scrollHeader { notice(Self.noticeInsets) }
    case .loaded(let page), .refreshing(let page), .stale(let page):
      list(page)
    }
  }

  /// The notice spans the list's width, on the gutter the cards stand on.
  private static var noticeInsets: EdgeInsets {
    EdgeInsets(top: Space.s, leading: Space.gutter, bottom: 0, trailing: Space.gutter)
  }

  private func list(_ page: InboxMachine.Page) -> some View {
    frame {
      ForEach(InboxDay.group(page.items, now: now()), id: \.day) { day in
        GroupedSection(header: day.title, inset: 0) {
          ForEach(day.items, id: \.id) { item in
            row(item, isNew: page.fresh.contains(item.id))
              .onAppear {
                if item.id == page.items.last?.id { model.loadMore() }
              }
          }
        }
      }
    }
    .refreshable { await model.open() }
  }

  /// While the first page loads: the loaded list's frame, notice and section header, with still rows
  /// the size of real ones, so the page swaps rows in place instead of moving under the finger.
  private var placeholderList: some View {
    frame {
      GroupedSection(header: "Today", inset: 0) {
        ForEach(0..<InboxPlaceholderRow.count, id: \.self) { _ in InboxPlaceholderRow() }
      }
      .redacted(reason: .placeholder)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Loading the Inbox")
    }
  }

  private func frame(@ViewBuilder rows: () -> some View) -> some View {
    ScrollView {
      LazyVStack(spacing: Space.l) { rows() }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.l)
    }
    .scrollIndicators(.hidden)
    .scrollHeader {
      VStack(spacing: 0) {
        if case .stale = model.sheet { staleNotice }
        notice(Self.noticeInsets)
      }
    }
  }

  private var staleNotice: some View {
    GroupedSection {
      Row(
        "Couldn't refresh", detail: "Showing what loaded last.", symbol: "wifi.exclamationmark",
        tint: Ink.destructive
      ) {
        RetryButton(compact: true) { Task { await model.open() } }
      }
    }
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s)
  }

  @ViewBuilder private func row(_ item: ActivityItem, isNew: Bool) -> some View {
    let rowView = InboxRow(
      item: item, line: InboxLine(item, names: names), isNew: isNew, avatar: avatar(item.actor),
      face: face, now: now)
    if let target = item.target {
      Button {
        dismiss()
        open(target)
      } label: {
        HStack {
          rowView
          RowChevron().padding(.trailing, Space.l)
        }
      }
      .buttonStyle(RowButtonStyle())
    } else {
      rowView
    }
  }
}

/// The Inbox for someone not connected yet.
public struct InboxSignedOut: View {
  let petName: String
  let isPaired: Bool

  public init(petName: String, isPaired: Bool = false) {
    self.petName = petName
    self.isPaired = isPaired
  }

  public var body: some View {
    BilletSheet("Inbox", size: InboxLayout.short.size, scrolls: InboxLayout.short.scrolls) {
      InboxCentred {
        EmptyState(
          symbol: "tray", title: "Nothing here yet",
          text: isPaired
            ? "What you both do with \(petName) shows up here once you're connected."
            : "Once you're connected and your partner joins, what you both do with \(petName) shows up here."
        )
      }
    }
  }
}

/// A short state in the middle of the sheet's free space; at the largest text sizes it scrolls.
private struct InboxCentred<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    ScrollView {
      content
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.l)
    }
    .defaultScrollAnchor(.center, for: .alignment)
    .scrollBounceBehavior(.basedOnSize)
    .scrollIndicators(.hidden)
  }
}

/// An Inbox row's frame: the avatar's side, the gap between its two lines and around them.
private enum InboxRowMetrics {
  static let avatar: CGFloat = 40
  static let lineGap: CGFloat = 2
  static let padding: CGFloat = Space.xs
}

/// A row while the Inbox loads: an avatar and the same two lines as a real row, redacted, never shimmering.
private struct InboxPlaceholderRow: View {
  static let count = 6

  var body: some View {
    HStack(spacing: Space.m) {
      Color.clear
        .frame(width: InboxRowMetrics.avatar, height: InboxRowMetrics.avatar)
        .wellSurface(.control)
      VStack(alignment: .leading, spacing: InboxRowMetrics.lineGap) {
        Text("Someone did something lovely").font(.ourioCallout.weight(.medium))
        Text("A minute ago").font(.ourioCaption)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, InboxRowMetrics.padding)
  }
}

private struct InboxRow<Avatar: View, Face: View>: View {
  let item: ActivityItem
  let line: InboxLine
  let isNew: Bool
  let avatar: Avatar
  let face: (CheckInMood) -> Face
  let now: () -> Date

  var body: some View {
    HStack(spacing: Space.m) {
      avatar
        .frame(width: InboxRowMetrics.avatar, height: InboxRowMetrics.avatar)
        .overlay(alignment: .bottomTrailing) {
          if let mood = line.mood {
            face(mood)
              .frame(width: 24, height: 24)
              .offset(x: 5, y: 5)
          } else {
            Image(systemName: line.symbol)
              .font(.ourioMicro)
              .foregroundStyle(Ink.heroInk)
              .frame(width: 20, height: 20)
              .background(Color.honey, in: .circle)
              .overlay(Circle().stroke(Ink.surface, lineWidth: 1.5))
              .offset(x: 4, y: 4)
          }
        }
      VStack(alignment: .leading, spacing: InboxRowMetrics.lineGap) {
        Text(line.text)
          .font(.ourioCallout.weight(isNew ? .semibold : .medium))
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
        TimelineView(.everyMinute) { _ in
          Text(Self.ago(date, now: now()))
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
        }
      }
      Spacer(minLength: 0)
      if isNew {
        Circle()
          .fill(Color.blushPink)
          .frame(width: 9, height: 9)
          .accessibilityLabel("New")
      }
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, InboxRowMetrics.padding)
    .accessibilityElement(children: .combine)
  }

  private var date: Date { Date(timeIntervalSince1970: TimeInterval(item.at) / 1000) }

  /// "4 minutes ago", "yesterday".
  static func ago(_ date: Date, now: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    return formatter.localizedString(for: date, relativeTo: now)
  }
}
