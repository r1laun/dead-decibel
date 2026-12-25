import math
import os
import shutil
import sys
from collections import Counter

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

BASE_GAME = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game"))
MODEL_DIR = os.path.join(BASE_GAME, "assets", "models")
PREVIEW_DIR = os.path.join(BASE_GAME, "..", "builds", "preview")
os.makedirs(MODEL_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)


# ===========================================================================
# SHARED BMESH & MATERIAL HELPERS
# ===========================================================================
def make_mat(
    name: str,
    color,
    roughness: float = 0.55,
    metallic: float = 0.0,
    emission=None,
    emission_strength: float = 0.0,
):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color[:3], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _xform(bm, verts, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    m = Matrix.Translation(Vector(loc)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=verts)


def add_box(bm, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel: float = 0.0):
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    bmesh.ops.scale(bm, vec=size, verts=verts)
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
        verts = list({v for f in bm.faces for v in f.verts if v in set(verts) or any(e in edges for e in v.link_edges)})
    # Safer: transform a temporary bmesh then merge so bevel never grabs unrelated verts!
    return verts


def bm_box(size, loc=(0, 0, 0), rot=(0, 0, 0), bevel: float = 0.0):
    bm = bmesh.new()
    ret = bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=ret["verts"])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    m = Matrix.Translation(Vector(loc)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=list(bm.verts))
    return bm


def bm_cyl(r1, r2, depth, loc=(0, 0, 0), rot=(0, 0, 0), segs: int = 12):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    m = Matrix.Translation(Vector(loc)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=list(bm.verts))
    return bm


def bm_sphere(radius, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), segs: int = 14, rings: int = 10):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    m = Matrix.Translation(Vector(loc)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=list(bm.verts))
    return bm


def bm_capsule(p0: Vector, p1: Vector, r0: float, r1: float, segs: int = 10):
    vec = p1 - p0
    length = vec.length
    if length < 1e-5:
        return bm_sphere(max(r0, r1), loc=tuple(p0), segs=segs, rings=8)
    mid = (p0 + p1) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(vec.normalized())
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r0, radius2=r1, depth=length)
    m = Matrix.Translation(mid) @ q.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=list(bm.verts))
    return bm


def bm_tube(pts_radii: list, segs: int = 8):
    bm = bmesh.new()
    rings = []
    n_pts = len(pts_radii)
    prev_up = Vector((0.0, 0.0, 1.0))
    for idx, (pt, rx, ry) in enumerate(pts_radii):
        pt = Vector(pt)
        if idx == 0:
            tangent = (Vector(pts_radii[1][0]) - pt).normalized()
        elif idx == n_pts - 1:
            tangent = (pt - Vector(pts_radii[idx - 1][0])).normalized()
        else:
            tangent = (Vector(pts_radii[idx + 1][0]) - Vector(pts_radii[idx - 1][0])).normalized()
        if tangent.length < 1e-6:
            tangent = Vector((0, 0, 1))
        ref = Vector((1, 0, 0)) if abs(tangent.dot(prev_up)) > 0.92 and abs(tangent.x) < 0.8 else (Vector((0, 1, 0)) if abs(tangent.dot(prev_up)) > 0.92 else prev_up)
        side = tangent.cross(ref).normalized()
        up = side.cross(tangent).normalized()
        prev_up = up
        ring = []
        for si in range(segs):
            a = (si / segs) * math.tau
            ring.append(bm.verts.new(pt + side * (math.cos(a) * rx) + up * (math.sin(a) * ry)))
        rings.append(ring)
    for r_i in range(len(rings) - 1):
        r0, r1 = rings[r_i], rings[r_i + 1]
        for si in range(segs):
            sn = (si + 1) % segs
            bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))
    if rings:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return bm


def merge_bms(bms: list):
    out = bmesh.new()
    for src in bms:
        tmp_mesh = bpy.data.meshes.new("_tmp_m")
        src.to_mesh(tmp_mesh)
        src.free()
        out.from_mesh(tmp_mesh)
        bpy.data.meshes.remove(tmp_mesh)
    return out


def assign_cubic_uvs(bm, repeat: float = 2.0):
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


def make_part_obj(name: str, bm_list: list, mat, weight_fn):
    bm = merge_bms(bm_list) if isinstance(bm_list, list) else bm_list
    assign_cubic_uvs(bm, 2.0)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    # Assign exact bone weights immediately
    for v in obj.data.vertices:
        weights = weight_fn(v.co) if callable(weight_fn) else weight_fn
        for bname, w in weights.items():
            if w <= 0.0:
                continue
            vg = obj.vertex_groups.get(bname) or obj.vertex_groups.new(name=bname)
            vg.add([v.index], float(w), "REPLACE")
    return obj, mat


def push_nla_action(arm_obj, action_name: str):
    act = arm_obj.animation_data.action
    act.name = action_name
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, int(act.frame_range[0]), act)
    strip.name = action_name
    arm_obj.animation_data.action = None


