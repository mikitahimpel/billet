import KitchenInterface
import simd

/// Every food in each of its looks as clay geometry, its base's middle at the frame's origin. One shape per food, and
/// its state picks the cut, the colour and the plate: raw is whole, chopped is cut, cooked is browned, burnt is
/// charred, plated sits on a plate.
enum KitchenFoodMesh {
    typealias Tone = KitchenTone

    /// A food's colours: its skin, its inside once cut, cooked and burnt.
    struct Palette {
        let skin: UInt32
        let inside: UInt32
        let cooked: UInt32
        let burnt: UInt32
    }

    static func palette(_ food: Food) -> Palette {
        switch food {
        case .tomato: Palette(skin: 0xE04F3A, inside: 0xF27B5E, cooked: 0xB93A2A, burnt: 0x4A2622)
        case .cucumber: Palette(skin: 0x5F8A46, inside: 0xDDEBB4, cooked: 0xC8C27A, burnt: 0x3E3A24)
        case .carrot: Palette(skin: 0xF08A3C, inside: 0xF7A65A, cooked: 0xE07428, burnt: 0x4A2C1C)
        case .potato: Palette(skin: 0xC99A62, inside: 0xF3E2B0, cooked: 0xE8B25A, burnt: 0x3E2A1E)
        case .strawberry: Palette(skin: 0xE5484D, inside: 0xF59A9A, cooked: 0xB02A3A, burnt: 0x40201E)
        case .banana: Palette(skin: 0xF2D45C, inside: 0xF7EBC0, cooked: 0xDDA24A, burnt: 0x3E2A1A)
        case .bread: Palette(skin: 0xC98A4A, inside: 0xF3DDB0, cooked: 0xD99A50, burnt: 0x3A281C)
        case .cheese: Palette(skin: 0xF2C94C, inside: 0xF7DA78, cooked: 0xF0B84A, burnt: 0x5A3A1E)
        case .egg: Palette(skin: 0xF6EEDF, inside: 0xFFFBF2, cooked: 0xFFF8EC, burnt: 0x6A4A2A)
        case .fish: Palette(skin: 0x9FB4C4, inside: 0xF2A08A, cooked: 0xE6AE74, burnt: 0x3E2C22)
        case .batter: Palette(skin: 0xF4E2B0, inside: 0xF7EAC4, cooked: 0xDB9E52, burnt: 0x3A2A1E)
        case .dough: Palette(skin: 0xEBCB98, inside: 0xEBCB98, cooked: 0xD8A060, burnt: 0x3E2A1C)
        }
    }

    static let leaf: UInt32 = 0x6F8A4E
    static let leafLight: UInt32 = 0x93A86A
    static let chocolate: UInt32 = 0x5A3426
    static let yolk: UInt32 = 0xF7B83A

    static func add(_ food: Food, _ state: FoodState, to b: inout MeshBatch, in f: KitchenFrame) {
        switch state {
        case .raw: raw(food, &b, f)
        case .chopped: chopped(food, &b, f)
        case .cooked: cooked(food, burnt: false, &b, f)
        case .burnt: cooked(food, burnt: true, &b, f)
        case .plated:
            KitchenProps.add(.plate, to: &b, in: f)
            onPlate(food, &b, f.moved([0, 0.003, 0]))
        }
    }

    /// The look a food has on the plate: cut when it is eaten raw, cooked when it is cooked.
    private static func onPlate(_ food: Food, _ b: inout MeshBatch, _ f: KitchenFrame) {
        switch food {
        case .tomato, .cucumber, .strawberry, .banana, .cheese: chopped(food, &b, f)
        case .carrot, .potato, .bread, .egg, .fish, .batter, .dough: cooked(food, burnt: false, &b, f)
        }
    }

    // MARK: Raw

