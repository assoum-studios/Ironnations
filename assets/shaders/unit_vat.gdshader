// Instanced, GPU-skinned units (milestone 3). Bone matrices for every frame are baked
// into anim_tex by tools/units/bake_units.gd: row = frame, 3 texels per bone (3x4 matrix).
// Per instance (MultiMesh custom data): x = frame A, y = frame B, z = blend A->B,
// w = team index + sink (fraction, corpses sinking into the ground).
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform sampler2D anim_tex : filter_nearest, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec3 team_colors[8];
uniform float team_strength = 0.9;
uniform float roughness = 0.85;

varying vec3 v_team;
varying vec3 v_col;

mat4 bone_mat(int b, int f) {
	vec4 r0 = texelFetch(anim_tex, ivec2(b * 3, f), 0);
	vec4 r1 = texelFetch(anim_tex, ivec2(b * 3 + 1, f), 0);
	vec4 r2 = texelFetch(anim_tex, ivec2(b * 3 + 2, f), 0);
	return mat4(vec4(r0.x, r1.x, r2.x, 0.0), vec4(r0.y, r1.y, r2.y, 0.0), vec4(r0.z, r1.z, r2.z, 0.0), vec4(r0.w, r1.w, r2.w, 1.0));
}

mat4 skin(ivec4 bi, vec4 bw, int f) {
	return bone_mat(bi.x, f) * bw.x + bone_mat(bi.y, f) * bw.y + bone_mat(bi.z, f) * bw.z + bone_mat(bi.w, f) * bw.w;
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
	float team = floor(INSTANCE_CUSTOM.w);
	VERTEX.y -= fract(INSTANCE_CUSTOM.w) * 1.6;
	v_team = team_colors[clamp(int(team), 0, 7)];
	v_col = COLOR.rgb;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec3 base = t.rgb * v_col;
	float mask = (1.0 - t.a) * team_strength;
	float l = dot(base, vec3(0.3, 0.59, 0.11));
	vec3 teamed = v_team * (0.3 + 1.25 * l);
	ALBEDO = mix(base, teamed, mask);
	ROUGHNESS = roughness;
}
