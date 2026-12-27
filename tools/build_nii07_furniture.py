"""Blender --background --factory-startup --python tools/build_nii07_furniture.py
Builds 8 cohesive Soviet NII-07 institutional furniture GLB props matching
the palette, proportions, and front=-Z convention of tools/build_briefing.py.
"""
from pathlib import Path
from math import pi, sin, cos
import bpy

OUTPUT = Path(__file__).resolve().parents[1] / "game/assets/models"
bpy.ops.wm.read_factory_settings(use_empty=True)


def finish(name, rgb, rough=0.58, metallic=0.0, glow=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND"
    if glow > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


# Cohesive NII-07 x FNAF-3 weathered Soviet institutional material library
steel      = finish("BluedSteel",    (0.088, 0.125, 0.122), rough=0.54, metallic=0.62)
stainless  = finish("Stainless",     (0.460, 0.495, 0.470), rough=0.34, metallic=0.84)
chrome     = finish("AgedChrome",    (0.580, 0.600, 0.560), rough=0.26, metallic=0.90)
enamel_hos = finish("HospitalEnamel",(0.480, 0.545, 0.485), rough=0.46, metallic=0.14)
enamel_olv = finish("OliveEnamel",   (0.145, 0.210, 0.145), rough=0.58, metallic=0.24)
enamel_ind = finish("SubstationGray",(0.180, 0.205, 0.195), rough=0.60, metallic=0.45)
rust       = finish("RustedIron",    (0.285, 0.145, 0.095), rough=0.72, metallic=0.52)
bakelite   = finish("BakeliteWood",  (0.235, 0.115, 0.058), rough=0.66, metallic=0.04)
pallet_wd  = finish("PalletWood",    (0.320, 0.245, 0.150), rough=0.86, metallic=0.00)
ceramic    = finish("CeramicAged",   (0.640, 0.675, 0.590), rough=0.28, metallic=0.04)
mattress   = finish("WardMattress",  (0.560, 0.540, 0.440), rough=0.90, metallic=0.00)
blanket    = finish("OliveBlanket",  (0.195, 0.245, 0.170), rough=0.94, metallic=0.00)
ink        = finish("Charcoal",      (0.024, 0.032, 0.028), rough=0.72, metallic=0.18)
copper     = finish("AgedCopper",    (0.490, 0.265, 0.145), rough=0.38, metallic=0.82)
brass      = finish("AgedBrass",     (0.600, 0.420, 0.125), rough=0.38, metallic=0.78)
hazard_yel = finish("HazardYellow",  (0.680, 0.520, 0.110), rough=0.62, metallic=0.10)
red_paint  = finish("SignalRed",     (0.620, 0.095, 0.068), rough=0.48, metallic=0.15)
paper      = finish("DossierPaper",  (0.680, 0.610, 0.440), rough=0.88, metallic=0.00)
glass_pane = finish("DirtyGlass",    (0.320, 0.480, 0.420), rough=0.14, metallic=0.10, alpha=0.38)
cryo_glow  = finish("CryoViewport",  (0.280, 0.780, 0.740), rough=0.18, metallic=0.05, glow=1.75)
amber_glow = finish("AmberPilot",    (0.950, 0.600, 0.160), rough=0.22, metallic=0.05, glow=2.60)
red_glow   = finish("RedPilot",      (0.940, 0.140, 0.100), rough=0.22, metallic=0.05, glow=2.80)
green_glow = finish("GreenPilot",    (0.300, 0.880, 0.420), rough=0.22, metallic=0.05, glow=1.80)


def box(mat, x, y, z, w, h, d, bevel=0.006, rot=(0.0, 0.0, 0.0)):
    """Create box in Godot coords (x, y-up, z-back/front=-z) with sizes (w=X, h=Y, d=Z)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, -z, y))
    obj = bpy.context.object
    obj.dimensions = (w, d, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # rot=(rx, ry_godot, rz) -> Blender euler (rx, -rz, ry_godot)
    obj.rotation_euler = (rot[0], -rot[2], rot[1])
    obj.data.materials.append(mat)
    if bevel > 0.0:
        edge = obj.modifiers.new("Bevel", "BEVEL")
        edge.width = min(bevel, 0.30 * min(w, h, d))
        edge.segments = 1
        bpy.ops.object.modifier_apply(modifier=edge.name)
    return obj


def cyl(mat, x, y, z, r, h, r2=None, segs=18, rot=(0.0, 0.0, 0.0)):
    """Create vertical cylinder along Godot Y (Blender Z)."""
    bpy.ops.mesh.primitive_cone_add(
        vertices=segs,
        radius1=r,
        radius2=r if r2 is None else r2,
        depth=h,
        location=(x, -z, y),
    )
    obj = bpy.context.object
    obj.rotation_euler = (rot[0], -rot[2], rot[1])
    obj.data.materials.append(mat)
    return obj


def export(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    out_path = OUTPUT / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        export_animations=False,
        export_yup=True,
    )
    print(f"EXPORTED {name}.glb ({out_path.stat().st_size // 1024} KB)")
    bpy.ops.object.delete()


# =============================================================================
# 1. SOVIET HOSPITAL WARD BED (prop_ward_bed.glb)
# Size: 0.96 W x 1.06 H x 2.04 L | Headboard at +Z, Footboard at -Z
# =============================================================================
def build_ward_bed():
    # Tubular painted hospital enamel frame + wheels
    for sx in (-0.45, 0.45):
        cyl(enamel_hos, sx, 0.53,  0.98, 0.022, 1.06, segs=12)  # Headboard posts
        cyl(enamel_hos, sx, 0.43, -0.98, 0.022, 0.86, segs=12)  # Footboard posts
        cyl(ink, sx, 0.04,  0.98, 0.036, 0.028, segs=10, rot=(0, 0, pi * 0.5))
        cyl(ink, sx, 0.04, -0.98, 0.036, 0.028, segs=10, rot=(0, 0, pi * 0.5))
        box(enamel_hos, sx, 0.44, 0.0, 0.036, 0.06, 1.96, 0.005)
    # Headboard & footboard crossbars + vertical spindles
    cyl(enamel_hos, 0.0, 1.04,  0.98, 0.022, 0.92, segs=12, rot=(0, 0, pi * 0.5))
    cyl(enamel_hos, 0.0, 0.84, -0.98, 0.022, 0.92, segs=12, rot=(0, 0, pi * 0.5))
    box(enamel_hos, 0.0, 0.64,  0.98, 0.90, 0.032, 0.032, 0.004)
    box(enamel_hos, 0.0, 0.60, -0.98, 0.90, 0.032, 0.032, 0.004)
    for bx in (-0.28, -0.09, 0.09, 0.28):
        cyl(enamel_hos, bx, 0.84,  0.98, 0.011, 0.40, segs=8)
        cyl(enamel_hos, bx, 0.72, -0.98, 0.011, 0.24, segs=8)
    # Spring mesh base + thick stained mattress
    box(steel,    0.0, 0.44, 0.0,  0.86, 0.04, 1.90, 0.004)
    box(mattress, 0.0, 0.56, 0.0,  0.88, 0.20, 1.88, 0.032)
    # Pillow at headboard (+Z) & folded Soviet wool olive blanket toward foot (-Z)
    box(ceramic,  0.0, 0.71,  0.68, 0.62, 0.12, 0.38, 0.035, rot=(0.08, 0.04, 0.0))
    box(blanket,  0.0, 0.68, -0.34, 0.91, 0.09, 1.18, 0.024)
    box(blanket,  0.0, 0.54, -0.34, 0.93, 0.22, 1.16, 0.014)
    # Patient metal chart clipboard hanging on footboard
    box(steel,    0.0, 0.68, -1.01, 0.24, 0.30, 0.018, 0.003)
    box(paper,    0.0, 0.68, -1.022, 0.20, 0.25, 0.008, 0.0)
    export("prop_ward_bed")


# =============================================================================
# 2. SOVIET STAFF CANTEEN SERVING COUNTER (prop_canteen_counter.glb)
# Size: 3.40 W x 1.56 H x 0.88 D | Front serving rail at -Z, staff side at +Z
# =============================================================================
def build_canteen_counter():
    # Main enameled counter body + stainless steel worktop
    box(enamel_hos, 0.0, 0.46, 0.0,  3.36, 0.92, 0.80, 0.012)
    box(steel,      0.0, 0.06, 0.0,  3.32, 0.12, 0.76, 0.004)  # Kickplate
    box(stainless,  0.0, 0.95, 0.0,  3.42, 0.06, 0.86, 0.010)  # Top slab
    # Front chrome tray-slide rail (at -Z)
    for rx in (-1.35, -0.45, 0.45, 1.35):
        box(chrome, rx, 0.85, -0.46, 0.035, 0.035, 0.18, 0.004)
    for rz in (-0.49, -0.55):
        cyl(chrome, 0.0, 0.87, rz, 0.012, 3.36, segs=10, rot=(0, 0, pi * 0.5))
    # 3 recessed stainless bain-marie soup/stew wells on left-center
    for wx in (-1.05, -0.38, 0.28):
        box(ink,       wx, 0.985, 0.02, 0.56, 0.02, 0.48, 0.004)
        box(stainless, wx, 0.995, 0.02, 0.50, 0.03, 0.42, 0.006)
        box(chrome,    wx, 1.020, 0.02, 0.14, 0.02, 0.025, 0.003)
    # Overhead chrome sneeze-guard frame & dirty glass canopy
    for gx in (-1.45, -0.05, 0.78):
        cyl(chrome, gx, 1.24, -0.34, 0.014, 0.56, segs=10)
        cyl(chrome, gx, 1.24,  0.14, 0.014, 0.56, segs=10)
        box(chrome, gx, 1.52, -0.10, 0.026, 0.026, 0.50, 0.004)
    box(chrome,     -0.34, 1.52, -0.34, 2.26, 0.028, 0.028, 0.004)
    box(chrome,     -0.34, 1.52,  0.14, 2.26, 0.028, 0.028, 0.004)
    box(glass_pane, -0.34, 1.52, -0.10, 2.20, 0.016, 0.46, 0.0)
    box(glass_pane, -0.34, 1.26, -0.34, 2.20, 0.46, 0.016, 0.0)
    # Soviet institutional aluminum tea urn / samovar on right end (+X)
    cyl(stainless, 1.24, 1.24, 0.08, 0.18, 0.48, segs=16)
    cyl(stainless, 1.24, 1.50, 0.08, 0.19, 0.05, 0.08, segs=16)
    cyl(bakelite,  1.24, 1.54, 0.08, 0.032, 0.04, segs=10)
    box(chrome,    1.24, 1.08, -0.12, 0.04, 0.04, 0.09, 0.004)  # Spigot
    # Neat stack of cafeteria trays & ceramic mugs beside urn
    for ti in range(5):
        box(enamel_olv if ti % 2 == 0 else stainless, 0.86, 1.00 + ti * 0.022, -0.10, 0.40, 0.018, 0.30, 0.003)
    for mx in (1.46, 1.56):
        cyl(ceramic, mx, 1.03, -0.16, 0.040, 0.095, segs=10)
    export("prop_canteen_counter")


# =============================================================================
# 3. TRIAGE & INTAKE RECEPTION DESK (prop_reception_desk.glb)
# Size: 2.40 W x 1.18 H x 0.86 D | Visitor front at -Z, clerk side at +Z
# =============================================================================
def build_reception_desk():
    # Lower olive-enamel front counter + bakelite work surface + raised visitor ledge
    box(enamel_olv, 0.0, 0.42, -0.04, 2.36, 0.84, 0.72, 0.012)
    box(ink,        0.0, 0.05, -0.06, 2.32, 0.10, 0.68, 0.004)
    # Decorative vertical wood slats on front face (-Z)
    for sx in range(-5, 6):
        box(bakelite, sx * 0.21, 0.45, -0.405, 0.035, 0.72, 0.022, 0.004)
    # Main clerk writing desktop (y = 0.84) + raised front transaction counter (y = 1.12)
    box(bakelite,   0.0, 0.85,  0.02, 2.40, 0.05, 0.84, 0.008)
    box(enamel_olv, 0.0, 0.99, -0.34, 2.36, 0.26, 0.12, 0.008)
    box(bakelite,   0.0, 1.13, -0.32, 2.42, 0.045, 0.26, 0.008)
    # Side modesty wings
    for side in (-1, 1):
        box(enamel_olv, side * 1.16, 0.56, 0.02, 0.07, 1.12, 0.84, 0.008)
    # Open intake logbook, brass service bell & telephone handset on ledge
    box(ink,   -0.55, 1.165, -0.30, 0.44, 0.022, 0.28, 0.003)
    box(paper, -0.55, 1.178, -0.30, 0.40, 0.010, 0.24, 0.0)
    cyl(brass,  0.65, 1.175, -0.30, 0.052, 0.040, 0.022, segs=14)
    cyl(ink,    0.65, 1.202, -0.30, 0.014, 0.016, segs=8)
    # Retro rotary desk phone on clerk side
    box(ink,    0.85, 0.91,  0.08, 0.18, 0.08, 0.18, 0.010)
    cyl(paper,  0.85, 0.955, 0.05, 0.045, 0.012, segs=12, rot=(0.45, 0, 0))
    box(ink,    0.85, 0.98,  0.10, 0.24, 0.04, 0.05, 0.010)
    # Stack of triage intake folders on left clerk desktop
    for fi in range(3):
        box(paper, -0.82, 0.89 + fi * 0.028, 0.06, 0.26, 0.024, 0.34, 0.002, rot=(0, 0.08 * fi, 0))
    export("prop_reception_desk")


# =============================================================================
# 4. FORENSIC STAINLESS AUTOPSY / SURGICAL TABLE (prop_autopsy_table.glb)
# Size: 0.94 W x 1.48 H x 2.12 L | Rinse tap & drain at +Z, foot at -Z
# =============================================================================
def build_autopsy_table():
    # Heavy stainless central pedestal base & inspection hatch
    box(steel,     0.0, 0.04,  0.0, 0.72, 0.08, 1.38, 0.008)
    box(stainless, 0.0, 0.44,  0.0, 0.56, 0.76, 1.18, 0.012)
    box(ink,       0.0, 0.42, -0.595, 0.34, 0.42, 0.02, 0.004)  # Service panel door
    # Main stainless sloped surgical slab with raised drainage lip
    box(stainless, 0.0, 0.84,  0.0, 0.92, 0.06, 2.10, 0.008)
    box(stainless, 0.0, 0.89,  1.03, 0.92, 0.06, 0.04, 0.005)
    box(stainless, 0.0, 0.89, -1.03, 0.92, 0.06, 0.04, 0.005)
    for sx in (-0.44, 0.44):
        box(stainless, sx, 0.89, 0.0, 0.04, 0.06, 2.06, 0.005)
    # Recessed perforated drainage tray & head block
    box(ink,       0.0, 0.874, 0.72, 0.64, 0.014, 0.32, 0.002)
    for gi in range(-4, 5):
        box(chrome, gi * 0.068, 0.880, 0.72, 0.022, 0.010, 0.30, 0.001)
    # Curved chrome rinse water faucet post at head end (+Z)
    box(stainless, 0.0, 0.96, 0.96, 0.24, 0.14, 0.14, 0.006)
    cyl(chrome,    0.0, 1.22, 0.98, 0.018, 0.46, segs=12)
    box(chrome,    0.0, 1.44, 0.86, 0.032, 0.032, 0.26, 0.005)
    cyl(chrome,    0.0, 1.38, 0.75, 0.022, 0.10, 0.036, segs=12)
    # Twin brass water valves + detachable side instrument tray
    for vx in (-0.09, 0.09):
        cyl(brass, vx, 1.04, 0.90, 0.028, 0.025, segs=10, rot=(pi * 0.5, 0, 0))
    box(stainless, 0.22, 0.89, -0.62, 0.32, 0.024, 0.22, 0.004)
    export("prop_autopsy_table")


# =============================================================================
# 5. SOVIET CRYOGENIC SPECIMEN POD (prop_cryo_pod.glb)
# Size: 1.04 W x 2.42 H x 1.04 D | Viewport faces -Z
# =============================================================================
def build_cryo_pod():
    # Heavy octagonal/cylindrical cryogenic base plinth & top manifold cap
    cyl(steel,     0.0, 0.16, 0.0, 0.52, 0.32, 0.50, segs=12)
    cyl(hazard_yel,0.0, 0.05, 0.0, 0.53, 0.06, 0.53, segs=12)
    cyl(enamel_ind,0.0, 1.24, 0.0, 0.44, 1.88, 0.44, segs=16)
    cyl(steel,     0.0, 2.28, 0.0, 0.50, 0.28, 0.46, segs=12)
    # Heavy riveted vertical ribs around capsule
    for i in range(6):
        ang = i * (2.0 * pi / 6.0) + pi / 6.0
        box(steel, cos(ang) * 0.44, 1.24, sin(ang) * 0.44, 0.06, 1.88, 0.06, 0.005, rot=(0, -ang, 0))
    # Frosted cold-cyan illuminated specimen viewport on front (-Z)
    box(steel,     0.0, 1.38, -0.43, 0.42, 0.96, 0.08, 0.010)
    box(cryo_glow, 0.0, 1.38, -0.46, 0.30, 0.84, 0.03, 0.004)
    # Cross-bars across viewport for industrial armored look
    for vy in (1.16, 1.38, 1.60):
        box(steel, 0.0, vy, -0.48, 0.34, 0.028, 0.028, 0.003)
    # Lower temperature dial & status pilot lights
    box(ink,       0.0, 0.66, -0.45, 0.34, 0.22, 0.05, 0.005)
    cyl(ceramic,  -0.08, 0.66, -0.48, 0.055, 0.02, segs=12, rot=(pi * 0.5, 0, 0))
    box(green_glow, 0.08, 0.70, -0.48, 0.04, 0.03, 0.015, 0.002)
    box(cryo_glow,  0.08, 0.62, -0.48, 0.04, 0.03, 0.015, 0.002)
    # Liquid-nitrogen copper feeder pipes & pressure tank on right flank (+X)
    cyl(copper,    0.50, 1.28,  0.12, 0.036, 2.02, segs=10)
    cyl(stainless, 0.50, 0.76, -0.14, 0.085, 0.88, segs=12)
    cyl(brass,     0.50, 1.24, -0.14, 0.035, 0.12, segs=10)
    export("prop_cryo_pod")


# =============================================================================
# 6. 380V HIGH-VOLTAGE ELECTRICAL SWITCHGEAR CABINET (prop_switchgear.glb)
# Size: 1.18 W x 2.24 H x 0.72 D | Meter face & knife switch at -Z
# =============================================================================
def build_switchgear():
    # Hazard plinth & tall heavy steel enclosure
    box(hazard_yel, 0.0, 0.08, 0.0, 1.18, 0.16, 0.72, 0.006)
    box(enamel_ind, 0.0, 1.18, 0.0, 1.14, 2.06, 0.68, 0.014)
    box(steel,      0.0, 2.22, 0.0, 1.18, 0.06, 0.72, 0.008)
    # Twin cabinet door seams & louvered lower cooling vents
    box(ink, 0.0, 1.18, -0.342, 0.020, 1.98, 0.014, 0.0)
    for vx in (-0.30, 0.30):
        for vi in range(5):
            box(ink, vx, 0.34 + vi * 0.075, -0.348, 0.38, 0.026, 0.024, 0.002)
    # Upper recessed meter bay with 3 analog voltmeter gauges
    box(ink, 0.0, 1.82, -0.346, 0.96, 0.36, 0.03, 0.004)
    for mx in (-0.30, 0.0, 0.30):
        box(ceramic, mx, 1.82, -0.362, 0.22, 0.20, 0.016, 0.003)
        box(ink,     mx, 1.80, -0.372, 0.015, 0.09, 0.006, 0.0, rot=(0, 0, 0.45 if mx <= 0 else -0.35))
    # Pilot indicator lamps (red, amber, green)
    cyl(red_glow,   -0.28, 1.52, -0.355, 0.030, 0.035, segs=12, rot=(pi * 0.5, 0, 0))
    cyl(amber_glow, -0.14, 1.52, -0.355, 0.030, 0.035, segs=12, rot=(pi * 0.5, 0, 0))
    cyl(green_glow,  0.00, 1.52, -0.355, 0.030, 0.035, segs=12, rot=(pi * 0.5, 0, 0))
    # Heavy industrial knife-switch breaker box on right door
    box(steel,     0.32, 1.24, -0.365, 0.24, 0.38, 0.06, 0.006)
    box(copper,    0.32, 1.32, -0.425, 0.04, 0.22, 0.03, 0.004, rot=(-0.45, 0, 0))
    cyl(bakelite,  0.32, 1.43, -0.475, 0.026, 0.14, segs=10, rot=(0, 0, pi * 0.5))
    # Yellow high-voltage warning diamond plaque on left door
    box(hazard_yel, -0.28, 1.18, -0.352, 0.22, 0.22, 0.012, 0.002, rot=(0, 0, pi * 0.25))
    # Overhead ceramic busbar insulators on cabinet roof
    for ix in (-0.34, 0.0, 0.34):
        cyl(ceramic, ix, 2.34, 0.0, 0.055, 0.20, 0.036, segs=10)
        cyl(copper,  ix, 2.46, 0.0, 0.018, 0.08, segs=8)
    export("prop_switchgear")


# =============================================================================
# 7. INSTITUTIONAL CERAMIC WASHBASIN & MIRROR (prop_washbasin.glb)
# Size: 0.82 W x 1.78 H x 0.54 D | Back flush at +Z (+0.26), front at -Z
# =============================================================================
def build_washbasin():
    # Ceramic backsplash, basin shell & recessed bowl
    box(ceramic, 0.0, 0.88,  0.22, 0.78, 0.32, 0.06, 0.008)
    box(ceramic, 0.0, 0.76, -0.02, 0.78, 0.18, 0.48, 0.018)
    box(ink,     0.0, 0.848,-0.02, 0.62, 0.03, 0.34, 0.006)
    # Steel support brackets & under-sink P-trap drain pipe
    for bx in (-0.30, 0.30):
        box(steel, bx, 0.64,  0.10, 0.04, 0.18, 0.34, 0.004)
    cyl(chrome, 0.0, 0.52,  0.04, 0.028, 0.32, segs=10)
    cyl(chrome, 0.0, 0.38,  0.14, 0.026, 0.22, segs=10, rot=(pi * 0.5, 0, 0))
    # Gooseneck surgical faucet & twin elbow valves
    cyl(chrome, 0.0, 0.98,  0.16, 0.015, 0.24, segs=10)
    box(chrome, 0.0, 1.09,  0.07, 0.026, 0.026, 0.18, 0.005)
    cyl(chrome, 0.0, 1.04, -0.01, 0.015, 0.08, segs=10)
    for vx in (-0.11, 0.11):
        cyl(brass, vx, 0.90, 0.16, 0.022, 0.05, segs=10)
        box(chrome, vx, 0.93, 0.12, 0.018, 0.018, 0.09, 0.002)
    # Wall-mounted steel-framed tarnished mirror above basin
    box(steel,      0.0, 1.46, 0.23, 0.68, 0.64, 0.032, 0.006)
    box(stainless,  0.0, 1.46, 0.21, 0.60, 0.56, 0.010, 0.0)
    # Metal soap bottle shelf under mirror
    box(steel,     -0.28, 1.08, 0.19, 0.16, 0.022, 0.10, 0.003)
    cyl(enamel_hos,-0.28, 1.15, 0.19, 0.032, 0.12, segs=10)
    export("prop_washbasin")


# =============================================================================
# 8. PALLETIZED CHEMICAL HAZARD DRUMS (prop_pallet_drums.glb)
# Size: 1.44 W x 1.12 H x 1.04 D | Centered neatly on wooden shipping pallet
# =============================================================================
def build_pallet_drums():
    # Slatted wooden shipping pallet (bottom y = 0.0, top y = 0.14)
    for rz in (-0.44, 0.0, 0.44):
        box(pallet_wd, 0.0, 0.055, rz, 1.42, 0.11, 0.09, 0.006)
    for si in range(-3, 4):
        box(pallet_wd, si * 0.21, 0.125, 0.0, 0.16, 0.032, 1.02, 0.004)
    # 3 industrial 200L chemical drums arranged cleanly on pallet
    drum_specs = [
        (-0.36, -0.14, enamel_olv, True),
        ( 0.34, -0.14, rust,       False),
        ( 0.00,  0.24, enamel_ind, True),
    ]
    for dx, dz, dmat, has_hazard in drum_specs:
        cyl(dmat, dx, 0.61, dz, 0.285, 0.94, segs=18)
        for ry in (0.18, 0.46, 0.74, 1.05):
            cyl(steel, dx, ry, dz, 0.298, 0.028, segs=18)
        if has_hazard:
            cyl(hazard_yel, dx, 0.60, dz, 0.290, 0.14, segs=18)
        # Bung caps on drum lid
        cyl(brass, dx + 0.12, 1.09, dz, 0.030, 0.025, segs=10)
        cyl(steel, dx - 0.10, 1.09, dz + 0.06, 0.020, 0.022, segs=8)
    export("prop_pallet_drums")


if __name__ == "__main__":
    build_ward_bed()
    build_canteen_counter()
    build_reception_desk()
    build_autopsy_table()
    build_cryo_pod()
    build_switchgear()
    build_washbasin()
    build_pallet_drums()
    print("ALL_8_NII07_FURNITURE_MODELS_BUILT")
