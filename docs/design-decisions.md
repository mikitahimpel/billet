# Design decisions

What the owner decided, reversed and rejected about how Ourio looks and moves, one line each. Read it
with [design-system.md](design-system.md) before any UI change. Don't undo a line without the owner,
and don't propose a rejected direction again without a reason the first attempt didn't have. Dates
are the owner's ruling or TestFlight (TF) feedback.

How a UI change is judged: on the phone-sized Simulator (iPhone 18 Pro Max and SE), against the
owner's screenshots, by eye. Green tests are not the check, and a Gallery reference drawn again is
not a fix.

## The character

- Quiet and warm: the room is the hero; the chrome around it is few, light and native. Hierarchy
  comes from size, weight and space, not from colour, gradients, glows or shadows (30 Dec 2026, TF 85).
- One anchor and one main action per screen (30 Dec 2026, TF 85).
- Native first: the system tab bar, sheets, segmented controls, scroll edge and dimming, drawn as
  Liquid Glass on iOS 26+. A custom control needs a reason a native one can't meet (30 Dec 2026).

## Pages and backgrounds

- No page darkener: no brown vignette, gradient, glow or bokeh behind a tab's content. The top and
  bottom edges use the system scroll edge effect (`scrollEdgeEffectStyle`) (30 Dec 2026, TF 85).
- Under the shared header a tab's content is never readable between its controls, and the top edge is a
  progressive blur with a light shade that thins out to nothing just below the header (chips included), with
  no visible line: `tabScrollEdges()` (31 Dec 2026, build 88). The system's soft edge stops above the header's
  lower half; its hard edge, a dense band with a line under it, is rejected (build 88).
  The same veil goes under a sheet's title bar, so a row never reads on beside Back (1 Jan 2027, walk before
  build 89).
- No shadows on content cards; shadows and translucency belong to floating and modal chrome only
  (30 Dec 2026, from memoxia's rules the owner pointed to).
- Cards on one screen share one surface; heavy opaque brown slabs are rejected (30 Dec 2026, TF 85,
  Us tab).

## Layout

- One side gutter, `Space.gutter`, on every element of a screen: top controls, room switch, banners,
  bottom buttons, tab bar, cards and sheets. A row never grows wider than its column and pushes a
  sheet past the screen (30 Dec 2026, TF 85, Coins sheet).
- A vertical scroll runs to the screen or sheet edge; margins are content margins, never padding
  that clips the scroll (30 Dec 2026, TF 85, Ourio Plus).
- Nothing floats in the middle of the room's floor. The Home bottom is one row in one system: no
  full-width banner over the tab bar, no lone buttons at random heights (30 Dec 2026, TF 85). The same on
  Moments: a note or a doodle comes from the tab bar's "+", and the wall card adds a photo only through its
  "+" tile (1 Jan 2027, walk before build 89).
- What the partner did while you were away ("Partner petted Mochi at 2:28") hangs under the World's header row
  under the cat's portrait, in the header's glass at a control's height, and goes back into it after a few
  seconds; never a lone dark capsule over the tab bar (1 Jan 2027, build 88).
- A page's blocks sit one gap apart (`Space.section`), the cards in a block `Space.item` apart, with one inset
  (`CardMetrics.padding`) for tiles and cards. A module card keeps two status lines' height whatever it says, so
  the tab never moves when its words arrive (design-system rule 20). A poster's title sits under its art,
  never on a plate over it (31 Dec 2026, TF 87, Us tab).
- A module card has one action: the whole card, one row of art (a clay tile, centred, no well around it),
  title, status and chevron, with no button of its own under the words. A game's sheet that opens on the game going on shows it as a `GameIntro`
  with its own picture and pins its action at the bottom; never a lone card with an emoji at the top of an empty
  sheet (31 Dec 2026, TF 88, Us tab and Tier lists).
- Panels that float over the room (Decorate) are the system glass with glass buttons, like the header; no dark
  slab with outlined buttons (31 Dec 2026, TF 87).
  Its confirm is the honey checkmark, never "Done"; Reset room waits in its `…` menu and asks first (31 Dec
  2026, walk before build 89).
- Two numbers side by side share one style and one baseline (30 Dec 2026, TF 85, Us header).

## Motion

- A sheet and its buttons arrive in one movement; buttons never animate on their own after the
  sheet (30 Dec 2026, TF 85; rule 5 of design-system.md).
- The World's rooms and Moments' Photos | Board are one glass capsule menu ("Living room ⌄"), never a segmented
  control; exactly one switch shows in every mode (Decorate included) and through every transition (31 Dec 2026,
  TF 87).
- Switching rooms, Moments' Board/Photos and Shop shelves: the tap answers at once, only the content
  changes, and the chrome around it never fades, blinks or jumps (30 Dec 2026, TF 85).
- The Home chrome never fades by itself while the cat moves (30 Dec 2026, TF 85).
- Switching tabs is instant (#1199, 30 Dec 2026).

## The cat

- Clean fur at every pose: no translucent fringe, halo, grey specks or dirty white on the chest,
  paws or tail, sitting or walking, on the phone's render path (30 Dec 2026, TF 85).
- She stands and moves like a cat: weight in the shoulders and hips, paws under the body, breathing,
  a living head, a soft tail curve, transitions without sliding paws. A stiff "table" stance or a
  statue pose is rejected (30 Dec 2026, TF 85).
- Her coat is who she is: no coat recolours for sale, in the Shop or in Plus. Outfits wait until the
  cat is remade.

## Kitchen

- The kitchen matches the living room: the same warm light, materials and palette, and a framing
  close enough to see the work surface. The flat, washed-out first version is rejected (30 Dec 2026,
  TF 85). It stays behind the `kitchen` flag until the owner likes it.
- The kitchen's palette is B, sage doors and oak, on off-white walls and a pale stone worktop. Its
  light is neutral daylight, not the room's warm cast: the dirty orange monochrome is rejected. The
  worktop, board, food and dishes contrast. Nothing is blurred by depth of field. Wood shows its
  grain, ceramic has a highlight, and the knife is steel (31 Dec 2026).
- Every step's frame (board, hob, plating, result) is clean, with nothing cut by its edge
  (31 Dec 2026). The board and the worktop are surfaces and may run past the frame; food, dishes and tools stay
  whole. The chop and plating are framed close and steep, and the served dish fills about 70% of the width
  (1 Jan 2027).
- The knife, the vegetables' textures, the finished dish and the result sheet are judged close up;
  a dish reads as what it is. Text never shows a placeholder for the partner's name (30 Dec 2026).
