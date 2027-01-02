#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import ProfileInterface
  import SwiftUI
  import Design
  import UsInterface

  struct CalendarScreen: View {
    let state: any UsHost

    @State private var showsMonth = false
    @State private var editing: UsEvent?
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now

    private var us: UsStore { state.us }
    private var inMonth: [Upcoming] {
      guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return [] }
      return us.occurrences(togetherSince: state.togetherSince, in: interval)
    }

    var body: some View {
      BilletSheet("Calendar") {
        page
      } header: {
        if let days = state.daysTogether {
          SheetSubtitle(text: Couple.dayLine(days))
        }
        HStack(spacing: Space.s) {
          FilterChip("Soon", isSelected: !showsMonth) {
            withAnimation(Motion.spring(Motion.quick)) { showsMonth = false }
          }
          FilterChip("Month", isSelected: showsMonth) {
            withAnimation(Motion.spring(Motion.quick)) { showsMonth = true }
          }
        }
        // On the header, inside the sheet's navigation stack: a toolbar on the sheet itself is
        // never drawn, and on the content it would hide an empty state from the sheet's centring.
        .addToolbarButton("Add an event", action: addEvent)
      }
      .sheet(item: $editing) { event in
        EventEditor(state: state, event: event, isNew: !us.events.contains { $0.id == event.id })
      }
    }

    private func addEvent() {
      editing = UsEvent(title: "", icon: UsGlyph.palette[0], date: .now)
    }

    /// An empty Soon is the empty state alone, which the sheet centres under the chips.
    @ViewBuilder private var page: some View {
      let soon = us.upcoming(togetherSince: state.togetherSince, limit: 60)
      if !showsMonth, soon.isEmpty {
        EmptyState(
          icon: .init(symbol: "calendar", tint: .sky), title: "Nothing coming up",
          text: "Add a birthday, a trip or anything you're both waiting for."
        ) {
          SecondaryButton("Add a date", symbol: "plus", fullWidth: false, action: addEvent)
        }
      } else {
        LazyVStack(alignment: .leading, spacing: Space.item) {
          if showsMonth {
            let rows = inMonth
            MonthGrid(
              month: $month, marked: Set(rows.map { Calendar.current.startOfDay(for: $0.date) }))
            if !rows.isEmpty { section(rows) }
          } else {
            if let next = soon.first(where: { $0.daysLeft >= 0 }) {
              Button {
                open(next)
              } label: {
                NextUp(item: next)
              }
              .buttonStyle(PressScaleStyle())
            }
            section(soon.filter { $0.id != nextID(in: soon) })
          }
        }
      }
    }

    private func open(_ item: Upcoming) {
      if case .event(let id) = item.source, let event = us.events.first(where: { $0.id == id }) {
        editing = event
      }
    }

    private func nextID(in items: [Upcoming]) -> String? {
      items.first(where: { $0.daysLeft >= 0 })?.id
    }

    private func section(_ items: [Upcoming]) -> some View {
      GroupedSection {
        ForEach(items) { row($0) }
      }
    }

    private func row(_ item: Upcoming) -> some View {
      Button {
        open(item)
      } label: {
        Row(
          item.title,
          detail: item.date.formatted(.dateTime.weekday(.abbreviated).day().month(.wide)),
          symbol: item.icon.symbol, tint: item.icon.tint.color
        ) {
          Chip(Countdown.words(item.daysLeft))
        }
      }
      .buttonStyle(RowButtonStyle())
      .accessibilityElement(children: .combine)
    }
  }

  enum Countdown {
    static func words(_ days: Int) -> String {
      switch days {
      case 0: String(localized: "Today")
      case 1: String(localized: "Tomorrow")
      case -1: String(localized: "Yesterday")
      case ..<0: String(localized: "\((-days).formatted()) days ago")
      default: String(localized: "in \(days.formatted()) days")
      }
    }
  }

  /// The nearest date as a card of its own: the number of days large, the date's name and day beside it.
  /// The number is the countdown, so the card carries no countdown pill of its own.
  private struct NextUp: View {
    let item: Upcoming
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
      Card {
        HStack(spacing: Space.l) {
          // At the accessibility sizes the large number would leave the name a few letters a line, so
          // the chip says how many days instead; beside the number it would say it twice.
          if !typeSize.isAccessibilitySize {
            countdown
          }
          VStack(alignment: .leading, spacing: Space.xxs) {
            if typeSize.isAccessibilitySize {
              Chip(Countdown.words(item.daysLeft), symbol: item.icon.symbol, style: .honey)
            }
            Text(item.title)
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
            Text(item.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      .accessibilityElement(children: .combine)
    }

    private var countdown: some View {
      VStack(spacing: 0) {
        if item.daysLeft == 0 {
          Image(systemName: item.icon.symbol)
            .font(.ourioTitle)
            .foregroundStyle(item.icon.tint.color)
          Text(Countdown.words(0))
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
        } else {
          Text(item.daysLeft.formatted())
            .font(.ourioNumber.monospacedDigit())
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .foregroundStyle(Ink.accentText)
          Text(item.daysLeft == 1 ? "day" : "days")
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
        }
      }
      .frame(minWidth: 88)
    }
  }

  // MARK: - Month grid

  private struct MonthGrid: View {
    @Binding var month: Date
    let marked: Set<Date>

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 7)

    var body: some View {
      VStack(spacing: Space.m) {
        HStack {
          Button {
            shift(-1)
          } label: {
            Image(systemName: "chevron.left")
              .frame(width: Size.control, height: Size.control)
              .contentShape(.rect)
          }
          .accessibilityLabel("Previous month")
          Spacer()
          Text(month.formatted(.dateTime.month(.wide).year()))
            .font(.ourioHeadline)
          Spacer()
          Button {
            shift(1)
          } label: {
            Image(systemName: "chevron.right")
              .frame(width: Size.control, height: Size.control)
              .contentShape(.rect)
          }
          .accessibilityLabel("Next month")
        }
        .font(.ourioHeadline)
        .foregroundStyle(Ink.text)
        .buttonStyle(PressScaleStyle())

        LazyVGrid(columns: columns, spacing: Space.s) {
          ForEach(weekdaySymbols, id: \.self) { d in
            Text(d).font(.ourioMicro).foregroundStyle(Ink.textSecondary)
          }
          ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
            if let day {
              let isToday = cal.isDateInToday(day)
              Text("\(cal.component(.day, from: day))")
                .font(.ourioCallout.weight(isToday ? .bold : .medium).monospacedDigit())
                .foregroundStyle(isToday ? Ink.heroInk : Ink.text)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(
                  isToday ? AnyShapeStyle(.honeyGradient) : AnyShapeStyle(.clear), in: .circle
                )
                .overlay(alignment: .bottom) {
                  if marked.contains(day) {
                    Circle().fill(Color.blushPink).frame(width: 5, height: 5).offset(y: -2)
                  }
                }
            } else {
              Color.clear.frame(height: 36)
            }
          }
        }
      }
      .padding(CardMetrics.padding)
      .cardSurface()
    }

    private var weekdaySymbols: [String] {
      let symbols = cal.veryShortWeekdaySymbols
      let first = cal.firstWeekday - 1
      return Array(symbols[first...] + symbols[..<first])
    }

    /// Leading blanks for the first weekday, then every day of the month at start-of-day.
    private var cells: [Date?] {
      guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
      let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
      let days = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
      return Array(repeating: nil, count: lead) + days
    }

    private func shift(_ months: Int) {
      withAnimation(Motion.spring(Motion.quick)) {
        month = cal.date(byAdding: .month, value: months, to: month) ?? month
      }
    }
  }

  // MARK: - Editor

  public struct EventEditor: View {
    let state: any UsHost
    @State var event: UsEvent
    let isNew: Bool

    @Environment(\.dismiss) private var dismiss

    public init(state: any UsHost, event: UsEvent, isNew: Bool) {
      self.state = state
      _event = State(initialValue: event)
      self.isNew = isNew
    }

    public var body: some View {
      BilletSheet(isNew ? "New event" : "Edit event", onConfirm: save, canConfirm: canSave) {
        VStack(alignment: .leading, spacing: Space.l) {

          HStack(spacing: Space.m) {
            UsIcon(glyph: event.icon, size: 50)
            UsField(placeholder: "Birthday, trip, concert…", text: $event.title)
          }
          UsGlyphPicker(selection: $event.icon)

          GroupedSection {
            Row("Date", symbol: "calendar", tint: UsTint.sky.color) {
              DatePicker("Date", selection: $event.date)
                .datePickerStyle(.compact)
                .labelsHidden()
                .tint(Color.honey)
            }
            PickerRow(
              "Whose", symbol: "person.2.fill", tint: UsTint.blush.color, selection: $event.owner
            ) {
              Text("Ours").tag(String?.none)
              ForEach([state.partners.0, state.partners.1], id: \.self) { p in
                Text(p).tag(String?.some(p))
              }
            }
            ToggleRow("Every year", symbol: "repeat", tint: .honey, isOn: $event.yearly)
          }

          if !isNew {
            Button("Delete event", role: .destructive) {
              state.us.deleteEvent(event.id)
              dismiss()
            }
            .font(.ourioHeadline)
            .frame(maxWidth: .infinity)
          }
        }
      }
    }

    private var canSave: Bool { !event.title.trimmingCharacters(in: .whitespaces).isEmpty }

    private func save() {
      state.us.upsertEvent(event)
      dismiss()
    }
  }
#endif
