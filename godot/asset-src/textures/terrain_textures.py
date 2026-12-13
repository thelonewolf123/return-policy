"""Procedural PBR terrain textures for Saint's Rest (original, CC0-style project asset).

Generates four seamless (tileable) material sets for Terrain3D:
    grass, dirt, rock, sand
Each set is two RGBA PNGs, the layout Terrain3D's texture assets expect:
    <id>_albedo_height.png   RGB = sRGB albedo, A = height (for height blending)
    <id>_normal_rough.png    RGB = OpenGL (Y+) tangent normal, A = roughness

Brief: grounded, slightly desaturated temperate palette (meadow grass with
dry straw flecks, compact brown soil with pebbles, layered grey sandstone with
cracks, pale river sand with ripples). Albedo stays in physically plausible
ranges (no value above ~0.55 linear) so ACES/AgX tonemapping reads correctly.

Run from godot/ with any Python that has numpy (Blender's bundled one works):
    /opt/bpyenv/bin/python asset-src/textures/terrain_textures.py assets/textures/terrain
Deterministic: fixed seeds, so outputs are byte-stable for a given numpy.
"""

import os
import struct
import sys
import zlib

import numpy as np

SIZE = 512


def write_png(path, rgba):
    """Minimal RGBA8 PNG writer (no PIL dependency)."""
    h, w, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def fbm(rng, beta, lo=1.0, hi=None, aniso=(1.0, 1.0)):
    """Seamless fractal noise: white noise shaped by a 1/f^beta spectrum."""
    white = rng.standard_normal((SIZE, SIZE))
    fy = np.fft.fftfreq(SIZE)[:, None] * SIZE * aniso[1]
    fx = np.fft.fftfreq(SIZE)[None, :] * SIZE * aniso[0]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    amp = 1.0 / np.power(f, beta)
    amp[f < lo] = 0.0
    if hi is not None:
        amp[f > hi] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * amp))
    out -= out.min()
    out /= max(out.max(), 1e-9)
    return out


def cells(rng, count, radius_px):
    """Seamless pebble/blob field: distance-to-nearest of jittered points."""
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    field = np.zeros((SIZE, SIZE), np.float32)
    pts = rng.uniform(0, SIZE, (count, 2))
    radii = rng.uniform(0.5, 1.0, count) * radius_px
    for (px, py), r in zip(pts, radii):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, SIZE - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, SIZE - dy)
        d = np.sqrt(dx * dx + dy * dy) / r
        field = np.maximum(field, np.clip(1.0 - d * d, 0.0, 1.0))
    return field


