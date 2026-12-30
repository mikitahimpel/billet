import Foundation
import RoomInterface

extension CatRig.Files {
    nonisolated private init(rig: RigFile, splat: SplatLoader.File?, skin: [UInt8]?, binding: SplatBinding?) {
        self.rig = rig
        self.splat = splat
        self.skin = skin
        self.binding = binding
    }

    /// The same cat with her least important splats left out, and the rest a little larger to cover for them. Her head
    /// and her body each lose the same share; the splats riding no triangle (collar, bell) are all kept at their size.
    /// The files on disk, and so their checksums and the coats cut from them, stay whole.
    nonisolated func reduced(to detail: SplatDetail) -> Self {
        guard detail != .full, let splat, let skin, splat.count > 0 else { return self }
        let importance = (0..<splat.count).map { i in
            SplatPruning.importance(
                logitOpacity: splat.still[8 * i + 3],
                logScales: [splat.still[8 * i], splat.still[8 * i + 1], splat.still[8 * i + 2]])
        }
        let parts = splatParts(count: splat.count, skin: skin)
        let kept = SplatPruning.survivors(importance: importance, keeping: detail.keep, parts: parts)
        let boost = SplatPruning.logScaleBoost(keeping: detail.keep)
        let boosts = kept.map { parts[$0] == nil ? Float(0) : boost }
        var moving = [Float](), still = [Float](), skinned = [UInt8]()
        moving.reserveCapacity(8 * kept.count)
        still.reserveCapacity(8 * kept.count)
        skinned.reserveCapacity(8 * kept.count)
        for (i, boost) in zip(kept, boosts) {
            moving.append(contentsOf: splat.moving[8 * i..<8 * i + 8])
            var s = Array(splat.still[8 * i..<8 * i + 8])
            for k in 0..<3 { s[k] += boost }
            still.append(contentsOf: s)
            skinned.append(contentsOf: skin[8 * i..<8 * i + 8])
        }
        let file = SplatLoader.File(name: splat.name, count: kept.count, moving: moving, still: still)
        return Self(rig: rig, splat: file, skin: skinned, binding: binding?.keeping(kept, logScaleBoosts: boosts))
    }

    /// The part each splat is cut with: 1 where its strongest bone is the head or one below it (ears, lids), 0 for the
    /// rest of the body, nil for those off the mesh, which are never cut. `skin` holds per splat four bone indices,
    /// then four weights.
    nonisolated private func splatParts(count: Int, skin: [UInt8]) -> [Int?] {
        let headPart = 1, bodyPart = 0
        let names = rig.bones.map(\.name)
        let headName = rig.roles?["head"] ?? "head"
        var inHead = names.map { $0 == headName }
        // Parents may come after their children in the file; one sweep per bone reaches the deepest.
        for _ in names {
            for (b, bone) in rig.bones.enumerated() {
                if let parent = bone.parent, let p = names.firstIndex(of: parent), inHead[p] { inHead[b] = true }
            }
        }
        return (0..<count).map { i in
            if binding?.isUnbound(i) == true { return nil }
            let weights = skin[8 * i + 4..<8 * i + 8]
            guard let strongest = weights.indices.max(by: { weights[$0] < weights[$1] }) else { return bodyPart }
            let bone = Int(skin[strongest - 4])
            return bone < inHead.count && inHead[bone] ? headPart : bodyPart
        }
    }
}

extension SplatDetail {
    /// How much of her to draw, read when she loads: what Labs asks for, and the tier Labs forces or else the phone's heat and
    /// Low Power Mode at that moment. The most reduced wins.
    nonisolated static func chosen(
        defaults: UserDefaults = .standard, info: ProcessInfo = .processInfo
    ) -> SplatDetail {
        #if DEBUG || LABS_YES
        let lab = PerfLabMachine.State.saved(in: defaults)
        #else
        let lab = PerfLabMachine.State.shipped
        #endif
        let tier = lab.forcedTier?.plan.splatDetail ?? RoomConditions(info).wanted.plan.splatDetail
        return max(lab.isOn(.splatLean) ? SplatDetail.balanced : .full, tier)
    }
}

extension RoomConditions {
    nonisolated init(_ info: ProcessInfo) {
        let heat: Heat =
            switch info.thermalState {
            case .nominal: .nominal
            case .fair: .fair
            case .serious: .serious
            case .critical: .critical
            @unknown default: .nominal
            }
        self.init(heat: heat, lowPower: info.isLowPowerModeEnabled)
    }
}
