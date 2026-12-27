class_name FloorGenerator
extends RefCounted

const WALL_H := 3.6
const WALL_T := 0.36
const DOOR_W := 1.44
const DOOR_H := 2.48
const VENT_W := 1.14
const VENT_H := 1.06

const BASEBOARD_H := 0.14
const DADO_TOP_Y := 1.40
const DADO_RAIL_H := 0.14
const PLASTER_BOT_Y := 1.54
const CORNICE_BOT_Y := 3.42

# DESIGN.md color constants for signage & lighting (FNAF 3 x НИИ-07 decayed olive horror palette)
const COL_PAPER := Color(0.820, 0.835, 0.720)      # aged olive-tinted paper
const COL_SODIUM := Color(0.840, 0.650, 0.240)     # dull sodium amber
const COL_SIGNAL := Color(0.840, 0.195, 0.155)     # emergency crimson
const COL_COLD := Color(0.420, 0.740, 0.660)       # sickly cold clinical teal
const COL_PHOSPHOR := Color(0.520, 0.840, 0.440)   # toxic olive-phosphor
const COL_INK := Color(0.028, 0.038, 0.026)        # deep olive-black ink

static var _stencil_font: Font = null


static func _get_stencil_font() -> Font:
	if _stencil_font != null:
		return _stencil_font
	if ResourceLoader.exists("res://assets/fonts/Oswald-Variable.ttf"):
		var base := load("res://assets/fonts/Oswald-Variable.ttf") as Font
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = {"wght": 650}
			_stencil_font = fv
			return _stencil_font
	return null


static func make_horror_environment(ambient_energy: float = 0.088) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.009, 0.005)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.26, 0.14)
	env.ambient_light_energy = ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.18
	env.fog_enabled = true
	env.fog_light_color = Color(0.015, 0.025, 0.014)
	env.fog_density = 0.048
	return env


static func get_sector_at(pos: Vector3, lang: String = "ru") -> String:
	var x := pos.x
	var z := pos.z
	var en := (lang == "en")

	if z >= 16.0:
		if x < -18.0:
			return "B-04 / Awakening Ward" if en else "Б-04 / Палата пробуждения"
		if x < -4.0:
			return "B-05 / Staff Canteen" if en else "Б-05 / Столовая персонала"
		if x < 14.0:
			return "P-01 / South Triage" if en else "П-01 / Приёмный отсек"
		return "S-04 / Hazmat Warehouse" if en else "С-04 / Склад химзащиты"

	if z <= -16.0:
		if x < -12.0:
			return "K-03 / Cryo-Archive" if en else "К-03 / Криоархив"
		if x <= 12.0:
			return "A-00 / Evacuation Airlock" if en else "Ш-00 / Северный шлюз"
		return "E-380 / Power Substation" if en else "Э-380 / Подстанция"

	if x <= -18.0:
		if z >= 2.0:
			return "X-01 / Operating Theater" if en else "Х-01 / Операционная"
		return "M-02 / Autopsy Morgue" if en else "М-02 / Патологоанатомия"

	if x >= 18.0:
		if z < 0.0:
			return "G-01 / Security Command" if en else "О-01 / Пост охраны"
		return "D-02 / Decontamination" if en else "Д-02 / Санпропускник"

	if x >= -10.0 and x <= 10.0 and z >= -9.0 and z <= 9.0:
		if x < 0.0:
			return "C-07 / Bio-Containment Lab" if en else "Ц-07 / Биолаборатория"
		return "C-08 / Observation Archive" if en else "Ц-08 / Архив наблюдений"

	if z < -9.0:
		return "R-N / North Ring Gallery" if en else "Г-С / Северная галерея"
	if z > 9.0:
		return "R-S / South Ring Gallery" if en else "Г-Ю / Южная галерея"
	if x < 0.0:
		return "R-W / West Ring Gallery" if en else "Г-З / Западная галерея"
	return "R-E / East Ring Gallery" if en else "Г-В / Восточная галерея"


static func _add_static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, meta: Dictionary = {}) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	for k in meta.keys():
		sb.set_meta(k, meta[k])

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.set_meta("batch_box", true)
	mi.set_meta("box_size", size)
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


static func _add_collider_box(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


static func _add_visual_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.set_meta("batch_box", true)
	mi.set_meta("box_size", size)
	parent.add_child(mi)
	return mi


static func _collect_batch_boxes(node: Node, rel_xform: Transform3D, out_boxes: Array[Dictionary], out_prims: Array[Dictionary]) -> void:
	for ch in node.get_children():
		if ch is Node3D:
			var n3 := ch as Node3D
			if n3.name.begins_with("FanBladePivot") or n3.name.begins_with("DoorPivot") or n3.name.begins_with("CageDoorPivot"):
				continue
			var ch_xform := rel_xform * n3.transform
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if bool(mi.get_meta("batch_box", false)):
					out_boxes.append({
						"mi": mi,
						"size": mi.get_meta("box_size") as Vector3,
						"mat": mi.material_override,
						"xform": ch_xform,
					})
					continue
				if mi.mesh is PrimitiveMesh and mi.material_override != null and not bool(mi.get_meta("no_batch", false)):
					out_prims.append({
						"mi": mi,
						"mesh": mi.mesh,
						"mat": mi.material_override,
						"xform": ch_xform,
					})
					continue
			_collect_batch_boxes(n3, ch_xform, out_boxes, out_prims)


static func _emit_world_uv_box(st: SurfaceTool, size: Vector3, xform: Transform3D, uv_scale: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	# 6 faces, CCW outward winding (Godot front face = clockwise in screen space -> CCW outward)
	var faces := [
		# +X
		[Vector3(1, 0, 0), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)],
		# -X
		[Vector3(-1, 0, 0), Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)],
		# +Y
		[Vector3(0, 1, 0), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)],
		# -Y
		[Vector3(0, -1, 0), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)],
		# +Z
		[Vector3(0, 0, 1), Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)],
		# -Z
		[Vector3(0, 0, -1), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)],
	]
	var basis_n := xform.basis.orthonormalized()
	for f in faces:
		var wn := (basis_n * (f[0] as Vector3)).normalized()
		var p0 := xform * (f[1] as Vector3)
		var p1 := xform * (f[2] as Vector3)
		var p2 := xform * (f[3] as Vector3)
		var p3 := xform * (f[4] as Vector3)
		var pts := [p0, p2, p1, p0, p3, p2]
		var use_xz := absf(wn.y) > 0.5
		var use_zy := (not use_xz) and absf(wn.x) > 0.5
		for wp in pts:
			var v := wp as Vector3
			var uv: Vector2
			if use_xz:
				uv = Vector2(v.x * uv_scale.x, v.z * uv_scale.z)
			elif use_zy:
				uv = Vector2(v.z * uv_scale.z, -v.y * uv_scale.y)
			else:
				uv = Vector2(v.x * uv_scale.x, -v.y * uv_scale.y)
			st.set_normal(wn)
			st.set_uv(uv)
			st.add_vertex(v)


static func _collect_fan_blades(node: Node, out_fans: Array[Node3D]) -> void:
	if node is Node3D and node.name.begins_with("FanBladePivot"):
		out_fans.append(node as Node3D)
		return
	for ch in node.get_children():
		_collect_fan_blades(ch, out_fans)


static func _bake_static_boxes(root: Node3D, chunk_size: float = 20.0) -> void:
	var boxes: Array[Dictionary] = []
	var prims: Array[Dictionary] = []
	_collect_batch_boxes(root, Transform3D.IDENTITY, boxes, prims)
	if boxes.is_empty() and prims.is_empty():
		return

	var groups: Dictionary = {} # key -> { "mat": Material, "items": Array }
	for b in boxes:
		var mat: Material = b["mat"]
		var xform: Transform3D = b["xform"]
		var sz: Vector3 = b["size"]
		var mk := str(mat.get_instance_id()) if mat != null else "null"
		var is_giant := (sz.x > chunk_size or sz.z > chunk_size)
		var ck := "global" if is_giant else ("%d_%d" % [floori(xform.origin.x / chunk_size), floori(xform.origin.z / chunk_size)])
		var gkey := mk + "|" + ck
		if not groups.has(gkey):
			groups[gkey] = {"mat": mat, "items": []}
		(groups[gkey]["items"] as Array).append(b)

	var batch_holder := Node3D.new()
	batch_holder.name = "BatchedArchitecture"
	root.add_child(batch_holder)

	for gkey in groups.keys():
		var g: Dictionary = groups[gkey]
		var mat: Material = g["mat"]
		var uv_scale := Vector3(0.36, 0.36, 0.36)
		if mat != null and mat.has_meta("world_uv_scale"):
			uv_scale = mat.get_meta("world_uv_scale") as Vector3
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for b in g["items"]:
			_emit_world_uv_box(st, b["size"] as Vector3, b["xform"] as Transform3D, uv_scale)
		if (mat is StandardMaterial3D and (mat as StandardMaterial3D).normal_enabled) or (mat is ShaderMaterial and bool(mat.get_meta("needs_tangents", false))):
			st.generate_tangents()
		var mesh := st.commit()
		if mesh != null and mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch_holder.add_child(mi)

	for b in boxes:
		var old_mi: MeshInstance3D = b["mi"]
		if is_instance_valid(old_mi):
			old_mi.queue_free()

	# Batch static decorative PrimitiveMeshes per spatial chunk (preserves frustum/occlusion culling & 230+ FPS!)
	var pgroups: Dictionary = {}
	for p in prims:
		var pmat: Material = p["mat"]
		var pxform: Transform3D = p["xform"]
		var pmk := str(pmat.get_instance_id())
		var pck := "%d_%d" % [floori(pxform.origin.x / chunk_size), floori(pxform.origin.z / chunk_size)]
		var pgkey := pmk + "|" + pck
		if not pgroups.has(pgkey):
			pgroups[pgkey] = {"mat": pmat, "items": []}
		(pgroups[pgkey]["items"] as Array).append(p)

	for pgkey in pgroups.keys():
		var pg: Dictionary = pgroups[pgkey]
		var pmat: Material = pg["mat"]
		var pst := SurfaceTool.new()
		pst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var added := 0
		for it in pg["items"]:
			var pm: Mesh = it["mesh"]
			if pm != null and pm.get_surface_count() > 0:
				pst.append_from(pm, 0, it["xform"] as Transform3D)
				added += 1
		if added > 0:
			var pmesh := pst.commit()
			if pmesh != null and pmesh.get_surface_count() > 0:
				var pmi := MeshInstance3D.new()
				pmi.mesh = pmesh
				pmi.material_override = pmat
				pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				batch_holder.add_child(pmi)

	for p in prims:
		var old_pmi: MeshInstance3D = p["mi"]
		if is_instance_valid(old_pmi):
			old_pmi.queue_free()


static func _add_wall_bands(
	parent: Node3D,
	center_x: float,
	seg_len: float,
	y_bottom: float,
	y_top: float,
	trim_len: float,
	lower_mat_pos_z: Material,
	lower_mat_neg_z: Material = null
) -> void:
	if seg_len <= 0.01 or y_top <= y_bottom:
		return
	var mat_pos := lower_mat_pos_z if lower_mat_pos_z != null else AssetLibrary.get_world_material("wall_lower_teal")
	var mat_neg := lower_mat_neg_z if lower_mat_neg_z != null else mat_pos
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_dado := AssetLibrary.get_world_material("dado_strip")
	var m_upper := AssetLibrary.get_world_material("wall_upper_cream")
	var m_cornice := AssetLibrary.get_world_material("wall_industrial")

	# 1. Dark oxidized iron baseboard skirting (0.00..0.14m)
	var b0 := maxf(y_bottom, 0.0)
	var b1 := minf(y_top, BASEBOARD_H)
	if b1 > b0:
		_add_visual_box(parent, Vector3(trim_len, b1 - b0, WALL_T + 0.018), Vector3(center_x, (b0 + b1) * 0.5, 0.0), m_trim)

	# 2. Lower grimy ceramic lab tile / bunker panel (0.14..1.40m)
	var l0 := maxf(y_bottom, BASEBOARD_H)
	var l1 := minf(y_top, DADO_TOP_Y)
	if l1 > l0:
		var lh := l1 - l0
		var ly := (l0 + l1) * 0.5
		if mat_pos == mat_neg:
			_add_visual_box(parent, Vector3(seg_len, lh, WALL_T), Vector3(center_x, ly, 0.0), mat_pos)
		else:
			_add_visual_box(parent, Vector3(seg_len, lh, WALL_T * 0.5), Vector3(center_x, ly, WALL_T * 0.25), mat_pos)
			_add_visual_box(parent, Vector3(seg_len, lh, WALL_T * 0.5), Vector3(center_x, ly, -WALL_T * 0.25), mat_neg)

	# 3. FNAF 3 signature weathered black-and-sage miniature ceramic checkerboard dado band (1.40..1.54m)
	var d0 := maxf(y_bottom, DADO_TOP_Y)
	var d1 := minf(y_top, PLASTER_BOT_Y)
	if d1 > d0:
		_add_visual_box(parent, Vector3(trim_len, d1 - d0, WALL_T + 0.032), Vector3(center_x, (d0 + d1) * 0.5, 0.0), m_dado)

	# 4. Upper aged plaster cream (1.50..3.42m)
	var u0 := maxf(y_bottom, PLASTER_BOT_Y)
	var u1 := minf(y_top, CORNICE_BOT_Y)
	if u1 > u0:
		_add_visual_box(parent, Vector3(seg_len, u1 - u0, WALL_T), Vector3(center_x, (u0 + u1) * 0.5, 0.0), m_upper)

	# 5. Top concrete cornice / cable-tray beam (3.42..3.60m)
	var c0 := maxf(y_bottom, CORNICE_BOT_Y)
	var c1 := minf(y_top, WALL_H)
	if c1 > c0:
		_add_visual_box(parent, Vector3(trim_len, c1 - c0, WALL_T + 0.028), Vector3(center_x, (c0 + c1) * 0.5, 0.0), m_cornice)


static func _add_solid_wall(
	parent: Node3D,
	p_start: Vector2,
	p_end: Vector2,
	mat: Material,
	wall_segs_out: Array[Dictionary] = [],
	mat_neg_z: Material = null
) -> void:
	var delta := p_end - p_start
	var length := delta.length()
	var mid := (p_start + p_end) * 0.5
	var yaw := atan2(-delta.y, delta.x)
	var visual_len := length + WALL_T * 0.5

	var holder := Node3D.new()
	holder.position = Vector3(mid.x, 0.0, mid.y)
	holder.rotation.y = yaw
	parent.add_child(holder)

	# Single clean collider box matching original dimensions
	_add_collider_box(holder, Vector3(visual_len, WALL_H, WALL_T), Vector3(0.0, WALL_H * 0.5, 0.0))

	# Software box occluder for solid walls (>= 2.5m) so rooms behind concrete walls are culled cleanly
	if length >= 2.5:
		var occ := OccluderInstance3D.new()
		var bocc := BoxOccluder3D.new()
		bocc.size = Vector3(length, WALL_H, WALL_T * 0.85)
		occ.occluder = bocc
		occ.position = Vector3(0.0, WALL_H * 0.5, 0.0)
		holder.add_child(occ)

	# Pull trim back slightly on Z-aligned walls so corners never z-fight
	var is_z_aligned := absf(delta.y) > absf(delta.x)
	var trim_len := maxf(0.08, length - WALL_T * 0.85) if is_z_aligned else visual_len
	_add_wall_bands(holder, 0.0, visual_len, 0.0, WALL_H, trim_len, mat, mat_neg_z)

	wall_segs_out.append({"a": p_start, "b": p_end, "kind": "wall", "id": ""})


static func _add_wall_with_door(
	parent: Node3D,
	p_start: Vector2,
	p_end: Vector2,
	door_ratio: float,
	mat: Material,
	doors_out: Array[Dictionary],
	door_id: String,
	wall_segs_out: Array[Dictionary] = [],
	mat_neg_z: Material = null,
	transom_mat: Material = null
) -> void:
	var delta := p_end - p_start
	var total_len := delta.length()
	var dir := delta / maxf(total_len, 0.001)
	var yaw := atan2(-dir.y, dir.x)

	var door_center_dist := clampf(total_len * door_ratio, DOOR_W * 0.85, total_len - DOOR_W * 0.85)
	var left_len := maxf(0.12, door_center_dist - DOOR_W * 0.5)
	var right_len := maxf(0.12, total_len - (door_center_dist + DOOR_W * 0.5))
	var lintel_h := WALL_H - DOOR_H

	var holder := Node3D.new()
	holder.position = Vector3(p_start.x, 0.0, p_start.y)
	holder.rotation.y = yaw
	parent.add_child(holder)

	# Exact same 3 StaticBody3D colliders as baseline
	_add_collider_box(holder, Vector3(left_len, WALL_H, WALL_T), Vector3(left_len * 0.5, WALL_H * 0.5, 0.0))
	_add_collider_box(holder, Vector3(right_len, WALL_H, WALL_T), Vector3(total_len - right_len * 0.5, WALL_H * 0.5, 0.0))
	_add_collider_box(holder, Vector3(DOOR_W, lintel_h, WALL_T), Vector3(door_center_dist, DOOR_H + lintel_h * 0.5, 0.0))

	# Two-tone wall bands on left jamb, right jamb, and door lintel
	var is_z_aligned := absf(dir.y) > absf(dir.x)
	var end_pull := WALL_T * 0.45 if is_z_aligned else 0.0
	_add_wall_bands(holder, left_len * 0.5, left_len, 0.0, WALL_H, maxf(0.08, left_len - end_pull), mat, mat_neg_z)
	_add_wall_bands(holder, total_len - right_len * 0.5, right_len, 0.0, WALL_H, maxf(0.08, right_len - end_pull), mat, mat_neg_z)
	_add_wall_bands(holder, door_center_dist, DOOR_W, DOOR_H, WALL_H, DOOR_W, mat, mat_neg_z)

	# Heavy steel doorway frame (jambs + header lintel trim + transom status detail, purely visual)
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var half_dw := DOOR_W * 0.5
	_add_visual_box(holder, Vector3(0.06, DOOR_H + 0.04, WALL_T + 0.045), Vector3(door_center_dist - half_dw - 0.015, (DOOR_H + 0.04) * 0.5, 0.0), m_metal)
	_add_visual_box(holder, Vector3(0.06, DOOR_H + 0.04, WALL_T + 0.045), Vector3(door_center_dist + half_dw + 0.015, (DOOR_H + 0.04) * 0.5, 0.0), m_metal)
	_add_visual_box(holder, Vector3(DOOR_W + 0.14, 0.09, WALL_T + 0.055), Vector3(door_center_dist, DOOR_H + 0.045, 0.0), m_metal)
	_add_visual_box(holder, Vector3(0.46, 0.09, WALL_T + 0.06), Vector3(door_center_dist, DOOR_H + 0.15, 0.0), m_trim)
	var m_ind := transom_mat if transom_mat != null else AssetLibrary.get_world_material("emissive_olive")
	_add_visual_box(holder, Vector3(0.14, 0.036, WALL_T + 0.072), Vector3(door_center_dist, DOOR_H + 0.15, 0.0), m_ind)

	var door_inst := AssetLibrary.instantiate_model("door_heavy")
	door_inst.position = Vector3(door_center_dist, 0.0, 0.0)
	holder.add_child(door_inst)

	var piv := AssetLibrary.find_child_by_prefix(door_inst, "DoorPivot") as Node3D
	if piv == null:
		piv = door_inst

	var door_sb := StaticBody3D.new()
	door_sb.collision_layer = 16
	door_sb.collision_mask = 0
	door_sb.position = Vector3(DOOR_W * 0.46, DOOR_H * 0.5, 0.0)
	door_sb.set_meta("interact_type", "door")
	door_sb.set_meta("door_id", door_id)
	var dcs := CollisionShape3D.new()
	var dsh := BoxShape3D.new()
	dsh.size = Vector3(DOOR_W * 0.92, DOOR_H * 0.94, 0.14)
	dcs.shape = dsh
	door_sb.add_child(dcs)
	piv.add_child(door_sb)

	var p_d1 := p_start + dir * (door_center_dist - DOOR_W * 0.5)
	var p_d2 := p_start + dir * (door_center_dist + DOOR_W * 0.5)
	wall_segs_out.append({"a": p_start, "b": p_d1, "kind": "wall", "id": ""})
	wall_segs_out.append({"a": p_d1, "b": p_d2, "kind": "door", "id": door_id})
	wall_segs_out.append({"a": p_d2, "b": p_end, "kind": "wall", "id": ""})

	var world_door_pos := p_start + dir * door_center_dist
	doors_out.append({
		"id": door_id,
		"pivot": piv,
		"collider": door_sb,
		"is_open": false,
		"angle": 0.0,
		"target_angle": 0.0,
		"world_pos": Vector3(world_door_pos.x, 0.0, world_door_pos.y),
		"dir": Vector3(dir.x, 0.0, dir.y),
		"normal": Vector3(-dir.y, 0.0, dir.x)
	})


