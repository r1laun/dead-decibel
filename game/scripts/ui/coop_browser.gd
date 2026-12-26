extends PanelContainer

signal closed
signal launch

const PAPER := Color("ede4d0")
const DIM := Color("a6b5aa")
const RULE := Color("39433d")
const AMBER := Color("ffab78")
const GREEN := Color("9bd0ae")
const LOCAL := 0
const WIFI := 1
const ONLINE := 2
const DEFAULT_INTERNET_SERVER := "wss://dead-decibel-relay.nuraly2907.workers.dev"
const AndroidDevice := preload("res://scripts/autoload/android_device.gd")

var hud
var mode := LOCAL
var mobile := OS.has_feature("mobile")
var target := ""
var marker := ""
var waiting := false
var busy_until := 0
var udp: PacketPeerUDP
var nearby := {}
var poll_at := 0
var next_check := 0
var last_list := ""
var tabs: Array[Button] = []
var heading: Label
var count_label: Label
var hint: Label
var refresh: Button
var rows: VBoxContainer
var radar: Control
var empty: Label
var _quick_start_btn: Button
var _auto_launch_on_join := false
var controls: VBoxContainer
var _mic_button: Button
var _speaking_until := {}
var nick: LineEdit
var invite: LineEdit
var listed := true
var action_buttons: Array[Button] = []

# Pre-entry Co-op Name Gate (assigns funny English Adjective + Noun if left blank)
var _browser_view: VBoxContainer
var _name_gate: VBoxContainer
var _gate_title_lbl: Label
var _gate_sub_lbl: Label
var _gate_input: LineEdit
var _gate_preview_lbl: Label
var _gate_reroll_btn: Button
var _gate_enter_btn: Button
var _gate_suggested_name: String = ""


func tx(ru: String, en: String) -> String:
	return ru if Loc.current_lang == "ru" else en


