"""Headless Blender 5.0.1 generator for Endless Drive's stylized PS2/Dreamcast citizens & wildlife.

Run:
    /Applications/Blender.app/Contents/MacOS/Blender --background --python tools/blender/make_citizens.py

Outputs 6 crisp, beveled, low-poly stylized `.glb` assets into `assets/models/citizens/`:
    - walker.glb    (~220 tris) : Stylized pedestrian with UV2 limb stride masks & coat color-blocking
    - umbrella.glb  (~110 tris) : Domed translucent/vinyl rain umbrella + J-handle aligned to walker hand
    - seated.glb    (~190 tris) : Relaxed cafe/bench seated silhouette
    - dog.glb       (~175 tris) : Charming sidewalk dog with UV2 trot legs & wagging tail
    - bird.glb      (~84 tris)  : Stylized swept-wing seagull / plaza pigeon with UV2 wing-flap masks
    - deer.glb      (~240 tris) : Graceful twilight forest deer/stag with antlers, ears & eye glint

Coordinate convention (after glTF export_yup=True):
    - Godot +Y = Up (Blender +Z), grounded at Y = 0
    - Godot -Z = Forward (Blender +Y)
    - Godot +X = Right (Blender +X)

Vertex attribute contract (single surface per GLB for 1-draw-call MultiMesh rendering):
    - COLOR_0 (Col): RGB = stylized base tint * baked vertical/underface AO; A = part zone ID
    - TEXCOORD_0 (UVMap): clean box-projected UVs
    - TEXCOORD_1 (UV2): (limb_id, limb_weight) pre-flipped for glTF so Godot reads exact (limb_id, limb_weight)
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "citizens")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not bpy.context.scene:
        bpy.data.scenes.new("Scene")


def make_single_material(name):
    """Single clean Principled material using vertex color Col so glTF exports 1 surface + COLOR_0."""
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
    vcol = nt.nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    nt.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.78
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


class StylizedBuilder:
    """Builds a single-surface low-poly beveled mesh with per-part COLOR_0 and UV2 limb animation tags."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.parts = []  # list of (face_list_placeholder_tag, col_rgba, uv2_fn)
        self.col_layer = self.bm.loops.layers.color.new("Col")
        self.uv0_layer = self.bm.loops.layers.uv.new("UVMap")
        self.uv2_layer = self.bm.loops.layers.uv.new("UV2")
        self._face_meta = {}  # bmface -> (base_rgb, part_a, uv2_mode, uv2_cfg)

    def _merge(self, tmp, base_rgb, part_a, limb_id=0.5, weight_fn=None, smooth=False):
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        vmap = {v: self.bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.smooth = smooth
                self._face_meta[nf] = (base_rgb, part_a, limb_id, weight_fn)
            except ValueError:
                pass
        tmp.free()

    def add_box(self, size, center=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, bevel_segs=1,
                rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=False):
        sx, sy, sz = size
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        bmesh.ops.scale(tmp, vec=(sx, sy, sz), verts=tmp.verts)
        if bevel > 0.0:
            b = min(bevel, min(sx, sy, sz) * 0.42)
            bmesh.ops.bevel(
                tmp, geom=list(tmp.edges), offset=b, segments=bevel_segs,
                profile=0.5, affect="EDGES", clamp_overlap=True,
            )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_taper_box(self, bot_xy, top_xy, height, center=(0, 0, 0), rot=(0, 0, 0),
                      top_offset=(0.0, 0.0), bevel=0.0,
                      rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=False):
        """Tapered rectangular prism centered at `center` along Z from -h/2 to +h/2."""
        bx, by = bot_xy[0] * 0.5, bot_xy[1] * 0.5
        tx, ty = top_xy[0] * 0.5, top_xy[1] * 0.5
        ox, oy = top_offset
        hz = height * 0.5
        tmp = bmesh.new()
        v = [
            tmp.verts.new((-bx, -by, -hz)),
            tmp.verts.new(( bx, -by, -hz)),
            tmp.verts.new(( bx,  by, -hz)),
            tmp.verts.new((-bx,  by, -hz)),
            tmp.verts.new((-tx + ox, -ty + oy,  hz)),
            tmp.verts.new(( tx + ox, -ty + oy,  hz)),
            tmp.verts.new(( tx + ox,  ty + oy,  hz)),
            tmp.verts.new((-tx + ox,  ty + oy,  hz)),
        ]
        tmp.faces.new([v[3], v[2], v[1], v[0]])
        tmp.faces.new([v[4], v[5], v[6], v[7]])
        tmp.faces.new([v[0], v[1], v[5], v[4]])
        tmp.faces.new([v[1], v[2], v[6], v[5]])
        tmp.faces.new([v[2], v[3], v[7], v[6]])
        tmp.faces.new([v[3], v[0], v[4], v[7]])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(
                tmp, geom=list(tmp.edges), offset=bevel, segments=1,
                profile=0.5, affect="EDGES", clamp_overlap=True,
            )
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_cyl(self, r_bot, r_top, depth, segments=6, center=(0, 0, 0), rot=(0, 0, 0),
                cap_ends=True, scale_xy=(1.0, 1.0),
                rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=True):
        tmp = bmesh.new()
        bmesh.ops.create_cone(
            tmp, cap_ends=cap_ends, cap_tris=False, segments=segments,
            radius1=r_bot, radius2=r_top, depth=depth,
        )
        if scale_xy != (1.0, 1.0):
            bmesh.ops.scale(tmp, vec=(scale_xy[0], scale_xy[1], 1.0), verts=tmp.verts)
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_limb(self, p0, p1, r0, r1, segments=5, scale_x=1.0, cap_ends=True,
                 rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=True):
        """Tapered limb segment connecting p0 -> p1."""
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
            tmp, cap_ends=cap_ends, cap_tris=False, segments=segments,
            radius1=r0, radius2=r1, depth=length,
        )
        if scale_x != 1.0:
            bmesh.ops.scale(tmp, vec=(scale_x, 1.0, 1.0), verts=tmp.verts)
        xf = Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_ellipsoid(self, radii, center=(0, 0, 0), rot=(0, 0, 0), u_segs=7, v_segs=5,
                      rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=True):
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=u_segs, v_segments=v_segs, radius=1.0)
        bmesh.ops.scale(tmp, vec=radii, verts=tmp.verts)
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_prism(self, poly_xy, z0, z1, center=(0, 0, 0), rot=(0, 0, 0),
                  rgb=(0.8, 0.8, 0.8), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=False):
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
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def add_dome(self, rings_rz, segments=8, center=(0, 0, 0), rot=(0, 0, 0), double_sided=True,
                 rgb=(0.9, 0.9, 0.9), part_a=0.95, limb_id=0.5, weight_fn=None, smooth=True):
        """Revolved umbrella canopy from list of (radius, z) tuples from apex to rim."""
        tmp = bmesh.new()
        ring_verts = []
        for idx, (rad, zz) in enumerate(rings_rz):
            if rad < 1e-4:
                ring_verts.append([tmp.verts.new((0.0, 0.0, zz))])
            else:
                row = []
                for s in range(segments):
                    ang = (2.0 * math.pi * s) / segments
                    row.append(tmp.verts.new((math.cos(ang) * rad, math.sin(ang) * rad, zz)))
                ring_verts.append(row)

        def make_shell(verts_grid, flip=False):
            for r in range(len(verts_grid) - 1):
                a = verts_grid[r]
                b = verts_grid[r + 1]
                if len(a) == 1:
                    for s in range(segments):
                        s2 = (s + 1) % segments
                        tri = [a[0], b[s2], b[s]] if flip else [a[0], b[s], b[s2]]
                        tmp.faces.new(tri)
                else:
                    for s in range(segments):
                        s2 = (s + 1) % segments
                        quad = [a[s], a[s2], b[s2], b[s]]
                        if flip:
                            quad.reverse()
                        tmp.faces.new(quad)

        make_shell(ring_verts, flip=False)
        if double_sided:
            # Slight downward inner lining (-0.008 m) so underside is visible from low car camera!
            inner_grid = []
            for rad, zz in rings_rz:
                if rad < 1e-4:
                    inner_grid.append([tmp.verts.new((0.0, 0.0, zz - 0.008))])
                else:
                    row = []
                    for s in range(segments):
                        ang = (2.0 * math.pi * s) / segments
                        row.append(tmp.verts.new((math.cos(ang) * rad * 0.992, math.sin(ang) * rad * 0.992, zz - 0.008)))
                    inner_grid.append(row)
            make_shell(inner_grid, flip=True)

        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts)
        self._merge(tmp, rgb, part_a, limb_id, weight_fn, smooth=smooth)

    def finalize_and_export(self, filepath, ao_ground_h=0.55, ao_floor=0.70, max_tris=320):
        """Bake grounded AO into COLOR_0, write UV0 + UV2 limb masks, triangulate, export GLB."""
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.verts.ensure_lookup_table()
        zs = [v.co.z for v in self.bm.verts]
        z_min = min(zs) if zs else 0.0
        z_max = max(zs) if zs else 1.0
        z_span = max(z_max - z_min, 0.01)

        # Assign COLOR_0, UV0, and UV2 BEFORE triangulation (triangulate preserves loop layers!)
        for f in self.bm.faces:
            base_rgb, part_a, limb_id, weight_fn = self._face_meta.get(
                f, ((0.8, 0.8, 0.8), 0.95, 0.5, None)
            )
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            # Gentle directional shading baked into AO (warm top lift, soft cool underside)
            under_fac = 0.86 + 0.14 * max(-1.0, min(1.0, n.z))
            for loop in f.loops:
                co = loop.vert.co
                z_rel = (co.z - z_min) / max(ao_ground_h, 0.05)
                ground_ao = ao_floor + (1.0 - ao_floor) * min(1.0, max(0.0, z_rel))
                ao = min(1.0, ground_ao * under_fac)
                t_up = min(1.0, max(0.0, (co.z - z_min) / z_span))
                r = min(1.0, base_rgb[0] * ao * (0.98 + 0.04 * t_up))
                g = min(1.0, base_rgb[1] * ao * (0.98 + 0.02 * t_up))
                b = min(1.0, base_rgb[2] * ao * (1.02 - 0.03 * t_up))
                loop[self.col_layer] = (r, g, b, part_a)

                # Pack exact part_zone & baked AO into UV0 (100% preserved by glTF; pre-flip V!)
                loop[self.uv0_layer].uv = (float(part_a), 1.0 - float(ao))

                # UV2 limb mask: glTF flips V (v_godot = 1 - v_blender), so store (limb_id, 1 - w)!
                w = float(weight_fn(co)) if weight_fn is not None else 0.0
                w = max(0.0, min(1.0, w))
                loop[self.uv2_layer].uv = (float(limb_id), 1.0 - w)

        # Triangulate in BMesh to preserve exact loop attributes and measure true tri count
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        tri_count = len(self.bm.faces)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        mat = make_single_material(f"Mat_{self.name}")
        mesh.materials.append(mat)
        # Ensure UVMap is active primary UV layer
        if "UVMap" in mesh.uv_layers:
            mesh.uv_layers.active = mesh.uv_layers["UVMap"]

        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)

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

        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh, do_unlink=True)

        status = "OK" if tri_count <= max_tris else "OVER_BUDGET"
        print(f"  [CITIZEN] {self.name:<12} -> {tri_count:4d} tris  (budget <= {max_tris}) [{status}]")
        return tri_count


