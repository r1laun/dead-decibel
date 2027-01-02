extends Node

signal profile_updated
signal peer_volume_changed(peer_id: String)

var profile_path := "user://dead_decibel_profile.json"

const DIFF_PRACTICE := 0
const DIFF_NORMAL := 1
const DIFF_NIGHTMARE := 2

const MIC_AUTO := 0
const MIC_PTT := 1
const MIC_OFF := 2
const MIC_SENSITIVITY_MIN := 0.0
const MIC_SENSITIVITY_MAX := 2.0
const MIC_SENSITIVITY_BASE_GAIN := 0.25
const VOICE_VOLUME_MAX := 2.0
const MIN_CALLSIGN_LENGTH := 3

var player_id: String = ""
var callsign: String = "SURVIVOR"
var language_confirmed := false
var robot_skin := 0
var language_override: String = "en"
var difficulty: int = DIFF_NORMAL
var look_sensitivity: float = 1.0
var master_volume: float = 0.88
var mic_mode: int = MIC_OFF
var mic_sensitivity := 1.0
var voice_volume := 1.0
var _peer_volumes: Dictionary = {}
var gyro_enabled: bool = false
var haptics_enabled: bool = true
var reduce_motion: bool = false
var tutorial_completed: bool = false
var double_tap_hints_done: int = 0
var callsign_set: bool = false
var relay_url: String = "ws://127.0.0.1:8787"

const FUNNY_ADJECTIVES: Array[String] = [
	"Dirty", "Ugly", "Soggy", "Rusty", "Moldy", "Greasy", "Wobbly",
	"Angry", "Sleepy", "Broken", "Salty", "Clumsy", "Dusty", "Spicy",
	"Slimy", "Crispy", "Feral", "Weird", "Goofy", "Loud", "Bumpy",
	"Shady", "Grumpy", "Floppy", "Cranky", "Crunchy", "Dizzy", "Stinky",
]

const FUNNY_NOUNS: Array[String] = [
	"Orange", "Bicycle", "Pickle", "Toaster", "Waffle", "Pigeon", "Bucket",
	"Potato", "Cactus", "Spoon", "Banana", "Penguin", "Teapot", "Turnip",
	"Pretzel", "Brick", "Donut", "Walrus", "Raccoon", "Muffin", "Noodle",
	"Slipper", "Goblin", "Cabbage", "Hamster", "Kettle", "Taco", "Mop",
]

var total_escapes: int = 0
var best_escape_sec: float = 0.0
var matches_completed: int = 0
var review_prompted: bool = false
var review_prompt_count: int = 0
var review_last_match: int = 0
var review_opened_manually: bool = false
var review_pending_menu: bool = false

# Per-instance session overrides (second co-op window on one Mac / tunnel launchers).
# Never persisted back into the shared profile file.
var _env_player_id: String = ""
var _env_callsign: String = ""
var _env_relay_url: String = ""
var _env_mic_mode: String = ""
var _profile_player_id: String = ""
var _profile_callsign: String = "SURVIVOR"
var _profile_relay_url: String = "ws://127.0.0.1:8787"
var _profile_mic_mode: int = MIC_OFF

# Legacy compatibility getters if referenced by relay
var ptt_mode: bool:
	get:
		return mic_mode == MIC_PTT


func _ready() -> void:
	load_profile()
	# Old two-process tests could leave their temporary loopback port in the profile.
	if relay_url == "ws://127.0.0.1:8799" and OS.get_environment("ECHO7_LOCAL_RELAY") == "8787":
		relay_url = "ws://127.0.0.1:8787"
	_profile_player_id = player_id
	_profile_callsign = callsign
	_profile_relay_url = relay_url
	_profile_mic_mode = mic_mode
	_env_player_id = OS.get_environment("ECHO7_PLAYER_ID").strip_edges()
	_env_callsign = OS.get_environment("ECHO7_CALLSIGN").strip_edges()
	_env_relay_url = OS.get_environment("ECHO7_RELAY_URL").strip_edges()
	if not _env_player_id.is_empty():
		player_id = _env_player_id.left(24)
	if not _env_callsign.is_empty():
		callsign = _env_callsign.left(16)
		callsign_set = true
	if not _env_relay_url.is_empty() and (_env_relay_url.begins_with("ws://") or _env_relay_url.begins_with("wss://")):
		relay_url = _env_relay_url
	var env_mic := OS.get_environment("ECHO7_MIC_MODE").strip_edges()
	if env_mic in ["0", "1", "2"]:
		_env_mic_mode = env_mic
		mic_mode = int(env_mic)
	apply_audio_settings()


