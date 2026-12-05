import Foundation

/// The other partner in a sentence. With no name on this phone it reads "your partner", never the
/// avatar's "Partner" label, which reads like a name that isn't one.
public struct PartnerWords: Hashable, Sendable {
  public let name: String?

  public init(name: String?) {
    self.name = name.flatMap { $0.isEmpty ? nil : $0 }
  }

  /// Mid-sentence: "Ilya", "your partner".
  public var subject: String { name ?? "your partner" }

  /// At the start of a sentence: "Ilya", "Your partner".
  public var sentenceStart: String { name ?? "Your partner" }

  /// Mid-sentence: "Ilya's", "your partner's".
  public var possessive: String { name.map { "\($0)'s" } ?? "your partner's" }

  /// At the start of a sentence, or a legend beside "Yours": "Ilya's", "Your partner's".
  public var sentenceStartPossessive: String { name.map { "\($0)'s" } ?? "Your partner's" }

  /// `text` with each `placeholder` ("{partner}" in a story from the server) named: capitalised
  /// where it starts the text or a sentence.
  public func filling(_ placeholder: String, in text: String) -> String {
    let parts = text.components(separatedBy: placeholder)
    var filled = parts[0]
    for part in parts.dropFirst() {
      filled += Self.startsSentence(after: filled) ? sentenceStart : subject
      filled += part
    }
    return filled
  }

  private static func startsSentence(after text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let last = trimmed.last else { return true }
    return ".!?\u{201C}\"".contains(last)
  }
}
