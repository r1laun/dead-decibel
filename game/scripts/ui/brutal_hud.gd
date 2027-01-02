class_name BrutalHud
extends CanvasLayer

signal radio_pulsed(stage: int)
signal menu_noise
signal start_solo_requested(difficulty: int)
signal start_coop_match_requested(difficulty: int)
signal resume_requested
signal restart_match_requested
signal return_to_menu_requested
signal safe_code_submitted(entered_code: String)
signal spectate_next_requested
signal chat_message_submitted(text: String)

# НИИ-07 × FNAF 3 CRT Phosphor Terminal Design Tokens (DESIGN.md v5)
const COL_INK := Color(0.022, 0.035, 0.020, 0.96)        # #060905 deep CRT olive-black
const COL_PANEL := Color(0.045, 0.072, 0.040, 0.88)      # #0B120A translucent FNAF 3 olive glass
const COL_PANEL_HI := Color(0.105, 0.165, 0.086, 0.95)   # #1B2A16 lit phosphor hover/active
const COL_RULE := Color(0.560, 0.720, 0.360, 0.24)       # dim olive grid hairline
const COL_RULE_STRONG := Color(0.580, 0.780, 0.380, 0.54)# crisp FNAF 3 "MUTE CALL" olive bezel
const COL_PAPER := Color(0.840, 0.910, 0.740, 1.0)       # #D6E8BD phosphor sage-cream text
const COL_PAPER_DIM := Color(0.540, 0.660, 0.450, 1.0)   # #8AA873 muted CRT sage
const COL_PAPER_MUTE := Color(0.350, 0.440, 0.290, 1.0)  # #59704A dim olive metadata
const COL_SODIUM := Color(0.680, 0.870, 0.380, 1.0)      # #ADDE61 sickly FNAF 3 olive-phosphor accent
const COL_SIGNAL := Color(0.860, 0.200, 0.160, 1.0)      # #DB3329 stark emergency crimson
const COL_PHOSPHOR := Color(0.500, 0.920, 0.460, 1.0)    # #80EB75 bright radar/OK phosphor
const COL_COLD := Color(0.420, 0.820, 0.720, 1.0)        # #6BD1B8 cold clinical teal

# Compatibility aliases
const COL_BG := COL_PANEL
const COL_SURFACE := COL_PANEL
const COL_SURFACE_HI := COL_PANEL_HI
const COL_HAIRLINE := COL_RULE
const COL_TEXT_PRI := COL_PAPER
const COL_TEXT_SEC := COL_PAPER_DIM
const COL_TEXT_MUTED := COL_PAPER_MUTE
const COL_ACCENT := COL_SODIUM
const COL_DANGER := COL_SIGNAL
const COL_OK := COL_PHOSPHOR

const JOY_SIZE := 176.0
const JOY_KNOB_SIZE := 64.0
const JOY_REST_POS := Vector2((JOY_SIZE - JOY_KNOB_SIZE) * 0.5, (JOY_SIZE - JOY_KNOB_SIZE) * 0.5)
const JOY_MAX_R := 84.0
const JOY_WALK_DEADZONE := 0.08
const JOY_SPRINT_RATIO := 0.90
const JOY_WALK_RING_RATIO := 0.88
const JOY_OFFSET_LEFT := 52.0
const JOY_OFFSET_BOTTOM := -42.0