static func _add_wall_with_vent(
	parent: Node3D,
	p_start: Vector2,
	p_end: Vector2,
	vent_ratio: float,
	mat: Material,
	vents_out: Dictionary,
	vent_id: String,
	crawl_boxes_out: Array[AABB],
	wall_segs_out: Array[Dictionary] = [],
	mat_neg_z: Material = null
) -> void:
	var delta := p_end - p_start
	var total_len := delta.length()
	var dir := delta / maxf(total_len, 0.001)
	var yaw := atan2(-dir.y, dir.x)

	var v_dist := clampf(total_len * vent_ratio, VENT_W * 0.9, total_len - VENT_W * 0.9)
	var left_len := maxf(0.12, v_dist - VENT_W * 0.5)
	var right_len := maxf(0.12, total_len - (v_dist + VENT_W * 0.5))
	var lintel_h := WALL_H - VENT_H

	var holder := Node3D.new()
	holder.position = Vector3(p_start.x, 0.0, p_start.y)
	holder.rotation.y = yaw
	parent.add_child(holder)

	# Exact same 3 StaticBody3D colliders as baseline
	_add_collider_box(holder, Vector3(left_len, WALL_H, WALL_T), Vector3(left_len * 0.5, WALL_H * 0.5, 0.0))
	_add_collider_box(holder, Vector3(right_len, WALL_H, WALL_T), Vector3(total_len - right_len * 0.5, WALL_H * 0.5, 0.0))
	_add_collider_box(holder, Vector3(VENT_W, lintel_h, WALL_T), Vector3(v_dist, VENT_H + lintel_h * 0.5, 0.0))

	# Two-tone wall bands across left, right, and above-vent shaft
	var is_z_aligned := absf(dir.y) > absf(dir.x)
	var end_pull := WALL_T * 0.45 if is_z_aligned else 0.0
	_add_wall_bands(holder, left_len * 0.5, left_len, 0.0, WALL_H, maxf(0.08, left_len - end_pull), mat, mat_neg_z)
	_add_wall_bands(holder, total_len - right_len * 0.5, right_len, 0.0, WALL_H, maxf(0.08, right_len - end_pull), mat, mat_neg_z)
	_add_wall_bands(holder, v_dist, VENT_W, VENT_H, WALL_H, VENT_W, mat, mat_neg_z)

	# Metallic crawlspace duct collar (visual only, flush outside prop_vent_hatch flanges)
	var m_metal := AssetLibrary.get_world_material("metal")
	var half_vw := VENT_W * 0.5
	_add_visual_box(holder, Vector3(0.05, VENT_H + 0.08, WALL_T - 0.02), Vector3(v_dist - half_vw - 0.045, (VENT_H + 0.08) * 0.5, 0.0), m_metal)
	_add_visual_box(holder, Vector3(0.05, VENT_H + 0.08, WALL_T - 0.02), Vector3(v_dist + half_vw + 0.045, (VENT_H + 0.08) * 0.5, 0.0), m_metal)
	_add_visual_box(holder, Vector3(VENT_W + 0.14, 0.055, WALL_T + 0.04), Vector3(v_dist, VENT_H + 0.085, 0.0), m_metal)
	_add_visual_box(holder, Vector3(VENT_W + 0.10, 0.016, WALL_T - 0.02), Vector3(v_dist, 0.008, 0.0), m_metal)

	var v_front := AssetLibrary.instantiate_model("prop_vent_hatch")
	v_front.position = Vector3(v_dist, 0.0, 0.14)
	holder.add_child(v_front)

	var v_back := AssetLibrary.instantiate_model("prop_vent_hatch")
	v_back.position = Vector3(v_dist, 0.0, -0.14)
	v_back.rotation.y = PI
	holder.add_child(v_back)

	var vent_sb := StaticBody3D.new()
	vent_sb.position = Vector3(v_dist, VENT_H * 0.5, 0.0)
	vent_sb.set_meta("interact_type", "vent")
	vent_sb.set_meta("vent_id", vent_id)
	var vcs := CollisionShape3D.new()
	var vsh := BoxShape3D.new()
	vsh.size = Vector3(VENT_W * 0.94, VENT_H * 0.96, WALL_T + 0.12)
	vcs.shape = vsh
	vent_sb.add_child(vcs)
	holder.add_child(vent_sb)

	var p_v1 := p_start + dir * (v_dist - VENT_W * 0.5)
	var p_v2 := p_start + dir * (v_dist + VENT_W * 0.5)
	wall_segs_out.append({"a": p_start, "b": p_v1, "kind": "wall", "id": ""})
	wall_segs_out.append({"a": p_v1, "b": p_v2, "kind": "vent", "id": vent_id})
	wall_segs_out.append({"a": p_v2, "b": p_end, "kind": "wall", "id": ""})

	var wpos2 := p_start + dir * v_dist
	var wpos3 := Vector3(wpos2.x, 0.0, wpos2.y)
	crawl_boxes_out.append(AABB(wpos3 - Vector3(0.85, 0.0, 0.85), Vector3(1.70, 1.25, 1.70)))

	vents_out[vent_id] = {
		"id": vent_id,
		"is_open": false,
		"collider": vent_sb,
		"shape": vcs,
		"grate_a": AssetLibrary.find_child_by_prefix(v_front, "GrateCover") as Node3D,
		"grate_b": AssetLibrary.find_child_by_prefix(v_back, "GrateCover") as Node3D,
		"world_pos": wpos3
	}


static func _add_ceiling_lamp(parent: Node3D, pos: Vector3, col: Color, energy: float, rng_range: float, flicker: bool, lights_out: Array[Dictionary], with_fixture: bool = true, distance_fade: bool = true) -> void:
	if with_fixture:
		var m_trim := AssetLibrary.get_world_material("trim_dark")
		_add_visual_box(parent, Vector3(0.46, 0.06, 0.46), Vector3(pos.x, WALL_H - 0.03, pos.z), m_trim)
		var fix := AssetLibrary.instantiate_model("prop_ceiling_lamp")
		fix.position = Vector3(pos.x, WALL_H + 0.04, pos.z)
		parent.add_child(fix)

	# Soft volumetric dusty bulb glow halo (FNAF 3 Ref 1 hanging fluorescent atmosphere)
	var halo_key := "light_halo"
	if col.r > 0.72 and col.g < 0.35:
		halo_key = "light_halo_red"
	elif col.b > col.r * 1.15 and col.g > 0.62:
		halo_key = "light_halo_cold"
	var halo_mi := MeshInstance3D.new()
	var halo_qm := QuadMesh.new()
	halo_qm.size = Vector2(1.45, 1.45)
	halo_mi.mesh = halo_qm
	halo_mi.position = Vector3(pos.x, WALL_H - 0.24, pos.z)
	halo_mi.material_override = AssetLibrary.get_world_material(halo_key)
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo_mi.visibility_range_end = 15.0
	halo_mi.set_meta("no_batch", true)
	parent.add_child(halo_mi)

	var omni := OmniLight3D.new()
	omni.position = Vector3(pos.x, WALL_H - 0.34, pos.z)
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = minf(rng_range, 10.6) if distance_fade else rng_range
	omni.omni_attenuation = 1.36
	omni.shadow_enabled = false
	if distance_fade:
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 12.5
		omni.distance_fade_length = 3.5
	parent.add_child(omni)

	if flicker:
		lights_out.append({
			"light": omni,
			"halo": halo_mi,
			"base_energy": energy,
			"phase": pos.x * 1.7 + pos.z * 2.3
		})


static func _set_visibility_range_recursive(node: Node, max_dist: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = max_dist
	for ch in node.get_children():
		_set_visibility_range_recursive(ch, max_dist)


static func _place_prop(parent: Node3D, model_name: String, pos: Vector3, yaw: float, collider_sz: Vector3 = Vector3.ZERO) -> Node3D:
	var inst := AssetLibrary.instantiate_model(model_name)
	inst.position = pos
	inst.rotation.y = yaw
	_set_visibility_range_recursive(inst, 24.0)
	parent.add_child(inst)
	if collider_sz != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.position = pos + Vector3(0.0, collider_sz.y * 0.5, 0.0)
		sb.rotation.y = yaw
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = collider_sz
		cs.shape = bx
		sb.add_child(cs)
		parent.add_child(sb)
	return inst


static func _add_wall_sign(
	parent: Node3D,
	pos: Vector3,
	yaw: float,
	text: String,
	tint: Color = COL_PAPER,
	font_px: int = 38,
	plate_size: Vector2 = Vector2(1.45, 0.28),
	with_plate: bool = true
) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var max_line_len := 0
	for line in text.split("\n"):
		max_line_len = maxi(max_line_len, line.length())
	var px_sz := 0.0040
	var min_plate_w := float(max_line_len) * float(font_px) * px_sz * 0.48 + 0.22
	var adj_plate := Vector2(maxf(plate_size.x, min_plate_w), plate_size.y)

	if with_plate:
		var m_plate := AssetLibrary.get_world_material("trim_dark")
		_add_visual_box(holder, Vector3(adj_plate.x, adj_plate.y, 0.016), Vector3(0.0, 0.0, 0.0), m_plate)

	var lbl := Label3D.new()
	lbl.text = text.to_upper()
	var fnt := _get_stencil_font()
	if fnt != null:
		lbl.font = fnt
	lbl.font_size = font_px
	lbl.pixel_size = px_sz
	lbl.modulate = tint
	lbl.outline_modulate = Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.88)
	lbl.outline_size = 6
	lbl.shaded = true
	lbl.visibility_range_end = 18.0
	lbl.double_sided = false
	lbl.position = Vector3(0.0, 0.0, 0.012 if with_plate else 0.004)
	holder.add_child(lbl)


static func _add_ceiling_rib(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	_add_visual_box(parent, size, Vector3(pos.x, WALL_H - size.y * 0.5, pos.z), AssetLibrary.get_world_material("wall_industrial"))


static func _add_ceiling_pipe_run(parent: Node3D, p_start: Vector3, p_end: Vector3, radius: float = 0.055) -> void:
	var delta := p_end - p_start
	var length := delta.length()
	if length <= 0.05:
		return
	var mid := (p_start + p_end) * 0.5
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 10
	mi.mesh = cm
	mi.position = mid
	mi.material_override = AssetLibrary.get_world_material("metal")
	if absf(delta.x) >= absf(delta.z):
		mi.rotation.z = PI * 0.5
	else:
		mi.rotation.x = PI * 0.5
	parent.add_child(mi)


static func _add_floor_patch(parent: Node3D, pos: Vector3, size: Vector2, yaw: float, mat_key: String, y_offset: float = 0.009) -> void:
	if mat_key == "blood_stain" or mat_key == "wet_puddle":
		var q_mi := MeshInstance3D.new()
		var qm := PlaneMesh.new()
		qm.size = size
		q_mi.mesh = qm
		q_mi.position = Vector3(pos.x, y_offset, pos.z)
		q_mi.rotation.y = yaw
		q_mi.material_override = AssetLibrary.get_world_material(mat_key)
		q_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q_mi.visibility_range_end = 26.0
		parent.add_child(q_mi)
		return
	var mi := _add_visual_box(
		parent,
		Vector3(size.x, 0.014, size.y),
		Vector3(pos.x, y_offset, pos.z),
		AssetLibrary.get_world_material(mat_key)
	)
	mi.rotation.y = yaw


static func _add_floor_drain(parent: Node3D, pos: Vector3, sz: float = 0.70) -> void:
	var m_dark := AssetLibrary.get_world_material("trim_dark")
	var m_metal := AssetLibrary.get_world_material("metal")
	var h := sz * 0.5
	# Dark recessed basin + perimeter steel frame
	_add_visual_box(parent, Vector3(sz - 0.08, 0.004, sz - 0.08), Vector3(pos.x, 0.003, pos.z), m_dark)
	_add_visual_box(parent, Vector3(sz, 0.012, 0.045), Vector3(pos.x, 0.006, pos.z - h + 0.022), m_metal)
	_add_visual_box(parent, Vector3(sz, 0.012, 0.045), Vector3(pos.x, 0.006, pos.z + h - 0.022), m_metal)
	_add_visual_box(parent, Vector3(0.045, 0.012, sz), Vector3(pos.x - h + 0.022, 0.006, pos.z), m_metal)
	_add_visual_box(parent, Vector3(0.045, 0.012, sz), Vector3(pos.x + h - 0.022, 0.006, pos.z), m_metal)
	# Parallel iron grate bars
	for b_i in range(-2, 3):
		var bz := pos.z + float(b_i) * (sz * 0.16)
		_add_visual_box(parent, Vector3(sz - 0.06, 0.011, 0.028), Vector3(pos.x, 0.006, bz), m_metal)


static func _add_bio_cylinder(parent: Node3D, pos: Vector3, with_light: bool = false, add_collider: bool = true) -> void:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)

	var m_metal := AssetLibrary.get_world_material("metal")
	var m_dado := AssetLibrary.get_world_material("trim_dark")
	var m_bio := AssetLibrary.get_world_material("emissive_bio")
	var m_glass := AssetLibrary.get_world_material("glass_bio")

	# Base & Cap pedestals
	var base_mi := MeshInstance3D.new()
	var base_cm := CylinderMesh.new()
	base_cm.top_radius = 0.46
	base_cm.bottom_radius = 0.50
	base_cm.height = 0.36
	base_cm.radial_segments = 16
	base_mi.mesh = base_cm
	base_mi.position = Vector3(0.0, 0.18, 0.0)
	base_mi.material_override = m_dado
	holder.add_child(base_mi)

	var top_mi := MeshInstance3D.new()
	var top_cm := CylinderMesh.new()
	top_cm.top_radius = 0.50
	top_cm.bottom_radius = 0.46
	top_cm.height = 0.30
	top_cm.radial_segments = 16
	top_mi.mesh = top_cm
	top_mi.position = Vector3(0.0, 2.45, 0.0)
	top_mi.material_override = m_dado
	holder.add_child(top_mi)

	# Glowing specimen fluid core
	var core_mi := MeshInstance3D.new()
	var core_cm := CylinderMesh.new()
	core_cm.top_radius = 0.24
	core_cm.bottom_radius = 0.27
	core_cm.height = 1.92
	core_cm.radial_segments = 14
	core_mi.mesh = core_cm
	core_mi.position = Vector3(0.0, 1.32, 0.0)
	core_mi.material_override = m_bio
	holder.add_child(core_mi)

	# Outer containment glass sleeve
	var glass_mi := MeshInstance3D.new()
	var glass_cm := CylinderMesh.new()
	glass_cm.top_radius = 0.40
	glass_cm.bottom_radius = 0.40
	glass_cm.height = 1.96
	glass_cm.radial_segments = 16
	glass_mi.mesh = glass_cm
	glass_mi.position = Vector3(0.0, 1.33, 0.0)
	glass_mi.material_override = m_glass
	holder.add_child(glass_mi)

	# 4 vertical steel protection struts
	for ang_idx in range(4):
		var ang := float(ang_idx) * (PI * 0.5) + PI * 0.25
		var strut := _add_visual_box(
			holder,
			Vector3(0.045, 2.02, 0.045),
			Vector3(cos(ang) * 0.43, 1.33, sin(ang) * 0.43),
			m_metal
		)
		strut.rotation.y = -ang

	if with_light:
		var bl := OmniLight3D.new()
		bl.position = Vector3(0.0, 1.35, 0.0)
		bl.light_color = Color(0.36, 0.96, 0.60)
		bl.light_energy = 0.72
		bl.omni_range = 5.4
		bl.omni_attenuation = 1.35
		bl.shadow_enabled = false
		bl.distance_fade_enabled = true
		bl.distance_fade_begin = 16.0
		bl.distance_fade_length = 6.0
		holder.add_child(bl)

	if add_collider:
		_add_collider_box(holder, Vector3(0.88, 2.60, 0.88), Vector3(0.0, 1.30, 0.0))


static func _add_corridor_pillar(parent: Node3D, px: float, pz: float, wall_segs_out: Array[Dictionary]) -> void:
	var m_teal := AssetLibrary.get_world_material("wall_lower_teal")
	var m_cream := AssetLibrary.get_world_material("wall_upper_cream")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_dado := AssetLibrary.get_world_material("dado_strip")
	var m_ind := AssetLibrary.get_world_material("wall_industrial")
	var m_haz := AssetLibrary.get_world_material("hazard")

	_add_collider_box(parent, Vector3(1.1, WALL_H, 1.1), Vector3(px, WALL_H * 0.5, pz))

	_add_visual_box(parent, Vector3(1.16, 0.16, 1.16), Vector3(px, 0.08, pz), m_trim)
	_add_visual_box(parent, Vector3(1.10, 1.04, 1.10), Vector3(px, 0.68, pz), m_teal)
	_add_visual_box(parent, Vector3(1.12, 0.20, 1.12), Vector3(px, 1.30, pz), m_haz)
	_add_visual_box(parent, Vector3(1.15, 0.14, 1.15), Vector3(px, 1.47, pz), m_dado)
	_add_visual_box(parent, Vector3(1.10, 1.88, 1.10), Vector3(px, 2.48, pz), m_cream)
	_add_visual_box(parent, Vector3(1.18, 0.18, 1.18), Vector3(px, 3.51, pz), m_ind)

	var pr := 0.55
	wall_segs_out.append({"a": Vector2(px - pr, pz - pr), "b": Vector2(px + pr, pz - pr), "kind": "wall", "id": ""})
	wall_segs_out.append({"a": Vector2(px + pr, pz - pr), "b": Vector2(px + pr, pz + pr), "kind": "wall", "id": ""})
	wall_segs_out.append({"a": Vector2(px + pr, pz + pr), "b": Vector2(px - pr, pz + pr), "kind": "wall", "id": ""})
	wall_segs_out.append({"a": Vector2(px - pr, pz + pr), "b": Vector2(px - pr, pz - pr), "kind": "wall", "id": ""})


static func _add_scattered_papers(parent: Node3D, center: Vector3, rng: RandomNumberGenerator, count: int = 4) -> void:
	var m_paper := AssetLibrary.get_world_material("lab_paper")
	for _i in range(count):
		var ox := rng.randf_range(-0.68, 0.68)
		var oz := rng.randf_range(-0.68, 0.68)
		var q_mi := MeshInstance3D.new()
		var qm := PlaneMesh.new()
		qm.size = Vector2(0.22, 0.30)
		q_mi.mesh = qm
		q_mi.position = Vector3(center.x + ox, 0.008, center.z + oz)
		q_mi.rotation.y = rng.randf_range(0.0, TAU)
		q_mi.material_override = m_paper
		q_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q_mi.visibility_range_end = 20.0
		parent.add_child(q_mi)


# ===========================================================================
# FNAF 3 x НИИ-07 ARCHITECTURAL HORROR PROPS (VISUAL-ONLY, ZERO COLLIDERS)
# ===========================================================================
static func _add_hanging_cable_web(parent: Node3D, p_start: Vector3, p_end: Vector3, sag: float = 0.28, strands: int = 2) -> void:
	var m_wire := AssetLibrary.get_world_material("cable_wire")
	var segs := 5
	for s_i in range(strands):
		var off := Vector3(0.0, -float(s_i) * 0.09, float(s_i) * 0.14 - float(strands - 1) * 0.07)
		var sag_i := sag * (1.0 + float(s_i) * 0.35)
		var prev_p := p_start + off
		for k in range(1, segs + 1):
			var t := float(k) / float(segs)
			var cur_p := p_start.lerp(p_end, t) + off
			cur_p.y -= sin(t * PI) * sag_i
			var d := cur_p - prev_p
			var ln := d.length()
			if ln > 0.02:
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.012, 0.012, ln)
				mi.mesh = bm
				mi.material_override = m_wire
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 22.0
				parent.add_child(mi)
				mi.look_at_from_position((prev_p + cur_p) * 0.5, cur_p, Vector3.UP)
			prev_p = cur_p


static func _add_ribbed_vent_duct(parent: Node3D, pos: Vector3, yaw: float = 0.0) -> void:
	# Curved corrugated aluminum exhaust duct elbow descending from upper corner (FNAF 3 Ref 3)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_duct := AssetLibrary.get_world_material("vent_duct")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var steps := 5
	for i in range(steps):
		var t := float(i) / float(steps - 1)
		var ang := lerpf(0.18, PI * 0.46, t)
		var cx := -sin(ang) * 0.55
		var cy := -0.10 - (1.0 - cos(ang)) * 0.62
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.21
		cm.bottom_radius = 0.21
		cm.height = 0.26
		cm.radial_segments = 12
		mi.mesh = cm
		mi.position = Vector3(cx, cy, 0.0)
		mi.rotation.z = ang
		mi.material_override = m_duct
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 22.0
		holder.add_child(mi)
	# Dark mounting collar flange at ceiling
	_add_visual_box(holder, Vector3(0.52, 0.08, 0.52), Vector3(-0.08, -0.02, 0.0), m_trim)


static func _add_wall_vent_grate(parent: Node3D, pos: Vector3, yaw: float, with_drip: bool = true) -> void:
	# Recessed dark louvered air vent mounted high on wall with grime streaks below (FNAF 3 Ref 1)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_metal := AssetLibrary.get_world_material("metal")
	_add_visual_box(holder, Vector3(0.76, 0.44, 0.05), Vector3(0.0, 0.0, 0.02), m_trim)
	for sl in range(-3, 4):
		_add_visual_box(holder, Vector3(0.66, 0.022, 0.065), Vector3(0.0, float(sl) * 0.052, 0.03), m_metal)

	if with_drip:
		var drip := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.86, 1.35)
		drip.mesh = qm
		drip.position = Vector3(0.0, -0.82, 0.015)
		drip.material_override = AssetLibrary.get_world_material("wall_grime_drip")
		drip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drip.visibility_range_end = 20.0
		holder.add_child(drip)


