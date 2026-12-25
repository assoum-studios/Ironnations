// Shared by buildings, props, rocks and trees. One texture array holds every surface, so
// a whole building is a single draw call. UV = tiling, UV2.x = layer (0-7 texture array,
// 8 = leaf atlas, 9 = plain colour, 10 = glowing), UV2.y = baked occlusion,
// COLOR = tint (rgb) and team mask (a), CUSTOM0 = metal, roughness, wind.
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_arr : filter_linear_mipmap, repeat_enable;
instance uniform vec3 team_color : source_color = vec3(0.18, 0.43, 0.87);

varying vec3 v_tint;
varying float v_mask;
varying vec3 v_mrw;
varying flat float v_layer;
varying float v_ao;
varying vec3 v_world;

vec3 perturb(vec3 n, vec3 pos, vec2 uv, vec3 t) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 d1 = dFdx(uv);
	vec2 d2 = dFdy(uv);
	vec3 p2 = cross(dp2, n);
	vec3 p1 = cross(n, dp1);
	vec3 tt = p2 * d1.x + p1 * d2.x;
	vec3 bb = p2 * d1.y + p1 * d2.y;
	float inv = inversesqrt(max(dot(tt, tt), dot(bb, bb)) + 1e-12);
	return normalize(tt * inv * t.x - bb * inv * t.y + n * t.z);
}