    private static func raw(_ food: Food, _ b: inout MeshBatch, _ f: KitchenFrame) {
        let p = palette(food)
        switch food {
        case .tomato:
            b.sphere(radius: 1, at: f.point([0, 0.016, 0]), scale: [0.02, 0.016, 0.02], rotation: f.rotation(), p.skin,
                     roughness: 0.3)
            calyx(&b, f.moved([0, 0.031, 0]))
        case .cucumber:
            b.cylinder(height: 0.07, radius: 0.011, at: f.point([0, 0.011, 0]), rotation: f.rotation(.z(.pi / 2)), p.skin,
                       roughness: 0.45)
            for side: Float in [-1, 1] {
                b.sphere(radius: 0.011, at: f.point([side * 0.035, 0.011, 0]), scale: [0.5, 1, 1], p.skin, roughness: 0.45)
            }
            for x: Float in [-0.02, 0, 0.02] {
                b.sphere(radius: 0.0015, at: f.point([x, 0.022, 0.002]), 0x8FB46A, roughness: 0.5)
            }
        case .carrot:
            b.lathe([[0, -0.05], [0.004, -0.044], [0.009, -0.02], [0.011, 0], [0.008, 0.004], [0, 0.005]],
                    at: f.point([0.02, 0.011, 0]), rotation: f.rotation(.z(.pi / 2)), p.skin, roughness: 0.55, sides: 12)
            for i in 0..<3 {
                b.box([0.016, 0.003, 0.004], at: f.point([0.032 + 0.006, 0.013 + Float(i - 1) * 0.004, 0]),
                      rotation: f.rotation(.z(Float(i - 1) * 0.4)), leaf, roughness: 0.7)
            }
        case .potato:
            b.sphere(radius: 1, at: f.point([0, 0.014, 0]), scale: [0.026, 0.015, 0.019], rotation: f.rotation(.y(0.4)),
                     p.skin, roughness: 0.8)
            b.sphere(radius: 0.008, at: f.point([0.012, 0.018, 0.006]), p.skin, roughness: 0.8)
            for spot in [SIMD3<Float>(-0.01, 0.026, 0.004), [0.006, 0.027, -0.006], [0.018, 0.022, 0.01]] {
                b.sphere(radius: 0.0016, at: f.point(spot), 0x8E6A42, roughness: 0.9)
            }
        case .strawberry:
            berry(&b, f, tone: p.skin)
        case .banana:
            for i in 0..<9 {
                let t = Float(i) / 8 - 0.5
                let x = t * 0.08
                let y = 0.01 + t * t * 0.05
                let r = 0.0095 * (1 - abs(t) * 0.7)
                b.sphere(radius: r, at: f.point([x, y, 0]), scale: [1.6, 1, 1], p.skin, roughness: 0.45)
            }
            b.cylinder(height: 0.008, radius: 0.0025, at: f.point([0.043, 0.026, 0]), rotation: f.rotation(.z(-0.6)),
                       0x6A5A2A, roughness: 0.7, sides: 8)
        case .bread:
            b.box([0.07, 0.022, 0.04], at: f.point([0, 0.011, 0]), rotation: f.rotation(), p.skin, roughness: 0.7)
            b.sphere(radius: 1, at: f.point([0, 0.022, 0]), scale: [0.036, 0.016, 0.021], rotation: f.rotation(), p.skin,
                     roughness: 0.7)
            // Score marks sunk into the dome's top.
            for x: Float in [-0.018, 0, 0.018] {
                let top = 0.022 + 0.016 * (1 - (x / 0.036) * (x / 0.036)).squareRoot()
                b.sphere(radius: 1, at: f.point([x, top - 0.0012, 0]), scale: [0.003, 0.0016, 0.012],
                         rotation: f.rotation(.y(0.5)), 0xE8C08A, roughness: 0.8)
            }
        case .cheese:
            wedge(&b, f, size: [0.05, 0.026, 0.04], tone: p.skin)
        case .egg:
            b.lathe([[0, 0], [0.008, 0.002], [0.012, 0.01], [0.012, 0.018], [0.009, 0.026], [0.005, 0.03], [0, 0.031]],
                    at: f.point(.zero), rotation: f.rotation(), p.skin, roughness: 0.4, sides: 16)
        case .fish:
            fish(&b, f, body: p.skin, belly: 0xE4ECF0)
        case .batter:
            KitchenProps.add(.bowl, to: &b, in: f)
            b.cylinder(height: 0.002, radius: KitchenProps.bowlRadius * 0.86,
                       at: f.point([0, KitchenProps.bowlHeight * 0.72, 0]), rotation: f.rotation(), p.skin, roughness: 0.6)
            // Lumps of flour not yet whisked in.
            for (x, z) in [(-0.012, 0.01), (0.014, -0.006), (0.004, 0.018), (-0.016, -0.014), (0.02, 0.012)] as [(Float, Float)] {
                b.sphere(radius: 0.004, at: f.point([x, KitchenProps.bowlHeight * 0.74, z]), scale: [1, 0.6, 1],
                         0xFBF3DC, roughness: 0.9)
            }
        case .dough:
            b.sphere(radius: 1, at: f.point([0, 0.016, 0]), scale: [0.03, 0.018, 0.028], rotation: f.rotation(), p.skin,
                     roughness: 0.85)
            chips(&b, f, over: 0.026, count: 7, radius: 0.022, size: 0.003)
        }
    }

