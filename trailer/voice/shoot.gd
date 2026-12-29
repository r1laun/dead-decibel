extends Node

# Rehearsal blocking in the game's own session, using the real camera, HUD,
# level, remote player interpolation, animation clips and catch sequence.
var args := OS.get_cmdline_user_args()
var english := OS.get_environment("DD_LANG") == "en"
var view := SubViewport.new()
var s: GameSession
var p: ListenerPlayer
var md: MonsterDirector
var frame := 0
var scene := 0
var delta := 1.0 / 30.0
var previous := Vector3.ZERO
var previous_yaw := 0.0

func _ready():
	call_deferred("record")

func record():
	SaveState.profile_path = args[0].path_join("profile.json")
	SaveState.mic_mode = SaveState.MIC_OFF
	SaveState.callsign = "GHOST" if english else "ТИХОНЯ"
	SaveState.callsign_set = true
	SaveState.tutorial_completed = true
	SaveState.language_confirmed = true
	SaveState.double_tap_hints_done = 3
	Loc.set_language("en" if english else "ru")
	view.size = Vector2i(1280, 720)
	if "dub" in args:
		view.size_2d_override = view.size
		view.size_2d_override_stretch = true
		view.size = Vector2i(1920, 1080)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	for n in [1, 2, 3, 4, 5]:
		if args.size() > (3 if "dub" in args else 2) and not str(n) in args:
			continue
		scene = n
		s = load("res://scenes/main.tscn").instantiate()
		view.add_child(s)
		for i in 8:
			await get_tree().process_frame
		print("TAKE ", n)
		if n == 4:
			# Show the game's own local tab. Don't contact an internet server.
			var browser = s.hud._card_coop
			browser.mode = browser.WIFI
			s.hud._switch_menu_card("coop")
			browser.close_udp()
			for i in range(-16, 115):
				frame = i
				await get_tree().process_frame
				expose()
		s.start_match(77707, SaveState.DIFF_NORMAL)
		s.hud.dismiss_tutorial()
		s.hud._toast_timer = 0.01
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		s.hud._is_touch_device = true
		s.hud._set_touch_controls_visible(true)
		s.hud._dossier_pinned = false
		s.hud._dossier_peek_timer = 0
		s.hud._dossier_card.hide()
		p = s.player
		md = s.monster_director
		md.set_physics_process(false)
		p.flashlight_on = true
		previous = Vector3.ZERO
		# Use samples from the local character's dialogue instead of opening
		# a device. Take 5 is the reverse angle of scene 3.
		var speech := PackedFloat32Array()
		if "dub" in args:
			speech = FileAccess.get_file_as_bytes(args[0].path_join("mic%d.f32" % (3 if n == 5 else n))).to_float32_array()
			assert(not speech.is_empty())
		SaveState.mic_mode = SaveState.MIC_AUTO
		AcousticBus._mode = SaveState.MIC_AUTO
		AcousticBus.current_noise_level = 0
		match n:
			1:
				var lk = s._lockers.loc_ward
				lk.occupied = true
				lk.door_pivot.rotation.y = 0.14
				p.enter_locker("loc_ward", lk.inside_pos, lk.look_yaw)
			2:
				p.global_position = Vector3(0.05, 0.05, -23.5)
				for item in ["crowbar", "cutters", "key"]:
					s._interact_exit_gate(item)
				s._activate_generator(false)
				s.hud._dossier_peek_timer = 0.01
				p.add_item_to_inventory("syringe")
				AcousticBus.current_noise_level = 0
			3:
				p.global_position = Vector3(-14.2, 0.05, 11.56)
				p.is_crouching = true
				p.add_item_to_inventory("key")
			4:
				p.global_position = Vector3(-14.4, 0.05, 4.01)
				p.is_crouching = true
				s._toggle_door("door_surgery", false)
			5:
				p.global_position = Vector3(-13.55, 0.05, 9.46)
				p.is_crouching = true
				p.add_item_to_inventory("bottle")
		p.select_slot(0)
		s.hud.refresh_inventory_bar()
		var start := 115 if n == 4 else (148 if n == 5 else 0)
		for i in range(start - 25, [0, 375, 375, 345, 374, 215][n]):
			frame = i
			var t := maxf(start, frame) / 30.0
			var rms := 0.0003
			match n:
				1: rms = 0.063 if i >= 195 and i < 210 else 0.0003
				2: rms = 0.007 if i > 324 else 0.0003
				3: rms = 0.006 if i < 103 else 0.0003
				4: rms = 0.058 if i >= 255 and i < 274 else 0.0003
			var samples := PackedFloat32Array()
			samples.resize(1600)
			if not speech.is_empty() and i >= start:
				samples = speech.slice(i * 1600, (i + 1) * 1600)
				if samples.count(0.0) == 1600:
					samples.fill(0.00015)
			else:
				samples.fill(rms if speech.is_empty() else 0.00015)
			AcousticBus._consume_samples(samples, 48000)
			if not s._jumpscare_active:
				match n:
					1: locker(t)
					2: airlock(t)
					3: glass(t)
					4: local(t)
					5: runner(t)
			await get_tree().process_frame
			if i >= start:
				expose()
		SaveState.mic_mode = SaveState.MIC_OFF
		s._clear_world()
		AcousticBus.set_context(AcousticBus.Context.IDLE)
		s.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	view.queue_free()
	# Dummy audio runs in wall time, faster-than-real-time renders finish
	# while a queued monster hit can still be playing.
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for channel in get_tree().root.find_children("*", kind, true, false):
			channel.stop()
	for i in 12:
		OS.delay_msec(18)
		await get_tree().process_frame
	print("DONE")
	get_tree().quit()

