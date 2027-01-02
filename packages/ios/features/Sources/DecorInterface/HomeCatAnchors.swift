/// Where the cat stands on the Home room's own furniture, in the room's frame (the floor's top at y 0.014) as
/// each piece stands at home; `PieceFrame` in the scene carries a point to where the player stood the piece.
/// Read off the pieces' models with `tools/cat-motion/run.sh tops <item>` and checked against her whole body
/// by `tools/cat-motion/sweep.sh`, which reads them from here as the scene does.
public enum HomeCatAnchors {
  /// The donut bed's middle on the floor.
  public static let bedCenter: SIMD3<Float> = [0.06, 0.014, -0.04]
  /// How far her seat in the donut bed is above the dish's floor. The dish inside the ring is 45.7 mm up and
  /// about 11 cm across, less than she is long standing (13 cm from hind to fore paws), so at the dish's floor
  /// every pose she stands in puts her paws 40 mm into the ring (90 mm up). Lifted 30 mm she stands with her
  /// paws on the ring's inner slope, only her tail lying into the ring. Her sitting and lying bodies do not
  /// stay up there, level with the ring's top: they settle down onto the dish (`bedNestle`).
  public static let bedLift: Float = 0.03
  /// Where she stands in the donut bed: over the dish, a little ahead of its middle.
  public static let bedSeat: SIMD3<Float> = bedCenter + [0, 0.05 + bedLift, 0.01]
  /// The dish's floor inside the ring, above the floor's top (`tools/cat-motion/run.sh tops base-donutbed`).
  public static let bedDish: Float = 0.0457
  /// How far her sitting and lying bodies settle below `bedSeat` once she rests: down onto the dish, her origin
  /// `CatSeats.gap` above it as on any surface, so she sits in the bed and not on its ring.
  public static let bedNestle: Float = bedSeat.y - (bedCenter.y + bedDish + Float(CatSeats.gap))
  /// Her origin on the window seat: on its cushion, whose top is 285 mm above the floor's top, as high above it
  /// as she stands above the floor (9 mm), so her paws rest on it rather than in it. Back along the cushion's
  /// length, where she lies along it (`windowSeatTurn`): in its middle facing the room her fore paws hung over its
  /// front edge by 3 cm sitting and 6-7 cm lying.
  public static let windowSeatTop: SIMD3<Float> = [-0.35, 0.308, -0.05]
  /// Her heading on the window seat against the room's way (`0.75 + π`): along the cushion, three quarters to the
  /// room camera.
  public static let windowSeatTurn: Float = -0.79
  /// Her origin on the cat tree's top platform: its pad's top is 378 mm above the floor's top, and she stands as
  /// high above it as above the floor (9 mm).
  public static let treeTop: SIMD3<Float> = [0.36, 0.401, -0.36]
}
