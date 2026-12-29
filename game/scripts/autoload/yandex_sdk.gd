extends Node

const CIS_LANGS := ["ru", "be", "kk", "uk", "uz", "ky", "tg"]

var _lang_synced: bool = false
var _lang_poll_elapsed: float = 0.0
var _platform_muted: bool = false
var _ready_called: bool = false


func _ready() -> void:
	if not OS.has_feature("web"):
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_yandex_language()


func _process(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	if not _lang_synced:
		_lang_poll_elapsed += delta
		_sync_yandex_language()
		if _lang_poll_elapsed >= 6.0:
			_lang_synced = true
	var muted_val: Variant = JavaScriptBridge.eval("Boolean(window.__ddPlatformMuted)")
	var should_mute := bool(muted_val)
	if should_mute != _platform_muted:
		_platform_muted = should_mute
		AudioServer.set_bus_mute(0, _platform_muted)


func _notification(what: int) -> void:
	if not OS.has_feature("web"):
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not _platform_muted:
			_platform_muted = true
			AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		var muted_val: Variant = JavaScriptBridge.eval("Boolean(window.__ddPlatformMuted)")
		_platform_muted = bool(muted_val)
		AudioServer.set_bus_mute(0, _platform_muted)


func _sync_yandex_language() -> void:
	var raw: Variant = JavaScriptBridge.eval("window.__ddYandexLang || ''")
	var code := str(raw).strip_edges().to_lower()
	if code.is_empty():
		return
	_lang_synced = true
	if SaveState.language_confirmed:
		return
	var prefix := code.left(2)
	var target := "en"
	if prefix in CIS_LANGS:
		target = "ru"
	elif prefix in Loc.SUPPORTED_LANGS:
		target = prefix
	if Loc != null and Loc.current_lang != target:
		Loc.set_language(target)


func game_ready() -> void:
	if _ready_called:
		return
	_ready_called = true
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__ddYandexReady && window.__ddYandexReady()")


func gameplay_start() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__ddGameplayStart && window.__ddGameplayStart()")


func gameplay_stop() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__ddGameplayStop && window.__ddGameplayStop()")


func show_fullscreen_adv() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__ddShowFullscreenAdv && window.__ddShowFullscreenAdv()")