func expose():
	if frame < 0 or ("proof" in args and frame % 30 != 0 and frame not in [114, 132, 156, 166, 181, 199, 258, 297, 337, 344, 359, 367, 374, 384, 389]):
		return
	RenderingServer.force_draw(false, delta)
	var img := view.get_texture().get_image()
	var err := img.save_jpg(args[0].path_join("%d-%04d.jpg" % [scene, frame]), 0.97)
	assert(err == OK)

func mate(id: String, skin: int, x: float, z: float, yaw: float, low := false, down := false):
	if english:
		id = {"МАКС":"MAX", "ПРОФИ":"PRO", "ДОК":"DOC"}.get(id, id)
	s._on_peer_updated(id, {"callsign":id, "suit":skin, "pos":[x, 0, z], "yaw":yaw,
		"pitch":-0.18, "crouch":low, "downed":down, "flash":true})

func stalk(x: float, z: float, yaw: float, key: String):
	var pos := Vector3(x, 0, z)
	var step := minf(0.21, pos.distance_to(previous))
	md.stalker_node.global_position = pos
	md.stalker_node.rotation.y = yaw
	md.state = MonsterDirector.STATE_PATROL
	if key == "run":
		md.state = MonsterDirector.STATE_CHASE
	elif key == "inspect":
		md.state = MonsterDirector.STATE_INSPECT_LOCKER
	elif key in ["listen", "alert"]:
		md.state = MonsterDirector.STATE_INVESTIGATE
	md._update_motion(delta, key, step, angle_difference(previous_yaw, yaw))
	md._update_aura_light(delta)
	previous = pos
	previous_yaw = yaw

func locker(t: float):
	var leave := smoothstep(2.75, 6.52, t)
	var back := smoothstep(7.35, 10.45, t)
	var x := -29.36 + 4.28 * (leave - back)
	var z := 21.92 + 1.90 * smoothstep(-0.55, 1.7, t) + 0.67 * (leave - back)
	var turn := smoothstep(0.65, 1.8, t) - 2 * smoothstep(2.67, 3.8, t) + 2 * smoothstep(6.54, 7.14, t)
	var key := "walk"
	if t >= 1.65 and t < 2.95: key = "listen"
	if t >= 6.53 and t < 7.3: key = "alert"
	if t > 7.3: key = "stalk"
	if t >= 10.35: key = "inspect"
	stalk(x, z, PI - turn * PI * 0.5, key)
	p.rotation.y = -PI * 0.5 + 0.28 * (1.0 - smoothstep(0.0, 1.35, t)) - 0.13 * (leave - back) + sin(t * 2) * 0.012
	p.head.rotation.x = 0.05 + 0.09 * smoothstep(0.3, 1.8, t) - 0.11 * smoothstep(3.3, 5.1, t) + sin(t * 2.9) * 0.014
	if frame == 352: md._trigger_local_catch("loc_ward")

