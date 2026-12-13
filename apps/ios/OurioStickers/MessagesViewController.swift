import Design
import DrawInterface
import Messages
import SwiftUI
import UIKit

/// The Ourio app in Messages: the pair's drawings, both partners', as stickers to drop into any chat.
final class MessagesViewController: MSMessagesAppViewController {
    private var shown: UIViewController?

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        show(StickerDrawings.load())
    }

    private func show(_ drawings: StickerDrawings) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Stickers")
        let stickers = drawings.entries.compactMap { entry -> MSSticker? in
            guard let file = StickerImage.file(for: entry, in: folder) else { return nil }
            return try? MSSticker(contentsOfFileURL: file, localizedDescription: "Drawing")
        }
        let next: UIViewController =
            stickers.isEmpty ? UIHostingController(rootView: NoDrawings()) : StickerBrowser(stickers: stickers)
        replaceShown(with: next)
    }

    private func replaceShown(with next: UIViewController) {
        shown?.willMove(toParent: nil)
        shown?.view.removeFromSuperview()
        shown?.removeFromParent()
        addChild(next)
        next.view.frame = view.bounds
        next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(next.view)
        next.didMove(toParent: self)
        shown = next
    }
}

private final class StickerBrowser: MSStickerBrowserViewController {
    private let stickers: [MSSticker]

    init(stickers: [MSSticker]) {
        self.stickers = stickers
        super.init(stickerSize: .regular)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int {
        stickers.count
    }

    override func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker {
        stickers[index]
    }
}

private struct NoDrawings: View {
    var body: some View {
        VStack(spacing: Space.s) {
            Text("No drawings yet")
                .font(.ourioHeadline)
            Text("Draw something in Ourio, and every drawing you two send shows up here as a sticker.")
                .font(.ourioBody)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
