shader_type canvas_item;

// DEAD DECIBEL x FNAF 3 Atmospheric Horror Post-Process (Single-Tap Fast / Retina & Mobile Optimized)
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float time_sec = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.5) = 0.54;
uniform float olive_grade : hint_range(0.0, 1.0) = 0.38;
uniform float grain_amount : hint_range(0.0, 0.15) = 0.026;
uniform float scanline_amount : hint_range(0.0, 0.25) = 0.040;
uniform float contrast_boost : hint_range(0.8, 1.6) = 1.09;
uniform float shadow_crush : hint_range(0.0, 0.12) = 0.006;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.0010;
uniform float tension : hint_range(0.0, 1.0) = 0.0;
uniform float reduce_motion : hint_range(0.0, 1.0) = 0.0;

uniform float visor_damage : hint_range(0.0, 1.0) = 0.0;

float signal_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// A leaking perimeter seal and two permanent, forked fractures in the visor.
float fissure(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
	return 1.0 - smoothstep(.0002, .0017, length(p - a - d * t));
}

vec3 cracked_visor(vec3 base, vec2 uv, float edge) {
	vec2 p = uv.x < .5 ? uv : 1.0 - uv;
	p.y += .14 * step(.5, uv.x);
	vec2 a = vec2(.048, .31);
	vec2 b = vec2(.078, .33);
	float crack = fissure(p, vec2(-.01, .23), a) + fissure(p, a, b)
		+ fissure(p, b, vec2(.15, .46)) + fissure(p, a, vec2(.062, .41))
		+ fissure(p, b, vec2(.097, .27));
	float pulse = .5 + .5 * sin(time_sec * 4.7) * (1.0 - reduce_motion);
	float seal = (1.0 - smoothstep(.0, .17, edge)) * visor_damage;
	vec3 resin = vec3(.27 + .09 * pulse, .046, .016);
	return mix(base, resin, seal * (.53 + .22 * pulse))
		+ vec3(.84, .77, .58) * min(crack, 1.0) * seal;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv * 2.0 - 1.0;

	// Single-tap fast path during normal exploration; 3-tap chromatic aberration only during active chase tension!
	vec3 col;
	if (tension > 0.05 && reduce_motion < 0.5) {
		float r2 = dot(centered, centered);
		vec2 ca_off = centered * r2 * chromatic_aberration * (1.0 + tension * 1.8);
		col.r = texture(screen_texture, clamp(uv + ca_off, vec2(0.001), vec2(0.999))).r;
		col.g = texture(screen_texture, uv).g;
		col.b = texture(screen_texture, clamp(uv - ca_off, vec2(0.001), vec2(0.999))).b;
	} else {
		col = texture(screen_texture, uv).rgb;
	}

	// 1. Filmic shadow crush + red-protected desaturation
	col = max(col - vec3(shadow_crush), vec3(0.0)) * (1.0 / max(1.0 - shadow_crush, 0.001));
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float red_dom = clamp((col.r - max(col.g, col.b)) * 2.4, 0.0, 1.0);
	col = mix(col, vec3(luma), mix(0.28, 0.05, red_dom));

	// 2. Sickly FNAF 3 olive-green split-tone
	float mid_mask = smoothstep(0.04, 0.55, luma) * (1.0 - smoothstep(0.65, 1.0, luma));
	vec3 graded = col * mix(vec3(1.0), vec3(0.86, 1.02, 0.68), mid_mask * 0.72 + 0.28);
	graded += vec3(0.014, 0.025, 0.011) * (1.0 - smoothstep(0.0, 0.24, luma));
	col = mix(col, graded, olive_grade * (1.0 - red_dom * 0.72));
	col = clamp((col - 0.14) * contrast_boost + 0.14, vec3(0.0), vec3(1.0));

	// 3. Branchless zero-trig CCTV scanlines + cheap film grain
	float scan_line = step(0.5, fract(FRAGCOORD.y * 0.3333));
	col *= 1.0 - scan_line * scanline_amount * (1.0 + tension * 0.8) * (1.0 - reduce_motion * 0.45);

	float grain_t = floor(time_sec * 18.0) * (1.0 - reduce_motion);
	vec2 gp = floor(FRAGCOORD.xy * 0.5) + vec2(grain_t * 17.13, grain_t * 9.71);
	float n = fract(sin(dot(gp, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	col += vec3(n) * grain_amount * (1.0 + tension * 0.6) * mix(1.35, 0.45, smoothstep(0.05, 0.55, luma));

	// 4. Hybrid FNAF 3 horror vignette
	float vig_d = mix(length(centered * vec2(1.08, 0.96)), max(abs(centered.x), abs(centered.y)), 0.32);
	float vig_factor = 1.0 - clamp(smoothstep(0.42, 1.24, vig_d) * vignette_strength * (1.0 + tension * 0.22), 0.0, 0.92);
	col = mix(vec3(0.008, 0.014, 0.007), col, vig_factor);

	float edge = min(uv.x, 1.0 - uv.x);
	if (visor_damage > 0.0 && edge < .18) {
		col = cracked_visor(col, uv, edge);
	}
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
