extends Node

signal noise_emitted(world_pos: Vector3, radius: float, source_tag: String)
signal voice_chunk_captured(pcm8: PackedByteArray, level: float)
signal mic_state_changed

enum Context { IDLE, TEST, LOBBY, MATCH }
enum MicState { OFF, WAITING, STARTING, LIVE, SILENT, DENIED, FAILED }
enum InputDriver { NONE, ANDROID, GODOT }

const AndroidDevice := preload("res://scripts/autoload/android_device.gd")
const VOICE_SAMPLE_RATE := 8000
const VOICE_PACKET_SAMPLES := 640 # 80 ms, compatible with existing rooms
const WIDE_PACKET_SAMPLES := 1280 # same duration, 16 kHz
var _packet_size := VOICE_PACKET_SAMPLES
const MIC_POLL_INTERVAL := 0.025
const VOICE_ALERT_LEVEL := 0.42

var current_noise_level := 0.0
var mic_level := 0.0
var mic_state := MicState.OFF
var mic_available: bool:
	get: return mic_state == MicState.LIVE
var mic_permission_denied: bool:
	get: return mic_state == MicState.DENIED
var ptt_held := false:
	set(value):
		value = value and SaveState.mic_mode == SaveState.MIC_PTT and not _app_paused
		if value == ptt_held:
			return
		if not value and not _app_paused:
			_flush_voice_tail()
		ptt_held = value
		sync_mic_mode()

var _context := Context.IDLE
var _listener_pos := Vector3.ZERO
var _android_plugin: Object
var _driver := InputDriver.NONE
var _input_rate := 0
var _mode := SaveState.MIC_OFF
var _permission_requested := false
var _app_paused := false
var _retry_timer := 0.0
var _failures := 0
var _empty_time := 0.0
var _silent_time := 0.0
var _tried_silent_fallback := false
var _mic_poll_accum := 0.0
var _speaker_peak := 0.0
var _output_check := 0.0
var _has_headset := false
var _noise_floor := 0.0015
var _voice_alert_cd := 0.0
var _voice_hold_timer := 0.0
var _net_chunk_buf := PackedByteArray()
var _sample_sum := 0.0
var _sample_count := 0
var _sample_phase := 0


func _ready() -> void:
	_android_plugin = AndroidDevice.plugin_with(&"startVoice")
	get_tree().on_request_permissions_result.connect(_on_permission_result)
	SaveState.profile_updated.connect(_on_profile_updated)


func _exit_tree() -> void:
	_stop_mic_stream()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = true
		_stop_mic_stream()
		ptt_held = false
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_paused = false
		_tried_silent_fallback = false
		call_deferred("sync_mic_mode")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		ptt_held = false


func _on_permission_result(permission: String, granted: bool) -> void:
	if OS.get_name() != "Android" or not permission.ends_with("RECORD_AUDIO"):
		return
	if granted:
		# Godot 4.7 starts OpenSL directly on grant, outside AudioServer's
		# active flag. Adopt and close it before opening our own AudioRecord.
		AudioServer.set_input_device_active(true)
		AudioServer.set_input_device_active(false)
		_permission_requested = false
		call_deferred("sync_mic_mode")
	else:
		_stop_mic_stream()
		if _mode != SaveState.MIC_OFF:
			_set_state(MicState.DENIED)


func set_context(context: Context) -> void:
	if context == _context:
		return
	_context = context
	_stop_mic_stream()
	_voice_alert_cd = 0.0
	_failures = 0
	_tried_silent_fallback = false
	ptt_held = false
	sync_mic_mode()


func _on_profile_updated() -> void:
	if _mode != SaveState.mic_mode:
		sync_mic_mode()


func toggle_quick_mic() -> void:
	SaveState.mic_mode = SaveState.MIC_AUTO if SaveState.mic_mode == SaveState.MIC_OFF else SaveState.MIC_OFF
	SaveState.save_profile()


func has_mic_permission() -> bool:
	if OS.get_name() != "Android":
		return true
	if _android_plugin != null:
		return bool(_android_plugin.call("hasMicPermission"))
	return "android.permission.RECORD_AUDIO" in OS.get_granted_permissions()


func _set_state(state: MicState) -> void:
	if mic_state != state:
		mic_state = state
		mic_state_changed.emit()


