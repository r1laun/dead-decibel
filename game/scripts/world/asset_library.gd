class_name AssetLibrary
extends RefCounted

static var _models: Dictionary = {}
static var _optimized_scenes: Dictionary = {}
static var _icons: Dictionary = {}
static var _materials: Dictionary = {}
static var _proc_textures: Dictionary = {}
static var _world_wall_shader: Shader = null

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
	"robot_lab",
	"robot_schoolgirl",
	"robot_suit",
	"robot_casual",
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


static func _get_world_wall_shader() -> Shader:
	if _world_wall_shader != null:
		return _world_wall_shader
	if ResourceLoader.exists("res://assets/shaders/fnaf3_world_wall.gdshader"):
		_world_wall_shader = load("res://assets/shaders/fnaf3_world_wall.gdshader") as Shader
	return _world_wall_shader


static func _make_world_shader_mat(
	albedo_tex: Texture2D,
	normal_tex: Texture2D,
	albedo_tint: Color,
	roughness: float,
	metallic: float,
	normal_depth: float,
	grime_str: float,
	drip_str: float,
	seam_ao: float,
	is_horiz: bool,
	uv_scale: Vector3,
	rough_tex: Texture2D = null,
	grime_col: Color = Color(0.055, 0.085, 0.045)
) -> Material:
	var sh := _get_world_wall_shader()
	if sh == null:
		var fb := StandardMaterial3D.new()
		fb.albedo_texture = albedo_tex
		fb.albedo_color = albedo_tint
		fb.normal_enabled = (normal_tex != null)
		fb.normal_texture = normal_tex
		fb.normal_scale = normal_depth
		fb.roughness = roughness
		fb.metallic = metallic
		fb.set_meta("world_uv_scale", uv_scale)
		return fb

	var sm := ShaderMaterial.new()
	sm.shader = sh
	if albedo_tex != null:
		sm.set_shader_parameter("albedo_tex", albedo_tex)
	if normal_tex != null:
		sm.set_shader_parameter("normal_tex", normal_tex)
		sm.set_meta("needs_tangents", true)
	if rough_tex != null:
		sm.set_shader_parameter("roughness_tex", rough_tex)
		sm.set_shader_parameter("use_roughness_tex", 1.0)
	else:
		sm.set_shader_parameter("use_roughness_tex", 0.0)
	sm.set_shader_parameter("albedo_tint", albedo_tint)
	sm.set_shader_parameter("world_grime_tex", _get_or_make_tex("world_grime_noise", func(): return _make_world_grime_noise_tex()))
	sm.set_shader_parameter("base_roughness", roughness)
	sm.set_shader_parameter("base_metallic", metallic)
	sm.set_shader_parameter("normal_depth", normal_depth)
	sm.set_shader_parameter("grime_strength", grime_str)
	sm.set_shader_parameter("drip_strength", drip_str)
	sm.set_shader_parameter("seam_ao_strength", seam_ao)
	sm.set_shader_parameter("is_horizontal", 1.0 if is_horiz else 0.0)
	sm.set_shader_parameter("grime_tint", Vector3(grime_col.r, grime_col.g, grime_col.b))
	sm.set_meta("world_uv_scale", uv_scale)
	return sm


