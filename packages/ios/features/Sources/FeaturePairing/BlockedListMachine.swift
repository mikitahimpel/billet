import BilletKit
import Foundation
import Observation
import Transport
import Wire

/// The people this account blocked, and lifting a block. One unblock at a time: the list waits for its answer.
public enum BlockedListMachine: Machine {
  public enum State: Equatable, Sendable {
    case loading
    /// `unblocking` is the person whose unblock is out; `failed` says the last one didn't go through.
    case loaded([BlockedPerson], unblocking: UserId?, failed: Bool)
    /// Offline or the server is down; `retried` tries again.
    case unavailable
  }

  public enum Event: Equatable, Sendable {
    case appeared
    case retried
    case listed([BlockedPerson])
    case listFailed
    case unblockTapped(UserId)
    case unblocked(UserId)
    case unblockFailed(UserId)
  }

  public enum Output: Equatable, Sendable {
    case list
    case unblock(UserId)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.loading, .appeared), (.unavailable, .retried):
      return (.loading, [.list])
    case (.loading, .listed(let people)):
      return (.loaded(people, unblocking: nil, failed: false), [])
    case (.loading, .listFailed):
      return (.unavailable, [])
    case (.loaded(let people, nil, _), .unblockTapped(let person))
    where people.contains { $0.userId == person }:
      return (.loaded(people, unblocking: person, failed: false), [.unblock(person)])
    case (.loaded(let people, let out?, _), .unblocked(let person)) where out == person:
      return (.loaded(people.filter { $0.userId != person }, unblocking: nil, failed: false), [])
    case (.loaded(let people, let out?, _), .unblockFailed(let person)) where out == person:
      return (.loaded(people, unblocking: nil, failed: true), [])
    case (.loading, _), (.loaded, _), (.unavailable, _):
      return (state, [])
    }
  }

  static func run(_ output: Output, api: APIClient) async -> Event {
    switch output {
    case .list:
      do {
        return .listed(try await api.listBlocked().blocked)
      } catch {
        return .listFailed
      }
    case .unblock(let person):
      do {
        try await api.unblock(person)
        return .unblocked(person)
      } catch {
        return .unblockFailed(person)
      }
    }
  }
}

/// Runs ``BlockedListMachine`` against the backend.
@MainActor
@Observable
public final class BlockedListModel {
  private let store: Store<BlockedListMachine>

  public var state: BlockedListMachine.State { store.state }

  public init(api: APIClient) {
    store = Store<BlockedListMachine>(initial: .loading) { output in
      await BlockedListMachine.run(output, api: api)
    }
  }

  public func appeared() { store.send(.appeared) }
  public func retry() { store.send(.retried) }
  public func unblock(_ person: UserId) { store.send(.unblockTapped(person)) }
  public func settled() async { await store.settled() }
}
