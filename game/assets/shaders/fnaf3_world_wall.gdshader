shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Ultra-Fast Texture-Driven World-Space Anti-Tiling Shader (Zero procedural fBM loops in fragment!)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D world_grime_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float base_roughness : hint_range(0.05, 1.0) = 0.84;
uniform float use_roughness_tex : hint_range(0.0, 1.0) = 0.0;
uniform float base_metallic : hint_range(0.0, 1.0) = 0.05;
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;

uniform float grime_strength : hint_range(0.0, 1.0) = 0.46;
uniform float drip_strength : hint_range(0.0, 1.0) = 0.36;
uniform float seam_ao_strength : hint_range(0.0, 1.0) = 0.32;
uniform float is_horizontal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 grime_tint : source_color = vec3(0.06, 0.09, 0.05);

varying vec3 v_world_pos;
varying vec2 v_wuv_a;
varying vec2 v_wuv_b;
varying float v_is_vert;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_is_vert = (is_horizontal < 0.5 && wn.y <= 0.65) ? 1.0 : 0.0;

	vec2 w_uv;
	if (v_is_vert < 0.5) {
		w_uv = v_world_pos.xz;
	} else if (wn.x > 0.5) {
		w_uv = vec2(v_world_pos.z + v_world_pos.x * 0.37, v_world_pos.y);
	} else {
		w_uv = vec2(v_world_pos.x + v_world_pos.z * 0.37, v_world_pos.y);
	}
	// Two coprime world-space scales (repeats only every >54m!)
	v_wuv_a = w_uv * 0.083 + vec2(0.13, 0.27);
	v_wuv_b = w_uv * 0.211 + vec2(0.61, 0.43);
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * albedo_tint.rgb;

	// 2 ultra-fast hardware texture lookups replace 48+ procedural hash/noise ops!
	// R = macro organic blotch, G = medium plaster mottle, B = vertical drip columns
	vec3 n_a = texture(world_grime_tex, v_wuv_a).rgb;
	vec3 n_b = texture(world_grime_tex, v_wuv_b).rgb;

	float patch_mask = smoothstep(0.28, 0.78, n_a.r * 0.64 + n_b.g * 0.36);

	// Subtle organic wall-to-wall hue/value drift
	vec3 drift_tint = mix(vec3(0.92, 0.99, 0.88), vec3(1.05, 0.98, 0.84), n_a.g);
	col *= mix(vec3(1.0), drift_tint, 0.42);

	float y = v_world_pos.y;
	float d_col = smoothstep(0.46, 0.84, n_a.b * 0.55 + n_b.b * 0.45);
	float len_top = 0.45 + 1.35 * n_a.g;
	float drip_top = smoothstep(3.46 - len_top, 3.38, y) * d_col;
	float len_mid = 0.25 + 0.78 * n_b.r;
	float drip_mid = smoothstep(1.42 - len_mid, 1.38, y) * step(y, 1.44) * d_col;
	float drip_mask = max(drip_top, drip_mid * 0.85) * v_is_vert;

	float ceil_ao = smoothstep(2.92, 3.48, y);
	float floor_ao = 1.0 - smoothstep(0.06, 0.52, y);
	float dado_ao = clamp(1.0 - abs(y - 1.47) * 5.2, 0.0, 1.0) * 0.48;
	float wall_ao = max(max(ceil_ao, floor_ao * 0.85), dado_ao);
	float horiz_wear = smoothstep(0.36, 0.76, n_a.r * 0.7 + n_b.r * 0.3) * 0.35;
	float seam_ao = mix(horiz_wear, wall_ao, v_is_vert);

	float total_grime = clamp(patch_mask * grime_strength + drip_mask * drip_strength + seam_ao * seam_ao_strength, 0.0, 0.80);
	col = mix(col, col * 0.34 + grime_tint * 0.66, total_grime);

	float r_tex = mix(1.0, texture(roughness_tex, UV).r, use_roughness_tex);
	float wet_var = smoothstep(0.42, 0.78, n_b.g) * 0.22 + drip_mask * 0.16;

	ALBEDO = col;
	ROUGHNESS = clamp(base_roughness * r_tex - wet_var + (1.0 - patch_mask) * 0.05, 0.06, 0.98);
	METALLIC = base_metallic;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
}
