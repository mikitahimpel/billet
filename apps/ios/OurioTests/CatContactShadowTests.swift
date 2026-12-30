import DecorInterface
import Testing

@testable import Billet

/// The patch under her splats lies on what she stands on, a rug's top over the floor, a seat's surface on it, and in a
/// jump on the surface below her, smaller and fainter the higher she is.
struct CatContactShadowTests {
    private static let floorTop: Float = 0.014
    private static let gap = Float(CatSeats.gap)
    private static let rug = FlatSurface(x: 0, z: 0, halfWidth: 0.2, halfDepth: 0.15, yaw: 0, top: 0.022)

    @Test func onTheFloorItLiesOnTheFloorAtFullStrength() {
        let origin = Self.floorTop + Self.gap
        let p = CatContactShadow.placement(at: [0.4, origin, 0.4], ground: origin, standing: Self.gap, flats: [Self.rug])
        #expect(abs(p.y - (Self.floorTop + CatContactShadow.lift)) < 1e-6)
        #expect(p.spread == 1)
        #expect(p.opacity == CatContactShadow.opacity)
    }

    @Test func onARugItLiesOnTheRugsTop() {
        let origin = Self.floorTop + Self.gap
        let p = CatContactShadow.placement(at: [0.05, origin, 0], ground: origin, standing: Self.gap, flats: [Self.rug])
        #expect(abs(p.y - (0.022 + CatContactShadow.lift)) < 1e-6)
        #expect(p.spread == 1)
    }

    @Test func onASeatItLiesOnTheSeatsSurfaceOverTheRug() {
        let surface: Float = 0.3
        let origin = surface + Self.gap
        let p = CatContactShadow.placement(at: [0.05, origin, 0], ground: origin, standing: Self.gap, flats: [Self.rug])
        #expect(abs(p.y - (surface + CatContactShadow.lift)) < 1e-6)
        #expect(p.opacity == CatContactShadow.opacity)
    }

    @Test func inAJumpItStaysBelowHerAndShrinksAndFadesWithHerHeight() {
        let ground = Self.floorTop + Self.gap
        var last = CatContactShadow.placement(at: [0.4, ground, 0.4], ground: ground, standing: Self.gap, flats: [])
        for rise in stride(from: Float(0.02), through: 0.2, by: 0.02) {
            let p = CatContactShadow.placement(at: [0.4, ground + rise, 0.4], ground: ground, standing: Self.gap, flats: [])
            #expect(abs(p.y - last.y) < 1e-6)
            #expect(p.spread <= last.spread && p.opacity <= last.opacity)
            #expect(p.spread >= CatContactShadow.farSpread)
            #expect(p.opacity >= CatContactShadow.opacity * CatContactShadow.farOpacity - 1e-6)
            last = p
        }
        #expect(last.spread == CatContactShadow.farSpread)
    }
}