func stack(parent: Control, gap := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v


func label(parent: Control, caption: String, color := DIM, sz := 14) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_override("font", hud._font_mono_bold)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func button(parent: Control, caption: String, cb: Callable, hot := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 44
	b.add_theme_font_override("font", hud._font_sans_bold)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", hud._make_box(Color("913b27") if hot else Color("18201e"), Color("d26443") if hot else RULE, 2, 12, 6))
	for state in ["hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, hud._make_box(Color("a4452c") if hot else Color("33342b"), AMBER, 2, 12, 6))
	b.add_theme_stylebox_override("disabled", hud._make_box(Color("111714"), RULE, 2, 12, 6))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func field(caption: String, limit: int) -> LineEdit:
	label(controls, caption)
	var f := LineEdit.new()
	f.max_length = limit
	f.custom_minimum_size.y = 42
	f.add_theme_font_override("font", hud._font_mono)
	f.add_theme_font_size_override("font_size", 15)
	f.add_theme_color_override("font_color", PAPER)
	f.add_theme_color_override("font_placeholder_color", DIM)
	f.add_theme_stylebox_override("normal", hud._make_box(Color("090e0e"), RULE, 2, 12, 6))
	f.add_theme_stylebox_override("focus", hud._make_box(Color.TRANSPARENT, AMBER, 2, 12, 6))
	controls.add_child(f)
	return f


func setup(owner_hud) -> void:
	hud = owner_hud
	var dev_local := (not mobile) and OS.get_environment("ECHO7_OPEN_COOP") == "local"
	mode = LOCAL if dev_local else ONLINE
	add_theme_stylebox_override("panel", hud._make_box(Color("0d1312fa"), RULE, 2, 25, 22))
	var root := stack(self, 15)
	heading = hud._make_drawer_header(root, func(): closed.emit())

	# Pre-entry Co-op Name Gate (shown when player hasn't chosen a callsign yet)
	_name_gate = stack(root, 14)
	_name_gate.size_flags_vertical = SIZE_EXPAND_FILL
	_name_gate.alignment = BoxContainer.ALIGNMENT_CENTER
	_name_gate.visible = false

	var gate_card := PanelContainer.new()
	gate_card.custom_minimum_size = Vector2(460, 0)
	gate_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gate_card.add_theme_stylebox_override("panel", hud._make_box(Color("121a18"), RULE, 3, 24, 22, 1))
	_name_gate.add_child(gate_card)

	var gv := stack(gate_card, 12)
	_gate_title_lbl = label(gv, "", PAPER, 20)
	_gate_sub_lbl = label(gv, "", DIM, 14)
	_gate_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_gate_input = LineEdit.new()
	_gate_input.max_length = 16
	_gate_input.custom_minimum_size.y = 46
	_gate_input.add_theme_font_override("font", hud._font_mono_bold)
	_gate_input.add_theme_font_size_override("font_size", 17)
	_gate_input.add_theme_color_override("font_color", PAPER)
	_gate_input.add_theme_color_override("font_placeholder_color", AMBER)
	_gate_input.add_theme_stylebox_override("normal", hud._make_box(Color("090e0e"), RULE, 2, 14, 8))
	_gate_input.add_theme_stylebox_override("focus", hud._make_box(Color("090e0e"), AMBER, 2, 14, 8))
	_gate_input.text_submitted.connect(func(_s): confirm_name_gate(_gate_input.text))
	gv.add_child(_gate_input)

	_gate_preview_lbl = label(gv, "", GREEN, 13)
	_gate_preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var gate_btns := HBoxContainer.new()
	gate_btns.add_theme_constant_override("separation", 12)
	gv.add_child(gate_btns)
	_gate_reroll_btn = button(gate_btns, "", _reroll_gate_name)
	_gate_reroll_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	_gate_enter_btn = button(gate_btns, "", func(): confirm_name_gate(_gate_input.text), true)
	_gate_enter_btn.size_flags_horizontal = SIZE_EXPAND_FILL

	# Main Co-op Browser View
	_browser_view = stack(root, 15)
	_browser_view.size_flags_vertical = SIZE_EXPAND_FILL

	var bar := HBoxContainer.new()
	_browser_view.add_child(bar)
	for i in 3:
		var tab := button(bar, "", select.bind(i))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.visible = (i == ONLINE) or (not OS.has_feature("web") and ((i != LOCAL) or dev_local))
		tabs.append(tab)
	bar.move_child(tabs[ONLINE], 0)
	bar.move_child(tabs[WIFI], 1)
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	_browser_view.add_child(body)
	var left := stack(body)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	left.add_child(top)
	count_label = label(top, "", GREEN)
	count_label.size_flags_horizontal = SIZE_EXPAND_FILL
	refresh = button(top, "", scan)
	refresh.custom_minimum_size.y = 32
	refresh.add_theme_font_size_override("font_size", 13)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	rows = stack(scroll, 6)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	radar = Control.new()
	radar.custom_minimum_size.y = 180
	radar.draw.connect(draw_scope)
	rows.add_child(radar)
	empty = label(rows, "", DIM, 15)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quick_start_btn = button(rows, "", quick_start_public, true)
	_quick_start_btn.custom_minimum_size.y = 48
	_quick_start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_quick_start_btn.visible = false
	var divider := ColorRect.new()
	divider.color = RULE
	divider.custom_minimum_size.x = 1
	body.add_child(divider)
	controls = stack(body, 12)
	controls.custom_minimum_size.x = 316
	hint = label(_browser_view, "", DIM, 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 40
	NetRelay.open_lobbies_received.connect(show_rooms)
	NetRelay.room_joined.connect(func(_code, _host):
		busy_until = 0
		close_udp()
		var auto_go := _auto_launch_on_join
		_auto_launch_on_join = false
		refresh_texts()
		if auto_go and NetRelay.is_host:
			launch.emit()
	)
	NetRelay.peer_voice_received.connect(func(pid, _pcm, level):
		if is_visible_in_tree() and level > 0.0:
			_speaking_until[pid] = Time.get_ticks_msec() + 450
	)
	NetRelay.peer_removed.connect(func(pid): _speaking_until.erase(pid))
	NetRelay.room_left.connect(func(_reason):
		_speaking_until.clear()
		stop_host()
		target = default_server()
		refresh_texts()
	)
	NetRelay.host_migrated.connect(func(_pid, _name): refresh_texts())
	NetRelay.relay_error.connect(failed)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			close_udp()
			if NetRelay.room_code.is_empty() and busy_until:
				cancel()
	)


func draw_scope() -> void:
	var c := radar.size * 0.5
	for r in [22, 45, 68]:
		radar.draw_arc(c, r, 0, TAU, 96, RULE, 1.0, true)
	for v in [Vector2.RIGHT, Vector2.DOWN]:
		radar.draw_line(c - v * 76, c + v * 76, RULE)
	var a := Time.get_ticks_msec() * 0.0016
	for i in 42:
		radar.draw_line(c, c + Vector2.from_angle(a - i * 0.018) * 68, Color(GREEN, 0.17 - i * 0.004), 1.2)
	radar.draw_line(c, c + Vector2.from_angle(a) * 68, GREEN, 1.4, true)
	radar.draw_circle(c, 3, AMBER)


func _reroll_gate_name() -> void:
	_gate_suggested_name = SaveState.generate_funny_callsign()
	if _gate_input != null:
		_gate_input.placeholder_text = _gate_suggested_name
	_refresh_gate_texts()


func _refresh_gate_texts() -> void:
	if _name_gate == null:
		return
	if _gate_suggested_name.is_empty():
		_gate_suggested_name = SaveState.generate_funny_callsign()
	_gate_title_lbl.text = Loc.t("COOP_NAME_GATE_TITLE")
	_gate_sub_lbl.text = Loc.t("COOP_NAME_GATE_SUB")
	_gate_input.placeholder_text = _gate_suggested_name
	_gate_preview_lbl.text = tx("Имя по умолчанию: ", "Default name: ") + _gate_suggested_name
	_gate_reroll_btn.text = Loc.t("COOP_NAME_GATE_REROLL")
	_gate_enter_btn.text = Loc.t("COOP_NAME_GATE_ENTER")


func confirm_name_gate(raw_name: String = "") -> String:
	var chosen := raw_name.strip_edges().left(16)
	if chosen.is_empty():
		if _gate_suggested_name.is_empty():
			_gate_suggested_name = SaveState.generate_funny_callsign()
		chosen = _gate_suggested_name
	SaveState.callsign = chosen
	SaveState.callsign_set = true
	SaveState.save_profile()
	if _name_gate != null:
		_name_gate.visible = false
	if _browser_view != null:
		_browser_view.visible = true
	if target.is_empty():
		target = default_server()
	refresh_texts()
	scan()
	return chosen


func open_browser() -> void:
	if NetRelay.room_code.is_empty() and not busy_until:
		if not SaveState.has_custom_callsign():
			_gate_suggested_name = SaveState.generate_funny_callsign()
			if _gate_input != null:
				_gate_input.text = ""
			_refresh_gate_texts()
			if _name_gate != null:
				_name_gate.visible = true
			if _browser_view != null:
				_browser_view.visible = false
			heading.text = tx("Кооператив", "Co-op")
			return
		if _name_gate != null:
			_name_gate.visible = false
		if _browser_view != null:
			_browser_view.visible = true
		if target.is_empty():
			target = default_server()
		refresh_texts()
		scan()


func default_server() -> String:
	if mode == LOCAL:
		return SaveState.relay_url if SaveState.relay_url.begins_with("ws://127.0.0.1:") else "ws://127.0.0.1:8787"
	if mode == ONLINE:
		var shared := OS.get_environment("ECHO7_INTERNET_SERVER").strip_edges()
		if shared.is_empty():
			shared = SaveState.relay_url
		if shared.begins_with("wss://") and not (shared == SaveState.relay_url and shared.ends_with(".trycloudflare.com")):
			return shared
		return DEFAULT_INTERNET_SERVER
	return ""


func select(i: int) -> void:
	if not NetRelay.room_code.is_empty():
		return
	cancel()
	close_udp()
	mode = i
	target = default_server()
	open_browser()


func cancel() -> void:
	_auto_launch_on_join = false
	stop_host()
	NetRelay.start_solo_mode()
	busy_until = 0


func refresh_texts() -> void:
	var joined := not NetRelay.room_code.is_empty()
	heading.text = tx("Кооператив", "Co-op")
	_refresh_gate_texts()
	if joined and _name_gate != null and _name_gate.visible:
		_name_gate.visible = false
		if _browser_view != null:
			_browser_view.visible = true
	refresh.text = tx("Обновить", "Refresh")
	refresh.visible = not joined
	var names := [tx("127.0.0.1", "127.0.0.1"), tx("Локально (Wi-Fi)", "Local (Wi-Fi)"), tx("Онлайн", "Online")]
	for i in 3:
		tabs[i].text = names[i]
		tabs[i].disabled = joined
		var col := AMBER if i == mode else DIM
		tabs[i].add_theme_color_override("font_color", col)
		tabs[i].add_theme_color_override("font_disabled_color", col)
		var style = hud._make_box(Color("33231d") if i == mode else Color("111816"), col if i == mode else RULE, 2, 10, 6)
		for state in ["normal", "disabled"]:
			tabs[i].add_theme_stylebox_override(state, style)
	_mic_button = null
	for child in controls.get_children():
		controls.remove_child(child)
		child.queue_free()
	action_buttons.clear()
	last_list = ""
	if joined:
		var use_short_code := (mode == LOCAL) or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)
		label(controls, tx("КОД ЛОББИ", "LOBBY CODE"))
		label(controls, NetRelay.room_code, AMBER, 42)
		if not use_short_code and not target.is_empty():
			var addr_lbl := label(controls, target + "#" + NetRelay.room_code, GREEN, 12)
			addr_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		var share_btn := button(controls, tx("Пригласить друзей", "Invite friends"), share_invite)
		share_btn.add_theme_color_override("font_color", GREEN)
		share_btn.add_theme_stylebox_override("normal", hud._make_box(Color("16261f"), GREEN, 2, 12, 6))
		button(controls, tx("Скопировать код", "Copy code") if use_short_code else tx("Скопировать приглашение", "Copy invite"), copy_invite)
		_mic_button = button(controls, "", func():
			if SaveState.mic_mode != SaveState.MIC_PTT or AcousticBus.mic_permission_denied:
				AcousticBus.toggle_quick_mic()
				refresh_mic()
		)
		_mic_button.draw.connect(func():
			if is_instance_valid(_mic_button) and AcousticBus.mic_available:
				_mic_button.draw_rect(Rect2(10, _mic_button.size.y - 6, (_mic_button.size.x - 20) * AcousticBus.mic_level, 3), GREEN)
		)
		_mic_button.button_down.connect(func():
			if SaveState.mic_mode == SaveState.MIC_PTT:
				AcousticBus.ptt_held = true
		)
		_mic_button.button_up.connect(func(): AcousticBus.ptt_held = false)
		_mic_button.hidden.connect(func(): AcousticBus.ptt_held = false)
		refresh_mic()
		if NetRelay.is_host:
			button(controls, tx("Начать вылазку", "Start match"), func(): launch.emit(), true)
		button(controls, tx("Покинуть лобби", "Leave lobby"), leave)
		if NetRelay.is_host:
			if mode == ONLINE and target == DEFAULT_INTERNET_SERVER:
				hint.text = tx("Отправьте 4-буквенный код друзьям — или они увидят открытое лобби слева.", "Share the 4-letter code with friends — or they can pick your public lobby on the left.")
			elif mode == WIFI:
				hint.text = tx("Друзья в той же сети Wi-Fi увидят лобби слева или могут вставить приглашение.", "Friends on the same Wi-Fi will see your lobby on the left or can paste the invite.")
			else:
				hint.text = tx("Отправьте приглашение друзьям.", "Send the invitation to friends.")
		else:
			hint.text = tx("Ждём, когда ведущий начнёт игру.", "Waiting for the host to start.")
		show_team()
		return
	nick = field(tx("ПОЗЫВНОЙ", "CALLSIGN"), 16)
	nick.text = SaveState.callsign
	nick.text_changed.connect(func(value: String):
		var clean := value.strip_edges().left(16)
		if not clean.is_empty():
			SaveState.callsign = clean
			SaveState.callsign_set = true
	)
	nick.focus_exited.connect(func():
		if nick.text.strip_edges().is_empty():
			SaveState.callsign = SaveState.generate_funny_callsign()
			SaveState.callsign_set = true
			nick.text = SaveState.callsign
		SaveState.save_profile()
	)
	var prompt := tx("КОД ЛОББИ", "LOBBY CODE")
	if mode == WIFI:
		prompt = tx("ПРИГЛАШЕНИЕ", "INVITE")
	elif mode == ONLINE:
		prompt = tx("КОД ЛОББИ ИЛИ СЕРВЕР", "LOBBY CODE OR SERVER")
	invite = field(prompt, 4 if mode == LOCAL else 512)
	if mode == LOCAL:
		invite.placeholder_text = "ABCD"
	elif mode == ONLINE and target == DEFAULT_INTERNET_SERVER:
		invite.placeholder_text = tx("ABCD или wss://…", "ABCD or wss://…")
	else:
		invite.placeholder_text = tx("Вставьте приглашение", "Paste an invitation")
	invite.text_submitted.connect(func(_s): enter())
	action_buttons.append(button(controls, tx("Войти", "Join"), enter))
	if mobile and mode == ONLINE and target.is_empty():
		var help := label(controls, tx("Вставьте приглашение ведущего (wss://…#КОД) или адрес WSS-сервера, чтобы создать комнату.", "Paste a host’s invite (wss://…#CODE) or a WSS server address to create a room."), GREEN)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.text = tx("Для игры рядом без сервера переключитесь на «Локально (Wi-Fi)».", "To play together without a server, switch to Local (Wi-Fi).")
		show_rooms([])
		return
	var privacy := button(controls, "", toggle_public)
	privacy.name = "Privacy"
	set_privacy()
	action_buttons.append(privacy)
	action_buttons.append(button(controls, tx("Создать лобби", "Create lobby"), create, true))
	match mode:
		LOCAL: hint.text = tx("Два окна на одном компьютере. Во втором окне выберите лобби слева.", "Two windows on one computer. Select a lobby in the second window.")
		WIFI: hint.text = tx("Создайте лобби или выберите комнату слева. Работает между телефонами и ПК в одной сети Wi-Fi / точке доступа.", "Create a lobby or choose one on the left. Works between phones and PCs on the same Wi-Fi or hotspot.")
		ONLINE: hint.text = tx("Онлайн-сервер подключён. Создайте лобби, выберите открытую комнату слева или введите 4-буквенный код друга.", "Online server ready. Create a lobby, pick an open room on the left, or enter a friend's 4-letter code.")
	show_rooms([])


func toggle_public() -> void:
	listed = not listed
	set_privacy()


func set_privacy() -> void:
	var b := controls.get_node("Privacy") as Button
	b.text = tx("Доступ   /   Открытое", "Access   /   Public") if listed else tx("Доступ   /   По коду", "Access   /   By code")
	b.add_theme_color_override("font_color", GREEN if listed else AMBER)


func refresh_mic() -> void:
	if not is_instance_valid(_mic_button):
		return
	var caption: String = hud.mic_status_text()
	if SaveState.mic_mode == SaveState.MIC_AUTO and AcousticBus.mic_available:
		caption = tx("Вкл ●", "On ●")
	_mic_button.text = "%s: %s" % [Loc.t("SET_MIC"), caption]
	_mic_button.add_theme_font_size_override("font_size", 13 if caption.length() > 20 else 16)
	_mic_button.add_theme_color_override("font_color", GREEN if AcousticBus.mic_available else AMBER)


func show_team() -> void:
	var members := [{"host":SaveState.callsign, "code":tx("ВЫ", "YOU")}]
	var now := Time.get_ticks_msec()
	for pid in NetRelay.peers:
		var speaking := int(_speaking_until.get(pid, 0)) > now
		members.append({"host":NetRelay.peers[pid].get("callsign", "?"), "code":")))" if speaking else ""})
	show_rooms(members, true)


func show_rooms(items: Array, team := false) -> void:
	if team != (not NetRelay.room_code.is_empty()):
		return
	var key := str(items)
	if last_list == key:
		return
	last_list = key
	for child in rows.get_children().slice(3):
		rows.remove_child(child)
		child.queue_free()
	count_label.text = (tx("ОТРЯД", "SQUAD") + "    %d / 4" if team else tx("ОТКРЫТЫЕ ЛОББИ", "OPEN LOBBIES") + "    %02d") % items.size()
	radar.visible = items.is_empty()
	empty.visible = radar.visible
	var can_quick_start := items.is_empty() and (not team) and mode == ONLINE and (not target.is_empty())
	if can_quick_start:
		empty.text = tx("Открытых лобби пока нет.\nНачните открытый матч сразу, игроки смогут зайти по ходу игры.", "No open lobbies yet.\nStart a public match now, players can join mid-game.")
		_quick_start_btn.text = tx("Быстрый старт (открытый матч)", "Quick Start (Public Match)")
	else:
		empty.text = tx("Открытых лобби пока нет", "No open lobbies yet")
	_quick_start_btn.visible = can_quick_start
	if mode == ONLINE and target.is_empty():
		empty.text = tx("Сервер не выбран", "No server selected")
	for entry in items.slice(0, 100):
		if not entry is Dictionary:
			continue
		var code := str(entry.get("code", "")).left(4)
		var addr := str(entry.get("address", target)) if mode == WIFI else target
		var row := button(rows, "", join.bind(addr, code))
		row.custom_minimum_size.y = 60
		row.disabled = team
		var strip := HBoxContainer.new()
		strip.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(strip)
		strip.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 15)
		label(strip, code, AMBER, 16)
		strip.add_theme_constant_override("separation", 15)
		var who := label(strip, str(entry.get("host", "?")).left(14), PAPER, 16)
		who.size_flags_horizontal = SIZE_EXPAND_FILL
		who.clip_text = true
		if not team:
			label(strip, "%d/4   >" % int(entry.get("count", 1)), GREEN, 15)


func quick_start_public() -> void:
	if busy_until or not NetRelay.room_code.is_empty():
		return
	listed = true
	if controls != null and controls.has_node("Privacy"):
		set_privacy()
	_auto_launch_on_join = true
	create()


func share_invite() -> void:
	if NetRelay.room_code.is_empty():
		return
	var use_short_code := (mode == LOCAL) or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)
	var msg := AndroidDevice.build_invite_message(NetRelay.room_code, "" if use_short_code else target, Loc.current_lang)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(msg)
	var opened := AndroidDevice.share_text(tx("Пригласить в Dead Decibel", "Invite to Dead Decibel"), msg)
	if opened:
		hint.text = tx("Выберите мессенджер, чтобы отправить код и ссылку на игру.", "Pick an app to send the room code and Play Store link.")
	elif OS.has_feature("web"):
		hint.text = tx("Код комнаты скопирован. Отправьте другу.", "Room code copied. Send it to a friend.")
	else:
		hint.text = tx("Приглашение с кодом и ссылкой скопировано. Отправьте другу.", "Invite with code and Play Store link copied. Send it to a friend.")


