# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy", "scipy", "usd-core", "pillow"]
# ///
"""Brings the one-body Mochi from the mochi-rig night pipeline into the app, as CatOneBody reads it.

    uv run apps/ios/Tools/import_mochi_one.py [--night ~/Developer/mochi-rig/night] [--clip liedown=sit_to_loaf ...]
        [--action jumpUp ...]

Reads night/fur/export/MochiOne.{ply,skin,rig.json} (the fur bound to the body2 mesh), night/body/clips/<name>.json
and night/body/{rest,skin}.npz with skeleton.json; writes into Nooki/Resources:
- MochiOne.ply, unchanged.
- MochiOne.rig.json with `roles` naming the bones CatOneBody lays breath, look, ears and tail over, and the standing
  splat's four lid bones added under the head where the rig has none, so she still blinks.
- MochiOne.skin, with the splats round the eyes taking the lid weights of the standing splat's nearest splat; both are
  in the standing splat's model space, which body2 was registered to.
- MochiOne.<from>_to_<to>.clip.json from each clip: the body pipeline's `local` rotations (relative to the parent, in
  world axes at rest) are CatClip's `rotations`, and its `root` is CatClip's `root`. An in-place loop (LOOPS) is
  MochiOne.<name>.clip.json with its `loop` and `speed` instead of `from` and `to`. A turn on the spot (TURNS) goes
  from standing to standing and keeps its `turn` in degrees (positive to her left). The walking bend (BENDS) is one
  pose of only its `blend_bones`, with the turn rate it is bent at as `bend`. Every clip with an `action` (a
  CatAction raw value) is MochiOne.<action>.clip.json, from its `base` pose to its `ends` (or back to its base).
- MochiOne.holds.json from night/body/poses/hold_placements.json: for sit, loaf and sleep, the pose splat that holds
  her there and how it is drawn in MochiOne's model space (turned about +Y by `yaw_degrees`, then moved by `shift`).
- MochiOne.mesh and MochiOne.bind (night/fur/bindfile.py) when the export has them: the splats on the body mesh's
  triangles, the ones round the eyes left to their skin rows so they blink.
- MochiOne.usdz, the body2 mesh skinned to the same bones for the Simulator, which draws no splats: joints named after
  the bones and resting unrotated at their heads (as CatMeshRig expects), coloured from the nearest splats.
- Coats/MochiOne-<coat>.fdh and Coats/MochiOneColor-<coat>.jpg for every coat the standing splat has (CatCoat): each
  splat takes its own colour plus the change that coat makes to the standing splat's nearest splats, as both lie in
  the standing splat's model space; the mesh's atlas is coloured from the recoloured splats.
"""
import argparse
import json
import shutil
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image
from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdSkel, UsdUtils, Vt
from scipy.spatial import cKDTree

RESOURCES = Path(__file__).resolve().parents[1] / "Nooki" / "Resources"
NAME = "MochiOne"
# Splat PLY columns (make_splat.py): x y z, 3 log scales, 4 rotation, logit opacity, 3 SH DC colors.
FLOATS = 14
SH_C0 = 0.28209479177387814
# Meters from an eye within which a splat may be a lid's, and the share of lid weight that makes a standing splat's
# lid splat; the standing splat's lids reach no further.
LID_REACH = 0.02
LID_SHARE = 0.25
LIDS = ["lidLeft", "lidLeftLow", "lidRight", "lidRightLow"]
# The body pipeline's clips by file stem, as CatOneBody's ways between rest poses: lying is the app's loaf, standing
# the rig's rest, the stance the standing splat walks in.
CLIPS = {"liedown": "sit_to_loaf", "getup": "loaf_to_sit", "sittostand": "sit_to_stand",
         "standtosit": "stand_to_sit", "curl": "loaf_to_sleep"}
# In-place loops, played while she travels: MochiOne.<name>.clip.json keeps the clip's `loop` and `speed`.
LOOPS = ["walk", "run"]
# Turns on the spot from standing, by file stem: MochiOne.<name>.clip.json, from and to `stand`.
TURNS = {"turn_left_90": "turn_left", "turn_right_90": "turn_right"}
# One-frame poses laid over the walk by how fast she turns.
BENDS = ["walk_bend"]
# The rest poses a pose splat may hold her in (CatWalker), by their name in body's hold_placements.json.
HOLD_POSES = {"sit": "sit", "sphinx": "loaf", "sleep": "sleep"}
# Face colours: splats each face averages, and pixels a face's cell takes in the texture.
COLOR_NEIGHBORS = 12
CELL = 4
# Standing splats whose coat change a splat averages, nearer ones counting more.
COAT_NEIGHBORS = 4


