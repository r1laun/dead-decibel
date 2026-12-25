#!/usr/bin/env python3
"""
DEAD DECIBEL / НИИ-07 — Variant 2B Heavy Soviet AI Automaton + Trailing Bio-Vines
Builds a fully rigged, multi-material, animated `game/assets/models/monster_stalker.glb`
in Blender 5.3 matching the approved Variant 2B concept art + wet floor-dragging vines.

Compatible 100% with MonsterDirector:
- Same orientation (+Y forward in Blender -> +Z/-Z in Godot), height ~2.24m
- Exact bone names: Root, Pelvis, SpineLow, SpineMid, SpineUpper, Neck, Head, Jaw,
  Shoulder.L/R, UpperArm.L/R, Forearm.L/R, Hand.L/R, Thigh.L/R, Shin.L/R, Foot.L/R
  + hinged face plates, 3 articulated trailing vines, jointed wrist chains and independent claws
- NLA actions authored in listener_motion.py
- Exact emissive materials: VisorGlow (single piercing green camera eye) & TubeGlow (chest vacuum tubes)
"""
import math
import os
import sys
from collections import Counter
import bpy
import bmesh
from mathutils import Euler, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from listener_motion import bake_actions

BASE_GAME = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game"))
TEX_DIR = os.path.join(BASE_GAME, "assets", "textures")
MODEL_DIR = os.path.join(BASE_GAME, "assets", "models")
os.makedirs(MODEL_DIR, exist_ok=True)


def load_img(filename: str, non_color: bool = False, max_size: int = 256):
    path = os.path.join(TEX_DIR, filename)
    img = bpy.data.images.load(path, check_existing=True)
    if max_size > 0 and (img.size[0] > max_size or img.size[1] > max_size):
        w, h = img.size[0], img.size[1]
        scale = max_size / max(w, h)
        img.scale(max(1, int(round(w * scale))), max(1, int(round(h * scale))))
        img.pack()
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def make_mat(
    name: str,
    tex_file: str = "",
    norm_file: str = "",
    base_col=(1.0, 1.0, 1.0, 1.0),
    roughness: float = 0.55,
    metallic: float = 0.0,
    emission_col=None,
    emission_strength: float = 0.0,
    normal_strength: float = 1.0,
    specular_ior: float = 0.5,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = base_col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior
    if emission_col is not None and emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission_col[:3], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if tex_file:
        ti = nodes.new("ShaderNodeTexImage")
        ti.image = load_img(tex_file, False, max_size=256)
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        links.new(ti.outputs["Color"], mix.inputs[6])
        mix.inputs[7].default_value = base_col
        links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        if norm_file:
            ni = nodes.new("ShaderNodeTexImage")
            ni.image = load_img(norm_file, True, max_size=256)
            nm = nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = normal_strength
            links.new(ni.outputs["Color"], nm.inputs["Color"])
            links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def assign_cubic_uvs(bm: bmesh.types.BMesh, repeat: float = 2.2) -> None:
    uv_layer = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            co = lp.vert.co
            if az >= ax and az >= ay:
                u, v = co.x, co.y
            elif ax >= ay and ax >= az:
                u, v = co.y, co.z
            else:
                u, v = co.x, co.z
            lp[uv_layer].uv = (u * repeat + 0.5, v * repeat + 0.5)


# ===========================================================================
# BMESH PRIMITIVES FOR HEAVY INDUSTRIAL AUTOMATON + ORGANIC BIO-VINES
# ===========================================================================
def add_box(bm, size, center, rot=Euler((0, 0, 0)), bevel_w=0.0):
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    bmesh.ops.scale(bm, vec=size, verts=verts)
    if bevel_w > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=2, affect="EDGES", clamp_overlap=True)
        # Re-gather all connected verts after bevel
        vset = set(verts)
        for e in edges:
            if e.is_valid:
                vset.update(e.verts)
        # Safer: create in temp bmesh when beveling
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=rot.to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=center, verts=verts)


def add_bevel_box(bm_target, size, center, rot=Euler((0, 0, 0)), bevel_w=0.012, segs=2):
    tmp = bmesh.new()
    ret = bmesh.ops.create_cube(tmp, size=1.0)
    bmesh.ops.scale(tmp, vec=size, verts=ret["verts"])
    if bevel_w > 0.0:
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bevel_w, segments=segs, affect="EDGES", clamp_overlap=True)
    bmesh.ops.rotate(tmp, cent=(0, 0, 0), matrix=rot.to_matrix(), verts=list(tmp.verts))
    bmesh.ops.translate(tmp, vec=center, verts=list(tmp.verts))
    # Copy into bm_target
    vmap = {v.index: bm_target.verts.new(v.co) for v in tmp.verts}
    tmp.verts.ensure_lookup_table()
    for f in tmp.faces:
        try:
            bm_target.faces.new([vmap[v.index] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


def add_cyl(bm, r1, r2, depth, center, rot=Euler((0, 0, 0)), segs=14):
    ret = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=depth)
    verts = ret["verts"]
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=rot.to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=center, verts=verts)


def add_sphere(bm, radius, scale_vec, center, rot=Euler((0, 0, 0)), subdiv=2):
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    verts = ret["verts"]
    bmesh.ops.scale(bm, vec=scale_vec, verts=verts)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=rot.to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=center, verts=verts)


def add_tube(bm, pts_radii, segs=8, cap_start=True, cap_end=True, rib_amp=0.0, rib_freq=0.0):
    rings = []
    n_pts = len(pts_radii)
    prev_up = Vector((0.0, 0.0, 1.0))
    for idx, (pt, rx, ry) in enumerate(pts_radii):
        if idx == 0:
            tang = (pts_radii[1][0] - pt).normalized()
        elif idx == n_pts - 1:
            tang = (pt - pts_radii[idx - 1][0]).normalized()
        else:
            tang = (pts_radii[idx + 1][0] - pts_radii[idx - 1][0]).normalized()
        if tang.length < 1e-6:
            tang = Vector((0.0, 0.0, 1.0))
        if abs(tang.dot(prev_up)) > 0.94:
            ref = Vector((1.0, 0.0, 0.0)) if abs(tang.x) < 0.8 else Vector((0.0, 1.0, 0.0))
        else:
            ref = prev_up
        side = tang.cross(ref).normalized()
        up = side.cross(tang).normalized()
        prev_up = up

        rib = 1.0 + rib_amp * math.sin(idx * rib_freq) if rib_amp > 0.0 else 1.0
        ring = []
        for si in range(segs):
            a = (si / segs) * math.tau
            off = side * (math.cos(a) * rx * rib) + up * (math.sin(a) * ry * rib)
            ring.append(bm.verts.new(pt + off))
        rings.append(ring)

    for r_i in range(len(rings) - 1):
        r0, r1 = rings[r_i], rings[r_i + 1]
        for si in range(segs):
            sn = (si + 1) % segs
            bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))
    if cap_start and rings:
        bm.faces.new(list(reversed(rings[0])))
    if cap_end and rings:
        bm.faces.new(rings[-1])


def add_chain_link(bm, center: Vector, rot_euler: Euler, rx=0.017, ry=0.028, wire_r=0.0055, ring_pts=10, segs=5):
    rot_m = rot_euler.to_matrix()
    pts = [center + rot_m @ Vector((math.cos(i / ring_pts * math.tau) * rx, 0.0, math.sin(i / ring_pts * math.tau) * ry)) for i in range(ring_pts)]
    rings = []
    up0 = (rot_m @ Vector((0.0, 1.0, 0.0))).normalized()
    for idx in range(ring_pts):
        tang = (pts[(idx + 1) % ring_pts] - pts[(idx - 1) % ring_pts]).normalized()
        side = tang.cross(up0).normalized()
        up = side.cross(tang).normalized()
        ring = [bm.verts.new(pts[idx] + side * (math.cos(si / segs * math.tau) * wire_r) + up * (math.sin(si / segs * math.tau) * wire_r)) for si in range(segs)]
        rings.append(ring)
    for idx in range(ring_pts):
        r0, r1 = rings[idx], rings[(idx + 1) % ring_pts]
        for si in range(segs):
            sn = (si + 1) % segs
            bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))


def add_rivets_line(bm, p0: Vector, p1: Vector, count: int, normal_dir: Vector, r=0.007):
    nd = normal_dir.normalized()
    for i in range(count):
        t = i / max(1, count - 1) if count > 1 else 0.5
        c = p0.lerp(p1, t) + nd * (r * 0.4)
        add_sphere(bm, r, (1.0, 1.0, 1.0), c, subdiv=1)


