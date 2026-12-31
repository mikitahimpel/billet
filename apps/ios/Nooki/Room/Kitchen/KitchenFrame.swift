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

/// The kitchen's colours, the owner's scheme B: sage doors and oak wood on off-white walls and a pale stone
/// worktop, so the board, the food and the dishes on it stand apart from what they rest on.
enum KitchenTone {
    static let wood: UInt32 = 0xC8A97F
    static let woodDark: UInt32 = 0x9A7B58
    static let walnut: UInt32 = 0x5E4B3C
    static let sage: UInt32 = 0xA2B596
    static let sageDeep: UInt32 = 0x7F9474
    static let stone: UInt32 = 0xE7E4DE
    static let steel: UInt32 = 0xD6DEE4
    static let steelDark: UInt32 = 0x8E9AA4
    static let cream: UInt32 = 0xF7F5F0
    static let oat: UInt32 = 0xE6E2DA
    static let wall: UInt32 = 0xF4F2EE
    static let wallTop: UInt32 = 0xE4E1DB
    static let daylight: UInt32 = 0xF3F2EC
    static let coral: UInt32 = 0xD98C6E
    static let terracotta: UInt32 = 0xD8653F
    static let charcoal: UInt32 = 0x2B323A
    static let slate: UInt32 = 0x4A5560
    static let glass: UInt32 = 0xDCEBEE
    static let ember: UInt32 = 0xF2A65E
    static let honey: UInt32 = 0xF2C94C
}