func copy_invite() -> void:
	var use_short_code := (mode == LOCAL) or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)
	NetRelay.copy_invite_to_clipboard("" if use_short_code else target)
	hint.text = tx("Код лобби скопирован. Отправьте его другу.", "Lobby code copied. Share it with a friend.") if use_short_code else tx("Приглашение скопировано. Другу нужно вставить его на той же вкладке.", "Invite copied. Paste it on the same tab to join.")


func leave() -> void:
	cancel()
	open_browser()


func valid_address(addr: String) -> bool:
	if mode == LOCAL:
		return addr == default_server()
	if mode == ONLINE:
		if addr.contains("@"):
			return false
		if addr.begins_with("wss://"):
			return true
		if addr.begins_with("ws://") and addr.count(":") == 2 and addr.get_slice(":", 2).is_valid_int():
			return true
		return false
	var ip := addr.trim_prefix("ws://").get_slice(":", 0)
	if not addr.begins_with("ws://") or addr.contains("@") or addr.count(":") != 2 or not addr.get_slice(":", 2).is_valid_int() or not ip.is_valid_ip_address():
		return false
	if ip.begins_with("192.168.") or ip.begins_with("10."):
		return true
	if ip.begins_with("172."):
		return int(ip.get_slice(".", 1)) in range(16, 32)
	if ip.begins_with("100."):
		return int(ip.get_slice(".", 1)) in range(64, 128)
	return false


