class_name WorldLook
extends RefCounted
## Permanent golden-hour lighting and warm grading (brief 4.1, 23).
## Bloom (glow) and real shadows are enabled on High only.

const SUN_COLOR := Color(1.0, 0.85, 0.62)
const SUN_ELEVATION_DEG := 40.0
const SUN_AZIMUTH_DEG := -52.0


static func apply(parent: Node3D, quality: int) -> Dictionary:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5f86b8")
	sky_mat.sky_horizon_color = Color("#f4d3a0")
	sky_mat.ground_horizon_color = Color("#c79a62")
	sky_mat.ground_bottom_color = Color("#5a4a30")
	sky_mat.sun_angle_max = 30.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Shade is lifted with a cool sky colour so it never goes black.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9b4cf")
	env.ambient_light_energy = 0.52
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.tonemap_white = 5.0
	# Warm colour grading.
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.17
	env.adjustment_saturation = 1.10
	if quality >= 2:
		env.glow_enabled = true
		env.glow_intensity = 0.55
		env.glow_strength = 0.9
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 1.15
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Golden haze toward the horizon.
	env.fog_enabled = quality >= 1
	env.fog_light_color = Color("#efcf9c")
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = SUN_COLOR
	sun.light_energy = 1.85
	sun.rotation_degrees = Vector3(-SUN_ELEVATION_DEG, SUN_AZIMUTH_DEG, 0.0)
	sun.shadow_enabled = quality >= 1
	sun.shadow_blur = 0.8
	sun.shadow_opacity = 0.92
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 130.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	parent.add_child(sun)
	return {"environment": env, "sun": sun}
