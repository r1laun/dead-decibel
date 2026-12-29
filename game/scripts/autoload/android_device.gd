extends RefCounted

const PLAY_STORE_URL := "https://play.google.com/store/apps/details?id=com.r1laun.deaddecibel"
const PLAY_STORE_INVITE_URL := "https://play.google.com/store/apps/details?id=com.r1laun.deaddecibel&referrer=utm_source%3Dinvite"
const PLAY_STORE_RESULT_URL := "https://play.google.com/store/apps/details?id=com.r1laun.deaddecibel&referrer=utm_source%3Dresult"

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
	var body := ""
	match lang:
		"ru":
			body = "Заходи ко мне в кооп-хоррор Dead Decibel! Код комнаты: %s" % invite_token
		"ar":
			body = "انضم إلى فريقي في Dead Decibel! رمز الغرفة %s" % invite_token
		"id":
			body = "Gabung di lobi Dead Decibel milikku! Kode lobi %s" % invite_token
		"tr":
			body = "Dead Decibel korku lobime katil! Oda kodu: %s" % invite_token
		"es":
			body = "Unete a mi sala de terror cooperativo en Dead Decibel! Codigo: %s" % invite_token
		"pt":
			body = "Entre na minha sala de terror coop no Dead Decibel! Codigo: %s" % invite_token
		_:
			body = "Join my Dead Decibel co-op horror lobby! Room code: %s" % invite_token
	if OS.has_feature("web"):
		return body
	match lang:
		"ru":
			return "%s\nСкачать в Google Play: %s" % [body, PLAY_STORE_INVITE_URL]
		"ar":
			return "%s\nحمّل اللعبة من Google Play %s" % [body, PLAY_STORE_INVITE_URL]
		"id":
			return "%s\nUnduh di Google Play %s" % [body, PLAY_STORE_INVITE_URL]
		"tr":
			return "%s\nGoogle Play'den indir: %s" % [body, PLAY_STORE_INVITE_URL]
		"es":
			return "%s\nDescargalo en Google Play: %s" % [body, PLAY_STORE_INVITE_URL]
		"pt":
			return "%s\nBaixe no Google Play: %s" % [body, PLAY_STORE_INVITE_URL]
		_:
			return "%s\nGet it on Google Play: %s" % [body, PLAY_STORE_INVITE_URL]


static func build_result_share_message(victory: bool, elapsed_sec: float, peak_db: int, lang: String = "en") -> String:
	var mins := int(maxf(0.0, elapsed_sec)) / 60
	var secs := int(maxf(0.0, elapsed_sec)) % 60
	var t_str := "%02d:%02d" % [mins, secs]
	var db := clampi(peak_db, 18, 110)
	var body := ""
	if victory:
		match lang:
			"ru":
				body = "Выбрался из НИИ-07 в Dead Decibel за %s (пик шума: %d дБ)! Сможешь тише?" % [t_str, db]
			"ar":
				body = "هربت من NII-07 في Dead Decibel خلال %s بأعلى ضجيج %d ديسيبل! هل تستطيع الهرب بهدوء أكثر؟" % [t_str, db]
			"id":
				body = "Aku lolos dari NII-07 di Dead Decibel dalam %s (puncak suara %d dB)! Bisa lebih senyap?" % [t_str, db]
			"tr":
				body = "Dead Decibel'de NII-07'den %s surede kactim (en yuksek ses: %d dB)! Daha sessiz kacabilir misin?" % [t_str, db]
			"es":
				body = "Escape de NII-07 en Dead Decibel en %s (ruido maximo: %d dB)! Puedes hacerlo mas silencioso?" % [t_str, db]
			"pt":
				body = "Escapei do NII-07 no Dead Decibel em %s (pico de ruido: %d dB)! Consegue fazer menos barulho?" % [t_str, db]
			_:
				body = "Escaped NII-07 in Dead Decibel in %s (peak noise: %d dB)! Can you stay quieter?" % [t_str, db]
	else:
		match lang:
			"ru":
				body = "Слухач-07 услышал меня в Dead Decibel на %d дБ (продержался %s). Попробуй выжить!" % [db, t_str]
			"ar":
				body = "سمعني المستمع-07 في Dead Decibel عند %d ديسيبل. صمدت %s. هل تستطيع النجاة؟" % [db, t_str]
			"id":
				body = "Pendengar-07 mendengarku di Dead Decibel pada %d dB. Aku bertahan %s. Bisakah kamu lolos?" % [db, t_str]
			"tr":
				body = "Dinleyici-07 beni Dead Decibel'de %d dB seste yakaladi (%s). Hayatta kalabilir misin?" % [db, t_str]
			"es":
				body = "Oyente-07 me atrapo en Dead Decibel a %d dB (aguante %s). Podras sobrevivir?" % [db, t_str]
			"pt":
				body = "Ouvinte-07 me ouviu no Dead Decibel a %d dB (sobrevivi %s). Consegue escapar?" % [db, t_str]
			_:
				body = "Listener-07 heard me in Dead Decibel at %d dB (lasted %s). Try to survive!" % [db, t_str]
	if OS.has_feature("web"):
		return body
	return "%s\n%s" % [body, PLAY_STORE_RESULT_URL]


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


static func open_store_review() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return false
	return OS.shell_open(PLAY_STORE_URL) == OK
