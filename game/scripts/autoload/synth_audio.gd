extends Node

# DEAD DECIBEL / НИИ-07 — Real-Foley Horror Audio Engine
# Loads studio-mastered CC0 real foley WAVs from res://assets/audio/,
# manages variation pools (no robotic repetition), damp concrete 3D reverb & distance muffling,
# and drives the quiet, damp, oppressive living bunker soundscape.

const AUDIO_DIR := "res://assets/audio/"

const LOOP_CLIPS := {
	"ambient_drone": true,
	"fan_loop": true,
	"menu_theme": true,
	"chase_theme": true,
}

# Sounds routed dry (intimate in-head / UI / jumpscare impact) instead of bunker reverb
const DRY_2D_CLIPS := {
	"ui_click": true,
	"keypad_beep": true,
	"keypad_error": true,
	"heartbeat": true,
	"jumpscare_screech": true,
	"catch_slam": true,
	"flashlight_click": true,
}

# Multi-variation foley banks (canonical clip -> all variant file stems)
const VARIANT_BANKS := {
	"step_tile": ["step_tile", "step_tile_1", "step_tile_2", "step_tile_3", "step_tile_4"],
	"step_wet": ["step_wet", "step_wet_1", "step_wet_2"],
	"step_crouch": ["step_crouch", "step_crouch_1"],
	"glass_crunch": ["glass_crunch", "glass_crunch_1", "glass_crunch_2"],
	"door_creak": ["door_creak", "door_creak_1", "door_creak_2"],
	"door_close": ["door_close", "door_close_1"],
	"locker_clang": ["locker_clang", "locker_clang_1"],
	"drawer_slide": ["drawer_slide", "drawer_slide_1"],
	"item_pickup": ["item_pickup", "item_pickup_1"],
	"item_clatter": ["item_clatter", "item_clatter_1"],
	"monster_step": ["monster_step", "monster_step_1", "monster_step_2"],
	"amb_drip": ["amb_drip_0", "amb_drip_1", "amb_drip_2"],
	"amb_pipe_groan": ["amb_pipe_groan_0", "amb_pipe_groan_1"],
	"amb_metal_distant": ["amb_metal_distant_0", "amb_metal_distant_1"],
}

const ALL_CANONICAL_CLIPS: Array[String] = [
	"ambient_drone", "menu_theme", "chase_theme",
	"ui_click", "step_tile", "step_wet", "step_crouch",
	"listener_voice", "monster_step", "monster_snarl", "monster_roar",
	"catch_slam", "jumpscare_screech", "heartbeat",
	"fan_loop", "pressure_release",
	"door_creak", "door_close", "door_smash",
	"locker_clang", "drawer_slide", "vent_open",
	"item_pickup", "item_clatter", "bottle_shatter",
	"plank_rip", "wire_snip", "generator_on", "padlock_open",
	"keypad_beep", "keypad_error", "flashlight_click", "victory_airlock",
	"echolocate_click", "glass_crunch", "wheelchair_squeak",
	"pa_siren", "flare_stun",
	"monster_click_idle", "monster_breath_rasp", "monster_chatter",
	"amb_lamp_buzz",
]

const MENU_ESSENTIAL_CLIPS: Array[String] = [
	"ambient_drone", "menu_theme", "ui_click",
]

var clips: Dictionary = {}
var _variant_streams: Dictionary = {} # base_name -> Array[AudioStreamWAV]
var _last_variant_idx: Dictionary = {} # base_name -> int
var _pending_clips: Array[String] = []
var _pending_banks: Array[String] = []
var _stream_warmup_frames: int = 2

var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_2d_dry: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d_cursor: int = 0
var _pool_2d_dry_cursor: int = 0
var _pool_3d_cursor: int = 0

var _drone_player: AudioStreamPlayer = null
var _menu_music_player: AudioStreamPlayer = null
var _chase_music_player: AudioStreamPlayer = null
var _heartbeat_timer: float = 0.0
var _haptic_cd: float = 0.0
var _amb_event_timer: float = 4.0
var _lamp_buzz_cd: float = 0.0
var _in_menu_mode: bool = true


