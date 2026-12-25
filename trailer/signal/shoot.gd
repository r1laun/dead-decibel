extends Node3D
# Camera negatives. All timings are frame indices at 30fps.
const PROOF=[0,13,30,32,46,51,56,67,73,79,81,82,83,86,92,104,112,118,129,138,148,163,167,169,171,178,186,191,199,200,201,217,237,243,252,270,284,294,308,316,318,331,346,347,357,358,369,377,381,385,389,396,408,414,417,426,431,435,442,446,451,452,460,470,478,500,503,504,505]
var scene=SubViewport.new()
var stage=Node3D.new()
var cam=Camera3D.new()
var lamp=SpotLight3D.new()
var key=OmniLight3D.new()
var edge=OmniLight3D.new()
var spill=OmniLight3D.new()
var hall
var tunnel=Node3D.new()
var tubes=[]
var green=Color(.78,.92,.32)
var sodium=Color(1,.58,.28)
var ice=Color(.36,1.,.84)
var lens=[]
var rig
var monster
var player
var aps={}
var items={}
var tv
var plate
var marks=[]
var dots
var args=OS.get_cmdline_user_args()
var full="full" in args
var matte="matte" in args
var prefix="m" if matte else ("d" if full else "p")

func paint(tint,tex="",tiling=Vector3.ONE,em=0.):
    var m=StandardMaterial3D.new()
    m.albedo_color=tint
    m.roughness=.89
    if tex!="":
        m.albedo_texture=load("res://assets/textures/"+tex+".png")
        m.uv1_scale=tiling
        m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
    if em>0.:
        m.emission_enabled=true
        m.emission=tint
        m.emission_energy_multiplier=em
    return m

func box(parent,pos,size,m):
    return FloorGenerator._add_visual_box(parent,size,pos,m)

func corridor():
    stage.add_child(tunnel)
    var wall=paint(Color(.61,.64,.44),"concrete_wall",Vector3(2.,1.,1.))
    var lower=paint(Color(.61,.091,.044),"concrete_wall",Vector3(1.91,.67,1))
    var top=paint(Color(.68,.64,.51),"ceiling_concrete",Vector3(1.6,2.,1.))
    var deck=paint(Color(.44,.41,.31),"tile_floor",Vector3(1.,1.95,1.))
    var rail=paint(Color(.32,.24,.14),"rusted_metal")
    var tar=paint(Color(.054,.047,.039))
    var bulb=paint(Color(.76,.96,.18),"",Vector3.ONE,1.11)
    for j in range(8):
        var z=3.-4.*j
        box(tunnel,Vector3(0,-.11,z),Vector3(3.4,.22,4.),deck)
        box(tunnel,Vector3(0,3.47,z),Vector3(3.4,.18,4.),top)
        for side in [-1,1]:
            box(tunnel,Vector3(side*1.7,2.31,z),Vector3(.16,2.16,4.),wall)
            box(tunnel,Vector3(side*1.7,.62,z),Vector3(.17,1.24,4.),lower)
            box(tunnel,Vector3(side*1.6,.085,z),Vector3(.055,.17,4.),rail)
            box(tunnel,Vector3(side*1.60,1.67,z-.96),Vector3(.083,3.34,.062),rail)
        box(tunnel,Vector3(0,.001,z),Vector3(.19,.007,4.),rail)
        for k in range(24):
            box(tunnel,Vector3(0,.006,z-2+k/6.),Vector3(.131,.006,.092),tar)
        # Fluorescent cages and utility ribs repeat down to the vanishing point.
        box(tunnel,Vector3(1.558,2.90,z-1.58),Vector3(.14,.255,.96),tar)
        var b=box(tunnel,Vector3(1.48,2.90,z-1.58),Vector3(.049,.143,.847),bulb)
        tubes.append(b)
        for k in [-1,1]:
            box(tunnel,Vector3(1.451,2.90,z-1.58+.34*k),Vector3(.021,.20,.023),rail)
        var l=OmniLight3D.new()
        tunnel.add_child(l)
        l.position=Vector3(1.16,2.84,z-1.58)
        l.light_color=Color(.91,.975,.36)
        l.light_energy=1.03
        l.omni_range=4.52
        tubes.append(l)
        box(tunnel,Vector3(.71,3.32,z-1.58),Vector3(1.7,.074,.093),rail)
        if j%2==1:
            FloorGenerator._add_wall_vent_grate(tunnel,Vector3(-1.59,2.23,z),PI*.5,true)
    for x in [-.155,.0,.155]:
        FloorGenerator._add_ceiling_pipe_run(tunnel,Vector3(x,3.23,4.9),Vector3(x,3.23,-26.8),.062)
    for x in [-1.59,1.59]:
        box(tunnel,Vector3(x,1.67,-1.45),Vector3(.07,3.34,.08),rail)
    FloorGenerator._add_wall_poster(tunnel,Vector3(1.588,1.931,-2.43),-PI*.5,"poster_acoustic",Vector2(.74,.98),-.02)
    FloorGenerator._add_wall_poster(tunnel,Vector3(-1.588,1.96,.24),PI*.5,"poster_biohazard",Vector2(.8,1.05),.03)
    box(tunnel,Vector3(0,1.7,-26.85),Vector3(3.5,3.41,.12),rail)

