class_name RemoteListener
extends Node3D

const COL_PAPER := Color(0.867, 0.839, 0.769, 1.0) # #DDD6C4
const COL_PAPER_DIM := Color(0.612, 0.592, 0.541, 1.0) # #9C978A
const COL_SODIUM := Color(0.890, 0.635, 0.231, 1.0) # #E3A23B
const COL_SIGNAL := Color(0.800, 0.227, 0.180, 1.0) # #CC3A2E
const COL_PHOSPHOR := Color(0.322, 0.784, 0.514, 1.0) # #52C883
const COL_INK := Color(0.039, 0.047, 0.043, 0.92) # #0A0C0B

const ROBOT_MODELS: Array[String] = [
	"robot_lab",
	"robot_schoolgirl",
	"robot_suit",
	"robot_casual",
]

var peer_id: String = ""
var callsign: String = "SURVIVOR"
var robot_skin: int = -1
var is_crouching: bool = false
var is_hiding: bool = false
const RESCUE_LAYER_INDEX := 19
const RESCUE_LAYER := 1 << (RESCUE_LAYER_INDEX - 1)

var is_downed: bool = false:
	set(value):
		is_downed = value
		_sync_rescue_layer()
var is_caged: bool = false
var is_dead: bool = false:
	set(value):
		is_dead = value
		if is_dead:
			is_hiding = false
		else:
			_corpse_posed = false
		if _ally_shape != null:
			_ally_shape.disabled = is_dead
		_sync_rescue_layer()
var is_frozen: bool = false
var wounds: int = 0
var flashlight_on: bool = true
var _corpse_posed: bool = false

var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _avatar: Node3D = null
var _loaded_skin: int = -1
var _anim: AnimationPlayer = null
var _name_lbl: Label3D = null
var _beam: SpotLight3D = null
var _voice_player: AudioStreamPlayer3D = null
var _lobby_voice: AudioStreamPlayer
var _voice_timeout: Timer
var _voice_capacity := 0
var _voice_gain_db := 0.0
var _voice_muted := false
var _walk_anim_name: String = ""
var _idle_anim_name: String = ""
var _crouch_idle_anim_name: String = ""
var _crouch_walk_anim_name: String = ""
var _downed_anim_name: String = ""


var cooling_off := false
var under_desk := false
var _fan: AudioStreamPlayer3D
var _pose_time := 0.0
var _foot_distance := 0.0
var _ally_shape: CollisionShape3D

var _rescue_active := false

func needs_rescue() -> bool:
	return is_downed and not is_dead

func _sync_rescue_layer(force := false) -> void:
	if _avatar == null or (not force and needs_rescue() == _rescue_active):
		return
	_rescue_active = needs_rescue()
	for mesh: MeshInstance3D in _avatar.find_children("*", "MeshInstance3D", true, false):
		mesh.set_layer_mask_value(RESCUE_LAYER_INDEX, _rescue_active)
	if _name_lbl != null:
		_name_lbl.visible = not _rescue_active