# ---------------------------------------------------------------------------
# 1. Stylized Walker (PS2 / Dreamcast / Art of Rally silhouette, ~220 tris)
# ---------------------------------------------------------------------------

def build_walker():
    """Standing height ~1.76m, grounded at Z=0, facing +Y (Godot -Z).
    COLOR.a zones:
      0.95 = jacket/coat torso & sleeves (tinted by INSTANCE_CUSTOM.rgb)
      0.72 = trousers / legs (darker complementary tone)
      0.48 = head / hands (warm stylized skin)
      0.22 = hair cap & shoes (rich espresso / charcoal contrast)
      0.06 = collar / scarf accent
    UV2.x limb IDs:
      0.50 = torso/head, 0.10 = left leg, 0.90 = right leg, 0.25 = left arm, 0.75 = right arm
    """
    b = StylizedBuilder("walker")

    def leg_w(co):
        return max(0.0, min(1.0, (0.88 - co.z) / 0.86))

    def arm_w(co):
        return max(0.0, min(1.0, (1.42 - co.z) / 0.62))

    # Shoes (grounded at Z = 0..0.10, facing +Y)
    for sx, lid in ((-0.105, 0.10), (0.105, 0.90)):
        b.add_taper_box(
            (0.095, 0.22), (0.082, 0.14), 0.095,
            center=(sx, 0.035, 0.048), top_offset=(0.0, -0.03),
            rgb=(0.24, 0.22, 0.24), part_a=0.22, limb_id=lid, weight_fn=leg_w, smooth=False,
        )

    # Legs / trousers (Z = 0.09..0.88, tapered cleanly toward ankle)
    for sx, lid in ((-0.105, 0.10), (0.105, 0.90)):
        b.add_limb(
            (sx, 0.0, 0.09), (sx * 0.95, 0.0, 0.88),
            r0=0.056, r1=0.088, segments=5, scale_x=0.94,
            rgb=(0.76, 0.78, 0.82), part_a=0.72, limb_id=lid, weight_fn=leg_w, smooth=True,
        )

    # Pelvis / coat skirt hem (bridges legs to tailored coat, Z = 0.78..0.98)
    b.add_taper_box(
        (0.36, 0.23), (0.31, 0.20), 0.24,
        center=(0.0, 0.0, 0.87), bevel=0.025,
        rgb=(0.94, 0.94, 0.94), part_a=0.95, limb_id=0.50, smooth=False,
    )

    # Tailored jacket / coat torso (beveled Art-of-Rally shoulders, Z = 0.98..1.45)
    b.add_taper_box(
        (0.31, 0.20), (0.42, 0.23), 0.47,
        center=(0.0, 0.0, 1.215), top_offset=(0.0, 0.01), bevel=0.032,
        rgb=(0.98, 0.98, 0.98), part_a=0.95, limb_id=0.50, smooth=False,
    )

    # Crisp collar / scarf accent band + sleek neck (Z = 1.43..1.55)
    b.add_cyl(
        0.125, 0.105, 0.085, segments=6, center=(0.0, 0.01, 1.47),
        scale_xy=(1.15, 0.98),
        rgb=(0.92, 0.88, 0.84), part_a=0.06, limb_id=0.50, smooth=True,
    )
    b.add_cyl(
        0.056, 0.052, 0.08, segments=5, center=(0.0, 0.01, 1.525),
        rgb=(0.90, 0.74, 0.62), part_a=0.48, limb_id=0.50, smooth=True,
    )

    # Stylized ovoid head (NO uncanny face! Z = 1.52..1.77)
    b.add_ellipsoid(
        (0.094, 0.104, 0.120), center=(0.0, 0.015, 1.635), u_segs=6, v_segs=4,
        rgb=(0.92, 0.76, 0.64), part_a=0.48, limb_id=0.50, smooth=True,
    )
    # Stylized hair cap / bob silhouette sitting snugly on back & crown of head
    b.add_taper_box(
        (0.195, 0.185), (0.165, 0.155), 0.125,
        center=(0.0, -0.020, 1.695), rot=(-0.18, 0.0, 0.0), bevel=0.022,
        rgb=(0.30, 0.24, 0.22), part_a=0.22, limb_id=0.50, smooth=False,
    )

    # Left arm (slightly curved natural swing)
    b.add_limb(
        (-0.245, 0.0, 1.39), (-0.275, 0.045, 0.88),
        r0=0.066, r1=0.046, segments=5,
        rgb=(0.95, 0.95, 0.95), part_a=0.95, limb_id=0.25, weight_fn=arm_w, smooth=True,
    )
    b.add_box(
        (0.065, 0.075, 0.085), center=(-0.278, 0.055, 0.835),
        rgb=(0.90, 0.74, 0.62), part_a=0.48, limb_id=0.25, weight_fn=arm_w, smooth=False,
    )

    # Right arm (matches left, raises smoothly in shader when holding rain umbrella!)
    b.add_limb(
        (0.245, 0.0, 1.39), (0.275, 0.045, 0.88),
        r0=0.066, r1=0.046, segments=5,
        rgb=(0.95, 0.95, 0.95), part_a=0.95, limb_id=0.75, weight_fn=arm_w, smooth=True,
    )
    b.add_box(
        (0.065, 0.075, 0.085), center=(0.278, 0.055, 0.835),
        rgb=(0.90, 0.74, 0.62), part_a=0.48, limb_id=0.75, weight_fn=arm_w, smooth=False,
    )

    return b.finalize_and_export(os.path.join(OUT_DIR, "walker.glb"), ao_ground_h=0.65, ao_floor=0.68, max_tris=320)


