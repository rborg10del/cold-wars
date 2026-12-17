"""Generate the organic meshes for COLD WARS as glTF (.glb) with PBR textures.

    pip install numpy pillow trimesh
    python3 tools/meshes/generate_meshes.py assets/meshes [--pngs]

Every mesh is procedural (no external assets). Each .glb embeds a base colour, normal and
metallic-roughness texture, so Studio's 3D Importer turns it into a MeshPart with a
SurfaceAppearance. With --pngs the same maps are also written as loose PNGs.

Orientation convention (matches Roblox cylinders, so a mesh drops into a part that the
code sizes with Size = (length, width, width)): long axis = +X, centred on the origin.
"""

import io
import os
import sys

import numpy as np
import trimesh
from PIL import Image

RNG = np.random.default_rng(1337)
WRITE_PNGS = "--pngs" in sys.argv
TEX = 512


# ── textures ─────────────────────────────────────────────────────────────────
def tile_noise(size, beta, seed):
    """Tileable fractal noise in 0..1 (1/f^beta spectrum)."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((size, size))
    f = np.fft.fftfreq(size)
    fx, fy = np.meshgrid(f, f)
    radius = np.sqrt(fx * fx + fy * fy)
    radius[0, 0] = 1
    spectrum = np.fft.fft2(white) / radius**beta
    spectrum[0, 0] = 0
    n = np.real(np.fft.ifft2(spectrum))
    return (n - n.min()) / (n.max() - n.min())


def cells(size, count, seed):
    """Tileable Worley-ish cell pattern (distance to nearest point) in 0..1."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * size
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    best = np.full((size, size), 1e9, np.float32)
    for px, py in pts:
        dx = np.abs(x - px)
        dy = np.abs(y - py)
        dx = np.minimum(dx, size - dx)
        dy = np.minimum(dy, size - dy)
        best = np.minimum(best, np.sqrt(dx * dx + dy * dy))
    return best / best.max()


def normal_map(height, strength):
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-gx, gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def to_rgb(colour_a, colour_b, t):
    a = np.array(colour_a, np.float32)
    b = np.array(colour_b, np.float32)
    return np.clip(a + (b - a) * t[..., None], 0, 255).astype(np.uint8)


def material_maps(style, seed):
    """Returns (base colour RGB, normal RGB, metallic-roughness RGB) uint8 images."""
    broad = tile_noise(TEX, 1.6, seed)
    fine = tile_noise(TEX, 0.9, seed + 1)
    s = style
    if s["pattern"] == "cells":
        c = cells(TEX, s.get("cells", 60), seed + 2)
        height = 0.6 * (1 - c) ** 2 + 0.3 * fine + 0.1 * broad
    elif s["pattern"] == "rings":  # hair cuticle scales along U
        u = np.linspace(0, 1, TEX, endpoint=False)[None, :]
        height = 0.6 * ((u * s.get("rings", 40) + broad * 0.6) % 1.0) + 0.4 * fine
    elif s["pattern"] == "glossy":
        height = 0.7 * broad + 0.3 * fine
    else:
        height = 0.5 * broad + 0.5 * fine
    colour = to_rgb(s["a"], s["b"], np.clip(0.65 * broad + 0.35 * height, 0, 1))
    if "vein" in s:  # thin dark capillary lines
        v = cells(TEX, 26, seed + 7)
        lines = np.clip(1 - np.abs(v - 0.18) * 40, 0, 1)
        colour = (colour * (1 - lines[..., None] * 0.55) + np.array(s["vein"]) * lines[..., None] * 0.55).astype(
            np.uint8
        )
    normal = normal_map(height, s.get("bump", 6.0))
    rough = np.clip(s["rough"] + (fine - 0.5) * s.get("rough_var", 0.2), 0.02, 1)
    mr = np.dstack([np.zeros_like(rough), rough, np.zeros_like(rough)])  # glTF: G = roughness, B = metal
    return colour, normal, (mr * 255).astype(np.uint8)