class AcousticScopeControl extends Control:
	var mono_font: Font = null
	var mono_bold: Font = null
	var cooling_off: bool = false
	var chase_flare: float = 0.0
	var _wave_history: PackedFloat32Array = PackedFloat32Array()
	var _poly_pts: PackedVector2Array = PackedVector2Array()
	var _wave_accum: float = 0.0
	var _redraw_accum: float = 0.0
	var _pulse_time: float = 0.0
	var _prev_cooling_off: bool = false
	var _first_draw: bool = true

	func _init() -> void:
		custom_minimum_size = Vector2(280, 28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wave_history.resize(44)
		_wave_history.fill(0.0)
		_poly_pts.resize(44)

	func tick(delta: float, fan_stopped: bool) -> void:
		cooling_off = fan_stopped
		_pulse_time += delta
		_wave_accum += delta
		_redraw_accum += delta
		if _wave_accum >= 0.05:
			_wave_accum = 0.0
			var nl := AcousticBus.current_noise_level
			for i in range(_wave_history.size() - 1):
				_wave_history[i] = _wave_history[i + 1]
			var jitter := sin(_pulse_time * 37.0) * cos(_pulse_time * 19.0)
			var sample := jitter * (0.03 + nl * 0.92)
			if cooling_off:
				sample *= 0.22
			_wave_history[_wave_history.size() - 1] = clampf(sample, -1.0, 1.0)
		if _first_draw or _redraw_accum >= 0.05 or cooling_off != _prev_cooling_off:
			_first_draw = false
			_redraw_accum = 0.0
			_prev_cooling_off = cooling_off
			queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 24.0 or sz.y < 16.0:
			return
		var rect := Rect2(Vector2.ZERO, sz)
		var bg_col := COL_INK.lerp(Color(0.20, 0.03, 0.03, 0.98), chase_flare * 0.48)
		var brd_col := COL_RULE_STRONG.lerp(COL_SIGNAL, chase_flare)
		draw_rect(rect, bg_col, true)
		draw_rect(rect, brd_col, false, lerpf(1.0, 2.0, chase_flare))

		# Subtle ASCII CRT scanlines inside bar
		var sc_y := 4.0
		while sc_y < sz.y - 2.0:
			draw_line(Vector2(2.0, sc_y), Vector2(sz.x - 2.0, sc_y), Color(COL_SODIUM, 0.05), 1.0)
			sc_y += 4.0

		var nl_cur := AcousticBus.current_noise_level
		var trace_col := COL_SIGNAL if (nl_cur >= 0.45 or chase_flare > 0.35) else (
			COL_SODIUM if nl_cur >= 0.18 else COL_PHOSPHOR
		)
		if cooling_off:
			trace_col = COL_COLD

		if mono_font != null:
			# Pure animated ASCII block noise meter (NO heartbeat/oscilloscope line!)
			var tag_left := Loc.t("ACOUSTIC_HOLD") if cooling_off else Loc.t("ACOUSTIC_TAG")
			var bar_cells := 12
			var filled := clampi(int(round(nl_cur * float(bar_cells))), 0, bar_cells)
			var tick_i := int(floor(_pulse_time * 12.0))
			var bar_s := ""
			for b_i in range(bar_cells):
				if b_i < filled:
					bar_s += "█" if b_i < filled - 1 else ("▓" if (tick_i + b_i) % 2 == 0 else "█")
				elif b_i == filled and nl_cur > 0.03:
					bar_s += "▒" if tick_i % 2 == 0 else "░"
				else:
					bar_s += "░"
			var glitch_sym := ""
			if chase_flare > 0.25 and (tick_i % 3 == 0):
				glitch_sym = "!" if (tick_i % 2 == 0) else "#"
			var baseline_y := sz.y * 0.5 + 6.0
			var f_bold := mono_bold if mono_bold != null else mono_font
			var left_str := tag_left + glitch_sym
			var db_val := clampi(int(round(nl_cur * 96.0)), 0, 99)
			var db_str := "%02d dB" % db_val
			var bar_w := mono_font.get_string_size(bar_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			var db_w := f_bold.get_string_size(db_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			var bar_x := roundf((sz.x - bar_w) * 0.5)
			draw_string(f_bold, Vector2(10.0, baseline_y), left_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(trace_col, 0.94))
			draw_string(mono_font, Vector2(bar_x, baseline_y), bar_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(trace_col, 0.92))
			draw_string(f_bold, Vector2(sz.x - 10.0 - db_w, baseline_y), db_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, trace_col)


class AsciiCctvStampControl extends Control:
	# Compact FNAF 3 x НИИ-07 animated ASCII CCTV camera/signal stamp (replaces minimap — ZERO radar!)
	var mono_font: Font = null
	var mono_bold: Font = null
	var time_sec: float = 0.0
	var match_sec: float = 0.0
	var glitch_level: float = 0.0
	var reduce_motion: bool = false
	var _redraw_accum: float = 0.0
	const GLITCH_CHARS := ["░", "▒", "▓", "#", "%", "/", ":", "?"]

	func _init() -> void:
		custom_minimum_size = Vector2(198, 56)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func tick(delta: float, p_glitch: float, p_reduce_motion: bool) -> void:
		reduce_motion = p_reduce_motion
		glitch_level = clampf(p_glitch, 0.0, 1.0)
		if not reduce_motion:
			time_sec += delta
		match_sec += delta
		_redraw_accum += delta
		if _redraw_accum >= 0.095:
			_redraw_accum = 0.0
			queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 40.0 or sz.y < 24.0:
			return
		var f_reg := mono_font if mono_font != null else ThemeDB.fallback_font
		var f_bld := mono_bold if mono_bold != null else f_reg
		var tick_i := int(floor(time_sec * 10.0))
		var is_burst := (not reduce_motion) and ((tick_i % 23 == 0) or (glitch_level > 0.25 and tick_i % 3 == 0))
		var jitter_x := 0.0
		if is_burst:
			jitter_x = float(((tick_i * 7) % 5) - 2) * (1.2 + glitch_level * 2.4)

		var bg_c := COL_PANEL.lerp(Color(0.22, 0.04, 0.04, 0.90), glitch_level * 0.55)
		var brd_c := COL_RULE_STRONG.lerp(COL_SIGNAL, glitch_level)
		draw_rect(Rect2(Vector2.ZERO, sz), bg_c, true)
		draw_rect(Rect2(Vector2.ZERO, sz), brd_c, false, 1.0)

		# Subtle scanlines + ASCII double corners
		var sy := 4.0
		while sy < sz.y - 2.0:
			draw_line(Vector2(2.0, sy), Vector2(sz.x - 2.0, sy), Color(COL_SODIUM, 0.05), 1.0)
			sy += 4.0
		var corner_c := COL_SIGNAL if glitch_level > 0.35 else COL_SODIUM
		draw_string(f_bld, Vector2(2.0, 11.0), "╔", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, corner_c)
		draw_string(f_bld, Vector2(sz.x - 10.0, 11.0), "╗", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, corner_c)
		draw_string(f_bld, Vector2(2.0, sz.y - 3.0), "╚", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, corner_c)
		draw_string(f_bld, Vector2(sz.x - 10.0, sz.y - 3.0), "╝", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, corner_c)

		# Line 1: blinking ● REC + CAM::NII-07
		var blink_on := reduce_motion or ((int(floor(time_sec * 2.0)) % 2) == 0)
		var rec_col := COL_SIGNAL if blink_on else Color(COL_SIGNAL, 0.22)
		draw_circle(Vector2(17.0 + jitter_x, 19.0), 3.6, rec_col)
		var cam_txt := "REC  CAM::07"
		if is_burst:
			var gch: String = GLITCH_CHARS[(tick_i * 3) % GLITCH_CHARS.size()]
			cam_txt = "REC  C" + gch + "M::0" + GLITCH_CHARS[(tick_i * 5 + 2) % GLITCH_CHARS.size()]
		draw_string(f_bld, Vector2(26.0 + jitter_x, 23.0), cam_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_PAPER if glitch_level < 0.35 else COL_SIGNAL)

		# Line 2: live animated ASCII signal wave + elapsed shift timer
		var mins := int(match_sec) / 60
		var secs := int(match_sec) % 60
		var sig := ""
		var glyphs := ["░", "▒", "▓", "█", "▓", "▒"]
		for i in range(7):
			var gi := (i + tick_i) % glyphs.size()
			if glitch_level > 0.30 and ((i + tick_i) % 2 == 0):
				sig += GLITCH_CHARS[(i * 3 + tick_i) % GLITCH_CHARS.size()]
			else:
				sig += glyphs[gi]
		var line2 := "%s  %02d:%02d" % [sig, mins, secs]
		var l2_col := COL_SIGNAL if glitch_level > 0.35 else COL_SODIUM
		draw_string(f_reg, Vector2(14.0 - jitter_x * 0.6, 42.0), line2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(l2_col, 0.88))


class AsciiGlitchOverlay extends Control:
	# Lightweight animated ASCII glitch micro-tears & surveillance viewfinder corner ticks (both menu & gameplay)
	var mono_font: Font = null
	var time_sec: float = 0.0
	var intensity: float = 0.0
	var reduce_motion: bool = false
	var _redraw_accum: float = 0.0
	const FRAGS := [
		"░░▒▒▓", "▓▒░", "//0x07", "::SIG::", "NII-07", "ERR_DB",
		"╠══╣", "┼─┤", "█▓▒░", "CH::07", "0x7F", "▓▓░", "░▒▓█"
	]

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func tick(delta: float, p_intensity: float, p_reduce_motion: bool) -> void:
		reduce_motion = p_reduce_motion
		intensity = clampf(p_intensity, 0.0, 1.0)
		if reduce_motion:
			return
		time_sec += delta
		_redraw_accum += delta
		if _redraw_accum >= 0.085:
			_redraw_accum = 0.0
			queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x < 64.0 or sz.y < 64.0:
			return
		var fnt := mono_font if mono_font != null else ThemeDB.fallback_font
		var c_base := COL_SIGNAL if intensity > 0.35 else COL_SODIUM

		# Subtle ASCII corner viewfinder brackets framing the entire screen
		var frame_c := Color(c_base, 0.24 + intensity * 0.36)
		draw_string(fnt, Vector2(6.0, 14.0), "┌─", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, frame_c)
		draw_string(fnt, Vector2(sz.x - 24.0, 14.0), "─┐", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, frame_c)
		draw_string(fnt, Vector2(6.0, sz.y - 6.0), "└─", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, frame_c)
		draw_string(fnt, Vector2(sz.x - 24.0, sz.y - 6.0), "─┘", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, frame_c)

		if reduce_motion:
			return

		var tick_i := int(floor(time_sec * 12.0))
		# Calm ambient: 1-2 brief micro-glitches every few ticks; Chase/Loud: 6-10 active ASCII glitch tears!
		var active_burst := (intensity > 0.12) or ((tick_i % 19) < 3)
		if not active_burst:
			return
		var count := 2 if intensity <= 0.12 else clampi(int(round(lerpf(3.0, 9.0, intensity))), 3, 9)
		for i in range(count):
			var h1 := (tick_i * 37 + i * 73 + 11) % 97
			var h2 := (tick_i * 53 + i * 29 + 7) % 89
			var nx := float(h1) / 97.0
			var ny := float(h2) / 89.0
			# Keep center 48% clear of text clutter so gameplay aiming stays 100% crisp
			if nx > 0.26 and nx < 0.74 and ny > 0.26 and ny < 0.74:
				ny = ny * 0.35 if (i % 2 == 0) else 1.0 - (1.0 - ny) * 0.35
			var px := nx * (sz.x - 90.0) + 12.0
			var py := ny * (sz.y - 24.0) + 18.0
			var frag: String = FRAGS[(h1 + h2 + i) % FRAGS.size()]
			var alpha := lerpf(0.14, 0.52, intensity) * (0.65 + 0.35 * float((tick_i + i) % 2))
			var col := COL_SIGNAL if (intensity > 0.30 and (i % 2 == 0)) else COL_SODIUM
			# Phosphor ghost offset for genuine CRT glitch look
			draw_string(fnt, Vector2(px + 2.0, py), frag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(COL_COLD, alpha * 0.45))
			draw_string(fnt, Vector2(px, py), frag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col, alpha))


class ChaseInterferenceOverlay extends Control:
	var mono_font: Font = null
	var intensity: float = 0.0
	var proximity: float = 0.0
	var pulse_time: float = 0.0
	var reduce_motion: bool = false
	var _redraw_accum: float = 0.0
	var _was_visible: bool = false
	const CHASE_ASCII := [
		"▓▓▓ ERR::LISTENER_07_PROXIMITY ▒▒▒",
		"/// SIGNAL_CORRUPT [0x7F] ///",
		"░░░ AUDIO_SPIKE :: BREAK_LOS ░░░",
		"█████▒▒▒░░░ SYSTEM_BREACH ░░░▒▒▒"
	]

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func update_state(delta: float, p_intensity: float, p_proximity: float, p_pulse_time: float, p_reduce_motion: bool) -> void:
		intensity = clampf(p_intensity, 0.0, 1.0)
		proximity = clampf(p_proximity, 0.0, 1.0)
		pulse_time = p_pulse_time
		reduce_motion = p_reduce_motion
		visible = intensity > 0.005 and not reduce_motion
		if visible:
			_redraw_accum += delta
			if not _was_visible or _redraw_accum >= 0.06:
				_redraw_accum = 0.0
				_was_visible = true
				queue_redraw()
		else:
			_was_visible = false
			_redraw_accum = 0.0

	func _draw() -> void:
		if intensity <= 0.005 or reduce_motion:
			return
		var sz := size
		if sz.x < 16.0 or sz.y < 16.0:
			return

		var pulse := 0.5 + 0.5 * sin(pulse_time * 9.5)
		var fast_flick := 0.5 + 0.5 * sin(pulse_time * 31.0 + cos(pulse_time * 17.0))

		# Erratic horizontal signal-interference panic bars & dark/crimson tears (capped at 8)
		var phase := int(floor(pulse_time * 18.0))
		var tear_count := clampi(int(round(lerpf(4.0, 8.0, proximity))), 4, 8)
		for i in range(tear_count):
			var seed_v := (i * 53 + phase * 29) % 101
			var y_norm := float(seed_v) / 101.0
			if y_norm > 0.36 and y_norm < 0.64:
				y_norm = y_norm * 0.45 if (i % 2 == 0) else 1.0 - (1.0 - y_norm) * 0.45
			var bar_y := y_norm * sz.y
			var bar_h := 1.5 + float((i + phase) % 3) * 1.4
			var bar_w := sz.x * lerpf(0.28, 0.96, float((seed_v * 7) % 19) / 18.0)
			var x_off := float(((i * 19 + phase * 11) % 31) - 15) * 3.5
			if (i + phase) % 3 == 0:
				var dark_a := intensity * (0.18 + 0.22 * proximity) * (0.6 + 0.4 * fast_flick)
				draw_rect(Rect2(clampf(x_off, 0.0, sz.x * 0.4), bar_y, bar_w, bar_h), Color(COL_INK.r, COL_INK.g, COL_INK.b, dark_a), true)
			else:
				var sig_a := intensity * (0.10 + 0.22 * proximity) * (0.55 + 0.45 * fast_flick)
				draw_rect(Rect2(clampf(x_off, 0.0, sz.x * 0.4), bar_y, bar_w, bar_h), Color(COL_SIGNAL.r, COL_SIGNAL.g, COL_SIGNAL.b, sig_a), true)
				if i < 4 and mono_font != null:
					var msg: String = CHASE_ASCII[(i + phase) % CHASE_ASCII.size()]
					draw_string(mono_font, Vector2(clampf(x_off + 24.0, 18.0, sz.x * 0.55), bar_y - 2.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(COL_SIGNAL, clampf(sig_a * 1.45, 0.0, 0.78)))

		# Pulsing red corner panic brackets synced to proximity
		var inset := lerpf(28.0, 14.0, proximity)
		var br_len := lerpf(22.0, 42.0, proximity)
		var br_a := intensity * (0.35 + 0.45 * pulse) * lerpf(0.65, 1.0, proximity)
		var br_col := Color(COL_SIGNAL.r, COL_SIGNAL.g, COL_SIGNAL.b, clampf(br_a, 0.0, 0.92))
		var br_w := lerpf(1.6, 2.8, proximity)
		var x0 := inset
		var y0 := inset
		var x1 := sz.x - inset
		var y1 := sz.y - inset
		draw_line(Vector2(x0, y0 + br_len), Vector2(x0, y0), br_col, br_w)
		draw_line(Vector2(x0, y0), Vector2(x0 + br_len, y0), br_col, br_w)
		draw_line(Vector2(x1 - br_len, y0), Vector2(x1, y0), br_col, br_w)
		draw_line(Vector2(x1, y0), Vector2(x1, y0 + br_len), br_col, br_w)
		draw_line(Vector2(x0, y1 - br_len), Vector2(x0, y1), br_col, br_w)
		draw_line(Vector2(x0, y1), Vector2(x0 + br_len, y1), br_col, br_w)
		draw_line(Vector2(x1 - br_len, y1), Vector2(x1, y1), br_col, br_w)
		draw_line(Vector2(x1, y1 - br_len), Vector2(x1, y1), br_col, br_w)


var player: ListenerPlayer = null
var minimap: LoSMinimapControl = null
var _ascii_cctv_stamp: AsciiCctvStampControl = null
var _ascii_glitch_overlay: AsciiGlitchOverlay = null
var _transmission := 0
var _radio_wait := 0.0

# Typography & Theme
var _theme: Theme
var _font_display: Font
var _font_display_md: Font
var _font_sans: Font
var _font_sans_bold: Font
var _font_mono: Font
var _font_mono_bold: Font

# Root layers
var _post_fx_layer: CanvasLayer
var _post_fx_rect: ColorRect
var _post_fx_mat: ShaderMaterial
var _post_fx_time: float = 0.0
var _danger_overlay: ColorRect
var _visor_damage: float = 0.0
var _chase_panic_overlay: Control
var _chase_vignette: TextureRect
var _chase_interference: ChaseInterferenceOverlay
var _chase_intensity: float = 0.0
var _chase_prox: float = 0.0
var _chase_pulse_t: float = 0.0
var _wakeup_overlay: Control
var _wakeup_timer: float = 0.0
var _wakeup_duration: float = 2.5
var _modal_scrim: ColorRect
var _black_curtain: ColorRect
var _curtain_title: Label
var _curtain_sub: Label

var _menu_root: Control
var _hud_root: Control
var _safe_modal: PanelContainer
var _pause_modal: PanelContainer
var _end_modal: PanelContainer

# --- Main Menu widgets ---
var _menu_title_lbl: Label
var _menu_sub_lbl: Label
var _record_lbl: Label
var _record_plate: PanelContainer
var _btn_nav_solo: Button
var _btn_nav_coop: Button
var _btn_nav_settings: Button
var _btn_nav_how: Button
var _btn_nav_quit: Button
var _active_menu_tab: String = ""

var _card_solo: PanelContainer
var _diff_title_lbl: Label
var _diff_btns: Array[Button] = []
var _btn_begin_solo: Button

const CoopBrowser := preload("res://scripts/ui/coop_browser.gd")
const AndroidDevice := preload("res://scripts/autoload/android_device.gd")
var _card_coop: CoopBrowser

var _card_settings: PanelContainer
var _settings_contents: VBoxContainer
var _set_title_lbl: Label
var _lbl_sens: Label
var _val_sens_lbl: Label
var _slider_sens: HSlider
var _lbl_vol: Label
var _val_vol_lbl: Label
var _slider_vol: HSlider
const TouchSlider := preload("res://scripts/ui/touch_slider.gd")
const VoiceSettings := preload("res://scripts/ui/voice_settings.gd")
var _btn_mic_mode: Button
var _menu_voice: VoiceSettings
var _pause_voice: VoiceSettings
var _pause_voice_title: Label
var _pause_mic_mode: Button
var _pause_main_view: VBoxContainer
var _pause_settings_view: VBoxContainer
var _pause_how_view: VBoxContainer
var _pause_settings_title: Label
var _pause_how_title: Label
var _btn_pause_settings: Button
var _btn_pause_how: Button
var _btn_pause_settings_back: Button
var _btn_pause_how_back: Button
var _pause_tab_general: Button
var _pause_tab_mic: Button
var _pause_gen_box: VBoxContainer
var _pause_mic_box: VBoxContainer
var _pause_lbl_sens: Label
var _pause_val_sens: Label
var _pause_slider_sens: HSlider
var _pause_lbl_vol: Label
var _pause_val_vol: Label
var _pause_slider_vol: HSlider
var _pause_mic_mode_btns: Array[Button] = []
var _pause_subview: String = "main"
var _pause_settings_tab: String = "general"
var _btn_gyro: Button
var _btn_haptics: Button
var _btn_reduce_motion: Button
var _btn_lang: Button
var _btn_rate_game: Button
var _btn_replay_tutorial: Button

var _card_how: PanelContainer
var _how_title_lbl: Label
var _how_body_lbl: Label
var _manual_key_rows: Array[Dictionary] = []
var _manual_keys_grid: GridContainer
const Sketch = preload("res://scripts/ui/field_sketch.gd")
var _how_sketch: Sketch
var _tut_sketch: Sketch
var _how_page := 1
var _how_index: Label
var _page_buttons: Array[Button] = []
var _welcome: ColorRect
var _menu_nav: Control
var _monster_window: Control

# --- Diegetic In-Game HUD widgets ---
var _btn_pause: Button
var _btn_dossier: Button
var _btn_chat: Button
var _chat_unread: bool = false
var _chat_panel: PanelContainer
var _chat_input: LineEdit
var _chat_send_btn: Button
var _chat_close_btn: Button
var _chat_feed_box: VBoxContainer
var _chat_entries: Array[Dictionary] = []
var _heat_vert_ctrl: Control
var _last_drawn_heat: float = -1.0
var _last_drawn_bat: float = -1.0
var _last_drawn_flash_on: bool = false
var _sector_lbl: Label
var _sector_text: String = ""
var _dossier_card: PanelContainer
var _dossier_pinned: bool = false
var _dossier_peek_timer: float = 0.0
var _seals_done_count: int = 0
var _obj_done_flags: Array[bool] = [false, false, false, false]
var _obj_header_lbl: Label
var _obj_rows: Dictionary = {}
var _obj_boxes: Dictionary = {}
var _dossier_code_lbl: Label

var _top_status_bar: PanelContainer
var _top_bar_style: StyleBoxFlat
var _acoustic_scope: AcousticScopeControl
var _status_pill: PanelContainer
var _status_pill_style: StyleBoxFlat
var _stalker_alert_lbl: Label
var _status_accent: Color = COL_RULE_STRONG
var _status_is_urgent: bool = false
var _last_top_bar_border_col: Color = Color(-1, -1, -1, -1)
var _last_top_bar_bg_col: Color = Color(-1, -1, -1, -1)
var _last_top_bar_border_w: int = -1
var _last_status_txt: String = ""
var _last_status_col: Color = Color(-1, -1, -1, -1)
var _last_pill_bg: Color = Color(-1, -1, -1, -1)
var _last_pill_border: Color = Color(-1, -1, -1, -1)
var _last_pill_border_w: int = -1

var _heat_bar: ProgressBar

var _reticle_dot: ColorRect
var _reticle_canvas: Control
var _reticle_gap: float = 6.0
var _reticle_target_gap: float = 6.0
var _reticle_active: bool = false
var _last_drawn_reticle_gap: float = -1.0
var _last_drawn_reticle_active: bool = false
var _last_reticle_dot_active: int = -1

var _prompt_box: PanelContainer
var _prompt_icon: TextureRect
var _prompt_lbl: Label
var _prompt_dt_hint_lbl: Label
var _spectator_bar: PanelContainer
var _btn_spectate_next: Button
var _spectate_target_name: String = ""

var _toast_plate: PanelContainer
var _toast_lbl: Label
var _held_item_lbl: Label
var _slot_btns: Array[Button] = []
var _slot_icons: Array[TextureRect] = []
var _slot_nums: Array[Label] = []

# Field Orientation Tutorial Card
var _tut_card: PanelContainer
var _tut_header_lbl: Label
var _tut_step_lbl: Label
var _tut_body_lbl: Label
var _tut_next_btn: Button
var _tut_skip_btn: Button
var _tut_active: bool = false
var _page_time := 0.0
var _tut_step: int = 0

# Mobile Touch Controls
var _is_touch_device: bool = false
var _touch_controls_visible: bool = false
var _joy_base: Control
var _joy_knob: Control
var _joy_sprinting: bool = false
const ACTION_SIZE := Vector2(88, 88)
const FLASH_SIZE := Vector2(78, 188)
const HUD_BUTTON_OPACITY := 0.5
const THUMB_ORIGIN := Vector2(-298, -206)
const ACTION_PITCH := 100.0
var _btn_sprint: Button
var _btn_fan: Button
var _btn_flashlight: Button
var _btn_crouch: Button
var _btn_drop: Button
var _btn_ptt: Button
var _btn_mic_hud: Button
var _mic_hud_icon: TextureRect
var _mic_touch_idx := -1
var _joy_moved_since_touch: bool = false

# Double-Tap Ripple Indicator
var _tap_ripple_ctrl: Control
var _tap_ripple_pos: Vector2 = Vector2.ZERO
var _tap_ripple_timer: float = 0.0

# Safe Keypad Modal
var _safe_title_lbl: Label
var _safe_display_lbl: Label
var relay_pending := false
var _safe_hint_lbl: Label
var _safe_entered: String = ""

# Pause & End Modals
var _pause_title_lbl: Label
var _btn_resume: Button
var _btn_pause_invite: Button
var _btn_restart: Button
var _btn_to_menu: Button

var _end_title_lbl: Label
var _end_sub_lbl: Label
var _btn_play_again: Button
var _btn_end_share: Button
var _btn_end_rate: Button
var _btn_end_menu: Button
var _match_peak_db: int = 18
var _end_last_victory: bool = false
var _end_last_elapsed: float = 0.0

# Runtime state
var _joy_touch_idx: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _look_touch_idx: int = -1
var _look_touch_start_pos: Vector2 = Vector2.ZERO
var _look_touch_start_time: float = 0.0
var _look_touch_moved: float = 0.0
var _last_tap_time: float = -10.0
var _last_tap_pos: Vector2 = Vector2.ZERO
var _toast_timer: float = 0.0
var _danger_pulse: float = 0.0
var _status_pulse_t: float = 0.0


func _ready() -> void:
	layer = 10
	_load_fonts_and_build_theme()
	_build_all_ui()
	get_viewport().size_changed.connect(_restore_touch)
	Loc.language_changed.connect(func(_l: String): refresh_texts())
	AcousticBus.mic_state_changed.connect(_on_mic_state_changed)
	NetRelay.room_joined.connect(func(_code, _host): _sync_menu_mic())
	NetRelay.room_left.connect(func(_reason): _sync_menu_mic())
	if OS.has_environment("ECHO7_OPEN_COOP"):
		_switch_menu_card.call_deferred("coop")
	refresh_texts()


func _get_reduce_motion() -> bool:
	return bool(SaveState.get("reduce_motion"))


func _set_reduce_motion(val: bool) -> void:
	SaveState.set("reduce_motion", val)
	SaveState.save_profile()


func _load_font_safe(path: String, fallback: Font) -> Font:
	if ResourceLoader.exists(path):
		var f := load(path) as Font
		if f != null:
			f.fallbacks = [preload("res://assets/fonts/IBMPlexSansArabic-Medium.ttf")]
			return f
	return fallback


func _make_slider_grabber_tex(col: Color, sz: Vector2i) -> ImageTexture:
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(col)
	for x in range(sz.x):
		img.set_pixel(x, 0, COL_INK)
		img.set_pixel(x, sz.y - 1, COL_INK)
	for y in range(sz.y):
		img.set_pixel(0, y, COL_INK)
		img.set_pixel(sz.x - 1, y, COL_INK)
	return ImageTexture.create_from_image(img)


func _load_fonts_and_build_theme() -> void:
	var sys_fb := ThemeDB.fallback_font
	_font_sans = _load_font_safe("res://assets/fonts/IBMPlexSans-Regular.ttf", sys_fb)
	_font_sans_bold = _load_font_safe("res://assets/fonts/IBMPlexSans-SemiBold.ttf", _font_sans)
	_font_mono = _load_font_safe("res://assets/fonts/IBMPlexMono-Regular.ttf", _font_sans)
	_font_mono_bold = _load_font_safe("res://assets/fonts/IBMPlexMono-SemiBold.ttf", _font_mono)

	var oswald_base := _load_font_safe("res://assets/fonts/Oswald-Variable.ttf", _font_sans_bold)
	var fv_disp := FontVariation.new()
	fv_disp.base_font = oswald_base
	fv_disp.variation_opentype = {"wght": 650}
	fv_disp.fallbacks = oswald_base.fallbacks
	fv_disp.spacing_glyph = 2
	_font_display = fv_disp

	var fv_disp_md := FontVariation.new()
	fv_disp_md.base_font = oswald_base
	fv_disp_md.variation_opentype = {"wght": 550}
	fv_disp_md.fallbacks = oswald_base.fallbacks
	fv_disp_md.spacing_glyph = 1
	_font_display_md = fv_disp_md

	_theme = Theme.new()
	_theme.default_font = _font_sans
	_theme.default_font_size = 16
	_theme.set_type_variation(&"VoiceLabel", &"Label")
	_theme.set_color("font_color", &"VoiceLabel", COL_PAPER)
	_theme.set_type_variation(&"VoicePercent", &"Label")
	_theme.set_font_size("font_size", &"VoiceLabel", 19)
	_theme.set_font_size("font_size", &"VoicePercent", 19)
	_theme.set_color("font_color", &"VoicePercent", COL_SODIUM)
	_theme.set_font("font", &"VoicePercent", _font_mono_bold)

	# LineEdit styling (recessed ink input + sodium focus/caret)
	var le_norm := _make_box(COL_INK, COL_RULE_STRONG, 2, 12, 9, 1)
	var le_focus := _make_box(COL_INK, COL_SODIUM, 2, 12, 9, 1)
	var le_ro := _make_box(COL_PANEL, COL_RULE, 2, 12, 9, 1)
	_theme.set_stylebox("normal", "LineEdit", le_norm)
	_theme.set_stylebox("focus", "LineEdit", le_focus)
	_theme.set_stylebox("read_only", "LineEdit", le_ro)
	_theme.set_color("font_color", "LineEdit", COL_PAPER)
	_theme.set_color("font_placeholder_color", "LineEdit", COL_PAPER_MUTE)
	_theme.set_color("caret_color", "LineEdit", COL_SODIUM)
	_theme.set_color("selection_color", "LineEdit", Color(COL_SODIUM, 0.30))
	_theme.set_font("font", "LineEdit", _font_sans)
	_theme.set_font_size("font_size", "LineEdit", 16)

	# HSlider styling (Soviet hardware fader rail + square metal thumb)
	var sl_bg := _make_box(COL_INK, COL_RULE_STRONG, 1, 0, 0, 1)
	sl_bg.content_margin_top = 5
	sl_bg.content_margin_bottom = 5
	var sl_hi := _make_box(Color(COL_SODIUM, 0.42), COL_SODIUM, 1, 0, 0, 0)
	sl_hi.content_margin_top = 5
	sl_hi.content_margin_bottom = 5
	var sl_area := _make_box(Color(COL_PAPER_DIM, 0.25), Color.TRANSPARENT, 1, 0, 0, 0)
	sl_area.content_margin_top = 5
	sl_area.content_margin_bottom = 5
	_theme.set_stylebox("slider", "HSlider", sl_bg)
	_theme.set_stylebox("grabber_area", "HSlider", sl_area)
	_theme.set_stylebox("grabber_area_highlight", "HSlider", sl_hi)
	_theme.set_icon("grabber", "HSlider", _make_slider_grabber_tex(COL_PAPER, Vector2i(14, 22)))
	_theme.set_icon("grabber_highlight", "HSlider", _make_slider_grabber_tex(COL_SODIUM, Vector2i(16, 24)))

	# Scrollbar styling
	var sb_track := _make_box(COL_INK, COL_RULE, 0, 3, 3, 1)
	var sb_grab := _make_box(COL_PAPER_MUTE, Color.TRANSPARENT, 1, 0, 0, 0)
	var sb_grab_hi := _make_box(COL_SODIUM, Color.TRANSPARENT, 1, 0, 0, 0)
	_theme.set_stylebox("scroll", "VScrollBar", sb_track)
	_theme.set_stylebox("grabber", "VScrollBar", sb_grab)
	_theme.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hi)
	_theme.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hi)


func bind_player(p: ListenerPlayer) -> void:
	player = p
	if not player.inventory_changed.is_connected(refresh_inventory_bar):
		player.inventory_changed.connect(refresh_inventory_bar)
	if not player.consumable_used.is_connected(show_toast_key):
		player.consumable_used.connect(show_toast_key)
	if not player.toggle_dossier_requested.is_connected(_toggle_dossier_pinned):
		player.toggle_dossier_requested.connect(_toggle_dossier_pinned)
	refresh_inventory_bar()


func bind_minimap_world(
	p_monster: MonsterDirector,
	p_remotes: Dictionary,
	p_wall_segs: Array[Dictionary],
	p_doors: Array[Dictionary],
	p_vents: Dictionary
) -> void:
	if minimap != null:
		minimap.configure_map(player, p_monster, p_remotes, p_wall_segs, p_doors, p_vents)


func _anchor_box(c: Control, ax0: float, ay0: float, ax1: float, ay1: float, ox0: float, oy0: float, ox1: float, oy1: float) -> void:
	c.anchor_left = ax0
	c.anchor_top = ay0
	c.anchor_right = ax1
	c.anchor_bottom = ay1
	c.offset_left = ox0
	c.offset_top = oy0
	c.offset_right = ox1
	c.offset_bottom = oy1


func _make_box(bg: Color, border: Color, radius: int = 0, pad_x: int = 16, pad_y: int = 11, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	# Crisp 0..1px retro military/CRT terminal corners on panels/buttons, while preserving circular knobs (radius > 12)
	s.set_corner_radius_all(mini(radius, 1) if radius <= 12 else radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _attach_corner_ticks(ctrl: Control, col: Color = COL_RULE_STRONG, len_px: float = 9.0, inset: float = 1.0) -> void:
	if OS.get_name() == "Android":
		return
	ctrl.set_meta("tick_color", col)
	if not ctrl.has_meta("ticks_connected"):
		ctrl.set_meta("ticks_connected", true)
		ctrl.draw.connect(_on_draw_corner_ticks.bind(ctrl, len_px, inset))
	ctrl.queue_redraw()


func _set_corner_tick_color(ctrl: Control, col: Color) -> void:
	if OS.get_name() == "Android":
		return
	if is_instance_valid(ctrl):
		var prev: Color = ctrl.get_meta("tick_color", Color(-1, -1, -1, -1))
		if prev.is_equal_approx(col):
			return
		ctrl.set_meta("tick_color", col)
		ctrl.queue_redraw()


func _on_draw_corner_ticks(ctrl: Control, len_px: float, inset: float) -> void:
	var sz := ctrl.size
	if sz.x < 16.0 or sz.y < 16.0:
		return
	var col: Color = ctrl.get_meta("tick_color", COL_RULE_STRONG)
	if col.a <= 0.01:
		return
	var x0 := inset
	var y0 := inset
	var x1 := sz.x - inset
	var y1 := sz.y - inset
	var l := minf(len_px, minf(sz.x, sz.y) * 0.28)
	var w := 1.8
	# Subtle retro CRT scanlines + ASCII double-line corner glyphs across terminal panels
	if sz.y >= 44.0:
		var scan_col := Color(COL_SODIUM.r, COL_SODIUM.g, COL_SODIUM.b, 0.038)
		var sy := 4.0
		while sy < sz.y - 4.0:
			ctrl.draw_line(Vector2(2.0, sy), Vector2(sz.x - 2.0, sy), scan_col, 1.0)
			sy += 5.0
	if _font_mono_bold != null and sz.x >= 96.0 and sz.y >= 36.0:
		ctrl.draw_string(_font_mono_bold, Vector2(x0 + 2.0, y0 + 11.0), "╔", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		ctrl.draw_string(_font_mono_bold, Vector2(x1 - 10.0, y0 + 11.0), "╗", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		ctrl.draw_string(_font_mono_bold, Vector2(x0 + 2.0, y1 - 3.0), "╚", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		ctrl.draw_string(_font_mono_bold, Vector2(x1 - 10.0, y1 - 3.0), "╝", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		# Subtle ASCII phosphor divider pips along top border
		var mid_x := sz.x * 0.5
		ctrl.draw_string(_font_mono, Vector2(mid_x - 16.0, y0 + 10.0), "░▒▓▒░", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(col, 0.45))
	else:
		ctrl.draw_line(Vector2(x0, y0 + l), Vector2(x0, y0), col, w)
		ctrl.draw_line(Vector2(x0, y0), Vector2(x0 + l, y0), col, w)
		ctrl.draw_line(Vector2(x1 - l, y0), Vector2(x1, y0), col, w)
		ctrl.draw_line(Vector2(x1, y0), Vector2(x1, y0 + l), col, w)
		ctrl.draw_line(Vector2(x0, y1 - l), Vector2(x0, y1), col, w)
		ctrl.draw_line(Vector2(x0, y1), Vector2(x0 + l, y1), col, w)
		ctrl.draw_line(Vector2(x1 - l, y1), Vector2(x1, y1), col, w)
		ctrl.draw_line(Vector2(x1, y1 - l), Vector2(x1, y1), col, w)


func _style_button(btn: Button, primary_cta: bool = false, selected: bool = false) -> void:
	var focus_box := _make_box(Color.TRANSPARENT, COL_SODIUM, 0, 16, 11, 1)
	btn.add_theme_stylebox_override("focus", focus_box)
	if primary_cta:
		# Illuminated Soviet olive-phosphor FNAF 3 terminal CTA key (replaces bright orange SaaS bar!)
		var cta_norm := _make_box(Color(0.165, 0.270, 0.115, 0.96), COL_SODIUM, 0, 18, 12, 2)
		var cta_hov := _make_box(Color(0.240, 0.390, 0.165, 0.98), Color(0.80, 0.96, 0.52, 1.0), 0, 18, 12, 2)
		var cta_prs := _make_box(Color(0.115, 0.195, 0.080, 0.98), COL_SODIUM, 0, 18, 12, 2)
		var cta_dis := _make_box(COL_PANEL, COL_RULE, 0, 18, 12, 1)
		btn.add_theme_stylebox_override("normal", cta_norm)
		btn.add_theme_stylebox_override("hover", cta_hov)
		btn.add_theme_stylebox_override("pressed", cta_prs)
		btn.add_theme_stylebox_override("disabled", cta_dis)
		btn.add_theme_color_override("font_color", Color(0.90, 0.97, 0.78, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.96, 1.0, 0.88, 1.0))
		btn.add_theme_color_override("font_pressed_color", COL_SODIUM)
		btn.add_theme_color_override("font_disabled_color", COL_PAPER_MUTE)
		btn.add_theme_font_override("font", _font_mono_bold)
		btn.add_theme_font_size_override("font_size", 21)
	else:
		var bg := COL_PANEL_HI if selected else COL_PANEL
		var brd := Color(COL_SODIUM, 0.90) if selected else COL_RULE_STRONG
		btn.add_theme_stylebox_override("normal", _make_box(bg, brd, 0, 16, 11, 2 if selected else 1))
		btn.add_theme_stylebox_override("hover", _make_box(COL_PANEL_HI, Color(COL_SODIUM, 0.72), 0, 16, 11, 1))
		btn.add_theme_stylebox_override("pressed", _make_box(Color(0.145, 0.225, 0.115, 0.98), COL_SODIUM, 0, 16, 11, 2))
		btn.add_theme_stylebox_override("disabled", _make_box(COL_INK, COL_RULE, 0, 16, 11, 1))
		btn.add_theme_color_override("font_color", COL_SODIUM if selected else COL_PAPER)
		btn.add_theme_color_override("font_hover_color", Color(0.94, 0.98, 0.84, 1.0))
		btn.add_theme_color_override("font_pressed_color", COL_SODIUM)
		btn.add_theme_color_override("font_disabled_color", COL_PAPER_MUTE)
		btn.add_theme_font_override("font", _font_mono_bold if selected else _font_mono)
		btn.add_theme_font_size_override("font_size", 19)


func _style_nav_switch(btn: Button, active: bool) -> void:
	var kind: String = str(btn.get_meta("nav_kind", "secondary"))
	var is_quit := (kind == "quit")
	var is_coop := (kind == "coop")
	var is_primary := (kind == "primary" or is_coop)
	var accent := Color("ff4b3e") if is_quit else (Color("7be098") if is_coop else Color("ff6944"))
	var ink := Color("fff5e4") if active else (Color("d9a396") if is_quit else (Color("e8e5d3") if is_primary else Color("bcc2b0")))
	btn.add_theme_font_override("font", _font_sans_bold)
	btn.add_theme_font_size_override("font_size", 26 if is_primary else 23)
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_color_override("font_color", ink)
	btn.add_theme_color_override("font_hover_color", Color("ff6e62") if is_quit else Color("fff7e8"))
	btn.add_theme_color_override("font_pressed_color", accent)

	var bg_idle := Color(0.085, 0.030, 0.028, 0.72) if is_quit else (Color(0.055, 0.078, 0.062, 0.86) if is_primary else Color(0.038, 0.055, 0.044, 0.74))
	var bg_act := Color(0.24, 0.065, 0.045, 0.88) if not is_coop else Color(0.085, 0.195, 0.125, 0.88)
	var bg_hov := Color(0.19, 0.045, 0.040, 0.88) if is_quit else (Color(0.080, 0.165, 0.110, 0.88) if is_coop else Color(0.18, 0.065, 0.045, 0.86))
	var bg_prs := Color(0.26, 0.055, 0.045, 0.94) if is_quit else (Color(0.10, 0.22, 0.14, 0.94) if is_coop else Color(0.26, 0.08, 0.05, 0.94))

	var brd_idle := Color(0.82, 0.26, 0.20, 0.30) if is_quit else (Color(0.76, 0.76, 0.62, 0.24) if is_primary else Color(0.66, 0.70, 0.58, 0.15))
	var brd_act := Color(accent.r, accent.g, accent.b, 0.82)
	var brd_hov := Color(accent.r, accent.g, accent.b, 0.62)

	var s_norm := _make_box(bg_act if active else bg_idle, brd_act if active else brd_idle, 2, 16, 0, 1)
	s_norm.content_margin_left = 16
	s_norm.content_margin_right = 16
	var s_hov := _make_box(bg_hov, brd_hov, 2, 16, 0, 1)
	s_hov.content_margin_left = 16
	s_hov.content_margin_right = 16
	var s_prs := _make_box(bg_prs, brd_act, 2, 16, 0, 1)
	s_prs.content_margin_left = 16
	s_prs.content_margin_right = 16
	btn.add_theme_stylebox_override("normal", s_norm)
	btn.add_theme_stylebox_override("hover", s_hov)
	btn.add_theme_stylebox_override("focus", s_hov)
	btn.add_theme_stylebox_override("pressed", s_prs)

	btn.set_meta("nav_active", active)
	btn.set_meta("nav_accent", accent)
	if not btn.has_meta("nav_draw_bound"):
		btn.set_meta("nav_draw_bound", true)
		btn.mouse_entered.connect(func(): menu_noise.emit())
		btn.draw.connect(func():
			var sz := btn.size
			if sz.x < 24.0 or sz.y < 16.0:
				return
			var on := btn.is_hovered() or btn.has_focus() or bool(btn.get_meta("nav_active"))
			var acc: Color = btn.get_meta("nav_accent", Color("ff6944"))
			var k: String = str(btn.get_meta("nav_kind", "secondary"))
			var y := sz.y * 0.5

			# Subtle top brushed-metal specular hairline + smooth left-to-right LED glow wash
			btn.draw_line(Vector2(2.0, 1.5), Vector2(sz.x - 2.0, 1.5), Color(1.0, 0.96, 0.86, 0.09 if on else 0.05), 1.0)
			if on:
				for step in 12:
					var t_fade := 1.0 - float(step) / 12.0
					var gx := 4.0 + float(step) * 10.0
					btn.draw_rect(Rect2(gx, 1.0, 10.0, sz.y - 2.0), Color(acc.r, acc.g, acc.b, 0.17 * t_fade * t_fade), true)

			# Vertical illuminated indicator rail on left edge
			if on:
				btn.draw_rect(Rect2(0.0, 0.0, 4.0, sz.y), acc, true)
			else:
				var rail_h := 22.0 if (k == "primary" or k == "coop") else 14.0
				btn.draw_rect(Rect2(0.0, y - rail_h * 0.5, 3.0, rail_h), Color(acc.r, acc.g, acc.b, 0.55), true)

			# Sharp corner ticks on right edge when hovered/active
			if on:
				var tk := 6.0
				btn.draw_line(Vector2(sz.x - tk - 1.0, 1.5), Vector2(sz.x - 1.5, 1.5), acc, 1.6)
				btn.draw_line(Vector2(sz.x - 1.5, 1.5), Vector2(sz.x - 1.5, tk + 1.0), acc, 1.6)
				btn.draw_line(Vector2(sz.x - tk - 1.0, sz.y - 1.5), Vector2(sz.x - 1.5, sz.y - 1.5), acc, 1.6)
				btn.draw_line(Vector2(sz.x - 1.5, sz.y - tk - 1.0), Vector2(sz.x - 1.5, sz.y - 1.5), acc, 1.6)
		)
	btn.queue_redraw()


func _send_pulse() -> void:
	if _radio_wait > 0.0 or not _menu_root.is_visible_in_tree():
		return
	_transmission = _transmission % 3 + 1
	_radio_wait = 1.0
	radio_pulsed.emit(_transmission)


func _make_drawer_header(parent: VBoxContainer, on_close: Callable, extra: Button = null) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var title_lbl := Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.uppercase = true
	title_lbl.add_theme_font_override("font", _font_display)
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", COL_PAPER)
	row.add_child(title_lbl)
	if extra != null:
		row.add_child(extra)

	var close_btn := Button.new()
	close_btn.name = "CloseDrawer"
	close_btn.custom_minimum_size = Vector2(48, 48)
	close_btn.text = ""
	close_btn.add_theme_stylebox_override("normal", _make_box(COL_INK, COL_RULE_STRONG, 2, 0, 0, 1))
	close_btn.add_theme_stylebox_override("hover", _make_box(COL_PANEL_HI, COL_SODIUM, 2, 0, 0, 1))
	close_btn.add_theme_stylebox_override("pressed", _make_box(COL_PANEL_HI, COL_SIGNAL, 2, 0, 0, 1))
	close_btn.add_theme_stylebox_override("focus", _make_box(Color.TRANSPARENT, COL_SODIUM, 2, 0, 0, 1))
	close_btn.draw.connect(func():
		var c := close_btn.size * 0.5
		var col := COL_SODIUM if close_btn.is_hovered() else COL_PAPER_DIM
		close_btn.draw_line(c + Vector2(-5.5, -5.5), c + Vector2(5.5, 5.5), col, 1.6, true)
		close_btn.draw_line(c + Vector2(5.5, -5.5), c + Vector2(-5.5, 5.5), col, 1.6, true)
	)
	close_btn.pressed.connect(on_close)
	row.add_child(close_btn)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = COL_RULE
	parent.add_child(sep)
	return title_lbl


func _tween_pop_in(ctrl: Control, start_scale: float = 0.97, start_alpha: float = 0.90, dur: float = 0.20) -> void:
	if not is_instance_valid(ctrl):
		return
	if ctrl.has_meta("_pop_tween"):
		var prev_tw: Variant = ctrl.get_meta("_pop_tween")
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()
	var piv := ctrl.size * 0.5
	if piv.x < 4.0 or piv.y < 4.0:
		piv = Vector2(ctrl.offset_right - ctrl.offset_left, ctrl.offset_bottom - ctrl.offset_top) * 0.5
	if piv.x < 4.0 or piv.y < 4.0:
		piv = ctrl.custom_minimum_size * 0.5
	ctrl.pivot_offset = piv
	if _get_reduce_motion():
		ctrl.scale = Vector2.ONE
		ctrl.modulate.a = 1.0
		return
	ctrl.scale = Vector2.ONE * start_scale
	ctrl.modulate.a = start_alpha
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_EXPO)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "scale", Vector2.ONE, dur)
	tw.tween_property(ctrl, "modulate:a", 1.0, dur)
	ctrl.set_meta("_pop_tween", tw)


func _set_visor_damage(amount: float) -> void:
	if _visor_damage == amount:
		return
	_visor_damage = amount
	if _post_fx_mat != null:
		_post_fx_mat.set_shader_parameter("visor_damage", amount)


func _make_chase_vignette_tex() -> ImageTexture:
	var w := 128
	var h := 72
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny := (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx := (float(x) / float(w - 1)) * 2.0 - 1.0
			var ell := sqrt(nx * nx * 1.18 + ny * ny * 1.04)
			var box_d := maxf(absf(nx), absf(ny))
			var edge := lerpf(ell, box_d, 0.35)
			var vig := clampf((edge - 0.38) / 0.62, 0.0, 1.0)
			var tunnel_a := clampf(pow(vig, 1.35) * 0.94, 0.0, 0.96)
			var rim := clampf((edge - 0.72) / 0.28, 0.0, 1.0)
			var r_col := lerpf(0.56, 0.06, rim)
			var g_col := lerpf(0.06, 0.015, rim)
			var b_col := lerpf(0.05, 0.02, rim)
			img.set_pixel(x, y, Color(r_col, g_col, b_col, tunnel_a))
	return ImageTexture.create_from_image(img)


func _build_all_ui() -> void:
	# FNAF 3 x НИИ-07 Optical Atmosphere Post-Process Layer (below HUD at layer 5 so UI stays razor-sharp)
	_post_fx_layer = CanvasLayer.new()
	_post_fx_layer.name = "Fnaf3AtmosphereLayer"
	_post_fx_layer.layer = 5
	add_child(_post_fx_layer)

	_post_fx_rect = ColorRect.new()
	_post_fx_rect.name = "AtmosphereFilter"
	_post_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_fx_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_post_fx_rect.visible = false
	if ResourceLoader.exists("res://assets/shaders/fnaf3_atmosphere.gdshader"):
		var sh := load("res://assets/shaders/fnaf3_atmosphere.gdshader") as Shader
		if sh != null:
			_post_fx_mat = ShaderMaterial.new()
			_post_fx_mat.shader = sh
			_post_fx_rect.material = _post_fx_mat
			_post_fx_rect.visible = true
	_post_fx_layer.add_child(_post_fx_rect)

	_danger_overlay = ColorRect.new()
	_danger_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_danger_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger_overlay.color = Color(0.55, 0.06, 0.05, 0.0)
	add_child(_danger_overlay)

	_chase_panic_overlay = Control.new()
	_chase_panic_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chase_panic_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chase_panic_overlay.visible = false
	add_child(_chase_panic_overlay)

	_chase_vignette = TextureRect.new()
	_chase_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chase_vignette.texture = (load("res://assets/textures/proc/ui_chase_vignette.png") as Texture2D) if ResourceLoader.exists("res://assets/textures/proc/ui_chase_vignette.png") else _make_chase_vignette_tex()
	_chase_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chase_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_chase_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chase_vignette.modulate.a = 0.0
	_chase_panic_overlay.add_child(_chase_vignette)

	_chase_interference = ChaseInterferenceOverlay.new()
	_chase_interference.mono_font = _font_mono_bold
	_chase_panic_overlay.add_child(_chase_interference)

	_build_main_menu()
	_build_gameplay_hud()

	# Global animated ASCII Glitch HUD micro-tears & viewfinder corners (above UI, mouse-ignore)
	_ascii_glitch_overlay = AsciiGlitchOverlay.new()
	_ascii_glitch_overlay.mono_font = _font_mono_bold
	add_child(_ascii_glitch_overlay)

	_wakeup_overlay = Control.new()
	_wakeup_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wakeup_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wakeup_overlay.visible = false
	_wakeup_overlay.draw.connect(_draw_wakeup_overlay)
	add_child(_wakeup_overlay)

	_modal_scrim = ColorRect.new()
	_modal_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_scrim.color = Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.72)
	_modal_scrim.visible = false
	add_child(_modal_scrim)

	_build_safe_keypad_modal()
	_build_pause_and_end_modals()

	# Holding Cage Capture Transition Curtain
	_black_curtain = ColorRect.new()
	_black_curtain.theme = _theme
	_black_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black_curtain.color = Color(0.031, 0.037, 0.034, 1.0)
	_black_curtain.visible = false
	add_child(_black_curtain)

	var cv := VBoxContainer.new()
	_anchor_box(cv, 0.5, 0.5, 0.5, 0.5, -300, -90, 300, 90)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 14)
	_black_curtain.add_child(cv)

	_curtain_title = Label.new()
	_curtain_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_curtain_title.uppercase = true
	_curtain_title.add_theme_font_override("font", _font_display)
	_curtain_title.add_theme_font_size_override("font_size", 36)
	_curtain_title.add_theme_color_override("font_color", COL_SIGNAL)
	cv.add_child(_curtain_title)

	_curtain_sub = Label.new()
	_curtain_sub.visible = false
	_curtain_sub.text = ""
	cv.add_child(_curtain_sub)


func _get_left_cutout_margin(base_px: float) -> float:
	var extra := 0.0
	if DisplayServer.get_name() != "headless":
		var vp := get_viewport()
		var win_sz := Vector2(DisplayServer.window_get_size())
		var vp_sz := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
		var sx := (vp_sz.x / win_sz.x) if win_sz.x > 1.0 else 1.0
		for rect in DisplayServer.get_display_cutouts():
			if rect.position.x <= win_sz.x * 0.25 and rect.size.x > 0.0:
				extra = maxf(extra, (rect.position.x + rect.size.x) * sx + 14.0)
	return maxf(base_px, extra)


func _build_main_menu() -> void:
	_menu_root = Control.new()
	# The menu and crew panel must stay clear of the 3D actors on the right.
	_menu_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_menu_root.theme = _theme
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_root)

	var menu_left := _get_left_cutout_margin(84.0)

	# Soft gradient scrim on left side so right 2/3 showcase live 3D Listener-07 corridor cleanly
	var grad := Gradient.new()
	grad.set_color(0, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.94))
	grad.set_color(1, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.0))
	grad.add_point(0.64, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.80))
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 256
	grad_tex.height = 8
	grad_tex.fill_from = Vector2(0.0, 0.5)
	grad_tex.fill_to = Vector2(1.0, 0.5)

	var left_shade := TextureRect.new()
	_anchor_box(left_shade, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, menu_left + 536.0, 0.0)
	left_shade.texture = grad_tex
	left_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(left_shade)

	# The observation window sits behind the drawers so their controls always win.
	var window := Control.new()
	_anchor_box(window, 0.56, 0.12, 0.94, 0.96, 0, 0, 0, 0)
	window.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	window.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_send_pulse()
		elif event is InputEventScreenTouch and event.pressed:
			_send_pulse()
	)
	_menu_root.add_child(window)
	_monster_window = window

	var left_col := VBoxContainer.new()
	_anchor_box(left_col, 0.0, 0.0, 0.0, 1.0, menu_left, 32.0, menu_left + 332.0, -20.0)
	left_col.add_theme_constant_override("separation", 8)
	_menu_root.add_child(left_col)
	_menu_nav = left_col


	_menu_title_lbl = Label.new()
	_menu_title_lbl.uppercase = true
	_menu_title_lbl.add_theme_font_override("font", _font_display)
	_menu_title_lbl.add_theme_font_size_override("font_size", 42)
	_menu_title_lbl.add_theme_color_override("font_color", Color("e2e1c9"))
	_menu_title_lbl.add_theme_constant_override("line_spacing", -28)
	_menu_title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	left_col.add_child(_menu_title_lbl)

	# Keep hidden references for localization/test compatibility without visual clutter on menu
	_menu_sub_lbl = Label.new()
	_menu_sub_lbl.visible = false
	left_col.add_child(_menu_sub_lbl)

	_record_plate = PanelContainer.new()
	_record_plate.visible = false
	left_col.add_child(_record_plate)

	_record_lbl = Label.new()
	_record_plate.add_child(_record_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	left_col.add_child(spacer)

	var nav_buttons := VBoxContainer.new()
	nav_buttons.add_theme_constant_override("separation", 12)
	left_col.add_child(nav_buttons)

	_btn_nav_solo = Button.new()
	_btn_nav_solo.custom_minimum_size = Vector2(0, 64)
	_btn_nav_solo.set_meta("nav_kind", "primary")
	_style_nav_switch(_btn_nav_solo, false)
	_btn_nav_solo.pressed.connect(func(): _switch_menu_card("" if _active_menu_tab == "solo" else "solo"))
	nav_buttons.add_child(_btn_nav_solo)

	_btn_nav_coop = Button.new()
	_btn_nav_coop.custom_minimum_size = Vector2(0, 64)
	_btn_nav_coop.set_meta("nav_kind", "coop")
	_style_nav_switch(_btn_nav_coop, false)
	_btn_nav_coop.pressed.connect(func(): _switch_menu_card("" if _active_menu_tab == "coop" else "coop"))
	nav_buttons.add_child(_btn_nav_coop)

	_btn_nav_settings = Button.new()
	_btn_nav_settings.custom_minimum_size = Vector2(0, 64)
	_btn_nav_settings.set_meta("nav_kind", "secondary")
	_style_nav_switch(_btn_nav_settings, false)
	_btn_nav_settings.pressed.connect(func(): _switch_menu_card("" if _active_menu_tab == "settings" else "settings"))
	nav_buttons.add_child(_btn_nav_settings)

	_btn_nav_how = Button.new()
	_btn_nav_how.custom_minimum_size = Vector2(0, 64)
	_btn_nav_how.set_meta("nav_kind", "secondary")
	_style_nav_switch(_btn_nav_how, false)
	_btn_nav_how.visible = false
	nav_buttons.add_child(_btn_nav_how)

	_btn_nav_quit = Button.new()
	_btn_nav_quit.custom_minimum_size = Vector2(0, 64)
	_btn_nav_quit.set_meta("nav_kind", "quit")
	_style_nav_switch(_btn_nav_quit, false)
	_btn_nav_quit.pressed.connect(_on_quit_pressed)
	_btn_nav_quit.visible = not OS.has_feature("web")
	nav_buttons.add_child(_btn_nav_quit)

	var drawer_style := _make_box(Color("0c110df5"), Color("624336"), 0, 22, 18, 1)
	var drawer_left := menu_left + 356.0

	# A) SOLO CLEARANCE DRAWER
	_card_solo = PanelContainer.new()
	_anchor_box(_card_solo, 0.0, 0.0, 0.0, 0.0, drawer_left, 46.0, drawer_left + 540.0, 540.0)
	_card_solo.add_theme_stylebox_override("panel", drawer_style)
	_attach_corner_ticks(_card_solo, Color("e06443"), 10.0, 1.0)
	_card_solo.visible = false
	_menu_root.add_child(_card_solo)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 12)
	_card_solo.add_child(sv)

	_diff_title_lbl = _make_drawer_header(sv, func(): _switch_menu_card(""))

	for d_idx in range(3):
		var db := Button.new()
		db.custom_minimum_size = Vector2(0, 62)
		db.alignment = HORIZONTAL_ALIGNMENT_LEFT
		db.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_button(db, false, d_idx == SaveState.difficulty)
		db.add_theme_font_size_override("font_size", 19)
		var captured := d_idx
		db.draw.connect(func():
			var sel := (captured == SaveState.difficulty)
			var sq := Rect2(14.0, db.size.y * 0.5 - 5.0, 10.0, 10.0)
			if sel:
				db.draw_rect(sq, Color("ff7048"), true)
			else:
				db.draw_rect(sq, COL_RULE_STRONG, false, 1.0)
		)
		db.pressed.connect(func():
			SynthAudio.play_2d("ui_click", -5.0)
			SaveState.difficulty = captured
			SaveState.save_profile()
			_refresh_diff_buttons()
		)
		sv.add_child(db)
		_diff_btns.append(db)

	var sp_s := Control.new()
	sp_s.custom_minimum_size = Vector2(0, 4)
	sv.add_child(sp_s)

	_btn_begin_solo = Button.new()
	_btn_begin_solo.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_begin_solo, true, false)
	_btn_begin_solo.add_theme_stylebox_override("normal", _make_box(Color("662019"), Color("db5736")))
	_btn_begin_solo.add_theme_stylebox_override("hover", _make_box(Color("903322"), Color("ff8351")))
	_btn_begin_solo.add_theme_font_override("font", _font_display_md)
	_btn_begin_solo.add_theme_font_size_override("font_size", 20)
	_btn_begin_solo.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -2.0)
		start_solo_requested.emit(SaveState.difficulty)
	)
	sv.add_child(_btn_begin_solo)

	_card_coop = CoopBrowser.new()
	_anchor_box(_card_coop, 0, 0, 0, 0, drawer_left, 48, 1244, 668)
	_card_coop.visible = false
	_menu_root.add_child(_card_coop)
	_card_coop.setup(self)
	_card_coop.closed.connect(func(): _switch_menu_card(""))
	_card_coop.launch.connect(func(): start_coop_match_requested.emit(SaveState.difficulty))

	# C) SETTINGS CONSOLE (Language Switch lives ONLY here)
	_card_settings = PanelContainer.new()
	_anchor_box(_card_settings, 0.0, 0.0, 0.0, 0.0, drawer_left, 22.0, drawer_left + 648.0, 698.0)
	_card_settings.add_theme_stylebox_override("panel", drawer_style)
	_attach_corner_ticks(_card_settings, Color("e06443"), 10.0, 1.0)
	_card_settings.visible = false
	_menu_root.add_child(_card_settings)

	var stv := VBoxContainer.new()
	stv.add_theme_constant_override("separation", 6)
	_settings_contents = stv
	_card_settings.add_child(stv)

	_set_title_lbl = _make_drawer_header(stv, func(): _switch_menu_card(""))

	var sens_row := HBoxContainer.new()
	stv.add_child(sens_row)
	_lbl_sens = Label.new()
	_lbl_sens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_sens.add_theme_font_size_override("font_size", 20)
	_lbl_sens.add_theme_color_override("font_color", COL_PAPER)
	sens_row.add_child(_lbl_sens)
	_val_sens_lbl = Label.new()
	_val_sens_lbl.add_theme_font_override("font", _font_mono_bold)
	_val_sens_lbl.add_theme_font_size_override("font_size", 20)
	_val_sens_lbl.add_theme_color_override("font_color", COL_SODIUM)
	sens_row.add_child(_val_sens_lbl)

	_slider_sens = TouchSlider.new()
	_slider_sens.custom_minimum_size = Vector2(0, 34)
	_slider_sens.min_value = 0.3
	_slider_sens.max_value = 2.5
	_slider_sens.step = 0.05
	_slider_sens.value = SaveState.look_sensitivity
	_slider_sens.value_changed.connect(func(v: float):
		SaveState.look_sensitivity = v
		SaveState.save_profile()
		refresh_texts()
	)
	stv.add_child(_slider_sens)

	var vol_row := HBoxContainer.new()
	stv.add_child(vol_row)
	_lbl_vol = Label.new()
	_lbl_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_vol.add_theme_font_size_override("font_size", 20)
	_lbl_vol.add_theme_color_override("font_color", COL_PAPER)
	vol_row.add_child(_lbl_vol)
	_val_vol_lbl = Label.new()
	_val_vol_lbl.add_theme_font_override("font", _font_mono_bold)
	_val_vol_lbl.add_theme_font_size_override("font_size", 20)
	_val_vol_lbl.add_theme_color_override("font_color", COL_SODIUM)
	vol_row.add_child(_val_vol_lbl)

	_slider_vol = TouchSlider.new()
	_slider_vol.custom_minimum_size = Vector2(0, 34)
	_slider_vol.min_value = 0.05
	_slider_vol.max_value = 1.2
	_slider_vol.step = 0.05
	_slider_vol.value = SaveState.master_volume
	_slider_vol.value_changed.connect(func(v: float):
		SaveState.master_volume = v
		SaveState.save_profile()
		refresh_texts()
	)
	stv.add_child(_slider_vol)

	_btn_mic_mode = _make_mic_button()
	stv.add_child(_btn_mic_mode)
	_menu_voice = VoiceSettings.new()
	stv.add_child(_menu_voice)

	var toggle_grid := GridContainer.new()
	toggle_grid.columns = 2
	toggle_grid.add_theme_constant_override("h_separation", 10)
	toggle_grid.add_theme_constant_override("v_separation", 8)
	stv.add_child(toggle_grid)

	_btn_gyro = Button.new()
	_btn_gyro.custom_minimum_size = Vector2(0, 48)
	_btn_gyro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_gyro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_button(_btn_gyro, false, SaveState.gyro_enabled)
	_btn_gyro.add_theme_font_size_override("font_size", 19)
	_btn_gyro.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		SaveState.gyro_enabled = not SaveState.gyro_enabled
		SaveState.save_profile()
		refresh_texts()
	)
	toggle_grid.add_child(_btn_gyro)

	_btn_haptics = Button.new()
	_btn_haptics.custom_minimum_size = Vector2(0, 48)
	_btn_haptics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_haptics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_button(_btn_haptics, false, SaveState.haptics_enabled)
	_btn_haptics.add_theme_font_size_override("font_size", 19)
	_btn_haptics.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		SaveState.haptics_enabled = not SaveState.haptics_enabled
		SaveState.save_profile()
		refresh_texts()
	)
	toggle_grid.add_child(_btn_haptics)

	_btn_reduce_motion = Button.new()
	_btn_reduce_motion.custom_minimum_size = Vector2(0, 48)
	_btn_reduce_motion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_reduce_motion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_button(_btn_reduce_motion, false, _get_reduce_motion())
	_btn_reduce_motion.add_theme_font_size_override("font_size", 19)
	_btn_reduce_motion.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_reduce_motion(not _get_reduce_motion())
		refresh_texts()
	)
	toggle_grid.add_child(_btn_reduce_motion)

	_btn_lang = Button.new()
	_btn_lang.custom_minimum_size = Vector2(0, 48)
	_btn_lang.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_lang.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_button(_btn_lang, false, false)
	_btn_lang.add_theme_font_size_override("font_size", 19)
	_btn_lang.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		Loc.toggle_language()
		SaveState.language_override = Loc.current_lang
		SaveState.language_confirmed = true
		SaveState.save_profile()
	)
	toggle_grid.add_child(_btn_lang)

	_btn_rate_game = Button.new()
	_btn_rate_game.custom_minimum_size = Vector2(0, 46)
	_style_button(_btn_rate_game, false, false)
	_btn_rate_game.add_theme_font_size_override("font_size", 19)
	_btn_rate_game.add_theme_color_override("font_color", COL_SODIUM)
	_btn_rate_game.visible = not OS.has_feature("web")
	_btn_rate_game.pressed.connect(_on_rate_game_pressed)
	stv.add_child(_btn_rate_game)

	# D) STRUCTURED FIELD MANUAL (moved into Pause menu; keep hidden placeholder in menu root)
	_card_how = PanelContainer.new()
	_card_how.visible = false
	_menu_root.add_child(_card_how)

	if not SaveState.language_confirmed:
		_build_welcome()


