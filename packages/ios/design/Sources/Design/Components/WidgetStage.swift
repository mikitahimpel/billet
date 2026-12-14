import SwiftUI

/// The size of a widget in points: Apple's gallery sizes for a Pro Max.
public struct WidgetStageSize: Sendable {
  public let width: CGFloat
  public let height: CGFloat

  public static let small = WidgetStageSize(width: 170, height: 170)
  public static let medium = WidgetStageSize(width: 364, height: 170)
  public static let large = WidgetStageSize(width: 364, height: 382)
}

/// A widget as it sits on a screen: the widget's own view at its true point size, on a wallpaper, scaled down only
/// when the card holding it is narrower. Nothing is a picture, so it stays crisp at any size and in either appearance.
/// For a Home Screen widget; `LockScreenStage` is the Lock Screen's.
public struct WidgetStage<Widget: View>: View {
  let size: WidgetStageSize
  let widget: Widget

  public init(_ size: WidgetStageSize, @ViewBuilder widget: () -> Widget) {
    self.size = size
    self.widget = widget()
  }

  public var body: some View {
    ScaledStage(width: size.width, height: size.height) {
      widget
        .frame(width: size.width, height: size.height)
        .background(Ink.screen)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .allowsHitTesting(false)
    } wallpaper: {
      StageMetrics.homeWallpaper
    }
  }
}

/// The three Lock Screen widget shapes over a lock screen wallpaper and a clock, in the vibrant white the system
/// draws them in. A gauge in them should be drawn by hand: the system's has no look outside a widget.
public struct LockScreenStage<Circular: View, Rectangular: View, Inline: View>: View {
  let circular: Circular
  let rectangular: Rectangular
  let inline: Inline

  public init(
    @ViewBuilder circular: () -> Circular, @ViewBuilder rectangular: () -> Rectangular,
    @ViewBuilder inline: () -> Inline
  ) {
    self.circular = circular()
    self.rectangular = rectangular()
    self.inline = inline()
  }

  private typealias M = StageMetrics
  private static var width: CGFloat { M.circle + Space.s + M.rectangle.width }
  private static var height: CGFloat { M.circle + Space.s + M.inlineHeight }

  public var body: some View {
    ScaledStage(width: Self.width, height: Self.height, headerHeight: 64) {
      VStack(spacing: Space.s) {
        HStack(spacing: Space.s) {
          circular
            .frame(width: M.circle, height: M.circle)
            .background(.white.opacity(0.16), in: Circle())
          rectangular
            .frame(width: M.rectangle.width, height: M.rectangle.height)
            .background(
              .white.opacity(0.16),
              in: RoundedRectangle(cornerRadius: M.rectangleRadius, style: .continuous))
        }
        inline.frame(height: M.inlineHeight)
      }
      .foregroundStyle(.white)
      .environment(\.colorScheme, .dark)
      .allowsHitTesting(false)
    } wallpaper: {
      M.wallpaper
    } header: {
      Text("9:41")
        .font(.ourioNumber)
        .foregroundStyle(.white.opacity(0.9))
        .frame(height: 64)
    }
  }
}

enum StageMetrics {
  /// Apple's accessory sizes on a Pro Max: the circle, the rectangle and the line over the clock.
  static let circle: CGFloat = 76
  static let rectangle = CGSize(width: 172, height: 76)
  static let inlineHeight: CGFloat = 22
  /// The system's rectangular background is this round; a card's corner would eat the widget's words.
  static let rectangleRadius: CGFloat = 14
  /// One quiet warm tone: the stage says "Lock Screen" with the clock, not with a picture.
  static let wallpaper = Color(hex: 0x4A3A30)
  /// The Home Screen's: a flat caramel, between the widget's dark and light faces so either stands off it.
  static let homeWallpaper = Color(hex: 0xA8805F)
}

/// Lays `content` at its true size on a wallpaper and scales the pair down to the width it is given.
private struct ScaledStage<Content: View, Wallpaper: View, Header: View>: View {
  let width: CGFloat
  let height: CGFloat
  let headerHeight: CGFloat
  let content: Content
  let wallpaper: Wallpaper
  let header: Header

  init(
    width: CGFloat, height: CGFloat, headerHeight: CGFloat = 0,
    @ViewBuilder content: () -> Content, @ViewBuilder wallpaper: () -> Wallpaper,
    @ViewBuilder header: () -> Header
  ) {
    self.width = width
    self.height = height
    self.headerHeight = headerHeight
    self.content = content()
    self.wallpaper = wallpaper()
    self.header = header()
  }

  private let inset = Space.l

  var body: some View {
    Color.clear
      .frame(maxWidth: .infinity)
      .aspectRatio((width + inset * 2) / (headerHeight + height + inset * 2), contentMode: .fit)
      .overlay {
        GeometryReader { geo in
          let scale = geo.size.width / (width + inset * 2)
          ZStack {
            wallpaper
            VStack(spacing: 0) {
              header
              content.frame(width: width, height: height)
            }
            .frame(width: width, height: headerHeight + height)
            .scaleEffect(scale)
          }
          .frame(width: geo.size.width, height: geo.size.height)
        }
      }
      .corners(.inner)
  }
}

extension ScaledStage where Header == EmptyView {
  init(
    width: CGFloat, height: CGFloat, @ViewBuilder content: () -> Content,
    @ViewBuilder wallpaper: () -> Wallpaper
  ) {
    self.init(
      width: width, height: height, content: content, wallpaper: wallpaper, header: { EmptyView() })
  }
}