# ── geometry ─────────────────────────────────────────────────────────────────
def grid(fn, nu, nv, wrap_u=True):
    """Parametric surface fn(u, v) -> xyz over u, v in 0..1 with UVs. Returns (verts, faces, uv)."""
    us = np.linspace(0, 1, nu + 1)
    vs = np.linspace(0, 1, nv + 1)
    U, V = np.meshgrid(us, vs, indexing="ij")
    P = fn(U, V)
    verts = P.reshape(-1, 3)
    uv = np.dstack([U, V]).reshape(-1, 2)
    faces = []
    for i in range(nu):
        for j in range(nv):
            a = i * (nv + 1) + j
            b = (i + 1) * (nv + 1) + j
            faces.append([a, b, b + 1])
            faces.append([a, b + 1, a + 1])
    return verts, np.array(faces), uv


def wobble(points, amount, freq, seed, count=8):
    """Smooth 3D displacement along the radial direction (sum of random plane waves)."""
    rng = np.random.default_rng(seed)
    d = np.zeros(points.shape[:-1])
    for _ in range(count):
        direction = rng.standard_normal(3)
        direction /= np.linalg.norm(direction)
        d += np.sin(points @ direction * freq * rng.uniform(0.6, 1.6) + rng.uniform(0, 6.28))
    return d / np.sqrt(count) * amount


