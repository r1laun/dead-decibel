extends Node3D

const POSITIONS := [Vector3(-.48,0,11.23), Vector3(.70,-.33,10.44), Vector3(-1.59,0,10.99), Vector3(-2.26,0,10.53)]
const BEARINGS := [.05,1.07,-.47,-.83]
var _actors := {}
var _slide := 0.0
var _velocity := 0.0
var _broadcast_in := 0.0
var _time := 0.0
var _furnished := false

func _furnish() -> void:
	_furnished = true
	# This room is created after the corridor bake. Give its box faces the
	# same world-space UVs and normal-map tangents as the rest of the bunker.
	var shell := Node3D.new()
	shell.name = "BriefingShell"
	add_child(shell)
	var floor_mat := AssetLibrary.get_world_material("floor")
	var wall := AssetLibrary.get_world_material("wall_industrial")
	FloorGenerator._add_visual_box(shell,Vector3(9,.2,7.4),Vector3(0,-.1,10.5),floor_mat)
	FloorGenerator._add_visual_box(shell,Vector3(9,.2,8),Vector3(0,3.48,10),AssetLibrary.get_world_material("ceiling"))
	FloorGenerator._add_visual_box(shell,Vector3(9,3.6,.1),Vector3(0,1.7,13.8),wall)
	for side in [-1,1]:
		FloorGenerator._add_visual_box(shell,Vector3(.15,3.6,8),Vector3(4.4*side,1.7,10),wall)
		FloorGenerator._add_visual_box(shell,Vector3(3.1,3.6,.25),Vector3(2.95*side,1.7,6.32),wall)
		FloorGenerator._add_visual_box(shell,Vector3(.095,2.55,.31),Vector3(1.4*side,1.27,6.32),AssetLibrary.get_world_material("emissive_red"))
	FloorGenerator._add_visual_box(shell,Vector3(3,.95,.28),Vector3(0,3.01,6.32),wall)
	FloorGenerator._bake_static_boxes(shell,24.0)
	FloorGenerator._place_prop(self,"briefing_table",Vector3(-.48,0,10.36),0)
	FloorGenerator._place_prop(self,"briefing_seat",Vector3(.70,0,10.44),BEARINGS[1])
	for x in [1.7,2.65,3.6]:
		FloorGenerator._place_prop(self,"locker_metal",Vector3(x,0,13.17),0)
	FloorGenerator._place_prop(self,"prop_shelving_rack",Vector3(-3.13,0,13.16),0)
	FloorGenerator._add_wall_chalkboard(self,Vector3(-.45,1.86,13.65),PI,Vector2(2.86,1.34))
	FloorGenerator._add_wall_sign(self,Vector3(-2.61,2.81,13.64),PI,"NII-07    /    B-02")
	FloorGenerator._add_supply_crate_stack(self,Vector3(-3.67,0,11.52),.15,false)
	_light(Vector3(-.48,2.15,10.22),Color("ffce89"),1.38,3.9)
	_light(Vector3(-1.54,2.28,12.68),Color("67bebf"),3.2,5)
	_light(Vector3(1.48,1.7,8.56),Color("ea804e"),1.55,4.4)

