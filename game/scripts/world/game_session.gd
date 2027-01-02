class_name GameSession
extends Node3D

const AndroidDevice := preload("res://scripts/autoload/android_device.gd")

enum Phase { MAIN_MENU, PLAYING, TRANSITION, ENDED }

var phase: Phase = Phase.MAIN_MENU
var world_container: Node3D
var dynamic_root: Node3D
var player: ListenerPlayer
var monster_director: MonsterDirector
var hud: BrutalHud

# Menu Diorama refs
const Briefing = preload("res://scripts/world/briefing_room.gd")
var _briefing: Briefing
var _menu_cam: Camera3D = null
var _menu_stalker: Node3D = null
var _menu_time := 0.0
var _menu_anim: AnimationPlayer
var _menu_pose: MonsterDirector.ListenerPose
var _menu_rim: OmniLight3D
var _menu_pointer := Vector2.ZERO
var _menu_reaction := 0.0
var _menu_stage := 0

# Active Facility State (Zero Time Limit / Zero Day Cap!)
var current_seed: int = 10707
var current_difficulty: int = SaveState.DIFF_NORMAL
var match_elapsed_sec: float = 0.0

var safe_code: String = "4829"
var _generator_pad := false
var _fuse_operator := ""
var _note_read := false
var safe_opened: bool = false
var planks_removed: bool = false
var cable_cut: bool = false
var power_restored: bool = false
var padlock_unlocked: bool = false
var gate_opening: bool = false

var _map_data: Dictionary = {}
var _doors: Array[Dictionary] = []
var _vents: Dictionary = {}
var _pa_stations: Dictionary = {}
var _holding_cage: Dictionary = {}
var _glass_hazards: Array[Dictionary] = []
var _wheelchair_hazards: Array[Dictionary] = []
var _lockers: Dictionary = {}
var _hide_desks: Array[AABB] = []
var _cabinets: Dictionary = {}
var _flicker_lights: Array[Dictionary] = []
var _fan_blades: Array[Node3D] = []
var _world_pickups: Dictionary = {}
# A disconnected carrier returns unique equipment to its last pickup point.
const UNIQUE_TOOLS := ["crowbar","cutters","key","fuse"]
var _carriers := {}
var _flying_items: Array[Dictionary] = []
var _active_flares: Array[Dictionary] = []
var _next_pickup_seq: int = 1

var remote_listeners: Dictionary = {}
var _snapshot_sent: Dictionary = {}
var _jumpscare_active: bool = false
var _spectate_cam: Camera3D = null
var _spectate_peer_id: String = ""
var _tut_start_pos: Vector3 = Vector3.ZERO
var _tut_prev_flashlight: bool = true
var _tut_prev_inv_count: int = 0


func _ready() -> void:
	if OS.get_name() in ["Android", "iOS"]:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
		Engine.max_fps = 60

	world_container = Node3D.new()
	world_container.name = "WorldContainer"
	add_child(world_container)

	dynamic_root = Node3D.new()
	dynamic_root.name = "DynamicRoot"
	add_child(dynamic_root)

	player = ListenerPlayer.new()
	player.name = "LocalSurvivor"
	player.controls_enabled = false
	add_child(player)

	monster_director = MonsterDirector.new()
	monster_director.name = "MonsterDirector"
	monster_director.local_player = player
	monster_director.remote_players = remote_listeners
	add_child(monster_director)

	hud = BrutalHud.new()
	hud.name = "BrutalHud"
	add_child(hud)
	hud.bind_player(player)
	hud.rescue.peers = remote_listeners
	hud.radio_pulsed.connect(_menu_signal)
	hud.menu_noise.connect(func():
		if phase == Phase.MAIN_MENU and _menu_reaction <= 0.0:
			_menu_reaction = 0.52
			_menu_stage = 0
	)

	player.interact_requested.connect(_on_player_interact)
	player.item_dropped.connect(_on_player_item_dropped)
	player.flare_deployed.connect(_on_player_flare_deployed)
	monster_director.player_caught_by_stalker.connect(_on_local_player_caught)
	monster_director.door_smashed_nearby.connect(_on_door_smashed_nearby)

	hud.start_solo_requested.connect(_on_start_solo)
	hud.start_coop_match_requested.connect(_on_start_coop_host)
	hud.restart_match_requested.connect(_on_restart_requested)
	hud.return_to_menu_requested.connect(enter_main_menu)
	hud.safe_code_submitted.connect(_on_safe_code_submitted)
	hud.spectate_next_requested.connect(_cycle_spectator_target)
	hud.chat_message_submitted.connect(_on_local_chat_submitted)

	NetRelay.peer_updated.connect(_on_peer_updated)
	NetRelay.peer_removed.connect(_on_peer_removed)
	NetRelay.peer_voice_received.connect(_on_peer_voice)
	hud._card_coop.hidden.connect(_stop_peer_voices)
	NetRelay.remote_event_received.connect(_on_remote_event)
	NetRelay.room_left.connect(_on_room_left)
	NetRelay.host_migrated.connect(_on_host_migrated)
	Loc.language_changed.connect(_on_language_changed)

	enter_main_menu()
	if YandexSDK != null:
		YandexSDK.call_deferred("game_ready")


func _exit_tree() -> void:
	SynthAudio.stop_loops()


func _clear_world() -> void:
	_clear_finale()
	monster_director.clear_stalker()
	for ch in world_container.get_children():
		ch.queue_free()
	for ch in dynamic_root.get_children():
		ch.queue_free()
	_world_pickups.clear()
	_carriers.clear()
	_flying_items.clear()
	_active_flares.clear()
	_doors.clear()
	_vents.clear()
	_pa_stations.clear()
	_holding_cage.clear()
	_glass_hazards.clear()
	_wheelchair_hazards.clear()
	_lockers.clear()
	_hide_desks.clear()
	_cabinets.clear()
	_flicker_lights.clear()
	_fan_blades.clear()
	_menu_cam = null
	_menu_stalker = null
	_menu_pose = null
	_menu_rim = null
	_menu_anim = null
	_snapshot_sent.clear()
	_stop_spectating()


func _on_local_chat_submitted(text: String) -> void:
	if phase != Phase.PLAYING:
		return
	var clean := text.strip_edges().left(96)
	if clean.is_empty():
		return
	hud.add_chat_message(SaveState.callsign, clean, true)
	NetRelay.send_game_event("chat", {"callsign": SaveState.callsign, "text": clean})


func _safe_drop_pos(raw_pos: Vector3) -> Vector3:
	var out := Vector3(raw_pos.x, maxf(0.08, raw_pos.y), raw_pos.z)
	for lk in _lockers.values():
		var inside: Vector3 = lk.get("inside_pos", Vector3.ZERO)
		if Vector2(out.x - inside.x, out.z - inside.z).length() < 0.75:
			var ex: Vector3 = lk.get("exit_pos", out)
			return Vector3(ex.x, 0.08, ex.z)
	return Vector3(out.x, 0.08, out.z)


