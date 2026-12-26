// Buildings, walls, props and rocks (opaque).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://assets/look/shaders/surface.gdshaderinc"
uniform float grass_blend = 0.0;   // rocks: grass creeping up from the ground
// Age style of buildings: 0 Dawn (timber walls, straw roofs), 1 Bronze (plaster walls,
// clay tiles), 2 Crowns and later (stone and slate, the model as made).
instance uniform float age_style = 2.0;
// Batched buildings and props (MultiMesh): INSTANCE_CUSTOM = team colour rgb, a = 2 + age style.
varying vec3 v_team;
varying flat float v_age;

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
	v_team = team_color;
	v_age = age_style;
	if (INSTANCE_CUSTOM.a > 1.5) {
		v_team = INSTANCE_CUSTOM.rgb;
		v_age = INSTANCE_CUSTOM.a - 2.0;
	}
}

void fragment() {
	vec3 c = v_tint;
	float rough = v_mrw.y;
	float metal = v_mrw.x;
	float lay = v_layer;
	vec2 uv = UV;
	float mask = v_mask;
	vec3 recol = vec3(-1.0);
	if (v_age < 1.5 && v_layer < 4.5) {
		if (v_age < 0.5) {
			if (lay < 0.5) { lay = 3.0; uv *= 1.9; recol = vec3(0.86, 0.66, 0.46); }        // stone -> planks
			else if (lay < 1.5) { lay = 7.0; uv *= 0.7; recol = vec3(1.05, 0.84, 0.45); mask *= 0.12; }  // tiles -> straw
			else if (lay < 2.5) { recol = vec3(0.92, 0.80, 0.62); }                          // daub
			else if (lay > 3.5) { lay = 6.0; }                                               // cobbles -> packed earth
		} else {
			if (lay < 0.5) { lay = 2.0; uv *= 0.97; recol = vec3(1.02, 0.94, 0.82); }       // stone -> plaster
			else if (lay < 1.5) { recol = vec3(0.98, 0.52, 0.34); mask *= 0.35; }            // clay tiles
		}
	}
	if (v_layer < 7.5) {
		vec3 t = texture(albedo_arr, vec3(uv, lay)).rgb;
		vec3 nt = texture(normal_arr, vec3(uv, lay)).rgb;
		if (recol.x >= 0.0) { t = recol * (0.35 + 1.3 * dot(t, vec3(0.33))); }
		NORMAL = perturb(NORMAL, VERTEX, uv, vec3(nt.xy * 2.0 - 1.0, 1.0) * vec3(1.15, 1.15, 1.0));
		rough = nt.b;
		metal = 0.0;
		float l = dot(t, vec3(0.45, 0.45, 0.10));
		c = mix(t * v_tint, v_team * (0.10 + 2.9 * l) * v_tint, mask);
	} else {
		c = mix(v_tint, v_team * v_tint, v_mask);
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
