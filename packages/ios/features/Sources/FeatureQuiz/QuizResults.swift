#if canImport(UIKit)
  import Design
  import QuizInterface
  import SwiftUI
  import Wire

  /// Both partners' answers side by side, free for both, then the reading with Plus. Without Plus a
  /// card says what the reading holds; no blurred or hidden text stands in for it. With Plus closed
  /// to this phone there is no card at all.
  struct QuizResults: View {
    let pack: QuizPackResponse
    let partner: String
    let failure: QuizFailure?
    let openPlus: () -> Void
    let answerAgain: () -> Void
    let opened: (QuizReportPart) -> Void

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
        if let sides = pack.sideBySide {
          Text(QuizCopy.sameLine(sides))
            .font(.ourioTitle)
            .monospacedDigit()
            .foregroundStyle(Ink.text)
          ForEach(sides.questions) { row in
            compared(row)
          }
        }
        if let reading = pack.reading {
          QuizReadingView(reading: reading, partner: partner)
        } else if pack.plus == .offered {
          ContentCard(
            "The reading",
            subtitle:
              "Themes, where your answers differ, and for each one something to talk about and an idea to try. With Ourio Plus."
          ) {
            PrimaryButton("See Ourio Plus", fullWidth: false, action: openPlus)
          }
        }
        if failure == .unavailable {
          ErrorLine("Couldn't start again. Try again.")
        }
        SecondaryButton("Answer again", action: answerAgain)
      }
      .onAppear { opened(pack.reading == nil ? .sideBySide : .reading) }
    }

    private func compared(_ row: SideBySideRow) -> some View {
      Card {
        VStack(alignment: .leading, spacing: Space.s) {
          HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text(row.question)
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
            if row.matched == true {
              Chip("Same", style: .honey)
            }
          }
          side("You", row.mine)
          side(QuizCopy.sentence(startingWith: partner), row.partner)
        }
      }
    }

    private func side(_ who: String, _ labels: [String]) -> some View {
      HStack(alignment: .firstTextBaseline, spacing: Space.s) {
        Text(who)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
        Text(QuizCopy.answer(labels))
          .font(.ourioBody)
          .foregroundStyle(labels.isEmpty ? Ink.textTertiary : Ink.text)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
    }
  }

  /// The Plus reading: a line per theme, and where the answers differ, something to talk about and
  /// an idea to try.
  struct QuizReadingView: View {
    let reading: Reading
    let partner: String

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader("The reading")
        GroupedSection {
          ForEach(reading.themes) { theme in
            Row(theme.line, detail: QuizTopics.title(theme.topic)) {
              Text("\(theme.matched) of \(theme.total)")
                .font(.ourioCaption)
                .monospacedDigit()
                .foregroundStyle(Ink.textSecondary)
            }
          }
        }
        if !reading.differences.isEmpty {
          SectionHeader("Where your answers differ")
          ForEach(reading.differences) { difference in
            Card {
              VStack(alignment: .leading, spacing: Space.s) {
                Text(difference.question)
                  .font(.ourioHeadline)
                  .foregroundStyle(Ink.text)
                  .fixedSize(horizontal: false, vertical: true)
                Text(
                  "\(QuizCopy.answer(difference.mine)) / \(QuizCopy.answer(difference.partner))"
                )
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                labelled("Talk about it", difference.talk)
                labelled("Try this", difference.idea)
              }
            }
          }
        }
      }
    }

    private func labelled(_ label: String, _ text: String) -> some View {
      VStack(alignment: .leading, spacing: Space.xxs) {
        Text(label)
          .font(.ourioMicro)
          .foregroundStyle(Ink.accentText)
        Text(text)
          .font(.ourioBody)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
    }
  }
#endif