func _turn_page(direction: int) -> void:
	_how_page = wrapi(_how_page + direction, 1, 5)
	_how_sketch.page = _how_page
	_how_index.text = "%d / 4" % _how_page
	_page_buttons[0].text = Loc.t("MENU_BACK")
	_page_buttons[1].text = Loc.t("TUT_NEXT")
	_how_sketch.custom_minimum_size.y = 248 if _is_touch_device else 154
	_how_body_lbl.text = _field_text(_how_page)


func _field_text(page: int) -> String:
	return Loc.t(("TOUCH_FIELD_%d" if _is_touch_device else "FIELD_%d") % page)


func _build_welcome() -> void:
	_welcome = ColorRect.new()
	_welcome.color = Color("060d0bfd")
	_welcome.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(_welcome)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_welcome.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	center.add_child(column)
	var headset := Sketch.new()
	headset.custom_minimum_size.y = 190
	column.add_child(headset)
	var title := Label.new()
	title.text = "LANGUAGE  /  ЯЗЫК  /  اللغة  /  BAHASA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_font_override("font", _font_sans_bold)
	column.add_child(title)
	var languages: Array[Button] = []
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	column.add_child(rows)
	var row: HBoxContainer
	var tip := Label.new()
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 24)
	tip.add_theme_color_override("font_color", COL_PAPER)
	column.add_child(tip)
	var confirm := Button.new()
	confirm.custom_minimum_size = Vector2(320,64)
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(confirm,true)
	column.add_child(confirm)
	var choose := func(code: String):
		if Loc.current_lang != code:
			Loc.set_language(code)
		tip.add_theme_font_override("font", _font_sans)
		tip.text = Loc.t("HEADSET_TIP")
		confirm.text = Loc.t("ENTER_BUNKER")
		for b in languages:
			_style_button(b, false, b.get_meta("lang") == code)
			b.add_theme_font_override("font", _font_sans_bold)
			b.add_theme_font_size_override("font_size", 20 if b.get_meta("lang") == "id" else 23)
	for code in Loc.SUPPORTED_LANGS:
		if languages.size() % 4 == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 10)
			rows.add_child(row)
		var lang_btn := Button.new()
		lang_btn.text = Loc.NATIVE_NAMES[code]
		lang_btn.set_meta("lang",code)
		lang_btn.custom_minimum_size = Vector2(174,68)
		lang_btn.pressed.connect(choose.bind(code))
		languages.append(lang_btn)
		row.add_child(lang_btn)
	confirm.pressed.connect(func():
		SaveState.language_confirmed = true
		SaveState.language_override = Loc.current_lang
		SaveState.save_profile()
		_welcome.hide()
		_welcome.queue_free()
	)
	choose.call(Loc.current_lang)


