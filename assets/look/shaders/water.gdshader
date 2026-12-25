// River: clear, moving water with foam along the banks. UV.x along, UV.y across (0..1).
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 w_pos;

void vertex() { w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float side = min(UV.y, 1.0 - UV.y) * 2.0;
	vec2 f = vec2(UV.x * 1.4 - TIME * 0.10, UV.y * 1.1);
	float a = texture(noise_tex, f).r;
	float b = texture(noise_tex, f * vec2(2.3, 2.9) + vec2(-TIME * 0.09, 0.3)).r;
	float c = texture(noise_tex, w_pos.xz * 0.16 + vec2(TIME * 0.03, -TIME * 0.02)).r;
	float rip = a * 0.45 + b * 0.35 + c * 0.20;
	vec3 deep = vec3(0.045, 0.165, 0.235);
	vec3 shallow = vec3(0.17, 0.36, 0.38);
	vec3 col = mix(shallow, deep, smoothstep(0.15, 0.9, side + (rip - 0.5) * 0.4));
	col *= 0.8 + rip * 0.55;
	float bank = smoothstep(0.34, 0.10, side + (b - 0.5) * 0.35);
	float streak = smoothstep(0.60, 0.72, a * 0.55 + b * 0.45) * 0.75;
	float foam = clamp(max(bank * smoothstep(0.35, 0.6, b), streak), 0.0, 1.0);
	col = mix(col, vec3(0.82, 0.90, 0.88), foam);
	vec2 g = vec2(dFdx(rip), dFdy(rip)) * 7.0;
	NORMAL = normalize(NORMAL + vec3(-g.x, -g.y, 0.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.10, 0.6, foam);
	SPECULAR = 0.55;
	ALPHA = smoothstep(0.0, 0.16, side) * mix(0.86, 0.96, foam);
}
