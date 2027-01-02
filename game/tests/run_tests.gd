extends Node

var _failures: int = 0
var _checks: int = 0


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		push_error("[FAIL] " + msg)
		print("[FAIL] ", msg)


func _enter_tree() -> void:
	# Profile persistence checks and captures must never write the game save.
	SaveState.profile_path = "user://test_profile_%d.json" % OS.get_process_id()


func _exit_tree() -> void:
	if FileAccess.file_exists(SaveState.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveState.profile_path))


func _ready() -> void:
	call_deferred("_entry")


func _entry() -> void:
	var shot_dir_v8 := OS.get_environment("CAPTURE_V8_SHOTS_DIR")
	if not shot_dir_v8.is_empty():
		await _capture_v8_visual_qa_shots(shot_dir_v8)
		get_tree().quit(0)
		return
	var shot_dir_rooms := OS.get_environment("CAPTURE_ROOMS_DIR")
	if not shot_dir_rooms.is_empty():
		await _capture_14_rooms_qa(shot_dir_rooms)
		get_tree().quit(0)
		return
	var shot_dir_v7 := OS.get_environment("CAPTURE_V7_SHOTS_DIR")
	if not shot_dir_v7.is_empty():
		await _capture_v7_visual_qa_shots(shot_dir_v7)
		get_tree().quit(0)
		return
	var shot_dir_v6 := OS.get_environment("CAPTURE_V6_SHOTS_DIR")
	if not shot_dir_v6.is_empty():
		await _capture_v6_visual_qa_shots(shot_dir_v6)
		get_tree().quit(0)
		return
	var shot_dir := OS.get_environment("CAPTURE_V5_SHOTS_DIR")
	if shot_dir.is_empty():
		shot_dir = OS.get_environment("CAPTURE_V4_SHOTS_DIR")
	if shot_dir.is_empty():
		shot_dir = OS.get_environment("CAPTURE_V3_SHOTS_DIR")
	if not shot_dir.is_empty():
		await _capture_visual_qa_shots(shot_dir)
		for source in SynthAudio.get_children():
			if source is AudioStreamPlayer or source is AudioStreamPlayer3D:
				source.stop()
		await get_tree().create_timer(.25).timeout
		get_tree().quit(0)
		return
	await _run_all_tests()


func _collect_hud_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect_hud_texts(c, out)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _settle_ui(sec: float = 0.35) -> void:
	await get_tree().create_timer(sec).timeout
	await _wait_frames(4)