func setup_props():
    for name_ in ["prop_vent_hatch","locker_metal","item_flare","item_key","item_screwdriver","prop_holding_cage","prop_pa_intercom","prop_lab_bench","prop_gurney","prop_computer_terminal","prop_pipes"]:
        var model=AssetLibrary.get_model_scene(name_).instantiate()
        stage.add_child(model)
        items[name_]=model
    # Use the game's monitor, with the desk removed and its dials exposed.
    tv=AssetLibrary.get_model_scene("prop_computer_terminal").instantiate()
    stage.add_child(tv)
    items["crt"]=tv
    for n in tv.find_children("*","MeshInstance3D",true,false):
        if n.name=="CRTBody": n.material_override=paint(Color(.45,.48,.43),"rusted_metal")
        elif n.name=="CRTScreen": n.material_override=paint(ice,"",Vector3.ONE,.73)
        else: n.hide()
    var body=paint(Color(.33,.38,.35),"rusted_metal")
    var dark=paint(Color(.04,.057,.051))
    var knob=paint(Color(.52,.6,.5))
    box(tv,Vector3(-.454,.99,.06),Vector3(.149,.4,.438),body)
    box(tv,Vector3(-.451,.99,-.163),Vector3(.124,.36,.014),dark)
    for k in range(7):
        box(tv,Vector3(-.45,1.147-.021*k,-.177),Vector3(.11,.009,.011),knob)
    for y in [.878,.967]:
        var dial=MeshInstance3D.new()
        tv.add_child(dial)
        dial.mesh=CylinderMesh.new()
        dial.mesh.top_radius=.033
        dial.mesh.bottom_radius=.033
        dial.mesh.height=.031
        dial.mesh.radial_segments=10
        dial.position=Vector3(-.451,y,-.184)
        dial.rotation.x=PI*.5
        dial.material_override=knob
        box(tv,Vector3(-.451,y,-.201),Vector3(.036,.009,.015),dark)
    plate=Node3D.new()
    stage.add_child(plate)
    items["warning"]=plate
    box(plate,Vector3.ZERO,Vector3(1.085,.046,.866),paint(Color(.47,.32,.18),"rusted_metal"))
    var vent=items["prop_vent_hatch"]
    # Seat the angled slats inside the frame rather than rotating about the world origin.
    var cover=vent.find_child("GrateCover",true,false)
    cover.position.z=.017
    for slat in cover.get_children():
        var center=slat.mesh.get_aabb().get_center()
        slat.position=center-slat.basis*center
        slat.scale.x=1.063
    box(vent,Vector3(0,.53,-.048),Vector3(1.12,.94,.015),dark)
    for x in [-.186,.186]:
        box(vent,Vector3(x,.53,.04),Vector3(.034,.93,.033),paint(Color(.34,.26,.17),"rusted_metal"))

