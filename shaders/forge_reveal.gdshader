// Forged wordmark reveal (brief 16.1): letters are struck left to right,
// glow molten orange, then cool into iron.
shader_type canvas_item;

uniform float t = 0.0;
uniform float strike_start = 0.25;
uniform float strike_span = 1.2;
uniform float cool_time = 1.35;
uniform vec4 hot_color : source_color = vec4(1.0, 0.52, 0.10, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float strike = strike_start + UV.x * strike_span;
	float since = t - strike;
	float shown = smoothstep(0.0, 0.07, since);
	float heat = 1.0 - clamp(since / cool_time, 0.0, 1.0);
	heat = heat * heat;
	float lum = dot(tex.rgb, vec3(0.3, 0.59, 0.11));
	vec3 hot = hot_color.rgb * (1.3 + 1.8 * lum) + vec3(1.0, 0.92, 0.65) * smoothstep(0.8, 1.0, heat) * 0.7;
	vec3 col = mix(tex.rgb, hot, heat * 0.92);
	COLOR = vec4(col, tex.a * shown);
}
