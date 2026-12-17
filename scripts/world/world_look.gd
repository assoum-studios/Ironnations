class_name WorldLook
extends RefCounted
## Permanent golden-hour lighting and warm grading (brief 4.1, 23).
## Bloom (glow) and real shadows are enabled on High only.

const SUN_COLOR := Color(1.0, 0.86, 0.66)
const SUN_ELEVATION_DEG := 38.0
const SUN_AZIMUTH_DEG := -35.0


static func apply(parent: Node3D, quality: int) -> Dictionary:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f8fb3")
	sky_mat.sky_horizon_color = Color("#f2c98f")
	sky_mat.ground_horizon_color = Color("#c99a62")
	sky_mat.ground_bottom_color = Color("#4b3a28")
	sky_mat.sun_angle_max = 30.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("#ffd9a8")
	env.ambient_light_energy = 0.6
	env.ambient_light_sky_contribution = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	# Warm colour grading.
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	if quality >= 2:
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_strength = 0.9
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.1
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Soft warm haze toward the horizon.
	env.fog_enabled = quality >= 1
	env.fog_light_color = Color("#e9c592")
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.0
	env.fog_height = 6.0
	env.fog_height_density = 0.0

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = SUN_COLOR
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-SUN_ELEVATION_DEG, SUN_AZIMUTH_DEG, 0.0)
	sun.shadow_enabled = quality >= 2
	sun.shadow_blur = 1.5
	sun.shadow_opacity = 0.75
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	parent.add_child(sun)

	# Cool fill light from the opposite side keeps shade readable.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_color = Color("#9fb6d9")
	fill.light_energy = 0.25
	fill.rotation_degrees = Vector3(-50.0, 150.0, 0.0)
	fill.shadow_enabled = false
	parent.add_child(fill)
	return {"environment": env, "sun": sun}