func _ready():
    scene.size=Vector2i(1920,1920) if full else Vector2i(540,540)
    scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    scene.own_world_3d=true
    scene.msaa_3d=Viewport.MSAA_4X if full else Viewport.MSAA_2X
    add_child(scene)
    scene.add_child(stage)
    hall=FloorGenerator.build_menu_diorama(stage)
    hall.stalker.hide()
    for n in hall.root.find_children("*","Light3D",true,false):n.light_energy*=.11
    corridor()
    setup_props()
    stage.add_child(cam)
    cam.current=true
    cam.environment=FloorGenerator.make_horror_environment(.21)
    cam.environment.ambient_light_color=Color(.46,.51,.29)
    cam.environment.fog_light_color=Color(.02,.024,.007)
    cam.add_child(lamp)
    lamp.spot_range=14
    lamp.spot_angle=42
    lamp.spot_angle_attenuation=1.25
    lamp.shadow_enabled=true
    lamp.shadow_bias=.011
    for n in [key,edge,spill]:stage.add_child(n)
    key.shadow_enabled=true
    key.shadow_bias=.012
    monster=AssetLibrary.instantiate_model("monster_stalker")
    player=AssetLibrary.instantiate_model("robot_suit")
    for a in [monster,player]:
        stage.add_child(a)
        var ap=AssetLibrary.find_animation_player(a)
        aps[a]=ap
        ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    monster.scale=Vector3.ONE*1.06
    rig=monster.find_children("*","Skeleton3D",true,false)[0]
    for n in monster.find_children("*","MeshInstance3D",true,false):
        for j in n.mesh.get_surface_count():
            var mat=n.mesh.surface_get_material(j)
            if mat and mat.resource_name.to_lower().contains("visor"):
                var cp=mat.duplicate()
                cp.emission_enabled=true
                n.set_surface_override_material(j,cp)
                lens.append(cp)
    if matte:
        # Separate the metal silhouette and lit optical sensor for the corridor pass.
        cam.environment.fog_enabled=false
        cam.environment.background_color=Color.BLACK
        for n in monster.find_children("*","MeshInstance3D",true,false):
            for j in n.mesh.get_surface_count():
                var mat=n.mesh.surface_get_material(j)
                var cp=StandardMaterial3D.new()
                cp.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
                cp.albedo_color=Color.GREEN if mat and mat.resource_name.to_lower().contains("visor") else Color.RED
                n.set_surface_override_material(j,cp)
    await get_tree().process_frame
    get_window().title="Dead Decibel • Signal"
    var frames=range(506) if full else PROOF
    if matte:frames=range(83)+[504,505]
    if args.size()>2:
        frames=[]
        for number in args.slice(2):frames.append(int(number))
    dots=FileAccess.open(args[0]+"/"+prefix+".csv",FileAccess.WRITE)
    var count=0
    for i in [frames[0],frames[0]]+frames:
        pose(i)
        if matte:tunnel.hide()
        await get_tree().process_frame
        RenderingServer.force_draw(false,1./30)
        count+=1
        if count<3:continue
        var line=str(i)
        for p in marks:
            var xy=cam.unproject_position(p)/Vector2(scene.size)
            line+=",%.7f,%.7f"%[xy.x,xy.y]
        dots.store_line(line)
        var out=args[0]+"/"+prefix+"%03d.png"%i
        scene.get_texture().get_image().save_png(out)
        if count%30==3:print("Frame ",i)
    dots.close()
    get_tree().quit()

func actor(a,x,z,yaw,act,t,tilt=0.):
    a.show()
    a.position=Vector3(x,0,z)
    a.rotation.y=yaw
    var ap=aps[a]
    ap.play(act)
    ap.seek(fposmod(t,ap.current_animation_length),true)
    ap.advance(0.)
    if a==monster and tilt!=0.:
        var bone=rig.find_bone("Head")
        rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone)*Quaternion(Vector3.FORWARD,tilt))

# A slow walk for the film only. Rotations are measured from bind in rig space.
# Each loaded sole stays at the same world point until the trailing foot lifts.
func orient(name_,basis):
    var index=rig.find_bone(name_)
    var parent=rig.get_bone_parent(index)
    var local=rig.get_bone_global_pose(parent).basis.inverse()*basis*rig.get_bone_global_rest(index).basis
    rig.set_bone_pose_rotation(index,local.orthonormalized().get_rotation_quaternion())

func rot(pitch,bank=0.,yaw=0.):
    return Basis(Vector3.UP,deg_to_rad(yaw))*Basis(Vector3.BACK,deg_to_rad(-bank))*Basis(Vector3.RIGHT,deg_to_rad(pitch))

func at(name_):
    return rig.get_bone_global_pose(rig.find_bone(name_)).origin

func rest(name_):
    return rig.get_bone_global_rest(rig.find_bone(name_)).origin