def normal_from_height(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def lerp(a, b, t):
    return a + (b - a) * t[..., None]


def col(hexstr):
    hexstr = hexstr.lstrip("#")
    return np.array([int(hexstr[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def pack(albedo, height, normal, rough):
    a = np.concatenate([np.clip(albedo, 0, 1), np.clip(height, 0, 1)[..., None]], axis=-1)
    n = np.concatenate([np.clip(normal, 0, 1), np.clip(rough, 0, 1)[..., None]], axis=-1)
    return (a * 255.0 + 0.5).astype(np.uint8), (n * 255.0 + 0.5).astype(np.uint8)


def grass(rng):
    macro = fbm(rng, 1.6, lo=1, hi=24)
    blades = fbm(rng, 0.6, lo=40, aniso=(0.25, 1.0))
    fine = fbm(rng, 0.8, lo=60)
    straw = np.clip((fbm(rng, 1.1, lo=8, hi=90) - 0.62) * 5.0, 0, 1)
    h = np.clip(blades * 0.55 + fine * 0.25 + macro * 0.2, 0, 1)
    base = lerp(np.broadcast_to(col("#3a4a22"), (SIZE, SIZE, 3)), np.broadcast_to(col("#5f6e33"), (SIZE, SIZE, 3)), macro)
    base = lerp(base, np.broadcast_to(col("#8c8450"), (SIZE, SIZE, 3)), straw * 0.55)
    base *= (0.72 + 0.4 * h)[..., None]
    soil = np.clip((0.22 - h) * 4.0, 0, 1)
    base = lerp(base, np.broadcast_to(col("#4a3c2a"), (SIZE, SIZE, 3)), soil)
    rough = 0.86 + 0.1 * (1.0 - h)
    return pack(base, h, normal_from_height(h, 5.0), rough)


def dirt(rng):
    macro = fbm(rng, 1.7, lo=1, hi=20)
    fine = fbm(rng, 0.9, lo=30)
    peb = cells(rng, 420, 4.5)
    h = np.clip(macro * 0.4 + fine * 0.3 + peb * 0.4, 0, 1)
    base = lerp(np.broadcast_to(col("#4b3a28"), (SIZE, SIZE, 3)), np.broadcast_to(col("#6e573c"), (SIZE, SIZE, 3)), macro)
    tone = fbm(rng, 1.2, lo=4)
    pebble_col = lerp(np.broadcast_to(col("#57524a"), (SIZE, SIZE, 3)), np.broadcast_to(col("#6f685c"), (SIZE, SIZE, 3)), tone)
    base = lerp(base, pebble_col, np.clip(peb * 1.3, 0, 1) * 0.8)
    base *= (0.8 + 0.3 * fine)[..., None]
    rough = 0.93 - peb * 0.08
    return pack(base, h, normal_from_height(h, 5.0), rough)


def rock(rng):
    macro = fbm(rng, 1.9, lo=1, hi=16)
    strata = fbm(rng, 1.4, lo=1, aniso=(0.08, 1.0))
    ridged = 1.0 - np.abs(fbm(rng, 1.3, lo=3) * 2.0 - 1.0)
    cracks = np.clip((ridged - 0.9) * 10.0, 0, 1)
    fine = fbm(rng, 0.8, lo=50)
    h = np.clip(macro * 0.45 + strata * 0.35 + fine * 0.2 - cracks * 0.35, 0, 1)
    base = lerp(np.broadcast_to(col("#5c5a55"), (SIZE, SIZE, 3)), np.broadcast_to(col("#8a857a"), (SIZE, SIZE, 3)), strata)
    base = lerp(base, np.broadcast_to(col("#6f6250"), (SIZE, SIZE, 3)), macro * 0.4)
    lichen = np.clip((fbm(rng, 1.3, lo=6) - 0.7) * 4.0, 0, 1)
    base = lerp(base, np.broadcast_to(col("#6b6e4a"), (SIZE, SIZE, 3)), lichen * 0.5)
    base *= (1.0 - cracks * 0.55)[..., None]
    base *= (0.82 + 0.3 * fine)[..., None]
    rough = 0.72 + 0.2 * fine + cracks * 0.08
    return pack(base, h, normal_from_height(h, 9.0), rough)


def sand(rng):
    macro = fbm(rng, 1.6, lo=1, hi=16)
    grain = fbm(rng, 0.4, lo=90)
    yy = np.mgrid[0:SIZE, 0:SIZE][0].astype(np.float32)
    warp = fbm(rng, 1.8, lo=1, hi=8)
    ripples = np.sin((yy / SIZE * 22.0 + warp * 3.0) * 2.0 * np.pi) * 0.5 + 0.5
    h = np.clip(ripples * 0.45 + grain * 0.3 + macro * 0.25, 0, 1)
    base = lerp(np.broadcast_to(col("#9c8a66"), (SIZE, SIZE, 3)), np.broadcast_to(col("#b9a681"), (SIZE, SIZE, 3)), macro)
    dark = np.clip((fbm(rng, 0.7, lo=70) - 0.75) * 5, 0, 1)
    base = lerp(base, np.broadcast_to(col("#5d5446"), (SIZE, SIZE, 3)), dark * 0.6)
    base *= (0.9 + 0.15 * grain)[..., None]
    rough = 0.95 - ripples * 0.04
    return pack(base, h, normal_from_height(h, 3.0), rough)


def main():
    out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else (sys.argv[1] if len(sys.argv) > 1 else "assets/textures/terrain")
    os.makedirs(out_dir, exist_ok=True)
    for i, (name, fn) in enumerate([("grass", grass), ("dirt", dirt), ("rock", rock), ("sand", sand)]):
        rng = np.random.default_rng(7100 + i)
        albedo, normal = fn(rng)
        write_png(os.path.join(out_dir, name + "_albedo_height.png"), albedo)
        write_png(os.path.join(out_dir, name + "_normal_rough.png"), normal)
        print("EXPORTED", name, albedo.shape)


if __name__ == "__main__":
    main()
