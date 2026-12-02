class_name AssetLibrary
extends RefCounted

static var _models: Dictionary = {}
static var _optimized_scenes: Dictionary = {}
static var _icons: Dictionary = {}
static var _materials: Dictionary = {}

const DYNAMIC_PREFIXES: Array[String] = [
	"DoorPivot",
	"GrateCover",
	"CageDoorPivot",
	"DrawerPivot",
	"SafeDoorPivot",
	"FuseInstalled",
	"LeverPivot",
	"StatusRed",
	"StatusGreen",
	"LockPlanks",
	"LockCable",
	"LockPadlock",
	"DoorLeft",
	"DoorRight",
]

const SKIP_OPTIMIZE_MODELS: Array[String] = [
	"monster_stalker",
	"survivor_hazmat",
]


static func _is_dynamic_node_name(node_name: String) -> bool:
	for pref in DYNAMIC_PREFIXES:
		if node_name.begins_with(pref):
			return true
	return false


static func _collect_static_meshes(node: Node, rel_xform: Transform3D, out_list: Array[Dictionary], dynamic_roots: Array[Node3D]) -> void:
	for ch in node.get_children():
		if ch is Node3D:
			var n3 := ch as Node3D
			var ch_xform := rel_xform * n3.transform
			if _is_dynamic_node_name(n3.name):
				dynamic_roots.append(n3)
				continue
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if mi.mesh != null and mi.skin == null:
					out_list.append({"mi": mi, "xform": ch_xform})
			_collect_static_meshes(n3, ch_xform, out_list, dynamic_roots)


