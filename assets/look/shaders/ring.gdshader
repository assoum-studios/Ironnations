// Rings under units and buildings. Instance colour = ring colour, custom.x = 0 team disc, 1 selected.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
varying flat float sel;
varying vec4 col;
void vertex() { sel = INSTANCE_CUSTOM.x; col = vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a); }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float fw = fwidth(r);
	float line = smoothstep(0.80 - fw, 0.80 + fw, r) * (1.0 - smoothstep(0.93 - fw, 0.93 + fw, r));
	float glow = smoothstep(0.35, 0.88, r) * (1.0 - smoothstep(0.90, 1.0, r));
	float thin = smoothstep(0.84 - fw, 0.84 + fw, r) * (1.0 - smoothstep(0.95 - fw, 0.95 + fw, r));
	vec3 bright = mix(col.rgb * 1.3, vec3(1.0), 0.32);
	ALBEDO = mix(col.rgb, mix(col.rgb, bright, line), sel);
	ALPHA = mix(max(thin * 0.80, glow * 0.30), max(line, glow * 0.45), sel) * col.a;
}