func _light(at: Vector3, tint: Color, energy: float, radius: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = radius
	lamp.position = at
	add_child(lamp)

func _create_actor(skin: int) -> Dictionary:
	var model := AssetLibrary.instantiate_model(RemoteListener.ROBOT_MODELS[skin])
	add_child(model)
	var anim := AssetLibrary.find_animation_player(model)
	if anim:
		anim.stop()
		anim.active = false
	var rig := model.find_children("*", "Skeleton3D")[0] as Skeleton3D
	rig.reset_bone_poses()
	var caption := Label3D.new()
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.font_size = 38
	caption.font = preload("res://assets/fonts/IBMPlexSans-SemiBold.ttf")
	caption.outline_size = 9
	caption.pixel_size = .00265
	caption.position.y = 1.99
	model.add_child(caption)
	return {"model": model, "skin": skin, "rig": rig, "tag": caption}

func _turn(rig: Skeleton3D, bone: String, pitch: float, roll := 0.0, yaw := 0.0) -> void:
	var i := rig.find_bone(bone)
	if i >= 0:
		var rest := rig.get_bone_rest(i).basis.get_rotation_quaternion()
		rig.set_bone_pose_rotation(i, rest * Quaternion.from_euler(Vector3(pitch,yaw,roll)))

func _pose(rig: Skeleton3D, role: int) -> void:
	var beat := sin(_time * 2.3 + role)
	var look := sin(_time * 1.17)
	var shake := sin(_time * 26.3) * .046 if role == 3 else 0.0
	_turn(rig,"Spine",[.24,.14,.06,.33][role]+beat*.018+shake,0,look*.08)
	_turn(rig,"Head",-.04+beat*.065+shake,0,look*.32)
	for side in [-1,1]:
		var suffix := ".L" if side < 0 else ".R"
		_turn(rig,"Thigh"+suffix,1.51 if role == 1 else .0,-side*.09)
		_turn(rig,"Shin"+suffix,-1.56 if role == 1 else .0)
		match role:
			0: # Briefing. One hand traces the route, the other marks time.
				_turn(rig,"UpperArm"+suffix,.53+side*.32+beat*.15,-side*.22,look*.26)
				_turn(rig,"Forearm"+suffix,.53+beat*.24,side*.16)
			1: # Seated, elbows over knees
				_turn(rig,"UpperArm"+suffix,.37,-side*.12)
				_turn(rig,"Forearm"+suffix,.64+beat*.05,side*.34)
			2: # Roll both wrists towards the centre of the chest
				_turn(rig,"UpperArm"+suffix,.43,side*.17)
				_turn(rig,"Forearm"+suffix,1.36+beat*.17,side*.44,side*look*.4)
			3: # Hunched shoulders, trembling hands
				_turn(rig,"UpperArm"+suffix,.13+shake,side*.20)
				_turn(rig,"Forearm"+suffix,1.89+shake,side*.49)

func _crew(speaking: Dictionary, preview_only := false, preview_name := "") -> void:
	var ids: Array = []
	if preview_only:
		ids = [SaveState.player_id]
	else:
		ids = NetRelay.peers.keys()
		ids.append(SaveState.player_id)
		ids.sort()
	for id in _actors.keys():
		if not ids.has(id):
			_actors[id].model.queue_free()
			_actors.erase(id)
	for slot in mini(ids.size(),4):
		var id: String = ids[slot]
		var mine := id == SaveState.player_id
		var state: Dictionary = NetRelay.peers.get(id,{})
		var suit := SaveState.robot_skin if mine else clampi(int(state.get("suit",0)),0,3)
		if _actors.has(id) and _actors[id].skin != suit:
			_actors[id].model.queue_free()
			_actors.erase(id)
		if not _actors.has(id):
			_actors[id] = _create_actor(suit)
		var actor: Dictionary = _actors[id]
		actor.model.position = POSITIONS[slot]
		actor.model.rotation.y = BEARINGS[slot]
		var tag := actor.tag as Label3D
		var talking := (not preview_only and AcousticBus.mic_level > .08) if mine else int(speaking.get(id,0)) > Time.get_ticks_msec()
		var display_name := (preview_name if (preview_only and not preview_name.is_empty()) else SaveState.callsign) if mine else str(state.get("callsign","..."))
		tag.text = display_name.left(16)
		tag.font_size = clampi(390 / maxi(tag.text.length(),1),24,38)
		tag.modulate = Color("86efab") if talking else (Color("ffb764") if mine else Color("ebe3d5"))
		_pose(actor.rig, slot)

func update_view(cam: Camera3D, dt: float, joined: bool, speaking: Dictionary, reduce_motion: bool, preview_only := false, preview_name := "") -> void:
	var active := joined or preview_only
	if active and not _furnished:
		_furnish()
	var target := 1.0 if active else 0.0
	if reduce_motion:
		_slide = target
		_velocity = 0.0
	# Damped travel along the corridor. Integrate in substeps for slow devices.
	var left := minf(dt,.15)
	while left > 0.0:
		var h := minf(left,.016)
		_velocity += ((target-_slide)*23.0 - 8.4*_velocity)*h
		_slide += _velocity*h
		left -= h
	if absf(target-_slide)<.0005 and absf(_velocity)<.005:
		_slide = target
		_velocity = 0.0
	var t := clampf(_slide,0.0,1.0)
	cam.rotation = Vector3(lerpf(.038,-.135,t),lerpf(-.053,-PI,smoothstep(0.0,.74,t)),_velocity*.018)
	cam.position = cam.position.lerp(Vector3(.12,1.67,6.31), smoothstep(.31,1.0,t))
	cam.fov = lerpf(cam.fov,46.0,t)
	visible = t > .0
	if not visible:
		return
	_time += dt * (.28 if reduce_motion else 1.0)
	if joined:
		_broadcast_in -= dt
		if _broadcast_in <= .0:
			_broadcast_in = .65
			NetRelay.broadcast_local_player_state({"suit": SaveState.robot_skin,"callsign": SaveState.callsign})
		_crew(speaking, false, "")
	elif preview_only:
		_crew({}, true, preview_name)