func airlock(t: float):
	var look := smoothstep(2.82, 3.56, t) - smoothstep(8.95, 9.58, t)
	var hand := smoothstep(7.38, 7.66, t) - smoothstep(7.94, 8.23, t)
	p.rotation.y = PI * look + sin(t * 1.7) * 0.023
	p.head.rotation.x = -0.06 - 0.14 * look - 0.39 * hand + cos(t * 2.7) * 0.014
	p.touch_move_vec = Vector2.UP * 0.43 if (t > 0.08 and t < 1.54) else Vector2.ZERO
	mate("МАКС", 2, -0.2, -21.2 - 0.62 * smoothstep(3.4, 8.7, t), 0.05, false, true)
	var charge := smoothstep(7.27, 9.70, t)
	stalk(4.48 - 3.47 * charge, -17.37 - 3.31 * charge, 1.31, "run" if t > 7.31 else "idle")

func glass(t: float):
	p.touch_move_vec = Vector2.UP * 0.28 if t > 0.08 and t < 2.65 else Vector2.ZERO
	p.head.rotation.x = -0.115 - 0.17 * smoothstep(0.28, 2.97, t) + 0.31 * smoothstep(4.9, 7.53, t) + 0.12 * smoothstep(8.15, 10.6, t)
	p.rotation.y = 0.035 - 0.20 * smoothstep(0.18, 2.45, t) + 0.18 * smoothstep(4.64, 6.08, t) + 0.21 * smoothstep(6.8, 7.72, t) - 0.21 * smoothstep(7.85, 8.90, t)
	var slip := smoothstep(5.18, 6.36, t)
	var flee := maxf(0, t - 8.46)
	var turn := smoothstep(8.15, 8.62, t)
	mate("ПРОФИ", 1, -13.3 - 0.78 * slip + 1.61 * turn, 9.23 - 0.48 * smoothstep(-0.4, 2.6, t) - 4.66 * slip + 5.1 * flee, 0.13 + 2.9 * turn, t < 5.1)
	mate("ДОК", 0, -15.75 - 0.44 * turn, 8.82 - 1.29 * smoothstep(-0.3, 3.08, t) + 4.7 * flee, 0.12 - 3 * turn, t < 8.25)
	if frame == 165: md.on_network_noise(Vector3(-14, 0, 6.5), 16.5, "glass_crunch")
	if frame == 177: s._spawn_flying_item("bottle", Vector3(-14, 1, 5.36), Vector3(1.7, -1.5, -4.8), true, false, false)
	var rush := maxf(0.0, t - 8.03)
	stalk(-16.7 + 2.43 * smoothstep(5.66, 8.09, t), -1.36 + rush * 3.94, PI, "run" if rush > 0 else ("stalk" if t >= 5.6 else "idle"))
	if frame == 324: md._trigger_local_catch()

func local(t: float):
	p.touch_move_vec = Vector2.UP * 0.57 if t > 4.04 and t < 8.23 else Vector2.ZERO
	p.head.rotation.x = -0.09 + sin(t * 2.6) * 0.025 + 0.36 * smoothstep(8.33, 11.53, t)
	p.rotation.y = PI + 0.14 - 0.15 * smoothstep(4.56, 6.4, t) - 1.28 * smoothstep(7.3, 8.56, t) - 0.10 * smoothstep(9.44, 11.8, t)
	var flee := maxf(0.0, t - 9.3)
	mate("МАКС", 0, -15.08 - 0.15 * smoothstep(6.4, 8.3, t), 6.34 + 4.66 * smoothstep(4.0, 8.37, t) + flee * 3.5, PI - 1.41 * smoothstep(6.6,8.3,t) + 1.58 * smoothstep(8.7,9.37,t), t < 9.14)
	var rush := maxf(0.0, t - 10.72)
	stalk(-21.71 + 1.58 * smoothstep(7.70, 8.67, t) + 1.32 * smoothstep(9.0, 10.8, t) + rush * 3.23, 9.04 - rush * 0.48, -1.39, "run" if rush > 0 else ("stalk" if t < 8.5 or t > 9 else "alert"))
	if frame == 349: md._trigger_local_catch()

# Reverse angle of the same hazard from the teammate's perspective.
func runner(t: float):
	p.rotation.y = 0.21 - 0.18 * smoothstep(5.49, 6.0, t)
	p.head.rotation.x = -0.54 - 0.32 * smoothstep(5.12, 5.56, t) + 0.83 * smoothstep(5.67, 6.89, t)
	if frame == 155:
		p.toggle_crouch()
		p.touch_sprinting = true
	p.touch_move_vec = Vector2.UP if frame >= 155 and frame < 180 else Vector2.ZERO
	if frame == 176: p.use_or_throw_equipped()
	stalk(-16.7 + 2.43 * smoothstep(5.66, 8.09, t), -1.36, PI, "stalk" if t >= 5.6 else "idle")