func _draw_stick_hex(ctrl: Control, knob: bool) -> void:
	var center := ctrl.size * .5
	var radius := center.x - 2.0
	var outline := PackedVector2Array()
	for i in 6:
		outline.append(center + Vector2.RIGHT.rotated(TAU * i / 6.0) * radius)
	var edge := COL_SODIUM if knob or _joy_touch_idx >= 0 else COL_PAPER_DIM
	ctrl.draw_colored_polygon(outline, COL_PAPER if knob else COL_INK)
	outline.append(outline[0])
	ctrl.draw_polyline(outline, edge, 2.0, true)
	if not knob:
		for i in outline.size():
			outline[i] = center.lerp(outline[i], .63)
		ctrl.draw_polyline(outline, Color(edge, .42), 1.0, true)


var rescue := preload("res://scripts/ui/rescue_overlay.gd").new()

func _build_gameplay_hud() -> void:
	_hud_root = Control.new()
	# Touch regions and world projection are in physical screen coordinates.
	# Text direction stays automatic even on devices with an RTL system locale.
	_hud_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_hud_root.theme = _theme
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)
	rescue.font = _font_sans_bold
	_hud_root.add_child(rescue)

	# 1. TOP-LEFT: 4 square buttons (Pause, Journal, Mic w/ bottom-up sound fill, Chat)
	var hud_left := _get_left_cutout_margin(34.0)
	var tl_col := VBoxContainer.new()
	_anchor_box(tl_col, 0.0, 0.0, 0.0, 0.0, hud_left, 14.0, hud_left + 368.0, 460.0)
	tl_col.add_theme_constant_override("separation", 10)
	tl_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tl_col)

	var tl_row := HBoxContainer.new()
	tl_row.add_theme_constant_override("separation", 10)
	tl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_col.add_child(tl_row)

	_btn_pause = Button.new()
	_btn_pause.text = ""
	_btn_pause.custom_minimum_size = Vector2(58, 58)
	_style_button(_btn_pause, false, false)
	_btn_pause.draw.connect(func():
		var c := _btn_pause.size * 0.5
		var col := COL_SODIUM if _btn_pause.is_hovered() else COL_PAPER
		for x in [-9, 3]:
			_btn_pause.draw_rect(Rect2(c + Vector2(x, -12), Vector2(6, 24)), col)
	)
	_btn_pause.pressed.connect(func(): toggle_pause_modal(true))
	tl_row.add_child(_btn_pause)

	_btn_dossier = Button.new()
	_btn_dossier.text = ""
	_btn_dossier.custom_minimum_size = Vector2(58, 58)
	_style_button(_btn_dossier, false, false)
	var dos_ic := _add_action_icon(_btn_dossier, "ui_journal")
	_anchor_box(dos_ic, 0, 0, 1, 1, 10, 10, -10, -10)
	_btn_dossier.pressed.connect(_toggle_dossier_pinned)
	tl_row.add_child(_btn_dossier)

	_btn_mic_hud = Button.new()
	_btn_mic_hud.custom_minimum_size = Vector2(58, 58)
	_apply_touch_btn_highlight(_btn_mic_hud, false, COL_PHOSPHOR)
	_btn_mic_hud.button_down.connect(func():
		if SaveState != null and SaveState.mic_mode == SaveState.MIC_PTT:
			AcousticBus.ptt_held = true
	)
	_btn_mic_hud.button_up.connect(func():
		if SaveState != null and SaveState.mic_mode == SaveState.MIC_PTT:
			AcousticBus.ptt_held = false
	)
	_btn_mic_hud.pressed.connect(func():
		if SaveState == null:
			return
		if SaveState.mic_mode != SaveState.MIC_PTT:
			SynthAudio.play_2d("ui_click", -7.0)
			AcousticBus.toggle_quick_mic()
	)
	_btn_mic_hud.hidden.connect(_release_mic)
	_btn_mic_hud.draw.connect(_draw_mic_meter)
	tl_row.add_child(_btn_mic_hud)
	_mic_hud_icon = _add_action_icon(_btn_mic_hud, "ui_mic_off")
	_anchor_box(_mic_hud_icon, 0, 0, 1, 1, 9, 9, -9, -9)

	_btn_chat = Button.new()
	_btn_chat.text = ""
	_btn_chat.custom_minimum_size = Vector2(58, 58)
	_style_button(_btn_chat, false, false)
	var chat_ic := _add_action_icon(_btn_chat, "ui_chat")
	_anchor_box(chat_ic, 0, 0, 1, 1, 9, 9, -9, -9)
	_btn_chat.draw.connect(func():
		if _chat_unread:
			_btn_chat.draw_circle(Vector2(_btn_chat.size.x - 10.0, 10.0), 5.0, COL_SIGNAL)
	)
	_btn_chat.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -7.0)
		toggle_chat_input(not _chat_panel.visible)
	)
	tl_row.add_child(_btn_chat)

	_dossier_card = PanelContainer.new()
	_dossier_card.custom_minimum_size = Vector2(368, 0)
	_dossier_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_card.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_RULE_STRONG, 2, 16, 13, 1))
	_attach_corner_ticks(_dossier_card, COL_SODIUM, 8.0, 1.0)
	_dossier_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dossier_card.visible = false
	tl_col.add_child(_dossier_card)

	var d_vb := VBoxContainer.new()
	d_vb.add_theme_constant_override("separation", 7)
	_dossier_card.add_child(d_vb)

	_obj_header_lbl = Label.new()
	_obj_header_lbl.uppercase = true
	_obj_header_lbl.add_theme_font_override("font", _font_display_md)
	_obj_header_lbl.add_theme_font_size_override("font_size", 21)
	_obj_header_lbl.add_theme_color_override("font_color", COL_SODIUM)
	d_vb.add_child(_obj_header_lbl)

	var sep_d := ColorRect.new()
	sep_d.custom_minimum_size = Vector2(0, 1)
	sep_d.color = COL_RULE
	d_vb.add_child(sep_d)

	for key in ["planks", "cable", "power", "padlock"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 9)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d_vb.add_child(row)

		var box := Control.new()
		box.custom_minimum_size = Vector2(24, 16)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.set_meta("done", false)
		box.draw.connect(func():
			var is_done := bool(box.get_meta("done", false))
			var f_m := _font_mono_bold if _font_mono_bold != null else ThemeDB.fallback_font
			if is_done:
				box.draw_string(f_m, Vector2(0.0, 13.0), "[X]", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_PHOSPHOR)
			else:
				box.draw_string(f_m, Vector2(0.0, 13.0), "[ ]", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_RULE_STRONG)
		)
		row.add_child(box)
		_obj_boxes[key] = box

		var rlbl := Label.new()
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rlbl.add_theme_font_override("font", _font_mono)
		rlbl.add_theme_font_size_override("font_size", 17)
		rlbl.add_theme_color_override("font_color", COL_PAPER_DIM)
		row.add_child(rlbl)
		_obj_rows[key] = rlbl

	_dossier_code_lbl = Label.new()
	_dossier_code_lbl.add_theme_font_override("font", _font_mono)
	_dossier_code_lbl.add_theme_font_size_override("font_size", 17)
	_dossier_code_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)
	d_vb.add_child(_dossier_code_lbl)

	_tut_card = PanelContainer.new()
	_anchor_box(_tut_card, .5, .5, .5, .5, -258, -174, 258, 174)
	_tut_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_card.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_RULE_STRONG, 2, 16, 12, 1))
	_attach_corner_ticks(_tut_card, COL_SODIUM, 8.0, 1.0)
	_tut_card.visible = false
	_hud_root.add_child(_tut_card)

	var tut_vb := VBoxContainer.new()
	tut_vb.add_theme_constant_override("separation", 8)
	_tut_card.add_child(tut_vb)

	var tut_hdr := HBoxContainer.new()
	tut_hdr.add_theme_constant_override("separation", 8)
	tut_vb.add_child(tut_hdr)

	_tut_header_lbl = Label.new()
	_tut_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tut_header_lbl.uppercase = true
	_tut_header_lbl.add_theme_font_override("font", _font_display_md)
	_tut_header_lbl.add_theme_font_size_override("font_size", 21)
	_tut_header_lbl.add_theme_color_override("font_color", COL_SODIUM)
	tut_hdr.add_child(_tut_header_lbl)

	_tut_step_lbl = Label.new()
	_tut_step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tut_step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tut_step_lbl.text = "1/4"
	_tut_step_lbl.add_theme_font_override("font", _font_mono_bold)
	_tut_step_lbl.add_theme_font_size_override("font_size", 17)
	_tut_step_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)
	tut_hdr.add_child(_tut_step_lbl)

	var tut_rule := ColorRect.new()
	tut_rule.custom_minimum_size = Vector2(0, 1)
	tut_rule.color = COL_RULE
	tut_vb.add_child(tut_rule)

	_tut_sketch = Sketch.new()
	tut_vb.add_child(_tut_sketch)
	_tut_body_lbl = Label.new()
	_tut_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tut_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_body_lbl.add_theme_font_override("font", _font_sans)
	_tut_body_lbl.add_theme_font_size_override("font_size", 21)
	_tut_body_lbl.add_theme_color_override("font_color", COL_PAPER)
	tut_vb.add_child(_tut_body_lbl)

	var tut_btns := HBoxContainer.new()
	tut_btns.add_theme_constant_override("separation", 10)
	tut_vb.add_child(tut_btns)

	_tut_skip_btn = Button.new()
	_tut_skip_btn.custom_minimum_size = Vector2(0, 52)
	_style_button(_tut_skip_btn, false, false)
	_tut_skip_btn.add_theme_font_override("font", _font_mono)
	_tut_skip_btn.add_theme_font_size_override("font_size", 17)
	_tut_skip_btn.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -6.0)
		dismiss_tutorial()
	)
	tut_btns.add_child(_tut_skip_btn)

	var tut_sp := Control.new()
	tut_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_btns.add_child(tut_sp)

	_tut_next_btn = Button.new()
	_tut_next_btn.custom_minimum_size = Vector2(140, 52)
	_style_button(_tut_next_btn, true, false)
	_tut_next_btn.add_theme_font_override("font", _font_mono_bold)
	_tut_next_btn.add_theme_font_size_override("font_size", 17)
	_tut_next_btn.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -6.0)
		advance_tutorial_if_step(_tut_step)
	)
	tut_btns.add_child(_tut_next_btn)

	# 2. TOP-CENTER: Pure Animated ASCII Block Noise Meter + Core Heat Bar underneath when active
	var top_bar_wrap := CenterContainer.new()
	_anchor_box(top_bar_wrap, 0.5, 0.0, 0.5, 0.0, -184.0, 14.0, 184.0, 74.0)
	top_bar_wrap.grow_vertical = Control.GROW_DIRECTION_END
	top_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_bar_wrap)

	_top_status_bar = PanelContainer.new()
	_top_status_bar.custom_minimum_size = Vector2(348, 40)
	_top_bar_style = _make_box(COL_PANEL, COL_RULE_STRONG, 0, 8, 6, 1)
	_top_status_bar.add_theme_stylebox_override("panel", _top_bar_style)
	_attach_corner_ticks(_top_status_bar, COL_RULE_STRONG, 7.0, 1.0)
	_top_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar_wrap.add_child(_top_status_bar)

	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 4)
	top_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_status_bar.add_child(top_vb)

	_acoustic_scope = AcousticScopeControl.new()
	_acoustic_scope.custom_minimum_size = Vector2(332, 36)
	_acoustic_scope.mono_font = _font_mono
	_acoustic_scope.mono_bold = _font_mono_bold
	top_vb.add_child(_acoustic_scope)

	_heat_bar = ProgressBar.new()
	_heat_bar.max_value = 100.0
	_heat_bar.value = 0.0
	_heat_bar.show_percentage = false
	_heat_bar.custom_minimum_size = Vector2(332, 8)
	_heat_bar.add_theme_stylebox_override("background", _make_box(COL_INK, COL_RULE, 0, 0, 0, 1))
	_heat_bar.add_theme_stylebox_override("fill", _make_box(COL_COLD, Color.TRANSPARENT, 0, 0, 0, 0))
	_heat_bar.visible = false
	top_vb.add_child(_heat_bar)

	# 2B. TOP-CENTER THREAT / STATUS WHISPER (directly below Noise Meter at y = 66)
	var status_wrap := CenterContainer.new()
	_anchor_box(status_wrap, 0.0, 0.0, 1.0, 0.0, 220.0, 66.0, -220.0, 112.0)
	status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(status_wrap)

	_status_pill = PanelContainer.new()
	_status_pill.custom_minimum_size = Vector2(360, 40)
	_status_pill_style = _make_box(COL_PANEL, COL_RULE_STRONG, 0, 16, 7, 1)
	_status_pill.add_theme_stylebox_override("panel", _status_pill_style)
	_attach_corner_ticks(_status_pill, COL_SODIUM, 7.0, 1.0)
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.visible = false
	status_wrap.add_child(_status_pill)

	_stalker_alert_lbl = Label.new()
	_stalker_alert_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stalker_alert_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stalker_alert_lbl.add_theme_font_override("font", _font_mono_bold)
	_stalker_alert_lbl.add_theme_font_size_override("font_size", 18)
	_stalker_alert_lbl.add_theme_color_override("font_color", COL_PAPER)
	_status_pill.add_child(_stalker_alert_lbl)

	# 3. TOP-RIGHT: Clean Sector Readout ONLY (no minimap or REC CAM stamp!)
	minimap = null
	_ascii_cctv_stamp = null

	# 1B. IN-GAME MULTIPLAYER CHAT COMPOSER + FEED (clean top-right below sector readout -> zero Dossier/keyboard overlap!)
	var chat_wrap := VBoxContainer.new()
	_anchor_box(chat_wrap, 1.0, 0.0, 1.0, 0.0, -390.0, 58.0, -22.0, 380.0)
	chat_wrap.add_theme_constant_override("separation", 6)
	chat_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(chat_wrap)

	_chat_panel = PanelContainer.new()
	_chat_panel.add_theme_stylebox_override("panel", _make_box(Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.94), COL_SODIUM, 2, 8, 6, 1))
	_chat_panel.visible = false
	chat_wrap.add_child(_chat_panel)

	var chat_hb := HBoxContainer.new()
	chat_hb.add_theme_constant_override("separation", 6)
	_chat_panel.add_child(chat_hb)

	_chat_input = LineEdit.new()
	_chat_input.max_length = 96
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size.y = 40
	_chat_input.add_theme_font_override("font", _font_sans)
	_chat_input.add_theme_font_size_override("font_size", 17)
	_chat_input.add_theme_color_override("font_color", COL_PAPER)
	_chat_input.add_theme_color_override("font_placeholder_color", COL_PAPER_DIM)
	_chat_input.add_theme_stylebox_override("normal", _make_box(COL_INK, COL_RULE_STRONG, 2, 10, 4, 1))
	_chat_input.add_theme_stylebox_override("focus", _make_box(COL_INK, COL_SODIUM, 2, 10, 4, 1))
	_chat_input.text_submitted.connect(_submit_chat_text)
	chat_hb.add_child(_chat_input)

	_chat_send_btn = Button.new()
	_chat_send_btn.text = ">"
	_chat_send_btn.custom_minimum_size = Vector2(46, 40)
	_style_button(_chat_send_btn, true, false)
	_chat_send_btn.pressed.connect(func(): _submit_chat_text(_chat_input.text))
	chat_hb.add_child(_chat_send_btn)

	_chat_close_btn = Button.new()
	_chat_close_btn.text = "X"
	_chat_close_btn.custom_minimum_size = Vector2(40, 40)
	_style_button(_chat_close_btn, false, false)
	_chat_close_btn.pressed.connect(func(): toggle_chat_input(false))
	chat_hb.add_child(_chat_close_btn)

	_chat_feed_box = VBoxContainer.new()
	_chat_feed_box.add_theme_constant_override("separation", 4)
	_chat_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_wrap.add_child(_chat_feed_box)

	_sector_lbl = Label.new()
	_anchor_box(_sector_lbl, 1.0, 0.0, 1.0, 0.0, -440.0, 22.0, -22.0, 50.0)
	_sector_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sector_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sector_lbl.uppercase = true
	_sector_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sector_lbl.add_theme_font_override("font", _font_mono_bold)
	_sector_lbl.add_theme_font_size_override("font_size", 17)
	_sector_lbl.add_theme_color_override("font_color", COL_SODIUM)
	_sector_lbl.modulate.a = 0.50
	_hud_root.add_child(_sector_lbl)

	# 4. CENTER RETICLE & CLEAN CONTEXTUAL INTERACTION PROMPT (Tappable on Mobile, NO [E] Keycap)
	_reticle_dot = ColorRect.new()
	_anchor_box(_reticle_dot, 0.5, 0.5, 0.5, 0.5, -1.0, -1.0, 1.0, 1.0)
	_reticle_dot.color = Color(COL_PAPER, 0.85)
	_reticle_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_reticle_dot)

	_reticle_canvas = Control.new()
	_anchor_box(_reticle_canvas, 0.5, 0.5, 0.5, 0.5, -24.0, -24.0, 24.0, 24.0)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle_canvas.draw.connect(func():
		var c := _reticle_canvas.size * 0.5
		var g := _reticle_gap
		var l := 5.5 if _reticle_active else 4.0
		var col := COL_SODIUM if _reticle_active else Color(COL_PAPER, 0.62)
		var w := 1.8 if _reticle_active else 1.2
		_reticle_canvas.draw_line(c + Vector2(-g - l, 0), c + Vector2(-g, 0), col, w)
		_reticle_canvas.draw_line(c + Vector2(g, 0), c + Vector2(g + l, 0), col, w)
		_reticle_canvas.draw_line(c + Vector2(0, -g - l), c + Vector2(0, -g), col, w)
		_reticle_canvas.draw_line(c + Vector2(0, g), c + Vector2(0, g + l), col, w)
	)
	_hud_root.add_child(_reticle_canvas)

	var prompt_wrap := CenterContainer.new()
	_anchor_box(prompt_wrap, 0.0, 0.5, 1.0, 0.5, 0.0, 28.0, 0.0, 108.0)
	prompt_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(prompt_wrap)

	_prompt_box = PanelContainer.new()
	_prompt_box.custom_minimum_size = Vector2(240, 46)
	_prompt_box.add_theme_stylebox_override("panel", _make_box(COL_PANEL, Color(COL_SODIUM, 0.72), 2, 16, 9, 1))
	_attach_corner_ticks(_prompt_box, COL_SODIUM, 6.0, 1.0)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_prompt_box.visible = false
	_prompt_box.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and player != null:
				player.trigger_interact()
	)
	prompt_wrap.add_child(_prompt_box)

	var pvb := VBoxContainer.new()
	pvb.alignment = BoxContainer.ALIGNMENT_CENTER
	pvb.add_theme_constant_override("separation", 4)
	pvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_box.add_child(pvb)

	var phb := HBoxContainer.new()
	phb.alignment = BoxContainer.ALIGNMENT_CENTER
	phb.add_theme_constant_override("separation", 10)
	phb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pvb.add_child(phb)

	_prompt_icon = TextureRect.new()
	_prompt_icon.texture = AssetLibrary.get_icon("ui_hand")
	_prompt_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prompt_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_prompt_icon.custom_minimum_size = Vector2(32, 32)
	_prompt_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phb.add_child(_prompt_icon)

	_prompt_lbl = Label.new()
	_prompt_lbl.add_theme_font_override("font", _font_mono_bold)
	_prompt_lbl.add_theme_font_size_override("font_size", 18)
	_prompt_lbl.add_theme_color_override("font_color", COL_PAPER)
	_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phb.add_child(_prompt_lbl)

	_prompt_dt_hint_lbl = Label.new()
	_prompt_dt_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_dt_hint_lbl.add_theme_font_override("font", _font_mono)
	_prompt_dt_hint_lbl.add_theme_font_size_override("font_size", 15)
	_prompt_dt_hint_lbl.add_theme_color_override("font_color", COL_SODIUM)
	_prompt_dt_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_dt_hint_lbl.visible = false
	pvb.add_child(_prompt_dt_hint_lbl)

	# 5. BOTTOM-CENTER: Independent Fixed 5-Slot Inventory + Decoupled Equipped Label + Upward-Growing Toast
	# Decoupling _toast_plate from slots_hb guarantees multi-line goal toasts NEVER push inventory slots down!
	var toast_wrap := CenterContainer.new()
	_anchor_box(toast_wrap, 0.5, 1.0, 0.5, 1.0, -320.0, -196.0, 320.0, -126.0)
	toast_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(toast_wrap)

	_toast_plate = PanelContainer.new()
	_toast_plate.custom_minimum_size = Vector2(280, 0)
	_toast_plate.add_theme_stylebox_override("panel", _make_box(COL_INK, Color(COL_SODIUM, 0.65), 0, 14, 5, 1))
	_toast_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_plate.visible = false
	toast_wrap.add_child(_toast_plate)

	_toast_lbl = Label.new()
	_toast_lbl.custom_minimum_size = Vector2(260, 0)
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", _font_mono_bold)
	_toast_lbl.add_theme_font_size_override("font_size", 17)
	_toast_lbl.add_theme_color_override("font_color", COL_SODIUM)
	_toast_plate.add_child(_toast_lbl)

	_held_item_lbl = Label.new()
	_anchor_box(_held_item_lbl, 0.5, 1.0, 0.5, 1.0, -240.0, -120.0, 240.0, -96.0)
	_held_item_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_held_item_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_held_item_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held_item_lbl.add_theme_font_override("font", _font_mono_bold)
	_held_item_lbl.add_theme_font_size_override("font_size", 18)
	_held_item_lbl.add_theme_color_override("font_color", COL_PAPER)
	_hud_root.add_child(_held_item_lbl)

	var slots_hb := HBoxContainer.new()
	_anchor_box(slots_hb, 0.5, 1.0, 0.5, 1.0, -230.0, -94.0, 230.0, -14.0)
	slots_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_hb.add_theme_constant_override("separation", 10)
	_hud_root.add_child(slots_hb)

	for s_idx in range(ListenerPlayer.MAX_SLOTS):
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(80, 80)
		sb.add_theme_stylebox_override("focus", _make_box(Color.TRANSPARENT, COL_SODIUM, 2, 4, 4, 1))
		var captured := s_idx
		sb.pressed.connect(func():
			if player != null:
				SynthAudio.play_2d("ui_click", -8.0)
				player.select_slot(captured)
		)
		slots_hb.add_child(sb)
		_slot_btns.append(sb)

		var ic := TextureRect.new()
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 12
		ic.offset_top = 12
		ic.offset_right = -12
		ic.offset_bottom = -12
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sb.add_child(ic)
		_slot_icons.append(ic)

		var num := Label.new()
		num.text = "0" + str(s_idx + 1)
		num.position = Vector2(5, 3)
		num.add_theme_font_override("font", _font_mono_bold)
		num.add_theme_font_size_override("font_size", 15)
		num.add_theme_color_override("font_color", COL_PAPER_DIM)
		sb.add_child(num)
		_slot_nums.append(num)

	# 6. MOBILE TOUCH CONTROLS:
	_heat_vert_ctrl = Control.new()
	_heat_vert_ctrl.visible = false
	_heat_vert_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_heat_vert_ctrl)

	_joy_base = Control.new()
	_anchor_box(_joy_base, 0.0, 1.0, 0.0, 1.0, JOY_OFFSET_LEFT, JOY_OFFSET_BOTTOM - JOY_SIZE, JOY_OFFSET_LEFT + JOY_SIZE, JOY_OFFSET_BOTTOM)
	_joy_base.custom_minimum_size = Vector2(JOY_SIZE, JOY_SIZE)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.modulate.a = HUD_BUTTON_OPACITY
	_joy_base.draw.connect(_draw_stick_hex.bind(_joy_base, false))
	_hud_root.add_child(_joy_base)

	_joy_knob = Control.new()
	_joy_knob.custom_minimum_size = Vector2(JOY_KNOB_SIZE, JOY_KNOB_SIZE)
	_joy_knob.position = JOY_REST_POS
	_joy_knob.draw.connect(_draw_stick_hex.bind(_joy_knob, true))
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)

	# Bottom-right 2x2 action grid + tall vertical Flashlight battery bar on the far right
	_btn_drop = _make_icon_action_btn("ui_drop", 0, 0)
	_btn_drop.pressed.connect(func():
		if player != null:
			player.drop_or_throw_equipped()
	)

	_btn_fan = _make_icon_action_btn("ui_breath", 1, 0)
	_btn_fan.button_down.connect(func():
		if player != null:
			player.touch_cooling_off = true
	)
	_btn_fan.button_up.connect(func():
		if player != null:
			player.touch_cooling_off = false
	)

	_btn_sprint = _make_icon_action_btn("ui_run", 0, 1)
	_btn_sprint.pressed.connect(func():
		if player != null:
			SynthAudio.play_2d("ui_click", -9.0)
			player.toggle_touch_sprint()
	)

	_btn_crouch = _make_icon_action_btn("ui_crouch", 1, 1)
	_btn_crouch.pressed.connect(func():
		if player != null:
			player.toggle_crouch()
	)

	_btn_flashlight = Button.new()
	_anchor_box(_btn_flashlight, 1.0, 1.0, 1.0, 1.0, -20.0 - FLASH_SIZE.x, -18.0 - FLASH_SIZE.y, -20.0, -18.0)
	_btn_flashlight.custom_minimum_size = FLASH_SIZE
	_apply_touch_btn_highlight(_btn_flashlight, false, COL_SODIUM)
	_btn_flashlight.draw.connect(_draw_flashlight_battery)
	_btn_flashlight.pressed.connect(func():
		if player != null:
			player.toggle_flashlight()
	)
	_hud_root.add_child(_btn_flashlight)
	var flash_ic := _add_action_icon(_btn_flashlight, "ui_flashlight")
	_anchor_box(flash_ic, 0.5, 0.5, 0.5, 0.5, -28.0, -28.0, 28.0, 28.0)

	# Keep legacy _btn_ptt hidden so mic is unified in _btn_mic_hud
	_btn_ptt = Button.new()
	_btn_ptt.visible = false
	_hud_root.add_child(_btn_ptt)

	# Spectator Mode Bar (shown at bottom-center when permanently eliminated in Co-op)
	var spec_wrap := CenterContainer.new()
	_anchor_box(spec_wrap, 0.0, 1.0, 1.0, 1.0, 0.0, -96.0, 0.0, -24.0)
	spec_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(spec_wrap)

	_spectator_bar = PanelContainer.new()
	_spectator_bar.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_COLD, 4, 16, 10, 1))
	_attach_corner_ticks(_spectator_bar, COL_COLD, 7.0, 1.0)
	_spectator_bar.visible = false
	spec_wrap.add_child(_spectator_bar)

	_btn_spectate_next = Button.new()
	_btn_spectate_next.custom_minimum_size = Vector2(210, 42)
	_style_button(_btn_spectate_next, false, false)
	_btn_spectate_next.add_theme_font_override("font", _font_mono_bold)
	_btn_spectate_next.add_theme_font_size_override("font_size", 18)
	_btn_spectate_next.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -6.0)
		spectate_next_requested.emit()
	)
	_spectator_bar.add_child(_btn_spectate_next)

	# Double-tap visual confirmation ripple
	_tap_ripple_ctrl = Control.new()
	_tap_ripple_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tap_ripple_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_ripple_ctrl.visible = false
	_tap_ripple_ctrl.draw.connect(func():
		if _tap_ripple_timer <= 0.0:
			return
		var t := 1.0 - (_tap_ripple_timer / 0.28)
		var r := lerpf(10.0, 34.0, t)
		var a := clampf(1.0 - t, 0.0, 1.0) * 0.85
		_tap_ripple_ctrl.draw_arc(_tap_ripple_pos, r, 0.0, TAU, 28, Color(COL_SODIUM, a), 2.0, true)
	)
	_hud_root.add_child(_tap_ripple_ctrl)

	for key in [_btn_pause, _btn_dossier, _btn_chat, _btn_spectate_next] + _slot_btns:
		key.modulate.a = HUD_BUTTON_OPACITY
	_is_touch_device = OS.get_name() == "Android" or DisplayServer.is_touchscreen_available()
	_set_touch_controls_visible(_is_touch_device)