    // MARK: Chopped

    private static func chopped(_ food: Food, _ b: inout MeshBatch, _ f: KitchenFrame) {
        let p = palette(food)
        switch food {
        case .tomato:
            for i in 0..<5 {
                let yaw = Float(i) / 5 * 2 * .pi
                let w = f.moved([cos(yaw) * 0.016, 0, sin(yaw) * 0.016], yaw: -yaw)
                halfDome(&b, w, radius: 0.012, height: 0.01, skin: p.skin, cut: p.inside)
                for s: Float in [-0.004, 0.004] {
                    b.sphere(radius: 0.0016, at: w.point([s, 0.004, 0.0006]), 0xF7D27A, roughness: 0.4)
                }
            }
        case .cucumber:
            coins(&b, f, radius: 0.011, thickness: 0.004, rim: p.skin, face: p.inside, count: 6, spread: 0.02)
        case .carrot:
            coins(&b, f, radius: 0.008, thickness: 0.004, rim: p.skin, face: p.inside, count: 7, spread: 0.018)
        case .potato:
            cubes(&b, f, tone: p.inside, size: 0.011, count: 7)
        case .strawberry:
            for i in 0..<4 {
                let yaw = Float(i) / 4 * 2 * .pi + 0.3
                let w = f.moved([cos(yaw) * 0.014, 0, sin(yaw) * 0.014], yaw: -yaw)
                halfDome(&b, w, radius: 0.01, height: 0.012, skin: p.skin, cut: p.inside)
            }
        case .banana:
            coins(&b, f, radius: 0.009, thickness: 0.004, rim: 0xEBD48A, face: p.inside, count: 7, spread: 0.02)
        case .bread:
            for i in 0..<3 {
                slice(&b, f.moved([Float(i - 1) * 0.022, 0, 0], yaw: 0.1 * Float(i - 1)), crust: p.skin, crumb: p.inside)
            }
        case .cheese:
            cubes(&b, f, tone: p.skin, size: 0.01, count: 6)
        case .egg:
            // Cracked: the white spread raw and the yolk standing.
            b.sphere(radius: 1, at: f.point([0, 0.001, 0]), scale: [0.028, 0.003, 0.024], rotation: f.rotation(),
                     0xF4F1E6, roughness: 0.15)
            b.sphere(radius: 1, at: f.point([0.003, 0.004, -0.002]), scale: [0.011, 0.007, 0.011], rotation: f.rotation(),
                     yolk, roughness: 0.2)
        case .fish:
            for i in 0..<2 {
                fillet(&b, f.moved([0, 0, Float(i) * 0.03 - 0.015], yaw: 0.15), tone: p.inside, grill: false)
            }
        case .batter:
            KitchenProps.add(.bowl, to: &b, in: f)
            let top = KitchenProps.bowlHeight * 0.74
            b.cylinder(height: 0.002, radius: KitchenProps.bowlRadius * 0.88, at: f.point([0, top, 0]),
                       rotation: f.rotation(), p.inside, roughness: 0.35)
            b.torus(radius: 0.014, tube: 0.0014, at: f.point([0, top + 0.001, 0]), rotation: f.rotation(),
                    scale: [1, 0.4, 1], 0xEFD9A0, roughness: 0.35, sides: 18, segments: 4)
        case .dough:
            KitchenProps.add(.tray, to: &b, in: f)
            for x: Float in [-0.04, 0, 0.04] {
                for z: Float in [-0.024, 0.024] {
                    b.sphere(radius: 1, at: f.point([x, 0.011, z]), scale: [0.012, 0.008, 0.012], p.skin,
                             roughness: 0.85)
                    chips(&b, f.moved([x, 0, z]), over: 0.016, count: 3, radius: 0.008, size: 0.002)
                }
            }
        }
    }

