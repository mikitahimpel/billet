import Design
import FeatureStory
import ProfileInterface
import StoryInterface
import SwiftUI
import UIKit

/// The case file, as a sheet over the board: the beats so far, one clue at a time, the naming and the ending.
/// The file is the first step; a clue, the naming and the ending go back to it from the bar.
struct CaseSheet: View {
    let store: CaseStore
    let cat: String
    let partner: PartnerWords
    /// The cat's portrait, the art of a place still waiting to be looked at.
    let portrait: UIImage?

    var body: some View {
        BilletSheet(title, alignment: alignment) {
            VStack(alignment: .leading, spacing: Space.section) {
                page
            }
            .sheetBack("the case file", action: isInsideFile ? { store.send(.back) } : nil)
            .haptic(trigger: store.state) { old, new in Self.haptic(from: old, to: new) }
        } primary: {
            primary
        } secondary: {
            EmptyView()
        }
    }

    private var title: String {
        guard let book = store.state.book else { return "" }
        return book.shown == nil ? fill(book.casebook.title, cat, partner) : book.episode.title
    }

    /// A step inside a case, or a case read again, goes back to the file from the bar.
    private var isInsideFile: Bool {
        switch store.state {
        case .clue, .naming, .ending: true
        case .file(let book): book.viewing != nil
        case .unavailable, .loading, .closed: false
        }
    }

    private var alignment: SheetAlignment {
        if case .clue(let book, let beat, _) = store.state, case .waiting = book.progress.beats[beat] {
            return .center
        }
        return .top
    }

    @ViewBuilder private var page: some View {
        switch store.state {
        case .file(let book) where book.shown == nil: Finale(book: book, store: store, cat: cat, partner: partner)
        case .file(let book): File(book: book, store: store, cat: cat, partner: partner)
        case .clue(let book, let beat, let sending):
            Clue(book: book, beat: beat, sending: sending, cat: cat, partner: partner, portrait: portrait)
        case .naming(let book, let choice, let sending):
            Naming(book: book, choice: choice, sending: sending, store: store, cat: cat, partner: partner)
        case .ending(let book, let sending):
            Ending(book: book, sending: sending, cat: cat, partner: partner)
        case .unavailable, .loading, .closed: EmptyView()
        }
    }

    /// The step's one action, at the bottom of the sheet.
    @ViewBuilder private var primary: some View {
        switch store.state {
        case .file(let book) where book.shown == nil:
            EmptyView()
        case .file(let book):
            switch book.progress.stage {
            case .clues, .named: EmptyView()
            case .naming:
                PrimaryButton("Name a suspect", symbol: "magnifyingglass") { store.send(.nameSuspect) }
            case .readyToTell:
                PrimaryButton("Hear how it ended", symbol: "sparkles") { store.send(.watchEnding) }
            case .told:
                SecondaryButton("Hear it again", symbol: "arrow.counterclockwise") { store.send(.watchEnding) }
            }
        case .clue(let book, let beat, let sending):
            if case .waiting = book.progress.beats[beat] {
                PrimaryButton("Look closer", symbol: "eye") { store.send(.found) }
                    .disabled(sending == .sending)
            }
        case .naming(_, let choice, let sending):
            PrimaryButton("That's my answer", symbol: "checkmark") { store.send(.confirmName) }
                .disabled(choice == nil || sending == .sending)
        case .ending, .unavailable, .loading, .closed:
            EmptyView()
        }
    }

    /// A clue turned over is a reveal; a suspect picked is a selection. The ending plays its own.
    private static func haptic(from old: CaseMachine.State, to new: CaseMachine.State) -> Haptic? {
        switch (old, new) {
        case (.clue(_, let before, _), .clue(let book, let beat, _)) where before == beat:
            if case .waiting = old.book?.progress.beats[beat], case .looked = book.progress.beats[beat] {
                return .success
            }
            return nil
        case (.naming(_, let before, _), .naming(_, let choice, _)) where before != choice:
            return .selection
        default:
            return nil
        }
    }
}

private func fill(_ text: String, _ cat: String, _ partner: PartnerWords) -> String {
    partner.filling("{partner}", in: Episode.filled(text, cat: cat, partner: "{partner}"))
}

/// Always laid out and shown only after a failed send, so its coming does not re-centre a waiting clue
/// or push the suspects.
private struct SendingNote: View {
    let sending: CaseMachine.Sending