# ---------------------------------------------------------------------------
# 2. Stylized Rain Umbrella (~110 tris, aligned directly to walker local frame)
# ---------------------------------------------------------------------------

def build_umbrella():
    """Positioned in walker's local space so its handle sits in the raised right hand
    and the domed canopy hovers gracefully over the head!
    Blender coords: hand grip at (0.25, 0.24, 1.32), canopy apex around (0.12, 0.14, 2.18).
    COLOR.a: 0.95 = canopy (glows/reflects neon in rain!), 0.20 = shaft & J-hook handle.
    """
    b = StylizedBuilder("umbrella")

    grip = Vector((0.25, 0.23, 1.30))
    apex = Vector((0.10, 0.15, 2.22))
    shaft_dir = (apex - grip).normalized()
    quat = Vector((0, 0, 1)).rotation_difference(shaft_dir)
    tilt_euler = quat.to_euler("XYZ")

    def canopy_w(co):
        return max(0.0, min(1.0, (co.z - 1.30) / 0.92))

    # Sleek metallic shaft from grip to ferrule tip
    tip = apex + shaft_dir * 0.08
    b.add_limb(
        grip - shaft_dir * 0.04, tip, r0=0.011, r1=0.009, segments=5,
        rgb=(0.26, 0.28, 0.32), part_a=0.20, limb_id=0.50, weight_fn=canopy_w, smooth=True,
    )

    # Curved J-hook handle below grip
    h0 = grip - shaft_dir * 0.04
    h1 = h0 + Vector((0.0, -0.05, -0.075))
    h2 = h1 + Vector((0.0, -0.055, 0.035))
    b.add_limb(h0, h1, r0=0.016, r1=0.016, segments=4, rgb=(0.34, 0.22, 0.14), part_a=0.20, limb_id=0.50, weight_fn=canopy_w)
    b.add_limb(h1, h2, r0=0.015, r1=0.014, segments=4, rgb=(0.34, 0.22, 0.14), part_a=0.20, limb_id=0.50, weight_fn=canopy_w)

    # 8-panel classic domed rain umbrella canopy (radius 0.56 m, deep stylish dome!)
    rings = [
        (0.0,   0.00),
        (0.24, -0.055),
        (0.45, -0.155),
        (0.57, -0.275),
    ]
    b.add_dome(
        rings, segments=8, center=apex, rot=tilt_euler, double_sided=True,
        rgb=(0.98, 0.98, 0.99), part_a=0.95, limb_id=0.50, weight_fn=canopy_w, smooth=True,
    )

    return b.finalize_and_export(os.path.join(OUT_DIR, "umbrella.glb"), ao_ground_h=0.40, ao_floor=0.88, max_tris=180)