func _spawn_dead_corpse(skin_idx: int, pos: Vector3, yaw: float, corpse_callsign: String) -> Node3D:
	if dynamic_root == null:
		return null
	var idx := clampi(skin_idx, 0, RemoteListener.ROBOT_MODELS.size() - 1)
	var model_name := RemoteListener.ROBOT_MODELS[idx]
	if AssetLibrary.get_model_scene(model_name) == null:
		model_name = "survivor_hazmat"
	var holder := Node3D.new()
	holder.name = "DeadCorpse"
	holder.position = Vector3(pos.x, maxf(0.0, pos.y), pos.z)
	holder.rotation.y = yaw
	dynamic_root.add_child(holder)

	var avatar := AssetLibrary.instantiate_model(model_name)
	holder.add_child(avatar)
	var anim := AssetLibrary.find_animation_player(avatar)
	if anim != null:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var downed_clip := ""
		var idle_clip := ""
		for aname in anim.get_animation_list():
			var norm := aname.to_lower().replace("_", "").replace("-", "").replace(" ", "")
			if norm.contains("downed"):
				downed_clip = aname
			elif norm.contains("idle"):
				idle_clip = aname
		var clip := downed_clip if not downed_clip.is_empty() else idle_clip
		if not clip.is_empty():
			anim.play(clip, 0.0)
			anim.seek(0.25, true)

	if not corpse_callsign.is_empty():
		var lbl := Label3D.new()
		lbl.position = Vector3(0, 0.95, 0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 26
		lbl.outline_size = 6
		lbl.outline_modulate = RemoteListener.COL_INK
		lbl.modulate = RemoteListener.COL_PAPER_DIM
		lbl.uppercase = true
		lbl.text = corpse_callsign.left(16) + " · OFF"
		holder.add_child(lbl)
	return holder


func _drop_local_critical_items_on_leave() -> void:
	if phase != Phase.PLAYING or NetRelay.room_code.is_empty() or player == null or player.is_dead:
		return
	var base_pos := _safe_drop_pos(player.global_position)
	var drop_idx := 0
	for i in range(ListenerPlayer.MAX_SLOTS):
		var iid := player.inventory[i]
		if iid.is_empty() or not (iid in UNIQUE_TOOLS) or _obsolete(iid):
			continue
		player.inventory[i] = ""
		var ang := float(drop_idx) * (TAU / 4.0)
		var dpos := base_pos + Vector3(cos(ang) * 0.36, 0.0, sin(ang) * 0.36)
		var pid := "drop_%s_%s" % [SaveState.player_id, iid]
		_carriers.erase(iid)
		NetRelay.send_game_event("spawn_pickup", {"pid": pid, "iid": iid, "pos": [dpos.x, dpos.y, dpos.z]})
		drop_idx += 1


# ===========================================================================
# 1. LIVE 3D MAIN MENU
# ===========================================================================
func enter_main_menu() -> void:
	if phase == Phase.PLAYING and not NetRelay.room_code.is_empty():
		_drop_local_critical_items_on_leave()
		NetRelay.leave_room()
	phase = Phase.MAIN_MENU
	_jumpscare_active = false
	if YandexSDK != null:
		YandexSDK.gameplay_stop()
	_clear_world()
	player.controls_enabled = false
	player.visible = false
	for pid in remote_listeners.keys():
		var rl := remote_listeners[pid] as RemoteListener
		if is_instance_valid(rl):
			rl.visible = false
			rl.set_process(false)
			rl._fan.stop()
			rl.stop_voice()

	var dio := FloorGenerator.build_menu_diorama(world_container)
	_menu_cam = dio["camera"] as Camera3D
	_briefing = Briefing.new()
	dio["root"].add_child(_briefing)
	_menu_stalker = dio["stalker"] as Node3D
	_menu_rim = dio["rim"]
	_menu_anim = AssetLibrary.find_animation_player(_menu_stalker)
	_menu_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_menu_pose = MonsterDirector.ListenerPose.new()
	monster_director._find_skeleton(_menu_stalker).add_child(_menu_pose)
	_menu_time = 0.0
	_menu_pointer = Vector2.ZERO
	_menu_reaction = 0.0
	_menu_stage = 0
	_flicker_lights = dio["flicker_lights"]
	if SynthAudio.has_method("set_menu_music"):
		SynthAudio.set_menu_music(true)
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	hud.show_main_menu()
	if SaveState.consume_menu_review_prompt():
		AndroidDevice.request_in_app_review()


func _menu_signal(stage: int) -> void:
	if phase != Phase.MAIN_MENU:
		return
	_menu_stage = stage
	_menu_reaction = 2.1
	var clip: String = ["Listen", "Echolocate", "Alert"][stage - 1]
	var sound: String = ["monster_click_idle", "echolocate_click", "monster_breath_rasp"][stage - 1]
	if stage == 3:
		SynthAudio.stalker_voice()
	else:
		SynthAudio.play_2d(sound, -5.0, 0.92)
	_menu_anim.play(clip, 0.16)


func _update_menu(delta: float) -> void:
	_menu_time += delta
	var rm := SaveState.reduce_motion
	if _menu_reaction > 0.0:
		_menu_reaction = maxf(0.0, _menu_reaction - delta)
		if _menu_reaction == 0.0 and _menu_stage != 0:
			_menu_anim.play("Idle", 0.42)
	var response := smoothstep(0.0, 0.48, _menu_reaction)
	var approach := response * smoothstep(0.0, 0.65, 2.1 - _menu_reaction) if _menu_stage == 3 else 0.0
	var vp := get_viewport()
	var cursor := (vp.get_mouse_position() / vp.get_visible_rect().size - Vector2.ONE * 0.5).limit_length(0.5)
	var follow := 1.0 - exp(-delta * 5.0)
	_menu_pointer = _menu_pointer.lerp(Vector2.ZERO if rm else cursor, follow)
	var sway := 0.0 if rm else sin(_menu_time * 0.55) * 0.018
	_menu_cam.position = Vector3(-0.15 + sway + _menu_pointer.x * 0.12, 1.84 - _menu_pointer.y * 0.08, 2.48)
	if not rm:
		_menu_cam.fov = 42.0 - 5.0 * approach
	else:
		_menu_cam.fov = 42.0
	var browser := hud._card_coop
	var in_room := browser.is_visible_in_tree() and not NetRelay.room_code.is_empty()
	var in_gate := browser.is_visible_in_tree() and browser.is_identity_gate_visible()
	_briefing.update_view(_menu_cam, delta, in_room, browser._speaking_until, rm, in_gate, browser.get_gate_preview_callsign())
	var turn := _menu_pointer.x * 0.64 - 0.17
	if _menu_stage == 0:
		turn -= response * 0.32
	_menu_pose.bearing = lerpf(_menu_pose.bearing, lerpf(turn, -0.14, approach), follow)
	_menu_rim.light_energy = 2.7 + response * 1.4 + approach * 2.0


func _on_start_solo(diff: int) -> void:
	NetRelay.start_solo_mode()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seed_val := rng.randi_range(10000, 999999)
	if DisplayServer.get_name() != "headless":
		hud.show_loading_curtain(true)
		await get_tree().process_frame
	start_match(seed_val, diff)


func _on_start_coop_host(diff: int) -> void:
	if NetRelay.room_code.is_empty() or not NetRelay.is_host:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := rng.randi_range(10000, 999999)
	NetRelay.send_game_event("start_match", {"seed": s, "diff": diff})
	if DisplayServer.get_name() != "headless":
		hud.show_loading_curtain(true)
		await get_tree().process_frame
	start_match(s, diff)


func _on_restart_requested() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := rng.randi_range(10000, 999999)
	if not NetRelay.room_code.is_empty() and NetRelay.is_host:
		NetRelay.send_game_event("start_match", {"seed": s, "diff": current_difficulty})
	start_match(s, current_difficulty)


# ===========================================================================
# 2. MATCH START & 14-ROOM FACILITY INITIALIZATION
# ===========================================================================
func start_match(seed_val: int, difficulty: int) -> void:
	_clear_world()
	_snapshot_sent.clear()
	phase = Phase.PLAYING
	if SynthAudio.has_method("set_menu_music"):
		SynthAudio.set_menu_music(false)
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	_jumpscare_active = false
	current_seed = seed_val
	current_difficulty = difficulty
	match_elapsed_sec = 0.0

	_generator_pad = false
	_fuse_operator = ""
	_note_read = false
	safe_opened = false
	planks_removed = false
	cable_cut = false
	power_restored = false
	padlock_unlocked = false
	gate_opening = false
	_next_pickup_seq = 1

	_map_data = FloorGenerator.build_facility_map(world_container, seed_val)
	safe_code = str(_map_data["safe_code"])
	_doors = _map_data["doors"]
	_vents = _map_data["vents"]
	_pa_stations = _map_data["pa_stations"]
	_holding_cage = _map_data["holding_cage"]
	_glass_hazards = _map_data["glass_hazards"]
	_wheelchair_hazards = _map_data["wheelchair_hazards"]
	_lockers = _map_data["lockers"]
	_hide_desks = _map_data["hide_desks"]
	_cabinets = _map_data["cabinets"]
	_flicker_lights = _map_data["flicker_lights"]
	_fan_blades = _map_data.get("fan_blades", [])

	# Open Holding Cage door initially until someone is captured into it!
	_set_holding_cage_locked(false)

	for sp in _map_data["initial_spawns"]:
		_spawn_world_pickup(str(sp["item_id"]), sp["pos"], "init_" + str(_next_pickup_seq))

	var spawns: Array = _map_data["player_spawns"]
	var spawn_idx := 0
	if not NetRelay.room_code.is_empty() and not NetRelay.is_host:
		spawn_idx = clampi(NetRelay.peers.size(), 1, 3)
	player.visible = true
	player.reset_for_new_day(spawns[spawn_idx], true)
	if difficulty == SaveState.DIFF_NIGHTMARE:
		player.wounds = 1
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	player.controls_enabled = true
	player.camera.make_current()
	AcousticBus.set_listener_position(player.head.global_position)

	var peer_idx := 1
	for pid in remote_listeners.keys():
		var rl := remote_listeners[pid] as RemoteListener
		if is_instance_valid(rl):
			var rl_idx := clampi(peer_idx, 1, 3)
			if rl_idx == spawn_idx:
				rl_idx = 0
			var rpos: Vector3 = spawns[rl_idx]
			rl.global_position = rpos
			rl._target_pos = rpos
			rl.stop_voice()
			rl.is_downed = false
			rl.is_dead = false
			rl.set_process(true)
			rl.visible = not rl.is_hiding
			peer_idx += 1

	if not NetRelay.room_code.is_empty():
		player._sync_network(1.0)

	monster_director.spawn_stalker(
		_map_data["monster_spawn"],
		difficulty,
		_map_data["nav_nodes"],
		_map_data["nav_adj"],
		_doors,
		_lockers
	)

	hud.bind_minimap_world(
		monster_director,
		remote_listeners,
		_map_data["wall_segments"],
		_doors,
		_vents
	)
	hud.relay_pending = false
	hud.show_gameplay_hud()
	hud.update_objectives(false, false, false, false)
	hud.set_sector_name(FloorGenerator.get_sector_at(player.global_position, Loc.current_lang))
	_tut_start_pos = player.global_position
	_tut_prev_flashlight = player.flashlight_on
	_tut_prev_inv_count = 0
	hud.start_tutorial_if_needed(false)


func _animate_prop(node: Node3D, property: NodePath, target: float) -> void:
	var previous := node.get_meta("motion", null) as Tween if node.has_meta("motion") else null
	if previous != null and previous.is_valid():
		previous.kill()
	var start := float(node.get_indexed(property))
	var motion := node.create_tween()
	node.set_meta("motion", motion)
	for i in range(1, 5):
		var value := lerpf(start, target, smoothstep(0, 4, i))
		motion.tween_property(node, property, value, 0.0).set_delay(1.0 / 12.0)


func _set_holding_cage_locked(locked: bool) -> void:
	if _holding_cage.is_empty():
		return
	_holding_cage["is_locked"] = locked
	var piv := _holding_cage.get("door_pivot") as Node3D
	var dsh := _holding_cage.get("door_shape") as CollisionShape3D
	if piv != null:
		_animate_prop(piv, ^"rotation:y", 0.0 if locked else -1.48)
	if dsh != null:
		dsh.disabled = not locked


func _obsolete(item: String) -> bool:
	match item:
		"crowbar": return planks_removed
		"cutters": return cable_cut
		"fuse": return power_restored or not _fuse_operator.is_empty()
		"key": return padlock_unlocked
		"code_note": return _note_read or safe_opened
		"screwdriver":
			for vent in _vents.values():
				if not vent.is_open:
					return false
			return not _vents.is_empty()
	return false


func _retire_tools() -> void:
	# Also retire duplicate tools, tools on the floor and those used by a teammate.
	for item in player.inventory.duplicate():
		if _obsolete(item):
			player.consume_item_by_id(item)
	for pid in _world_pickups.keys():
		if _obsolete(_world_pickups[pid].item_id):
			_remove_world_pickup(pid)
	for c_item in _carriers.keys():
		if _obsolete(str(c_item)):
			_carriers.erase(c_item)


func _spawn_world_pickup(item_id: String, pos: Vector3, custom_id: String = "") -> String:
	var pid := custom_id
	if pid.is_empty():
		pid = "pk_%s_%d" % [SaveState.player_id, _next_pickup_seq]
	_next_pickup_seq += 1

	if _obsolete(item_id) or _world_pickups.has(pid):
		return pid

	_carriers.erase(item_id)
	var holder := Node3D.new()
	holder.position = pos
	dynamic_root.add_child(holder)

	var mdl := AssetLibrary.instantiate_model("item_" + item_id)
	holder.add_child(mdl)

	var sb := StaticBody3D.new()
	sb.collision_layer = 8 # Interaction ray only. Never block movement or thrown items.
	sb.position = Vector3(0, 0.14, 0)
	sb.set_meta("interact_type", "pickup")
	sb.set_meta("pickup_id", pid)
	sb.set_meta("item_id", item_id)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.48, 0.36, 0.48)
	cs.shape = box
	sb.add_child(cs)
	holder.add_child(sb)

	_world_pickups[pid] = {
		"node": holder,
		"item_id": item_id
	}
	return pid


# ===========================================================================
# 3. INTERACTIONS, VENTS, PA LURES, HOLDING CAGE & PUZZLES
# ===========================================================================
func _raycast_interactable(origin: Vector3, dir: Vector3) -> Node:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 3.1)
	q.collision_mask = 1 | 8 | 16
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return null
	var col := hit.get("collider") as Node
	if col != null and col.has_meta("interact_type"):
		return col
	return null