func parse_invite(raw: String) -> Dictionary:
	var val := raw.strip_edges()
	if mode == LOCAL or not val.contains("."):
		return {"address":target, "code":val}
	var parts := val.split("#", true, 1)
	var default_scheme := "wss://" if mode == ONLINE else "ws://"
	return {
		"address":NetRelay.normalize_relay_url(parts[0], default_scheme),
		"code":parts[1].strip_edges() if parts.size() == 2 else ""
	}


func enter() -> void:
	if busy_until:
		return
	var raw := invite.text.strip_edges()
	var info := parse_invite(raw)
	if mode == WIFI and info.address.begins_with("wss://"):
		mode = ONLINE
		close_udp()
		refresh_texts()
	if mode == ONLINE and info.code.is_empty() and valid_address(info.address):
		target = info.address
		invite.clear()
		if mobile:
			refresh_texts()
		last_list = ""
		show_rooms([])
		scan()
		return
	join(info.address, info.code)


func join(addr: String, code: String) -> void:
	if busy_until or not NetRelay.room_code.is_empty():
		return
	if not valid_address(addr) or code.length() != 4:
		failed("ADDRESS")
		return
	var changed := target != addr
	target = addr
	if mode == ONLINE and changed:
		last_list = ""
		show_rooms([])
	begin_action()
	NetRelay.session_url = target
	NetRelay.join_room(code)


