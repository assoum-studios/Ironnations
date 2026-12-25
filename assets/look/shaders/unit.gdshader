// Instanced, GPU-skinned units in the flagship look. Bone matrices of every frame are in
// anim_tex (row = frame, 3 texels per bone). No colour texture at all: colour, team mask,
// metal and baked occlusion live in the vertices, so one unit type is one draw call.
// Instance custom data: x = frame A, y = frame B, z = blend A->B, w = team + sink.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D anim_tex : filter_nearest, repeat_disable;
uniform vec3 team_colors[8];
uniform float rim = 0.35;

varying flat vec3 v_team;
varying vec3 v_col;
varying float v_mask;
varying vec3 v_mra;   // metal, roughness, occlusion

mat4 bone_mat(int b, int f) {
	vec4 r0 = texelFetch(anim_tex, ivec2(b * 3, f), 0);
	vec4 r1 = texelFetch(anim_tex, ivec2(b * 3 + 1, f), 0);
	vec4 r2 = texelFetch(anim_tex, ivec2(b * 3 + 2, f), 0);
	return mat4(vec4(r0.x, r1.x, r2.x, 0.0), vec4(r0.y, r1.y, r2.y, 0.0), vec4(r0.z, r1.z, r2.z, 0.0), vec4(r0.w, r1.w, r2.w, 1.0));
}

mat4 skin(ivec4 bi, vec4 bw, int f) {
	mat4 m = bone_mat(bi.x, f) * bw.x;
	if (bw.y > 0.0) { m += bone_mat(bi.y, f) * bw.y; }
	if (bw.z > 0.0) { m += bone_mat(bi.z, f) * bw.z; }
	return m;
}

void vertex() {
	ivec4 bi = ivec4(CUSTOM0 + 0.5);
	vec4 bw = CUSTOM1;
	int fa = int(INSTANCE_CUSTOM.x + 0.5);
	int fb = int(INSTANCE_CUSTOM.y + 0.5);
	mat4 m = skin(bi, bw, fa);
	if (fb != fa && INSTANCE_CUSTOM.z > 0.001) {
		m = m * (1.0 - INSTANCE_CUSTOM.z) + skin(bi, bw, fb) * INSTANCE_CUSTOM.z;
	}
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	VERTEX.y -= fract(INSTANCE_CUSTOM.w) * 1.6;
	v_team = team_colors[clamp(int(floor(INSTANCE_CUSTOM.w)), 0, 7)];
	v_col = pow(COLOR.rgb, vec3(2.2));
	v_mask = COLOR.a;
	v_mra = vec3(UV, UV2.x);
}

void fragment() {
	float ao = mix(0.38, 1.0, v_mra.z);
	vec3 c = v_col * mix(vec3(1.0), v_team, v_mask);
	ALBEDO = c * ao;
	METALLIC = v_mra.x * 0.75;
	ROUGHNESS = v_mra.y;
	SPECULAR = 0.35;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = (c + 0.04) * vec3(1.0, 0.86, 0.66) * f * rim * ao;
}
