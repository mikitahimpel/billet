import DecorInterface
import Foundation
import Testing
import simd

@testable import Billet

/// Her one body touches what she sits, stands and lies on, at every place she rests: posed by its clips, the lowest
/// point of its mesh (her soles, or her belly lying) drawn where the room draws it, against the surface there.
@MainActor
struct CatContactTests {
    /// How far she may float above a surface or sink into it, in the room: what shows at Home's closest zoom.
    private static let tolerance: Float = 0.001
    /// Her fur reaches a little under her mesh, so a sole drawn this far into a surface still looks to rest on it:
    /// her sit presses her hind paws 1.6 mm (model) in, a seat's measured top is up to 0.5 mm off its model.
    private static let sink: Float = 0.002

    /// A place she rests: where her origin stands, the top of what is under her (measured off its model by
    /// `tools/cat-motion/run.sh seats`, or the box drawn there), the room's lift and her scale.
    private struct Place {
        let name: String
        let origin: Float
        let surface: Float
        let lift: Float
        let scale: Float
    }

    private static var places: [Place] {
        let floor = DecorStage.floorY
        let home = Float(CatSeats.gap)
        let scale = DioramaScene.catScale
        let rested = HomeCatAnchors.bedSeat.y - HomeCatAnchors.bedNestle
        var all = [
            Place(name: "Home floor", origin: floor + home, surface: floor, lift: home, scale: scale),
            Place(name: "donut bed's dish", origin: rested, surface: floor + 0.0457, lift: home, scale: scale),
            Place(name: "window seat's cushion", origin: HomeCatAnchors.windowSeatTop.y, surface: floor + 0.285,
                  lift: home, scale: scale),
            Place(name: "cat tree's top", origin: HomeCatAnchors.treeTop.y, surface: floor + 0.378, lift: home,
                  scale: scale),
        ]
        let measured: [String: Float] = ["armchair": 0.1723, "armchair-round": 0.1627, "catbed": 0.0352, "box": 0.0205,
                                         "windowseat": 0.1424, "donutbed": 0.055, "tunnel": 0.2113]
        for (id, top) in measured.sorted(by: { $0.key < $1.key }) {
            guard let item = DecorItem.all.first(where: { $0.id == id }), let seat = CatSeats.seat(on: item) else {
                continue
            }
            all.append(Place(name: id, origin: floor + Float(seat), surface: floor + top, lift: home, scale: scale))
        }
        let bedroom = 0.5 * Float(0.162 / 0.152)
        all += [
            Place(name: "Bedroom floor", origin: floor, surface: floor, lift: 0, scale: bedroom),
            Place(name: "Bedroom bed", origin: floor + CityRoomScene.bedTopHeight, surface: floor + 0.19, lift: 0,
                  scale: bedroom),
            Place(name: "Bedroom cat bed", origin: floor + CityRoomScene.catBedTop, surface: floor + 0.045, lift: 0,
                  scale: bedroom),
        ]
        return all
    }

    /// The lowest point of her mesh, model space, posed by `bones`: each rest vertex moved by its skin rows' bones.
    private static func lowest(_ binding: SplatBinding, _ bones: [Pose]) -> Float {
        var low = Float.infinity
        for i in 0..<binding.vertexCount {
            let rest = SIMD3(binding.vertices[4 * i], binding.vertices[4 * i + 1], binding.vertices[4 * i + 2])
            var posed = SIMD3<Float>.zero
            for k in 0..<4 {
                let weight = Float(binding.vertexSkin[8 * i + 4 + k]) / 255
                guard weight > 0 else { continue }
                posed += weight * bones[Int(binding.vertexSkin[8 * i + k])].apply(rest)
            }
            low = min(low, posed.y)
        }
        return low
    }

    /// Her lowest point, model space, in each pose she rests in, and across every frame of the clips between them.
    private static func undersides() throws -> [(pose: String, low: ClosedRange<Float>)] {
        let binding = try #require(try CatRig.Files(named: "MochiOne", drawn: true, in: .main).binding)
        let rig = try CatRig.Files(named: "MochiOne", drawn: false, in: .main)
        let still = CatRig.Posture(tail: [], feet: [])
        var found: [(String, ClosedRange<Float>)] = []
        for pose in [CatOneBody.home, CatOneBody.stand, "loaf", "sleep"] {
            let body = try CatOneBody(CatOneBody.Files(body: rig, clips: try CatClip.all(of: "MochiOne", in: .main)))
            body.show(pose)
            body.update(1 / 30, look: still)
            let low = lowest(binding, body.bones)
            found.append((pose, low...low))
        }
        let routes = [(CatOneBody.home, CatOneBody.stand), (CatOneBody.stand, CatOneBody.home),
                      (CatOneBody.home, "sleep"), ("sleep", CatOneBody.stand)]
        for (from, to) in routes {
            let body = try CatOneBody(CatOneBody.Files(body: rig, clips: try CatClip.all(of: "MochiOne", in: .main)))
            body.show(from)
            body.update(1 / 30, look: still)
            body.go(to: to)
            var least = Float.infinity
            var most = -Float.infinity
            var frames = 0
            repeat {
                body.update(1 / 30, look: still)
                let low = lowest(binding, body.bones)
                least = min(least, low)
                most = max(most, low)
                frames += 1
            } while body.isPlaying && frames < 600
            found.append(("\(from) to \(to)", least...most))
        }
        return found
    }

    @Test func herOneBodyRestsOnEverySurfaceInEveryPose() throws {
        let undersides = try Self.undersides()
        var report: [String] = []
        for place in Self.places {
            for (pose, low) in undersides {
                // Her one body is drawn `lift` under her origin (`CatRoom.catLift`).
                let drawn = place.origin - place.lift
                let floats = drawn + low.upperBound * place.scale - place.surface
                let sinks = place.surface - (drawn + low.lowerBound * place.scale)
                report.append(String(format: "%@, %@: %+.1f to %+.1f mm", place.name, pose,
                                     -sinks * 1000, floats * 1000))
                #expect(floats <= Self.tolerance, "\(place.name), \(pose): floats \(floats * 1000) mm")
                #expect(sinks <= Self.sink, "\(place.name), \(pose): sinks \(sinks * 1000) mm")
            }
        }
        print(report.joined(separator: "\n"))
    }
}
