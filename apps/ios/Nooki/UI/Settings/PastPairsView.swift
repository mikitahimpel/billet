import Design
import MomentsInterface
import SwiftUI
import UsInterface

/// Notes, photos and moments from pairs that ended, and from before this phone joined one. Read-only: nothing here
/// reaches a partner. Each can be deleted from this phone.
struct PastPairsView: View {
    let pastPairs: PastPairs

    @State private var entries: [PastPairs.Entry] = []

    var body: some View {
        Page {
            if entries.isEmpty {
                EmptyState(symbol: "archivebox", title: "Nothing kept",
                           text: "When a pair ends, its notes and photos stay here, on this phone only.") {}
            } else {
                GroupedSection(header: "Kept on this phone",
                               footer: "Only you see these. Your former partner keeps their own copy, if any.") {
                    ForEach(entries) { entry in
                        NavigationLink {
                            PastPairView(entry: entry) {
                                pastPairs.delete(entry)
                                entries = pastPairs.entries()
                            }
                        } label: {
                            Row(Self.title(of: entry), detail: Self.date(of: entry), symbol: Self.symbol(of: entry),
                                tint: UsTint.blush.color) { RowChevron() }
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
            }
        }
        .navigationTitle("Past pairs")
        .onAppear { entries = pastPairs.entries() }
    }

    static func title(of entry: PastPairs.Entry) -> String {
        switch entry.kind {
        case .pair: String(localized: "A pair that ended")
        case .beforePairing: String(localized: "Before you paired")
        }
    }

    static func symbol(of entry: PastPairs.Entry) -> String {
        switch entry.kind {
        case .pair: "heart.slash.fill"
        case .beforePairing: "person.fill"
        }
    }

    static func date(of entry: PastPairs.Entry) -> String {
        entry.ended.formatted(date: .abbreviated, time: .omitted)
    }
}

/// One kept pair's notes and photos, newest first, as `NoteStore` and `MomentStore` read its folder.
private struct PastPairView: View {
    let entry: PastPairs.Entry
    var delete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    private let notes: NoteStore
    private let moments: MomentStore

    init(entry: PastPairs.Entry, delete: @escaping () -> Void) {
        self.entry = entry
        self.delete = delete
        notes = NoteStore(directory: entry.folder)
        moments = MomentStore(directory: entry.folder)
    }

    private static let columns = [GridItem(.adaptive(minimum: Size.button * 2), spacing: Space.s)]

    var body: some View {
        Page {
            if !moments.moments.isEmpty {
                GroupedSection(header: "Photos") {
                    LazyVGrid(columns: Self.columns, spacing: Space.s) {
                        ForEach(moments.moments) { moment in
                            KeptPhoto(moment: moment, store: moments)
                        }
                    }
                    .padding(CardMetrics.padding)
                }
            }
            if !notes.notes.isEmpty {
                GroupedSection(header: "Notes") {
                    ForEach(notes.notes) { note in
                        Row(note.text.isEmpty ? String(localized: "A drawing") : note.text,
                            detail: note.date.formatted(date: .abbreviated, time: .shortened),
                            symbol: note.doodle == nil ? "text.quote" : "scribble", tint: UsTint.sun.color) {}
                    }
                }
            }
            GroupedSection {
                Button { confirming = true } label: {
                    Row("Delete from this phone", symbol: "trash.fill", tint: UsTint.coral.color, destructive: true) {}
                }
                .buttonStyle(PressScaleStyle())
            }
        }
        .navigationTitle(PastPairsView.title(of: entry))
        .confirmationDialog("Delete these notes and photos?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                delete()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They are only on this phone, so they can't be brought back.")
        }
    }
}

private struct KeptPhoto: View {
    let moment: Moment
    let store: MomentStore

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Ink.surfaceRaised
                }
            }
            .clipShape(.rect(cornerRadius: Radius.inner))
            .accessibilityLabel(moment.caption.isEmpty ? String(localized: "Photo") : moment.caption)
            .task { image = await store.thumbnail(for: moment, maxPixels: MomentStore.wallPixels) }
    }
}
