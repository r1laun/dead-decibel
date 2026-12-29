shader_type canvas_item;
render_mode unshaded;

// Alpha comes solely from the animated rescue layer, independent of world depth.
uniform float pulse = 0.0;
void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE;
	float center = texture(TEXTURE, UV).a;
	float rim = 0.0;
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.78539816;
		vec2 offset = vec2(cos(angle), sin(angle)) * d;
		float a = texture(TEXTURE, UV + offset * 1.55).a;
		rim = max(rim, a);
		halo += texture(TEXTURE, UV + offset * 3.6).a * 0.125;
	}
	float edge = max(0.0, rim - center);
	vec3 tint = mix(vec3(1.0, 0.17, 0.045), vec3(1.0, 0.83, 0.48), edge);
	COLOR = vec4(tint, clamp(edge + center * (0.30 + pulse * 0.12) + halo * (1.0-center) * 0.58, 0.0, 1.0));
}