def read_ply(path):
    data = path.read_bytes()
    end = data.index(b"end_header\n") + len(b"end_header\n")
    return np.frombuffer(data[end:], dtype="<f4").reshape(-1, FLOATS), data[:end]


def roles_for(bones):
    """CatOneBody's roles by the body2 rig's bones: the root carries the hips, the chest is where the fore legs hang,
    the head is the bone the ears hang from. Ears go by side: in app space her left is +X."""
    names = [b["name"] for b in bones]
    parent = {b["name"]: b.get("parent") for b in bones}
    head_of = {b["name"]: b["head"] for b in bones}
    ears = [n for n in names if n.startswith("ear")]
    head = parent[ears[0]]
    chest = next(parent[n] for n in names if n.startswith("shoulder"))
    tail = []
    at = next(n for n in names if n.startswith("tail") and not parent[n].startswith("tail"))
    while at:
        tail.append(at)
        at = next((n for n in names if parent[n] == at and n.startswith("tail")), None)
    left, right = sorted(ears, key=lambda n: -head_of[n][0])
    roles = {"hips": next(n for n in names if parent[n] is None), "chest": chest, "head": head,
             "earLeft": left, "earRight": right}
    roles.update({f"tail{i}": n for i, n in enumerate(tail)})
    return roles


def add_lids(rig, skin, splats, standing_rig, standing_skin, standing_splats):
    """The standing splat's lid bones under this rig's head, and its lid weights on the splats round the eyes.
    Returns the rows that took lid weights."""
    names = [b["name"] for b in rig["bones"]]
    if any(n in names for n in LIDS):
        return []
    head = rig["roles"]["head"]
    old_names = [b["name"] for b in standing_rig["bones"]]
    old_lids = [old_names.index(n) for n in LIDS]
    for name in LIDS:
        bone = dict(standing_rig["bones"][old_names.index(name)])
        bone["parent"] = head
        rig["bones"].append(bone)
    new_lids = [len(names) + i for i in range(len(LIDS))]
    head_index = names.index(head)

    old_index = standing_skin[:, :4].astype(int)
    old_weight = standing_skin[:, 4:].astype(float) / 255
    lid_weight = np.stack([(old_weight * (old_index == k)).sum(1) for k in old_lids], 1)
    eyes = np.array([standing_rig["bones"][old_names.index(n)]["head"] for n in ("lidLeft", "lidRight")])
    tree = cKDTree(standing_splats[:, :3])
    near_eye = np.min(np.linalg.norm(splats[:, None, :3] - eyes[None], axis=2), 1) < LID_REACH
    rows = np.nonzero(near_eye)[0]
    _, nearest = tree.query(splats[rows, :3])
    moved = []
    for row, source in zip(rows, nearest):
        lids = lid_weight[source]
        if lids.sum() < LID_SHARE:
            continue
        # The lid share goes to the lids as the standing splat had it; the rest stays on the head.
        weights = np.concatenate([lids, [1 - lids.sum()]])
        indices = new_lids + [head_index]
        order = np.argsort(-weights)[:4]
        quantized = np.floor(weights[order] * 255).astype(int)
        quantized[0] += 255 - quantized.sum()
        skin[row, :4] = np.array(indices)[order]
        skin[row, 4:] = quantized
        moved.append(row)
    print(f"lids: {len(moved)} splats round the eyes blink")
    return moved


def copy_binding(export, out, count, lids):
    """MochiOne.mesh as it is, and MochiOne.bind with the splats that blink unbound: on triangles a lid couldn't
    move them, so they keep their skin row and its lid weights."""
    bind_file, mesh_file = export / f"{NAME}.bind", export / f"{NAME}.mesh"
    if not bind_file.exists() or not mesh_file.exists():
        return
    data = bytearray(bind_file.read_bytes())
    assert data[:8] == b"MOBIND1\0", "not a MOBIND1 file"
    (n,) = np.frombuffer(data, "<u4", 1, 8)
    assert n == count, "binding and splats differ in count"
    words = np.frombuffer(data, "<u4", n * 12, 12).reshape(n, 12).copy()
    words[lids, 0] = 0xFFFFFFFF
    data[12:] = words.tobytes()
    (out / f"{NAME}.bind").write_bytes(bytes(data))
    shutil.copyfile(mesh_file, out / f"{NAME}.mesh")
    bound = int((words[:, 0] != 0xFFFFFFFF).sum())
    print(f"binding: {bound} of {n} splats on triangles")


