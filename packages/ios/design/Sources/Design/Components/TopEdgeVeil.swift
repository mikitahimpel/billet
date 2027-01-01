import SwiftUI

/// What a tab root's content passes under at the top: blur that is strongest at the screen's edge and thins out
/// to nothing just below the shared header, with a light shade of the page's ground over it. The system's soft edge
/// stops above the header's lower half, so a line could still be read between its controls; its hard edge is an
/// opaque band with a line under it. This one runs past the header's bottom and has no edge of its own.
public enum TopEdgeMetrics {
  /// How far the veil runs on below the header, where the last of it fades out.
  public static let tail: CGFloat = Space.xl
  /// The ground's shade at the screen's top, at the header's middle, at its bottom, and at the end of the tail.
  static let shade: [Double] = [0.6, 0.45, 0.3, 0]
}

/// One blur layer: solid down to `solidTo` of the header's height, clear at `clearAt` points below the header.
/// Stacked, the thicker ones reaching less far, the blur is heaviest at the top and thins out under the header.
private struct BlurLayer: Hashable {
  let material: VeilMaterial
  let solidTo: CGFloat
  let clearAt: CGFloat

  static let all = [
    BlurLayer(material: .ultraThin, solidTo: 1, clearAt: TopEdgeMetrics.tail),
    BlurLayer(material: .thin, solidTo: 0.75, clearAt: TopEdgeMetrics.tail / 2),
    BlurLayer(material: .regular, solidTo: 0.5, clearAt: 0),
  ]
}

private enum VeilMaterial: Hashable {
  case ultraThin, thin, regular

  var style: Material {
    switch self {
    case .ultraThin: .ultraThinMaterial
    case .thin: .thinMaterial
    case .regular: .regularMaterial
    }
  }
}

struct TopEdgeVeil: View {
  /// The header's height from the screen's top: the content's top safe-area inset.
  let barHeight: CGFloat
  /// The light shade of the page's ground over the blur; a glass sheet has no ground to shade with.
  let shaded: Bool

  var body: some View {
    let height = barHeight + TopEdgeMetrics.tail
    ZStack(alignment: .top) {
      ForEach(BlurLayer.all, id: \.self) { layer in
        Rectangle()
          .fill(layer.material.style)
          .mask {
            LinearGradient(
              stops: maskStops(layer, height: height), startPoint: .top, endPoint: .bottom)
          }
      }
      if shaded {
        LinearGradient(stops: shadeStops(height: height), startPoint: .top, endPoint: .bottom)
      }
    }
    .frame(height: height, alignment: .top)
    .frame(maxWidth: .infinity)
  }

  private func maskStops(_ layer: BlurLayer, height: CGFloat) -> [Gradient.Stop] {
    guard height > 0 else { return [] }
    return [
      .init(color: .black, location: 0),
      .init(color: .black, location: barHeight * layer.solidTo / height),
      .init(color: .clear, location: (barHeight + layer.clearAt) / height),
    ]
  }

  private func shadeStops(height: CGFloat) -> [Gradient.Stop] {
    guard height > 0 else { return [] }
    let locations = [0, barHeight * 0.5 / height, barHeight / height, 1]
    return zip(TopEdgeMetrics.shade, locations).map { alpha, location in
      Gradient.Stop(color: Ink.screen.opacity(alpha), location: location)
    }
  }
}

/// Lays the veil over a scroll view under a bar, a tab root's shared header or a sheet's title bar, shown in step
/// with how far its content has gone under the bar: at rest nothing sits under it, so there is nothing to veil. The
/// bar is a safe-area bar or the navigation bar, so the scroll view's top inset is where it ends.
struct TopEdgeVeiling: ViewModifier {
  @Environment(\.softScrollEdges) private var soft
  @Environment(\.sheetGround) private var ground
  @State private var edge = ScrollTop()

  struct ScrollTop: Equatable {
    var inset: CGFloat = 0
    var under: CGFloat = 0
  }

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: ScrollTop.self) { geometry in
        ScrollTop(
          inset: geometry.contentInsets.top,
          under: geometry.contentOffset.y + geometry.contentInsets.top)
      } action: { _, top in
        edge = top
      }
      .overlay(alignment: .top) {
        if soft {
          TopEdgeVeil(barHeight: edge.inset, shaded: ground == .opaque)
            .ignoresSafeArea(edges: .top)
            .opacity(min(1, max(0, edge.under / TopEdgeMetrics.tail)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
  }
}