# ---------------------------------------------------------------------------
# 3. Relaxed Seated Figure (~190 tris, grounded feet at Z=0, hips at Z=0.46)
# ---------------------------------------------------------------------------

def build_seated():
    """Relaxed sidewalk bench / cafe silhouette, facing +Y (Godot -Z)."""
    b = StylizedBuilder("seated")

    def upper_w(co):
        return max(0.0, min(1.0, (co.z - 0.45) / 0.85))

    # Feet & lower shins grounded at Z = 0..0.46
    for sx, dy in ((-0.105, 0.34), (0.105, 0.39)):
        b.add_taper_box(
            (0.09, 0.20), (0.08, 0.13), 0.085,
            center=(sx, dy + 0.03, 0.043),
            rgb=(0.24, 0.22, 0.24), part_a=0.22, limb_id=0.50, smooth=False,
        )
        b.add_limb(
            (sx, dy, 0.08), (sx, 0.31, 0.46),
            r0=0.054, r1=0.072, segments=5,
            rgb=(0.76, 0.78, 0.82), part_a=0.72, limb_id=0.50, smooth=True,
        )
        # Thighs from hip back to knee
        b.add_limb(
            (sx * 0.95, -0.02, 0.48), (sx, 0.32, 0.46),
            r0=0.086, r1=0.072, segments=5,
            rgb=(0.76, 0.78, 0.82), part_a=0.72, limb_id=0.50, smooth=True,
        )

    # Seated hips + relaxed slightly-reclined coat torso
    b.add_taper_box(
        (0.35, 0.26), (0.31, 0.22), 0.18,
        center=(0.0, -0.02, 0.52),
        rgb=(0.94, 0.94, 0.94), part_a=0.95, limb_id=0.50, weight_fn=upper_w, smooth=False,
    )
    b.add_taper_box(
        (0.32, 0.22), (0.41, 0.23), 0.44,
        center=(0.0, -0.06, 0.81), rot=(-0.10, 0.0, 0.0),
        rgb=(0.98, 0.98, 0.98), part_a=0.95, limb_id=0.50, weight_fn=upper_w, smooth=False,
    )
    # Scarf / collar
    b.add_cyl(
        0.11, 0.10, 0.065, segments=6, center=(0.0, -0.07, 1.045),
        rgb=(0.92, 0.88, 0.84), part_a=0.06, limb_id=0.30, weight_fn=upper_w, smooth=True,
    )
    # Head & hair cap (UV2.x = 0.30 for gentle curious head idle!)
    b.add_ellipsoid(
        (0.090, 0.098, 0.114), center=(0.0, -0.065, 1.195), u_segs=6, v_segs=4,
        rgb=(0.92, 0.76, 0.64), part_a=0.48, limb_id=0.30, weight_fn=upper_w, smooth=True,
    )
    b.add_taper_box(
        (0.18, 0.17), (0.16, 0.15), 0.105,
        center=(0.0, -0.095, 1.255), rot=(-0.18, 0.0, 0.0),
        rgb=(0.30, 0.24, 0.22), part_a=0.22, limb_id=0.30, weight_fn=upper_w, smooth=False,
    )
    # Relaxed arms resting on knees / lap
    for sx in (-1.0, 1.0):
        b.add_limb(
            (sx * 0.22, -0.06, 0.98), (sx * 0.20, 0.16, 0.60),
            r0=0.062, r1=0.046, segments=4,
            rgb=(0.95, 0.95, 0.95), part_a=0.95, limb_id=0.50, weight_fn=upper_w, smooth=True,
        )

    return b.finalize_and_export(os.path.join(OUT_DIR, "seated.glb"), ao_ground_h=0.55, ao_floor=0.70, max_tris=240)


