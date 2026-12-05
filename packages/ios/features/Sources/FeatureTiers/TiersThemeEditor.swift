#if canImport(UIKit)
  import Design
  import PhotosUI
  import SwiftUI
  import TiersInterface
  import UIKit

  /// "Make it yours": the ready themes an own theme can start from (docs/tier-lists.md).
  struct TiersTemplates: View {
    let model: TiersModel
    let library: TierLibrary?

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
        Text(TiersCopy.makeItYours)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        if let library {
          GroupedSection(header: TiersCopy.startFromTheme) {
            ForEach(library.templates) { template in
              Button {
                model.send(.templateChosen(template.slug))
              } label: {
                Row(
                  "\(template.emoji) \(template.title)",
                  detail: TiersCopy.cardCount(template.cards.count)
                ) { RowChevron() }
              }
              .buttonStyle(RowButtonStyle())
            }
          }
        } else {
          LoadingState()
        }
      }
    }
  }

  /// Making or changing an own theme: its name and emoji, the library's shelves to tick when it
  /// began there, and its cards, each renamed, given a photo or removed. "Save" waits for a name
  /// and 4 to 20 cards.
  struct TiersThemeEditor: View {
    let model: TiersModel
    let draft: ThemeDraft
    let library: TierLibrary?
    let sending: Bool
    @State private var newCard = ""

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
        PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
        Text(title)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        nameFields
        if draft.from == .library, draft.id == nil {
          shelves
        }
        cardList
        addCard
        if let problem = draft.problem {
          ErrorLine(TiersCopy.problem(problem))
        }
        PrimaryButton(TiersCopy.saveTheme) { model.send(.saveThemeTapped) }
          .disabled(draft.problem != nil || sending)
          .accessibilityIdentifier("tiersSaveTheme")
        if draft.id != nil {
          SecondaryButton(TiersCopy.deleteTheme) { model.send(.deleteThemeTapped) }
        }
      }
    }

    private var title: String {
      if draft.id != nil { return TiersCopy.editTheme }
      return draft.from == .template ? TiersCopy.makeItYours : TiersCopy.fromLibrary
    }

    private var nameFields: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(TiersCopy.nameYourTheme)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        HStack(spacing: Space.s) {
          Field(
            "🙂",
            text: Binding(
              get: { draft.emoji },
              set: { model.send(.draft(.emoji(String($0.suffix(1))))) })
          )
          .frame(width: Size.button)
          .accessibilityLabel("Theme emoji")
          Field(
            TiersCopy.namePlaceholder,
            text: Binding(get: { draft.title }, set: { model.send(.draft(.title($0))) }))
        }
      }
    }

    @ViewBuilder private var shelves: some View {
      if let library {
        let suggested = library.suggested(for: draft.title)
        Text(TiersCopy.picked(draft.cards.count))
          .font(.ourioCaption)
          .monospacedDigit()
          .foregroundStyle(Ink.textSecondary)
        if !suggested.isEmpty {
          shelf(TiersCopy.suggested, cards: suggested.flatMap(\.cards))
        }
        ForEach(library.categories) { category in
          shelf(category.title, cards: category.cards)
        }
      } else {
        LoadingState()
      }
    }

    private func shelf(_ title: String, cards: [TierCard]) -> some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(title)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        FlowRow {
          ForEach(cards) { card in
            let picked = draft.contains(card.id)
            Button {
              model.send(.draft(.toggle(card)))
            } label: {
              Chip(
                card.emoji.map { "\($0) \(card.word)" } ?? card.word,
                symbol: picked ? "checkmark" : nil, style: picked ? .honey : .quiet)
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
          }
        }
      }
    }

    @ViewBuilder private var cardList: some View {
      if !draft.cards.isEmpty {
        VStack(alignment: .leading, spacing: Space.s) {
          ForEach(draft.cards) { card in
            DraftCardRow(model: model, card: card)
          }
        }
      }
    }

    private var addCard: some View {
      HStack(spacing: Space.s) {
        Field(draft.from == .library ? TiersCopy.addOwnCard : TiersCopy.addCard, text: $newCard)
          .submitLabel(.done)
          .onSubmit(add)
        PillButton("Add", symbol: "plus", action: add)
          .disabled(newCard.trimmingCharacters(in: .whitespaces).isEmpty)
      }
    }

    private func add() {
      model.send(.draft(.addCard(String(newCard.prefix(maxCardWordLength)))))
      newCard = ""
    }
  }

  /// One card of the theme being made: its picture, its word to rename, and its photo and remove
  /// buttons.
  struct DraftCardRow: View {
    let model: TiersModel
    let card: TierCard
    @State private var photo: PhotosPickerItem?

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        HStack(spacing: Space.s) {
          CardPictureMark(model: model, card: card)
          Field(
            card.word,
            text: Binding(
              get: { card.word },
              set: { model.send(.draft(.rename(card.id, String($0.prefix(maxCardWordLength))))) })
          )
        }
        HStack(spacing: Space.s) {
          if card.picture?.photoKey == nil {
            PhotosPicker(selection: $photo, matching: .images) {
              Label(TiersCopy.addPhoto, systemImage: "photo")
                .font(.ourioCallout)
            }
            .buttonStyle(PillButtonStyle(fullWidth: false))
          } else {
            PillButton(TiersCopy.removePhoto, symbol: "photo") {
              model.send(.draft(.removePhoto(card.id)))
            }
          }
          PillButton(TiersCopy.removeCard, symbol: "xmark") {
            model.send(.draft(.remove(card.id)))
          }
        }
      }
      .padding(Space.m)
      .wellSurface()
      .onChange(of: photo) { _, item in
        guard let item else { return }
        Task { await upload(item) }
      }
    }

    private func upload(_ item: PhotosPickerItem) async {
      defer { photo = nil }
      guard let data = try? await item.loadTransferable(type: Data.self),
        let jpeg = CardPhoto.jpeg(from: data)
      else { return }
      model.send(.photoPicked(card: card.id, jpeg))
    }
  }

  /// A card's picture as a small mark: the pair's photo once read, else its emoji, else nothing.
  struct CardPictureMark: View {
    let model: TiersModel
    let card: TierCard

    var body: some View {
      if let key = card.picture?.photoKey {
        Group {
          if let data = model.photos[key], let image = UIImage(data: data) {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
          } else {
            Color.clear
          }
        }
        .frame(width: Size.tileMark, height: Size.tileMark)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: key) { await model.readPhoto(key) }
      } else if let emoji = card.emoji {
        Text(emoji)
          .font(.ourioHeadline)
          .frame(width: Size.tileMark, height: Size.tileMark)
          .accessibilityHidden(true)
      }
    }
  }

  /// Card photos go up small: a card shows them as a thumbnail, so the long side stays at
  /// `longSide` points and the JPEG at `quality`.
  enum CardPhoto {
    static let longSide: CGFloat = 800
    static let quality: CGFloat = 0.8

    static func jpeg(from data: Data) -> Data? {
      guard let image = UIImage(data: data) else { return nil }
      let scale = min(1, longSide / max(image.size.width, image.size.height))
      let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
      }
      return resized.jpegData(compressionQuality: quality)
    }
  }
#endif
