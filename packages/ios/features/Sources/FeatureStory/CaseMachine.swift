import BilletKit
import Foundation
import StoryInterface

/// The case file of one episode: what a partner sees and does with it. Every change goes through `transition`;
/// the server only ever hears about a look or a name, and answers with both partners' marks.
public enum CaseMachine: Machine {
  /// Everything the screens read: the episode, which side this phone is, both partners' marks, and the moment they
  /// were read at, which the day-by-day pace needs.
  public struct Book: Equatable, Sendable {
    public var casebook: Casebook
    public var side: Side
    public var mine: [CaseMark]
    public var partner: [CaseMark]
    public var now: Date
    public var calendar: Calendar
    /// A finished episode picked from the casebook to read again; nil follows the season.
    public var viewing: Int?
    /// The episode a clue, the naming or the ending was opened in, so the step stays in it while
    /// the season moves on underneath.
    public var held: Int?

    public init(
      casebook: Casebook, side: Side, mine: [CaseMark] = [], partner: [CaseMark] = [],
      now: Date, calendar: Calendar = .current, viewing: Int? = nil, held: Int? = nil
    ) {
      self.casebook = casebook
      self.side = side
      self.mine = mine
      self.partner = partner
      self.now = now
      self.calendar = calendar
      self.viewing = viewing
      self.held = held
    }

    public var season: SeasonProgress {
      SeasonProgress(
        casebook: casebook, mine: mine, partner: partner, now: now, calendar: calendar)
    }

    /// The episode on the screen: held by a step, read again, or the season's. Nil on the finale.
    public var shown: Int? { held ?? viewing ?? season.focus }

    /// The episode on the screen, or the last one on the finale page.
    public var episode: Episode {
      casebook.episodes[shown ?? casebook.episodes.count - 1]
    }

    public var progress: CaseProgress {
      CaseProgress(episode: episode, mine: mine, partner: partner, now: now, calendar: calendar)
    }

    func read(_ marks: Marks, at now: Date) -> Book {
      var next = self
      next.mine = marks.mine
      next.partner = marks.partner
      next.now = now
      return next
    }

    func holding() -> Book {
      var next = self
      next.held = shown
      return next
    }

    func released() -> Book {
      var next = self
      next.held = nil
      return next
    }

    func viewing(_ index: Int?) -> Book {
      var next = self
      next.viewing = index
      next.held = nil
      return next
    }
  }

  public struct Marks: Equatable, Sendable {
    public var mine: [CaseMark]
    public var partner: [CaseMark]

    public init(mine: [CaseMark], partner: [CaseMark]) {
      self.mine = mine
      self.partner = partner
    }
  }

  /// A write in flight, for the screen that made it.
  public enum Sending: Equatable, Sendable {
    case idle
    case sending
    /// The room did not answer. Nothing was lost: doing it again sends it again.
    case failed
  }

  public enum State: Equatable, Sendable {
    /// No case: the flag is off, there is no partner or there is no episode.
    case unavailable
    /// The episode is picked and the room has not been read yet. The case cannot be opened.
    case loading(Casebook, Side)
    case closed(Book)
    /// The case sheet is open on the file: the beats so far.
    case file(Book)
    case clue(Book, beat: Int, Sending)
    case naming(Book, choice: String?, Sending)
    case ending(Book, Sending)

    public var book: Book? {
      switch self {
      case .unavailable, .loading: nil
      case .closed(let book), .file(let book), .clue(let book, _, _), .naming(let book, _, _),
        .ending(let book, _):
        book
      }
    }

    public var isOpen: Bool {
      switch self {
      case .unavailable, .loading, .closed: false
      case .file, .clue, .naming, .ending: true
      }
    }
  }

