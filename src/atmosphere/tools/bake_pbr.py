"""Bakes seamless 1024x1024 PBR textures (RG normal, B roughness, A AO) to PNGs.
Run bake_pbr.gd afterwards to pack them into mipmapped Godot .res ImageTextures."""
import os
import sys
import numpy as np
from PIL import Image

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
N = 1024
rng = np.random.default_rng(42)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def spectral(n, beta, lo, hi=1e9, aniso=(1.0, 1.0)):
    fx = np.fft.fftfreq(n) * n * aniso[0]
    fy = np.fft.fftfreq(n) * n * aniso[1]
    FX, FY = np.meshgrid(fx, fy)
    f = np.hypot(FX, FY)
    amp = np.where((f >= lo) & (f <= hi), np.maximum(f, 1e-6) ** (-beta * 0.5), 0.0)
    z = np.fft.fft2(rng.standard_normal((n, n))) * amp
    a = np.real(np.fft.ifft2(z)).astype(np.float32)
    s = a.std()
    return a / s if s > 1e-8 else a


def norm01(a, lo_pct=1.0, hi_pct=99.0):
    lo, hi = np.percentile(a, [lo_pct, hi_pct])
    return np.clip((a - lo) / max(hi - lo, 1e-6), 0.0, 1.0).astype(np.float32)


def box_blur(a, passes=1):
    out = a.astype(np.float32)
    for _ in range(passes):
        out = (
            out * 4.0
            + (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) * 2.0
            + np.roll(np.roll(out, 1, 0), 1, 1)
            + np.roll(np.roll(out, 1, 0), -1, 1)
            + np.roll(np.roll(out, -1, 0), 1, 1)
            + np.roll(np.roll(out, -1, 0), -1, 1)
        ) / 16.0
    return out


def worley(n, cells, jitter=0.78, warp_x=None, warp_y=None):
    """Seamless periodic Voronoi (f1, f2, cell_id) on an n x n grid with cells x cells seeds."""
    pts_x = (np.arange(cells)[None, :] + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter).astype(np.float32)
    pts_y = (np.arange(cells)[:, None] + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter).astype(np.float32)
    cell_val = rng.random((cells, cells)).astype(np.float32)

    gy, gx = np.mgrid[0:n, 0:n].astype(np.float32)
    u = (gx * (cells / n)) % cells
    v = (gy * (cells / n)) % cells
    if warp_x is not None:
        u = (u + warp_x) % cells
        v = (v + warp_y) % cells

    cx0 = np.floor(u).astype(np.int32)
    cy0 = np.floor(v).astype(np.int32)

    f1 = np.full((n, n), 1e9, np.float32)
    f2 = np.full((n, n), 1e9, np.float32)
    cid = np.zeros((n, n), np.float32)

    for dy in (-1, 0, 1):
        ny = (cy0 + dy) % cells
        for dx in (-1, 0, 1):
            nx = (cx0 + dx) % cells
            px = pts_x[ny, nx]
            py = pts_y[ny, nx]
            ddx = u - px
            ddx -= np.round(ddx / cells) * cells
            ddy = v - py
            ddy -= np.round(ddy / cells) * cells
            d = np.sqrt(ddx * ddx + ddy * ddy)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            f1 = np.where(closer, d, f1)
            cid = np.where(closer, cell_val[ny, nx], cid)
    return f1, f2, cid


def scharr_normals(h, strength):
    """Isotropic 3x3 Scharr gradient -> tangent-space normal RG in [0, 1].
    +X = right (+ix), +Y = down (+iy, matching Godot UV.y up on walls and +Z on roads)."""
    gx = (
        3.0 * (np.roll(np.roll(h, -1, 1), -1, 0) - np.roll(np.roll(h, 1, 1), -1, 0))
        + 10.0 * (np.roll(h, -1, 1) - np.roll(h, 1, 1))
        + 3.0 * (np.roll(np.roll(h, -1, 1), 1, 0) - np.roll(np.roll(h, 1, 1), 1, 0))
    ) * (strength / 32.0)
    gy = (
        3.0 * (np.roll(np.roll(h, -1, 0), -1, 1) - np.roll(np.roll(h, 1, 0), -1, 1))
        + 10.0 * (np.roll(h, -1, 0) - np.roll(h, 1, 0))
        + 3.0 * (np.roll(np.roll(h, -1, 0), 1, 1) - np.roll(np.roll(h, 1, 0), 1, 1))
    ) * (strength / 32.0)
    inv_l = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nx = -gx * inv_l * 0.5 + 0.5
    ny = -gy * inv_l * 0.5 + 0.5
    return nx, ny


