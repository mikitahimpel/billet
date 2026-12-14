"""How deep the cat's body points (sweep.json) go into the room's real models, piece by piece.

blender -b --python check_sweep.py -- <Room dir> <sweep.json>

<Room dir> holds Room_furniture.usdz and every Base_<piece>.usdz, each stood at its home cell. Depth of a point
inside a model: its distance to the nearest surface when each of three rays from it crosses the model's surface an
odd number of times. A jump's depth for a piece is, per body point, the deepest through the flight beyond what it
already is at the takeoff and the landing (CatHop.depth's rule), the worst point counted.
"""
import json, os, sys
import bpy
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
room_dir, sweep_path = argv[0], argv[1]
HOMES = {"windowseat": (-8, 0), "nightstand": (-8, 7), "plant": (-8, -8), "lamp": (-2, -8), "cattree": (7, -7),
         "bowls": (2, -7), "donutbed": (1, -1), "basket": (7, 7), "books": (4, 8), "rug": (0, 1)}

def to_blender(p): return Vector((p[0], -p[2], p[1]))

def load(path, offset):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.usd_import(filepath=path)
    deps = bpy.context.evaluated_depsgraph_get()
    verts, polys = [], []
    move = Matrix.Translation(to_blender(offset))
    for o in bpy.context.scene.objects:
        if o.type != "MESH": continue
        ev = o.evaluated_get(deps)
        base = len(verts)
        verts += [move @ (ev.matrix_world @ v.co) for v in ev.data.vertices]
        polys += [[base + i for i in p.vertices] for p in ev.data.polygons]
    return BVHTree.FromPolygons(verts, polys)

pieces = {"fixtures": load(os.path.join(room_dir, "Room_furniture.usdz"), (0, 0, 0))}
for name, (u, v) in HOMES.items():
    pieces[name] = load(os.path.join(room_dir, f"Base_{name}.usdz"), (u * 0.05, 0.014, v * 0.05))

RAYS = [Vector(d).normalized() for d in ((0.31, 0.77, 0.56), (-0.62, 0.21, 0.75), (0.44, -0.81, 0.39))]


def crossings(tree, p, d):
    hits, origin = 0, p.copy()
    while True:
        loc, normal, idx, dist = tree.ray_cast(origin, d)
        if loc is None: return hits
        hits += 1
        origin = loc + d * 1e-5


def inside_depth(tree, p):
    """Inside when every one of three rays crosses the surface an odd number of times: an open shell (the
    fixtures' rings and discs) fools one ray, seldom all three."""
    if not all(crossings(tree, p, d) % 2 for d in RAYS): return 0.0
    return tree.find_nearest(p)[3]

sweeps = json.load(open(sweep_path))
for jump, poses in sweeps.items():
    report = []
    for name, tree in pieces.items():
        series = [[inside_depth(tree, to_blender(pt)) for pt in pose] for pose in poses]
        worst, deepest = 0.0, 0.0
        for k in range(len(series[0])):
            column = [s[k] for s in series]
            deepest = max(deepest, max(column))
            already = max(column[0], column[-1])
            worst = max(worst, max(column) - already)
        if deepest > 0:
            report.append(f"{name}: beyond ends {worst*1000:.1f} mm, deepest {deepest*1000:.1f} mm")
    print("SWEEP", jump, "|", "; ".join(report) if report else "clear of every model")