func _save_shot(shot_dir: String, filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	img.save_png(shot_dir.path_join(filename))
	print("SAVED_SHOT: ", filename, " (", img.get_width(), "x", img.get_height(), ")")


func _capture_visual_qa_shots(shot_dir: String) -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(4)

	Loc.set_language("en")
	SaveState.reduce_motion = false
	SaveState.total_escapes = 0
	SaveState.best_escape_sec = 0.0
	SaveState.save_profile()

	var main_packed: PackedScene = load("res://scenes/main.tscn")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await _wait_frames(10)

	# 1. v5_menu.png — Live 3D Main Menu (no quick lang button on sidebar, crisp typography, upgraded Listener-07)
	session.hud._switch_menu_card("solo")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v5_menu.png")

	# 2. v5_touch_hud.png — Ward B-04 with Touch Controls enabled, item in slot 0, crouched MAKS, Top-Center Acoustic Scope, Static Minimap
	SaveState.tutorial_completed = true
	session.start_match(77707, SaveState.DIFF_NORMAL)
	session.hud.dismiss_tutorial()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	session.hud._set_touch_controls_visible(true)
	session.player.add_item_to_inventory("flare")
	session.player.add_item_to_inventory("screwdriver")
	session.player.add_item_to_inventory("medkit")
	session.player.select_slot(0)
	session.player.wounds = 1
	session.player.touch_cooling_off = true
	session.player.core_heat = .45
	session.player.known_safe_code = "4829"
	session.hud.refresh_inventory_bar()
	session.hud.update_objectives(false, false, false, false)

	session.player.global_position = Vector3(-24.8, 0.08, 23.0)
	session.player.rotation.y = 0.12
	session.player.head.rotation.x = -0.04
	if session.monster_director.stalker_node != null:
		session.monster_director.stalker_node.global_position = Vector3(25.0, 0.0, -8.0)

	NetRelay._handle_packet({"t": "peer_joined", "player_id": "P2", "callsign": "MAKS"})
	NetRelay._handle_packet({
		"t": "player_state",
		"player_id": "P2",
		"state": {"callsign": "MAKS", "pos": [-25.3, 0.0, 19.8], "yaw": 2.35, "crouch": true, "downed": false, "flash": true}
	})
	for _pulse_i in range(6):
		AcousticBus.emit_noise(session.player.global_position, 8.0, 0.62, "step")
		await get_tree().create_timer(0.06).timeout
		await _wait_frames(2)
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v5_touch_hud.png")
	session.player.touch_cooling_off = false
	session.player.wounds = 0

	# 3. v5_locker_peek.png — Hiding inside loc_ward locker looking out into Ward B-04 through iron louvers
	NetRelay._handle_packet({"t": "peer_left", "player_id": "P2"})
	session.hud._set_touch_controls_visible(false)
	var lk_ward: Dictionary = session._lockers["loc_ward"]
	lk_ward["occupied"] = true
	var lk_piv := lk_ward.get("door_pivot") as Node3D
	if is_instance_valid(lk_piv):
		lk_piv.rotation.y = 0.14
	session.player.enter_locker("loc_ward", lk_ward["inside_pos"], float(lk_ward["look_yaw"]))
	var orig_patrol_spd := session.monster_director.patrol_speed
	var orig_chase_spd := session.monster_director.chase_speed
	if session.monster_director.stalker_node != null:
		session.monster_director.patrol_speed = 0.0
		session.monster_director.state = MonsterDirector.STATE_PATROL
		session.monster_director.stalker_node.global_position = Vector3(-24.2, 0.0, 23.2)
		session.monster_director.stalker_node.rotation.y = PI * 0.55
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v5_locker_peek.png")

	# 4. v5_corridor_clean.png — Long shot down West Ring Corridor checking distant two-tone walls (zero stripes)
	session.player.exit_locker(lk_ward["exit_pos"])
	lk_ward["occupied"] = false
	if is_instance_valid(lk_piv):
		lk_piv.rotation.y = 0.0
	if session.monster_director.stalker_node != null:
		session.monster_director.stalker_node.global_position = Vector3(25.0, 0.0, -8.0)
	session.player.global_position = Vector3(-15.6, 0.08, 13.8)
	session.player.rotation.y = 0.08
	session.player.head.rotation.x = -0.02
	session.player.flashlight_on = true
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v5_corridor_clean.png")

	# 5. v5_biolab_wounded.png — Bio-Lab chase with upgraded Listener-07 + player.wounds = 1 (Side signal interference)
	session.hud._dossier_pinned = false
	session.hud._dossier_peek_timer = 0.0
	session.hud._dossier_card.visible = false
	session.player.global_position = Vector3(-4.2, 0.08, 2.8)
	session.player.rotation.y = 0.25
	session.player.head.rotation.x = 0.02
	session.player.wounds = 1
	session.player.select_slot(0)
	if session.monster_director.stalker_node != null:
		session.monster_director.chase_speed = 0.0
		session.monster_director.stalker_node.global_position = Vector3(-5.0, 0.0, -0.4)
		session.monster_director.stalker_node.rotation.y = PI - 0.22
		session.monster_director.state = MonsterDirector.STATE_CHASE
	await _settle_ui(0.65)
	await _save_shot(shot_dir, "v5_biolab_wounded.png")
	session.monster_director.chase_speed = orig_chase_spd
	session.monster_director.patrol_speed = orig_patrol_spd

	Loc.set_language("en")
	SaveState.difficulty = SaveState.DIFF_NORMAL
	SaveState.callsign = "SURVIVOR"
	SaveState.reduce_motion = false
	SaveState.tutorial_completed = false
	SaveState.save_profile()
	session.queue_free()
	await _wait_frames(2)


func _capture_v6_visual_qa_shots(shot_dir: String) -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(4)

	Loc.set_language("en")
	SaveState.reduce_motion = false
	SaveState.total_escapes = 0
	SaveState.best_escape_sec = 0.0
	SaveState.save_profile()

	var main_packed: PackedScene = load("res://scenes/main.tscn")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await _wait_frames(10)

	# 1. v6_menu.png — Main Menu confirming 2-line subtitle without · and grotesque Listener-07 idle hunch
	session.hud._switch_menu_card("solo")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	await _settle_ui(0.55)
	await _save_shot(shot_dir, "v6_menu.png")

	# 2. v6_hud_clean.png — Gameplay Ward B-04 confirming clean Top-Right minimap with ZERO indicators next to/under it
	SaveState.tutorial_completed = true
	session.start_match(77707, SaveState.DIFF_NORMAL)
	session.hud.dismiss_tutorial()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	session.hud._set_touch_controls_visible(false)
	session.player.add_item_to_inventory("flare")
	session.player.add_item_to_inventory("screwdriver")
	session.player.select_slot(0)
	session.hud.refresh_inventory_bar()
	session.hud.update_objectives(false, false, false, false)

	session.player.global_position = Vector3(-24.8, 0.08, 23.0)
	session.player.rotation.y = 0.12
	session.player.head.rotation.x = -0.04
	session.player.flashlight_on = true
	if session.monster_director.stalker_node != null:
		session.monster_director.stalker_node.global_position = Vector3(25.0, 0.0, -8.0)
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v6_hud_clean.png")

	# 3. v6_chase_panic.png — Central Bio-Lab STATE_CHASE with Listener-07 mid-Run lunge + Chase Panic VFX
	session.hud._dossier_pinned = false
	session.hud._dossier_peek_timer = 0.0
	session.hud._dossier_card.visible = false
	session.player.global_position = Vector3(-4.2, 0.08, 2.8)
	session.player.rotation.y = 0.25
	session.player.head.rotation.x = 0.03
	session.player.wounds = 0
	session.player.flashlight_on = true
	session.player.select_slot(0)
	var orig_patrol_spd := session.monster_director.patrol_speed
	var orig_chase_spd := session.monster_director.chase_speed
	if session.monster_director.stalker_node != null:
		session.monster_director.chase_speed = 0.0
		session.monster_director.patrol_speed = 0.0
		session.monster_director.stalker_node.global_position = Vector3(-5.0, 0.0, -0.3)
		var to_p := session.player.global_position - session.monster_director.stalker_node.global_position
		session.monster_director.stalker_node.rotation.y = atan2(-to_p.x, -to_p.z) + 0.16
		session.monster_director.state = MonsterDirector.STATE_CHASE
		session.monster_director._state_timer = 5.0
		session.monster_director._current_path = [session.player.global_position]
		session.monster_director._play_anim("run")
		if session.monster_director.anim_player != null:
			session.monster_director.anim_player.advance(0.28)
	await _settle_ui(0.75)
	await _save_shot(shot_dir, "v6_chase_panic.png")
	session.monster_director.chase_speed = orig_chase_spd
	session.monster_director.patrol_speed = orig_patrol_spd

	Loc.set_language("en")
	SaveState.difficulty = SaveState.DIFF_NORMAL
	SaveState.callsign = "SURVIVOR"
	SaveState.reduce_motion = false
	SaveState.tutorial_completed = false
	SaveState.save_profile()
	session.queue_free()
	await _wait_frames(2)


func _capture_14_rooms_qa(shot_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(4)
	Loc.set_language("ru")
	SaveState.tutorial_completed = true
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await _wait_frames(6)
	session.start_match(77707, SaveState.DIFF_PRACTICE)
	session.hud.dismiss_tutorial()
	session.hud._set_touch_controls_visible(false)
	session.hud.visible = false
	session.player.flashlight_on = true
	await _wait_frames(4)
	var shots := [
		["01_ward_b04.png", Vector3(-24.8, 0.08, 18.2), Vector3(-25.0, 1.0, 26.5)],
		["02_canteen_b05.png", Vector3(-11.0, 0.08, 17.5), Vector3(-11.0, 1.0, 26.8)],
		["03_triage_p01.png", Vector3(4.5, 0.08, 17.8), Vector3(1.5, 1.0, 25.5)],
		["03b_triage_bay.png", Vector3(4.2, 0.08, 20.5), Vector3(10.0, 1.0, 26.0)],
		["04_warehouse_s04.png", Vector3(23.0, 0.08, 18.2), Vector3(25.5, 1.0, 26.0)],
		["05_surgery_x01.png", Vector3(-20.0, 0.08, 7.2), Vector3(-26.5, 1.1, 12.2)],
		["06_morgue_m02.png", Vector3(-20.0, 0.08, -6.0), Vector3(-28.5, 1.0, -5.8)],
		["07_cryo_k03.png", Vector3(-17.5, 0.08, -19.5), Vector3(-29.5, 1.1, -22.5)],
		["08_airlock_sh00.png", Vector3(0.0, 0.08, -18.5), Vector3(0.0, 1.3, -27.5)],
		["09_substation_e380.png", Vector3(18.5, 0.08, -20.0), Vector3(29.0, 1.1, -23.5)],
		["10_security_o01.png", Vector3(26.5, 0.08, -8.5), Vector3(21.4, 1.0, -1.5)],
		["10b_security_desk.png", Vector3(26.2, 0.08, -7.2), Vector3(22.0, 1.0, -13.5)],
		["11_decon_d02.png", Vector3(24.5, 0.08, 7.5), Vector3(21.5, 1.0, 1.2)],
		["12_biolab_c07.png", Vector3(-5.0, 0.08, -7.2), Vector3(-5.0, 1.1, 4.5)],
		["13_obs_c08.png", Vector3(5.0, 0.08, 6.2), Vector3(5.0, 1.1, -5.0)],
		["14_ring_west.png", Vector3(-14.8, 0.08, 8.5), Vector3(-12.5, 1.1, -4.5)],
	]
	for sh in shots:
		var p: Vector3 = sh[1]
		var look: Vector3 = sh[2]
		session.player.global_position = p
		var d := look - (p + Vector3(0, 1.59, 0))
		session.player.rotation.y = atan2(-d.x, -d.z)
		session.player.head.rotation.x = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.6)
		await _wait_frames(4)
		await _save_shot(shot_dir, sh[0])
	session.queue_free()
	await _wait_frames(2)


func _capture_v7_visual_qa_shots(shot_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(6)

	Loc.set_language("en")
	SaveState.reduce_motion = false
	SaveState.total_escapes = 0
	SaveState.best_escape_sec = 0.0
	SaveState.save_profile()

	var main_packed: PackedScene = load("res://scenes/main.tscn")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await _wait_frames(10)

	# 1. v7_menu_copy.png — Main Menu showing humanized copy (clean 2-line subtitle, clean buttons)
	session.hud._switch_menu_card("solo")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	await _settle_ui(0.55)
	await _save_shot(shot_dir, "v7_menu_copy.png")

	# 2. v7_scary_run.png — Listener-07 mid-chase playing Run in a corridor with reaching/slashing arms
	SaveState.tutorial_completed = true
	session.start_match(77707, SaveState.DIFF_NORMAL)
	session.hud.dismiss_tutorial()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	session.hud._set_touch_controls_visible(false)
	session.hud._dossier_pinned = false
	session.hud._dossier_peek_timer = 0.0
	session.hud._dossier_card.visible = false

	session.player.global_position = Vector3(-14.2, 0.08, 4.2)
	session.player.rotation.y = 0.05
	session.player.head.rotation.x = 0.02
	session.player.flashlight_on = true
	session.player.wounds = 0
	session.player.select_slot(0)

	var md := session.monster_director
	var orig_patrol_spd := md.patrol_speed
	var orig_chase_spd := md.chase_speed
	if md.stalker_node != null:
		md.chase_speed = 0.0
		md.patrol_speed = 0.0
		md.stalker_node.global_position = Vector3(-14.3, 0.0, 0.7)
		var to_p := session.player.global_position - md.stalker_node.global_position
		md.stalker_node.rotation.y = atan2(-to_p.x, -to_p.z) + 0.10
		md.state = MonsterDirector.STATE_CHASE
		md._state_timer = 6.0
		md._current_path = [session.player.global_position]
		md._play_anim("run")
		if md.anim_player != null:
			md.anim_player.advance(0.32)
	await _settle_ui(0.65)
	await _save_shot(shot_dir, "v7_scary_run.png")

	# 3. v7_jumpscare.png — Actual in-game jumpscare (~0.25s mid-lunge via trigger_jumpscare_pose + _play_catch_jumpscare)
	md.chase_speed = orig_chase_spd
	md.patrol_speed = orig_patrol_spd
	session.player.global_position = Vector3(-14.2, 0.08, 3.8)
	session.player.rotation.y = 0.0
	session.player.head.rotation.x = -0.35
	session.player.flashlight_on = true
	session.player.wounds = 0
	if md.stalker_node != null:
		md.stalker_node.global_position = Vector3(-14.2, 0.0, 2.5)
	session._on_local_player_caught()
	await get_tree().create_timer(0.25).timeout
	await _save_shot(shot_dir, "v7_jumpscare.png")

	Loc.set_language("en")
	SaveState.difficulty = SaveState.DIFF_NORMAL
	SaveState.callsign = "SURVIVOR"
	SaveState.reduce_motion = false
	SaveState.tutorial_completed = false
	SaveState.save_profile()
	session.queue_free()
	await _wait_frames(2)


func _capture_v8_visual_qa_shots(shot_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(6)

	Loc.set_language("ru")
	SaveState.language_confirmed = true
	SaveState.reduce_motion = false
	SaveState.callsign = "R1LAUN"
	SaveState.callsign_set = true
	SaveState.robot_skin = 0
	SaveState.save_profile()

	var main_packed: PackedScene = load("res://scenes/main.tscn")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await _wait_frames(10)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# 1. Main Menu (shifted right, no How to Play button)
	await _settle_ui(0.45)
	await _save_shot(shot_dir, "v8_01_main_menu.png")

	# 2. Co-op Identity & Skin Gate with live 3D avatar on right
	session.hud._switch_menu_card("coop")
	for _i in range(36):
		session._update_menu(0.05)
		await get_tree().process_frame
	await _settle_ui(0.35)
	await _save_shot(shot_dir, "v8_02_coop_gate.png")

	# 3. Co-op 3-button Hub (Quick Start red, Join, Create)
	session.hud._card_coop.confirm_name_gate("R1LAUN")
	for _i in range(36):
		session._update_menu(0.05)
		await get_tree().process_frame
	await _settle_ui(0.35)
	await _save_shot(shot_dir, "v8_03_coop_hub.png")

	# 4. Co-op Join subview (list + private code)
	session.hud._card_coop.set_subview("join")
	session.hud._card_coop.show_rooms([
		{"code": "AB12", "host": "STALKER", "count": 2},
		{"code": "XY99", "host": "MAKS", "count": 1}
	])
	await _settle_ui(0.25)
	await _save_shot(shot_dir, "v8_04_coop_join.png")

	# 5. Co-op Create subview (Open without code plate, Closed with code plate)
	session.hud._card_coop.set_subview("create")
	session.hud._card_coop._set_listed(true)
	await _settle_ui(0.20)
	await _save_shot(shot_dir, "v8_05a_coop_create_open.png")
	session.hud._card_coop._set_listed(false)
	await _settle_ui(0.20)
	await _save_shot(shot_dir, "v8_05_coop_create.png")

	# 6. Gameplay Touch HUD (exact mockup + multi-line goal toast + chat feed + heat bar + flashlight battery + corpse)
	SaveState.tutorial_completed = true
	session.start_match(77707, SaveState.DIFF_PRACTICE)
	session.hud.dismiss_tutorial()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	session.hud._set_touch_controls_visible(true)
	session.player.global_position = Vector3(-15.2, 0.08, 12.0)
	session.player.rotation.y = 0.05
	session.player.head.rotation.x = -0.05
	session.player.battery_charge = 0.65
	session.player.core_heat = 0.55
	session.player.flashlight_on = true
	session.player.add_item_to_inventory("crowbar")
	session.player.add_item_to_inventory("medkit")
	session.player.select_slot(0)
	session.hud.show_toast(Loc.t("START_GOAL_TOAST"))
	session.hud.add_chat_message("MAKS", "Ключ в офисе охраны!", false)
	session.hud.add_chat_message("R1LAUN", "Иду к северному шлюзу", true)
	session._spawn_dead_corpse(1, Vector3(-15.1, 0.0, 8.8), 0.4, "ALEX")
	await _settle_ui(0.35)
	await _save_shot(shot_dir, "v8_06_hud_gameplay.png")

	# 6b. Gameplay Touch HUD with Chat composer OPEN
	session.hud.toggle_chat_input(true)
	session.hud._chat_input.text = "Встречаемся у шлюза!"
	await _settle_ui(0.20)
	await _save_shot(shot_dir, "v8_06b_hud_chat_open.png")
	session.hud.toggle_chat_input(false)

	# 7. Pause Menu Main (4 buttons + separate Invite Friend button below in Co-op)
	NetRelay.room_code = "QWER"
	session.hud.toggle_pause_modal(true)
	await _settle_ui(0.25)
	await _save_shot(shot_dir, "v8_07_pause_main.png")
	NetRelay.room_code = ""

	# 8. Pause Settings -> Mic tab (3 mode buttons + 0-200% sensitivity centered at 100%)
	session.hud._set_pause_subview("settings")
	session.hud._set_pause_settings_tab("mic")
	await _settle_ui(0.25)
	await _save_shot(shot_dir, "v8_08_pause_mic.png")

	# 9. Pause How to Play (4-page manual)
	session.hud._set_pause_subview("how")
	await _settle_ui(0.25)
	await _save_shot(shot_dir, "v8_09_pause_how.png")

	session.queue_free()
	await _wait_frames(2)


func _test_listener_motion() -> void:
	var actor := MonsterDirector.new()
	add_child(actor)
	actor.spawn_stalker(Vector3.ZERO, SaveState.DIFF_NORMAL, [], [], [], {})
	var player := actor.anim_player
	var rig := actor._find_skeleton(actor.stalker_node)
	var clips := ["Idle", "Walk", "Stalk", "Run", "Listen", "Alert", "Echolocate", "Inspect", "Stunned", "Attack"]
	var complete := player != null and rig != null
	for clip in clips:
		complete = complete and player.has_animation(clip)
	_assert(complete, "Listener rig contains the ten movement and reaction clips")
	if not complete:
		actor.free()
		return

	var timing := {"Alert": 0.55, "Echolocate": 1.75, "Inspect": 2.6, "Stunned": 5.5, "Attack": 0.85}
	for key in timing:
		var clip := player.get_animation(key)
		_assert(clip.loop_mode == Animation.LOOP_NONE and absf(clip.length - timing[key]) < 0.001, key + " plays once for the duration of the interaction")

	# Test the imported poses, including Blender -> glTF -> Godot axis conversion.
	for gait in MonsterDirector.GAITS:
		player.stop()
		player.play(actor._anim_map[gait])
		var drift := 0.0
		for foot in ["Foot.R", "Foot.L"]:
			var index := rig.find_bone(foot)
			var contact := 0.0 if foot == "Foot.R" else MonsterDirector.LEFT_CONTACT
			player.seek(contact * player.current_animation_length, true)
			var start := rig.get_bone_global_pose(index).origin
			drift = maxf(drift, absf(start.y - 0.105))
			for i in range(1, 6):
				var phase := i * 0.05
				player.seek((contact + phase) * player.current_animation_length, true)
				var ankle := rig.get_bone_global_pose(index).origin
				var expected := start + Vector3.BACK * phase * float(MonsterDirector.GAITS[gait]) / MonsterDirector.MODEL_SCALE
				drift = maxf(drift, ankle.distance_to(expected))
		_assert(drift < 0.015, "%s keeps both loaded soles planted (max drift %.1f mm)" % [gait, drift * 1000.0])

	actor._play_anim("walk", true)
	player.seek(player.current_animation_length * 0.22, true)
	actor._update_motion(1.0 / 60.0, "run", 0.0)
	var stopped := player.current_animation_position / player.current_animation_length
	actor._update_motion(1.0 / 60.0, "run", MonsterDirector.GAITS.run * 0.03)
	_assert(is_equal_approx(player.current_animation_position / player.current_animation_length, stopped), "Running pose holds between samples")
	for i in 4:
		actor._update_motion(1.0 / 60.0, "run", 0.0)
	var moving := player.current_animation_position / player.current_animation_length
	_assert(is_equal_approx(stopped, 0.22) and is_equal_approx(moving, 0.25), "Walk to run keeps phase and advances only by measured travel")

	actor._evaluate_hearing(Vector3(-6, 0, 0), 12.0)
	for i in 4:
		actor._physics_process(1.0 / 60.0)
	_assert(actor._anim_key == "alert" and absf(actor._model.global_rotation.y) < 0.05 and actor._pose.bearing > 0.65, "The lens leads the body towards a noise")
	for i in 24:
		actor._physics_process(1.0 / 60.0)
	_assert(absf(actor._model.global_rotation.y - PI / 2) < 0.02, "The body catches up to the sound bearing before pursuit")

	actor.stun_with_flare(Vector3.ZERO)
	for i in 120:
		actor._physics_process(1.0 / 60.0)
	var dark := actor._pose.aperture()
	for i in 162:
		actor._physics_process(1.0 / 60.0)
	_assert(dark < 0.15 and actor._pose.aperture() > 0.8, "The iris closes on overload and reopens before recovery")
	actor.stun_with_flare(Vector3.ZERO)
	actor._update_motion(1.0 / 60.0, "stunned")
	_assert(player.current_animation_position < 0.03, "A second flare restarts the recoil")

	var locker := Node3D.new()
	actor.add_child(locker)
	locker.position = Vector3(-1.8, 0, 0)
	actor.lockers_ref["test"] = {"node": locker, "exit_pos": Vector3(-0.62, 0, 0)}
	actor.begin_locker_inspection("test")
	for i in 72:
		actor._physics_process(1.0 / 60.0)
	var iris := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("Iris")).origin
	_assert(actor._anim_key == "inspect" and absf(iris.y - 1.59) < 0.10, "Inspection brings the eye level with the locker grille")
	_assert(actor._inspect_grace_timer <= 0.0 and is_equal_approx(actor._state_timer, 1.4), "Locker pose preserves the cooling and inspection timers")
	var left := rig.find_bone("Mask.L")
	var right := rig.find_bone("Mask.R")
	_assert(left >= 0 and right >= 0 and rig.get_bone_parent(rig.find_bone("Iris")) == left, "The working iris rides on its own hinged face plate")
	if left >= 0 and right >= 0:
		player.play("Attack", 0.0)
		player.seek(0.12, true)
		var shut_l := rig.get_bone_pose_rotation(left)
		var shut_r := rig.get_bone_pose_rotation(right)
		player.seek(0.28, true)
		_assert(shut_l.angle_to(rig.get_bone_pose_rotation(left)) > 0.28 and shut_r.angle_to(rig.get_bone_pose_rotation(right)) > 0.28, "Both sides of the grille open at contact")
		player.seek(0.70, true)
		player.play("Idle", 0.0)
		player.advance(0.1)
		_assert(shut_l.angle_to(rig.get_bone_pose_rotation(left)) < 0.01 and shut_r.angle_to(rig.get_bone_pose_rotation(right)) < 0.01, "Leaving Attack resets both face plates")
	actor.free()


func _test_microphone() -> void:
	# Inject mono frames in memory. Never open a physical input in the test suite.
	var bus := preload("res://scripts/autoload/acoustic_bus.gd").new()
	var packets: Array[PackedByteArray] = []
	var alerts: Array[Vector3] = []
	bus.voice_chunk_captured.connect(func(data, _level): packets.append(data))
	bus.noise_emitted.connect(func(pos, _radius, tag):
		if tag == "voice":
			alerts.append(pos)
	)
	var before := SaveState.mic_mode
	var old_sensitivity := SaveState.mic_sensitivity
	SaveState.mic_sensitivity = 1.0
	bus._mode = SaveState.MIC_AUTO
	var quiet := PackedFloat32Array()
	quiet.resize(1280)
	var speech := PackedFloat32Array()
	speech.resize(1280)
	for i in speech.size():
		speech[i] = 0.12 * sin(TAU * 500.0 * i / 16000.0)
	bus.set_context(bus.Context.TEST)
	bus._consume_samples(speech, 16000)
	_assert(bus.mic_available and bus.mic_level > 0.42 and packets.is_empty() and alerts.is_empty(), "Mic test shows first words without sending audio or attracting the monster")
	bus.set_context(bus.Context.LOBBY)
	bus._consume_samples(speech, 16000)
	_assert(packets.size() == 1 and alerts.is_empty(), "Lobby sends voice without in-world noise")
	var reference := packets[0][4]
	SaveState.mic_sensitivity = 0.5
	bus.set_context(bus.Context.MATCH)
	bus._consume_samples(speech, 16000)
	_assert(packets.size() == 2 and packets[1][4] < reference and bus.mic_level < bus.VOICE_ALERT_LEVEL and alerts.is_empty(), "Lower mic sensitivity reduces the transmitted signal and prevents an alert")
	bus.set_context(bus.Context.LOBBY)
	packets.clear()
	var whisper := PackedFloat32Array()
	whisper.resize(1280)
	whisper.fill(0.0072)
	bus._consume_samples(whisper, 16000)
	_assert(bus.mic_available and packets.is_empty() and bus.mic_level == 0.0, "A quiet input below the speech gate is still a working mic")
	SaveState.mic_sensitivity = 2.0
	bus._consume_samples(whisper, 16000)
	bus._consume_samples(speech, 16000)
	_assert(packets.size() == 2 and packets[0][4] > 128 and packets[1][4] > reference and bus.mic_level > 0.9, "Higher sensitivity opens the speech gate and boosts voice without restarting the mic")
	SaveState.mic_sensitivity = 1.0
	bus.set_context(bus.Context.MATCH)
	bus.set_listener_position(Vector3(3, 1, 5))
	packets.clear()
	for i in 30:
		bus._consume_samples(quiet, 16000)
	_assert(not bus.mic_available and bus.mic_state == bus.MicState.SILENT and packets.is_empty(), "Zero samples show no signal and never transmit in automatic mode")
	bus._consume_samples(speech, 16000)
	bus._consume_samples(speech, 16000)
	_assert(bus.mic_available and packets.size() == 2 and packets[0].size() == 640 and packets[0][0] != packets[0][4], "Recovered 16 kHz input produces playable 80 ms packets")
	_assert(alerts.size() == 1 and alerts[0] == Vector3(3, 1, 5) and bus.current_noise_level > 0.42, "Normal speech raises the meter and emits one rate-limited alert at the player")
	for rate in [44100, 48000]:
		packets.clear()
		bus._reset_packet()
		var tone := PackedFloat32Array()
		tone.resize(int(rate * 0.24))
		tone.fill(0.020)
		for offset in range(0, tone.size(), 997):
			bus._consume_samples(tone.slice(offset, offset + 997), rate)
		_assert(packets.size() == 3 and bus._net_chunk_buf.is_empty(), "Quiet voice at %d Hz survives fractional resampling across irregular polls" % rate)
	packets.clear()
	alerts.clear()
	bus._mode = SaveState.MIC_PTT
	SaveState.mic_mode = SaveState.MIC_PTT
	bus._consume_samples(speech, 16000)
	_assert(packets.is_empty() and alerts.is_empty(), "Push-to-talk blocks speech until held")
	bus.ptt_held = true
	bus._consume_samples(speech.slice(0, 640), 16000)
	bus.ptt_held = false
	_assert(packets.size() == 1 and packets[0].size() == 640 and packets[0][4] > 128 and packets[0][639] == 128, "Releasing push-to-talk finishes the last word with padded silence")
	bus._mode = SaveState.MIC_AUTO
	bus._consume_samples(speech.slice(0, 200), 16000)
	bus.set_context(bus.Context.IDLE)
	bus._consume_samples(speech, 16000)
	_assert(packets.size() == 1 and bus._net_chunk_buf.is_empty() and bus.mic_level == 0.0, "Leaving the session clears all pending voice and closes the gate")
	bus.free()
	SaveState.mic_mode = before
	SaveState.mic_sensitivity = old_sensitivity


func _test_voice_settings(session: GameSession) -> void:
	var hud := session.hud
	var old_mode := SaveState.mic_mode
	var old_gain := SaveState.mic_sensitivity
	var old_team := SaveState.voice_volume
	SaveState.mic_mode = SaveState.MIC_OFF
	AcousticBus.sync_mic_mode()
	var voice_bus := AudioServer.get_bus_index(&"Voice3D")
	var master := AudioServer.get_bus_volume_db(0)
	NetRelay._handle_packet({"t": "peer_joined", "player_id": "TEST_A", "callsign": "Ada"})
	hud.toggle_pause_modal(true)
	hud._set_pause_subview("settings")
	hud._set_pause_settings_tab("mic")
	var panel := hud._pause_voice
	NetRelay._handle_packet({"t": "peer_joined", "player_id": "TEST_B", "callsign": "Ben"})
	NetRelay._handle_packet({"t": "peer_joined", "player_id": "TEST_C", "callsign": "Cam"})
	_assert(panel.peer_rows.size() == 3 and panel.peer_rows["TEST_A"].title.text == "Ada", "Pause shows a volume control per teammate, including late arrivals")
	await _wait_frames(3)
	_assert(hud._pause_modal.size.y <= 720 and panel.team.slider.size.x > 300, "The full squad fits in the pause panel with room for touch sliders")
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.pressed = true
	touch.position = Vector2(0.0, 20.0)
	panel.mic.slider._gui_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = Vector2(panel.mic.slider.size.x, 20.0)
	panel.mic.slider._gui_input(drag)
	_assert(is_equal_approx(SaveState.mic_sensitivity, SaveState.MIC_SENSITIVITY_MIN), "A second finger cannot steal an active microphone slider")
	drag.index = touch.index
	panel.mic.slider._gui_input(drag)
	touch.pressed = false
	panel.mic.slider._gui_input(touch)
	_assert(is_equal_approx(SaveState.mic_sensitivity, SaveState.MIC_SENSITIVITY_MAX), "Native touch drag reaches the microphone slider's maximum without mouse emulation")
	var previous_language := Loc.current_lang
	Loc.set_language("ar")
	touch.pressed = true
	panel.mic.slider._gui_input(touch)
	_assert(panel.mic.slider.is_layout_rtl() and is_equal_approx(SaveState.mic_sensitivity, SaveState.MIC_SENSITIVITY_MAX), "Arabic mic slider reaches its maximum on the left")
	panel.mic.slider._gui_input(drag)
	touch.pressed = false
	panel.mic.slider._gui_input(touch)
	_assert(is_equal_approx(SaveState.mic_sensitivity, SaveState.MIC_SENSITIVITY_MIN), "Arabic mic slider drag follows the visible handle")
	Loc.set_language(previous_language)
	panel.mic.slider.value = 1.65
	panel.team.slider.value = 0.0
	_assert(AudioServer.is_bus_mute(voice_bus) and is_equal_approx(master, AudioServer.get_bus_volume_db(0)) and SaveState.mic_mode == SaveState.MIC_OFF, "Muting the team affects neither game sounds nor microphone mode")
	panel.team.slider.value = 1.5
	_assert(not AudioServer.is_bus_mute(voice_bus) and is_equal_approx(AudioServer.get_bus_volume_db(voice_bus), linear_to_db(1.5)), "Boosting team voice changes only the shared lobby and match voice bus")
	var a: RemoteListener = session.remote_listeners["TEST_A"]
	var b: RemoteListener = session.remote_listeners["TEST_B"]
	var packet := PackedByteArray()
	packet.resize(AcousticBus.VOICE_PACKET_SAMPLES)
	packet.fill(154)
	a.play_voice_packet(packet)
	panel.peer_rows["TEST_A"].slider.value = 0.0
	a.play_voice_packet(packet, 1.0, true)
	b.play_voice_packet(packet)
	_assert(not a._voice_player.playing and not a._lobby_voice.playing and b._voice_player.playing, "Individual mute stops buffered audio and rejects new packets only for the selected teammate")
	panel.peer_rows["TEST_A"].slider.value = 1.75
	a.play_voice_packet(packet)
	a._process(0.1)
	_assert(a._voice_player.playing and is_equal_approx(a._voice_player.max_db, 6.0 + linear_to_db(1.75)) and is_equal_approx(a._lobby_voice.volume_db, linear_to_db(1.75)) and is_zero_approx(b._lobby_voice.volume_db), "Per-player boost is independent and survives spatial voice updates")
	NetRelay._handle_packet({"t": "peer_left", "player_id": "TEST_A"})
	_assert(not panel.peer_rows.has("TEST_A") and panel.peer_rows.size() == 2, "Departed teammates leave the mixer")
	hud.toggle_pause_modal(false)
	SaveState.mic_sensitivity = 1.0
	SaveState.voice_volume = 1.0
	SaveState.set_peer_volume("TEST_A", 1.0)
	SaveState.load_profile()
	_assert(is_equal_approx(SaveState.mic_sensitivity, 1.65) and is_equal_approx(SaveState.voice_volume, 1.5) and is_equal_approx(SaveState.peer_volume("TEST_A"), 1.75), "Closing pause saves input, team and per-player levels to the local profile")
	NetRelay.leave_room()
	SaveState.set_peer_volume("TEST_A", 1.0)
	SaveState.mic_mode = old_mode
	SaveState.mic_sensitivity = old_gain
	SaveState.voice_volume = old_team
	SaveState.save_profile()


func _test_facility(session: GameSession) -> void:
	var first := _supplies(session)
	for clip in ["menu_theme","chase_theme","listener_voice"]:
		var sound := SynthAudio._ensure_clip_loaded(clip)
		_assert(sound.get_length()>7.0 and (clip == "listener_voice" or sound.loop_mode == AudioStreamWAV.LOOP_FORWARD), "Audio imported and configured: "+clip)
	session.start_match(55501,SaveState.DIFF_PRACTICE)
	_assert(first == _supplies(session), "Same seed gives all peers identical furniture contents and starter positions")
	session.start_match(55502,SaveState.DIFF_PRACTICE)
	_assert(first != _supplies(session), "Different seed changes the loot layout")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var misses := []
	for cid in session._cabinets:
		var c: Dictionary = session._cabinets[cid]
		var center: Vector3 = c.node.global_position + Vector3.UP*(.98 if cid.begins_with("desk_") else .63)
		if not _reachable(session,center,"cabinet_id",cid):
			misses.append(cid)
		session._open_cabinet(cid,false)
	_assert(misses.is_empty(), "All drawers have a reachable interaction ray %s" % [misses])
	await get_tree().physics_frame
	misses.clear()
	var solid := false
	var mission := []
	for pid in session._world_pickups:
		var p: Dictionary = session._world_pickups[pid]
		if p.item_id in ["crowbar","cutters","code_note","fuse"]:
			mission.append(p.item_id)
		var body := p.node.find_children("*","StaticBody3D",true,false)[0] as StaticBody3D
		solid = solid or (body.collision_layer & session.player.collision_mask) != 0
		if not _reachable(session,body.global_position,"pickup_id",pid):
			misses.append(pid)
	mission.sort()
	_assert(mission == ["code_note","crowbar","cutters","fuse"], "Random storage has one of every mission item")
	_assert(not solid and misses.is_empty(),"Pickup rays work without player collision %s" % [misses])
	for pid in session._world_pickups.keys():
		if session._world_pickups[pid].item_id == "crowbar":
			var at: Vector3 = session._world_pickups[pid].node.global_position
			var leave_pos := Vector3(-14.5, 0.0, 4.2)
			NetRelay._handle_packet({"t": "peer_joined", "player_id": "LEAVER", "callsign": "LEAVER"})
			NetRelay._handle_packet({"t": "player_state", "player_id": "LEAVER", "state": {"callsign": "LEAVER", "pos": [leave_pos.x, leave_pos.y, leave_pos.z]}})
			session._take_pickup(pid, "LEAVER")
			session._on_peer_removed("LEAVER")
			var drop_pid := "drop_LEAVER_crowbar"
			var dropped_ok := session._world_pickups.has(drop_pid) and Vector2(session._world_pickups[drop_pid].node.global_position.x - leave_pos.x, session._world_pickups[drop_pid].node.global_position.z - leave_pos.z).length() < 0.1
			_assert(dropped_ok and at.distance_to(leave_pos) > 1.0, "A disconnected carrier drops critical equipment at their exact leave position (not original pickup spawn)")
	session.player.add_item_to_inventory("screwdriver")
	session._open_vent_hatch(session._vents.keys()[0],true,false)
	_assert(session.player.get_equipped_item() == "screwdriver","Driver stays until the last vent")
	for v in session._vents:
		session._open_vent_hatch(v,true,false)
	_assert(session.player.get_equipped_item().is_empty() and session.player._held_mesh == null, "Final vent clears held tool and inventory")
	session._read_note(false)
	var strip := session.player.known_safe_code
	_assert(strip[1]+strip[3]+strip[0]+strip[2] == session.safe_code,"Punch tape decodes in keypad order")
	session.player.add_item_to_inventory("fuse")
	session._generator_pad = true
	session._on_safe_code_submitted("0000")
	_assert(not session.power_restored and session.player.get_equipped_item() == "fuse","Wrong relay code keeps fuse")
	session._on_safe_code_submitted(session._power_riddle()[1])
	_assert(session.power_restored and session.player.get_equipped_item().is_empty(),"Solo circuit solution consumes fuse and restores power")
	session._on_remote_event("other","match_snapshot",{"recipient":"another","seed":123})
	_assert(session.current_seed == 55502,"Late join does not reset existing clients")
	session.power_restored = false
	session._prime_generator(SaveState.player_id)
	session._interact_exit_gate("")
	_assert(session.power_restored,"Last survivor can close a pending relay")
	var h := session.hud
	h._is_touch_device = true
	h.hide()
	session.player.is_dead = true
	h._set_touch_controls_visible(true)
	session.player.is_dead = false
	h.show_gameplay_hud()
	_assert(h.visible and h._btn_fan.visible and h._joy_base.visible,"New mobile match restores HUD after spectator or catch")
	h._is_touch_device = false
	h._set_touch_controls_visible(false)


func _supplies(session: GameSession) -> Array:
	var items := []
	for c in session._cabinets.values():
		items.append(c.loot_item)
	for p in session._world_pickups.values():
		items.append(p.node.position)
	return items


func _reachable(session: GameSession, at: Vector3, key: String, id: String) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CapsuleShape3D.new()
	query.shape.height = 1.6
	query.shape.radius = .3
	query.collision_mask = 1|16
	for n in 16:
		var origin := at + Vector3.RIGHT.rotated(Vector3.UP,n*PI/8)*1.45
		origin.y = 1.59
		query.transform = Transform3D(Basis.IDENTITY,origin-Vector3.UP*.75)
		if not session.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			continue
		var hit := session._raycast_interactable(origin,origin.direction_to(at))
		if hit != null and hit.has_meta(key) and hit.get_meta(key) == id:
			return true
	return false


func _run_all_tests() -> void:
	print("=== DEAD DECIBEL v4.1 // GODOT 4 AUTOMATED VERIFICATION ===")

	_assert(Loc != null and SaveState != null and SynthAudio != null and AcousticBus != null and NetRelay != null, "All 5 core Autoload singletons initialized")

	_test_microphone()
	AcousticBus._has_headset = false
	var speaker_gate := AcousticBus._speaker_threshold(.0035,.36,.03)
	var tail_gate := AcousticBus._speaker_threshold(.0035,0,.084)
	AcousticBus._has_headset = true
	_assert(speaker_gate > tail_gate and tail_gate > .009 and is_equal_approx(AcousticBus._speaker_threshold(.0035,.5,.03),.0035),"Speaker guard covers delayed playback, bypasses headsets")
	AcousticBus._has_headset = false
	AcousticBus._speaker_peak = 0
	_assert(not AcousticBus._allow_godot_input_for_os("Android") and AcousticBus._allow_godot_input_for_os("Windows") and AcousticBus._allow_godot_input_for_os("macOS"), "Android blocks buggy Godot OpenSL get_input_frames fallback while desktop keeps it")
	var rescue_sh := load("res://assets/shaders/rescue_outline.gdshader") as Shader
	_assert(rescue_sh != null and not rescue_sh.code.contains("for (") and not rescue_sh.code.contains("cos(") and not rescue_sh.code.contains("sin("), "Rescue outline shader uses unrolled mobile-safe taps without loops or trig")

	# 1. Localization RU & EN
	Loc.set_language("ru")
	_assert(Loc.t("GAME_TITLE") == "МЁРТВЫЙ ДЕЦИБЕЛ", "Russian localization active")
	Loc.set_language("en")
	_assert(Loc.t("GAME_TITLE") == "DEAD DECIBEL", "English localization active")
	Loc.set_language("ru")

	# 2. Verify all 36 Blender 5.3 .glb 3D Models & Skeletal Animations
	var models := [
		"monster_stalker", "survivor_hazmat", "locker_metal", "desk_hide", "door_heavy",
		"exit_airlock", "cabinet_search", "safe_wall", "generator_panel",
		"item_crowbar", "item_cutters", "item_fuse", "item_key", "item_code_note",
		"item_bottle", "item_syringe", "item_battery", "item_flare", "item_medkit", "item_screwdriver",
		"prop_gurney", "prop_barrel", "prop_ceiling_lamp", "prop_pipes",
		"prop_shelving_rack", "prop_lab_bench", "prop_computer_terminal", "prop_medical_curtain",
		"prop_iv_drip", "prop_wheelchair", "prop_corpse_bag", "prop_filing_tall",
		"prop_vent_hatch", "prop_pa_intercom", "prop_glass_shards", "prop_holding_cage"
	]
	for m in models:
		var scn := AssetLibrary.get_model_scene(m)
		_assert(scn != null, "Blender 3D .glb model imported: " + m)

	var test_stalker := AssetLibrary.instantiate_model("monster_stalker")
	var stalker_anim := AssetLibrary.find_animation_player(test_stalker)
	_assert(stalker_anim != null and stalker_anim.get_animation_list().size() >= 4, "Listener-07 has baked skeletal animations: " + str(stalker_anim.get_animation_list() if stalker_anim else []))
	test_stalker.free()
	_test_listener_motion()

	var test_surv := AssetLibrary.instantiate_model("survivor_hazmat")
	var surv_anim := AssetLibrary.find_animation_player(test_surv)
	var surv_anims := surv_anim.get_animation_list() if surv_anim != null else PackedStringArray()
	var has_crouch_anim := false
	var has_downed_anim := false
	for aname in surv_anims:
		var norm := str(aname).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		if norm.contains("crouch"):
			has_crouch_anim = true
		if norm.contains("downed"):
			has_downed_anim = true
	_assert(surv_anim != null and surv_anims.size() >= 5 and has_crouch_anim and has_downed_anim, "survivor_hazmat.glb has >= 5 baked animations including crouch & downed: " + str(surv_anims))
	test_surv.free()

	# 3. Verify all 18 UI & Inventory 2D Icons
	var icons := [
		"item_crowbar", "item_cutters", "item_fuse", "item_key", "item_code_note",
		"item_bottle", "item_syringe", "item_battery", "item_flare", "item_medkit", "item_screwdriver",
		"ui_hand", "ui_flashlight", "ui_crouch", "ui_drop", "ui_run", "ui_breath", "ui_journal"
	]
	for ic in icons:
		_assert(AssetLibrary.get_icon(ic) != null, "Crisp 2D UI icon loaded: " + ic)

	# 4. Verify Expanded Procedural Horror Audio Bank (27 clips)
	var clips := [
		"ambient_drone", "ui_click", "step_tile", "monster_step", "monster_snarl",
		"monster_roar", "catch_slam", "jumpscare_screech", "heartbeat", "door_creak", "locker_clang",
		"drawer_slide", "item_pickup", "item_clatter", "bottle_shatter",
		"plank_rip", "wire_snip", "generator_on", "padlock_open", "victory_airlock",
		"echolocate_click", "glass_crunch", "wheelchair_squeak", "pa_siren",
		"flare_stun", "door_smash", "vent_open"
	]
	for c in clips:
		_assert(SynthAudio.clips.has(c) and SynthAudio.clips[c] is AudioStreamWAV, "Synthesized horror SFX ready: " + c)

	for vc in ["menu_theme", "monster_click_idle", "monster_breath_rasp"]:
		_assert(SynthAudio.clips.has(vc) and SynthAudio.clips[vc] is AudioStreamWAV, "v5 Audio clip ready: " + vc)
	SynthAudio.set_menu_music(true)
	SynthAudio.set_menu_music(false)
	_assert(SynthAudio.has_method("set_menu_music"), "SynthAudio.set_menu_music(true/false) executes cleanly")
	_assert(NetRelay.normalize_relay_url("https://demo.trycloudflare.com") == "wss://demo.trycloudflare.com", "NetRelay.normalize_relay_url converts https:// to wss://")

	# 5. Instantiate Main Scene -> Verify Live 3D Main Menu Diorama
	var main_packed: PackedScene = load("res://scenes/main.tscn")
	_assert(main_packed != null, "main.tscn loaded")
	var session: GameSession = main_packed.instantiate() as GameSession
	get_tree().root.add_child(session)
	await get_tree().process_frame

	var browser = session.hud._card_coop
	var original_mode: int = browser.mode
	browser.mode = browser.WIFI
	_assert(browser.beacon_address("192.168.1.2", 49020.0) == "ws://192.168.1.2:49020", "Wi-Fi discovery formats JSON ports as integers")
	_assert(browser.beacon_address("192.168.1.2", 70000.0).is_empty(), "Wi-Fi discovery rejects invalid ports")
	_assert(not browser.valid_address("ws://192.168.1.2:80@outside.example"), "Wi-Fi invitations stay on the LAN")
	browser.mode = browser.ONLINE
	var server := "wss://game.example"
	_assert(browser.parse_invite(server).code == "", "A bare server address opens the lobby list")
	_assert(browser.parse_invite(server + "#ABCD") == {"address":server, "code":"ABCD"}, "Full invitation selects server and lobby")
	browser.mode = original_mode

	_assert(session.phase == GameSession.Phase.MAIN_MENU, "Game boots into Live 3D Main Menu")
	_assert(session._menu_cam != null and session._menu_stalker != null, "3D Main Menu horror corridor diorama & Listener-07 active")
	if DisplayServer.get_name() == "headless":
		var previous_mode := SaveState.mic_mode
		SaveState.mic_mode = SaveState.MIC_OFF
		NetRelay.room_code = "TEST"
		NetRelay._handle_packet({"t": "peer_joined", "player_id": "SPEAKER"})
		session.hud._switch_menu_card("coop")
		browser.refresh_texts()
		session._update_menu(.1)
		_assert(session._briefing._actors.size() == 2 and browser._lobby_area.visible and not session.hud._menu_nav.visible, "Lobby has exactly the joined crew and compact actions")
		var shell := session._briefing.get_node("BriefingShell/BatchedArchitecture")
		var tiled_floor := false
		for mesh: MeshInstance3D in shell.get_children():
			if mesh.material_override == AssetLibrary.get_world_material("floor"):
				var arrays := mesh.mesh.surface_get_arrays(0)
				var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var correct := 0
				for vertex in positions.size():
					if normals[vertex].y > .99:
						var p := positions[vertex]
						if uv[vertex].is_equal_approx(Vector2(p.x,p.z)*.48):
							correct += 1
				tiled_floor = correct == 6
		_assert(tiled_floor, "Briefing floor uses the same tile density on both axes as the bunker")
		var header: Control = browser.heading.get_parent()
		var close_lobby := header.get_node("CloseDrawer") as Button
		_assert(browser._mic_button.get_parent() == header and browser._mic_button.get_index()+1 == close_lobby.get_index(), "Voice toggle sits next to the lobby exit")
		_assert(browser._suit_btn.is_visible_in_tree() and not browser._lobby_area.is_ancestor_of(browser._suit_btn), "Suit selector sits outside the lobby action list")
		browser._mic_button.pressed.emit()
		_assert(SaveState.mic_mode == SaveState.MIC_AUTO, "Lobby microphone switches on")
		browser._mic_button.pressed.emit()
		_assert(SaveState.mic_mode == SaveState.MIC_OFF, "Lobby microphone switches off")
		var original_target: String = browser.target
		browser.mode = browser.ONLINE
		browser.target = browser.DEFAULT_INTERNET_SERVER
		browser._code_button.pressed.emit()
		_assert(browser._notice.visible and browser._notice.text == Loc.t("CODE_COPIED") and not browser._notice_timer.is_stopped(), "Room code shows a temporary copy confirmation")
		browser.mode = browser.WIFI
		browser.target = "ws://192.168.0.42:8787"
		browser._code_button.pressed.emit()
		_assert(browser._notice.text == Loc.t("INVITE_COPIED"), "LAN room uses the complete invitation")
		browser.mode = original_mode
		browser.target = original_target
		NetRelay.is_host = false
		browser.refresh_texts()
		_assert(browser._invite_button.visible and not browser._launch_button.visible and browser._waiting_label.visible, "Guests invite friends and see the waiting status")
		NetRelay.is_host = true
		browser.refresh_texts()
		_assert(browser._launch_button.visible and not browser._waiting_label.visible, "Host can start the mission after migration")
		var old_skin := SaveState.robot_skin
		browser._suit_btn.pressed.emit()
		session._update_menu(.1)
		_assert(session._briefing._actors[SaveState.player_id].skin == (old_skin+1)%4, "Suit selector updates the local rig")
		SaveState.robot_skin = old_skin
		var speaker: RemoteListener = session.remote_listeners["SPEAKER"]
		var voice := PackedByteArray()
		voice.resize(AcousticBus.VOICE_PACKET_SAMPLES)
		voice.fill(144)
		NetRelay._handle_packet({"t": "voice", "player_id": "SPEAKER", "b64": "AAAA"})
		_assert(not speaker._lobby_voice.playing, "Truncated audio packets are ignored")
		NetRelay._handle_packet({"t": "voice", "player_id": "SPEAKER", "b64": Marshalls.raw_to_base64(voice)})
		_assert(speaker._lobby_voice.playing and not speaker._voice_player.playing, "Muted players hear teammates in the lobby without a 3D position")
		close_lobby.pressed.emit()
		_assert(not speaker._lobby_voice.playing, "Closing the lobby stops its voice playback")
		_assert(NetRelay.room_code.is_empty() and not browser.visible and not browser._suit_btn.visible and not browser._notice.visible and session.hud._menu_nav.visible, "Lobby X leaves the room and restores main menu")
		_assert(AcousticBus._context == AcousticBus.Context.IDLE and not AcousticBus.ptt_held, "Lobby X releases capture and push to talk")
		SaveState.mic_mode = previous_mode

	_assert(is_equal_approx(session._menu_stalker.scale.x, MonsterDirector.MODEL_SCALE), "Menu shows the gameplay model at the same scale")
	for stage in range(1, 4):
		session.hud._send_pulse()
		session.hud._send_pulse()
		_assert(session._menu_stage == stage and session._menu_anim.current_animation == ["Listen", "Echolocate", "Alert"][stage - 1], "Channel 07 reaction %d ignores duplicate taps" % stage)
		session.hud._process(1.1)
	session._update_menu(2.2)
	_assert(session._menu_anim.current_animation == "Idle", "Radio encounter returns to idle")

	session.hud._btn_nav_settings.pressed.emit()
	session.hud._btn_nav_settings.pressed.emit()
	_assert(not session.hud._card_settings.visible and session.hud._active_menu_tab.is_empty(), "Pressing an open menu tab closes it")

	# 6. Verify Recon / Practice Mode (0 Monsters)
	session.start_match(55501, SaveState.DIFF_PRACTICE)
	await get_tree().process_frame
	_assert(session.phase == GameSession.Phase.PLAYING and not session.monster_director.active, "Recon Mode spawns 0 monsters for peaceful 14-room exploration")
	if DisplayServer.get_name() == "headless":
		await _test_voice_settings(session)
		await _test_facility(session)

	# 7. Verify Massive 64m x 56m 14-Room Facility, LoS Minimap & Multi-Stage Listener-07 AI
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().process_frame
	_assert(session.monster_director.active and session.monster_director.stalker_node != null, "Standard Mode spawns Listener-07 stalker")
	_assert(session._cabinets.size() == 24 and session._lockers.size() == 10 and session._doors.size() == 23 and session._vents.size() == 4, "64m x 56m 14-room Complex built with 16 cabinets and 8 searchable desks, 10 lockers, 23 heavy doors, and 4 crawlspace vents")
	_assert(session.monster_director.nav_nodes.size() == 33, "33-node doorway-aligned navigation graph active across all 14 rooms")
	_assert(session.hud.minimap == null, "Tactical Minimap removed from gameplay HUD (zero radar crutch)")
	if DisplayServer.get_name() == "headless":
		var saved_mode := SaveState.mic_mode
		SaveState.mic_mode = SaveState.MIC_AUTO
		AcousticBus.sync_mic_mode()
		var origin := session.monster_director.stalker_node.global_position + Vector3(1, 1, 0)
		AcousticBus.set_listener_position(origin)
		var speech := PackedFloat32Array()
		speech.resize(1280)
		for i in speech.size():
			speech[i] = 0.12 * sin(TAU * 500.0 * i / 16000.0)
		AcousticBus._consume_samples(speech, 16000)
		_assert(session.monster_director.state == MonsterDirector.STATE_INVESTIGATE and session.monster_director._suspicion_anchor == origin, "Listener-07 investigates the actual location of microphone noise")
		AcousticBus.set_listener_position(session.player.head.global_position)
		SaveState.mic_mode = saved_mode
		AcousticBus.sync_mic_mode()

	# Test PA Intercom Lure across facility
	session._trigger_pa_intercom("pa_canteen", true)
	_assert(session.monster_director.state == MonsterDirector.STATE_INVESTIGATE, "Wall PA Intercom broadcasts distant siren and lures Listener-07 across facility")

	# Test Crawlspace Vent Hatch unscrewing
	session._open_vent_hatch("vent_ward_canteen", true, false)
	_assert(bool(session._vents["vent_ward_canteen"]["is_open"]), "Crawlspace vent hatch unscrewed for stealth shortcut between wings")

	# Test Echolocation & Sonic Strobe Flare Stun
	session.monster_director.trigger_echolocation()
	_assert(session.monster_director.state == MonsterDirector.STATE_ECHOLOCATE, "Listener-07 performs doorway echolocation sonar listening state")
	var stunned := session.monster_director.stun_with_flare(session.monster_director.stalker_node.global_position + Vector3(1.0, 0, 1.0), 10.5)
	_assert(stunned and session.monster_director.state == MonsterDirector.STATE_STUNNED, "Sonic Strobe Flare stuns Listener-07 in place")

	# Test Locker Hiding + Suspicious Inspection + Hold Breath + Medkit Healing
	var first_lk: Dictionary = session._lockers["loc_ward"]
	first_lk["occupied"] = true
	session.player.enter_locker("loc_ward", first_lk["inside_pos"], float(first_lk["look_yaw"]))
	session.player.cooling_off = true
	session.monster_director.begin_locker_inspection("loc_ward")
	_assert(session.player.is_hiding_in_locker and session.monster_director.state == MonsterDirector.STATE_INSPECT_LOCKER, "Listener-07 inspects suspicious locker while cooling is off")
	session.player.exit_locker(first_lk["exit_pos"])
	first_lk["occupied"] = false

	# Test Time-Free Holding Cage Capture & Escape Latch
	session._set_holding_cage_locked(true)
	session.player.wounds = 1
	session.player.is_caged = true
	session._unlock_holding_cage(false)
	_assert(not bool(session._holding_cage["is_locked"]) and not session.player.is_caged, "Player unlatches Surgical Holding Cage bars to escape")
	session.player.add_item_to_inventory("medkit")
	session.player.try_use_held_consumable()
	_assert(session.player.wounds == 0, "Field Medkit treats wounds back to 0 for unlimited time-free survival")

	# Test Full 4-Lock Escape Puzzle Sequence -> Victory!
	session._on_safe_code_submitted(session.safe_code)
	_assert(session.safe_opened and session._world_pickups.has("safe_master_key"), "Correct 4-digit code unlocks Wall Safe and reveals Master Key")

	session.player.add_item_to_inventory("fuse")
	session._activate_generator(false)
	_assert(session.power_restored, "Lock 1/4 cleared: Fuse restores Substation Generator power to Exit Gate")

	session.player.add_item_to_inventory("crowbar")
	session._interact_exit_gate("crowbar")
	_assert(session.player.has_item_in_inventory("crowbar") < 0,"Spent crowbar removed")
	_assert(session.planks_removed, "Lock 2/4 cleared: Crowbar rips wooden planks off Exit Gate")

	session.player.add_item_to_inventory("cutters")
	session._interact_exit_gate("cutters")
	_assert(session.player.has_item_in_inventory("cutters") < 0,"Spent cutters removed")
	_assert(session.cable_cut, "Lock 3/4 cleared: Bolt Cutters sever security cable")

	session.player.add_item_to_inventory("key")
	session._interact_exit_gate("key")
	_assert(session.padlock_unlocked, "Lock 4/4 cleared: Master Key unlocks Exit Gate padlock")

	session._interact_exit_gate("")
	_assert(session.phase == GameSession.Phase.ENDED and session.gate_opening, "All 4 seals cleared -> Blast Gate opens & triggers Evacuation Victory!")

	_assert(not session.player.controls_enabled and not session.hud.visible, "Escape disables input and postpones results")
	session._tick_finale(1.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var path_query := PhysicsRayQueryParameters3D.create(Vector3(0, 1.4, -26), Vector3(0, 1.4, -35), 1)
	_assert(session.get_world_3d().direct_space_state.intersect_ray(path_query).is_empty(), "The open airlock has no invisible wall")
	session._tick_finale(2.0)
	_assert(session._final_camera.position.z < -34 and session._door_leaves[1].position.x > 1.19, "Escape camera clears open leaves and exits the bunker")
	session._tick_finale(1.0)
	_assert(session.hud.visible and session.hud._end_modal.visible and session.hud._end_last_victory, "Results appear after escape")
	session._clear_finale()

	# 8. Verify Co-op Skinned Hazmat Teammate, rescue silhouette & Friend Revive
	NetRelay._handle_packet({"t": "peer_joined", "player_id": "ALLY-02", "callsign": "MAKS"})
	NetRelay._handle_packet({
		"t": "player_state",
		"player_id": "ALLY-02",
		"state": {"callsign": "MAKS", "pos": [-23.5, 0.08, 22.5], "yaw": 0.5, "downed": true, "flash": true}
	})
	await get_tree().process_frame
	_assert(session.remote_listeners.has("ALLY-02") and (session.remote_listeners["ALLY-02"] as RemoteListener).is_downed, "Co-op RemoteListener Hazmat avatar spawned & tracks downed SOS state")

	var sos_peer: RemoteListener = session.remote_listeners["ALLY-02"]
	var overlay := session.hud.rescue
	session.hud.show_gameplay_hud()
	overlay._process(0)
	_assert(overlay._targets.has(sos_peer) and overlay._eye.far >= 85 and overlay._eye.cull_mask == RemoteListener.RESCUE_LAYER, "SOS has a dedicated camera covering the entire facility")
	for suit in RemoteListener.ROBOT_MODELS.size():
		sos_peer.apply_network_state({"downed":true, "suit":suit})
		var meshes := sos_peer._avatar.find_children("*", "MeshInstance3D", true, false)
		_assert(not meshes.is_empty() and meshes.all(func(m): return (m.layers & RemoteListener.RESCUE_LAYER) != 0 and (m.layers & 1) != 0), "Downed suit %d retains its world layer and adds the rescue outline" % suit)
	sos_peer.apply_network_state({"dead":true, "downed":true})
	overlay._process(0)
	_assert(overlay._targets.is_empty() and overlay._mask.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Dead players never appear on the rescue overlay")
	sos_peer.apply_network_state({"caged":true})
	_assert(session._first_downed_ally_name().is_empty(), "Caged teammates are not marked down")
	sos_peer.apply_network_state({"downed":true})
	overlay._process(0)
	session.hud.hide()
	_assert(overlay._targets.is_empty() and not overlay._outline.visible, "Hiding the HUD stops the SOS camera")
	session.hud.show()
	sos_peer.apply_network_state({"downed":false, "wounds":1})
	overlay._process(0)
	_assert(overlay._targets.is_empty() and sos_peer._name_lbl.visible and sos_peer._avatar.find_children("*","MeshInstance3D",true,false).all(func(m): return not m.get_layer_mask_value(RemoteListener.RESCUE_LAYER_INDEX)), "Revive restores the name and clears all rescue meshes even if wounded")

	session.phase = GameSession.Phase.PLAYING
	session.player.is_downed = true
	session._on_remote_event("ALLY-02", "revive_peer", {"target_id": SaveState.player_id, "heal": true})
	_assert(not session.player.is_downed and session.player.wounds == 0, "Co-op teammate revive restores downed survivor to standing health")

	# 9. Verify v4 НИИ-07 Fonts, SaveState.reduce_motion, Sector Lookup & Live HUD Sector Tracking
	var font_paths := [
		"res://assets/fonts/Oswald-Variable.ttf",
		"res://assets/fonts/IBMPlexSans-Regular.ttf",
		"res://assets/fonts/IBMPlexSans-SemiBold.ttf",
		"res://assets/fonts/IBMPlexMono-Regular.ttf",
		"res://assets/fonts/IBMPlexMono-SemiBold.ttf"
	]
	for fp in font_paths:
		var f_res := load(fp) as Font
		_assert(f_res != null and f_res.has_char(0x0416), "Cyrillic font loaded & supports Cyrillic glyphs: " + fp)

	var orig_rm := SaveState.reduce_motion
	SaveState.reduce_motion = true
	SaveState.save_profile()
	SaveState.reduce_motion = false
	SaveState.load_profile()
	_assert(SaveState.reduce_motion == true, "SaveState.reduce_motion persists cleanly across save/load")
	SaveState.reduce_motion = orig_rm
	SaveState.save_profile()

	_assert(FloorGenerator.get_sector_at(Vector3(-24.8, 0.08, 22.8), "ru").contains("Б-04"), "FloorGenerator.get_sector_at resolves Ward B-04 in RU")
	_assert(FloorGenerator.get_sector_at(Vector3(-4.2, 0.08, 3.2), "en").contains("C-07"), "FloorGenerator.get_sector_at resolves Bio-Lab in EN")
	_assert(FloorGenerator.get_sector_at(Vector3(25.0, 0.08, -8.0), "ru").contains("О-01"), "FloorGenerator.get_sector_at resolves Security Command in RU")
	_assert(FloorGenerator.get_sector_at(Vector3(-15.0, 0.08, 0.0), "en").contains("R-W"), "FloorGenerator.get_sector_at resolves West Ring Gallery in EN")

	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().process_frame
	_assert(session.hud._sector_lbl.text == FloorGenerator.get_sector_at(session.player.global_position, Loc.current_lang), "GameSession.start_match wires initial HUD sector name")
	session.player.global_position = Vector3(-4.2, 0.08, 3.2)
	await get_tree().process_frame
	_assert(session.hud._sector_lbl.text == FloorGenerator.get_sector_at(Vector3(-4.2, 0.08, 3.2), Loc.current_lang), "GameSession._process updates HUD sector dynamically when moving")
	Loc.set_language("en")
	_assert(session.hud._sector_lbl.text.contains("C-07"), "Loc.language_changed updates HUD sector name cleanly to EN")
	Loc.set_language("ru")
	session.hud.set_sector_name("СЕКТОР-ТЕСТ")
	_assert(session.hud._sector_lbl.text == "СЕКТОР-ТЕСТ", "BrutalHud.set_sector_name updates sector readout directly")

	# 10. Verify Catch Jumpscare Sequence & Interactive Field Tutorial
	session._begin_catch_view()
	_assert(session.monster_director._jumpscare_active and session.monster_director._jumpscare_face_light != null, "MonsterDirector.trigger_jumpscare_pose places face light & freezes stalker")
	_assert(not session.hud.visible and not session.player.hand_mount.is_visible_in_tree(), "The catch starts without the HUD, panic borders or player hands")
	SaveState.reduce_motion = false
	session._frame_catch(0.33)
	var first_grab_fov := session.player.camera.fov
	session._frame_catch(0.73)
	_assert(session.player.camera.fov < first_grab_fov and is_equal_approx(session.monster_director.anim_player.current_animation_position, 8.0 / 12.0), "Final strike holds the eighth pose while the camera pulls in at 0.73 s")
	SaveState.reduce_motion = true
	session._frame_catch(0.10)
	var fixed_fov := session.player.camera.fov
	var fixed_light := session.monster_director._jumpscare_face_light.light_energy
	session._frame_catch(0.79)
	_assert(is_equal_approx(session.player.camera.fov, fixed_fov) and absf(session.player.camera.rotation.z) < 0.001 and is_equal_approx(session.monster_director._jumpscare_face_light.light_energy, fixed_light), "Reduced motion keeps a steady lens, roll and light")
	SaveState.reduce_motion = orig_rm
	session.monster_director.end_jumpscare_pose()
	session._reset_player_jumpscare_camera()
	_assert(session.hud.visible and session.player.camera.visible and session.player.camera.fov == ListenerPlayer.BASE_FOV, "Ending the catch restores the HUD, camera and field of view")
	_assert(not session.monster_director._jumpscare_active and session.monster_director._jumpscare_face_light == null, "MonsterDirector.end_jumpscare_pose removes face light cleanly")
	session.player.wounds = 1
	session._on_local_player_caught()
	await get_tree().process_frame
	_assert(not session._jumpscare_active and session.phase == GameSession.Phase.ENDED and session.player.camera.fov == ListenerPlayer.BASE_FOV, "Headless _on_local_player_caught completes jumpscare without stalling & restores camera FOV")
	session._tick_finale(1.4)
	_assert(session.hud._end_modal.visible and not session.hud._end_last_victory, "Defeat fade ends on the loss screen")
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().process_frame
	_assert(session.player.camera.current and session._final_camera == null, "Restart clears cinematic camera")

	SaveState.tutorial_completed = true
	SaveState.save_profile()
	SaveState.tutorial_completed = false
	SaveState.load_profile()
	_assert(SaveState.tutorial_completed == true, "SaveState.tutorial_completed persists cleanly across save/load")

	SaveState.tutorial_completed = false
	session.hud.start_tutorial_if_needed(true)
	_assert(session.hud.is_tutorial_active() and session.hud._tut_step == 1 and session.hud._tut_card.visible, "Field orientation tutorial starts cleanly at step 1/4")
	var plates := session.hud._tut_sketch.PLATES
	_assert(plates.size() == 5 and plates.all(func(plate): return plate.get_width() >= 800 and plate.get_width() > plate.get_height()*2), "Five wide illustrated manual plates are imported")
	_assert(session.hud._tut_sketch.texture == plates[1], "Tutorial starts on quiet movement rather than onboarding")
	session.hud.advance_tutorial_if_step(1)
	_assert(session.hud._tut_sketch.texture == plates[2], "Tutorial step 2 shows the flashlight and open drawer")
	_assert(session.hud._tut_step == 2, "Tutorial advances cleanly from step 1 to step 2")
	session.hud.advance_tutorial_if_step(2)
	_assert(session.hud._tut_step == 3, "Tutorial advances cleanly from step 2 to step 3")
	session.hud.advance_tutorial_if_step(3)
	_assert(session.hud._tut_step == 4, "Tutorial advances cleanly from step 3 to step 4")
	session.hud.dismiss_tutorial()
	_assert(not session.hud.is_tutorial_active() and not session.hud._tut_card.visible and SaveState.tutorial_completed == true, "Tutorial dismissal hides card & persists SaveState.tutorial_completed")

	# 11. Verify v5 Physics CharacterBody3D, Blind-Stealth, Cage Wakeup, Touch Drop Button & Zero PC Hints on Gameplay HUD
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().process_frame
	_assert(session.monster_director.stalker_node is CharacterBody3D, "MonsterDirector.stalker_node is CharacterBody3D")
	_assert(session.monster_director.chase_speed < ListenerPlayer.SPRINT_SPEED, "Monster chase_speed (%.2f) < ListenerPlayer.SPRINT_SPEED (%.2f)" % [session.monster_director.chase_speed, ListenerPlayer.SPRINT_SPEED])

	session.player.global_position = Vector3(-4.2, 0.08, 3.2)
	session.player.velocity = Vector3.ZERO
	session.player.is_crouching = true
	session.player.cooling_off = true
	session.player.flashlight_on = false
	session.player.is_hiding_in_locker = false
	session.player.is_under_desk = false
	session.monster_director.state = MonsterDirector.STATE_PATROL
	session.monster_director.stalker_node.global_position = Vector3(-4.2, 0.0, 2.2)
	session.monster_director.stalker_node.rotation.y = PI
	_assert(session.monster_director._can_detect_local_player() == false, "True Blind-Stealth: silent crouching robot with cooling off with light off 1.0m from Listener-07 is undetected")

	session.hud.play_cage_wakeup_effect(2.5)
	session.player.start_cage_wakeup(2.2)
	_assert(session.player.head.position.y >= 1.50, "Cage wakeup effect & player.start_cage_wakeup execute cleanly")

	session.hud._set_touch_controls_visible(true)
	session.player.add_item_to_inventory("flare")
	session.player.select_slot(0)
	session.hud.refresh_inventory_bar()
	var can_drop := session.hud._btn_drop.visible and not session.hud._btn_drop.disabled
	session.player.select_slot(4)
	session.hud.refresh_inventory_bar()
	var ui := session.hud
	_assert(can_drop and ui._btn_drop.visible and ui._btn_drop.disabled, "Drop keeps its place and disables when empty")
	var grid_uniform := true
	var square_translucent := true
	var artwork_clear := true
	for key in [ui._btn_crouch, ui._btn_sprint, ui._btn_drop, ui._btn_fan]:
		grid_uniform = grid_uniform and key.size == ui.ACTION_SIZE
		var plate := key.get_theme_stylebox("normal") as StyleBoxFlat
		square_translucent = square_translucent and key.modulate.a * key.self_modulate.a == .5 and plate.corner_radius_top_left == 0 and plate.corner_radius_bottom_right == 0
		var art := key.get_child(0) as TextureRect
		artwork_clear = artwork_clear and art != null and art.texture != null and art.mouse_filter == Control.MOUSE_FILTER_IGNORE and key.modulate.a * art.modulate.a * art.self_modulate.a == .5
		_assert(art != null and art.get_rect() == Rect2(Vector2.ZERO, key.size).grow(-12), "Centered action icon with equal insets: " + key.name)
	_assert(square_translucent, "All 2x2 action plates have square corners and 50% opacity")
	_assert(artwork_clear, "Action icons have 50% opacity and pass taps through")
	_assert(ui._btn_dossier.size == Vector2(58, 58) and ui._btn_pause.size == Vector2(58, 58) and ui._btn_mic_hud.size == Vector2(58, 58) and ui._btn_chat.size == Vector2(58, 58), "Top-left 4 square HUD buttons (Pause, Journal, Mic, Chat) match 58x58 size")
	_assert(ui._btn_chat.get_global_rect().position.x > ui._btn_mic_hud.get_global_rect().position.x, "Chat button sits directly to the right of the Mic button")
	_assert(grid_uniform, "2x2 bottom-right action buttons have uniform target sizes")
	_assert(ui._btn_flashlight.size == ui.FLASH_SIZE and ui._btn_flashlight.size.y > ui._btn_crouch.size.y * 1.8 and ui._btn_flashlight.get_global_rect().position.x > ui._btn_crouch.get_global_rect().position.x, "Tall vertical Flashlight button spans both rows on far bottom-right")
	_assert(is_equal_approx(ui._sector_lbl.modulate.a, 0.50), "Top-right sector label displays at 50% opacity")
	_assert(ui._heat_vert_ctrl != null and not ui._heat_vert_ctrl.visible, "Core Heat stays on original horizontal top-center bar (no left vertical bar)")
	_assert(ui._btn_sprint.position == ui._btn_drop.position + Vector2(0, ui.ACTION_PITCH) and ui._btn_crouch.position == ui._btn_fan.position + Vector2(0, ui.ACTION_PITCH), "Sprint sits under drop and crouch under cooling")
	_assert(ui._btn_sprint.position + Vector2(ui.ACTION_PITCH, 0) == ui._btn_crouch.position, "Sprint is on the left and crouch on the right")
	ui._set_touch_controls_visible(false)
	ui._set_touch_controls_visible(true)
	_assert(ui._btn_flashlight.get_global_rect().size == ui.FLASH_SIZE and ui._btn_crouch.get_global_rect().size == ui.ACTION_SIZE, "Bottom-right buttons preserve exact sizes after touch controls return")
	ui._set_touch_controls_visible(ui._is_touch_device)

	var hud_texts: Array[String] = []
	_collect_hud_texts(session.hud._hud_root, hud_texts)
	var has_pc_hint := false
	for ht in hud_texts:
		if ht.contains("[TAB]") or ht.contains("[E]"):
			has_pc_hint = true
	_assert(not has_pc_hint, "Zero [TAB] or [E] PC keycap hints appear on gameplay HUD")

	# 12. Verify v6 Obstacle-Avoiding Grid A*, Chase Audio, 2-Line Subtitle, Clean Curtain & Clean Top-Right Minimap
	await get_tree().physics_frame
	if not session.monster_director._grid_baked:
		session.monster_director._bake_walkability_grid()
	var blocked_cells := 0
	for b in session.monster_director._grid_walkable:
		if b == 0:
			blocked_cells += 1
	_assert(session.monster_director._grid_baked and blocked_cells > 0, "Grid A* walkability grid bakes non-zero blocked obstacle cells (%d blocked)" % blocked_cells)

	var biolab_path := session.monster_director._build_grid_path(Vector3(-8.5, 0.0, -6.5), Vector3(-2.0, 0.0, 6.5))
	var all_wp_walkable := not biolab_path.is_empty()
	for wp in biolab_path:
		var wc := session.monster_director._world_to_grid(wp)
		if not session.monster_director._is_grid_cell_walkable(wc.x, wc.y):
			all_wp_walkable = false
			break
	_assert(all_wp_walkable, "Grid A* _build_grid_path routes cleanly across furnished Bio-Lab (%d waypoints, all walkable)" % biolab_path.size())

	_assert(SynthAudio.clips.has("chase_theme") and SynthAudio.clips["chase_theme"] is AudioStreamWAV, "SynthAudio.clips has chase_theme WAV")
	_assert(SynthAudio.clips.has("monster_chatter") and SynthAudio.clips["monster_chatter"] is AudioStreamWAV, "SynthAudio.clips has monster_chatter WAV")
	SynthAudio.update_chase_music(0.1, true, 6.0)
	SynthAudio.update_chase_music(1.0, false, 999.0)
	_assert(SynthAudio.has_method("update_chase_music") and (SynthAudio._chase_music_player == null or not SynthAudio._chase_music_player.playing), "SynthAudio.update_chase_music ramps in and stops cleanly")

	Loc.set_language("en")
	var sub_en := Loc.t("GAME_SUBTITLE")
	_assert(sub_en.contains("\n") and not sub_en.contains("·"), "EN GAME_SUBTITLE is 2-line without middle dot")
	Loc.set_language("ru")
	var sub_ru := Loc.t("GAME_SUBTITLE")
	_assert(sub_ru.contains("\n") and not sub_ru.contains("·"), "RU GAME_SUBTITLE is 2-line without middle dot")

	session.hud.show_cage_curtain(true)
	_assert(not session.hud._curtain_sub.visible, "hud.show_cage_curtain(true) keeps _curtain_sub hidden (title only)")
	session.hud.show_cage_curtain(false)

	_assert(session.hud.minimap == null and session.hud._ascii_cctv_stamp == null, "Top-Right corner completely clean (no minimap or REC CAM stamp)")

	# 13. Verify v7 Doorway Chase Navigation, Jumpscare Alignment & Humanized Copy
	# 13a. Collision layers & masks + Doorway chase navigation stress test
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var md: MonsterDirector = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()

	var all_doors_layer16 := session._doors.size() > 0
	for d in session._doors:
		var col := d.get("collider") as CollisionObject3D
		if col == null or col.collision_layer != 16:
			all_doors_layer16 = false
			break
		d["is_open"] = false
	_assert(all_doors_layer16, "All %d facility door colliders are on collision_layer 16" % session._doors.size())
	_assert(md.stalker_body != null and md.stalker_body.collision_mask == 1, "MonsterDirector.stalker_body.collision_mask == 1 (ignores door leaf layer 16)")
	_assert(session.player.collision_mask == (1 | 16), "ListenerPlayer.collision_mask == (1 | 16) (collides with walls and closed doors)")

	# Place player inside Bio-Lab (x = -4.0, z = 0.0) and Listener-07 in West Ring Gallery (x = -15.6, z = 2.2),
	# forcing a doorway crossing through door_biolab_w at (-10.0, 0.0).
	session.player.controls_enabled = false
	session.player.velocity = Vector3.ZERO
	session.player.is_crouching = false
	session.player.is_hiding_in_locker = false
	session.player.is_under_desk = false
	session.player.is_downed = false
	session.player.is_dead = false
	session.player.flashlight_on = true
	session.player.global_position = Vector3(-4.0, 0.08, 0.0)
	session.player.force_update_transform()

	md.stalker_body.global_position = Vector3(-15.6, 0.0, 2.2)
	md.stalker_body.velocity = Vector3.ZERO
	md.stalker_body.force_update_transform()
	md.state = MonsterDirector.STATE_CHASE
	md._state_timer = 8.0
	md._echolocate_cooldown = 99.0
	md._listen_pause_timer = 0.0
	md._alert_snap_timer = 0.0
	md._stuck_timer = 0.0
	md._stuck_rebuilds = 0
	md._stuck_anchor_pos = md.stalker_body.global_position
	md._progress_timer = 0.0
	md._progress_anchor = md.stalker_body.global_position
	md._wall_slide_timer = 0.0
	md._goal_pos = Vector3(-4.0, 0.0, 0.0)
	md._build_nav_path_to(md._goal_pos)

	var crossed_doorway := false
	for _pf in range(240):
		await get_tree().physics_frame
		if md.stalker_node != null and md.stalker_node.global_position.x > -9.2:
			crossed_doorway = true
			break
	_assert(crossed_doorway, "Listener-07 crosses doorway door_biolab_w into Bio-Lab mid-chase without getting stuck (end_pos=%s)" % str(md.stalker_node.global_position if md.stalker_node else Vector3.ZERO))

	# 13b. Jumpscare alignment test from crouched + pitched-down + wall-adjacent player pose
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	md = session.monster_director
	session.player.controls_enabled = false
	session.player.velocity = Vector3.ZERO
	session.player.is_crouching = true
	session.player.head.position.y = 0.96
	session.player.rotation.y = PI * 0.5
	session.player.head.rotation.x = -0.85
	session.player.camera.rotation = Vector3(0.0, 0.0, 0.34)
	session.player.global_position = Vector3(-31.45, 0.08, 22.0)
	session.player.force_update_transform()
	session.player.head.force_update_transform()
	session.player.camera.force_update_transform()
	if md.stalker_body != null:
		md.stalker_body.global_position = Vector3(-31.85, 0.0, 22.0)
		md.stalker_body.force_update_transform()

	md.trigger_jumpscare_pose(session.player.camera)
	await get_tree().process_frame
	var cam := session.player.camera
	var js_head_pos := md.get_jumpscare_head_world_pos()
	var js_dist_2d := Vector2(md.stalker_node.global_position.x - cam.global_position.x, md.stalker_node.global_position.z - cam.global_position.z).length()
	var js_space := session.get_world_3d().direct_space_state
	var js_q := PhysicsRayQueryParameters3D.create(cam.global_position, js_head_pos)
	js_q.collision_mask = 1
	var js_ex: Array[RID] = [session.player.get_rid()]
	if md.stalker_body != null:
		js_ex.append(md.stalker_body.get_rid())
	js_q.exclude = js_ex
	var js_wall_hit := js_space.intersect_ray(js_q)
	var js_vp_sz := session.get_viewport().get_visible_rect().size
	var js_proj := cam.unproject_position(js_head_pos)
	var js_nx := js_proj.x / maxf(js_vp_sz.x, 1.0)
	var js_ny := js_proj.y / maxf(js_vp_sz.y, 1.0)
	var js_in_center := (not cam.is_position_behind(js_head_pos)) and js_nx >= 0.35 and js_nx <= 0.65 and js_ny >= 0.35 and js_ny <= 0.65
	_assert(absf(session.player.head.rotation.x) < 0.01 and absf(cam.rotation.z) < 0.01, "Jumpscare levels head pitch (%.4f) & zeroes camera roll (%.4f)" % [session.player.head.rotation.x, cam.rotation.z])
	_assert(js_dist_2d >= 0.95 and js_dist_2d <= 1.15 and js_wall_hit.is_empty(), "Jumpscare places Listener-07 unobstructed %.2fm in front of wall-adjacent crouched cam" % js_dist_2d)
	_assert(js_in_center, "Jumpscare live Head bone projects cleanly near screen center (norm=%.2f, %.2f)" % [js_nx, js_ny])
	md.end_jumpscare_pose()
	session._reset_player_jumpscare_camera()

	# 13c. Humanized copy check across all Loc.STRINGS keys (EN & RU)
	var has_em_dash := false
	var keys_match := true
	for loc_key in Loc.STRINGS.keys():
		var entry: Dictionary = Loc.STRINGS[loc_key]
		if not entry.has("en") or not entry.has("ru"):
			keys_match = false
			break
		var en_s := str(entry["en"])
		var ru_s := str(entry["ru"])
		if en_s.contains("—") or ru_s.contains("—"):
			has_em_dash = true
			break
	Loc.set_language("en")
	var en_title_ok := Loc.t("GAME_TITLE") == "DEAD DECIBEL"
	var en_sub_lines := Loc.t("GAME_SUBTITLE").split("\n").size() == 2
	Loc.set_language("ru")
	var ru_title_ok := Loc.t("GAME_TITLE") == "МЁРТВЫЙ ДЕЦИБЕЛ"
	var ru_sub_lines := Loc.t("GAME_SUBTITLE").split("\n").size() == 2
	_assert(not has_em_dash and keys_match, "Loc.STRINGS EN & RU have identical keys and 0 em-dashes")
	_assert(en_title_ok and ru_title_ok and en_sub_lines and ru_sub_lines, "GAME_TITLE & 2-line GAME_SUBTITLE intact in EN & RU")

	# 14. v4.2.1 Regression Tests: Strict Landscape, Touch Sprint Threshold, Sustained Chase + Noise Stress
	var orient_val := int(ProjectSettings.get_setting("display/window/handheld/orientation", -1))
	_assert(orient_val == 4, "ProjectSettings display/window/handheld/orientation == 4 (Sensor Landscape, got %d)" % orient_val)
	_assert(is_equal_approx(ListenerPlayer.TOUCH_SPRINT_THRESHOLD, 0.90), "ListenerPlayer.TOUCH_SPRINT_THRESHOLD == 0.90 (got %.2f)" % ListenerPlayer.TOUCH_SPRINT_THRESHOLD)

	# 14b. Touch Joystick decoupled from Sprint: full joystick pull without Sprint button stays walk; Sprint button enables sprint
	session.start_match(77707, SaveState.DIFF_PRACTICE)
	await get_tree().physics_frame
	var tp: ListenerPlayer = session.player
	tp.controls_enabled = true
	tp.is_crouching = false
	tp.is_under_desk = false
	tp.cooling_off = false
	tp.is_hiding_in_locker = false
	tp.is_caged = false
	tp.is_downed = false
	tp.is_dead = false
	tp.wounds = 0
	var thermal := session.monster_director
	thermal._exhaust.clear()
	thermal._sample_exhaust(.3)
	_assert(thermal._exhaust.has(tp.global_position), "Powered fans leave a short thermal trail")
	tp.touch_cooling_off = true
	tp._update_cooling(3.0)
	for tick in 8:
		thermal._sample_exhaust(.25)
	_assert(not thermal._exhaust.has(tp.global_position), "Thermal trail fades after two seconds with cooling off")
	_assert(tp.cooling_off and is_equal_approx(tp.core_heat, .5) and not tp._fan.playing, "Fan stops and core heats while held")
	var releases: Array[Vector3] = []
	var collect := func(pos: Vector3, radius: float, tag: String):
		if tag == "overheat" and radius >= 25.0:
			releases.append(pos)
	AcousticBus.noise_emitted.connect(collect)
	tp._update_cooling(3.1)
	_assert(tp.overheated and not tp.cooling_off and releases == [tp.global_position], "Overheat reveals exact position once")
	tp._update_cooling(6.0)
	tp._update_cooling(7.0)
	_assert(not tp.overheated and not tp.cooling_off and releases.size() == 1, "Held input cannot repeatedly trip the valve")
	tp.touch_cooling_off = false
	tp._update_cooling(.1)
	AcousticBus.noise_emitted.disconnect(collect)
	tp.is_crouching = true
	tp.is_under_desk = true
	tp.toggle_crouch()
	_assert(tp.is_crouching, "Desk blocks standing up")
	tp.is_under_desk = false
	tp.is_crouching = false
	tp.adrenaline_timer = 0.0
	tp.global_position = Vector3(-4.2, 0.08, 2.8)
	tp.rotation.y = 0.0
	tp.velocity = Vector3.ZERO
	tp.touch_move_vec = Vector2(0.0, -1.0)
	tp.touch_sprinting = false # Full joystick edge pull alone must NEVER trigger sprint
	for _wi in range(25):
		await get_tree().physics_frame
	var walk_speed_full := Vector2(tp.velocity.x, tp.velocity.z).length()
	_assert(walk_speed_full > 1.5 and walk_speed_full <= ListenerPlayer.WALK_SPEED + 0.05, "Full touch joystick pull stays at walk speed without Sprint button (%.2f m/s <= %.2f)" % [walk_speed_full, ListenerPlayer.WALK_SPEED + 0.05])

	tp.global_position = Vector3(-4.2, 0.08, 2.8)
	tp.velocity = Vector3.ZERO
	tp.touch_move_vec = Vector2(0.0, -0.75)
	tp.toggle_touch_sprint()
	for _si in range(25):
		await get_tree().physics_frame
	var sprint_speed_btn := Vector2(tp.velocity.x, tp.velocity.z).length()
	tp.touch_move_vec = Vector2.ZERO
	tp.touch_sprinting = false
	tp.velocity = Vector3.ZERO
	_assert(sprint_speed_btn > ListenerPlayer.WALK_SPEED + 0.50, "Dedicated touch Sprint button activates sprint speed (%.2f m/s > %.2f)" % [sprint_speed_btn, ListenerPlayer.WALK_SPEED + 0.50])

	# 14c. Sustained chase + continuous-noise stress test (120 physics steps across rooms/doorways)
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	md = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()
	_assert(md._astar_grid != null and md._astar_grid is AStarGrid2D, "MonsterDirector C++ AStarGrid2D instance active")

	session.player.controls_enabled = false
	session.player.velocity = Vector3.ZERO
	session.player.is_crouching = false
	session.player.is_hiding_in_locker = false
	session.player.is_under_desk = false
	session.player.is_downed = false
	session.player.is_dead = false
	session.player.flashlight_on = true
	session.player.global_position = Vector3(-1.5, 0.08, 0.0)
	session.player.force_update_transform()

	md.stalker_body.global_position = Vector3(-15.6, 0.0, 2.2)
	md.stalker_body.velocity = Vector3.ZERO
	md.stalker_body.force_update_transform()
	md.state = MonsterDirector.STATE_CHASE
	md._state_timer = 15.0
	md._echolocate_cooldown = 99.0
	md._listen_pause_timer = 0.0
	md._alert_snap_timer = 0.0
	md._stuck_timer = 0.0
	md._stuck_rebuilds = 0
	md._stuck_anchor_pos = md.stalker_body.global_position
	md._progress_timer = 0.0
	md._progress_anchor = md.stalker_body.global_position
	md._wall_slide_timer = 0.0
	md._goal_pos = session.player.global_position
	md._build_nav_path_to(md._goal_pos)

	var stress_start_pos := md.stalker_body.global_position
	var min_step_speed := 999.0
	var moving_steps := 0
	var t_stress_start := Time.get_ticks_usec()
	for step_i in range(120):
		if step_i % 6 == 0:
			var noise_p := Vector3(-1.5 + sin(float(step_i) * 0.1) * 1.2, 0.08, cos(float(step_i) * 0.1) * 1.2)
			session.player.global_position = noise_p
			AcousticBus.emit_noise(noise_p, 14.0, 0.85, "step")
		md._physics_process(1.0 / 60.0)
		var spd_2d := Vector2(md.stalker_body.velocity.x, md.stalker_body.velocity.z).length()
		if spd_2d > 1.0:
			moving_steps += 1
		if step_i >= 10:
			min_step_speed = minf(min_step_speed, spd_2d)
	var stress_elapsed_ms := float(Time.get_ticks_usec() - t_stress_start) / 1000.0
	var stress_dist := Vector2(md.stalker_body.global_position.x - stress_start_pos.x, md.stalker_body.global_position.z - stress_start_pos.z).length()
	_assert(stress_elapsed_ms < 500.0, "120-step sustained chase + continuous noise stress test completes in %.2f ms (< 500ms)" % stress_elapsed_ms)
	_assert(moving_steps >= 110 and min_step_speed > 1.5 and stress_dist > 5.0, "Monster stays moving smoothly across rooms/doorways under continuous noise (moving=%d/120, min_spd=%.2f, dist=%.2fm)" % [moving_steps, min_step_speed, stress_dist])

	# 14d. Chase Mechanic Integrity: no crouch-invisibility exploit, clean locker rip-out, LoS-break escape & timer expiry
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	md = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()

	# Mid-chase crouch + light off right in front of monster MUST stay locked and catch!
	session.player.controls_enabled = false
	session.player.is_crouching = true
	session.player.cooling_off = true
	session.player.flashlight_on = false
	session.player.is_hiding_in_locker = false
	session.player.is_under_desk = false
	session.player.is_caged = false
	session.player.is_downed = false
	session.player.is_dead = false
	session.player.velocity = Vector3.ZERO
	session.player.global_position = Vector3(-14.2, 0.08, 2.8)
	session.player.force_update_transform()
	md.stalker_body.global_position = Vector3(-14.2, 0.0, 5.0)
	md.stalker_body.rotation.y = 0.0
	md.stalker_body.velocity = Vector3.ZERO
	md.stalker_body.force_update_transform()
	md.state = MonsterDirector.STATE_CHASE
	md._state_timer = 5.5
	md._echolocate_cooldown = 99.0
	md._goal_pos = Vector3(-14.2, 0.0, 2.8)
	var chase_p: Array[Vector3] = [Vector3(-14.2, 0.0, 2.8)]
	md._current_path = chase_p
	var caught_crouched := false
	for _cf in range(90):
		md._physics_process(1.0 / 60.0)
		if md.state == MonsterDirector.STATE_COOLDOWN:
			caught_crouched = true
			break
	_assert(caught_crouched, "Mid-chase crouching with flashlight off in plain sight does not drop chase and catches cleanly")

	# Seen locker entry mid-chase rips player OUT of locker cleanly before jumpscare
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	md = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()
	var lk_id_test := str(session._lockers.keys()[0])
	var lk_test: Dictionary = session._lockers[lk_id_test]
	var lk_exit_test: Vector3 = lk_test["exit_pos"]
	session.player.controls_enabled = false
	session.player.global_position = lk_exit_test
	session.player.force_update_transform()
	md.stalker_body.global_position = lk_exit_test + Vector3(0.0, 0.0, 2.4)
	md.stalker_body.rotation.y = 0.0
	md.stalker_body.force_update_transform()
	md.state = MonsterDirector.STATE_CHASE
	md._state_timer = 5.5
	md._echolocate_cooldown = 99.0
	lk_test["occupied"] = true
	session.player.enter_locker(lk_id_test, lk_test["inside_pos"], float(lk_test["look_yaw"]))
	md.notify_player_hid_in_locker(lk_id_test, lk_exit_test)
	for _lf in range(120):
		md._physics_process(1.0 / 60.0)
		if md.state == MonsterDirector.STATE_COOLDOWN:
			break
	_assert(md.state == MonsterDirector.STATE_COOLDOWN and not session.player.is_hiding_in_locker and not bool(lk_test["occupied"]), "Seen locker entry mid-chase cleanly rips player out of locker and enters COOLDOWN")

	# Expired chase timer mid-path cleanly exits STATE_CHASE -> STATE_INVESTIGATE
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	md = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()
	session.player.controls_enabled = false
	session.player.global_position = Vector3(24.0, 0.08, -12.0)
	session.player.flashlight_on = false
	session.player.force_update_transform()
	md.stalker_body.global_position = Vector3(-14.2, 0.0, 5.0)
	md.stalker_body.force_update_transform()
	md.state = MonsterDirector.STATE_CHASE
	md._state_timer = 0.05
	md._echolocate_cooldown = 99.0
	md._goal_pos = Vector3(24.0, 0.0, -12.0)
	md._build_nav_path_to(md._goal_pos)
	for _ef in range(10):
		md._physics_process(1.0 / 60.0)
	_assert(md.state == MonsterDirector.STATE_INVESTIGATE, "Expired chase timer without LoS cleanly transitions CHASE -> INVESTIGATE (got %s)" % md.state)

	var ws_port := OS.get_environment("ECHO7_LIVE_WS_PORT")
	if not ws_port.is_empty():
		SaveState.relay_url = "ws://127.0.0.1:" + ws_port
		SaveState.callsign = "HOST-01"
		NetRelay.create_room(true, 1)
		var wf := 0
		while NetRelay.room_code.is_empty() and wf < 90:
			await get_tree().process_frame
			wf += 1
		_assert(NetRelay.room_code.length() == 4 and NetRelay.is_host, "Live WebSocket Co-op room created: " + NetRelay.room_code)
		NetRelay.leave_room()
		SaveState.relay_url = "ws://127.0.0.1:8787"

	# 15. v4.5.0 Regression Tests: 4 Humanized Robots, Funny Co-op Name Gate, 3x Double-Tap Hint, 3D Voice, 2-Strike Permadeath
	var robot_models_ok := true
	for rm_name in RemoteListener.ROBOT_MODELS:
		var rsc := AssetLibrary.get_model_scene(rm_name)
		if rsc == null:
			robot_models_ok = false
			break
		var rinst := rsc.instantiate()
		var ranim := AssetLibrary.find_animation_player(rinst)
		if ranim == null or ranim.get_animation_list().size() < 5:
			robot_models_ok = false
		rinst.free()
	_assert(robot_models_ok, "All 4 humanized robot GLBs (lab/schoolgirl/suit/casual) load with >=5 animations")
	_assert(AssetLibrary.get_icon("ui_mic") != null and AssetLibrary.get_icon("ui_mic_off") != null, "New mic HUD icons (ui_mic, ui_mic_off) load cleanly")
	session.hud._set_visor_damage(.82)
	_assert(is_equal_approx(session.hud._post_fx_mat.get_shader_parameter("visor_damage"), .82), "Damage activates side interference")
	session.hud._set_visor_damage(0.0)
	_assert(is_zero_approx(session.hud._post_fx_mat.get_shader_parameter("visor_damage")), "Repair clears side interference")

	var funny_name := SaveState.generate_funny_callsign()
	_assert(funny_name.contains(" ") and funny_name.length() <= 16, "Funny English default callsign has Adjective Noun format: " + funny_name)

	# Mandatory Co-op Identity & Skin Gate test (>= 3 chars required, NO random name fallback, persists & reappears on reopen)
	SaveState.callsign = "SURVIVOR"
	SaveState.callsign_set = false
	session.hud._card_coop._gate_passed = false
	session.hud._card_coop.open_browser()
	_assert(session.hud._card_coop._name_gate.visible and session.hud._card_coop._gate_enter_btn.disabled, "Co-op identity gate prompts player and blocks Start when callsign is empty")
	_assert(session.hud._card_coop.confirm_name_gate("").is_empty() and session.hud._card_coop._name_gate.visible, "Empty callsign is rejected by mandatory Co-op identity gate")
	_assert(session.hud._card_coop.confirm_name_gate("AB").is_empty() and session.hud._card_coop._name_gate.visible, "Callsign shorter than 3 characters is rejected")
	session.hud._card_coop._step_gate_skin(1)
	var assigned_name: String = session.hud._card_coop.confirm_name_gate("REX")
	_assert(assigned_name == "REX" and SaveState.callsign == "REX" and SaveState.callsign_set and not session.hud._card_coop._name_gate.visible and session.hud._card_coop._browser_view.visible, "Valid >=3 char callsign unlocks streamlined 3-button Co-op hub")
	session.hud._card_coop.close_browser()
	session.hud._card_coop.open_browser()
	_assert(session.hud._card_coop._name_gate.visible and session.hud._card_coop._gate_input.text == "REX" and not session.hud._card_coop._gate_enter_btn.disabled, "Reopening Co-op shows identity & skin gate pre-filled with saved callsign and enabled Start button")
	session.hud._card_coop.confirm_name_gate("REX")

	# First 3 interactions double-tap hint test
	SaveState.double_tap_hints_done = 0
	session.hud._set_touch_controls_visible(true)
	session.hud.set_aim_prompt("Take: Crowbar")
	var dt_vis_0 := session.hud._prompt_dt_hint_lbl.visible
	session._record_double_tap_hint_progress()
	session._record_double_tap_hint_progress()
	session._record_double_tap_hint_progress()
	session.hud.set_aim_prompt("Take: Crowbar")
	var dt_vis_3 := session.hud._prompt_dt_hint_lbl.visible
	_assert(dt_vis_0 and not dt_vis_3 and SaveState.double_tap_hints_done == 3, "Double-tap pickup hint displays for first 3 interactions then hides cleanly")
	session.hud._set_touch_controls_visible(false)

	# Multiplayer 2-strike permanent death test (wounds >= 1 must permanently eliminate, drop items, enter spectator, never respawn to cage!)
	session._clear_remote_listeners()
	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	NetRelay.room_code = "TEST"
	var fake_ally := RemoteListener.new()
	fake_ally.peer_id = "ALLY-1"
	fake_ally.callsign = "Dirty Orange"
	fake_ally.is_dead = false
	fake_ally.is_downed = false
	fake_ally.is_frozen = false
	session.add_child(fake_ally)
	session.remote_listeners["ALLY-1"] = fake_ally
	_assert(fake_ally._voice_player != null and fake_ally._voice_player.attenuation_filter_db >= -3.0 and fake_ally._voice_player.attenuation_filter_cutoff_hz >= 5000.0 and fake_ally._voice_player.unit_size <= 3.5, "RemoteListener 3D proximity voice player configured for clear distance attenuation")

	session.player.wounds = 1
	session.player.is_dead = false
	session.player.is_downed = false
	session.player.add_item_to_inventory("crowbar")
	var pickups_before_death := session._world_pickups.size()
	await session._on_local_player_caught()
	_assert(session.player.is_dead and not session.player.is_downed and not session.player.is_caged, "Co-op 2nd catch (wounds >= 1) permanently eliminates player instead of respawning in cage")
	_assert(session.player.has_item_in_inventory("crowbar") < 0 and session._world_pickups.size() == pickups_before_death + 1, "Permanent death drops carried mission tools onto floor for teammates")
	_assert(session.phase == GameSession.Phase.PLAYING and session._spectate_peer_id == "ALLY-1", "Eliminated player enters Spectator Mode following living teammate")
	# Dead player attempting to revive or interact must be ignored
	fake_ally.is_downed = true
	session._on_player_interact(session.player.camera.global_position, Vector3.FORWARD)
	session._on_remote_event("ALLY-1", "revive_peer", {"target_id": SaveState.player_id, "heal": true})
	_assert(session.player.is_dead, "Permanently dead player cannot be revived back into the game")
	# Last teammate dying ends the match for spectating player too
	session._on_remote_event("ALLY-1", "player_died", {"callsign": "Dirty Orange"})
	_assert(session.phase == GameSession.Phase.ENDED, "Last living teammate dying transitions spectating player to Squad Game Over")
	session._clear_remote_listeners()
	NetRelay.room_code = ""

	# v4.6.0 Viral Invite Message, Empty Lobby Quick-Start, Pause Invite & In-App Review Gate tests
	var android_dev := preload("res://scripts/autoload/android_device.gd")
	var inv_en: String = android_dev.build_invite_message("abcd", "", "en")
	var inv_ru: String = android_dev.build_invite_message("abcd", "", "ru")
	_assert(inv_en.contains("ABCD") and inv_en.contains("play.google.com/store/apps/details?id=com.r1laun.deaddecibel"), "EN invite message contains uppercase room code and Google Play URL")
	_assert(inv_ru.contains("ABCD") and inv_ru.contains("play.google.com/store/apps/details?id=com.r1laun.deaddecibel"), "RU invite message contains uppercase room code and Google Play URL")

	session.hud._card_coop.mode = session.hud._card_coop.ONLINE
	session.hud._card_coop.target = session.hud._card_coop.DEFAULT_INTERNET_SERVER
	Loc.set_language("en")
	session.hud._card_coop.refresh_texts()
	var coop_tabs: Array[Button] = session.hud._card_coop.tabs
	_assert(not coop_tabs[session.hud._card_coop.LOCAL].visible and coop_tabs[session.hud._card_coop.ONLINE].visible and coop_tabs[session.hud._card_coop.WIFI].visible, "Co-op browser exposes exactly 2 tabs by default (Online + Local Wi-Fi)")
	_assert(coop_tabs[session.hud._card_coop.ONLINE].get_index() == 0 and coop_tabs[session.hud._card_coop.WIFI].get_index() == 1, "Online tab appears first (left) and Local (Wi-Fi) tab appears second (right)")
	_assert(coop_tabs[session.hud._card_coop.ONLINE].text == "Online" and coop_tabs[session.hud._card_coop.WIFI].text == "Local (Wi-Fi)", "EN Co-op tab labels are Online and Local (Wi-Fi)")
	Loc.set_language("ru")
	session.hud._card_coop.refresh_texts()
	_assert(coop_tabs[session.hud._card_coop.ONLINE].text == "Онлайн" and coop_tabs[session.hud._card_coop.WIFI].text == "Локально (Wi-Fi)", "RU Co-op tab labels are Онлайн and Локально (Wi-Fi)")
	_assert(session.hud._btn_nav_quit != null and session.hud._btn_nav_quit.visible and session.hud._btn_nav_quit.text == "Выход", "Main menu displays RU Quit button (Выход)")
	Loc.set_language("en")
	_assert(session.hud._btn_nav_quit.text == "Quit", "Main menu displays EN Quit button (Quit)")
	session.hud._card_coop.set_subview("hub")
	_assert(session.hud._card_coop._hub_view.visible and session.hud._card_coop._quick_start_btn.visible and session.hud._card_coop._hub_join_btn.visible and session.hud._card_coop._hub_create_btn.visible, "Co-op Hub displays exact 3 clean buttons (Quick Start, Join Game, Create Lobby)")
	session.hud._card_coop.set_subview("join")
	session.hud._card_coop.last_list = "force_refresh"
	session.hud._card_coop.show_rooms([])
	_assert(session.hud._card_coop._join_view.visible and session.hud._card_coop.radar.visible and session.hud._card_coop.invite.visible, "Co-op Join subview displays room list and private code input")
	session.hud._card_coop.show_rooms([{"code": "ZXCV", "host": "TestHost", "count": 1}])
	_assert(not session.hud._card_coop.radar.visible and session.hud._card_coop.rows.get_child_count() == 3, "Co-op Join subview lists open rooms cleanly")
	session.hud._card_coop.show_rooms([])
	_assert(session.hud._card_coop.radar.visible and session.hud._card_coop.rows.get_child_count() == 2, "Co-op Join subview cleans rows properly via slice(2)")
	session.hud._card_coop.set_subview("create")
	session.hud._card_coop._set_listed(true)
	var code_hidden_when_open: bool = not session.hud._card_coop._create_code_plate.visible
	session.hud._card_coop._set_listed(false)
	var code_shown_when_closed: bool = session.hud._card_coop._create_code_plate.visible
	var shown_code: String = session.hud._card_coop._create_code_val.text
	_assert(session.hud._card_coop._create_view.visible and session.hud._card_coop._btn_access_open.visible and session.hud._card_coop._btn_access_closed.visible and code_hidden_when_open and code_shown_when_closed and shown_code.length() == 4 and shown_code == session.hud._card_coop._draft_room_code and session.hud._card_coop._create_go_btn.visible, "Co-op Create subview hides code plate for Open and shows live 4-char room code when Closed is selected (%s)" % shown_code)
	_assert(not session.hud._card_coop._profile_btn.visible and not session.hud._card_coop.count_label.visible and session.hud._card_coop._join_title_lbl.text == Loc.t("COOP_JOIN_GAME"), "Co-op browser hides profile switch/Open Lobbies and shows Join Game title next to Back")

	NetRelay.room_code = "QWER"
	session.hud.toggle_pause_modal(true)
	_assert(session.hud._btn_pause_invite.visible and session.hud._btn_pause_invite.text.contains("QWER") and not session.hud._pause_modal.is_ancestor_of(session.hud._btn_pause_invite), "Pause menu shows separate mid-match co-op Invite button below pause card with live room code")
	session.hud.toggle_pause_modal(false)
	NetRelay.room_code = ""
	session.hud.toggle_pause_modal(true)
	_assert(not session.hud._btn_pause_invite.visible, "Pause menu hides Invite button in Solo mode")
	session.hud.toggle_pause_modal(false)

	SaveState.matches_completed = 0
	SaveState.review_prompted = false
	SaveState.review_prompt_count = 0
	SaveState.review_last_match = 0
	SaveState.review_opened_manually = false
	SaveState.review_pending_menu = false
	var r1: bool = SaveState.record_match_finished(false, 40.0)
	var r2: bool = SaveState.record_match_finished(false, 60.0)
	var r3: bool = SaveState.record_match_finished(false, 120.0)
	var m1: bool = SaveState.consume_menu_review_prompt()
	var m1_repeat: bool = SaveState.consume_menu_review_prompt()
	var r4_cool: bool = SaveState.record_match_finished(false, 140.0)
	var m_cool: bool = SaveState.consume_menu_review_prompt()
	_assert((not r1) and (not r2) and (not r3) and m1 and (not m1_repeat) and (not r4_cool) and (not m_cool) and SaveState.review_prompt_count == 1, "Defeat never pops review on death screen; arms calm menu prompt after >=2nd engaged match (>=90s) with cooldown")

	SaveState.matches_completed = 0
	SaveState.review_prompted = false
	SaveState.review_prompt_count = 0
	SaveState.review_last_match = 0
	SaveState.review_opened_manually = false
	SaveState.review_pending_menu = false
	var rv1: bool = SaveState.record_match_finished(true, 55.0)
	var rv2: bool = SaveState.record_match_finished(true, 55.0)
	SaveState.record_match_finished(false, 45.0)
	var rv3: bool = SaveState.record_match_finished(true, 80.0)
	SaveState.matches_completed += 5
	var rv4: bool = SaveState.record_match_finished(true, 80.0)
	_assert(rv1 and (not rv2) and rv3 and (not rv4) and SaveState.review_prompt_count == 2, "In-App Review triggers on first victory, respects 3-match cooldown for 2nd victory, and caps at 2 prompts")

	SaveState.matches_completed = 0
	SaveState.review_prompted = false
	SaveState.review_prompt_count = 0
	SaveState.review_last_match = 0
	SaveState.review_opened_manually = false
	SaveState.review_pending_menu = false
	SaveState.mark_review_opened_manually()
	_assert((not SaveState.record_match_finished(true, 120.0)) and (not SaveState.consume_menu_review_prompt()), "Manual Rate button tap permanently disables automatic review prompts")

	_assert(session.hud._btn_rate_game != null and session.hud._btn_rate_game.visible, "Settings drawer shows localized Rate Game button on native builds")
	session.hud.show_end_screen(false, 120.0, false)
	var rate_hidden_on_defeat: bool = not session.hud._btn_end_rate.visible
	session.hud.show_end_screen(true, 120.0, false)
	var rate_shown_on_victory: bool = session.hud._btn_end_rate.visible
	session.hud._end_modal.visible = false
	session.hud._modal_scrim.visible = false
	_assert(rate_hidden_on_defeat and rate_shown_on_victory, "End screen shows Rate Game button on Victory only and hides it on Defeat")

	# 17. v4.7.0 multilingual (TR/ES/PT), result share & end-screen peak dB checks
	var ad_cls = preload("res://scripts/autoload/android_device.gd")
	var old_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("ar")
	_assert(not session.hud._hud_root.is_layout_rtl() and not session.hud._safe_modal.is_layout_rtl(), "Arabic system locale preserves touch zones and keypad order")
	TranslationServer.set_locale(old_locale)
	for lang in Loc.SUPPORTED_LANGS:
		var sos := Loc.translate_for("STATUS_ALLY_DOWN",lang).to_lower()
		_assert(sos.contains("%s") and not sos.contains("radar") and not sos.contains("радар"), "Rescue alert names the player without referring to a map in "+lang)
	for new_lang in ["ar", "id"]:
		var missing := []
		for k in Loc.STRINGS:
			if not Loc.STRINGS[k].has(new_lang) and not Loc.LocExtra.TRANSLATIONS[new_lang].has(k):
				missing.append(k)
			var local := Loc.translate_for(k, new_lang)
			var en := Loc.translate_for(k, "en")
			if local.is_empty() or local.count("%s") != en.count("%s") or local.count("%d") != en.count("%d"):
				missing.append(k)
		_assert(missing.is_empty(), "Full translation and placeholders for %s %s" % [new_lang,missing])
		Loc.set_language(new_lang)
		_assert(session.hud._btn_lang.text == Loc.t("SET_LANG") and session.hud._btn_nav_settings.text == Loc.t("MENU_SETTINGS"), "Menu switches immediately to "+new_lang)
		SaveState.save_profile()
		Loc.set_language("en")
		SaveState.load_profile()
		_assert(Loc.current_lang == new_lang, "Language choice survives reloading: "+new_lang)
	_assert(session.hud._font_sans.fallbacks[0].has_char("ع".unicode_at(0)), "Bundled Arabic glyphs available offline")
	for extra_lang in ["tr", "es", "pt", "ar", "id"]:
		Loc.set_language(extra_lang)
		var missing_keys := 0
		var extra_em := false
		for k in Loc.STRINGS.keys():
			var val := Loc.t(k)
			if val == k:
				missing_keys += 1
			if val.find("—") != -1:
				extra_em = true
		_assert(missing_keys == 0 and not extra_em, "Language '%s' covers all Loc.STRINGS keys with 0 em-dashes" % extra_lang)
		var inv_l: String = ad_cls.build_invite_message("ab12", "", extra_lang)
		_assert(inv_l.find("AB12") != -1 and inv_l.find("play.google.com") != -1, "Invite message localized for %s" % extra_lang)
		var res_l: String = ad_cls.build_result_share_message(true, 125.0, 84, extra_lang)
		_assert(res_l.find("02:05") != -1 and res_l.find("84") != -1, "Result share message localized for %s" % extra_lang)
	Loc.set_language("en")
	session.hud._match_peak_db = 91
	session.hud.show_end_screen(true, 130.0, false)
	_assert(session.hud._btn_end_share != null and session.hud._btn_end_share.visible, "End screen displays Share result button")
	_assert(session.hud._end_sub_lbl.text.find("91 dB") != -1, "End screen displays peak noise dB readout")
	session.hud._end_modal.visible = false
	session.hud._modal_scrim.visible = false

	# 18. v4.8.0 Logical 14-Room Level Design & Oppressive Cyclic Chase Music checks
	var nii_models := [
		"prop_ward_bed", "prop_canteen_counter", "prop_reception_desk", "prop_autopsy_table",
		"prop_cryo_pod", "prop_switchgear", "prop_washbasin", "prop_pallet_drums"
	]
	for nm in nii_models:
		_assert(AssetLibrary.get_model_scene(nm) != null, "v4.8.0 Soviet thematic furniture model imported: " + nm)

	var chase_wav := SynthAudio._ensure_clip_loaded("chase_theme")
	_assert(chase_wav != null and chase_wav.stereo and chase_wav.get_length() >= 12.0 and chase_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Oppressive cyclic chase_theme.wav is stereo, >=12s (%.2fs) and loops seamlessly" % (chase_wav.get_length() if chase_wav else 0.0))

	session.start_match(77707, SaveState.DIFF_NORMAL)
	await get_tree().physics_frame
	await get_tree().physics_frame
	md = session.monster_director
	if not md._grid_baked:
		md._bake_walkability_grid()
	var blocked_nav := []
	for ni in range(md.nav_nodes.size()):
		var nc := md._world_to_grid(md.nav_nodes[ni])
		if not md._is_grid_cell_walkable(nc.x, nc.y):
			blocked_nav.append(ni)
	_assert(blocked_nav.is_empty(), "All 33 facility nav_nodes sit on unobstructed walkable cells %s" % [blocked_nav])

	var bad_pa := []
	for paid in session._pa_stations:
		var pa_pos: Vector3 = session._pa_stations[paid]["pos"] + Vector3(0, 0.24, 0)
		if not _reachable(session, pa_pos, "pa_id", paid):
			bad_pa.append(paid)
	_assert(bad_pa.is_empty(), "All 4 PA intercoms are unobstructed and reachable %s" % [bad_pa])

	var bad_lockers := []
	for lid in session._lockers:
		var lk_pos: Vector3 = (session._lockers[lid]["node"] as Node3D).global_position + Vector3(0, 1.08, 0)
		if not _reachable(session, lk_pos, "locker_id", lid):
			bad_lockers.append(lid)
	_assert(bad_lockers.is_empty(), "All 10 hiding lockers are unobstructed and reachable %s" % [bad_lockers])

	var bad_obj := []
	if not _reachable(session, Vector3(31.02, 1.34, -8.0), "interact_type", "safe"):
		bad_obj.append("safe")
	if not _reachable(session, Vector3(30.82, 0.78, -22.0), "interact_type", "generator"):
		bad_obj.append("generator")
	if not _reachable(session, Vector3(0.0, 1.4, -27.42), "interact_type", "exit_gate"):
		bad_obj.append("exit_gate")
	_assert(bad_obj.is_empty(), "All 3 core mission objectives (safe, generator, exit_gate) are reachable %s" % [bad_obj])

	# Verify starter supplies across 4 distinct seeds (covers all 6 tabletop spawn surfaces!)
	var bad_starters := []
	for test_seed in [1001, 2002, 3003, 4004]:
		session.start_match(test_seed, SaveState.DIFF_PRACTICE)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for pid in session._world_pickups:
			var body := (session._world_pickups[pid]["node"] as Node).find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
			if not _reachable(session, body.global_position, "pickup_id", pid):
				bad_starters.append("%d:%s@%s" % [test_seed, pid, str(body.global_position)])
	_assert(bad_starters.is_empty(), "All starter tabletop supply surfaces across 4 seeds are reachable %s" % [bad_starters])

	# 19. v5.0.0 UX Overhaul Regression Suite: Mic 0-200%, Stable Inventory, Chat, Pause 4 Buttons, Cutout Shift & Corpse on All Fours
	_assert(AssetLibrary.get_icon("ui_chat") != null, "Custom uploaded chat icon (ui_chat.png) loads cleanly")
	_assert(is_equal_approx(SaveState.MIC_SENSITIVITY_MIN, 0.0) and is_equal_approx(SaveState.MIC_SENSITIVITY_MAX, 2.0) and is_equal_approx(SaveState.MIC_SENSITIVITY_BASE_GAIN, 0.25), "Mic sensitivity range is 0-200% with 100% default equal to old 25% (0.25x gain)")
	SaveState.mic_sensitivity = 1.0
	_assert(is_equal_approx(SaveState.get_effective_mic_gain(), 0.25), "Default 100% mic sensitivity produces 0.25x effective gain")
	_assert(session.hud._menu_nav.offset_left >= 84.0, "Main Menu title and buttons shifted right for front camera cutout safety")
	_assert(not session.hud._btn_nav_how.visible, "How to Play button removed from Main Menu")

	session.start_match(77707, SaveState.DIFF_PRACTICE)
	await _wait_frames(3)
	var slot0_y_before: float = session.hud._slot_btns[0].get_global_rect().position.y
	session.hud.show_toast(Loc.t("START_GOAL_TOAST") + "\n" + Loc.t("START_GOAL_TOAST"))
	await _wait_frames(3)
	var slot0_y_after: float = session.hud._slot_btns[0].get_global_rect().position.y
	_assert(is_equal_approx(slot0_y_before, slot0_y_after), "Multi-line goal toast never shifts 5-slot inventory bar downward (before=%.1f, after=%.1f)" % [slot0_y_before, slot0_y_after])

	# Pause menu exact 4 buttons (Resume, Settings, How to Play, Main Menu; Restart hidden) + subviews
	session.hud.toggle_pause_modal(true)
	_assert(session.hud._btn_resume.visible and session.hud._btn_pause_settings.visible and session.hud._btn_pause_how.visible and session.hud._btn_to_menu.visible and not session.hud._btn_restart.visible, "Pause menu has exact 4 main buttons (Resume, Settings, How to Play, Main Menu) and hides Restart")
	session.hud._set_pause_subview("settings")
	_assert(session.hud._pause_settings_view.visible and session.hud._pause_gen_box.visible and session.hud._pause_slider_sens.visible and session.hud._pause_slider_vol.visible, "Pause Settings General tab shows camera sensitivity and master volume")
	session.hud._set_pause_settings_tab("mic")
	_assert(session.hud._pause_mic_box.visible and session.hud._pause_mic_mode_btns.size() == 3 and session.hud._pause_voice.is_visible_in_tree(), "Pause Settings Mic tab shows 3 mic mode buttons and voice sensitivity/team controls")
	session.hud._set_pause_subview("how")
	_assert(session.hud._pause_how_view.visible and session.hud._how_sketch.is_visible_in_tree(), "Pause How to Play subview displays 4-page illustrated manual")
	session.hud.toggle_pause_modal(false)

	# In-game chat send/receive + unread dot
	session.hud.clear_chat()
	session.hud.chat_message_submitted.emit("Found fuse in Lab")
	_assert(session.hud._chat_entries.size() == 1, "Local chat submission adds message to live HUD feed")
	session._on_remote_event("PEER-CHAT", "chat", {"callsign": "MAKS", "text": "Opening gate now"})
	_assert(session.hud._chat_entries.size() == 2 and session.hud._chat_unread, "Incoming multiplayer chat message displays and lights unread indicator")
	session.hud.toggle_chat_input(true)
	_assert(session.hud._chat_panel.visible and not session.hud._chat_unread, "Opening chat input clears unread indicator")
	session.hud.toggle_chat_input(false)

	# Permanent dead player stays visible frozen on all fours + static corpse persists if dead peer disconnects
	NetRelay._handle_packet({"t": "peer_joined", "player_id": "CORPSE-1", "callsign": "VIKTOR"})
	NetRelay._handle_packet({"t": "player_state", "player_id": "CORPSE-1", "state": {"callsign": "VIKTOR", "pos": [-14.0, 0.0, 5.0], "hiding": true}})
	var corpse_rl: RemoteListener = session.remote_listeners["CORPSE-1"]
	session._on_remote_event("CORPSE-1", "player_died", {"callsign": "VIKTOR", "pos": [-14.0, 0.0, 5.0], "yaw": 1.2})
	corpse_rl._process(0.1)
	_assert(corpse_rl.is_dead and corpse_rl.visible and corpse_rl._ally_shape.disabled and corpse_rl._corpse_posed, "Permanently dead remote player stays visible, non-revivable, and frozen on all fours")
	var dyn_before := session.dynamic_root.get_child_count()
	session._on_peer_removed("CORPSE-1")
	_assert(session.dynamic_root.get_child_count() == dyn_before + 1, "Disconnecting permanently dead teammate leaves static all-fours corpse model in the facility")

	Loc.set_language("en")
	SaveState.difficulty = SaveState.DIFF_NORMAL
	SaveState.callsign = "SURVIVOR"
	SaveState.callsign_set = false
	SaveState.double_tap_hints_done = 0
	SaveState.reduce_motion = false
	SaveState.tutorial_completed = false
	SaveState.total_escapes = 0
	SaveState.best_escape_sec = 0.0
	SaveState.matches_completed = 0
	SaveState.review_prompted = false
	SaveState.review_prompt_count = 0
	SaveState.review_last_match = 0
	SaveState.review_opened_manually = false
	SaveState.review_pending_menu = false
	SaveState.save_profile()

	session.queue_free()
	await get_tree().process_frame

	print("=== SUMMARY: %d / %d CHECKS PASSED ===" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