static func _add_wall_poster(parent: Node3D, pos: Vector3, yaw: float, poster_key: String, size: Vector2 = Vector2(0.68, 0.90), tilt: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.position = pos
	mi.rotation = Vector3(0.0, yaw, tilt)
	mi.material_override = AssetLibrary.get_world_material(poster_key)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 22.0
	parent.add_child(mi)


static func _add_observation_window(parent: Node3D, pos: Vector3, yaw: float, width: float = 2.6, height: float = 1.15) -> void:
	# FNAF 3 Ref 1-inspired heavy iron-framed observation glass panel with taped lab diagrams & grime
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_glass := AssetLibrary.get_world_material("glass_obs")
	var m_paper := AssetLibrary.get_world_material("lab_paper")
	var hw := width * 0.5
	var hh := height * 0.5

	# Deep recessed dark cavity behind glass + heavy iron perimeter frame
	_add_visual_box(holder, Vector3(width - 0.10, height - 0.10, 0.025), Vector3(0.0, 0.0, 0.012), m_trim)
	_add_visual_box(holder, Vector3(width + 0.14, 0.09, 0.09), Vector3(0.0, hh + 0.03, 0.04), m_trim)
	_add_visual_box(holder, Vector3(width + 0.14, 0.11, 0.12), Vector3(0.0, -hh - 0.04, 0.05), m_trim)
	_add_visual_box(holder, Vector3(0.09, height + 0.12, 0.09), Vector3(-hw - 0.03, 0.0, 0.04), m_trim)
	_add_visual_box(holder, Vector3(0.09, height + 0.12, 0.09), Vector3(hw + 0.03, 0.0, 0.04), m_trim)
	_add_visual_box(holder, Vector3(0.055, height, 0.07), Vector3(0.0, 0.0, 0.045), m_trim)

	# Dirty olive-tinted observation glass pane
	var glass := MeshInstance3D.new()
	var gqm := QuadMesh.new()
	gqm.size = Vector2(width - 0.06, height - 0.06)
	glass.mesh = gqm
	glass.position = Vector3(0.0, 0.0, 0.056)
	glass.material_override = m_glass
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.visibility_range_end = 22.0
	holder.add_child(glass)

	# Two taped scientific notes stuck onto the left observation pane (Ref 1 homage!)
	for n_i in range(2):
		var note := MeshInstance3D.new()
		var nqm := QuadMesh.new()
		nqm.size = Vector2(0.26, 0.34)
		note.mesh = nqm
		note.position = Vector3(-hw * 0.56 + float(n_i) * 0.24, 0.14 - float(n_i) * 0.16, 0.066)
		note.rotation.z = -0.05 if n_i == 0 else 0.07
		note.material_override = m_paper
		note.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		note.visibility_range_end = 18.0
		holder.add_child(note)

	# Grime streak dripping below window sill
	var drip := MeshInstance3D.new()
	var dqm := QuadMesh.new()
	dqm.size = Vector2(width * 0.92, 1.05)
	drip.mesh = dqm
	drip.position = Vector3(0.0, -hh - 0.55, 0.020)
	drip.material_override = AssetLibrary.get_world_material("wall_grime_drip")
	drip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drip.visibility_range_end = 20.0
	holder.add_child(drip)


static func _add_dual_door_spotlights(parent: Node3D, pos: Vector3, yaw: float) -> void:
	# Eerie sickly-green dual circular corridor spotlights mounted overhead (FNAF 3 Ref 1 left doorway!)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_em := AssetLibrary.get_world_material("emissive_olive")
	var m_halo := AssetLibrary.get_world_material("light_halo")
	_add_visual_box(holder, Vector3(0.56, 0.08, 0.14), Vector3(0.0, 0.08, 0.0), m_trim)
	for sx in [-0.16, 0.16]:
		var can := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.10
		cm.height = 0.16
		cm.radial_segments = 10
		can.mesh = cm
		can.position = Vector3(sx, -0.02, 0.06)
		can.rotation.x = 0.55
		can.material_override = m_trim
		can.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(can)

		var lens := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.085
		lm.bottom_radius = 0.085
		lm.height = 0.02
		lm.radial_segments = 10
		lens.mesh = lm
		lens.position = Vector3(sx, -0.06, 0.11)
		lens.rotation.x = 0.55
		lens.material_override = m_em
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(lens)

	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(1.15, 1.15)
	halo.mesh = hq
	halo.position = Vector3(0.0, -0.06, 0.16)
	halo.material_override = m_halo
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.visibility_range_end = 15.0
	halo.set_meta("no_batch", true)
	holder.add_child(halo)


# ===========================================================================
# THEMATIC ROOM SETPIECE BUILDERS (14 UNIQUE SCIENTIFIC SECTORS)
# ===========================================================================
static func _add_desk_fan_and_bin(parent: Node3D, desk_top_pos: Vector3, yaw: float, bin_offset: Vector3 = Vector3(-1.15, 0.0, 0.25)) -> void:
	# Iconic FNAF 3 industrial cage desk fan + wire wastebasket with crumpled paper!
	var holder := Node3D.new()
	holder.position = desk_top_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_paper := AssetLibrary.get_world_material("lab_paper")

	# Fan base, neck, motor drum, cage & blades
	_add_visual_box(holder, Vector3(0.20, 0.035, 0.24), Vector3(0.0, 0.018, 0.0), m_trim)
	_add_visual_box(holder, Vector3(0.045, 0.16, 0.045), Vector3(0.0, 0.10, -0.02), m_trim)
	var motor := MeshInstance3D.new()
	var mcm := CylinderMesh.new()
	mcm.top_radius = 0.06
	mcm.bottom_radius = 0.06
	mcm.height = 0.14
	mcm.radial_segments = 10
	motor.mesh = mcm
	motor.position = Vector3(0.0, 0.23, -0.02)
	motor.rotation.x = PI * 0.5
	motor.material_override = m_trim
	motor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(motor)

	# Open industrial wire-cage hoop (TorusMesh) + central hub & dark fan blades!
	var ring := MeshInstance3D.new()
	var rtm := TorusMesh.new()
	rtm.inner_radius = 0.162
	rtm.outer_radius = 0.184
	rtm.rings = 16
	rtm.ring_segments = 8
	ring.mesh = rtm
	ring.position = Vector3(0.0, 0.25, 0.07)
	ring.rotation.x = PI * 0.5
	ring.material_override = m_metal
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(ring)
	_add_visual_box(holder, Vector3(0.32, 0.018, 0.012), Vector3(0.0, 0.25, 0.075), m_metal)
	_add_visual_box(holder, Vector3(0.018, 0.32, 0.012), Vector3(0.0, 0.25, 0.075), m_metal)
	# Live spinning FNAF 3 desk fan blades pivot (animated in GameSession._process!)
	var blade_piv := Node3D.new()
	blade_piv.name = "FanBladePivot"
	blade_piv.position = Vector3(0.0, 0.25, 0.055)
	holder.add_child(blade_piv)
	for b_ang in [0.65, -0.65]:
		var bmi := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.24, 0.055, 0.012)
		bmi.mesh = bbm
		bmi.rotation.z = b_ang
		bmi.material_override = m_trim
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.set_meta("no_batch", true)
		blade_piv.add_child(bmi)

	# Ceramic coffee mug & dossier stack tucked neatly beside fan (fits cleanly on 1.9m desk alongside CRT bank!)
	var mug := MeshInstance3D.new()
	var mgm := CylinderMesh.new()
	mgm.top_radius = 0.042
	mgm.bottom_radius = 0.038
	mgm.height = 0.10
	mgm.radial_segments = 10
	mug.mesh = mgm
	mug.position = Vector3(0.22, 0.05, 0.12)
	mug.material_override = AssetLibrary.get_world_material("ceramic_white")
	mug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mug)
	_add_visual_box(holder, Vector3(0.24, 0.04, 0.19), Vector3(-0.26, 0.02, 0.14), m_paper)
	var doc2 := _add_visual_box(holder, Vector3(0.22, 0.025, 0.17), Vector3(-0.25, 0.052, 0.12), m_paper)
	doc2.rotation.y = 0.14

	# Wire wastebasket on the floor beside the desk
	if bin_offset != Vector3.ZERO:
		var bin_pos := Vector3(desk_top_pos.x, 0.0, desk_top_pos.z) + bin_offset.rotated(Vector3.UP, yaw)
		var bin := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 0.19
		bcm.bottom_radius = 0.14
		bcm.height = 0.42
		bcm.radial_segments = 10
		bin.mesh = bcm
		bin.position = bin_pos + Vector3(0.0, 0.21, 0.0)
		bin.material_override = m_metal
		bin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(bin)
		for p_i in range(3):
			var ball := _add_visual_box(parent, Vector3(0.08, 0.07, 0.08), bin_pos + Vector3(float(p_i - 1) * 0.07, 0.40, 0.03 * float(p_i)), m_paper)
			ball.rotation = Vector3(0.4 * float(p_i), 0.7 * float(p_i), 0.3)


static func _add_crt_monitor_bank(parent: Node3D, base_pos: Vector3, yaw: float, count: int = 2, screen_key: String = "crt_screen_green") -> void:
	var holder := Node3D.new()
	holder.position = base_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_scr := AssetLibrary.get_world_material(screen_key)
	var spacing := 0.50
	var start_x := -0.5 * float(count - 1) * spacing

	for i in range(count):
		var mx := start_x + float(i) * spacing
		var tilt := -0.10 if i == 0 else (0.10 if i == count - 1 else 0.0)
		var mon := Node3D.new()
		mon.position = Vector3(mx, 0.0, 0.0)
		mon.rotation.y = tilt
		holder.add_child(mon)
		# Bulky CRT housing + back cathode tube + bezel + glowing screen
		_add_visual_box(mon, Vector3(0.42, 0.36, 0.34), Vector3(0.0, 0.21, -0.02), m_trim)
		_add_visual_box(mon, Vector3(0.28, 0.24, 0.14), Vector3(0.0, 0.20, -0.22), m_metal)
		_add_visual_box(mon, Vector3(0.30, 0.04, 0.24), Vector3(0.0, 0.02, 0.0), m_metal)
		var scr := MeshInstance3D.new()
		var sqm := QuadMesh.new()
		sqm.size = Vector2(0.34, 0.26)
		scr.mesh = sqm
		scr.position = Vector3(0.0, 0.22, 0.155)
		scr.material_override = m_scr
		scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scr.visibility_range_end = 22.0
		mon.add_child(scr)
	# Shared keyboard tray in front
	_add_visual_box(holder, Vector3(0.48, 0.032, 0.18), Vector3(0.0, 0.016, 0.26), m_metal)


static func _add_lab_glassware_cluster(parent: Node3D, bench_top_pos: Vector3, yaw: float) -> void:
	# Glowing green flasks, amber reagent bottles, test-tube rack, microscope & stainless tray
	var holder := Node3D.new()
	holder.position = bench_top_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_green := AssetLibrary.get_world_material("glass_flask")
	var m_amber := AssetLibrary.get_world_material("glass_flask_amber")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_cer := AssetLibrary.get_world_material("ceramic_white")

	# Stainless instrument tray
	_add_visual_box(holder, Vector3(0.42, 0.022, 0.30), Vector3(-0.46, 0.011, 0.04), m_cer)
	# Test-tube rack with 5 glowing green vials
	_add_visual_box(holder, Vector3(0.34, 0.02, 0.10), Vector3(0.04, 0.01, -0.08), m_metal)
	_add_visual_box(holder, Vector3(0.34, 0.015, 0.10), Vector3(0.04, 0.12, -0.08), m_metal)
	for t_i in range(5):
		var tube := MeshInstance3D.new()
		var tcm := CylinderMesh.new()
		tcm.top_radius = 0.014
		tcm.bottom_radius = 0.014
		tcm.height = 0.18
		tcm.radial_segments = 6
		tube.mesh = tcm
		tube.position = Vector3(-0.08 + float(t_i) * 0.06, 0.10, -0.08)
		tube.material_override = m_green if (t_i % 2 == 0) else m_amber
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(tube)

	# Conical Erlenmeyer flasks + amber reagent bottles
	var flask_specs := [
		[Vector3(-0.36, 0.11, 0.02), 0.02, 0.07, 0.22, m_green],
		[Vector3(-0.54, 0.09, 0.08), 0.018, 0.055, 0.18, m_amber],
		[Vector3(0.42, 0.12, 0.05), 0.032, 0.042, 0.24, m_amber],
		[Vector3(0.54, 0.09, -0.04), 0.02, 0.065, 0.18, m_green],
	]
	for fs in flask_specs:
		var fl := MeshInstance3D.new()
		var fcm := CylinderMesh.new()
		fcm.top_radius = fs[1]
		fcm.bottom_radius = fs[2]
		fcm.height = fs[3]
		fcm.radial_segments = 8
		fl.mesh = fcm
		fl.position = fs[0]
		fl.material_override = fs[4]
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(fl)

	# Vintage Soviet laboratory microscope silhouette
	_add_visual_box(holder, Vector3(0.14, 0.03, 0.18), Vector3(0.24, 0.015, 0.08), m_trim)
	_add_visual_box(holder, Vector3(0.035, 0.22, 0.04), Vector3(0.24, 0.13, 0.02), m_trim)
	var scope := MeshInstance3D.new()
	var scm := CylinderMesh.new()
	scm.top_radius = 0.022
	scm.bottom_radius = 0.028
	scm.height = 0.20
	scm.radial_segments = 8
	scope.mesh = scm
	scope.position = Vector3(0.24, 0.24, 0.09)
	scope.rotation.x = 0.42
	scope.material_override = m_metal
	scope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(scope)


static func _add_spare_parts_crate(parent: Node3D, pos: Vector3, yaw: float) -> void:
	# FNAF 3 Ref 1 corner box homage (scientific lab equipment crate overflowing with canisters, rods & bottles)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_crate := AssetLibrary.get_world_material("crate_wood")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_green := AssetLibrary.get_world_material("glass_flask")
	var m_haz := AssetLibrary.get_world_material("hazard")
	var m_paper := AssetLibrary.get_world_material("lab_paper")

	_add_collider_box(holder, Vector3(.86,.62,.66), Vector3(0,.31,0))
	# Open top crate box walls
	_add_visual_box(holder, Vector3(0.86, 0.06, 0.66), Vector3(0.0, 0.03, 0.0), m_crate)
	_add_visual_box(holder, Vector3(0.86, 0.56, 0.05), Vector3(0.0, 0.30, 0.31), m_crate)
	_add_visual_box(holder, Vector3(0.86, 0.56, 0.05), Vector3(0.0, 0.30, -0.31), m_crate)
	_add_visual_box(holder, Vector3(0.05, 0.56, 0.60), Vector3(-0.41, 0.30, 0.0), m_crate)
	_add_visual_box(holder, Vector3(0.05, 0.56, 0.60), Vector3(0.41, 0.30, 0.0), m_crate)
	_add_visual_box(holder, Vector3(0.88, 0.08, 0.68), Vector3(0.0, 0.56, 0.0), m_haz)

	# Junk sticking out at angles (metal conduit rod, cracked bio-tube, canisters, clipboard)
	var rod := _add_visual_box(holder, Vector3(0.05, 0.78, 0.05), Vector3(0.24, 0.58, 0.04), m_metal)
	rod.rotation = Vector3(0.22, 0.1, -0.36)
	var tube := MeshInstance3D.new()
	var tcm := CylinderMesh.new()
	tcm.top_radius = 0.08
	tcm.bottom_radius = 0.08
	tcm.height = 0.54
	tcm.radial_segments = 10
	tube.mesh = tcm
	tube.position = Vector3(-0.18, 0.52, -0.06)
	tube.rotation = Vector3(-0.18, 0.0, 0.28)
	tube.material_override = m_green
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(tube)
	var can := _add_visual_box(holder, Vector3(0.24, 0.30, 0.20), Vector3(0.04, 0.44, 0.08), m_metal)
	can.rotation = Vector3(0.15, 0.45, -0.18)
	var note := _add_visual_box(holder, Vector3(0.26, 0.34, 0.02), Vector3(-0.28, 0.42, 0.34), m_paper)
	note.rotation = Vector3(-0.12, 0.0, 0.14)


static func _add_server_rack_bank(parent: Node3D, pos: Vector3, yaw: float, count: int = 2) -> void:
	# Cryo-Archive / Mainframe Server Cabinets with glowing LED fronts
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_srv := AssetLibrary.get_world_material("crt_screen_server")
	var m_metal := AssetLibrary.get_world_material("metal")
	var spacing := 0.86
	var start_x := -0.5 * float(count - 1) * spacing

	for i in range(count):
		var sx := start_x + float(i) * spacing
		_add_visual_box(holder, Vector3(0.80, 2.25, 0.72), Vector3(sx, 1.125, 0.0), m_trim)
		_add_visual_box(holder, Vector3(0.82, 0.08, 0.74), Vector3(sx, 2.28, 0.0), m_metal)
		var face := MeshInstance3D.new()
		var fqm := QuadMesh.new()
		fqm.size = Vector2(0.70, 2.04)
		face.mesh = fqm
		face.position = Vector3(sx, 1.12, 0.368)
		face.material_override = m_srv
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.visibility_range_end = 24.0
		holder.add_child(face)
	_add_collider_box(holder, Vector3(spacing * float(count), 2.25, 0.76), Vector3(0.0, 1.125, 0.0))


static func _add_morgue_cold_wall(parent: Node3D, pos: Vector3, yaw: float, cols: int = 3, rows: int = 3) -> void:
	# Authentic Soviet stainless-steel refrigerated morgue body-drawer wall (one tray pulled halfway out!)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_metal := AssetLibrary.get_world_material("metal")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_cer := AssetLibrary.get_world_material("ceramic_white")
	var cw := 0.92
	var ch := 0.74
	var total_w := cw * float(cols) + 0.16
	var total_h := ch * float(rows) + 0.22

	_add_visual_box(holder, Vector3(total_w, total_h, 0.82), Vector3(0.0, total_h * 0.5, 0.0), m_trim)
	_add_collider_box(holder, Vector3(total_w, total_h, 0.84), Vector3(0.0, total_h * 0.5, 0.0))

	for r in range(rows):
		for c in range(cols):
			var dx := (float(c) - 0.5 * float(cols - 1)) * cw
			var dy := 0.14 + (float(r) + 0.5) * ch
			var is_ajar := (c == 1 and r == 1)
			var pull_z := 0.52 if is_ajar else 0.0
			_add_visual_box(holder, Vector3(cw - 0.08, ch - 0.08, 0.05), Vector3(dx, dy, 0.42 + pull_z), m_metal)
			# Heavy steel handle + ID tag plate
			_add_visual_box(holder, Vector3(0.24, 0.04, 0.06), Vector3(dx, dy - 0.08, 0.46 + pull_z), m_trim)
			_add_visual_box(holder, Vector3(0.18, 0.08, 0.02), Vector3(dx, dy + 0.14, 0.455 + pull_z), m_cer)
			if is_ajar:
				# Stainless steel body tray sliding out into the dark morgue
				_add_visual_box(holder, Vector3(cw - 0.18, 0.04, 0.60), Vector3(dx, dy - 0.22, 0.64), m_metal)


static func _add_transformer_coil_unit(parent: Node3D, pos: Vector3, yaw: float) -> void:
	# High-voltage 380V Substation transformer with copper coil stacks & ceramic insulators
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_copper := AssetLibrary.get_world_material("copper_coil")
	var m_haz := AssetLibrary.get_world_material("hazard")
	var m_cer := AssetLibrary.get_world_material("ceramic_white")

	_add_visual_box(holder, Vector3(1.55, 0.22, 1.05), Vector3(0.0, 0.11, 0.0), m_haz)
	_add_visual_box(holder, Vector3(1.42, 1.25, 0.92), Vector3(0.0, 0.84, 0.0), m_trim)
	_add_collider_box(holder, Vector3(1.55, 1.85, 1.08), Vector3(0.0, 0.92, 0.0))
	# 3 high-voltage copper coil stacks + ceramic bushings on top
	for c_i in range(-1, 2):
		var cx := float(c_i) * 0.42
		var coil := MeshInstance3D.new()
		var ccm := CylinderMesh.new()
		ccm.top_radius = 0.15
		ccm.bottom_radius = 0.16
		ccm.height = 0.56
		ccm.radial_segments = 10
		coil.mesh = ccm
		coil.position = Vector3(cx, 1.72, 0.0)
		coil.material_override = m_copper
		coil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(coil)

		var ins := MeshInstance3D.new()
		var icm := CylinderMesh.new()
		icm.top_radius = 0.05
		icm.bottom_radius = 0.09
		icm.height = 0.28
		icm.radial_segments = 8
		ins.mesh = icm
		ins.position = Vector3(cx, 2.12, 0.0)
		ins.material_override = m_cer
		ins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ins)
	# Cooling radiator fins on front
	for f_i in range(-4, 5):
		_add_visual_box(holder, Vector3(0.04, 0.96, 0.10), Vector3(float(f_i) * 0.14, 0.84, 0.48), m_metal)


static func _add_canteen_table_clutter(parent: Node3D, table_pos: Vector3, yaw: float) -> void:
	# Cafeteria trays, porcelain mugs & water carafe arranged neatly on the left/center of the table
	# (leaving +X / -Z desk-drawer loot corner cleanly open!) + real Soviet briefing_seat chairs.
	var holder := Node3D.new()
	holder.position = table_pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_metal := AssetLibrary.get_world_material("metal")
	var m_cer := AssetLibrary.get_world_material("ceramic_white")
	var m_amber := AssetLibrary.get_world_material("glass_flask_amber")

	# Two metal cafeteria trays + mugs + bottle on tabletop (y = 1.03m, clear of drawer spawn at (+0.41, 1.04, -0.36))
	_add_visual_box(holder, Vector3(0.46, 0.018, 0.32), Vector3(-0.48, 1.03, -0.14), m_metal)
	_add_visual_box(holder, Vector3(0.46, 0.018, 0.32), Vector3(-0.42, 1.03, 0.18), m_metal)
	_add_visual_box(holder, Vector3(0.42, 0.018, 0.30), Vector3(0.44, 1.03, 0.18), m_metal)
	for mp in [Vector3(-0.22, 1.08, -0.14), Vector3(-0.18, 1.08, 0.20), Vector3(0.66, 1.08, 0.18)]:
		var mug := MeshInstance3D.new()
		var mcm := CylinderMesh.new()
		mcm.top_radius = 0.042
		mcm.bottom_radius = 0.038
		mcm.height = 0.095
		mcm.radial_segments = 8
		mug.mesh = mcm
		mug.position = mp
		mug.material_override = m_cer
		mug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mug)
	var btl := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 0.018
	bcm.bottom_radius = 0.04
	bcm.height = 0.24
	bcm.radial_segments = 8
	btl.mesh = bcm
	btl.position = Vector3(0.06, 1.14, 0.04)
	btl.material_override = m_amber
	btl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(btl)

	# 3 institutional Soviet wooden-slat canteen chairs tucked cleanly around table
	# (drawer side (+0.41, -0.42) and both table ends remain completely open for looting & under-table hiding!)
	var chair_specs := [
		[Vector3(-0.48, 0.0, -0.78), PI],
		[Vector3(-0.48, 0.0,  0.78), 0.0],
		[Vector3( 0.44, 0.0,  0.78), 0.0],
	]
	for cs in chair_specs:
		var world_cpos := table_pos + (cs[0] as Vector3).rotated(Vector3.UP, yaw)
		_place_prop(parent, "briefing_seat", world_cpos, yaw + float(cs[1]), Vector3(0.44, 0.90, 0.46))


static func _add_surgical_lamp_rig(parent: Node3D, pos: Vector3) -> void:
	# Overhead articulated surgical shadowless lamp dome centered directly above operating / autopsy gurney
	var holder := Node3D.new()
	holder.position = Vector3(pos.x, WALL_H, pos.z)
	parent.add_child(holder)

	var m_metal := AssetLibrary.get_world_material("metal")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_em := AssetLibrary.get_world_material("emissive_cyan")

	_add_visual_box(holder, Vector3(0.28, 0.10, 0.28), Vector3(0.0, -0.05, 0.0), m_trim)
	_add_visual_box(holder, Vector3(0.06, 0.92, 0.06), Vector3(0.0, -0.48, 0.0), m_metal)

	var dome := MeshInstance3D.new()
	var dcm := CylinderMesh.new()
	dcm.top_radius = 0.24
	dcm.bottom_radius = 0.44
	dcm.height = 0.18
	dcm.radial_segments = 14
	dome.mesh = dcm
	dome.position = Vector3(0.0, -1.02, 0.0)
	dome.material_override = m_metal
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(dome)

	var lens := MeshInstance3D.new()
	var lcm := CylinderMesh.new()
	lcm.top_radius = 0.34
	lcm.bottom_radius = 0.34
	lcm.height = 0.02
	lcm.radial_segments = 12
	lens.mesh = lcm
	lens.position = Vector3(0.0, -1.12, 0.0)
	lens.material_override = m_em
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(lens)


static func _add_decon_shower_stall(parent: Node3D, pos: Vector3, yaw: float) -> void:
	# Industrial decontamination shower column, overhead nozzle, valve wheel & wooden duckboard
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_copper := AssetLibrary.get_world_material("copper_coil")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_wood := AssetLibrary.get_world_material("wood")
	var m_red := AssetLibrary.get_world_material("emissive_red")

	_add_collider_box(holder, Vector3(.16,2.65,.15), Vector3(0,1.32,-.35))
	# Vertical riser pipe + overhead arm + wide shower cone head
	var pipe := MeshInstance3D.new()
	var pcm := CylinderMesh.new()
	pcm.top_radius = 0.032
	pcm.bottom_radius = 0.032
	pcm.height = 2.65
	pcm.radial_segments = 8
	pipe.mesh = pcm
	pipe.position = Vector3(0.0, 1.32, -0.35)
	pipe.material_override = m_copper
	pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(pipe)
	_add_visual_box(holder, Vector3(0.05, 0.05, 0.45), Vector3(0.0, 2.58, -0.15), m_copper)
	var head := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.04
	hcm.bottom_radius = 0.16
	hcm.height = 0.14
	hcm.radial_segments = 10
	head.mesh = hcm
	head.position = Vector3(0.0, 2.48, 0.05)
	head.material_override = m_metal
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(head)
	# Shutoff valve + slatted floor duckboard
	_add_visual_box(holder, Vector3(0.18, 0.18, 0.04), Vector3(0.0, 1.25, -0.28), m_red)
	for s_i in range(-2, 3):
		_add_visual_box(holder, Vector3(0.82, 0.025, 0.10), Vector3(0.0, 0.015, float(s_i) * 0.16), m_wood)