func leg(side,s,cycle,stride):
    # The two legs overlap their support phases. The damaged boot barely clears the tile.
    var phase=fposmod(cycle-(.528 if side<0 else 0.),1.)
    var planted=.566 if side>0 else .514
    var u=clampf((phase-planted)/(1.-planted),0.,1.)
    var lift=pow(sin(PI*u),2.)
    var toe=-6.5*sin(TAU*u)*lift
    var forward=stride*(planted*.5-phase+u*u*(3-2*u))
    var height=.105+(.078 if side>0 else .039)*lift+(.13 if toe>0 else .26)*absf(sin(deg_to_rad(toe)))
    var ankle=Vector3(side*(.197+.012*lift),height,-forward)
    var hip=at("Thigh"+s)
    var up=rest("Shin"+s)-rest("Thigh"+s)
    var low=rest("Foot"+s)-rest("Shin"+s)
    var length=hip.distance_to(ankle)
    var axis=(ankle-hip)/length
    var bend=Vector3(.12*side,0.,-1.).slide(axis).normalized()
    var along=(up.length_squared()+length*length-low.length_squared())/(2.*length)
    var knee=hip+axis*along+bend*sqrt(maxf(.0,up.length_squared()-along*along))
    orient("Thigh"+s,Basis(Quaternion(up.normalized(),(knee-hip).normalized())))
    orient("Shin"+s,Basis(Quaternion(low.normalized(),(ankle-knee).normalized())))
    orient("Foot"+s,rot(toe,0.,-side*4.))
    if OS.has_environment("DD_CHECK_FEET") and phase<planted:
        var loc=rig.to_global(at("Foot"+s))
        print("PLANT %.4f %s %.6f %.6f %.6f"%[cycle,s,loc.x,loc.y,loc.z])
    if at("Foot"+s).distance_to(ankle)>.001:
        push_warning("Unreachable foot contact at cycle "+str(cycle))

func track(origin,yaw,travel,phase,stride=1.29,look=0.,reach=0.):
    var cycle=travel/(stride*1.06)+phase
    var p=TAU*cycle
    var sway=sin(p+.12)
    var press=pow(maxf(0.,cos(2.*p-.55)),3.)
    var turn=5.1*cos(p-.18)
    var lean=26.+1.5*press+6.*reach
    monster.show()
    monster.position=origin+Vector3.FORWARD.rotated(Vector3.UP,yaw)*travel
    monster.rotation.y=yaw
    aps[monster].stop()
    rig.reset_bone_poses()
    var root=rig.find_bone("Pelvis")
    var offset=Vector3(.031*sway,-.112-.021*press-.008*cos(2.*p)-.024*reach,.012)
    var parent=rig.get_bone_global_rest(rig.get_bone_parent(root)).basis
    rig.set_bone_pose_position(root,rig.get_bone_rest(root).origin+parent.inverse()*offset)
    orient("Pelvis",rot(-4.,.8*sway,turn))
    orient("SpineLow",rot(-lean*.5,-1.1,-turn*.37))
    orient("SpineMid",rot(-lean*.87,-2.+1.4*sway,-turn*.81))
    orient("SpineUpper",rot(-lean,-3.+1.25*sway,-turn))
    orient("Neck",rot(-19.-2.*reach,-2.,.46*look))
    orient("Head",rot(-10.-.61*press-3.*reach,-4.5+.82*sin(p-.74),look))
    orient("Jaw",rot(-15.-1.7*press,-4.5+.82*sin(p-.74),look))
    for side in [-1.,1.]:
        var s=".L" if side<0 else ".R"
        leg(side,s,cycle,stride)
        var pull=-side*cos(p-.48)
        var raised=1. if side>0 else 0.
        var tension=raised*reach
        orient("Shoulder"+s,rot(-lean,-2.-5.*raised,-turn))
        orient("UpperArm"+s,rot(-7.+6.*pull+12.*tension,-side*4.5,0.))
        orient("Forearm"+s,rot(-7.+21.*raised+7.*pull+24.*tension,side*1.5,side*6.))
        var wrist=rot(-22.+13.*raised+6.*pull+15.*tension,side*3.,side*12.)
        orient("Hand"+s,wrist)
        for k in range(3):
            orient("Hook"+str(k)+s,wrist*rot(-6.-9.*raised+4.*tension+1.7*k,side*(4.-2*k)))
        orient("Thumb"+s,wrist*rot(11.,-side*5.))
        var drag=-7.*side*sin(p-.54)
        orient("Chain0"+s,rot(drag+5.,-side*8.))
        orient("Chain1"+s,rot(drag*1.3+3.,-side*8.))
    for vine in ["VineA","VineB","VineC"]:
        var v=rest(vine+"2")-rest(vine+"1")
        var y=rest(vine+"2").y+.012-at(vine+"1").y
        var dest=Vector3(v.x,y,sqrt(maxf(.0,v.length_squared()-v.x*v.x-y*y)))
        orient(vine+"1",Basis(Quaternion(v.normalized(),dest.normalized())))
        orient(vine+"2",rot(.1,0.,2.1*sin(p-.41)))
        orient(vine+"3",rot(.1,0.,6.*sin(p-1.47)))

