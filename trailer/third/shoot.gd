extends Node3D
# Original portrait takes for the second half of the "third game" cut.
const PROOF=[157,166,171,172,179,187,188,196,202,203,210,217,218,222,232,233,240,248,249,256,263,264,272,279,280,288,294,295,303,310,311,318,325,326,332,340,355,357,359,362,365,367,370]
var chair
var bed
var cloth
var scene=SubViewport.new()
var stage=Node3D.new()
var cam=Camera3D.new()
var lamp=SpotLight3D.new()
var key=OmniLight3D.new()
var edge=OmniLight3D.new()
var violet=OmniLight3D.new()
var top=SpotLight3D.new()
var cast=[]
var players=[]
var hall
var locker
var gate
var irises=[]
var left
var right
var args=OS.get_cmdline_user_args()
var full="full" in args
func _ready():
    scene.size=Vector2i(1440,1920) if full else Vector2i(450,600)
    scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    scene.own_world_3d=true
    scene.msaa_3d=Viewport.MSAA_4X
    add_child(scene)
    scene.add_child(stage)
    hall=FloorGenerator.build_menu_diorama(stage)
    hall.stalker.hide()
    for n in hall.root.find_children("*","Light3D",true,false):
        n.light_energy*=.031
    stage.add_child(cam)
    cam.current=true
    cam.environment=FloorGenerator.make_horror_environment(.1)
    cam.environment.ambient_light_color=Color(.23,.33,.34)
    cam.environment.fog_light_color=Color(.009,.014,.014)
    cam.environment.fog_density=.08
    cam.add_child(lamp)
    lamp.spot_range=14
    lamp.spot_angle=39
    lamp.spot_angle_attenuation=1.25
    lamp.shadow_enabled=true
    lamp.shadow_bias=.009
    for n in [key,edge,violet,top]:stage.add_child(n)
    for n in [key,top]:
        n.shadow_enabled=true
        n.shadow_bias=.014
    top.spot_range=6.
    top.spot_angle=25
    top.spot_angle_attenuation=1.
    for m in ["robot_lab","robot_schoolgirl","robot_suit","robot_casual","monster_stalker"]:
        var a=AssetLibrary.instantiate_model(m)
        stage.add_child(a)
        cast.append(a)
        var ap=AssetLibrary.find_animation_player(a)
        players.append(ap)
        ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    cast[4].scale=Vector3.ONE*1.06
    for n in cast[4].find_children("*","MeshInstance3D",true,false):
        for j in n.mesh.get_surface_count():
            var mat=n.mesh.surface_get_material(j)
            if mat and mat.resource_name.to_lower().contains("visor"):
                var cp=mat.duplicate()
                cp.emission_enabled=true
                n.set_surface_override_material(j,cp)
                irises.append(cp)
    print("Lens material count ",irises.size())
    chair=AssetLibrary.instantiate_model("prop_wheelchair")
    bed=AssetLibrary.instantiate_model("prop_gurney")
    cloth=AssetLibrary.instantiate_model("prop_medical_curtain")
    for a in [chair,bed,cloth]:stage.add_child(a)
    locker=AssetLibrary.instantiate_model("locker_metal")
    stage.add_child(locker)
    locker.rotation.y=PI+.19
    gate=AssetLibrary.instantiate_model("exit_airlock")
    stage.add_child(gate)
    gate.rotation.y=PI
    for n in ["LockCable","LockPlanks","LockPadlock","StatusGreen"]:
        gate.find_child(n,true,false).hide()
    left=gate.find_child("DoorLeft",true,false)
    right=gate.find_child("DoorRight",true,false)
    await get_tree().process_frame
    get_window().title="Dead Decibel • Third game"
    var frames=range(157,341)+range(355,371) if full else PROOF
    if args.size()>2:
        frames=[]
        for number in args.slice(2):frames.append(int(number))
    var num=0
    for i in [frames[0],frames[0]]+frames:
        pose(i)
        await get_tree().process_frame
        RenderingServer.force_draw(false,1./30)
        num+=1
        if num<3:continue
        var fname=args[0]+"/"+("d" if full else "p")+"%03d"%i
        scene.get_texture().get_image().save_png(fname+".png")
        if num%30==3:print("Frame ",i)
    get_tree().quit()