def add_dome_pauldron(bm_armor, bm_iron, side: int, center: Vector):
    """Build Variant 2B heavy curved Soviet shoulder pauldron + riveted rim + 2 steel roll-bars."""
    # Curved dome shell using scaled hemi-icosphere flattened slightly on inner edge
    tmp = bmesh.new()
    ret = bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=1.0)
    for v in tmp.verts:
        # Keep upper/outer dome hemisphere
        co = v.co
        # Squash underside into flat heavy rim
        if co.z < -0.18:
            co.z = -0.18 + (co.z + 0.18) * 0.12
        # Asymmetric heavy Soviet pauldron proportions (wide, deep, drooping outward)
        co.x = co.x * 0.165 + side * 0.035
        co.y = co.y * 0.175
        co.z = co.z * 0.145
        # Slight outward droop
        if co.x * side > 0.0:
            co.z -= (co.x * side) * 0.24
    bmesh.ops.rotate(tmp, cent=(0, 0, 0), matrix=Euler((0.12, side * 0.22, 0.0)).to_matrix(), verts=list(tmp.verts))
    bmesh.ops.translate(tmp, vec=center, verts=list(tmp.verts))
    vmap = {v.index: bm_armor.verts.new(v.co) for v in tmp.verts}
    for f in tmp.faces:
        try:
            bm_armor.faces.new([vmap[v.index] for v in f.verts])
        except ValueError:
            pass
    tmp.free()

    # Heavy bolted trim arc & rivets along outer pauldron lip
    lip_pts = []
    for i in range(9):
        t = i / 8.0
        ang = -1.25 + t * 2.50
        p = center + Vector((side * (0.145 + 0.022 * math.cos(ang)), math.sin(ang) * 0.162, -0.055 - 0.025 * math.cos(ang)))
        lip_pts.append((p, 0.014, 0.016))
        if i % 2 == 0:
            add_sphere(bm_iron, 0.0085, (1.0, 1.0, 1.0), p + Vector((side * 0.012, 0.0, 0.012)), subdiv=1)
    add_tube(bm_iron, lip_pts, segs=6)

    # Signature Variant 2B welded steel roll-bars / grab-handles protruding from top of each shoulder!
    for bar_off_y, bar_off_z, bar_x_in, bar_x_out in [
        (-0.045, 0.095, 0.03, 0.13),
        (0.055, 0.070, 0.05, 0.145),
    ]:
        p_in = center + Vector((side * bar_x_in, bar_off_y, bar_off_z))
        p_mid1 = center + Vector((side * (bar_x_in + 0.015), bar_off_y, bar_off_z + 0.068))
        p_mid2 = center + Vector((side * (bar_x_out + 0.015), bar_off_y, bar_off_z + 0.052))
        p_out = center + Vector((side * bar_x_out, bar_off_y, bar_off_z - 0.025))
        add_tube(bm_iron, [
            (p_in, 0.011, 0.011),
            (p_mid1, 0.010, 0.010),
            (p_mid2, 0.010, 0.010),
            (p_out, 0.011, 0.011),
        ], segs=6)


def add_organic_vine(bm_vine, bm_leaf, ctrl_pts: list, r_start: float, r_end: float,
                     wiggle: float = 0.016, seed: float = 0.0, add_shoots: bool = True, segs: int = 6):
    """Subdivide control points into a gnarled, twisting damp subterranean bio-vine with offshoot tendrils."""
    dense = []
    n_seg = len(ctrl_pts) - 1
    sub_per = 4
    total = n_seg * sub_per
    for si in range(n_seg):
        p0, p1 = ctrl_pts[si], ctrl_pts[si + 1]
        for k in range(sub_per):
            gt = (si * sub_per + k) / float(total)
            p = p0.lerp(p1, k / float(sub_per))
            # Organic gnarl & knot swelling
            knot = 1.0 + 0.24 * math.sin(gt * 29.0 + seed) * math.cos(gt * 13.0 + seed * 1.7)
            r = (r_start * (1.0 - gt) + r_end * gt) * knot
            env = math.sin(min(1.0, gt * 6.0) * math.pi * 0.5)
            wx = math.sin(gt * 17.0 + seed) * wiggle * env
            wy = math.cos(gt * 14.0 + seed * 1.3) * wiggle * 0.7 * env
            wz = math.sin(gt * 21.0 + seed * 2.1) * wiggle * 0.45 * env
            pt = Vector((p.x + wx, p.y + wy, max(0.018, p.z + wz)))
            dense.append((pt, r, r * 0.88))
    dense.append((Vector((ctrl_pts[-1].x, ctrl_pts[-1].y, max(0.014, ctrl_pts[-1].z))), r_end * 0.55, r_end * 0.55))
    add_tube(bm_vine, dense, segs=segs)

    # Add creepy curled side tendrils & withered damp thorn-leaves along the vine
    if add_shoots:
        for idx in range(3, len(dense) - 2, 4):
            base_p, br, _ = dense[idx]
            ang = idx * 2.15 + seed
            dir_v = Vector((math.cos(ang), math.sin(ang) * 0.85, 0.28 + 0.25 * math.sin(ang * 1.7))).normalized()
            slen = 0.055 + 0.045 * (0.5 + 0.5 * math.sin(idx * 1.3 + seed))
            p_mid = base_p + dir_v * (slen * 0.55) + Vector((0, 0, 0.012))
            p_tip = base_p + dir_v * slen + Vector((math.sin(ang) * 0.025, -0.025, -0.018))
            p_tip.z = max(0.016, p_tip.z)
            add_tube(bm_leaf, [
                (base_p, br * 0.52, br * 0.48),
                (p_mid, br * 0.34, br * 0.30),
                (p_tip, 0.0022, 0.0022),
            ], segs=4)


