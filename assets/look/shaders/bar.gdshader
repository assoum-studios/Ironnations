// Health bars: one framed, billboarded quad per unit. custom.x = health 0..1, colour = team.
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
varying flat float hp;
varying vec3 team;
void vertex() {
	hp = INSTANCE_CUSTOM.x;
	team = pow(COLOR.rgb, vec3(2.2));
	vec3 c = MODEL_MATRIX[3].xyz;
	vec4 v = VIEW_MATRIX * vec4(c, 1.0);
	float s = length(MODEL_MATRIX[0].xyz) * mix(1.0, -v.z / 40.0, 0.5);
	POSITION = PROJECTION_MATRIX * (v + vec4(VERTEX.xy * s, 0.0, 0.0));
}
void fragment() {
	vec2 p = UV;
	float edge = 0.055;
	vec3 fill = mix(vec3(0.80, 0.07, 0.03), mix(vec3(0.95, 0.55, 0.05), vec3(0.24, 0.72, 0.10), smoothstep(0.45, 0.75, hp)), smoothstep(0.18, 0.45, hp));
	fill *= 1.25 - 0.65 * p.y;
	vec2 b = vec2(0.03, 0.22);
	bool inside = p.x > b.x && p.x < 1.0 - b.x && p.y > b.y && p.y < 1.0 - b.y;
	float x = (p.x - b.x) / (1.0 - 2.0 * b.x);
	vec3 c = vec3(0.012, 0.012, 0.016);
	if (inside) { c = x < 0.13 ? team : ((x - 0.15) / 0.85 < hp && x > 0.15 ? fill : vec3(0.03)); }
	ALBEDO = c;
	ALPHA = inside ? 1.0 : 0.82;
}
