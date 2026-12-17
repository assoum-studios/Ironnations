// Diagonal light sweep across the studio logo.
shader_type canvas_item;
uniform float sweep = -0.5;
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float d = (UV.x + UV.y * 0.5) - sweep;
	float band = smoothstep(0.12, 0.0, abs(d));
	COLOR = vec4(tex.rgb + vec3(band * 0.45), tex.a) * COLOR;
}