func _ready() -> void:
	_fan = SynthAudio.attach_fan(self)
	if robot_skin < 0:
		robot_skin = absi(peer_id.hash()) % ROBOT_MODELS.size()
	_load_avatar_for_skin(robot_skin)

	_name_lbl = Label3D.new()
	_name_lbl.position = Vector3(0, 2.02, 0)
	_name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_lbl.font_size = 28
	_name_lbl.outline_size = 7
	_name_lbl.outline_modulate = COL_INK
	_name_lbl.modulate = COL_PAPER
	_name_lbl.uppercase = true
	if ResourceLoader.exists("res://assets/fonts/Oswald-Variable.ttf"):
		var oswald := load("res://assets/fonts/Oswald-Variable.ttf") as Font
		if oswald != null:
			var fv := FontVariation.new()
			fv.base_font = oswald
			fv.fallbacks = [preload("res://assets/fonts/IBMPlexSansArabic-Medium.ttf")]
			fv.variation_opentype = {"wght": 600}
			_name_lbl.font = fv
	_name_lbl.text = callsign
	add_child(_name_lbl)

	_beam = SpotLight3D.new()
	_beam.position = Vector3(0, 1.52, -0.22)
	_beam.light_color = Color(1.0, 0.92, 0.76)
	_beam.light_energy = 1.35
	_beam.spot_range = 13.0
	_beam.spot_angle = 32.0
	add_child(_beam)

	var sb := StaticBody3D.new()
	sb.collision_layer = 8
	sb.collision_mask = 0
	sb.set_meta("interact_type", "ally")
	sb.set_meta("peer_id", peer_id)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.65
	_ally_shape = cs
	_ally_shape.disabled = is_dead
	cs.shape = cap
	cs.position = Vector3(0, 0.82, 0)
	sb.add_child(cs)
	add_child(sb)

	_voice_player = AudioStreamPlayer3D.new()
	_voice_player.bus = &"Voice3D"
	_voice_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_voice_player.unit_size = 2.6
	_voice_player.max_distance = 28.0
	_voice_player.max_db = 6.0
	_voice_player.volume_db = 5.5
	_voice_player.panning_strength = 1.45
	_voice_player.attenuation_filter_cutoff_hz = 6100.0
	_voice_player.attenuation_filter_db = -2.0
	_voice_player.position = Vector3(0, 1.55, 0)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
	gen.mix_rate = float(AcousticBus.VOICE_SAMPLE_RATE)
	gen.buffer_length = 0.32
	_voice_player.stream = gen
	add_child(_voice_player)
	# No world position or listener camera is required in a lobby.
	_lobby_voice = AudioStreamPlayer.new()
	_lobby_voice.bus = &"Voice3D"
	_lobby_voice.stream = gen
	add_child(_lobby_voice)
	_voice_timeout = Timer.new()
	_voice_timeout.one_shot = true
	_voice_timeout.timeout.connect(stop_voice)
	add_child(_voice_timeout)
	SaveState.peer_volume_changed.connect(_on_peer_volume_changed)
	_on_peer_volume_changed(peer_id)


func _load_avatar_for_skin(skin_idx: int) -> void:
	var idx := clampi(skin_idx, 0, ROBOT_MODELS.size() - 1)
	if _avatar != null and is_instance_valid(_avatar) and _loaded_skin == idx:
		return
	if _avatar != null and is_instance_valid(_avatar):
		_avatar.queue_free()
		_avatar = null
	_loaded_skin = idx
	_corpse_posed = false
	_walk_anim_name = ""
	_idle_anim_name = ""
	_crouch_idle_anim_name = ""
	_crouch_walk_anim_name = ""
	_downed_anim_name = ""

	var model_name := ROBOT_MODELS[idx]
	if AssetLibrary.get_model_scene(model_name) == null:
		model_name = "survivor_hazmat"
	_avatar = AssetLibrary.instantiate_model(model_name)
	_avatar.scale = Vector3.ONE
	add_child(_avatar)
	_sync_rescue_layer(true)
	_anim = AssetLibrary.find_animation_player(_avatar)
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for aname in _anim.get_animation_list():
			var low := aname.to_lower()
			var norm := low.replace("_", "").replace("-", "").replace(" ", "")
			var a := _anim.get_animation(aname)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR
			if norm.contains("crouchwalk"):
				_crouch_walk_anim_name = aname
			elif norm.contains("crouchidle") or norm == "crouch":
				_crouch_idle_anim_name = aname
			elif norm.contains("downed"):
				_downed_anim_name = aname
			elif norm.contains("walk"):
				_walk_anim_name = aname
			elif norm.contains("idle"):
				_idle_anim_name = aname
		if not _idle_anim_name.is_empty():
			_anim.play(_idle_anim_name)