    // MARK: Cooked and burnt

    private static func cooked(_ food: Food, burnt: Bool, _ b: inout MeshBatch, _ f: KitchenFrame) {
        let p = palette(food)
        let tone = burnt ? p.burnt : p.cooked
        let char: UInt32 = burnt ? 0x221814 : 0xA8643A
        switch food {
        case .tomato:
            for (x, z) in [(-0.012, 0.0), (0.012, 0.004)] as [(Float, Float)] {
                b.sphere(radius: 1, at: f.point([x, 0.009, z]), scale: [0.016, 0.009, 0.016], rotation: f.rotation(),
                         tone, roughness: 0.25)
                b.sphere(radius: 0.003, at: f.point([x + 0.004, 0.016, z + 0.003]), char, roughness: 0.6)
            }
            if !burnt { calyx(&b, f.moved([-0.012, 0.017, 0])) }
        case .cucumber:
            coins(&b, f, radius: 0.011, thickness: 0.003, rim: burnt ? p.burnt : 0x7A8A46, face: tone, count: 6,
                  spread: 0.02)
        case .carrot:
            coins(&b, f, radius: 0.008, thickness: 0.004, rim: tone, face: burnt ? 0x2A1A12 : 0xF29A48, count: 7,
                  spread: 0.018)
        case .potato:
            cubes(&b, f, tone: tone, size: 0.011, count: 7)
            if !burnt {
                for (x, z) in [(-0.01, 0.006), (0.012, -0.004)] as [(Float, Float)] {
                    b.box([0.004, 0.001, 0.004], at: f.point([x, 0.012, z]), rotation: f.rotation(), leafLight)
                }
            }
        case .strawberry:
            // Stewed down to a glossy jam.
            b.sphere(radius: 1, at: f.point([0, 0.004, 0]), scale: [0.026, 0.005, 0.022], rotation: f.rotation(), tone,
                     roughness: 0.12)
            for (x, z) in [(-0.008, 0.004), (0.01, -0.004), (0.002, 0.01)] as [(Float, Float)] {
                halfDome(&b, f.moved([x, 0.004, z], yaw: x * 40), radius: 0.007, height: 0.007, skin: tone,
                         cut: burnt ? p.burnt : 0xD0485A)
            }
        case .banana:
            coins(&b, f, radius: 0.009, thickness: 0.004, rim: tone, face: burnt ? 0x2E2012 : 0xE9B85A, count: 7,
                  spread: 0.02)
        case .bread:
            slice(&b, f, crust: burnt ? 0x2A1C14 : 0xB0703A, crumb: tone)
            if !burnt {
                for z: Float in [-0.008, 0, 0.008] {
                    b.box([0.03, 0.0006, 0.002], at: f.point([0, 0.0082, z]), rotation: f.rotation(.y(0.6)), 0xB97A3E)
                }
            }
        case .cheese:
            // Melted down into a puddle.
            b.sphere(radius: 1, at: f.point([0, 0.003, 0]), scale: [0.03, 0.004, 0.026], rotation: f.rotation(), tone,
                     roughness: 0.2)
            b.sphere(radius: 1, at: f.point([0.004, 0.006, 0]), scale: [0.016, 0.004, 0.014], rotation: f.rotation(),
                     burnt ? char : p.inside, roughness: 0.2)
        case .egg:
            b.sphere(radius: 1, at: f.point([0, 0.002, 0]), scale: [0.03, 0.003, 0.026], rotation: f.rotation(),
                     burnt ? 0xC8A070 : p.cooked, roughness: 0.4)
            b.torus(radius: 0.026, tube: 0.0022, at: f.point([0, 0.0018, 0]), rotation: f.rotation(),
                    scale: [1.05, 0.6, 0.92], burnt ? p.burnt : 0xF0D6A4, roughness: 0.5, sides: 24, segments: 5)
            b.sphere(radius: 1, at: f.point([0.004, 0.005, -0.002]), scale: [0.01, 0.005, 0.01], rotation: f.rotation(),
                     burnt ? 0x9A6A2A : yolk, roughness: 0.25)
        case .fish:
            fillet(&b, f, tone: tone, grill: !burnt)
            if !burnt {
                b.box([0.012, 0.002, 0.006], at: f.point([0.01, 0.0095, 0.004]), rotation: f.rotation(.y(0.4)), 0xF2E06A,
                      roughness: 0.4)
            }
        case .batter:
            // A pancake.
            b.cylinder(height: 0.006, radius: 0.03, at: f.point([0, 0.003, 0]), rotation: f.rotation(), tone,
                       roughness: 0.6, sides: 22)
            b.cylinder(height: 0.0012, radius: 0.024, at: f.point([0, 0.0062, 0]), rotation: f.rotation(),
                       burnt ? 0x1E1410 : 0xC8853E, roughness: 0.6, sides: 22)
        case .dough:
            for (x, z) in [(-0.018, -0.01), (0.018, -0.006), (0, 0.016)] as [(Float, Float)] {
                let at = f.moved([x, 0, z])
                b.cylinder(height: 0.005, radius: 0.015, at: at.point([0, 0.0025, 0]), rotation: at.rotation(), tone,
                           roughness: 0.75, sides: 16)
                chips(&b, at, over: 0.0055, count: 4, radius: 0.01, size: 0.0022)
            }
        }
    }