static func get_world_material(mat_key: String) -> Material:
	if _materials.has(mat_key):
		return _materials[mat_key]

	# World-space anti-tiling architectural materials (zero repeating wall/floor stains!)
	match mat_key:
		"wall_lower_teal":
			var m := _make_world_shader_mat(
				_get_or_make_tex("fnaf_wall_lower_teal", func(): return _make_fnaf_lab_tile_wall_tex(Color(0.36, 0.52, 0.40), 11)),
				load("res://assets/textures/tile_floor_n.png") as Texture2D,
				Color(0.96, 1.00, 0.88),
				0.38, 0.06, 0.90,
				0.48, 0.34, 0.34,
				false, Vector3(0.55, 0.55, 0.55)
			)
			_materials[mat_key] = m
			return m
		"wall_upper_cream":
			var m := _make_world_shader_mat(
				_get_or_make_tex("fnaf_wall_upper_micro", func(): return _make_fnaf_upper_wall_tex()),
				load("res://assets/textures/concrete_wall_n.png") as Texture2D,
				Color(1.06, 1.12, 0.88),
				0.88, 0.02, 1.12,
				0.54, 0.48, 0.38,
				false, Vector3(0.42, 0.42, 0.42)
			)
			_materials[mat_key] = m
			return m
		"wall_surgical":
			var m := _make_world_shader_mat(
				_get_or_make_tex("fnaf_wall_surgical", func(): return _make_fnaf_lab_tile_wall_tex(Color(0.38, 0.58, 0.54), 29)),
				load("res://assets/textures/tile_floor_n.png") as Texture2D,
				Color(0.94, 1.02, 0.96),
				0.30, 0.07, 0.95,
				0.44, 0.36, 0.32,
				false, Vector3(0.58, 0.58, 0.58),
				null, Color(0.04, 0.08, 0.07)
			)
			_materials[mat_key] = m
			return m
		"wall_industrial":
			var m := _make_world_shader_mat(
				load("res://assets/textures/concrete_wall.png") as Texture2D,
				load("res://assets/textures/concrete_wall_n.png") as Texture2D,
				Color(0.48, 0.52, 0.44),
				0.90, 0.05, 1.08,
				0.56, 0.42, 0.36,
				false, Vector3(0.36, 0.36, 0.36)
			)
			_materials[mat_key] = m
			return m
		"dado_strip":
			var m := _make_world_shader_mat(
				_get_or_make_tex("fnaf_checker_dado", func(): return _make_checker_dado_tex()),
				load("res://assets/textures/tile_floor_n.png") as Texture2D,
				Color(1.06, 1.10, 0.96),
				0.34, 0.08, 0.55,
				0.42, 0.18, 0.18,
				false, Vector3(3.5, 3.5, 3.5)
			)
			_materials[mat_key] = m
			return m
		"floor":
			var m := _make_world_shader_mat(
				_get_or_make_tex("fnaf_checker_floor", func(): return _make_checker_floor_tex()),
				load("res://assets/textures/tile_floor_n.png") as Texture2D,
				Color(1.18, 1.24, 1.10),
				0.92, 0.12, 0.88,
				0.44, 0.0, 0.28,
				true, Vector3(0.48, 0.48, 0.48),
				_get_or_make_tex("fnaf_checker_floor_r", func(): return _make_checker_floor_roughness_tex())
			)
			_materials[mat_key] = m
			return m
		"ceiling":
			var m := _make_world_shader_mat(
				load("res://assets/textures/ceiling_concrete.png") as Texture2D,
				load("res://assets/textures/ceiling_concrete_n.png") as Texture2D,
				Color(0.46, 0.50, 0.40),
				0.94, 0.03, 0.95,
				0.52, 0.0, 0.30,
				true, Vector3(0.34, 0.34, 0.34)
			)
			_materials[mat_key] = m
			return m

	var mat := StandardMaterial3D.new()
	# World-space planar UVs are baked directly onto batched architecture vertices in FloorGenerator,
	# eliminating slow 6-tap mobile GLES3 triplanar fragment shaders!
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	var world_uv_scale := Vector3(0.36, 0.36, 0.36)

	match mat_key:
		"wall":
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(0.56, 0.61, 0.48)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 1.25
			mat.roughness = 0.90
			world_uv_scale = Vector3(0.36, 0.36, 0.36)
		"crt_screen_green":
			mat.albedo_texture = _get_or_make_tex("crt_screen_green", func(): return _make_crt_screen_tex(0))
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_texture = _get_or_make_tex("crt_screen_green", func(): return _make_crt_screen_tex(0))
			mat.emission = Color(0.75, 1.0, 0.62)
			mat.emission_energy_multiplier = 1.65
			mat.roughness = 0.14
			mat.metallic = 0.10
			world_uv_scale = Vector3.ONE
		"crt_screen_radar":
			mat.albedo_texture = _get_or_make_tex("crt_screen_radar", func(): return _make_crt_screen_tex(1))
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_texture = _get_or_make_tex("crt_screen_radar", func(): return _make_crt_screen_tex(1))
			mat.emission = Color(0.55, 0.98, 0.78)
			mat.emission_energy_multiplier = 1.55
			mat.roughness = 0.14
			mat.metallic = 0.10
			world_uv_scale = Vector3.ONE
		"crt_screen_server":
			mat.albedo_texture = _get_or_make_tex("crt_screen_server", func(): return _make_server_face_tex())
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_texture = _get_or_make_tex("crt_screen_server", func(): return _make_server_face_tex())
			mat.emission = Color(1.0, 1.0, 1.0)
			mat.emission_energy_multiplier = 1.25
			mat.roughness = 0.44
			mat.metallic = 0.58
			world_uv_scale = Vector3.ONE
		"chalkboard":
			mat.albedo_texture = _get_or_make_tex("chalkboard", func(): return _make_chalkboard_tex())
			mat.albedo_color = Color(0.88, 0.92, 0.84)
			mat.roughness = 0.92
			world_uv_scale = Vector3.ONE
		"crate_wood":
			mat.albedo_texture = load("res://assets/textures/dirty_wood.png") as Texture2D
			mat.albedo_color = Color(0.46, 0.50, 0.36)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/dirty_wood_n.png") as Texture2D
			mat.roughness = 0.88
			world_uv_scale = Vector3(0.6, 0.6, 0.6)
		"glass_flask":
			mat.albedo_color = Color(0.38, 0.82, 0.56, 0.44)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.08
			mat.metallic = 0.16
			mat.emission_enabled = true
			mat.emission = Color(0.16, 0.56, 0.30)
			mat.emission_energy_multiplier = 0.35
			world_uv_scale = Vector3.ONE
		"glass_flask_amber":
			mat.albedo_color = Color(0.78, 0.48, 0.16, 0.52)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.10
			mat.metallic = 0.14
			world_uv_scale = Vector3.ONE
		"fabric_olive":
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(0.32, 0.38, 0.28)
			mat.roughness = 0.95
			world_uv_scale = Vector3(1.1, 1.1, 1.1)
		"ceramic_white":
			mat.albedo_color = Color(0.68, 0.72, 0.62)
			mat.roughness = 0.28
			mat.metallic = 0.04
			world_uv_scale = Vector3.ONE
		"copper_coil":
			mat.albedo_color = Color(0.56, 0.33, 0.18)
			mat.metallic = 0.84
			mat.roughness = 0.34
			world_uv_scale = Vector3.ONE
		"trim_dark":
			# Dark oxidized iron skirting / window frames / vent frames
			mat.albedo_texture = load("res://assets/textures/rusted_metal.png") as Texture2D
			mat.albedo_color = Color(0.14, 0.17, 0.14)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/rusted_metal_n.png") as Texture2D
			mat.normal_scale = 0.90
			mat.roughness = 0.52
			mat.metallic = 0.55
			world_uv_scale = Vector3(0.65, 0.65, 0.65)
		"hazard":
			mat.albedo_texture = load("res://assets/textures/hazard_stripes.png") as Texture2D
			mat.albedo_color = Color(0.72, 0.74, 0.58)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 0.55
			mat.roughness = 0.74
			mat.metallic = 0.08
			world_uv_scale = Vector3(0.68, 0.68, 0.68)
		"blood_stain":
			# Organic feathered dried coagulated crimson floor splatter decal
			mat.albedo_texture = _get_or_make_tex("blood_decal", func(): return _make_blood_decal_texture())
			mat.albedo_color = Color(0.72, 0.70, 0.66, 0.92)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.22
			mat.metallic = 0.08
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"wet_puddle":
			# Glossy dark condensate/reagent floor puddle reflecting corridor lights (FNAF 3 Ref 3)
			mat.albedo_texture = _get_or_make_tex("wet_puddle", func(): return _make_wet_puddle_tex())
			mat.albedo_color = Color(0.18, 0.26, 0.20, 0.62)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.03
			mat.metallic = 0.42
			mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"wall_grime_drip":
			# Vertical water/mold/soot streak decal under vents, windows & ceilings (FNAF 3 Ref 1)
			mat.albedo_texture = _get_or_make_tex("wall_grime_drip", func(): return _make_grime_drip_tex())
			mat.albedo_color = Color(0.05, 0.08, 0.04, 0.78)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.70
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"cable_wire":
			# Glinting metallic overhead wire/cable strands (FNAF 3 Ref 2)
			mat.albedo_color = Color(0.18, 0.22, 0.18)
			mat.metallic = 0.86
			mat.roughness = 0.20
			world_uv_scale = Vector3.ONE
		"vent_duct":
			# Ribbed oxidized aluminum flexible air duct (FNAF 3 Ref 3)
			mat.albedo_texture = _get_or_make_tex("ribbed_duct", func(): return _make_ribbed_duct_tex())
			mat.albedo_color = Color(0.68, 0.74, 0.64)
			mat.metallic = 0.74
			mat.roughness = 0.30
			world_uv_scale = Vector3(1.0, 1.0, 1.0)
		"glass_obs":
			# Dirty olive-tinted security observation window glass (FNAF 3 Ref 1)
			mat.albedo_color = Color(0.14, 0.24, 0.16, 0.28)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.12
			mat.metallic = 0.22
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"glass_bio":
			mat.albedo_color = Color(0.36, 0.74, 0.56, 0.24)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.10
			mat.metallic = 0.16
			mat.emission_enabled = true
			mat.emission = Color(0.14, 0.52, 0.28)
			mat.emission_energy_multiplier = 0.28
			world_uv_scale = Vector3.ONE
		"light_halo":
			# Soft additive dusty volumetric glow around ceiling bulbs & dual spotlights
			mat.albedo_texture = _get_or_make_tex("light_halo", func(): return _make_light_halo_tex())
			mat.albedo_color = Color(0.62, 0.76, 0.36, 0.34)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			world_uv_scale = Vector3.ONE
		"light_halo_red":
			mat.albedo_texture = _get_or_make_tex("light_halo", func(): return _make_light_halo_tex())
			mat.albedo_color = Color(0.95, 0.16, 0.12, 0.40)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			world_uv_scale = Vector3.ONE
		"light_halo_cold":
			mat.albedo_texture = _get_or_make_tex("light_halo", func(): return _make_light_halo_tex())
			mat.albedo_color = Color(0.38, 0.76, 0.66, 0.32)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			world_uv_scale = Vector3.ONE
		"emissive_olive":
			mat.albedo_color = Color(0.76, 0.88, 0.44)
			mat.emission_enabled = true
			mat.emission = Color(0.70, 0.86, 0.38)
			mat.emission_energy_multiplier = 2.4
			world_uv_scale = Vector3.ONE
		"emissive_amber":
			mat.albedo_color = Color(0.84, 0.62, 0.22)
			mat.emission_enabled = true
			mat.emission = Color(0.84, 0.62, 0.22)
			mat.emission_energy_multiplier = 2.0
			world_uv_scale = Vector3.ONE
		"emissive_red":
			mat.albedo_color = Color(0.86, 0.18, 0.14)
			mat.emission_enabled = true
			mat.emission = Color(0.86, 0.18, 0.14)
			mat.emission_energy_multiplier = 2.8
			world_uv_scale = Vector3.ONE
		"emissive_cyan":
			mat.albedo_color = Color(0.42, 0.76, 0.68)
			mat.emission_enabled = true
			mat.emission = Color(0.42, 0.76, 0.68)
			mat.emission_energy_multiplier = 1.85
			world_uv_scale = Vector3.ONE
		"emissive_bio":
			mat.albedo_color = Color(0.30, 0.80, 0.42)
			mat.emission_enabled = true
			mat.emission = Color(0.24, 0.78, 0.38)
			mat.emission_energy_multiplier = 1.25
			world_uv_scale = Vector3.ONE
		"monster_eye_glint":
			# Single piercing pale cold eye/visor pinpoint in total darkness (FNAF 3 Ref 3)
			mat.albedo_color = Color(0.88, 0.98, 0.86)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			world_uv_scale = Vector3.ONE
		"lab_paper":
			# Aged lined/gridded scientific protocol sheet (floor clutter & taped glass notes)
			mat.albedo_texture = _get_or_make_tex("lab_paper", func(): return _make_lab_paper_tex())
			mat.albedo_color = Color(0.84, 0.86, 0.74)
			mat.roughness = 0.86
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"poster_biohazard":
			mat.albedo_texture = _get_or_make_tex("poster_biohazard", func(): return _make_lab_poster_tex(0))
			mat.albedo_color = Color(0.86, 0.88, 0.76)
			mat.roughness = 0.78
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"poster_acoustic":
			mat.albedo_texture = _get_or_make_tex("poster_acoustic", func(): return _make_lab_poster_tex(1))
			mat.albedo_color = Color(0.86, 0.88, 0.76)
			mat.roughness = 0.78
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"poster_vent_map":
			mat.albedo_texture = _get_or_make_tex("poster_vent_map", func(): return _make_lab_poster_tex(2))
			mat.albedo_color = Color(0.86, 0.88, 0.76)
			mat.roughness = 0.78
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"poster_protocol":
			mat.albedo_texture = _get_or_make_tex("poster_protocol", func(): return _make_lab_poster_tex(3))
			mat.albedo_color = Color(0.86, 0.88, 0.76)
			mat.roughness = 0.78
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			world_uv_scale = Vector3.ONE
		"metal":
			mat.albedo_texture = load("res://assets/textures/rusted_metal.png") as Texture2D
			mat.albedo_color = Color(0.68, 0.72, 0.64)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/rusted_metal_n.png") as Texture2D
			mat.roughness = 0.50
			mat.metallic = 0.74
			world_uv_scale = Vector3(0.55, 0.55, 0.55)
		"wood":
			mat.albedo_texture = load("res://assets/textures/dirty_wood.png") as Texture2D
			mat.albedo_color = Color(0.62, 0.65, 0.54)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/dirty_wood_n.png") as Texture2D
			mat.roughness = 0.86
			world_uv_scale = Vector3(0.5, 0.5, 0.5)
		_:
			mat.albedo_texture = load("res://assets/textures/concrete_wall.png") as Texture2D
			mat.albedo_color = Color(0.54, 0.58, 0.46)
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/concrete_wall_n.png") as Texture2D
			mat.normal_scale = 1.15
			mat.roughness = 0.90
			world_uv_scale = Vector3(0.36, 0.36, 0.36)

	mat.set_meta("world_uv_scale", world_uv_scale)
	if mat.albedo_texture != null or mat.normal_texture != null:
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_materials[mat_key] = mat
	return mat