def save_rgba(name, r, g, b, a):
    arr = np.clip(np.dstack([r, g, b, a]), 0.0, 1.0)
    img = Image.fromarray((arr * 255.0 + 0.5).astype(np.uint8), "RGBA")
    path = os.path.join(OUT, f"{name}.png")
    img.save(path)
    print(f"baked {path} ({img.size[0]}x{img.size[1]})")


# ---------------------------------------------------------------------------
# 1. asphalt_pbr.res (1024x1024 seamless)
#    RG: micro-aggregate + coarse basalt chips + tar cracks normal map
#    B:  roughness variation (burnished stone crowns & tar seal vs gritty binder)
#    A:  tar-seam & crack / stone-crevice AO mask (1 = open, 0 = deep crack)
# ---------------------------------------------------------------------------
def bake_asphalt_pbr():
    # Multi-scale crushed aggregate stones (Voronoi pebbles)
    f1_c, f2_c, id_c = worley(N, 96, jitter=0.82)
    edge_c = f2_c - f1_c
    stone_c = smoothstep(0.03, 0.20, edge_c) * smoothstep(0.68, 0.25, f1_c) * (0.65 + 0.35 * id_c)
    stone_c = np.where(id_c > 0.22, stone_c, stone_c * 0.35)

    f1_m, f2_m, id_m = worley(N, 176, jitter=0.85)
    edge_m = f2_m - f1_m
    stone_m = smoothstep(0.03, 0.22, edge_m) * smoothstep(0.66, 0.24, f1_m) * (0.60 + 0.40 * id_m)

    # Fine mineral grit (band-limited so it mipmaps cleanly without shimmer)
    grit = norm01(spectral(N, 0.8, 36, 220))
    macro_h = norm01(spectral(N, 2.4, 2, 18))
    mid_h = norm01(spectral(N, 1.8, 12, 54))

    # Branched tar-sealed cracks (organic warped Worley edges, gentle angular meandering)
    wx1 = spectral(N, 2.8, 1, 7) * 0.14 + spectral(N, 1.8, 10, 26) * 0.022
    wy1 = spectral(N, 2.8, 1, 7) * 0.14 + spectral(N, 1.8, 10, 26) * 0.022
    c1_f1, c1_f2, c1_id = worley(N, 4, jitter=0.72, warp_x=wx1, warp_y=wy1)
    c1_d = c1_f2 - c1_f1
    # Only activate ~65% of crack borders so cracks feel like real tar-repaired seams, not uniform tiles
    crack_mask_1 = smoothstep(0.34, 0.60, norm01(spectral(N, 2.5, 1, 8)))
    primary_groove = (1.0 - smoothstep(0.004, 0.018, c1_d)) * crack_mask_1
    tar_bead = smoothstep(0.010, 0.026, c1_d) * (1.0 - smoothstep(0.026, 0.056, c1_d)) * crack_mask_1

    # Secondary hairline alligator cracks in localized weathered patches
    wx2 = spectral(N, 2.6, 2, 12) * 0.12 + spectral(N, 1.6, 14, 34) * 0.025
    wy2 = spectral(N, 2.6, 2, 12) * 0.12 + spectral(N, 1.6, 14, 34) * 0.025
    c2_f1, c2_f2, _ = worley(N, 9, jitter=0.78, warp_x=wx2, warp_y=wy2)
    c2_d = c2_f2 - c2_f1
    crack_mask_2 = smoothstep(0.56, 0.80, norm01(spectral(N, 2.4, 2, 12)))
    hairline = (1.0 - smoothstep(0.005, 0.026, c2_d)) * crack_mask_2

    # Composite heightfield
    stone_relief = np.maximum(stone_c * 0.95, stone_m * 0.65)
    h = (
        0.24 * macro_h
        + 0.14 * mid_h
        + 0.44 * stone_relief
        + 0.14 * grit * (1.0 - 0.55 * stone_relief)
        + 0.14 * tar_bead
        - 0.52 * primary_groove
        - 0.24 * hairline
    )
    h = box_blur(h, passes=1)

    nx, ny = scharr_normals(h, strength=14.0)

    # Roughness variation (B): stone crowns burnished smoother, binder & pits gritty, tar seal glossy
    rough = (
        0.84
        - 0.24 * smoothstep(0.35, 0.85, stone_c) * (0.6 + 0.4 * id_c)
        - 0.12 * smoothstep(0.40, 0.85, stone_m)
        + 0.09 * (mid_h - 0.5)
        - 0.08 * (macro_h - 0.5)
    )
    rough = np.clip(rough * (1.0 - 0.62 * tar_bead) + 0.16 * tar_bead, 0.16, 0.98)
    rough = np.clip(rough + 0.10 * primary_groove, 0.16, 0.98)

    # AO / tar-seam & crevice dark mask (A): 1.0 open surface, lower in cracks & deep stone crevices
    crevice = smoothstep(0.18, 0.0, edge_c) * 0.18 + smoothstep(0.16, 0.0, edge_m) * 0.10
    ao = 1.0 - crevice - 0.10 * (1.0 - mid_h)
    ao *= 1.0 - 0.78 * primary_groove - 0.30 * tar_bead - 0.48 * hairline
    ao = np.clip(ao, 0.08, 1.0)

    save_rgba("asphalt_pbr", nx, ny, rough, ao)