    // MARK: Plated dishes

    /// A finished recipe as it is served: its parts on a plate, in a bowl or in a glass, with its garnish.
    static func dish(_ dish: Dish, to b: inout MeshBatch, in f: KitchenFrame) {
        let burnt = dish.burnt
        func cookedOrBurnt(_ food: Food, _ at: KitchenFrame) { cooked(food, burnt: burnt, &b, at) }
        switch dish.recipe {
        case .salad:
            KitchenProps.add(.plate, to: &b, in: f)
            lettuceBed(&b, f.moved([0, 0.003, 0]))
            chopped(.tomato, &b, f.moved([-0.012, 0.007, 0.004]))
            chopped(.cucumber, &b, f.moved([0.016, 0.007, -0.006]))
        case .fruitCup:
            KitchenProps.add(.bowl, to: &b, in: f)
            let top = f.moved([0, KitchenProps.bowlHeight * 0.55, 0])
            chopped(.strawberry, &b, top.moved([-0.01, 0, 0]))
            chopped(.banana, &b, top.moved([0.012, 0.002, 0.004]))
        case .sandwich:
            KitchenProps.add(.plate, to: &b, in: f)
            for (i, side) in [Float(-1), 1].enumerated() {
                let half = f.moved([side * 0.017, 0.003, 0], yaw: side * 0.2)
                slice(&b, half, crust: palette(.bread).skin, crumb: palette(.bread).inside)
                b.box([0.03, 0.003, 0.034], at: half.point([0, 0.009, 0]), rotation: half.rotation(), palette(.cheese).skin)
                b.cylinder(height: 0.003, radius: 0.011, at: half.point([0, 0.0115, 0.004]), rotation: half.rotation(),
                           palette(.tomato).skin, roughness: 0.3)
                slice(&b, half.moved([0, 0.013, 0]), crust: palette(.bread).skin, crumb: palette(.bread).inside)
                _ = i
            }
        case .pancakes:
            KitchenProps.add(.plate, to: &b, in: f)
            for i in 0..<3 { cookedOrBurnt(.batter, f.moved([0, 0.003 + Float(i) * 0.0065, 0], yaw: Float(i))) }
            if !burnt {
                b.sphere(radius: 1, at: f.point([0, 0.024, 0]), scale: [0.014, 0.003, 0.014], 0xF7C64A, roughness: 0.1)
                berry(&b, f.moved([0.004, 0.025, 0.002]), tone: palette(.strawberry).skin, small: true)
            }
        case .eggOnToast:
            KitchenProps.add(.plate, to: &b, in: f)
            cooked(.bread, burnt: false, &b, f.moved([0, 0.003, 0]))
            cookedOrBurnt(.egg, f.moved([0, 0.011, 0]))
        case .soup:
            KitchenProps.add(.bowl, to: &b, in: f)
            let top = KitchenProps.bowlHeight * 0.78
            b.cylinder(height: 0.002, radius: KitchenProps.bowlRadius * 0.9, at: f.point([0, top, 0]), rotation: f.rotation(),
                       burnt ? 0x5A2A1E : 0xD9533A, roughness: 0.2)
            b.torus(radius: 0.012, tube: 0.002, at: f.point([0.006, top + 0.001, 0.004]), rotation: f.rotation(),
                    scale: [1, 0.3, 1], 0xFFF3E2, roughness: 0.3, sides: 16, segments: 4)
        case .cookies:
            KitchenProps.add(.plate, to: &b, in: f)
            cookedOrBurnt(.dough, f.moved([0, 0.003, 0]))
        case .fishAndPotatoes:
            KitchenProps.add(.plate, to: &b, in: f)
            cookedOrBurnt(.fish, f.moved([-0.008, 0.003, -0.004], yaw: 0.3))
            cookedOrBurnt(.potato, f.moved([0.024, 0.003, 0.016]))
        case .cake:
            KitchenProps.add(.plate, to: &b, in: f)
            let crumb: UInt32 = burnt ? 0x3A2A1E : 0xF0CC88
            b.cylinder(height: 0.034, radius: 0.036, at: f.point([0, 0.02, 0]), rotation: f.rotation(), crumb,
                       roughness: 0.7, sides: 24)
            b.cylinder(height: 0.006, radius: 0.037, at: f.point([0, 0.038, 0]), rotation: f.rotation(),
                       burnt ? 0x2A1C14 : 0xFBE7EA, roughness: 0.5, sides: 24)
            b.cylinder(height: 0.003, radius: 0.0365, at: f.point([0, 0.02, 0]), rotation: f.rotation(),
                       burnt ? 0x2A1C14 : 0xE5484D, roughness: 0.4, sides: 24)
            if !burnt {
                for i in 0..<5 {
                    let a = Float(i) / 5 * 2 * .pi
                    berry(&b, f.moved([cos(a) * 0.022, 0.041, sin(a) * 0.022]), tone: palette(.strawberry).skin,
                          small: true)
                }
            }
        case .smoothie:
            KitchenProps.add(.tool(.glass), to: &b, in: f)
            b.lathe([[0, 0.007], [0.0185, 0.007], [0.021, KitchenProps.glassHeight * 0.5],
                     [0.0232, KitchenProps.glassHeight * 0.86], [0, KitchenProps.glassHeight * 0.86]],
                    at: f.point(.zero), rotation: f.rotation(), burnt ? 0x6A4A3A : 0xF29AA8, roughness: 0.3, sides: 22)
            b.cylinder(height: 0.09, radius: 0.0025, at: f.point([0.008, 0.07, 0]), rotation: f.rotation(.z(-0.25)),
                       0xFFF3E2, roughness: 0.4, sides: 8)
            berry(&b, f.moved([-0.018, KitchenProps.glassHeight - 0.006, 0]), tone: palette(.strawberry).skin, small: true)
        }
        garnish(dish.garnish, &b, f, recipe: dish.recipe)
    }

