shader_type canvas_item;
render_mode unshaded;

// Alpha comes solely from the animated rescue layer, independent of world depth.
// Unrolled constant taps (zero loops or trig) keep register pressure low on mobile GLES3 compilers.
uniform float pulse = 0.0;

void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE;
	vec2 r1 = d * 1.55;
	vec2 r1d = d * 1.096;
	vec2 r2 = d * 3.5;

	float center = texture(TEXTURE, UV).a;
	float rim = max(
		max(texture(TEXTURE, UV + vec2(r1.x, 0.0)).a, texture(TEXTURE, UV - vec2(r1.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, r1.y)).a, texture(TEXTURE, UV - vec2(0.0, r1.y)).a)
	);
	rim = max(rim, max(
		max(texture(TEXTURE, UV + r1d).a, texture(TEXTURE, UV - r1d).a),
		max(texture(TEXTURE, UV + vec2(r1d.x, -r1d.y)).a, texture(TEXTURE, UV + vec2(-r1d.x, r1d.y)).a)
	));

	float halo = (
		texture(TEXTURE, UV + vec2(r2.x, 0.0)).a +
		texture(TEXTURE, UV - vec2(r2.x, 0.0)).a +
		texture(TEXTURE, UV + vec2(0.0, r2.y)).a +
		texture(TEXTURE, UV - vec2(0.0, r2.y)).a
	) * 0.25;

	float edge = max(0.0, rim - center);
	vec3 tint = mix(vec3(1.0, 0.17, 0.045), vec3(1.0, 0.83, 0.48), edge);
	float alpha = clamp(edge + center * (0.30 + pulse * 0.12) + halo * (1.0 - center) * 0.58, 0.0, 1.0);
	COLOR = vec4(tint, alpha);
}