func sync_mic_mode() -> void:
	if _app_paused or not is_inside_tree():
		return
	if _mode != SaveState.mic_mode:
		_mode = SaveState.mic_mode
		_stop_mic_stream()
		_failures = 0
		_tried_silent_fallback = false
		if _mode == SaveState.MIC_OFF:
			_permission_requested = false
		ptt_held = false
	if _mode == SaveState.MIC_OFF or _context == Context.IDLE or DisplayServer.get_name() == "headless":
		_stop_mic_stream()
		return
	if not has_mic_permission():
		if _driver != InputDriver.NONE:
			_stop_mic_stream()
		if not _permission_requested:
			_permission_requested = true
			_set_state(MicState.WAITING)
			OS.request_permission("android.permission.RECORD_AUDIO")
		elif mic_state != MicState.WAITING:
			_set_state(MicState.DENIED)
		return
	_permission_requested = false
	if _mode == SaveState.MIC_PTT and not ptt_held and _context != Context.TEST:
		_stop_mic_stream()
		return
	if _driver != InputDriver.NONE:
		return
	_retry_timer = 0.0
	_set_state(MicState.STARTING)
	if OS.get_name() == "Android":
		# Never fall back to Godot 4.7's AudioServer.get_input_frames() on Android:
		# its OpenSL capture ring buffer can SIGTRAP (CRASH_BAD_INDEX) after restarts.
		if _android_plugin != null and _android_plugin.call("startVoice"):
			_driver = InputDriver.ANDROID
			_input_rate = int(_android_plugin.call("getVoiceSampleRate"))
		else:
			_input_failed()
		return
	var err := AudioServer.set_input_device_active(true)
	if err != OK and err != ERR_ALREADY_IN_USE:
		AudioServer.set_input_device_active(false)
		_input_failed()
		return
	_driver = InputDriver.GODOT
	_input_rate = int(AudioServer.get_input_mix_rate())


func _input_failed() -> void:
	_stop_mic_stream()
	_failures += 1
	if not has_mic_permission():
		_permission_requested = true
		_set_state(MicState.DENIED)
		return
	_retry_timer = minf(5.0, 0.4 * _failures)
	_set_state(MicState.FAILED)


func _stop_mic_stream() -> void:
	if _driver == InputDriver.ANDROID:
		_android_plugin.call("stopVoice")
	elif _driver == InputDriver.GODOT:
		AudioServer.set_input_device_active(false)
	_driver = InputDriver.NONE
	_retry_timer = 0.0
	_empty_time = 0.0
	_silent_time = 0.0
	_mic_poll_accum = 0.0
	mic_level = 0.0
	_speaker_peak = 0.0
	_output_check = 0.0
	_noise_floor = 0.0015
	_voice_hold_timer = 0.0
	_reset_packet()
	_set_state(MicState.OFF)


func _reset_packet() -> void:
	_net_chunk_buf = PackedByteArray()
	_sample_phase = 0
	_sample_sum = 0.0
	_sample_count = 0


func set_listener_position(pos: Vector3) -> void:
	_listener_pos = pos


func emit_noise(world_pos: Vector3, radius: float, hud_spike: float = 0.5, source_tag: String = "action") -> void:
	current_noise_level = maxf(current_noise_level, clampf(hud_spike, 0.0, 1.0))
	noise_emitted.emit(world_pos, radius, source_tag)


func _process(delta: float) -> void:
	current_noise_level = move_toward(current_noise_level, 0.0, delta * 0.68)
	_voice_alert_cd = maxf(0.0, _voice_alert_cd - delta)
	if _app_paused:
		return
	if _retry_timer > 0.0:
		_retry_timer -= delta
		if _retry_timer <= 0.0:
			sync_mic_mode()
	if _driver == InputDriver.NONE:
		return
	_mic_poll_accum += delta
	if _mic_poll_accum < MIC_POLL_INTERVAL:
		return
	var elapsed := _mic_poll_accum
	_mic_poll_accum = 0.0
	var samples := _read_samples()
	if samples.is_empty():
		_empty_time += elapsed
		if _empty_time > 1.25 or (_driver == InputDriver.ANDROID and not _android_plugin.call("isVoiceActive")):
			_input_failed()
		return
	_empty_time = 0.0
	_consume_samples(samples, _input_rate)


static func _allow_godot_input_for_os(os_name: String) -> bool:
	return os_name != "Android"


func _read_samples() -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	if _driver == InputDriver.ANDROID:
		var data: Variant = _android_plugin.call("readVoice")
		if data is PackedByteArray:
			var pcm: PackedByteArray = data
			samples.resize(pcm.size() >> 1)
			for i in samples.size():
				samples[i] = float(pcm.decode_s16(i * 2)) / 32768.0
	else:
		if not _allow_godot_input_for_os(OS.get_name()):
			return samples
		# Read the full interval, clamped to the input buffer capacity to avoid CRASH_BAD_INDEX.
		var buf_len := AudioServer.get_input_buffer_length_frames()
		var count := mini(AudioServer.get_input_frames_available(), buf_len)
		if buf_len > 0 and count > 0:
			var frames := AudioServer.get_input_frames(count)
			samples.resize(frames.size())
			for i in frames.size():
				samples[i] = (frames[i].x + frames[i].y) * 0.5
	return samples