# ---------------------------------------------------------------------------
# 2. facade_pbr.res (1024x1024 seamless)
#    16 running-bond masonry/ashlar courses x 8 blocks per course (128x64 px/block).
#    Aligns 1:1 with facade.gdshader brick (x/1.76, y/1.20) AND scales cleanly to
#    architectural limestone/granite ashlar (x/4.8, y/3.6)!
#    RG: beveled block & mortar + dressed stone/plaster normal map
#    B:  weathering / roughness variation
#    A:  mortar recess & surface relief AO
# ---------------------------------------------------------------------------
def bake_facade_pbr():
    COURSES = 16
    BLOCKS = 8
    gy, gx = np.mgrid[0:N, 0:N].astype(np.float32)

    # Slight organic hand-laid wobble (very subtle so courses stay crisp & architectural)
    wob_x = spectral(N, 2.5, 4, 24) * 0.9
    wob_y = spectral(N, 2.5, 4, 24) * 0.7
    u_px = (gx + wob_x) % N
    v_px = (gy + wob_y) % N

    row_h = N / COURSES  # 64.0 px
    blk_w = N / BLOCKS   # 128.0 px

    row_i = np.floor(v_px / row_h).astype(np.int32) % COURSES
    v_in = (v_px % row_h) / row_h  # [0, 1) within course

    # Running bond: odd rows shifted by half a block
    shift = (row_i % 2) * (blk_w * 0.5)
    u_shifted = (u_px + shift) % N
    col_i = np.floor(u_shifted / blk_w).astype(np.int32) % BLOCKS
    u_in = (u_shifted % blk_w) / blk_w  # [0, 1) within block

    # Distance to nearest horizontal & vertical joint in pixels
    dy_edge = np.minimum(v_in, 1.0 - v_in) * row_h
    dx_edge = np.minimum(u_in, 1.0 - u_in) * blk_w
    d_edge = np.minimum(dx_edge, dy_edge)

    # Recessed mortar groove (2.5 px half-width) + crisp architectural bevel (next 4.5 px)
    mortar_noise = norm01(spectral(N, 1.4, 20, 140)) * 0.9
    bevel = smoothstep(2.2 + mortar_noise * 0.8, 7.2 + mortar_noise * 0.6, d_edge)
    mortar_mask = 1.0 - smoothstep(1.8, 3.8, d_edge)

    # Per-block random height, subtle face tilt, and weathering roughness
    blk_h = rng.uniform(0.76, 1.04, (COURSES, BLOCKS)).astype(np.float32)
    blk_tx = rng.uniform(-0.08, 0.08, (COURSES, BLOCKS)).astype(np.float32)
    blk_ty = rng.uniform(-0.08, 0.08, (COURSES, BLOCKS)).astype(np.float32)
    blk_r = rng.uniform(-0.10, 0.10, (COURSES, BLOCKS)).astype(np.float32)

    bh = blk_h[row_i, col_i]
    tilt = blk_tx[row_i, col_i] * (u_in - 0.5) + blk_ty[row_i, col_i] * (v_in - 0.5)
    br = blk_r[row_i, col_i]

    # Subtle dressed stone / architectural plaster tooth (calm, painterly, no high-freq shimmer)
    stone_tooth = norm01(spectral(N, 1.8, 12, 96))
    fine_plaster = norm01(spectral(N, 1.2, 48, 180))
    weather_macro = norm01(spectral(N, 2.6, 2, 16))
    # Subtle vertical rain-drip / mineral streaks
    streaks = norm01(spectral(N, 2.2, 4, 32, aniso=(2.5, 0.45)))

    block_surface = bh + tilt + 0.14 * (stone_tooth - 0.5) + 0.05 * (fine_plaster - 0.5)
    mortar_surface = 0.14 + 0.09 * (fine_plaster - 0.5)
    h = mortar_surface + (block_surface - mortar_surface) * bevel
    h = box_blur(h, passes=1)

    nx, ny = scharr_normals(h, strength=13.0)

    # Roughness variation (B): rough mortar, varied honed/weathered stone blocks
    rough = (
        0.64
        + br
        + 0.14 * (weather_macro - 0.5)
        + 0.10 * (stone_tooth - 0.5)
        - 0.08 * (streaks - 0.5)
    )
    rough = rough * (1.0 - mortar_mask) + 0.93 * mortar_mask
    rough = np.clip(rough, 0.25, 0.98)

    # AO (A): recessed mortar groove + soft bevel crease + gentle pore depth
    ao = 0.34 + 0.66 * smoothstep(0.0, 0.85, bevel)
    ao *= 0.90 + 0.10 * stone_tooth
    ao *= 0.92 + 0.08 * weather_macro
    ao = np.clip(ao, 0.22, 1.0)

    save_rgba("facade_pbr", nx, ny, rough, ao)