func eye(v):
    for m in lens:
        m.albedo_color=Color(.6,.95,.82)*v+Color(.012,.01,.008)
        m.emission=Color(.39,.98,.81)
        m.emission_energy_multiplier=3.7*v

func prop(id,pos,yaw=0.,s=1.):
    var a=items[id]
    a.show()
    a.position=pos
    a.rotation=Vector3(0,yaw,0)
    a.scale=Vector3.ONE*s
    return a

func shot(pos,aim,f,roll=0.,fill=0.,col=Color(.85,.92,.5)):
    cam.position=pos
    cam.look_at(aim)
    cam.rotate_object_local(Vector3.FORWARD,roll)
    cam.fov=f
    lamp.light_energy=fill
    lamp.light_color=col

func light(n,p,e,c,r=5.):
    n.position=p
    n.light_color=c
    n.light_energy=e
    n.omni_range=r

func corners(node,x0,y0,x1,y1,z):
    for p in [Vector3(x0,y0,z),Vector3(x1,y0,z),Vector3(x1,y1,z),Vector3(x0,y1,z)]:
        marks.append(node.to_global(p))

func floor_rect(node,w,d,y):
    for p in [Vector3(-w,y,-d),Vector3(w,y,-d),Vector3(w,y,d),Vector3(-w,y,d)]:
        marks.append(node.to_global(p))