# ===========================================================================
# SHARED ROBOT RIG & 5 NLA ANIMATIONS (EXACTLY MATCHING RemoteListener!)
# ===========================================================================
def create_robot_armature():
    arm_data = bpy.data.armatures.new("SurvivorArmature")
    arm_obj = bpy.data.objects.new("SurvivorRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_b(n, h, t, p=None, roll_axis=(0.0, 1.0, 0.0)):
        b = eb.new(n)
        b.head = Vector(h)
        b.tail = Vector(t)
        b.align_roll(Vector(roll_axis))
        if p:
            b.parent = eb[p]
        return b

    add_b("Root", (0, 0, 0), (0, 0, 0.28), None, (0.0, 1.0, 0.0))
    add_b("Pelvis", (0, 0, 0.88), (0, 0, 1.06), "Root", (0.0, 1.0, 0.0))
    add_b("Spine", (0, 0, 1.06), (0, 0.0, 1.44), "Pelvis", (0.0, 1.0, 0.0))
    add_b("Head", (0, 0.0, 1.44), (0, 0.01, 1.74), "Spine", (0.0, 1.0, 0.0))
    for side, s in ((-1, "L"), (1, "R")):
        add_b(f"UpperArm.{s}", (side * 0.165, 0, 1.36), (side * 0.195, 0.01, 1.10), "Spine", (0.0, 1.0, 0.0))
        add_b(f"Forearm.{s}", (side * 0.195, 0.01, 1.10), (side * 0.190, 0.08, 0.80), f"UpperArm.{s}", (0.0, 1.0, 0.0))
        add_b(f"Thigh.{s}", (side * 0.086, 0, 0.86), (side * 0.090, 0.01, 0.47), "Pelvis", (0.0, 1.0, 0.0))
        add_b(f"Shin.{s}", (side * 0.090, 0.01, 0.47), (side * 0.092, -0.01, 0.09), f"Thigh.{s}", (0.0, 1.0, 0.0))
        add_b(f"Foot.{s}", (side * 0.092, -0.01, 0.09), (side * 0.092, 0.13, 0.02), f"Shin.{s}", (0.0, 0.0, 1.0))

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def bake_robot_animations(arm_obj):
    bpy.context.scene.render.fps = 24
    arm_obj.animation_data_create()
    pb = arm_obj.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"

    ALL_BONES = (
        "Spine", "Head",
        "Thigh.L", "Shin.L", "Foot.L",
        "Thigh.R", "Shin.R", "Foot.R",
        "UpperArm.L", "Forearm.L", "UpperArm.R", "Forearm.R",
    )

    pelvis_inv = arm_obj.data.bones["Pelvis"].matrix_local.to_3x3().inverted()

    def reset_pose():
        for b in pb:
            b.location = (0, 0, 0)
            b.rotation_euler = (0, 0, 0)

    def set_pelvis_world(dx, dy, dz):
        pb["Pelvis"].location = pelvis_inv @ Vector((dx, dy, dz))

    def hip_drop(thigh_x, shin_x):
        t_len, s_len = 0.39, 0.38
        h = t_len * math.cos(thigh_x) + s_len * math.cos(thigh_x + shin_x)
        return h - (t_len + s_len)

    # 1. CrouchIdle
    act = bpy.data.actions.new("CrouchIdle")
    arm_obj.animation_data.action = act
    for idx in range(9):
        f = 1 + idx * 6
        s = math.sin((idx / 8.0) * math.tau)
        reset_pose()
        th_l = th_r = 1.36 + s*.012
        sh_l = sh_r = -2.18 - s*.024
        set_pelvis_world(0, -.095, hip_drop(th_l,sh_l)-.03)
        pb["Spine"].rotation_euler = (.53+s*.012,0,0)
        pb["Head"].rotation_euler = (-.46,0,s*.05)
        pb["Thigh.L"].rotation_euler = (th_l, 0, -0.10)
        pb["Shin.L"].rotation_euler = (sh_l, 0, 0)
        pb["Foot.L"].rotation_euler = (-(th_l + sh_l), 0, 0)
        pb["Thigh.R"].rotation_euler = (th_r, 0, 0.10)
        pb["Shin.R"].rotation_euler = (sh_r, 0, 0)
        pb["Foot.R"].rotation_euler = (-(th_r + sh_r), 0, 0)
        pb["UpperArm.L"].rotation_euler = (0.16, 0, -0.14)
        pb["Forearm.L"].rotation_euler = (0.78 + s * 0.04, 0, 0.10)
        pb["UpperArm.R"].rotation_euler = (0.20, 0, 0.14)
        pb["Forearm.R"].rotation_euler = (0.82 - s * 0.04, 0, -0.10)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=f)
        for bn in ALL_BONES:
            pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    push_nla_action(arm_obj, "CrouchIdle")

    # 2. CrouchWalk
    act = bpy.data.actions.new("CrouchWalk")
    arm_obj.animation_data.action = act
    for idx in range(9):
        f = 1 + idx * 4
        ang = (idx / 8.0) * math.tau
        s, c = math.sin(ang), math.cos(ang)
        reset_pose()
        # Two-link leg IK. Stance foot stays level while the other clears the floor.
        height = .345 + .012*c*c
        def leg(phase, lift):
            y = .095 + phase*.146
            z = height - .058*max(0,lift)
            knee = -math.acos((y*y+z*z-.39**2-.38**2)/(2*.39*.38))
            return math.atan2(y,z)-math.atan2(.38*math.sin(knee),.39+.38*math.cos(knee)), knee
        th_l, sh_l = leg(s,c)
        th_r, sh_r = leg(-s,-c)
        set_pelvis_world(.018*c, -.095, height-.80)
        pb["Spine"].rotation_euler = (.53,s*.05,-s*.07)
        pb["Head"].rotation_euler = (-.46,0,s*.07)
        pb["Thigh.L"].rotation_euler = (th_l, 0, -0.10)
        pb["Shin.L"].rotation_euler = (sh_l, 0, 0)
        pb["Foot.L"].rotation_euler = (-(th_l + sh_l), 0, 0)
        pb["Thigh.R"].rotation_euler = (th_r, 0, 0.10)
        pb["Shin.R"].rotation_euler = (sh_r, 0, 0)
        pb["Foot.R"].rotation_euler = (-(th_r + sh_r), 0, 0)
        pb["UpperArm.L"].rotation_euler = (0.16 - s * 0.24, 0, -0.14)
        pb["Forearm.L"].rotation_euler = (0.76 + max(0.0, -s) * 0.14, 0, 0.10)
        pb["UpperArm.R"].rotation_euler = (0.16 + s * 0.24, 0, 0.14)
        pb["Forearm.R"].rotation_euler = (0.76 + max(0.0, s) * 0.14, 0, -0.10)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=f)
        for bn in ALL_BONES:
            pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    push_nla_action(arm_obj, "CrouchWalk")

    # 3. Downed
    act = bpy.data.actions.new("Downed")
    arm_obj.animation_data.action = act
    for idx in range(9):
        f = 1 + idx * 5
        s = math.sin((idx / 8.0) * math.tau)
        reset_pose()
        set_pelvis_world(0.0, -0.06, -0.74 + s * 0.012)
        pb["Spine"].rotation_euler = (1.16 + s * 0.04, s * 0.06, 0)
        pb["Head"].rotation_euler = (-0.80 - s * 0.04, 0, s * 0.10)
        pb["Thigh.L"].rotation_euler = (-1.34 + s * 0.05, 0, -0.14)
        pb["Shin.L"].rotation_euler = (-0.28 - s * 0.05, 0, 0)
        pb["Foot.L"].rotation_euler = (0.35, 0, 0)
        pb["Thigh.R"].rotation_euler = (-1.18 - s * 0.05, 0, 0.16)
        pb["Shin.R"].rotation_euler = (-0.52 + s * 0.05, 0, 0)
        pb["Foot.R"].rotation_euler = (0.42, 0, 0)
        pb["UpperArm.L"].rotation_euler = (0.78 + s * 0.06, 0, -0.22)
        pb["Forearm.L"].rotation_euler = (0.62 - s * 0.05, 0, 0)
        pb["UpperArm.R"].rotation_euler = (0.86 - s * 0.06, 0, 0.22)
        pb["Forearm.R"].rotation_euler = (0.54 + s * 0.05, 0, 0)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=f)
        for bn in ALL_BONES:
            pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    push_nla_action(arm_obj, "Downed")

    # 4. Idle (funny curious bouncy idle with expressive head tilt!)
    act = bpy.data.actions.new("Idle")
    arm_obj.animation_data.action = act
    for idx in range(9):
        f = 1 + idx * 6
        ang = (idx / 8.0) * math.tau
        s = math.sin(ang)
        s2 = math.sin(ang * 2.0)
        reset_pose()
        set_pelvis_world(0.0, 0.0, s2 * 0.006)
        pb["Spine"].rotation_euler = (0.03 + s * 0.025, 0, s * 0.03)
        pb["Head"].rotation_euler = (-0.02 + s2 * 0.02, s * 0.07, s * 0.16)
        pb["UpperArm.L"].rotation_euler = (0.08, 0, -0.07 - s * 0.02)
        pb["Forearm.L"].rotation_euler = (0.24 + s * 0.04, 0, 0)
        pb["UpperArm.R"].rotation_euler = (0.10, 0, 0.07 + s * 0.02)
        pb["Forearm.R"].rotation_euler = (0.28 - s * 0.04, 0, 0)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=f)
        for bn in ALL_BONES:
            pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    push_nla_action(arm_obj, "Idle")

    # 5. Walk (lively comedic slender-robot stride!)
    act = bpy.data.actions.new("Walk")
    arm_obj.animation_data.action = act
    for idx in range(9):
        f = 1 + idx * 4
        ang = (idx / 8.0) * math.tau
        s, c = math.sin(ang), math.cos(ang)
        reset_pose()
        th_l = s * 0.48
        sh_l = -max(0.0, -c) * 0.58
        th_r = -s * 0.48
        sh_r = -max(0.0, c) * 0.58
        pel_z = max(hip_drop(th_l, sh_l), hip_drop(th_r, sh_r))
        set_pelvis_world(0.0, 0.0, pel_z)
        pb["Spine"].rotation_euler = (0.07, s * 0.04, -s * 0.07)
        pb["Head"].rotation_euler = (-0.04, -s * 0.04, s * 0.06)
        pb["Thigh.L"].rotation_euler = (th_l, 0, 0)
        pb["Shin.L"].rotation_euler = (sh_l, 0, 0)
        pb["Foot.L"].rotation_euler = (-(th_l + sh_l) * 0.45, 0, 0)
        pb["Thigh.R"].rotation_euler = (th_r, 0, 0)
        pb["Shin.R"].rotation_euler = (sh_r, 0, 0)
        pb["Foot.R"].rotation_euler = (-(th_r + sh_r) * 0.45, 0, 0)
        pb["UpperArm.L"].rotation_euler = (-s * 0.42 + 0.06, 0, -0.07)
        pb["Forearm.L"].rotation_euler = (0.30 + max(0.0, -s) * 0.18, 0, 0)
        pb["UpperArm.R"].rotation_euler = (s * 0.42 + 0.06, 0, 0.07)
        pb["Forearm.R"].rotation_euler = (0.30 + max(0.0, s) * 0.18, 0, 0)
        pb["Pelvis"].keyframe_insert(data_path="location", frame=f)
        for bn in ALL_BONES:
            pb[bn].keyframe_insert(data_path="rotation_euler", frame=f)
    push_nla_action(arm_obj, "Walk")