func _consume_samples(samples: PackedFloat32Array, rate: int) -> void:
	if samples.is_empty() or rate <= 0 or _context == Context.IDLE or _app_paused or _mode == SaveState.MIC_OFF:
		return
	if _mode == SaveState.MIC_PTT and not ptt_held and _context != Context.TEST:
		return
	var dt := float(samples.size()) / rate
	var power := 0.0
	for s in samples:
		power += s * s
	var raw_rms := sqrt(power / samples.size())
	if raw_rms > 0.00001:
		_failures = 0
		_silent_time = 0.0
		_set_state(MicState.LIVE)
	else:
		_silent_time += dt
		# Some Android devices initialize successfully but return only zeros.
		# Restart the native AudioRecord session once at startup, never on a pause between words.
		if _silent_time > 2.0 and mic_state == MicState.STARTING and _driver == InputDriver.ANDROID and not _tried_silent_fallback:
			_tried_silent_fallback = true
			_stop_mic_stream()
			_retry_timer = 0.25
			_set_state(MicState.STARTING)
			return
		if _silent_time > (6.0 if mic_available else 2.0):
			_set_state(MicState.SILENT)
	# Diagnose the raw input above. Apply the same calibrated gain (100% = 0.25x) to speech detection,
	# the meter, monster hearing and the samples sent to the other players.
	var eff_gain := SaveState.get_effective_mic_gain()
	var rms := raw_rms * eff_gain
	# Learn quiet background only. Talking immediately after enabling the mic
	# must not calibrate the player's voice away.
	var threshold := maxf(0.0035, _noise_floor * 2.2)
	# Speaker leakage follows the output envelope with a short acoustic delay.
	if _mode == SaveState.MIC_AUTO and _android_plugin != null:
		_output_check -= dt
		if _output_check <= 0.0:
			_output_check = 1.0
			_has_headset = _android_plugin.has_method("hasHeadphones") and _android_plugin.call("hasHeadphones")
		var peak := maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0))
		threshold = _speaker_threshold(threshold, db_to_linear(peak), dt)
	if rms < threshold:
		_noise_floor = lerpf(_noise_floor, clampf(rms, 0.0006, 0.003), minf(1.0, dt * 1.5))
	var speech := rms >= threshold
	var target := clampf((rms - _noise_floor) * 36.0, 0.0, 1.0) if speech else 0.0
	mic_level = maxf(target, move_toward(mic_level, 0.0, dt * 4.0))
	if _context == Context.TEST:
		return # Settings meter only. Never transmit the mic test.
	if _context == Context.MATCH:
		if mic_level > 0.06:
			current_noise_level = maxf(current_noise_level, mic_level * 0.9)
		if target > VOICE_ALERT_LEVEL and _voice_alert_cd <= 0.0:
			_voice_alert_cd = 0.65
			emit_noise(_listener_pos, lerpf(9.0, 22.0, target), target, "voice")

	if speech:
		_voice_hold_timer = 0.35
	else:
		_voice_hold_timer = maxf(0.0, _voice_hold_timer - dt)
	if mic_state == MicState.SILENT or (_mode != SaveState.MIC_PTT and _voice_hold_timer <= 0.0):
		_flush_voice_tail()
		return
	_encode_frames(samples, rate)


func _speaker_threshold(base: float, peak: float, dt: float) -> float:
	_speaker_peak = maxf(peak, _speaker_peak * exp(-dt * 6.0))
	if _has_headset:
		return base
	return base + minf(0.018, _speaker_peak * 0.045)


func _wide_voice_enabled() -> bool:
	if NetRelay.peers.is_empty():
		return false
	for peer in NetRelay.peers.values():
		if not peer.get("voice16", false):
			return false
	return true


func _encode_frames(samples: PackedFloat32Array, rate: int) -> void:
	# Upgrade only after every peer advertises support. Packet duration stays fixed.
	var size := WIDE_PACKET_SAMPLES if rate >= 16000 and _wide_voice_enabled() else VOICE_PACKET_SAMPLES
	if _packet_size != size:
		_flush_voice_tail()
		_packet_size = size
	var output_rate := 16000 if size == WIDE_PACKET_SAMPLES else VOICE_SAMPLE_RATE
	# Preserve fractional samples across polls (especially 44100 -> 8000).
	var gain := 6.0 * SaveState.get_effective_mic_gain()
	for s in samples:
		_sample_sum += s
		_sample_count += 1
		_sample_phase += output_rate
		if _sample_phase >= rate:
			_sample_phase -= rate
			var limited := tanh(gain * _sample_sum / _sample_count)
			_net_chunk_buf.append(128 + roundi(limited * 127.0))
			_sample_count = 0
			_sample_sum = 0.0
			if _net_chunk_buf.size() == _packet_size:
				voice_chunk_captured.emit(_net_chunk_buf, mic_level)
				_net_chunk_buf = PackedByteArray()


func _flush_voice_tail() -> void:
	if _net_chunk_buf.is_empty():
		if _sample_count:
			_reset_packet()
		return
	while _net_chunk_buf.size() < _packet_size:
		_net_chunk_buf.append(128)
	voice_chunk_captured.emit(_net_chunk_buf, mic_level)
	_reset_packet()