# ---------------------------------------------------------------------------
# 3. sidewalk_pbr.res (1024x1024 seamless)
#    2x2 grid of 512x512 px concrete paving slabs (aligns 1:1 with sidewalk.gdshader
#    2.0 m grid when sampled at p / 4.0!).
#    RG: beveled concrete slab joints + broom finish + subtle pebble aggregate normals
#    B:  micro-roughness / foot-traffic polish / quartz pebble variation
#    A:  joint grime & hairline crack AO
# ---------------------------------------------------------------------------
def bake_sidewalk_pbr():
    SLABS = 2
    slab_px = N / SLABS  # 512.0 px
    gy, gx = np.mgrid[0:N, 0:N].astype(np.float32)

    # Tiny organic chip/wear along concrete joints
    chip = spectral(N, 1.6, 16, 110) * 1.4
    sx = (gx + chip * 0.5) % slab_px
    sy = (gy + chip * 0.5) % slab_px

    dx_j = np.minimum(sx, slab_px - sx)
    dy_j = np.minimum(sy, slab_px - sy)
    d_j = np.minimum(dx_j, dy_j)

    # Crisp concrete expansion joint (4 px half-width groove + 12 px rounded bullnose chamfer)
    joint_groove = 1.0 - smoothstep(3.0, 6.0, d_j)
    chamfer = smoothstep(3.5, 16.5, d_j)
    # Subtle picture-frame trowel border (16..34 px from edge) common on city sidewalks
    frame_line = (1.0 - smoothstep(0.0, 2.5, np.abs(d_j - 26.0))) * 0.14

    slab_ix = (gx // slab_px).astype(np.int32) % SLABS
    slab_iy = (gy // slab_px).astype(np.int32) % SLABS
    slab_h = np.array([[0.96, 1.02], [1.01, 0.94]], dtype=np.float32)[slab_iy, slab_ix]
    slab_tx = np.array([[0.03, -0.025], [-0.02, 0.035]], dtype=np.float32)[slab_iy, slab_ix]
    slab_ty = np.array([[-0.02, 0.03], [0.025, -0.025]], dtype=np.float32)[slab_iy, slab_ix]
    ux = sx / slab_px - 0.5
    uy = sy / slab_px - 0.5

    # Slight dish concavity in slab center + per-slab tilt
    dish = -0.05 * (1.0 - np.clip(4.0 * (ux * ux + uy * uy), 0.0, 1.0))
    tilt = slab_tx * ux + slab_ty * uy

    # Anisotropic broom-finished concrete texture + subtle fine aggregate pebbles
    broom_x = norm01(spectral(N, 1.6, 18, 150, aniso=(0.35, 2.6)))
    broom_y = norm01(spectral(N, 1.6, 18, 150, aniso=(2.6, 0.35)))
    checker = ((slab_ix + slab_iy) % 2).astype(np.float32)
    broom = broom_x * (1.0 - checker) + broom_y * checker

    f1_p, f2_p, id_p = worley(N, 160, jitter=0.85)
    pebble = smoothstep(0.05, 0.25, f2_p - f1_p) * smoothstep(0.55, 0.20, f1_p) * smoothstep(0.65, 0.92, id_p)

    macro = norm01(spectral(N, 2.5, 2, 16))
    pores = norm01(spectral(N, 1.0, 40, 180))

    # One subtle angular hairline shrinkage crack inside slab (1, 0)
    wx = spectral(N, 2.8, 2, 8) * 0.07 + spectral(N, 1.6, 12, 32) * 0.015
    wy = spectral(N, 2.8, 2, 8) * 0.07 + spectral(N, 1.6, 12, 32) * 0.015
    cf1, cf2, _ = worley(N, 4, jitter=0.65, warp_x=wx, warp_y=wy)
    crack_region = smoothstep(0.42, 0.14, np.hypot(ux - 0.10, uy + 0.06)) * ((slab_ix == 1) & (slab_iy == 0))
    hairline = (1.0 - smoothstep(0.003, 0.014, cf2 - cf1)) * crack_region * chamfer

    slab_surf = (
        slab_h
        + tilt
        + dish
        + 0.09 * (broom - 0.5)
        + 0.08 * (macro - 0.5)
        + 0.09 * pebble
        + 0.04 * (pores - 0.5)
        - frame_line
        - 0.32 * hairline
    )
    h = 0.12 + (slab_surf - 0.12) * chamfer - 0.10 * joint_groove
    h = box_blur(h, passes=1)

    nx, ny = scharr_normals(h, strength=13.5)

    # Roughness (B): foot-traffic polished slab centers smoother, rough brushed edges & gritty joints
    center_wear = 1.0 - smoothstep(0.15, 0.52, np.hypot(ux, uy))
    rough = (
        0.78
        - 0.15 * center_wear
        + 0.10 * (broom - 0.5)
        + 0.08 * (macro - 0.5)
        - 0.22 * pebble  # exposed quartz/granite flecks catch glints
    )
    rough = rough * (1.0 - joint_groove) + 0.94 * joint_groove
    rough = np.clip(rough, 0.22, 0.98)

    # AO (A): dark grime inside expansion joints, soft shadow along chamfer & hairline crack
    ao = 0.24 + 0.76 * smoothstep(0.0, 0.85, chamfer)
    ao *= 1.0 - 0.25 * frame_line - 0.45 * hairline
    ao *= 0.92 + 0.08 * macro
    ao = np.clip(ao, 0.16, 1.0)

    save_rgba("sidewalk_pbr", nx, ny, rough, ao)


if __name__ == "__main__":
    bake_asphalt_pbr()
    bake_facade_pbr()
    bake_sidewalk_pbr()
