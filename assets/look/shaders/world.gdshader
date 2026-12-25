// Buildings, walls, props and rocks (opaque).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://assets/look/shaders/surface.gdshaderinc"
uniform float grass_blend = 0.0;   // rocks: grass creeping up from the ground

void vertex() {
	v_tint = pow(COLOR.rgb, vec3(2.2));
	v_mask = COLOR.a;
	v_mrw = CUSTOM0.xyz;
	v_layer = UV2.x;
	v_ao = UV2.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (v_mrw.z > 0.0 && v_layer > 8.5) {   // cloth in the wind
		float s = sin(TIME * 3.4 + w.x * 1.7 + w.z * 1.3 - v_mrw.z * 5.0);
		VERTEX += NORMAL * 0.0 + vec3(0.02 * s, 0.05 * sin(TIME * 2.6 + w.x - v_mrw.z * 4.0), 0.16 * s) * v_mrw.z;
	}
	v_world = w;
}

void fragment() {
	vec3 c = v_tint;
	float rough = v_mrw.y;
	float metal = v_mrw.x;
	if (v_layer < 7.5) {
		vec3 t = texture(albedo_arr, vec3(UV, v_layer)).rgb;
		vec3 nt = texture(normal_arr, vec3(UV, v_layer)).rgb;
		NORMAL = perturb(NORMAL, VERTEX, UV, vec3(nt.xy * 2.0 - 1.0, 1.0) * vec3(1.15, 1.15, 1.0));
		rough = nt.b;
		metal = 0.0;
		float l = dot(t, vec3(0.45, 0.45, 0.10));
		c = mix(t * v_tint, team_color * (0.10 + 2.9 * l) * v_tint, v_mask);
	} else {
		c = mix(v_tint, team_color * v_tint, v_mask);
	}
	// darker, damp foot where things stand on the ground
	float ao = mix(0.30, 1.0, v_ao);
	ALBEDO = c * ao;
	ROUGHNESS = rough;
	METALLIC = metal * 0.75;
	SPECULAR = 0.3;
	AO = ao;
	AO_LIGHT_AFFECT = 0.2;
	if (v_layer > 9.5) { EMISSION = c * 1.6; }
}