static func _add_wall_chalkboard(parent: Node3D, pos: Vector3, yaw: float, size: Vector2 = Vector2(2.1, 1.15)) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_wood := AssetLibrary.get_world_material("wood")
	var m_cb := AssetLibrary.get_world_material("chalkboard")
	_add_visual_box(holder, Vector3(size.x + 0.12, size.y + 0.12, 0.04), Vector3(0.0, 0.0, 0.02), m_wood)
	_add_visual_box(holder, Vector3(size.x + 0.14, 0.05, 0.10), Vector3(0.0, -size.y * 0.5 - 0.05, 0.05), m_wood)
	var board := MeshInstance3D.new()
	var bqm := QuadMesh.new()
	bqm.size = size
	board.mesh = bqm
	board.position = Vector3(0.0, 0.0, 0.046)
	board.material_override = m_cb
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.visibility_range_end = 24.0
	holder.add_child(board)


static func _add_supply_crate_stack(parent: Node3D, pos: Vector3, yaw: float, add_collider: bool = true) -> void:
	# Stacked weathered Soviet military/hazmat supply crates with steel bands & folded tarp
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)

	var m_crate := AssetLibrary.get_world_material("crate_wood")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_fabric := AssetLibrary.get_world_material("fabric_olive")

	_add_visual_box(holder, Vector3(0.95, 0.68, 0.72), Vector3(-0.18, 0.34, 0.0), m_crate)
	_add_visual_box(holder, Vector3(0.97, 0.06, 0.74), Vector3(-0.18, 0.06, 0.0), m_trim)
	_add_visual_box(holder, Vector3(0.97, 0.06, 0.74), Vector3(-0.18, 0.62, 0.0), m_trim)

	var c2 := _add_visual_box(holder, Vector3(0.68, 0.54, 0.58), Vector3(0.56, 0.27, 0.08), m_crate)
	c2.rotation.y = 0.22
	var top_c := _add_visual_box(holder, Vector3(0.64, 0.48, 0.54), Vector3(-0.10, 0.92, -0.02), m_crate)
	top_c.rotation.y = -0.16
	_add_visual_box(holder, Vector3(0.54, 0.07, 0.44), Vector3(0.56, 0.57, 0.08), m_fabric)

	if add_collider:
		_add_collider_box(holder, Vector3(1.56, 1.18, 0.82), Vector3(0.14, 0.59, 0.04))