static func _get_or_make_tex(key: String, builder: Callable) -> Texture2D:
	if _proc_textures.has(key):
		return _proc_textures[key] as Texture2D
	var prebaked_path := "res://assets/textures/proc/%s.png" % key
	if ResourceLoader.exists(prebaked_path):
		var prebaked := load(prebaked_path) as Texture2D
		if prebaked != null:
			_proc_textures[key] = prebaked
			return prebaked
	var tex: Texture2D = builder.call() as Texture2D
	_proc_textures[key] = tex
	return tex


static func _hash2(x: float, y: float) -> float:
	var n := sin(x * 127.1 + y * 311.7) * 43758.5453
	return n - floor(n)


static func _make_world_grime_noise_tex() -> ImageTexture:
	# 128x128 seamless 3-channel organic noise for zero-cost world-space anti-tiling shader:
	# R = smooth macro damp blotches, G = medium plaster mottle, B = sharp vertical drip columns
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Pre-generate seamless periodic grids for fast smooth interpolation
	var g4 := PackedFloat32Array()
	g4.resize(16)
	for i in range(16):
		g4[i] = _hash2(float(i % 4) + 1.3, float(i / 4) + 7.1)
	var g8 := PackedFloat32Array()
	g8.resize(64)
	for i in range(64):
		g8[i] = _hash2(float(i % 8) + 19.7, float(i / 8) + 3.9)
	var g16 := PackedFloat32Array()
	g16.resize(256)
	for i in range(256):
		g16[i] = _hash2(float(i % 16) + 41.2, float(i / 16) + 13.5)

	for y in range(sz):
		var fy := float(y) / float(sz)
		for x in range(sz):
			var fx := float(x) / float(sz)
			var n4 := _sample_grid_periodic(g4, 4, fx, fy)
			var n8 := _sample_grid_periodic(g8, 8, fx, fy)
			var n16 := _sample_grid_periodic(g16, 16, fx, fy)
			var r_ch := clampf(n4 * 0.62 + n8 * 0.28 + n16 * 0.10, 0.0, 1.0)
			var g_ch := clampf(n8 * 0.55 + n16 * 0.45, 0.0, 1.0)
			# Vertical drip column profile (high horizontal frequency, low vertical drift)
			var d1 := _sample_grid_periodic(g16, 16, fx, fy * 0.125)
			var d2 := _sample_grid_periodic(g8, 8, fx * 2.0 - floor(fx * 2.0), fy * 0.25)
			var b_ch := clampf(d1 * 0.60 + d2 * 0.40, 0.0, 1.0)
			img.set_pixel(x, y, Color(r_ch, g_ch, b_ch, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _sample_grid_periodic(grid: PackedFloat32Array, dim: int, fx: float, fy: float) -> float:
	var gx: float = fx * float(dim)
	var gy: float = fy * float(dim)
	var x0: int = floori(gx) % dim
	var y0: int = floori(gy) % dim
	var x1: int = (x0 + 1) % dim
	var y1: int = (y0 + 1) % dim
	var tx: float = gx - floorf(gx)
	var ty: float = gy - floorf(gy)
	var ux: float = tx * tx * (3.0 - 2.0 * tx)
	var uy: float = ty * ty * (3.0 - 2.0 * ty)
	var v00: float = grid[y0 * dim + x0]
	var v10: float = grid[y0 * dim + x1]
	var v01: float = grid[y1 * dim + x0]
	var v11: float = grid[y1 * dim + x1]
	return lerpf(lerpf(v00, v10, ux), lerpf(v01, v11, ux), uy)


static func _make_checker_floor_tex() -> ImageTexture:
	# 128x128 seamless weathered FNAF 3 laboratory checkerboard floor (4x4 tiles per repeat)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var tile_px := 32
	for y in range(sz):
		var ty := y / tile_px
		var ly := y % tile_px
		var ny := float(y) / float(sz)
		for x in range(sz):
			var tx := x / tile_px
			var lx := x % tile_px
			var nx := float(x) / float(sz)
			var is_light := ((tx + ty) % 2) == 0
			var grout := (lx <= 1 or lx >= tile_px - 1 or ly <= 1 or ly >= tile_px - 1)
			var grit := _hash2(float(x), float(y)) * 0.06
			var tile_var := (_hash2(float(tx + 3), float(ty + 7)) - 0.5) * 0.06
			var col: Color
			if grout:
				col = Color(0.035, 0.048, 0.038, 1.0)
			elif is_light:
				var base_v := clampf(0.66 + tile_var - grit, 0.45, 0.80)
				col = Color(base_v * 0.90, base_v * 0.98, base_v * 0.86, 1.0)
			else:
				var dark_v := clampf(0.095 + tile_var * 0.30 + grit * 0.35, 0.04, 0.16)
				col = Color(dark_v * 0.86, dark_v * 1.04, dark_v * 0.88, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_checker_floor_roughness_tex() -> ImageTexture:
	# Spatially varying wet/dry floor roughness (glossy puddles ~0.10, dusty tiles ~0.68)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var tile_px := 32
	for y in range(sz):
		var ly := y % tile_px
		var ny := float(y) / float(sz)
		for x in range(sz):
			var lx := x % tile_px
			var nx := float(x) / float(sz)
			var grout := (lx <= 1 or lx >= tile_px - 1 or ly <= 1 or ly >= tile_px - 1)
			# Seamless smooth puddle mask
			var w1 := sin(nx * TAU * 1.0 + 0.6) * cos(ny * TAU * 1.0 - 0.4)
			var w2 := sin((nx + ny) * TAU * 2.0 + 1.1) * 0.45
			var puddle := clampf((w1 + w2 + 0.25) * 0.95, 0.0, 1.0)
			var r_val := 0.86 if grout else lerpf(0.68, 0.10, smoothstep(0.32, 0.78, puddle))
			r_val = clampf(r_val + (_hash2(float(x * 2), float(y * 2)) - 0.5) * 0.08, 0.06, 0.92)
			img.set_pixel(x, y, Color(r_val, r_val, r_val, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_fnaf_lab_tile_wall_tex(base_tint: Color, seed_off: int) -> ImageTexture:
	# 128x128 clean micro-detail ceramic wall tiles (NO macro repeating drips; world shader handles all stains!)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var tile_px := 32
	for y in range(sz):
		var ty := y / tile_px
		var ly := y % tile_px
		for x in range(sz):
			var tx := x / tile_px
			var lx := x % tile_px
			var grout := (lx == 0 or lx == tile_px - 1 or ly == 0 or ly == tile_px - 1)
			var bevel := (lx == 1 or ly == 1)
			var tile_var := (_hash2(float(tx + seed_off), float(ty + seed_off * 3)) - 0.5) * 0.08
			var grit := (_hash2(float(x + seed_off), float(y)) - 0.5) * 0.06
			if grout:
				img.set_pixel(x, y, Color(0.035, 0.050, 0.038, 1.0))
			else:
				var shade := clampf(0.96 + tile_var + grit + (0.04 if bevel else 0.0), 0.72, 1.12)
				img.set_pixel(x, y, Color(
					clampf(base_tint.r * shade, 0.04, 0.95),
					clampf(base_tint.g * shade, 0.05, 0.95),
					clampf(base_tint.b * shade, 0.04, 0.95),
					1.0
				))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_fnaf_upper_wall_tex() -> ImageTexture:
	# 128x128 uniform micro-detail aged plaster/stucco (ZERO repeating vertical bands; world shader adds all organic stains!)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := float(y) / float(sz)
		for x in range(sz):
			var nx := float(x) / float(sz)
			var fine := 0.5 + 0.5 * (
				sin(nx * TAU * 7.0 + ny * TAU * 5.0) * 0.35
				+ cos(nx * TAU * 13.0 - ny * TAU * 11.0) * 0.35
				+ sin(nx * TAU * 23.0 + ny * TAU * 19.0) * 0.30
			)
			var grit := (_hash2(float(x * 3), float(y * 5)) - 0.5) * 0.11
			var v := clampf(0.62 + (fine - 0.5) * 0.10 + grit, 0.44, 0.78)
			img.set_pixel(x, y, Color(v * 0.90, v * 0.97, v * 0.76, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_crt_screen_tex(variant: int) -> ImageTexture:
	# 96x72 glowing green FNAF 3 CCTV monitor / diagnostic oscilloscope screen
	var w := 96
	var h := 72
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var fy := float(y) / float(h - 1)
		var scan := 0.84 if (y % 2 == 0) else 1.0
		for x in range(w):
			var fx := float(x) / float(w - 1)
			var col := Color(0.03, 0.09, 0.04, 1.0)
			if x <= 2 or x >= w - 3 or y <= 2 or y >= h - 3:
				col = Color(0.18, 0.45, 0.22, 1.0)
			elif variant == 0:
				# CCTV split-screen corridor feed + REC dot
				var mid_bar: bool = absi(x - w / 2) <= 1 or absi(y - h / 2) <= 1
				var n := _hash2(float(x), float(y)) * 0.14
				var room_luma := 0.12 + 0.18 * (1.0 - absf(fx - 0.5) * 1.4) + n
				col = Color(0.12, 0.38, 0.14, 1.0) if mid_bar else Color(room_luma * 0.55, room_luma * 1.05, room_luma * 0.50, 1.0)
				if x >= 7 and x <= 13 and y >= 7 and y <= 13:
					col = Color(0.88, 0.18, 0.14, 1.0) # REC red indicator
			else:
				# Scientific acoustic / EEG oscilloscope grid + glowing trace
				if (x % 12 == 0) or (y % 12 == 0):
					col = Color(0.08, 0.22, 0.16, 1.0)
				var wave_y := float(h) * 0.5 + sin(fx * 20.0) * 14.0 * sin(fx * PI) + cos(fx * 53.0) * 4.5
				if absf(float(y) - wave_y) < 1.9:
					col = Color(0.45, 0.96, 0.64, 1.0)
			img.set_pixel(x, y, Color(col.r * scan, col.g * scan, col.b * scan, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_server_face_tex() -> ImageTexture:
	# 64x128 dark industrial server / mainframe rack front with ventilated slots & blinking status LEDs
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var unit := y % 16
		var row_i := y / 16
		for x in range(w):
			var col := Color(0.05, 0.07, 0.06, 1.0)
			if unit <= 1 or unit >= 15:
				col = Color(0.02, 0.03, 0.02, 1.0)
			elif x >= 6 and x <= 38 and (unit == 5 or unit == 8 or unit == 11):
				col = Color(0.02, 0.025, 0.02, 1.0)
			elif x >= 44 and x <= 58 and unit >= 5 and unit <= 10:
				if (x == 46 or x == 51 or x == 56) and unit >= 6 and unit <= 8:
					var hval := _hash2(float(x), float(row_i * 7))
					if hval > 0.72:
						col = Color(0.85, 0.22, 0.14, 1.0)
					elif hval > 0.30:
						col = Color(0.32, 0.92, 0.44, 1.0)
					else:
						col = Color(0.86, 0.66, 0.18, 1.0)
				else:
					col = Color(0.08, 0.11, 0.09, 1.0)
			else:
				col = Color(0.08, 0.10, 0.09, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_chalkboard_tex() -> ImageTexture:
	# 128x80 dusty green-slate scientific blackboard with chalk acoustic equations & ring map sketch
	var w := 128
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var dust := (_hash2(float(x / 2), float(y / 2)) - 0.5) * 0.05
			var col := Color(0.065 + dust, 0.11 + dust, 0.08 + dust, 1.0)
			# Chalk wave & schematic lines
			if y >= 14 and y <= 64 and x >= 10 and x <= 60:
				var cy := 38.0 + sin(float(x) * 0.28) * 14.0
				if absf(float(y) - cy) < 1.3 or y == 38 or x == 12:
					col = Color(0.68, 0.72, 0.62, 1.0)
			elif x >= 72 and x <= 116 and y >= 14 and y <= 66:
				# Chalk text/formula lines
				if (y % 9 == 0) and ((x / 5 + y) % 4 != 0):
					col = Color(0.62, 0.68, 0.56, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_checker_dado_tex() -> ImageTexture:
	# 64x64 miniature black-and-dirty-sage checkerboard ceramic wall stripe (FNAF 3 Ref 3)
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var cell := 16
	for y in range(sz):
		var cy := y / cell
		var ly := y % cell
		for x in range(sz):
			var cx := x / cell
			var lx := x % cell
			var grout := (lx == 0 or ly == 0)
			var is_light := ((cx + cy) % 2) == 0
			var grime := (_hash2(float(x + 9), float(y + 17)) - 0.5) * 0.08
			if grout:
				img.set_pixel(x, y, Color(0.03, 0.04, 0.03, 1.0))
			elif is_light:
				var v := clampf(0.76 + grime, 0.58, 0.86)
				img.set_pixel(x, y, Color(v * 0.90, v * 0.98, v * 0.86, 1.0))
			else:
				var d := clampf(0.07 + grime * 0.3, 0.03, 0.14)
				img.set_pixel(x, y, Color(d * 0.85, d * 1.05, d * 0.85, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_wet_puddle_tex() -> ImageTexture:
	var sz := 96
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var ang := atan2(ny, nx)
			var r := sqrt(nx * nx + ny * ny)
			var wob := 0.18 * sin(ang * 2.0 + 0.5) + 0.12 * cos(ang * 4.0 - 1.1) + 0.06 * sin(ang * 7.0)
			var dist := r + wob
			var alpha := clampf((0.82 - dist) / 0.28, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			# Subtle sheen variation inside puddle
			var rim := 0.75 + 0.25 * clampf(1.0 - r * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(rim, rim, rim, alpha))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_grime_drip_tex() -> ImageTexture:
	var w := 64
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var fy := float(y) / float(h - 1) # 0 top -> 1 bottom
		for x in range(w):
			var fx := float(x) / float(w - 1)
			var edge_x := sin(fx * PI)
			var fingers := 0.5 + 0.5 * (sin(fx * TAU * 4.0 + 0.7) * 0.5 + cos(fx * TAU * 9.0 - 1.3) * 0.5)
			var max_len := clampf(0.32 + fingers * 0.64, 0.15, 0.98)
			var v_fade := clampf((max_len - fy) / 0.35, 0.0, 1.0)
			var top_boost := clampf(1.0 - fy * 1.4, 0.0, 1.0)
			var alpha := clampf((v_fade * (0.45 + 0.55 * fingers) + top_boost * 0.45) * pow(edge_x, 0.65), 0.0, 0.92)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_ribbed_duct_tex() -> ImageTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var rib := 0.5 + 0.5 * sin((float(y) / float(h)) * TAU * 8.0)
		var v := lerpf(0.18, 0.78, pow(rib, 1.3))
		for x in range(w):
			var grime := (_hash2(float(x), float(y)) - 0.5) * 0.08
			var g := clampf(v + grime, 0.08, 0.90)
			img.set_pixel(x, y, Color(g * 0.90, g * 0.98, g * 0.88, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_light_halo_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ny := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var nx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = pow(a, 2.35)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_lab_paper_tex() -> ImageTexture:
	var w := 64
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var aged := 0.68 - 0.14 * _hash2(float(x / 2), float(y / 2))
			var col := Color(aged * 0.96, aged * 0.98, aged * 0.82, 1.0)
			# Subtle horizontal data rows + header bar + red stamp block
			if y >= 8 and y <= 13 and x >= 8 and x <= w - 10:
				col = Color(0.16, 0.22, 0.15, 1.0)
			elif y > 18 and y < h - 12 and (y % 6 == 0) and x >= 8 and x <= w - 12:
				if _hash2(float(x / 5), float(y)) > 0.22:
					col = Color(0.24, 0.28, 0.22, 1.0)
			elif x >= w - 20 and x <= w - 9 and y >= h - 18 and y <= h - 10:
				col = Color(0.55, 0.16, 0.12, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _make_lab_poster_tex(variant: int) -> ImageTexture:
	# 96x128 aged НИИ-07 Soviet scientific safety / acoustic / duct schematic posters
	var w := 96
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var fy := float(y) / float(h - 1)
		for x in range(w):
			var fx := float(x) / float(w - 1)
			var edge := minf(minf(fx, 1.0 - fx), minf(fy, 1.0 - fy))
			var stain := 0.5 + 0.5 * sin(fx * 9.0 + fy * 7.0 + float(variant) * 2.1)
			var grit := (_hash2(float(x + variant * 13), float(y)) - 0.5) * 0.08
			var paper_v := clampf(0.54 - stain * 0.16 - (1.0 - smoothstep(0.0, 0.12, edge)) * 0.18 + grit, 0.12, 0.72)
			var col := Color(paper_v * 0.94, paper_v * 0.98, paper_v * 0.76, 1.0)

			# Outer industrial frame
			if x <= 3 or x >= w - 4 or y <= 3 or y >= h - 4:
				col = Color(0.08, 0.11, 0.08, 1.0)
			elif x == 6 or x == w - 7 or y == 6 or y == h - 7:
				col = Color(0.18, 0.23, 0.16, 1.0)

			# Header band
			if y >= 10 and y <= 25 and x >= 9 and x <= w - 10:
				if variant == 0:
					col = Color(0.48, 0.14, 0.10, 1.0) # Biohazard red header
				elif variant == 1:
					col = Color(0.14, 0.26, 0.18, 1.0) # Acoustic green-slate header
				elif variant == 2:
					col = Color(0.18, 0.24, 0.26, 1.0) # Vent blueprint header
				else:
					col = Color(0.46, 0.34, 0.12, 1.0) # Caution amber header
				if (y == 16 or y == 19) and x >= 16 and x <= w - 17 and (x % 5 != 0):
					col = Color(0.76, 0.78, 0.64, 1.0)

			# Central graphic motif per variant
			var cx := float(x - w / 2) / 28.0
			var cy := float(y - 66) / 28.0
			var r := sqrt(cx * cx + cy * cy)
			var ang := atan2(cy, cx)
			if variant == 0:
				# Biohazard / Quarantine warning trefoil inside triangle/circle
				if r > 0.20 and r < 0.88:
					var ring := absf(r - 0.56) < 0.15
					var gap := absf(sin(ang * 1.5)) < 0.24
					if (ring and not gap) or (r < 0.30 and r > 0.17):
						col = Color(0.10, 0.12, 0.09, 1.0)
				if absf(r - 0.92) < 0.06:
					col = Color(0.46, 0.13, 0.10, 1.0)
			elif variant == 1:
				# Acoustic Decibel / Echolocator chart (oscilloscope grid + waveform)
				if x >= 12 and x <= w - 13 and y >= 34 and y <= 96:
					col = Color(0.08, 0.13, 0.09, 1.0)
					if (x % 10 == 0) or (y % 10 == 0):
						col = Color(0.14, 0.24, 0.16, 1.0)
					var wave_y := 65.0 + sin(fx * 22.0) * 18.0 * sin(fx * PI) + cos(fx * 47.0) * 6.0
					if absf(float(y) - wave_y) < 1.8:
						col = Color(0.48, 0.76, 0.42, 1.0)
			elif variant == 2:
				# Underground Ventilation & Sector schematic blueprint
				if x >= 12 and x <= w - 13 and y >= 34 and y <= 96:
					col = Color(0.11, 0.17, 0.15, 1.0)
					var on_ring := (absf(cx) > 0.55 and absf(cx) < 0.72 and absf(cy) < 0.72) or (absf(cy) > 0.55 and absf(cy) < 0.72 and absf(cx) < 0.72)
					var on_core := (absf(cx) < 0.28 and absf(cy) < 0.28)
					if on_ring or on_core:
						col = Color(0.58, 0.68, 0.52, 1.0)
			else:
				# Quarantine Hazard Stripes + Protocol Block
				if y >= 34 and y <= 50 and x >= 10 and x <= w - 11:
					var stripe := ((x + y) / 8) % 2 == 0
					col = Color(0.54, 0.42, 0.12, 1.0) if stripe else Color(0.08, 0.10, 0.07, 1.0)
				elif y >= 58 and y <= 94 and x >= 14 and x <= w - 15:
					if (y % 7 == 0 or y % 7 == 1) and ((x / 4 + y) % 5 != 0):
						col = Color(0.15, 0.18, 0.14, 1.0)

			# Footer stencil lines
			if y >= 104 and y <= 118 and x >= 12 and x <= w - 13:
				if (y == 107 or y == 113) and (x % 7 != 0):
					col = Color(0.14, 0.17, 0.13, 1.0)

			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