func _build_aim_prompt_for(col: Node) -> String:
	if player.is_dead:
		return ""
	if player.is_downed:
		if player.has_item_in_inventory("syringe") >= 0:
			return Loc.t("PROMPT_SELF_REVIVE")
		return ""
	if player.is_hiding_in_locker:
		return Loc.t("PROMPT_EXIT_LOCKER")
	if col == null:
		return ""
	var itype := str(col.get_meta("interact_type"))
	var held := player.get_equipped_item()

	match itype:
		"pickup":
			var iid := str(col.get_meta("item_id"))
			var iname := Loc.t("CIPHER_NOTE") if iid == "code_note" else Loc.t("ITEM_" + iid)
			return Loc.t("PROMPT_TAKE") % iname
		"door":
			var did := str(col.get_meta("door_id"))
			for d in _doors:
				if d["id"] == did:
					return Loc.t("PROMPT_DOOR_CLOSE" if bool(d["is_open"]) else "PROMPT_DOOR_OPEN")
		"vent":
			var vid := str(col.get_meta("vent_id"))
			if _vents.has(vid) and not bool(_vents[vid]["is_open"]):
				var has_driver := (held == "screwdriver" or player.has_item_in_inventory("screwdriver") >= 0)
				return Loc.t("PROMPT_VENT_UNSCREW" if has_driver else "PROMPT_VENT_FORCE")
		"pa_intercom":
			var paid := str(col.get_meta("pa_id"))
			if _pa_stations.has(paid):
				var cd := float(_pa_stations[paid]["cooldown"])
				if cd > 0.0:
					return Loc.t("PROMPT_PA_COOLDOWN") % int(ceil(cd))
				return Loc.t("PROMPT_PA_LURE")
		"cage_door":
			if not _holding_cage.is_empty() and bool(_holding_cage.get("is_locked", false)):
				return Loc.t("PROMPT_CAGE_UNLOCK")
		"locker":
			return Loc.t("PROMPT_HIDE_LOCKER")
		"cabinet":
			var cid := str(col.get_meta("cabinet_id"))
			if _cabinets.has(cid) and not bool(_cabinets[cid]["is_open"]):
				return Loc.t("SEARCH_DESK") if cid.begins_with("desk_") else Loc.t("PROMPT_SEARCH_DRAWER")
		"safe":
			return Loc.t("PROMPT_SAFE_OPENED") if safe_opened else Loc.t("PROMPT_SAFE_ENTER")
		"generator":
			if power_restored:
				return Loc.t("PROMPT_GEN_ONLINE")
			if not _fuse_operator.is_empty():
				return Loc.t("SEND_TO_GATE")
			return Loc.t("PROMPT_GEN_INSERT") if held == "fuse" else Loc.t("PROMPT_GEN_NEED_FUSE")
		"exit_gate":
			if not _fuse_operator.is_empty() and not power_restored:
				return Loc.t("SEND_TO_GATE" if _fuse_operator == SaveState.player_id and _any_remote_teammate_active() else "CLOSE_RELAY")
			if planks_removed and cable_cut and power_restored and padlock_unlocked:
				return Loc.t("REGROUP") if _crew_away() else Loc.t("PROMPT_EXIT_ESCAPE")
			if held == "crowbar" and not planks_removed:
				return Loc.t("PROMPT_EXIT_PRY")
			if held == "cutters" and not cable_cut:
				return Loc.t("PROMPT_EXIT_CUT")
			if held == "key" and not padlock_unlocked:
				return Loc.t("PROMPT_EXIT_UNLOCK")
			var rem := int(not planks_removed) + int(not cable_cut) + int(not power_restored) + int(not padlock_unlocked)
			return Loc.t("PROMPT_EXIT_LOCKED") % rem
		"ally":
			var pid := str(col.get_meta("peer_id"))
			if remote_listeners.has(pid):
				var ally := remote_listeners[pid] as RemoteListener
				if ally.is_downed and not ally.is_dead:
					return Loc.t("PROMPT_REVIVE_ALLY") % ally.callsign
	return ""


func _record_double_tap_hint_progress() -> void:
	if SaveState != null and SaveState.double_tap_hints_done < 3:
		SaveState.double_tap_hints_done += 1
		SaveState.save_profile()


func _on_player_interact(aim_origin: Vector3, aim_dir: Vector3) -> void:
	if phase != Phase.PLAYING or player == null or player.is_dead:
		return

	# Self-revive with Adrenaline Syringe when downed!
	if player.is_downed:
		if player.consume_item_by_id("syringe"):
			player.is_downed = false
			player.downed_timer = 90.0
			player.adrenaline_timer = 10.0
			SynthAudio.play_2d("item_pickup", 0.0, 1.35)
			hud.show_toast(Loc.t("TOAST_SYRINGE_USED"))
		return

	if player.is_hiding_in_locker:
		var lid := player.current_locker_id
		if _lockers.has(lid):
			var lk: Dictionary = _lockers[lid]
			lk["occupied"] = false
			var door_piv := lk.get("door_pivot") as Node3D
			if is_instance_valid(door_piv):
				_animate_prop(door_piv, ^"rotation:y", 0.0)
			player.exit_locker(lk["exit_pos"])
			SynthAudio.play_3d("locker_clang", lk["exit_pos"], -5.0, 1.05)
			AcousticBus.emit_noise(lk["exit_pos"], 5.0, 0.25, "locker")
		return

	var col := _raycast_interactable(aim_origin, aim_dir)
	if col == null:
		player.try_use_held_consumable()
		return

	var itype := str(col.get_meta("interact_type"))
	var held := player.get_equipped_item()

	match itype:
		"pickup":
			var pid := str(col.get_meta("pickup_id"))
			var iid := str(col.get_meta("item_id"))
			if not _world_pickups.has(pid):
				return
			if iid != "code_note" and not player.add_item_to_inventory(iid):
				hud.show_toast(Loc.t("PROMPT_INV_FULL"))
				return
			SynthAudio.play_2d("item_pickup", -3.0)
			_take_pickup(pid,SaveState.player_id)
			_record_double_tap_hint_progress()
			hud.advance_tutorial_if_step(2)
			NetRelay.send_game_event("pickup_taken", {"pid": pid, "iid": iid})
			if iid == "code_note":
				_read_note(true)

		"door":
			var did := str(col.get_meta("door_id"))
			_toggle_door(did, true)
			_record_double_tap_hint_progress()

		"vent":
			var vid := str(col.get_meta("vent_id"))
			var silent := (held == "screwdriver" or player.has_item_in_inventory("screwdriver") >= 0)
			_open_vent_hatch(vid, silent, true)
			_record_double_tap_hint_progress()

		"pa_intercom":
			var paid := str(col.get_meta("pa_id"))
			_trigger_pa_intercom(paid, true)
			_record_double_tap_hint_progress()

		"cage_door":
			_unlock_holding_cage(true)
			_record_double_tap_hint_progress()

		"locker":
			var lid := str(col.get_meta("locker_id"))
			if _lockers.has(lid):
				var lk: Dictionary = _lockers[lid]
				var prev_pos := player.global_position
				lk["occupied"] = true
				var door_piv := lk.get("door_pivot") as Node3D
				if is_instance_valid(door_piv):
					_animate_prop(door_piv, ^"rotation:y", 0.14)
				player.enter_locker(lid, lk["inside_pos"], float(lk["look_yaw"]))
				SynthAudio.play_3d("locker_clang", lk["exit_pos"], -4.0)
				AcousticBus.emit_noise(lk["exit_pos"], 5.5, 0.28, "locker")
				monster_director.notify_player_hid_in_locker(lid, prev_pos)
				_record_double_tap_hint_progress()

		"cabinet":
			var cid := str(col.get_meta("cabinet_id"))
			_open_cabinet(cid, true)
			_record_double_tap_hint_progress()

		"safe":
			if not safe_opened:
				_generator_pad = false
				hud.open_safe_modal(player.known_safe_code)
				_record_double_tap_hint_progress()

		"generator":
			if not power_restored:
				if not _fuse_operator.is_empty():
					hud.show_toast(Loc.t("SEND_TO_GATE"))
				elif held == "fuse":
					_generator_pad = true
					hud.open_safe_modal("", _power_riddle()[0])
					_record_double_tap_hint_progress()
				else:
					hud.show_toast(Loc.t("PROMPT_GEN_NEED_FUSE"))

		"exit_gate":
			_interact_exit_gate(held)
			_record_double_tap_hint_progress()

		"ally":
			var peer_id := str(col.get_meta("peer_id"))
			if remote_listeners.has(peer_id):
				var ally := remote_listeners[peer_id] as RemoteListener
				if ally.is_downed and not ally.is_dead:
					var full_heal := false
					if held in ["medkit", "syringe"]:
						player.consume_equipped_item()
						full_heal = true
					SynthAudio.play_2d("item_pickup", -1.5, 1.2)
					NetRelay.send_game_event("revive_peer", {"target_id": peer_id, "heal": full_heal})
					_record_double_tap_hint_progress()


func _open_vent_hatch(vent_id: String, silent: bool, broadcast: bool) -> void:
	if not _vents.has(vent_id):
		return
	var v: Dictionary = _vents[vent_id]
	if bool(v["is_open"]):
		return
	v["is_open"] = true
	_retire_tools()
	var sh := v.get("shape") as CollisionShape3D
	if sh != null:
		sh.disabled = true
	var ga := v.get("grate_a") as Node3D
	var gb := v.get("grate_b") as Node3D
	if ga != null:
		ga.visible = false
	if gb != null:
		gb.visible = false

	var wpos: Vector3 = v["world_pos"]
	if silent:
		SynthAudio.play_3d("vent_open", wpos + Vector3(0, 0.5, 0), -4.0)
		if broadcast:
			AcousticBus.emit_noise(wpos, 2.5, 0.12, "vent_silent")
	else:
		SynthAudio.play_3d("plank_rip", wpos + Vector3(0, 0.5, 0), 1.5, 1.2)
		if broadcast:
			AcousticBus.emit_noise(wpos, 15.5, 0.78, "vent_force")
	if broadcast:
		NetRelay.send_game_event("vent_open", {"id": vent_id, "silent": silent})


func _trigger_pa_intercom(pa_id: String, broadcast: bool) -> void:
	if not _pa_stations.has(pa_id):
		return
	var st: Dictionary = _pa_stations[pa_id]
	if float(st["cooldown"]) > 0.0:
		return
	st["cooldown"] = 25.0
	var target_pos: Vector3 = st["target_speaker_pos"]
	SynthAudio.play_2d("keypad_beep", -2.0, 1.15)
	SynthAudio.play_3d("pa_siren", target_pos, 4.0)
	hud.show_toast(Loc.t("TOAST_PA_TRIGGERED") % FloorGenerator.get_sector_at(target_pos, Loc.current_lang))
	if broadcast:
		AcousticBus.emit_noise(target_pos, 38.0, 1.0, "pa_siren")
		NetRelay.send_game_event("pa_lure", {"id": pa_id})
	else:
		monster_director.on_network_noise(target_pos, 38.0, "pa_siren")


