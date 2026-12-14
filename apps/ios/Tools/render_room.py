"""Renders the Living room as the app frames it, with its real models, to judge a new piece beside the furniture.

Run:
  blender -b --python Tools/render_room.py -- <Resources/Room> <out.png> [--swap nightstand=<piece.usdz>]
      [--view room|close] [--samples 96] [--width 1179] [--height 2556]

What it draws: the baked shell (Room_shell.usdz) unlit, as the app's Baked path does; the fixtures
(Room_furniture.usdz) and every Base_<piece>.usdz at its home cell, lit by a copy of DioramaScene's lights
(scripts/bake-room/bake_shell.py, ROOMS["room"]); the Glow_ parts and the candle's flame emissive. `--swap` puts
another model in a piece's place; it must be modelled like Base_<piece>.usdz, round that piece's home cell.

The camera is CatRoom.Framing's at rest: target (-0.02, 0.2, 0.02), direction (1, 0.82, 1), 7 m away, 22 degrees
vertically at the iPhone SE's aspect, widened for a narrower view as RoomFit does. `close` is the near zoom
(2.6 m) aimed at the nightstand's place. The bulbs on the fairy-light wire and the cat are not drawn.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
ROOM_DIR, OUT = argv[0], argv[1]


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


VIEW = option("--view", "room")
SAMPLES = int(option("--samples", 96))
WIDTH, HEIGHT = int(option("--width", 1179)), int(option("--height", 2556))
SWAPS = dict(s.split("=", 1) for s in [argv[i + 1] for i, a in enumerate(argv) if a == "--swap"])

FLOOR = 0.014
CELL = 0.05
# make_room.PIECES: each piece's home cell.
HOMES = {"windowseat": (-8, 0), "nightstand": (-8, 7), "plant": (-8, -8), "lamp": (-2, -8), "cattree": (7, -7),
         "bowls": (2, -7), "donutbed": (1, -1), "basket": (7, 7), "books": (4, 8), "rug": (0, 1)}
# DioramaScene.buildCandle: the flame over the nightstand's pillar candle, or with `--candle seat` over the window
# seat's candle jar, the candle light at the same offset from it.
CANDLES = {"nightstand": (-0.41, 0.287, 0.38), "seat": (-0.44, 0.326, 0.17)}
FLAME_AT = CANDLES[option("--candle", "nightstand")]
FLAME_RADIUS, FLAME_SCALE = 0.006, (0.85, 1.45, 0.85)
CANDLE_LIGHT_OFFSET = (0.04, 0.043, 0.0)
# `--cat x,y,z,yaw`: Mochi's seated mesh (Cat.usdz, the app's fallback for splats) at that point, yaw in radians,
# at DioramaScene's catScale.
CAT = option("--cat", None)
# `--cubby-light x,y,z`: the little warm light the app puts in a waiting game's cubby (DioramaScene).
CUBBY_LIGHT = option("--cubby-light", None)
# RealityKit's point lights cast no shadow, so it reaches through the cubby's walls as here.
CUBBY_LIGHT_SPEC = {"color": 0xFFC27A, "lumens": 60, "radius": 0.14, "shadow": False}
CAT_SCALE = 0.68
# `--body <sweep.json>:<jump>:<step>`: the points round her body that the jump checks were run on (CatHop.sweep),
# one step of the flight, drawn as small balls.
BODY = option("--body", None)
BODY_RADIUS = 0.006

SUN = {"color": 0xFFE2BC, "lux": 800, "from": (1.4, 2.2, 0.9)}
POINTS = [
    {"color": 0xFFB866, "lumens": 1800, "at": (-0.3, 0.47, 0.02), "radius": 1.1},
    {"color": 0xFFC27A, "lumens": 700, "at": (-0.15, 0.314, -0.34), "radius": 0.7},
    {"color": 0xFFAA55, "lumens": 450, "at": tuple(a + b for a, b in zip(FLAME_AT, CANDLE_LIGHT_OFFSET)),
     "radius": 0.6},
] + ([{**CUBBY_LIGHT_SPEC, "at": tuple(float(v) for v in CUBBY_LIGHT.split(","))}] if CUBBY_LIGHT else [])
SKY = (0xFFE7C4, 0xB97A45, 0.76)
BACKDROP = 0x3E2A1E
SUN_PER_LUX = 0.8 / 1000
AMBIENT = 0.6
POINT_W_PER_LUMEN = 1 / 300

FRAMING_TARGET = Vector((-0.02, 0.2, 0.02))
FRAMING_DIRECTION = Vector((1, 0.82, 1)).normalized()
FAR, NEAR = 7.0, 2.6
BASE_FOV = 22.0
REFERENCE_ASPECT = 375 / 667


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_linear(h):
    return tuple(srgb_to_linear(((h >> s) & 255) / 255) for s in (16, 8, 0))


def to_blender(p):
    """The room's Y-up (x, y, z) to Blender's Z-up (x, -z, y)."""
    return Vector((p[0], -p[2], p[1]))


def import_usd(path, offset=(0, 0, 0)):
    """Imports a USDZ and moves its top objects by `offset`, in room coordinates."""
    before = set(bpy.data.objects)
    bpy.ops.wm.usd_import(filepath=path, import_cameras=False, import_lights=False)
    added = [o for o in bpy.data.objects if o not in before]
    move = Matrix.Translation(to_blender(offset))
    for obj in added:
        if obj.parent is None:
            obj.matrix_world = move @ obj.matrix_world
    return added


def emissive(hex_color, strength):
    m = bpy.data.materials.new(f"Glow_{hex_color:06X}")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.clear()
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (*hex_linear(hex_color), 1)
    emit.inputs["Strength"].default_value = strength
    out = nodes.new("ShaderNodeOutputMaterial")
    links.new(emit.outputs[0], out.inputs[0])
    return m


def unlit(objects):
    """The baked shell carries its light in its texture: its colour goes straight out, as RealityKit's UnlitMaterial."""
    for obj in objects:
        if obj.type != "MESH":
            continue
        for slot in obj.material_slots:
            tree = slot.material.node_tree
            image = next((n for n in tree.nodes if n.type == "TEX_IMAGE" and n.image and n.image.size[0] > 1), None)
            if image is None:
                continue
            out = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
            emit = tree.nodes.new("ShaderNodeEmission")
            tree.links.new(image.outputs["Color"], emit.inputs["Color"])
            tree.links.new(emit.outputs[0], out.inputs["Surface"])