def convert_clip(source, start, end, bones):
    clip = json.loads(source.read_text())
    assert set(clip["bones"]) <= set(bones), f"{source.name}: bones the rig lacks"
    frames = [{"root": f["root"], "rotations": f["local"]} for f in clip["frames"]]
    out = {"fps": clip["fps"], "bones": clip["bones"], "frames": frames}
    if clip.get("loop"):
        return out | {"loop": True, "speed": clip["speed"]}
    return out | {"from": start, "to": end}


def face_colors(verts, faces, splats):
    opacity = 1 / (1 + np.exp(-splats[:, 10]))
    keep = opacity > 0.3
    colors = np.clip(0.5 + SH_C0 * splats[keep, 11:14], 0, 1)
    distance, index = cKDTree(splats[keep, :3]).query(verts[faces].mean(1), k=COLOR_NEIGHBORS)
    weight = opacity[keep][index] / (distance + 1e-3)
    return (colors[index] * weight[..., None]).sum(1) / weight.sum(1, keepdims=True)


def atlas(colors):
    """One solid cell per face, row by row, and the UV at each cell's centre."""
    side = int(np.ceil(np.sqrt(len(colors))))
    texture = np.zeros((side * CELL, side * CELL, 3), np.uint8)
    cells = np.arange(len(colors))
    rows, cols = cells // side, cells % side
    block = (colors * 255).round().astype(np.uint8)
    for dy in range(CELL):
        for dx in range(CELL):
            texture[rows * CELL + dy, cols * CELL + dx] = block
    uv = np.stack([(cols + 0.5) / side, 1 - (rows + 0.5) / side], 1)
    return Image.fromarray(texture), uv


def coat_colors(splats, standing_splats, coat_file):
    """`splats` with `f_dc` moved by the coat's change to the nearest standing splats (Coats/<pose>-<coat>.fdh: three
    little-endian half floats per splat, PLY order)."""
    coat = np.frombuffer(coat_file.read_bytes(), "<f2").reshape(-1, 3).astype(np.float64)
    change = coat - standing_splats[:, 11:14]
    distance, index = cKDTree(standing_splats[:, :3]).query(splats[:, :3], k=COAT_NEIGHBORS)
    weight = 1 / (distance + 1e-4)
    moved = splats.copy()
    moved[:, 11:14] += (change[index] * weight[..., None]).sum(1) / weight.sum(1, keepdims=True)
    return moved


def parents_first(names, parent):
    order = []
    while len(order) < len(names):
        for n in names:
            if n not in order and (parent[n] is None or parent[n] in order):
                order.append(n)
    return order


