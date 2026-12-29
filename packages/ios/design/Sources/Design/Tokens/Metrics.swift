import CoreGraphics

/// Concentric: a shape inset by `p` inside another takes the outer radius minus `p`.
/// `sheet` is drawn by iOS; `control` is for text fields, so they match the capsule buttons.
public enum Radius {
  public static let card: CGFloat = 28
  public static let sheet: CGFloat = card + Space.gutter
  public static let inner: CGFloat = card - CardMetrics.padding
  public static let control: CGFloat = Size.button / 2
}

public enum CardMetrics {
  public static let padding: CGFloat = Space.l
}

/// The scale is 4, 8, 12, 16, 24, 32; `xxs` sits only between a title and its line, and `gutter` is
/// the one screen edge. Layout code picks a gap by its role (`gutter`, `section`, `item`, `pageEdge`,
/// `CardMetrics.padding`); the steps are for gaps inside a component.
public enum Space {
  /// Between a title and the line under it.
  public static let xxs: CGFloat = 2
  public static let xs: CGFloat = 4
  public static let s: CGFloat = 8
  public static let m: CGFloat = 12
  public static let l: CGFloat = 16
  /// Role: the screen's side edge, the same on tabs, sheets, pages and their action slots.
  public static let gutter: CGFloat = 20
  /// Role: between two sections of a screen; a section header and its cards make one section.
  public static let section: CGFloat = 24
  public static let xl: CGFloat = 32

  /// Role: between the items of one section: cards in a list, a section header and its first card.
  public static let item: CGFloat = m
  /// Role: from the bar (title, header, chips) to the first section, and from the last to the end.
  public static let pageEdge: CGFloat = l
}

public enum Size {
  /// Also the smallest tap target.
  public static let control: CGFloat = 44
  public static let button: CGFloat = 52
  public static let cardMark: CGFloat = 44
  /// The badge of an `ActionTile`.
  public static let tileMark: CGFloat = 36
  public static let row: CGFloat = 54
  /// A price tag or pill button: shorter than `control`, which stays its tap area.
  public static let pill: CGFloat = 36
  /// A large round control: the choices under a deck, a step past the buttons' height.
  public static let roundLarge: CGFloat = button + Space.m
}