func _draw_vertical_heat_bar() -> void:
	if _heat_vert_ctrl == null:
		return
	var sz := _heat_vert_ctrl.size
	var heat := clampf(player.core_heat, 0.0, 1.0) if player != null else 0.0
	var cooling_off := player != null and player.cooling_off
	var overheated := player != null and player.overheated
	var bg_a := 0.72 if (heat > 0.01 or cooling_off) else 0.42
	var brd_col := COL_SIGNAL if (overheated or heat >= 0.80) else (COL_SODIUM if heat >= 0.55 else (COL_COLD if (cooling_off or heat > 0.01) else Color(COL_PAPER_DIM, 0.55)))
	var shell := _make_box(Color(COL_INK.r, COL_INK.g, COL_INK.b, bg_a), brd_col, 6, 0, 0, 1)
	_heat_vert_ctrl.draw_style_box(shell, Rect2(Vector2.ZERO, sz))
	if heat > 0.005:
		var inner_h := maxf(4.0, (sz.y - 4.0) * heat)
		var fill_y := sz.y - 2.0 - inner_h
		var fill_col := COL_SIGNAL if (overheated or heat >= 0.80) else (COL_SODIUM if heat >= 0.55 else COL_COLD)
		var fill_box := _make_box(Color(fill_col, 0.88), Color.TRANSPARENT, 4, 0, 0, 0)
		_heat_vert_ctrl.draw_style_box(fill_box, Rect2(2.0, fill_y, sz.x - 4.0, inner_h))


func _draw_flashlight_battery() -> void:
	if _btn_flashlight == null or player == null:
		return
	var sz := _btn_flashlight.size
	var bat := clampf(player.battery_charge, 0.0, 1.0)
	var inner_h := maxf(0.0, (sz.y - 6.0) * bat)
	var y_top := sz.y - 3.0 - inner_h
	var low := bat <= 0.28
	var fill_base := COL_SIGNAL if low else (COL_SODIUM if player.flashlight_on else COL_PAPER_DIM)
	var fill_alpha := 0.38 if player.flashlight_on else 0.20
	if inner_h > 1.0:
		_btn_flashlight.draw_rect(Rect2(3.0, y_top, sz.x - 6.0, inner_h), Color(fill_base, fill_alpha), true)
		_btn_flashlight.draw_rect(Rect2(3.0, y_top, sz.x - 6.0, 2.0), Color(fill_base, 0.92), true)


func toggle_chat_input(open: bool) -> void:
	if _chat_panel == null:
		return
	_chat_panel.visible = open
	if open:
		_chat_unread = false
		if _btn_chat != null:
			_btn_chat.queue_redraw()
		if player != null:
			player.controls_enabled = false
			player.touch_move_vec = Vector2.ZERO
			player.touch_sprinting = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_chat_input.grab_focus()
		_refresh_chat_feed_visibility()
	else:
		_chat_input.release_focus()
		if player != null and _hud_root.visible and not _pause_modal.visible and not _safe_modal.visible and not _end_modal.visible:
			player.controls_enabled = true
			if DisplayServer.get_name() != "headless" and not _is_touch_device:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_refresh_chat_feed_visibility()


func _submit_chat_text(raw: String) -> void:
	var clean := raw.strip_edges().left(96)
	_chat_input.clear()
	if not clean.is_empty():
		chat_message_submitted.emit(clean)
	toggle_chat_input(false)


func add_chat_message(sender: String, text: String, is_self: bool = false) -> void:
	var clean := text.strip_edges().left(96)
	if clean.is_empty() or _chat_feed_box == null:
		return
	var who := sender.strip_edges().left(16)
	if who.is_empty():
		who = "SURVIVOR"
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _make_box(Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.80), COL_PHOSPHOR if is_self else COL_RULE_STRONG, 2, 10, 4, 1))
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = "%s: %s" % [who, clean]
	lbl.add_theme_font_override("font", _font_sans)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", COL_PHOSPHOR if is_self else COL_PAPER)
	pill.add_child(lbl)
	_chat_feed_box.add_child(pill)
	_chat_entries.append({"node": pill, "ttl": 9.0})
	while _chat_entries.size() > 5:
		var old: Dictionary = _chat_entries.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Control).queue_free()
	if not is_self and _chat_panel != null and not _chat_panel.visible:
		_chat_unread = true
		if _btn_chat != null:
			_btn_chat.queue_redraw()
	_refresh_chat_feed_visibility()


func clear_chat() -> void:
	for e in _chat_entries:
		if is_instance_valid(e["node"]):
			(e["node"] as Control).queue_free()
	_chat_entries.clear()
	_chat_unread = false
	if _chat_panel != null:
		_chat_panel.visible = false
	if _btn_chat != null:
		_btn_chat.queue_redraw()


func _refresh_chat_feed_visibility() -> void:
	var open := _chat_panel != null and _chat_panel.visible
	for e in _chat_entries:
		var n := e["node"] as Control
		if not is_instance_valid(n):
			continue
		var ttl: float = float(e["ttl"])
		if open:
			n.visible = true
			n.modulate.a = 1.0
		else:
			n.visible = ttl > 0.0
			n.modulate.a = clampf(ttl / 1.5, 0.0, 1.0)


func _set_pause_subview(which: String) -> void:
	_pause_subview = which
	if _pause_main_view != null:
		_pause_main_view.visible = (which == "main")
	if _pause_settings_view != null:
		_pause_settings_view.visible = (which == "settings")
	if _pause_how_view != null:
		_pause_how_view.visible = (which == "how")
	if _pause_modal != null:
		if which == "main":
			_anchor_box(_pause_modal, 0.5, 0.5, 0.5, 0.5, -240.0, -210.0, 240.0, 210.0)
		elif which == "settings":
			_anchor_box(_pause_modal, 0.5, 0.5, 0.5, 0.5, -340.0, -290.0, 340.0, 290.0)
			_set_pause_settings_tab(_pause_settings_tab)
		elif which == "how":
			_anchor_box(_pause_modal, 0.5, 0.5, 0.5, 0.5, -370.0, -320.0, 370.0, 320.0)
			_turn_page(0)
	_sync_pause_invite_visibility()


func _sync_pause_invite_visibility() -> void:
	if _btn_pause_invite == null:
		return
	var show_inv := _pause_modal != null and _pause_modal.visible and _pause_subview == "main" and not NetRelay.room_code.is_empty()
	_btn_pause_invite.visible = show_inv
	if show_inv:
		_btn_pause_invite.text = Loc.t("PAUSE_INVITE_BTN") % NetRelay.room_code


func _set_pause_settings_tab(tab: String) -> void:
	_pause_settings_tab = tab
	if _pause_gen_box != null:
		_pause_gen_box.visible = (tab == "general")
	if _pause_mic_box != null:
		_pause_mic_box.visible = (tab == "mic")
	if _pause_tab_general != null:
		_style_button(_pause_tab_general, false, tab == "general")
		_pause_tab_general.add_theme_font_size_override("font_size", 19)
	if _pause_tab_mic != null:
		_style_button(_pause_tab_mic, false, tab == "mic")
		_pause_tab_mic.add_theme_font_size_override("font_size", 19)
	if tab == "mic" and _pause_voice != null:
		_pause_voice._refresh()


func _refresh_pause_mic_mode_buttons() -> void:
	var labels := [Loc.t("MIC_AUTOMATIC"), Loc.t("MIC_HOLD"), Loc.t("MIC_OFF")]
	for i in range(mini(3, _pause_mic_mode_btns.size())):
		var b := _pause_mic_mode_btns[i]
		b.text = labels[i]
		_style_button(b, false, SaveState.mic_mode == i)
		b.add_theme_font_size_override("font_size", 17)


func _toggle_dossier_pinned() -> void:
	_dossier_pinned = not _dossier_pinned
	SynthAudio.play_2d("ui_click", -7.0)
	_dossier_card.visible = _dossier_pinned or (_dossier_peek_timer > 0.0)
	if _dossier_card.visible:
		if _tut_active and _tut_step == 4:
			dismiss_tutorial()
		_tween_pop_in(_dossier_card, 0.98, 0.90, 0.16)
	_style_button(_btn_dossier, false, _dossier_pinned)
	_btn_dossier.queue_redraw()
	advance_tutorial_if_step(4)


func _set_touch_controls_visible(vis: bool) -> void:
	_touch_controls_visible = vis
	var is_spec := not _spectate_target_name.is_empty() or (player != null and player.is_dead)
	var eff := vis and not is_spec
	for w in [_joy_base, _btn_sprint, _btn_fan, _btn_flashlight, _btn_crouch]:
		if w != null:
			w.visible = eff
	if _heat_vert_ctrl != null:
		_heat_vert_ctrl.visible = false
	if _btn_mic_hud != null:
		_btn_mic_hud.visible = not is_spec
	if _btn_chat != null:
		_btn_chat.visible = true
	_sync_drop_button()
	if _btn_ptt != null:
		_btn_ptt.visible = false


func _sync_drop_button() -> void:
	if _btn_drop == null:
		return
	_btn_drop.visible = _touch_controls_visible and player != null and not player.is_dead
	var empty := player == null or player.get_equipped_item().is_empty()
	_btn_drop.disabled = empty
	_btn_drop.modulate = Color(Color(.55, .55, .55) if empty else Color.WHITE, HUD_BUTTON_OPACITY)


func _position_action(b: Button, column: int, row: int) -> void:
	var anchor_y := 0.0 if row < 0 else 1.0
	var pos := THUMB_ORIGIN + Vector2(column, row) * ACTION_PITCH
	if row < 0:
		pos = Vector2(-236 + column * ACTION_PITCH, 62)
	_anchor_box(b, 1, anchor_y, 1, anchor_y, pos.x, pos.y, pos.x + ACTION_SIZE.x, pos.y + ACTION_SIZE.y)
	b.custom_minimum_size = ACTION_SIZE


func _make_icon_action_btn(icon_id: String, column: int, row: int) -> Button:
	var b := Button.new()
	_position_action(b, column, row)
	_apply_touch_btn_highlight(b, false, COL_SODIUM)
	_hud_root.add_child(b)
	_add_action_icon(b, icon_id)
	return b


func _add_action_icon(b: Button, icon_id: String) -> TextureRect:
	b.modulate.a = HUD_BUTTON_OPACITY
	var tr := TextureRect.new()
	tr.texture = AssetLibrary.get_icon(icon_id)
	_anchor_box(tr, 0, 0, 1, 1, 12, 12, -12, -12)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tr)
	return tr


func _apply_touch_btn_highlight(b: Button, active: bool, active_col: Color, idle_border_col: Color = COL_RULE_STRONG) -> void:
	if b == null:
		return
	var state_key := [active, active_col, idle_border_col]
	if b.get_meta("hl_key", []) == state_key:
		return
	b.set_meta("hl_key", state_key)
	var bg := active_col.darkened(.72) if active else COL_PANEL
	for mode in ["normal", "hover", "pressed", "focus"]:
		var lit: bool = active or mode != "normal"
		var plate := _make_box(active_col.darkened(.55) if mode == "pressed" else bg, active_col if lit else idle_border_col, 0, 0, 0, 2 if lit else 1)
		b.add_theme_stylebox_override(mode, plate)
	b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
	b.queue_redraw()


func _build_safe_keypad_modal() -> void:
	_safe_modal = PanelContainer.new()
	_safe_modal.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_safe_modal.theme = _theme
	_anchor_box(_safe_modal, 0.5, 0.5, 0.5, 0.5, -238.0, -256.0, 238.0, 256.0)
	_safe_modal.custom_minimum_size = Vector2(376, 472)
	_safe_modal.add_theme_stylebox_override("panel", _make_box(COL_PANEL, COL_RULE_STRONG, 3, 22, 20, 1))
	_attach_corner_ticks(_safe_modal, COL_SODIUM, 11.0, 1.0)
	_safe_modal.visible = false
	add_child(_safe_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_safe_modal.add_child(vb)

	_safe_title_lbl = Label.new()
	_safe_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_safe_title_lbl.uppercase = true
	_safe_title_lbl.add_theme_font_override("font", _font_display)
	_safe_title_lbl.add_theme_font_size_override("font_size", 24)
	_safe_title_lbl.add_theme_color_override("font_color", COL_PAPER)
	vb.add_child(_safe_title_lbl)

	var disp_bezel := PanelContainer.new()
	disp_bezel.add_theme_stylebox_override("panel", _make_box(COL_INK, COL_RULE_STRONG, 2, 12, 10, 1))
	vb.add_child(disp_bezel)

	_safe_display_lbl = Label.new()
	_safe_display_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_safe_display_lbl.text = "_ _ _ _"
	_safe_display_lbl.add_theme_font_override("font", _font_mono_bold)
	_safe_display_lbl.add_theme_font_size_override("font_size", 34)
	_safe_display_lbl.add_theme_color_override("font_color", COL_SODIUM)
	disp_bezel.add_child(_safe_display_lbl)

	_safe_hint_lbl = Label.new()
	_safe_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_safe_hint_lbl.add_theme_font_override("font", _font_mono)
	_safe_hint_lbl.add_theme_font_size_override("font_size", 18)
	_safe_hint_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)
	_safe_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_safe_hint_lbl)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var keys: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "X"]
	for k in keys:
		var kb := Button.new()
		kb.text = k
		kb.custom_minimum_size = Vector2(104, 62)
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if k == "X":
			kb.add_theme_stylebox_override("normal", _make_box(Color(0.16, 0.07, 0.06, 0.94), Color(COL_SIGNAL, 0.7), 2, 0, 0, 1))
			kb.add_theme_stylebox_override("hover", _make_box(Color(0.24, 0.09, 0.08, 0.98), COL_SIGNAL, 2, 0, 0, 1))
			kb.add_theme_stylebox_override("pressed", _make_box(COL_SIGNAL, COL_SIGNAL, 2, 0, 0, 1))
			kb.add_theme_stylebox_override("focus", _make_box(Color.TRANSPARENT, COL_SODIUM, 2, 0, 0, 1))
			kb.add_theme_color_override("font_color", COL_SIGNAL)
			kb.add_theme_color_override("font_hover_color", COL_PAPER)
		else:
			_style_button(kb, false, false)
		kb.add_theme_font_override("font", _font_mono_bold)
		kb.add_theme_font_size_override("font_size", 24)
		var cap_k: String = k
		kb.pressed.connect(func(): _on_safe_key_pressed(cap_k))
		grid.add_child(kb)


func _on_safe_key_pressed(k: String) -> void:
	if k == "X":
		close_safe_modal()
		return
	if k == "CLR":
		_safe_entered = ""
		SynthAudio.play_2d("keypad_beep", -6.0, 0.8)
		_update_safe_display()
		return
	if _safe_entered.length() < 4:
		_safe_entered += k
		SynthAudio.play_2d("keypad_beep", -4.0, 1.0 + float(int(k)) * 0.03)
		_update_safe_display()
		if _safe_entered.length() == 4:
			var code := _safe_entered
			_safe_entered = ""
			safe_code_submitted.emit(code)


func _update_safe_display() -> void:
	var parts: Array[String] = []
	for i in range(4):
		parts.append(_safe_entered[i] if i < _safe_entered.length() else "_")
	_safe_display_lbl.text = " ".join(parts)


func open_safe_modal(known_code: String, circuit: String = "") -> void:
	_safe_entered = ""
	_update_safe_display()
	_safe_title_lbl.text = Loc.t("CIRCUIT" if not circuit.is_empty() else "SAFE_MODAL_TITLE")
	if not circuit.is_empty():
		_safe_hint_lbl.text = circuit
	elif known_code.is_empty():
		_safe_hint_lbl.text = Loc.t("SAFE_NO_NOTE")
	else:
		_safe_hint_lbl.text = Loc.t("STRIP") % known_code + "\n" + Loc.t("CONTACTS")
	_modal_scrim.visible = true
	_safe_modal.visible = true
	_tween_pop_in(_safe_modal, 0.96, 0.88, 0.18)
	if player != null:
		player.controls_enabled = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func close_safe_modal() -> void:
	_safe_modal.visible = false
	_modal_scrim.visible = _pause_modal.visible or _end_modal.visible
	if player != null and _hud_root.visible and not _pause_modal.visible and not _end_modal.visible:
		player.controls_enabled = true
		if DisplayServer.get_name() != "headless" and not _is_touch_device:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _make_mic_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 48)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(button, false, false)
	button.add_theme_font_size_override("font_size", 20)
	button.draw.connect(func():
		if SaveState.mic_mode != SaveState.MIC_OFF and AcousticBus != null and AcousticBus.mic_available:
			var lvl := clampf(AcousticBus.mic_level, 0.0, 1.0)
			var w := maxf(4.0, (button.size.x - 16.0) * lvl)
			var bar_col := COL_SIGNAL if lvl > AcousticBus.VOICE_ALERT_LEVEL else COL_PHOSPHOR
			button.draw_rect(Rect2(8.0, button.size.y - 5.0, button.size.x - 16.0, 3.0), Color(COL_RULE, 0.7), true)
			button.draw_rect(Rect2(8.0, button.size.y - 5.0, w, 3.0), bar_col, true)
	)
	button.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		SaveState.mic_mode = SaveState.MIC_OFF if AcousticBus.mic_permission_denied else (SaveState.mic_mode + 1) % 3
		SaveState.save_profile()
		refresh_texts()
	)
	return button