func apply_network_state(state: Dictionary) -> void:
	callsign = str(state.get("callsign", callsign))
	if state.has("suit"):
		var incoming_skin := clampi(int(state.get("suit", 0)), 0, ROBOT_MODELS.size() - 1)
		if incoming_skin != robot_skin:
			robot_skin = incoming_skin
			if is_inside_tree():
				_load_avatar_for_skin(robot_skin)
	if typeof(state.get("pos")) == TYPE_ARRAY and state["pos"].size() >= 3:
		var p: Array = state["pos"]
		var next_pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if global_position.distance_to(next_pos) > 5.0:
			global_position = next_pos
		_target_pos = next_pos
	_target_yaw = float(state.get("yaw", _target_yaw))
	_target_pitch = clampf(float(state.get("pitch", _target_pitch)), -1.2, 1.2)
	under_desk = bool(state.get("under_desk", false))
	cooling_off = bool(state.get("fan_off", false))
	if _fan != null:
		var heat := clampf(float(state.get("heat", 0)), 0, 1)
		_fan.pitch_scale = 1.0 + heat * .55
		_fan.volume_db = -25 + heat * 10
	is_crouching = bool(state.get("crouch", false))
	is_hiding = bool(state.get("hiding", false))
	is_downed = bool(state.get("downed", false))
	is_caged = bool(state.get("caged", false))
	is_dead = bool(state.get("dead", false))
	wounds = int(state.get("wounds", 0))
	is_frozen = bool(state.get("frozen", false))
	flashlight_on = bool(state.get("flash", true))


func _on_peer_volume_changed(id: String) -> void:
	if id != peer_id:
		return
	var volume := SaveState.peer_volume(peer_id)
	_voice_muted = volume <= 0.0
	if _voice_muted:
		stop_voice()
		return
	_voice_gain_db = linear_to_db(volume)
	_lobby_voice.volume_db = _voice_gain_db
	# Scale the near-field ceiling too, or close speakers would ignore the slider.
	_voice_player.max_db = 6.0 + _voice_gain_db
	_update_voice_distance()


func _update_voice_distance() -> void:
	var cam := get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(_voice_player.global_position) if cam else 0.0
	var far_fade := clampf((dist - 16.0) / 12.0, 0.0, 1.0)
	_voice_player.volume_db = _voice_gain_db + lerpf(5.5, -24.0, far_fade * far_fade)


func stop_voice() -> void:
	_voice_timeout.stop()
	_voice_player.stop()
	_lobby_voice.stop()


func play_voice_packet(pcm8: PackedByteArray, _lvl: float = 0.5, lobby := false) -> void:
	if _voice_muted or pcm8.size() not in [AcousticBus.VOICE_PACKET_SAMPLES,AcousticBus.WIDE_PACKET_SAMPLES] or (not lobby and is_dead) or is_frozen:
		return
	var output: Variant = _lobby_voice if lobby else _voice_player
	var stream := output.stream as AudioStreamGenerator
	var sample_rate := 16000 if pcm8.size() == AcousticBus.WIDE_PACKET_SAMPLES else AcousticBus.VOICE_SAMPLE_RATE
	if int(stream.mix_rate) != sample_rate:
		stop_voice()
		stream.mix_rate = sample_rate
	var starting: bool = not output.playing
	if starting:
		if not lobby:
			_update_voice_distance()
		output.play()
	var pb := output.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	# Prime half a packet after startup/underrun to absorb Wi-Fi and render jitter.
	var pad := 0
	if starting:
		_voice_capacity = pb.get_frames_available()
	if pb.get_frames_available() == _voice_capacity:
		pad = pcm8.size() >> 1
	if not pb.can_push_buffer(pcm8.size() + pad):
		return
	var buf := PackedVector2Array()
	buf.resize(pcm8.size() + pad)
	for i in pcm8.size():
		var s := (float(pcm8[i]) - 128.0) / 128.0
		buf[i + pad] = Vector2(s, s)
	if pb.push_buffer(buf):
		_voice_timeout.start(0.45)