func pose(i):
    marks=[]
    player.hide()
    monster.hide()
    for a in items.values():a.hide()
    for n in [key,edge,spill]:n.light_energy=0.
    lamp.spot_angle=44
    tunnel.visible=i<138 or (i>=147 and i<189) or i>=478
    hall.root.visible=not tunnel.visible
    cam.environment.fog_density=.053
    cam.environment.ambient_light_energy=.21
    for l in tubes:l.visible=true
    eye(1.)
    var t=i/30.
    if i<83 or i>=478:
        var power=i not in [30,31,40,41,43,44,48,49,55,62,68,69,81,82]
        for l in tubes:l.visible=power
        cam.environment.fog_density=.082
        cam.environment.ambient_light_energy=.26 if power else .052
        var pan=smoothstep(76.,84.,i) if i<83 else 0.
        shot(Vector3(.035,.85,3.52),Vector3(.17+pan*.32,1.57+.63*smoothstep(55.,82.,i) if i<83 else 1.57,-.06),73,.075+.068*pan, .049 if power else 0.)
        if i<83:
            # The hidden cuts happen only while the lamps are off, on the noise hits.
            var depth=-6.51
            if i>=31:depth=-4.21
            if i>=41:depth=-3.4
            if i>=49:depth=-2.52
            if i>=56:depth=-1.91
            if i>=63:depth=-1.48
            if i>=69:depth=-1.03
            var walk=i*.0337
            var reach=smoothstep(64.,82.,i)
            track(Vector3(.146,0.,depth),PI,walk,.038,1.31,1.4+1.7*reach,reach)
            var z=monster.position.z
            eye(.73 if i<31 else 1.7)
            light(key,Vector3(-.69,2.45,z+1.02),3.96 if power else .088,Color(.92,.92,.51) if i<50 else Color(1,.44,.2),2.1)
            light(edge,Vector3(.64,1.68,z-.78),4.1 if power else .37,ice,2.61)
            light(spill,Vector3(.0,1.87,z+.9),.33 if power else .065,ice,1.28)
        else:
            if i<504:
                actor(monster,.14,-11.,PI,"Idle",.87)
                eye(.55 if i<499 else 0.)
            var k=smoothstep(498.,504.,i)
            light(key,Vector3(-.81,2.09,-.76),k*6.7,ice,3.25)
            if i>=504:
                actor(monster,.02,1.33+(i-504)*.19,PI,"Attack",.225+.108*(i-504),-.21)
                shot(Vector3(.035,1.47,3.52),Vector3(.04,1.83,1.34),61,.07,.29,ice)
                light(edge,Vector3(.71,2.17,3.),1.4,ice,2.9)
    elif i<112:
        var j=clampf((i-83.)/3.,0.,1.)
        var u=(i-86)/26.
        for l in tubes:l.visible=false
        cam.environment.ambient_light_energy=.066
        prop("crt",Vector3(-.025,-.79,.12),PI+.19)
        corners(tv,.03,1.14,-.33,.86,-.171)
        shot(Vector3(-.041,.126,1.11-.026*u),Vector3(.082,.371,.12),57,.264+.49*(1.-j),.007)
        light(key,Vector3(.114,.154,.49),.43+.058*sin(74*t),ice,1.09)
        light(edge,Vector3(-.98,1.31,-2.),.25,green,4.1)
    elif i<118:
        for l in tubes:l.visible=false
        shot(Vector3(-.57,1.37,-.92),Vector3(1.6,2.15,-2.52),64,-.05,.095)
        light(edge,Vector3(1.02,2.88,-1.98),.13,green,3.1)
    elif i<138 or (i>=147 and i<189):
        for l in tubes:l.visible=false
        var u=(i-118)/20.
        var near=smoothstep(147.,162.,i)
        var turn=smoothstep(165.,172.,i)
        var v=prop("prop_vent_hatch",Vector3(-.061,.074,.56),0.,.96)
        v.rotation.x=-PI*.5
        if i<138:
            shot(Vector3(.62-.42*u,1.55,.89+.67*sin(2.9*u)),Vector3(-.12,.05,-.36+.58*sin(3*u)),66,.047*cos(5*u),.32,sodium)
        else:
            var e=smoothstep(147.,155.,i)
            var m=smoothstep(171.,184.,i)
            shot(Vector3(.68-.11*near,1.46-.185*e+.084*m,.79-.12*near),Vector3(-.082+.09*e,.057,.118),61.+9.*e-8.*near+.6*sin(t*16),.047+.04*cos(16*t),.46,sodium)
            if i<=164:
                corners(v,-.616,1.066,.616,-.006,.061)
            if i>=165:
                var lift=.084+.52*sin(PI*turn)
                var mid=Vector3(-.061,lift,.051)
                if i<=168:
                    v.rotation.x=-PI*.5+PI*turn
                    v.position=mid-v.basis*Vector3(0,.53,0)
                else:
                    v.hide()
                    prop("warning",mid)
                    plate.rotation.x=-PI*(1.-turn)
                    if i>=170:floor_rect(plate,.525,.415,.024)
        light(key,Vector3(-.19,1.83,.83),1.84,Color(.97,.69,.41),4.8)
        light(edge,Vector3(-1.07,.9,-.81),.83,sodium,2.77)
    else:
        shots(i,t)

