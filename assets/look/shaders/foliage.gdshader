// Trees, bushes, grass and flowers: alpha-tested leaf cards plus solid trunks, wind in the vertices.
// Instance custom data (MultiMesh): rgb = tint, a = wind phase.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://assets/look/shaders/surface.gdshaderinc"
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D wear_tex : hint_default_black, filter_linear, repeat_disable;
uniform float map_half = 128.0;
uniform float trample = 0.0;     // 1 for grass: hides tufts on paths and under buildings
uniform float sway = 1.0;
uniform float fade_start = 60.0;
uniform float fade_end = 90.0;

varying vec3 v_itint;

void vertex() {
	v_tint = pow(COLOR.rgb, vec3(2.2));
	v_layer = UV2.x;
	v_ao = UV2.y;
	v_mrw = CUSTOM0.xyz;
	v_itint = INSTANCE_CUSTOM.rgb;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (trample > 0.5) {
		float wear = texture(wear_tex, o.xz / (2.0 * map_half) + 0.5).r;
		float d = distance(CAMERA_POSITION_WORLD, o);
		VERTEX *= (1.0 - smoothstep(0.15, 0.45, wear)) * (1.0 - smoothstep(fade_start, fade_end, d));
	}
	float k = v_mrw.z * sway;
	float s = sin(TIME * 1.3 + o.x * 0.35 + o.z * 0.27) + 0.45 * sin(TIME * 3.1 + w.x * 1.1 + w.z * 0.9);
	VERTEX += vec3(0.055, -0.012, 0.035) * s * k;
	v_world = w;
}

void fragment() {
	vec3 c;
	if (v_layer > 7.5 && v_layer < 8.5) {
		vec4 t = texture(leaf_tex, UV);
		if (t.a < 0.42) { discard; }
		c = t.rgb * v_tint * v_itint * vec3(0.86, 0.90, 0.95);
		// keep the soft, lobe-shaped normal on both faces
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
		BACKLIGHT = c * 0.40;
	} else if (v_layer < 7.5) {
		c = texture(albedo_arr, vec3(UV, v_layer)).rgb * v_tint;
	} else {
		c = v_tint * v_itint;
	}
	float ao = mix(0.22, 1.0, v_ao);
	ALBEDO = c * ao;
	ROUGHNESS = 0.9;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
