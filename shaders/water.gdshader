// Shallow river water: translucent, gently scrolling, brighter towards the banks.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.20, 0.45, 0.55, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.45, 0.70, 0.70, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.93, 0.85, 1.0);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float flow_speed = 0.06;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.x runs along the river, UV.y across it (0..1).
	float edge = smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
	vec2 flow = vec2(UV.x * 0.08 - TIME * flow_speed, UV.y * 0.6);
	float n1 = texture(noise_tex, world_pos.xz * 0.06 + vec2(TIME * 0.015, 0.0)).r;
	float n2 = texture(noise_tex, flow).r;
	float ripple = n1 * 0.6 + n2 * 0.4;
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, edge * 0.8);
	float foam = smoothstep(0.62, 0.78, ripple) * 0.45 + (1.0 - edge) * 0.35 * smoothstep(0.4, 0.7, n2);
	col = mix(col, foam_color.rgb, clamp(foam, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	ALPHA = mix(0.0, 0.82, smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.82, UV.y)) * (0.75 + 0.25 * edge);
}
