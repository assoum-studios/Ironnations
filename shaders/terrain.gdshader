// Terrain: vertex-coloured ground with two scales of detail noise.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float detail_strength = 0.28;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d1 = texture(detail_tex, world_pos.xz * 0.045).r;
	float d2 = texture(detail_tex, world_pos.xz * 0.23).r;
	// Vertex colours are authored in sRGB; lighting works in linear space.
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	c *= (1.0 - detail_strength * 0.5) + detail_strength * d1;
	c *= 0.93 + 0.14 * d2;
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
