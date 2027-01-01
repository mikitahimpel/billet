#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import ProfileInterface
  import SwiftUI
  import Design
  import Transport
  import UsInterface
  import Wire

  /// The card details this list has fetched, by title, so the service filters and every reopened card need no second
  /// request.
  @MainActor
  @Observable
  final class WatchDetails {
    private(set) var byTitle: [String: TitleDetails] = [:]
    @ObservationIgnored private var asked: Set<String> = []

    static func key(_ media: ItemMedia) -> String { "\(media.kind.rawValue)/\(media.tmdb)" }

    func details(of media: ItemMedia) -> TitleDetails? { byTitle[Self.key(media)] }

    /// Fetches each title not asked for yet, one at a time. A failure is left for the card to ask again.
    func load(_ media: [ItemMedia], from source: TitleSource) async {
      for media in media where !asked.contains(Self.key(media)) {
        asked.insert(Self.key(media))
        if let details = try? await source.details(media.wireKind, media.tmdb) {
          byTitle[Self.key(media)] = details
        }
      }
    }

    func store(_ details: TitleDetails, for media: ItemMedia) {
      asked.insert(Self.key(media))
      byTitle[Self.key(media)] = details
    }
  }

  enum WatchFilter: Hashable {
    case all, both, movies, shows
    /// A streaming service, by its TMDB provider id.
    case service(Int)
  }

  struct WatchListBody: View {
    let state: any UsHost
    let list: UsList
    let details: WatchDetails
    var add: () -> Void
    var open: (ListItem) -> Void

    @Environment(\.usServer) private var session
    @State private var filter = WatchFilter.all
    @State private var showsWatched = false
    @State private var picking = false

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Three posters a row; two at the accessibility sizes, where a third left a title a few letters.
    private var columns: [GridItem] {
      Array(
        repeating: GridItem(.flexible(), spacing: Space.m),
        count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
        if list.items.isEmpty {
          EmptyState(
            icon: list.icon, title: "Nothing to watch yet",
            text: "Find a movie or a show by its title. You both see this list."
          ) {
            PrimaryButton("Add a movie or show", action: add)
              .padding(.top, Space.s)
          }
        } else {
          if canPick {
            PrimaryButton("🍿 Pick tonight") { picking = true }
          }
          filters
          let shown = list.open.filter(passes)
          if shown.isEmpty {
            Text("Nothing here for this filter.")
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
              .frame(maxWidth: .infinity)
              .padding(.vertical, Space.xl)
          } else {
            grid(shown, watched: false)
          }
          watchedSection
        }
      }
      .task(id: list.items.compactMap(\.media).map(WatchDetails.key)) {
        guard let source = session?.titles else { return }
        await details.load(list.open.compactMap(\.media), from: source)
      }
      .fullScreenCover(isPresented: $picking) {
        PickTonightScreen(state: state, list: list, details: details)
      }
    }

    /// Pick tonight is the pair's, so it needs the partner, and the server can switch it off.
    private var canPick: Bool {
      !list.open.isEmpty && session?.pickTonight != nil && PickTonightModel.isOn(state.remoteFlags)
    }

    private func bothWant(_ item: ListItem) -> Bool {
      Set(state.profile.couple.partners).isSubset(of: item.wants)
    }

    private func passes(_ item: ListItem) -> Bool {
      switch filter {
      case .all: true
      case .both: bothWant(item)
      case .movies: item.media?.kind == .movie
      case .shows: item.media?.kind == .tv
      case .service(let id):
        item.media.flatMap(details.details)?.watch.stream.contains { $0.id == id } ?? false
      }
    }

    /// The services that stream any title still to watch, the most titles first.
    private var services: [WatchProvider] {
      var counts: [Int: (provider: WatchProvider, titles: Int)] = [:]
      for media in list.open.compactMap(\.media) {
        for provider in details.details(of: media)?.watch.stream ?? [] {
          counts[provider.id, default: (provider, 0)].titles += 1
        }
      }
      return counts.values.sorted { ($0.titles, $1.provider.name) > ($1.titles, $0.provider.name) }
        .map(\.provider)
    }

    private var filters: some View {
      ScrollView(.horizontal) {
        HStack(spacing: Space.s) {
          chip("All", .all)
          chip("♥ Both want", .both)
          chip("Movies", .movies)
          chip("Shows", .shows)
          ForEach(services, id: \.id) { chip($0.name, .service($0.id)) }
        }
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled()
    }

    private func chip(_ title: String, _ value: WatchFilter) -> some View {
      FilterChip(title, isSelected: filter == value) {
        withAnimation(Motion.spring(0.2)) { filter = value }
      }
    }

    private func grid(_ items: [ListItem], watched: Bool) -> some View {
      LazyVGrid(columns: columns, spacing: Space.m) {
        if !watched { AddTitleTile(action: add) }
        ForEach(items) { item in
          Button {
            open(item)
          } label: {
            PosterTile(
              item: item, both: bothWant(item), profile: state.profile,
              info: item.media.flatMap(details.details)
            )
            .opacity(watched ? 0.6 : 1)
          }
          .buttonStyle(PressScaleStyle())
        }
      }
    }

    @ViewBuilder
    private var watchedSection: some View {
      let watched = list.finished
      if !watched.isEmpty {
        Button {
          withAnimation(Motion.spring(0.25)) { showsWatched.toggle() }
        } label: {
          HStack(spacing: Space.m) {
            UsIcon(glyph: UsGlyph(symbol: "checkmark", tint: .coral), size: 34)
            Text("Watched together")
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
            Spacer(minLength: Space.s)
            Text("\(watched.count)")
              .font(.ourioCallout.monospacedDigit())
              .foregroundStyle(Ink.textSecondary)
            Image(systemName: "chevron.right")
              .font(.ourioCaption)
              .foregroundStyle(Ink.textTertiary)
              .rotationEffect(.degrees(showsWatched ? 90 : 0))
          }
          .padding(.horizontal, Space.m)
          .frame(minHeight: 56)
          .contentShape(.rect)
          .cardSurface()
        }
        .buttonStyle(PressScaleStyle())
        if showsWatched { grid(watched, watched: true) }
      }
    }
  }

  /// The grid's first tile, a poster's size, so adding sits where the titles go.
  private struct AddTitleTile: View {
    var action: () -> Void

    var body: some View {
      Button(action: action) {
        Color.clear
          .aspectRatio(2 / 3, contentMode: .fit)
          .wellSurface()
          .overlay {
            VStack(spacing: Space.s) {
              Image(systemName: "plus")
                .font(.ourioTitle)
                .foregroundStyle(Ink.accentText)
              Text("Add")
                .font(.ourioCallout.weight(.semibold))
                .foregroundStyle(Ink.text)
            }
          }
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel("Add a movie or show")
    }
  }

  struct PosterTile: View {
    let item: ListItem
    let both: Bool
    let profile: CoupleStore
    let info: TitleDetails?

    var body: some View {
      PosterImage(
        path: item.media?.posterPath, title: item.text, size: .grid,
        caption: TitleCaption.card(
          year: item.media?.year ?? info?.summary.year, genre: info?.genres.first,
          kind: item.media?.wireKind),
        kind: item.media?.wireKind
      )
      .aspectRatio(2 / 3, contentMode: .fit)
      .corners(.inner)
      .overlay(alignment: .topLeading) {
        Group {
          if both {
            Chip("♥ both", style: .honey)
          } else {
            Monogram(partner: item.author, profile: profile, size: 22)
          }
        }
        .padding(Space.s)
      }
      .perfShadow(color: .black.opacity(0.18), radius: 6, y: 3)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(both ? "\(item.text), you both want it" : item.text)
      .accessibilityAddTraits(.isButton)
    }
  }

  /// A TMDB image over our own drawn title card, so a missing or slow poster still reads. With no path, as from
  /// the free source, only the card shows.
  struct PosterImage: View {
    let path: String?
    let title: String
    let size: TmdbImage.Size
    var showsTitle = true
    /// "2016 · Drama film", under the title on the drawn card.
    var caption: String?
    var kind: ListMediaKind?

    var body: some View {
      TitleArt(title: title, caption: caption, kind: kind, scale: scale, showsText: showsTitle)
        .overlay {
          if let url = TmdbImage.url(path, size) {
            AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) {
              phase in
              phase.image?.resizable().scaledToFill()
            }
          }
        }
        .clipped()
    }

    private var scale: TitleArt.Scale {
      switch size {
      case .small: .thumbnail
      case .grid: .tile
      case .card: .card
      }
    }
  }
#endif