def write_usdz(out, verts, faces, bone_index, bone_weight, skeleton, colors):
    parent = {b["name"]: b.get("parent") for b in skeleton}
    head = {b["name"]: np.array(b["head"], float) for b in skeleton}
    names = [b["name"] for b in skeleton]
    order = parents_first(names, parent)

    def path(n):
        return n if parent[n] is None else f"{path(parent[n])}/{n}"

    remap = np.array([order.index(n) for n in names])
    work = Path(tempfile.mkdtemp())
    texture, uv = atlas(colors)
    texture.save(work / "color.png")

    stage = Usd.Stage.CreateNew(str(work / f"{NAME}.usdc"))
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1)
    root = UsdSkel.Root.Define(stage, f"/{NAME}")
    stage.SetDefaultPrim(root.GetPrim())
    skel = UsdSkel.Skeleton.Define(stage, f"/{NAME}/Skeleton")
    skel.CreateJointsAttr([path(n) for n in order])
    skel.CreateBindTransformsAttr(Vt.Matrix4dArray([Gf.Matrix4d().SetTranslate(Gf.Vec3d(*head[n])) for n in order]))
    skel.CreateRestTransformsAttr(Vt.Matrix4dArray([
        Gf.Matrix4d().SetTranslate(Gf.Vec3d(*(head[n] - (head[parent[n]] if parent[n] else 0)))) for n in order]))

    mesh = UsdGeom.Mesh.Define(stage, f"/{NAME}/Body")
    mesh.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(verts.astype(np.float32)))
    mesh.CreateFaceVertexCountsAttr(Vt.IntArray([3] * len(faces)))
    mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(faces.reshape(-1).astype(np.int32)))
    mesh.CreateSubdivisionSchemeAttr(UsdGeom.Tokens.none)
    normals = np.zeros_like(verts)
    face_normal = np.cross(verts[faces[:, 1]] - verts[faces[:, 0]], verts[faces[:, 2]] - verts[faces[:, 0]])
    for k in range(3):
        np.add.at(normals, faces[:, k], face_normal)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True).clip(min=1e-12)
    mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(normals.astype(np.float32)))
    mesh.SetNormalsInterpolation(UsdGeom.Tokens.vertex)
    st = UsdGeom.PrimvarsAPI(mesh).CreatePrimvar("st", Sdf.ValueTypeNames.TexCoord2fArray, UsdGeom.Tokens.faceVarying)
    st.Set(Vt.Vec2fArray.FromNumpy(np.repeat(uv, 3, axis=0).astype(np.float32)))

    binding = UsdSkel.BindingAPI.Apply(mesh.GetPrim())
    binding.CreateSkeletonRel().SetTargets([skel.GetPath()])
    binding.CreateJointIndicesPrimvar(False, 4).Set(Vt.IntArray.FromNumpy(remap[bone_index].reshape(-1).astype(np.int32)))
    binding.CreateJointWeightsPrimvar(False, 4).Set(Vt.FloatArray.FromNumpy(bone_weight.reshape(-1).astype(np.float32)))
    binding.CreateGeomBindTransformAttr(Gf.Matrix4d(1))
    UsdSkel.BindingAPI.Apply(root.GetPrim()).CreateSkeletonRel().SetTargets([skel.GetPath()])

    material = UsdShade.Material.Define(stage, f"/{NAME}/Fur")
    shader = UsdShade.Shader.Define(stage, f"/{NAME}/Fur/Surface")
    shader.CreateIdAttr("UsdPreviewSurface")
    shader.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(0.85)
    reader = UsdShade.Shader.Define(stage, f"/{NAME}/Fur/St")
    reader.CreateIdAttr("UsdPrimvarReader_float2")
    reader.CreateInput("varname", Sdf.ValueTypeNames.Token).Set("st")
    image = UsdShade.Shader.Define(stage, f"/{NAME}/Fur/Color")
    image.CreateIdAttr("UsdUVTexture")
    image.CreateInput("file", Sdf.ValueTypeNames.Asset).Set("color.png")
    image.CreateInput("sourceColorSpace", Sdf.ValueTypeNames.Token).Set("sRGB")
    image.CreateInput("st", Sdf.ValueTypeNames.Float2).ConnectToSource(reader.ConnectableAPI(), "result")
    image.CreateOutput("rgb", Sdf.ValueTypeNames.Float3)
    shader.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).ConnectToSource(image.ConnectableAPI(), "rgb")
    material.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), "surface")
    UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(material)
    stage.GetRootLayer().Save()
    UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(work / f"{NAME}.usdc")), str(out))
    shutil.rmtree(work)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--night", type=Path, default=Path.home() / "Developer/mochi-rig/night")
    parser.add_argument("--clip", action="append", default=[],
                        help="<file stem>=<from>_to_<to>; without any, every clip in CLIPS that night/body/clips has")
    parser.add_argument("--action", action="append", default=[],
                        help="a CatAction to import; without any, every clip with an `action`")
    parser.add_argument("--resources", type=Path, default=RESOURCES)
    args = parser.parse_args()
    export, body, out = args.night / "fur/export", args.night / "body", args.resources

    splats, _ = read_ply(export / f"{NAME}.ply")
    rig = json.loads((export / f"{NAME}.rig.json").read_text())
    skin = np.frombuffer((export / f"{NAME}.skin").read_bytes(), np.uint8).reshape(-1, 8).copy()
    assert len(skin) == len(splats), "skin and splats differ in count"
    rig["roles"] = roles_for(rig["bones"])
    standing_splats, _ = read_ply(out / "MochiStanding.ply")
    standing_rig = json.loads((out / "MochiStanding.rig.json").read_text())
    standing_skin = np.frombuffer((out / "MochiStanding.skin").read_bytes(), np.uint8).reshape(-1, 8)
    lids = add_lids(rig, skin, splats, standing_rig, standing_skin, standing_splats)
    rig.setdefault("eyes", standing_rig["eyes"])
    print("roles:", rig["roles"])

    shutil.copyfile(export / f"{NAME}.ply", out / f"{NAME}.ply")
    (out / f"{NAME}.skin").write_bytes(skin.tobytes())
    copy_binding(export, out, len(splats), lids)
    (out / f"{NAME}.rig.json").write_text(json.dumps(rig, indent=1) + "\n")
    names = [b["name"] for b in rig["bones"]]
    for old in out.glob(f"{NAME}.*.clip.json"):
        old.unlink()
    mappings = args.clip or [f"{stem}={way}" for stem, way in CLIPS.items() if (body / "clips" / f"{stem}.json").exists()]
    for mapping in mappings:
        stem, way = mapping.split("=")
        start, end = way.split("_to_")
        clip = convert_clip(body / "clips" / f"{stem}.json", start, end, names)
        (out / f"{NAME}.{way}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
        print(f"clip {stem} -> {way}: {len(clip['frames'])} frames at {clip['fps']} fps")
    for stem, name in TURNS.items():
        source = body / "clips" / f"{stem}.json"
        if not source.exists():
            continue
        degrees = json.loads(source.read_text())["turn_degrees"]
        clip = convert_clip(source, "stand", "stand", names) | {"turn": degrees}
        (out / f"{NAME}.{name}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
        print(f"turn {stem} -> {name}: {len(clip['frames'])} frames at {clip['fps']} fps, {degrees} degrees")
    for stem in BENDS:
        source = body / "clips" / f"{stem}.json"
        if not source.exists():
            continue
        pose = json.loads(source.read_text())
        frame = pose["frames"][0]
        rotations = [frame["local"][pose["bones"].index(bone)] for bone in pose["blend_bones"]]
        clip = {"fps": pose["fps"], "bones": pose["blend_bones"], "frames": [{"rotations": rotations}],
                "bend": pose["turn_rate"]}
        (out / f"{NAME}.{stem}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
        print(f"bend {stem}: {len(rotations)} bones at {pose['turn_rate']} rad/s")
    for source in sorted((body / "clips").glob("*.json")):
        head = json.loads(source.read_text())
        action = head.get("action")
        # A loop she travels by (with a `speed`) is one of LOOPS, not a move in place.
        if not action or source.stem in LOOPS or (args.action and action not in args.action):
            continue
        start, end = head["base"], head.get("ends") or head["base"]
        assert set(head["bones"]) <= set(names), f"{source.name}: bones the rig lacks"
        frames = [{"root": f["root"], "rotations": f["local"]} for f in head["frames"]]
        clip = {"fps": head["fps"], "bones": head["bones"], "frames": frames, "from": start, "to": end,
                "action": action, "repeats": bool(head.get("loop"))}
        (out / f"{NAME}.{action}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
        print(f"action {action}: {start} -> {end}, {len(clip['frames'])} frames at {clip['fps']} fps")
    for stem in LOOPS:
        source = body / "clips" / f"{stem}.json"
        if not source.exists():
            continue
        clip = convert_clip(source, None, None, names)
        assert clip.get("loop"), f"{stem}.json is not a loop"
        (out / f"{NAME}.{stem}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
        print(f"loop {stem}: {len(clip['frames'])} frames at {clip['fps']} fps, {clip['speed']} m/s")

    placements = body / "poses/hold_placements.json"
    if placements.exists():
        holds = {HOLD_POSES[pose]: {"model": p["model"], "yaw_degrees": p["yaw_degrees"], "shift": p["shift_m"]}
                 for pose, p in json.loads(placements.read_text()).items() if pose in HOLD_POSES}
        (out / f"{NAME}.holds.json").write_text(json.dumps(holds, indent=1) + "\n")
        print("holds", ", ".join(f"{pose} {h['model']} {h['yaw_degrees']} deg" for pose, h in holds.items()))

    rest = np.load(body / "rest.npz")
    weights = np.load(body / "skin.npz")
    skeleton = json.loads((body / "skeleton.json").read_text())["bones"]
    assert [b["name"] for b in skeleton] == list(weights["names"]), "skin.npz names differ from skeleton.json"
    colors = face_colors(rest["verts"].astype(float), rest["faces"], splats)
    w = weights["weights"] / weights["weights"].sum(1, keepdims=True)
    write_usdz(out / f"{NAME}.usdz", rest["verts"].astype(float), rest["faces"], weights["bones"], w, skeleton, colors)
    print("wrote", out / f"{NAME}.usdz")

    for coat_file in sorted((out / "Coats").glob("MochiStanding-*.fdh")):
        coat = coat_file.stem.split("-", 1)[1]
        dressed = coat_colors(splats, standing_splats, coat_file)
        (out / "Coats" / f"{NAME}-{coat}.fdh").write_bytes(dressed[:, 11:14].astype("<f2").tobytes())
        texture, _ = atlas(face_colors(rest["verts"].astype(float), rest["faces"], dressed))
        texture.save(out / "Coats" / f"{NAME}Color-{coat}.jpg", quality=90)
        print("coat", coat)


if __name__ == "__main__":
    main()
