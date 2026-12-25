import Design
import Pet
import ProfileInterface
import SwiftUI

/// The pair's cat under a new name. The room tells the partner's phone once it has it.
struct CatNameSheet: View {
    let current: String
    var save: (String) -> Void
    @State private var draft: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(current: String, save: @escaping (String) -> Void) {
        self.current = current
        self.save = save
        _draft = State(initialValue: current)
    }

    /// The name the room would take, or nil while the field holds none it accepts.
    private var cleaned: String? { CatName.clean(draft) }

    var body: some View {
        BilletSheet("Name", size: .fit, hasChanges: draft != current, onConfirm: confirm,
                    canConfirm: cleaned != nil && cleaned != current) {
            VStack(alignment: .leading, spacing: Space.s) {
                Field(CatProfile.defaultName, text: $draft, font: .ourioHeadline)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(confirm)
                    .onChange(of: draft) { _, new in draft = Self.capped(new) }
                    .accessibilityIdentifier("catNameField")
                Text("Your partner sees the new name too.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
        .onAppear { focused = true }
    }

    private func confirm() {
        guard let name = cleaned, name != current else { return }
        save(name)
        dismiss()
    }

    /// The room counts Unicode scalars, so the field stops at its limit rather than refusing the name on save.
    private static func capped(_ text: String) -> String {
        guard text.unicodeScalars.count > CatName.maxLength else { return text }
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: text.unicodeScalars.prefix(CatName.maxLength))
        return String(kept)
    }
}

/// Her name on her sheet, as a row that opens ``CatNameSheet``.
struct CatNameCard: View {
    let name: String
    var rename: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("Name", symbol: "tag.fill")
            GroupedSection {
                Button(action: rename) {
                    Row(name, detail: "Change name") { RowChevron() }
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityIdentifier("renameCat")
            }
        }
    }
}
