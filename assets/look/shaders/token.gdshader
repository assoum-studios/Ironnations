// Small round badge floating over own workers, so they never read as soldiers.
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform sampler2D icon : source_color, filter_linear_mipmap;
void vertex() {
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float s = mix(1.0, -v.z / 40.0, 0.6);
	POSITION = PROJECTION_MATRIX * (v + vec4(VERTEX.xy * s, 0.0, 0.0));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float fw = fwidth(r);
	vec4 t = texture(icon, (UV - 0.5) * 1.35 + 0.5);
	vec3 c = mix(vec3(0.010, 0.014, 0.024), t.rgb, t.a * step(r, 0.80));
	c = mix(c, vec3(0.78, 0.52, 0.16), smoothstep(0.82 - fw, 0.82 + fw, r));
	ALBEDO = c;
	ALPHA = (1.0 - smoothstep(0.98 - fw, 0.98 + fw, r)) * 0.95;
}
