#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import SwiftUI
  import Design
  import UsInterface
  import Wire
  import BilletKit

  public struct ListScreen: View {
    let state: any UsHost
    let listID: UUID
    /// Opened from the "+" menu to add an item, so the keyboard or the add sheet comes up at once.
    let focusesField: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.usServer) private var session
    @State private var store: Store<ListScreenMachine>
    @State private var draft = ""
    @State private var reward: UUID?
    @State private var rewardRising = false
    @State private var watchDetails = WatchDetails()
    @FocusState private var focused: Bool

    public init(state: any UsHost, listID: UUID, focusesField: Bool = false) {
      self.state = state
      self.listID = listID
      self.focusesField = focusesField
      let kind = state.us.list(listID)?.kind ?? .custom
      _store = State(
        initialValue: Store(initial: ListScreenMachine.initial(for: kind, adding: focusesField)) {
          output in switch output {}
        })
    }

    public var body: some View {
      Group {
        if let list = state.us.list(listID) {
          content(list)
        } else {
          BilletSheet("List", size: .fit) {
            EmptyState(
              icon: .init(symbol: "basket.fill", tint: .sage), title: "Nothing here yet",
              text: "This list is gone.")
          }
        }
      }
    }

    private func content(_ list: UsList) -> some View {
      BilletSheet(list.title, subtitle: subtitle(of: list), scrolls: false) {
        ScrollViewReader { scroll in
          ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
              if list.kind.isChecklist, list.items.isEmpty, draft.isEmpty {
                EmptyState(
                  icon: list.icon, title: "Start the list", text: emptyText(for: list.kind))
              }
              if list.kind.isChecklist {
                GrocerySuggestions(
                  draft: draft, list: list, history: state.us.groceries,
                  showsOften: focused || list.open.isEmpty
                ) {
                  add($0)
                }
              }
              if list.kind == .watch {
                WatchListBody(
                  state: state, list: list, details: watchDetails,
                  add: { store.send(.open(.addingTitle)) },
                  open: { store.send(.open(.openedTitle(itemID: $0.id))) })
              } else if list.kind == .travel {
                PlacesListBody(
                  state: state, list: list,
                  add: { store.send(.open(.addingPlace)) },
                  mark: { store.send(.open(.markingBeen(itemID: $0.id))) })
              } else if list.items.isEmpty {
                if draft.isEmpty, !list.kind.isChecklist {
                  EmptyState(
                    icon: list.icon, title: "Start the list", text: emptyText(for: list.kind))
                }
              } else if list.kind.isChecklist {
                GroceryList(
                  list: list, state: state,
                  onTap: { toggle($0, in: list) },
                  onEdit: { store.send(.open(.editing(itemID: $0.id))) })
              } else {
                if !list.open.isEmpty { openCard(list) }
                finishedSection(list)
              }
            }
            .id(Self.top)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.l)
            .padding(.bottom, Space.xl + Space.s)
          }
          // An empty list's start sits in the middle of the sheet, not over an empty lower half;
          // once the keyboard is up it goes back under the field.
          .defaultScrollAnchor(centresStart(list) ? .center : .top, for: .alignment)
          .animation(Motion.spring(Motion.quick), value: focused)
          .scrollIndicators(.hidden)
          .scrollDismissesKeyboard(.interactively)
          .onChange(of: focused) { _, focused in
            if focused {
              withAnimation(Motion.spring(0.25)) { scroll.scrollTo(Self.top, anchor: .top) }
            }
          }
        }
        .scrollHeader { addField(for: list) }
        .toolbar {
          ToolbarItemGroup(placement: .topBarLeading) {
            Menu {
              Button("Rename") { store.send(.open(.rename)) }
              if list.kind.isChecklist, !list.finished.isEmpty {
                Button("Clear bought", systemImage: "checkmark.circle", role: .destructive) {
                  store.send(.open(.confirmingClear))
                }
              }
              Button("Delete list", role: .destructive) { store.send(.open(.confirmingDelete)) }
            } label: {
              Image(systemName: "ellipsis")
            }
            .accessibilityLabel("List options")
          }
        }
      } primary: {
        if canPick(list) {
          PrimaryButton("Pick tonight", symbol: "popcorn.fill") {
            store.send(.open(.pickingTonight))
          }
        }
      }
      .fullScreenCover(isPresented: showing(.pickingTonight)) {
        PickTonightScreen(state: state, list: list, details: watchDetails)
      }
      .sheet(
        item: shown {
          if case .editing(let id) = $0 { list.items.first { $0.id == id } } else { nil }
        }
      ) { item in
        GroceryItemSheet(state: state, listID: listID, item: item)
      }
      .sheet(isPresented: showing(.rename)) {
        RenameListSheet(state: state, list: list)
      }
      .sheet(isPresented: showing(.addingTitle)) {
        AddTitleSheet(state: state, listID: listID)
      }
      .sheet(isPresented: showing(.addingPlace)) {
        AddPlaceSheet(state: state, listID: listID)
      }
      .sheet(
        item: shown {
          if case .markingBeen(let id) = $0 { list.items.first { $0.id == id } } else { nil }
        }
      ) {
        item in
        BeenSheet(state: state, listID: listID, item: item)
      }
      .sheet(item: shown { if case .openedTitle(let id) = $0 { OpenedTitle(id: id) } else { nil } })
      { opened in
        MovieCard(state: state, listID: listID, itemID: opened.id, details: watchDetails)
      }
      .destructiveConfirmation(
        "Delete this list?", message: "It disappears for both of you.", action: "Delete list",
        isPresented: showing(.confirmingDelete)
      ) {
        state.us.deleteList(listID)
        dismiss()
      }
      .destructiveConfirmation(
        "Clear what you bought?", message: "The ticked items leave the list for both of you.",
        action: "Clear bought", isPresented: showing(.confirmingClear)
      ) {
        withAnimation(Motion.spring(0.25)) { state.us.clearDone(in: listID) }
      }
    }

    /// Pick tonight is the pair's, so it needs the partner, and the server can switch it off.
    private func canPick(_ list: UsList) -> Bool {
      list.kind == .watch && !list.open.isEmpty && session?.pickTonight != nil
        && PickTonightModel.isOn(state.remoteFlags)
    }

    private struct OpenedTitle: Identifiable {
      let id: UUID
    }

    private func addField(for list: UsList) -> some View {
      VStack(spacing: 0) {
        if !usesSheetToAdd(list) {
          AddItemField(
            placeholder: placeholder(for: list.kind), text: $draft, focused: $focused,
            onAdd: { add(draft) }
          )
          .onAppear { if focusesField { focused = true } }
          .padding(.horizontal, Space.gutter)
          .padding(.top, Space.l)
        }
      }
    }

    private static let top = "top"

    private func showing(_ sheet: ListScreenMachine.Sheet) -> Binding<Bool> {
      Binding(
        get: { store.state == .showing(sheet) },
        set: { if !$0 { store.send(.closed) } }
      )
    }

    private func shown<Value>(_ value: @escaping (ListScreenMachine.Sheet) -> Value?) -> Binding<
      Value?
    > {
      Binding(
        get: { if case .showing(let sheet) = store.state { value(sheet) } else { nil } },
        set: { if $0 == nil { store.send(.closed) } }
      )
    }

    private func centresStart(_ list: UsList) -> Bool {
      list.items.isEmpty && !usesSheetToAdd(list) && !focused
    }

    private func usesSheetToAdd(_ list: UsList) -> Bool {
      list.kind == .watch || list.kind == .travel
    }

    private func subtitle(of list: UsList) -> String {
      if list.kind.isChecklist { return "\(list.open.count) to buy" }
      if list.kind == .travel {
        let rows = PlaceRow.rows(of: list)
        return "\(rows.want.count) to go · \(rows.been.count) been"
      }
      if list.kind == .watch { return "\(list.open.count) to go · \(list.finished.count) watched" }
      return "\(list.open.count) to go · \(list.finished.count) done"
    }

    private func placeholder(for kind: ListKind) -> String {
      switch kind {
      case .watch: "Add a movie or show"
      case .groceries: "Add something to buy"
      case .travel: "Add a place"
      case .food: "Add a place to eat"
      case .books: "Add a book"
      case .bucket: "Add a dream"
      case .custom: "Add an item"
      }
    }

    private func emptyText(for kind: ListKind) -> String {
      switch kind {
      case .groceries:
        "Type what you need above and tap Add, or pick a staple. You both see this list."
      case .food: "Type a restaurant or a café above and tap Add. You both see this list."
      case .books: "Type a book above and tap Add. You both see this list."
      case .bucket: "Type something you want to do together above and tap Add."
      case .watch, .travel, .custom:
        "Type the first item above and tap Add. You both see this list."
      }
    }

    private func add(_ text: String) {
      let added = withAnimation(Motion.spring(0.25)) {
        state.us.addTyped(text, to: listID, author: state.viewer)
      }
      guard added else { return }
      draft = ""
      focused = true
    }

    private func openCard(_ list: UsList) -> some View {
      VStack(spacing: 0) {
        ForEach(Array(list.open.enumerated()), id: \.element.id) { index, item in
          if index > 0 { divider }
          itemRow(item, list: list, doneStyle: false)
        }
      }
      .cardSurface()
    }

    @ViewBuilder
    private func finishedSection(_ list: UsList) -> some View {
      if !list.finished.isEmpty {
        VStack(alignment: .leading, spacing: Space.s) {
          Text("Done together")
            .font(.ourioHeadline)
            .foregroundStyle(Ink.textSecondary)
            .padding(.top, Space.s)
          VStack(spacing: 0) {
            ForEach(Array(list.finished.enumerated()), id: \.element.id) { index, item in
              if index > 0 { divider }
              itemRow(item, list: list, doneStyle: true, showDate: true)
            }
          }
          .cardSurface()
        }
      }
    }

    private func itemRow(_ item: ListItem, list: UsList, doneStyle: Bool, showDate: Bool = false)
      -> some View
    {
      HStack(spacing: Space.m) {
        checkButton(item, list: list, done: item.done != nil)
        UsIcon(glyph: ItemIcon.glyph(for: item.text, list: list.icon), size: 30)
          .opacity(doneStyle ? 0.55 : 1)
        Text(item.text)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .strikethrough(doneStyle)
          .opacity(doneStyle ? 0.55 : 1)
        Spacer(minLength: 8)
        if showDate, let done = item.done {
          Text(done.formatted(.dateTime.day().month()))
            .font(.ourioMicro)
            .foregroundStyle(Ink.textSecondary)
        }
        Monogram(partner: item.author, profile: state.profile, size: 20)
      }
      .padding(.horizontal, Space.l)
      .frame(minHeight: Size.button)
      .contentShape(.rect)
      .contextMenu {
        Button("Delete", role: .destructive) {
          withAnimation(Motion.spring(0.25)) { state.us.deleteItem(item.id, in: listID) }
        }
      }
      .overlay(alignment: .trailing) {
        if reward == item.id { rewardBadge }
      }
    }

    private func checkButton(_ item: ListItem, list: UsList, done: Bool) -> some View {
      Button {
        toggle(item, in: list)
      } label: {
        UsCheck(done: done)
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel(done ? "Mark as not done" : "Mark as done")
    }

    private func toggle(_ item: ListItem, in list: UsList) {
      let ticking = item.done == nil
      withAnimation(Motion.spring(0.25)) {
        state.us.toggleItem(item.id, in: listID, by: state.viewer)
      }
      guard ticking, !list.kind.isChecklist else { return }
      reward = item.id
      rewardRising = false
      withAnimation(.easeOut(duration: 1)) { rewardRising = true }
      Task {
        try? await Task.sleep(for: .seconds(1))
        if reward == item.id {
          withAnimation(.easeOut(duration: 0.2)) { reward = nil }
        }
      }
    }

    private var rewardBadge: some View {
      Label("+5", systemImage: "star.fill")
        .font(.ourioMicro)
        .foregroundStyle(Color.honey)
        .padding(.horizontal, Space.s)
        .padding(.vertical, Space.xs)
        .background(Color.honey.opacity(0.18), in: .capsule)
        .offset(y: rewardRising ? -26 : 0)
        .opacity(rewardRising ? 0 : 1)
        .padding(.trailing, 46)
        .allowsHitTesting(false)
    }

    private var divider: some View {
      Divider().overlay(Ink.separator).padding(.leading, 94)
    }
  }

  private struct RenameListSheet: View {
    let state: any UsHost
    let list: UsList

    @Environment(\.dismiss) private var dismiss
    @State private var icon: UsGlyph
    @State private var title: String

    init(state: any UsHost, list: UsList) {
      self.state = state
      self.list = list
      _icon = State(initialValue: list.icon)
      _title = State(initialValue: list.title)
    }

    var body: some View {
      BilletSheet("Rename list", size: .fit, onConfirm: save) {
        VStack(alignment: .leading, spacing: Space.l) {
          HStack(spacing: Space.m) {
            UsIcon(glyph: icon, size: 50)
            UsField(placeholder: "List name", text: $title)
          }
          UsGlyphPicker(selection: $icon)
        }
      }
    }

    private func save() {
      let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
      state.us.renameList(list.id, title: name.isEmpty ? list.title : name, icon: icon)
      dismiss()
    }
  }

  public struct NewListSheet: View {
    let state: any UsHost
    var onCreate: (UUID) -> Void

    public init(state: any UsHost, onCreate: @escaping (UUID) -> Void) {
      self.state = state
      self.onCreate = onCreate
    }

    @Environment(\.dismiss) private var dismiss
    @State private var icon = ListKind.custom.icon
    @State private var name = ""

    private var templates: [ListKind] {
      ListKind.allCases.filter { kind in
        kind != .custom && !state.us.lists.contains { $0.kind == kind }
      }
    }

    private var canCreate: Bool {
      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
      BilletSheet("New list", size: .mediumLarge, onConfirm: createCustom, canConfirm: canCreate) {
        VStack(alignment: .leading, spacing: Space.l) {
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Space.m), count: 3),
            spacing: Space.m
          ) {
            ForEach(templates) { kind in
              Button {
                create(kind: kind, title: kind.defaultTitle, icon: kind.icon)
              } label: {
                VStack(spacing: Space.s) {
                  UsIcon(glyph: kind.icon, size: 40)
                  Text(kind.defaultTitle)
                    .font(.ourioMicro)
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 92)
                .cardSurface()
              }
              .buttonStyle(PressScaleStyle())
            }
          }

          Text("Or make your own")
            .font(.ourioHeadline)
            .foregroundStyle(Ink.textSecondary)
            .padding(.top, Space.xs)

          HStack(spacing: Space.m) {
            UsIcon(glyph: icon, size: 50)
            UsField(placeholder: "List name", text: $name)
          }
          UsGlyphPicker(selection: $icon)
        }
      }
    }

    private func createCustom() {
      let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !title.isEmpty else { return }
      create(kind: .custom, title: title, icon: icon)
    }

    private func create(kind: ListKind, title: String, icon: UsGlyph) {
      let list = state.us.addList(kind: kind, title: title, icon: icon)
      dismiss()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
        onCreate(list.id)
      }
    }
  }
#endif