# ---------------------------------------------------------------------------
# 4. Charming Sidewalk Dog (~175 tris, grounded at Z=0, facing +Y)
# ---------------------------------------------------------------------------

def build_dog():
    """Stylized low-poly sidewalk dog (length ~0.78m, shoulder height ~0.46m).
    COLOR.a zones: 0.95 = coat fur, 0.45 = belly/snout cream, 0.15 = collar/nose accent.
    UV2.x limb IDs:
      0.50 = body, 0.10 = diag legs A (FL+RR), 0.90 = diag legs B (FR+RL),
      0.30 = wagging tail, 0.70 = ears/head
    """
    b = StylizedBuilder("dog")

    def leg_w(co):
        return max(0.0, min(1.0, (0.34 - co.z) / 0.34))

    def tail_w(co):
        # Pivot at tail base (0, -0.27, 0.42)
        return max(0.0, min(1.0, (-0.25 - co.y) / 0.24))

    def head_w(co):
        return max(0.0, min(1.0, (co.y - 0.18) / 0.28))

    # Torso: deep chest tapering to agile waist
    b.add_taper_box(
        (0.20, 0.52), (0.22, 0.48), 0.21,
        center=(0.0, 0.0, 0.38),
        rgb=(0.95, 0.92, 0.88), part_a=0.95, limb_id=0.50, smooth=False,
    )
    # Soft lighter chest/belly underside
    b.add_box(
        (0.16, 0.40, 0.06), center=(0.0, 0.03, 0.275),
        rgb=(0.96, 0.93, 0.86), part_a=0.45, limb_id=0.50, smooth=False,
    )

    # Neck & bright stylized collar!
    b.add_limb(
        (0.0, 0.18, 0.44), (0.0, 0.28, 0.58),
        r0=0.095, r1=0.078, segments=5,
        rgb=(0.95, 0.92, 0.88), part_a=0.95, limb_id=0.70, weight_fn=head_w, smooth=True,
    )
    b.add_cyl(
        0.098, 0.094, 0.048, segments=6, center=(0.0, 0.22, 0.50), rot=(0.55, 0.0, 0.0),
        rgb=(0.88, 0.24, 0.20), part_a=0.15, limb_id=0.70, weight_fn=head_w, smooth=False,
    )

    # Head + charming snout + button nose
    b.add_taper_box(
        (0.17, 0.19), (0.15, 0.16), 0.14,
        center=(0.0, 0.30, 0.61),
        rgb=(0.95, 0.92, 0.88), part_a=0.95, limb_id=0.70, weight_fn=head_w, smooth=False,
    )
    b.add_taper_box(
        (0.11, 0.14), (0.085, 0.12), 0.085,
        center=(0.0, 0.42, 0.585),
        rgb=(0.96, 0.92, 0.85), part_a=0.45, limb_id=0.70, weight_fn=head_w, smooth=False,
    )
    # Button nose (distinct zone 0.05 vs collar 0.15!)
    b.add_box(
        (0.055, 0.045, 0.045), center=(0.0, 0.49, 0.605),
        rgb=(0.14, 0.13, 0.15), part_a=0.05, limb_id=0.70, weight_fn=head_w, smooth=False,
    )
    # Perky stylized ears
    for sx in (-1.0, 1.0):
        b.add_taper_box(
            (0.055, 0.065), (0.022, 0.025), 0.11,
            center=(sx * 0.072, 0.27, 0.71), rot=(-0.18, sx * 0.22, 0.0),
            rgb=(0.82, 0.78, 0.74), part_a=0.95, limb_id=0.70, weight_fn=head_w, smooth=False,
        )

    # 4 legs with diagonal trot pairing
    legs = [
        (-0.075,  0.18, 0.10),  # Front-left
        ( 0.075,  0.18, 0.90),  # Front-right
        (-0.075, -0.19, 0.90),  # Rear-left
        ( 0.075, -0.19, 0.10),  # Rear-right
    ]
    for lx, ly, lid in legs:
        b.add_limb(
            (lx, ly, 0.0), (lx, ly, 0.33),
            r0=0.032, r1=0.046, segments=4,
            rgb=(0.92, 0.89, 0.85), part_a=0.95, limb_id=lid, weight_fn=leg_w, smooth=True,
        )

    # Jaunty upturned wagging tail!
    b.add_limb(
        (0.0, -0.25, 0.43), (0.0, -0.44, 0.62),
        r0=0.036, r1=0.020, segments=4,
        rgb=(0.95, 0.92, 0.88), part_a=0.95, limb_id=0.30, weight_fn=tail_w, smooth=True,
    )

    return b.finalize_and_export(os.path.join(OUT_DIR, "dog.glb"), ao_ground_h=0.32, ao_floor=0.68, max_tris=220)