func _unlock_holding_cage(broadcast: bool) -> void:
	if _holding_cage.is_empty() or not bool(_holding_cage.get("is_locked", false)):
		return
	_set_holding_cage_locked(false)
	player.is_caged = false
	var cpos: Vector3 = _holding_cage["outside_pos"]
	SynthAudio.play_3d("padlock_open", cpos + Vector3(0, 1.2, 0), -1.0)
	SynthAudio.play_3d("door_creak", cpos + Vector3(0, 1.2, 0), -14.5, 0.9)
	if broadcast:
		AcousticBus.emit_noise(cpos, 8.5, 0.42, "cage_latch")
		NetRelay.send_game_event("cage_unlocked", {})


func _on_door_smashed_nearby(door_pos: Vector3) -> void:
	var d := player.global_position.distance_to(door_pos)
	if d < 14.0:
		player.add_camera_trauma(clampf(1.0 - d / 14.0, 0.25, 0.85))


func _take_pickup(pid: String, who: String) -> void:
	if _world_pickups.has(pid):
		var item: String = _world_pickups[pid].item_id
		if item in UNIQUE_TOOLS:
			var p: Vector3 = _world_pickups[pid].node.global_position
			_carriers[item] = {"id":who,"pos":[p.x,p.y,p.z],"pid":pid}
	_remove_world_pickup(pid)


func _remove_world_pickup(pid: String) -> void:
	if _world_pickups.has(pid):
		var n := _world_pickups[pid]["node"] as Node3D
		if is_instance_valid(n):
			n.queue_free()
		_world_pickups.erase(pid)


func _toggle_door(door_id: String, broadcast: bool) -> void:
	for d in _doors:
		if d["id"] == door_id:
			var next_open := not bool(d["is_open"])
			d["is_open"] = next_open
			d["target_angle"] = -1.52 if next_open else 0.0
			SynthAudio.play_3d("door_creak" if next_open else "door_close", d["world_pos"] + Vector3(0, 1.2, 0), -14.5 if next_open else -11.0)
			if broadcast:
				AcousticBus.emit_noise(d["world_pos"], 6.0, 0.30, "door")
				NetRelay.send_game_event("door_toggle", {"id": door_id, "open": next_open})
			break


func _open_cabinet(cab_id: String, broadcast: bool) -> void:
	if not _cabinets.has(cab_id):
		return
	var c: Dictionary = _cabinets[cab_id]
	if bool(c["is_open"]):
		return
	c["is_open"] = true
	var dp := c["drawer_pivot"] as Node3D
	if dp != null:
		_animate_prop(dp, ^"position:z", dp.position.z - 0.34)
	SynthAudio.play_3d("drawer_slide", (c["node"] as Node3D).global_position + Vector3(0, 0.7, 0), -3.0)
	var loot := str(c["loot_item"])
	if not loot.is_empty():
		_spawn_world_pickup(loot, c["item_spawn_pos"], "cab_loot_" + cab_id)
	if broadcast:
		AcousticBus.emit_noise((c["node"] as Node3D).global_position, 5.5, 0.25, "drawer")
		NetRelay.send_game_event("cabinet_open", {"id": cab_id})


func _read_note(broadcast: bool) -> void:
	_note_read = true
	# Encoded strip. The keypad shows the order of the contacts, never the answer.
	player.known_safe_code = safe_code[2] + safe_code[0] + safe_code[3] + safe_code[1]
	_retire_tools()
	hud.refresh_inventory_bar()
	if broadcast:
		NetRelay.send_game_event("note_shared", {})
	hud.show_toast(Loc.t("STRIP") % player.known_safe_code)


func _power_riddle() -> PackedStringArray:
	var a := 40 + posmod(current_seed, 29)
	var b := 10 + posmod(current_seed >> 6, 18)
	return PackedStringArray(["A = %d      B = %d\n[ A + B ]   [ A − B ]" % [a,b], "%02d%02d" % [a+b,a-b]])


func _crew_away() -> bool:
	if NetRelay.room_code.is_empty():
		return false
	var gate := _map_data["exit_gate"] as Node3D
	for ally: RemoteListener in remote_listeners.values():
		if not ally.is_dead and not ally.is_downed and not ally.is_frozen and ally.global_position.distance_to(gate.global_position) > 5.5:
			return true
	return false


func _prime_generator(operator: String) -> void:
	if power_restored or not _fuse_operator.is_empty():
		return
	_fuse_operator = operator
	_retire_tools()
	_sync_escape_ui()
	hud.show_toast(Loc.t("SEND_TO_GATE" if operator == SaveState.player_id else "TEAM_RELAY"))


func _on_safe_code_submitted(entered: String) -> void:
	if phase != Phase.PLAYING:
		return
	if _generator_pad and entered == _power_riddle()[1]:
		_generator_pad = false
		hud.close_safe_modal()
		if power_restored or not _fuse_operator.is_empty() or not player.consume_item_by_id("fuse"):
			return
		if NetRelay.room_code.is_empty() or not _any_remote_teammate_active():
			_activate_generator(true)
		else:
			_prime_generator(SaveState.player_id)
			NetRelay.send_game_event("relay_primed", {})
		return
	if not _generator_pad and entered == safe_code:
		hud.close_safe_modal()
		_unlock_safe(true)
		return
	hud._update_safe_display()
	SynthAudio.play_2d("keypad_error", 0.0)
	var source := _map_data["generator_node" if _generator_pad else "safe_node"] as Node3D
	AcousticBus.emit_noise(source.global_position, 16.0, 0.78, "alarm")


func _unlock_safe(broadcast: bool) -> void:
	if safe_opened:
		return
	safe_opened = true
	_retire_tools()
	var snode := _map_data.get("safe_node") as Node3D
	if snode != null:
		var spiv := AssetLibrary.find_child_by_prefix(snode, "SafeDoorPivot") as Node3D
		if spiv != null:
			_animate_prop(spiv, ^"rotation:y", -1.65)
	var kpos: Vector3 = _map_data["safe_key_pos"]
	_spawn_world_pickup("key", kpos + Vector3(-0.35, -0.04, 0.0), "safe_master_key")
	SynthAudio.play_3d("padlock_open", kpos, 0.0)
	if broadcast:
		NetRelay.send_game_event("safe_unlocked", {})


func _activate_generator(broadcast: bool) -> void:
	if power_restored:
		return
	power_restored = true
	_fuse_operator = ""
	var gnode := _map_data.get("generator_node") as Node3D
	if gnode != null:
		var finst := AssetLibrary.find_child_by_prefix(gnode, "FuseInstalled") as Node3D
		if finst != null:
			finst.scale = Vector3.ONE
		var lpiv := AssetLibrary.find_child_by_prefix(gnode, "LeverPivot") as Node3D
		if lpiv != null:
			lpiv.rotation.x = 0.85
		SynthAudio.play_3d("generator_on", gnode.global_position + Vector3(0, 1.0, 0), 1.5)
		if broadcast:
			AcousticBus.emit_noise(gnode.global_position, 20.0, 0.85, "generator")

	var gate := _map_data.get("exit_gate") as Node3D
	if gate != null:
		var sr := AssetLibrary.find_child_by_prefix(gate, "StatusRed") as Node3D
		var sg := AssetLibrary.find_child_by_prefix(gate, "StatusGreen") as Node3D
		if sr != null:
			sr.visible = false
		if sg != null:
			sg.scale = Vector3.ONE
	_sync_escape_ui()
	if broadcast:
		NetRelay.send_game_event("lock_cleared", {"which": "power"})


func _interact_exit_gate(held: String) -> void:
	var gate := _map_data.get("exit_gate") as Node3D
	if gate == null:
		return
	var gate_pos := gate.global_position
	if not _fuse_operator.is_empty() and not power_restored:
		if _fuse_operator != SaveState.player_id or not _any_remote_teammate_active():
			_activate_generator(true)
		else:
			hud.show_toast(Loc.t("SEND_TO_GATE"))
		return

	if planks_removed and cable_cut and power_restored and padlock_unlocked:
		if _crew_away():
			hud.show_toast(Loc.t("REGROUP"))
			return
		_trigger_victory(true)
		return

	if held == "crowbar" and not planks_removed:
		planks_removed = true
		var pl := AssetLibrary.find_child_by_prefix(gate, "LockPlanks") as Node3D
		if pl != null:
			pl.visible = false
		SynthAudio.play_3d("plank_rip", gate_pos + Vector3(0, 1.3, 0), 2.5)
		AcousticBus.emit_noise(gate_pos, 25.0, 0.96, "plank_rip")
		NetRelay.send_game_event("lock_cleared", {"which": "planks"})
		_sync_escape_ui()
	elif held == "cutters" and not cable_cut:
		cable_cut = true
		var cb := AssetLibrary.find_child_by_prefix(gate, "LockCable") as Node3D
		if cb != null:
			cb.visible = false
		SynthAudio.play_3d("wire_snip", gate_pos + Vector3(0, 1.3, 0), 0.0)
		AcousticBus.emit_noise(gate_pos, 12.0, 0.58, "wire_snip")
		NetRelay.send_game_event("lock_cleared", {"which": "cable"})
		_sync_escape_ui()
	elif held == "key" and not padlock_unlocked:
		padlock_unlocked = true
		var pd := AssetLibrary.find_child_by_prefix(gate, "LockPadlock") as Node3D
		if pd != null:
			pd.visible = false
		SynthAudio.play_3d("padlock_open", gate_pos + Vector3(0, 1.3, 0), 0.0)
		AcousticBus.emit_noise(gate_pos, 8.5, 0.40, "padlock")
		NetRelay.send_game_event("lock_cleared", {"which": "padlock"})
		_sync_escape_ui()
	else:
		var rem := int(not planks_removed) + int(not cable_cut) + int(not power_restored) + int(not padlock_unlocked)
		hud.show_toast(Loc.t("PROMPT_EXIT_LOCKED") % rem)


func _sync_escape_ui() -> void:
	_retire_tools()
	hud.relay_pending = not _fuse_operator.is_empty()
	hud.update_objectives(planks_removed, cable_cut, power_restored, padlock_unlocked)


func _trigger_victory(broadcast: bool) -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.ENDED
	_stop_peer_voices()
	_stop_spectating()
	gate_opening = true
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	SynthAudio.play_2d("victory_airlock", 2.0)
	monster_director.clear_stalker()
	SaveState.record_escape(match_elapsed_sec)
	var ask_review := SaveState.record_match_finished(true, match_elapsed_sec)
	if broadcast:
		NetRelay.send_game_event("victory", {"elapsed": match_elapsed_sec})
	(_map_data["escape_route"] as Node3D).show()
	(_map_data["gate_body"] as StaticBody3D).set_deferred("collision_layer", 0)
	_begin_finale(ask_review)