func shots(i,t):
    var sway=sin(t*5.4)
    if i<147 or (i>=318 and i<347) or (i>=452 and i<478):
        # Surgical ward from three angles, seen again after the locker opens.
        var u=(i-318)/29.
        var cell=prop("prop_holding_cage",Vector3(-.18 if i<147 or i>=460 else -2.34,0,.0),PI)
        cell.find_child("CageDoorPivot",true,false).rotation.y=-1.17
        prop("prop_lab_bench",Vector3(1.67,0,-3.64),-PI*.5)
        prop("prop_computer_terminal",Vector3(-.43,0,-5.31),PI-.33)
        prop("prop_gurney",Vector3(.91,0,-7.06),-.52)
        light(key,Vector3(.19,3.12,-2.64),4.22,green,5.62)
        light(edge,Vector3(-.76,2.42,-6.34),3.64,Color(.58,.83,.12),4.68)
        light(spill,Vector3(1.32,2.21,.19),1.7,Color(.82,.98,.43),3.6)
        if i<147:
            actor(monster,.18,-2.57,PI+.51,"Idle",.92)
            shot(Vector3(.04,.52,4.87),Vector3(.07,1.49,-1.31),51.,0.,0.)
            cam.environment.ambient_light_energy=.04
            key.light_energy=.31
            spill.light_energy=0.
        elif i<347:
            track(Vector3(1.05,0,-2.18),PI*.691,1.04*u,.096,1.29,15.+27.*smoothstep(.39,.83,u))
            shot(Vector3(1.38,1.12,1.77),Vector3(.21,1.4,-1.84),49,-.021,.048)
        elif i<460:
            actor(monster,.68,-3.11,PI-.33,"Alert",.07+(i-452)*.032)
            shot(Vector3(1.82,.67,-.06),Vector3(.42,1.13,-3.6),68,.019,.12)
        else:
            var v=(i-460)/18.
            track(Vector3(.27,0,-1.81),PI-.135,.657*v,.076,1.30,4.,.84*v)
            shot(Vector3(-.41,1.36,1.24),Vector3(.26,1.61,-1.07),52,.032,.047)
            light(key,Vector3(.68,2.52,-.25),2.76,green,4.43)
    elif i<201 or (i>=241 and i<252):
        # A single short player appearance and the ignition of an emergency flare.
        var u=(i-189)/12. if i<201 else 1.+(i-241)/11.
        actor(monster,.37-.37*u,-1.52+.41*u,PI,"Alert" if u<1 else "Stunned",.08+.37*u)
        prop("prop_gurney",Vector3(1.79,0,-1.21),-.22)
        shot(Vector3(-.43+.005*sway,1.42,2.4),Vector3(.13,1.54,-.92),51,-.025-.019*u,.21)
        if i<201:actor(player,-.73,-.32,.01-.33*u,"Idle",.8+u*.45)
        var f=clampf((i-198)/2.,0.,1.)
        var flare=prop("item_flare",Vector3(.126,1.16+.12*f,1.58),-.05,1.31)
        flare.rotation.z=2.48
        marks.append(flare.to_global(Vector3(.143,.03,0)))
        light(key,Vector3(-.46,2.87,.28),2.46,green)
        light(edge,Vector3(.84,2.35,-2.18),3.84,green)
        light(spill,marks[0],0. if i<199 else 9.2*f if i<=200 else 2.1+1.*sway,Color(1.,.21,.034),4.24)
    elif i<241:
        var u=(i-201)/40.
        actor(monster,.31,-.13,PI-.31+.32*smoothstep(.11,.84,u),"Listen",.31+.94*u,-.034)
        prop("prop_computer_terminal",Vector3(-.69,0,.47),.31,.98)
        prop("prop_lab_bench",Vector3(.72,-.187,.99),PI)
        prop("prop_pipes",Vector3(1.16,0,-1.28),PI)
        shot(Vector3(-.07,1.52,2.58-.034*u),Vector3(.021,1.611,.14),43,.009,.033)
        light(key,Vector3(-.38,2.32,1.18),1.02,Color(.91,.92,.47),2.43)
        light(edge,Vector3(.89,2.48,-.74),1.17,Color(.49,.59,.36),2.2)
        light(spill,Vector3(-.67,1.17,-.02),.67,ice,1.85)
    elif i<318:
        corner(i)
    elif i<358:
        var u=smoothstep(351.,358.,i)
        var flare=prop("item_flare",Vector3(-.16,.04,.61),-.39,1.47)
        for a in [-1.,1.]:
            for b in [-1.,1.]:
                for c in [-1.,1.]:marks.append(flare.to_global(Vector3(.01+.14*a,.03+.031*b,.031*c)))
        actor(monster,.24,-1.24,PI-.24,"Inspect",t)
        shot(Vector3(.11,.51,1.48-.23*u),Vector3(-.12,.29-.28*u,.58),53.,-.013+.12*u,.25)
        light(key,Vector3(.33,1.51,.31),1.84,green,2.74)
        light(edge,Vector3(-.05,2.46,-1.62),4.42,green,3.23)
    elif i<389:
        var u=(i-358)/31.
        var q=smoothstep(371.,382.,i)
        prop("prop_pipes",Vector3(-1.02,0,-.94),PI+.11,1.12)
        prop("prop_gurney",Vector3(1.61,0,-1.1),.32)
        track(Vector3(-.043,0,-.82),PI+.088,.934*u,.402,1.28,-3.,.43)
        var keyring=prop("item_key",Vector3(.2,.003,.61),.32,1.13)
        if i>=380 and i<=384:
            for pts in [Vector2(-.218,-.056),Vector2(-.121,-.056),Vector2(-.08,-.063),Vector2(-.044,-.039),Vector2(-.031,-.018),Vector2(.119,-.018),Vector2(.119,.05),Vector2(.052,.05),Vector2(.052,.018),Vector2(-.031,.018),Vector2(-.053,.05),Vector2(-.092,.064),Vector2(-.14,.044),Vector2(-.15,.012),Vector2(-.218,.012)]:
                marks.append(keyring.to_global(Vector3(pts.x,.023,pts.y)))
        if i>=385:
            keyring.hide()
            var hand=prop("item_key",Vector3(.45,.311,.905),.7,1.15)
            hand.rotation.z=-.64
        shot(Vector3(-.029+.31*q,.43+.33*q,1.89-.68*q),Vector3(.13,.932-.921*q,.51),57,-.047+.146*q,.16,sodium)
        light(key,Vector3(-.56,2.31,.63),3.14,sodium,3.95)
        light(edge,Vector3(.44,1.06,-1.42),3.21,Color(1,.24,.075),4.5)
    elif i>=396 and i<407:
        # Real quarantine placard from the game's laboratory corridor.
        shot(Vector3(1.45,2.04,-1.10),Vector3(2.5,2.14,-.65),48,.31,.49,sodium)
        light(key,Vector3(1.62,2.17,-.7),.63,Color(1,.32,.13),3.2)
    else:
        var u=smoothstep(407.,418.,i)
        var q=smoothstep(424.,434.,i)
        var r=smoothstep(440.,451.,i)
        prop("prop_pipes",Vector3(-1.75,0,-1.31),PI)
        var locker=prop("locker_metal",Vector3(.0,0,0),PI,1.20)
        locker.find_child("DoorPivot",true,false).rotation.y=1.73*q
        var remote=i<396
        actor(monster,.119-.12*q,-.34+.27*q,PI-.22+.11*q,"Echolocate" if i<440 else "Attack",.54+.037*(i-407) if i<440 else .1+r*.25,-.17+.43*r)
        if remote:
            shot(Vector3(-1.31,1.08,4.11-.11*(i-389)),Vector3(.37,1.15,.24),51.,-.025,.0)
        else:
            shot(Vector3(-1.02+.97*u-.22*r,1.67+.072*u+.12*q,3.53-1.68*u-.115*q-.147*r),Vector3(.04,1.09+.806*u-.087*q,.13),54.-9*u+6*q+11*r,-.137+.143*u+.12*r,.12,ice)
        if i>=416 and i<428:corners(locker.find_child("DoorPivot",true,false),.826,1.84,.034,1.34,-.022)
        light(key,Vector3(-.92+.72*u,2.38,1.43),.89+u*.63+1.92*r,ice.lerp(green,r),3.04)
        light(edge,Vector3(.79,1.03,1.18),.81+u*.9,Color(.26,.73,1.),2.54)
        light(spill,Vector3(-.1,2.16,.43),.04+q*.21+r*.8,green,1.58)