  public enum Event: Equatable, Sendable {
    case enabled(Casebook, Side)
    case disabled
    /// The pair's marks, read from the room.
    case fetched(Marks, at: Date)
    /// Something may have changed: the app came forward, or the partner did something.
    case refresh
    case opened
    case dismissed
    case back
    case lookCloser(beat: Int)
    /// Open a finished case from the casebook to read again.
    case reread(episode: Int)
    /// The player looks at the clue on the screen.
    case found
    case nameSuspect
    case choose(String)
    case confirmName
    case watchEnding
    /// The room took a write and answered with the pair's marks.
    case marked(Marks, at: Date)
    case markFailed
  }

  public enum Output: Equatable, Sendable {
    case fetch
    case mark(episode: String, kind: CaseMark.Kind, ref: String)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.unavailable, .enabled(let casebook, let side)):
      return (.loading(casebook, side), [.fetch])
    case (.unavailable, .disabled), (.unavailable, .fetched), (.unavailable, .refresh),
      (.unavailable, .opened), (.unavailable, .dismissed), (.unavailable, .back),
      (.unavailable, .lookCloser), (.unavailable, .reread), (.unavailable, .found),
      (.unavailable, .nameSuspect), (.unavailable, .choose), (.unavailable, .confirmName),
      (.unavailable, .watchEnding), (.unavailable, .marked), (.unavailable, .markFailed):
      return (state, [])

    case (.loading, .disabled), (.closed, .disabled), (.file, .disabled), (.clue, .disabled),
      (.naming, .disabled), (.ending, .disabled):
      return (.unavailable, [])
    case (.loading, .enabled), (.closed, .enabled), (.file, .enabled), (.clue, .enabled),
      (.naming, .enabled), (.ending, .enabled):
      return (state, [])

    case (.loading(let casebook, let side), .fetched(let marks, let now)):
      return (.closed(Book(casebook: casebook, side: side, now: now).read(marks, at: now)), [])
    case (.loading, .refresh):
      return (state, [.fetch])
    case (.loading, .opened), (.loading, .dismissed), (.loading, .back), (.loading, .lookCloser),
      (.loading, .reread),
      (.loading, .found), (.loading, .nameSuspect), (.loading, .choose), (.loading, .confirmName),
      (.loading, .watchEnding), (.loading, .marked), (.loading, .markFailed):
      return (state, [])

    case (.closed(let book), .fetched(let marks, let now)):
      return (.closed(book.read(marks, at: now)), [])
    case (.file(let book), .fetched(let marks, let now)):
      return (.file(book.read(marks, at: now)), [])
    case (.clue(let book, let beat, let sending), .fetched(let marks, let now)):
      return (.clue(book.read(marks, at: now), beat: beat, sending), [])
    case (.naming(let book, let choice, let sending), .fetched(let marks, let now)):
      return (.naming(book.read(marks, at: now), choice: choice, sending), [])
    case (.ending(let book, let sending), .fetched(let marks, let now)):
      return (.ending(book.read(marks, at: now), sending), [])

    case (.closed, .refresh), (.file, .refresh), (.clue, .refresh), (.naming, .refresh),
      (.ending, .refresh):
      return (state, [.fetch])

    case (.closed(let book), .opened):
      return (.file(book.viewing(nil)), [])
    case (.file, .opened), (.clue, .opened), (.naming, .opened), (.ending, .opened):
      return (state, [])

    case (.closed, .dismissed):
      return (state, [])
    case (.file(let book), .dismissed), (.clue(let book, _, _), .dismissed),
      (.naming(let book, _, _), .dismissed), (.ending(let book, _), .dismissed):
      return (.closed(book.viewing(nil)), [])

    case (.clue(let book, _, _), .back), (.naming(let book, _, _), .back),
      (.ending(let book, _), .back):
      return (.file(book.released()), [])
    case (.file(let book), .back):
      guard book.viewing != nil else { return (state, []) }
      return (.file(book.viewing(nil)), [])
    case (.closed, .back):
      return (state, [])