static func generate_funny_callsign() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var adj: String = FUNNY_ADJECTIVES[rng.randi_range(0, FUNNY_ADJECTIVES.size() - 1)]
	var noun: String = FUNNY_NOUNS[rng.randi_range(0, FUNNY_NOUNS.size() - 1)]
	return (adj + " " + noun).left(16)


static func is_valid_callsign(raw: String) -> bool:
	var clean := raw.strip_edges()
	return clean.length() >= MIN_CALLSIGN_LENGTH and clean.to_upper() != "SURVIVOR"


func get_effective_mic_gain() -> float:
	return clampf(mic_sensitivity, MIC_SENSITIVITY_MIN, MIC_SENSITIVITY_MAX) * MIC_SENSITIVITY_BASE_GAIN


func has_custom_callsign() -> bool:
	return callsign_set and is_valid_callsign(callsign)


func _generate_id() -> String:
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var suffix := ""
	for _i in range(5):
		suffix += chars[rng.randi_range(0, chars.length() - 1)]
	return "SRV-" + suffix


func apply_audio_settings() -> void:
	var db := linear_to_db(clampf(master_volume, 0.02, 1.5))
	AudioServer.set_bus_volume_db(0, db)
	apply_voice_volume()


func apply_voice_volume() -> void:
	var bus := AudioServer.get_bus_index(&"Voice3D")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, voice_volume <= 0.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(voice_volume, 0.001)))


func peer_volume(peer_id: String) -> float:
	return clampf(float(_peer_volumes.get(peer_id, 1.0)), 0.0, VOICE_VOLUME_MAX)


func set_peer_volume(peer_id: String, volume: float) -> void:
	if is_equal_approx(volume, 1.0):
		_peer_volumes.erase(peer_id)
	else:
		_peer_volumes[peer_id] = clampf(volume, 0.0, VOICE_VOLUME_MAX)
	peer_volume_changed.emit(peer_id)


static func detect_default_language() -> String:
	if DisplayServer.get_name() == "headless":
		return "en"
	var code := OS.get_locale_language().strip_edges().to_lower().left(2)
	if code in ["ru", "kk", "be", "uk", "uz", "ky", "tg"]:
		return "ru"
	if code == "in": # Legacy Indonesian locale on Android.
		return "id"
	if code in Loc.SUPPORTED_LANGS:
		return code
	return "en"


func load_profile() -> void:
	language_confirmed = false
	robot_skin = 0
	var fallback_lang := detect_default_language()
	if not FileAccess.file_exists(profile_path):
		player_id = _generate_id()
		language_override = fallback_lang
		Loc.set_language(fallback_lang)
		return
	var file := FileAccess.open(profile_path, FileAccess.READ)
	if file == null:
		player_id = _generate_id()
		language_override = fallback_lang
		Loc.set_language(fallback_lang)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		player_id = _generate_id()
		language_override = fallback_lang
		Loc.set_language(fallback_lang)
		return
	var d: Dictionary = parsed
	player_id = str(d.get("player_id", _generate_id()))
	callsign = str(d.get("callsign", "SURVIVOR"))
	if callsign.strip_edges().is_empty():
		callsign = "SURVIVOR"
	language_confirmed = bool(d.get("language_confirmed", d.has("language_override")))
	robot_skin = clampi(int(d.get("robot_skin", 0)), 0, 3)
	language_override = str(d.get("language_override", fallback_lang))
	if language_override in Loc.SUPPORTED_LANGS:
		Loc.set_language(language_override)
	else:
		language_override = fallback_lang
		Loc.set_language(fallback_lang)
	difficulty = clampi(int(d.get("difficulty", DIFF_NORMAL)), 0, 2)
	look_sensitivity = clampf(float(d.get("look_sensitivity", 1.0)), 0.25, 3.0)
	master_volume = clampf(float(d.get("master_volume", 0.88)), 0.05, 1.2)
	mic_mode = clampi(int(d.get("mic_mode", MIC_OFF)), 0, 2)
	if bool(d.get("mic_scale_v2", false)):
		mic_sensitivity = clampf(float(d.get("mic_sensitivity", 1.0)), MIC_SENSITIVITY_MIN, MIC_SENSITIVITY_MAX)
	else:
		# Recalibrate legacy profiles so default 100% equals the quieter 25% gain center.
		mic_sensitivity = 1.0
	voice_volume = clampf(float(d.get("voice_volume", 1.0)), 0.0, VOICE_VOLUME_MAX)
	_peer_volumes = d["peer_volumes"] if d.get("peer_volumes") is Dictionary else {}
	gyro_enabled = bool(d.get("gyro_enabled", false))
	haptics_enabled = bool(d.get("haptics_enabled", true))
	reduce_motion = bool(d.get("reduce_motion", false))
	tutorial_completed = bool(d.get("tutorial_completed", false))
	double_tap_hints_done = clampi(int(d.get("double_tap_hints_done", 0)), 0, 3)
	callsign_set = bool(d.get("callsign_set", false))
	if not callsign_set and callsign.strip_edges().to_upper() != "SURVIVOR" and not callsign.strip_edges().is_empty():
		callsign_set = true
	relay_url = str(d.get("relay_url", "ws://127.0.0.1:8787"))
	total_escapes = maxi(0, int(d.get("total_escapes", 0)))
	best_escape_sec = maxf(0.0, float(d.get("best_escape_sec", 0.0)))
	matches_completed = maxi(0, int(d.get("matches_completed", 0)))
	review_prompted = bool(d.get("review_prompted", false))
	review_prompt_count = maxi(0, int(d.get("review_prompt_count", 1 if review_prompted else 0)))
	review_last_match = maxi(0, int(d.get("review_last_match", matches_completed if review_prompted else 0)))
	review_opened_manually = bool(d.get("review_opened_manually", false))
	review_pending_menu = false