    var body: some View {
        Text("The room didn't answer. Nothing is lost; try again whenever.")
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
            .opacity(sending == .failed ? 1 : 0)
            .accessibilityHidden(sending != .failed)
            .animation(Motion.fade(Motion.quick), value: sending)
    }
}

private struct File: View {
    let book: CaseMachine.Book
    let store: CaseStore
    let cat: String
    let partner: PartnerWords

    var body: some View {
        let progress = book.progress
        Text(fill(book.episode.opening, cat, partner))
            .font(.ourioBody)
            .foregroundStyle(Ink.text)
        let shown = shownBeats(progress)
        VStack(spacing: Space.s) {
            ForEach(Array(book.episode.beats.prefix(shown).enumerated()), id: \.element.id) { index, beat in
                BeatRow(cat: cat, beat: beat, state: progress.beats[index], opensOn: index == nextIndex(progress) ? progress.opensOn : nil, partner: partner) {
                    store.send(.lookCloser(beat: index))
                }
            }
            let later = book.episode.beats.count - shown
            if later > 0 {
                Text(later == 1 ? "One more place to look after that." : "\(later) more places to look, one after another.")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        footer(progress.stage)
        if book.viewing == nil {
            if case .between(let finished, _) = book.season.chapter,
               book.casebook.episodes.indices.contains(finished + 1) {
                NextCase(episode: book.casebook.episodes[finished + 1], cat: cat, partner: partner)
            }
            EarlierCases(book: book, store: store, cat: cat, partner: partner)
        }
    }

    /// Every beat up to the first that is not open yet; the ones after it would only repeat "nothing yet".
    private func shownBeats(_ progress: CaseProgress) -> Int {
        let firstShut = progress.beats.firstIndex(of: .notYet) ?? progress.beats.count
        return min(progress.beats.count, firstShut + 1)
    }

    private func nextIndex(_ progress: CaseProgress) -> Int? {
        if case .clues(let next) = progress.stage { next } else { nil }
    }

    /// What the stage asks of the reader; its action sits at the bottom of the sheet.
    @ViewBuilder
    private func footer(_ stage: CaseProgress.Stage) -> some View {
        switch stage {
        case .clues:
            EmptyView()
        case .naming:
            VStack(alignment: .leading, spacing: Space.s) {
                Text(book.episode.ask).font(.ourioHeadline).foregroundStyle(Ink.text)
                Text("You each name one suspect. Neither of you sees the other's until both are in.")
                    .font(.ourioCallout).foregroundStyle(Ink.textSecondary)
            }
        case .named(let choice):
            let name = fill(book.episode.suspect(choice)?.name ?? "", cat, partner)
            Text("You said \(name). \(partner.sentenceStartPossessive) answer isn't in yet, and there's no rush.")
                .font(.ourioCallout).foregroundStyle(Ink.textSecondary)
        case .readyToTell:
            Text("Both answers are in.").font(.ourioHeadline).foregroundStyle(Ink.text)
        case .told(let verdict):
            Text(fill(verdictLine(verdict), cat, partner)).font(.ourioCallout).foregroundStyle(Ink.textSecondary)
        }
    }

    private func verdictLine(_ verdict: CaseProgress.Verdict) -> String {
        switch verdict {
        case .both: book.episode.ending.verdicts.both
        case .one: book.episode.ending.verdicts.one
        case .none: book.episode.ending.verdicts.none
        }
    }
}

/// The case that opens next, while the pair waits for its day.
private struct NextCase: View {
    let episode: Episode
    let cat: String
    let partner: PartnerWords

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader("Next case")
            HStack(alignment: .top, spacing: Space.m) {
                RowIcon(symbol: "magnifyingglass", style: .clay)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(fill(episode.title, cat, partner)).font(.ourioHeadline).foregroundStyle(Ink.text)
                    Text(fill(episode.teaser, cat, partner)).font(.ourioCallout).foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("It opens tomorrow, or any day after.")
                        .font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }
}

/// Finished cases other than the one on the screen, each opening its file to read again.
private struct EarlierCases: View {
    let book: CaseMachine.Book
    let store: CaseStore
    let cat: String
    let partner: PartnerWords
    var header = "Earlier cases"

    var body: some View {
        let earlier = book.season.told.filter { $0 != book.shown }
        if !earlier.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHeader(header)
                ForEach(earlier, id: \.self) { index in
                    let episode = book.casebook.episodes[index]
                    CaseLink(symbol: episode.souvenir.symbol, title: fill(episode.title, cat, partner),
                             detail: episode.souvenir.name) {
                        store.send(.reread(episode: index))
                    }
                }
            }
        }
    }
}

