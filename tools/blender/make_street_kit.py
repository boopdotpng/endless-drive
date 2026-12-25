"""Headless Blender 5.0.1 generator for Endless Drive's modular stylized street & architecture kit.

Run:
    /Applications/Blender.app/Contents/MacOS/Blender --background --python tools/blender/make_street_kit.py

Outputs 12 crisp, beveled, low-poly (< 450 tris each) PBR `.glb` assets into `assets/models/kit/`.
Coordinate convention (after glTF +Y up export):
    - Godot +Y = Up (Blender +Z), grounded at Y = 0
    - Godot -Z = Front / outward facing (Blender +Y)
    - Godot +X = Right (Blender +X)
    - Wall-mounted props (awnings, balcony, fire_escape) have their wall mount plane at Z = 0 (Blender Y = 0)
      and protrude toward Godot -Z (Blender +Y).
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "kit")
MAX_TRIS = 450


# ---------------------------------------------------------------------------
# Scene & Material Helpers (Stylized Cinematic Palette per STYLE.md)
# ---------------------------------------------------------------------------

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Ensure a scene & collection exist
    if not bpy.context.scene:
        bpy.data.scenes.new("Scene")


def srgb_to_linear(c):
    def ch(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (ch(c[0]), ch(c[1]), ch(c[2]), c[3] if len(c) > 3 else 1.0)


def make_material(name, base_srgb, roughness=0.65, metallic=0.0,
                  emission_srgb=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    if nt is None:
        mat.use_nodes = True
        nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # Multiply Base Color by baked AO Vertex Color ("Col") so glTF exports COLOR_0
    # and Godot preserves soft grounded contact shadows.
    vcol = nt.nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = srgb_to_linear(base_srgb)  # A
    nt.links.new(vcol.outputs["Color"], mix.inputs[7])        # B
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])   # Result

    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"

    if emission_srgb is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_srgb)
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def palette():
    """Curated painterly material palette harmonized with Endless Drive STYLE.md."""
    return {
        # Metals (never pure black — deep slate/blue-charcoal iron & brushed aluminum)
        "iron_dark":    make_material("IronDark",    (0.16, 0.18, 0.21), roughness=0.46, metallic=0.72),
        "steel_brush":  make_material("SteelBrush",  (0.62, 0.65, 0.69), roughness=0.34, metallic=0.82),
        "steel_zinc":   make_material("SteelZinc",   (0.46, 0.50, 0.55), roughness=0.44, metallic=0.68),
        "steel_hvac":   make_material("SteelHVAC",   (0.68, 0.70, 0.68), roughness=0.52, metallic=0.35),
        "duct_galv":    make_material("DuctGalv",    (0.72, 0.75, 0.77), roughness=0.38, metallic=0.78),
        "brass":        make_material("BrassCollar", (0.83, 0.66, 0.30), roughness=0.28, metallic=0.88),
        "enamel_teal":  make_material("EnamelTeal",  (0.18, 0.36, 0.42), roughness=0.32, metallic=0.25),
        "enamel_cream": make_material("EnamelCream", (0.88, 0.84, 0.76), roughness=0.38, metallic=0.10),

        # Architectural Stone, Timber & Soil
        "limestone":    make_material("Limestone",   (0.80, 0.75, 0.66), roughness=0.82, metallic=0.0),
        "stone_trim":   make_material("StoneTrim",   (0.70, 0.66, 0.60), roughness=0.85, metallic=0.0),
        "marble_top":   make_material("MarbleTop",   (0.90, 0.87, 0.82), roughness=0.26, metallic=0.0),
        "timber_warm":  make_material("TimberWarm",  (0.58, 0.36, 0.20), roughness=0.66, metallic=0.0),
        "timber_dark":  make_material("TimberDark",  (0.36, 0.22, 0.14), roughness=0.72, metallic=0.0),
        "soil":         make_material("SoilBed",     (0.24, 0.18, 0.13), roughness=0.95, metallic=0.0),
        "rubber":       make_material("RubberPad",   (0.15, 0.15, 0.17), roughness=0.85, metallic=0.0),

        # Stylized Fabric / Canvas
        "canvas_red":   make_material("CanvasRed",   (0.72, 0.23, 0.20), roughness=0.82, metallic=0.0),
        "canvas_cream": make_material("CanvasCream", (0.91, 0.87, 0.78), roughness=0.84, metallic=0.0),
        "canvas_ochre": make_material("CanvasOchre", (0.82, 0.56, 0.22), roughness=0.82, metallic=0.0),
        "canvas_navy":  make_material("CanvasNavy",  (0.19, 0.29, 0.44), roughness=0.82, metallic=0.0),
        "rattan_seat":  make_material("RattanSeat",  (0.76, 0.58, 0.35), roughness=0.72, metallic=0.0),

        # Glass & Warm Illuminated Panels (shine softly at dusk & night)
        "glass_tint":   make_material("GlassTint",   (0.45, 0.62, 0.70), roughness=0.12, metallic=0.10, alpha=0.52),
        "glass_sky":    make_material("GlassSky",    (0.55, 0.70, 0.80), roughness=0.14, metallic=0.10,
                                      emission_srgb=(1.0, 0.82, 0.52), emission_strength=0.45),
        "lightbox_ad":  make_material("LightboxAd",  (0.96, 0.84, 0.62), roughness=0.24, metallic=0.0,
                                      emission_srgb=(1.0, 0.82, 0.48), emission_strength=1.75),
        "kiosk_glow":   make_material("KioskGlow",   (0.95, 0.90, 0.78), roughness=0.22, metallic=0.0,
                                      emission_srgb=(1.0, 0.88, 0.62), emission_strength=1.65),
        "kiosk_accent": make_material("KioskAccent", (0.92, 0.42, 0.28), roughness=0.30, metallic=0.0,
                                      emission_srgb=(1.0, 0.48, 0.26), emission_strength=1.10),
        "louver_dark":  make_material("LouverDark",  (0.24, 0.26, 0.29), roughness=0.62, metallic=0.45),
    }


# ---------------------------------------------------------------------------
# BMesh Modular Geometry Builder
# ---------------------------------------------------------------------------

class KitBuilder:
    """Accumulates beveled, material-indexed stylized sub-parts into one clean BMesh."""

    def __init__(self, name, mats):
        self.name = name
        self.mats = mats
        self.mat_list = []
        self.mat_map = {}
        self.bm = bmesh.new()

    def slot(self, mat_key):
        if mat_key not in self.mat_map:
            self.mat_map[mat_key] = len(self.mat_list)
            self.mat_list.append(self.mats[mat_key])
        return self.mat_map[mat_key]

    def _tag_faces(self, faces, mat_idx, smooth=False):
        for f in faces:
            f.material_index = mat_idx
            f.smooth = smooth

    def add_box(self, size, center=(0, 0, 0), rot=(0, 0, 0), mat="limestone",
                bevel=0.0, bevel_segs=1, smooth=False):
        """Create a box of (sx, sy, sz) centered at `center`, optionally beveled."""
        sx, sy, sz = size
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        bmesh.ops.scale(tmp, vec=(sx, sy, sz), verts=tmp.verts)
        if bevel > 0.0:
            b = min(bevel, min(sx, sy, sz) * 0.42)
            bmesh.ops.bevel(
                tmp,
                geom=list(tmp.edges),
                offset=b,
                segments=bevel_segs,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, self.slot(mat), smooth=smooth)
        tmp.free()

    def add_cyl(self, radius_bottom, radius_top, depth, segments=8, center=(0, 0, 0),
                rot=(0, 0, 0), mat="iron_dark", cap_ends=True, bevel=0.0, smooth=True):
        tmp = bmesh.new()
        bmesh.ops.create_cone(
            tmp,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segments,
            radius1=radius_bottom,
            radius2=radius_top,
            depth=depth,
        )
        if bevel > 0.0 and cap_ends:
            cap_edges = [e for e in tmp.edges if len(e.link_faces) == 2 and
                         abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < 0.5]
            if cap_edges:
                bmesh.ops.bevel(
                    tmp,
                    geom=cap_edges,
                    offset=bevel,
                    segments=1,
                    profile=0.5,
                    affect="EDGES",
                    clamp_overlap=True,
                )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, self.slot(mat), smooth=smooth)
        tmp.free()

    def add_strut(self, p0, p1, radius=0.025, segments=6, mat="iron_dark", smooth=True, cap_ends=False):
        v0 = Vector(p0)
        v1 = Vector(p1)
        d = v1 - v0
        length = d.length
        if length < 1e-4:
            return
        mid = (v0 + v1) * 0.5
        quat = Vector((0, 0, 1)).rotation_difference(d.normalized())
        tmp = bmesh.new()
        bmesh.ops.create_cone(
            tmp,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segments,
            radius1=radius,
            radius2=radius,
            depth=length,
        )
        xf = Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, self.slot(mat), smooth=smooth)
        tmp.free()

    def add_prism(self, poly_xy, z0, z1, mat="limestone", bevel=0.0, smooth=False,
                  center=(0, 0, 0), rot=(0, 0, 0)):
        """Extrude a 2D polygon [(x, y), ...] from z0 to z1."""
        tmp = bmesh.new()
        bot = [tmp.verts.new((x, y, z0)) for x, y in poly_xy]
        top = [tmp.verts.new((x, y, z1)) for x, y in poly_xy]
        n = len(poly_xy)
        tmp.faces.new(list(reversed(bot)))
        tmp.faces.new(top)
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new([bot[i], bot[j], top[j], top[i]])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(
                tmp,
                geom=list(tmp.edges),
                offset=bevel,
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, self.slot(mat), smooth=smooth)
        tmp.free()

    def add_quad_strip(self, rings, mat="canvas_red", smooth=False, double_sided=False,
                       stripe_mats=None, close_caps=False):
        """Loft between rows of points `rings[r][c]`. Optional alternating stripe_mats along columns."""
        tmp = bmesh.new()
        R = len(rings)
        C = len(rings[0])
        grid = [[tmp.verts.new(Vector(p)) for p in ring] for ring in rings]
        mat_indices = {}
        for r in range(R - 1):
            for c in range(C - 1):
                f = tmp.faces.new([grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]])
                mk = stripe_mats[c % len(stripe_mats)] if stripe_mats else mat
                mat_indices[f] = self.slot(mk)
                f.smooth = smooth
        if double_sided:
            # Create offset backface copy by tiny thickness via solidify-like duplicate
            grid2 = [[tmp.verts.new(Vector(p)) for p in ring] for ring in rings]
            for r in range(R - 1):
                for c in range(C - 1):
                    f = tmp.faces.new([grid2[r][c], grid2[r + 1][c], grid2[r + 1][c + 1], grid2[r][c + 1]])
                    mk = stripe_mats[c % len(stripe_mats)] if stripe_mats else mat
                    mat_indices[f] = self.slot(mk)
                    f.smooth = smooth
        if close_caps:
            # Side end caps along c=0 and c=C-1
            for ci, rev in ((0, True), (C - 1, False)):
                pts = [grid[r][ci] for r in range(R)]
                if rev:
                    pts.reverse()
                if len(pts) >= 3:
                    f = tmp.faces.new(pts)
                    mat_indices[f] = self.slot(stripe_mats[0] if stripe_mats else mat)
                    f.smooth = False
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        # Merge preserving per-face material indices
        vmap = {}
        for v in tmp.verts:
            vmap[v] = self.bm.verts.new(v.co)
        for f in tmp.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = mat_indices.get(f, self.slot(mat))
                nf.smooth = f.smooth
            except ValueError:
                pass
        tmp.free()

    def _merge(self, tmp, mat_idx, smooth=False):
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        vmap = {v: self.bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = mat_idx
                nf.smooth = smooth
            except ValueError:
                pass

    def finalize_and_export(self, filepath, ao_ground_height=0.55, ao_floor=0.72):
        """Bake grounded vertex-color AO, apply Weighted Normals, triangulate, assert tri count, export GLB."""
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        # Compute bounding box for vertical + corner AO baking
        self.bm.verts.ensure_lookup_table()
        zs = [v.co.z for v in self.bm.verts]
        z_min = min(zs) if zs else 0.0
        z_max = max(zs) if zs else 1.0
        z_span = max(z_max - z_min, 0.01)

        # Create Byte Color / Float Color layer named "Col"
        col_layer = self.bm.loops.layers.color.new("Col")
        for f in self.bm.faces:
            nz = f.normal.z
            # Slight downward-face shading (underneath ledges/umbrellas/canopies)
            under_fac = 0.84 + 0.16 * max(-1.0, min(1.0, nz))
            for loop in f.loops:
                z_rel = (loop.vert.co.z - z_min) / max(ao_ground_height, 0.1)
                ground_ao = ao_floor + (1.0 - ao_floor) * min(1.0, max(0.0, z_rel))
                # Gentle warm top lift / cool shadow tint (STYLE.md: never grey/black shadows)
                t_up = min(1.0, max(0.0, (loop.vert.co.z - z_min) / z_span))
                ao = min(1.0, ground_ao * under_fac)
                r = min(1.0, ao * (0.98 + 0.03 * t_up))
                g = min(1.0, ao * (0.97 + 0.02 * t_up))
                b = min(1.0, ao * (1.02 - 0.04 * t_up))
                loop[col_layer] = (r, g, b, 1.0)

        # Create Blender Mesh & Object
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)

        # Weighted Normals modifier for crisp stylized bevel shading
        wn = obj.modifiers.new(name="WeightedNormal", type="WEIGHTED_NORMAL")
        wn.mode = "FACE_AREA"
        wn.weight = 50
        wn.keep_sharp = True

        # Apply modifiers & triangulate to measure exact exported tri count
        bpy.ops.object.modifier_apply(modifier=wn.name)

        bm_check = bmesh.new()
        bm_check.from_mesh(mesh)
        bmesh.ops.triangulate(bm_check, faces=bm_check.faces)
        tri_count = len(bm_check.faces)
        bm_check.to_mesh(mesh)
        bm_check.free()

        # Generate clean box-projected UVs so shaders/textures never have missing UV0
        bm_uv = bmesh.new()
        bm_uv.from_mesh(mesh)
        uv_layer = bm_uv.loops.layers.uv.verify()
        for f in bm_uv.faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in f.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    loop[uv_layer].uv = (co.x, co.y)
                elif ax >= ay:
                    loop[uv_layer].uv = (co.y, co.z)
                else:
                    loop[uv_layer].uv = (co.x, co.z)
        bm_uv.to_mesh(mesh)
        bm_uv.free()

        os.makedirs(os.path.dirname(filepath), exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=filepath,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_normals=True,
            export_texcoords=True,
            export_materials="EXPORT",
            export_attributes=True,
        )

        # Clean up object so next asset starts fresh
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh, do_unlink=True)

        status = "OK" if tri_count <= MAX_TRIS else "OVER_BUDGET"
        print(f"  [KIT] {self.name:<18} -> {tri_count:4d} tris  ({len(self.mat_list)} mats)  [{status}]")
        return tri_count


# ---------------------------------------------------------------------------
# The 12 Stylized Modular Street & Architecture Assets
# ---------------------------------------------------------------------------

def build_cafe_set(mats):
    """1. Sidewalk café bistro round table + 2 curved café chairs + angled canvas umbrella."""
    b = KitBuilder("cafe_set", mats)

    # Bistro table (center X=0, Y=0, height 0.74m)
    b.add_cyl(0.24, 0.14, 0.05, segments=8, center=(0, 0, 0.025), mat="iron_dark", smooth=True)
    b.add_cyl(0.032, 0.028, 0.68, segments=6, center=(0, 0, 0.38), mat="iron_dark", smooth=True)
    # Beveled marble bistro tabletop + brass rim collar
    b.add_cyl(0.41, 0.41, 0.042, segments=10, center=(0, 0, 0.73), mat="brass", smooth=True)
    b.add_cyl(0.39, 0.38, 0.048, segments=10, center=(0, 0, 0.736), mat="marble_top", smooth=True)

    # Two Parisian café chairs flanking the table (slightly asymmetric for organic life)
    chair_cfgs = [(-0.62, -0.06, 0.18), (0.60, 0.09, math.pi - 0.24)]
    for cx, cy, yaw in chair_cfgs:
        ca, sa = math.cos(yaw), math.sin(yaw)

        def cp(lx, ly, lz):
            return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca, lz)

        # 4 slender splayed iron legs
        for lx, ly in ((-0.16, -0.16), (0.16, -0.16), (-0.16, 0.16), (0.16, 0.16)):
            b.add_strut(cp(lx * 1.15, ly * 1.15, 0.0), cp(lx * 0.9, ly * 0.9, 0.44),
                        radius=0.014, segments=4, mat="iron_dark", smooth=False)
        # Beveled woven-rattan seat
        b.add_cyl(0.21, 0.20, 0.04, segments=8, center=cp(0, 0, 0.45), mat="rattan_seat", smooth=True)
        # Twin backrest uprights + curved bistro backrest bar (chair faces +X in local coords -> toward table)
        b.add_strut(cp(-0.14, -0.15, 0.45), cp(-0.20, -0.16, 0.83), radius=0.013, segments=4, mat="iron_dark", smooth=False)
        b.add_strut(cp(-0.14, 0.15, 0.45), cp(-0.20, 0.16, 0.83), radius=0.013, segments=4, mat="iron_dark", smooth=False)
        # Curved bistro backrest panel (unbeveled crisp bent wood rail -> saves 64 tris across 2 chairs)
        b.add_box((0.032, 0.34, 0.12), center=cp(-0.20, 0.0, 0.78), rot=(0, -0.12, yaw),
                  mat="timber_warm", bevel=0.0, smooth=False)

    # Angled café umbrella rising through table center (tilted gently for painterly charm)
    tilt = Euler((0.08, 0.10, 0.22), "XYZ").to_matrix()
    pole_top = Vector((0, 0, 0.74)) + tilt @ Vector((0, 0, 1.66))
    b.add_strut((0, 0, 0.74), pole_top, radius=0.024, segments=6, mat="timber_dark", smooth=True)

    # 8-panel alternating striped octagonal umbrella canopy + valance
    n_seg = 8
    r_outer = 1.05
    h_peak = 0.34
    h_valance = -0.14
    hub = pole_top - tilt @ Vector((0, 0, 0.26))
    peak = hub + tilt @ Vector((0, 0, h_peak))

    ring_top = [peak for _ in range(n_seg + 1)]
    ring_rim = []
    ring_val = []
    for i in range(n_seg + 1):
        a = (i % n_seg) * (2.0 * math.pi / n_seg)
        ca, sa = math.cos(a), math.sin(a)
        ring_rim.append(hub + tilt @ Vector((ca * r_outer, sa * r_outer, 0.0)))
        ring_val.append(hub + tilt @ Vector((ca * (r_outer * 1.01), sa * (r_outer * 1.01), h_valance)))

    b.add_quad_strip([ring_top, ring_rim, ring_val],
                     stripe_mats=["canvas_red", "canvas_cream"],
                     smooth=False, double_sided=True)
    # Brass finial on top
    b.add_cyl(0.035, 0.012, 0.07, segments=6, center=peak + tilt @ Vector((0, 0, 0.03)),
              rot=(0.08, 0.10, 0.22), mat="brass", smooth=True)

    return b.finalize_and_export(os.path.join(OUT_DIR, "cafe_set.glb"))


def build_awning_curved(mats):
    """2. Sculpted 3D barrel-vault striped shop awning with dark iron wall brackets."""
    b = KitBuilder("awning_curved", mats)
    # Back plane at Y=0, protrudes to +Y (depth 1.22m), width 3.2m, bottom valance at Z=0
    width = 3.2
    depth = 1.18
    arch_h = 0.92
    val_h = 0.22
    n_stripes = 8
    n_arc = 5

    # Build barrel-vault rings from wall top (Y=0, Z=val_h+arch_h) curving out to (Y=depth, Z=val_h) then valance to Z=0
    rings = []
    for k in range(n_arc + 1):
        ang = (k / n_arc) * (math.pi * 0.5)
        y = math.sin(ang) * depth
        z = val_h + math.cos(ang) * arch_h
        ring = [(-width * 0.5 + width * (s / n_stripes), y, z) for s in range(n_stripes + 1)]
        rings.append(ring)
    # Valance skirt
    rings.append([(-width * 0.5 + width * (s / n_stripes), depth, 0.0) for s in range(n_stripes + 1)])

    b.add_quad_strip(rings, stripe_mats=["canvas_red", "canvas_cream"],
                     smooth=False, double_sided=True, close_caps=True)

    # Wall mounting header bar
    b.add_box((width + 0.06, 0.07, 0.08), center=(0, 0.035, val_h + arch_h - 0.02),
              mat="iron_dark", bevel=0.012, smooth=False)

    # Dark wrought-iron brackets on left & right ends
    for sx in (-width * 0.5 + 0.08, width * 0.5 - 0.08):
        b.add_strut((sx, 0.03, val_h - 0.10), (sx, depth * 0.88, val_h + 0.04),
                    radius=0.022, segments=5, mat="iron_dark", smooth=False)
        b.add_strut((sx, 0.03, val_h - 0.10), (sx, 0.03, val_h + arch_h * 0.72),
                    radius=0.024, segments=5, mat="iron_dark", smooth=False)
        b.add_strut((sx, 0.03, val_h + 0.34), (sx, depth * 0.56, val_h + 0.04),
                    radius=0.016, segments=5, mat="iron_dark", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "awning_curved.glb"), ao_ground_height=0.45)


def build_awning_sloped(mats):
    """3. Classic angled café/boutique awning with scalloped valance & iron struts."""
    b = KitBuilder("awning_sloped", mats)
    width = 3.2
    depth = 1.32
    z_top = 1.08
    z_front = 0.24
    n_stripes = 8

    # Sloped striped canopy + scalloped bottom valance
    ring_top = [(-width * 0.5 + width * (s / n_stripes), 0.04, z_top) for s in range(n_stripes + 1)]
    ring_front = [(-width * 0.5 + width * (s / n_stripes), depth, z_front) for s in range(n_stripes + 1)]
    # Scalloped valance: alternate deep & shallow dips across stripe edges
    ring_val = []
    for s in range(n_stripes + 1):
        x = -width * 0.5 + width * (s / n_stripes)
        dip = 0.0 if (s % 2 == 0) else 0.08
        ring_val.append((x, depth, dip))

    b.add_quad_strip([ring_top, ring_front, ring_val],
                     stripe_mats=["canvas_navy", "canvas_cream"],
                     smooth=False, double_sided=True)

    # Side triangular gussets (double-sided with distinct verts for clean BMesh normals)
    for sx, flip in ((-width * 0.5, False), (width * 0.5, True)):
        for side_flip in (flip, not flip):
            tmp = bmesh.new()
            v0 = tmp.verts.new((sx, 0.04, z_top))
            v1 = tmp.verts.new((sx, depth, z_front))
            v2 = tmp.verts.new((sx, 0.04, z_front))
            verts = [v0, v2, v1] if side_flip else [v0, v1, v2]
            tmp.faces.new(verts)
            b._merge(tmp, b.slot("canvas_navy"), smooth=False)
            tmp.free()

    # Beveled headbox cassette at wall mount
    b.add_box((width + 0.08, 0.14, 0.14), center=(0, 0.07, z_top + 0.03),
              mat="iron_dark", bevel=0.018, smooth=False)

    # Front tension roller bar & twin diagonal iron struts
    b.add_strut((-width * 0.5, depth - 0.03, z_front), (width * 0.5, depth - 0.03, z_front),
                radius=0.018, segments=6, mat="iron_dark", smooth=True)
    for sx in (-width * 0.44, width * 0.44):
        b.add_strut((sx, 0.02, z_front - 0.18), (sx, depth - 0.04, z_front),
                    radius=0.022, segments=6, mat="iron_dark", smooth=False)
        b.add_box((0.08, 0.04, 0.14), center=(sx, 0.02, z_front - 0.18),
                  mat="iron_dark", bevel=0.008, smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "awning_sloped.glb"), ao_ground_height=0.45)


def build_balcony_iron(mats):
    """4. Beveled stone balcony slab + wrought-iron railing & corner scrollwork."""
    b = KitBuilder("balcony_iron", mats)
    width = 2.8
    depth = 1.05
    slab_h = 0.20
    rail_h = 1.04

    # Beveled carved limestone slab (Y from 0 to depth, Z from 0 to slab_h)
    b.add_box((width, depth, slab_h), center=(0, depth * 0.5, slab_h * 0.5),
              mat="limestone", bevel=0.025, smooth=False)
    # Recessed decorative underside plinth lip
    b.add_box((width - 0.18, depth - 0.14, 0.07), center=(0, (depth - 0.14) * 0.5, -0.02),
              mat="stone_trim", bevel=0.0, smooth=False)
    # 3 carved stone corbel brackets underneath (shifted so lowest point rests near Z=0 by raising slab slightly)
    # Actually keep corbels tucked neatly so Z >= 0: lift slab base to Z=0.14
    b.bm.verts.ensure_lookup_table()
    bmesh.ops.translate(b.bm, vec=(0, 0, 0.16), verts=b.bm.verts)
    slab_top = 0.16 + slab_h

    for cx in (-width * 0.38, 0.0, width * 0.38):
        poly = [
            (0.0, 0.0),
            (depth * 0.72, 0.16),
            (depth * 0.72, 0.09),
            (0.18, 0.0),
        ]
        # Corbel profile in YZ plane -> extrude along X
        tmp = bmesh.new()
        w2 = 0.09
        left = [tmp.verts.new((cx - w2, y, z)) for y, z in poly]
        right = [tmp.verts.new((cx + w2, y, z)) for y, z in poly]
        tmp.faces.new(list(reversed(left)))
        tmp.faces.new(right)
        for i in range(len(poly)):
            j = (i + 1) % len(poly)
            tmp.faces.new([left[i], left[j], right[j], right[i]])
        b._merge(tmp, b.slot("stone_trim"), smooth=False)
        tmp.free()

    # Wrought-iron top handrail & bottom rail around 3 sides
    x_l, x_r = -width * 0.5 + 0.07, width * 0.5 - 0.07
    y_f = depth - 0.07
    z_bot = slab_top + 0.08
    z_top = slab_top + rail_h

    for z_bar, rad in ((z_top, 0.024), (z_bot, 0.016)):
        b.add_strut((x_l, 0.02, z_bar), (x_l, y_f, z_bar), radius=rad, segments=4, mat="iron_dark", smooth=False)
        b.add_strut((x_l, y_f, z_bar), (x_r, y_f, z_bar), radius=rad, segments=4, mat="iron_dark", smooth=False)
        b.add_strut((x_r, y_f, z_bar), (x_r, 0.02, z_bar), radius=rad, segments=4, mat="iron_dark", smooth=False)

    # Corner newel posts with brass caps
    for px, py in ((x_l, y_f), (x_r, y_f)):
        b.add_box((0.055, 0.055, rail_h + 0.05), center=(px, py, slab_top + (rail_h + 0.05) * 0.5),
                  mat="iron_dark", bevel=0.008, smooth=False)
        b.add_cyl(0.036, 0.018, 0.05, segments=6, center=(px, py, z_top + 0.06), mat="brass", smooth=True)

    # Front vertical balusters (clean rhythm)
    n_bal = 9
    for i in range(1, n_bal):
        bx = x_l + (x_r - x_l) * (i / n_bal)
        b.add_strut((bx, y_f, slab_top), (bx, y_f, z_top), radius=0.012, segments=4, mat="iron_dark", smooth=False)

    # Side balusters (2 per side)
    for sx in (x_l, x_r):
        for t in (0.33, 0.67):
            b.add_strut((sx, y_f * t, slab_top), (sx, y_f * t, z_top), radius=0.012, segments=4, mat="iron_dark", smooth=False)

    # Stylized Haussmann geometric diamond & corner scrollwork in front bay
    z_mid = (z_bot + z_top) * 0.5
    # Center diamond medallion
    dx, dz = 0.34, 0.28
    b.add_strut((0, y_f, z_mid + dz), (dx, y_f, z_mid), radius=0.014, segments=4, mat="brass", smooth=False)
    b.add_strut((dx, y_f, z_mid), (0, y_f, z_mid - dz), radius=0.014, segments=4, mat="brass", smooth=False)
    b.add_strut((0, y_f, z_mid - dz), (-dx, y_f, z_mid), radius=0.014, segments=4, mat="brass", smooth=False)
    b.add_strut((-dx, y_f, z_mid), (0, y_f, z_mid + dz), radius=0.014, segments=4, mat="brass", smooth=False)
    # Corner X-scroll braces
    for sign in (-1.0, 1.0):
        x0 = sign * (width * 0.5 - 0.14)
        x1 = sign * (width * 0.5 - 0.52)
        b.add_strut((x0, y_f, z_top - 0.06), (x1, y_f, z_bot + 0.06), radius=0.011, segments=4, mat="iron_dark", smooth=False)
        b.add_strut((x1, y_f, z_top - 0.06), (x0, y_f, z_bot + 0.06), radius=0.011, segments=4, mat="iron_dark", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "balcony_iron.glb"))


def build_rooftop_hvac(mats):
    """5. Detailed rooftop mechanical chiller unit + louvered vents + twin steel ducts."""
    b = KitBuilder("rooftop_hvac", mats)

    # Rubber/steel isolation skid rails on ground (Z = 0..0.10)
    for ry in (-0.52, 0.52):
        b.add_box((2.18, 0.12, 0.10), center=(-0.10, ry, 0.05), mat="rubber", bevel=0.0, smooth=False)

    # Main beveled chiller cabinet
    b.add_box((1.95, 1.24, 1.12), center=(-0.15, 0.0, 0.66), mat="steel_hvac", bevel=0.035, smooth=False)
    # Upper overhanging rain-cap trim lid
    b.add_box((2.03, 1.32, 0.09), center=(-0.15, 0.0, 1.24), mat="steel_zinc", bevel=0.018, smooth=False)

    # Front louvered intake vent bay (recessed dark backing + 4 angled louvers)
    b.add_box((1.12, 0.04, 0.68), center=(-0.38, 0.625, 0.68), mat="louver_dark", smooth=False)
    for k in range(4):
        lz = 0.44 + k * 0.16
        b.add_box((1.06, 0.06, 0.035), center=(-0.38, 0.65, lz), rot=(-0.45, 0, 0),
                  mat="steel_zinc", smooth=False)

    # Electrical service control box on right front face
    b.add_box((0.42, 0.12, 0.54), center=(0.48, 0.65, 0.68), mat="steel_zinc", bevel=0.0, smooth=False)
    b.add_box((0.08, 0.04, 0.14), center=(0.56, 0.72, 0.72), mat="canvas_red", smooth=False)

    # Top circular exhaust fan shroud + dark fan cavity + 2 cross blades
    b.add_cyl(0.44, 0.42, 0.18, segments=10, center=(-0.48, 0.0, 1.35), mat="steel_zinc", bevel=0.0, smooth=True)
    b.add_cyl(0.36, 0.36, 0.06, segments=10, center=(-0.48, 0.0, 1.42), mat="louver_dark", smooth=True)
    b.add_box((0.68, 0.06, 0.025), center=(-0.48, 0.0, 1.45), rot=(0, 0, 0.4), mat="iron_dark", smooth=False)
    b.add_box((0.68, 0.06, 0.025), center=(-0.48, 0.0, 1.45), rot=(0, 0, 0.4 + math.pi * 0.5), mat="iron_dark", smooth=False)

    # Secondary smaller exhaust stack
    b.add_cyl(0.24, 0.22, 0.15, segments=8, center=(0.35, 0.0, 1.34), mat="steel_zinc", bevel=0.0, smooth=True)
    b.add_cyl(0.18, 0.18, 0.05, segments=8, center=(0.35, 0.0, 1.40), mat="louver_dark", smooth=True)

    # Twin galvanized steel supply & return ducts exiting the right side and elbowing down to the roof slab
    for dy in (-0.28, 0.28):
        # Horizontal duct stub
        b.add_box((0.52, 0.34, 0.34), center=(1.04, dy, 0.76), mat="duct_galv", bevel=0.0, smooth=False)
        # Flange collar
        b.add_box((0.05, 0.40, 0.40), center=(0.84, dy, 0.76), mat="steel_zinc", smooth=False)
        # Vertical downward elbow dropping to roof deck (Z=0)
        b.add_box((0.36, 0.34, 0.92), center=(1.22, dy, 0.46), mat="duct_galv", bevel=0.0, smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "rooftop_hvac.glb"))


def build_rooftop_skylight(mats):
    """6. Angled industrial/Haussmann glass roof skylight lantern with mullions."""
    b = KitBuilder("rooftop_skylight", mats)
    w = 2.60
    d = 1.80
    curb_h = 0.28
    eave_z = curb_h
    ridge_z = 1.08
    ridge_half_w = w * 0.28

    # Beveled stone/zinc curb plinth on roof
    b.add_box((w + 0.16, d + 0.16, curb_h), center=(0, 0, curb_h * 0.5),
              mat="stone_trim", bevel=0.025, smooth=False)
    # Dark zinc flashing lip
    b.add_box((w + 0.06, d + 0.06, 0.07), center=(0, 0, curb_h + 0.02),
              mat="iron_dark", bevel=0.01, smooth=False)

    # Hipped skylight glass volume (4 sloped glazed faces)
    tmp = bmesh.new()
    hw, hd = w * 0.5 - 0.04, d * 0.5 - 0.04
    v_fl = tmp.verts.new((-hw,  hd, eave_z + 0.04))
    v_fr = tmp.verts.new(( hw,  hd, eave_z + 0.04))
    v_br = tmp.verts.new(( hw, -hd, eave_z + 0.04))
    v_bl = tmp.verts.new((-hw, -hd, eave_z + 0.04))
    v_rl = tmp.verts.new((-ridge_half_w, 0.0, ridge_z))
    v_rr = tmp.verts.new(( ridge_half_w, 0.0, ridge_z))

    tmp.faces.new([v_fl, v_fr, v_rr, v_rl])   # front slope
    tmp.faces.new([v_br, v_bl, v_rl, v_rr])   # back slope
    tmp.faces.new([v_bl, v_fl, v_rl])         # left hip
    tmp.faces.new([v_fr, v_br, v_rr])         # right hip
    b._merge(tmp, b.slot("glass_sky"), smooth=False)
    tmp.free()

    # Crisp dark-zinc ridge cap & hip rafters
    b.add_box((ridge_half_w * 2.0 + 0.12, 0.09, 0.08), center=(0, 0, ridge_z + 0.02),
              mat="iron_dark", bevel=0.012, smooth=False)
    # 4 corner hip ribs
    for sx, rx in ((-hw, -ridge_half_w), (hw, ridge_half_w)):
        for sy in (-hd, hd):
            b.add_strut((sx, sy, eave_z + 0.04), (rx, 0.0, ridge_z + 0.01),
                        radius=0.026, segments=4, mat="iron_dark", smooth=False)

    # Front & back vertical glass mullions (3 ribs per slope)
    for mx in (-0.52, 0.0, 0.52):
        rx = max(-ridge_half_w, min(ridge_half_w, mx))
        for sy in (-hd, hd):
            b.add_strut((mx, sy, eave_z + 0.04), (rx, 0.0, ridge_z + 0.01),
                        radius=0.018, segments=4, mat="iron_dark", smooth=False)

    # Horizontal mid-slope purlin bar on front & back
    mid_y = hd * 0.52
    mid_z = (eave_z + 0.04 + ridge_z) * 0.5
    mid_hw = (hw + ridge_half_w) * 0.5
    for sy in (-mid_y, mid_y):
        b.add_strut((-mid_hw, sy, mid_z), (mid_hw, sy, mid_z),
                    radius=0.015, segments=4, mat="iron_dark", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "rooftop_skylight.glb"))


def build_fire_escape(mats):
    """7. Classic NYC/SF exterior wrought-iron balcony landing + diagonal ladder/railing."""
    b = KitBuilder("fire_escape", mats)
    # Wall at Y=0, protrudes to +Y (depth 1.05m), width 2.5m, landing at Z=0.22..0.28
    w = 2.50
    d = 1.05
    z_deck = 0.24
    rail_h = 0.96

    # Perimeter steel channel frame of landing deck
    b.add_box((w, 0.07, 0.09), center=(0, d - 0.035, z_deck), mat="iron_dark", bevel=0.008, smooth=False)
    b.add_box((w, 0.07, 0.09), center=(0, 0.035, z_deck), mat="iron_dark", bevel=0.0, smooth=False)
    for sx in (-w * 0.5 + 0.035, w * 0.5 - 0.035):
        b.add_box((0.07, d, 0.09), center=(sx, d * 0.5, z_deck), mat="iron_dark", bevel=0.0, smooth=False)
    # Grated deck slats (stylized 4 steel bars)
    for i in range(4):
        sy = 0.20 + i * 0.21
        b.add_box((w - 0.12, 0.08, 0.03), center=(0, sy, z_deck + 0.02), mat="steel_zinc", smooth=False)

    # Diagonal wall support brackets under landing (reaching down to Z=0)
    for sx in (-w * 0.42, w * 0.42):
        b.add_strut((sx, 0.02, 0.02), (sx, d - 0.12, z_deck - 0.02), radius=0.024, segments=4, mat="iron_dark", smooth=False)

    # Perimeter railing (left, front, right — leaving stair opening on right front)
    xl, xr = -w * 0.5 + 0.04, w * 0.5 - 0.04
    yf = d - 0.04
    zt = z_deck + rail_h
    zm = z_deck + rail_h * 0.52

    for zb in (zt, zm):
        b.add_strut((xl, 0.02, zb), (xl, yf, zb), radius=0.018, segments=4, mat="iron_dark", smooth=False)
        b.add_strut((xl, yf, zb), (xr, yf, zb), radius=0.018, segments=4, mat="iron_dark", smooth=False)
        b.add_strut((xr, yf, zb), (xr, 0.02, zb), radius=0.018, segments=4, mat="iron_dark", smooth=False)

    # Corner & vertical railing posts
    for px, py in ((xl, yf), (xr, yf), (xl, 0.03), (xr, 0.03), (-0.42, yf), (0.42, yf), (0.0, yf)):
        b.add_strut((px, py, z_deck), (px, py, zt), radius=0.014, segments=4, mat="iron_dark", smooth=False)

    # Diagonal NYC/SF exterior iron stair flight rising across the landing from left-low to right-upper
    p_bot_l = (-w * 0.36, 0.28, z_deck + 0.02)
    p_top_l = ( w * 0.36, 0.28, z_deck + 2.18)
    p_bot_r = (-w * 0.36, 0.72, z_deck + 0.02)
    p_top_r = ( w * 0.36, 0.72, z_deck + 2.18)

    # Twin stringers
    b.add_strut(p_bot_l, p_top_l, radius=0.024, segments=4, mat="iron_dark", smooth=False)
    b.add_strut(p_bot_r, p_top_r, radius=0.024, segments=4, mat="iron_dark", smooth=False)
    # Sloped safety handrail above outer stringer
    hr0 = (p_bot_r[0], p_bot_r[1], p_bot_r[2] + 0.85)
    hr1 = (p_top_r[0], p_top_r[1], p_top_r[2] + 0.85)
    b.add_strut(hr0, hr1, radius=0.016, segments=4, mat="iron_dark", smooth=False)
    b.add_strut(p_top_r, hr1, radius=0.014, segments=4, mat="iron_dark", smooth=False)
    b.add_strut(
        ((p_bot_r[0] + p_top_r[0]) * 0.5, p_bot_r[1], (p_bot_r[2] + p_top_r[2]) * 0.5),
        ((hr0[0] + hr1[0]) * 0.5, hr0[1], (hr0[2] + hr1[2]) * 0.5),
        radius=0.013, segments=4, mat="iron_dark", smooth=False,
    )

    # 7 horizontal steel treads
    n_treads = 7
    for i in range(1, n_treads + 1):
        t = i / (n_treads + 1)
        tx = p_bot_l[0] + (p_top_l[0] - p_bot_l[0]) * t
        tz = p_bot_l[2] + (p_top_l[2] - p_bot_l[2]) * t
        b.add_box((0.18, 0.44, 0.028), center=(tx, 0.50, tz), mat="steel_zinc", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "fire_escape.glb"))


def build_bus_shelter(mats):
    """8. Modern glass-and-brushed-steel transit shelter with cantilevered canopy, bench & glowing ad lightbox."""
    b = KitBuilder("bus_shelter", mats)
    # Centered on X=0, rear wall at Y=-0.55, cantilevered front toward +Y (faces road = Godot -Z)
    w = 3.60
    h = 2.48
    y_back = -0.55

    # Twin structural brushed-steel vertical rear columns + base plates
    for cx in (-1.55, 0.85):
        b.add_box((0.12, 0.14, h), center=(cx, y_back, h * 0.5), mat="steel_brush", bevel=0.0, smooth=False)
        b.add_box((0.24, 0.24, 0.06), center=(cx, y_back, 0.03), mat="iron_dark", bevel=0.0, smooth=False)

    # Sleek cantilevered roof canopy (slightly angled upward toward road for mid-century/modern sweep)
    b.add_box((w + 0.30, 1.72, 0.11), center=(0.05, 0.14, h + 0.05), rot=(0.045, 0, 0),
              mat="steel_brush", bevel=0.022, smooth=False)
    # Dark fascia underside soffit trim
    b.add_box((w + 0.18, 1.54, 0.05), center=(0.05, 0.14, h - 0.02), rot=(0.045, 0, 0),
              mat="iron_dark", smooth=False)
    # 2 cantilevered roof support ribs
    for cx in (-1.55, 0.85):
        b.add_box((0.08, 1.35, 0.08), center=(cx, 0.05, h - 0.06), rot=(0.045, 0, 0),
                  mat="steel_brush", smooth=False)

    # Tempered rear glass windscreen + horizontal steel mullion rails
    b.add_box((2.28, 0.03, 1.98), center=(-0.35, y_back, 1.24), mat="glass_tint", smooth=False)
    b.add_box((2.32, 0.07, 0.06), center=(-0.35, y_back, 0.26), mat="iron_dark", smooth=False)
    b.add_box((2.32, 0.07, 0.06), center=(-0.35, y_back, 2.24), mat="iron_dark", smooth=False)

    # Left side glass wind panel
    b.add_box((0.03, 1.05, 1.92), center=(-1.55, 0.04, 1.24), mat="glass_tint", smooth=False)
    b.add_box((0.07, 1.08, 0.06), center=(-1.55, 0.04, 0.26), mat="iron_dark", smooth=False)

    # Integrated slatted warm-timber transit bench
    b.add_box((1.92, 0.40, 0.06), center=(-0.35, -0.24, 0.46), mat="timber_warm", bevel=0.012, smooth=False)
    b.add_box((1.92, 0.06, 0.26), center=(-0.35, -0.44, 0.72), rot=(-0.12, 0, 0),
              mat="timber_warm", bevel=0.0, smooth=False)
    for lx in (-1.10, 0.40):
        b.add_box((0.07, 0.34, 0.44), center=(lx, -0.26, 0.22), mat="iron_dark", bevel=0.0, smooth=False)

    # Vertical glowing ad lightbox kiosk on the right bay (X = +1.55)
    b.add_box((0.20, 1.18, 2.18), center=(1.58, 0.08, 1.14), mat="iron_dark", bevel=0.022, smooth=False)
    # Brushed-steel plinth base under lightbox
    b.add_box((0.28, 1.24, 0.14), center=(1.58, 0.08, 0.07), mat="steel_brush", bevel=0.0, smooth=False)
    # Warm glowing double-sided poster display panels
    b.add_box((0.225, 0.98, 1.72), center=(1.58, 0.08, 1.18), mat="lightbox_ad", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "bus_shelter.glb"))


def build_street_bench(mats):
    """9. Slatted warm-timber & cast-iron sidewalk park/boulevard bench."""
    b = KitBuilder("street_bench", mats)
    w = 1.84

    # 3 beveled warm-timber seat slats
    seat_slats = [
        (0.18, 0.44, 0.05),
        (0.02, 0.425, 0.02),
        (-0.14, 0.415, -0.04),
    ]
    for sy, sz, pitch in seat_slats:
        b.add_box((w, 0.11, 0.038), center=(0, sy, sz), rot=(pitch, 0, 0),
                  mat="timber_warm", bevel=0.008, smooth=False)

    # 3 beveled warm-timber backrest slats (reclined comfortably)
    back_slats = [
        (-0.24, 0.56, -0.22),
        (-0.28, 0.70, -0.22),
        (-0.32, 0.84, -0.22),
    ]
    for sy, sz, pitch in back_slats:
        b.add_box((w, 0.036, 0.105), center=(0, sy, sz), rot=(pitch, 0, 0),
                  mat="timber_warm", bevel=0.008, smooth=False)

    # Sculpted cast-iron end frames with angled legs & armrests
    for sx in (-w * 0.42, w * 0.42):
        # Front leg
        b.add_strut((sx, 0.24, 0.0), (sx, 0.18, 0.62), radius=0.024, segments=5, mat="iron_dark", smooth=False)
        # Rear leg continuing up into backrest spine
        b.add_strut((sx, -0.28, 0.0), (sx, -0.18, 0.44), radius=0.024, segments=5, mat="iron_dark", smooth=False)
        b.add_strut((sx, -0.18, 0.44), (sx, -0.34, 0.88), radius=0.021, segments=5, mat="iron_dark", smooth=False)
        # Seat cross-bearer & looped armrest
        b.add_strut((sx, -0.20, 0.40), (sx, 0.21, 0.42), radius=0.020, segments=5, mat="iron_dark", smooth=False)
        b.add_strut((sx, -0.24, 0.62), (sx, 0.20, 0.62), radius=0.020, segments=5, mat="iron_dark", smooth=False)
        # Foot pads
        b.add_box((0.08, 0.10, 0.035), center=(sx, 0.24, 0.018), mat="iron_dark", smooth=False)
        b.add_box((0.08, 0.10, 0.035), center=(sx, -0.28, 0.018), mat="iron_dark", smooth=False)

    # Central iron under-seat tie strap
    b.add_strut((0, -0.18, 0.39), (0, 0.18, 0.40), radius=0.016, segments=4, mat="iron_dark", smooth=False)
    b.add_strut((-w * 0.42, -0.18, 0.28), (w * 0.42, -0.18, 0.28), radius=0.015, segments=4, mat="iron_dark", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "street_bench.glb"))


def build_bollard_post(mats):
    """10. Classic beveled cast-iron & brass-collar street bollard."""
    b = KitBuilder("bollard_post", mats)

    # Chamfered octagonal base plinth (Z = 0..0.14)
    b.add_cyl(0.145, 0.125, 0.14, segments=8, center=(0, 0, 0.07), mat="iron_dark", bevel=0.014, smooth=False)
    # Tapered cast-iron lower body (Z = 0.14..0.72)
    b.add_cyl(0.105, 0.086, 0.58, segments=10, center=(0, 0, 0.43), mat="iron_dark", smooth=True)
    # Polished brass collar ring (Z = 0.72..0.79)
    b.add_cyl(0.095, 0.095, 0.07, segments=10, center=(0, 0, 0.755), mat="brass", bevel=0.008, smooth=True)
    # Upper neck & domed mushroom finial cap (Z = 0.79..0.96)
    b.add_cyl(0.084, 0.098, 0.07, segments=10, center=(0, 0, 0.825), mat="iron_dark", smooth=True)
    b.add_cyl(0.098, 0.068, 0.065, segments=10, center=(0, 0, 0.892), mat="iron_dark", smooth=True)
    b.add_cyl(0.068, 0.018, 0.038, segments=10, center=(0, 0, 0.943), mat="iron_dark", smooth=True)

    return b.finalize_and_export(os.path.join(OUT_DIR, "bollard_post.glb"))


def build_planter_box(mats):
    """11. Sculpted stone sidewalk planter box with soil bed."""
    b = KitBuilder("planter_box", mats)
    w, d, h = 1.24, 1.24, 0.70

    # Stepped beveled base plinth
    b.add_box((w + 0.08, d + 0.08, 0.11), center=(0, 0, 0.055), mat="stone_trim", bevel=0.016, smooth=False)
    # Main carved limestone body
    b.add_box((w - 0.06, d - 0.06, h - 0.18), center=(0, 0, 0.11 + (h - 0.18) * 0.5),
              mat="limestone", bevel=0.0, smooth=False)
    # 4 corner pilasters for crisp architectural shadow relief
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((0.16, 0.16, h - 0.16), center=(sx * (w * 0.5 - 0.07), sy * (d * 0.5 - 0.07), 0.11 + (h - 0.16) * 0.5),
                      mat="stone_trim", bevel=0.0, smooth=False)

    # Heavy overhanging top coping rim (4 separate rim rails framing the inner soil bed)
    rim_z = h - 0.045
    rim_t = 0.14
    rim_h = 0.095
    b.add_box((w + 0.10, rim_t, rim_h), center=(0,  (d * 0.5 - rim_t * 0.5 + 0.05), rim_z), mat="limestone", bevel=0.018, smooth=False)
    b.add_box((w + 0.10, rim_t, rim_h), center=(0, -(d * 0.5 - rim_t * 0.5 + 0.05), rim_z), mat="limestone", bevel=0.018, smooth=False)
    b.add_box((rim_t, d - rim_t * 1.4, rim_h), center=( (w * 0.5 - rim_t * 0.5 + 0.05), 0, rim_z), mat="limestone", bevel=0.018, smooth=False)
    b.add_box((rim_t, d - rim_t * 1.4, rim_h), center=(-(w * 0.5 - rim_t * 0.5 + 0.05), 0, rim_z), mat="limestone", bevel=0.018, smooth=False)

    # Mounded dark rich soil bed sitting slightly below coping lip
    b.add_cyl(0.56, 0.40, 0.08, segments=8, center=(0, 0, h - 0.06), rot=(0, 0, math.pi / 8.0),
              mat="soil", smooth=True)
    b.add_box((w - 0.24, d - 0.24, 0.06), center=(0, 0, h - 0.09), mat="soil", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "planter_box.glb"))


def build_vending_kiosk(mats):
    """12. Sleek modern urban vending machine / newsstand kiosk with warm illuminated display front."""
    b = KitBuilder("vending_kiosk", mats)
    # Front faces +Y (Godot -Z), grounded at Z=0
    w, d, h = 1.12, 0.78, 1.94

    # Dark recessed toe-kick plinth
    b.add_box((w - 0.08, d - 0.08, 0.10), center=(0, 0, 0.05), mat="iron_dark", bevel=0.01, smooth=False)
    # Main beveled enamel chassis
    b.add_box((w, d, h - 0.10), center=(0, 0, 0.10 + (h - 0.10) * 0.5),
              mat="enamel_teal", bevel=0.032, smooth=False)

    # Cream/brushed-metal front surround bezel
    b.add_box((w - 0.10, 0.05, h - 0.24), center=(0, d * 0.5 + 0.01, 1.02),
              mat="enamel_cream", bevel=0.012, smooth=False)

    # Sleek angled top rain-hood visor overhang
    b.add_box((w + 0.08, d + 0.22, 0.08), center=(0, 0.09, h + 0.02), rot=(0.08, 0, 0),
              mat="iron_dark", bevel=0.016, smooth=False)
    # Warm glowing marquee header strip under hood
    b.add_box((w - 0.16, 0.04, 0.14), center=(0, d * 0.5 + 0.035, h - 0.14),
              mat="kiosk_accent", smooth=False)

    # Warm illuminated product showcase glass display (left 2/3 of front)
    b.add_box((0.64, 0.04, 0.96), center=(-0.14, d * 0.5 + 0.032, 1.18),
              mat="kiosk_glow", smooth=False)
    # 3 slim horizontal shelf mullions across the illuminated display
    for sz in (0.92, 1.18, 1.44):
        b.add_box((0.64, 0.025, 0.022), center=(-0.14, d * 0.5 + 0.055, sz), mat="iron_dark", smooth=False)

    # Right-side brushed steel payment & selection keypad panel
    b.add_box((0.24, 0.04, 0.62), center=(0.34, d * 0.5 + 0.035, 1.16),
              mat="steel_brush", bevel=0.008, smooth=False)
    b.add_box((0.14, 0.025, 0.10), center=(0.34, d * 0.5 + 0.055, 1.34),
              mat="lightbox_ad", smooth=False)

    # Lower recessed dispense pickup bin
    b.add_box((0.76, 0.07, 0.28), center=(-0.06, d * 0.5 + 0.025, 0.40),
              mat="iron_dark", bevel=0.012, smooth=False)
    b.add_box((0.68, 0.04, 0.20), center=(-0.06, d * 0.5 + 0.05, 0.40),
              mat="louver_dark", smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "vending_kiosk.glb"))


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------

BUILDERS = [
    build_cafe_set,
    build_awning_curved,
    build_awning_sloped,
    build_balcony_iron,
    build_rooftop_hvac,
    build_rooftop_skylight,
    build_fire_escape,
    build_bus_shelter,
    build_street_bench,
    build_bollard_post,
    build_planter_box,
    build_vending_kiosk,
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    clear_scene()
    mats = palette()
    print(f"Building Endless Drive modular street kit -> {OUT_DIR}")
    total_tris = 0
    over = []
    for fn in BUILDERS:
        t = fn(mats)
        total_tris += t
        if t > MAX_TRIS:
            over.append((fn.__name__, t))
    print(f"Done: {len(BUILDERS)} assets exported, {total_tris} total tris (avg {total_tris / len(BUILDERS):.1f} tris/asset).")
    if over:
        raise RuntimeError(f"Assets over {MAX_TRIS} tris: {over}")


if __name__ == "__main__":
    main()