func begin_action() -> void:
	busy_until = Time.get_ticks_msec() + 15000
	for b in action_buttons:
		b.disabled = true
	hint.text = tx("Подключение…", "Connecting…")


func create() -> void:
	if busy_until:
		return
	begin_action()
	if mode == WIFI:
		var info := NetRelay.start_embedded_host(true, "0.0.0.0", 8787, true)
		if not bool(info.get("ok", false)):
			failed(str(info.get("error", "wifi")))
			return
		target = str(info["address"])
		NetRelay.session_url = str(info["local"])
		NetRelay.create_room(listed)
		return
	if mode == LOCAL:
		if not NetRelay.connected_to_relay:
			var local_port := 8787
			if target.count(":") == 2 and target.get_slice(":", 2).is_valid_int():
				local_port = int(target.get_slice(":", 2))
			# Start an in-process local relay if no external relay is already occupying the port.
			NetRelay.start_embedded_host(false, "127.0.0.1", local_port, false)
		NetRelay.session_url = target
		NetRelay.create_room(listed)
		return
	if mode == ONLINE and not target.is_empty():
		NetRelay.session_url = target
		NetRelay.create_room(listed)
		return
	var script := ProjectSettings.globalize_path("res://").path_join("../relay/host.mjs").simplify_path()
	if not FileAccess.file_exists(script):
		failed("HELPER")
		return
	var pid := str(OS.get_process_id())
	marker = ProjectSettings.globalize_path("user://relay-%s-%d.json" % [pid, Time.get_ticks_usec()])
	var f := FileAccess.open(marker, FileAccess.WRITE)
	if not f:
		failed("HELPER")
		return
	f.store_string("{}")
	f.close()
	var path := OS.get_environment("PATH") + ":" + OS.get_environment("HOME") + "/.local/bin:/opt/homebrew/bin:/usr/local/bin"
	if OS.create_process("/usr/bin/env", ["PATH=" + path, "node", script, "wifi" if mode == WIFI else "internet", marker, pid]) < 0:
		failed("HELPER")
		return
	waiting = true
	busy_until = Time.get_ticks_msec() + (100000 if mode == ONLINE else 6000)
	hint.text = tx("Запускаем сервер… Закройте панель для отмены.", "Starting server… Close this panel to cancel.")