/// The page after the last ending: how the whole story closes, and every case to read again.
private struct Finale: View {
    let book: CaseMachine.Book
    let store: CaseStore
    let cat: String
    let partner: PartnerWords

    var body: some View {
        let finale = book.casebook.finale
        Text(fill(finale.title, cat, partner))
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
            .accessibilityAddTraits(.isHeader)
        ForEach(Array(finale.lines.enumerated()), id: \.offset) { _, line in
            Text(fill(line, cat, partner)).font(.ourioBody).foregroundStyle(Ink.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        EarlierCases(book: book, store: store, cat: cat, partner: partner, header: "Every case")
    }
}

private struct CaseLink: View {
    let symbol: String
    let title: String
    let detail: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Space.m) {
                RowIcon(symbol: symbol, style: .clay)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(title).font(.ourioHeadline).foregroundStyle(Ink.text)
                    Text(detail).font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                }
                Spacer(minLength: 0)
                RowChevron()
            }
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: Radius.inner)
        }
        .buttonStyle(PressScaleStyle())
    }
}

private struct BeatRow: View {
    let cat: String
    let beat: Episode.Beat
    let state: CaseProgress.BeatState
    let opensOn: Date?
    let partner: PartnerWords
    let open: () -> Void

    var body: some View {
        switch state {
        case .notYet:
            row(symbol: "ellipsis", title: "Nothing new yet", detail: opensOn == nil ? "This one waits for the clue before it." : "\(cat) is still working on it. Back tomorrow, or any day after.", enabled: false)
        case .waiting(let partnerLooked):
            row(symbol: "magnifyingglass", title: fill(beat.place, cat, partner), detail: partnerLooked ? "\(partner.sentenceStart) has already had a look." : "Something is different here.", enabled: true)
        case .looked(let partnerLooked):
            row(symbol: "checkmark", title: beat.title, detail: partnerLooked ? "Both looked." : "You looked. Tell \(partner.subject) what you saw.", enabled: true)
        case .compared:
            row(symbol: "checkmark.circle.fill", title: beat.title, detail: "Compared.", enabled: true)
        }
    }

    private func row(symbol: String, title: String, detail: String, enabled: Bool) -> some View {
        Button(action: open) {
            HStack(spacing: Space.m) {
                Image(systemName: symbol)
                    .frame(width: Size.control, height: Size.control)
                    .foregroundStyle(enabled ? Ink.accentText : Ink.textTertiary)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(title).font(.ourioHeadline).foregroundStyle(enabled ? Ink.text : Ink.textSecondary)
                    Text(detail).font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                }
                Spacer(minLength: 0)
                if enabled { RowChevron() }
            }
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: Radius.inner)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

/// One place: waiting to be looked at (the cat's portrait, centred), or what each of you found there.
private struct Clue: View {
    let book: CaseMachine.Book
    let beat: Int
    let sending: CaseMachine.Sending
    let cat: String
    let partner: PartnerWords
    let portrait: UIImage?

    var body: some View {
        let data = book.episode.beats[beat]
        let state = book.progress.beats[beat]
        let mine = ClueSplit.half(of: data, at: beat, side: book.side)
        let theirs = ClueSplit.half(of: data, at: beat, side: book.side.other)
        switch state {
        case .notYet:
            EmptyView()
        case .waiting:
            EmptyState(title: fill(data.place, cat, partner), text: "Something is different here. Take a look.") {
                if let portrait {
                    Image(uiImage: portrait)
                        .resizable()
                        .corners(.card)
                } else {
                    Image(systemName: "magnifyingglass").font(.ourioNumber).foregroundStyle(Ink.accentText)
                }
            } actions: {
                SendingNote(sending: sending)
            }
        case .looked, .compared:
            Text(fill(data.place, cat, partner))
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
                .accessibilityAddTraits(.isHeader)
            half(mine, title: "What you found")
            if case .compared = state {
                half(theirs, title: "What \(partner.subject) found")
                Text(fill(data.together, cat, partner)).font(.ourioHeadline).foregroundStyle(Ink.text)
            } else {
                Text("\(partner.sentenceStartPossessive) half is different from yours. Tell \(partner.name == nil ? "them" : partner.subject) what you saw, in the app or over dinner.")
                    .font(.ourioCallout).foregroundStyle(Ink.textSecondary)
            }
        }
    }

