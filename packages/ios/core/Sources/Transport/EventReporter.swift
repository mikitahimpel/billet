import Foundation
import Wire

/// Where features count what people do, from the closed list in `docs/analytics.md`. Recording
/// returns at once; sending happens later, off the caller's path.
public struct EventReporter: Sendable {
  private let record: @MainActor @Sendable (ClientEvent) -> Void

  public init(_ record: @escaping @MainActor @Sendable (ClientEvent) -> Void) {
    self.record = record
  }

  @MainActor
  public func callAsFunction(_ event: ClientEvent) {
    record(event)
  }

  @MainActor
  public func callAsFunction(_ name: ClientEventName, detail: String? = nil, value: Int? = nil) {
    record(ClientEvent(name, detail: detail, value: value))
  }

  /// A feature module's event.
  @MainActor
  public func callAsFunction(_ name: EventName, detail: String? = nil, value: Int? = nil) {
    record(ClientEvent(name, detail: detail, value: value))
  }

  /// For builds without an account to report to, previews and tests that don't count.
  public static let none = EventReporter { _ in }
}

/// The phone's waiting events (docs/analytics.md#on-the-phone): at most ``capacity``, the oldest
/// dropped past that; sent ``ReportEventsRequest/maxEvents`` to a request a few seconds after the
/// last one was recorded and whenever ``flush()`` is called. Each event is given an id when it is
/// queued, so the server counts a batch sent again after a lost answer once. A request the server
/// refuses as malformed is dropped; any other failure keeps its events for the next flush.
@MainActor
public final class EventQueue {
  public static let capacity = 100

  public private(set) var pending: [ClientEvent]
  private let send: @Sendable ([ClientEvent]) async throws(TransportError) -> Void
  private let save: @MainActor ([ClientEvent]) -> Void
  private let delay: Duration
  private var sending = false
  private var scheduled: Task<Void, Never>?

  public init(
    saved: [ClientEvent], delay: Duration = .seconds(5),
    send: @escaping @Sendable ([ClientEvent]) async throws(TransportError) -> Void,
    save: @escaping @MainActor ([ClientEvent]) -> Void
  ) {
    let kept = saved.filter { $0.problem == nil }.suffix(Self.capacity)
    pending = kept.map(Self.identified)
    self.delay = delay
    self.send = send
    self.save = save
  }

  public var reporter: EventReporter {
    EventReporter { [weak self] event in self?.record(event) }
  }

  /// An event that breaks its name's rule is never kept, so no text or malformed id leaves the
  /// phone.
  public func record(_ event: ClientEvent) {
    guard event.problem == nil else { return }
    pending.append(Self.identified(event))
    let overflow = pending.count - Self.capacity
    if overflow > 0 { pending.removeFirst(overflow) }
    save(pending)
    guard scheduled == nil else { return }
    let delay = delay
    scheduled = Task { [weak self] in
      try? await Task.sleep(for: delay)
      self?.scheduled = nil
      await self?.flush()
    }
  }

  public func flush() async {
    guard !sending else { return }
    sending = true
    defer { sending = false }
    while let batch = nextBatch() {
      do throws(TransportError) {
        try await send(batch)
      } catch {
        guard Self.isRefusal(error) else { return }
      }
      remove(batch)
    }
  }

  /// Sign-out, or analytics switched off.
  public func forget() {
    scheduled?.cancel()
    scheduled = nil
    pending = []
    save(pending)
  }

  private func nextBatch() -> [ClientEvent]? {
    pending.isEmpty ? nil : Array(pending.prefix(ReportEventsRequest.maxEvents))
  }

  /// By id: while the batch was in flight, `record` may have trimmed some of it and added more.
  private func remove(_ batch: [ClientEvent]) {
    let sent = Set(batch.compactMap(\.id))
    pending.removeAll { event in event.id.map(sent.contains) ?? false }
    save(pending)
  }

  /// Saved by a build that gave no ids, or recorded by a feature.
  private static func identified(_ event: ClientEvent) -> ClientEvent {
    event.id == nil ? event.identified(UUID()) : event
  }

  private static func isRefusal(_ error: TransportError) -> Bool {
    switch error {
    case .api(.invalidRequest), .status(400): true
    case .network, .api, .status, .maintenance, .encoding, .decoding: false
    }
  }
}