# ===========================================================================
# 4. THROWN BOTTLES, SONIC STROBE FLARES & FLOOR SOUND HAZARDS
# ===========================================================================
func _on_player_item_dropped(item_id: String, origin: Vector3, vel: Vector3, is_bottle: bool) -> void:
	_spawn_flying_item(item_id, origin, vel, is_bottle, false, true)
	NetRelay.send_game_event("item_tossed", {
		"iid": item_id,
		"pos": [origin.x, origin.y, origin.z],
		"vel": [vel.x, vel.y, vel.z],
		"bottle": is_bottle,
		"flare": false
	})


func _on_player_flare_deployed(origin: Vector3, vel: Vector3) -> void:
	_spawn_flying_item("flare", origin, vel, false, true, true)
	NetRelay.send_game_event("item_tossed", {
		"iid": "flare",
		"pos": [origin.x, origin.y, origin.z],
		"vel": [vel.x, vel.y, vel.z],
		"bottle": false,
		"flare": true
	})


func _spawn_flying_item(item_id: String, origin: Vector3, vel: Vector3, is_bottle: bool, is_flare: bool, is_local_owner: bool) -> void:
	var n := AssetLibrary.instantiate_model("item_" + item_id)
	n.position = origin
	dynamic_root.add_child(n)
	_flying_items.append({
		"node": n,
		"item_id": item_id,
		"vel": vel,
		"is_bottle": is_bottle,
		"is_flare": is_flare,
		"local": is_local_owner
	})


func _ignite_flare_at(land_pos: Vector3) -> void:
	var fholder := Node3D.new()
	fholder.position = land_pos
	dynamic_root.add_child(fholder)

	var fmesh := AssetLibrary.instantiate_model("item_flare")
	fholder.add_child(fmesh)

	var fl := OmniLight3D.new()
	fl.position = Vector3(0, 0.25, 0)
	fl.light_color = Color(1.0, 0.22, 0.16)
	fl.light_energy = 3.2
	fl.omni_range = 11.5
	fholder.add_child(fl)

	SynthAudio.play_3d("flare_stun", land_pos + Vector3(0, 0.2, 0), 3.0)
	monster_director.stun_with_flare(land_pos, 10.5)
	_active_flares.append({"node": fholder, "light": fl, "timer": 6.5})