# ===========================================================================
# SHARED SLENDER FUNNY HUMANIZED ROBOT BASE CHASSIS
# ===========================================================================
def panel(x, y, rings, bevel=.006):
    """Loft an eight-sided armour panel through (height, width, depth, offset Y)."""
    bm = bmesh.new()
    last = None
    for z, w, d, dy in rings:
        verts = [bm.verts.new((x+u*w/2, y+dy+v*d/2, z)) for u,v in
                 ((-.68,-1),(.68,-1),(1,-.62),(1,.62),(.68,1),(-.68,1),(-1,.62),(-1,-.62))]
        if last is None:
            bm.faces.new(verts[::-1])
        else:
            for j in range(8):
                bm.faces.new((last[j-1], last[j], verts[j], verts[j-1]))
        last = verts
    bm.faces.new(last)
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel,.003), segments=1, affect="EDGES", clamp_overlap=True)
    return bm


def marker_face(variant):
    # Thin, irregular pen strokes follow the flat part of the white faceplate.
    import random
    rand = random.Random(17)
    lines = []
    def stroke(points, width=5):
        bm = bmesh.new()
        pts = []
        for a,b in zip(points,points[1:]):
            count = max(1,int(math.dist(a,b)/5))
            for j in range(count):
                pts.append(Vector(a).lerp(Vector(b),j/count)+Vector((rand.uniform(-1.45,1.45),rand.uniform(-1.7,1.7))))
        pts.append(Vector(points[-1]))
        for i,pt in enumerate(pts):
            axis = (pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
            normal = Vector((-axis.y, axis.x))
            r = width * rand.uniform(.64,1.39) * (.61 if i in (0,len(pts)-1) else 1)
            pair = [bm.verts.new((p.x*.001,.102,1.587+p.y*.001)) for p in (pt-normal*r,pt+normal*r)]
            if i:
                bm.faces.new((last[0],last[1],pair[1],pair[0]))
            last = pair
        lines.append(bm)
    def loop(x,z,rx,rz):
        stroke([(x+rx*math.cos(i*.4),z+rz*math.sin(i*.4)) for i in range(18)],4)
    def drip(x,z,n):
        stroke([(x,z),(x+1,z-n*.35),(x-1,z-n*.84),(x,z-n)],2.1)
        lines.append(cutout([(x*.001,.001*(z-n+5)+1.587),((x-3)*.001,.001*(z-n-2)+1.587),
            (x*.001,.001*(z-n-6)+1.587),((x+3)*.001,.001*(z-n-2)+1.587)],.1025,.002))
    if variant == 'lab':
        loop(-33,9,15,19)
        stroke([(-40,27),(-26,26),(-17,13),(-20,1)],2.3)
        drip(-35,-9,31)
        drip(28,0,14)
        loop(31,17,14,17)
        stroke([(-20,-24),(-10,-22),(6,-22),(19,-25)],4)
        stroke([(16,41),(30,47),(46,45)],3)
    elif variant == 'schoolgirl':
        drip(37,16,36)
        drip(-11,-24,19)
        for x in (-32,32):
            stroke([(x-14,6),(x-6,19+x*.12),(x,23+x*.12),(x+6,20+x*.12),(x+14,7)],5.6)
        stroke([(-25,-14),(-16,-23),(-6,-27),(4,-28),(17,-22),(24,-13)],4)
        for x in (-49,-40,39,48):
            stroke([(x,-7),(x-4,-17)],2)
    elif variant == 'suit':
        drip(-31,4,27)
        drip(31,6,12)
        drip(14,-24,23)
        stroke([(18,19),(33,27),(51,31)],2.5)
        for sign in (-1,1):
            stroke([(sign*12,13),(sign*30,20),(sign*48,30)])
            stroke([(sign*31,15),(sign*30,6),(sign*31,1)],6)
        stroke([(-27,-31),(-8,-19),(8,-21),(23,-25)],5)
    else:
        drip(-32,14,28)
        drip(23,-22,29)
        drip(15,-25,12)
        stroke([(24,33),(30,20),(29,5)],7)
        stroke([(-49,26),(-32,19),(-18,9)])
        stroke([(-48,5),(-34,15),(-20,28)])
        stroke([(-32,-10),(-25,-19),(-16,-25),(0,-28),(16,-26),(28,-19),(37,-11)],4)
        stroke([(-37,-14),(-29,-6)],3)
    return lines


def cutout(points, y, depth=.006):
    """Extruded cloth cut from an X/Z pattern. Front faces point toward +Y."""
    bm = bmesh.new()
    layers = [[bm.verts.new((x, y-d, z)) for x,z in points] for d in (0,depth)]
    bm.faces.new(layers[0])
    bm.faces.new(layers[1][::-1])
    for i in range(len(points)):
        bm.faces.new([layers[0][i-1], layers[0][i], layers[1][i], layers[1][i-1]])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    return bm


def fabric(x, rows, tilt=0, creases=.004):
    # Off-centre hems and a twisted seam break up the factory-made silhouette.
    bm = panel(x,0,rows,0)
    for v in bm.verts:
        p = v.co
        p.z += (p.x-x)*tilt + creases*math.sin(p.x*31+p.y*17+p.z*29)
        p.x += creases*math.sin(p.z*43+p.y*25)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    return bm


def school_skirt():
    bm = bmesh.new()
    for z,rx,ry in ((.676,.222,.171),(.719,.21,.16),(.902,.154,.116),(.976,.148,.11)):
        row = []
        for i in range(36):
            a = math.tau*i/36 + .42*(z-.9)
            fold = (1,.98,.88)[i%3]
            row.append(bm.verts.new((math.cos(a)*rx*fold,math.sin(a)*ry*fold,
                z+.016*math.cos(a)+.008*math.sin(a*3))))
        if z > .68:
            for i in range(36):
                bm.faces.new([prev[i-1],prev[i],row[i],row[i-1]])
        prev = row
    bm.faces.new(row)
    # Lining faces inward so folds reveal fabric as the thigh lifts.
    lining = bmesh.ops.duplicate(bm, geom=list(bm.faces))["geom"]
    bmesh.ops.reverse_faces(bm, faces=[f for f in lining if isinstance(f,bmesh.types.BMFace)])
    for v in lining:
        if isinstance(v,bmesh.types.BMVert):
            v.co.x *= .973
            v.co.y *= .973
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    return bm


def dress_robot(parts, add, variant, white, black, accent):
    casual = variant == 'casual'
    lab = variant == 'lab'
    school = variant == 'schoolgirl'
    suit = variant == 'suit'
    tone = {'casual':(.048,.38,.33),'lab':(.77,.81,.75),
            'schoolgirl':(.78,.79,.74),'suit':(.048,.058,.082)}[variant]
    base = make_mat('Canvas',tone,.9)
    trim = make_mat('Binding',{'casual':(.016,.115,.12),'lab':(.41,.52,.52),
                              'schoolgirl':(.026,.053,.136),'suit':(.104,.126,.173)}[variant],.8)
    leg = make_mat('Denim' if casual else 'Twill',(.06,.155,.33) if casual else
                   ((.035,.042,.063) if suit else (.029,.076,.09)),.87)
    grey_denim = make_mat("WashedDenim",(.20,.35,.55),.86) if casual else None
    brass = make_mat('Fasteners',(.85,.52,.12),.39,.45)
    box, cyl = bm_box, bm_cyl
    def chest(mat,*pieces):
        add('Spine',mat,*pieces)
    # Sleeves hang at different lengths. Leave elbows, wrist pins and ankles articulated.
    hem = .998 if school else (.936 if suit else .952)
    chest(base,fabric(0,[(hem,.33,.241,0),(hem+.039,.318,.233,0),(1.067,.286,.224,.003),
                         (1.094,.31,.244,0),(1.179,.316,.25,.003),(1.317,.355,.265,.005),
                         (1.372,.363,.24,0),(1.417,.156,.171,0)],-.078))
    add('Pelvis',trim if school else leg,fabric(0,[(.801,.119,.194,0),(.852,.275,.206,0),(.909,.31,.219,0),
                                                 (.972,.3,.209,0),(1.013,.262,.2,0)],.067))
    for sign, side in ((-1,'L'),(1,'R')):
        a,b = 'UpperArm.'+side,'Forearm.'+side
        u = sign*.195
        sleeve = (1.168 if sign==1 else 1.208) if casual or school else 1.125
        add(a,base,fabric(u,[(sleeve,.153,.17,.008),(sleeve+.043,.14,.157,.007),
                             (1.323,.138,.163,0),(1.393,.143,.149,0),(1.427,.101,.109,0)],sign*.123))
        add(a,trim,fabric(u,[(sleeve-.003,.159,.177,.007),(sleeve+.023,.155,.176,.007)],sign*.123,.001))
        if lab or suit:
            cuff = .956 if lab and sign==1 else .853
            add(b,base,fabric(u,[(cuff,.139,.142,.055),(cuff+.045,.131,.143,.055),
                                 (1.047,.15,.165,.026),(1.087,.115,.129,.014)],sign*.08))
            add(b,trim if lab else white,fabric(u,[(cuff-.018,.146,.153,.056),(cuff+.024,.146,.15,.058)],sign*.08,.001))
            add(b,black,box((.013,.006,.013),(u+.021,.135,cuff+.005)))
        x = sign*.09
        if school:
            add('Shin.'+side,trim,fabric(x,[(.144,.097,.109,-.01),(.351,.133,.15,0),
                                              (.382+sign*.023,.132,.152,0)],.073))
            add('Shin.'+side,white,box((.084,.006,.012),(x,.077,.35+sign*.023),(0,-.065,0)))
            continue
        add('Thigh.'+side,leg,fabric(x,[(.484,.14,.156,.008),(.543,.143,.157,.006),
                                          (.61,.153,.164,.004),(.79,.165,.185,.002),(.895,.159,.173,.001)],sign*.08))
        cuff = .137 + (.034 if casual and sign==-1 else 0)
        add('Shin.'+side,leg,fabric(x,[(cuff,.149,.144,-.011),(.21,.136,.134,-.008),(.236,.144,.158,-.004),
                                        (.354,.137,.156,0),(.445,.144,.17,.004),(.485,.125,.156,.005)],-.11))
        if casual:
            add('Shin.'+side,grey_denim,fabric(x,[(cuff-.005,.158,.157,-.011),(cuff+.041,.158,.165,-.009)],-.114,.001))
            add('Thigh.'+side,grey_denim,box((.006,.008,.285),(x+sign*.051,.081,.678),(0,.024,0)),
                box((.075,.01,.014),(x,.096,.803),(0,sign*.24,0)))
    if casual:
        chest(trim,fabric(0,[(1.394,.209,.209,0),(1.424,.18,.189,0)],.112,.001),
              fabric(0,[(.951,.343,.25,0),(.973,.338,.25,0)],-.078,.001))
        # A crooked stitched patch and a peeled corner.
        chest(accent,cutout([(-.088,1.304),(-.053,1.349),(.055,1.32),(.083,1.259),(.009,1.18),(-.076,1.223)],.142))
        chest(white,cutout([(-.022,1.318),(.031,1.312),(.003,1.274),(.042,1.263),(-.028,1.206),(-.01,1.25),(-.046,1.262)],.15))
        for sign in (-1,1):
            add('Head',black,cyl(.057,.057,.048,(sign*.109,0,1.574),(0,math.pi/2,0),8))
            add('Head',accent,cyl(.042,.042,.014,(sign*.137,0,1.574),(0,math.pi/2,0),8))
        add('Head',accent,fabric(0,[(1.652,.246,.238,0),(1.694,.233,.227,0),(1.742,.136,.136,0)],.084),
            box((.194,.138,.014),(0,-.128,1.657),(.05,-.07,0),bevel=.005))
        add('Head',black,box((.088,.013,.023),(0,.121,1.67),(0,-.09,0)))
    elif school:
        def skirt_weights(v):
            # Each half of the pleats follows the nearer thigh as the wearer crouches.
            w = min(1,max(0,(.91-v.z)/.095))
            r = min(1,max(0,.5+v.x*16))
            return {'Pelvis':1-w,'Thigh.L':w*(1-r),'Thigh.R':w*r}
        parts.append(make_part_obj('Pleats',school_skirt(),trim,skirt_weights))
        add('Pelvis',trim,fabric(0,[(.935,.316,.238,0),(1.022,.311,.251,0)],-.061))
        add('Pelvis',brass,box((.048,.01,.026),(.027,.128,.97),(0,.06,0)))
        # Loose sailor collar, ribbon tails and slip-on angular pigtails.
        for sign in (-1,1):
            def mirror(points):
                return [(x*sign,z) for x,z in points]
            chest(trim,cutout(mirror([(.001,1.254),(.154,1.371),(.077,1.418),(.001,1.345)]),.144,.03))
            chest(white,cutout(mirror([(.014,1.28),(.136,1.37),(.127,1.376),(.014,1.295)]),.149))
            chest(accent,cutout(mirror([(0,1.309),(.083,1.344+sign*.016),(.095,1.268),(.008,1.283)]),.166,.02),
                  cutout(mirror([(0,1.298),(.029,1.28),(.064,1.139+sign*.025),(.028,1.16)]),.153))
            add('Head',trim,cutout(mirror([(.085,1.655),(.128,1.664),(.194,1.552),(.218,1.345+sign*.056),
                  (.147,1.47),(.144,1.425),(.109,1.58)]),-.048,.066))
            add('Head',accent,box((.049,.077,.051),(sign*.119,-.077,1.634),(0,-sign*.36,0),bevel=.009))
        chest(accent,box((.05,.038,.043),(.004,.17,1.301),(0,.19,0),bevel=.007))
        add('Head',trim,panel(0,-.012,[(1.661,.234,.244,0),(1.712,.207,.218,0),(1.739,.122,.122,0)],.002),
            cutout([(-.099,1.677),(-.087,1.611),(-.036,1.662),(-.031,1.633),(.035,1.665),(.088,1.623),(.098,1.686)],.113,.024))
        add('Head',accent,cutout([(.072,1.716),(.032,1.741),(.041,1.693),(.079,1.701),(.135,1.68),(.128,1.747)],.113,.032))
    else:
        shirt = accent if lab else white
        chest(shirt,cutout([(-.081,1.39),(.082,1.392),(.008,1.086)],.142,.034),
              fabric(0,[(1.395,.183,.187,.023),(1.424,.118,.132,.012)],-.06,.001))
        for sign in (-1,1):
            def flap(points,y):
                return cutout([(sign*x,z+sign*.009) for x,z in points],y,.016)
            chest(trim,flap([(.006,1.072),(.13,1.296),(.082,1.311),(.127,1.342),(.071,1.41)],.149))
            chest(white,flap([(.003,1.37),(.065,1.419),(.082,1.334),(.044,1.311)],.158))
            if lab:
                # Coat tails ride on the legs, split at the front for knee clearance.
                add('Thigh.'+side,base,fabric(sign*.112,[(.665+sign*.038,.143,.241,0),(.844,.139,.24,0),(.963,.143,.247,0),(.995,.119,.224,0)],sign*.129))
                add('Thigh.'+side,trim,box((.107,.01,.023),(sign*.109,.125,.834),(0,-sign*.129,0)))
        for i in range(3):
            chest(black if lab else brass,cyl(.009,.009,.012,(.009-i*.004,.135,1.07-i*.047),(math.pi/2,0,0),8))
        if lab:
            add('Head',black,box((.23,.199,.042),(0,0,1.673),bevel=.008))
            for x in (-.057,.057):
                z = 1.69+x*.144
                add('Head',black,cyl(.056,.056,.048,(x,.101,z),(math.pi/2,0,0),8))
                add('Head',accent,cyl(.043,.043,.009,(x,.128,z),(math.pi/2,0,0),8))
                add('Head',white,box((.013,.006,.03),(x+.014,.135,z+.014),(0,.54,0)))
            chest(accent,box((.072,.013,.087),(-.091,.146,1.214),(0,.2,0),bevel=.004))
            chest(white,box((.054,.005,.032),(-.094,.154,1.229),(0,.2,0)))
            chest(black,box((.033,.005,.006),(-.095,.158,1.231),(0,.2,0)))
            chest(trim,box((.073,.016,.062),(.098,.141,1.189),(0,-.079,0)))
            for x,mat in ((.092,accent),(.116,brass)):
                chest(mat,box((.012,.012,.065),(x,.138,1.239),(0,.09,0)))
        else:
            add('Head',black,cyl(.16,.155,.015,(0,0,1.662),(0,.071,0),10),
                cyl(.137,.107,.114,(-.004,0,1.723),(0,.071,0),10))
            add('Head',accent,cyl(.139,.13,.027,(-.003,0,1.687),(0,.071,0),10))
            chest(accent,box((.048,.021,.046),(0,.166,1.341),(0,.67,0),bevel=.005),
                  cutout([(-.011,1.334),(.016,1.327),(.057,1.111),(.026,1.067),(-.012,1.102)],.163,.017))
            chest(brass,box((.047,.009,.012),(.018,.169,1.204),(0,-.132,0)))
            chest(white,cutout([(-.144,1.23),(-.134,1.269),(-.113,1.252),(-.091,1.265),(-.084,1.222)],.151))
            chest(trim,box((.076,.018,.016),(-.113,.149,1.229),(0,-.086,0)))


def build_robot_variant(variant: str, out_filename: str, export: bool = True, x_offset: float = 0.0):
    if export:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    white = make_mat("Porcelain",(.82,.85,.87),.34,.08)
    grey = make_mat("Undershell",(.38,.425,.48),.48,.18)
    black = make_mat("Carbon",(.014,.018,.026),.44,.28)
    ink = make_mat("Marker",(.002,.001,.004),.94)
    color = {"casual":(.76,.16,.043),"schoolgirl":(.74,.065,.14),
             "suit":(.42,.027,.033),"lab":(.035,.39,.47)}[variant]
    cloth = make_mat("Accessory",color,.69)
    parts = []
    def add(bone, mat, *meshes):
        parts.append(make_part_obj(bone+'_'+mat.name,list(meshes),mat,{bone:1.0}))
    box, cyl = bm_box, bm_cyl
    def ball(radius, loc, scale=(1,1,1)):
        return bm_sphere(radius,loc,scale=scale,segs=8,rings=4)
    cross = (0,math.pi/2,0)
    front = (math.pi/2,0,0)
    # Angular shell, flat face for ink, sloping temples and a cut jaw.
    face = panel(0,0,[(1.473,.117,.107,.013),(1.519,.178,.175,.013),
                      (1.639,.217,.201,0),(1.676,.20,.18,-.003),
                      (1.705,.148,.127,-.007)],.002)
    add("Head",white,face)
    add("Head",ink,*marker_face(variant))
    add("Head",black,cyl(.034,.04,.096,(0,0,1.463)),ball(.048,(0,0,1.433)))
    add("Head",white,cyl(.044,.044,.037,(0,0,1.464)))
    add("Spine",black,box((.254,.126,.156),(0,0,1.305),bevel=.03),
        cyl(.05,.049,.24,(0,0,1.125)),ball(.078,(0,0,1.184)))
    add("Spine",white,
        panel(0,0,[(1.18,.245,.152,0),(1.204,.30,.18,0),(1.323,.30,.203,.006),
                   (1.376,.218,.168,0),(1.414,.182,.137,0)]),
        panel(0,0,[(1.025,.126,.113,0),(1.114,.16,.148,0),(1.163,.115,.126,0)]),
        box((.182,.025,.023),(0,.095,1.326),bevel=.005))
    add("Spine",grey,box((.056,.009,.05),(0,.11,1.27),bevel=.006),
        *[box((.097,.016,.009),(0,-.096,1.248+i*.021),bevel=.003) for i in range(4)])
    add("Spine",black,*[box((.031,.005,.005),(0,.115,1.258+i*.012)) for i in range(3)])
    add("Pelvis",black,box((.20,.121,.145),(0,0,.948),bevel=.032))
    add("Pelvis",white,panel(0,0,[(.875,.105,.145,.005),(.936,.27,.156,0),(.985,.214,.131,0)]),
        box((.061,.088,.103),(0,.042,.871),bevel=.015))
    for sign, side in ((-1,'L'),(1,'R')):
        x = .09*sign
        upper,lower,foot = 'Thigh.'+side,'Shin.'+side,'Foot.'+side
        add(upper,black,ball(.062,(x,0,.86)),cyl(.043,.041,.38,(x,0,.667)))
        add(upper,white,panel(x,0,[(.521,.103,.115,0),(.717,.132,.141,.004),
             (.735,.121,.124,.004),(.79,.112,.122,0),(.831,.083,.091,0)]))
        add(upper,grey,cyl(.061,.062,.012,(x,.002,.735)))
        add(lower,black,cyl(.048,.048,.112,(x,.01,.47),cross),cyl(.032,.033,.342,(x,-.005,.278)))
        add(lower,white,box((.071,.049,.09),(x,.058,.473),bevel=.017),
            panel(x,0,[(.128,.062,.073,-.012),(.315,.11,.124,.004),(.396,.108,.125,0),(.433,.079,.08,0)]))
        add(lower,grey,box((.036,.015,.135),(x,.051,.319),(-.115,0,0),bevel=.006))
        add(foot,black,ball(.045,(x,-.01,.09)),box((.116,.22,.026),(x,.047,.019),bevel=.01))
        add(foot,white,box((.111,.122,.075),(x,-.001,.057),bevel=.016),
            box((.124,.142,.054),(x,.104,.045),(.12,0,0),bevel=.016))
        a,b = 'UpperArm.'+side,'Forearm.'+side
        u = sign*.195
        add(a,black,ball(.044,(sign*.17,0,1.36)),cyl(.036,.04,.228,(u,.006,1.231)))
        add(a,white,box((.104,.121,.147),(u,.005,1.213),(0,-sign*.108,0),bevel=.024),
            box((.084,.116,.05),(sign*.203,0,1.311),bevel=.012))
        add(b,black,cyl(.04,.04,.095,(u,.01,1.10),cross),bm_capsule(Vector((u,.01,1.1)),Vector((u,.09,.79)),.029,.025),
            ball(.04,(u,.092,.772),scale=(.84,1,1.32)))
        add(b,white,panel(u,0,[(.876,.079,.084,.065),(.986,.099,.118,.047),(1.046,.114,.12,.026),(1.063,.087,.088,.019)]),
            cyl(.044,.044,.033,(u,.074,.837),(.24,0,0)))
        add(b,black,*[box((.037,.014,.052),(u,.075+i*.019,.725),(-.23,0,0),bevel=.006) for i in range(3)],
            box((.022,.029,.052),(u-sign*.029,.123,.761),(.47,0,0),bevel=.009))

    dress_robot(parts,add,variant,white,black,cloth)

    # Deduplicate palette in deterministic order and join cleanly into one skinned mesh
    palette = []
    seen = set()
    for _, m in parts:
        if m.name not in seen:
            seen.add(m.name)
            palette.append(m)
    mat_idx = {m.name: idx for idx, m in enumerate(palette)}

    for obj, m in parts:
        mesh = obj.data
        mesh.materials.clear()
        for pm in palette:
            mesh.materials.append(pm)
        if not mesh.uv_layers:
            mesh.uv_layers.new(name="UVMap")
        else:
            mesh.uv_layers[0].name = "UVMap"
        ti = mat_idx[m.name]
        for poly in mesh.polygons:
            poly.material_index = ti
            poly.use_smooth = False

    base_obj = parts[0][0]
    base_obj.name = f"Robot_{variant}"
    bpy.ops.object.select_all(action="DESELECT")
    for obj, _ in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = base_obj
    bpy.ops.object.join()
    base_obj.data.validate()

    # Safety fallback: guarantee every vertex has non-zero bone weight
    sp_vg = base_obj.vertex_groups.get("Spine") or base_obj.vertex_groups.new(name="Spine")
    for v in base_obj.data.vertices:
        if sum(g.weight for g in v.groups) < 0.01:
            sp_vg.add([v.index], 1.0, "REPLACE")

    arm_obj = create_robot_armature()
    arm_obj.name = f"Rig_{variant}" if not export else "SurvivorRig"
    base_obj.parent = arm_obj
    mod = base_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj

    bake_robot_animations(arm_obj)

    if not export:
        arm_obj.location.x = x_offset
        return arm_obj

    out_path = os.path.join(MODEL_DIR, out_filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_materials="EXPORT",
    )
    print(f"EXPORTED {out_filename}: {os.path.getsize(out_path)} bytes, polys={len(base_obj.data.polygons)}")
    return out_path


# ===========================================================================
# INDUSTRIAL REPAIR TOOLBOX (`item_medkit.glb`) WITH BOLD '+' SIGN
# ===========================================================================
def build_repair_toolbox(export: bool = True, loc_offset=(0, 0, 0)):
    if export:
        bpy.ops.wm.read_factory_settings(use_empty=True)

    m_red = make_mat("ToolboxRed", (0.105, 0.14, 0.16), roughness=0.38, metallic=0.35)
    m_lid = make_mat("ToolboxLid", (0.98, 0.42, 0.045), roughness=0.34, metallic=0.35)
    m_steel = make_mat("ToolboxSteel", (0.68, 0.72, 0.76), roughness=0.28, metallic=0.88)
    m_dark = make_mat("ToolboxDark", (0.14, 0.16, 0.18), roughness=0.62, metallic=0.35)
    m_white = make_mat("ToolboxBadge", (0.94, 0.92, 0.87), roughness=0.42)


    parts = []
    def add_tb(name, bms, mat):
        bm = merge_bms(bms)
        assign_cubic_uvs(bm, 2.0)
        mesh = bpy.data.meshes.new(name + "_m")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        parts.append((obj, mat))

    # Main toolbox lower case (width X=0.32, depth Y=0.17, height Z=0.125)
    add_tb("Body", [
        bm_box((0.32, 0.17, 0.120), (0, 0, 0.062), bevel=0.012),
    ], m_red)

    # Hinged beveled top lid (slightly overhanging)
    add_tb("Lid", [
        bm_box((0.332, 0.180, 0.044), (0, 0, 0.140), bevel=0.010),
        # Molded top lid reinforcement ribs
        bm_box((0.28, 0.016, 0.008), (0, -0.050, 0.164), bevel=0.002),
        bm_box((0.28, 0.016, 0.008), (0, 0.050, 0.164), bevel=0.002),
    ], m_lid)

    # Heavy steel carry handle + chrome toggle latches + corner rivets
    add_tb("SteelHardware", [
        # U-handle vertical posts + cross bar
        bm_cyl(0.008, 0.008, 0.052, (-0.072, 0, 0.185), segs=10),
        bm_cyl(0.008, 0.008, 0.052, (0.072, 0, 0.185), segs=10),
        bm_cyl(0.009, 0.009, 0.158, (0, 0, 0.208), (0, math.pi * 0.5, 0), segs=10),
        # Twin front chrome toggle latches
        bm_box((0.028, 0.016, 0.048), (-0.095, 0.090, 0.124), bevel=0.003),
        bm_box((0.028, 0.016, 0.048), (0.095, 0.090, 0.124), bevel=0.003),
        # Back hinges
        bm_box((0.036, 0.012, 0.024), (-0.095, -0.090, 0.124), bevel=0.002),
        bm_box((0.036, 0.012, 0.024), (0.095, -0.090, 0.124), bevel=0.002),
    ], m_steel)

    # Rubber handle grip + gunmetal corner bumpers
    corner_bms = [
        bm_cyl(0.014, 0.014, 0.096, (0, 0, 0.208), (0, math.pi * 0.5, 0), segs=10),
        # Lid seam gasket strip
        bm_box((0.330, 0.178, 0.008), (0, 0, 0.120)),
    ]
    for sx in (-1, 1):
        for sy in (-1, 1):
            corner_bms.append(bm_box((0.028, 0.028, 0.026), (sx * 0.152, sy * 0.078, 0.014), bevel=0.004))
    add_tb("DarkTrim", corner_bms, m_dark)

    # Raised open-end spanner, readable from either side.
    badges, wrench, ribs = [], [], []
    for side in (-1,1):
        badges.append(bm_box((.126,.009,.081),(0,side*.087,.062),bevel=.004))
        def stamp(x,z,w,h,angle=0):
            wrench.append(bm_box((w,.006,h),(x,side*.093,z+.062),(0,angle,0),bevel=.001))
        stamp(-.009,-.004,.072,.012,-.45)
        stamp(-.04,-.019,.018,.018,-.45)
        stamp(.022,.011,.013,.031,-.45)
        stamp(.035,.005,.026,.009,-.45)
        stamp(.025,.026,.026,.009,-.45)
        for x in (-.132,-.116,.116,.132):
            ribs.append(bm_box((.008,.012,.072),(x,side*.085,.062),bevel=.003))
    add_tb("SafetyPlate",badges,m_lid)
    add_tb("Spanner",wrench,m_dark)
    add_tb("ImpactRails",ribs,m_steel)
    add_tb("Grip",[bm_cyl(.014,.014,.118,(0,0,.208),(0,math.pi/2,0))],m_dark)

    # Join cleanly with exact materials
    palette = [m for _, m in parts]
    for idx, (obj, _) in enumerate(parts):
        mesh = obj.data
        mesh.materials.clear()
        for pm in palette:
            mesh.materials.append(pm)
        for poly in mesh.polygons:
            poly.material_index = idx
            poly.use_smooth = True

    root_obj = parts[0][0]
    root_obj.name = "RepairToolbox"
    bpy.ops.object.select_all(action="DESELECT")
    for obj, _ in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root_obj
    bpy.ops.object.join()
    root_obj.data.validate()

    if not export:
        root_obj.location = Vector(loc_offset)
        root_obj.scale = Vector((1.65, 1.65, 1.65))
        return root_obj

    out_path = os.path.join(MODEL_DIR, "item_medkit.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
    )
    print(f"EXPORTED item_medkit.glb (Repair Toolbox): {os.path.getsize(out_path)} bytes, polys={len(root_obj.data.polygons)}")
    return out_path


# ===========================================================================
# STUDIO LINEUP PREVIEW RENDER (ALL 4 ROBOTS + REPAIR TOOLBOX)
# ===========================================================================
def render_lineup_preview():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 800
    scene.render.image_settings.file_format = "PNG"

    # Dark studio background
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.045, 0.055, 0.052, 1.0)
        bg.inputs["Strength"].default_value = 0.7

    # Floor plane
    bm_fl = bm_box((8.0, 4.0, 0.06), (0.0, 0.0, -0.03))
    m_fl = make_mat("StudioFloor", (0.10, 0.12, 0.12), roughness=0.72)
    fl_mesh = bpy.data.meshes.new("Floor")
    bm_fl.to_mesh(fl_mesh)
    bm_fl.free()
    fl_mesh.materials.append(m_fl)
    fl_obj = bpy.data.objects.new("Floor", fl_mesh)
    bpy.context.collection.objects.link(fl_obj)

    # Spawn all 4 robots side by side + repair toolbox centered in front!
    build_robot_variant("lab", "", export=False, x_offset=-1.20)
    build_robot_variant("schoolgirl", "", export=False, x_offset=-0.40)
    build_robot_variant("suit", "", export=False, x_offset=0.40)
    build_robot_variant("casual", "", export=False, x_offset=1.20)
    tb = build_repair_toolbox(export=False, loc_offset=(0.0, 0.72, 0.0))
    tb.rotation_euler = (0, 0, 0.25)

    # Studio 3-point lighting
    def add_light(name, ltype, loc, energy, size=2.0, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, type=ltype)
        ld.energy = energy
        ld.color = color
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = Vector(loc)
        direction = Vector((0.0, 0.0, 0.90)) - lo.location
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(lo)

    add_light("Key", "AREA", (1.6, 3.6, 2.8), 220.0, 2.5, (1.0, 0.96, 0.90))
    add_light("Fill", "AREA", (-2.6, 3.0, 2.0), 110.0, 3.0, (0.78, 0.90, 1.0))
    add_light("Rim", "AREA", (0.0, -2.8, 2.6), 160.0, 3.0, (0.85, 0.95, 1.0))

    # Front Camera looking at +Y faces (camera sits at +Y looking toward origin)
    cam_d = bpy.data.cameras.new("PreviewCam")
    cam_d.lens = 38.0
    cam_o = bpy.data.objects.new("PreviewCam", cam_d)
    cam_o.location = Vector((0.0, 5.1, 1.32))
    cam_o.rotation_euler = (Vector((0.0, 0.0, 0.88)) - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o

    out_png = os.path.join(PREVIEW_DIR, "robots_and_toolbox_preview.png")
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print("RENDERED PREVIEW:", out_png)


if __name__ == "__main__":
    p_lab = build_robot_variant("lab", "robot_lab.glb", export=True)
    build_robot_variant("schoolgirl", "robot_schoolgirl.glb", export=True)
    build_robot_variant("suit", "robot_suit.glb", export=True)
    build_robot_variant("casual", "robot_casual.glb", export=True)
    # Replace legacy yellow survivor_hazmat.glb with lab robot so no yellow suit remains anywhere
    shutil.copyfile(p_lab, os.path.join(MODEL_DIR, "survivor_hazmat.glb"))
    print("UPDATED survivor_hazmat.glb -> robot_lab.glb")
    build_repair_toolbox(export=True)
    if "--no-preview" not in sys.argv:
        render_lineup_preview()
