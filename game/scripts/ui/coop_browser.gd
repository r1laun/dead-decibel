extends PanelContainer

signal closed
signal launch

const PAPER := Color("ede4d0")
const DIM := Color("a6b5aa")
const RULE := Color("39433d")
const AMBER := Color("ffab78")
const GREEN := Color("9bd0ae")
const RED_BG := Color("8f1e19")
const RED_HI := Color("bd2a23")
const RED_BRD := Color("ff5d52")
const LOCAL := 0
const WIFI := 1
const ONLINE := 2
const DEFAULT_INTERNET_SERVER := "wss://dead-decibel-relay.nuraly2907.workers.dev"
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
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
var _known_rooms: Array = []
var _rooms_fetched_once := false
var _pending_quick_match := false
var _quick_match_deadline := 0
var _subview: String = "hub" # "hub", "join", "create"
var _gate_passed := false
var _draft_room_code: String = ""

var tabs: Array[Button] = []
var _profile_btn: Button
var heading: Label
var count_label: Label
var hint: Label
var refresh: Button
var rows: VBoxContainer
var radar: Control
var empty: Label
var _quick_start_btn: Button
var _hub_join_btn: Button
var _hub_create_btn: Button
var _auto_launch_on_join := false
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
var invite: LineEdit
var listed := true
var action_buttons: Array[Button] = []

# Streamlined Co-op subviews
var _browser_view: VBoxContainer
var _hub_view: VBoxContainer
var _join_view: VBoxContainer
var _create_view: VBoxContainer
var _join_back_btn: Button
var _join_title_lbl: Label
var _join_code_lbl: Label
var _join_code_btn: Button
var _create_back_btn: Button
var _create_title_lbl: Label
var _btn_access_open: Button
var _btn_access_closed: Button
var _create_code_plate: PanelContainer
var _create_code_lbl: Label
var _create_code_val: Label
var _create_go_btn: Button