func _ready() -> void:
	_ensure_audio_buses()
	SaveState.apply_voice_volume()
	if DisplayServer.get_name() == "headless":
		_load_all_clips()
	else:
		_load_essential_clips_and_queue_rest()

	for _i in range(10):
		var p2 := AudioStreamPlayer.new()
		p2.bus = &"WorldSFX"
		add_child(p2)
		_pool_2d.append(p2)

	for _i in range(8):
		var pd := AudioStreamPlayer.new()
		pd.bus = &"UI"
		add_child(pd)
		_pool_2d_dry.append(pd)

	for _i in range(24):
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = &"WorldSFX"
		p3.unit_size = 2.8
		p3.max_db = 0.0
		p3.panning_strength = 1.35
		p3.max_distance = 34.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		# Realistic concrete-wall distance muffling for eerie distant footsteps, drips & clanks
		p3.attenuation_filter_cutoff_hz = 4800.0
		p3.attenuation_filter_db = -18.0
		add_child(p3)
		_pool_3d.append(p3)

	_drone_player = AudioStreamPlayer.new()
	_drone_player.bus = &"AmbientBed"
	_drone_player.stream = clips.get("ambient_drone")
	_drone_player.volume_db = -26.0
	add_child(_drone_player)
	if DisplayServer.get_name() != "headless" and _drone_player.stream != null:
		_drone_player.play()

	_menu_music_player = AudioStreamPlayer.new()
	_menu_music_player.bus = &"AmbientBed"
	_menu_music_player.stream = clips.get("menu_theme")
	_menu_music_player.volume_db = -9.5
	add_child(_menu_music_player)

	_chase_music_player = AudioStreamPlayer.new()
	_chase_music_player.bus = &"Master"
	_chase_music_player.stream = clips.get("chase_theme")
	_chase_music_player.volume_db = -80.0
	add_child(_chase_music_player)


func stop_loops() -> void:
	for loop in [_menu_music_player, _drone_player, _chase_music_player]:
		if is_instance_valid(loop):
			loop.stop()


func set_menu_music(enabled: bool) -> void:
	_in_menu_mode = enabled
	if DisplayServer.get_name() == "headless":
		return
	if _drone_player != null and is_instance_valid(_drone_player):
		# Quiet, oppressive damp bunker room tone during gameplay; tucked under menu theme on title screen
		_drone_player.volume_db = -28.0 if enabled else -13.5
		if not _drone_player.playing and _drone_player.stream != null:
			_drone_player.play()
	if _menu_music_player == null or not is_instance_valid(_menu_music_player):
		return
	if enabled:
		if _chase_music_player != null and is_instance_valid(_chase_music_player) and _chase_music_player.playing:
			_chase_music_player.stop()
			_chase_music_player.volume_db = -80.0
			_chase_music_player.pitch_scale = 1.0
		if not _menu_music_player.playing and _menu_music_player.stream != null:
			_menu_music_player.play()
	else:
		if _menu_music_player.playing:
			_menu_music_player.stop()


func _ensure_audio_buses() -> void:
	var use_reverb := (OS.get_name() != "Android")

	# 1. Dry UI / Intimate Body Bus (clicks, heartbeat, player feedback, jumpscare punch)
	if AudioServer.get_bus_index(&"UI") == -1:
		var u_idx := AudioServer.bus_count
		AudioServer.add_bus(u_idx)
		AudioServer.set_bus_name(u_idx, &"UI")
		AudioServer.set_bus_send(u_idx, &"Master")

	# 2. Subterranean Damp Ambient Bed Bus
	if AudioServer.get_bus_index(&"AmbientBed") == -1:
		var a_idx := AudioServer.bus_count
		AudioServer.add_bus(a_idx)
		AudioServer.set_bus_name(a_idx, &"AmbientBed")
		AudioServer.set_bus_send(a_idx, &"Master")

	# 3. Damp Tiled Bunker 3D WorldSFX Bus (cold concrete reflections + soft peak limiter)
	if AudioServer.get_bus_index(&"WorldSFX") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, &"WorldSFX")
		AudioServer.set_bus_send(idx, &"Master")
		if use_reverb:
			var rev := AudioEffectReverb.new()
			rev.predelay_msec = 24.0
			rev.predelay_feedback = 0.25
			rev.room_size = 0.68
			rev.damping = 0.36
			rev.spread = 0.85
			rev.hipass = 0.12
			rev.wet = 0.27
			rev.dry = 0.86
			AudioServer.add_bus_effect(idx, rev)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -6.0
		comp.ratio = 4.0
		comp.attack_us = 2500.0
		comp.release_ms = 120.0
		AudioServer.add_bus_effect(idx, comp)

	# 4. Co-op 3D Proximity Voice Chat Bus
	if AudioServer.get_bus_index(&"Voice3D") == -1:
		var v_idx := AudioServer.bus_count
		AudioServer.add_bus(v_idx)
		AudioServer.set_bus_name(v_idx, &"Voice3D")
		AudioServer.set_bus_send(v_idx, &"Master")
		var vcomp := AudioEffectCompressor.new()
		vcomp.threshold = -16.0
		vcomp.ratio = 2.1
		vcomp.gain = 2.5
		vcomp.attack_us = 2000.0
		vcomp.release_ms = 110.0
		AudioServer.add_bus_effect(v_idx, vcomp)
		if use_reverb:
			var vrev := AudioEffectReverb.new()
			vrev.room_size = 0.72
			vrev.damping = 0.34
			vrev.wet = 0.025
			vrev.dry = 0.99
			AudioServer.add_bus_effect(v_idx, vrev)