# ---------------------------------------------------------------------------
# 5. Stylized Seagull / Plaza Pigeon (~84 tris, facing +Y)
# ---------------------------------------------------------------------------

def build_bird():
    """Swept-wing coastal gull / pigeon silhouette (wingspan ~1.0m, grounded/centered cleanly).
    COLOR.a zones: 0.95 = plumage body/wings, 0.45 = dark wingtips/tail tip, 0.15 = beak.
    UV2.x limb IDs: 0.50 = body, 0.10 = left wing (x < 0), 0.90 = right wing (x > 0).
    UV2.y = normalized span distance 0..1 from shoulder to wingtip.
    """
    b = StylizedBuilder("bird")

    def wing_w(co):
        return max(0.0, min(1.0, (abs(co.x) - 0.05) / 0.46))

    # Aerodynamic body & head (shifted slightly above Z=0 so perched pigeons sit cleanly on sidewalks!)
    b.add_ellipsoid(
        (0.075, 0.20, 0.068), center=(0.0, 0.0, 0.14), u_segs=5, v_segs=3,
        rgb=(0.98, 0.98, 0.98), part_a=0.95, limb_id=0.50, smooth=True,
    )
    b.add_ellipsoid(
        (0.052, 0.072, 0.054), center=(0.0, 0.21, 0.195), u_segs=5, v_segs=3,
        rgb=(0.99, 0.99, 0.99), part_a=0.95, limb_id=0.50, smooth=True,
    )
    # Beak
    b.add_limb(
        (0.0, 0.26, 0.192), (0.0, 0.35, 0.175),
        r0=0.022, r1=0.004, segments=3, cap_ends=False,
        rgb=(0.95, 0.68, 0.18), part_a=0.15, limb_id=0.50, smooth=False,
    )
    # Fanned tail
    b.add_prism(
        [(-0.04, -0.16), (0.04, -0.16), (0.095, -0.34), (-0.095, -0.34)],
        z0=0.125, z1=0.148,
        rgb=(0.88, 0.90, 0.94), part_a=0.45, limb_id=0.50, smooth=False,
    )

    # Swept inner + outer gull wings (left = -X, right = +X)
    for sx, lid in ((-1.0, 0.10), (1.0, 0.90)):
        # Inner wing panel
        poly_in = [
            (sx * 0.05,  0.11),
            (sx * 0.28,  0.07),
            (sx * 0.26, -0.10),
            (sx * 0.05, -0.09),
        ]
        if sx < 0:
            poly_in.reverse()
        b.add_prism(
            poly_in, z0=0.145, z1=0.172,
            rgb=(0.92, 0.94, 0.97), part_a=0.95, limb_id=lid, weight_fn=wing_w, smooth=False,
        )
        # Outer swept primary wingtip (darker charcoal gull tip!)
        poly_out = [
            (sx * 0.27,  0.065),
            (sx * 0.52, -0.06),
            (sx * 0.46, -0.15),
            (sx * 0.25, -0.095),
        ]
        if sx < 0:
            poly_out.reverse()
        b.add_prism(
            poly_out, z0=0.150, z1=0.170,
            rgb=(0.30, 0.34, 0.40), part_a=0.45, limb_id=lid, weight_fn=wing_w, smooth=False,
        )

    return b.finalize_and_export(os.path.join(OUT_DIR, "bird.glb"), ao_ground_h=0.20, ao_floor=0.82, max_tris=140)


