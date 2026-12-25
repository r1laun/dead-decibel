extends Node3D
var world
var hall
var cam:=Camera3D.new()
var actors=[]
var anim=[]
var rim:=OmniLight3D.new()
var lamp:=SpotLight3D.new()
var scene:=SubViewport.new()
var stage:=Node3D.new()
var args=OS.get_cmdline_user_args()
var full="full" in args
func _ready():
 scene.size=Vector2i(1920,1080) if full else Vector2i(640,360)
 scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 scene.own_world_3d=true
 scene.msaa_3d=Viewport.MSAA_2X
 add_child(scene)
 scene.add_child(stage)
 hall=FloorGenerator.build_menu_diorama(stage)
 hall.stalker.hide()
 world=FloorGenerator.build_facility_map(stage,30703)
 world.root.position.x=100
 stage.add_child(cam)
 cam.current=true
 cam.environment=FloorGenerator.make_horror_environment(.23)
 cam.environment.ambient_light_color=Color(.27,.48,.55)
 cam.environment.fog_light_color=Color(.036,.084,.1)
 cam.environment.fog_density=.055
 cam.add_child(lamp)
 lamp.light_color=Color(.87,.96,1)
 lamp.spot_range=14
 lamp.spot_angle=38
 lamp.spot_angle_attenuation=1.5
 stage.add_child(rim)
 rim.light_color=Color(1,.075,.025)
 rim.omni_range=5
 for m in ["robot_lab","robot_schoolgirl","robot_suit","robot_casual","monster_stalker"]:
  var a=AssetLibrary.instantiate_model(m)
  stage.add_child(a)
  actors.append(a)
  var ap=AssetLibrary.find_animation_player(a)
  anim.append(ap)
  print(m,ap.get_animation_list())
  ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
 actors[4].scale=Vector3.ONE*1.07
 for n in [world.exit_gate,world.generator_node]:
  for c in n.find_children("*","Node3D",true,false):
   print(c.name,c.global_position)
 prepare()
 await get_tree().process_frame
 get_window().title="Dead Decibel • Trailer export"
 if "cover" in args:
  shoot(1.)
  for i in 9:
   actor(4,.36,-.64,PI-.21,"Attack",i*.065)
   actor(0,-.26,-.11,PI+.32,"Walk",.24+i*.04)
   actor(1,.9,.07,PI+.1,"Walk",.68+i*.03)
   actor(2,1.45,-.65,PI-.23,"Walk",.16+i*.075)
   shot(Vector3(.19,1.31,2.41),Vector3(-.26,1.46,0),52,-.066,1.32)
   rim.position=Vector3(.55,2.27,-1.45)
   rim.light_energy=9
   RenderingServer.force_draw(false,1.0/60)
   await get_tree().process_frame
   scene.get_texture().get_image().save_jpg("/tmp/ddmovie/c%d.jpg"%i,.98)
  get_tree().quit()
  return
 for i in range(3000 if full else 100):
  var t=i/60.0 if full else i*.5+.22
  shoot(t)
  RenderingServer.force_draw(false,1.0/60)
  await get_tree().process_frame
  scene.get_texture().get_image().save_jpg("/tmp/ddmovie/"+("f" if full else "p")+"%04d.jpg"%i,.96)
  if i%60==0: print("FRAME ",i)
 get_tree().quit()

func actor(i,x,z,yaw=PI,action="Idle",t=0.0):
 var a=actors[i]
 a.visible=true
 a.position=Vector3(x,0,z)
 a.rotation.y=yaw
 var ap=anim[i]
 ap.play(action)
 ap.seek(fposmod(floor(t*15)/15.,ap.current_animation_length),true)
 ap.advance(0.)
func shot(pos,aim,f=55,roll=0.,power=1.1):
 cam.position=pos
 cam.look_at(aim)
 cam.rotate_object_local(Vector3.FORWARD,roll)
 cam.fov=f
 lamp.light_energy=power*.56
 rim.position=aim+Vector3(1,1,-1)
 rim.light_energy=3
var props={}
func prepare():
 var black=StandardMaterial3D.new()
 black.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 black.albedo_color=Color(.002,.003,.003)
 FloorGenerator._add_visual_box(stage,Vector3(2.55,2.8,.02),Vector3(100,1.4,-27.775),black)

 for n in ["item_bottle","item_crowbar","item_cutters","item_key","prop_glass_shards","door_heavy","item_medkit"]:
  var a=AssetLibrary.instantiate_model(n)
  stage.add_child(a)
  props[n]=a
 for n in ["LockCable","LockPadlock","LockPlanks","DoorLeft","DoorRight","StatusGreen","StatusRed"]:
  props[n]=world.exit_gate.find_child(n,true,false)
 for n in ["LeverPivot","FuseInstalled"]:
  props[n]=world.generator_node.find_child(n,true,false)
 lamp.shadow_enabled=true
 lamp.shadow_bias=.025
 for n in hall.root.find_children("*","OmniLight3D",true,false):
  n.light_energy*=.54
 for n in hall.root.find_children("*","SpotLight3D",true,false):
  n.light_energy*=.6
