# Stickers in Messages

The Ourio app in Messages (`apps/ios/OurioStickers`, bundle `com.ourio.app.stickers`) offers the pair's own
drawings, both partners', as stickers for any chat. Tap one to put it in the message, or drag it onto a bubble.

## Where the drawings come from

`StickerDrawings` (`DrawInterface`) is `Drawings/stickers.json` in the app group: the newest 60 drawing notes, one per
note, newest first. `DrawingSync` adds to it from every page of notes it fetches and every drawing that arrives over
the room socket; the extension only reads it. It holds the compact strokes, not images, so the file stays small.

A phone that already holds a notes cursor from an earlier build starts with an empty list and fills as new drawings
arrive.

## How a sticker is made

`StickerImage` renders each drawing once into the extension's temporary folder as a 618 px PNG (206 pt at 3x,
Messages' largest sticker, well under its 500 KB cap). The strokes sit on a clear background, fitted and centred as
the widgets fit them (`DrawingCard.fitted`), and each line has a white rim under it so dark ink reads on a dark chat.
The system may clear that folder; a missing PNG is rendered again on the next open.

With no drawings the panel says so and points to Ourio.

## Icon

`iMessage App Icon` is cut from the app icon: the 4:3 sizes are its lower 1024x768, the square ones the whole icon.

## Release

The archive check (`scripts/testflight/check-archive.sh`) expects `OurioStickers.appex`. The TestFlight workflow signs
with `-allowProvisioningUpdates`, so the first archive should register the new bundle ID and its app group; if it
stops on a profile instead, add `com.ourio.app.stickers` with `group.com.ourio.app` in the developer portal.

Nothing leaves the phone that Messages does not send: a sticker goes to a chat only when the user puts it there.
