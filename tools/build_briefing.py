"""Blender --background --factory-startup --python tools/build_briefing.py"""
from pathlib import Path
from math import sin, cos, radians
import bpy

OUTPUT = Path(__file__).resolve().parents[1] / "game/assets/models"
bpy.ops.wm.read_factory_settings(use_empty=True)


def finish(name, rgb, metallic=0.0, glow=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = .57
    bsdf.inputs["Metallic"].default_value = metallic
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


steel = finish("Blued steel", (.084,.125,.128), .55)
trim = finish("Nickel", (.38,.36,.28), .72)
wood = finish("Bakelite", (.24,.107,.052))
ink = finish("Charcoal", (.019,.026,.029))
olive = finish("Field green", (.135,.20,.139))
red = finish("Vermilion", (.73,.079,.036))
paper = finish("Drafting paper", (.68,.57,.39))
gold = finish("Brass", (.62,.36,.065), .42)
lit = finish("Tungsten", (1,.64,.28), glow=3.4)


def box(mat,x,y,z,w,h,d,bevel=.006,yaw=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-z,y))
    obj = bpy.context.object
    obj.dimensions = (w,d,h)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.rotation_euler[2] = yaw
    obj.data.materials.append(mat)
    if bevel:
        edge = obj.modifiers.new("Rolled edges","BEVEL")
        edge.width = min(bevel,.32*min(w,d,h))
        edge.segments = 1
        bpy.ops.object.modifier_apply(modifier=edge.name)
    return obj


def cylinder(mat,x,y,z,r,h,r2=None):
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=r,radius2=r if r2 is None else r2,
                                    depth=h,location=(x,-z,y))
    bpy.context.object.data.materials.append(mat)


def export(name):
    # Batch per material, keeping world-space pivots predictable in Godot.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.join()
    bpy.context.object.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT/f"{name}.glb"),export_format="GLB",
                              export_animations=False, export_yup=True)
    bpy.ops.object.delete()


# Tactical table, folded floor plan, pins and a route in red pencil.
for x in [-.75,.75]:
    for z in [-.32,.32]:
        box(steel,x,.395,z,.06,.79,.06)
        box(trim,x,.03,z,.075,.06,.075)
    box(steel,x,.18,0,.045,.045,.68)
box(steel,0,.737,0,1.6,.08,.69)
box(wood,0,.81,0,1.75,.085,.89,.014)
box(olive,0,.855,0,1.66,.009,.82)
box(paper,.06,.862,0,1.04,.005,.712)
for x in [-.33,-.08,.18,.43]:
    for z in [-.204,.018,.24]:
        box(ink,x,.866,z,.185,.004,.161,0)
        box(paper,x,.869,z,.163,.003,.141,0)
for i,(x,z) in enumerate([(-.33,.24),(-.08,.24),(-.08,.018),(.18,.018),(.43,.018),(.43,-.204)]):
    cylinder(red if i<5 else gold,x,.889,z,.017,.039)
    if i in [0,2,3]:
        box(red,x+.125,.874,z,.25,.003,.012,0)
    if i in [1,4]:
        box(red,x,.874,z-.111,.012,.003,.222,0)
for i in range(3):
    box(wood if i%2 else ink,-.64,.88+i*.042,.1,.235,.04,.334,yaw=.06*i)
cylinder(steel,.695,.947,-.18,.074,.18)
cylinder(ink,.695,1.038,-.18,.068,.003)
box(ink,.70,.884,.18,.139,.05,.22)
for i in range(5):
    box(trim,.70,.912,.18+i*.015,.10,.004,.005)
cylinder(ink,0,2.95,0,.012,1.2)
cylinder(steel,0,2.39,0,.325,.214,.077)
cylinder(lit,0,2.274,0,.291,.021)
export("briefing_table")

for x in [-.218,.218]:
    for z in [-.21,.21]:
        box(trim,x,.214,z,.03,.428,.03)
    box(steel,x,.663,.21,.032,.49,.032)
    box(steel,x,.17,0,.021,.02,.42)
box(steel,0,.416,0,.48,.043,.504)
box(wood,0,.453,0,.472,.045,.49,.019)
box(wood,0,.815,.214,.483,.25,.042,.018)
export("briefing_seat")

# Distinct silhouette and livery for each searchable storage family.
for name, enamel in [("med_cart",paper),("relay_case",olive),("records_bin",steel)]:
    for x in [-.35,.35]:
        for z in [-.24,.24]:
            cylinder(ink,x,.056,z,.046,.11)
    box(enamel,0,.49,0,.889,.812,.65,.024)
    box(trim,0,.927,0,.911,.06,.679)
    box(steel,0,.123,0,.903,.058,.67)
    for i in range(3):
        y=.266+.241*i
        box(ink,0,y,-.324,.812,.227,.016)
        box(enamel,0,y,-.34,.791,.205,.025)
        box(trim,0,y+.045,-.37,.233,.028,.041)
        box(ink,.26,y,-.36,.118,.074,.013)
        box(paper,.26,y,-.37,.099,.054,.01)
        for x in [-.362,.362]:
            box(trim,x,y,-.356,.013,.013,.012)
    if name == "med_cart":
        for w,h in [(.119,.036),(.036,.119)]:
            box(red,-.257,.735,-.36,w,h,.015)
        for x in [-.443,.443]:
            box(red,x,.6,0,.017,.06,.64)
    if name == "relay_case":
        for i in range(6):
            box(gold,-.34+i*.034,.494,-.361,.016,.14,.012,yaw=.08)
        for x in [-.45,.45]:
            for i in range(6):
                box(ink,x,.49+i*.052,0,.02,.014,.44)
    if name == "records_bin":
        for i in range(3):
            box(gold,-.26,.266+i*.241,-.361,.14,.057,.01)
    export(name)