func actor(i,x,z,yaw=PI,action="Idle",t=0.):
    var a=cast[i]
    a.show()
    a.position=Vector3(x,0,z)
    a.rotation.y=yaw
    var ap=players[i]
    ap.play(action)
    ap.seek(fposmod(t,ap.current_animation_length),true)
    ap.advance(0.)

func shot(pos,aim,f,fill=0.,col=Color.WHITE,roll=0.):
    cam.position=pos
    cam.look_at(aim)
    cam.rotate_object_local(Vector3.FORWARD,roll)
    cam.fov=f
    lamp.light_energy=fill
    lamp.light_color=col

func light(n,p,e,c=Color.WHITE,r=5.):
    n.position=p
    n.light_color=c
    n.light_energy=e
    n.omni_range=r

func cone(p,aim,angle,col,energy):
    top.position=p
    top.look_at(aim)
    top.spot_range=6.8
    top.spot_angle=angle
    top.light_color=col
    top.light_energy=energy

func pose(i):
    for n in cast:n.hide()
    for n in [key,edge,violet,top]:n.light_energy=0.
    lamp.spot_angle=39
    hall.root.visible=i<311
    gate.visible=i>=249 and i<280
    locker.visible=i>=188 and i<218
    chair.visible=i<188 or (i>=280 and i<311)
    bed.visible=i>=218 and i<249
    cloth.visible=(i>=188 and i<218) or (i>=280 and i<311)
    var cold=Color(.54,.89,.91)
    var white=Color(.87,1,.88)
    var red=Color(1,.07,.023)
    var t=i/30.
    var lens=0. if (i<172 or (i>=188 and i<201) or (i>=311 and i<326)) else 1.
    for mat in irises:
        mat.albedo_color=Color(.66,1,.83)*lens+Color(.001,.002,.002,1.)
        mat.emission=Color(.66,1,.81)
        mat.emission_energy_multiplier=5.6*lens
    if i<188:
        # Same floor, same lens. The subject advances only across a loss of sync.
        var u=(i-157)/31.
        var close=i>=172
        chair.position=Vector3(-.95,0,-.24)
        chair.rotation.y=PI+.41
        var z=-4.26 if not close else -.6
        actor(4,.112,z,PI-.136,"Idle" if not close else "Alert",1.79+.28*u if not close else .058+.19*(u-.48))
        shot(Vector3(-.22+.044*u,1.11,2.83-.26*u),Vector3(.07,1.42,-2.4),49,.052,cold,.051-.013*u)
        light(key,Vector3(-.62,2.86,z-1.55),9.6,red,5.63)
        light(edge,Vector3(.61,1.1,-6.21),8.13,red,5.96)
        light(violet,Vector3(.79,2.26,z+.78),.9 if close else .23,Color(.52,.79,.99),2.45)
    elif i<218:
        # Almost no motion until the head snaps round the steel edge.
        var u=(i-188)/30.
        var q=smoothstep(.4,.64,u)
        locker.position=Vector3(-.738,0,.54)
        locker.scale=Vector3.ONE*1.29
        cloth.position=Vector3(1.17,0,-1.61)
        cloth.rotation.y=-.35
        actor(4,.14+.11*q,-.29,PI-.32,"Listen",.42+.54*u)
        shot(Vector3(.054+.102*u,1.976,1.867-.29*u-.116*q),Vector3(.11,1.614+.052*q,.16),42-.88*q,.051,cold,-.06-.033*u)
        light(key,Vector3(-.04,2.61,.72),1.31,cold,2.02)
        light(edge,Vector3(.93,2.42,-.53),2.89,Color(.48,.68,.56),2.74)
        light(violet,Vector3(1.,.77,-1.15),1.54,red,2.14)
    elif i<249:
        # On a gurney. The same overhead source disappears behind the shoulder.
        var u=(i-218)/31.
        var close=i>=233
        bed.position=Vector3(0.,0,1.73)
        actor(4,-.072,.022,PI+.11,"Inspect",.088+u*.89)
        var dist=1.608 if close else 2.56
        shot(Vector3(.05+.069*u,.983,dist-.12*u),Vector3(.00,(1.482+.064*u) if close else 1.51-.25*u,.36),62 if close else 51,.048,white,.202-.22*u)
        cone(Vector3(-.386,3.23,1.031),Vector3(.13,1.42,.36),28,white,9.71)
        light(edge,Vector3(.16,2.27,-.69),4.52,Color(.88,.94,.42),2.88)
        light(violet,Vector3(-.38,.82,1.29),.29,Color(.76,.87,.45),1.83)
    elif i<280:
        var u=(i-249)/31.
        var close=i>=264
        gate.position=Vector3(0,0,-.18)
        var d=.009+.154*smoothstep(.2,.8,u)
        left.position.x=-d
        right.position.x=d
        actor(4,-.065,-1.07+.12*u,PI-.09,"Alert",.054+.172*u)
        if not close:
            shot(Vector3(-.17+.14*u,1.17,3.36-.35*u),Vector3(0,1.44,0),52,.91,cold,.032)
            lamp.spot_angle=26
        else:
            shot(Vector3(-.079+.12*u,1.93,.944-.21*u),Vector3(.01,1.802,-.12),47,.18,cold,.039)
        light(key,Vector3(.43,2.28,-.39),1.41,Color(1,.13,.07),1.67)
        light(edge,Vector3(-1.44,1.36,.74),.88,cold,3.25)
        light(violet,Vector3(.51,1.93,-1.24),3.2,red,2.2)
    elif i<311:
        # Repeated security camera angle. Empty until the next recorded field.
        var u=(i-280)/31.
        chair.position=Vector3(.05,0,.45)
        chair.rotation.y=PI-.39
        cloth.position=Vector3(-1.61,0,-2.19)
        cloth.rotation.y=-.4
        if i>=295:actor(4,-.057,-.671,PI+.293,"Echolocate",.677+.49*(u-.48))
        shot(Vector3(1.21,2.85,3.42),Vector3(.012,1.16,.083),40,.019,white,-.103)
        cone(Vector3(.59,3.22,.94),Vector3(.08,.54,.36),28,white,8.4)
        light(edge,Vector3(-.17,1.94,-1.64),3.41,cold,3.82)
        light(violet,Vector3(-.67,2.34,.75),1.59,Color(.54,.93,.7),2.27)
    elif i<341:
        # No eyeshine until the final beat. Slowly drift into the empty socket.
        var u=(i-311)/30.
        actor(4,0,0,PI-.032,"Alert",.078+.086*u)
        shot(Vector3(.076,1.99,1.423-.114*u),Vector3(.012,1.812+.058*u,.342),39-3.*u,.018,cold,-.169+.1*u)
        light(key,Vector3(-.59,2.23,.743),.87,Color(.43,.68,.73),1.65)
        light(edge,Vector3(.41,1.54,.706),.32,Color(.88,.13,.07),1.59)
        light(violet,Vector3(.32,2.45,-.24),1.84,cold,1.81)
    else:
        # Second strike, seen for half a second after a false cut to black.
        var u=(i-355)/16.
        var q=smoothstep(.19,.71,u)
        actor(4,0,0,PI,"Attack",.198+.128*u)
        shot(Vector3(.042-.058*u,1.959,1.82-.58*q),Vector3(.016,1.76+.04*q,.367),39-.67*q,.063,white,.13-.17*q)
        light(key,Vector3(-.325,2.21,.998),1.49,Color(1.,.84,.67),1.64)
        light(edge,Vector3(.347,1.83,.93),1.04,red,1.78)
        light(violet,Vector3(.149,2.45,-.14),2.19,red,2.23)