func prop(n,p,r=Vector3.ZERO,s=1.):
 var a=props[n]
 a.show()
 a.position=p
 a.rotation=r
 a.scale=Vector3.ONE*s
func ramp(t,start,dur):
 return smoothstep(start,start+dur,t)
func shoot(t):
 for a in actors:a.hide()
 for n in props:
  if "_" in n: props[n].hide()
 props.LockPlanks.visible=t<29.15
 props.LockCable.visible=t<30.18
 props.LockPadlock.visible=t<47.16
 props.FuseInstalled.visible=t>31.15
 props.LeverPivot.rotation.x=.85*ramp(t,31.1,.35)
 props.StatusGreen.visible=t>47.16
 props.StatusRed.visible=t<47.16
 props.DoorLeft.position.x=-1.15*ramp(t,47.18,.92)
 props.DoorRight.position.x=-props.DoorLeft.position.x
 var sway=sin(t*3)*.025
 var b=sin(t*19)
 var d=cos(t*9.5)
 if t<2.65:
  actor(0,-.74,-.32,PI+.33,"Idle",t)
  actor(1,.85,-.38,PI-.42,"Idle",t)
  actor(2,.08,.12,PI-1.75+1.82*ramp(t,.39,.72),"Idle",t)
  shot(Vector3(.4-t*.18,1.48+sway,2.36-t*.51),Vector3(.07,1.39+.2*ramp(t,0,2),0),50-t*3,sway,.64)
 elif t<3.35:
  var z=-.95+1.65*(t-2.65)
  actor(3,0,z,PI,"Walk",t*1.4)
  prop("prop_glass_shards",Vector3(0,.012,0))
  shot(Vector3(.52,.19,.85),Vector3(0,.11,z+.14),43,.09)
 elif t<4.25:
  actor(4,0,-4+3*(t-3.35),PI,"Alert",t-3.35)
  shot(Vector3(.25,1.42,1),Vector3(0,1.72,-2),36-10*(t-3.35),.05*b)
 elif t<7.65 or (t>=44 and t<46.1):
  var u=t-4.25 if t<10 else t-44
  var z=-5.3+u*2.85
  var back=t>=44
  for i in 4:
   var x=[-.38,.96,.23,1.41][i]
   actor(i,x+.13*sin(4*t+i),z-[0.,.53,1.84,2.73][i],PI+.12*sin(4*t+i),"Walk",t*2.15+i*.37)
  if not back:actor(4,.1,z-4.5+u*.52,PI,"Run",t*1.29)
  if back:
   shot(Vector3(.08,1.52+.08*b,z-4.65),Vector3(.44,1.25,z+1),66,.055*d)
  else:
   shot(Vector3(.45+.3*d,.94+.065*b,z+2.48-.36*u),Vector3(.3,1.29,z-.8),66,.045*d)
  rim.position=Vector3(.16,2.3,z-2.3)
  rim.light_energy=6.
 elif t<9.45:
  actor(1,.16,0,PI+.23*sin(t*8),"CrouchIdle" if int(t*3.7)%2 else "Idle",t)
  actor(3,-.66,-.33,PI+.8,"CrouchIdle",t)
  shot(Vector3(1.1-(t-7.65)*.46,1.02+sway,1.67),Vector3(0,1.1,0),49,sway)
 elif t<12:
  var z=-5+(t-9.45)*1.7
  actor(2,.35,z,PI,"Walk",t*1.67)
  actor(4,.29,z-2.64+1.1*(t-9.45),PI,"Run",t)
  var p=ramp(t,11.38,.42)
  prop("door_heavy",Vector3(-.13,0,.02),Vector3(0,-PI*.5*(1-p),0))
  shot(Vector3(.27+sway,1.53+.03*b,1.36),Vector3(.4,1.46,-2),38,.02*d)
 elif t<19:
  var u=t-12
  var x=clamp(-2.8+.76*u,-2.8,.32)
  var turn=ramp(u,4.61,.31)
  actor(4,x,-1.65+1.23*ramp(u,5,1.4),-1.57-turn*1.82,"Stalk" if u<4 else ("Listen" if u<4.64 else "Attack"),u if u<4.64 else u-4.64)
  shot(Vector3(.12+sway,1.47+sway,1.24),Vector3(.65*x,1.62+.34*turn,-1),49-u*1.1,.035*d*turn,.22)
  rim.position=Vector3(.8,2,-2.6)
  rim.light_energy=5
 elif t<26:
  var u=t-19
  var p=ramp(u,5.32,.46)
  actor(4,-.96+.3*u,-1.7+.75*sin(u*.53)+.9*p,-1.18-2.14*p,"Inspect" if u<5.32 else "Alert",u if u<5.32 else u-5.32)
  shot(Vector3(.5-u*.075,.77+sway,1.26),Vector3(-.72+.23*u,1.57,-1),54-u*1.2,sway+.042*b*p,.32)
  rim.light_energy=5
 elif t<27.25:
  var u=(t-26)/1.25
  actor(4,-.43,-4,-2.99+.87*ramp(u,.3,.5),"Listen",t)
  prop("item_bottle",Vector3(.58+u,1.+3*u-4*u*u,1.4-5*u),Vector3(3*u,0,8*u),1.32)
  shot(Vector3(.25,1.21,2.21),Vector3(.58+.37*u,1.16,-1.34),52,.07*d)
 elif t<28.35 or (t>=46.1 and t<47):
  var z=-18-4*(t-27.25 if t<30 else t-46.1)
  for i in 3:actor(i,99+i,z-i*.61,0,"Walk",2*t+i*.31)
  shot(Vector3(100+.29*d,1.54+.08*b,z+2.32),Vector3(100,1.4,-27),63,.045*d)
 elif t<30.57:
  var first=t<29.55
  var u=t-28.35 if first else t-29.55
  var x=100. if first else 99.14
  var p=sin(PI*ramp(u,.14,1.06 if first else .87))
  prop("item_crowbar" if first else "item_cutters",Vector3(x+.32,1.13+p*.16,-26.85-.36*p),Vector3(1.4,.58,-.28-.5*p),1.45)
  shot(Vector3(x+.26,1.39+.06*b,-26.34),Vector3(x,1.35,-27.5),54,.064*d)
 elif t<31.85:
  shot(Vector3(129.25+t*.0,1.18+sway,-21.86),Vector3(130.7,.96,-22),51-(t-30.57)*14,.06,1+2*ramp(t,31.13,.24))
 elif t<33.32 or t>48.29:
  var u=(t-31.85)/1.47 if t<40 else (t-48.29)/1.71
  actor(4,.12,-5.3+5.5*u,PI,"Run" if u<.72 else "Attack",t*1.76 if u<.72 else u-.72)
  shot(Vector3(.13*d,1.35+.06*b+.48*u,1.1),Vector3(.12,1.65+.49*u,-1),50-12*u,.05*d,1.2)
  rim.position=Vector3(1,2,-1)
  rim.light_energy=6
 elif t<35.8:
  var u=t-33.32
  actor(0,-.38,-.21,-PI*.65,"CrouchIdle",t)
  actor(3,.39,.12,-2.7,"Downed" if u<1.59 else ("CrouchIdle" if u<1.95 else "Idle"),t)
  prop("item_medkit",Vector3(-.15,.05,.46))
  actor(4,.43,-5.5+1.5*u,PI,"Walk",t)
  shot(Vector3(1.45-.65*u,.83+.86*ramp(u,1.4,.83),1.74),Vector3(0,.61+.75*ramp(u,1.4,.83),0),57,sway)
 elif t<37:
  actor(4,.3,-.4,PI,"Stunned",t-35.8)
  shot(Vector3(.33,1.36,1.77+t-35.8),Vector3(.3,1.62,0),46,.09*d,2.7)
 elif t<40.52:
  actor(0,99,-26,-PI*.53,"Idle",t)
  actor(2,100,-26.6,PI*ramp(t,37.54,.75),"Idle",t)
  actor(3,101,-26,PI*.48,"Idle",t)
  shot(Vector3(100.44-.15*(t-37),1.53+sway,-23.1-.65*(t-37)),Vector3(100,1.45,-26.45),47,sway)
 elif t<44:
  var u=t-40.52
  actor(1,.12,0,PI+.92-.92*ramp(u,0,.58),"Idle",t)
  prop("item_bottle",Vector3(.302,.7,.14),Vector3(.27,0,-.39),1.46)
  actor(4,-.57,-4+1.02*u,PI,"Run" if u>2.45 else "Walk",t)
  shot(Vector3(.53-.25*u,1.36+sway,1.72+.22*ramp(u,1.65,.92)),Vector3(.26-.65*ramp(u,1.43,1.13),1.18+.37*ramp(u,1.45,.94),0),45+10*ramp(u,1.53,.8),sway)
 elif t<=48.29:
  var u=t-47
  if u<.27:prop("item_key",Vector3(100,1.28,-27.1),Vector3(1,0,-.5),2.)
  shot(Vector3(100,1.41+sway,-26+1.95*u),Vector3(100,1.35,-27.5),49,.025*d)

 if (t>=12 and t<19) or (t>=33.32 and t<35.8) or (t>=7.65 and t<9.45):
  var shift=Vector3(75,0,22.5)
  for a in actors:
   if a.visible:a.position+=shift
  cam.position+=shift
  rim.position+=shift
  props.item_medkit.position+=shift
  lamp.light_energy*=1.55
