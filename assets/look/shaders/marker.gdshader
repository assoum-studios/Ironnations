shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float t = 0.0;
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float fw = fwidth(r);
	float R = mix(0.95, 0.48, smoothstep(0.0, 0.45, t));
	float ring = smoothstep(R - 0.09 - fw, R - 0.09 + fw, r) * (1.0 - smoothstep(R - fw, R + fw, r));
	float a = abs(mod(atan(q.y, q.x) + 0.7854, 1.5708) - 0.7854);
	float tri = step(a * r * 2.6, max(r - R * 0.35, 0.0) * 0.8) * step(r, R * 0.75) * step(R * 0.35, r);
	ALBEDO = mix(color.rgb, vec3(1.0), 0.25);
	ALPHA = max(ring, tri) * (1.0 - smoothstep(0.55, 1.0, t));
}
