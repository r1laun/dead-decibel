extends Node3D
const PROOF=[7,15,30,38,47,52,65,80,107,123,143,152,156,161,171,177,185,186,194,201,209,217,224,232,240,248,256,263,270,278,285,294,302,309,317,324,332,340,348,355,362,370,379,386,392]
var doll=preload("res://toy.gd").new()
var props=[]
var toys=[]
var track=MeshInstance3D.new()
var tiles=ShaderMaterial.new()
var chase=(not ("portrait" in OS.get_cmdline_user_args()))

var rig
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
    scene.size=Vector2i(1920,1920) if full else Vector2i(480,480)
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
    for m in ["monster_stalker","robot_suit"]:
        var a=AssetLibrary.instantiate_model(m)
        stage.add_child(a)
        cast.append(a)
        var ap=AssetLibrary.find_animation_player(a)
        players.append(ap)
        ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    cast[0].scale=Vector3.ONE*1.06
    for n in cast[0].find_children("*","MeshInstance3D",true,false):
        for j in n.mesh.get_surface_count():
            var mat=n.mesh.surface_get_material(j)
            if mat and mat.resource_name.to_lower().contains("visor"):
                var cp=mat.duplicate()
                cp.emission_enabled=true
                n.set_surface_override_material(j,cp)
                irises.append(cp)
    print("Lens material count ",irises.size())
    stage.add_child(doll)
    stage.add_child(track)
    if chase:make_track()
    rig=cast[0].find_children("*","Skeleton3D",true,false)[0]
    for item in ["prop_holding_cage","prop_computer_terminal","prop_gurney","locker_metal","locker_metal","prop_wheelchair","prop_pipes"]:
        var p=AssetLibrary.instantiate_model(item)
        stage.add_child(p)
        props.append(p)
    # A smiling image on the CRT reprises the wind-up mask.
    var still=args[0]+"/portrait.png"
    if FileAccess.file_exists(still):
        var portrait=Image.load_from_file(still).get_region(Rect2i(300,72,1320,1028))
        portrait.resize(396,309,Image.INTERPOLATE_LANCZOS)
        var display=MeshInstance3D.new()
        var panel=StandardMaterial3D.new()
        panel.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        panel.albedo_texture=ImageTexture.create_from_image(portrait)
        display.mesh=QuadMesh.new()
        display.mesh.size=Vector2(.357,.278)
        display.material_override=panel
        props[1].add_child(display)
        display.position=Vector3(-.15,1.,-.171)
        display.rotation.y=PI
    locker=props[3]
    gate=AssetLibrary.instantiate_model("exit_airlock")
    stage.add_child(gate)
    gate.rotation.y=PI
    for n in ["LockCable","LockPlanks","LockPadlock","StatusGreen"]:
        gate.find_child(n,true,false).hide()
    left=gate.find_child("DoorLeft",true,false)
    right=gate.find_child("DoorRight",true,false)
    await get_tree().process_frame
    get_window().title="Dead Decibel • Toy 07"
    var frames=range(395) if full else PROOF
    if args.size()>2:
        frames=[]
        for number in args.slice(2):
            if number.is_valid_int():frames.append(int(number))
    var num=0
    for i in [frames[0],frames[0]]+frames:
        pose(i)
        await get_tree().process_frame
        RenderingServer.force_draw(false,1./30)
        num+=1
        if num<3:continue
        var fname=args[0]+"/"+("d" if full else "p")+"%03d"%i
        if not chase:fname=args[0]+"/portrait"
        elif i<171:fname=args[0]+"/"+("j" if full else "p")+"%03d"%i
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

func prop(idx,p,yaw=PI,size=1.):
    var n=props[idx]
    n.show()
    n.position=p
    n.rotation=Vector3(0,yaw,0)
    n.scale=Vector3.ONE*size
    return n

func bone(b):
    return rig.to_global(rig.get_bone_global_pose(rig.find_bone(b)).origin)