func _build_pause_and_end_modals() -> void:
	var modal_style := _make_box(COL_PANEL, COL_RULE_STRONG, 3, 26, 22, 1)

	_pause_modal = PanelContainer.new()
	_pause_modal.theme = _theme
	_anchor_box(_pause_modal, 0.5, 0.5, 0.5, 0.5, -240.0, -210.0, 240.0, 210.0)
	_pause_modal.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause_modal.add_theme_stylebox_override("panel", modal_style)
	_attach_corner_ticks(_pause_modal, COL_SODIUM, 11.0, 1.0)
	_pause_modal.visible = false
	add_child(_pause_modal)

	var pause_stack := VBoxContainer.new()
	pause_stack.add_theme_constant_override("separation", 0)
	_pause_modal.add_child(pause_stack)

	# --- PAUSE VIEW 1: MAIN (Resume, Settings, How to Play, Main Menu — NO Restart!) ---
	_pause_main_view = VBoxContainer.new()
	_pause_main_view.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_main_view.add_theme_constant_override("separation", 12)
	pause_stack.add_child(_pause_main_view)

	_pause_title_lbl = Label.new()
	_pause_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title_lbl.uppercase = true
	_pause_title_lbl.add_theme_font_override("font", _font_display)
	_pause_title_lbl.add_theme_font_size_override("font_size", 32)
	_pause_title_lbl.add_theme_color_override("font_color", COL_PAPER)
	_pause_main_view.add_child(_pause_title_lbl)

	var p_sep := ColorRect.new()
	p_sep.custom_minimum_size = Vector2(0, 1)
	p_sep.color = COL_RULE
	_pause_main_view.add_child(p_sep)

	_btn_resume = Button.new()
	_btn_resume.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_resume, true, false)
	_btn_resume.pressed.connect(func():
		toggle_pause_modal(false)
		resume_requested.emit()
	)
	_pause_main_view.add_child(_btn_resume)

	_btn_pause_settings = Button.new()
	_btn_pause_settings.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_pause_settings, false, false)
	_btn_pause_settings.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_subview("settings")
	)
	_pause_main_view.add_child(_btn_pause_settings)

	_btn_pause_how = Button.new()
	_btn_pause_how.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_pause_how, false, false)
	_btn_pause_how.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_subview("how")
	)
	_pause_main_view.add_child(_btn_pause_how)

	# Keep _btn_restart hidden (removed from Pause per UX spec)
	_btn_restart = Button.new()
	_btn_restart.visible = false
	_pause_main_view.add_child(_btn_restart)

	_btn_to_menu = Button.new()
	_btn_to_menu.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_to_menu, false, false)
	_btn_to_menu.pressed.connect(func():
		toggle_pause_modal(false)
		return_to_menu_requested.emit()
	)
	_pause_main_view.add_child(_btn_to_menu)

	# Separate floating Invite button directly below Pause modal in Co-op
	_btn_pause_invite = Button.new()
	_btn_pause_invite.theme = _theme
	_anchor_box(_btn_pause_invite, 0.5, 0.5, 0.5, 0.5, -240.0, 224.0, 240.0, 276.0)
	_btn_pause_invite.custom_minimum_size = Vector2(480, 52)
	_style_button(_btn_pause_invite, false, false)
	_btn_pause_invite.add_theme_stylebox_override("normal", _make_box(COL_PANEL, Color(COL_PHOSPHOR, 0.72), 3, 16, 10, 1))
	_btn_pause_invite.add_theme_stylebox_override("hover", _make_box(COL_PANEL_HI, COL_PHOSPHOR, 3, 16, 10, 1))
	_btn_pause_invite.add_theme_color_override("font_color", COL_PHOSPHOR)
	_attach_corner_ticks(_btn_pause_invite, COL_PHOSPHOR, 8.0, 1.0)
	_btn_pause_invite.visible = false
	_btn_pause_invite.pressed.connect(func():
		if NetRelay.room_code.is_empty():
			return
		var msg := AndroidDevice.build_invite_message(NetRelay.room_code, "", Loc.current_lang)
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(msg)
		AndroidDevice.share_text(Loc.t("GAME_TITLE"), msg)
		var toast_key := "TOAST_INVITE_CODE_ONLY" if OS.has_feature("web") else "TOAST_INVITE_SHARED"
		show_toast(Loc.t(toast_key) % NetRelay.room_code)
	)
	add_child(_btn_pause_invite)

	# --- PAUSE VIEW 2: SETTINGS (General: Camera Sens + Master Vol | Microphone: 3 mode buttons + Mic/Team/Peer sliders) ---
	_pause_settings_view = VBoxContainer.new()
	_pause_settings_view.add_theme_constant_override("separation", 12)
	_pause_settings_view.visible = false
	pause_stack.add_child(_pause_settings_view)

	var ps_hdr := HBoxContainer.new()
	ps_hdr.add_theme_constant_override("separation", 10)
	_pause_settings_view.add_child(ps_hdr)

	_pause_settings_title = Label.new()
	_pause_settings_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_settings_title.uppercase = true
	_pause_settings_title.add_theme_font_override("font", _font_display)
	_pause_settings_title.add_theme_font_size_override("font_size", 28)
	_pause_settings_title.add_theme_color_override("font_color", COL_PAPER)
	ps_hdr.add_child(_pause_settings_title)

	_btn_pause_settings_back = Button.new()
	_btn_pause_settings_back.custom_minimum_size = Vector2(128, 44)
	_style_button(_btn_pause_settings_back, false, false)
	_btn_pause_settings_back.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_subview("main")
	)
	ps_hdr.add_child(_btn_pause_settings_back)

	var ps_tabs := HBoxContainer.new()
	ps_tabs.add_theme_constant_override("separation", 10)
	_pause_settings_view.add_child(ps_tabs)

	_pause_tab_general = Button.new()
	_pause_tab_general.custom_minimum_size = Vector2(0, 48)
	_pause_tab_general.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_tab_general.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_settings_tab("general")
	)
	ps_tabs.add_child(_pause_tab_general)

	_pause_tab_mic = Button.new()
	_pause_tab_mic.custom_minimum_size = Vector2(0, 48)
	_pause_tab_mic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_tab_mic.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_settings_tab("mic")
	)
	ps_tabs.add_child(_pause_tab_mic)

	# Sub-tab A: General Settings (Camera Sensitivity + Master Volume)
	_pause_gen_box = VBoxContainer.new()
	_pause_gen_box.add_theme_constant_override("separation", 10)
	_pause_settings_view.add_child(_pause_gen_box)

	var ps_sens_row := HBoxContainer.new()
	_pause_gen_box.add_child(ps_sens_row)
	_pause_lbl_sens = Label.new()
	_pause_lbl_sens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_lbl_sens.add_theme_font_size_override("font_size", 20)
	_pause_lbl_sens.add_theme_color_override("font_color", COL_PAPER)
	ps_sens_row.add_child(_pause_lbl_sens)
	_pause_val_sens = Label.new()
	_pause_val_sens.add_theme_font_override("font", _font_mono_bold)
	_pause_val_sens.add_theme_font_size_override("font_size", 20)
	_pause_val_sens.add_theme_color_override("font_color", COL_SODIUM)
	ps_sens_row.add_child(_pause_val_sens)

	_pause_slider_sens = TouchSlider.new()
	_pause_slider_sens.custom_minimum_size = Vector2(0, 44)
	_pause_slider_sens.min_value = 0.3
	_pause_slider_sens.max_value = 2.5
	_pause_slider_sens.step = 0.05
	_pause_slider_sens.value = SaveState.look_sensitivity
	_pause_slider_sens.value_changed.connect(func(v: float):
		SaveState.look_sensitivity = v
		SaveState.save_profile()
		if _slider_sens != null:
			_slider_sens.set_value_no_signal(v)
		refresh_texts()
	)
	_pause_gen_box.add_child(_pause_slider_sens)

	var ps_vol_row := HBoxContainer.new()
	_pause_gen_box.add_child(ps_vol_row)
	_pause_lbl_vol = Label.new()
	_pause_lbl_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_lbl_vol.add_theme_font_size_override("font_size", 20)
	_pause_lbl_vol.add_theme_color_override("font_color", COL_PAPER)
	ps_vol_row.add_child(_pause_lbl_vol)
	_pause_val_vol = Label.new()
	_pause_val_vol.add_theme_font_override("font", _font_mono_bold)
	_pause_val_vol.add_theme_font_size_override("font_size", 20)
	_pause_val_vol.add_theme_color_override("font_color", COL_SODIUM)
	ps_vol_row.add_child(_pause_val_vol)

	_pause_slider_vol = TouchSlider.new()
	_pause_slider_vol.custom_minimum_size = Vector2(0, 44)
	_pause_slider_vol.min_value = 0.05
	_pause_slider_vol.max_value = 1.2
	_pause_slider_vol.step = 0.05
	_pause_slider_vol.value = SaveState.master_volume
	_pause_slider_vol.value_changed.connect(func(v: float):
		SaveState.master_volume = v
		SaveState.save_profile()
		if _slider_vol != null:
			_slider_vol.set_value_no_signal(v)
		refresh_texts()
	)
	_pause_gen_box.add_child(_pause_slider_vol)

	# Sub-tab B: Microphone & Squad Voice Settings (3 mic mode buttons + Mic/Team/Per-player sliders)
	_pause_mic_box = VBoxContainer.new()
	_pause_mic_box.add_theme_constant_override("separation", 10)
	_pause_mic_box.visible = false
	_pause_settings_view.add_child(_pause_mic_box)

	_pause_voice_title = Label.new()
	_pause_voice_title.visible = false
	_pause_mic_box.add_child(_pause_voice_title)

	_pause_mic_mode = _make_mic_button()
	_pause_mic_mode.visible = false
	_pause_mic_box.add_child(_pause_mic_mode)

	var mic_mode_row := HBoxContainer.new()
	mic_mode_row.add_theme_constant_override("separation", 8)
	_pause_mic_box.add_child(mic_mode_row)
	_pause_mic_mode_btns.clear()
	for m_idx in range(3):
		var mb := Button.new()
		mb.custom_minimum_size = Vector2(0, 46)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_m := m_idx
		mb.pressed.connect(func():
			SynthAudio.play_2d("ui_click", -5.0)
			SaveState.mic_mode = cap_m
			SaveState.save_profile()
			refresh_texts()
		)
		mic_mode_row.add_child(mb)
		_pause_mic_mode_btns.append(mb)

	var voice_scroll := ScrollContainer.new()
	voice_scroll.custom_minimum_size = Vector2(0, 320)
	voice_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	voice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pause_mic_box.add_child(voice_scroll)

	_pause_voice = VoiceSettings.new(true)
	_pause_voice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	voice_scroll.add_child(_pause_voice)

	# --- PAUSE VIEW 3: HOW TO PLAY (4-page illustrated Field Manual moved out of Main Menu) ---
	_pause_how_view = VBoxContainer.new()
	_pause_how_view.add_theme_constant_override("separation", 10)
	_pause_how_view.visible = false
	pause_stack.add_child(_pause_how_view)

	var ph_hdr := HBoxContainer.new()
	ph_hdr.add_theme_constant_override("separation", 10)
	_pause_how_view.add_child(ph_hdr)

	_how_title_lbl = Label.new()
	_how_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_how_title_lbl.uppercase = true
	_how_title_lbl.add_theme_font_override("font", _font_display)
	_how_title_lbl.add_theme_font_size_override("font_size", 28)
	_how_title_lbl.add_theme_color_override("font_color", COL_PAPER)
	ph_hdr.add_child(_how_title_lbl)
	_pause_how_title = _how_title_lbl

	_btn_pause_how_back = Button.new()
	_btn_pause_how_back.custom_minimum_size = Vector2(128, 44)
	_style_button(_btn_pause_how_back, false, false)
	_btn_pause_how_back.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		_set_pause_subview("main")
	)
	ph_hdr.add_child(_btn_pause_how_back)

	_how_sketch = Sketch.new()
	_how_sketch.custom_minimum_size.y = 154
	_pause_how_view.add_child(_how_sketch)
	_how_body_lbl = Label.new()
	_how_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_how_body_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_how_body_lbl.custom_minimum_size.y = 70
	_how_body_lbl.add_theme_font_size_override("font_size", 21)
	_how_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_how_view.add_child(_how_body_lbl)

	var pages := HBoxContainer.new()
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_how_view.add_child(pages)
	_page_buttons.clear()
	for direction in [-1, 0, 1]:
		if direction == 0:
			_how_index = Label.new()
			_how_index.custom_minimum_size.x = 140
			_how_index.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_how_index.add_theme_font_size_override("font_size", 22)
			pages.add_child(_how_index)
			continue
		var flip := Button.new()
		_style_button(flip)
		_page_buttons.append(flip)
		flip.add_theme_font_size_override("font_size", 22)
		flip.custom_minimum_size = Vector2(168, 52)
		flip.pressed.connect(_turn_page.bind(direction))
		pages.add_child(flip)

	var how_scroll := ScrollContainer.new()
	how_scroll.custom_minimum_size = Vector2(0, 140)
	how_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	how_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pause_how_view.add_child(how_scroll)
	_manual_keys_grid = GridContainer.new()
	_manual_keys_grid.columns = 2
	_manual_keys_grid.add_theme_constant_override("h_separation", 14)
	_manual_keys_grid.add_theme_constant_override("v_separation", 7)
	how_scroll.add_child(_manual_keys_grid)
	_manual_keys_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var key_specs := [
		["WASD", "KEY_MOVE"],
		["SHIFT", "KEY_SPRINT"],
		["E / LMB", "KEY_INTERACT"],
		["F", "KEY_LIGHT"],
		["R", "KEY_CELL"],
		["C", "KEY_CROUCH"],
		["SPACE", "KEY_COOLING"],
		["G / Q", "KEY_THROW"],
		["RMB", "KEY_USE"],
		["TAB", "KEY_DOSSIER"],
		["T", "KEY_CHAT"],
	]
	_manual_key_rows.clear()
	for ks in key_specs:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		_manual_keys_grid.add_child(row)

		var cap_panel := PanelContainer.new()
		cap_panel.custom_minimum_size = Vector2(82, 28)
		cap_panel.add_theme_stylebox_override("panel", _make_box(COL_INK, COL_RULE_STRONG, 2, 6, 3, 1))
		row.add_child(cap_panel)

		var cap_lbl := Label.new()
		cap_lbl.text = ks[0]
		cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cap_lbl.add_theme_font_override("font", _font_mono_bold)
		cap_lbl.add_theme_font_size_override("font_size", 16)
		cap_lbl.add_theme_color_override("font_color", COL_SODIUM)
		cap_panel.add_child(cap_lbl)

		var desc_lbl := Label.new()
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_lbl.add_theme_font_override("font", _font_sans)
		desc_lbl.add_theme_font_size_override("font_size", 18)
		desc_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)
		row.add_child(desc_lbl)

		_manual_key_rows.append({"id": ks[1], "lbl": desc_lbl})

	_btn_replay_tutorial = Button.new()
	_btn_replay_tutorial.custom_minimum_size = Vector2(0, 46)
	_style_button(_btn_replay_tutorial, false, not SaveState.tutorial_completed)
	_btn_replay_tutorial.add_theme_font_size_override("font_size", 18)
	_btn_replay_tutorial.pressed.connect(func():
		SynthAudio.play_2d("ui_click", -5.0)
		SaveState.tutorial_completed = false
		SaveState.double_tap_hints_done = 0
		SaveState.save_profile()
		refresh_texts()
	)
	_pause_how_view.add_child(_btn_replay_tutorial)

	_end_modal = PanelContainer.new()
	_end_modal.theme = _theme
	_anchor_box(_end_modal, 0.5, 0.5, 0.5, 0.5, -260.0, -232.0, 260.0, 232.0)
	_end_modal.custom_minimum_size = Vector2(520, 412)
	_end_modal.add_theme_stylebox_override("panel", modal_style)
	_attach_corner_ticks(_end_modal, COL_SODIUM, 12.0, 1.0)
	_end_modal.visible = false
	add_child(_end_modal)

	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 14)
	_end_modal.add_child(ev)

	_end_title_lbl = Label.new()
	_end_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title_lbl.uppercase = true
	_end_title_lbl.add_theme_font_override("font", _font_display)
	_end_title_lbl.add_theme_font_size_override("font_size", 36)
	ev.add_child(_end_title_lbl)

	var e_sep := ColorRect.new()
	e_sep.custom_minimum_size = Vector2(0, 1)
	e_sep.color = COL_RULE
	ev.add_child(e_sep)

	_end_sub_lbl = Label.new()
	_end_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_sub_lbl.add_theme_font_override("font", _font_sans)
	_end_sub_lbl.add_theme_font_size_override("font_size", 20)
	_end_sub_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)
	ev.add_child(_end_sub_lbl)

	_btn_play_again = Button.new()
	_btn_play_again.custom_minimum_size = Vector2(0, 52)
	_style_button(_btn_play_again, true, false)
	_btn_play_again.pressed.connect(func():
		_end_modal.visible = false
		_modal_scrim.visible = false
		restart_match_requested.emit()
	)
	ev.add_child(_btn_play_again)

	_btn_end_share = Button.new()
	_btn_end_share.custom_minimum_size = Vector2(0, 48)
	_style_button(_btn_end_share, false, false)
	_btn_end_share.add_theme_color_override("font_color", COL_PHOSPHOR)
	_btn_end_share.pressed.connect(func():
		var msg := AndroidDevice.build_result_share_message(_end_last_victory, _end_last_elapsed, _match_peak_db, Loc.current_lang)
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(msg)
		var opened := AndroidDevice.share_text(Loc.t("GAME_TITLE"), msg)
		show_toast(Loc.t("TOAST_RESULT_SHARED" if opened else "TOAST_RESULT_COPIED"))
	)
	ev.add_child(_btn_end_share)

	_btn_end_rate = Button.new()
	_btn_end_rate.custom_minimum_size = Vector2(0, 48)
	_style_button(_btn_end_rate, false, false)
	_btn_end_rate.add_theme_color_override("font_color", COL_SODIUM)
	_btn_end_rate.visible = false
	_btn_end_rate.pressed.connect(_on_rate_game_pressed)
	ev.add_child(_btn_end_rate)

	_btn_end_menu = Button.new()
	_btn_end_menu.custom_minimum_size = Vector2(0, 50)
	_style_button(_btn_end_menu, false, false)
	_btn_end_menu.pressed.connect(func():
		_end_modal.visible = false
		_modal_scrim.visible = false
		return_to_menu_requested.emit()
	)
	ev.add_child(_btn_end_menu)


func _reset_chase_panic_fx() -> void:
	_chase_intensity = 0.0
	_chase_prox = 0.0
	_chase_pulse_t = 0.0
	if _chase_panic_overlay != null:
		_chase_panic_overlay.visible = false
	if _chase_vignette != null:
		_chase_vignette.modulate.a = 0.0
	if _chase_interference != null:
		_chase_interference.visible = false
	if _acoustic_scope != null:
		_acoustic_scope.chase_flare = 0.0


func show_main_menu() -> void:
	show()
	if not _active_menu_tab.is_empty() and NetRelay.room_code.is_empty():
		_switch_menu_card("")
	_menu_root.visible = true
	_transmission = 0
	_radio_wait = 0.0
	_hud_root.visible = false
	_safe_modal.visible = false
	_pause_modal.visible = false
	_sync_pause_invite_visibility()
	_end_modal.visible = false
	_modal_scrim.visible = false
	_black_curtain.visible = false
	_wakeup_timer = 0.0
	_wakeup_overlay.visible = false
	_set_visor_damage(0.0)
	_reset_chase_panic_fx()
	_tut_active = false
	_tut_step = 0
	_tut_card.visible = false
	_danger_overlay.color.a = 0.0
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_refresh_record_readout()
	_card_coop.refresh_texts()
	_sync_menu_mic()


func _sync_menu_mic() -> void:
	var briefing := _card_coop.visible and (not NetRelay.room_code.is_empty() or _card_coop.is_identity_gate_visible())
	_menu_nav.visible = not briefing
	_monster_window.visible = not briefing
	if not _menu_root.visible:
		return
	if _card_settings.visible:
		AcousticBus.set_context(AcousticBus.Context.TEST)
	elif _card_coop.visible and not NetRelay.room_code.is_empty():
		AcousticBus.set_context(AcousticBus.Context.LOBBY)
	else:
		AcousticBus.set_context(AcousticBus.Context.IDLE)


func show_gameplay_hud() -> void:
	show()
	_black_curtain.visible = false
	_menu_root.visible = false
	_hud_root.visible = true
	set_aim_prompt("")
	_restore_touch()
	AcousticBus.set_context(AcousticBus.Context.MATCH)
	if _ascii_cctv_stamp != null:
		_ascii_cctv_stamp.match_sec = 0.0
	_safe_modal.visible = false
	_pause_modal.visible = false
	_sync_pause_invite_visibility()
	_end_modal.visible = false
	_modal_scrim.visible = false
	_set_visor_damage(0.0)
	_reset_chase_panic_fx()
	_wakeup_timer = 0.0
	_wakeup_overlay.visible = false
	_match_peak_db = 18
	_dossier_pinned = false
	_dossier_peek_timer = 4.0
	_dossier_card.visible = true
	_style_button(_btn_dossier, false, false)
	clear_chat()
	_update_sector_label()
	if DisplayServer.get_name() != "headless" and not _is_touch_device:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if YandexSDK != null:
		YandexSDK.gameplay_start()
	if not _tut_active:
		show_toast(Loc.t("START_GOAL_TOAST"))
		_toast_timer = 6.5
	refresh_inventory_bar()


func set_sector_name(sector_txt: String) -> void:
	_sector_text = sector_txt.strip_edges()
	_update_sector_label()


func _update_sector_label() -> void:
	if _sector_lbl == null:
		return
	if _sector_text.is_empty():
		_sector_lbl.text = Loc.t("SECTOR_DEFAULT")
	else:
		_sector_lbl.text = _sector_text


func toggle_pause_modal(open: bool) -> void:
	if open and _chat_panel != null and _chat_panel.visible:
		toggle_chat_input(false)
	_pause_modal.visible = open
	_modal_scrim.visible = open or _safe_modal.visible or _end_modal.visible
	if open:
		_release_mic()
		_pause_settings_tab = "general"
		_set_pause_subview("main")
		if _pause_slider_sens != null:
			_pause_slider_sens.set_value_no_signal(SaveState.look_sensitivity)
		if _pause_slider_vol != null:
			_pause_slider_vol.set_value_no_signal(SaveState.master_volume)
		_sync_pause_invite_visibility()
		_tween_pop_in(_pause_modal, 0.96, 0.88, 0.18)
	else:
		_sync_pause_invite_visibility()
	if player != null:
		player.controls_enabled = not open
	if open:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if YandexSDK != null:
			YandexSDK.gameplay_stop()
	else:
		if DisplayServer.get_name() != "headless" and not _is_touch_device:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if YandexSDK != null:
			YandexSDK.gameplay_start()


func show_cage_curtain(visible_flag: bool) -> void:
	_black_curtain.visible = visible_flag
	if visible_flag:
		_reset_chase_panic_fx()
		_curtain_title.text = Loc.t("CAGE_TRANSITION_TITLE")
		_curtain_sub.text = ""
		_curtain_sub.visible = false
		_tween_pop_in(_curtain_title, 1.0, 0.0, 0.28)


func show_loading_curtain(visible_flag: bool) -> void:
	_black_curtain.visible = visible_flag
	if visible_flag:
		_curtain_title.text = Loc.t("LOADING")
		_curtain_sub.text = ""
		_curtain_sub.visible = false
		_curtain_title.modulate.a = 1.0
		_curtain_title.scale = Vector2.ONE


func _process(delta: float) -> void:
	var rm := _get_reduce_motion()
	var fx_tension := clampf(_chase_intensity * lerpf(0.35, 1.0, _chase_prox), 0.0, 1.0)
	if _post_fx_mat != null:
		if not rm:
			_post_fx_time += delta
		_post_fx_mat.set_shader_parameter("time_sec", _post_fx_time)
		_post_fx_mat.set_shader_parameter("tension", fx_tension)
		_post_fx_mat.set_shader_parameter("reduce_motion", 1.0 if rm else 0.0)

	# Animated ASCII Glitch UI tick (menu banner wave, global micro-tears, CCTV stamp)
	var glitch_drive := maxf(fx_tension, clampf(AcousticBus.current_noise_level * 0.65, 0.0, 0.60) if _hud_root != null and _hud_root.visible else 0.0)
	if _ascii_glitch_overlay != null:
		_ascii_glitch_overlay.tick(delta, glitch_drive, rm)
	if _ascii_cctv_stamp != null and _hud_root != null and _hud_root.visible:
		_ascii_cctv_stamp.tick(delta, glitch_drive, rm)
	if _menu_root.visible:
		_radio_wait = maxf(0.0, _radio_wait - delta)
		if _card_settings != null and _card_settings.visible and _btn_mic_mode != null and SaveState.mic_mode != SaveState.MIC_OFF:
			_btn_mic_mode.queue_redraw()
	elif _pause_modal.visible and SaveState.mic_mode != SaveState.MIC_OFF:
		_pause_mic_mode.queue_redraw()

	if _wakeup_timer > 0.0:
		_wakeup_timer = maxf(0.0, _wakeup_timer - delta)
		if _wakeup_timer <= 0.0:
			_wakeup_overlay.visible = false
		else:
			_wakeup_overlay.queue_redraw()

	if _tap_ripple_timer > 0.0:
		_tap_ripple_timer = maxf(0.0, _tap_ripple_timer - delta)
		if _tap_ripple_timer <= 0.0:
			_tap_ripple_ctrl.visible = false
		else:
			_tap_ripple_ctrl.queue_redraw()

	if not _chat_entries.is_empty() and _hud_root != null and _hud_root.visible:
		var open_chat := _chat_panel != null and _chat_panel.visible
		if not open_chat:
			for e in _chat_entries:
				e["ttl"] = maxf(0.0, float(e["ttl"]) - delta)
			_refresh_chat_feed_visibility()


func _spawn_tap_ripple(pos: Vector2) -> void:
	if _tap_ripple_ctrl == null or _get_reduce_motion():
		return
	_tap_ripple_pos = pos
	_tap_ripple_timer = 0.28
	_tap_ripple_ctrl.visible = true
	_tap_ripple_ctrl.queue_redraw()