func corner(i):
    var u=(i-252)/43.
    var back=i>=294
    var near=i>=308
    prop("prop_pipes",Vector3(1.58,0,-.88),PI)
    prop("locker_metal",Vector3(1.39,0,.74),PI-.24,1.2)
    if not near:
        actor(monster,.59-.118*u,-.19+.19*u,PI-.51+.11*u,"Inspect",.18+.89*u,.127*sin(u*3.))
        shot(Vector3(-.81 if back else -.57,1.45,3.73 if back else 2.12),Vector3(-.33 if back else -.11,1.56,-.48),57 if back else 51,.031,.078)
        light(key,Vector3(-.16,2.44,.87),1.88,green,3.47)
        light(edge,Vector3(.69,2.25,-1.33),2.01,Color(.72,1.,.32),3.02)
        light(spill,Vector3(-.44,2.67,-4.96),1.68,green,5.32)
    else:
        var v=(i-308)/10.
        actor(monster,0,0,PI+.11-.26*v,"Alert",.03+.21*v,.13-.24*v)
        shot(Vector3(.03,2.02,1.29-.089*v),Vector3(.105,1.973,.27),36.-1.9*v,-.07+.122*v,.022)
        light(key,Vector3(-.51,2.31,.57),1.32,green,1.8)
        light(edge,Vector3(.39,1.54,.65),.35,Color(.51,.94,.18),1.6)
