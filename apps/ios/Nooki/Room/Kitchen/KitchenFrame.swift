import simd

/// Where a kitchen piece stands: its base's middle and its turn about y. A builder writes the piece in its own frame
/// (front toward +z, y up from its base, metres) and this puts each part in the batch's frame.
struct KitchenFrame {
    let origin: SIMD3<Float>
    let turn: simd_quatf

    init(at origin: SIMD3<Float>, yaw: Float = 0) {
        self.origin = origin
        turn = simd_quatf(angle: yaw, axis: [0, 1, 0])
    }

    private init(origin: SIMD3<Float>, turn: simd_quatf) {
        self.origin = origin
        self.turn = turn
    }

    func point(_ local: SIMD3<Float>) -> SIMD3<Float> { origin + turn.act(local) }

    func rotation(_ local: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])) -> simd_quatf { turn * local }

    /// A frame inside this one, for a part that is itself built from parts.
    func moved(_ local: SIMD3<Float>, yaw: Float = 0) -> KitchenFrame {
        KitchenFrame(origin: point(local), turn: turn * simd_quatf(angle: yaw, axis: [0, 1, 0]))
    }

    func tilted(_ local: simd_quatf) -> KitchenFrame { KitchenFrame(origin: origin, turn: turn * local) }
}

/// The kitchen's colours, the Living room's clay palette with the kitchen's own.
enum KitchenTone {
    static let wood: UInt32 = 0xC4946A
    static let woodDark: UInt32 = 0x8A5A3C
    static let walnut: UInt32 = 0x5B3A28
    static let sage: UInt32 = 0x9DB88A
    static let sageDeep: UInt32 = 0x7E9C6C
    static let steel: UInt32 = 0xD6DEE4
    static let steelDark: UInt32 = 0x8E9AA4
    static let cream: UInt32 = 0xFFF3E2
    static let oat: UInt32 = 0xE9DCC6
    static let coral: UInt32 = 0xE98A5B
    static let terracotta: UInt32 = 0xD8653F
    static let charcoal: UInt32 = 0x2B323A
    static let slate: UInt32 = 0x4A5560
    static let glass: UInt32 = 0xDCEBEE
    static let ember: UInt32 = 0xF2A65E
    static let honey: UInt32 = 0xF2C94C
}