    case (.file(let book), .lookCloser(let beat)):
      guard book.shown != nil, book.progress.beats.indices.contains(beat),
        book.progress.beats[beat] != .notYet
      else {
        return (state, [])
      }
      return (.clue(book.holding(), beat: beat, .idle), [])
    case (.closed, .lookCloser), (.clue, .lookCloser), (.naming, .lookCloser),
      (.ending, .lookCloser):
      return (state, [])

    case (.file(let book), .reread(let episode)):
      guard book.season.told.contains(episode), episode != book.shown else { return (state, []) }
      return (.file(book.viewing(episode)), [])
    case (.closed, .reread), (.clue, .reread), (.naming, .reread), (.ending, .reread):
      return (state, [])

    case (.clue(let book, let beat, let sending), .found):
      guard sending != .sending, book.progress.beats[beat].isWaiting else { return (state, []) }
      return (
        .clue(book, beat: beat, .sending),
        [.mark(episode: book.episode.id, kind: .found, ref: book.episode.beats[beat].id)]
      )
    case (.closed, .found), (.file, .found), (.naming, .found), (.ending, .found):
      return (state, [])

    case (.file(let book), .nameSuspect):
      guard book.shown != nil else { return (state, []) }
      switch book.progress.stage {
      case .naming: return (.naming(book.holding(), choice: nil, .idle), [])
      case .clues, .named, .readyToTell, .told: return (state, [])
      }
    case (.closed, .nameSuspect), (.clue, .nameSuspect), (.naming, .nameSuspect),
      (.ending, .nameSuspect):
      return (state, [])

    case (.naming(let book, _, let sending), .choose(let id)):
      guard sending != .sending, book.episode.suspect(id) != nil else { return (state, []) }
      return (.naming(book, choice: id, .idle), [])
    case (.closed, .choose), (.file, .choose), (.clue, .choose), (.ending, .choose):
      return (state, [])

    case (.naming(let book, let choice?, let sending), .confirmName):
      guard sending != .sending, book.progress.stage == .naming else { return (state, []) }
      return (
        .naming(book, choice: choice, .sending),
        [.mark(episode: book.episode.id, kind: .named, ref: choice)]
      )
    case (.naming(_, nil, _), .confirmName), (.closed, .confirmName), (.file, .confirmName),
      (.clue, .confirmName), (.ending, .confirmName):
      return (state, [])

    case (.file(let book), .watchEnding):
      guard book.shown != nil else { return (state, []) }
      switch book.progress.stage {
      case .readyToTell:
        return (
          .ending(book.holding(), .sending),
          [.mark(episode: book.episode.id, kind: .found, ref: Episode.endingRef)]
        )
      case .told: return (.ending(book.holding(), .idle), [])
      case .clues, .naming, .named: return (state, [])
      }
    case (.closed, .watchEnding), (.clue, .watchEnding), (.naming, .watchEnding),
      (.ending, .watchEnding):
      return (state, [])

    case (.clue(let book, let beat, _), .marked(let marks, let now)):
      return (.clue(book.read(marks, at: now), beat: beat, .idle), [])
    case (.naming(let book, let choice, _), .marked(let marks, let now)):
      let next = book.read(marks, at: now)
      switch next.progress.stage {
      case .named, .readyToTell, .told: return (.file(next.released()), [])
      case .clues, .naming: return (.naming(next, choice: choice, .idle), [])
      }
    case (.ending(let book, _), .marked(let marks, let now)):
      return (.ending(book.read(marks, at: now), .idle), [])
    case (.file(let book), .marked(let marks, let now)):
      return (.file(book.read(marks, at: now)), [])
    case (.closed(let book), .marked(let marks, let now)):
      return (.closed(book.read(marks, at: now)), [])

    case (.clue(let book, let beat, _), .markFailed):
      return (.clue(book, beat: beat, .failed), [])
    case (.naming(let book, let choice, _), .markFailed):
      return (.naming(book, choice: choice, .failed), [])
    case (.ending(let book, _), .markFailed):
      return (.ending(book, .failed), [])
    case (.closed, .markFailed), (.file, .markFailed):
      return (state, [])
    }
  }
}