# ===========================================================================
# LIVE 3D MAIN MENU HORROR DIORAMA
# ===========================================================================
static func build_menu_diorama(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "MenuDiorama"
	parent.add_child(root)

	var we := WorldEnvironment.new()
	we.environment = make_horror_environment(0.068)
	we.environment.fog_density = 0.054
	root.add_child(we)

	var m_floor := AssetLibrary.get_world_material("floor")
	var m_ceil := AssetLibrary.get_world_material("ceiling")
	var m_teal := AssetLibrary.get_world_material("wall_lower_teal")
	var m_ind := AssetLibrary.get_world_material("wall_industrial")
	var m_red_em := AssetLibrary.get_world_material("emissive_red")

	_add_static_box(root, Vector3(5.6, 0.3, 17.6), Vector3(0, -0.15, -2.0), m_floor)
	_add_static_box(root, Vector3(5.6, 0.3, 17.6), Vector3(0, WALL_H + 0.15, -2.0), m_ceil)

	# FNAF 3 x НИИ-07 Grimy Tiled Corridor Walls with Checkerboard Dado Strip
	var dummy_segs: Array[Dictionary] = []
	_add_solid_wall(root, Vector2(-2.7, 6.2), Vector2(-2.7, -10.2), m_teal, dummy_segs)
	_add_solid_wall(root, Vector2(2.7, -10.2), Vector2(2.7, 6.2), m_teal, dummy_segs)
	_add_solid_wall(root, Vector2(-2.7, -10.2), Vector2(2.7, -10.2), m_ind, dummy_segs)

	# Overhead concrete ribs, exposed utility pipe runs, ribbed curved vent duct & glinting crisscrossing cables
	for rz in [-8.6, -6.0, -3.4, -0.8, 1.8]:
		_add_ceiling_rib(root, Vector3(0.0, 0.0, rz), Vector3(5.2, 0.24, 0.32))
	_add_ceiling_pipe_run(root, Vector3(-1.85, 3.36, 4.5), Vector3(-1.85, 3.36, -10.0), 0.055)
	_add_ceiling_pipe_run(root, Vector3(-1.62, 3.40, 4.5), Vector3(-1.62, 3.40, -10.0), 0.042)
	_add_ceiling_pipe_run(root, Vector3(1.85, 3.38, 4.5), Vector3(1.85, 3.38, -10.0), 0.050)
	# Iconic FNAF 3 Ref 3 ribbed exhaust duct elbow framing upper-right corridor ceiling
	_add_ribbed_vent_duct(root, Vector3(2.42, 3.34, -0.55), 0.0)
	_add_ribbed_vent_duct(root, Vector3(2.42, 3.34, -5.60), 0.0)
	# Crisscrossing overhead metallic cables catching corridor specular glints (Ref 2)
	_add_hanging_cable_web(root, Vector3(-2.45, 3.22, 0.90), Vector3(2.45, 3.12, -1.65), 0.30, 3)
	_add_hanging_cable_web(root, Vector3(2.45, 3.24, 0.55), Vector3(-2.45, 3.06, -2.85), 0.36, 2)
	_add_hanging_cable_web(root, Vector3(-2.45, 3.18, -3.60), Vector3(2.45, 3.14, -6.40), 0.32, 2)

	# Wet reflective puddles along checkerboard corridor floor (Ref 3), hazard apron, blood drag & protocol papers
	_add_floor_patch(root, Vector3(0.0, 0.0, -8.85), Vector2(3.4, 1.15), 0.0, "hazard", 0.009)
	_add_floor_patch(root, Vector3(0.45, 0.0, -0.35), Vector2(2.35, 1.85), 0.28, "wet_puddle", 0.007)
	_add_floor_patch(root, Vector3(-0.35, 0.0, -2.55), Vector2(2.60, 2.15), -0.42, "wet_puddle", 0.007)
	_add_floor_patch(root, Vector3(0.70, 0.0, -4.60), Vector2(2.20, 1.75), 0.65, "wet_puddle", 0.007)
	_add_floor_patch(root, Vector3(0.15, 0.0, -7.05), Vector2(2.40, 1.90), -0.18, "wet_puddle", 0.007)
	_add_floor_patch(root, Vector3(0.85, 0.0, -2.1), Vector2(0.55, 1.45), 0.14, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(0.62, 0.0, -3.9), Vector2(0.42, 1.85), -0.10, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(0.25, 0.0, -5.8), Vector2(0.36, 1.30), 0.08, "blood_stain", 0.010)

	var menu_rng := RandomNumberGenerator.new()
	menu_rng.seed = 30703
	_add_scattered_papers(root, Vector3(0.20, 0.0, -1.10), menu_rng, 4)
	_add_scattered_papers(root, Vector3(-0.45, 0.0, -3.50), menu_rng, 3)

	# Aged НИИ-07 scientific posters & wall vent grates with grime streaks
	_add_wall_poster(root, Vector3(2.49, 2.24, -0.65), -PI * 0.5, "poster_biohazard", Vector2(0.76, 1.02), 0.03)
	_add_wall_poster(root, Vector3(2.49, 2.16, -3.95), -PI * 0.5, "poster_acoustic", Vector2(0.74, 0.98), -0.04)
	_add_wall_poster(root, Vector3(-2.49, 2.22, -2.15), PI * 0.5, "poster_vent_map", Vector2(0.74, 0.98), -0.03)
	_add_wall_poster(root, Vector3(-2.49, 2.18, -4.65), PI * 0.5, "poster_protocol", Vector2(0.70, 0.94), 0.04)
	_add_wall_vent_grate(root, Vector3(2.49, 2.94, -2.25), -PI * 0.5, true)
	_add_wall_vent_grate(root, Vector3(-2.49, 2.92, -3.60), PI * 0.5, true)
	_add_dual_door_spotlights(root, Vector3(-1.35, 3.12, -8.85), 0.0)

	# Stencilled Cyrillic signage on right wall & airlock bulkhead
	_add_wall_sign(root, Vector3(2.51, 2.02, -2.25), -PI * 0.5, "КАРАНТИН", COL_PAPER, 40, Vector2(1.70, 0.30))
	_add_wall_sign(root, Vector3(2.51, 1.66, -2.25), -PI * 0.5, "СЕКТОР И-07 · БИОИЗОЛЯТОР", COL_SODIUM, 24, Vector2(1.70, 0.20))
	_add_wall_sign(root, Vector3(0.0, 2.98, -10.01), 0.0, "СЕВЕРНЫЙ ШЛЮЗ · ВЫХОД", COL_SIGNAL, 36, Vector2(2.15, 0.28))

	# Airlock emergency beacons
	_add_visual_box(root, Vector3(0.18, 0.12, 0.12), Vector3(-1.55, 2.75, -9.96), m_red_em)
	_add_visual_box(root, Vector3(0.18, 0.12, 0.12), Vector3(1.55, 2.75, -9.96), m_red_em)

	# Props staged for depth without cluttering bottom-right corner
	_place_prop(root, "exit_airlock", Vector3(0.0, 0.0, -9.9), PI)
	_place_prop(root, "locker_metal", Vector3(-2.12, 0.0, -3.5), -PI * 0.5)
	_place_prop(root, "prop_shelving_rack", Vector3(2.15, 0.0, -6.4), PI * 0.5)
	_place_prop(root, "prop_gurney", Vector3(-1.62, 0.0, -1.5), 0.22)
	_place_prop(root, "prop_iv_drip", Vector3(-2.12, 0.0, -0.6), 0.40)
	_place_prop(root, "prop_medical_curtain", Vector3(-1.80, 0.0, -5.5), 0.32)
	_place_prop(root, "prop_pipes", Vector3(-2.46, 0.0, -7.2), -PI * 0.5)
	_place_prop(root, "prop_pipes", Vector3(2.46, 0.0, -4.4), PI * 0.5)
	_place_prop(root, "prop_barrel", Vector3(2.08, 0.0, -8.3), 0.45)
	_place_prop(root, "prop_wheelchair", Vector3(-1.32, 0.0, -7.2), 0.62)

	# Listener-07 framed in the unobstructed right-third of the viewport (clear of Difficulty card!)
	var stalker := AssetLibrary.instantiate_model("monster_stalker")
	stalker.position = Vector3(0.57, 0.0, 0.44)
	stalker.scale = Vector3.ONE * MonsterDirector.MODEL_SCALE
	stalker.rotation.y = PI - 0.18
	MonsterDirector.apply_fnaf_monster_look(stalker)
	root.add_child(stalker)
	var anim := AssetLibrary.find_animation_player(stalker)
	if anim != null:
		for aname in anim.get_animation_list():
			if aname.to_lower().contains("idle"):
				var a := anim.get_animation(aname)
				if a != null:
					a.loop_mode = Animation.LOOP_LINEAR
				anim.play(aname)
				break

	# Dramatic FNAF 3 sickly olive-green fluorescent corridor + wet floor specular + crimson airlock depth
	var flicker_lights: Array[Dictionary] = []
	_add_ceiling_lamp(root, Vector3(0.45, 0.0, -0.35), Color(0.68, 0.86, 0.38), 1.65, 9.6, false, flicker_lights, true, false)
	_add_ceiling_lamp(root, Vector3(0.95, 0.0, -4.45), Color(0.46, 0.78, 0.52), 1.25, 8.2, false, flicker_lights, true, false)
	_add_ceiling_lamp(root, Vector3(0.0, 0.0, -8.55), Color(0.95, 0.16, 0.12), 2.10, 10.5, true, flicker_lights, true, false)

	# A cold light from the camera side and a red service lamp behind the mask.
	var key := OmniLight3D.new()
	key.position = Vector3(-0.22, 2.34, 1.74)
	key.light_color = Color(0.69, 0.86, 0.76)
	key.light_energy = 1.58
	key.omni_range = 2.65
	root.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(1.22, 1.92, 0.81)
	rim.light_color = Color(1.0, 0.105, 0.032)
	rim.light_energy = 2.7
	rim.omni_range = 2.2
	root.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.far = 30.0
	cam.position = Vector3(-0.15, 1.84, 2.48)
	cam.look_at_from_position(cam.position, Vector3(-0.04, 1.92, 0.4), Vector3.UP)
	root.add_child(cam)
	cam.make_current()

	_bake_static_boxes(root, 24.0)

	return {
		"root": root,
		"camera": cam,
		"stalker": stalker,
		"rim": rim,
		"flicker_lights": flicker_lights
	}


# ===========================================================================
# MASSIVE 64m x 56m (3,584 m²) 14-ROOM ARCHITECTURAL THEMATIC FURNISHING
# Every single room is furnished as a single coherent Soviet NII-07 space
# aligned flush to interior walls, respecting every doorway, vent, nav node,
# locker, searchable cabinet family, hiding desk, and starter supply surface.
# ===========================================================================
static func _furnish_all_14_sectors_thematically(root: Node3D, rng: RandomNumberGenerator) -> void:
	var m_wood := AssetLibrary.get_world_material("wood")
	var m_metal := AssetLibrary.get_world_material("metal")
	var m_trim := AssetLibrary.get_world_material("trim_dark")
	var m_fab := AssetLibrary.get_world_material("fabric_olive")
	var m_red := AssetLibrary.get_world_material("emissive_red")
	var m_paper := AssetLibrary.get_world_material("lab_paper")

	# =========================================================================
	# 1. Б-04 · ПАЛАТА ПРОБУЖДЕНИЯ (Awakening Ward)
	# Bounds: X -31.82..-18.18 | Z 16.18..27.82 | Door (-24.72,16) | Vent (-18,22.6)
	# Fixed: loc_ward (-31.2,23.8), cab_ward med_cart (-31.22,19.3), spawns (-26.5..-23.5, 20..22.5)
	# =========================================================================
	# Three aligned Soviet recovery beds along South wall separated by privacy curtains
	_place_prop(root, "prop_ward_bed", Vector3(-28.4, 0.0, 26.55), 0.0, Vector3(0.94, 0.92, 2.02))
	_place_prop(root, "prop_ward_bed", Vector3(-24.7, 0.0, 26.55), 0.0, Vector3(0.94, 0.92, 2.02))
	_place_prop(root, "prop_ward_bed", Vector3(-20.9, 0.0, 26.55), 0.0, Vector3(0.94, 0.92, 2.02))
	_place_prop(root, "prop_medical_curtain", Vector3(-26.45, 0.0, 26.55), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	_place_prop(root, "prop_medical_curtain", Vector3(-22.65, 0.0, 26.55), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	# Bedside steel nightstands flush against South wall (top y = 0.72; East two hold starter pickups!)
	_add_static_box(root, Vector3(0.56, 0.72, 0.56), Vector3(-29.55, 0.36, 27.32), m_metal)
	_add_crt_monitor_bank(root, Vector3(-29.55, 0.72, 27.32), PI, 1, "crt_screen_radar")
	_add_static_box(root, Vector3(0.56, 0.72, 0.56), Vector3(-23.65, 0.36, 27.32), m_metal)
	_add_static_box(root, Vector3(0.56, 0.72, 0.56), Vector3(-19.85, 0.36, 27.32), m_metal)
	# IV drip stands cleanly tucked on the left side of Beds 1 & 2 (zero overlap with nightstands)
	_place_prop(root, "prop_iv_drip", Vector3(-27.45, 0.0, 27.18), 0.2, Vector3(0.24, 1.70, 0.24))
	_place_prop(root, "prop_iv_drip", Vector3(-25.62, 0.0, 27.18), -0.3, Vector3(0.24, 1.70, 0.24))
	# NW sanitary washbasin + pipe riser & clean linen shelving rack flanking North door
	_place_prop(root, "prop_washbasin", Vector3(-31.54, 0.0, 17.5), -PI * 0.5, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_pipes", Vector3(-31.65, 0.0, 16.65), -PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_place_prop(root, "prop_shelving_rack", Vector3(-28.6, 0.0, 16.62), 0.0, Vector3(1.85, 2.20, 0.64))
	# NE Orderly / Nurse duty desk (top y = 0.78; holds fan on left, starter supplies on right) + chair
	_add_static_box(root, Vector3(1.90, 0.06, 0.80), Vector3(-20.4, 0.75, 17.15), m_wood)
	for lx in [-0.86, 0.86]:
		for lz in [-0.34, 0.34]:
			_add_static_box(root, Vector3(0.06, 0.72, 0.06), Vector3(-20.4 + lx, 0.36, 17.15 + lz), m_metal)
	_add_desk_fan_and_bin(root, Vector3(-21.02, 0.78, 17.15), 0.0, Vector3(-0.72, 0.0, 0.15))
	_place_prop(root, "briefing_seat", Vector3(-20.4, 0.0, 17.95), 0.0, Vector3(0.44, 0.90, 0.46))
	# Patient chart chalkboard on East wall south of vent
	_add_wall_chalkboard(root, Vector3(-18.22, 2.08, 25.4), -PI * 0.5, Vector2(1.9, 1.05))
	_add_scattered_papers(root, Vector3(-24.7, 0.0, 24.4), rng, 4)

	# =========================================================================
	# 2. Б-05 · СТОЛОВАЯ ПЕРСОНАЛА (Staff Canteen)
	# Bounds: X -17.82..-4.18 | Z 16.18..27.82 | Doors (-11,16), (-4,22) | Vent (-18,22.6)
	# Fixed: desk_0 (-14.2,19.2), desk_1 (-7.4,19.2), cab_canteen (-4.95,27.22), pa_canteen (-13.6,27.68)
	# =========================================================================
	# Authentic Soviet cafeteria stainless serving line along South wall
	_place_prop(root, "prop_canteen_counter", Vector3(-11.0, 0.0, 27.18), 0.0, Vector3(3.42, 1.50, 0.94))
	_add_wall_chalkboard(root, Vector3(-11.0, 2.26, 27.78), PI, Vector2(2.4, 1.02))
	# Pantry shelving racks flanking the kitchen line (clean gap at X=-13.6 for pa_canteen!)
	_place_prop(root, "prop_shelving_rack", Vector3(-15.7, 0.0, 27.26), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(-6.7, 0.0, 27.26), 0.0, Vector3(1.85, 2.20, 0.64))
	# Aligned dining table place-settings & Soviet canteen chairs on desk_0 and desk_1
	_add_canteen_table_clutter(root, Vector3(-14.2, 0.0, 19.2), 0.0)
	_add_canteen_table_clutter(root, Vector3(-7.4, 0.0, 19.2), 0.0)
	# Entry hand-washing sink on North wall left of door (classic Soviet canteen layout)
	_place_prop(root, "prop_washbasin", Vector3(-15.6, 0.0, 16.45), PI, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_pipes", Vector3(-16.6, 0.0, 16.32), PI, Vector3(0.42, 2.80, 0.24))
	# Dish return / tray side cart neatly tucked in NE corner (clear of North & East doors)
	_add_static_box(root, Vector3(1.20, 0.84, 0.64), Vector3(-5.4, 0.42, 16.72), m_metal)
	_add_visual_box(root, Vector3(0.46, 0.02, 0.34), Vector3(-5.65, 0.86, 16.72), m_trim)
	_add_visual_box(root, Vector3(0.46, 0.02, 0.34), Vector3(-5.10, 0.86, 16.72), m_trim)
	_add_scattered_papers(root, Vector3(-11.0, 0.0, 24.4), rng, 3)

	# =========================================================================
	# 3. П-01 · ПРИЁМНЫЙ ОТСЕК (South Triage & Reception)
	# Bounds: X -3.82..13.82 | Z 16.18..27.82 | Doors (5,16), (-4,22), (14,22)
	# Fixed: loc_triage (13.2,26.4), cab_triage records_bin (0.4,27.22)
	# =========================================================================
	# WEST ZONE: Patient Intake & Security Reception Counter facing North entrance
	_place_prop(root, "prop_reception_desk", Vector3(1.2, 0.0, 24.8), 0.0, Vector3(2.42, 1.15, 0.86))
	_place_prop(root, "prop_computer_terminal", Vector3(-0.95, 0.0, 24.85), 0.0, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "briefing_seat", Vector3(1.2, 0.0, 25.68), 0.0, Vector3(0.44, 0.90, 0.46))
	_place_prop(root, "briefing_seat", Vector3(-0.95, 0.0, 25.68), 0.0, Vector3(0.44, 0.90, 0.46))
	# Patient record filing tower row along South wall behind reception (drawers facing -Z North!)
	for fx in [-2.9, -2.15, -1.4]:
		_place_prop(root, "prop_filing_tall", Vector3(fx, 0.0, 27.42), 0.0, Vector3(0.58, 1.72, 0.70))
	# Institutional wooden waiting benches flush against North wall flanking North door
	for bx in [-1.5, 1.2, 9.6]:
		_add_static_box(root, Vector3(2.1, 0.48, 0.54), Vector3(bx, 0.24, 16.54), m_wood)
		_add_visual_box(root, Vector3(2.1, 0.52, 0.08), Vector3(bx, 0.72, 16.28), m_wood)
	# EAST ZONE: Screened Emergency Triage Examination Alcove
	_place_prop(root, "prop_medical_curtain", Vector3(7.2, 0.0, 25.9), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	_place_prop(root, "prop_medical_curtain", Vector3(9.4, 0.0, 23.8), 0.0, Vector3(1.66, 1.84, 0.24))
	_place_prop(root, "prop_gurney", Vector3(9.7, 0.0, 26.25), PI * 0.5, Vector3(0.88, 0.95, 1.95))
	_place_prop(root, "prop_iv_drip", Vector3(11.1, 0.0, 26.85), 0.0, Vector3(0.24, 1.70, 0.24))
	_add_static_box(root, Vector3(0.68, 0.78, 0.58), Vector3(8.2, 0.39, 27.32), m_metal)
	_add_crt_monitor_bank(root, Vector3(8.2, 0.78, 27.32), PI, 1, "crt_screen_radar")
	# Triage washbasin on East wall north of East door
	_place_prop(root, "prop_washbasin", Vector3(13.54, 0.0, 18.2), PI * 0.5, Vector3(0.78, 1.40, 0.50))
	_add_wall_chalkboard(root, Vector3(4.0, 2.14, 27.78), PI, Vector2(2.3, 1.10))
	_add_wall_poster(root, Vector3(11.6, 2.16, 27.78), PI, "poster_biohazard", Vector2(0.76, 1.00), 0.01)
	_add_scattered_papers(root, Vector3(1.2, 0.0, 23.4), rng, 4)

	# =========================================================================
	# 4. С-04 · СКЛАД ХИМЗАЩИТЫ (Hazmat & Tool Warehouse)
	# Bounds: X 14.18..31.82 | Z 16.18..27.82 | Doors (23,16), (14,22)
	# Fixed: desk_2 (24.2,26.4), loc_warehouse (31.2,22.0), cab_ware_1 (31.22,25.8), cab_ware_2 (15.6,27.22)
	# =========================================================================
	# Structured West warehouse storage aisles (clean cover & sightlines, clear of Z=22 traffic lane!)
	_place_prop(root, "prop_shelving_rack", Vector3(17.6, 0.0, 18.8), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(19.9, 0.0, 18.8), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(17.6, 0.0, 24.8), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(19.9, 0.0, 24.8), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(28.2, 0.0, 27.26), 0.0, Vector3(1.85, 2.20, 0.64))
	# NE Chemical Drum Pallet Containment Bay with floor hazard boundary
	_add_floor_patch(root, Vector3(28.5, 0.0, 18.2), Vector2(5.4, 2.8), 0.0, "hazard", 0.008)
	_place_prop(root, "prop_pallet_drums", Vector3(27.1, 0.0, 18.2), 0.0, Vector3(1.42, 1.10, 1.05))
	_place_prop(root, "prop_pallet_drums", Vector3(29.9, 0.0, 18.2), 0.14, Vector3(1.42, 1.10, 1.05))
	# Supply crate stacks in NW & East corners (authentic warehouse freight!)
	_add_supply_crate_stack(root, Vector3(15.7, 0.0, 16.9), 0.05, true)
	_add_supply_crate_stack(root, Vector3(27.8, 0.0, 23.8), -0.10, true)
	_add_spare_parts_crate(root, Vector3(21.6, 0.0, 27.20), 0.0)
	# Tool inspection workbench desk_2 (24.2, 26.4, yaw=0): fan on left, clipboard center (right-front drawer loot clear!)
	_add_desk_fan_and_bin(root, Vector3(23.62, 1.02, 26.52), PI, Vector3(-0.78, 0.0, -0.15))
	_add_visual_box(root, Vector3(0.32, 0.02, 0.24), Vector3(24.15, 1.03, 26.55), m_paper)
	_place_prop(root, "prop_pipes", Vector3(31.65, 0.0, 24.0), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_add_wall_poster(root, Vector3(31.78, 2.16, 20.2), -PI * 0.5, "poster_protocol", Vector2(0.76, 1.00), -0.01)

	# =========================================================================
	# 5. Х-01 · ОПЕРАЦИОННАЯ · ИЗОЛЯТОР (Operating Theater & Holding Cage)
	# Bounds: X -31.82..-18.18 | Z 2.18..15.82 | Doors (-24.72,2), (-18,9)
	# Fixed: Holding Cage (-30.35,11.8), desk_3 (-28.4,5.2), cab_surgery (-31.22,7.6)
	# =========================================================================
	# Main stainless surgical table centered directly under overhead surgical lamp
	_place_prop(root, "prop_autopsy_table", Vector3(-23.0, 0.0, 11.8), 0.0, Vector3(0.92, 1.05, 2.10))
	_add_surgical_lamp_rig(root, Vector3(-23.0, 0.0, 11.8))
	_place_prop(root, "prop_iv_drip", Vector3(-21.95, 0.0, 12.6), 0.0, Vector3(0.24, 1.70, 0.24))
	_place_prop(root, "prop_iv_drip", Vector3(-24.05, 0.0, 10.9), 0.4, Vector3(0.24, 1.70, 0.24))
	# South wall surgical monitoring & sterile prep stations
	_add_static_box(root, Vector3(1.45, 0.94, 0.68), Vector3(-25.8, 0.47, 15.38), m_metal)
	_add_crt_monitor_bank(root, Vector3(-25.8, 0.94, 15.38), PI, 2, "crt_screen_radar")
	_place_prop(root, "prop_lab_bench", Vector3(-21.2, 0.0, 15.22), 0.0, Vector3(2.16, 0.92, 0.82))
	# North surgical scrub-in sinks & sterile prep alcove (screened cleanly from theater!)
	_place_prop(root, "prop_washbasin", Vector3(-29.9, 0.0, 2.45), PI, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_washbasin", Vector3(-28.4, 0.0, 2.45), PI, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_medical_curtain", Vector3(-21.4, 0.0, 5.8), 0.0, Vector3(1.66, 1.84, 0.24))
	_place_prop(root, "prop_shelving_rack", Vector3(-20.4, 0.0, 2.68), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_wall_poster(root, Vector3(-21.6, 2.16, 15.78), PI, "poster_biohazard", Vector2(0.74, 0.98), 0.01)

	# =========================================================================
	# 6. М-02 · ПАТОЛОГОАНАТОМИЯ (Autopsy Morgue)
	# Bounds: X -31.82..-18.18 | Z -15.82..1.82 | Doors (-24.72,2), (-18,-7) | Vent (-25,-16)
	# Fixed: pa_morgue (-31.68,-1.6), loc_morgue (-31.2,-10.8), cab_morgue (-31.22,-13.6)
	# =========================================================================
	# Stainless 3x3 refrigerated body vault on West wall (clear of pa_morgue at -1.6 & loc_morgue at -10.8!)
	_add_morgue_cold_wall(root, Vector3(-31.38, 0.0, -5.8), PI * 0.5, 3, 3)
	# Twin aligned stainless forensic autopsy tables with body bags & overhead surgical lamps
	_place_prop(root, "prop_autopsy_table", Vector3(-26.8, 0.0, -3.2), PI * 0.5, Vector3(0.92, 1.05, 2.10))
	_place_prop(root, "prop_corpse_bag", Vector3(-26.8, 0.87, -3.2), PI * 0.5, Vector3.ZERO)
	_add_surgical_lamp_rig(root, Vector3(-26.8, 0.0, -3.2))
	_place_prop(root, "prop_autopsy_table", Vector3(-26.8, 0.0, -8.8), PI * 0.5, Vector3(0.92, 1.05, 2.10))
	_place_prop(root, "prop_corpse_bag", Vector3(-26.8, 0.87, -8.8), PI * 0.5, Vector3.ZERO)
	_add_surgical_lamp_rig(root, Vector3(-26.8, 0.0, -8.8))
	# SE forensic specimen bench with glassware + diagnostic CRT; East scrub sink & specimen counter
	_place_prop(root, "prop_lab_bench", Vector3(-20.8, 0.0, 1.22), 0.0, Vector3(2.16, 0.92, 0.82))
	_add_lab_glassware_cluster(root, Vector3(-20.25, 0.92, 1.22), PI)
	_add_crt_monitor_bank(root, Vector3(-21.35, 0.92, 1.22), PI, 1, "crt_screen_radar")
	_place_prop(root, "prop_washbasin", Vector3(-18.46, 0.0, -11.0), PI * 0.5, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_lab_bench", Vector3(-18.62, 0.0, -13.6), PI * 0.5, Vector3(2.16, 0.92, 0.82))
	_add_lab_glassware_cluster(root, Vector3(-18.62, 0.92, -13.1), -PI * 0.5)
	# NW formalin & forensic sample shelving (clear of cab_morgue & North vent!)
	_place_prop(root, "prop_shelving_rack", Vector3(-28.4, 0.0, -15.26), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_wall_poster(root, Vector3(-21.5, 2.16, -15.78), 0.0, "poster_protocol", Vector2(0.74, 0.98), -0.01)

	# =========================================================================
	# 7. К-03 · КРИОАРХИВ (Cryo-Archive & Cold Data Vault)
	# Bounds: X -31.82..-12.18 | Z -27.82..-16.18 | Doors (-15,-16), (-12,-22) | Vent (-25,-16)
	# Fixed: desk_4 (-21.8,-21.8), loc_cryo (-27.4,-27.2), cab_cryo (-21.0,-16.75)
	# =========================================================================
	# Row of 3 glowing Soviet Cryogenic Specimen Pods along West wall
	_place_prop(root, "prop_cryo_pod", Vector3(-30.6, 0.0, -18.6), -PI * 0.5, Vector3(1.06, 2.40, 1.06))
	_place_prop(root, "prop_cryo_pod", Vector3(-30.6, 0.0, -21.6), -PI * 0.5, Vector3(1.06, 2.40, 1.06))
	_place_prop(root, "prop_cryo_pod", Vector3(-30.6, 0.0, -24.6), -PI * 0.5, Vector3(1.06, 2.40, 1.06))
	var cryo_glow_l := OmniLight3D.new()
	cryo_glow_l.position = Vector3(-29.2, 1.45, -21.6)
	cryo_glow_l.light_color = Color(0.28, 0.84, 0.82)
	cryo_glow_l.light_energy = 0.85
	cryo_glow_l.omni_range = 6.2
	cryo_glow_l.shadow_enabled = false
	cryo_glow_l.distance_fade_enabled = true
	cryo_glow_l.distance_fade_begin = 16.0
	cryo_glow_l.distance_fade_length = 5.0
	root.add_child(cryo_glow_l)
	# Cryo-telemetry monitoring desks facing West toward the Cryo-Pods + operator chairs
	_place_prop(root, "prop_computer_terminal", Vector3(-27.2, 0.0, -20.1), PI * 0.5, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "prop_computer_terminal", Vector3(-27.2, 0.0, -23.1), PI * 0.5, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "briefing_seat", Vector3(-26.35, 0.0, -20.1), PI * 0.5, Vector3(0.44, 0.90, 0.46))
	_place_prop(root, "briefing_seat", Vector3(-26.35, 0.0, -23.1), PI * 0.5, Vector3(0.44, 0.90, 0.46))
	# North Wall Mainframe Tape Servers & Classified Filing Cabinets (ALL drawers facing +Z South!)
	_add_server_rack_bank(root, Vector3(-24.2, 0.0, -27.42), 0.0, 3)
	for fx in [-21.2, -20.4, -19.6, -18.8]:
		_place_prop(root, "prop_filing_tall", Vector3(fx, 0.0, -27.40), PI, Vector3(0.58, 1.72, 0.70))
	_add_server_rack_bank(root, Vector3(-15.6, 0.0, -27.42), 0.0, 2)
	# Archivist Analysis Desk desk_4 (-21.8, -21.8, yaw=PI): CRT monitors right, fan left-back (drawer loot (-22.21, -21.44) open!)
	_add_crt_monitor_bank(root, Vector3(-21.42, 1.02, -21.94), 0.0, 2, "crt_screen_green")
	_add_desk_fan_and_bin(root, Vector3(-22.36, 1.02, -22.02), 0.0, Vector3(-0.75, 0.0, 0.18))
	_place_prop(root, "briefing_seat", Vector3(-21.38, 0.0, -20.96), 0.0, Vector3(0.44, 0.90, 0.46))
	# Cold-archive shelving on SW & NE walls (clear of doors & vent)
	_place_prop(root, "prop_shelving_rack", Vector3(-28.4, 0.0, -16.66), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(-12.68, 0.0, -25.4), PI * 0.5, Vector3(1.85, 2.20, 0.64))
	_add_scattered_papers(root, Vector3(-21.8, 0.0, -20.2), rng, 4)

	# =========================================================================
	# 8. Ш-00 · СЕВЕРНЫЙ ШЛЮЗ (Main Evacuation Airlock Bay)
	# Bounds: X -11.82..11.82 | Z -27.82..-16.18 | Doors (±6,-16), (±12,-22)
	# Fixed: exit_airlock (0,-27.65), loc_airlock (-10.2,-27.2), cab_airlock (10.2,-27.22)
	# =========================================================================
	# Symmetrical Airlock Telemetry Control Consoles & High-Voltage Lock Switchgear flanking Blast Gate
	_add_static_box(root, Vector3(1.65, 0.94, 0.74), Vector3(-4.4, 0.47, -27.36), m_trim)
	_add_crt_monitor_bank(root, Vector3(-4.4, 0.94, -27.36), 0.0, 2, "crt_screen_green")
	_place_prop(root, "briefing_seat", Vector3(-4.4, 0.0, -26.48), 0.0, Vector3(0.44, 0.90, 0.46))
	_add_static_box(root, Vector3(1.65, 0.94, 0.74), Vector3(4.4, 0.47, -27.36), m_trim)
	_add_crt_monitor_bank(root, Vector3(4.4, 0.94, -27.36), 0.0, 2, "crt_screen_radar")
	_place_prop(root, "briefing_seat", Vector3(4.4, 0.0, -26.48), 0.0, Vector3(0.44, 0.90, 0.46))
	_place_prop(root, "prop_switchgear", Vector3(-7.2, 0.0, -27.38), PI, Vector3(1.18, 2.25, 0.74))
	_place_prop(root, "prop_switchgear", Vector3(7.2, 0.0, -27.38), PI, Vector3(1.18, 2.25, 0.74))
	_place_prop(root, "prop_pipes", Vector3(-2.5, 0.0, -27.65), PI, Vector3(0.42, 2.80, 0.24))
	_place_prop(root, "prop_pipes", Vector3(2.5, 0.0, -27.65), PI, Vector3(0.42, 2.80, 0.24))
	# South Wall Evacuation Suit-Up Bench & Emergency Kit Shelving
	_add_static_box(root, Vector3(3.6, 0.48, 0.56), Vector3(0.0, 0.24, -16.54), m_wood)
	_add_visual_box(root, Vector3(0.68, 0.08, 0.44), Vector3(-1.1, 0.52, -16.54), m_fab)
	_add_visual_box(root, Vector3(0.68, 0.08, 0.44), Vector3(1.1, 0.52, -16.54), m_fab)
	_place_prop(root, "prop_shelving_rack", Vector3(-9.6, 0.0, -16.66), 0.0, Vector3(1.85, 2.20, 0.64))
	_place_prop(root, "prop_shelving_rack", Vector3(9.6, 0.0, -16.66), 0.0, Vector3(1.85, 2.20, 0.64))

	# =========================================================================
	# 9. Э-380 · ПОДСТАНЦИЯ 380В (High-Voltage Power Substation)
	# Bounds: X 12.18..31.82 | Z -27.82..-16.18 | Doors (12,-22), (15,-16) | Vent (25,-16)
	# Fixed: generator_panel (30.9,-22), monster_spawn (22.5,-21.5), loc_gen (19.4,-27.2), pa_gen (22.0,-27.68), cab_gen (31.22,-18.0)
	# =========================================================================
	# North Wall High-Voltage Switchgear & Copper Transformer Line
	_place_prop(root, "prop_switchgear", Vector3(13.8, 0.0, -27.38), PI, Vector3(1.18, 2.25, 0.74))
	_add_transformer_coil_unit(root, Vector3(16.6, 0.0, -27.10), 0.0)
	_place_prop(root, "prop_switchgear", Vector3(24.2, 0.0, -27.38), PI, Vector3(1.18, 2.25, 0.74))
	_add_transformer_coil_unit(root, Vector3(26.8, 0.0, -27.10), 0.0)
	# NE Insulator Oil Drum Pallet & East Generator Riser Pipes
	_place_prop(root, "prop_pallet_drums", Vector3(29.8, 0.0, -26.4), 0.0, Vector3(1.42, 1.10, 1.05))
	_place_prop(root, "prop_pipes", Vector3(31.65, 0.0, -20.2), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_place_prop(root, "prop_pipes", Vector3(31.65, 0.0, -23.8), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	# South Wall Spare Fuse Rack, Parts Crate & Auxiliary Transformer (clear of Vent at X=25)
	_place_prop(root, "prop_shelving_rack", Vector3(19.6, 0.0, -16.68), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_spare_parts_crate(root, Vector3(21.9, 0.0, -16.85), 0.0)
	_add_transformer_coil_unit(root, Vector3(28.4, 0.0, -16.85), PI)
	_add_wall_poster(root, Vector3(29.6, 2.18, -27.78), 0.0, "poster_vent_map", Vector2(0.82, 1.04), 0.0)

	# =========================================================================
	# 10. О-01 · ПОСТ ОХРАНЫ (Security Command & Safe Room — FNAF 3 Office!)
	# Bounds: X 18.18..31.82 | Z -15.82..-0.18 | Doors (18,-8), (25,0) | Vent (25,-16)
	# Fixed: safe_wall (31.1,-8), desk_5 (21.4,-12.8), loc_sec (31.2,-3.2), cab_sec_1 (31.22,-14.4), cab_sec_2 (19.4,-15.22)
	# =========================================================================
	# Shift Commander's Desk desk_5 (21.4, -12.8, yaw=PI): CRT bank right, spinning fan left-back (drawer loot open!)
	_add_crt_monitor_bank(root, Vector3(21.78, 1.02, -12.94), 0.0, 2, "crt_screen_green")
	_add_desk_fan_and_bin(root, Vector3(20.84, 1.02, -13.02), 0.0, Vector3(-0.75, 0.0, 0.18))
	_place_prop(root, "briefing_seat", Vector3(21.82, 0.0, -11.96), 0.0, Vector3(0.44, 0.90, 0.46))
	# South CCTV Observation Monitoring Console facing past screens into Decontamination window!
	_place_prop(root, "prop_computer_terminal", Vector3(20.6, 0.0, -1.15), 0.0, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "prop_computer_terminal", Vector3(22.25, 0.0, -1.15), 0.0, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "briefing_seat", Vector3(20.6, 0.0, -2.02), PI, Vector3(0.44, 0.90, 0.46))
	_place_prop(root, "briefing_seat", Vector3(22.25, 0.0, -2.02), PI, Vector3(0.44, 0.90, 0.46))
	# North & East Security Infrastructure (DVR tape servers, classified dossiers, gear rack, spare camera box)
	_place_prop(root, "prop_shelving_rack", Vector3(21.8, 0.0, -15.26), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_server_rack_bank(root, Vector3(28.2, 0.0, -15.42), 0.0, 2)
	_place_prop(root, "prop_filing_tall", Vector3(31.42, 0.0, -11.4), PI * 0.5, Vector3(0.58, 1.72, 0.70))
	_place_prop(root, "prop_filing_tall", Vector3(31.42, 0.0, -12.2), PI * 0.5, Vector3(0.58, 1.72, 0.70))
	_add_spare_parts_crate(root, Vector3(29.8, 0.0, -1.0), 0.0)
	_add_wall_chalkboard(root, Vector3(18.22, 2.08, -12.4), PI * 0.5, Vector2(2.2, 1.08))
	_add_scattered_papers(root, Vector3(23.0, 0.0, -4.2), rng, 4)

	# =========================================================================
	# 11. Д-02 · САНПРОПУСКНИК (Decontamination Showers & Scrub Block)
	# Bounds: X 18.18..31.82 | Z 0.18..15.82 | Doors (25,0), (18,8)
	# Fixed: cab_decon med_cart (31.22,13.8)
	# =========================================================================
	# North & South aligned Decontamination Shower Stalls WITH proper cubicle divider curtains!
	_add_decon_shower_stall(root, Vector3(20.4, 0.0, 0.56), 0.0)
	_place_prop(root, "prop_medical_curtain", Vector3(21.6, 0.0, 1.35), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	_add_decon_shower_stall(root, Vector3(22.8, 0.0, 0.56), 0.0)
	_place_prop(root, "prop_medical_curtain", Vector3(27.2, 0.0, 1.35), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	_add_decon_shower_stall(root, Vector3(28.4, 0.0, 0.56), 0.0)
	_add_decon_shower_stall(root, Vector3(20.4, 0.0, 15.44), PI)
	_place_prop(root, "prop_medical_curtain", Vector3(21.6, 0.0, 14.65), PI * 0.5, Vector3(1.66, 1.84, 0.24))
	_add_decon_shower_stall(root, Vector3(22.8, 0.0, 15.44), PI)
	# East Wall Institutional Scrub-Basin Bank flanked by plumbing risers
	for wz in [5.8, 7.6, 9.4]:
		_place_prop(root, "prop_washbasin", Vector3(31.54, 0.0, wz), PI * 0.5, Vector3(0.78, 1.40, 0.50))
	_place_prop(root, "prop_pipes", Vector3(31.65, 0.0, 4.2), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_place_prop(root, "prop_pipes", Vector3(31.65, 0.0, 11.0), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	# SE Dry Changing & Clean-Gear Alcove
	_place_prop(root, "prop_shelving_rack", Vector3(27.8, 0.0, 15.26), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_static_box(root, Vector3(2.2, 0.48, 0.54), Vector3(27.8, 0.24, 12.6), m_wood)
	_add_visual_box(root, Vector3(0.65, 0.08, 0.42), Vector3(27.3, 0.52, 12.6), m_fab)
	_add_floor_patch(root, Vector3(21.6, 0.0, 2.2), Vector2(2.2, 1.8), 0.2, "wet_puddle", 0.007)
	_add_floor_patch(root, Vector3(21.6, 0.0, 13.8), Vector2(2.2, 1.8), -0.3, "wet_puddle", 0.007)

	# =========================================================================
	# 12. Ц-07 · БИОЛАБОРАТОРИЯ (Central Bio-Containment Lab — Listener-07 Origin)
	# Bounds: X -9.82..-0.18 | Z -8.82..8.82 | Doors (-10,0), (-5,-9), (0,0) | Vent (-5,9)
	# Fixed: loc_biolab (-1.2,-8.2), cab_biolab (-8.6,-8.22)
	# =========================================================================
	# Four symmetrical Glowing Bio-Containment Specimen Cylinders framing the lab
	_add_bio_cylinder(root, Vector3(-8.7, 0.0, -4.4), true, true)
	_add_bio_cylinder(root, Vector3(-8.7, 0.0,  4.4), false, true)
	_add_bio_cylinder(root, Vector3(-1.3, 0.0, -4.4), false, true)
	_add_bio_cylinder(root, Vector3(-1.3, 0.0,  4.4), true, true)
	# Paired North & South Specimen Research Benches with microscopes & glowing reagent flasks
	_place_prop(root, "prop_lab_bench", Vector3(-6.2, 0.0, -5.2), 0.0, Vector3(2.16, 0.92, 0.82))
	_add_lab_glassware_cluster(root, Vector3(-6.65, 0.92, -5.2), 0.0)
	_place_prop(root, "prop_lab_bench", Vector3(-6.2, 0.0, 5.2), PI, Vector3(2.16, 0.92, 0.82))
	_add_lab_glassware_cluster(root, Vector3(-5.75, 0.92, 5.2), PI)
	# SW Bio-Telemetry Console & SE Lab Scrub Washbasin (completely clear of center & A* test lanes!)
	_add_static_box(root, Vector3(1.5, 0.94, 0.72), Vector3(-8.2, 0.47, 8.36), m_metal)
	_add_crt_monitor_bank(root, Vector3(-8.2, 0.94, 8.36), PI, 2, "crt_screen_radar")
	_place_prop(root, "prop_washbasin", Vector3(-0.46, 0.0, 7.2), PI * 0.5, Vector3(0.78, 1.40, 0.50))
	_add_wall_chalkboard(root, Vector3(-9.78, 2.12, -5.8), PI * 0.5, Vector2(2.1, 1.10))
	_add_scattered_papers(root, Vector3(-4.2, 0.0, -3.6), rng, 4)

	# =========================================================================
	# 13. Ц-08 · АРХИВ НАБЛЮДЕНИЙ (Observation & Project Archive)
	# Bounds: X 0.18..9.82 | Z -8.82..8.82 | Doors (0,0), (10,0), (5,9)
	# Fixed: desk_6 (4.8,-4.6), pa_obs (9.68,3.4), cab_obs (8.4,8.22)
	# =========================================================================
	# Director's Executive Desk desk_6 (4.8, -4.6, yaw=PI): CRT monitors right, fan left-back (drawer open!)
	_add_crt_monitor_bank(root, Vector3(5.18, 1.02, -4.74), 0.0, 2, "crt_screen_green")
	_add_desk_fan_and_bin(root, Vector3(4.24, 1.02, -4.82), 0.0, Vector3(-0.75, 0.0, 0.18))
	_place_prop(root, "briefing_seat", Vector3(5.22, 0.0, -3.76), 0.0, Vector3(0.44, 0.90, 0.46))
	# North Wall Archive: tape binders shelf NW + 3 tall dossier cabinets NE (facing +Z South!)
	_place_prop(root, "prop_shelving_rack", Vector3(2.4, 0.0, -8.26), 0.0, Vector3(1.85, 2.20, 0.64))
	for fx in [7.2, 8.0, 8.8]:
		_place_prop(root, "prop_filing_tall", Vector3(fx, 0.0, -8.40), PI, Vector3(0.58, 1.72, 0.70))
	# East Wall Tape Mainframe Server Rack (north of East door)
	_add_server_rack_bank(root, Vector3(9.42, 0.0, -3.4), -PI * 0.5, 2)
	# South-West Audio Listening Terminal Station + Acoustic Chalkboard + Archive Shelf
	_place_prop(root, "prop_computer_terminal", Vector3(0.76, 0.0, 4.6), -PI * 0.5, Vector3(1.38, 1.16, 0.76))
	_place_prop(root, "briefing_seat", Vector3(1.66, 0.0, 4.6), PI * 0.5, Vector3(0.44, 0.90, 0.46))
	_add_wall_chalkboard(root, Vector3(0.22, 2.18, 4.6), PI * 0.5, Vector2(2.3, 1.06))
	_place_prop(root, "prop_shelving_rack", Vector3(1.8, 0.0, 8.26), 0.0, Vector3(1.85, 2.20, 0.64))
	_add_wall_poster(root, Vector3(9.78, 2.16, 5.2), -PI * 0.5, "poster_vent_map", Vector2(0.76, 1.00), 0.01)
	_add_scattered_papers(root, Vector3(4.8, 0.0, -2.6), rng, 5)
	_add_scattered_papers(root, Vector3(2.6, 0.0, 4.6), rng, 4)

	# =========================================================================
	# 14. КОЛЬЦЕВЫЕ ГАЛЕРЕИ (Grand Ring Galleries — Clean Checkpoints & Transit Alcoves)
	# Fixed: desk_7 West Ring Checkpoint (-10.82,-4.2), loc_ring_s (1.2,15.2), cab_ring_e (17.22,12.6)
	# =========================================================================
	# West Ring Checkpoint chair & desk manifest (tucked against Bio-Lab outer wall, keeping corridor clear!)
	_place_prop(root, "briefing_seat", Vector3(-11.62, 0.0, -3.7), -PI * 0.5, Vector3(0.44, 0.90, 0.46))
	_add_visual_box(root, Vector3(0.24, 0.02, 0.32), Vector3(-10.82, 1.03, -3.72), m_paper)
	# Evacuation stretchers parked neatly parallel flush against corridor walls (never sideways in traffic!)
	_place_prop(root, "prop_gurney", Vector3(-17.22, 0.0, 4.2), 0.0, Vector3(0.88, 0.95, 1.95))
	_place_prop(root, "prop_gurney", Vector3(-1.6, 0.0, -9.76), PI * 0.5, Vector3(0.88, 0.95, 1.95))
	# North Ring emergency utility rack & corridor transit benches along South Ring
	_place_prop(root, "prop_shelving_rack", Vector3(5.8, 0.0, -9.68), 0.0, Vector3(1.85, 2.20, 0.64))
	for sbx in [-15.8, 9.4]:
		_add_static_box(root, Vector3(2.1, 0.48, 0.54), Vector3(sbx, 0.24, 15.46), m_wood)
		_add_visual_box(root, Vector3(2.1, 0.52, 0.08), Vector3(sbx, 0.72, 15.72), m_wood)
	# Dead-corner emergency crate stacks & pipe clusters (strictly clear of all pillars & doors)
	_add_supply_crate_stack(root, Vector3(-16.6, 0.0, -14.9), 0.06, true)
	_add_supply_crate_stack(root, Vector3(16.6, 0.0, 14.9), -0.08, true)
	_place_prop(root, "prop_pipes", Vector3(-17.65, 0.0, -12.8), -PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_place_prop(root, "prop_pipes", Vector3(17.65, 0.0, -12.8), PI * 0.5, Vector3(0.42, 2.80, 0.24))
	_add_scattered_papers(root, Vector3(-14.8, 0.0, 3.5), rng, 4)
	_add_scattered_papers(root, Vector3(14.8, 0.0, -2.5), rng, 4)
	_add_scattered_papers(root, Vector3(-1.5, 0.0, -12.6), rng, 4)
	_add_scattered_papers(root, Vector3(2.5, 0.0, 12.6), rng, 4)
	# Wall-mounted red industrial emergency fire-hose / alarm cabinets along Ring corridors
	var fire_boxes := [
		[Vector3(-17.78, 1.68, 0.0), PI * 0.5],
		[Vector3(17.78, 1.68, 0.0), -PI * 0.5],
		[Vector3(0.0, 1.68, -15.78), 0.0],
		[Vector3(-3.8, 1.68, 15.78), PI],
	]
	for fb in fire_boxes:
		var fbh := Node3D.new()
		fbh.position = fb[0]
		fbh.rotation.y = fb[1]
		root.add_child(fbh)
		_add_visual_box(fbh, Vector3(0.54, 0.68, 0.18), Vector3(0.0, 0.0, 0.08), m_trim)
		_add_visual_box(fbh, Vector3(0.42, 0.24, 0.03), Vector3(0.0, 0.14, 0.17), m_red)


static func _shuffle_supplies(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var swap: Variant = items[i]
		items[i] = items[j]
		items[j] = swap


static func build_facility_map(parent: Node3D, rng_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed

	var root := Node3D.new()
	root.name = "UndergroundFacility"
	parent.add_child(root)

	var we := WorldEnvironment.new()
	we.environment = make_horror_environment(0.088)
	root.add_child(we)

	var m_floor := AssetLibrary.get_world_material("floor")
	var m_ceil := AssetLibrary.get_world_material("ceiling")
	var m_teal := AssetLibrary.get_world_material("wall_lower_teal")
	var m_surg := AssetLibrary.get_world_material("wall_surgical")
	var m_ind := AssetLibrary.get_world_material("wall_industrial")
	var m_em_amber := AssetLibrary.get_world_material("emissive_amber")
	var m_em_red := AssetLibrary.get_world_material("emissive_red")
	var m_em_cyan := AssetLibrary.get_world_material("emissive_cyan")
	var m_em_bio := AssetLibrary.get_world_material("emissive_bio")

	# 64m x 56m Floor & Ceiling (X: -32..+32, Z: -28..+28)
	_add_static_box(root, Vector3(64.8, 0.4, 56.8), Vector3(0, -0.2, 0), m_floor)
	_add_static_box(root, Vector3(64.8, 0.4, 56.8), Vector3(0, WALL_H + 0.2, 0), m_ceil)

	var wall_segs: Array[Dictionary] = []
	var doors: Array[Dictionary] = []
	var vents: Dictionary = {}
	var crawl_boxes: Array[AABB] = []

	# 1. Outer Concrete Perimeter (-32..+32, -28..+28) split by wing sector material
	# North Perimeter (Z = -28): Cryo (surgical), Airlock (industrial), Substation (industrial)
	_add_solid_wall(root, Vector2(-32, -28), Vector2(-12, -28), m_surg, wall_segs)
	_add_solid_wall(root, Vector2(-12, -28), Vector2(-1.2, -28), m_ind, wall_segs)
	_add_solid_wall(root, Vector2(1.2, -28), Vector2(32, -28), m_ind, wall_segs)
	_add_static_box(root, Vector3(2.4, WALL_H - 2.8, 0.36), Vector3(0, (WALL_H + 2.8) / 2, -28), m_ind)
	var route := Node3D.new()
	route.name = "EscapeRoute"
	root.add_child(route)
	_build_escape_route(route)
	_bake_static_boxes(route)
	route.hide()
	# East Perimeter (X = +32): Substation (industrial), Security & Decon (teal), Warehouse (industrial)
	_add_solid_wall(root, Vector2(32, -28), Vector2(32, -16), m_ind, wall_segs)
	_add_solid_wall(root, Vector2(32, -16), Vector2(32, 16), m_teal, wall_segs)
	_add_solid_wall(root, Vector2(32, 16), Vector2(32, 28), m_ind, wall_segs)
	# South Perimeter (Z = +28): Warehouse (industrial), Triage/Canteen/Ward (teal)
	_add_solid_wall(root, Vector2(32, 28), Vector2(14, 28), m_ind, wall_segs)
	_add_solid_wall(root, Vector2(14, 28), Vector2(-32, 28), m_teal, wall_segs)
	# West Perimeter (X = -32): Ward (teal), Surgery & Morgue & Cryo (surgical)
	_add_solid_wall(root, Vector2(-32, 28), Vector2(-32, 16), m_teal, wall_segs)
	_add_solid_wall(root, Vector2(-32, 16), Vector2(-32, -28), m_surg, wall_segs)

	# 2. South Wing (Z = 16..28): Ward B-04, Staff Canteen, Triage Lobby, Hazmat Warehouse
	# Note: for wall from (-32,16) to (-18,16), +Z side is South (inside room), -Z side is North (Ring Corridor)
	_add_wall_with_door(root, Vector2(-32, 16), Vector2(-18, 16), 0.52, m_teal, doors, "door_ward", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(-18, 16), Vector2(-4, 16), 0.50, m_teal, doors, "door_canteen", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(-4, 16), Vector2(14, 16), 0.50, m_teal, doors, "door_triage", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(14, 16), Vector2(32, 16), 0.50, m_ind, doors, "door_warehouse", wall_segs, m_teal, m_em_amber)

	_add_wall_with_vent(root, Vector2(-18, 16), Vector2(-18, 28), 0.55, m_teal, vents, "vent_ward_canteen", crawl_boxes, wall_segs)
	_add_wall_with_door(root, Vector2(-4, 16), Vector2(-4, 28), 0.50, m_teal, doors, "door_canteen_east", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(14, 16), Vector2(14, 28), 0.50, m_teal, doors, "door_storage_west", wall_segs, m_ind, m_em_amber)

	# 3. North Wing (Z = -28..-16): Cryo-Archive, Main Evacuation Airlock, Power Substation
	# For wall along +X at Z=-16, +Z side is South (Ring/Morgue), -Z side is North (Cryo/Airlock/Gen)
	_add_wall_with_vent(root, Vector2(-32, -16), Vector2(-18, -16), 0.50, m_surg, vents, "vent_morgue_cryo", crawl_boxes, wall_segs, m_surg)
	_add_wall_with_door(root, Vector2(-18, -16), Vector2(-12, -16), 0.50, m_teal, doors, "door_cryo", wall_segs, m_surg, m_em_cyan)
	_add_wall_with_door(root, Vector2(-12, -16), Vector2(0, -16), 0.50, m_teal, doors, "door_airlock_w", wall_segs, m_ind, m_em_red)
	_add_wall_with_door(root, Vector2(0, -16), Vector2(12, -16), 0.50, m_teal, doors, "door_airlock_e", wall_segs, m_ind, m_em_red)
	_add_wall_with_door(root, Vector2(12, -16), Vector2(18, -16), 0.50, m_teal, doors, "door_gen_south", wall_segs, m_ind, m_em_amber)
	_add_wall_with_vent(root, Vector2(18, -16), Vector2(32, -16), 0.50, m_teal, vents, "vent_gen_sec", crawl_boxes, wall_segs, m_ind)

	# For wall along +Z (-28 -> -16), +X is West (left? wait: X_local=+Z -> +Z_local=-X), so +Z_local is West, -Z_local is East
	_add_wall_with_door(root, Vector2(-12, -28), Vector2(-12, -16), 0.50, m_surg, doors, "door_cryo_airlock", wall_segs, m_ind, m_em_red)
	_add_wall_with_door(root, Vector2(12, -28), Vector2(12, -16), 0.50, m_ind, doors, "door_airlock_gen", wall_segs, m_ind, m_em_amber)

	# 4. West Wing (X = -32..-18, Z = -16..+16): Operating Theater (Holding Cage) & Autopsy Morgue
	# Wall along +Z at X=-18: +Z_local is -X (West Wing = surgical), -Z_local is +X (Ring Corridor = teal)
	_add_wall_with_door(root, Vector2(-18, -16), Vector2(-18, 2), 0.50, m_surg, doors, "door_morgue", wall_segs, m_teal, m_em_cyan)
	_add_wall_with_door(root, Vector2(-18, 2), Vector2(-18, 16), 0.50, m_surg, doors, "door_surgery", wall_segs, m_teal, m_em_cyan)
	_add_wall_with_door(root, Vector2(-32, 2), Vector2(-18, 2), 0.52, m_surg, doors, "door_surgery_morgue", wall_segs, m_surg, m_em_cyan)

	# 5. East Wing (X = 18..32, Z = -16..+16): Security Command (Safe) & Decontamination Showers
	_add_wall_with_door(root, Vector2(18, -16), Vector2(18, 0), 0.50, m_teal, doors, "door_security", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(18, 0), Vector2(18, 16), 0.50, m_teal, doors, "door_decon", wall_segs, m_teal, m_em_cyan)
	_add_wall_with_door(root, Vector2(18, 0), Vector2(32, 0), 0.50, m_teal, doors, "door_sec_decon", wall_segs, m_teal, m_em_amber)

	# 6. Central Bio-Research Core (X = -10..+10, Z = -9..+9): Bio-Lab & Observation Archive
	_add_wall_with_door(root, Vector2(-10, -9), Vector2(-10, 9), 0.50, m_teal, doors, "door_biolab_w", wall_segs, m_teal, m_em_bio)
	_add_wall_with_door(root, Vector2(-10, -9), Vector2(0, -9), 0.50, m_teal, doors, "door_biolab_n", wall_segs, m_teal, m_em_bio)
	_add_solid_wall(root, Vector2(0, -9), Vector2(10, -9), m_teal, wall_segs)
	_add_wall_with_door(root, Vector2(10, -9), Vector2(10, 9), 0.50, m_teal, doors, "door_obs_e", wall_segs, m_teal, m_em_amber)
	_add_wall_with_door(root, Vector2(0, 9), Vector2(10, 9), 0.50, m_teal, doors, "door_obs_s", wall_segs, m_teal, m_em_amber)
	_add_wall_with_vent(root, Vector2(-10, 9), Vector2(0, 9), 0.50, m_teal, vents, "vent_biolab_s", crawl_boxes, wall_segs)
	_add_wall_with_door(root, Vector2(0, -9), Vector2(0, 9), 0.50, m_teal, doors, "door_core_link", wall_segs, m_teal, m_em_bio)

	# Architectural Pillars along the Grand Ring Corridors (breaks sightlines & adds stealth cover)
	for px in [-14.0, 14.0]:
		for pz in [-12.5, 12.5]:
			_add_corridor_pillar(root, px, pz, wall_segs)

	# --- OVERHEAD CEILING RIBS & EXPOSED PIPE RUNS (visual depth only, zero colliders) ---
	for rx in [-16.0, -8.5, 8.5, 16.0]:
		_add_ceiling_rib(root, Vector3(rx, 0.0, -12.5), Vector3(0.32, 0.24, 6.8))
		_add_ceiling_rib(root, Vector3(rx, 0.0, 12.5), Vector3(0.32, 0.24, 6.8))
	for rz in [-8.0, 8.0]:
		_add_ceiling_rib(root, Vector3(-14.0, 0.0, rz), Vector3(7.6, 0.24, 0.32))
		_add_ceiling_rib(root, Vector3(14.0, 0.0, rz), Vector3(7.6, 0.24, 0.32))
	# Ceiling ribs inside major wings
	for rx_s in [-25.0, -11.0, 5.0, 23.5]:
		_add_ceiling_rib(root, Vector3(rx_s, 0.0, 19.2), Vector3(0.32, 0.22, 11.4))
		_add_ceiling_rib(root, Vector3(rx_s, 0.0, 24.8), Vector3(0.32, 0.22, 11.4))
	for rx_n in [-25.0, -6.0, 6.0, 22.5]:
		_add_ceiling_rib(root, Vector3(rx_n, 0.0, -22.0), Vector3(0.34, 0.24, 11.4))

	# Longitudinal overhead industrial pipe & cable-tray runs along the Ring & North Utility Spine
	_add_ceiling_pipe_run(root, Vector3(-17.2, 3.38, -11.2), Vector3(17.2, 3.38, -11.2), 0.052)
	_add_ceiling_pipe_run(root, Vector3(-17.2, 3.38, 11.2), Vector3(17.2, 3.38, 11.2), 0.052)
	_add_ceiling_pipe_run(root, Vector3(-12.2, 3.38, -15.0), Vector3(-12.2, 3.38, 15.0), 0.048)
	_add_ceiling_pipe_run(root, Vector3(12.2, 3.38, -15.0), Vector3(12.2, 3.38, 15.0), 0.048)
	_add_ceiling_pipe_run(root, Vector3(12.5, 3.34, -25.2), Vector3(31.2, 3.34, -25.2), 0.060)
	_add_ceiling_pipe_run(root, Vector3(-11.4, 3.36, -26.2), Vector3(11.4, 3.36, -26.2), 0.055)

	# --- KEY OBJECTIVE 1: MAIN ESCAPE BLAST GATE (North Airlock Bay: (0, 0, -27.65)) ---
	var exit_gate := AssetLibrary.instantiate_model("exit_airlock")
	exit_gate.position = Vector3(0.0, 0.0, -27.65)
	exit_gate.rotation.y = PI
	root.add_child(exit_gate)

	var gate_sb := StaticBody3D.new()
	gate_sb.position = Vector3(0.0, 1.4, -27.42)
	gate_sb.set_meta("interact_type", "exit_gate")
	var gcs := CollisionShape3D.new()
	var gsh := BoxShape3D.new()
	gsh.size = Vector3(2.6, 2.8, 0.55)
	gcs.shape = gsh
	gate_sb.add_child(gcs)
	root.add_child(gate_sb)

	# Airlock emergency beacons & floor hazard apron
	_add_visual_box(root, Vector3(0.22, 0.14, 0.14), Vector3(-2.1, 2.88, -27.74), m_em_red)
	_add_visual_box(root, Vector3(0.22, 0.14, 0.14), Vector3(2.1, 2.88, -27.74), m_em_red)
	_add_floor_patch(root, Vector3(0.0, 0.0, -26.15), Vector2(3.6, 1.25), 0.0, "hazard", 0.009)

	# --- KEY OBJECTIVE 2: HIGH-VOLTAGE GENERATOR (NE Power Substation: (30.85, 0, -22.0)) ---
	var gen_node := AssetLibrary.instantiate_model("generator_panel")
	gen_node.position = Vector3(30.9, 0.0, -22.0)
	gen_node.rotation.y = PI * 0.5
	root.add_child(gen_node)

	var gen_sb := StaticBody3D.new()
	gen_sb.position = Vector3(30.82, 0.78, -22.0)
	gen_sb.set_meta("interact_type", "generator")
	var gencs := CollisionShape3D.new()
	var gensh := BoxShape3D.new()
	gensh.size = Vector3(0.95, 1.55, 1.25)
	gencs.shape = gensh
	gen_sb.add_child(gencs)
	root.add_child(gen_sb)

	_add_floor_patch(root, Vector3(29.75, 0.0, -22.0), Vector2(1.45, 2.30), 0.0, "hazard", 0.009)

	# --- KEY OBJECTIVE 3: SECURITY WALL SAFE (East Security Command: (31.1, 1.02, -8.0)) ---
	var safe_code := "%d%d%d%d" % [
		rng.randi_range(1, 9),
		rng.randi_range(0, 9),
		rng.randi_range(1, 9),
		rng.randi_range(0, 9)
	]
	_add_static_box(root, Vector3(0.85, 1.02, 0.85), Vector3(31.1, 0.51, -8.0), m_ind)
	var safe_node := AssetLibrary.instantiate_model("safe_wall")
	safe_node.position = Vector3(31.1, 1.02, -8.0)
	safe_node.rotation.y = PI * 0.5
	root.add_child(safe_node)

	var safe_sb := StaticBody3D.new()
	safe_sb.position = Vector3(31.02, 1.34, -8.0)
	safe_sb.set_meta("interact_type", "safe")
	var scs := CollisionShape3D.new()
	var ssh := BoxShape3D.new()
	ssh.size = Vector3(0.68, 0.70, 0.70)
	scs.shape = ssh
	safe_sb.add_child(scs)
	root.add_child(safe_sb)

	# --- SURGICAL HOLDING CAGE (West Operating Theater: (-30.35, 0, 11.8)) ---
	var cage_pos := Vector3(-30.35, 0.0, 11.8)
	var cage_node := AssetLibrary.instantiate_model("prop_holding_cage")
	cage_node.position = cage_pos
	cage_node.rotation.y = -PI * 0.5 # Front door (-Z) faces +X into Operating Theater!
	root.add_child(cage_node)

	_add_floor_patch(root, Vector3(-28.42, 0.0, 11.8), Vector2(0.70, 3.25), 0.0, "hazard", 0.009)

	var m_metal := AssetLibrary.get_world_material("metal")
	# Physical bar colliders on North, South, and Front-Left/Right flanks
	_add_static_box(root, Vector3(3.2, 2.75, 0.14), cage_pos + Vector3(0.0, 1.37, -1.60), m_metal).visible = false
	_add_static_box(root, Vector3(3.2, 2.75, 0.14), cage_pos + Vector3(0.0, 1.37, 1.60), m_metal).visible = false
	_add_static_box(root, Vector3(0.14, 2.75, 0.95), cage_pos + Vector3(1.60, 1.37, -1.12), m_metal).visible = false
	_add_static_box(root, Vector3(0.14, 2.75, 0.95), cage_pos + Vector3(1.60, 1.37, 1.12), m_metal).visible = false

	var cage_door_piv := AssetLibrary.find_child_by_prefix(cage_node, "CageDoorPivot") as Node3D
	if cage_door_piv == null:
		cage_door_piv = cage_node
	var cage_door_sb := StaticBody3D.new()
	cage_door_sb.position = Vector3(0.62, 1.35, 0.0)
	cage_door_sb.set_meta("interact_type", "cage_door")
	var cd_cs := CollisionShape3D.new()
	var cd_bx := BoxShape3D.new()
	cd_bx.size = Vector3(1.26, 2.68, 0.24)
	cd_cs.shape = cd_bx
	cage_door_sb.add_child(cd_cs)
	cage_door_piv.add_child(cage_door_sb)

	var holding_cage_info := {
		"node": cage_node,
		"door_pivot": cage_door_piv,
		"door_shape": cd_cs,
		"inside_pos": Vector3(-30.5, 0.08, 11.8),
		"outside_pos": Vector3(-27.6, 0.08, 11.8),
		"is_locked": false
	}

	# --- 4 WALL PA INTERCOM LURE STATIONS (ALL buttons facing into room, zero obstructions!) ---
	var pa_stations: Dictionary = {}
	var pa_specs := [
		["pa_canteen", Vector3(-13.6, 1.25, 27.68), 0.0, Vector3(25.0, 1.5, -22.0), "Энергоблок / Substation"],
		["pa_morgue", Vector3(-31.68, 1.25, -1.6), -PI * 0.5, Vector3(24.0, 1.5, 22.0), "Склад / Warehouse"],
		["pa_gen", Vector3(22.0, 1.25, -27.68), PI, Vector3(-25.0, 1.5, -7.0), "Морг / Morgue"],
		["pa_obs", Vector3(9.68, 1.25, 3.4), PI * 0.5, Vector3(-11.0, 1.5, 22.0), "Столовая / Canteen"],
	]
	for ps in pa_specs:
		var paid: String = ps[0]
		var papos: Vector3 = ps[1]
		var payaw: float = ps[2]
		var painst := AssetLibrary.instantiate_model("prop_pa_intercom")
		painst.position = papos
		painst.rotation.y = payaw
		root.add_child(painst)

		var pasb := StaticBody3D.new()
		pasb.position = papos + Vector3(0, 0.24, 0)
		pasb.rotation.y = payaw
		pasb.set_meta("interact_type", "pa_intercom")
		pasb.set_meta("pa_id", paid)
		var pacs := CollisionShape3D.new()
		var pabx := BoxShape3D.new()
		pabx.size = Vector3(0.48, 0.56, 0.32)
		pacs.shape = pabx
		pasb.add_child(pacs)
		root.add_child(pasb)

		pa_stations[paid] = {
			"id": paid,
			"pos": papos,
			"target_speaker_pos": ps[3],
			"target_sector_name": ps[4],
			"cooldown": 0.0
		}

	# --- 10 METAL HIDING LOCKERS (logically zoned across wings, zero wall/prop collisions) ---
	var lockers: Dictionary = {}
	var locker_specs := [
		["loc_ward", Vector3(-31.2, 0, 23.8), -PI * 0.5],
		["loc_triage", Vector3(13.2, 0, 26.4), PI * 0.5],
		["loc_warehouse", Vector3(31.2, 0, 22.0), PI * 0.5],
		["loc_morgue", Vector3(-31.2, 0, -10.8), -PI * 0.5],
		["loc_cryo", Vector3(-27.4, 0, -27.2), PI],
		["loc_airlock", Vector3(-10.2, 0, -27.2), PI],
		["loc_gen", Vector3(19.4, 0, -27.2), PI],
		["loc_sec", Vector3(31.2, 0, -3.2), PI * 0.5],
		["loc_biolab", Vector3(-1.2, 0, -8.2), PI],
		["loc_ring_s", Vector3(1.2, 0, 15.2), 0.0],
	]
	for sp in locker_specs:
		var lid: String = sp[0]
		var lpos: Vector3 = sp[1]
		var lyaw: float = sp[2]
		var linst := AssetLibrary.instantiate_model("locker_metal")
		linst.position = lpos
		linst.rotation.y = lyaw
		root.add_child(linst)

		var lsb := StaticBody3D.new()
		lsb.position = lpos + Vector3(0, 1.08, 0)
		lsb.rotation.y = lyaw
		lsb.set_meta("interact_type", "locker")
		lsb.set_meta("locker_id", lid)
		var lcs := CollisionShape3D.new()
		var lsh := BoxShape3D.new()
		lsh.size = Vector3(0.95, 2.15, 0.90)
		lcs.shape = lsh
		lsb.add_child(lcs)
		root.add_child(lsb)

		var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, lyaw)
		lockers[lid] = {
			"id": lid,
			"node": linst,
			"door_pivot": AssetLibrary.find_child_by_prefix(linst, "DoorPivot") as Node3D,
			"collider": lsb,
			"inside_pos": lpos + fwd * 0.22 + Vector3(0, 0.05, 0),
			"exit_pos": lpos + fwd * 1.18,
			"look_yaw": lyaw,
			"occupied": false
		}

	# --- 8 UNDER-TABLE HIDING & SEARCHABLE DESKS (plus crawl_boxes from vents!) ---
	var hide_desks: Array[AABB] = []
	for cb in crawl_boxes:
		hide_desks.append(cb)

	var desk_specs := [
		[Vector3(-14.2, 0, 19.2), 0.0],        # Canteen West dining table
		[Vector3(-7.4, 0, 19.2), 0.0],         # Canteen East dining table
		[Vector3(24.2, 0, 26.4), 0.0],         # Warehouse tool inspection workbench
		[Vector3(-28.4, 0, 5.2), -PI * 0.5],   # Operating Theater surgical prep table
		[Vector3(-21.8, 0, -21.8), PI],        # Cryo-Archive archivist analysis desk
		[Vector3(21.4, 0, -12.8), PI],         # Security Shift Commander desk
		[Vector3(4.8, 0, -4.6), PI],           # Director's Observation Archive desk
		[Vector3(-10.82, 0, -4.2), PI * 0.5],  # West Ring Security Checkpoint desk
	]
	var cabinets: Dictionary = {}
	var desk_loot := ["bottle","bottle","battery","medkit","flare","syringe","battery","flare"]
	_shuffle_supplies(desk_loot, rng)
	for ds in desk_specs:
		var dpos: Vector3 = ds[0]
		var dyaw: float = ds[1]
		var dinst := AssetLibrary.instantiate_model("desk_hide")
		dinst.position = dpos
		dinst.rotation.y = dyaw
		root.add_child(dinst)
		var top_sb := _add_static_box(root, Vector3(1.9, 0.08, 0.96), dpos + Vector3(0, 0.98, 0), AssetLibrary.get_world_material("wood"))
		top_sb.rotation.y = dyaw
		# Narrow legs keep the space under the desktop usable as cover.
		for x in [-.86,.86]:
			for z in [-.39,.39]:
				_add_collider_box(top_sb,Vector3(.075,.94,.075),Vector3(x,-.51,z))
		var desk_id := "desk_%d" % cabinets.size()
		top_sb.set_meta("interact_type", "cabinet")
		top_sb.set_meta("cabinet_id", desk_id)
		var tray := Node3D.new()
		top_sb.add_child(tray)
		tray.position = Vector3(.41,-.086,-.418)
		var front := _add_visual_box(tray, Vector3(.74,.088,.136),Vector3.ZERO,AssetLibrary.get_world_material("metal"))
		front.remove_meta("batch_box")
		front.set_meta("no_batch",true)
		var handle := _add_visual_box(tray, Vector3(.23,.022,.05),Vector3(0,0,-.091),AssetLibrary.get_world_material("hazard"))
		handle.remove_meta("batch_box")
		handle.set_meta("no_batch",true)
		cabinets[desk_id] = {
			"id": desk_id, "node": dinst, "drawer_pivot": tray,
			"is_open": false, "loot_item": desk_loot[cabinets.size()],
			"item_spawn_pos": dpos + Vector3(.41,1.04,-.36).rotated(Vector3.UP,dyaw)
		}
		hide_desks.append(AABB(dpos - Vector3(1.0, 0.0, 1.0), Vector3(2.0, 1.15, 2.0)))

	# --- SOUND HAZARDS: 6 BROKEN GLASS PATCHES & 5 SQUEAKY WHEELCHAIRS ---
	var glass_hazards: Array[Dictionary] = []
	var glass_positions := [
		Vector3(-11.0, 0.0, 18.6),  # Canteen entrance dropped glassware
		Vector3(-21.8, 0.0, 8.8),   # Operating Theater floor
		Vector3(-14.8, 0.0, 6.8),   # West Ring Gallery
		Vector3(-5.8, 0.0, -2.4),   # Bio-Lab shattered culture flask
		Vector3(23.5, 0.0, 7.8),    # Decontamination Showers
		Vector3(16.4, 0.0, -20.2),  # Power Substation doorway
	]
	for gp in glass_positions:
		_place_prop(root, "prop_glass_shards", gp, rng.randf_range(0.0, TAU))
		glass_hazards.append({"pos": gp, "radius": 1.15, "cooldown": 0.0})

	var wheelchair_hazards: Array[Dictionary] = []
	var wc_specs := [
		[Vector3(7.2, 0.0, 19.6), 0.4],      # Triage bay entrance
		[Vector3(-22.2, 0.0, -6.4), -1.1],   # Autopsy Morgue transit
		[Vector3(-16.8, 0.0, -11.2), 0.8],   # NW Ring Gallery
		[Vector3(10.9, 0.0, 4.8), -0.5],     # East Ring Gallery
		[Vector3(26.2, 0.0, 10.6), 2.1],     # Decontamination changing alcove
	]
	for ws in wc_specs:
		var wnode := _place_prop(root, "prop_wheelchair", ws[0], ws[1], Vector3(.62, .96, .78))
		wheelchair_hazards.append({"node": wnode, "pos": ws[0], "radius": 0.92, "cooldown": 0.0})

	# --- ENVIRONMENTAL STORYTELLING: FLOOR DRAINS & BLOOD TRAILS ---
	# Floor drain grates aligned cleanly under wet/surgical zones
	_add_floor_drain(root, Vector3(-26.8, 0.0, -6.0), 0.72)
	_add_floor_drain(root, Vector3(-23.0, 0.0, 11.8), 0.72)
	_add_floor_drain(root, Vector3(21.6, 0.0, 3.2), 0.72)
	_add_floor_drain(root, Vector3(21.6, 0.0, 12.8), 0.72)
	_add_floor_drain(root, Vector3(-5.0, 0.0, 0.0), 0.76)

	# Dried dark blood drag trails & spill marks (Morgue, Operating Theater, Bio-Lab, West Ring)
	_add_floor_patch(root, Vector3(-25.4, 0.0, -4.4), Vector2(0.65, 1.75), 0.42, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-24.2, 0.0, -9.2), Vector2(0.45, 2.20), -0.35, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-21.2, 0.0, -7.2), Vector2(0.40, 1.55), 1.38, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-23.0, 0.0, 11.8), Vector2(1.10, 1.45), 0.15, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-27.2, 0.0, 11.8), Vector2(2.15, 0.48), 0.06, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-6.2, 0.0, 2.2), Vector2(1.15, 1.30), -0.25, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-5.2, 0.0, -1.8), Vector2(0.75, 0.90), 0.65, "blood_stain", 0.010)
	_add_floor_patch(root, Vector3(-14.2, 0.0, -10.5), Vector2(0.42, 1.40), 0.25, "blood_stain", 0.010)

	# --- STENCILLED CYRILLIC SECTOR SIGNAGE & CORRIDOR WAYFINDING ---
	# Room Entry Plates above doorways (y = 2.86m, bolted flush onto wall faces at +-0.19m)
	_add_wall_sign(root, Vector3(-24.72, 2.86, 15.81), PI, "БЛОК Б-04 · ПАЛАТА", COL_PAPER, 38, Vector2(1.68, 0.28))
	_add_wall_sign(root, Vector3(-24.72, 2.86, 16.19), 0.0, "Х-01 · ОПЕРАЦИОННАЯ · ВЫХОД ↑", COL_SODIUM, 32, Vector2(2.24, 0.28))
	_add_wall_sign(root, Vector3(-11.00, 2.86, 15.81), PI, "Б-05 · СТОЛОВАЯ ПЕРСОНАЛА", COL_PAPER, 34, Vector2(1.88, 0.28))
	_add_wall_sign(root, Vector3(5.00, 2.86, 15.81), PI, "П-01 · ПРИЁМНЫЙ ОТСЕК", COL_PAPER, 36, Vector2(1.76, 0.28))
	_add_wall_sign(root, Vector3(13.81, 2.86, 22.00), -PI * 0.5, "С-04 · СКЛАД ХИМЗАЩИТЫ →", COL_SODIUM, 32, Vector2(1.88, 0.28))
	_add_wall_sign(root, Vector3(23.00, 2.86, 15.81), PI, "С-04 · СКЛАД ХИМЗАЩИТЫ", COL_SODIUM, 36, Vector2(1.86, 0.28))

	_add_wall_sign(root, Vector3(-17.81, 2.86, 9.00), PI * 0.5, "Х-01 · ОПЕРАЦИОННАЯ · ИЗОЛЯТОР", COL_COLD, 30, Vector2(2.24, 0.28))
	_add_wall_sign(root, Vector3(-17.81, 2.86, -7.00), PI * 0.5, "М-02 · ПАТОЛОГОАНАТОМИЯ", COL_COLD, 34, Vector2(1.94, 0.28))
	_add_wall_sign(root, Vector3(-15.00, 2.86, -15.81), 0.0, "К-03 · КРИОАРХИВ", COL_COLD, 38, Vector2(1.56, 0.28))

	_add_wall_sign(root, Vector3(-6.00, 2.86, -15.81), 0.0, "Ш-00 · СЕВЕРНЫЙ ШЛЮЗ · ВЫХОД", COL_SIGNAL, 32, Vector2(2.20, 0.30))
	_add_wall_sign(root, Vector3(6.00, 2.86, -15.81), 0.0, "Ш-00 · СЕВЕРНЫЙ ШЛЮЗ · ВЫХОД", COL_SIGNAL, 32, Vector2(2.20, 0.30))
	_add_wall_sign(root, Vector3(15.00, 2.86, -15.81), 0.0, "Э-380 · ПОДСТАНЦИЯ 380В", COL_SODIUM, 34, Vector2(1.90, 0.28))
	_add_wall_sign(root, Vector3(11.81, 2.86, -22.00), -PI * 0.5, "ПОДСТАНЦИЯ 380В →", COL_SODIUM, 32, Vector2(1.75, 0.28))

	_add_wall_sign(root, Vector3(17.81, 2.86, -8.00), -PI * 0.5, "О-01 · ПОСТ ОХРАНЫ · СЕЙФ", COL_SODIUM, 34, Vector2(1.98, 0.28))
	_add_wall_sign(root, Vector3(17.81, 2.86, 8.00), -PI * 0.5, "Д-02 · САНПРОПУСКНИК", COL_COLD, 36, Vector2(1.80, 0.28))

	_add_wall_sign(root, Vector3(-10.19, 2.86, 0.00), -PI * 0.5, "Ц-07 · БИОЛАБОРАТОРИЯ · СЛУХАЧ-07", COL_PHOSPHOR, 30, Vector2(2.30, 0.28))
	_add_wall_sign(root, Vector3(-5.00, 2.86, -9.19), PI, "Ц-07 · БИОЛАБОРАТОРИЯ", COL_PHOSPHOR, 36, Vector2(1.82, 0.28))
	_add_wall_sign(root, Vector3(10.19, 2.86, 0.00), PI * 0.5, "Ц-08 · НАБЛЮДАТЕЛЬНЫЙ АРХИВ", COL_PAPER, 30, Vector2(2.16, 0.28))
	_add_wall_sign(root, Vector3(5.00, 2.86, 9.19), 0.0, "Ц-08 · АРХИВ НАБЛЮДЕНИЙ", COL_PAPER, 34, Vector2(1.92, 0.28))

	# Airlock interior warning stencil above Blast Gate (exit_airlock top is y=2.8m)
	_add_wall_sign(root, Vector3(0.0, 3.12, -27.80), 0.0, "СЕВЕРНЫЙ ШЛЮЗ ЭВАКУАЦИИ · 4 БЛОКИРОВКИ", COL_SIGNAL, 28, Vector2(2.75, 0.26))

	# Eye-level Corridor Wayfinding Arrows (y = 1.82m on 1.1m pillars & corridor walls)
	_add_wall_sign(root, Vector3(-14.0, 1.82, 13.06), 0.0, "← ОПЕРАЦИОННАЯ\n↑ ШЛЮЗ ВЫХОДА", COL_SODIUM, 22, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(-14.56, 1.82, 12.5), -PI * 0.5, "↑ СТОЛОВАЯ · ПРИЁМНАЯ\n← МОРГ · КРИОАРХИВ", COL_PAPER, 18, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(14.0, 1.82, 13.06), 0.0, "↑ ОХРАНА · ЭНЕРГОБЛОК\nСКЛАД · САНБЛОК →", COL_SODIUM, 18, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(14.56, 1.82, 12.5), PI * 0.5, "ОХРАНА · ЭНЕРГОБЛОК →\n← ПРИЁМНАЯ · СКЛАД", COL_PAPER, 18, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(-14.0, 1.82, -13.06), PI, "← ШЛЮЗ · БИОЛАБ\n↑ ОПЕРАЦИОННАЯ  МОРГ →", COL_COLD, 18, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(-14.56, 1.82, -12.5), -PI * 0.5, "← КРИО · ШЛЮЗ ВЫХОДА\n↑ БИОЛАБ · ОХРАНА", COL_SIGNAL, 18, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(14.0, 1.82, -13.06), PI, "← ЭНЕРГОБЛОК 380В\n↑ ОХРАНА · АРХИВ", COL_SODIUM, 20, Vector2(1.04, 0.34))
	_add_wall_sign(root, Vector3(14.56, 1.82, -12.5), PI * 0.5, "СЕВЕРНЫЙ ШЛЮЗ →\n← ПОСТ ОХРАНЫ · СЕЙФ", COL_SODIUM, 18, Vector2(1.04, 0.34))

	_add_wall_sign(root, Vector3(5.0, 1.84, -9.19), PI, "← ПОДСТАНЦИЯ 380В   |   МОРГ · КРИОАРХИВ →", COL_SODIUM, 28, Vector2(3.15, 0.26))
	_add_wall_sign(root, Vector3(-10.19, 1.84, -4.5), -PI * 0.5, "← СЕВЕРНЫЙ ШЛЮЗ · КРИО   |   ПАЛАТА Б-04 →", COL_PAPER, 26, Vector2(2.75, 0.24))
	_add_wall_sign(root, Vector3(10.19, 1.84, 4.5), PI * 0.5, "← СКЛАД · ПРИЁМНАЯ   |   ОХРАНА · ЭНЕРГОБЛОК →", COL_PAPER, 26, Vector2(3.15, 0.24))
	_add_wall_sign(root, Vector3(-24.72, 1.84, 27.81), PI, "НИИ-07 · ПАЛАТА Б-04 · КАРАНТИН", COL_PAPER, 28, Vector2(2.05, 0.24))

	# --- SINGLE-SOURCE THEMATIC ROOM FURNISHING ACROSS ALL 14 SECTORS ---
	_furnish_all_14_sectors_thematically(root, rng)

	# --- FNAF 3 x НИИ-07 ENVIRONMENTAL ATMOSPHERE (WET PUDDLES, CABLES, DUCTS, VENTS, OBSERVATION WINDOWS & POSTERS) ---
	# Glossy reflective wet floor puddles across Ring Galleries, Ward, Morgue, Bio-Lab & Decon (Ref 3)
	var puddle_specs := [
		[Vector3(-25.0, 0.0, 20.4), Vector2(2.4, 1.8), 0.3],
		[Vector3(-15.2, 0.0, 6.2), Vector2(2.8, 2.0), -0.2],
		[Vector3(-14.6, 0.0, -3.5), Vector2(2.5, 2.2), 0.5],
		[Vector3(-15.0, 0.0, -12.6), Vector2(2.6, 1.9), 0.1],
		[Vector3(0.0, 0.0, -12.4), Vector2(3.1, 2.0), -0.3],
		[Vector3(14.5, 0.0, -5.2), Vector2(2.7, 2.1), 0.4],
		[Vector3(14.8, 0.0, 6.0), Vector2(2.5, 1.9), -0.5],
		[Vector3(-3.0, 0.0, 12.6), Vector2(3.0, 2.0), 0.2],
		[Vector3(-5.5, 0.0, 2.2), Vector2(2.4, 1.8), -0.4],
		[Vector3(-25.2, 0.0, -6.2), Vector2(2.6, 2.1), 0.6],
		[Vector3(25.0, 0.0, 7.8), Vector2(3.2, 2.4), 0.15],
		[Vector3(0.0, 0.0, -21.8), Vector2(3.0, 2.1), -0.25],
	]
	for ps in puddle_specs:
		_add_floor_patch(root, ps[0], ps[1], ps[2], "wet_puddle", 0.007)

	# Crisscrossing glinting overhead metallic cables across corridors, Ward, Bio-Lab & Security (Ref 1 & 2)
	_add_hanging_cable_web(root, Vector3(-28.0, 3.24, 19.0), Vector3(-21.2, 3.16, 23.2), 0.34, 3)
	_add_hanging_cable_web(root, Vector3(-17.4, 3.22, 10.5), Vector3(-10.6, 3.12, 7.5), 0.36, 2)
	_add_hanging_cable_web(root, Vector3(-17.4, 3.20, -2.5), Vector3(-10.6, 3.14, -5.8), 0.34, 3)
	_add_hanging_cable_web(root, Vector3(-7.0, 3.24, -15.4), Vector3(4.5, 3.14, -10.2), 0.38, 2)
	_add_hanging_cable_web(root, Vector3(10.6, 3.22, -6.5), Vector3(17.4, 3.12, -3.0), 0.34, 2)
	_add_hanging_cable_web(root, Vector3(10.6, 3.20, 6.2), Vector3(17.4, 3.14, 9.8), 0.34, 2)
	_add_hanging_cable_web(root, Vector3(-9.4, 3.22, -3.5), Vector3(-0.6, 3.16, 2.5), 0.32, 2)
	_add_hanging_cable_web(root, Vector3(19.0, 3.24, -11.5), Vector3(29.5, 3.16, -6.5), 0.36, 3)

	# Curved ribbed metallic ventilation ducts emerging from corridor & lab ceilings (strictly clear of posters & vents!)
	_add_ribbed_vent_duct(root, Vector3(-19.2, 3.36, 17.2), 0.0)
	_add_ribbed_vent_duct(root, Vector3(-10.5, 3.36, 4.0), PI)
	_add_ribbed_vent_duct(root, Vector3(-10.5, 3.36, -6.5), PI)
	_add_ribbed_vent_duct(root, Vector3(10.5, 3.36, -3.5), 0.0)
	_add_ribbed_vent_duct(root, Vector3(10.5, 3.36, 5.5), 0.0)
	_add_ribbed_vent_duct(root, Vector3(-1.0, 3.36, -15.4), PI * 0.5)
	_add_ribbed_vent_duct(root, Vector3(29.8, 3.36, -11.0), 0.0)
	_add_ribbed_vent_duct(root, Vector3(-28.5, 3.36, -3.5), PI)

	# Recessed wall vent grates with dripping vertical grime streaks (strictly clear of chalkboards & posters!)
	_add_wall_vent_grate(root, Vector3(-22.2, 2.94, 16.21), 0.0, true)
	_add_wall_vent_grate(root, Vector3(-17.79, 2.94, 4.5), PI * 0.5, true)
	_add_wall_vent_grate(root, Vector3(-10.21, 2.94, -3.2), -PI * 0.5, true)
	_add_wall_vent_grate(root, Vector3(10.21, 2.94, -3.0), PI * 0.5, true)
	_add_wall_vent_grate(root, Vector3(17.79, 2.94, 3.2), -PI * 0.5, true)
	_add_wall_vent_grate(root, Vector3(21.4, 2.94, -15.79), 0.0, true)
	_add_wall_vent_grate(root, Vector3(-5.0, 2.94, 8.79), PI, true)
	_add_wall_vent_grate(root, Vector3(5.0, 2.94, -8.79), 0.0, true)

	# FNAF 3 Ref 1-style heavy iron observation windows (strictly clear of doors, shelves & consoles!)
	_add_observation_window(root, Vector3(21.4, 2.18, -0.21), PI, 3.2, 1.22)     # Security Command CCTV window into Decon
	_add_observation_window(root, Vector3(5.0, 2.18, -8.79), 0.0, 3.4, 1.22)      # Observation Archive north wall
	_add_observation_window(root, Vector3(-0.21, 2.18, -4.5), -PI * 0.5, 2.8, 1.18) # Bio-Lab inner observation glass
	_add_observation_window(root, Vector3(-27.2, 2.26, 16.21), 0.0, 2.2, 1.06)    # Ward B-04 corridor observation window

	# Eerie sickly-green dual doorway spotlights above key hallways (Ref 1 left doorway)
	_add_dual_door_spotlights(root, Vector3(-24.72, 3.12, 16.35), 0.0)
	_add_dual_door_spotlights(root, Vector3(-14.0, 3.12, 10.8), 0.0)
	_add_dual_door_spotlights(root, Vector3(14.0, 3.12, -10.8), PI)
	_add_dual_door_spotlights(root, Vector3(0.0, 3.12, -15.4), 0.0)

	# Aged НИИ-07 scientific posters & diagrams (neatly spaced, straight/minimal tilt, zero overlap!)
	_add_wall_poster(root, Vector3(-22.2, 2.04, 16.21), 0.0, "poster_biohazard", Vector2(0.72, 0.94), -0.01)
	_add_wall_poster(root, Vector3(-21.1, 2.04, 16.21), 0.0, "poster_acoustic", Vector2(0.70, 0.92), 0.01)
	_add_wall_poster(root, Vector3(-17.79, 2.18, 5.6), PI * 0.5, "poster_protocol", Vector2(0.72, 0.96), 0.02)
	_add_wall_poster(root, Vector3(-17.79, 2.16, -2.5), PI * 0.5, "poster_biohazard", Vector2(0.72, 0.96), -0.04)
	_add_wall_poster(root, Vector3(-10.21, 2.18, 3.8), -PI * 0.5, "poster_acoustic", Vector2(0.74, 0.98), 0.03)
	_add_wall_poster(root, Vector3(10.21, 2.18, -4.2), PI * 0.5, "poster_vent_map", Vector2(0.74, 0.98), -0.03)
	_add_wall_poster(root, Vector3(17.79, 2.18, -3.5), -PI * 0.5, "poster_protocol", Vector2(0.72, 0.96), 0.03)
	_add_wall_poster(root, Vector3(18.21, 2.18, -11.5), PI * 0.5, "poster_vent_map", Vector2(0.72, 0.96), -0.02)
	_add_wall_poster(root, Vector3(-5.0, 2.18, -8.79), 0.0, "poster_biohazard", Vector2(0.76, 1.00), 0.02)
	_add_wall_poster(root, Vector3(2.2, 2.18, -9.21), PI, "poster_acoustic", Vector2(0.74, 0.98), -0.04)
	_add_wall_poster(root, Vector3(-2.5, 2.18, 15.79), PI, "poster_protocol", Vector2(0.72, 0.96), 0.03)

	# --- FNAF 3 SICKLY OLIVE-GREEN FLUORESCENT LIGHTING ACROSS ALL 14 SECTORS ---
	var flicker_lights: Array[Dictionary] = []
	_add_ceiling_lamp(root, Vector3(-25.0, 0, 22.0), Color(0.68, 0.84, 0.38), 1.25, 11.5, true, flicker_lights)  # Ward B-04 (sickly olive fluorescent)
	_add_ceiling_lamp(root, Vector3(-11.0, 0, 22.0), Color(0.64, 0.78, 0.34), 1.10, 11.5, true, flicker_lights)  # Canteen (flickering olive)
	_add_ceiling_lamp(root, Vector3(5.0, 0, 22.0), Color(0.58, 0.80, 0.52), 1.18, 12.0, false, flicker_lights)   # Triage (stale greenish-white)
	_add_ceiling_lamp(root, Vector3(23.5, 0, 22.0), Color(0.82, 0.68, 0.26), 1.22, 12.0, true, flicker_lights)   # Warehouse (dull oxidized amber)
	_add_ceiling_lamp(root, Vector3(-24.5, 0, 9.5), Color(0.42, 0.82, 0.66), 1.28, 11.8, true, flicker_lights)   # Operating Theater (sickly cold teal)
	_add_ceiling_lamp(root, Vector3(-25.0, 0, -7.0), Color(0.38, 0.76, 0.64), 1.15, 12.0, true, flicker_lights)  # Autopsy Morgue (cold damp cyan-green)
	_add_ceiling_lamp(root, Vector3(-22.0, 0, -22.0), Color(0.40, 0.78, 0.66), 1.18, 12.0, false, flicker_lights)# Cryo-Archive (cryo teal)
	_add_ceiling_lamp(root, Vector3(0.0, 0, -22.5), Color(0.96, 0.16, 0.12), 1.85, 14.0, true, flicker_lights)   # Evacuation Airlock (crimson beacon)
	_add_ceiling_lamp(root, Vector3(22.5, 0, -22.0), Color(0.88, 0.60, 0.22), 1.32, 12.5, true, flicker_lights)  # Power Substation (sodium arc)
	_add_ceiling_lamp(root, Vector3(25.0, 0, -8.0), Color(0.70, 0.86, 0.38), 1.28, 11.5, false, flicker_lights)  # Security Command (FNAF 3 office olive!)
	_add_ceiling_lamp(root, Vector3(25.0, 0, 8.0), Color(0.46, 0.80, 0.62), 1.15, 11.5, true, flicker_lights)    # Decontamination (damp fluorescent)
	_add_ceiling_lamp(root, Vector3(-5.0, 0, 0.0), Color(0.36, 0.94, 0.48), 1.25, 11.2, false, flicker_lights)   # Bio-Lab (toxic bio-green)
	_add_ceiling_lamp(root, Vector3(5.0, 0, 0.0), Color(0.68, 0.84, 0.36), 1.22, 11.2, true, flicker_lights)     # Observation Archive (olive office)
	# Ring Corridor Lamps (rhythmic FNAF 3 olive-green pools reflecting off wet checkerboard floor!)
	_add_ceiling_lamp(root, Vector3(-14.0, 0, 0.0), Color(0.64, 0.82, 0.36), 1.12, 11.4, true, flicker_lights)
	_add_ceiling_lamp(root, Vector3(-14.2, 0, 10.2), Color(0.60, 0.78, 0.34), 1.05, 11.0, false, flicker_lights)
	_add_ceiling_lamp(root, Vector3(-14.2, 0, -10.2), Color(0.56, 0.76, 0.36), 1.05, 11.0, true, flicker_lights)
	_add_ceiling_lamp(root, Vector3(14.0, 0, 0.0), Color(0.64, 0.82, 0.36), 1.12, 11.4, false, flicker_lights)
	_add_ceiling_lamp(root, Vector3(14.2, 0, 10.2), Color(0.60, 0.78, 0.34), 1.05, 11.0, true, flicker_lights)
	_add_ceiling_lamp(root, Vector3(14.2, 0, -10.2), Color(0.58, 0.78, 0.34), 1.05, 11.0, false, flicker_lights)
	_add_ceiling_lamp(root, Vector3(0.0, 0, -12.5), Color(0.62, 0.80, 0.34), 1.10, 11.4, true, flicker_lights)
	_add_ceiling_lamp(root, Vector3(0.0, 0, 12.5), Color(0.64, 0.82, 0.36), 1.10, 11.4, false, flicker_lights)

	# --- 16 SEARCHABLE DRAWER CABINETS ACROSS ALL WINGS (exact logical room placement & facing) ---
	var cab_specs := [
		["cab_ward", Vector3(-31.22, 0, 19.3), -PI * 0.5],
		["cab_canteen", Vector3(-4.95, 0, 27.22), 0.0],
		["cab_triage", Vector3(0.4, 0, 27.22), 0.0],
		["cab_ware_1", Vector3(31.22, 0, 25.8), PI * 0.5],
		["cab_ware_2", Vector3(15.6, 0, 27.22), 0.0],
		["cab_surgery", Vector3(-31.22, 0, 7.6), -PI * 0.5],
		["cab_morgue", Vector3(-31.22, 0, -13.6), -PI * 0.5],
		["cab_cryo", Vector3(-21.0, 0, -16.75), 0.0],
		["cab_airlock", Vector3(10.2, 0, -27.22), PI],
		["cab_gen", Vector3(31.22, 0, -18.0), PI * 0.5],
		["cab_sec_1", Vector3(31.22, 0, -14.4), PI * 0.5],
		["cab_sec_2", Vector3(19.4, 0, -15.22), PI],
		["cab_decon", Vector3(31.22, 0, 13.8), PI * 0.5],
		["cab_biolab", Vector3(-8.6, 0, -8.22), PI],
		["cab_obs", Vector3(8.4, 0, 8.22), 0.0],
		["cab_ring_e", Vector3(17.22, 0, 12.6), PI * 0.5],
	]

	# Shuffle within plausible storage families. Each mission item appears once.
	var storage := {
		"med_cart": [["cab_ward","cab_surgery","cab_morgue","cab_decon","cab_biolab"],
			["syringe","medkit","medkit","syringe","battery"]],
		"relay_case": [["cab_ware_1","cab_ware_2","cab_gen","cab_airlock","cab_ring_e"],
			["crowbar","cutters","fuse","screwdriver","flare"]],
		"records_bin": [["cab_cryo","cab_obs","cab_sec_1","cab_sec_2","cab_triage"],
			["code_note","screwdriver","battery","flare","bottle"]]
	}
	var contents := {"cab_canteen": ["cabinet_search","bottle" if rng.randi_range(0,1) == 0 else "battery"]}
	for model in storage:
		var slots: Array = storage[model][0]
		var loot: Array = storage[model][1]
		_shuffle_supplies(loot,rng)
		for i in slots.size():
			contents[slots[i]] = [model,loot[i]]
	for idx in range(cab_specs.size()):
		var cs_entry: Array = cab_specs[idx]
		var cid: String = cs_entry[0]
		var cpos: Vector3 = cs_entry[1]
		var cyaw: float = cs_entry[2]

		var cinst := AssetLibrary.instantiate_model(contents[cid][0])
		cinst.position = cpos
		cinst.rotation.y = cyaw
		root.add_child(cinst)

		var csb := StaticBody3D.new()
		csb.position = cpos + Vector3(0, 0.48, 0)
		csb.rotation.y = cyaw
		csb.set_meta("interact_type", "cabinet")
		csb.set_meta("cabinet_id", cid)
		var cshape := CollisionShape3D.new()
		var cbox := BoxShape3D.new()
		cbox.size = Vector3(0.90, 0.96, 0.68)
		cshape.shape = cbox
		csb.add_child(cshape)
		root.add_child(csb)

		var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, cyaw)
		var drawer := AssetLibrary.find_child_by_prefix(cinst,"DrawerPivot") as Node3D
		if drawer == null:
			drawer = Node3D.new()
			cinst.add_child(drawer)
			drawer.position = Vector3(0,.85,-.295)
			for part in [
				_add_visual_box(drawer,Vector3(.76,.034,.41),Vector3(0,0,.16),AssetLibrary.get_world_material("metal")),
				_add_visual_box(drawer,Vector3(.46,.036,.044),Vector3(0,0,-.054),AssetLibrary.get_world_material("hazard"))
			]:
				part.remove_meta("batch_box")
				part.set_meta("no_batch",true)
		cabinets[cid] = {
			"id": cid,
			"node": cinst,
			"drawer_pivot": drawer,
			"is_open": false,
			"loot_item": contents[cid][1],
			"item_spawn_pos": cpos + Vector3(0, 0.96, 0) + fwd * 0.12
		}

	# Starter supplies sit cleanly on bedside nightstands, orderly desk, surgical bench & prep table.
	var starter := ["bottle","screwdriver","flare","medkit"]
	var surfaces := [
		Vector3(-23.65, 0.735, 27.32),  # Ward B-04 Bed 2 nightstand
		Vector3(-19.85, 0.735, 27.32),  # Ward B-04 Bed 3 nightstand
		Vector3(-20.25, 0.795, 17.15),  # Ward B-04 Orderly desk center-right
		Vector3(-19.72, 0.795, 17.15),  # Ward B-04 Orderly desk right edge
		Vector3(-21.68, 0.935, 15.05),  # Operating Theater sterile instrument bench
		Vector3(-28.25, 1.035, 4.72),   # Operating Theater surgical prep desk (clear of drawer)
	]
	_shuffle_supplies(surfaces,rng)
	var initial_spawns: Array[Dictionary] = []
	for i in starter.size():
		initial_spawns.append({"item_id":starter[i],"pos":surfaces[i]})

	# --- 33-NODE DOORWAY-ALIGNED WAYPOINT GRAPH COVERING ALL 14 ROOMS & RING GALLERIES ---
	var nav_nodes: Array[Vector3] = [
		Vector3(-24.72, 0, 21.5),  # 0: Ward B-04
		Vector3(-24.72, 0, 9.0),   # 1: Operating Theater
		Vector3(-24.72, 0, -7.0),  # 2: Autopsy Morgue
		Vector3(-15.6, 0, 9.0),    # 3: West Ring South
		Vector3(-15.6, 0, 0.0),    # 4: West Ring Center
		Vector3(-15.6, 0, -7.0),   # 5: West Ring North
		Vector3(-15.6, 0, -14.2),  # 6: NW Ring Outer
		Vector3(-15.0, 0, -22.0),  # 7: Cryo-Archive
		Vector3(-6.0, 0, -22.0),   # 8: Evacuation Airlock West
		Vector3(6.0, 0, -22.0),    # 9: Evacuation Airlock East
		Vector3(15.0, 0, -22.0),   # 10: Power Substation Entry
		Vector3(22.5, 0, -21.5),   # 11: Power Substation Deep
		Vector3(-6.0, 0, -14.2),   # 12: North Ring West
		Vector3(-5.0, 0, -11.5),   # 13: Bio-Lab North Approach
		Vector3(6.0, 0, -14.2),    # 14: North Ring East
		Vector3(15.6, 0, -14.2),   # 15: NE Ring Outer
		Vector3(15.6, 0, -8.0),    # 16: East Ring North
		Vector3(15.6, 0, 0.0),     # 17: East Ring Center
		Vector3(15.6, 0, 8.0),     # 18: East Ring South
		Vector3(25.0, 0, -8.0),    # 19: Security Command
		Vector3(25.0, 0, 8.0),     # 20: Decontamination Showers
		Vector3(23.0, 0, 16.0),    # 21: Warehouse North Door
		Vector3(23.0, 0, 22.0),    # 22: Hazmat Warehouse
		Vector3(5.0, 0, 22.0),     # 23: South Triage
		Vector3(-11.0, 0, 22.0),   # 24: Staff Canteen
		Vector3(-11.0, 0, 14.2),   # 25: South Ring West
		Vector3(5.0, 0, 14.2),     # 26: South Ring East
		Vector3(-5.0, 0, 0.0),     # 27: Bio-Containment Lab
		Vector3(5.0, 0, 0.0),      # 28: Observation Archive
		Vector3(11.8, 0, 10.5),    # 29: SE Ring Inner
		Vector3(-11.8, 0, 10.5),   # 30: SW Ring Inner
		Vector3(11.8, 0, -10.5),   # 31: NE Ring Inner
		Vector3(-11.8, 0, -10.5),  # 32: NW Ring Inner
	]
	var nav_edges := [
		[0, 1], [1, 2],
		[1, 3], [3, 4], [4, 5], [2, 5],
		[5, 6], [6, 7],
		[7, 8], [8, 9], [9, 10], [10, 11],
		[5, 32], [32, 12], [12, 8],
		[12, 13], [13, 27],
		[12, 14], [14, 9],
		[14, 31], [31, 16], [15, 10], [16, 15],
		[16, 17], [17, 18],
		[16, 19], [19, 20], [18, 20],
		[20, 21], [21, 22],
		[22, 23], [23, 24],
		[24, 25], [23, 26], [25, 26],
		[25, 30], [30, 3],
		[26, 29], [29, 18],
		[4, 27], [27, 28], [28, 17], [28, 26],
	]
	var nav_adj: Array = []
	for _i in range(nav_nodes.size()):
		nav_adj.append([])
	for e in nav_edges:
		nav_adj[e[0]].append(e[1])
		nav_adj[e[1]].append(e[0])

	_bake_static_boxes(root, 24.0)
	var fan_blades: Array[Node3D] = []
	_collect_fan_blades(root, fan_blades)

	return {
		"root": root,
		"player_spawns": [
			Vector3(-26.5, 0.08, 22.5),
			Vector3(-23.5, 0.08, 22.5),
			Vector3(-26.5, 0.08, 20.0),
			Vector3(-23.5, 0.08, 20.0),
		],
		"monster_spawn": Vector3(22.5, 0.0, -21.5),
		"exit_gate": exit_gate,
		"gate_body": gate_sb,
		"escape_route": route,
		"generator_node": gen_node,
		"safe_node": safe_node,
		"safe_code": safe_code,
		"safe_key_pos": Vector3(30.92, 1.12, -8.0),
		"holding_cage": holding_cage_info,
		"doors": doors,
		"vents": vents,
		"pa_stations": pa_stations,
		"glass_hazards": glass_hazards,
		"wheelchair_hazards": wheelchair_hazards,
		"wall_segments": wall_segs,
		"lockers": lockers,
		"hide_desks": hide_desks,
		"cabinets": cabinets,
		"initial_spawns": initial_spawns,
		"flicker_lights": flicker_lights,
		"fan_blades": fan_blades,
		"nav_nodes": nav_nodes,
		"nav_adj": nav_adj
	}

# Beyond the playable perimeter. Keep the run clear down the centre of the ramp.
static func _build_escape_route(root: Node3D) -> void:
	var steel := AssetLibrary.get_world_material("metal")
	var wall := AssetLibrary.get_world_material("wall_industrial")
	var glow := AssetLibrary.get_world_material("emissive_cyan")
	var stripe := AssetLibrary.get_world_material("hazard")
	_add_static_box(root, Vector3(14, 0.3, 20), Vector3(0, -0.15, -38.4), AssetLibrary.get_world_material("floor"))
	_add_visual_box(root, Vector3(3.6, 0.2, 6), Vector3(0, 3, -31), wall)
	for side in [-1.0, 1.0]:
		_add_static_box(root, Vector3(0.3, 3, 6), Vector3(side * 1.65, 1.5, -31), wall)
		_add_visual_box(root, Vector3(0.16, 0.012, 6), Vector3(side * 1.14, 0.006, -31), stripe)
		for i in 5:
			var z := -28.3 - i * 1.4
			_add_visual_box(root, Vector3(0.16, 2.9, 0.18), Vector3(side * 1.44, 1.45, z), steel)
			_add_visual_box(root, Vector3(0.05, 0.66, 0.1), Vector3(side * 1.35, 2.15, z), glow)
		for i in 7:
			_add_visual_box(root, Vector3(0.09, 1, 0.09), Vector3(side * 1.55, 0.5, -34 - i * 1.5), steel)
		_add_visual_box(root, Vector3(0.09, 0.09, 9), Vector3(side * 1.55, 1, -38.5), steel)
	# Layered tree line in dawn mist, drawn as a single vertex-coloured mesh.
	var forest := MeshInstance3D.new()
	forest.name = "Dawn"
	forest.mesh = _dawn_forest()
	root.add_child(forest)
	for z in [-31, -35]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.5, z)
		light.light_color = Color(0.65, 0.86, 1)
		light.light_energy = 2.5 if z == -31 else 7.0
		light.omni_range = 6
		root.add_child(light)

static func _dawn_forest() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var colors := [Color("899d9d"), Color("546e73"), Color("283f44")]
	var sky := Color("f7dfb8")
	var high := Color("668396")
	var quad := [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,0), Vector2(1,1), Vector2(0,1)]
	for uv in quad:
		st.set_color(sky.lerp(high, uv.y))
		st.add_vertex(Vector3(uv.x * 68 - 34, uv.y * 28 - 1, -50))
	for layer in 3:
		var z := -48.0 + layer * 2.6
		var tint: Color = colors[layer]
		st.set_color(tint)
		for uv in quad:
			st.add_vertex(Vector3(uv.x * 60 - 30, uv.y * 4.5 - 4, z))
		for i in range(-27, 28):
			var x := i * 1.02 + rng.randf_range(-0.46, 0.46)
			var h := rng.randf_range(3, 8) + 0.22 * absf(x)
			if absf(x) < 3 + layer:
				h *= 0.35
			for uv in quad:
				st.add_vertex(Vector3(x + (uv.x - 0.5) * h * 0.026, uv.y * h, z))
			for j in 23:
				var f := float(j) / 23
				var y := h * (1 - f * 0.86)
				for side in [-1,1]:
					var span := h * (0.026 + 0.16 * f) * rng.randf_range(0.6,1.25)
					st.add_vertex(Vector3(x, y + 0.04 * h, z))
					st.add_vertex(Vector3(x + side * span, y - 0.11 * h, z))
					st.add_vertex(Vector3(x, y - 0.08 * h, z))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	st.set_material(mat)
	return st.commit()