static func _build_merged_mesh(mesh_entries: Array[Dictionary]) -> ArrayMesh:
	var by_mat: Dictionary = {} # mat_key -> { "mat": Material, "items": Array }
	for entry in mesh_entries:
		var mi: MeshInstance3D = entry["mi"]
		var xform: Transform3D = entry["xform"]
		var src_mesh: Mesh = mi.mesh
		if src_mesh == null:
			continue
		var surf_count := src_mesh.get_surface_count()
		for s_idx in range(surf_count):
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s_idx)
			if mat == null:
				mat = src_mesh.surface_get_material(s_idx)
			var mk := str(mat.get_instance_id()) if mat != null else "null"
			if not by_mat.has(mk):
				by_mat[mk] = {"mat": mat, "items": []}
			(by_mat[mk]["items"] as Array).append({
				"mesh": src_mesh,
				"s_idx": s_idx,
				"xform": xform,
			})

	var merged := ArrayMesh.new()
	for mk in by_mat.keys():
		var bucket: Dictionary = by_mat[mk]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var added := 0
		for it in bucket["items"]:
			var sm: Mesh = it["mesh"]
			var s_idx: int = int(it["s_idx"])
			if sm.surface_get_primitive_type(s_idx) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			st.append_from(sm, s_idx, it["xform"] as Transform3D)
			added += 1
		if added > 0:
			var arr := st.commit_to_arrays()
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null and (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
				merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				var new_s := merged.get_surface_count() - 1
				if bucket["mat"] != null:
					merged.surface_set_material(new_s, bucket["mat"] as Material)
	return merged


static func _merge_subtree_static(root_node: Node3D) -> void:
	var static_entries: Array[Dictionary] = []
	var dynamic_roots: Array[Node3D] = []
	_collect_static_meshes(root_node, Transform3D.IDENTITY, static_entries, dynamic_roots)

	if static_entries.size() > 1:
		var merged := _build_merged_mesh(static_entries)
		if merged.get_surface_count() > 0:
			for entry in static_entries:
				var old_mi: MeshInstance3D = entry["mi"]
				if is_instance_valid(old_mi):
					old_mi.mesh = null
					if old_mi.get_child_count() == 0:
						old_mi.get_parent().remove_child(old_mi)
						old_mi.free()
			var baked := MeshInstance3D.new()
			baked.name = "MergedStaticMesh"
			baked.mesh = merged
			baked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root_node.add_child(baked)
	elif static_entries.size() == 1:
		var single_mi: MeshInstance3D = static_entries[0]["mi"]
		if is_instance_valid(single_mi):
			single_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for dyn in dynamic_roots:
		if is_instance_valid(dyn):
			_merge_subtree_static(dyn)


static func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for ch in node.get_children():
		ch.owner = owner_root
		_set_owner_recursive(ch, owner_root)


static func get_model_scene(model_name: String) -> PackedScene:
	if _models.has(model_name):
		return _models[model_name]
	var path := "res://assets/models/%s.glb" % model_name
	var scn := load(path) as PackedScene
	if scn != null:
		_models[model_name] = scn
	return scn


static func instantiate_model(model_name: String) -> Node3D:
	if not (model_name in SKIP_OPTIMIZE_MODELS):
		if _optimized_scenes.has(model_name):
			var opt_scn: PackedScene = _optimized_scenes[model_name]
			var opt_inst := opt_scn.instantiate() as Node3D
			if opt_inst != null:
				return opt_inst
		var raw_scn := get_model_scene(model_name)
		if raw_scn == null:
			return Node3D.new()
		var proto := raw_scn.instantiate() as Node3D
		if proto == null:
			return Node3D.new()
		_merge_subtree_static(proto)
		_set_owner_recursive(proto, proto)
		var packed := PackedScene.new()
		if packed.pack(proto) == OK:
			_optimized_scenes[model_name] = packed
			proto.free()
			var inst2 := packed.instantiate() as Node3D
			return inst2 if inst2 != null else Node3D.new()
		return proto

	var scn := get_model_scene(model_name)
	if scn == null:
		return Node3D.new()
	var inst := scn.instantiate() as Node3D
	return inst if inst != null else Node3D.new()


static func get_icon(icon_name: String) -> Texture2D:
	if _icons.has(icon_name):
		return _icons[icon_name]
	var path := "res://assets/icons/%s.png" % icon_name
	var tex := load(path) as Texture2D
	if tex != null:
		_icons[icon_name] = tex
	return tex


static func get_item_icon(item_id: String) -> Texture2D:
	return get_icon("item_" + item_id)


static func get_world_material(mat_key: String) -> StandardMaterial3D:
	if _materials.has(mat_key):
		return _materials[mat_key]

	var mat := StandardMaterial3D.new()
	# World-space planar UVs are baked directly onto batched architecture vertices in FloorGenerator,
	# eliminating slow 6-tap mobile GLES3 triplanar fragment shaders!
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	var world_uv_scale := Vector3(0.36, 0.36, 0.36)

	match mat_key:
		"wall":
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 1.15
			mat.roughness = 0.88
			world_uv_scale = Vector3(0.36, 0.36, 0.36)
		"wall_lower_teal":
			# Soviet НИИ-07 institutional teal-green dado oil paint (#2E4743) over concrete texture
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(0.46, 0.76, 0.70)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 0.72
			mat.roughness = 0.62
			mat.metallic = 0.04
			world_uv_scale = Vector3(0.38, 0.38, 0.38)
		"wall_upper_cream":
			# Aged dirty Soviet plaster cream (#B9B09A) over concrete texture
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(1.56, 1.48, 1.26)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 0.80
			mat.roughness = 0.90
			world_uv_scale = Vector3(0.36, 0.36, 0.36)
		"wall_surgical":
			# Cold clinical blue-grey hospital ceramic tile for Surgery, Morgue & Cryo
			mat.albedo_texture = load("res://assets/textures/tile_floor.png") as Texture2D
			mat.albedo_color = Color(0.84, 1.12, 1.20)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/tile_floor_n.png") as Texture2D
			mat.normal_scale = 0.95
			mat.roughness = 0.46
			mat.metallic = 0.05
			world_uv_scale = Vector3(0.56, 0.56, 0.56)
		"wall_industrial":
			# Dark bunker grime concrete for Substation, Warehouse, Airlock & Cornices
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(0.52, 0.54, 0.50)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 0.85
			mat.roughness = 0.92
			world_uv_scale = Vector3(0.34, 0.34, 0.34)
		"dado_strip":
			# Dark oxidized iron / rubber molding (#171D1B)
			mat.albedo_texture = load("res://assets/textures/rusted_metal.png") as Texture2D
			mat.albedo_color = Color(0.22, 0.27, 0.25)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/rusted_metal_n.png") as Texture2D
			mat.normal_scale = 0.85
			mat.roughness = 0.54
			mat.metallic = 0.42
			world_uv_scale = Vector3(0.65, 0.65, 0.65)
		"hazard":
			mat.albedo_texture = load("res://assets/textures/hazard_stripes.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 0.45
			mat.roughness = 0.72
			mat.metallic = 0.08
			world_uv_scale = Vector3(0.68, 0.68, 0.68)
		"blood_stain":
			# Organic feathered dried coagulated crimson floor splatter decal
			mat.albedo_texture = _make_blood_decal_texture()
			mat.albedo_color = Color(0.88, 0.88, 0.88, 0.92)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.28
			mat.metallic = 0.06
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"glass_bio":
			mat.albedo_color = Color(0.45, 0.82, 0.72, 0.24)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.12
			mat.metallic = 0.14
			mat.emission_enabled = true
			mat.emission = Color(0.16, 0.54, 0.36)
			mat.emission_energy_multiplier = 0.32
			world_uv_scale = Vector3.ONE
		"emissive_amber":
			mat.albedo_color = Color(0.89, 0.635, 0.231) # SODIUM #E3A23B
			mat.emission_enabled = true
			mat.emission = Color(0.89, 0.635, 0.231)
			mat.emission_energy_multiplier = 2.2
			world_uv_scale = Vector3.ONE
		"emissive_red":
			mat.albedo_color = Color(0.80, 0.227, 0.180) # SIGNAL #CC3A2E
			mat.emission_enabled = true
			mat.emission = Color(0.80, 0.227, 0.180)
			mat.emission_energy_multiplier = 2.6
			world_uv_scale = Vector3.ONE
		"emissive_cyan":
			mat.albedo_color = Color(0.498, 0.722, 0.784) # COLD #7FB8C8
			mat.emission_enabled = true
			mat.emission = Color(0.498, 0.722, 0.784)
			mat.emission_energy_multiplier = 2.0
			world_uv_scale = Vector3.ONE
		"emissive_bio":
			mat.albedo_color = Color(0.32, 0.78, 0.50)
			mat.emission_enabled = true
			mat.emission = Color(0.24, 0.76, 0.45)
			mat.emission_energy_multiplier = 1.18
			world_uv_scale = Vector3.ONE
		"floor":
			mat.albedo_texture = load("res://assets/textures/tile_floor.png") as Texture2D
			mat.albedo_color = Color(1.22, 1.22, 1.18)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/tile_floor_n.png") as Texture2D
			mat.normal_scale = 1.12
			mat.roughness = 0.56
			mat.metallic = 0.06
			world_uv_scale = Vector3(0.42, 0.42, 0.42)
		"ceiling":
			mat.albedo_texture = load("res://assets/textures/ceiling_concrete.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/ceiling_concrete_n.png") as Texture2D
			mat.roughness = 0.92
			world_uv_scale = Vector3(0.32, 0.32, 0.32)
		"metal":
			mat.albedo_texture = load("res://assets/textures/rusted_metal.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/rusted_metal_n.png") as Texture2D
			mat.roughness = 0.56
			mat.metallic = 0.72
			world_uv_scale = Vector3(0.55, 0.55, 0.55)
		"wood":
			mat.albedo_texture = load("res://assets/textures/dirty_wood.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/dirty_wood_n.png") as Texture2D
			mat.roughness = 0.84
			world_uv_scale = Vector3(0.5, 0.5, 0.5)
		_:
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 1.1
			mat.roughness = 0.88
			world_uv_scale = Vector3(0.36, 0.36, 0.36)

	mat.set_meta("world_uv_scale", world_uv_scale)
	if mat.albedo_texture != null or mat.normal_texture != null:
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_materials[mat_key] = mat
	return mat


static func _make_blood_decal_texture() -> ImageTexture:
	var sz := 96
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var ang := atan2(ny, nx)
			var r := sqrt(nx * nx + ny * ny)
			var wob := 0.16 * sin(ang * 3.0 + 0.7) + 0.11 * cos(ang * 5.0 - 1.2) + 0.07 * sin(ang * 9.0)
			var smear := 0.12 * sin(nx * 7.5 + ny * 4.2) * cos(ny * 6.0 - nx * 3.0)
			var dist := r + wob + smear
			var alpha := clampf((0.84 - dist) / 0.24, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			# Small outlying droplets
			var drop_a := clampf(1.0 - Vector2(nx - 0.56, ny + 0.42).length() / 0.14, 0.0, 1.0)
			var drop_b := clampf(1.0 - Vector2(nx + 0.48, ny - 0.46).length() / 0.11, 0.0, 1.0)
			alpha = clampf(maxf(alpha, maxf(drop_a, drop_b) * 0.85), 0.0, 1.0)
			var core := clampf(1.0 - r * 0.72, 0.0, 1.0)
			var col := Color(0.24 + 0.14 * core, 0.025 + 0.015 * core, 0.025, alpha * 0.90)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func find_child_by_prefix(root: Node, prefix: String) -> Node:
	if root == null:
		return null
	if root.name.begins_with(prefix):
		return root
	for ch in root.get_children():
		var res := find_child_by_prefix(ch, prefix)
		if res != null:
			return res
	return null


static func find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for ch in root.get_children():
		var res := find_animation_player(ch)
		if res != null:
			return res
	return null