def sphere(center, radius, n=48, squash=(1, 1, 1), bump=0.0, bump_freq=3.0, seed=0):
    def fn(U, V):
        th = U * 2 * np.pi
        ph = V * np.pi
        p = np.stack([np.sin(ph) * np.cos(th), np.cos(ph), np.sin(ph) * np.sin(th)], -1)
        r = radius * (1 + wobble(p, bump, bump_freq, seed)) if bump else radius
        r = np.asarray(r)[..., None] if np.ndim(r) else r
        return p * r * np.array(squash) + np.array(center)

    return grid(fn, n, n // 2)


def tube(path_fn, radius_fn, nu=40, nv=14, bump=0.0, seed=0):
    """Tube along path_fn(t) (t 0..1) with radius_fn(t); u runs along the length."""

    def fn(U, V):
        t = U
        p = path_fn(t)
        eps = 1e-3
        tangent = path_fn(np.clip(t + eps, 0, 1)) - path_fn(np.clip(t - eps, 0, 1))
        tangent /= np.linalg.norm(tangent, axis=-1, keepdims=True)
        helper = np.zeros_like(tangent)
        helper[..., 1] = 1
        side = np.cross(tangent, helper)
        side /= np.linalg.norm(side, axis=-1, keepdims=True) + 1e-9
        up = np.cross(side, tangent)
        a = V * 2 * np.pi
        ring = np.cos(a)[..., None] * side + np.sin(a)[..., None] * up
        r = radius_fn(t)
        if bump:
            r = r * (1 + wobble(p + ring * 0.3, bump, 6, seed))
        return p + ring * r[..., None]

    return grid(fn, nu, nv)


def merge(parts):
    verts, faces, uvs, offset = [], [], [], 0
    for v, f, uv in parts:
        verts.append(v)
        faces.append(f + offset)
        uvs.append(uv)
        offset += len(v)
    return np.vstack(verts), np.vstack(faces), np.vstack(uvs)


def normalise_x(verts):
    """Centre on the origin; longest axis already along X."""
    lo, hi = verts.min(0), verts.max(0)
    return verts - (lo + hi) / 2


# ── meshes ───────────────────────────────────────────────────────────────────
def cilium():
    path = lambda t: np.stack([t * 1.0, 0.06 * np.sin(t * 2.4) * t, 0 * t], -1)
    stalk = tube(path, lambda t: 0.045 * (1 - 0.55 * t) * np.sqrt(np.clip(1 - t**8, 0, 1)) + 0.004, 48, 12)
    return merge([stalk, sphere((0.0, 0, 0), 0.047, 16)])  # rounded root


def nasal_hair():
    path = lambda t: np.stack([t, 0.08 * t**2 + 0.015 * np.sin(t * 9), 0.03 * np.sin(t * 3.1)], -1)
    radius = lambda t: 0.05 * (1 - 0.8 * t**1.5) * np.sqrt(np.clip(1 - t**10, 0, 1)) + 0.003
    root = sphere((0.0, 0, 0), 0.075, 24, (1, 0.6, 1))
    return merge([tube(path, radius, 64, 14, 0.04, 3), root])


def red_blood_cell():
    """Biconcave disc (Evans–Fung profile), axis = X."""

    def fn(U, V):
        a = U * 2 * np.pi
        side = np.where(V < 0.5, 1.0, -1.0)
        r = np.where(V < 0.5, V * 2, (1 - V) * 2)  # 0 → 1 → 0 across top then bottom
        r = np.clip(r, 0, 1)
        h = np.sqrt(np.clip(1 - r * r, 0, 1)) * (0.104 + 1.0 * r * r - 0.65 * r**4) * 0.5
        h = np.maximum(h, 0.008 * (1 - r))
        return np.stack([side * h, r * np.cos(a) * 0.5, r * np.sin(a) * 0.5], -1)

    return grid(fn, 48, 32)


def alveolus_cluster():
    parts = []
    rng = np.random.default_rng(5)
    for i in range(9):
        c = rng.normal(0, 0.28, 3) * np.array([1.2, 0.6, 1.0])
        parts.append(sphere(tuple(c), rng.uniform(0.22, 0.34), 32, bump=0.05, bump_freq=4, seed=i))
    parts.append(tube(lambda t: np.stack([-0.8 + t * 0.6, -0.1 + 0 * t, 0 * t], -1), lambda t: 0.08 + 0 * t, 16, 10))
    return merge(parts)


def mucus_blob():
    return sphere((0, 0, 0), 0.5, 56, (1.25, 0.45, 1.0), bump=0.12, bump_freq=2.5, seed=11)


def skin_flake():
    def fn(U, V):
        x = (U - 0.5) * 1.0
        z = (V - 0.5) * 0.7
        y = 0.25 * x * x + 0.12 * np.sin(z * 5) * x + 0.05 * np.sin(U * 13 + V * 7)
        edge = 1 - np.clip(np.maximum(np.abs(U - 0.5) * 2, np.abs(V - 0.5) * 2) ** 6, 0, 1)
        return np.stack([x, y * edge + 0.01, z], -1)

    top = grid(fn, 32, 24)
    bottom = (top[0] - np.array([0, 0.02, 0]), top[1][:, ::-1], top[2])
    return merge([top, bottom])


def virus_capsid():
    ico = trimesh.creation.icosphere(subdivisions=3, radius=0.38)
    # Facet the capsid: pull vertices toward the 20 icosahedron faces.
    base = trimesh.creation.icosahedron()
    v = ico.vertices
    proj = v @ base.face_normals.T
    best = base.face_normals[np.argmax(proj, 1)]
    v = v / np.linalg.norm(v, axis=1, keepdims=True)
    v = (0.7 * v + 0.3 * best) * 0.38
    capsid = (v, ico.faces, np.c_[np.arctan2(v[:, 2], v[:, 0]) / 6.283 + 0.5, v[:, 1] / 0.76 + 0.5])
    parts = [capsid]
    for n in trimesh.creation.icosphere(subdivisions=1).vertices:  # 42 spikes
        n = n / np.linalg.norm(n)
        path = lambda t, n=n: (0.34 + t[..., None] * 0.16) * n
        parts.append(tube(path, lambda t: 0.012 + 0 * t, 6, 8))
        parts.append(sphere(tuple(n * 0.51), 0.032, 12))
    return merge(parts)


def leukocyte():
    body = sphere((0, 0, 0), 0.48, 64, bump=0.07, bump_freq=7, seed=21)
    parts = [body]
    rng = np.random.default_rng(22)
    for _ in range(26):  # microvilli / ruffles
        n = rng.standard_normal(3)
        n /= np.linalg.norm(n)
        path = lambda t, n=n: (0.44 + t[..., None] * 0.08) * n
        parts.append(tube(path, lambda t: 0.02 * (1 - 0.6 * t) + 0.004, 6, 8))
    return merge(parts)


def bacterium():
    def fn(U, V):  # capsule along X
        a = V * 2 * np.pi
        x = (U - 0.5) * 1.0
        cap = np.clip((np.abs(x) - 0.3) / 0.2, 0, 1)
        r = 0.2 * np.sqrt(np.clip(1 - cap * cap, 0, 1))
        return np.stack([x, r * np.cos(a), r * np.sin(a)], -1)

    parts = [grid(fn, 48, 24)]
    rng = np.random.default_rng(31)
    for _ in range(18):  # pili
        x0 = rng.uniform(-0.3, 0.3)
        a = rng.uniform(0, 6.28)
        n = np.array([0, np.cos(a), np.sin(a)])
        path = lambda t, x0=x0, n=n: np.array([x0, 0, 0]) + (0.19 + t[..., None] * 0.12) * n
        parts.append(tube(path, lambda t: 0.006 + 0 * t, 4, 6))
    return merge(parts)


STYLES = {
    "Cilium": dict(pattern="rings", rings=30, a=(238, 196, 204), b=(255, 228, 232), rough=0.45, bump=3),
    "NasalHair": dict(pattern="rings", rings=60, a=(58, 40, 34), b=(110, 82, 66), rough=0.35, bump=5),
    "RedBloodCell": dict(pattern="glossy", a=(150, 18, 30), b=(220, 50, 58), rough=0.3, bump=2),
    "Alveolus": dict(pattern="cells", cells=40, a=(232, 150, 162), b=(255, 206, 214), vein=(170, 30, 50), rough=0.4),
    "MucusBlob": dict(pattern="glossy", a=(150, 200, 90), b=(210, 236, 140), rough=0.08, rough_var=0.08, bump=3),
    "SkinFlake": dict(pattern="cells", cells=90, a=(226, 206, 180), b=(250, 238, 222), rough=0.8, bump=8),
    "VirusCapsid": dict(pattern="cells", cells=50, a=(70, 170, 70), b=(160, 236, 120), rough=0.35, bump=5),
    "Leukocyte": dict(pattern="cells", cells=120, a=(222, 222, 236), b=(250, 248, 255), vein=(160, 140, 200), rough=0.4),
    "Bacterium": dict(pattern="noise", a=(170, 110, 60), b=(220, 170, 100), rough=0.5, bump=4),
}

BUILDERS = {
    "Cilium": cilium,
    "NasalHair": nasal_hair,
    "RedBloodCell": red_blood_cell,
    "Alveolus": alveolus_cluster,
    "MucusBlob": mucus_blob,
    "SkinFlake": skin_flake,
    "VirusCapsid": virus_capsid,
    "Leukocyte": leukocyte,
    "Bacterium": bacterium,
}


def png(image):
    return Image.fromarray(image)


def build(name, out_dir, seed):
    verts, faces, uv = BUILDERS[name]()
    verts = normalise_x(verts)
    mesh = trimesh.Trimesh(verts, faces, process=False)
    mesh.fix_normals()
    colour, normal, mr = material_maps(STYLES[name], seed)
    material = trimesh.visual.material.PBRMaterial(
        name=name,
        baseColorTexture=png(colour),
        normalTexture=png(normal),
        metallicRoughnessTexture=png(mr),
        metallicFactor=1.0,
        roughnessFactor=1.0,
    )
    mesh.visual = trimesh.visual.TextureVisuals(uv=uv[: len(mesh.vertices)], material=material)
    mesh.export(os.path.join(out_dir, f"{name}.glb"))
    if WRITE_PNGS:  # loose maps, for setting up a SurfaceAppearance by hand
        for suffix, image in (("Color", colour), ("Normal", normal)):
            png(image).save(os.path.join(out_dir, f"{name}_{suffix}.png"))
        png(mr[..., 1]).save(os.path.join(out_dir, f"{name}_Roughness.png"))
    size = verts.max(0) - verts.min(0)
    return len(mesh.faces), size


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out_dir = args[0] if args else "assets/meshes"
    os.makedirs(out_dir, exist_ok=True)
    for i, name in enumerate(BUILDERS):
        tris, size = build(name, out_dir, 100 + i * 10)
        print(f"{name:13s} {tris:6d} tris  size {size[0]:.2f} x {size[1]:.2f} x {size[2]:.2f}")


if __name__ == "__main__":
    main()