func pose(i):
    for n in cast+props+[gate]:n.hide()
    for n in [key,top,edge,violet]:n.light_energy=0.
    var env=cam.environment
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color.BLACK
    env.fog_enabled=false
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color.WHITE
    env.ambient_light_energy=.184 if i<171 else .043
    for t in toys:t.hide()
    track.visible=false
    doll.visible=i<171 and not chase
    hall.root.visible=i>=171
    if i<171:
        if chase:
            pursuit(i)
            return
        doll.animate(i)
        doll.position.y=-.072 if i<151 else -.129
        shot(Vector3(0,1.011,4.4),Vector3(0,.995,0),30.45)
        light(key,Vector3(-1.08,2.51,1.88),1.52,Color(1,.852,.84),5.2)
        light(edge,Vector3(1.18,2.,-.985),1.28,Color(1,.64,.51),4.65)
        light(violet,Vector3(.745,.832,1.21),.31,Color(1,.821,.813),3.12)
        return
    real(i)

func real(i):
    var c=Color.WHITE
    lamp.spot_angle=40.
    for mat in irises:
        mat.emission=c
        mat.emission_energy_multiplier=3.16
    if i<186:
        # Same frontal composition as the little wind-up machine.
        var u=(i-171)/14.
        actor(0,.0,.5*u,PI-.08+.116*u,"Attack",.158+.165*u)
        shot(Vector3(.009,1.275+.366*u,3.06-.64*u),Vector3(0,1.326+.553*u,.19),45,.24,c,.036-.09*u)
        light(key,Vector3(-.93,2.32,1.43),6.29,c,2.64)
        light(edge,Vector3(.18,2.64,-1.88),1.54,c,3.4)
    elif i<201:
        var u=(i-186)/14.
        prop(0,Vector3(0,0,0),PI)
        actor(0,-.2,.054+.4*u,PI+.31,"Echolocate",.39+.52*u)
        shot(Vector3(.997,2.58,2.57-.38*u),Vector3(-.13,1.48,.09),57,.128,c,.635-.154*u)
        light(key,Vector3(-.39,2.31,1.13),4.32,c,2.19)
        light(edge,Vector3(-.73,2.19,-1.465),3.6,c,2.78)
    elif i<217:
        var u=(i-201)/15.
        hall.root.hide()
        actor(0,0,0,PI-.78+.45*u,"Alert",.017+.257*u)
        shot(Vector3(.0,1.99,1.452-.162*u),Vector3(-.193,1.912,.32),32.5,0.,c,.42-.14*u)
        light(key,Vector3(.31,2.31,.84),1.93,c,1.57)
        light(edge,Vector3(-.486,1.721,.59),.5,c,1.17)
        light(violet,Vector3(.204,2.32,-.53),1.39,c,1.44)
    elif i<232:
        var u=(i-217)/14.
        gate.show()
        gate.position=Vector3(0,0,-.18)
        left.position.x=-.613+.24*u
        right.position.x=.613-.24*u
        actor(0,.067,-1.43+.41*u,PI-.072,"Alert",.019+.203*u)
        shot(Vector3(-.21+.114*u,1.42,2.375-.39*u),Vector3(-.047,1.44,-.37),60,.079,c,-.057+.041*u)
        light(key,Vector3(-1.011,1.47,.854),2.84,c,2.91)
        light(edge,Vector3(.73,1.72,-2.23),.48,c,2.22)
        light(violet,Vector3(-.18,2.24,-.811),.012,c,1.23)
    elif i<248:
        var u=(i-232)/15.
        prop(3,Vector3(.81,0,-.9),PI-.18,1.214)
        prop(4,Vector3(1.9,0,-.702),PI-.18,1.214)
        prop(5,Vector3(-1.093,0,.83),.39)
        actor(0,-.163,-.06,PI+.19,"Inspect",.236+.523*u)
        shot(Vector3(2.1,2.83,3.64-.17*u),Vector3(.02,1.06,-.223),47,.061,c,-.406+.092*u)
        cone(Vector3(1.11,3.25,2.69),Vector3(.14,.165,.73),24.,c,6.95)
        light(edge,Vector3(-.64,1.9,-1.1),1.64,c,3.18)
        light(violet,Vector3(.239,2.37,.86),2.51,c,1.79)
    elif i<263:
        # Hooks passing directly over the lens.
        var u=(i-248)/14.
        actor(0,0,0,PI,"Attack",.203+.119*u)
        var talon=bone("Hook1.R")
        var p=talon+Vector3(-.267,-.154,.431-.117*u)
        shot(p,talon+Vector3(.05,-.056,.0),49,.017,c,-.18+.156*u)
        light(key,talon+Vector3(-.34,.46,.27),.66,c,1.35)
        light(edge,Vector3(-.21,2.79,-1.39),13.67,c,4.64)
    elif i<278:
        var u=(i-263)/14.
        prop(3,Vector3(-.99,0,-1.03),PI,1.29)
        prop(4,Vector3(.18,0,-1.026),PI,1.24)
        actor(1,-.17,1.14,-.12,"Idle",.04+.363*u)
        actor(0,.773-.184*u,-.053+.294*u,PI-.46,"Listen",.473+.384*u)
        shot(Vector3(-.263+.174*u,1.949,2.625-.153*u),Vector3(.038,1.495,.39),55,.131,c,.049-.146*u)
        light(key,Vector3(-.52,2.46,1.985),.66,c,2.85)
        light(edge,Vector3(1.38,2.7,.145),1.6,c,2.17)
    elif i<294:
        var u=(i-278)/15.
        prop(3,Vector3.ZERO,PI,1.183)
        locker.find_child("DoorPivot",true,false).rotation.y=0.
        actor(0,.035,-.282+.092*u,PI-.19,"Alert",.033+.084*u)
        cast[0].position.y=-.033
        shot(Vector3(-.154+.142*u,1.94,1.512-.264*u),Vector3(0,1.893,.41),36,.112,c,.267+.046*u)
        light(key,Vector3(.33,2.31,.756),1.29,c,1.84)
        light(edge,Vector3(-.115,2.23,.329),.87,c,1.09)
    elif i<309:
        var u=(i-294)/14.
        actor(0,0,0,PI+.048-.173*u,"Attack",.206+.092*u)
        shot(Vector3(.24-.339*u,2.286-.213*u,1.854-.289*u),Vector3(.04,1.897+.014*u,.514),49.-4.*u,.18,c,-.375+.286*u)
        light(key,Vector3(-.314,2.21,.883),1.49,c,1.84)
        light(edge,Vector3(.527,1.772,1.1),.54,c,1.77)
        light(violet,Vector3(.39,2.45,-.234),1.31,c,2.03)
    elif i<324:
        var u=(i-309)/14.
        prop(5,Vector3(1.14,0,-2.09),PI-.35)
        prop(2,Vector3(-1.769,0,1.98),.31)
        actor(0,-.934+.187*u,.09+.614*u,PI+.474,"Listen",.815+.31*u)
        shot(Vector3(2.125,3.149,3.17),Vector3(-.135,.926,.034),54,.0,c,-.496+.09*u)
        cone(Vector3(.48,3.17,.08),Vector3(-1.43,1.579,-.633),36.,c,5.9)
        light(edge,Vector3(.248,1.775,-1.042),3.3,c,3.23)
        light(violet,Vector3(.741,2.89,2.17),.75,c,3.43)
        light(key,Vector3(-.38,2.45,1.33+.58*u),3.75,c,1.94)
    elif i<340:
        var u=(i-324)/15.
        gate.show()
        gate.position=Vector3(0,0,-.43)
        left.position.x=-.736
        right.position.x=.736
        prop(6,Vector3(1.82,0,.08),PI)
        actor(0,.062,.33+.593*u,PI-.12,"Attack",.114+.172*u)
        shot(Vector3(-.49+.342*u,.616+.36*u,3.53-.38*u),Vector3(.0,1.28+.385*u,.338),49.,.59,c,-.374+.125*u)
        light(key,Vector3(.8,2.41,1.874),4.21,c,3.68)
        light(edge,Vector3(-.22,1.712,-1.234),32.,c,4.67)
        light(violet,Vector3(-1.55,.932,1.593),5.38,c,3.31)
    elif i<355:
        var u=(i-340)/14.
        prop(1,Vector3(-.61,0,1.197),PI+.18,1.05)
        actor(0,.25-.089*u,.21+.128*u,PI-.113,"Echolocate",.32+.53*u)
        shot(Vector3(-.632+.23*u,1.327,2.94-.338*u),Vector3(.048,1.471,.17),45.,.021,c,.113-.137*u)
        light(key,Vector3(-.218,1.73,1.228),1.414,c,2.03)
        light(edge,Vector3(.471,2.74,-1.79),4.128,c,4.6)
        light(violet,Vector3(-.867,.91,2.41),1.71,c,2.43)
    elif i<370:
        var u=(i-355)/14.
        actor(0,0,0,PI+.11,"Inspect",.24+.59*u)
        var hook=bone("Hook1.L")
        shot(hook+Vector3(.474,.613,.432-.187*u),hook+Vector3(-.014,-.047,0),54.3,.009,c,.201-.173*u)
        light(key,hook+Vector3(.461,.408,-.267),1.68,c,1.772)
        light(edge,Vector3(.63,1.46,-.53),.895,c,2.61)
    elif i<386:
        var u=(i-370)/15.
        hall.root.hide()
        doll.show()
        doll.animate(80)
        doll.position=Vector3(.0,-.04,.0)
        doll.torso.rotation=Vector3(.173,-.12,-.115)
        doll.head.rotation=Vector3(.36-.53*smoothstep(.41,.73,u),.211,-.21)
        doll.hips[0].rotation=Vector3(-1.42,-.08,-.178)
        doll.hips[1].rotation=Vector3(-1.39,.08,.18)
        doll.optics.scale.y=.01 if i<379 else 1.
        cam.environment.ambient_light_energy=.0
        shot(Vector3(.0,1.66,5.22-.141*u),Vector3(.0,1.397,0.),45,.0,c,.022)
        cone(Vector3(-.52,2.45,1.499),Vector3(.0,.765,.18),15.,c,7.663)
        light(edge,Vector3(.624,1.3,-.787),.682,c,1.83)
    else:
        var u=(i-386)/8.
        hall.root.hide()
        actor(0,0,0,PI-.02,"Attack",.227+.102*u)
        shot(Vector3(.09-.157*u,1.766+.116*u,1.481-.454*u),Vector3(.005,1.867,.417),36.5,.0,c,.081-.13*u)
        light(key,Vector3(-.246,1.66,.952),.736,c,1.23)
        light(edge,Vector3(.44,2.144,.492),.588,c,.89)