func play_cage_wakeup_effect(duration: float = 2.5) -> void:
	if DisplayServer.get_name() == "headless":
		_wakeup_timer = 0.0
		if _wakeup_overlay != null:
			_wakeup_overlay.visible = false
		return
	_wakeup_duration = maxf(0.2, duration)
	_wakeup_timer = _wakeup_duration
	if _wakeup_overlay != null:
		_wakeup_overlay.visible = true
		_wakeup_overlay.queue_redraw()


func _draw_wakeup_overlay() -> void:
	if _wakeup_timer <= 0.0:
		return
	var sz := _wakeup_overlay.size
	if sz.x < 8.0 or sz.y < 8.0:
		return
	var prog := clampf(1.0 - (_wakeup_timer / _wakeup_duration), 0.0, 1.0)
	var rm := _get_reduce_motion()
	# Smooth ease-out clearing + subtle mid-blink dip unless reduce_motion
	var open_amt := 1.0 - pow(1.0 - prog, 1.8)
	if not rm and prog > 0.20 and prog < 0.44:
		var blink_phase := (prog - 0.20) / 0.24
		open_amt *= (1.0 - 0.55 * sin(blink_phase * PI))

	var haze_a := clampf((1.0 - open_amt) * 0.82, 0.0, 0.90)
	# Murky dark-teal/ink groggy haze
	_wakeup_overlay.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.035, 0.048, 0.045, haze_a), true)

	# Soft multi-band eyelid curtain & peripheral blur darkness
	var lid_ratio := clampf(0.52 * (1.0 - open_amt), 0.0, 0.52)
	if lid_ratio > 0.01:
		var lid_h := sz.y * lid_ratio
		for b_i in range(4):
			var frac := float(b_i + 1) / 4.0
			var band_h := lid_h * (1.35 - frac * 0.25)
			var band_a := clampf((1.0 - open_amt) * (0.28 + 0.18 * frac), 0.0, 0.92)
			var band_col := Color(COL_INK.r, COL_INK.g, COL_INK.b, band_a)
			_wakeup_overlay.draw_rect(Rect2(0, 0, sz.x, minf(sz.y * 0.55, band_h)), band_col, true)
			_wakeup_overlay.draw_rect(Rect2(0, maxf(sz.y * 0.45, sz.y - band_h), sz.x, minf(sz.y * 0.55, band_h)), band_col, true)

	var side_w := sz.x * clampf(0.18 * (1.0 - prog), 0.0, 0.22)
	if side_w > 1.0:
		var side_col := Color(COL_INK.r, COL_INK.g, COL_INK.b, clampf((1.0 - prog) * 0.65, 0.0, 0.8))
		_wakeup_overlay.draw_rect(Rect2(0, 0, side_w, sz.y), side_col, true)
		_wakeup_overlay.draw_rect(Rect2(sz.x - side_w, 0, side_w, sz.y), side_col, true)


func is_tutorial_active() -> bool:
	return _tut_active


func start_tutorial_if_needed(force: bool = false) -> void:
	if not force and SaveState.tutorial_completed:
		_tut_active = false
		_tut_step = 0
		_tut_card.visible = false
		return
	_tut_active = true
	_dossier_peek_timer = 0.0
	_dossier_card.hide()
	_tut_step = 1
	_toast_plate.hide()
	_page_time = 6.5
	_refresh_tutorial_card()
	_tut_card.visible = true
	_tween_pop_in(_tut_card, 0.98, 0.90, 0.18)


func advance_tutorial_if_step(step_idx: int) -> void:
	if not _tut_active or _tut_step != step_idx:
		return
	if _tut_step >= 4:
		dismiss_tutorial()
		return
	_tut_step += 1
	_page_time = 6.5
	_tut_card.show()
	_refresh_tutorial_card()
	_tween_pop_in(_tut_card, 0.985, 0.92, 0.14)


func dismiss_tutorial() -> void:
	_tut_active = false
	_tut_step = 0
	if _tut_card != null:
		_tut_card.visible = false
	SaveState.tutorial_completed = true
	SaveState.save_profile()
	refresh_texts()


func _refresh_tutorial_card() -> void:
	if _tut_card == null:
		return
	_tut_header_lbl.text = Loc.t("TUT_HEADER")
	_tut_skip_btn.text = Loc.t("TUT_SKIP")
	var clamped_step := clampi(_tut_step, 1, 4)
	_tut_step_lbl.text = "%d/4" % clamped_step
	_tut_sketch.page = clamped_step
	_tut_body_lbl.text = _field_text(clamped_step)
	_tut_next_btn.text = Loc.t("TUT_DONE" if clamped_step >= 4 else "TUT_NEXT")
	if not _is_touch_device:
		_tut_next_btn.text += " [Enter]"
		_tut_skip_btn.text += " [K]"


func set_spectator_target(ally_name: String) -> void:
	_spectate_target_name = ally_name
	var is_spec := not ally_name.is_empty()
	if _spectator_bar != null:
		_spectator_bar.visible = is_spec
	if _btn_spectate_next != null:
		_btn_spectate_next.text = Loc.t("SPECTATE_NEXT_BTN")
	if is_spec:
		AcousticBus.set_context(AcousticBus.Context.IDLE)
		_set_touch_controls_visible(_touch_controls_visible)
		set_aim_prompt("")
		for sb in _slot_btns:
			if sb != null:
				sb.visible = false
		if _held_item_lbl != null:
			_held_item_lbl.visible = false
	else:
		for sb in _slot_btns:
			if sb != null:
				sb.visible = true
		if _held_item_lbl != null:
			_held_item_lbl.visible = true
		_set_touch_controls_visible(_touch_controls_visible)


func show_end_screen(victory: bool, elapsed_sec: float, squad_wiped: bool = false) -> void:
	set_spectator_target("")
	AcousticBus.set_context(AcousticBus.Context.IDLE)
	if YandexSDK != null:
		YandexSDK.gameplay_stop()
	_hud_root.hide()
	_end_modal.visible = true
	_modal_scrim.visible = true
	if _tut_card != null:
		_tut_card.visible = false
	if player != null:
		player.controls_enabled = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_end_last_victory = victory
	_end_last_elapsed = elapsed_sec
	var peak_str := Loc.t("END_PEAK_NOISE") % _match_peak_db
	if _btn_end_share != null:
		_btn_end_share.text = Loc.t("END_SHARE_BTN")
	if _btn_end_rate != null:
		_btn_end_rate.text = Loc.t("RATE_GAME_BTN")
		_btn_end_rate.visible = victory and not OS.has_feature("web")
	if victory:
		var mins := int(elapsed_sec) / 60
		var secs := int(elapsed_sec) % 60
		var t_str := "%02d:%02d" % [mins, secs]
		_end_title_lbl.text = Loc.t("VICTORY_TITLE")
		_end_title_lbl.add_theme_color_override("font_color", COL_PHOSPHOR)
		_set_corner_tick_color(_end_modal, COL_PHOSPHOR)
		_end_sub_lbl.text = "%s\n%s" % [Loc.t("VICTORY_STATS") % t_str, peak_str]
	else:
		_end_title_lbl.text = Loc.t("GAMEOVER_TITLE")
		_end_title_lbl.add_theme_color_override("font_color", COL_SIGNAL)
		_set_corner_tick_color(_end_modal, COL_SIGNAL)
		_end_sub_lbl.text = "%s\n%s" % [Loc.t("GAMEOVER_SQUAD_SUB" if squad_wiped else "GAMEOVER_SUB"), peak_str]
	_tween_pop_in(_end_modal, 0.96, 0.88, 0.22)


func update_objectives(planks_done: bool, cable_done: bool, power_done: bool, padlock_done: bool) -> void:
	var prev_count := _seals_done_count
	_obj_done_flags = [planks_done, cable_done, power_done, padlock_done]
	_seals_done_count = int(planks_done) + int(cable_done) + int(power_done) + int(padlock_done)
	_btn_dossier.text = ""
	_btn_dossier.tooltip_text = Loc.t("DOSSIER_BTN") % _seals_done_count
	_btn_dossier.queue_redraw()

	if _seals_done_count >= 4:
		_obj_header_lbl.text = Loc.t("OBJ_OPEN_EXIT")
		_obj_header_lbl.add_theme_color_override("font_color", COL_PHOSPHOR)
		_set_corner_tick_color(_dossier_card, COL_PHOSPHOR)
	else:
		_obj_header_lbl.text = Loc.t("OBJ_HEADER") % _seals_done_count
		_obj_header_lbl.add_theme_color_override("font_color", COL_SODIUM)
		_set_corner_tick_color(_dossier_card, COL_SODIUM)

	_set_obj_row("planks", Loc.t("OBJ_PLANKS"), planks_done)
	_set_obj_row("cable", Loc.t("OBJ_CABLE"), cable_done)
	_set_obj_row("power", Loc.t("CLOSE_RELAY" if relay_pending else "OBJ_POWER"), power_done)
	_set_obj_row("padlock", Loc.t("OBJ_PADLOCK"), padlock_done)

	if player != null and not player.known_safe_code.is_empty():
		_dossier_code_lbl.text = Loc.t("STRIP") % player.known_safe_code
		_dossier_code_lbl.add_theme_color_override("font_color", COL_SODIUM)
	else:
		_dossier_code_lbl.text = Loc.t("DOSSIER_HINT_KEY")
		_dossier_code_lbl.add_theme_color_override("font_color", COL_PAPER_DIM)

	if _seals_done_count != prev_count:
		_dossier_peek_timer = 5.0
		_dossier_card.visible = true


func _set_obj_row(key: String, label_txt: String, done: bool) -> void:
	var r: Label = _obj_rows[key]
	r.text = label_txt
	r.add_theme_color_override("font_color", COL_PHOSPHOR if done else COL_PAPER_DIM)
	var b: Control = _obj_boxes.get(key)
	if b != null:
		b.set_meta("done", done)
		b.queue_redraw()


func set_aim_prompt(text: String) -> void:
	if text.is_empty():
		_prompt_box.visible = false
		_reticle_active = false
		if _prompt_dt_hint_lbl != null:
			_prompt_dt_hint_lbl.visible = false
	else:
		_prompt_lbl.text = text
		_prompt_box.visible = true
		_reticle_active = true
		if _prompt_dt_hint_lbl != null:
			var show_dt := (_touch_controls_visible or _is_touch_device) and SaveState != null and SaveState.double_tap_hints_done < 3
			_prompt_dt_hint_lbl.visible = show_dt
			if show_dt:
				_prompt_dt_hint_lbl.text = Loc.t("PROMPT_DOUBLETAP_HINT") % mini(3, SaveState.double_tap_hints_done + 1)


func show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	if not msg.is_empty() and _font_mono_bold != null:
		var max_line := 0.0
		for ln in msg.split("\n"):
			max_line = maxf(max_line, _font_mono_bold.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
		_toast_lbl.custom_minimum_size.x = clampf(max_line + 18.0, 220.0, 560.0)
	_toast_plate.visible = not msg.is_empty()
	_toast_timer = 3.6


func show_toast_key(tkey: String) -> void:
	show_toast(Loc.t(tkey))


func refresh_inventory_bar() -> void:
	if player == null:
		return
	for i in range(ListenerPlayer.MAX_SLOTS):
		var item_id := player.inventory[i]
		var active := (i == player.selected_slot)
		var bg := COL_PANEL_HI if active else COL_PANEL
		var brd := COL_SODIUM if active else COL_RULE_STRONG
		var btn := _slot_btns[i]
		btn.add_theme_stylebox_override("normal", _make_box(bg, brd, 2, 4, 4, 1))
		btn.add_theme_stylebox_override("hover", _make_box(COL_PANEL_HI, COL_SODIUM if active else COL_PAPER_DIM, 2, 4, 4, 1))
		btn.add_theme_stylebox_override("pressed", _make_box(COL_PANEL_HI, COL_SODIUM, 2, 4, 4, 1))
		_attach_corner_ticks(btn, COL_SODIUM if active else Color(0, 0, 0, 0), 8.0, 1.0)
		_slot_icons[i].texture = AssetLibrary.get_item_icon(item_id) if not item_id.is_empty() else null
		if i < _slot_nums.size():
			var ncol := COL_SODIUM if active else (COL_PAPER_DIM if not item_id.is_empty() else COL_PAPER_MUTE)
			_slot_nums[i].add_theme_color_override("font_color", ncol)

	var eq := player.get_equipped_item()
	if eq.is_empty():
		_held_item_lbl.text = ""
	elif eq == "code_note":
		var c := player.known_safe_code if not player.known_safe_code.is_empty() else "????"
		_held_item_lbl.text = Loc.t("ITEM_code_note") % c
	else:
		_held_item_lbl.text = Loc.t("ITEM_" + eq)

	_sync_drop_button()

	if _dossier_code_lbl != null and not player.known_safe_code.is_empty():
		_dossier_code_lbl.text = Loc.t("STRIP") % player.known_safe_code
		_dossier_code_lbl.add_theme_color_override("font_color", COL_SODIUM)


func _switch_menu_card(which: String) -> void:
	_active_menu_tab = which
	menu_noise.emit()
	SynthAudio.play_2d("ui_click", -5.0)
	_card_solo.visible = (which == "solo")
	_card_coop.visible = (which == "coop")
	_card_settings.visible = (which == "settings")
	_card_how.visible = false
	_style_nav_switch(_btn_nav_solo, which == "solo")
	_style_nav_switch(_btn_nav_coop, which == "coop")
	_style_nav_switch(_btn_nav_settings, which == "settings")

	var active_card: PanelContainer = null
	if which == "solo":
		active_card = _card_solo
	elif which == "coop":
		active_card = _card_coop
		_card_coop.open_browser()
	elif which == "settings":
		active_card = _card_settings
	_sync_menu_mic()
	if active_card != null:
		var start_sc := 1.0 if which == "coop" else 0.975
		_tween_pop_in(active_card, start_sc, 0.90, 0.19)


func _refresh_diff_buttons() -> void:
	var keys := ["DIFF_PRACTICE", "DIFF_NORMAL", "DIFF_NIGHTMARE"]
	for i in range(3):
		var sel := (i == SaveState.difficulty)
		var btn := _diff_btns[i]
		btn.text = Loc.t(keys[i])
		_style_button(btn, false, sel)
		if sel:
			btn.add_theme_stylebox_override("normal", _make_box(Color("2f1c15"), Color("cc5839")))
			btn.add_theme_color_override("font_color", Color("ffb68b"))
		for st_name in ["normal", "hover", "pressed", "focus"]:
			var sb := btn.get_theme_stylebox(st_name)
			if sb is StyleBoxFlat:
				(sb as StyleBoxFlat).content_margin_left = 36
		btn.add_theme_font_size_override("font_size", 19)
		btn.queue_redraw()


func _refresh_record_readout() -> void:
	if _record_lbl == null:
		return
	var esc := SaveState.total_escapes
	var best := SaveState.best_escape_sec
	if esc > 0:
		if best > 0.0:
			var mins := int(best) / 60
			var secs := int(best) % 60
			var t_str := "%02d:%02d" % [mins, secs]
			_record_lbl.text = Loc.t("RECORD") % [esc, t_str]
		else:
			_record_lbl.text = Loc.t("ESCAPES") % esc
		_record_lbl.add_theme_color_override("font_color", COL_PHOSPHOR)
		_set_corner_tick_color(_record_plate, COL_PHOSPHOR)
	else:
		_record_lbl.text = Loc.t("ESCAPES") % 0
		_record_lbl.add_theme_color_override("font_color", COL_SODIUM)
		_set_corner_tick_color(_record_plate, Color(COL_SODIUM, 0.65))


func _on_quit_pressed() -> void:
	_release_mic()
	NetRelay.start_solo_mode()
	SaveState.save_profile()
	SynthAudio.stop_loops()
	get_tree().quit()


func _on_rate_game_pressed() -> void:
	SynthAudio.play_2d("ui_click", -5.0)
	SaveState.mark_review_opened_manually()
	if AndroidDevice.open_store_review():
		show_toast(Loc.t("TOAST_RATE_OPENED"))


func refresh_texts() -> void:
	var direction := Control.LAYOUT_DIRECTION_RTL if Loc.current_lang == "ar" else Control.LAYOUT_DIRECTION_LTR
	for panel in [_settings_contents, _pause_modal, _end_modal]:
		panel.layout_direction = direction
	var title_txt := Loc.t("GAME_TITLE")
	_menu_title_lbl.text = title_txt.replace(" ", "\n")
	var title_fs := 82
	for word in title_txt.to_upper().split(" "):
		while title_fs > 40 and _font_display.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs).x > 312.0:
			title_fs -= 1
	_menu_title_lbl.add_theme_font_size_override("font_size", title_fs)
	_menu_sub_lbl.text = Loc.t("GAME_SUBTITLE")
	_refresh_record_readout()

	_btn_nav_solo.text = Loc.t("MENU_PLAY_SOLO")
	_btn_nav_coop.text = Loc.t("MENU_PLAY_COOP")
	_btn_nav_settings.text = Loc.t("MENU_SETTINGS")
	_btn_nav_how.text = Loc.t("MENU_HOW_TO_PLAY")
	if _btn_nav_quit != null:
		_btn_nav_quit.text = Loc.t("MENU_QUIT")

	_diff_title_lbl.text = Loc.t("DIFF_TITLE")
	_btn_begin_solo.text = Loc.t("START_GAME_BTN")
	_refresh_diff_buttons()

	_card_coop.refresh_texts()

	_set_title_lbl.text = Loc.t("SETTINGS_TITLE")
	_lbl_sens.text = Loc.t("SET_SENS")
	_val_sens_lbl.text = "%.2fx" % SaveState.look_sensitivity
	_lbl_vol.text = Loc.t("SET_VOL")
	_val_vol_lbl.text = "%d%%" % int(round(SaveState.master_volume * 100.0))
	if _pause_lbl_sens != null:
		_pause_lbl_sens.text = Loc.t("SET_SENS")
		_pause_val_sens.text = "%.2fx" % SaveState.look_sensitivity
		_pause_lbl_vol.text = Loc.t("SET_VOL")
		_pause_val_vol.text = "%d%%" % int(round(SaveState.master_volume * 100.0))
	if _pause_settings_title != null:
		_pause_settings_title.text = Loc.t("SETTINGS_TITLE")
		_btn_pause_settings_back.text = Loc.t("MENU_BACK")
		_btn_pause_how_back.text = Loc.t("MENU_BACK")
		_pause_tab_general.text = Loc.t("PAUSE_TAB_GENERAL")
		_pause_tab_mic.text = Loc.t("PAUSE_TAB_MIC")
		_set_pause_settings_tab(_pause_settings_tab)
		_refresh_pause_mic_mode_buttons()
	if _chat_input != null:
		_chat_input.placeholder_text = Loc.t("CHAT_PLACEHOLDER")
	_refresh_mic_settings()
	if _btn_ptt != null:
		_btn_ptt.visible = false
	if _btn_spectate_next != null:
		_btn_spectate_next.text = Loc.t("SPECTATE_NEXT_BTN")
	_refresh_mic_hud_visual()

	var gyro_on := SaveState.gyro_enabled
	_btn_gyro.text = "%s: %s" % [Loc.t("SET_GYRO"), Loc.t("ON" if gyro_on else "OFF")]
	_style_button(_btn_gyro, false, gyro_on)
	_btn_gyro.add_theme_font_size_override("font_size", 19)

	var hap_on := SaveState.haptics_enabled
	_btn_haptics.text = "%s: %s" % [Loc.t("SET_HAPTICS"), Loc.t("ON" if hap_on else "OFF")]
	_style_button(_btn_haptics, false, hap_on)
	_btn_haptics.add_theme_font_size_override("font_size", 19)

	var rm_on := _get_reduce_motion()
	_btn_reduce_motion.text = "%s: %s" % [Loc.t("SET_REDUCE_MOTION"), Loc.t("ON" if rm_on else "OFF")]
	_style_button(_btn_reduce_motion, false, rm_on)
	_btn_reduce_motion.add_theme_font_size_override("font_size", 19)

	_btn_lang.text = Loc.t("SET_LANG")
	_btn_lang.add_theme_font_size_override("font_size", 19)

	if _btn_rate_game != null:
		_btn_rate_game.text = Loc.t("RATE_GAME_BTN")
		_btn_rate_game.visible = not OS.has_feature("web")
	if _btn_end_rate != null:
		_btn_end_rate.text = Loc.t("RATE_GAME_BTN")

	if _btn_replay_tutorial != null:
		var tut_armed := not SaveState.tutorial_completed
		var tut_lbl := Loc.t("SET_REPLAY_TUTORIAL")
		_btn_replay_tutorial.text = ("%s: %s" % [tut_lbl, Loc.t("ON")]) if tut_armed else tut_lbl
		_style_button(_btn_replay_tutorial, false, tut_armed)
		_btn_replay_tutorial.add_theme_font_size_override("font_size", 19)

	_refresh_tutorial_card()

	_how_title_lbl.text = Loc.t("HOW_TITLE")
	_turn_page(0)
	_manual_keys_grid.visible = not _is_touch_device
	var key_copy := {
		"KEY_MOVE": Loc.t("KEY_MOVE"),
		"KEY_SPRINT": Loc.t("KEY_SPRINT"),
		"KEY_INTERACT": Loc.t("KEY_INTERACT"),
		"KEY_LIGHT": Loc.t("KEY_LIGHT"),
		"KEY_CELL": Loc.t("KEY_CELL"),
		"KEY_CROUCH": Loc.t("KEY_CROUCH"),
		"KEY_COOLING": Loc.t("KEY_COOLING"),
		"KEY_THROW": Loc.t("KEY_THROW"),
		"KEY_USE": Loc.t("KEY_USE"),
		"KEY_DOSSIER": Loc.t("KEY_DOSSIER"),
		"KEY_CHAT": Loc.t("KEY_CHAT"),
	}
	for row_d in _manual_key_rows:
		var lbl: Label = row_d["lbl"]
		lbl.text = str(key_copy.get(row_d["id"], ""))

	_safe_title_lbl.text = Loc.t("SAFE_MODAL_TITLE")
	_pause_title_lbl.text = Loc.t("PAUSE_TITLE")
	_pause_voice_title.text = Loc.t("VOICE_SETTINGS")
	_btn_resume.text = Loc.t("PAUSE_RESUME")
	if _btn_pause_settings != null:
		_btn_pause_settings.text = Loc.t("MENU_SETTINGS")
	if _btn_pause_how != null:
		_btn_pause_how.text = Loc.t("MENU_HOW_TO_PLAY")
	_btn_restart.text = Loc.t("PAUSE_RESTART")
	_btn_to_menu.text = Loc.t("PAUSE_MAIN_MENU")
	_btn_play_again.text = Loc.t("PAUSE_RESTART")
	_btn_end_menu.text = Loc.t("PAUSE_MAIN_MENU")
	_btn_dossier.text = ""
	_btn_dossier.tooltip_text = Loc.t("DOSSIER_BTN") % _seals_done_count
	_btn_dossier.queue_redraw()
	if _obj_header_lbl != null and _obj_rows.size() == 4:
		update_objectives(_obj_done_flags[0], _obj_done_flags[1], _obj_done_flags[2], _obj_done_flags[3])
	_update_sector_label()
	refresh_inventory_bar()