    private static func garnish(_ garnish: Garnish, _ b: inout MeshBatch, _ f: KitchenFrame, recipe: Recipe) {
        let top: Float = recipe.inGlass ? KitchenProps.glassHeight + 0.002 : (recipe == .cake ? 0.044 : 0.03)
        switch garnish {
        case .none:
            return
        case .herb:
            for i in 0..<3 {
                b.box([0.008, 0.001, 0.004], at: f.point([0.02, top, 0.01 + Float(i) * 0.003]),
                      rotation: f.rotation(.y(Float(i) * 0.9)), leafLight, roughness: 0.7)
            }
        case .heart:
            for side: Float in [-1, 1] {
                b.sphere(radius: 0.004, at: f.point([side * 0.003, top, 0.012]), 0xE5484D, roughness: 0.4)
            }
            b.box([0.006, 0.003, 0.006], at: f.point([0, top - 0.001, 0.0155]), rotation: f.rotation(.y(.pi / 4)),
                  0xE5484D, roughness: 0.4)
        case .sprinkles:
            let tones: [UInt32] = [0xE5484D, 0xF2C94C, 0x9DB88A, 0x7FA7D9, 0xFFF3E2]
            for i in 0..<14 {
                let a = Float(i) * 2.4
                let r = 0.006 + Float(i % 5) * 0.004
                b.box([0.004, 0.0012, 0.0012], at: f.point([cos(a) * r, top, sin(a) * r]), rotation: f.rotation(.y(a)),
                      tones[i % tones.count], roughness: 0.4)
            }
        }
    }