func _load_wav(stem: String, force_loop: bool = false) -> AudioStreamWAV:
	var path := AUDIO_DIR + stem + ".wav"
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is AudioStreamWAV:
			var wav := (res as AudioStreamWAV)
			if force_loop and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
				wav = wav.duplicate() as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				var total_frames := int(round(wav.get_length() * float(wav.mix_rate)))
				wav.loop_begin = 0
				wav.loop_end = maxi(1, total_frames - 1)
			return wav
	# Emergency silent fallback (never crashes headless tests if a file is absent)
	var fb := AudioStreamWAV.new()
	fb.format = AudioStreamWAV.FORMAT_16_BITS
	fb.mix_rate = 22050
	fb.stereo = false
	var b := PackedByteArray()
	b.resize(2205 * 2)
	fb.data = b
	if force_loop:
		fb.loop_mode = AudioStreamWAV.LOOP_FORWARD
		fb.loop_begin = 0
		fb.loop_end = 2204
	return fb


func _load_all_clips() -> void:
	clips.clear()
	_variant_streams.clear()
	_last_variant_idx.clear()
	_pending_clips.clear()
	_pending_banks.clear()

	# Load canonical clips
	for name in ALL_CANONICAL_CLIPS:
		_ensure_clip_loaded(name)

	# Load multi-variation banks
	for base_name in VARIANT_BANKS.keys():
		_ensure_bank_loaded(str(base_name))


func _load_essential_clips_and_queue_rest() -> void:
	clips.clear()
	_variant_streams.clear()
	_last_variant_idx.clear()
	_pending_clips.clear()
	_pending_banks.clear()
	_stream_warmup_frames = 2

	for name in MENU_ESSENTIAL_CLIPS:
		_ensure_clip_loaded(name)
	for name in ALL_CANONICAL_CLIPS:
		if not clips.has(name):
			_pending_clips.append(name)
	for base_name in VARIANT_BANKS.keys():
		_pending_banks.append(str(base_name))


func _ensure_clip_loaded(clip_name: String) -> AudioStreamWAV:
	if clips.has(clip_name):
		return clips[clip_name] as AudioStreamWAV
	var w := _load_wav(clip_name, LOOP_CLIPS.has(clip_name))
	clips[clip_name] = w
	if clip_name == "chase_theme" and _chase_music_player != null and is_instance_valid(_chase_music_player) and _chase_music_player.stream == null:
		_chase_music_player.stream = w
	return w


func _ensure_bank_loaded(base_name: String) -> Array:
	if _variant_streams.has(base_name):
		return _variant_streams[base_name]
	if not VARIANT_BANKS.has(base_name):
		return []
	var stems: Array = VARIANT_BANKS[base_name]
	var arr: Array[AudioStreamWAV] = []
	for st in stems:
		var s_str := str(st)
		var w: AudioStreamWAV = clips[s_str] if clips.has(s_str) else _load_wav(s_str, false)
		arr.append(w)
	if not arr.is_empty():
		_variant_streams[base_name] = arr
		if not clips.has(base_name):
			clips[base_name] = arr[0]
	return arr


func _process(_delta: float) -> void:
	if _pending_clips.is_empty() and _pending_banks.is_empty():
		return
	if _stream_warmup_frames > 0:
		_stream_warmup_frames -= 1
		return
	var budget := 3
	while budget > 0 and not _pending_clips.is_empty():
		var next_clip := _pending_clips.pop_front() as String
		if not clips.has(next_clip):
			_ensure_clip_loaded(next_clip)
			budget -= 1
	while budget > 0 and not _pending_banks.is_empty():
		var next_bank := _pending_banks.pop_front() as String
		if not _variant_streams.has(next_bank):
			_ensure_bank_loaded(next_bank)
			budget -= 1


