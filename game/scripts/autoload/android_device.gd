extends RefCounted

const PLAY_STORE_URL := "https://play.google.com/store/apps/details?id=com.r1laun.deaddecibel"
const PLAY_STORE_INVITE_URL := "https://play.google.com/store/apps/details?id=com.r1laun.deaddecibel&referrer=utm_source%3Dinvite"

# Godot 4.7 registers @UsedByGodot methods in JNISingleton's Java method map.
# Object.has_method() alone only sees the engine's own methods.
static func plugin_with(method: StringName) -> Object:
	if not Engine.has_singleton("DeadDecibel"):
		return null
	var plugin := Engine.get_singleton("DeadDecibel")
	if plugin.has_method(method) or (plugin.has_method("has_java_method") and plugin.call("has_java_method", method)):
		return plugin
	return null


static func build_invite_message(code: String, address: String = "", lang: String = "en") -> String:
	var clean_code := code.strip_edges().to_upper()
	var invite_token := clean_code if address.strip_edges().is_empty() else address.strip_edges() + "#" + clean_code
	if lang == "ru":
		return "Заходи ко мне в кооп-хоррор Dead Decibel! Код комнаты: %s\nСкачать в Google Play: %s" % [invite_token, PLAY_STORE_INVITE_URL]
	return "Join my Dead Decibel co-op horror lobby! Room code: %s\nGet it on Google Play: %s" % [invite_token, PLAY_STORE_INVITE_URL]


static func share_text(title: String, text: String) -> bool:
	if OS.get_name() != "Android" or text.strip_edges().is_empty():
		return false
	var plugin := plugin_with(&"shareText")
	if plugin == null:
		return false
	return bool(plugin.call("shareText", title, text))


static func request_in_app_review() -> bool:
	if OS.get_name() != "Android":
		return false
	var plugin := plugin_with(&"requestInAppReview")
	if plugin == null:
		return false
	return bool(plugin.call("requestInAppReview"))