func make_track():
    var ground=PlaneMesh.new()
    ground.size=Vector2(6.6,30)
    track.mesh=ground
    track.position.z=-2.
    tiles.shader=Shader.new()
    tiles.shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float scroll;
uniform vec4 contacts[4];
float shadow_at(vec2 q, vec4 feet){
    vec2 L=(q-feet.xy)*vec2(3.77,3.05);
    vec2 R=(q-feet.zw)*vec2(3.77,3.05);
    vec2 both=(q-.5*(feet.xy+feet.zw))*vec2(1.7,1.65);
    return (1.-.84*exp(-min(dot(L,L),dot(R,R))))*(1.-.64*exp(-dot(both,both)));
}
uniform float floor_gain;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec2 st=p.xz;
    float x=abs(st.x);
    float fade=(1.-smoothstep(1.45,2.49,x))*(1.-smoothstep(1.8,4.0,abs(st.y+1.12)));
    st.y+=scroll;
    vec2 index=st/.72;
    vec2 cell=abs(fract(index)-.5);
    float even=mod(floor(index.x)+floor(index.y),2.);
    float grout=1.-smoothstep(.482,.5,max(cell.x,cell.y));
    vec3 col=mix(vec3(.031,.035,.053),vec3(.128,.137,.183),even)*grout;
    float dashed=1.-smoothstep(.28,.31,abs(fract(index.y)-.5));
    float stripe=(1.-smoothstep(.011,.018,abs(x-1.84)))*.27+(1.-smoothstep(.028,.038,abs(x-1.937)))*dashed*.58;
    col+=vec3(.94,.52,.139)*stripe;
    float shadow=1.;
    for(int n=0;n<4;n++) shadow*=shadow_at(p.xz,contacts[n]);
    ALBEDO=col*fade*floor_gain*shadow;

}
"""
    track.material_override=tiles
    for k in range(4):
        var t=preload("res://pursuit.gd").new()
        t.kind=k
        stage.add_child(t)
        toys.append(t)

func pursuit(i):
    var beat=i/15.22
    var a=TAU*beat
    var hit=pow(cos(a*.5),8.)
    var u=smoothstep(0.,60.,i)
    var side=smoothstep(60.,68.,i)-smoothstep(99.,129.,i)
    var runby=smoothstep(107.,150.,i)
    var jump=smoothstep(148.,160.,i)
    var vanish=smoothstep(127.,154.,i)
    var contacts=PackedVector4Array()
    var front=1.-smoothstep(60.,66.,i)
    track.visible=i<152
    tiles.set_shader_parameter("scroll",beat*1.826)
    tiles.set_shader_parameter("floor_gain",1.-smoothstep(126.,151.,i))
    for k in range(4):
        var j=-1. if k%2==0 else 1.
        var t=toys[k]
        var turn=-.026*j
        var offset=0.
        if k<2:
            t.position=Vector3(j*(.633-.098*front+.067*sin(beat*1.11)+1.71*runby)+.111*sin(beat*.86),0,.252+(.246-.161*front)*j+.123*cos(beat*1.72+j)+runby*3.321)
            t.rotation.y=j*(.06+.495*runby)-.112*side+.133*cos(beat*.98)
            turn=-.108*j+.121*sin(beat*.86)-.427*side
            if k==0:turn-=1.09*(smoothstep(18.,29.,i)-smoothstep(34.,44.,i))
            if k==1:turn-=1.03*(smoothstep(78.,86.,i)-smoothstep(92.,99.,i))
            t.visible=i<150
        else:
            offset=jump if k==2 else 0.
            t.scale=Vector3.ONE*(1.052 if k==2 else .985)
            t.position=Vector3(j*(1.206-.149*u+.319*front)+.124*sin(beat*1.44+.49),0,-2.79+.64*u-.248*j-.284*front+.107*cos(beat*1.43))
            t.rotation.y=-.153*j+.098*cos(beat*.87)
            turn=-.113*j-.37*side
            if k==2:
                t.position.x=lerpf(t.position.x,0.,runby)
                t.position.z=lerpf(t.position.z,-.157,runby)
                t.rotation.y*=1.-runby
                turn*=1.-runby
            else:
                t.position.x+=vanish*4.15
                t.position.z+=1.23*runby
            t.visible=i<150 or k==2
        t.run(i,beat,turn,offset)
        var l=t.feet[0].global_position
        var r=t.feet[1].global_position
        contacts.append(Vector4(l.x,l.z,r.x,r.z))
    tiles.set_shader_parameter("contacts",contacts)
    var azimuth=(.129-.057*front)*cos(beat*.69)-.929*side
    var height=4.78-.51*u+.647*front-.123*side
    var target=Vector3(-.024,.649+.081*side-.082*front,-.94+.23*u+.093*front)
    target=target.lerp(Vector3(0.,1.138+.172*jump,-.157),runby)
    var arm=Vector3(5.572*sin(azimuth),height-target.y,5.572*cos(azimuth))
    var pos=(target+arm).lerp(Vector3(.084,1.37,4.32),runby)
    var fov=lerpf(42.4+3.2*side-1.18*u-1.77*front,31.2,runby)-.76*hit
    shot(pos,target,fov,.0,Color.WHITE,.022*sin(beat*.87)*(1.-runby))
    cam.environment.ambient_light_energy=.203
    light(key,Vector3(-1.372,4.127,2.686),2.94,Color(1,.864,.812),8.2)
    light(edge,Vector3(.544,2.78,-3.921),2.971,Color(1,.659,.515),5.72)
    light(violet,Vector3(1.99,2.062,1.092),1.37,Color(.664,.81,1.),5.67)

    top.position=Vector3(-.22,3.294,-.127)
    top.look_at(Vector3(0.,1.121,-2.111))
    top.spot_angle=45.
    top.light_energy=1.22
