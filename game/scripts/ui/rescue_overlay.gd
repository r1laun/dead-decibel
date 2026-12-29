extends Control

# A second camera sees only the actual animated bodies. No duplicate rigs or
# longer draw distance on the gameplay camera. Allocate it on the first SOS.
var peers: Dictionary
var font: Font
var _mask: SubViewport
var _eye: Camera3D
var _outline: TextureRect
var _targets: Array[RemoteListener] = []
var _markers: Control
var _pulse := 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_priority = 20
	visibility_changed.connect(_check_visibility)
	_check_visibility()

func _check_visibility() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		_stop()

func _stop() -> void:
	_targets.clear()
	if _mask != null:
		_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_outline.hide()
		_markers.hide()

func _setup() -> void:
	_mask = SubViewport.new()
	_mask.transparent_bg = true
	_mask.handle_input_locally = false
	_mask.gui_disable_input = true
	_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mask)
	_eye = Camera3D.new()
	_eye.cull_mask = RemoteListener.RESCUE_LAYER
	_eye.far = 100
	_eye.environment = Environment.new()
	_mask.add_child(_eye)
	_outline = TextureRect.new()
	_outline.mouse_filter = MOUSE_FILTER_IGNORE
	_outline.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_outline.texture = _mask.get_texture()
	_outline.material = ShaderMaterial.new()
	_outline.material.shader = preload("res://assets/shaders/rescue_outline.gdshader")
	add_child(_outline)
	_outline.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_markers = Control.new()
	_markers.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_markers)
	_markers.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_markers.draw.connect(_draw_markers)

func _process(_delta: float) -> void:
	if peers.is_empty() and _targets.is_empty():
		return
	_targets.clear()
	for ally: RemoteListener in peers.values():
		if is_instance_valid(ally) and ally.needs_rescue() and ally.is_visible_in_tree():
			_targets.append(ally)
	var cam := get_viewport().get_camera_3d()
	if _targets.is_empty() or cam == null or not is_visible_in_tree():
		if _outline != null and _outline.visible:
			_stop()
		return
	if _mask == null:
		_setup()
	_mask.size = Vector2i((size * minf(0.6, 960.0 / size.x)).round()).maxi(2)
	_eye.global_transform = cam.get_camera_transform()
	_eye.fov = cam.fov
	_eye.near = cam.near
	_eye.keep_aspect = cam.keep_aspect
	_mask.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pulse = 0.5 if SaveState.reduce_motion else 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
	_outline.material.set_shader_parameter("pulse", _pulse)
	_outline.show()
	_markers.show()
	_markers.queue_redraw()

func _draw_markers() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var center := size * 0.5
	var limit := (center - Vector2(107, 135)).maxf(1)
	var occupied: Array[Rect2] = []
	for ally in _targets:
		if not is_instance_valid(ally) or not ally.needs_rescue():
			continue
		var pos := ally.global_position + Vector3.UP * 0.55
		var local := camera.to_local(pos)
		var direction := Vector2(local.x, -local.y)
		var point := center
		if local.z < -camera.near:
			point = camera.unproject_position(pos) - Vector2(0, 46)
		var outside := local.z >= -camera.near or not Rect2(center-limit, 2*limit).has_point(point)
		if outside:
			# For targets behind the player, show the shortest horizontal turn.
			if local.z >= -camera.near:
				direction = Vector2(1 if local.x >= 0 else -1, 0)
			else:
				direction = point - center
			direction = direction.normalized()
			point = center + direction / maxf(absf(direction.x)/limit.x, absf(direction.y)/limit.y)
		var box := Rect2((point - Vector2(77,18)).round(), Vector2(154,36))
		var shift := -41.0 if point.y >= center.y else 41.0
		for attempt in occupied.size():
			if not occupied.any(func(other: Rect2): return other.intersects(box)):
				break
			box.position.y += shift
		occupied.append(box)
		var ink := Color("0b0e0ff5")
		var accent := Color("ff7851").lerp(Color("ffad71"), _pulse)
		_markers.draw_rect(box, ink)
		_markers.draw_rect(box, accent, false, 1.5)
		var mid := box.get_center()
		if outside:
			var tip := mid + direction * (12 + minf(77/maxf(absf(direction.x),0.01),18/maxf(absf(direction.y),0.01)))
			var base := tip - direction * 11
			var side := direction.orthogonal() * 7
			_markers.draw_colored_polygon(PackedVector2Array([tip, base+side, base-side]), accent)
		var cross := mid - Vector2(60,0)
		_markers.draw_line(cross-Vector2(7,0), cross+Vector2(7,0), accent, 4)
		_markers.draw_line(cross-Vector2(0,7), cross+Vector2(0,7), accent, 4)
		var meters := maxi(1, roundi(local.length()))
		var dist := Loc.t("RESCUE_DISTANCE") % meters
		_markers.draw_string(font, mid + Vector2(-46,6), ally.callsign, HORIZONTAL_ALIGNMENT_LEFT, 72, 17, Color.WHITE)
		_markers.draw_string(font, mid + Vector2(27,6), dist, HORIZONTAL_ALIGNMENT_RIGHT, 42, 17, accent)
