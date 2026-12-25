// Ground: painted grass, dirt, rock and river bed blended by height, plus a "wear" map
// that turns the grass into trodden paths and paving around buildings.
// Vertex colour = weights: r dirt, g rock, b river bed/sand, a forest floor. UV2.x = dry tint.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_arr : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_tex : hint_default_black, filter_linear, repeat_disable;
uniform float map_half = 128.0;

varying vec3 w_pos;
varying vec4 v_w;
varying float v_dry;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_w = COLOR;
	v_dry = UV2.x;
}

float blend_w(float w, float h, float sharp) {
	return clamp((w - 0.5 + (h - 0.45) * 0.55) * sharp + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = w_pos.xz;
	float n1 = texture(noise_tex, p * 0.011).r;
	float n2 = texture(noise_tex, p * 0.047 + 0.37).r;
	vec2 wear = texture(wear_tex, p / (2.0 * map_half) + 0.5).rg;

	vec3 g1 = texture(albedo_arr, vec3(p * 0.190, 7.0)).rgb;
	vec3 g2 = texture(albedo_arr, vec3(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.083, 7.0)).rgb;
	vec3 col = mix(g1, g2, 0.42);
	// large soft patches: fresh, golden and dark grass
	float gold = smoothstep(0.40, 0.72, n1 * 0.65 + n2 * 0.35 + (v_dry - 0.5) * 0.25);
	col *= mix(vec3(0.80, 0.84, 0.66), vec3(1.20, 0.96, 0.66), gold) * (0.72 + 0.50 * n2);
	col *= mix(vec3(1.0), vec3(0.62, 0.62, 0.50), v_w.a);
	vec3 nt = texture(normal_arr, vec3(p * 0.190, 7.0)).rgb;

	vec3 d = texture(albedo_arr, vec3(p * 0.240, 6.0)).rgb;
	float dh = dot(d, vec3(0.6)) * 1.2;
	float worn = max(wear.r, v_w.r) + (n2 - 0.5) * 0.35 * step(0.02, wear.r + v_w.r);
	float natural = smoothstep(0.70, 0.86, texture(noise_tex, p * 0.029 + 0.71).r) * 0.62;
	float wd = blend_w(max(worn, natural), dh, 2.4);
	vec3 dn = texture(normal_arr, vec3(p * 0.240, 6.0)).rgb;
	col = mix(col, d * vec3(1.05, 1.0, 0.92) * (0.85 + 0.3 * n2), wd);
	nt = mix(nt, dn, wd);

	float rw = max(v_w.g, 0.0);
	if (rw + v_w.b + wear.g > 0.01) {
		vec3 r = texture(albedo_arr, vec3(p * 0.150, 5.0)).rgb;
		float wr = blend_w(rw, dot(r, vec3(0.5)), 3.0);
		col = mix(col, r * vec3(1.02, 0.98, 0.90), wr);
		float wb = blend_w(v_w.b, dh, 2.2);
		col = mix(col, d * vec3(0.70, 0.66, 0.55), wb);
		vec3 c = texture(albedo_arr, vec3(p * 0.36, 4.0)).rgb;
		float wc = blend_w(wear.g, dot(c, vec3(0.42)), 3.2);
		col = mix(col, c * vec3(1.05, 1.0, 0.90), wc);
		nt = mix(nt, texture(normal_arr, vec3(p * 0.36, 4.0)).rgb, wc);
	}
	vec3 nw = normalize(vec3((nt.x * 2.0 - 1.0) * 0.8, 1.0, -(nt.y * 2.0 - 1.0) * 0.8));
	vec3 base = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(base.x + nw.x, base.y, base.z + nw.z)), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