# Mandatory Pre-entry Co-op Identity & Skin Gate (live 3D preview on the right)
var _name_gate: VBoxContainer
var _gate_title_lbl: Label
var _gate_input: LineEdit
var _gate_err_lbl: Label
var _gate_skin_lbl: Label
var _gate_skin_val: Label
var _gate_skin_prev: Button
var _gate_skin_next: Button
var _gate_enter_btn: Button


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
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.45))
	b.add_theme_stylebox_override("normal", hud._make_box(Color("913b27") if hot else Color("18201e"), Color("d26443") if hot else RULE, 2, 12, 6))
	for state in ["hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, hud._make_box(Color("a4452c") if hot else Color("33342b"), AMBER, 2, 12, 6))
	b.add_theme_stylebox_override("disabled", hud._make_box(Color("111714"), RULE, 2, 12, 6))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _style_red_button(b: Button) -> void:
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", hud._make_box(RED_BG, RED_BRD, 2, 14, 8, 2))
	for state in ["hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, hud._make_box(RED_HI, Color.WHITE, 2, 14, 8, 2))
	b.add_theme_stylebox_override("disabled", hud._make_box(Color("2b1211"), Color("5a2623"), 2, 14, 8, 1))


func is_identity_gate_visible() -> bool:
	return _name_gate != null and _name_gate.visible


func get_gate_preview_callsign() -> String:
	if _gate_input != null:
		var typed := _gate_input.text.strip_edges().left(16)
		if not typed.is_empty():
			return typed
	return SaveState.callsign


func setup(owner_hud) -> void:
	hud = owner_hud
	var dev_local := (not mobile) and OS.get_environment("ECHO7_OPEN_COOP") == "local"
	mode = LOCAL if dev_local else ONLINE
	add_theme_stylebox_override("panel", hud._make_box(Color("0d1312fa"), RULE, 2, 24, 20))
	var root := stack(self, 12)
	_mic_button = _make_voice_toggle()
	heading = hud._make_drawer_header(root, close_browser, _mic_button)

	# 1. MANDATORY IDENTITY & SKIN GATE (left floating card, 3D avatar previews on the right)
	_name_gate = stack(root, 12)
	_name_gate.size_flags_vertical = SIZE_EXPAND_FILL
	_name_gate.visible = false

	_gate_title_lbl = label(_name_gate, "", DIM, 13)
	_gate_title_lbl.uppercase = true

	_gate_input = LineEdit.new()
	_gate_input.max_length = 16
	_gate_input.custom_minimum_size.y = 50
	_gate_input.add_theme_font_override("font", hud._font_mono_bold)
	_gate_input.add_theme_font_size_override("font_size", 20)
	_gate_input.add_theme_color_override("font_color", PAPER)
	_gate_input.add_theme_color_override("font_placeholder_color", DIM)
	_gate_input.add_theme_stylebox_override("normal", hud._make_box(Color("090e0e"), RULE, 2, 14, 8))
	_gate_input.add_theme_stylebox_override("focus", hud._make_box(Color("090e0e"), AMBER, 2, 14, 8))
	_gate_input.text_changed.connect(func(_s): _refresh_gate_validation())
	_gate_input.text_submitted.connect(func(_s): confirm_name_gate(_gate_input.text))
	_name_gate.add_child(_gate_input)

	_gate_err_lbl = label(_name_gate, "", AMBER, 13)
	_gate_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var skin_sep := ColorRect.new()
	skin_sep.custom_minimum_size = Vector2(0, 1)
	skin_sep.color = RULE
	_name_gate.add_child(skin_sep)

	_gate_skin_lbl = label(_name_gate, "", DIM, 13)
	_gate_skin_lbl.uppercase = true

	var skin_row := HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 10)
	_name_gate.add_child(skin_row)

	_gate_skin_prev = button(skin_row, "<", func(): _step_gate_skin(-1))
	_gate_skin_prev.custom_minimum_size = Vector2(54, 48)

	_gate_skin_val = label(skin_row, "1 / 4", PAPER, 18)
	_gate_skin_val.size_flags_horizontal = SIZE_EXPAND_FILL
	_gate_skin_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gate_skin_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_gate_skin_next = button(skin_row, ">", func(): _step_gate_skin(1))
	_gate_skin_next.custom_minimum_size = Vector2(54, 48)

	var gate_sp := Control.new()
	gate_sp.custom_minimum_size.y = 8
	_name_gate.add_child(gate_sp)

	_gate_enter_btn = button(_name_gate, "", func(): confirm_name_gate(_gate_input.text), true)
	_gate_enter_btn.custom_minimum_size.y = 58
	_gate_enter_btn.add_theme_font_size_override("font_size", 22)

	# 2. STREAMLINED CO-OP BROWSER VIEW (Online + Local Wi-Fi, 3 clean buttons)
	_browser_view = stack(root, 16)
	_browser_view.size_flags_vertical = SIZE_EXPAND_FILL

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_browser_view.add_child(bar)
	for i in 3:
		var tab := button(bar, "", select.bind(i))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 48
		tab.visible = (i == ONLINE) or (not OS.has_feature("web") and ((i != LOCAL) or dev_local))
		tabs.append(tab)
	bar.move_child(tabs[ONLINE], 0)
	bar.move_child(tabs[WIFI], 1)

	_profile_btn = button(bar, "", _reopen_identity_gate)
	_profile_btn.visible = false

	# 2A) HUB SUBVIEW: Exact 3 clean buttons (Quick Start hot terracotta, Join Game, Create Lobby)
	_hub_view = stack(_browser_view, 14)
	_hub_view.size_flags_vertical = SIZE_EXPAND_FILL
	_hub_view.alignment = BoxContainer.ALIGNMENT_CENTER

	var hub_box := stack(_hub_view, 14)
	hub_box.custom_minimum_size.x = 460
	hub_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	_quick_start_btn = button(hub_box, "", quick_start_public, true)
	_quick_start_btn.custom_minimum_size.y = 66
	_quick_start_btn.add_theme_font_size_override("font_size", 22)

	_hub_join_btn = button(hub_box, "", func(): set_subview("join"))
	_hub_join_btn.custom_minimum_size.y = 60
	_hub_join_btn.add_theme_font_size_override("font_size", 20)

	_hub_create_btn = button(hub_box, "", func(): set_subview("create"))
	_hub_create_btn.custom_minimum_size.y = 60
	_hub_create_btn.add_theme_font_size_override("font_size", 20)

	# 2B) JOIN SUBVIEW: Open room list + Private lobby code input
	_join_view = stack(_browser_view, 12)
	_join_view.size_flags_vertical = SIZE_EXPAND_FILL
	_join_view.visible = false

	var join_top := HBoxContainer.new()
	join_top.add_theme_constant_override("separation", 10)
	_join_view.add_child(join_top)

	_join_back_btn = button(join_top, "", func(): set_subview("hub"))
	_join_back_btn.custom_minimum_size = Vector2(116, 40)
	_join_back_btn.add_theme_font_size_override("font_size", 16)

	_join_title_lbl = label(join_top, "", PAPER, 18)
	_join_title_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	_join_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	count_label = label(join_top, "", GREEN)
	count_label.visible = false

	refresh = button(join_top, "", scan)
	refresh.custom_minimum_size = Vector2(126, 40)
	refresh.add_theme_font_size_override("font_size", 15)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_join_view.add_child(scroll)

	rows = stack(scroll, 12)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.size_flags_vertical = SIZE_EXPAND_FILL
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	radar = Control.new()
	radar.custom_minimum_size.y = 150
	radar.draw.connect(draw_scope)
	rows.add_child(radar)
	empty = label(rows, "", DIM, 15)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var code_sep := ColorRect.new()
	code_sep.custom_minimum_size = Vector2(0, 1)
	code_sep.color = RULE
	_join_view.add_child(code_sep)

	var code_bar := HBoxContainer.new()
	code_bar.add_theme_constant_override("separation", 10)
	_join_view.add_child(code_bar)

	_join_code_lbl = label(code_bar, "", DIM, 14)
	_join_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	invite = LineEdit.new()
	invite.max_length = 512
	invite.size_flags_horizontal = SIZE_EXPAND_FILL
	invite.custom_minimum_size.y = 48
	invite.add_theme_font_override("font", hud._font_mono_bold)
	invite.add_theme_font_size_override("font_size", 19)
	invite.add_theme_color_override("font_color", PAPER)
	invite.add_theme_color_override("font_placeholder_color", DIM)
	invite.add_theme_stylebox_override("normal", hud._make_box(Color("090e0e"), RULE, 2, 12, 6))
	invite.add_theme_stylebox_override("focus", hud._make_box(Color("090e0e"), AMBER, 2, 12, 6))
	invite.text_submitted.connect(func(_s): enter())
	code_bar.add_child(invite)

	_join_code_btn = button(code_bar, "", enter, true)
	_join_code_btn.custom_minimum_size = Vector2(142, 48)

	# 2C) CREATE SUBVIEW: Open / Closed toggle, Code readout, Create Game button
	_create_view = stack(_browser_view, 14)
	_create_view.size_flags_vertical = SIZE_EXPAND_FILL
	_create_view.visible = false

	var create_top := HBoxContainer.new()
	create_top.add_theme_constant_override("separation", 12)
	_create_view.add_child(create_top)

	_create_back_btn = button(create_top, "", func(): set_subview("hub"))
	_create_back_btn.custom_minimum_size = Vector2(116, 40)
	_create_back_btn.add_theme_font_size_override("font_size", 16)

	_create_title_lbl = label(create_top, "", PAPER, 18)
	_create_title_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	_create_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var create_center := stack(_create_view, 16)
	create_center.size_flags_vertical = SIZE_EXPAND_FILL
	create_center.alignment = BoxContainer.ALIGNMENT_CENTER

	var create_box := stack(create_center, 14)
	create_box.custom_minimum_size.x = 480
	create_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var access_row := HBoxContainer.new()
	access_row.add_theme_constant_override("separation", 12)
	create_box.add_child(access_row)

	_btn_access_open = button(access_row, "", func(): _set_listed(true))
	_btn_access_open.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_access_open.custom_minimum_size.y = 56

	_btn_access_closed = button(access_row, "", func(): _set_listed(false))
	_btn_access_closed.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_access_closed.custom_minimum_size.y = 56

	_create_code_plate = PanelContainer.new()
	_create_code_plate.add_theme_stylebox_override("panel", hud._make_box(Color("0a100e"), RULE, 2, 16, 12))
	_create_code_plate.visible = not listed
	create_box.add_child(_create_code_plate)

	var code_hb := HBoxContainer.new()
	code_hb.add_theme_constant_override("separation", 10)
	_create_code_plate.add_child(code_hb)

	_create_code_lbl = label(code_hb, "", DIM, 15)
	_create_code_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	_create_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_create_code_val = label(code_hb, "", AMBER, 26)
	_create_code_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_create_code_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_create_go_btn = button(create_box, "", create, true)
	_create_go_btn.custom_minimum_size.y = 62
	_create_go_btn.add_theme_font_size_override("font_size", 22)

	action_buttons = [_quick_start_btn, _join_code_btn, _create_go_btn]

	# Compact single-line status / error notice (hidden when empty -> zero visual noise!)
	hint = label(_browser_view, "", AMBER, 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.visible = false

	# 3. JOINED BRIEFING ROOM CONTROLS
	_build_briefing_controls(root)

	NetRelay.open_lobbies_received.connect(show_rooms)
	NetRelay.room_joined.connect(func(_code, _host):
		busy_until = 0
		_pending_quick_match = false
		_draft_room_code = ""
		close_udp()
		var auto_go := _auto_launch_on_join
		_auto_launch_on_join = false
		_set_hint("")
		refresh_texts()
		hud._sync_menu_mic()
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
		hud._sync_menu_mic()
	)
	NetRelay.host_migrated.connect(func(_pid, _name): refresh_texts())
	NetRelay.relay_error.connect(failed)
	visibility_changed.connect(func():
		_sync_overlay()
		if not is_visible_in_tree():
			close_udp()
			_pending_quick_match = false
			if NetRelay.room_code.is_empty():
				_gate_passed = false
				if busy_until:
					cancel()
	)


func _set_hint(msg: String) -> void:
	if hint == null:
		return
	hint.text = msg
	hint.visible = not msg.is_empty()


func draw_scope() -> void:
	var c := radar.size * 0.5
	for r in [20, 40, 60]:
		radar.draw_arc(c, r, 0, TAU, 96, RULE, 1.0, true)
	for v in [Vector2.RIGHT, Vector2.DOWN]:
		radar.draw_line(c - v * 68, c + v * 68, RULE)
	var a := Time.get_ticks_msec() * 0.0016
	for i in 42:
		radar.draw_line(c, c + Vector2.from_angle(a - i * 0.018) * 60, Color(GREEN, 0.17 - i * 0.004), 1.2)
	radar.draw_line(c, c + Vector2.from_angle(a) * 60, GREEN, 1.4, true)
	radar.draw_circle(c, 3, AMBER)


func _step_gate_skin(delta: int) -> void:
	SaveState.robot_skin = posmod(SaveState.robot_skin + delta, RemoteListener.ROBOT_MODELS.size())
	SaveState.save_profile()
	_refresh_gate_texts()


func _refresh_gate_validation() -> void:
	if _gate_input == null or _gate_enter_btn == null:
		return
	var clean := _gate_input.text.strip_edges().left(16)
	var valid := SaveState.is_valid_callsign(clean)
	_gate_enter_btn.disabled = not valid
	if _gate_err_lbl != null:
		_gate_err_lbl.visible = not valid


func _refresh_gate_texts() -> void:
	if _name_gate == null:
		return
	_gate_title_lbl.text = Loc.t("LOBBY_CALLSIGN")
	_gate_input.placeholder_text = Loc.t("COOP_CALLSIGN_PH")
	_gate_err_lbl.text = Loc.t("COOP_CALLSIGN_MIN")
	_gate_skin_lbl.text = Loc.t("COOP_SKIN_LABEL")
	_gate_skin_val.text = "%d / 4" % (SaveState.robot_skin + 1)
	_gate_enter_btn.text = Loc.t("COOP_GATE_START")
	_refresh_gate_validation()


func _reopen_identity_gate() -> void:
	if not NetRelay.room_code.is_empty():
		return
	_gate_passed = false
	_pending_quick_match = false
	_show_identity_gate()


func _show_identity_gate() -> void:
	if _gate_input != null:
		_gate_input.text = SaveState.callsign if SaveState.is_valid_callsign(SaveState.callsign) else ""
	_name_gate.visible = true
	_browser_view.visible = false
	_lobby_area.visible = false
	_mic_button.visible = false
	_set_hint("")
	_refresh_gate_texts()
	refresh_texts()
	hud._sync_menu_mic()


func confirm_name_gate(raw_name: String = "") -> String:
	var chosen := raw_name.strip_edges().left(16)
	if not SaveState.is_valid_callsign(chosen):
		_refresh_gate_validation()
		return ""
	SaveState.callsign = chosen
	SaveState.callsign_set = true
	SaveState.save_profile()
	_gate_passed = true
	if _name_gate != null:
		_name_gate.visible = false
	if _browser_view != null:
		_browser_view.visible = true
	_subview = "hub"
	if target.is_empty():
		target = default_server()
	_rooms_fetched_once = false
	_known_rooms.clear()
	refresh_texts()
	hud._sync_menu_mic()
	scan()
	return chosen


func _generate_draft_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := ""
	for _i in range(4):
		out += CODE_CHARS[rng.randi_range(0, CODE_CHARS.length() - 1)]
	return out


func set_subview(which: String) -> void:
	_subview = which
	_set_hint("")
	if _hub_view != null:
		_hub_view.visible = (which == "hub")
	if _join_view != null:
		_join_view.visible = (which == "join")
	if _create_view != null:
		_create_view.visible = (which == "create")
	if which == "join":
		scan()
	elif which == "create":
		if _draft_room_code.length() != 4:
			_draft_room_code = _generate_draft_code()
		_refresh_access_buttons()


func _set_listed(open_flag: bool) -> void:
	listed = open_flag
	if not listed and _draft_room_code.length() != 4:
		_draft_room_code = _generate_draft_code()
	_refresh_access_buttons()


func _refresh_access_buttons() -> void:
	if _btn_access_open == null or _btn_access_closed == null:
		return
	_btn_access_open.text = Loc.t("COOP_OPEN")
	_btn_access_closed.text = Loc.t("COOP_CLOSED")
	for pair in [[_btn_access_open, listed, GREEN], [_btn_access_closed, not listed, AMBER]]:
		var b: Button = pair[0]
		var on: bool = pair[1]
		var col: Color = pair[2]
		b.add_theme_color_override("font_color", col if on else DIM)
		b.add_theme_stylebox_override("normal", hud._make_box(Color("1c2e24") if (on and col == GREEN) else (Color("33231d") if on else Color("111816")), col if on else RULE, 2, 12, 6, 2 if on else 1))
	if _create_code_plate != null:
		_create_code_plate.visible = not listed
	if _create_code_val != null:
		if _draft_room_code.length() != 4:
			_draft_room_code = _generate_draft_code()
		_create_code_val.text = _draft_room_code
		_create_code_val.add_theme_color_override("font_color", AMBER)


func open_browser() -> void:
	if not NetRelay.room_code.is_empty():
		refresh_texts()
		hud._sync_menu_mic()
		return
	if not busy_until:
		if not _gate_passed:
			_show_identity_gate()
			return
		_name_gate.visible = false
		_browser_view.visible = true
		if target.is_empty():
			target = default_server()
		refresh_texts()
		hud._sync_menu_mic()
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
	_known_rooms.clear()
	_rooms_fetched_once = false
	last_list = ""
	_subview = "hub"
	_set_hint("")
	if _gate_passed:
		refresh_texts()
		scan()
	else:
		open_browser()


func cancel() -> void:
	_auto_launch_on_join = false
	_pending_quick_match = false
	stop_host()
	NetRelay.start_solo_mode()
	busy_until = 0
	for b in action_buttons:
		if is_instance_valid(b):
			b.disabled = false


func refresh_texts() -> void:
	var joined := not NetRelay.room_code.is_empty()
	heading.text = Loc.t("LOBBY_TITLE")
	_refresh_gate_texts()
	if joined:
		_name_gate.hide()
	var in_gate := (not joined) and _name_gate.visible
	_lobby_area.visible = joined
	_mic_button.visible = joined
	_browser_view.visible = (not joined) and (not in_gate)
	_sync_overlay()

	if joined or in_gate:
		grow_vertical = GROW_DIRECTION_BOTH
		var card_left: float = hud._get_left_cutout_margin(36.0)
		hud._anchor_box(self, 0, 0.5, 0, 0.5, card_left, 0, card_left + 394.0, 0)
		if joined:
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
	var drawer_left: float = hud._get_left_cutout_margin(84.0) + 356.0
	hud._anchor_box(self, 0, 0, 0, 0, drawer_left, 28, 1248, 692)

	var names := [Loc.t("LOBBY_LOOPBACK"), Loc.t("LOBBY_LOCAL"), Loc.t("LOBBY_ONLINE")]
	for i in 3:
		tabs[i].text = names[i]
		tabs[i].disabled = false
		var col := AMBER if i == mode else DIM
		tabs[i].add_theme_color_override("font_color", col)
		tabs[i].add_theme_color_override("font_disabled_color", col)
		var style = hud._make_box(Color("33231d") if i == mode else Color("111816"), col if i == mode else RULE, 2, 10, 6)
		for state in ["normal", "disabled"]:
			tabs[i].add_theme_stylebox_override(state, style)

	if _profile_btn != null:
		_profile_btn.text = SaveState.callsign.left(12)

	_quick_start_btn.text = Loc.t("COOP_QUICK_START")
	_hub_join_btn.text = Loc.t("COOP_JOIN_GAME")
	_hub_create_btn.text = Loc.t("COOP_CREATE_LOBBY")

	_join_back_btn.text = "< " + Loc.t("MENU_BACK")
	_join_title_lbl.text = Loc.t("COOP_JOIN_GAME")
	refresh.text = Loc.t("LOBBY_REFRESH")
	_join_code_lbl.text = Loc.t("COOP_PRIVATE_CODE")
	invite.placeholder_text = "ABCD" if (mode == LOCAL or mode == ONLINE) else Loc.t("LOBBY_PASTE")
	_join_code_btn.text = Loc.t("LOBBY_JOIN")

	_create_back_btn.text = "< " + Loc.t("MENU_BACK")
	_create_title_lbl.text = Loc.t("COOP_CREATE_LOBBY")
	_create_code_lbl.text = Loc.t("ROOM_CODE")
	_create_go_btn.text = Loc.t("COOP_CREATE_GAME")
	_refresh_access_buttons()

	_hub_view.visible = (_subview == "hub")
	_join_view.visible = (_subview == "join")
	_create_view.visible = (_subview == "create")
	show_rooms(_known_rooms)


func toggle_public() -> void:
	listed = not listed
	_refresh_access_buttons()


func _make_voice_toggle() -> Button:
	var mic := Button.new()
	mic.name = "LobbyMic"
	mic.custom_minimum_size = Vector2(52, 48)
	mic.expand_icon = true
	mic.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mic.add_theme_stylebox_override("normal", hud._make_box(Color("101916"), RULE, 1, 5, 4))
	for state in ["hover", "focus", "pressed"]:
		mic.add_theme_stylebox_override(state, hud._make_box(Color("1e3028"), GREEN, 1, 5, 4))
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
			mic.draw_rect(Rect2(6, mic.size.y - 5, (mic.size.x - 12) * AcousticBus.mic_level, 3), GREEN)
	)
	return mic


func refresh_mic() -> void:
	if not is_instance_valid(_mic_button) or not _mic_button.visible:
		return
	var fault := AcousticBus.mic_state in [AcousticBus.MicState.DENIED, AcousticBus.MicState.SILENT, AcousticBus.MicState.FAILED]
	var muted := SaveState.mic_mode == SaveState.MIC_OFF or fault
	_mic_button.icon = AssetLibrary.get_icon("ui_mic_off" if muted else "ui_mic")
	_mic_button.tooltip_text = Loc.t("SET_MIC") + " · " + hud.mic_status_text()
	_mic_button.add_theme_color_override("icon_normal_color", AMBER if muted else GREEN)
	_mic_button.queue_redraw()
	if fault and is_visible_in_tree():
		_show_notice(hud.mic_status_text())


func _build_briefing_controls(root: Control) -> void:
	_lobby_area = stack(root, 14)
	_lobby_area.hide()
	_mic_button.hide()
	_code_button = button(_lobby_area, "", copy_invite)
	_code_button.name = "RoomCode"
	_code_button.custom_minimum_size.y = 78
	_code_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_code_button.add_theme_font_override("font", hud._font_mono_bold)
	_code_button.add_theme_font_size_override("font_size", 38)
	_code_button.add_theme_color_override("font_color", AMBER)
	for state in ["normal", "hover", "pressed", "focus"]:
		var plate: StyleBoxFlat = hud._make_box(Color("0a100e") if state == "normal" else Color("20271e"), RULE if state == "normal" else AMBER, 1, 14, 6)
		plate.content_margin_right = 56
		_code_button.add_theme_stylebox_override(state, plate)
	_code_caption = label(_code_button, "", DIM, 14)
	_code_caption.uppercase = true
	_code_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_code_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud._anchor_box(_code_caption, 0, 0, 0.5, 1, 14, 0, 0, 0)
	_code_button.draw.connect(func():
		var p := Vector2(_code_button.size.x - 38, _code_button.size.y * 0.5 - 8)
		_code_button.draw_rect(Rect2(p + Vector2(6, -6), Vector2(16, 20)), AMBER, false, 2)
		_code_button.draw_rect(Rect2(p, Vector2(16, 20)), Color("101512"))
		_code_button.draw_rect(Rect2(p, Vector2(16, 20)), AMBER, false, 2)
	)
	_invite_button = button(_lobby_area, "", share_invite)
	_invite_button.add_theme_color_override("font_color", Color("b9efce"))
	_invite_button.add_theme_stylebox_override("normal", hud._make_box(Color("14291f"), Color("588a6c"), 1, 12, 8))
	_invite_button.add_theme_stylebox_override("hover", hud._make_box(Color("204533"), GREEN, 1, 12, 8))
	_launch_button = button(_lobby_area, "", _begin_mission, true)
	for action in [_invite_button, _launch_button]:
		action.custom_minimum_size.y = 68
		action.add_theme_font_size_override("font_size", 23)
	_waiting_label = label(_lobby_area, "", DIM, 16)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.custom_minimum_size.y = 48

	_suit_btn = button(get_parent(), "", _next_suit)
	_suit_btn.hide()
	_suit_btn.add_theme_font_size_override("font_size", 18)
	_suit_btn.add_theme_stylebox_override("normal", hud._make_box(Color("0b1211ed"), Color("667466"), 1, 14, 8))
	hud._anchor_box(_suit_btn, 0.5, 1, 0.5, 1, 48, -83, 352, -25)
	_notice = label(get_parent(), "", GREEN, 15)
	_notice.hide()
	_notice.mouse_filter = MOUSE_FILTER_IGNORE
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_stylebox_override("normal", hud._make_box(Color("101e18fa"), Color("56775e"), 1, 12, 8))
	hud._anchor_box(_notice, 0, 0.5, 0, 0.5, 28, 202, 422, 254)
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
	_suit_btn.text = "%s   ·   %d / 4" % [Loc.t("SUIT_CHOICE"), SaveState.robot_skin + 1]


func _next_suit() -> void:
	SaveState.robot_skin = (SaveState.robot_skin + 1) % RemoteListener.ROBOT_MODELS.size()
	SaveState.save_profile()
	_update_suit()
	NetRelay.broadcast_local_player_state({"suit": SaveState.robot_skin, "callsign": SaveState.callsign})


func show_team() -> void:
	heading.text = "%s   %d / 4" % [Loc.t("CREW"), NetRelay.peers.size() + 1]


func _find_open_room(items: Array) -> Dictionary:
	for entry in items:
		if not entry is Dictionary:
			continue
		var code := str(entry.get("code", "")).left(4)
		var cnt := int(entry.get("count", 1))
		if code.length() == 4 and cnt < 4:
			return entry
	return {}


func show_rooms(items: Array, team := false) -> void:
	if team != (not NetRelay.room_code.is_empty()):
		return
	if not team:
		_known_rooms = items.duplicate(true)
		_rooms_fetched_once = true
		if _pending_quick_match:
			var match_room := _find_open_room(_known_rooms)
			if not match_room.is_empty():
				_pending_quick_match = false
				var m_code := str(match_room.get("code", "")).left(4)
				var m_addr := str(match_room.get("address", target)) if mode == WIFI else target
				_auto_launch_on_join = false
				join(m_addr, m_code)
				return
			if mode != WIFI:
				_pending_quick_match = false
				listed = true
				_auto_launch_on_join = true
				create()
				return

	var key := str(items)
	if last_list == key:
		return
	last_list = key
	for child in rows.get_children().slice(2):
		rows.remove_child(child)
		child.queue_free()
	count_label.text = (Loc.t("LOBBY_TEAM") + "    %d / 4" if team else Loc.t("LOBBY_ROOMS") + "    %02d") % items.size()
	radar.visible = items.is_empty()
	empty.visible = radar.visible
	rows.alignment = BoxContainer.ALIGNMENT_CENTER if items.is_empty() else BoxContainer.ALIGNMENT_BEGIN
	empty.text = Loc.t("LOBBY_NO_SERVER") if (mode == ONLINE and target.is_empty()) else Loc.t("LOBBY_EMPTY")
	for entry in items.slice(0, 100):
		if not entry is Dictionary:
			continue
		var code := str(entry.get("code", "")).left(4)
		var addr := str(entry.get("address", target)) if mode == WIFI else target
		var row := button(rows, "", join.bind(addr, code))
		row.custom_minimum_size.y = 58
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
	var open_room := _find_open_room(_known_rooms)
	if not open_room.is_empty():
		var code := str(open_room.get("code", "")).left(4)
		var addr := str(open_room.get("address", target)) if mode == WIFI else target
		_auto_launch_on_join = false
		join(addr, code)
		return
	if not _rooms_fetched_once and (mode == ONLINE or mode == WIFI):
		_pending_quick_match = true
		_quick_match_deadline = Time.get_ticks_msec() + (1600 if mode == ONLINE else 1400)
		_set_hint(Loc.t("LOBBY_CONNECTING"))
		scan()
		return
	listed = true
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
	if not AndroidDevice.share_text(Loc.t("INVITE_FRIENDS"), msg):
		_show_notice(Loc.t("INVITE_COPIED"))


func copy_invite() -> void:
	var copied := NetRelay.copy_invite_to_clipboard("" if _short_code() else target)
	if not copied.is_empty():
		_show_notice(Loc.t("CODE_COPIED" if _short_code() else "INVITE_COPIED"))


func close_browser() -> void:
	_gate_passed = false
	_pending_quick_match = false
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
		return {"address": target, "code": val}
	var parts := val.split("#", true, 1)
	var default_scheme := "wss://" if mode == ONLINE else "ws://"
	return {
		"address": NetRelay.normalize_relay_url(parts[0], default_scheme),
		"code": parts[1].strip_edges() if parts.size() == 2 else ""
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
		if is_instance_valid(b):
			b.disabled = true
	_set_hint(Loc.t("LOBBY_CONNECTING"))


func create() -> void:
	if busy_until:
		return
	begin_action()
	var chosen_code := "" if listed else _draft_room_code
	if mode == WIFI:
		var info := NetRelay.start_embedded_host(true, "0.0.0.0", 8787, true)
		if not bool(info.get("ok", false)):
			failed(str(info.get("error", "wifi")))
			return
		target = str(info["address"])
		NetRelay.session_url = str(info["local"])
		NetRelay.create_room(listed, 1, chosen_code)
		return
	if mode == LOCAL:
		if not NetRelay.connected_to_relay:
			var local_port := 8787
			if target.count(":") == 2 and target.get_slice(":", 2).is_valid_int():
				local_port = int(target.get_slice(":", 2))
			NetRelay.start_embedded_host(false, "127.0.0.1", local_port, false)
		NetRelay.session_url = target
		NetRelay.create_room(listed, 1, chosen_code)
		return
	if mode == ONLINE and not target.is_empty():
		NetRelay.session_url = target
		NetRelay.create_room(listed, 1, chosen_code)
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
	_set_hint(Loc.t("LOBBY_STARTING"))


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
		if is_instance_valid(b):
			b.disabled = false
	match reason:
		"ROOM_NOT_FOUND": _set_hint(Loc.t("LOBBY_NOT_FOUND"))
		"ROOM_FULL": _set_hint(Loc.t("LOBBY_FULL"))
		"ADDRESS": _set_hint(Loc.t("LOBBY_BAD_CODE") if (mode == LOCAL or (mode == ONLINE and target == DEFAULT_INTERNET_SERVER)) else Loc.t("LOBBY_NEED_INVITE"))
		"wifi": _set_hint(Loc.t("LOBBY_WIFI_ERROR"))
		"port": _set_hint(Loc.t("LOBBY_PORT_ERROR"))
		"cloudflared", "tunnel": _set_hint(Loc.t("LOBBY_TUNNEL_ERROR"))
		"HELPER": _set_hint(Loc.t("LOBBY_HELPER_ERROR"))
		_: _set_hint(Loc.t("LOBBY_UNAVAILABLE"))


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
				_set_hint(Loc.t("LOBBY_DISCOVERY_ERROR"))
	elif not target.is_empty():
		NetRelay.session_url = target
		NetRelay.request_open_lobbies()


func close_udp() -> void:
	_set_android_multicast(false)
	if udp:
		udp.close()
		udp = null
	nearby.clear()


func beacon_address(ip: String, port: Variant) -> String:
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
			var data := {"address": addr, "code": code, "host": str(msg.get("host", "?")), "count": int(str(msg.get("count", 1)))}
			nearby[key] = {"expires": now + 5000, "data": data}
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
	if _pending_quick_match and now >= _quick_match_deadline:
		_pending_quick_match = false
		_rooms_fetched_once = true
		var match_room := _find_open_room(_known_rooms)
		if not match_room.is_empty():
			var m_code := str(match_room.get("code", "")).left(4)
			var m_addr := str(match_room.get("address", target)) if mode == WIFI else target
			_auto_launch_on_join = false
			join(m_addr, m_code)
		else:
			listed = true
			_auto_launch_on_join = true
			create()
		return
	if busy_until and now > busy_until:
		failed(("tunnel" if mode == ONLINE else "HELPER") if waiting else "TIMEOUT")
	elif waiting:
		if now >= next_check:
			if mode == ONLINE:
				var elapsed := 100 - ceili((busy_until - now) / 1000.0)
				_set_hint(Loc.t("LOBBY_WAIT") % elapsed)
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