def glow(objects):
    """Glow_ parts get an emissive copy of their colour, as DioramaScene.glows gives them."""
    for obj in objects:
        if obj.type != "MESH" or "Glow_" not in obj.name:
            continue
        colour = (1.0, 0.88, 0.68)
        if obj.material_slots and obj.material_slots[0].material:
            tree = obj.material_slots[0].material.node_tree
            bsdf = next((n for n in tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                colour = tuple(bsdf.inputs["Base Color"].default_value)[:3]
        m = bpy.data.materials.new("Glow")
        m.use_nodes = True
        nodes = m.node_tree.nodes
        nodes.clear()
        emit = nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (*colour, 1)
        emit.inputs["Strength"].default_value = 2.5
        m.node_tree.links.new(emit.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
        obj.data.materials.clear()
        obj.data.materials.append(m)
        # RealityKit's emissive parts light nothing round them; only the scene's point lights do.
        obj.visible_diffuse = False
        obj.visible_glossy = False
        obj.visible_transmission = False


def build_room():
    unlit(import_usd(os.path.join(ROOM_DIR, "Room_shell.usdz")))
    glow(import_usd(os.path.join(ROOM_DIR, "Room_furniture.usdz")))
    for piece, (u, v) in HOMES.items():
        path = SWAPS.get(piece, os.path.join(ROOM_DIR, f"Base_{piece}.usdz"))
        glow(import_usd(path, (u * CELL, FLOOR, v * CELL)))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=FLAME_RADIUS, location=to_blender(FLAME_AT), segments=16, ring_count=8)
    flame = bpy.context.object
    flame.scale = (FLAME_SCALE[0], FLAME_SCALE[2], FLAME_SCALE[1])
    flame.data.materials.append(emissive(0xFFB45A, 8))
    flame.visible_diffuse = False
    if BODY:
        path, jump, step = BODY.rsplit(":", 2)
        import json
        points = json.load(open(path))[jump][int(step)]
        fur = emissive(0x8C8C8C, 0)
        fur.node_tree.nodes.clear()
        bsdf = fur.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = (0.32, 0.3, 0.29, 1)
        fur.node_tree.links.new(bsdf.outputs[0], fur.node_tree.nodes.new("ShaderNodeOutputMaterial").inputs[0])
        for p in points:
            bpy.ops.mesh.primitive_uv_sphere_add(radius=BODY_RADIUS, location=to_blender(p), segments=10, ring_count=6)
            bpy.context.object.data.materials.append(fur)
    if CAT:
        x, y, z, yaw = (float(v) for v in CAT.split(","))
        added = import_usd(os.path.join(os.path.dirname(ROOM_DIR.rstrip("/")), "Cat.usdz"))
        turn = Matrix.Translation(to_blender((x, y, z))) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(CAT_SCALE, 4)
        for obj in added:
            if obj.parent is None:
                obj.matrix_world = turn @ obj.matrix_world


def light_room(scene):
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.color = hex_linear(SUN["color"])
    sun.energy = SUN["lux"] * SUN_PER_LUX
    sun.angle = math.radians(2.5)
    obj = bpy.data.objects.new("Sun", sun)
    scene.collection.objects.link(obj)
    source = to_blender(SUN["from"])
    obj.location = source
    obj.rotation_euler = (-source).to_track_quat("-Z", "Y").to_euler()
    for i, spec in enumerate(POINTS):
        light = bpy.data.lights.new(f"Point{i}", "POINT")
        light.color = hex_linear(spec["color"])
        light.energy = spec["lumens"] * POINT_W_PER_LUMEN
        light.shadow_soft_size = 0.03
        light.use_custom_distance = True
        light.cutoff_distance = spec["radius"]
        light.use_shadow = spec.get("shadow", True)
        obj = bpy.data.objects.new(f"Point{i}", light)
        obj.location = to_blender(spec["at"])
        scene.collection.objects.link(obj)
    top, bottom, scale = SKY
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    background = world.node_tree.nodes["Background"]
    mean = tuple((x + y) / 2 for x, y in zip(hex_linear(top), hex_linear(bottom)))
    background.inputs["Color"].default_value = (*mean, 1)
    background.inputs["Strength"].default_value = scale * AMBIENT
    # The camera sees the app's dark backdrop behind the room; the light stays the ambient's.
    nodes, links = world.node_tree.nodes, world.node_tree.links
    backdrop = nodes.new("ShaderNodeBackground")
    backdrop.inputs["Color"].default_value = (*hex_linear(BACKDROP), 1)
    path = nodes.new("ShaderNodeLightPath")
    mix = nodes.new("ShaderNodeMixShader")
    links.new(path.outputs["Is Camera Ray"], mix.inputs["Fac"])
    links.new(background.outputs[0], mix.inputs[1])
    links.new(backdrop.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes["World Output"].inputs["Surface"])
    scene.world = world


def vertical_fov(aspect):
    if aspect >= REFERENCE_ASPECT:
        return BASE_FOV
    half = math.tan(math.radians(BASE_FOV) / 2) * REFERENCE_ASPECT / aspect
    return math.degrees(2 * math.atan(half))


def place_camera(scene):
    if VIEW == "close":
        target, distance = Vector((-0.39, 0.13, 0.33)), NEAR
    else:
        target, distance = FRAMING_TARGET, FAR
    eye = target + FRAMING_DIRECTION * distance
    cam_data = bpy.data.cameras.new("Camera")
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle_y = math.radians(vertical_fov(WIDTH / HEIGHT))
    cam_data.clip_start = 0.1
    cam = bpy.data.objects.new("Camera", cam_data)
    scene.collection.objects.link(cam)
    cam.location = to_blender(eye)
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (to_blender(target) - cam.location).to_track_quat("-Z", "Y")
    scene.camera = cam


def render(scene):
    scene.render.engine = "CYCLES"
    cycles = scene.cycles
    cycles.samples = SAMPLES
    cycles.use_denoising = True
    cycles.max_bounces = 6
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in (os.environ.get("BILLET_DEVICE", "OPTIX"), "CUDA", "METAL"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        if any(d.type == kind for d in prefs.devices):
            for device in prefs.devices:
                device.use = device.type == kind
            cycles.device = "GPU"
            break
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.filepath = OUT
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
build_room()
light_room(scene)
place_camera(scene)
render(scene)
print("RENDERED", OUT)