func check_host() -> void:
	var state = JSON.parse_string(FileAccess.get_file_as_string(marker))
	if not state is Dictionary:
		return
	if state.has("error"):
		failed(str(state.error))
	elif waiting and state.has("address"):
		waiting = false
		target = state.address
		NetRelay.session_url = state.local
		begin_action()
		NetRelay.create_room(listed)


func stop_host() -> void:
	waiting = false
	NetRelay.stop_embedded_host()
	if not marker.is_empty():
		DirAccess.remove_absolute(marker)
		marker = ""
		target = ""


func _set_android_multicast(active: bool) -> void:
	if OS.get_name() == "Android":
		var plugin := preload("res://scripts/autoload/android_device.gd").plugin_with(&"listenForRooms")
		if plugin != null:
			plugin.call("listenForRooms", active)


func failed(reason: String) -> void:
	if busy_until:
		cancel()
	for b in action_buttons:
		b.disabled = false
	match reason:
		"ROOM_NOT_FOUND": hint.text = tx("Лобби не найдено. Проверьте код.", "Lobby not found. Check the code.")
		"ROOM_FULL": hint.text = tx("В лобби нет мест.", "Lobby full.")
		"ADDRESS": hint.text = tx("Введите код из 4 символов.", "Enter a 4-character code.") if (mode == LOCAL or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)) else tx("Вставьте полное приглашение с адресом и кодом.", "Paste the full invite including the address and code.")
		"wifi": hint.text = tx("Подключитесь к общей сети Wi-Fi или включите точку доступа.", "Connect to a shared Wi-Fi network or enable a hotspot.")
		"port": hint.text = tx("Не удалось открыть локальный порт для лобби.", "Could not open a local port for the lobby.")
		"cloudflared", "tunnel": hint.text = tx("Нет связи с Cloudflare. Проверьте интернет и установку cloudflared.", "Check your connection and cloudflared installation.")
		"HELPER": hint.text = tx("Для запуска сервера нужен Node.js и папка relay.", "Hosting requires Node.js and the relay folder.")
		_: hint.text = tx("Сервер недоступен. Проверьте адрес или запустите игру через Играть.command.", "Server unavailable. Check the address or use the game launcher.")