func save_profile() -> void:
	if OS.get_environment("MP_ROLE") in ["host", "client"] and not OS.get_environment("MP_HANDSHAKE").is_empty():
		return
	var data := {
		"player_id": _profile_player_id if not _env_player_id.is_empty() else player_id,
		"callsign": _profile_callsign if not _env_callsign.is_empty() else callsign,
		"language_override": Loc.current_lang,
		"language_confirmed": language_confirmed,
		"robot_skin": robot_skin,
		"difficulty": difficulty,
		"look_sensitivity": look_sensitivity,
		"master_volume": master_volume,
		"mic_mode": _profile_mic_mode if not _env_mic_mode.is_empty() else mic_mode,
		"mic_sensitivity": mic_sensitivity,
		"mic_scale_v2": true,
		"voice_volume": voice_volume,
		"peer_volumes": _peer_volumes,
		"gyro_enabled": gyro_enabled,
		"haptics_enabled": haptics_enabled,
		"reduce_motion": reduce_motion,
		"tutorial_completed": tutorial_completed,
		"double_tap_hints_done": double_tap_hints_done,
		"callsign_set": callsign_set,
		"relay_url": _profile_relay_url if not _env_relay_url.is_empty() else relay_url,
		"total_escapes": total_escapes,
		"best_escape_sec": best_escape_sec,
		"matches_completed": matches_completed,
		"review_prompted": review_prompted,
		"review_prompt_count": review_prompt_count,
		"review_last_match": review_last_match,
		"review_opened_manually": review_opened_manually,
	}
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))
	apply_audio_settings()
	profile_updated.emit()


func record_escape(elapsed_sec: float) -> void:
	total_escapes += 1
	if best_escape_sec <= 0.0 or elapsed_sec < best_escape_sec:
		best_escape_sec = elapsed_sec
	save_profile()


func record_match_finished(victory: bool, elapsed_sec: float) -> bool:
	matches_completed += 1
	var should_prompt_now := false
	if not review_opened_manually:
		if victory:
			if review_prompt_count == 0 or (review_prompt_count < 2 and (matches_completed - review_last_match) >= 3):
				review_prompt_count += 1
				review_last_match = matches_completed
				review_prompted = true
				review_pending_menu = false
				should_prompt_now = true
		elif elapsed_sec >= 90.0:
			if (review_prompt_count == 0 and matches_completed >= 2) or (review_prompt_count == 1 and (matches_completed - review_last_match) >= 4):
				review_pending_menu = true
	save_profile()
	return should_prompt_now


func consume_menu_review_prompt() -> bool:
	if review_pending_menu and not review_opened_manually and review_prompt_count < 2:
		review_pending_menu = false
		review_prompt_count += 1
		review_last_match = matches_completed
		review_prompted = true
		save_profile()
		return true
	review_pending_menu = false
	return false


func mark_review_opened_manually() -> void:
	review_opened_manually = true
	review_prompted = true
	review_pending_menu = false
	save_profile()