# ---------------------------------------------------------------------------
# 6. Graceful Twilight Deer / Stag (~240 tris, grounded at Z=0, facing +Y)
# ---------------------------------------------------------------------------

def build_deer():
    """Graceful woodland silhouette deer/stag (shoulder height ~1.05m, antler tips ~1.72m).
    COLOR.a zones:
      0.95 = warm russet-fawn coat
      0.55 = soft cream underbelly & white tail underside
      0.28 = antlers, hooves & nose
      0.06 = eye glint (catches headlights softly at twilight/night!)
    UV2.x limb IDs:
      0.50 = body & legs, 0.30 = alert neck & head, 0.15 = ears, 0.85 = antlers (scaled to 0 on does!)
    """
    b = StylizedBuilder("deer")

    def neck_w(co):
        return max(0.0, min(1.0, (co.z - 0.88) / 0.62))

    # Slender graceful legs (grounded at Z = 0..0.92)
    legs = [
        (-0.14,  0.40),
        ( 0.14,  0.40),
        (-0.15, -0.44),
        ( 0.15, -0.44),
    ]
    for lx, ly in legs:
        # Lower hoof/ankle + slender leg
        b.add_limb((lx, ly, 0.0), (lx, ly * 0.96, 0.56), r0=0.024, r1=0.036, segments=4, cap_ends=False,
                   rgb=(0.74, 0.54, 0.38), part_a=0.95, limb_id=0.50, smooth=True)
        # Upper thigh / shoulder
        b.add_limb((lx, ly * 0.96, 0.54), (lx * 0.90, ly * 0.92, 0.96), r0=0.040, r1=0.072, segments=4, cap_ends=False,
                   rgb=(0.78, 0.58, 0.41), part_a=0.95, limb_id=0.50, smooth=True)

    # Sculpted beveled barrel torso & haunches
    b.add_taper_box(
        (0.32, 1.04), (0.35, 0.96), 0.35,
        center=(0.0, -0.02, 0.96), bevel=0.045,
        rgb=(0.80, 0.58, 0.40), part_a=0.95, limb_id=0.50, smooth=False,
    )
    # Soft cream belly & white-tail underside
    b.add_box(
        (0.26, 0.78, 0.08), center=(0.0, -0.01, 0.77),
        rgb=(0.94, 0.90, 0.82), part_a=0.55, limb_id=0.50, smooth=False,
    )
    b.add_taper_box(
        (0.09, 0.06), (0.04, 0.04), 0.22,
        center=(0.0, -0.57, 1.00), rot=(-0.45, 0.0, 0.0),
        rgb=(0.95, 0.93, 0.88), part_a=0.55, limb_id=0.50, smooth=False,
    )

    # Raised alert neck (pivot around Y=0.38, Z=0.95)
    b.add_limb(
        (0.0, 0.38, 0.96), (0.0, 0.58, 1.40),
        r0=0.125, r1=0.082, segments=6, scale_x=0.82,
        rgb=(0.78, 0.57, 0.40), part_a=0.95, limb_id=0.30, weight_fn=neck_w, smooth=True,
    )

    # Diamond-sculpted deer head & tapered muzzle
    b.add_taper_box(
        (0.15, 0.24), (0.13, 0.20), 0.16,
        center=(0.0, 0.64, 1.44),
        rgb=(0.78, 0.58, 0.42), part_a=0.95, limb_id=0.30, weight_fn=neck_w, smooth=False,
    )
    b.add_taper_box(
        (0.10, 0.18), (0.065, 0.14), 0.095,
        center=(0.0, 0.81, 1.40), rot=(0.12, 0.0, 0.0),
        rgb=(0.74, 0.55, 0.40), part_a=0.95, limb_id=0.30, weight_fn=neck_w, smooth=False,
    )
    # Dark muzzle tip
    b.add_box(
        (0.055, 0.04, 0.05), center=(0.0, 0.89, 1.39),
        rgb=(0.18, 0.16, 0.16), part_a=0.28, limb_id=0.30, weight_fn=neck_w, smooth=False,
    )

    # Subtle eye glint facets on both sides of head (catch twilight headlights softly!)
    for sx in (-1.0, 1.0):
        b.add_box(
            (0.018, 0.036, 0.032), center=(sx * 0.072, 0.69, 1.465),
            rgb=(0.98, 0.88, 0.62), part_a=0.06, limb_id=0.30, weight_fn=neck_w, smooth=False,
        )

    # Large attentive leaf-shaped ears (UV2.x = 0.15 for subtle ear twitch!)
    for sx in (-1.0, 1.0):
        b.add_taper_box(
            (0.055, 0.045), (0.022, 0.025), 0.17,
            center=(sx * 0.12, 0.57, 1.56), rot=(-0.22, sx * 0.58, 0.0),
            rgb=(0.84, 0.66, 0.50), part_a=0.95, limb_id=0.15, weight_fn=neck_w, smooth=False,
        )

    # Stylized branched antlers (UV2.x = 0.85 -> shader hides cleanly on does!)
    for sx in (-1.0, 1.0):
        root = Vector((sx * 0.05, 0.60, 1.51))
        mid = Vector((sx * 0.18, 0.58, 1.68))
        tip = Vector((sx * 0.25, 0.65, 1.84))
        tine = Vector((sx * 0.15, 0.72, 1.78))
        b.add_limb(root, mid, r0=0.018, r1=0.014, segments=3, cap_ends=False,
                   rgb=(0.82, 0.76, 0.66), part_a=0.28, limb_id=0.85, weight_fn=neck_w, smooth=False)
        b.add_limb(mid, tip, r0=0.013, r1=0.007, segments=3, cap_ends=False,
                   rgb=(0.86, 0.81, 0.72), part_a=0.28, limb_id=0.85, weight_fn=neck_w, smooth=False)
        b.add_limb(mid, tine, r0=0.011, r1=0.006, segments=3, cap_ends=False,
                   rgb=(0.86, 0.81, 0.72), part_a=0.28, limb_id=0.85, weight_fn=neck_w, smooth=False)

    return b.finalize_and_export(os.path.join(OUT_DIR, "deer.glb"), ao_ground_h=0.65, ao_floor=0.70, max_tris=320)


BUILDERS = [
    build_walker,
    build_umbrella,
    build_seated,
    build_dog,
    build_bird,
    build_deer,
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    clear_scene()
    print(f"Building Endless Drive stylized PS2 citizens & wildlife -> {OUT_DIR}")
    total = 0
    for fn in BUILDERS:
        total += fn()
    print(f"Done: {len(BUILDERS)} models exported ({total} total tris).")


if __name__ == "__main__":
    main()
