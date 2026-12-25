class_name LightingProfile
extends Resource
## One look of the sky and light: sun, sky colours, ambient light and fog.
## WorldLighting applies a profile to the world's Sun and Environment, so
## these values exist in one place (step 9 adds more profiles for the time of
## day and blends between them). Colours are sRGB. The values are set in the
## profile files (resources/lighting/), not in the defaults below.

@export_group("Sun")
@export var sun_colour: Color = Color.WHITE
@export var sun_energy: float = 1.0
## Degrees below the horizon the light points (the sun's height in the sky).
@export_range(0.0, 90.0) var sun_elevation_degrees: float = 45.0
## Degrees: the direction the light travels, turned from north (-z) toward
## west. 70 means the sun stands in the east-south-east.
@export_range(-180.0, 180.0) var sun_heading_degrees: float = 0.0

@export_group("Sky")
@export var sky_top_colour: Color = Color.WHITE
@export var sky_horizon_colour: Color = Color.WHITE
@export var ground_horizon_colour: Color = Color.WHITE
@export var ground_bottom_colour: Color = Color.WHITE

@export_group("Ambient")
@export var ambient_colour: Color = Color.WHITE
@export var ambient_energy: float = 1.0

@export_group("Fog")
@export var fog_colour: Color = Color.WHITE
## Depth fog (true): clear up to fog_depth_begin metres from the camera and
## strongest (fog_density, 0 to 1) at fog_depth_end. Exponential fog (false):
## fog_density per metre, thicker below fog_height.
@export var fog_use_depth: bool = false
@export var fog_density: float = 0.0
@export var fog_height: float = 0.0
@export var fog_height_density: float = 0.0
@export var fog_depth_begin: float = 45.0
@export var fog_depth_end: float = 420.0
@export var fog_depth_curve: float = 1.0


## The Sun's rotation (radians) for this profile.
func sun_rotation() -> Vector3:
	return Vector3(deg_to_rad(-sun_elevation_degrees), deg_to_rad(sun_heading_degrees), 0.0)
