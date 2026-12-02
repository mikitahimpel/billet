#if canImport(UIKit)
  import Design
  import SwiftUI
  import Wire

  /// Takes the claim code the quiz's checkout gave, from Settings or offered once on first open.
  /// It never names the web, a price or a checkout: the code is access to something already bought.
  public struct ClaimSheet: View {
    let model: ClaimModel

    public init(model: ClaimModel) {
      self.model = model
    }

    public var body: some View {
      BilletSheet(String(localized: "Have a code?"), size: .fit) {
        VStack(spacing: Space.l) {
          switch model.state {
          case .open(let entry):
            form(entry, busy: false)
          case .claiming(let entry):
            form(entry, busy: true)
          case .claimed(let response):
            claimed(response)
          case .idle, .checking, .closed:
            Text("Codes can't be used right now. Try again later.")
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
              .multilineTextAlignment(.center)
          }
        }
      }
    }

    private func form(_ entry: ClaimMachine.Entry, busy: Bool) -> some View {
      VStack(spacing: Space.m) {
        Text("Enter the code you were given. It adds Ourio Plus to this account.")
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        Field(
          "K7QM4 R2XHP",
          text: Binding {
            InviteCode.grouped(entry.code)
          } set: { typed in
            model.send(.typed(typed))
          }, font: .system(.title2, design: .monospaced, weight: .bold),
          failed: entry.failure != nil
        )
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
        // Latin letters and digits whatever keyboard the phone has open.
        .keyboardType(.asciiCapable)
        .disabled(busy)
        .accessibilityLabel("Code")
        .accessibilityIdentifier("claim.code")
        if let failure = entry.failure {
          ErrorLine(Self.text(for: failure))
        }
        HStack(spacing: Space.s) {
          PasteCapsuleButton(String.self) { texts in
            let code = texts.lazy.compactMap(ClaimInput.code(in:)).first
            Task { @MainActor in model.send(.typed(code ?? texts.first ?? "")) }
          }
          Button {
            model.send(.claimTapped)
          } label: {
            Text(busy ? "Adding…" : "Add Ourio Plus")
              .font(.ourioHeadline)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(PrimaryButtonStyle())
          .disabled(busy || !entry.isComplete)
          .accessibilityIdentifier("claim.submit")
        }
      }
    }

    private func claimed(_ response: WebClaimResponse) -> some View {
      VStack(spacing: Space.s) {
        Image(systemName: "checkmark.seal.fill")
          .font(.ourioLargeTitle)
          .foregroundStyle(Ink.accentText)
          .accessibilityHidden(true)
        Text("Ourio Plus is yours")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text("Paid until \(Self.date(response.expiresAt)). Your partner shares it too.")
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("claim.done")
    }

    static func text(for failure: ClaimFailure) -> String {
      switch failure {
      case .unknownCode:
        String(localized: "This code didn't work. Check it, or use the newest one you were given.")
      case .used: String(localized: "This code has been used already.")
      case .notAllowed: String(localized: "This code can't be used on this account.")
      case .unavailable: String(localized: "Couldn't reach Ourio. Try again in a moment.")
      }
    }

    private static func date(_ milliseconds: Int) -> String {
      Date(timeIntervalSince1970: TimeInterval(milliseconds) / 1000)
        .formatted(date: .long, time: .omitted)
    }
  }
#endif
