extends VBoxContainer

# The menu and the in-match panel share the same local controls. Opening either
# panel must not switch the capture mode or alter the room's voice routing.
class GainRow extends VBoxContainer:
	var title := Label.new()
	var readout := Label.new()
	var slider := preload("res://scripts/ui/touch_slider.gd").new()

	func _init(low: float, high: float) -> void:
		add_theme_constant_override("separation", 0)
		var line := HBoxContainer.new()
		add_child(line)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.theme_type_variation = &"VoiceLabel"
		line.add_child(title)
		readout.theme_type_variation = &"VoicePercent"
		line.add_child(readout)
		slider.custom_minimum_size.y = 44
		slider.min_value = low
		slider.max_value = high
		slider.step = 0.05
		add_child(slider)
		slider.value_changed.connect(_show_value)

	func sync(value: float) -> void:
		slider.set_value_no_signal(value)
		_show_value(slider.value)

	func _show_value(value: float) -> void:
		readout.text = "%d%%" % roundi(value * 100.0)


var mic := GainRow.new(SaveState.MIC_SENSITIVITY_MIN, SaveState.MIC_SENSITIVITY_MAX)
var team := GainRow.new(0.0, SaveState.VOICE_VOLUME_MAX)
var peer_rows: Dictionary[String, GainRow] = {}
var _show_peers: bool
var _save_timer := Timer.new()


func _init(show_peers := false) -> void:
	_show_peers = show_peers
	add_theme_constant_override("separation", 6)
	add_child(mic)
	add_child(team)
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.3
	add_child(_save_timer)


func _ready() -> void:
	_save_timer.timeout.connect(SaveState.save_profile)
	mic.slider.value_changed.connect(func(value: float):
		SaveState.mic_sensitivity = value
		_save_timer.start()
	)
	team.slider.value_changed.connect(func(value: float):
		SaveState.voice_volume = value
		SaveState.apply_voice_volume()
		_save_timer.start()
	)
	if _show_peers:
		NetRelay.peer_updated.connect(_update_peer)
		NetRelay.peer_removed.connect(_remove_peer)
		NetRelay.room_left.connect(func(_reason): _clear_peers())
		NetRelay.room_joined.connect(func(_code, _host): _refresh())
	Loc.language_changed.connect(func(_language): _translate())
	_translate()
	visibility_changed.connect(_refresh)
	_refresh()


func _translate() -> void:
	mic.title.text = Loc.t("MIC_SENSITIVITY")
	team.title.text = Loc.t("TEAM_VOLUME")


func _refresh() -> void:
	if not is_visible_in_tree():
		_flush_save()
		_clear_peers()
		return
	mic.sync(SaveState.mic_sensitivity)
	team.sync(SaveState.voice_volume)
	if _show_peers:
		_clear_peers()
		for id in NetRelay.peers:
			_update_peer(id, NetRelay.peers[id])


func _update_peer(id: String, state: Dictionary) -> void:
	if not is_visible_in_tree():
		return
	var row := peer_rows.get(id) as GainRow
	if row == null:
		row = GainRow.new(0.0, SaveState.VOICE_VOLUME_MAX)
		peer_rows[id] = row
		add_child(row)
		row.sync(SaveState.peer_volume(id))
		row.slider.value_changed.connect(_change_volume.bind(id))
	var callsign := str(state.get("callsign", "")).strip_edges().left(16)
	row.title.text = callsign if not callsign.is_empty() else id


func _change_volume(value: float, id: String) -> void:
	SaveState.set_peer_volume(id, value)
	_save_timer.start()


func _remove_peer(id: String) -> void:
	if peer_rows.has(id):
		var row := peer_rows[id]
		peer_rows.erase(id)
		remove_child(row)
		row.queue_free()


func _clear_peers() -> void:
	for id in peer_rows.keys():
		_remove_peer(id)


func _flush_save() -> void:
	if not _save_timer.is_stopped():
		_save_timer.stop()
		SaveState.save_profile()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_flush_save()
