#if canImport(UIKit)
  import UIKit
  import Wire

  /// The system share sheet over the front window. `ShareLink` cannot say where the item went;
  /// this answers with the channel once something was shared, and not at all when the sheet is
  /// closed without sharing.
  @MainActor
  public enum InviteShareSheet {
    public static func present(
      _ text: String, shared: @escaping @MainActor (InviteChannel) -> Void
    ) {
      guard let front = frontController() else { return }
      let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      sheet.completionWithItemsHandler = { activity, completed, _, _ in
        guard completed else { return }
        let channel = InviteChannel(activityType: activity?.rawValue)
        Task { @MainActor in shared(channel) }
      }
      sheet.popoverPresentationController?.sourceView = front.view
      front.present(sheet, animated: true)
    }

    private static func frontController() -> UIViewController? {
      let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      var controller = scene?.keyWindow?.rootViewController
      while let presented = controller?.presentedViewController { controller = presented }
      return controller
    }
  }
#endif
