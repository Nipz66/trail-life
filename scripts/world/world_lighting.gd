class_name WorldLighting
extends Node
## Applies a LightingProfile to the world's Sun and WorldEnvironment when the
## world starts, so the sun, sky, ambient light and fog values live in the
## profile only. Step 9 can call apply() with other profiles (or a blend).
## Shadow settings stay on the Sun node; tonemapping on the Environment.

@export var profile: LightingProfile
@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment


func _ready() -> void:
	if profile != null:
		apply(profile)


func apply(look: LightingProfile) -> void:
	if sun != null:
		sun.rotation = look.sun_rotation()
		sun.light_color = look.sun_colour
		sun.light_energy = look.sun_energy
	if world_environment == null or world_environment.environment == null:
		return
	var environment: Environment = world_environment.environment
	var sky_material := environment.sky.sky_material as ProceduralSkyMaterial \
			if environment.sky != null else null
	if sky_material != null:
		sky_material.sky_top_color = look.sky_top_colour
		sky_material.sky_horizon_color = look.sky_horizon_colour
		sky_material.ground_horizon_color = look.ground_horizon_colour
		sky_material.ground_bottom_color = look.ground_bottom_colour
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = look.ambient_colour
	environment.ambient_light_energy = look.ambient_energy
	environment.fog_enabled = true
	environment.fog_light_color = look.fog_colour
	environment.fog_sky_affect = 0.0
	environment.fog_density = look.fog_density
	if look.fog_use_depth:
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_depth_begin = look.fog_depth_begin
		environment.fog_depth_end = look.fog_depth_end
		environment.fog_depth_curve = look.fog_depth_curve
		environment.fog_height_density = 0.0
	else:
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_height = look.fog_height
		environment.fog_height_density = look.fog_height_density
