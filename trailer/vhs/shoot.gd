extends Node3D
# Time is in frames at 30 fps, on the soundtrack's original clock.
const WARD=Vector3(75.28,0,16)
const TEST=[0,50,98,108,131,145,149,161,187,191,207,224,226,236,243,256,264,272,278,296,313,316,331,345,378,381,404,417,422,431,438,440,457,475,478,500,534,537,556,586,595,604,610,617,632,634,658,678,696]
var scene=SubViewport.new()
var stage=Node3D.new()
var cam=Camera3D.new()
var lamp=SpotLight3D.new()
var key=OmniLight3D.new()
var edge=OmniLight3D.new()
var hall
var level
var door
var cast=[]
var players=[]
var items={}
var args=OS.get_cmdline_user_args()
var full="full" in args
var film
var marks
var cursor=0
var flare=Vector3.ZERO
var origin=Vector3.ZERO

func _ready():
    scene.size=Vector2i(1440,1080) if full else Vector2i(640,480)
    scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    scene.own_world_3d=true
    scene.msaa_3d=Viewport.MSAA_2X
    add_child(scene)
    scene.add_child(stage)
    hall=FloorGenerator.build_menu_diorama(stage)
    hall.stalker.hide()
    level=FloorGenerator.build_facility_map(stage,30703)
    level.root.position.x=100
    for d in level.doors:
        if d.id=="door_ward": door=d.pivot
    for n in hall.root.find_children("*","Light3D",true,false):
        n.light_energy*=.45
    stage.add_child(cam)
    cam.current=true
    cam.environment=FloorGenerator.make_horror_environment(.245)
    cam.environment.ambient_light_color=Color(.52,.52,.58)
    cam.environment.fog_light_color=Color(.045,.033,.065)
    cam.environment.fog_density=.062
    cam.add_child(lamp)
    lamp.light_color=Color(.96,.97,1)
    lamp.spot_range=14
    lamp.spot_angle=47
    lamp.spot_angle_attenuation=1.25
    lamp.shadow_enabled=true
    lamp.shadow_bias=.017
    for n in [key,edge]:
        stage.add_child(n)
        n.omni_range=6.
    key.shadow_enabled=true
    key.shadow_bias=.018
    for m in ["robot_lab","robot_schoolgirl","robot_suit","robot_casual","monster_stalker"]:
        var a=AssetLibrary.instantiate_model(m)
        stage.add_child(a)
        cast.append(a)
        var ap=AssetLibrary.find_animation_player(a)
        players.append(ap)
        ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    cast[4].scale=Vector3.ONE*1.06
    for m in ["prop_holding_cage","prop_glass_shards","item_bottle","prop_wheelchair"]:
        var n=AssetLibrary.instantiate_model(m)
        stage.add_child(n)
        items[m]=n
    var bg=StandardMaterial3D.new()
    bg.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    bg.albedo_color=Color(1,.97,.93)
    items["white"]=FloorGenerator._add_visual_box(stage,Vector3(9,6,.02),Vector3(0,0,0),bg)
    var back=StandardMaterial3D.new()
    back.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    back.albedo_color=Color(1,.055,.012)
    items["red"]=FloorGenerator._add_visual_box(stage,Vector3(2.1,2.9,.02),Vector3.ZERO,back)
    await get_tree().process_frame
    get_window().title="Dead Decibel • VHS"
    film="f" if full else "test"
    marks=FileAccess.open(args[0]+"/"+film+".csv",FileAccess.WRITE)
    var frames=range(700) if full else TEST
    if args.size()>2:
        frames=[]
        for number in args.slice(2):
            frames.append(int(number))
    for i in [frames[0],frames[0]]+frames:
        pose(i)
        await get_tree().process_frame
        RenderingServer.force_draw(false,1./30)
        cursor+=1
        if cursor<3: continue
        var p=Vector2(-1,-1) if flare==Vector3.ZERO else cam.unproject_position(flare+origin)/Vector2(scene.size)
        marks.store_line("%d,%.6f,%.6f"%[i,p.x,p.y])
        scene.get_texture().get_image().save_jpg(args[0]+"/"+film+"%03d.jpg"%i,.985)
        if cursor%60==3: print("Film frame ",i)
    marks.close()
    get_tree().quit()

func actor(i,x,z,yaw=PI,action="Idle",t=0.):
    var a=cast[i]
    a.show()
    a.position=origin+Vector3(x,0,z)
    a.rotation.y=yaw
    var ap=players[i]
    ap.play(action)
    ap.seek(fposmod(t,ap.current_animation_length),true)
    ap.advance(0.)

func prop(n,p,yaw=0.,size=1.):
    var a=items[n]
    a.show()
    a.position=origin+p
    a.rotation=Vector3(0,yaw,0)
    a.scale=Vector3.ONE*size
    return a

func shot(pos,aim,f,roll=0.,fill=.4):
    cam.position=origin+pos
    cam.look_at(origin+aim)
    cam.rotate_object_local(Vector3.FORWARD,roll)
    cam.fov=f
    lamp.light_energy=fill

