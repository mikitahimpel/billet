import Foundation
import WidgetInterface
import Wire

/// What an invite code or link scanned, pasted or typed holds: the code, or nil when it isn't one.
public enum InviteInput {
  public static func code(in text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let url = URL(string: trimmed), case .invite(let code)? = DeepLink(url: url) {
      return code.isEmpty ? nil : code
    }
    let code = InviteCode.cleaned(trimmed)
    let bare = InviteCode.normalized(trimmed).filter { !$0.isWhitespace && $0 != "-" }
    let lengths = [InviteCode.length, InviteCode.reviewLength]
    return lengths.contains(bare.count) && code.count == bare.count ? code : nil
  }

  /// What the code field takes from a paste: the code or invite link in it, the shared message included, or else
  /// the code-like symbols of a code still being typed; empty for a message without a code. The code fields read
  /// every edit through it, as a paste into the field arrives the same way as a keystroke.
  public static func pasted(_ text: String) -> String {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    if let code = code(in: text) ?? words.lazy.compactMap(link).first ?? spelledOut(in: words) {
      return code
    }
    // Up to the longest code it is a code being typed, kept as far as it goes; past that it is a message.
    let isTyping = InviteCode.normalized(text).count <= InviteCode.reviewLength
    return isTyping ? InviteCode.cleaned(text) : ""
  }

  /// How the code field explains what it takes.
  public static let rule = String(localized: "Spaces and capitals don't matter. No 0, O, 1 or I.")

  public static let lookalikeHint = String(
    localized: "Codes have no 0, O, 1 or I. Check that letter.")

  /// One edit of a code field, read.
  public struct Entry: Equatable, Sendable {
    /// What the field keeps: the code, or as much of one as was typed.
    public let code: String
    /// A message went in and had no code in it, so the field is left empty.
    public let isMessageWithoutCode: Bool
    /// A code being typed lost a 0, O, 1 or I, which look like a code's symbols but never are.
    public let droppedLookalike: Bool

    public init(_ typed: String) {
      code = InviteInput.pasted(typed)
      let symbols = InviteCode.normalized(typed)
      let isTyping = code == InviteCode.cleaned(typed)
      isMessageWithoutCode = code.isEmpty && symbols.count > InviteCode.reviewLength
      droppedLookalike = isTyping && !code.isEmpty && symbols.contains { "01OI".contains($0) }
    }
  }

  /// The most words a code is typed in, as "K9R5 DBXQ QT" or "K7QM4 R2XHP".
  static let wordsPerCode = 4

  private static func link(_ word: String) -> String? {
    guard let url = URL(string: word), url.scheme != nil,
      case .invite(let code)? = DeepLink(url: url)
    else { return nil }
    return code.isEmpty ? nil : code
  }

  /// A code written out in a message: a run of words made only of the code's symbols, in any case and grouping.
  /// Punctuation ends a run, so "Ourio: K9R5 DBXQ QT" gives the code and never "OURIO…". Within a longer run the
  /// words at its end come first, as a message usually ends with the code.
  private static func spelledOut(in words: [String]) -> String? {
    for run in runs(of: words) {
      for window in windows(of: run) {
        if let code = code(in: window.joined()) { return code }
      }
    }
    return nil
  }

  private static func runs(of words: [String]) -> [[String]] {
    var runs: [[String]] = []
    var current: [String] = []
    for word in words {
      let bare = word.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
      let symbols = InviteCode.normalized(bare)
      let isCodeLike = !symbols.isEmpty && symbols.allSatisfy(InviteCode.alphabet.contains)
      if isCodeLike { current.append(bare) }
      let endsRun = !isCodeLike || bare != word
      if endsRun, !current.isEmpty {
        runs.append(current)
        current = []
      }
    }
    if !current.isEmpty { runs.append(current) }
    return runs
  }

  /// The whole run, then the runs of words ending where it ends, then starting where it starts, then the rest.
  private static func windows(of run: [String]) -> [ArraySlice<String>] {
    let sizes = (1...min(wordsPerCode, run.count)).reversed()
    let all = sizes.flatMap { size in
      (0...(run.count - size)).map { start in run[start..<(start + size)] }
    }
    let ending = all.filter { $0.endIndex == run.endIndex }
    let starting = all.filter { $0.startIndex == run.startIndex && $0.endIndex != run.endIndex }
    let inside = all.filter { $0.startIndex != run.startIndex && $0.endIndex != run.endIndex }
    return [run[...]] + ending + starting + inside
  }
}