    // MARK: Parts

    private static func calyx(_ b: inout MeshBatch, _ f: KitchenFrame) {
        for i in 0..<5 {
            let yaw = Float(i) / 5 * 2 * .pi
            b.box([0.009, 0.0012, 0.0028], at: f.point([cos(yaw) * 0.004, 0, sin(yaw) * 0.004]),
                  rotation: f.rotation(.y(-yaw)), leaf, roughness: 0.7)
        }
        b.cylinder(height: 0.004, radius: 0.0012, at: f.point([0, 0.002, 0]), rotation: f.rotation(), leaf, sides: 6)
    }

    private static func berry(_ b: inout MeshBatch, _ f: KitchenFrame, tone: UInt32, small: Bool = false) {
        let s: Float = small ? 0.5 : 1
        b.lathe([[0, 0], [0.006 * s, 0.003 * s], [0.012 * s, 0.014 * s], [0.012 * s, 0.02 * s], [0.008 * s, 0.025 * s],
                 [0, 0.026 * s]], at: f.point(.zero), rotation: f.rotation(), tone, roughness: 0.35, sides: 14)
        for i in 0..<(small ? 0 : 8) {
            let a = Float(i) * 2.2
            let y = 0.01 + Float(i % 4) * 0.0035
            // On the profile's skin: it widens from 0.006 at y 0.003 to 0.012 at y 0.014.
            let r = min(0.006 + (y - 0.003) / 0.011 * 0.006, 0.012) - 0.0004
            b.sphere(radius: 0.0009, at: f.point([cos(a) * r, y, sin(a) * r]), 0xF7D27A, roughness: 0.4)
        }
        calyx(&b, f.moved([0, 0.026 * s, 0]))
    }

    /// A half of something round, lying on its cut face, the cut toward +z.
    private static func halfDome(_ b: inout MeshBatch, _ f: KitchenFrame, radius: Float, height: Float, skin: UInt32,
                                 cut: UInt32) {
        let tilt = f.tilted(.x(-.pi / 2))
        var profile: [SIMD2<Float>] = []
        for i in 0...6 {
            let a = Float(i) / 6 * .pi / 2
            profile.append([radius * cos(a), height * sin(a)])
        }
        b.lathe(profile.reversed(), at: tilt.point([0, 0, radius * 0.9]), rotation: tilt.rotation(),
                scale: [1, 1, 0.9], skin, roughness: 0.3, sides: 14)
        b.cylinder(height: 0.001, radius: radius, at: f.point([0, radius * 0.9, 0.0005]),
                   rotation: f.rotation(.x(.pi / 2)), cut, roughness: 0.35, sides: 14)
    }

    private static func coins(_ b: inout MeshBatch, _ f: KitchenFrame, radius: Float, thickness: Float, rim: UInt32,
                              face: UInt32, count: Int, spread: Float) {
        for i in 0..<count {
            let a = Float(i) * 2.39996
            let r = spread * sqrt(Float(i) / Float(count))
            let tilt: Float = i == 0 ? 0 : 0.15
            let at = f.moved([cos(a) * r, 0, sin(a) * r]).tilted(.x(tilt))
            b.cylinder(height: thickness, radius: radius, at: at.point([0, thickness / 2 + 0.0005, 0]),
                       rotation: at.rotation(), rim, roughness: 0.45, sides: 14)
            b.cylinder(height: 0.0006, radius: radius * 0.86, at: at.point([0, thickness + 0.0006, 0]),
                       rotation: at.rotation(), face, roughness: 0.4, sides: 14)
        }
    }

    private static func cubes(_ b: inout MeshBatch, _ f: KitchenFrame, tone: UInt32, size: Float, count: Int) {
        for i in 0..<count {
            let a = Float(i) * 2.39996
            let r = size * 1.6 * sqrt(Float(i) / Float(count))
            let lift: Float = i == count - 1 ? size : 0
            b.box([size, size * 0.9, size], at: f.point([cos(a) * r, size * 0.45 + lift, sin(a) * r]),
                  rotation: f.rotation(.y(a)), tone, roughness: 0.6)
        }
    }