func light(n,p,e,c=Color.WHITE,r=6.):
    n.position=origin+p
    n.light_color=c
    n.light_energy=e
    n.omni_range=r

func pose(i):
    var t=i/30.
    var b=sin(t*13.9)
    var c=cos(t*6.95)
    var s=sin(t*2.82)
    for a in cast:a.hide()
    for n in items:items[n].hide()
    door.rotation.y=0
    flare=Vector3.ZERO
    origin=Vector3.ZERO
    lamp.position=Vector3.ZERO
    light(key,Vector3.ZERO,0.)
    light(edge,Vector3.ZERO,0.)
    if i<108 or (i>=440 and i<478):
        # An empty bed. The second visit reveals what happened to the team.
        origin=WARD
        prop("prop_wheelchair",Vector3(-2.05,0,10.1),-.57)
        prop("item_bottle",Vector3(-.36,.929,11.31),0.,1.13)
        light(key,Vector3(-1.85,2.82,8.68),5.4)
        light(edge,Vector3(1.27,2.18,10.8),3.3)
        if i<108:
            var u=i/105.
            shot(Vector3(-3.32+.24*u,1.46-.018*u,7.12+.27*u),Vector3(.13-.06*u,1.34,10.94),35.7-1.18*u,.012+.009*u,.13)
        else:
            var u=(i-440)/37.
            actor(4,.67,8.92,1.07,"Inspect",.4+u*.8)
            actor(0,-1.3,9.32,-.54,"Downed",t)
            shot(Vector3(-1.24+u*.22,1.12,5.72+.16*u),Vector3(-.16,1.06,9.21),44,-.029,.36)
    elif i<146:
        var u=(i-108)/38.
        var z=1.55-1.88*u
        actor(2,-.15,z,-.1+.18*u,"Walk",t*1.33)
        shot(Vector3(-.98+.23*u+.034*c,1.77+.032*b,z+1.49),Vector3(-.04,1.67,z-.85),57,.014*c,.13)
        light(key,Vector3(-1.3,2.8,-1.95),2.7,Color(.81,.63,1))
        light(edge,Vector3(1.5,1.8,1.3),1.28,Color(.9,.18,.65))
        flare=Vector3(.95,3.32,-4.45)
    elif i<191:
        var u=(i-146)/45.
        prop("prop_holding_cage",Vector3(.14,0,-2.61),PI)
        actor(2,-.24,.31-.58*u,.22+.14*u,"Idle",t*.76)
        actor(0,.61,-2,PI-.38,"CrouchIdle",t)
        shot(Vector3(.5-.27*u,1.93+.07*s,1.39-.43*u),Vector3(.115,1.43,-.74),50-.7*u,-.068+.017*u,.034)
        light(key,Vector3(.71,2.26,-1.45),3.8,Color(1,.64,.4),2.55)
        light(edge,Vector3(-1.05,.8,-.59),3.7,Color(.22,.08,1),3.5)
    elif i<226:
        var u=(i-191)/35.
        var z=-3.9-u*2.72
        actor(2,.12,z,.0,"Walk",t*1.93)
        shot(Vector3(.14+.035*c,.94+u*.45+.031*b,z+2.12-u*.9),Vector3(.12,1.58,z),62-17*u,.012*c,0.)
        light(key,Vector3(.22,2.04,-8),7,Color(1,.135,.046))
        light(edge,Vector3(.25,.6,-7.1),4.8,Color(1,.03,.02))
        if i>=213:prop("red",Vector3(0,1.5,-8.56),0.,2.36)
    elif i<278:
        var u=(i-226)/52.
        # A furtive view past the hat and through the ward's inspection door.
        origin=WARD
        door.rotation.y=1.58
        actor(2,-.86,.64,-.54,"Idle",t)
        actor(3,2.71-5.54*u,-1.68,PI*.5,"Walk",t*2.31)
        actor(4,4.79-4.53*u+.38*smoothstep(.7,1.,u),-1.76,PI*.5,"Run",t*1.21)
        var crop=1. if i>=268 else 0.
        shot(Vector3(-.92-.09*u,1.63+.022*s,1.49),Vector3(-.18+.13*u+.16*crop,1.5,-.3),48-13*crop,-.032,.12)
        light(key,Vector3(.46,2.49,-2.2),5,Color(1,.38,.26))
        light(edge,Vector3(.76,2.27,2.),2,Color(.5,.13,.28))
    elif i<315:
        var u=(i-278)/37.
        var z=-4.6+u*3.45
        actor(3,.18+.13*s,z,PI+.12*c,"Walk",t*2.2)
        actor(4,-.22,z-1.93+.95*u,PI,"Run",t*1.3)
        shot(Vector3(.46+.19*c,1.02+.05*b,z+2.28-.66*u),Vector3(.02,1.37,z-.29),59,.051*c,.48)
        light(key,Vector3(1.58,2.68,z+1),4.2,Color(1,.56,.35))
        light(edge,Vector3(-.98,2.12,z-2.76),6)
    elif i<381:
        origin=WARD
        var u=(i-315)/66.
        var q=smoothstep(.13,.8,u)
        door.rotation.y=1.62*smoothstep(.025,.4,u)
        actor(2,-1.95,1.18,-1.67-.41*u,"Idle",t)
        actor(1,.13-.21*q,-.83+q*1.96,PI-.21-1.4*smoothstep(.52,.89,u),"Walk" if q<.995 and q>0 else "Idle",t)
        shot(Vector3(-.55+.18*u,.59+.025*s,4.37-.22*u),Vector3(-.96,1.01,.87),47,-.042+.025*u,.33)
        light(key,Vector3(-1.01,2.8,2.2),4.18,Color(1,.54,.53))
        light(edge,Vector3(.26,2.2,-1),12,Color(1,.65,.43))
        prop("white",Vector3(0,1.6,-1.48))
    elif i<430:
        var u=(i-381)/48.
        origin.x=.48
        var close=i>=420
        actor(2,0,0,PI+.69-.86*smoothstep(.04,.79,u),"Idle",t*.65)
        prop("white",Vector3(0,1.6,-.77))
        shot(Vector3(.115-.19*u,1.58+.017*s,1.75-.18*u),Vector3(0,1.64 if close else 1.505,0),21 if close else 33,-.012,.045)
        light(key,Vector3(-1.54,2.3,1.48),.48,Color(1,.46,.4))
        light(edge,Vector3(1.08,2.,-.43),1.7,Color(1,.25,.15))
    elif i<440:
        actor(4,0,0,PI-.16+.21*(i-430)/9.,"Listen",.31+(i-430)*.039)
        prop("white",Vector3(0,1.6,-.8))
        shot(Vector3(.02,1.93,1.55),Vector3(.116,1.89,.31),31,-.02,0.)
    elif i<537:
        var u=(i-478)/59.
        actor(2,-.36,.29,-.32+.2*u,"Idle",t)
        actor(4,.38,-1.1+.52*u,PI-.58+.46*u,"Echolocate",u*1.68)
        shot(Vector3(.18+u*.13,1.82+.022*s,1.57-.12*u),Vector3(-.185,1.81,-.09),44-3*u,-.022-.01*u,.265)
        light(key,Vector3(-1.1,2.68,.15),3.2,Color(1,.3,.64))
        light(edge,Vector3(1.2,2.15,-2.21),5.83,Color(.73,.25,1))
    elif i<604:
        origin=WARD
        var u=(i-537)/67.
        var q=smoothstep(.57,1.,u)
        door.rotation.y=1.6
        actor(2,-1.075,.5,-1.33-1.45*q,"Idle",t)
        actor(4,1.91-3.79*u,-1.,PI*.5+.3,"Stalk",t*1.37)
        shot(Vector3(-1.51+.15*u,1.88+.027*s,2.03-.57*q),Vector3(-.66-.42*q,1.44+.15*q,.32),49-15*q,.104,.15)
        light(key,Vector3(-1.7,2.4,1.3),1.46,Color(1,.12,.02),2.9)
        light(edge,Vector3(.23,2.63,-1.89),6.2,Color(.48,.23,1))
    elif i<634:
        # The dropped bottle is just loud enough.
        var u=(i-604)/30.
        actor(2,.21,-.44,PI+.34,"CrouchIdle",t)
        var y=.81-4.9*u*u
        if u>.395:y=.049+maxf(0.,1.04*(u-.395)-4.9*pow(u-.395,2))
        prop("item_bottle",Vector3(-.18+.05*u,y,-.12+.75*u),.21,1.04).rotation.z=-minf(PI*.5,.42+u*2.95)
        shot(Vector3(.19,.205,1.14),Vector3(.02,.52-.414*smoothstep(.0,.47,u),.28),46,-.067,.048)
        light(key,Vector3(-.98,1.16,-.59),.78)
        light(edge,Vector3(1,1.13,-1.32),5.2,Color(.35,.9,1))
        prop("white",Vector3(0,2,-1.51))
    else:
        origin=WARD
        var u=(i-634)/66.
        var q=smoothstep(.26,.78,u)
        door.rotation.y=1.65*q
        prop("red",Vector3(.02,1.43,-2.43),0.,1.5)
        prop("prop_wheelchair",Vector3(-1.65,0,.92),-2.48)
        prop("prop_glass_shards",Vector3(-1.09,.012,2.52))
        prop("item_bottle",Vector3(-.73,.05,2.29),-.5).rotation.z=-PI*.5
        actor(4,.05,-1.38+1.11*smoothstep(.52,1.,u),PI,"Walk",.21+u*1.9)
        shot(Vector3(-.84+.18*u,.29-.11*u,3.78-.63*u),Vector3(-.74+.58*u,1.23,.33),58,-.078+.035*u,.22)
        flare=Vector3(0.,2.61,.18)
        light(key,Vector3(-.29,2.32,-1.95),4.2,Color(1,.02,.008),4.9)
        light(edge,Vector3(.62,.57,.19),.1+q*2.7,Color(1,.05,.026),3.4)