    private func half(_ half: Episode.Half, title: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeader(title)
            HStack(alignment: .top, spacing: Space.m) {
                RowIcon(symbol: half.symbol, style: .clay)
                Text(fill(half.text, cat, partner)).font(.ourioBody).foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }
}

private struct Naming: View {
    let book: CaseMachine.Book
    let choice: String?
    let sending: CaseMachine.Sending
    let store: CaseStore
    let cat: String
    let partner: PartnerWords

    var body: some View {
        Text(book.episode.ask).font(.ourioTitle).foregroundStyle(Ink.text)
        VStack(spacing: Space.s) {
            ForEach(book.episode.suspects) { suspect in
                Button { store.send(.choose(suspect.id)) } label: {
                    HStack(spacing: Space.m) {
                        Image(systemName: choice == suspect.id ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(Ink.accentText)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(fill(suspect.name, cat, partner)).font(.ourioHeadline).foregroundStyle(Ink.text)
                            Text(fill(suspect.blurb, cat, partner)).font(.ourioCaption).foregroundStyle(Ink.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(CardMetrics.padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface(radius: Radius.inner, state: choice == suspect.id ? .selected : .rest)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(choice == suspect.id ? .isSelected : [])
            }
        }
        Text("\(partner.sentenceStart) names one too. You see theirs once yours is in.")
            .font(.ourioCaption).foregroundStyle(Ink.textSecondary)
        SendingNote(sending: sending)
    }
}

private struct Ending: View {
    let book: CaseMachine.Book
    let sending: CaseMachine.Sending
    let cat: String
    let partner: PartnerWords

    /// How many of the ending's parts are out: the lines one by one, then the verdict and the souvenir.
    @State private var told = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let beat = Duration.milliseconds(700)

    var body: some View {
        let ending = book.episode.ending
        Text(ending.title).font(.ourioLargeTitle).foregroundStyle(Ink.text)
            .task { await tell(parts: ending.lines.count + 1) }
        ForEach(Array(ending.lines.enumerated()), id: \.offset) { index, line in
            Text(fill(line, cat, partner)).font(.ourioBody).foregroundStyle(Ink.text)
                .opacity(told > index ? 1 : 0)
                .offset(y: told > index || reduceMotion ? 0 : Space.s)
        }
        Group {
            if case .readyToTell(let verdict) = book.progress.stage { verdictText(verdict) }
            if case .told(let verdict) = book.progress.stage { verdictText(verdict) }
            souvenirCard
        }
        .opacity(told > ending.lines.count ? 1 : 0)
        .scaleEffect(told > ending.lines.count || reduceMotion ? 1 : 0.96)
        .haptic(trigger: told > ending.lines.count) { _, out in out ? .success : nil }
        SendingNote(sending: sending)
    }

    private func tell(parts: Int) async {
        guard told == 0 else { return }
        guard !reduceMotion else {
            told = parts
            return
        }
        for part in 1...parts {
            withAnimation(Motion.spring()) { told = part }
            try? await Task.sleep(for: Self.beat)
            if Task.isCancelled { return }
        }
    }

    @ViewBuilder private var souvenirCard: some View {
        let souvenir = book.episode.souvenir
        HStack(spacing: Space.m) {
            RowIcon(symbol: souvenir.symbol, style: .clay)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(souvenir.name).font(.ourioHeadline).foregroundStyle(Ink.text)
                Text(souvenir.note).font(.ourioCaption).foregroundStyle(Ink.textSecondary)
            }
        }
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func verdictText(_ verdict: CaseProgress.Verdict) -> some View {
        let line =
            switch verdict {
            case .both: book.episode.ending.verdicts.both
            case .one: book.episode.ending.verdicts.one
            case .none: book.episode.ending.verdicts.none
            }
        return Text(fill(line, cat, partner)).font(.ourioCallout).foregroundStyle(Ink.textSecondary)
    }
}
