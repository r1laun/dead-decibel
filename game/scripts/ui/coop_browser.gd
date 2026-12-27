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
var _lobby_area: VBoxContainer
var _suit_btn: Button
var _mic_button: Button
var _mic_down_ms := 0
var _code_button: Button
var _code_caption: Label
var _invite_button: Button
var _launch_button: Button
var _waiting_label: Label
var _notice: Label
var _notice_timer: Timer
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
	l.add_theme_font_size_override("font_size", sz + 3 if sz < 22 else sz)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func button(parent: Control, caption: String, cb: Callable, hot := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 52
	b.add_theme_font_override("font", hud._font_sans_bold)
	b.add_theme_font_size_override("font_size", 19)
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
	f.add_theme_font_size_override("font_size", 19)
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
	var root := stack(self, 10)
	_mic_button = _make_voice_toggle()
	heading = hud._make_drawer_header(root, close_browser, _mic_button)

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
	_build_briefing_controls(root)
	controls = stack(body, 9)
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
		_sync_overlay()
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
	if not NetRelay.room_code.is_empty():
		refresh_texts()
		return
	if not busy_until:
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
	if joined:
		_name_gate.hide()
	_lobby_area.visible = joined
	_mic_button.visible = joined
	_browser_view.visible = not joined and not _name_gate.visible
	_sync_overlay()
	if joined:
		grow_vertical = GROW_DIRECTION_BOTH
		hud._anchor_box(self,0,.5,0,.5,28,0,422,0)
		_code_button.text = NetRelay.room_code
		_code_button.tooltip_text = Loc.t("COOP_COPY_CODE") if _short_code() else Loc.t("COPY_ROOM_INVITE")
		_code_caption.text = Loc.t("ROOM_CODE")
		_invite_button.text = Loc.t("INVITE_FRIENDS")
		_launch_button.text = Loc.t("BEGIN_MISSION")
		_launch_button.visible = NetRelay.is_host
		_waiting_label.text = Loc.t("BRIEFING_WAIT")
		_waiting_label.visible = not NetRelay.is_host
		_update_suit()
		refresh_mic()
		show_team()
		return
	grow_vertical = GROW_DIRECTION_END
	hud._anchor_box(self,0,0,0,0,394,28,1248,692)
	refresh.text = tx("Обновить", "Refresh")
	refresh.visible = true
	var names := [tx("127.0.0.1", "127.0.0.1"), tx("Локально (Wi-Fi)", "Local (Wi-Fi)"), tx("Онлайн", "Online")]
	for i in 3:
		tabs[i].text = names[i]
		tabs[i].disabled = false
		var col := AMBER if i == mode else DIM
		tabs[i].add_theme_color_override("font_color", col)
		tabs[i].add_theme_color_override("font_disabled_color", col)
		var style = hud._make_box(Color("33231d") if i == mode else Color("111816"), col if i == mode else RULE, 2, 10, 6)
		for state in ["normal", "disabled"]:
			tabs[i].add_theme_stylebox_override(state, style)
	for child in controls.get_children():
		controls.remove_child(child)
		child.queue_free()
	action_buttons.clear()
	last_list = ""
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


func _make_voice_toggle() -> Button:
	var mic := Button.new()
	mic.name = "LobbyMic"
	mic.custom_minimum_size = Vector2(52,48)
	mic.expand_icon = true
	mic.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mic.add_theme_stylebox_override("normal",hud._make_box(Color("101916"),RULE,1,5,4))
	for state in ["hover","focus","pressed"]:
		mic.add_theme_stylebox_override(state,hud._make_box(Color("1e3028"),GREEN,1,5,4))
	mic.pressed.connect(func():
		if SaveState.mic_mode != SaveState.MIC_PTT or AcousticBus.mic_permission_denied:
			AcousticBus.toggle_quick_mic()
			refresh_mic()
		elif Time.get_ticks_msec() - _mic_down_ms < 240:
			_show_notice(Loc.t("HOLD_FOR_VOICE"))
	)
	mic.button_down.connect(func():
		_mic_down_ms = Time.get_ticks_msec()
		if SaveState.mic_mode == SaveState.MIC_PTT:
			AcousticBus.ptt_held = true
	)
	mic.button_up.connect(func(): AcousticBus.ptt_held = false)
	mic.hidden.connect(func(): AcousticBus.ptt_held = false)
	mic.draw.connect(func():
		if AcousticBus.mic_available:
			mic.draw_rect(Rect2(6,mic.size.y-5,(mic.size.x-12)*AcousticBus.mic_level,3),GREEN)
	)
	return mic


func refresh_mic() -> void:
	if not is_instance_valid(_mic_button) or not _mic_button.visible:
		return
	var fault := AcousticBus.mic_state in [AcousticBus.MicState.DENIED,AcousticBus.MicState.SILENT,AcousticBus.MicState.FAILED]
	var muted := SaveState.mic_mode == SaveState.MIC_OFF or fault
	_mic_button.icon = AssetLibrary.get_icon("ui_mic_off" if muted else "ui_mic")
	_mic_button.tooltip_text = Loc.t("SET_MIC") + " · " + hud.mic_status_text()
	_mic_button.add_theme_color_override("icon_normal_color",AMBER if muted else GREEN)
	_mic_button.queue_redraw()
	if fault and is_visible_in_tree():
		_show_notice(hud.mic_status_text())


func _build_briefing_controls(root: Control) -> void:
	_lobby_area = stack(root,14)
	_lobby_area.hide()
	_mic_button.hide()
	_code_button = button(_lobby_area,"",copy_invite)
	_code_button.name = "RoomCode"
	_code_button.custom_minimum_size.y = 78
	_code_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_code_button.add_theme_font_override("font",hud._font_mono_bold)
	_code_button.add_theme_font_size_override("font_size",38)
	_code_button.add_theme_color_override("font_color",AMBER)
	for state in ["normal","hover","pressed","focus"]:
		var plate: StyleBoxFlat = hud._make_box(Color("0a100e") if state == "normal" else Color("20271e"),RULE if state == "normal" else AMBER,1,14,6)
		plate.content_margin_right = 56
		_code_button.add_theme_stylebox_override(state,plate)
	_code_caption = label(_code_button,"",DIM,14)
	_code_caption.uppercase = true
	_code_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_code_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud._anchor_box(_code_caption,0,0,.5,1,14,0,0,0)
	_code_button.draw.connect(func():
		var p := Vector2(_code_button.size.x-38, _code_button.size.y*.5-8)
		_code_button.draw_rect(Rect2(p+Vector2(6,-6),Vector2(16,20)),AMBER,false,2)
		_code_button.draw_rect(Rect2(p,Vector2(16,20)),Color("101512"))
		_code_button.draw_rect(Rect2(p,Vector2(16,20)),AMBER,false,2)
	)
	_invite_button = button(_lobby_area,"",share_invite)
	_invite_button.add_theme_color_override("font_color",Color("b9efce"))
	_invite_button.add_theme_stylebox_override("normal",hud._make_box(Color("14291f"),Color("588a6c"),1,12,8))
	_invite_button.add_theme_stylebox_override("hover",hud._make_box(Color("204533"),GREEN,1,12,8))
	_launch_button = button(_lobby_area, "", _begin_mission, true)
	for action in [_invite_button,_launch_button]:
		action.custom_minimum_size.y = 68
		action.add_theme_font_size_override("font_size",23)
	_waiting_label = label(_lobby_area,"",DIM,16)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.custom_minimum_size.y = 48

	# Controls outside the card are siblings in the menu canvas. Keep them
	# clear of the crew, including on wide displays.
	_suit_btn = button(get_parent(),"",_next_suit)
	_suit_btn.hide()
	_suit_btn.add_theme_font_size_override("font_size",18)
	_suit_btn.add_theme_stylebox_override("normal",hud._make_box(Color("0b1211ed"),Color("667466"),1,14,8))
	hud._anchor_box(_suit_btn,.5,1,.5,1,48,-83,352,-25)
	_notice = label(get_parent(),"",GREEN,15)
	_notice.hide()
	_notice.mouse_filter = MOUSE_FILTER_IGNORE
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_stylebox_override("normal",hud._make_box(Color("101e18fa"),Color("56775e"),1,12,8))
	hud._anchor_box(_notice,0,.5,0,.5,28,202,422,254)
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.timeout.connect(_notice.hide)
	add_child(_notice_timer)


func _begin_mission() -> void:
	if NetRelay.is_host and not NetRelay.room_code.is_empty():
		launch.emit()


func _sync_overlay() -> void:
	var in_room := not NetRelay.room_code.is_empty() and is_visible_in_tree()
	_suit_btn.visible = in_room
	if not in_room:
		_notice_timer.stop()
		_notice.hide()


func _show_notice(message: String) -> void:
	if not is_visible_in_tree() or NetRelay.room_code.is_empty():
		return
	_notice.text = message
	_notice.show()
	_notice_timer.start(2.2)


func _update_suit() -> void:
	_suit_btn.text = "%s   ·   %d / 4" % [Loc.t("SUIT_CHOICE"), SaveState.robot_skin+1]


func _next_suit() -> void:
	SaveState.robot_skin = (SaveState.robot_skin+1) % RemoteListener.ROBOT_MODELS.size()
	SaveState.save_profile()
	_update_suit()
	NetRelay.broadcast_local_player_state({"suit": SaveState.robot_skin,"callsign": SaveState.callsign})


func show_team() -> void:
	heading.text = "%s   %d / 4" % [Loc.t("CREW"), NetRelay.peers.size()+1]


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


func _short_code() -> bool:
	return mode == LOCAL or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)


func share_invite() -> void:
	if NetRelay.room_code.is_empty():
		return
	var msg := AndroidDevice.build_invite_message(NetRelay.room_code, "" if _short_code() else target, Loc.current_lang)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(msg)
	if not AndroidDevice.share_text(Loc.t("INVITE_FRIENDS"),msg):
		_show_notice(Loc.t("INVITE_COPIED"))


func copy_invite() -> void:
	var copied := NetRelay.copy_invite_to_clipboard("" if _short_code() else target)
	if not copied.is_empty():
		_show_notice(Loc.t("CODE_COPIED" if _short_code() else "INVITE_COPIED"))


func close_browser() -> void:
	# Hide first so the lobby stops microphone capture and buffered peer audio
	# before leaving the room disposes of its listeners.
	closed.emit()
	if not NetRelay.room_code.is_empty() or busy_until:
		cancel()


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