func scan() -> void:
	if busy_until or not NetRelay.room_code.is_empty():
		return
	poll_at = Time.get_ticks_msec() + 3500
	if mode == WIFI:
		if udp == null:
			_set_android_multicast(true)
			udp = PacketPeerUDP.new()
			if udp.bind(37877, "0.0.0.0") != OK:
				udp = null
				_set_android_multicast(false)
				hint.text = tx("Автопоиск недоступен. Вставьте приглашение.", "Discovery unavailable. Paste an invite.")
	elif not target.is_empty():
		NetRelay.session_url = target
		if mode == ONLINE and not NetRelay.connected_to_relay:
			hint.text = tx("Сервер  ·  ", "Server  ·  ") + target
		NetRelay.request_open_lobbies()


func close_udp() -> void:
	_set_android_multicast(false)
	if udp:
		udp.close()
		udp = null
	nearby.clear()


func beacon_address(ip: String, port: Variant) -> String:
	# JSON.parse_string returns floats even when Node sends an integer.
	if typeof(port) not in [TYPE_FLOAT, TYPE_INT] or port < 1 or port > 65535 or int(port) != port:
		return ""
	var addr := "ws://%s:%d" % [ip, int(port)]
	return addr if valid_address(addr) else ""


func discover(now: int) -> void:
	for i in mini(udp.get_available_packet_count(), 32):
		var packet := udp.get_packet()
		if packet.size() > 512:
			continue
		var msg = JSON.parse_string(packet.get_string_from_utf8())
		if not msg is Dictionary or msg.get("app") != "DD07":
			continue
		var addr := beacon_address(udp.get_packet_ip(), msg.get("port"))
		var code := str(msg.get("code", ""))
		if addr.is_empty() or code.length() != 4:
			continue
		var key := addr + "#" + code
		if nearby.size() < 100 or nearby.has(key):
			var data := {"address":addr, "code":code, "host":str(msg.get("host", "?")), "count":int(str(msg.get("count", 1)))}
			nearby[key] = {"expires":now + 5000, "data":data}
	var items := []
	for key in nearby.keys():
		if nearby[key].expires < now:
			nearby.erase(key)
		else:
			items.append(nearby[key].data)
	show_rooms(items)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _name_gate != null and _name_gate.visible:
		return
	var now := Time.get_ticks_msec()
	if busy_until and now > busy_until:
		failed(("tunnel" if mode == ONLINE else "HELPER") if waiting else "TIMEOUT")
	elif waiting:
		if now >= next_check:
			if mode == ONLINE:
				var elapsed := 100 - ceili((busy_until - now) / 1000.0)
				hint.text = tx("Запускаем сервер  ·  %d с из 100. Закройте панель для отмены.", "Starting server  ·  %d of 100 s. Close this panel to cancel.") % elapsed
			next_check = now + 250
			check_host()
	elif not NetRelay.room_code.is_empty():
		if is_instance_valid(_mic_button) and AcousticBus.mic_available:
			_mic_button.queue_redraw()
		show_team()
	elif not busy_until:
		if radar.visible:
			radar.queue_redraw()
		if udp:
			discover(now)
		if now >= poll_at and NetRelay.connected_to_relay and mode != WIFI:
			scan()


func _exit_tree() -> void:
	close_udp()
	stop_host()