def build_variant_2b_monster() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Material Palette (tuned for FNAF 3 × НИИ-07 damp olive lighting!)
    mat_armor = make_mat(
        "AutomatonArmor",
        "rusted_metal.png",
        "rusted_metal_n.png",
        base_col=(0.44, 0.52, 0.24, 1.0),   # Chipped Soviet olive-green enamel plating
        roughness=0.50,
        metallic=0.54,
        normal_strength=1.25,
    )
    mat_bakelite = make_mat(
        "AutomatonBakelite",
        "rusted_metal.png",
        "rusted_metal_n.png",
        base_col=(0.40, 0.46, 0.22, 1.0),   # Grimy weathered olive-bakelite matching torso patina
        roughness=0.52,
        metallic=0.22,
        normal_strength=1.15,
    )
    mat_steel = make_mat(
        "ChassisSteel",
        "rusted_metal.png",
        "rusted_metal_n.png",
        base_col=(0.24, 0.22, 0.19, 1.0),   # Heavy dark oiled/rusted iron chassis & chains
        roughness=0.42,
        metallic=0.88,
        normal_strength=1.15,
    )
    mat_chrome = make_mat(
        "ChromePiston",
        "",
        "",
        base_col=(0.62, 0.66, 0.60, 1.0),   # Gleaming hydraulic cylinder rods
        roughness=0.22,
        metallic=0.95,
    )
    mat_copper = make_mat(
        "CopperCoil",
        "",
        "",
        base_col=(0.66, 0.36, 0.15, 1.0),   # Exposed copper induction coils in chest cavity
        roughness=0.36,
        metallic=0.86,
    )
    mat_cable = make_mat(
        "CableRubber",
        "",
        "",
        base_col=(0.045, 0.050, 0.042, 1.0),  # Thick ribbed black hydraulic hoses
        roughness=0.42,
        metallic=0.08,
    )
    mat_void = make_mat(
        "SocketVoid",
        "",
        "",
        base_col=(0.002, 0.002, 0.002, 1.0),  # Pitch-black empty eye socket & acoustic slit
        roughness=1.0,
        specular_ior=0.0,
    )
    mat_eye = make_mat(
        "VisorGlow",
        "",
        "",
        base_col=(0.78, 1.00, 0.72, 1.0),
        roughness=0.12,
        emission_col=(0.70, 1.00, 0.62),
        emission_strength=3.6,
    )
    mat_tubes = make_mat(
        "TubeGlow",
        "",
        "",
        base_col=(0.68, 0.92, 0.30, 1.0),
        roughness=0.18,
        emission_col=(0.58, 0.90, 0.22),
        emission_strength=2.2,
    )
    mat_vine = make_mat(
        "BioVine",
        "flesh_mutant.png",
        "flesh_mutant_n.png",
        base_col=(0.18, 0.28, 0.12, 1.0),   # Wet dark subterranean moss-green bio-vines!
        roughness=0.28,
        metallic=0.04,
        normal_strength=1.35,
    )
    mat_leaf = make_mat(
        "VineShoot",
        "flesh_mutant.png",
        "flesh_mutant_n.png",
        base_col=(0.12, 0.20, 0.08, 1.0),
        roughness=0.34,
        metallic=0.02,
    )

    palette = [
        mat_armor, mat_bakelite, mat_steel, mat_chrome, mat_copper,
        mat_cable, mat_void, mat_eye, mat_tubes, mat_vine, mat_leaf
    ]
    mat_to_idx = {m.name: idx for idx, m in enumerate(palette)}

    # Collect per-(bone_weight_fn, material) parts cleanly so every rigid robot part
    # deforms with zero organic jelly stretching, while vines & cables bend smoothly!
    joints = []  # (name, head, tail, parent), in mesh space
    parts = []  # list of (obj, mat, weight_fn)

    def add_part(name: str, bm: bmesh.types.BMesh, mat, weight_fn, uv_rep=2.2):
        assign_cubic_uvs(bm, repeat=uv_rep)
        mesh = bpy.data.meshes.new(name + "_mesh")
        bm.to_mesh(mesh)
        bm.free()
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        parts.append((obj, mat, weight_fn))
        return obj

    # =========================================================================
    # A) ICONIC VARIANT 2B HEAD (Blank split bakelite mask + 1 glowing green camera eye + empty socket + antennas)
    # =========================================================================
    head_c = Vector((0.0, 0.24, 2.02))
    w_head = lambda co: {"Head": 1.0}

    # Split the shell and grille on their existing seam. Duplicate the cut
    # vertices so each half can rotate rigidly about its own rear hinge.
    def add_split(name, mesh, material, uv_rep):
        for side, suffix in ((-1, "L"), (1, "R")):
            half = mesh.copy()
            bmesh.ops.bisect_plane(half, geom=list(half.verts) + list(half.edges) + list(half.faces),
                                   plane_co=(0, 0, 0), plane_no=(side, 0, 0), clear_inner=True, dist=1e-6)
            add_part(name + suffix, half, material, lambda co, s=suffix: {"Mask." + s: 1.0}, uv_rep)
        mesh.free()

    bm_mask = bmesh.new()
    # Elongated pill/oval weathered olive-bakelite helmet cranium (smooth, heavy, curved!)
    add_sphere(bm_mask, 1.0, (0.128, 0.142, 0.176), head_c, subdiv=3)
    # Tapered lower jaw/chin mask shell blending smoothly into oval skull
    add_sphere(bm_mask, 1.0, (0.098, 0.118, 0.115), head_c + Vector((0.0, 0.018, -0.092)), subdiv=2)
    # Armored shadowed brow ridge overhang
    add_bevel_box(bm_mask, (0.205, 0.105, 0.038), head_c + Vector((0.0, 0.056, 0.072)), Euler((0.14, 0, 0)), bevel_w=0.012, segs=2)
    add_split("HeadMask", bm_mask, mat_bakelite, 2.4)

    # Curved flush vertical dark acoustic slit hugging the exact front profile of the mask + pitch-black RIGHT eye socket!
    bm_hvoid = bmesh.new()
    slit_pts = []
    for si in range(11):
        st = si / 10.0
        ang = -1.12 + st * 2.18  # hugs from chin (-1.12 rad) over nose to crown (+1.06 rad)
        sy = head_c.y + math.cos(ang) * 0.136 + (0.008 if st < 0.35 else 0.0)
        sz = head_c.z + math.sin(ang) * 0.164 - (0.022 if st < 0.35 else 0.0)
        slit_pts.append((Vector((0.0, sy, sz)), 0.017, 0.010))
    add_tube(bm_hvoid, slit_pts, segs=6)
    # Deep pitch-black RIGHT empty eye socket recessed flush on curved face (+X)
    add_cyl(bm_hvoid, 0.032, 0.028, 0.042, head_c + Vector((0.056, 0.108, 0.020)), Euler((math.pi * 0.5, 0, -0.28)), segs=14)
    # Deep recessed LEFT eye camera housing interior (-X)
    add_cyl(bm_hvoid, 0.035, 0.030, 0.042, head_c + Vector((-0.056, 0.108, 0.020)), Euler((math.pi * 0.5, 0, 0.28)), segs=14)
    # Black backing just proud of the cylindrical caps. Even with a flashlight
    # on the face the second socket stays hollow and the iris has a dark rim.
    for side in (-1, 1):
        add_cyl(bm_hvoid, .029, .029, .006, head_c + Vector((side*.056, .135, .020)),
                Euler((math.pi*.5, 0, -side*.28)), segs=32)
    add_split("HeadVoid", bm_hvoid, mat_void, 1.0)

    # Head steel hardware: flush curved acoustic grille louvers, recessed camera bezel, bolted temple brackets, twin antennas!
    bm_hsteel = bmesh.new()
    for gi in range(12):
        st = (gi + 0.5) / 12.0
        ang = -1.02 + st * 2.00
        gy = head_c.y + math.cos(ang) * 0.143 + (0.006 if st < 0.35 else 0.0)
        gz = head_c.z + math.sin(ang) * 0.168 - (0.018 if st < 0.35 else 0.0)
        add_box(bm_hsteel, (0.034, 0.009, 0.006), Vector((0.0, gy, gz)), Euler((ang * 0.25, 0, 0)))
    # Left camera eye heavy recessed steel aperture ring bezel
    bezel_c = head_c + Vector((-0.056, 0.120, 0.020))
    add_cyl(bm_hsteel, 0.038, 0.033, 0.026, bezel_c, Euler((math.pi * 0.5, 0, 0.28)), segs=16)
    # Right empty eye cracked steel socket rim
    add_cyl(bm_hsteel, 0.035, 0.032, 0.014, head_c + Vector((0.056, 0.118, 0.020)), Euler((math.pi * 0.5, 0, -0.28)), segs=14)
    # Retaining rings and slotted fasteners read at catch-camera distance.
    for side in (-1, 1):
        ring = head_c + Vector((side * .056, .137, .020))
        turn = Euler((0, 0, -side * .28))
        for radius, wire in ((.033, .0045), (.028, .0017)):
            add_chain_link(bm_hsteel, ring, turn, rx=radius, ry=radius, wire_r=wire, ring_pts=36, segs=8)
        for i in range(6):
            theta = i * math.tau / 6
            bolt = ring + turn.to_matrix() @ Vector((.033*math.cos(theta), .004, .033*math.sin(theta)))
            add_cyl(bm_hsteel, .0028, .0025, .0028, bolt, Euler((math.pi*.5, 0, -side*.28)), segs=6)
    # Side temple acoustic mounts & rusted sonar whip antennas (exact 2B silhouette!)
    for side in (-1, 1):
        ear_p = head_c + Vector((side * 0.125, -0.005, 0.015))
        add_cyl(bm_hsteel, 0.030, 0.026, 0.032, ear_p, Euler((0, math.pi * 0.5, 0)), segs=12)
        ant_len = 0.22 if side == 1 else 0.18
        add_tube(bm_hsteel, [
            (ear_p + Vector((side * 0.014, 0, 0.01)), 0.007, 0.007),
            (ear_p + Vector((side * (0.02 + ant_len * 0.42), -0.01, ant_len * 0.55)), 0.0045, 0.0045),
            (ear_p + Vector((side * (0.03 + ant_len * 0.65), -0.02, ant_len)), 0.0028, 0.0028),
        ], segs=6)
        add_tube(bm_hsteel, [
            (ear_p + Vector((side * 0.014, 0, -0.015)), 0.005, 0.005),
            (ear_p + Vector((side * 0.085, 0.015, -0.032)), 0.0025, 0.0025),
        ], segs=5)
    add_bevel_box(bm_hsteel, (0.145, 0.055, 0.185), head_c + Vector((0.0, -0.115, 0.0)), bevel_w=0.010)
    add_split("HeadSteel", bm_hsteel, mat_steel, 2.5)

    # The two combs interleave behind the closed grille. As it opens, the
    # hooked tips emerge in front of a dark, corrugated speaker throat.
    for side, suffix in ((-1, "L"), (1, "R")):
        hinge = head_c + Vector((side*.072, -.070, .065))
        joints.append(("Mask." + suffix, hinge, hinge + Vector((0, .12, 0)), "Head"))
        comb, rail = bmesh.new(), bmesh.new()
        mounts = []
        for i in range(13):
            a = -.99 + i*.154 + side*.0385
            seat = head_c + Vector((side*.008, .116*math.cos(a), .154*math.sin(a) - .012))
            mounts.append((seat, .009, .011))
            length = (.039 + .011 * math.sin(i*4.2 + side)) * math.cos(a*.82)
            root = seat + Vector((0, .004, 0))
            elbow = root + Vector((-side*length*.46, .008, -.002))
            tip = root + Vector((-side*length, .002, -.009))
            add_tube(comb, [(root, .007, .007), (elbow, .005, .0045), (tip, .00065, .00065)], segs=6)
        add_tube(rail, mounts, segs=8)
        add_part("Rail" + suffix, rail, mat_steel, lambda co, s=suffix: {"Mask." + s: 1.0})
        add_part("Comb" + suffix, comb, mat_bakelite, lambda co, s=suffix: {"Mask." + s: 1.0})

    throat, ribs, barbs, coils = (bmesh.new() for _ in range(4))
    add_sphere(throat, 1.0, (.102, .065, .162), head_c + Vector((0, 0, -.005)), subdiv=3)
    center = head_c + Vector((0, .074, -.012))
    # The transducer sits in a nest of copper tendons, behind the moving teeth.
    for i in range(3):
        add_chain_link(ribs, center - Vector((0, .004*i, 0)), Euler(),
                       .037+i*.009, .074+i*.015, .004, ring_pts=36, segs=6)
    for i in range(26):
        a = i*math.tau/26
        x, z = math.cos(a), math.sin(a)
        root = center + Vector((.038*x, .002, .073*z))
        tip = center + Vector((.021*x + .003*z, .014, .051*z - .003*x))
        tip.y += .005*math.sin(13*a + i)
        add_tube(barbs, [(root, .005, .006), (root.lerp(tip,.48) + Vector((0,.004,0)), .0035, .003),
                         (tip, .0005, .0005)], segs=5)
        p0 = center + Vector((.056*x, -.031, .117*z))
        p1 = center + Vector((.048*x, -.002, .093*z))
        p2 = root + Vector((.002*z, 0, -.002*x))
        add_tube(coils, [(p0, .006,.007), (p1, .005,.006), (p2, .003,.004)], segs=6)
    add_part("Throat", throat, mat_void, w_head)
    add_part("Resonator", ribs, mat_steel, w_head)
    add_part("Coils", coils, mat_copper, w_head)
    add_part("Barbs", barbs, mat_bakelite, w_head)

    # ONE piercing cold pale-green glowing camera eye lens recessed cleanly inside its steel aperture ring!
    bm_eye = bmesh.new()
    lens = head_c + Vector((-.056, .140, .020))
    add_sphere(bm_eye, .016, (1.0, .5, 1.0), lens, Euler((0, 0, .28)), subdiv=3)
    joints.append(("Iris", lens, lens + Vector((-.010, .035, 0)), "Mask.L"))
    add_part("VisorEye", bm_eye, mat_eye, lambda co: {"Iris": 1.0}, 1.0)

    # Subtle lower acoustic vent-chin plate flush under jaw bound to Jaw
    bm_jaw = bmesh.new()
    add_bevel_box(bm_jaw, (0.078, 0.042, 0.036), head_c + Vector((0.0, 0.072, -0.158)), bevel_w=0.008)
    add_part("JawVent", bm_jaw, mat_steel, lambda co: {"Jaw": 1.0}, 2.0)

    # =========================================================================
    # B) HEAVY NECK COLLAR, SPINE PISTON & 4 THICK RIBBED NECK HOSES (Variant 2B!)
    # =========================================================================
    w_neck = lambda co: {"Neck": 0.72, "SpineUpper": 0.28} if co.z < 1.90 else {"Head": 0.55, "Neck": 0.45}
    bm_neck_steel = bmesh.new()
    # Heavy bolted circular collar ring around base of neck
    add_cyl(bm_neck_steel, 0.155, 0.165, 0.062, Vector((0.0, 0.14, 1.78)), Euler((0.26, 0, 0)), segs=18)
    # Central neck piston spine
    add_cyl(bm_neck_steel, 0.052, 0.046, 0.20, Vector((0.0, 0.19, 1.85)), Euler((0.36, 0, 0)), segs=12)
    add_part("NeckCollar", bm_neck_steel, mat_steel, w_neck, 2.4)

    # 4 iconic thick ribbed black hoses looping from shoulders/collar up into the neck & skull!
    bm_hoses = bmesh.new()
    for side in (-1, 1):
        # Upper heavy arched cable-hose (visible framing head in 2B!)
        add_tube(bm_hoses, [
            (Vector((side * 0.21, 0.05, 1.76)), 0.024, 0.024),
            (Vector((side * 0.22, 0.09, 1.91)), 0.023, 0.023),
            (Vector((side * 0.17, 0.15, 1.97)), 0.021, 0.021),
            (Vector((side * 0.11, 0.19, 1.93)), 0.019, 0.019),
        ], segs=8, rib_amp=0.14, rib_freq=2.6)
        # Lower collar power conduit hose
        add_tube(bm_hoses, [
            (Vector((side * 0.16, 0.02, 1.74)), 0.019, 0.019),
            (Vector((side * 0.18, 0.10, 1.84)), 0.018, 0.018),
            (Vector((side * 0.12, 0.18, 1.88)), 0.016, 0.016),
        ], segs=7, rib_amp=0.12, rib_freq=2.8)
    add_part("NeckHoses", bm_hoses, mat_cable, w_neck, 2.0)

    # =========================================================================
    # C) MASSIVE HUNCHED ARMORED TORSO + CRACKED VACUUM-TUBE CHEST CAVITY!
    # =========================================================================
    w_chest = lambda co: {"SpineUpper": 1.0} if co.z >= 1.50 else {"SpineMid": 1.0}

    bm_torso_armor = bmesh.new()
    # Main upper heavy cast-olive chest block (broad, hunched forward!)
    add_bevel_box(bm_torso_armor, (0.48, 0.31, 0.34), Vector((0.0, 0.08, 1.61)), Euler((0.14, 0, 0)), bevel_w=0.036, segs=2)
    # Heavy upper collar gorget rim in olive armor
    add_cyl(bm_torso_armor, 0.182, 0.195, 0.055, Vector((0.0, 0.12, 1.75)), Euler((0.22, 0, 0)), segs=18)
    # Lower fractured chest armor plates (left solid plate + right broken lower lip framing the exposed vacuum tube hole!)
    add_bevel_box(bm_torso_armor, (0.20, 0.27, 0.24), Vector((-0.12, 0.06, 1.39)), Euler((0.08, 0.04, 0.04)), bevel_w=0.022, segs=2)
    add_bevel_box(bm_torso_armor, (0.14, 0.25, 0.13), Vector((0.15, 0.05, 1.33)), Euler((0.06, -0.08, -0.06)), bevel_w=0.018, segs=2)
    # Heavy rear armored reactor backpack hump (gives huge bulky hunched 2B profile!)
    add_bevel_box(bm_torso_armor, (0.38, 0.18, 0.42), Vector((0.0, -0.12, 1.58)), Euler((-0.10, 0, 0)), bevel_w=0.032, segs=2)
    add_part("TorsoArmor", bm_torso_armor, mat_armor, w_chest, 2.0)

    # Pitch-black fractured chest cavity recess behind the vacuum tubes
    bm_cvoid = bmesh.new()
    add_box(bm_cvoid, (0.19, 0.08, 0.22), Vector((0.065, 0.195, 1.445)))
    add_part("ChestCavityVoid", bm_cvoid, mat_void, w_chest, 1.0)

    # 3 Glowing Soviet Glass Vacuum Tubes inside the fractured chest cavity (`TubeGlow`)!
    bm_tubes = bmesh.new()
    for tx, tz, th in [(0.022, 1.475, 0.115), (0.072, 1.482, 0.122), (0.120, 1.468, 0.105)]:
        add_cyl(bm_tubes, 0.019, 0.018, th, Vector((tx, 0.222, tz)), segs=12)
        add_sphere(bm_tubes, 0.018, (1.0, 1.0, 0.8), Vector((tx, 0.222, tz + th * 0.5)), subdiv=1)
    add_part("ChestVacuumTubes", bm_tubes, mat_tubes, w_chest, 1.0)

    # Copper induction coils + brass wiring below the vacuum tubes (`CopperCoil`)!
    bm_copper = bmesh.new()
    for cz in (1.385, 1.355):
        add_cyl(bm_copper, 0.020, 0.020, 0.155, Vector((0.068, 0.222, cz)), Euler((0, math.pi * 0.5, 0)), segs=12)
        for ri in range(6):
            rx = 0.005 + ri * 0.025
            add_cyl(bm_copper, 0.024, 0.024, 0.008, Vector((rx, 0.222, cz)), Euler((0, math.pi * 0.5, 0)), segs=10)
    add_part("ChestCopperCoils", bm_copper, mat_copper, w_chest, 2.0)

    # Torso dark iron chassis frame, tube sockets, rivets, exposed waist hydraulic column & pistons
    bm_tsteel = bmesh.new()
    # Tube metal base caps + jagged broken steel frame bars across chest cavity
    for tx, tz in [(0.022, 1.412), (0.072, 1.416), (0.120, 1.410)]:
        add_cyl(bm_tsteel, 0.022, 0.022, 0.024, Vector((tx, 0.222, tz)), segs=10)
    # Jagged torn steel armor shards framing cavity
    add_box(bm_tsteel, (0.21, 0.020, 0.018), Vector((0.065, 0.236, 1.545)), Euler((0, 0.14, 0)))
    add_box(bm_tsteel, (0.020, 0.022, 0.21), Vector((-0.028, 0.232, 1.445)), Euler((0, -0.08, 0)))
    # Chest rivets along front armor plates
    add_rivets_line(bm_tsteel, Vector((-0.20, 0.235, 1.72)), Vector((0.20, 0.235, 1.72)), 5, Vector((0, 1, 0)))
    add_rivets_line(bm_tsteel, Vector((-0.21, 0.215, 1.50)), Vector((-0.21, 0.215, 1.32)), 3, Vector((0, 1, 0)))
    # Back reactor exhaust vents & pipes
    for side in (-1, 1):
        add_cyl(bm_tsteel, 0.042, 0.036, 0.26, Vector((side * 0.12, -0.21, 1.66)), Euler((-0.18, 0, 0)), segs=10)
    add_part("TorsoSteel", bm_tsteel, mat_steel, w_chest, 2.5)

    # Exposed mechanical waist column & hydraulic side pistons (`SpineLow`)
    w_waist = lambda co: {"SpineLow": 1.0}
    bm_waist = bmesh.new()
    add_cyl(bm_waist, 0.098, 0.115, 0.28, Vector((0.0, 0.01, 1.21)), segs=14)
    # Spine metal rings
    for wz in (1.14, 1.20, 1.26):
        add_cyl(bm_waist, 0.122, 0.122, 0.024, Vector((0.0, 0.01, wz)), segs=14)
    for side in (-1, 1):
        add_cyl(bm_waist, 0.024, 0.024, 0.24, Vector((side * 0.145, 0.03, 1.22)), Euler((0.06, -side * 0.16, 0)), segs=10)
    add_part("WaistChassis", bm_waist, mat_steel, w_waist, 2.5)

    # Gleaming twin waist hydraulic piston rods (`ChromePiston`)
    bm_wchrome = bmesh.new()
    for side in (-1, 1):
        add_cyl(bm_wchrome, 0.013, 0.013, 0.26, Vector((side * 0.135, 0.065, 1.21)), Euler((0.08, -side * 0.14, 0)), segs=8)
    add_part("WaistPistons", bm_wchrome, mat_chrome, w_waist, 1.5)

    # Dangling chest/waist cables (`CableRubber`)
    bm_wcables = bmesh.new()
    for ci, (x0, x1, sag) in enumerate([(-0.08, 0.08, 0.11), (-0.15, -0.04, 0.09), (0.04, 0.16, 0.12)]):
        add_tube(bm_wcables, [
            (Vector((x0, 0.16, 1.33)), 0.0085, 0.0085),
            (Vector(((x0 + x1) * 0.5, 0.14, 1.31 - sag)), 0.008, 0.008),
            (Vector((x1, 0.11, 1.12)), 0.0085, 0.0085),
        ], segs=6)
    add_part("WaistCables", bm_wcables, mat_cable, w_waist, 2.0)

    # Heavy riveted olive pelvis armor block (`Pelvis`)
    w_pelvis = lambda co: {"Pelvis": 1.0}
    bm_pel_arm = bmesh.new()
    add_bevel_box(bm_pel_arm, (0.34, 0.24, 0.19), Vector((0.0, 0.01, 1.02)), bevel_w=0.030, segs=2)
    add_bevel_box(bm_pel_arm, (0.14, 0.22, 0.13), Vector((0.0, 0.02, 0.91)), bevel_w=0.022, segs=2)
    add_part("PelvisArmor", bm_pel_arm, mat_armor, w_pelvis, 2.2)

    bm_pel_st = bmesh.new()
    for side in (-1, 1):
        add_cyl(bm_pel_st, 0.072, 0.072, 0.12, Vector((side * 0.17, 0.0, 0.96)), Euler((0, math.pi * 0.5, 0)), segs=14)
    add_part("PelvisJoints", bm_pel_st, mat_steel, w_pelvis, 2.2)

    # =========================================================================
    # D) MASSIVE SHOULDERS + TWIN-PISTON LONG ARMS + WRIST CHAINS + CLAWS (L & R)
    # =========================================================================
    for side, s in ((-1, "L"), (1, "R")):
        asym_z = -0.022 if side == -1 else 0.0
        asym_y = 0.022 if side == 1 else 0.0

        sh_pos = Vector((side * 0.34, 0.08 + asym_y * 0.4, 1.66 + asym_z))
        elb_pos = Vector((side * 0.44, 0.04 + asym_y, 1.20 + asym_z))
        wrs_pos = Vector((side * 0.43, 0.18 + asym_y, 0.72 + asym_z))
        palm_pos = Vector((side * 0.42, 0.24 + asym_y, 0.61 + asym_z))

        # 1. Shoulder Pauldron + Roll-Bars (`Shoulder.L/R`)
        bm_sh_arm = bmesh.new()
        bm_sh_st = bmesh.new()
        add_dome_pauldron(bm_sh_arm, bm_sh_st, side, sh_pos + Vector((side * 0.02, 0.0, 0.04)))
        add_sphere(bm_sh_st, 0.092, (1.0, 1.0, 1.0), sh_pos, subdiv=2)
        add_part(f"ShoulderArmor_{s}", bm_sh_arm, mat_armor, lambda co, s=s: {f"Shoulder.{s}": 1.0}, 2.0)
        add_part(f"ShoulderSteel_{s}", bm_sh_st, mat_steel, lambda co, s=s: {f"Shoulder.{s}": 1.0}, 2.2)

        # 2. Upper Arm Hydraulic Chassis + Twin Chrome Pistons (`UpperArm.L/R`)
        ua_mid = sh_pos.lerp(elb_pos, 0.5)
        ua_dir = (elb_pos - sh_pos).normalized()
        ua_rot = ua_dir.to_track_quat("-Z", "Y").to_euler()
        ua_len = (elb_pos - sh_pos).length

        bm_ua_st = bmesh.new()
        add_cyl(bm_ua_st, 0.056, 0.052, ua_len * 0.92, ua_mid, ua_rot, segs=12)
        # Elbow heavy rotary drum joint
        add_cyl(bm_ua_st, 0.068, 0.068, 0.115, elb_pos, Euler((0, math.pi * 0.5, 0)), segs=14)
        add_part(f"UpperArmSteel_{s}", bm_ua_st, mat_steel, lambda co, s=s: {f"UpperArm.{s}": 1.0}, 2.4)

        bm_ua_ch = bmesh.new()
        for po in (-0.046, 0.046):
            add_cyl(bm_ua_ch, 0.015, 0.015, ua_len * 0.78, ua_mid + Vector((side * 0.025, po, 0)), ua_rot, segs=8)
        add_part(f"UpperArmPistons_{s}", bm_ua_ch, mat_chrome, lambda co, s=s: {f"UpperArm.{s}": 1.0}, 1.5)

        bm_ua_arm = bmesh.new()
        add_cyl(bm_ua_arm, 0.080, 0.072, ua_len * 0.44, sh_pos.lerp(elb_pos, 0.42), ua_rot, segs=12)
        add_part(f"UpperArmArmor_{s}", bm_ua_arm, mat_armor, lambda co, s=s: {f"UpperArm.{s}": 1.0}, 2.2)

        # 3. Heavy Flared Forearm Gauntlet + Exposed Twin Hydraulic Rods + Wrist Shackles & Dangling Chains (`Forearm.L/R`)
        fa_mid = elb_pos.lerp(wrs_pos, 0.5)
        fa_dir = (wrs_pos - elb_pos).normalized()
        fa_rot = fa_dir.to_track_quat("-Z", "Y").to_euler()
        fa_len = (wrs_pos - elb_pos).length

        bm_fa_arm = bmesh.new()
        # Upper olive gauntlet cuff + lower cuff leaving open window for twin hydraulic pistons (exact 2B detail!)
        add_bevel_box(bm_fa_arm, (0.148, 0.142, fa_len * 0.36), elb_pos.lerp(wrs_pos, 0.25), fa_rot, bevel_w=0.018, segs=2)
        add_bevel_box(bm_fa_arm, (0.136, 0.132, fa_len * 0.26), elb_pos.lerp(wrs_pos, 0.78), fa_rot, bevel_w=0.016, segs=2)
        add_part(f"ForearmArmor_{s}", bm_fa_arm, mat_armor, lambda co, s=s: {f"Forearm.{s}": 1.0}, 2.2)

        bm_fa_st = bmesh.new()
        # Core forearm steel spine + wrist shackle cuff + 6-link dangling broken iron chain!
        add_cyl(bm_fa_st, 0.046, 0.044, fa_len * 0.94, fa_mid, fa_rot, segs=12)
        # Heavy wrist shackle band
        add_cyl(bm_fa_st, 0.076, 0.076, 0.056, wrs_pos + Vector((0, 0, 0.03)), fa_rot, segs=14)
        # Dangling 6-link broken rusted chain hanging off outer wrist shackle (signature 2B!)
        sh_anchor = wrs_pos + Vector((side * 0.082, 0.0, 0.02))
        add_part(f"ForearmSteel_{s}", bm_fa_st, mat_steel, lambda co, s=s: {f"Forearm.{s}": 1.0}, 2.5)
        parent = f"Forearm.{s}"
        for section in range(2):
            name = f"Chain{section}.{s}"
            head = sh_anchor + Vector((0, -0.018, -0.138)) * section
            joints.append((name, head, head + Vector((0, -0.018, -0.138)), parent))
            parent = name
            links = bmesh.new()
            for ci in range(section * 3, section * 3 + 3):
                cp = sh_anchor + Vector((side * 0.008 * math.sin(ci * 0.5), -ci * 0.006, -0.025 - ci * 0.046))
                cr = Euler((0.05, side * 0.12, math.pi * 0.5 if ci % 2 else 0.0))
                add_chain_link(links, cp, cr, rx=0.017, ry=0.029, wire_r=0.0056, ring_pts=10, segs=5)
            add_part(name, links, mat_steel, lambda co, name=name: {name: 1.0}, 2.5)

        bm_fa_ch = bmesh.new()
        for px, py in [(side * 0.052, 0.036), (side * 0.052, -0.036), (-side * 0.045, 0.032)]:
            add_cyl(bm_fa_ch, 0.015, 0.015, fa_len * 0.80, fa_mid + Vector((px, py, 0)), fa_rot, segs=8)
        add_part(f"ForearmPistons_{s}", bm_fa_ch, mat_chrome, lambda co, s=s: {f"Forearm.{s}": 1.0}, 1.5)

        # 4. Heavy Mechanical Claw Hands (`Hand.L/R`)
        bm_hand_st = bmesh.new()
        add_bevel_box(bm_hand_st, (0.115, 0.078, 0.118), palm_pos, Euler((0.28, 0, 0)), bevel_w=0.014, segs=2)
        # A moving palm needs a real universal joint between the cuff and hand.
        add_sphere(bm_hand_st, 0.047, (1, 1, 1), wrs_pos, subdiv=2)
        add_cyl(bm_hand_st, 0.034, 0.037, 0.088, wrs_pos.lerp(palm_pos, 0.40),
                (palm_pos - wrs_pos).to_track_quat("-Z", "Y").to_euler(), segs=10)
        # 3 long heavy articulated hooked steel claws + thick opposable inner thumb claw
        claw_specs = [
            (side * -0.042, 0.022, 0.145, -0.14),
            (0.0,           0.030, 0.162,  0.00),
            (side *  0.042, 0.018, 0.140,  0.14),
        ]
        add_part(f"Palm_{s}", bm_hand_st, mat_steel, lambda co, s=s: {f"Hand.{s}": 1.0}, 2.4)
        for digit, (cx, cy, clen, splay) in enumerate(claw_specs):
            bm_hand_st = bmesh.new()
            p0 = palm_pos + Vector((cx, cy, -0.055))
            add_sphere(bm_hand_st, 0.019, (1, 1, 1), p0, subdiv=1)
            p1 = p0 + Vector((side * (splay * 0.08 - 0.015), 0.048, -clen * 0.48))
            p2 = p1 + Vector((-side * 0.038, 0.026, -clen * 0.42))
            p3 = p2 + Vector((-side * 0.035, -0.015, -clen * 0.24))
            add_tube(bm_hand_st, [(p0, 0.016, 0.015), (p1, 0.013, 0.013), (p2, 0.010, 0.009), (p3, 0.003, 0.003)], segs=6)
            add_sphere(bm_hand_st, 0.017, (1, 1, 1), p1, subdiv=1)
            name = f"Hook{digit}.{s}"
            joints.append((name, p0, p1, f"Hand.{s}"))
            add_part(name, bm_hand_st, mat_steel, lambda co, name=name: {name: 1.0}, 2.4)
        # Heavy opposable thumb claw
        bm_hand_st = bmesh.new()
        tp0 = palm_pos + Vector((-side * 0.058, 0.025, -0.020))
        add_sphere(bm_hand_st, 0.019, (1, 1, 1), tp0, subdiv=1)
        tp1 = tp0 + Vector((-side * 0.042, 0.045, -0.055))
        tp2 = tp1 + Vector((side * 0.025, 0.020, -0.055))
        add_tube(bm_hand_st, [(tp0, 0.017, 0.016), (tp1, 0.013, 0.013), (tp2, 0.0035, 0.0035)], segs=6)
        joints.append((f"Thumb.{s}", tp0, tp1, f"Hand.{s}"))
        add_part(f"Thumb.{s}", bm_hand_st, mat_steel, lambda co, s=s: {f"Thumb.{s}": 1.0}, 2.4)

    # =========================================================================
    # E) HEAVY REINFORCED BIPEDAL HYDRAULIC LEGS & CLAWED INDUSTRIAL BOOTS (L & R)
    # =========================================================================
    for side, s in ((-1, "L"), (1, "R")):
        hip_p = Vector((side * 0.185, 0.00, 0.96))
        knee_p = Vector((side * 0.215, 0.075, 0.51))
        ank_p = Vector((side * 0.195, -0.02, 0.10))

        # Thigh (`Thigh.L/R`)
        th_mid = hip_p.lerp(knee_p, 0.5)
        th_dir = (knee_p - hip_p).normalized()
        th_rot = th_dir.to_track_quat("-Z", "Y").to_euler()
        th_len = (knee_p - hip_p).length

        bm_th_arm = bmesh.new()
        add_bevel_box(bm_th_arm, (0.185, 0.205, th_len * 0.78), th_mid, th_rot, bevel_w=0.026, segs=2)
        add_part(f"ThighArmor_{s}", bm_th_arm, mat_armor, lambda co, s=s: {f"Thigh.{s}": 1.0}, 2.0)

        bm_th_st = bmesh.new()
        add_cyl(bm_th_st, 0.068, 0.064, th_len * 0.95, th_mid, th_rot, segs=12)
        # Heavy bolted mechanical rotary knee joint drum + front knee guard
        add_cyl(bm_th_st, 0.088, 0.088, 0.165, knee_p, Euler((0, math.pi * 0.5, 0)), segs=14)
        add_bevel_box(bm_th_st, (0.155, 0.085, 0.145), knee_p + Vector((0, 0.085, 0.01)), bevel_w=0.016, segs=2)
        add_part(f"ThighSteel_{s}", bm_th_st, mat_steel, lambda co, s=s: {f"Thigh.{s}": 1.0}, 2.4)

        bm_th_ch = bmesh.new()
        add_cyl(bm_th_ch, 0.017, 0.017, th_len * 0.72, th_mid + Vector((0, -0.105, 0)), th_rot, segs=8)
        add_part(f"ThighPiston_{s}", bm_th_ch, mat_chrome, lambda co, s=s: {f"Thigh.{s}": 1.0}, 1.5)

        # Shin (`Shin.L/R`)
        sh_mid = knee_p.lerp(ank_p, 0.5)
        sh_dir = (ank_p - knee_p).normalized()
        sh_rot = sh_dir.to_track_quat("-Z", "Y").to_euler()
        sh_len = (ank_p - knee_p).length

        bm_shn_arm = bmesh.new()
        add_bevel_box(bm_shn_arm, (0.175, 0.195, sh_len * 0.74), sh_mid + Vector((0, 0.015, 0.01)), sh_rot, bevel_w=0.024, segs=2)
        add_part(f"ShinArmor_{s}", bm_shn_arm, mat_armor, lambda co, s=s: {f"Shin.{s}": 1.0}, 2.0)

        bm_shn_st = bmesh.new()
        add_cyl(bm_shn_st, 0.062, 0.056, sh_len * 0.94, sh_mid, sh_rot, segs=12)
        add_cyl(bm_shn_st, 0.072, 0.072, 0.145, ank_p, Euler((0, math.pi * 0.5, 0)), segs=12)
        add_part(f"ShinSteel_{s}", bm_shn_st, mat_steel, lambda co, s=s: {f"Shin.{s}": 1.0}, 2.4)

        # Heavy 3-Toed Industrial Steel Boot (`Foot.L/R`, planted solidly at z = 0.0!)
        bm_ft = bmesh.new()
        add_bevel_box(bm_ft, (0.175, 0.215, 0.095), Vector((ank_p.x, ank_p.y + 0.055, 0.048)), bevel_w=0.014, segs=2)
        # Front heavy mechanical toe claws
        for tx, ty_len in [(-0.062, 0.125), (0.0, 0.145), (0.062, 0.125)]:
            add_bevel_box(bm_ft, (0.048, ty_len, 0.058), Vector((ank_p.x + tx, ank_p.y + 0.145 + ty_len * 0.35, 0.030)), Euler((0.12, 0, 0)), bevel_w=0.008, segs=1)
        # Rear stabilizer heel spur
        add_bevel_box(bm_ft, (0.125, 0.105, 0.062), Vector((ank_p.x, ank_p.y - 0.082, 0.032)), bevel_w=0.010, segs=1)
        add_part(f"FootBoot_{s}", bm_ft, mat_steel, lambda co, s=s: {f"Foot.{s}": 1.0}, 2.2)

    # =========================================================================
    # F) SIGNATURE FEATURE: DARK WET BIO-VINES WRAPPING BODY & DRAGGING ON FLOOR ("волочится лоза")!
    # =========================================================================
    # F1. Body-creeping vines erupting from shattered chest & coiling around torso, shoulders, arms & legs!
    bm_bvine = bmesh.new()
    bm_bleaf = bmesh.new()

    # Vine wrapping out of fractured chest cavity up over right shoulder roll-bar & down back
    add_organic_vine(bm_bvine, bm_bleaf, [
        Vector((0.06, 0.21, 1.44)),
        Vector((0.19, 0.24, 1.56)),
        Vector((0.28, 0.18, 1.72)),
        Vector((0.36, 0.06, 1.78)),
        Vector((0.26, -0.14, 1.66)),
        Vector((0.12, -0.22, 1.44)),
    ], 0.022, 0.013, wiggle=0.016, seed=1.1)

    # Vine bursting from chest down left ribs, coiling around waist & left thigh
    add_organic_vine(bm_bvine, bm_bleaf, [
        Vector((0.03, 0.22, 1.38)),
        Vector((-0.14, 0.23, 1.34)),
        Vector((-0.22, 0.12, 1.24)),
        Vector((-0.16, -0.08, 1.12)),
        Vector((-0.24, 0.08, 0.94)),
        Vector((-0.26, 0.12, 0.72)),
    ], 0.021, 0.011, wiggle=0.015, seed=2.7)

    # Vine wrapping left shoulder & forearm
    add_organic_vine(bm_bvine, bm_bleaf, [
        Vector((-0.26, 0.12, 1.74)),
        Vector((-0.44, 0.14, 1.54)),
        Vector((-0.48, 0.02, 1.32)),
        Vector((-0.46, 0.16, 1.04)),
        Vector((-0.44, 0.22, 0.80)),
    ], 0.018, 0.009, wiggle=0.014, seed=4.2)

    # Vine wrapping neck collar & right side of back
    add_organic_vine(bm_bvine, bm_bleaf, [
        Vector((-0.14, 0.18, 1.78)),
        Vector((0.02, 0.22, 1.77)),
        Vector((0.18, 0.15, 1.80)),
        Vector((0.22, -0.06, 1.74)),
        Vector((0.08, -0.22, 1.58)),
    ], 0.016, 0.010, wiggle=0.012, seed=5.5)

    def body_vine_w(co: Vector):
        if co.z > 1.72 and abs(co.x) < 0.22:
            return {"Neck": 0.45, "SpineUpper": 0.55}
        if abs(co.x) > 0.30 and co.z > 1.45:
            return {"Shoulder.L" if co.x < 0 else "Shoulder.R": 0.75, "UpperArm.L" if co.x < 0 else "UpperArm.R": 0.25}
        if abs(co.x) > 0.34 and co.z > 1.12:
            return {"UpperArm.L" if co.x < 0 else "UpperArm.R": 1.0}
        if abs(co.x) > 0.34 and co.z <= 1.12:
            return {"Forearm.L" if co.x < 0 else "Forearm.R": 1.0}
        if co.z > 1.42:
            return {"SpineUpper": 1.0}
        if co.z > 1.15:
            return {"SpineMid": 0.5, "SpineLow": 0.5}
        if co.z > 0.88:
            return {"Pelvis": 1.0}
        return {"Thigh.L" if co.x < 0 else "Thigh.R": 1.0}

    add_part("BodyBioVines", bm_bvine, mat_vine, body_vine_w, 3.0)
    add_part("BodyVineShoots", bm_bleaf, mat_leaf, body_vine_w, 3.0)

    # F2. 3 ARTICULATED FLOOR-DRAGGING TRAILING BIO-VINE TENDRILS ("волочится лоза" — 1.35m..1.65m behind!)
    # Each has a primary gnarled main vine + a twisted companion tendril bound cleanly to VineA/B/C 3-bone chains!
    bm_tvine = bmesh.new()
    bm_tleaf = bmesh.new()

    # Chain A (Center-Left, heavy long dragging vine from lower back/pelvis out to y = -1.60!)
    add_organic_vine(bm_tvine, bm_tleaf, [
        Vector((-0.09, -0.14, 1.32)),
        Vector((-0.14, -0.26, 0.86)),
        Vector((-0.18, -0.44, 0.36)),
        Vector((-0.24, -0.68, 0.065)),
        Vector((-0.16, -0.98, 0.042)),
        Vector((-0.28, -1.28, 0.032)),
        Vector((-0.20, -1.58, 0.022)),
    ], 0.032, 0.008, wiggle=0.026, seed=11.0)
    # Companion entwined thinner tendril on Chain A
    add_organic_vine(bm_tvine, bm_tleaf, [
        Vector((-0.04, -0.15, 1.24)),
        Vector((-0.11, -0.32, 0.74)),
        Vector((-0.24, -0.56, 0.24)),
        Vector((-0.17, -0.84, 0.052)),
        Vector((-0.30, -1.16, 0.034)),
        Vector((-0.36, -1.44, 0.020)),
    ], 0.017, 0.005, wiggle=0.022, seed=13.4)

    # Chain B (Center-Right, thick dragging vine from reactor back out to y = -1.50!)
    add_organic_vine(bm_tvine, bm_tleaf, [
        Vector((0.11, -0.16, 1.38)),
        Vector((0.16, -0.30, 0.90)),
        Vector((0.22, -0.48, 0.38)),
        Vector((0.18, -0.74, 0.060)),
        Vector((0.30, -1.04, 0.040)),
        Vector((0.22, -1.36, 0.028)),
        Vector((0.32, -1.62, 0.020)),
    ], 0.030, 0.008, wiggle=0.025, seed=21.2)
    add_organic_vine(bm_tvine, bm_tleaf, [
        Vector((0.06, -0.15, 1.18)),
        Vector((0.18, -0.34, 0.68)),
        Vector((0.14, -0.60, 0.20)),
        Vector((0.26, -0.92, 0.046)),
        Vector((0.18, -1.24, 0.028)),
    ], 0.016, 0.005, wiggle=0.020, seed=24.8)

    # Chain C (Middle trailing root-vine dragging from pelvis/hip straight behind to y = -1.28!)
    add_organic_vine(bm_tvine, bm_tleaf, [
        Vector((0.00, -0.12, 1.02)),
        Vector((0.03, -0.26, 0.62)),
        Vector((-0.04, -0.46, 0.22)),
        Vector((0.05, -0.72, 0.050)),
        Vector((-0.05, -1.00, 0.032)),
        Vector((0.04, -1.28, 0.018)),
    ], 0.026, 0.007, wiggle=0.022, seed=33.7)

    def trailing_vine_w(co: Vector):
        # Assign to VineA (x < -0.07), VineB (x > 0.07), or VineC (middle) with smooth 3-segment blend along Y!
        if co.x < -0.075:
            prefix = "VineA"
        elif co.x > 0.075:
            prefix = "VineB"
        else:
            prefix = "VineC"
        # Smooth anchor blend from torso/pelvis at y > -0.22 down into segments 1 -> 2 -> 3
        if co.y > -0.24:
            anchor = "SpineMid" if co.z > 1.12 else "Pelvis"
            t = max(0.0, min(1.0, (-0.12 - co.y) / 0.12))
            return {anchor: 1.0 - t * 0.65, f"{prefix}1": t * 0.65}
        if co.y > -0.62:
            t = max(0.0, min(1.0, (-0.24 - co.y) / 0.38))
            return {f"{prefix}1": 1.0 - t * 0.5, f"{prefix}2": t * 0.5}
        if co.y > -1.06:
            t = max(0.0, min(1.0, (-0.62 - co.y) / 0.44))
            return {f"{prefix}2": 1.0 - t * 0.75, f"{prefix}3": t * 0.75}
        return {f"{prefix}3": 1.0}

    add_part("TrailingFloorVines", bm_tvine, mat_vine, trailing_vine_w, 3.2)
    add_part("TrailingVineShoots", bm_tleaf, mat_leaf, trailing_vine_w, 3.2)

    # =========================================================================
    # 2. BUILD RIG (`MonsterRig` / `MonsterArmature`) + EXACT WEIGHTS + JOIN
    # =========================================================================
    arm_data = bpy.data.armatures.new("MonsterArmature")
    arm_obj = bpy.data.objects.new("MonsterRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(bname, head, tail, parent_name=None, roll_axis=(0.0, 1.0, 0.0), use_deform=True):
        b = eb.new(bname)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.align_roll(Vector(roll_axis))
        b.use_deform = use_deform
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_bone("Root", (0, 0, 0), (0, 0, 0.35), None, (0.0, 1.0, 0.0), use_deform=False)
    add_bone("Pelvis", (0, 0, 1.00), (0, 0.01, 1.14), "Root", (0.0, 1.0, 0.0))
    add_bone("SpineLow", (0, 0.01, 1.14), (0, 0.02, 1.32), "Pelvis", (0.0, 1.0, 0.0))
    add_bone("SpineMid", (0, 0.02, 1.32), (0, 0.07, 1.52), "SpineLow", (0.0, 1.0, 0.0))
    add_bone("SpineUpper", (0, 0.07, 1.52), (0, 0.14, 1.77), "SpineMid", (0.0, 1.0, 0.0))
    add_bone("Neck", (0, 0.14, 1.77), (0, 0.22, 1.93), "SpineUpper", (0.0, 1.0, 0.0))
    add_bone("Head", (0, 0.22, 1.93), (0, 0.25, 2.20), "Neck", (0.0, 1.0, 0.0))
    add_bone("Jaw", (0, 0.24, 1.92), (0, 0.36, 1.84), "Head", (0.0, 0.0, -1.0))

    for side, s in ((-1, "L"), (1, "R")):
        asym_z = -0.022 if side == -1 else 0.0
        asym_y = 0.022 if side == 1 else 0.0
        sh_head = (side * 0.10, 0.10, 1.68)
        sh_tail = (side * 0.34, 0.08 + asym_y * 0.4, 1.66 + asym_z)
        elb_pt = (side * 0.44, 0.04 + asym_y, 1.20 + asym_z)
        wrs_pt = (side * 0.43, 0.18 + asym_y, 0.72 + asym_z)
        hnd_pt = (side * 0.42, 0.26 + asym_y, 0.50 + asym_z)
        add_bone(f"Shoulder.{s}", sh_head, sh_tail, "SpineUpper", (0.0, 1.0, 0.0))
        add_bone(f"UpperArm.{s}", sh_tail, elb_pt, f"Shoulder.{s}", (0.0, 1.0, 0.0))
        add_bone(f"Forearm.{s}", elb_pt, wrs_pt, f"UpperArm.{s}", (0.0, 1.0, 0.0))
        add_bone(f"Hand.{s}", wrs_pt, hnd_pt, f"Forearm.{s}", (0.0, 1.0, 0.0))

        hip_pt = (side * 0.185, 0.00, 0.96)
        knee_pt = (side * 0.215, 0.075, 0.51)
        ank_pt = (side * 0.195, -0.02, 0.10)
        foot_pt = (side * 0.195, 0.20, 0.04)
        add_bone(f"Thigh.{s}", hip_pt, knee_pt, "Pelvis", (0.0, 1.0, 0.0))
        add_bone(f"Shin.{s}", knee_pt, ank_pt, f"Thigh.{s}", (0.0, 1.0, 0.0))
        add_bone(f"Foot.{s}", ank_pt, foot_pt, f"Shin.{s}", (0.0, 0.0, 1.0))

    for name, head, tail, parent in joints:
        add_bone(name, head, tail, parent)

    # 3 Articulated Trailing Floor-Vine Chains (rooted to Pelvis so they drag smoothly behind the robot!)
    add_bone("VineA1", (-0.11, -0.18, 1.05), (-0.20, -0.56, 0.12), "Pelvis", (0.0, 0.0, 1.0))
    add_bone("VineA2", (-0.20, -0.56, 0.12), (-0.22, -1.04, 0.04), "VineA1", (0.0, 0.0, 1.0))
    add_bone("VineA3", (-0.22, -1.04, 0.04), (-0.22, -1.58, 0.02), "VineA2", (0.0, 0.0, 1.0))

    add_bone("VineB1", (0.12, -0.20, 1.08), (0.20, -0.58, 0.12), "Pelvis", (0.0, 0.0, 1.0))
    add_bone("VineB2", (0.20, -0.58, 0.12), (0.26, -1.06, 0.04), "VineB1", (0.0, 0.0, 1.0))
    add_bone("VineB3", (0.26, -1.06, 0.04), (0.30, -1.60, 0.02), "VineB2", (0.0, 0.0, 1.0))

    add_bone("VineC1", (0.00, -0.14, 0.96), (-0.01, -0.52, 0.10), "Pelvis", (0.0, 0.0, 1.0))
    add_bone("VineC2", (-0.01, -0.52, 0.10), (0.01, -0.92, 0.03), "VineC1", (0.0, 0.0, 1.0))
    add_bone("VineC3", (0.01, -0.92, 0.03), (0.03, -1.30, 0.02), "VineC2", (0.0, 0.0, 1.0))

    bpy.ops.object.mode_set(mode="OBJECT")

    # Assign exact vertex groups + exact material indices on every part before joining!
    for obj, mat, wfn in parts:
        mesh = obj.data
        mesh.materials.clear()
        for m in palette:
            mesh.materials.append(m)
        if not mesh.uv_layers:
            mesh.uv_layers.new(name="UVMap")
        else:
            mesh.uv_layers[0].name = "UVMap"
        t_idx = mat_to_idx[mat.name]
        for poly in mesh.polygons:
            poly.material_index = t_idx
            poly.use_smooth = True
        for v in mesh.vertices:
            weights = wfn(v.co)
            tot = sum(weights.values())
            if tot <= 1e-6:
                continue
            for bn, w in weights.items():
                if w <= 1e-5:
                    continue
                vg = obj.vertex_groups.get(bn) or obj.vertex_groups.new(name=bn)
                vg.add([v.index], w / tot, "REPLACE")

    base_obj = parts[0][0]
    base_obj.name = "Automaton2B"
    bpy.ops.object.select_all(action="DESELECT")
    for obj, _, _ in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = base_obj
    bpy.ops.object.join()
    base_obj.data.validate()

    # Parent joined mesh cleanly to MonsterRig using pre-assigned vertex groups
    base_obj.parent = arm_obj
    arm_mod = base_obj.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj

    counts = Counter(p.material_index for p in base_obj.data.polygons)
    print(f"[Automaton2B] verts={len(base_obj.data.vertices)} polys={len(base_obj.data.polygons)} mats=",
          {palette[i].name: c for i, c in sorted(counts.items())})

    # =========================================================================
    # 3. Bake the motion on this rig. Godot only has to interpolate the tracks.
    bake_actions(arm_obj)

    out_path = os.path.join(MODEL_DIR, "monster_stalker.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_materials="EXPORT",
    )
    print("EXPORTED VARIANT 2B + TRAILING VINES MONSTER:", out_path, os.path.getsize(out_path))


if __name__ == "__main__":
    build_variant_2b_monster()