func _pick_stream(clip_name: String) -> AudioStreamWAV:
	if VARIANT_BANKS.has(clip_name) and not _variant_streams.has(clip_name):
		_ensure_bank_loaded(clip_name)
	if _variant_streams.has(clip_name):
		var arr: Array = _variant_streams[clip_name]
		var cnt := arr.size()
		if cnt > 1:
			var prev := int(_last_variant_idx.get(clip_name, -1))
			var idx := randi() % cnt
			if idx == prev:
				idx = (idx + 1 + (randi() % (cnt - 1))) % cnt
			_last_variant_idx[clip_name] = idx
			return arr[idx] as AudioStreamWAV
		elif cnt == 1:
			return arr[0] as AudioStreamWAV
	if not clips.has(clip_name):
		return _ensure_clip_loaded(clip_name)
	return clips.get(clip_name, null) as AudioStreamWAV


func _humanize_pitch(clip_name: String, base_pitch: float) -> float:
	if _variant_streams.has(clip_name):
		return clampf(base_pitch * randf_range(0.965, 1.035), 0.45, 2.2)
	return clampf(base_pitch, 0.45, 2.2)


func play_2d(clip_name: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream := _pick_stream(clip_name)
	if stream == null:
		return
	var use_dry := DRY_2D_CLIPS.has(clip_name)
	var pool: Array[AudioStreamPlayer] = _pool_2d_dry if use_dry else _pool_2d
	if pool.is_empty():
		return
	var final_pitch := _humanize_pitch(clip_name, pitch)
	for p in pool:
		if is_instance_valid(p) and not p.playing:
			p.stream = stream
			p.volume_db = vol_db
			p.pitch_scale = final_pitch
			p.play()
			return
	var cur := _pool_2d_dry_cursor if use_dry else _pool_2d_cursor
	var fallback := pool[cur % pool.size()]
	if use_dry:
		_pool_2d_dry_cursor = (cur + 1) % pool.size()
	else:
		_pool_2d_cursor = (cur + 1) % pool.size()
	if is_instance_valid(fallback):
		fallback.stream = stream
		fallback.volume_db = vol_db
		fallback.pitch_scale = final_pitch
		fallback.play()


func play_3d(clip_name: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless" or _pool_3d.is_empty():
		return
	var stream := _pick_stream(clip_name)
	if stream == null:
		return
	var final_pitch := _humanize_pitch(clip_name, pitch)
	for p in _pool_3d:
		if is_instance_valid(p) and not p.playing:
			p.global_position = pos
			p.stream = stream
			p.volume_db = vol_db
			p.pitch_scale = final_pitch
			p.play()
			return
	var fallback := _pool_3d[_pool_3d_cursor % _pool_3d.size()]
	_pool_3d_cursor = (_pool_3d_cursor + 1) % _pool_3d.size()
	if is_instance_valid(fallback):
		fallback.global_position = pos
		fallback.stream = stream
		fallback.volume_db = vol_db
		fallback.pitch_scale = final_pitch
		fallback.play()


func play_lamp_flicker(pos: Vector3, player_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or _lamp_buzz_cd > 0.0:
		return
	if pos.distance_to(player_pos) <= 10.5:
		_lamp_buzz_cd = randf_range(0.55, 1.35)
		play_3d("amb_lamp_buzz", pos, randf_range(-14.0, -9.5), randf_range(0.92, 1.12))


func update_bunker_ambience(delta: float, player_pos: Vector3, in_chase: bool) -> void:
	if DisplayServer.get_name() == "headless" or _in_menu_mode:
		return
	var safe_dt := maxf(delta, 0.0)
	_lamp_buzz_cd = maxf(0.0, _lamp_buzz_cd - safe_dt)

	# Subtly duck the quiet damp bunker room tone under intense chase panic
	if _drone_player != null and is_instance_valid(_drone_player):
		var target_drone_db := -21.0 if in_chase else -13.5
		_drone_player.volume_db = lerpf(_drone_player.volume_db, target_drone_db, 1.0 - exp(-safe_dt * 3.0))

	if in_chase:
		return

	_amb_event_timer -= safe_dt
	if _amb_event_timer > 0.0:
		return

	_amb_event_timer = randf_range(4.2, 10.8)
	var angle := randf() * TAU
	var dist := randf_range(4.5, 16.0)
	var roll := randf()
	if roll < 0.48:
		# Cold echoing water drip hitting damp tiles / puddles
		var p := player_pos + Vector3(cos(angle) * dist * 0.7, randf_range(0.1, 2.2), sin(angle) * dist * 0.7)
		play_3d("amb_drip", p, randf_range(-13.5, -7.5), randf_range(0.86, 1.16))
	elif roll < 0.74:
		# Distant rusted steel pipe stress groan / subterranean pressure shift
		var p := player_pos + Vector3(cos(angle) * dist, randf_range(2.2, 3.6), sin(angle) * dist)
		play_3d("amb_pipe_groan", p, randf_range(-15.5, -10.0), randf_range(0.84, 1.08))
	elif roll < 0.92:
		# Unnerving distant metallic clank / shifting shackle far down another hallway
		var p := player_pos + Vector3(cos(angle) * (dist + 4.0), randf_range(0.4, 2.0), sin(angle) * (dist + 4.0))
		play_3d("amb_metal_distant", p, randf_range(-15.0, -9.5), randf_range(0.85, 1.10))
	else:
		# Dying ceiling ballast hum crackle nearby
		var p := player_pos + Vector3(cos(angle) * randf_range(2.5, 7.0), 3.1, sin(angle) * randf_range(2.5, 7.0))
		play_3d("amb_lamp_buzz", p, randf_range(-14.5, -10.5), randf_range(0.92, 1.10))


func update_tension_heartbeat(delta: float, monster_dist: float, in_chase: bool) -> void:
	_haptic_cd = maxf(0.0, _haptic_cd - maxf(delta, 0.0))
	if monster_dist > 18.0 and not in_chase:
		_heartbeat_timer = 0.0
		return
	var closeness := clampf(1.0 - (monster_dist / 18.0), 0.15, 1.0)
	if in_chase:
		closeness = 1.0
	var interval := lerpf(1.15, 0.42, closeness)
	_heartbeat_timer -= delta
	if _heartbeat_timer <= 0.0:
		_heartbeat_timer = interval
		play_2d("heartbeat", lerpf(-13.5, -1.5, closeness), lerpf(0.92, 1.16, closeness))


var _voice_ready_at := 0

func stalker_voice() -> void:
	var now := Time.get_ticks_msec()
	if now >= _voice_ready_at:
		_voice_ready_at = now + 11000
		play_2d("listener_voice", -5.5, randf_range(0.93, 1.04))


func update_chase_music(delta: float, in_chase: bool, monster_dist: float) -> void:
	if DisplayServer.get_name() == "headless" or _chase_music_player == null or not is_instance_valid(_chase_music_player):
		return
	if in_chase and _chase_music_player.stream == null:
		_chase_music_player.stream = _ensure_clip_loaded("chase_theme")
	if _chase_music_player.stream == null:
		return
	var safe_delta := maxf(delta, 0.0)
	if in_chase:
		var prox := clampf(1.0 - (monster_dist / 16.0), 0.0, 1.0)
		var target_vol := lerpf(-8.5, -2.5, prox)
		var target_pitch := 1.0 if OS.get_name() == "Android" else lerpf(1.0, 1.06, prox)
		if not _chase_music_player.playing:
			stalker_voice()
			_chase_music_player.volume_db = -14.0
			_chase_music_player.pitch_scale = target_pitch
			_chase_music_player.play()
		var alpha := 1.0 - exp(-safe_delta * 13.0)
		_chase_music_player.volume_db = lerpf(_chase_music_player.volume_db, target_vol, alpha)
		_chase_music_player.pitch_scale = lerpf(_chase_music_player.pitch_scale, target_pitch, alpha)
	else:
		if _chase_music_player.playing:
			if safe_delta >= 0.9:
				_chase_music_player.stop()
				_chase_music_player.volume_db = -80.0
				_chase_music_player.pitch_scale = 1.0
				return
			_chase_music_player.volume_db = move_toward(_chase_music_player.volume_db, -60.0, safe_delta * 24.0)
			_chase_music_player.pitch_scale = lerpf(_chase_music_player.pitch_scale, 1.0, 1.0 - exp(-safe_delta * 3.0))
			if _chase_music_player.volume_db <= -59.5:
				_chase_music_player.stop()
				_chase_music_player.volume_db = -80.0
				_chase_music_player.pitch_scale = 1.0

func attach_fan(body: Node3D) -> AudioStreamPlayer3D:
	var fan := AudioStreamPlayer3D.new()
	fan.stream = _ensure_clip_loaded("fan_loop")
	fan.bus = &"WorldSFX"
	fan.unit_size = 1.25
	fan.max_db = 0.0
	fan.max_distance = 7.0
	fan.volume_db = -25.0
	body.add_child(fan)
	return fan