    private static func chips(_ b: inout MeshBatch, _ f: KitchenFrame, over height: Float, count: Int, radius: Float,
                              size: Float) {
        for i in 0..<count {
            let a = Float(i) * 2.39996
            let r = radius * sqrt(Float(i + 1) / Float(count + 1))
            b.sphere(radius: size, at: f.point([cos(a) * r, height + size * 0.2 - r * 0.25, sin(a) * r]),
                     scale: [1, 0.7, 1], chocolate, roughness: 0.5)
        }
    }

    private static func slice(_ b: inout MeshBatch, _ f: KitchenFrame, crust: UInt32, crumb: UInt32) {
        b.box([0.036, 0.007, 0.04], at: f.point([0, 0.0035, 0]), rotation: f.rotation(), crust, roughness: 0.7)
        b.box([0.031, 0.0072, 0.035], at: f.point([0, 0.0036, 0.0005]), rotation: f.rotation(), crumb, roughness: 0.85)
        b.cylinder(height: 0.036, radius: 0.0045, at: f.point([0, 0.0035, -0.019]), rotation: f.rotation(.z(.pi / 2)),
                   crust, roughness: 0.7, sides: 10)
    }

    private static func wedge(_ b: inout MeshBatch, _ f: KitchenFrame, size: SIMD3<Float>, tone: UInt32) {
        // A three-sided lathe is a triangular prism standing on its triangle: a wedge of cheese lying flat.
        let r = size.x * 0.58
        b.lathe([[0, 0], [r, 0], [r, size.y], [0, size.y]], at: f.point(.zero), rotation: f.rotation(.y(.pi / 6)),
                scale: [1, 1, size.z / size.x * 1.2], tone, roughness: 0.55, sides: 3)
        // Holes sunk into the top face, inside its triangle.
        for spot in [SIMD2<Float>(-0.004, 0.002), [0.006, -0.004], [0.001, 0.007]] {
            b.cylinder(height: 0.0012, radius: 0.0026, at: f.point([spot.x, size.y - 0.0004, spot.y]), rotation: f.rotation(),
                       0xE0AE34, roughness: 0.6, sides: 10)
        }
    }

    private static func fish(_ b: inout MeshBatch, _ f: KitchenFrame, body: UInt32, belly: UInt32) {
        b.sphere(radius: 1, at: f.point([0, 0.012, 0]), scale: [0.034, 0.012, 0.0085], rotation: f.rotation(), body,
                 roughness: 0.25)
        b.sphere(radius: 1, at: f.point([0.002, 0.008, 0]), scale: [0.03, 0.007, 0.008], rotation: f.rotation(), belly,
                 roughness: 0.3)
        for side: Float in [-1, 1] {
            b.box([0.016, 0.003, 0.012], at: f.point([-0.04, 0.012 + side * 0.006, 0]),
                  rotation: f.rotation(.z(side * 0.5)), body, roughness: 0.3)
        }
        b.box([0.014, 0.002, 0.008], at: f.point([0.002, 0.024, 0]), rotation: f.rotation(.z(-0.2)), body, roughness: 0.3)
        for side: Float in [-1, 1] {
            b.sphere(radius: 0.0022, at: f.point([0.024, 0.014, side * 0.006]), Tone.charcoal, roughness: 0.2)
        }
    }

    private static func fillet(_ b: inout MeshBatch, _ f: KitchenFrame, tone: UInt32, grill: Bool) {
        b.sphere(radius: 1, at: f.point([0, 0.005, 0]), scale: [0.032, 0.0055, 0.013], rotation: f.rotation(), tone,
                 roughness: 0.5)
        guard grill else { return }
        for x: Float in [-0.014, -0.004, 0.006, 0.016] {
            b.box([0.003, 0.0008, 0.018], at: f.point([x, 0.0103, 0]), rotation: f.rotation(.y(0.5)), 0xA8643A)
        }
    }

    private static func lettuceBed(_ b: inout MeshBatch, _ f: KitchenFrame) {
        for i in 0..<7 {
            let a = Float(i) / 7 * 2 * .pi
            b.sphere(radius: 1, at: f.point([cos(a) * 0.022, 0.003, sin(a) * 0.02]), scale: [0.018, 0.003, 0.012],
                     rotation: f.rotation(.y(-a)), i % 2 == 0 ? leafLight : 0xB3C88A, roughness: 0.6)
        }
    }
}
