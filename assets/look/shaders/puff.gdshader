// Smoke, dust and fire sprites. custom = (sprite 0-3, rotation, fire 0/1, -), colour = tint + alpha.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 cu;
varying vec4 col;
void vertex() {
	cu = INSTANCE_CUSTOM;
	col = COLOR;
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float s = length(MODEL_MATRIX[0].xyz);
	float a = cu.y;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * (v + vec4(q, 0.0, 0.0));
}
void fragment() {
	vec2 cell = vec2(mod(cu.x, 2.0), floor(cu.x / 2.0));
	vec4 t = texture(puff_tex, (UV + cell) * 0.5);
	float a = t.a * col.a;
	vec3 smoke = col.rgb * (0.55 + 0.75 * t.r);
	vec3 fire = mix(vec3(1.6, 0.35, 0.04), vec3(2.6, 1.7, 0.55), smoothstep(0.35, 0.95, t.a * t.r)) * col.rgb;
	ALBEDO = mix(smoke, fire, cu.z) * a;
	ALPHA = a * mix(1.0, 0.15, cu.z);
}