func update_runtime_hud(
	delta: float,
	_difficulty: int,
	stalker_state: String,
	stalker_dist: float,
	downed_ally_name: String = ""
) -> void:
	if not _hud_root.visible:
		return

	var reduce_motion := _get_reduce_motion()
	if _tut_active and not _pause_modal.visible and not _safe_modal.visible:
		_page_time -= delta
		if _page_time <= .0 or stalker_state == MonsterDirector.STATE_CHASE:
			_tut_card.hide()
			if _tut_step == 4:
				dismiss_tutorial()
	if _tut_active and _tut_card.visible and _tut_step in [2,3] and not _prompt_lbl.text.is_empty() and _prompt_box.visible:
		_tut_card.hide()
	var live_noise := maxf(AcousticBus.current_noise_level, AcousticBus.mic_level)
	var live_db := clampi(int(round(18.0 + live_noise * 80.0)), 18, 98)
	if live_db > _match_peak_db:
		_match_peak_db = live_db

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_lbl.text = ""
			_toast_plate.visible = false

	if _dossier_peek_timer > 0.0 and not _dossier_pinned:
		_dossier_peek_timer -= delta
		if _dossier_peek_timer <= 0.0:
			_dossier_card.visible = false

	if minimap != null:
		minimap.tick_minimap(delta)

	var in_chase := (stalker_state == MonsterDirector.STATE_CHASE)
	if in_chase:
		_chase_intensity = move_toward(_chase_intensity, 1.0, delta * 2.5)
		var target_prox := clampf(1.0 - (stalker_dist / 16.0), 0.0, 1.0)
		_chase_prox = target_prox if reduce_motion else move_toward(_chase_prox, target_prox, delta * 3.2)
	else:
		_chase_intensity = move_toward(_chase_intensity, 0.0, delta * 1.0)
		_chase_prox = move_toward(_chase_prox, 0.0, delta * 1.0)

	if _chase_intensity > 0.005:
		_chase_panic_overlay.visible = true
		if reduce_motion:
			_chase_vignette.modulate = Color(1.0, 1.0, 1.0, _chase_intensity * lerpf(0.55, 0.88, _chase_prox))
		else:
			_chase_pulse_t += delta
			var vig_pulse := 0.90 + 0.10 * sin(_chase_pulse_t * 8.5)
			var vig_a := _chase_intensity * lerpf(0.56, 0.94, _chase_prox) * vig_pulse
			_chase_vignette.modulate = Color(1.0, 1.0, 1.0, clampf(vig_a, 0.0, 0.96))
		_chase_interference.update_state(delta, _chase_intensity, _chase_prox, _chase_pulse_t, reduce_motion)
	else:
		_chase_panic_overlay.visible = false
		_chase_vignette.modulate.a = 0.0
		_chase_interference.update_state(delta, 0.0, 0.0, 0.0, reduce_motion)

	var chase_flare := _chase_intensity * (1.0 if reduce_motion else (0.76 + 0.24 * absf(sin(_chase_pulse_t * 7.5))))
	if _acoustic_scope != null:
		_acoustic_scope.chase_flare = chase_flare
		_acoustic_scope.tick(delta, player != null and player.cooling_off)

	if player != null:
		var nl_bar := AcousticBus.current_noise_level
		var bar_tick_col := COL_COLD if player.cooling_off else (
			COL_SIGNAL if nl_bar >= 0.45 else (
				COL_SODIUM if nl_bar >= 0.18 else COL_RULE_STRONG
			)
		)
		var top_brd_col := COL_RULE_STRONG if chase_flare <= 0.005 else COL_RULE_STRONG.lerp(COL_SIGNAL, chase_flare)
		var top_bg_col := COL_PANEL if chase_flare <= 0.005 else COL_PANEL.lerp(Color(0.24, 0.05, 0.04, 0.95), chase_flare * 0.45)
		var top_brd_w := 2 if chase_flare > 0.22 else 1
		if not top_brd_col.is_equal_approx(_last_top_bar_border_col):
			_last_top_bar_border_col = top_brd_col
			_top_bar_style.border_color = top_brd_col
		if not top_bg_col.is_equal_approx(_last_top_bar_bg_col):
			_last_top_bar_bg_col = top_bg_col
			_top_bar_style.bg_color = top_bg_col
		if top_brd_w != _last_top_bar_border_w:
			_last_top_bar_border_w = top_brd_w
			_top_bar_style.set_border_width_all(top_brd_w)
		_set_corner_tick_color(_top_status_bar, bar_tick_col if chase_flare <= 0.005 else bar_tick_col.lerp(COL_SIGNAL, chase_flare))

		var heat_visible := (player.cooling_off or player.core_heat > 0.001)
		if _heat_bar.visible != heat_visible:
			_heat_bar.visible = heat_visible
		if heat_visible:
			var target_bval := player.core_heat * 100.0
			var heat_color := COL_SIGNAL if player.overheated or target_bval >= 80 else (COL_SODIUM if target_bval >= 55 else COL_COLD)
			(_heat_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = heat_color
			if absf(_heat_bar.value - target_bval) > 0.05:
				_heat_bar.value = target_bval

		var injured := (player.wounds > 0 or player.is_downed) and not player.is_dead
		var damage := (1.0 if player.is_downed else .82) if injured else 0.0
		_set_visor_damage(move_toward(_visor_damage, damage, delta * 5.0))

		# Always-available live mic indicator button (Touch + Desktop)
		_refresh_mic_hud_visual()

		# Update touch action button visual states & drop visibility
		if _touch_controls_visible and not player.is_dead:
			var low_bat := (player.battery_charge <= 0.28)
			var flash_col := COL_SIGNAL if low_bat else COL_SODIUM
			var flash_idle_brd := Color(COL_SIGNAL, 0.80) if low_bat else COL_RULE_STRONG
			_apply_touch_btn_highlight(_btn_sprint, player.touch_sprinting, COL_SODIUM)
			_apply_touch_btn_highlight(_btn_flashlight, player.flashlight_on, flash_col, flash_idle_brd)
			if absf(player.battery_charge - _last_drawn_bat) > 0.004 or player.flashlight_on != _last_drawn_flash_on:
				_last_drawn_bat = player.battery_charge
				_last_drawn_flash_on = player.flashlight_on
				_btn_flashlight.queue_redraw()
			_apply_touch_btn_highlight(_btn_crouch, player.is_crouching, COL_SODIUM)
			_apply_touch_btn_highlight(_btn_fan, player.cooling_off or player.overheated, COL_SIGNAL if player.overheated else COL_COLD)
			_sync_drop_button()

		# Precision Reticle Update (only redraw on meaningful delta)
		var crouch_or_hide := player.is_crouching or player.is_under_desk or player.is_hiding_in_locker or player.cooling_off
		var sprinting := Vector2(player.velocity.x, player.velocity.z).length() > 4.2 and not crouch_or_hide
		_reticle_target_gap = 3.5 if crouch_or_hide else (9.0 if sprinting else 5.5)
		if _reticle_active:
			_reticle_target_gap = maxf(3.0, _reticle_target_gap - 1.5)
		_reticle_gap = _reticle_target_gap if reduce_motion else lerpf(_reticle_gap, _reticle_target_gap, clampf(delta * 14.0, 0.0, 1.0))
		var dot_state := 1 if _reticle_active else 0
		if dot_state != _last_reticle_dot_active:
			_last_reticle_dot_active = dot_state
			_reticle_dot.color = COL_SODIUM if _reticle_active else Color(COL_PAPER, 0.72)
		if absf(_reticle_gap - _last_drawn_reticle_gap) > 0.05 or _reticle_active != _last_drawn_reticle_active:
			_last_drawn_reticle_gap = _reticle_gap
			_last_drawn_reticle_active = _reticle_active
			_reticle_canvas.queue_redraw()

		# Diegetic top-center status whisper plate
		var status_txt := ""
		var status_col := COL_PAPER
		var border_col := COL_RULE_STRONG
		var urgent := false
		if player.is_dead and not _spectate_target_name.is_empty():
			status_txt = Loc.t("STATUS_SPECTATING") % _spectate_target_name
			status_col = COL_COLD
			border_col = COL_COLD
		elif player.is_downed:
			status_txt = Loc.t("STATUS_DOWNED") % int(ceil(player.downed_timer))
			status_col = COL_SIGNAL
			border_col = COL_SIGNAL
			urgent = true
		elif stalker_state == MonsterDirector.STATE_INSPECT_LOCKER and player.is_hiding_in_locker:
			status_txt = Loc.t("STATUS_SNIFFING")
			status_col = COL_SIGNAL
			border_col = COL_SIGNAL
			urgent = true
		elif stalker_state == MonsterDirector.STATE_CHASE:
			status_txt = Loc.t("STATUS_CHASE")
			status_col = COL_SIGNAL
			border_col = COL_SIGNAL
			urgent = true
		elif stalker_state == MonsterDirector.STATE_ECHOLOCATE and stalker_dist < 22.0:
			status_txt = Loc.t("STATUS_ECHOLOCATE")
			status_col = COL_SODIUM
			border_col = COL_SODIUM
		elif stalker_state == MonsterDirector.STATE_STUNNED and stalker_dist < 18.0:
			status_txt = Loc.t("STATUS_STUNNED")
			status_col = COL_PHOSPHOR
			border_col = COL_PHOSPHOR
		elif player.is_hiding_in_locker:
			status_txt = Loc.t("STATUS_HIDING")
			status_col = COL_COLD
			border_col = Color(COL_COLD, 0.65)
		elif not downed_ally_name.is_empty():
			status_txt = Loc.t("STATUS_ALLY_DOWN") % downed_ally_name
			status_col = COL_SIGNAL
			border_col = COL_SIGNAL
			urgent = true
		elif stalker_state == MonsterDirector.STATE_INVESTIGATE and stalker_dist < 15.0:
			status_txt = Loc.t("STATUS_ALERT")
			status_col = COL_SODIUM
			border_col = COL_SODIUM
		elif player.wounds > 0 and not player.is_dead:
			status_txt = Loc.t("VISOR_LEAK")
			status_col = COL_SODIUM
			border_col = COL_SODIUM

		var pill_vis := not status_txt.is_empty()
		if _status_pill.visible != pill_vis:
			_status_pill.visible = pill_vis
		if pill_vis:
			if status_txt != _last_status_txt:
				_last_status_txt = status_txt
				_stalker_alert_lbl.text = status_txt
			if not status_col.is_equal_approx(_last_status_col):
				_last_status_col = status_col
				_stalker_alert_lbl.add_theme_color_override("font_color", status_col)
			_status_is_urgent = urgent
			if urgent and not reduce_motion:
				_status_pulse_t += delta * (8.0 if in_chase else 6.0)
				var pulse_a := (0.72 + 0.28 * absf(sin(_status_pulse_t))) if in_chase else (0.55 + 0.40 * absf(sin(_status_pulse_t)))
				border_col = Color(border_col, pulse_a)
			var pill_bg := COL_PANEL.lerp(Color(0.28, 0.05, 0.04, 0.96), 0.45 * chase_flare) if in_chase else COL_PANEL
			var pill_bw := 2 if in_chase else 1
			if not pill_bg.is_equal_approx(_last_pill_bg):
				_last_pill_bg = pill_bg
				_status_pill_style.bg_color = pill_bg
			if not border_col.is_equal_approx(_last_pill_border):
				_last_pill_border = border_col
				_status_pill_style.border_color = border_col
			if pill_bw != _last_pill_border_w:
				_last_pill_border_w = pill_bw
				_status_pill_style.set_border_width_all(pill_bw)
			_status_accent = border_col
			_set_corner_tick_color(_status_pill, COL_SIGNAL if in_chase else border_col)

	var threat := clampf(1.0 - (stalker_dist / 12.0), 0.0, 1.0)
	if stalker_state == MonsterDirector.STATE_CHASE:
		threat = maxf(threat, 0.72)
	if player != null and player.wounds > 0:
		threat = maxf(threat, 0.18)
	var target_danger_a := 0.0
	if threat > 0.001:
		if reduce_motion:
			target_danger_a = threat * 0.14
		else:
			_danger_pulse += delta * (7.0 if stalker_state == MonsterDirector.STATE_CHASE else 3.2)
			target_danger_a = threat * (0.12 + 0.08 * sin(_danger_pulse))
	if not is_equal_approx(_danger_overlay.color.a, target_danger_a):
		_danger_overlay.color.a = target_danger_a


func _keycode_to_digit(kc: Key) -> String:
	if kc >= KEY_0 and kc <= KEY_9:
		return str(int(kc) - int(KEY_0))
	if kc >= KEY_KP_0 and kc <= KEY_KP_9:
		return str(int(kc) - int(KEY_KP_0))
	return ""


func _on_mic_state_changed() -> void:
	_refresh_mic_settings()
	_refresh_mic_hud_visual()
	_card_coop.refresh_mic()
	if _hud_root.visible:
		match AcousticBus.mic_state:
			AcousticBus.MicState.DENIED:
				show_toast(Loc.t("MIC_ACCESS"))
			AcousticBus.MicState.SILENT:
				show_toast(Loc.t("MIC_CHECK"))
			AcousticBus.MicState.FAILED:
				show_toast(Loc.t("MIC_RETRY"))


func mic_status_text() -> String:
	if SaveState.mic_mode == SaveState.MIC_OFF:
		return Loc.t("MIC_OFF")
	match AcousticBus.mic_state:
		AcousticBus.MicState.DENIED:
			return Loc.t("MIC_DENIED")
		AcousticBus.MicState.SILENT:
			var mode_label := Loc.t("MIC_HOLD" if SaveState.mic_mode == SaveState.MIC_PTT else "MIC_AUTOMATIC")
			return mode_label + " · " + Loc.t("MIC_NO_SIGNAL")
		AcousticBus.MicState.FAILED:
			return Loc.t("RETRYING")
		AcousticBus.MicState.WAITING, AcousticBus.MicState.STARTING:
			return Loc.t("MIC_STARTING")
	var mode := Loc.t("MIC_AUTO")
	if SaveState.mic_mode == SaveState.MIC_PTT:
		mode = Loc.t("HOLD_FOR_VOICE") if _is_touch_device else Loc.t("MIC_PTT")
	return mode + (" ●" if AcousticBus.mic_available else "")


func _refresh_mic_settings() -> void:
	for button in [_btn_mic_mode, _pause_mic_mode]:
		button.text = "%s: %s" % [Loc.t("SET_MIC"), mic_status_text()]
		_style_button(button, false, AcousticBus.mic_available)
		button.add_theme_font_size_override("font_size", 20)
	_refresh_pause_mic_mode_buttons()


func _draw_mic_meter() -> void:
	if not AcousticBus.mic_available:
		return
	var sz := _btn_mic_hud.size
	var level := clampf(AcousticBus.mic_level, 0.0, 1.0)
	if level <= 0.005:
		return
	var inner_h := (sz.y - 4.0) * level
	var y_top := sz.y - 2.0 - inner_h
	var fill_col := COL_SIGNAL if level > AcousticBus.VOICE_ALERT_LEVEL else (COL_SODIUM if level > AcousticBus.VOICE_ALERT_LEVEL * 0.72 else COL_PHOSPHOR)
	_btn_mic_hud.draw_rect(Rect2(2.0, y_top, sz.x - 4.0, inner_h), Color(fill_col, 0.42), true)
	_btn_mic_hud.draw_rect(Rect2(2.0, y_top, sz.x - 4.0, 2.0), Color(fill_col, 0.92), true)


func _refresh_mic_hud_visual() -> void:
	var live := AcousticBus.mic_available
	var standby := SaveState.mic_mode == SaveState.MIC_PTT and not AcousticBus.ptt_held and not AcousticBus.mic_permission_denied
	var listening := AcousticBus.mic_state in [AcousticBus.MicState.STARTING, AcousticBus.MicState.SILENT]
	var icon_key := "ui_mic" if live or standby or listening else "ui_mic_off"
	_mic_hud_icon.modulate = COL_SODIUM if listening else Color.WHITE
	if str(_btn_mic_hud.get_meta("mic_icon", "")) != icon_key:
		_btn_mic_hud.set_meta("mic_icon", icon_key)
		_mic_hud_icon.texture = AssetLibrary.get_icon(icon_key)
	var active_col := COL_SIGNAL if AcousticBus.mic_level > AcousticBus.VOICE_ALERT_LEVEL else COL_PHOSPHOR
	var idle_col := Color(COL_SIGNAL, 0.62) if SaveState.mic_mode == SaveState.MIC_OFF else COL_SODIUM
	_apply_touch_btn_highlight(_btn_mic_hud, live, active_col, idle_col)
	if live:
		_btn_mic_hud.queue_redraw()


func _restore_touch() -> void:
	if not is_node_ready() or not _hud_root.visible:
		return
	_is_touch_device = _is_touch_device or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	_set_touch_controls_visible(_is_touch_device)
	if player != null and not player.is_dead and _spectate_target_name.is_empty():
		for slot in _slot_btns:
			slot.show()
		_held_item_lbl.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_mic()
		_joy_touch_idx = -1
		_look_touch_idx = -1
		_joy_sprinting = false
		if player != null:
			player.touch_move_vec = Vector2.ZERO
			player.touch_sprinting = false
		if _joy_knob != null:
			_joy_knob.position = JOY_REST_POS
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_restore_touch.call_deferred()


func _release_mic() -> void:
	_mic_touch_idx = -1
	AcousticBus.ptt_held = false


func _is_point_in_hud_buttons(pt: Vector2) -> bool:
	for b in [_btn_pause, _btn_dossier, _btn_chat, _chat_panel, _tut_skip_btn, _tut_next_btn, _btn_sprint, _btn_fan, _btn_flashlight, _btn_crouch, _btn_drop, _btn_mic_hud, _btn_spectate_next]:
		if b != null and b.is_visible_in_tree() and b.get_global_rect().has_point(pt):
			return true
	for sb in _slot_btns:
		if sb != null and sb.visible and sb.get_global_rect().has_point(pt):
			return true
	return false


func _input(event: InputEvent) -> void:
	# Track the speaking finger independently of movement and camera touches.
	if event is InputEventScreenTouch and event.index == _mic_touch_idx and (not event.pressed or event.canceled):
		_release_mic()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode == KEY_V and not event.echo and SaveState.mic_mode == SaveState.MIC_PTT:
		if not event.pressed or (_hud_root.visible and not _pause_modal.visible and not _end_modal.visible and not _safe_modal.visible) or (_card_coop.is_visible_in_tree() and not NetRelay.room_code.is_empty()):
			AcousticBus.ptt_held = event.pressed
			return
	# A finger released during the catch must still release the virtual stick.
	if not visible and not (event is InputEventScreenTouch and not event.pressed):
		return
	if _safe_modal.visible and event is InputEventKey:
		var sk := event as InputEventKey
		if sk.pressed and not sk.echo:
			if sk.keycode == KEY_ESCAPE:
				close_safe_modal()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			elif sk.keycode == KEY_BACKSPACE:
				if not _safe_entered.is_empty():
					_safe_entered = _safe_entered.left(_safe_entered.length() - 1)
					SynthAudio.play_2d("keypad_beep", -6.0, 0.85)
					_update_safe_display()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			elif sk.keycode == KEY_DELETE:
				_on_safe_key_pressed("CLR")
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			elif sk.keycode == KEY_ENTER or sk.keycode == KEY_KP_ENTER:
				if _safe_entered.length() == 4:
					var code := _safe_entered
					_safe_entered = ""
					safe_code_submitted.emit(code)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			else:
				var digit := _keycode_to_digit(sk.keycode)
				if not digit.is_empty():
					_on_safe_key_pressed(digit)
					if get_viewport() != null:
						get_viewport().set_input_as_handled()
					return

	if event is InputEventKey:
		var k := event as InputEventKey
		if _chat_panel != null and _chat_panel.visible:
			if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
				toggle_chat_input(false)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
			return
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			if _menu_root.visible and _card_coop.visible:
				_card_coop.close_browser()
			elif _menu_root.visible and not _active_menu_tab.is_empty():
				_switch_menu_card("")
			elif _safe_modal.visible:
				close_safe_modal()
			elif _hud_root.visible and not _end_modal.visible:
				if _pause_modal.visible and _pause_subview != "main":
					_set_pause_subview("main")
				else:
					toggle_pause_modal(not _pause_modal.visible)
		elif k.pressed and not k.echo and k.keycode == KEY_T and _hud_root.visible and not _pause_modal.visible and not _safe_modal.visible and not _end_modal.visible:
			toggle_chat_input(true)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		elif k.pressed and not k.echo and k.keycode == KEY_ENTER and _tut_active and not _pause_modal.visible and not _end_modal.visible:
			advance_tutorial_if_step(_tut_step)
			get_viewport().set_input_as_handled()
			return
		elif k.pressed and not k.echo and k.keycode == KEY_K:
			if _hud_root.visible and _tut_active and not _safe_modal.visible and not _pause_modal.visible and not _end_modal.visible:
				SynthAudio.play_2d("ui_click", -6.0)
				dismiss_tutorial()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return

	if not _hud_root.visible or _safe_modal.visible or _pause_modal.visible or _end_modal.visible or (_chat_panel != null and _chat_panel.visible):
		return

	var vp_rect := get_viewport().get_visible_rect()
	var vp_w := vp_rect.size.x
	var vp_h := vp_rect.size.y
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not _touch_controls_visible:
				_is_touch_device = true
				_restore_touch()
			if _tut_card.is_visible_in_tree() and _tut_card.get_global_rect().has_point(st.position):
				return
			if _btn_mic_hud.is_visible_in_tree() and _btn_mic_hud.get_global_rect().has_point(st.position):
				if _mic_touch_idx == -1:
					_mic_touch_idx = st.index
					if SaveState.mic_mode == SaveState.MIC_PTT and not AcousticBus.mic_permission_denied:
						AcousticBus.ptt_held = true
					else:
						AcousticBus.toggle_quick_mic()
				get_viewport().set_input_as_handled()
				return
			if _prompt_box != null and _prompt_box.visible and _prompt_box.get_global_rect().has_point(st.position):
				_spawn_tap_ripple(st.position)
				if player != null:
					player.trigger_interact()
				return
			if _is_point_in_hud_buttons(st.position):
				return
			if st.position.x < vp_w * 0.44 and st.position.y > 88.0 and _joy_touch_idx == -1 and _joy_base != null and _joy_base.visible:
				_joy_touch_idx = st.index
				_joy_moved_since_touch = false
				var half_j := _joy_base.size * 0.5
				var clamped_c := Vector2(
					clampf(st.position.x, half_j.x + 12.0, vp_w * 0.44 - half_j.x),
					clampf(st.position.y, half_j.y + 84.0, vp_h - half_j.y - 12.0)
				)
				_joy_center = clamped_c
				_joy_base.global_position = _joy_center - half_j
				_joy_base.queue_redraw()
				_update_joystick(st.position)
			elif st.position.x >= vp_w * 0.44 and _look_touch_idx == -1 and (player == null or not player.is_dead):
				_look_touch_idx = st.index
				_look_touch_start_pos = st.position
				_look_touch_start_time = Time.get_ticks_msec() * 0.001
				_look_touch_moved = 0.0
		else:
			if st.index == _joy_touch_idx:
				_joy_touch_idx = -1
				_joy_sprinting = false
				_anchor_box(_joy_base, 0.0, 1.0, 0.0, 1.0, JOY_OFFSET_LEFT, JOY_OFFSET_BOTTOM - JOY_SIZE, JOY_OFFSET_LEFT + JOY_SIZE, JOY_OFFSET_BOTTOM)
				_joy_knob.position = JOY_REST_POS
				_joy_base.queue_redraw()
				if player != null:
					player.touch_move_vec = Vector2.ZERO
					if _joy_moved_since_touch:
						player.touch_sprinting = false
				_joy_moved_since_touch = false
			elif st.index == _look_touch_idx:
				var now := Time.get_ticks_msec() * 0.001
				var dur := now - _look_touch_start_time
				if dur < 0.24 and _look_touch_moved < 18.0:
					if (now - _last_tap_time) <= 0.35 and st.position.distance_to(_last_tap_pos) <= 64.0:
						_last_tap_time = -10.0
						_spawn_tap_ripple(st.position)
						if player != null:
							player.trigger_interact()
					else:
						_last_tap_time = now
						_last_tap_pos = st.position
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_idx:
			_update_joystick(sd.position)
		elif sd.index == _look_touch_idx:
			_look_touch_moved += sd.relative.length()
			if player != null:
				player.apply_look_delta(sd.relative * 1.45)


func _update_joystick(touch_pos: Vector2) -> void:
	var diff := touch_pos - _joy_center
	var dist := diff.length()
	var ratio := dist / JOY_MAX_R
	if dist > JOY_MAX_R:
		diff = diff / dist * JOY_MAX_R
	# Only constrain the rendered thumb to the hexagon. Movement stays radial.
	var angle := fposmod(diff.angle(), PI / 3.0) - PI / 6.0
	var edge_radius := JOY_MAX_R * cos(PI / 6.0) / cos(angle)
	_joy_knob.position = JOY_REST_POS + diff.limit_length(edge_radius)
	if ratio >= JOY_WALK_DEADZONE:
		_joy_moved_since_touch = true
	if player != null:
		player.touch_move_vec = Vector2.ZERO if ratio < JOY_WALK_DEADZONE else (diff / JOY_MAX_R)
