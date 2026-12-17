"""Top-down render of a terrain stage heightmap dumped by tools/smoke/maps.luau.

Usage: python3 tools/maps/render_terrain.py heightmap.json out.png
Up = -Z (defenders), down = +Z (attackers). Brightness = height of the top walkable
surface below y 128; contour lines every 10 studs. Blue/green dots = Immune/Pathogen
spawns, yellow rings = objectives, white dots = colliding parts.
"""
import json, sys
from PIL import Image, ImageDraw

data = json.load(open(sys.argv[1]))
cols = {}
for item in data["cols"].split(";"):
    if not item:
        continue
    x, z, y = item.split(",")
    cols[(int(x), int(z))] = float(y)
xs = [k[0] for k in cols]; zs = [k[1] for k in cols]
x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
S = 3  # px per voxel column
W, H = (x1 - x0 + 1) * S, (z1 - z0 + 1) * S
img = Image.new("RGB", (W, H), (20, 10, 14))
px = img.load()
ys = sorted(cols.values()); lo, hi = ys[0], ys[-1]
def colour(y):
    t = max(0.0, min(1.0, (y - lo) / max(hi - lo, 1)))
    return (int(70 + 185 * t), int(30 + 120 * t), int(40 + 100 * t))
for (x, z), y in cols.items():
    c = colour(y)
    for dx in range(S):
        for dz in range(S):
            px[(x - x0) * S + dx, (z - z0) * S + dz] = c
draw = ImageDraw.Draw(img)
for (x, z), y in cols.items():
    band = int(y // 10)
    for nx, nz in ((x + 1, z), (x, z + 1)):
        if (nx, nz) in cols and int(cols[(nx, nz)] // 10) != band:
            draw.point(((x - x0) * S, (z - z0) * S), fill=(255, 255, 255))
def to_px(x, z):
    return ((x / 4 - x0) * S, (z / 4 - z0) * S)
for m in data["markers"]:
    X, Y = to_px(m["x"], m["z"])
    k = m["k"]
    if k == "P":
        draw.point((X, Y), fill=(230, 230, 230))
    elif k.startswith("S"):
        col = (80, 160, 255) if "Immune" in k else (120, 230, 80)
        draw.ellipse((X - 3, Y - 3, X + 3, Y + 3), fill=col)
    elif k.startswith("O"):
        draw.ellipse((X - 20, Y - 20, X + 20, Y + 20), outline=(255, 220, 60), width=2)
        draw.text((X + 22, Y - 6), k[1:], fill=(255, 220, 60))
img.save(sys.argv[2])
print("height range", lo, hi, "size", W, H)
