# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy", "scipy", "usd-core", "pillow"]
# ///
"""Brings the one-body Mochi (MochiOne) from the mochi-base pipeline into the app, as CatOneBody reads it.

    uv run --python 3.12 apps/ios/Tools/import_mochi_one.py [--export <app export dir>] [--clips <npz dir>]
        [--skeleton <skeleton.json>]

Writes into Nooki/Resources:
- MochiOne.{ply,skin,mesh,bind,rig.json,correctives}, copied unchanged from the export (mochi-base
  fur/export_newbase.py). The app reads all six as they are, so a newer export of the same rig can also be copied in
  by hand; this script then only refreshes the coats and the Simulator's mesh.
- MochiOne.<from>_to_<to>.clip.json from each clip in CLIPS, MochiOne.<action>.clip.json from each loop in
  RESTING_LOOPS and each move in MOVES the clips have, and MochiOne.walk.clip.json from the walk. A clip is an
  npz of `theta` per frame: per bone (skeleton.json order) a rotation vector in the bone's own rest frame, then the
  root's shift. CatClip's `rotations` are those rotations in world axes at rest (F R Fᵀ, F the bone's rest frame),
  relative to the parent; its `root` is the shift. The npz's `verts` and `corrective_weights` are not used: the app
  poses the mesh from `theta` and weighs the correctives itself.
- MochiOne.bedTails.json from the clips' bed_tails.npz, her tail laid over a bed's rim in each rest pose there.
- MochiOne.usdz, the body mesh skinned to the same bones for the Simulator, which draws no splats: joints named after
  the bones and resting unrotated at their heads (as CatMeshRig expects), coloured from the nearest splats.
- Coats/MochiOne-<coat>.fdh and Coats/MochiOneColor-<coat>.jpg for every coat the standing splat has (CatCoat): each
  splat takes its own colour plus the change that coat makes to the standing splat's nearest splats, as both lie in
  the standing splat's model space; the mesh's atlas is coloured from the recoloured splats.

Old MochiOne clips and MochiOne.holds.json are removed: they were made for an earlier body.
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
from scipy.spatial.transform import Rotation

RESOURCES = Path(__file__).resolve().parents[1] / "Nooki" / "Resources"
BASE = Path.home() / "Developer/mochi-base"
NAME = "MochiOne"
EXPORT_FILES = ["ply", "skin", "mesh", "bind", "rig.json", "correctives"]
# Splat PLY columns (make_splat.py): x y z, 3 log scales, 4 rotation, logit opacity, 3 SH DC colors.
FLOATS = 14
SH_C0 = 0.28209479177387814
# The pipeline's clips by file stem, as ways between the app's rest poses: its sphinx is the app's loaf, standing the
# rig's rest. They are keyed at 30 frames a second.
CLIPS = {"stand_to_sit": "stand_to_sit", "sit_to_stand": "sit_to_stand", "sit_to_sphinx": "sit_to_loaf",
         "sphinx_to_stand": "loaf_to_stand", "sphinx_to_sleep": "loaf_to_sleep", "sleep_to_sphinx": "sleep_to_loaf"}
CLIP_FPS = 30
# Loops she rests in, played over and over from their pose and back to it, by file stem: (the app's action, the pose).
# Each ends on its first frame, so one run follows the last without a jump (mochi-base stand_relax.py).
RESTING_LOOPS = {"stand_idle": ("standIdle", "stand")}
# Moves played once from a pose and back to it, by file stem: (the app's action, the pose). Her jumps and her hop
# are made in place, the room carrying her along the arc while she is in the air (mochi-base jump_clips.py,
# stand_moves.py); the crouch she wiggles in, her paw pats and her stretch stay where she stands.
MOVES = {
    "jump_up": ("jumpUp", "stand"), "jump_down": ("jumpDown", "stand"), "pounce": ("pounce", "stand"),
    "bow": ("bow", "stand"), "pat": ("pat", "stand"), "stretch": ("stretch", "stand"),
}
# Her tail over a bed's rim (mochi-base bed_tail.py): per bed and rest pose of the app's, keyed `<bed>:<pose>`, a
# whole theta whose tail bones are turned; only those bones are written.
BED_TAILS = "bed_tails"
TAIL_BONES = ["tail.001", "tail.002", "tail.003", "tail.004"]
# In the donut her fore legs are laid too (on its rim), and her body lifts: per bed and pose, `<bed>:<pose>:lift`.
BED_BONES = TAIL_BONES + ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]
# The walk: an in-place loop at 60 frames a second, made for this forward speed (m/s; mochi-base walk_fix.py).
WALK = "walk"
WALK_FPS = 60
WALK_SPEED = 0.3417
# Its last frame repeats its first; a loop plays frame 0 after the last, so the repeat would hold a frame twice.
LOOP_CLOSE_TOLERANCE = 1e-6
# Face colours: splats each face averages, and pixels a face's cell takes in the texture.
COLOR_NEIGHBORS = 12
CELL = 4
# Standing splats whose coat change a splat averages, nearer ones counting more.
COAT_NEIGHBORS = 4


def read_ply(path):
    data = path.read_bytes()
    end = data.index(b"end_header\n") + len(b"end_header\n")
    return np.frombuffer(data[end:], dtype="<f4").reshape(-1, FLOATS)


def read_mesh(path):
    """MochiOne.mesh (mochi-rig night/fur/bindfile.py): rest vertices, their skin rows, triangles."""
    data = path.read_bytes()
    assert data[:8] == b"MOMESH1\0", "not a MOMESH1 file"
    v, f = np.frombuffer(data, "<u4", 2, 8)
    at = 16
    verts = np.frombuffer(data, "<f4", v * 3, at).reshape(v, 3).astype(float)
    at += v * 12
    skin = np.frombuffer(data, np.uint8, v * 8, at).reshape(v, 8)
    at += v * 8
    faces = np.frombuffer(data, "<u4", f * 3, at).reshape(f, 3).astype(np.int64)
    return verts, faces, skin


def local_quats(theta, frames):
    """Each bone's rotation relative to its parent in world axes at rest, (x, y, z, w), from its rotation vector in
    its own rest frame."""
    count = len(frames)
    turns = Rotation.from_rotvec(theta[:3 * count].reshape(count, 3)).as_matrix()
    world_axes = np.einsum("bij,bjk,blk->bil", frames, turns, frames)
    return Rotation.from_matrix(world_axes).as_quat()


def convert(npz, names, frames, fps):
    theta = np.load(npz)["theta"]
    out = [{"root": t[-3:].round(6).tolist(), "rotations": local_quats(t, frames).round(6).tolist()} for t in theta]
    return {"fps": fps, "bones": names, "frames": out}, theta


def write_clip(out, name, clip):
    (out / f"{NAME}.{name}.clip.json").write_text(json.dumps(clip, separators=(",", ":")) + "\n")
    print(f"clip {name}: {len(clip['frames'])} frames at {clip['fps']} fps")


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


def copy_export(export, out):
    for ext in EXPORT_FILES:
        shutil.copyfile(export / f"{NAME}.{ext}", out / f"{NAME}.{ext}")
    splats = read_ply(out / f"{NAME}.ply")
    skin = (out / f"{NAME}.skin").read_bytes()
    assert len(skin) == 8 * len(splats), "skin and splats differ in count"
    print(f"export: {len(splats)} splats")
    return splats


def import_clips(clips, skeleton, out):
    bones = json.loads(skeleton.read_text())["bones"]
    names = [b["name"] for b in bones]
    frames = np.array([np.array(b["rest"])[:3, :3] for b in bones])
    rig = json.loads((out / f"{NAME}.rig.json").read_text())
    # The export's rig may carry bones after the skeleton's that no clip turns (her lids, which CatOneBody turns).
    assert [b["name"] for b in rig["bones"]][:len(names)] == names, "the export's rig and skeleton.json differ in bones"
    for old in out.glob(f"{NAME}.*.clip.json"):
        old.unlink()
    (out / f"{NAME}.holds.json").unlink(missing_ok=True)
    for stem, way in CLIPS.items():
        clip, _ = convert(clips / f"{stem}.npz", names, frames, CLIP_FPS)
        start, end = way.split("_to_")
        write_clip(out, way, clip | {"from": start, "to": end})
    for stem, (action, pose) in RESTING_LOOPS.items() | MOVES.items():
        if not (clips / f"{stem}.npz").exists():
            continue
        clip, _ = convert(clips / f"{stem}.npz", names, frames, CLIP_FPS)
        write_clip(out, action, clip | {"from": pose, "to": pose, "action": action})
    walk, theta = convert(clips / f"{WALK}.npz", names, frames, WALK_FPS)
    if np.abs(theta[0] - theta[-1]).max() < LOOP_CLOSE_TOLERANCE:
        walk["frames"] = walk["frames"][:-1]
    write_clip(out, WALK, walk | {"loop": True, "speed": WALK_SPEED})
    write_bed_tails(clips, names, frames, out)


def write_bed_tails(clips, names, frames, out):
    """MochiOne.bedTails.json: per bed and rest pose, the tail bones' rotations as a clip gives them."""
    target = out / f"{NAME}.bedTails.json"
    target.unlink(missing_ok=True)
    source = clips / f"{BED_TAILS}.npz"
    if not source.exists():
        return
    tails = np.load(source)
    bones = [names.index(b) for b in BED_BONES]
    beds, lifts = {}, {}
    for key in tails.files:
        bed, pose, *lift = key.split(":")
        if lift:
            lifts.setdefault(bed, {})[pose] = round(float(tails[key]), 6)
            continue
        beds.setdefault(bed, {})[pose] = local_quats(tails[key].astype(float), frames)[bones].round(6).tolist()
    body = {"bones": BED_BONES, "beds": beds, "lifts": lifts}
    target.write_text(json.dumps(body, separators=(",", ":")) + "\n")
    print(f"bed tails: {', '.join(f'{bed} ({len(poses)})' for bed, poses in beds.items())}")


