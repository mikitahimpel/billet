import Foundation
import Transport
import Wire

/// Keeps the room's copy of the Cat nudges switch in step with this phone's. The switch is the
/// phone's; a change the server hasn't taken yet stays pending and goes again on the next return to
/// the app.
public struct CatNudgeSync: Sendable {
  public typealias Send = @Sendable (SetCatNudgesRequest) async throws(TransportError) -> Void

  let send: Send
  let isOn: @Sendable () -> Bool
  let isPending: @Sendable () -> Bool
  let setPending: @Sendable (Bool) -> Void

  public init(
    send: @escaping Send, isOn: @escaping @Sendable () -> Bool,
    isPending: @escaping @Sendable () -> Bool, setPending: @escaping @Sendable (Bool) -> Void
  ) {
    self.send = send
    self.isOn = isOn
    self.isPending = isPending
    self.setPending = setPending
  }

  /// The switch moved: the server hears it now, or on a later `resend`.
  public func changed() async {
    setPending(true)
    await resend()
  }

  /// Sends the switch while a change is pending.
  public func resend() async {
    guard isPending() else { return }
    do {
      try await send(SetCatNudgesRequest(on: isOn()))
      setPending(false)
    } catch {
      setPending(Self.keepsPending(error))
    }
  }

  /// Unpaired (404) it waits for a pair; any other answer would only come back the same.
  static func keepsPending(_ error: TransportError) -> Bool {
    if case .api(.notFound) = error { return true }
    return error.isWorthRetrying
  }
}