func _process(delta: float) -> void:
	visible = (not is_hiding) or is_downed or is_dead
	var fan_on := DisplayServer.get_name() != "headless" and not (cooling_off or is_dead or is_downed or is_frozen)
	if _fan.playing != fan_on:
		_fan.playing = fan_on
	_pose_time += delta
	if _pose_time < 1.0 / 12.0:
		return
	delta = _pose_time - fmod(_pose_time, 1.0 / 12.0)
	_pose_time -= delta
	var height := .78 if is_dead or is_downed else (1.2 if is_crouching else 1.70)
	if under_desk:
		height = .84
	(_ally_shape.shape as CapsuleShape3D).height = height
	_ally_shape.position.y = height * .5
	_ally_shape.disabled = is_dead
	_voice_player.position.y = height - .14
	_fan.position.y = height - .38
	var move_dist := global_position.distance_to(_target_pos)
	var smooth := 1.0 - exp(-delta * 12.0)
	if not is_dead:
		global_position = global_position.lerp(_target_pos, smooth)
		rotation.y = lerp_angle(rotation.y, _target_yaw, smooth)
	if not (cooling_off or is_hiding or is_dead or is_downed or is_frozen):
		_foot_distance += move_dist * smooth
		var stride := 1.45 if is_crouching else 1.70
		if _foot_distance >= stride:
			_foot_distance = fmod(_foot_distance, stride)
			SynthAudio.play_3d("step_crouch" if is_crouching else "step_tile", global_position, -17 if is_crouching else -6)

	# Smooth distance rolloff so proximity attenuation is unmistakable even on mono phone speakers
	if _voice_player != null and is_instance_valid(_voice_player):
		if (is_dead or is_frozen) and _voice_player.playing:
			_voice_player.stop()
		elif _voice_player.playing:
			_update_voice_distance()

	if _beam != null:
		_beam.visible = flashlight_on and not is_hiding and not is_downed and not is_dead
		var beam_y := height - .16
		_beam.position.y = lerpf(_beam.position.y, beam_y, smooth)
		_beam.rotation.x = lerpf(_beam.rotation.x, _target_pitch, smooth)

	if _avatar != null:
		_avatar.scale = Vector3.ONE
		_avatar.position = Vector3.ZERO
		_avatar.rotation = Vector3.ZERO

	if _name_lbl != null:
		var tag := ""
		var lbl_col := COL_PAPER
		if is_dead:
			tag = " · OFF"
			lbl_col = COL_PAPER_DIM
		elif is_downed:
			tag = " · SOS"
			lbl_col = COL_SIGNAL
		elif is_caged:
			tag = " · CAGE"
			lbl_col = COL_SODIUM
		elif wounds > 0:
			lbl_col = COL_SODIUM
		elif is_frozen:
			lbl_col = COL_PAPER_DIM
		if not _voice_timeout.is_stopped() and not is_dead:
			tag += " · )))"
			if not is_downed:
				lbl_col = COL_PHOSPHOR
		_name_lbl.modulate = lbl_col
		_name_lbl.text = callsign + tag
		var lbl_y := 0.95 if (is_downed or is_dead) else (1.48 if is_crouching else 2.02)
		_name_lbl.position.y = lerpf(_name_lbl.position.y, lbl_y, 1.0 - exp(-delta * 10.0))

	if _anim != null:
		if is_dead:
			if not _corpse_posed:
				var pose_clip := _downed_anim_name if not _downed_anim_name.is_empty() else _idle_anim_name
				if not pose_clip.is_empty():
					_anim.play(pose_clip, 0.0)
					_anim.seek(0.25, true)
				_corpse_posed = true
			return
		var is_moving := move_dist > 0.06
		var want := ""
		if is_downed:
			want = _downed_anim_name if not _downed_anim_name.is_empty() else _idle_anim_name
		elif is_crouching:
			if is_moving:
				want = _crouch_walk_anim_name if not _crouch_walk_anim_name.is_empty() else (_crouch_idle_anim_name if not _crouch_idle_anim_name.is_empty() else _walk_anim_name)
			else:
				want = _crouch_idle_anim_name if not _crouch_idle_anim_name.is_empty() else _idle_anim_name
		else:
			want = _walk_anim_name if is_moving else _idle_anim_name
		if not want.is_empty() and _anim.current_animation != want:
			_anim.play(want, 0.18)
		_anim.advance(delta)
