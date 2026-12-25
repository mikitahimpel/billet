"""Compares the app's bound splat skinning with night/fur/bindfile.py's own posing.

    tools/cat-motion/run.sh bind-check
    uv run --project ~/Developer/mochi-rig/splats python tools/cat-motion/bind_check.py \
        apps/ios/Nooki/Resources ~/Library/Caches/cat-motion/bind-check

Reads the bones and skinned splats `cat-motion bind-check` wrote, poses the mesh's vertices by the same bones (dual
quaternions, as the GPU does), poses the bound splats by bindfile.pose and prints how far apart the two are.
"""

import sys
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path.home() / "Developer/mochi-rig/night/fur"), str(Path.home() / "Developer/mochi-rig/splats")]
import bindfile  # noqa: E402


def qmul(a, b):
    """Quaternions (x, y, z, w), batched."""
    av, aw = a[..., :3], a[..., 3:]
    bv, bw = b[..., :3], b[..., 3:]
    return np.concatenate([aw * bv + bw * av + np.cross(av, bv), aw * bw - (av * bv).sum(-1, keepdims=True)], -1)


def rotate(q, p):
    v, w = q[..., :3], q[..., 3:]
    return p + 2 * np.cross(v, np.cross(v, p) + w * p)


def skin_vertices(rest, skin, bones):
    index = skin[:, :4].astype(int)
    weight = skin[:, 4:].astype(np.float64) / 255
    real, dual = bones[index, :4], bones[index, 4:]
    sign = np.where((real * real[:, :1]).sum(-1) < 0, -1.0, 1.0)
    w = (weight * sign)[..., None]
    real, dual = (w * real).sum(1), (w * dual).sum(1)
    n = np.linalg.norm(real, axis=-1, keepdims=True)
    real, dual = real / n, dual / n
    conj = np.concatenate([-real[:, :3], real[:, 3:]], -1)
    t = 2 * qmul(dual, conj)[:, :3]
    return rotate(real, rest) + t


def matrices(q):
    """Rotation matrices of (x, y, z, w) quaternions."""
    x, y, z, w = q[:, 0], q[:, 1], q[:, 2], q[:, 3]
    return np.stack([
        np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)], -1),
        np.stack([2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)], -1),
        np.stack([2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)], -1),
    ], 1)


def main(resources, folder):
    rest, faces, skin = bindfile.read_mesh(resources / "MochiOne.mesh")
    binding = bindfile.read_bind(resources / "MochiOne.bind")
    bones = np.fromfile(folder / "bind-bones.bin", "<f4").reshape(-1, 8).astype(np.float64)
    splats = np.fromfile(folder / "bind-splats.bin", "<f4").reshape(-1, 12).astype(np.float64)
    posed = skin_vertices(rest.astype(np.float64), skin, bones)
    centres, axes = (t.numpy() for t in bindfile.pose(binding, rest, faces, posed))
    gpu = splats[binding["bound"]]
    gap = np.linalg.norm(gpu[:, :3] - centres, axis=1) * 1000
    q = gpu[:, [9, 10, 11, 8]]
    gpu_axes = matrices(q / np.linalg.norm(q, axis=1, keepdims=True)) * np.exp(gpu[:, 4:7])[:, None, :]
    cov_gpu = gpu_axes @ gpu_axes.transpose(0, 2, 1)
    cov_ref = axes @ axes.transpose(0, 2, 1)
    shape = np.linalg.norm(cov_gpu - cov_ref, axis=(1, 2)) / np.linalg.norm(cov_ref, axis=(1, 2))
    print(f"{len(gpu)} bound splats")
    print(f"centre gap mm: median {np.median(gap):.4f}  99% {np.percentile(gap, 99):.4f}  max {gap.max():.4f}")
    print(f"shape (relative covariance gap): median {np.median(shape):.4f}  99% {np.percentile(shape, 99):.4f}  "
          f"max {shape.max():.4f}")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]).expanduser())
