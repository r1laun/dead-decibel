extends HSlider

# Mouse emulation is disabled for simultaneous movement, aiming and PTT.
# Let the native slider handle mouse/keyboard and handle touch in local space.
var _finger := -1


func _gui_input(event: InputEvent) -> void:
	if not editable:
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if event.index == _finger:
				_finger = -1
				accept_event()
			return
		if _finger != -1:
			return
		_finger = event.index
	elif not (event is InputEventScreenDrag and event.index == _finger):
		return
	var thumb := float(get_theme_icon(&"grabber").get_width())
	var x: float = size.x - event.position.x if is_layout_rtl() else event.position.x
	ratio = clampf((x - thumb * 0.5) / maxf(1.0, size.x - thumb), 0.0, 1.0)
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_finger = -1