func _update_flying_items_and_flares(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var i := _flying_items.size() - 1
	while i >= 0:
		var f: Dictionary = _flying_items[i]
		var n := f["node"] as Node3D
		var vel: Vector3 = f["vel"]
		vel.y -= 16.0 * delta
		var cur := n.global_position
		var nxt := cur + vel * delta
		n.rotate_x(delta * 6.0)

		var q := PhysicsRayQueryParameters3D.create(cur, nxt)
		q.collision_mask = 1 | 16
		q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() or nxt.y <= 0.06:
			var land_pos := (hit["position"] as Vector3) if not hit.is_empty() else Vector3(nxt.x, 0.05, nxt.z)
			land_pos.y = maxf(0.05, land_pos.y)
			n.queue_free()
			_flying_items.remove_at(i)

			if bool(f["is_flare"]):
				_ignite_flare_at(Vector3(land_pos.x, 0.05, land_pos.z))
			elif bool(f["is_bottle"]):
				SynthAudio.play_3d("bottle_shatter", land_pos, 3.0)
				if bool(f["local"]):
					AcousticBus.emit_noise(land_pos, 28.0, 1.0, "bottle_shatter")
			else:
				SynthAudio.play_3d("item_clatter", land_pos, -1.0)
				# Only the thrower creates the pickup. Peers receive the same ID and position.
				if bool(f["local"]):
					if not hit.is_empty():
						var normal: Vector3 = hit["normal"]
						if normal.y < .6:
							land_pos += normal * .26
							land_pos.y = .05
					var pid := _spawn_world_pickup(str(f["item_id"]),land_pos)
					AcousticBus.emit_noise(land_pos, 12.0, 0.65, "tool_drop")
					NetRelay.send_game_event("spawn_pickup", {
						"pid": pid,
						"iid": str(f["item_id"]),
						"pos": [land_pos.x, land_pos.y, land_pos.z]
					})
		else:
			f["vel"] = vel
			n.global_position = nxt
		i -= 1

	var fi := _active_flares.size() - 1
	var t_now := Time.get_ticks_msec() * 0.001
	while fi >= 0:
		var af: Dictionary = _active_flares[fi]
		af["timer"] = float(af["timer"]) - delta
		var lgt := af["light"] as OmniLight3D
		if is_instance_valid(lgt):
			lgt.light_energy = 2.6 + 1.1 * sin(t_now * 28.0)
		if float(af["timer"]) <= 0.0:
			var fn := af["node"] as Node3D
			if is_instance_valid(fn):
				fn.queue_free()
			_active_flares.remove_at(fi)
		fi -= 1


func _update_sound_hazards_and_pa(delta: float) -> void:
	for paid in _pa_stations.keys():
		var st: Dictionary = _pa_stations[paid]
		if float(st["cooldown"]) > 0.0:
			st["cooldown"] = maxf(0.0, float(st["cooldown"]) - delta)

	var p_pos := player.global_position
	var spd_2d := Vector2(player.velocity.x, player.velocity.z).length()

	# Broken glass shards: walking/running upright crunches loudly, crouching sneaks safely!
	for gh in _glass_hazards:
		gh["cooldown"] = maxf(0.0, float(gh["cooldown"]) - delta)
		if float(gh["cooldown"]) <= 0.0 and spd_2d > 0.45 and not player.is_crouching and not player.is_downed:
			var gp: Vector3 = gh["pos"]
			if Vector2(p_pos.x - gp.x, p_pos.z - gp.z).length() <= float(gh["radius"]):
				gh["cooldown"] = 1.6
				SynthAudio.play_3d("glass_crunch", gp + Vector3(0, 0.05, 0), 1.5)
				AcousticBus.emit_noise(gp, 16.5, 0.82, "glass_crunch")

	# Rusted wheelchairs: bumping into one nudges it & squeaks!
	for wh in _wheelchair_hazards:
		wh["cooldown"] = maxf(0.0, float(wh["cooldown"]) - delta)
		if float(wh["cooldown"]) <= 0.0 and spd_2d > 0.35:
			var wp: Vector3 = wh["pos"]
			var diff2 := Vector2(p_pos.x - wp.x, p_pos.z - wp.z)
			if diff2.length() <= float(wh["radius"]):
				wh["cooldown"] = 2.4
				var wnode := wh["node"] as Node3D
				if is_instance_valid(wnode):
					wnode.rotate_y(randf_range(-0.28, 0.28))
				SynthAudio.play_3d("wheelchair_squeak", wp + Vector3(0, 0.4, 0), 1.0)
				AcousticBus.emit_noise(wp, 14.0, 0.72, "wheelchair")


# ===========================================================================
# 5. TIME-FREE WOUNDS, SURGICAL HOLDING CAGE & CO-OP TEAMMATE RESCUE
# ===========================================================================
func _begin_catch_view() -> void:
	monster_director.trigger_jumpscare_pose(player.camera)
	# The current camera keeps rendering. Hide its attached lights and hands
	# without changing the flashlight switch or the player's inventory.
	player.camera.hide()
	hud.hide()


func _reset_player_jumpscare_camera() -> void:
	hud.show()
	if player == null or not is_instance_valid(player):
		return
	player._cam_trauma = 0.0
	player._cam_roll = 0.0
	if player.head != null and is_instance_valid(player.head):
		player.head.rotation.x = 0.0
	if player.camera != null and is_instance_valid(player.camera):
		player.camera.show()
		player.camera.fov = ListenerPlayer.BASE_FOV
		player.camera.position = Vector3.ZERO
		player.camera.rotation = Vector3.ZERO
		player.camera.h_offset = 0.0
		player.camera.v_offset = 0.0


func _frame_catch(t: float) -> void:
	var cam := player.camera
	monster_director.sample_jumpscare(t)
	var target := monster_director.get_jumpscare_head_world_pos()
	if (cam.global_position - target).cross(Vector3.UP).length_squared() > 0.001:
		cam.look_at(target, Vector3.UP)
	if SaveState.reduce_motion:
		cam.fov = 58.0
		return

	# The first hit jars the camera, then the grip holds it dead still.
	# Follow the head snap with a second, much closer pull into the grille.
	var grab := smoothstep(0.15, 0.25, t)
	var pull := smoothstep(0.605, 0.72, t)
	var kick := grab * (1.0 - smoothstep(0.25, 0.35, t))
	var twist := smoothstep(0.48, 0.55, t) - pull
	cam.fov = 67.0 - 13.0 * grab - 23.0 * pull - 5.0 * kick - 13.0 * smoothstep(0.735, 0.84, t)
	cam.rotate_object_local(Vector3.RIGHT, -0.046 * kick + 0.015 * twist)
	cam.rotate_object_local(Vector3.FORWARD, 0.075 * kick - 0.098 * twist + 0.055 * pull)


func _play_catch_jumpscare() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# The 51-frame Attack clip, the lens and the sounds share one clock.
	var elapsed := 0.0
	var previous := -1.0
	while elapsed < 0.85 and phase == Phase.PLAYING and _jumpscare_active:
		if not is_inside_tree() or not is_instance_valid(player) or not is_instance_valid(monster_director):
			return
		_frame_catch(elapsed)
		if previous < 0.15 and elapsed >= 0.15:
			SynthAudio.play_2d("jumpscare_screech", -3.0, 0.91)
		if previous < 0.64 and elapsed >= 0.64:
			# The thud peaks 60 ms into the recording, at the final strike.
			SynthAudio.play_2d("catch_slam", -1.0)
			if SaveState.haptics_enabled and OS.get_name() == "Android":
				Input.vibrate_handheld(110)
		previous = elapsed
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func _on_local_player_caught() -> void:
	if phase != Phase.PLAYING or _jumpscare_active or player == null or not is_instance_valid(player) or player.is_downed or player.is_dead:
		return
	for lid in _lockers.keys():
		var lk_item: Dictionary = _lockers[lid]
		if not bool(lk_item.get("occupied", false)):
			var dpiv := lk_item.get("door_pivot") as Node3D
			if is_instance_valid(dpiv):
				dpiv.rotation.y = 0.0
	_jumpscare_active = true
	player.controls_enabled = false
	player.velocity = Vector3.ZERO
	player._cam_trauma = 0.0

	SynthAudio.update_chase_music(1.0, false, 999.0)
	SynthAudio.play_2d("flashlight_click", -4.0, 0.72)
	_begin_catch_view()
	await _play_catch_jumpscare()
	if not is_inside_tree() or not is_instance_valid(player):
		return

	_reset_player_jumpscare_camera()
	if not _jumpscare_active:
		return
	if is_instance_valid(monster_director):
		monster_director.end_jumpscare_pose()
	_jumpscare_active = false

	if phase != Phase.PLAYING:
		return

	# 2-Strike Co-op & Solo Rule:
	# - Catch #1 (wounds == 0): In Co-op with active teammates -> SOS downed crawl (75s).
	#   Solo or last active -> Holding Cage once (wounds becomes 1).
	# - Catch #2 (wounds >= 1): PERMANENT elimination! Drops all items on the floor, enters
	#   Spectator Mode if living teammates remain, or ends the match if the whole squad is dead.
	if player.wounds >= 1:
		_eliminate_local_player()
		return

	if not NetRelay.room_code.is_empty() and _any_remote_teammate_active():
		player.is_downed = true
		player.downed_timer = 75.0
		player.controls_enabled = true
		player.broadcast_network_state_now()
		return

	_capture_into_holding_cage()


func _any_remote_teammate_active() -> bool:
	for pid in remote_listeners.keys():
		var rp: RemoteListener = remote_listeners[pid]
		if is_instance_valid(rp) and not rp.is_dead and not rp.is_downed and not rp.is_frozen:
			return true
	return false


func _any_remote_teammate_living() -> bool:
	for pid in remote_listeners.keys():
		var rp: RemoteListener = remote_listeners[pid]
		if is_instance_valid(rp) and not rp.is_dead and not rp.is_frozen:
			return true
	return false


func _get_living_remote_peer_ids() -> Array[String]:
	var ids: Array[String] = []
	for pid in remote_listeners.keys():
		var rp: RemoteListener = remote_listeners[pid]
		if is_instance_valid(rp) and not rp.is_dead and not rp.is_frozen:
			ids.append(str(pid))
	ids.sort()
	return ids


func _first_downed_ally_name() -> String:
	for pid in remote_listeners.keys():
		var rp: RemoteListener = remote_listeners[pid]
		if is_instance_valid(rp) and rp.needs_rescue():
			return rp.callsign
	return ""


func _drop_all_carried_items_on_death() -> void:
	if player == null:
		return
	var base_pos := _safe_drop_pos(player.global_position)
	var drop_idx := 0
	var dropped_any := false
	for i in range(ListenerPlayer.MAX_SLOTS):
		var iid := player.inventory[i]
		if iid.is_empty():
			continue
		player.inventory[i] = ""
		dropped_any = true
		var ang := float(drop_idx) * (TAU / 5.0)
		var off := Vector3(cos(ang) * 0.42, 0.0, sin(ang) * 0.42)
		var dpos := base_pos + off
		var pid := "death_%s_%d_%d" % [SaveState.player_id, Time.get_ticks_msec(), _next_pickup_seq]
		_next_pickup_seq += 1
		_carriers.erase(iid)
		_spawn_world_pickup(iid, dpos, pid)
		NetRelay.send_game_event("spawn_pickup", {"pid": pid, "iid": iid, "pos": [dpos.x, dpos.y, dpos.z]})
		drop_idx += 1
	if dropped_any:
		player._refresh_held_model()
		player.inventory_changed.emit()


func _eliminate_local_player() -> void:
	if player == null or player.is_dead:
		return
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	var death_pos := _safe_drop_pos(player.global_position)
	var death_yaw := player.rotation.y
	_drop_all_carried_items_on_death()
	player.global_position = Vector3(death_pos.x, player.global_position.y, death_pos.z)
	player.is_dead = true
	player.is_downed = false
	player.is_caged = false
	player.is_hiding_in_locker = false
	player.flashlight_on = false
	player.controls_enabled = false
	player.touch_sprinting = false
	player.touch_move_vec = Vector2.ZERO
	player.velocity = Vector3.ZERO
	player.col_shape.disabled = true
	player.visible = false
	_spawn_dead_corpse(SaveState.robot_skin, Vector3(death_pos.x, 0.0, death_pos.z), death_yaw, SaveState.callsign)
	player.broadcast_network_state_now()
	NetRelay.send_game_event("player_died", {"callsign": SaveState.callsign, "pos": [death_pos.x, 0.0, death_pos.z], "yaw": death_yaw})

	if not NetRelay.room_code.is_empty() and _any_remote_teammate_living():
		_enter_spectator_mode()
	else:
		_trigger_game_over(true)


func _enter_spectator_mode() -> void:
	var living := _get_living_remote_peer_ids()
	if living.is_empty():
		_trigger_game_over(true)
		return
	_spectate_peer_id = living[0]
	if _spectate_cam == null or not is_instance_valid(_spectate_cam):
		_spectate_cam = Camera3D.new()
		_spectate_cam.fov = 74.0
		_spectate_cam.near = 0.05
		_spectate_cam.far = 36.0
		add_child(_spectate_cam)
	_spectate_cam.make_current()
	var target_rl: RemoteListener = remote_listeners[_spectate_peer_id]
	hud.set_spectator_target(target_rl.callsign)
	hud.show_toast(Loc.t("TOAST_ELIMINATED"))


func _cycle_spectator_target() -> void:
	if player == null or not player.is_dead or phase != Phase.PLAYING:
		return
	var living := _get_living_remote_peer_ids()
	if living.is_empty():
		_trigger_game_over(false)
		return
	var cur := living.find(_spectate_peer_id)
	_spectate_peer_id = living[(cur + 1) % living.size()]
	var target_rl: RemoteListener = remote_listeners[_spectate_peer_id]
	hud.set_spectator_target(target_rl.callsign)


func _stop_spectating() -> void:
	_spectate_peer_id = ""
	if _spectate_cam != null and is_instance_valid(_spectate_cam):
		_spectate_cam.queue_free()
	_spectate_cam = null
	if hud != null:
		hud.set_spectator_target("")


func _update_spectator_camera(delta: float) -> void:
	if _spectate_cam == null or not is_instance_valid(_spectate_cam):
		return
	var living := _get_living_remote_peer_ids()
	if living.is_empty():
		_trigger_game_over(false)
		return
	if not remote_listeners.has(_spectate_peer_id) or not (_spectate_peer_id in living):
		_spectate_peer_id = living[0]
		hud.set_spectator_target((remote_listeners[_spectate_peer_id] as RemoteListener).callsign)
	var rl: RemoteListener = remote_listeners[_spectate_peer_id]
	if not is_instance_valid(rl):
		return
	# Smooth third-person over-shoulder spectator view behind the living teammate
	var fwd := Vector3(-sin(rl.rotation.y), 0.0, -cos(rl.rotation.y))
	var desired := rl.global_position + Vector3(0.0, 1.85, 0.0) - fwd * 1.95
	var look_pt := rl.global_position + Vector3(0.0, 1.38, 0.0) + fwd * 2.5
	var alpha := 1.0 - exp(-delta * 10.0)
	if _spectate_cam.global_position.distance_to(desired) > 6.0:
		_spectate_cam.global_position = desired
	else:
		_spectate_cam.global_position = _spectate_cam.global_position.lerp(desired, alpha)
	if (_spectate_cam.global_position - look_pt).cross(Vector3.UP).length_squared() > 0.001:
		_spectate_cam.look_at(look_pt, Vector3.UP)
	AcousticBus.set_listener_position(_spectate_cam.global_position)


func _capture_into_holding_cage() -> void:
	if player == null or player.is_dead:
		return
	if player.wounds >= 1:
		_eliminate_local_player()
		return
	phase = Phase.TRANSITION
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	player.wounds += 1
	player.is_downed = false
	player.is_caged = true
	player.controls_enabled = false
	hud.show_cage_curtain(true)

	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree():
		return

	var cage_in: Vector3 = _holding_cage.get("inside_pos", Vector3(-30.5, 0.08, 11.8))
	_set_holding_cage_locked(true)
	NetRelay.send_game_event("cage_locked", {})

	player.reset_for_new_day(cage_in, false) # Preserves all inventory items & unlocked airlock seals!
	player.is_caged = true
	player.rotation.y = -PI * 0.5 # Face +X out through the iron cage bars!
	monster_director.reset_after_catch(_map_data["monster_spawn"])
	hud.show_cage_curtain(false)
	if player.has_method("start_cage_wakeup"):
		player.start_cage_wakeup(2.2)
	if hud.has_method("play_cage_wakeup_effect"):
		hud.play_cage_wakeup_effect(2.5)
	player.controls_enabled = true
	phase = Phase.PLAYING


func _trigger_game_over(broadcast: bool = true) -> void:
	if phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	_stop_peer_voices()
	_stop_spectating()
	SynthAudio.update_chase_music(1.0, false, 999.0)
	player.set_chase_tension(false, 999.0)
	player.is_dead = true
	player.is_downed = false
	player.controls_enabled = false
	if broadcast and not NetRelay.room_code.is_empty():
		NetRelay.send_game_event("game_over", {})
	monster_director.clear_stalker()
	var ask_review := SaveState.record_match_finished(false, match_elapsed_sec)
	_begin_finale(ask_review)


# ===========================================================================
# 6. RUNTIME LOOP & CO-OP REPLICATION
# ===========================================================================
var _prop_elapsed := 0.0

func _process(delta: float) -> void:
	_prop_elapsed += delta
	var prop_step := _prop_elapsed - fmod(_prop_elapsed, 1.0 / 12.0)
	_prop_elapsed -= prop_step
	var t_now := Time.get_ticks_msec() * 0.001
	var rm := SaveState.reduce_motion
	for fl in _flicker_lights:
		var omni := fl["light"] as OmniLight3D
		if is_instance_valid(omni):
			var ph := float(fl["phase"])
			var wave := sin(t_now * 7.3 + ph) * sin(t_now * 19.1 + ph * 2.0)
			var dipped := (not rm) and (wave > 0.72)
			var was_dipped := bool(fl.get("was_dipped", false))
			fl["was_dipped"] = dipped
			omni.light_energy = float(fl["base_energy"]) * (0.42 if dipped else 1.0)
			if dipped and not was_dipped and phase == Phase.PLAYING and player != null:
				SynthAudio.play_lamp_flicker(omni.global_position, player.global_position)
			var halo: Variant = fl.get("halo", null)
			if halo is MeshInstance3D and is_instance_valid(halo):
				(halo as MeshInstance3D).visible = not dipped

	if not rm:
		for fb in _fan_blades:
			if is_instance_valid(fb):
				fb.rotation.z += prop_step * 11.5

	if phase == Phase.MAIN_MENU:
		if _menu_cam != null:
			_update_menu(delta)
			if prop_step > 0.0:
				_menu_anim.advance(prop_step)
		return

	if _final_camera != null and _final_time >= 0:
		_tick_finale(delta)

	if phase != Phase.PLAYING:
		return

	match_elapsed_sec += delta

	for d in _doors:
		var piv := d["pivot"] as Node3D
		if is_instance_valid(piv):
			d["angle"] = move_toward(float(d["angle"]), float(d["target_angle"]), prop_step * 5.4)
			piv.rotation.y = float(d["angle"])

	var under := false
	for box in _hide_desks:
		if box.has_point(player.global_position + Vector3(0, 0.35, 0)):
			under = true
			break
	player.is_under_desk = under

	if player.is_dead:
		_update_spectator_camera(delta)
		_update_flying_items_and_flares(delta)
		var spec_dist := 999.0
		if remote_listeners.has(_spectate_peer_id) and is_instance_valid(remote_listeners[_spectate_peer_id]) and monster_director.stalker_node != null:
			spec_dist = monster_director.stalker_node.global_position.distance_to((remote_listeners[_spectate_peer_id] as RemoteListener).global_position)
		hud.update_runtime_hud(delta, current_difficulty, monster_director.state, spec_dist, _first_downed_ally_name())
		return

	if player.is_downed:
		player.downed_timer -= delta
		if player.downed_timer <= 0.0:
			if player.wounds < 1:
				_capture_into_holding_cage()
			else:
				_eliminate_local_player()
			return
		elif not _any_remote_teammate_active() and player.has_item_in_inventory("syringe") < 0:
			if player.wounds < 1:
				_capture_into_holding_cage()
			else:
				_eliminate_local_player()
			return

	_update_flying_items_and_flares(delta)
	_update_sound_hazards_and_pa(delta)
	if _jumpscare_active:
		return

	var col := _raycast_interactable(player.camera.global_position, -player.camera.global_transform.basis.z)
	hud.set_aim_prompt(_build_aim_prompt_for(col))

	var s_dist := monster_director.get_distance_to_local_player()
	var in_chase := (monster_director.state == MonsterDirector.STATE_CHASE)
	SynthAudio.update_tension_heartbeat(delta, s_dist, in_chase)
	SynthAudio.update_chase_music(delta, in_chase, s_dist)
	SynthAudio.update_bunker_ambience(delta, player.global_position, in_chase)
	player.set_chase_tension(in_chase, s_dist)
	hud.set_sector_name(FloorGenerator.get_sector_at(player.global_position, Loc.current_lang))
	_update_tutorial_progression()
	hud.update_runtime_hud(delta, current_difficulty, monster_director.state, s_dist, _first_downed_ally_name())


func _update_tutorial_progression() -> void:
	if not hud.is_tutorial_active() or player == null:
		return
	var step := hud._tut_step
	var moved_dist := Vector2(player.global_position.x - _tut_start_pos.x, player.global_position.z - _tut_start_pos.z).length()
	if player.is_crouching or moved_dist > 2.5:
		hud.advance_tutorial_if_step(1)

	var inv_count := 0
	for s_item in player.inventory:
		if not s_item.is_empty():
			inv_count += 1
	if step == 2 and (player.flashlight_on != _tut_prev_flashlight or inv_count > _tut_prev_inv_count):
		hud.advance_tutorial_if_step(2)
	_tut_prev_flashlight = player.flashlight_on
	_tut_prev_inv_count = inv_count

	if step == 3 and (player.cooling_off or player.is_hiding_in_locker):
		hud.advance_tutorial_if_step(3)


func _on_language_changed(_lang: String) -> void:
	if phase == Phase.PLAYING and player != null and hud != null:
		hud.set_sector_name(FloorGenerator.get_sector_at(player.global_position, Loc.current_lang))


func _on_peer_updated(peer_id: String, state: Dictionary) -> void:
	var is_new := not remote_listeners.has(peer_id)
	if is_new:
		var rl := RemoteListener.new()
		rl.peer_id = peer_id
		add_child(rl)
		if phase == Phase.MAIN_MENU:
			rl.visible = false
			rl.set_process(false)
			rl._fan.stop()
		remote_listeners[peer_id] = rl
		# Late-join friend: hand them the full live match state so they drop into the ongoing descent!
		if NetRelay.is_host and phase != Phase.MAIN_MENU and not _snapshot_sent.has(peer_id):
			_snapshot_sent[peer_id] = true
			var snapshot := _build_match_snapshot()
			snapshot["recipient"] = peer_id
			NetRelay.send_game_event("match_snapshot", snapshot)
	(remote_listeners[peer_id] as RemoteListener).apply_network_state(state)


func _build_match_snapshot() -> Dictionary:
	var open_doors: Array[String] = []
	for d in _doors:
		if bool(d["is_open"]):
			open_doors.append(str(d["id"]))
	var open_vents: Array[String] = []
	for vid in _vents.keys():
		if bool(_vents[vid]["is_open"]):
			open_vents.append(str(vid))
	var open_cabs: Array[String] = []
	for cid in _cabinets.keys():
		if bool(_cabinets[cid]["is_open"]):
			open_cabs.append(str(cid))
	var pickups: Array[Dictionary] = []
	for pid in _world_pickups.keys():
		var n := _world_pickups[pid]["node"] as Node3D
		var p := n.global_position if is_instance_valid(n) else Vector3.ZERO
		pickups.append({
			"pid": str(pid),
			"iid": str(_world_pickups[pid]["item_id"]),
			"pos": [p.x, p.y, p.z]
		})
	return {
		"seed": current_seed,
		"diff": current_difficulty,
		"elapsed": match_elapsed_sec,
		"planks": planks_removed,
		"cable": cable_cut,
		"power": power_restored,
		"operator": _fuse_operator,
		"note_read": _note_read,
		"padlock": padlock_unlocked,
		"safe": safe_opened,
		"cage": bool(_holding_cage.get("is_locked", false)),
		"doors": open_doors,
		"vents": open_vents,
		"cabs": open_cabs,
		"pickups": pickups,
		"carriers": _carriers.duplicate(true),
		"ended": phase == Phase.ENDED,
		"victory": gate_opening
	}


func _apply_match_snapshot(d: Dictionary) -> void:
	start_match(int(d.get("seed", current_seed)), int(d.get("diff", current_difficulty)))
	match_elapsed_sec = float(d.get("elapsed", 0.0))
	if d.get("note_read",false):
		_read_note(false)
	_fuse_operator = str(d.get("operator",""))
	for did in d.get("doors", []):
		for dd in _doors:
			if str(dd["id"]) == str(did):
				dd["is_open"] = true
				dd["angle"] = -1.52
				dd["target_angle"] = -1.52
				var piv := dd["pivot"] as Node3D
				if is_instance_valid(piv):
					piv.rotation.y = -1.52
	for vid in d.get("vents", []):
		_open_vent_hatch(str(vid), true, false)
	for cid in d.get("cabs", []):
		_open_cabinet(str(cid), false)
	if bool(d.get("safe", false)):
		_unlock_safe(false)
	if bool(d.get("power", false)):
		_activate_generator(false)
	planks_removed = bool(d.get("planks", false))
	cable_cut = bool(d.get("cable", false))
	padlock_unlocked = bool(d.get("padlock", false))
	var gate := _map_data.get("exit_gate") as Node3D
	if gate != null:
		var pl := AssetLibrary.find_child_by_prefix(gate, "LockPlanks") as Node3D
		if pl != null:
			pl.visible = not planks_removed
		var cb := AssetLibrary.find_child_by_prefix(gate, "LockCable") as Node3D
		if cb != null:
			cb.visible = not cable_cut
		var pd := AssetLibrary.find_child_by_prefix(gate, "LockPadlock") as Node3D
		if pd != null:
			pd.visible = not padlock_unlocked
	_set_holding_cage_locked(bool(d.get("cage", false)))
	for pid in _world_pickups.keys():
		_remove_world_pickup(str(pid))
	for p in d.get("pickups", []):
		if typeof(p) == TYPE_DICTIONARY and typeof(p.get("pos")) == TYPE_ARRAY and (p["pos"] as Array).size() >= 3:
			var a: Array = p["pos"]
			_spawn_world_pickup(str(p.get("iid", "bottle")), Vector3(float(a[0]), float(a[1]), float(a[2])), str(p.get("pid", "")))
	_carriers = d.get("carriers",{}).duplicate(true)
	_sync_escape_ui()
	hud.show_toast(Loc.t("TOAST_MP_SYNC"))
	if bool(d.get("ended", false)):
		if bool(d.get("victory", false)):
			_trigger_victory(false)
		else:
			_trigger_game_over(false)


func _clear_remote_listeners() -> void:
	for pid in remote_listeners.keys():
		var rl := remote_listeners[pid] as RemoteListener
		if is_instance_valid(rl):
			rl.queue_free()
	remote_listeners.clear()


func _on_room_left(_reason: String) -> void:
	_clear_remote_listeners()


func _on_host_migrated(new_host_id: String, _new_host_name: String) -> void:
	if phase == Phase.PLAYING and new_host_id == SaveState.player_id and monster_director != null:
		if current_difficulty != SaveState.DIFF_PRACTICE:
			if not monster_director.active or monster_director.stalker_node == null:
				monster_director.spawn_stalker(
					_map_data["monster_spawn"],
					current_difficulty,
					_map_data["nav_nodes"],
					_map_data["nav_adj"],
					_doors,
					_lockers
				)
			else:
				monster_director.active = true
				monster_director.state = MonsterDirector.STATE_PATROL
				monster_director._pick_next_patrol_target()


func _on_peer_removed(peer_id: String) -> void:
	_snapshot_sent.erase(peer_id)
	var peer_rl: RemoteListener = remote_listeners.get(peer_id, null) as RemoteListener
	var has_live_rl := peer_rl != null and is_instance_valid(peer_rl)
	var drop_origin := Vector3.ZERO
	var has_drop_origin := false
	if has_live_rl:
		var raw_peer_pos := peer_rl._target_pos if (peer_rl.global_position.is_zero_approx() and not peer_rl._target_pos.is_zero_approx()) else peer_rl.global_position
		drop_origin = _safe_drop_pos(raw_peer_pos)
		has_drop_origin = true
	var carried_items: Array[String] = []
	for item in _carriers.keys():
		var entry: Dictionary = _carriers[item]
		if str(entry.get("id", "")) == peer_id:
			carried_items.append(str(item))
	carried_items.sort()
	for idx in range(carried_items.size()):
		var item := carried_items[idx]
		var entry: Dictionary = _carriers[item]
		_carriers.erase(item)
		if phase != Phase.PLAYING or _obsolete(item):
			continue
		var pos := drop_origin
		if not has_drop_origin:
			var p: Array = entry.get("pos", [0.0, 0.08, 0.0])
			pos = _safe_drop_pos(Vector3(float(p[0]), float(p[1]), float(p[2])))
		if carried_items.size() > 1:
			var ang := float(idx) * (TAU / float(carried_items.size()))
			pos += Vector3(cos(ang) * 0.36, 0.0, sin(ang) * 0.36)
		var drop_pid := "drop_%s_%s" % [peer_id, item]
		_spawn_world_pickup(item, pos, drop_pid)
	if has_live_rl:
		if phase == Phase.PLAYING and peer_rl.is_dead:
			_spawn_dead_corpse(peer_rl.robot_skin, Vector3(drop_origin.x, 0.0, drop_origin.z), peer_rl.rotation.y, peer_rl.callsign)
		peer_rl.queue_free()
		remote_listeners.erase(peer_id)
	elif remote_listeners.has(peer_id):
		remote_listeners.erase(peer_id)
	if phase == Phase.PLAYING and player != null and player.is_dead and not _any_remote_teammate_living():
		_trigger_game_over(false)


func _stop_peer_voices() -> void:
	for rl in remote_listeners.values():
		rl.stop_voice()


func _on_peer_voice(peer_id: String, pcm8: PackedByteArray, lvl: float) -> void:
	if phase == Phase.ENDED or not remote_listeners.has(peer_id):
		return
	var lobby := phase == Phase.MAIN_MENU
	if lobby and not hud._card_coop.is_visible_in_tree():
		return
	(remote_listeners[peer_id] as RemoteListener).play_voice_packet(pcm8, lvl, lobby)


func _on_remote_event(_from_id: String, ev: String, data: Dictionary) -> void:
	match ev:
		"start_match":
			start_match(int(data.get("seed", 10707)), int(data.get("diff", SaveState.DIFF_NORMAL)))
		"match_snapshot":
			if data.get("recipient",SaveState.player_id) == SaveState.player_id:
				_apply_match_snapshot(data)
		"stalker_sync":
			monster_director.apply_remote_stalker_state(data)
		"noise":
			if typeof(data.get("pos")) == TYPE_ARRAY and data["pos"].size() >= 3:
				var p: Array = data["pos"]
				var origin := Vector3(float(p[0]), float(p[1]), float(p[2]))
				if data.get("tag") == "overheat":
					SynthAudio.play_3d("pressure_release", origin + Vector3.UP * 1.25, 3.0)
				monster_director.on_network_noise(origin, float(data.get("r", 10.0)), str(data.get("tag", "")))
		"door_toggle":
			var did := str(data.get("id", ""))
			for d in _doors:
				if d["id"] == did:
					d["is_open"] = bool(data.get("open", true))
					SynthAudio.play_3d("door_creak" if d["is_open"] else "door_close", d["world_pos"] + Vector3.UP * 1.2, -14.5 if d["is_open"] else -11.0)
					d["target_angle"] = -1.52 if bool(d["is_open"]) else 0.0
		"vent_open":
			_open_vent_hatch(str(data.get("id", "")), bool(data.get("silent", true)), false)
		"pa_lure":
			_trigger_pa_intercom(str(data.get("id", "")), false)
		"cage_locked":
			_set_holding_cage_locked(true)
		"cage_unlocked":
			_unlock_holding_cage(false)
		"cabinet_open":
			_open_cabinet(str(data.get("id", "")), false)
		"pickup_taken":
			_take_pickup(str(data.get("pid", "")),_from_id)
		"spawn_pickup":
			if typeof(data.get("pos")) == TYPE_ARRAY and data["pos"].size() >= 3:
				var p: Array = data["pos"]
				_spawn_world_pickup(str(data.get("iid", "bottle")), Vector3(float(p[0]), float(p[1]), float(p[2])), str(data.get("pid", "")))
		"item_tossed":
			if typeof(data.get("pos")) == TYPE_ARRAY and typeof(data.get("vel")) == TYPE_ARRAY:
				var p: Array = data["pos"]
				var v: Array = data["vel"]
				_spawn_flying_item(
					str(data.get("iid", "bottle")),
					Vector3(float(p[0]), float(p[1]), float(p[2])),
					Vector3(float(v[0]), float(v[1]), float(v[2])),
					bool(data.get("bottle", false)),
					bool(data.get("flare", false)),
					false
				)
		"note_shared":
			_read_note(false)
		"relay_primed":
			if phase == Phase.PLAYING and NetRelay.peers.has(_from_id):
				_prime_generator(_from_id)
		"safe_unlocked":
			_unlock_safe(false)
		"lock_cleared":
			var w := str(data.get("which", ""))
			var gate := _map_data.get("exit_gate") as Node3D
			if w == "power":
				_activate_generator(false)
			elif w == "planks":
				planks_removed = true
				if gate != null:
					var pl := AssetLibrary.find_child_by_prefix(gate, "LockPlanks") as Node3D
					if pl != null:
						pl.visible = false
				_sync_escape_ui()
			elif w == "cable":
				cable_cut = true
				if gate != null:
					var cb := AssetLibrary.find_child_by_prefix(gate, "LockCable") as Node3D
					if cb != null:
						cb.visible = false
				_sync_escape_ui()
			elif w == "padlock":
				padlock_unlocked = true
				if gate != null:
					var pd := AssetLibrary.find_child_by_prefix(gate, "LockPadlock") as Node3D
					if pd != null:
						pd.visible = false
				_sync_escape_ui()
		"stalker_caught_peer":
			if str(data.get("target_id", "")) == SaveState.player_id:
				_on_local_player_caught()
		"revive_peer":
			if str(data.get("target_id", "")) == SaveState.player_id and player.is_downed and not player.is_dead:
				player.is_downed = false
				player.downed_timer = 75.0
				if bool(data.get("heal", false)):
					player.wounds = 0
				else:
					player.wounds = max(1, player.wounds)
				player.broadcast_network_state_now()
				SynthAudio.play_2d("item_pickup", 0.0, 1.3)
		"player_died":
			if remote_listeners.has(_from_id):
				var dead_rl := remote_listeners[_from_id] as RemoteListener
				if typeof(data.get("pos")) == TYPE_ARRAY and (data["pos"] as Array).size() >= 3:
					var dp: Array = data["pos"]
					var dvec := Vector3(float(dp[0]), float(dp[1]), float(dp[2]))
					dead_rl.global_position = dvec
					dead_rl._target_pos = dvec
				if data.has("yaw"):
					dead_rl.rotation.y = float(data["yaw"])
					dead_rl._target_yaw = float(data["yaw"])
				dead_rl.is_dead = true
				dead_rl.is_downed = false
				dead_rl.is_hiding = false
			for c_item in _carriers.keys():
				if str((_carriers[c_item] as Dictionary).get("id", "")) == _from_id:
					_carriers.erase(c_item)
			var dead_name := str(data.get("callsign", ""))
			if not dead_name.is_empty():
				hud.show_toast(Loc.t("TOAST_ALLY_ELIMINATED") % dead_name)
			if phase == Phase.PLAYING and player != null and player.is_dead and not _any_remote_teammate_living():
				_trigger_game_over(false)
		"chat":
			var c_txt := str(data.get("text", "")).strip_edges().left(96)
			if not c_txt.is_empty():
				var c_name := str(data.get("callsign", ""))
				if c_name.is_empty() and remote_listeners.has(_from_id):
					c_name = (remote_listeners[_from_id] as RemoteListener).callsign
				hud.add_chat_message(c_name, c_txt, false)
				SynthAudio.play_2d("ui_click", -14.0, 1.25)
		"game_over":
			_trigger_game_over(false)
		"victory":
			_trigger_victory(false)

var _final_camera: Camera3D
var _final_fade: CanvasLayer
var _veil: ColorRect
var _final_time := 0.0
var _review_after := false
var _final_step := -1
var _door_leaves: Array[Node3D] = []

func _begin_finale(review: bool) -> void:
	_clear_finale()
	_review_after = review
	_final_time = 0
	_final_step = -1
	player.controls_enabled = false
	AcousticBus.set_context(AcousticBus.Context.IDLE)
	hud.hide()
	for ally in remote_listeners.values():
		ally.hide()
	_final_camera = Camera3D.new()
	add_child(_final_camera)
	_final_camera.global_transform = player.camera.global_transform
	_final_camera.cull_mask &= ~2
	_final_camera.make_current()
	_final_fade = CanvasLayer.new()
	_final_fade.layer = 90
	add_child(_final_fade)
	_veil = ColorRect.new()
	_final_fade.add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if gate_opening:
		var gate := _map_data["exit_gate"] as Node3D
		for key in ["DoorLeft", "DoorRight"]:
			_door_leaves.append(AssetLibrary.find_child_by_prefix(gate, key) as Node3D)
		for key in ["LockPlanks", "LockCable", "LockPadlock"]:
			(AssetLibrary.find_child_by_prefix(gate, key) as Node3D).hide()
	_tick_finale(0)

func _clear_finale() -> void:
	if _final_camera == null:
		return
	_final_camera.queue_free()
	_final_camera = null
	if is_instance_valid(_final_fade):
		_final_fade.queue_free()
	_final_fade = null
	_door_leaves.clear()
	player.camera.make_current()
	hud.show()

func _tick_finale(delta: float) -> void:
	_final_time += delta
	var t := _final_time
	var duration := 4.3 if gate_opening else 1.25
	if gate_opening:
		var slide := smoothstep(0.12, 1.35, t) * 1.22
		_door_leaves[0].position.x = -slide
		_door_leaves[1].position.x = slide
		var run := clampf((t - 0.85) / 3.35, 0, 1)
		var stride := run * 11.0
		var bob := 0.0 if SaveState.reduce_motion else smoothstep(0, 0.18, run)
		var distance_run := 13.0 * run * run * (2 - run)
		_final_camera.position = Vector3(0.045 * sin(stride * PI) * bob, 1.56 + 0.042 * sin(stride * TAU) * bob, -24.8 - distance_run)
		_final_camera.rotation.x = lerpf(-0.065, 0.23, smoothstep(2.9, 4.1, t))
		_final_camera.rotation.y = 0
		_final_camera.rotation.z = 0.012 * sin(stride * PI) * bob
		_final_camera.fov = 70 + bob * 7
		if int(stride) > _final_step and run > 0:
			_final_step = int(stride)
			SynthAudio.play_2d("step_tile", -5.0, 1.1)
		_veil.color = Color(0.78, 0.94, 1, smoothstep(3.45, 4.23, t))
	else:
		if not SaveState.reduce_motion:
			_final_camera.rotation.z += delta * 0.35
			_final_camera.position.y = maxf(0.22, _final_camera.position.y - delta * t * 2)
		_veil.color = Color(0.018, 0, 0, smoothstep(0, 1.1, t))
	if t >= duration:
		_final_time = -1
		_final_fade.queue_free()
		_final_fade = null
		hud.show()
		hud.show_end_screen(gate_opening, match_elapsed_sec, not gate_opening and not NetRelay.room_code.is_empty())
		if _review_after:
			AndroidDevice.request_in_app_review()