def write_simulator_mesh(out, splats):
    verts, faces, skin = read_mesh(out / f"{NAME}.mesh")
    skeleton = json.loads((out / f"{NAME}.rig.json").read_text())["bones"]
    weights = skin[:, 4:].astype(float)
    weights /= weights.sum(1, keepdims=True)
    colors = face_colors(verts, faces, splats)
    write_usdz(out / f"{NAME}.usdz", verts, faces, skin[:, :4].astype(int), weights, skeleton, colors)
    print("wrote", out / f"{NAME}.usdz")
    return verts, faces


def write_coats(out, splats, verts, faces):
    standing_splats = read_ply(out / "MochiStanding.ply")
    for coat_file in sorted((out / "Coats").glob("MochiStanding-*.fdh")):
        coat = coat_file.stem.split("-", 1)[1]
        dressed = coat_colors(splats, standing_splats, coat_file)
        (out / "Coats" / f"{NAME}-{coat}.fdh").write_bytes(dressed[:, 11:14].astype("<f2").tobytes())
        texture, _ = atlas(face_colors(verts, faces, dressed))
        texture.save(out / "Coats" / f"{NAME}Color-{coat}.jpg", quality=90)
        print("coat", coat)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--export", type=Path, default=BASE / "fur/out/oldshape/r10/app")
    parser.add_argument("--clips", type=Path, default=BASE / "out/old/clips/stance")
    parser.add_argument("--skeleton", type=Path, default=BASE / "out/old/rig/skeleton.json")
    parser.add_argument("--resources", type=Path, default=RESOURCES)
    args = parser.parse_args()
    out = args.resources
    splats = copy_export(args.export, out)
    import_clips(args.clips, args.skeleton, out)
    verts, faces = write_simulator_mesh(out, splats)
    write_coats(out, splats, verts, faces)


if __name__ == "__main__":
    main()
