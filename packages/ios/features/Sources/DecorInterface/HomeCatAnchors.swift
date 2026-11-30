/// Where the cat stands on the Home room's own furniture, in the room's frame (the floor's top at y 0.014) as
/// each piece stands at home; `PieceFrame` in the scene carries a point to where the player stood the piece.
/// Read off the pieces' models with `tools/cat-motion/run.sh tops <item>` and checked against her whole body
/// by `tools/cat-motion/sweep.sh`, which reads them from here as the scene does.
public enum HomeCatAnchors {
  /// The donut bed's middle on the floor.
  public static let bedCenter: SIMD3<Float> = [0.06, 0.014, -0.04]
  /// How far her seat in the donut bed is above the dish's floor. The dish inside the ring is 49 mm up and
  /// about 11 cm across, less than she is long standing (13 cm from hind to fore paws), so at the dish's floor
  /// every pose she stands in puts her paws 40 mm into the ring (90 mm up). Lifted 30 mm she stands with her
  /// paws on the ring's inner slope, only her tail lying into the ring, and sits and sleeps down inside it; any
  /// higher and she sits on top of the bed rather than in it.
  public static let bedLift: Float = 0.03
  /// Where she sits in the donut bed: over the dish, a little ahead of its middle.
  public static let bedSeat: SIMD3<Float> = bedCenter + [0, 0.05 + bedLift, 0.01]
  /// Her origin on the window seat: on its cushion, whose top is 285 mm above the floor's top, as high above it
  /// as she stands above the floor (9 mm), so her paws rest on it rather than in it.
  public static let windowSeatTop: SIMD3<Float> = [-0.38, 0.308, 0.01]
  /// Her origin on the cat tree's top platform.
  public static let treeTop: SIMD3<Float> = [0.36, 0.396, -0.36]
}
