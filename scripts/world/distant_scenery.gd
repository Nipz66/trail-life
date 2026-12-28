@tool
class_name DistantScenery
extends Node3D
## Layered blue hill-country mountains around the map: four rings of ridges
## (each further one higher, paler and bluer), coloured from the ridge line
## down to mist at the foot, one landmark peak to the north-north-east, and
## soft mist bands low in the valleys between the rings. Unshaded, no fog (the
## haze is painted into the colours), no collision, no shadows.
##
## The landmark is an original peak: a sharp summit with a notch and a
## lower, rounder shoulder on its west side. It stands in a broad dip of the
## rings, so it rises clearly above the hills and trees from the spawn and
## from the trail gate (about 13 and 14 degrees above the horizon, just inside
## the default camera's view). The south has a low gap in the near ridges.

const SEGMENTS: int = 96
const BASE_Y: float = -30.0
## radius, lowest ridge height, highest ridge height, noise seed.
const LAYERS: Array[Vector4] = [
	Vector4(220.0, 32.0, 62.0, 11.0),
	Vector4(300.0, 50.0, 92.0, 23.0),
	Vector4(390.0, 70.0, 125.0, 37.0),
	Vector4(520.0, 95.0, 165.0, 41.0),
]
## The landmark peak: where it stands (x, z), its summit height and width.
const PEAK_POSITION: Vector2 = Vector2(80.0, -695.0)
const PEAK_HEIGHT: float = 170.0
const PEAK_HALF_WIDTH: float = 230.0
## Around the peak's direction each ring drops to this fraction of its
## height (the nearest most, so it hides behind the hills instead of showing
## as a thin dark band).
const PEAK_DIP: Array[float] = [0.22, 0.4, 0.5, 0.55]
const PEAK_DIP_INNER: float = 0.3
const PEAK_DIP_OUTER: float = 0.8
## Mist bands between the rings: radius from, radius to, height.
const MIST_BANDS: Array[Vector3] = [
	Vector3(68.0, 160.0, 3.5),     # the saddles and the railway cutting
	Vector3(150.0, 260.0, 8.0),
	Vector3(240.0, 360.0, 22.0),
	Vector3(340.0, 480.0, 38.0),
]
const MIST_ALPHA: float = 0.5

## Other maps (the trail, step 8B2) move and scale everything; the defaults
## are the village's, so the village stays exactly as it was.
@export var radius_scale: float = 1.0
@export var height_scale: float = 1.0
@export var peak_position: Vector2 = PEAK_POSITION
@export var peak_height: float = PEAK_HEIGHT
@export var peak_half_width: float = PEAK_HALF_WIDTH
## Mist bands that start nearer than this (before scaling) are left out.
@export var mist_min_radius: float = 0.0

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var kit := MeshKit.new()
	for index: int in LAYERS.size():
		_ridge_ring(kit, LAYERS[index], VillagePalette.MOUNTAIN_LAYERS[index], index)
	_peak(kit)
	var mountains := MeshInstance3D.new()
	mountains.name = "Mountains"
	mountains.mesh = kit.commit(VillagePalette.distant_material())
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mountains)

	var mist := MeshInstance3D.new()
	mist.name = "Mist"
	mist.mesh = _mist_rings()
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mist)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


## The angle used by the rings (0 is due south, +z) for a direction.
static func _angle_of(direction: Vector2) -> float:
	return fposmod(atan2(direction.x, direction.y), TAU)


## One ring: a sloped band from the base (mist coloured, nearer) up to the
## ridge line (layer coloured), facing the centre.
func _ridge_ring(kit: MeshKit, layer: Vector4, colour: Color, index: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = int(layer.w)
	noise.frequency = 0.9
	noise.fractal_octaves = 3
	var radius: float = layer.x * radius_scale
	var peak_angle: float = _angle_of(peak_position)
	var low: Vector3
	var high: Vector3
	var prev_low: Vector3 = Vector3.ZERO
	var prev_high: Vector3 = Vector3.ZERO
	for k: int in SEGMENTS + 1:
		var angle: float = TAU * float(k % SEGMENTS) / float(SEGMENTS)
		var dir: Vector3 = Vector3(sin(angle), 0, cos(angle))
		var n: float = noise.get_noise_1d(float(k % SEGMENTS) / float(SEGMENTS) * 8.0) * 0.5 + 0.5
		var ridge: float = lerpf(layer.y, layer.z, pow(n, 1.4)) * height_scale
		if index <= 1:
			# A soft gap in the near ridges around due south (+z).
			var from_south: float = minf(angle, TAU - angle)
			ridge *= lerpf(0.5, 1.0, smoothstep(0.1, 0.7, from_south))
		# A broad dip around the landmark peak.
		var from_peak: float = absf(angle_difference(angle, peak_angle))
		ridge *= lerpf(PEAK_DIP[index], 1.0, smoothstep(PEAK_DIP_INNER, PEAK_DIP_OUTER, from_peak))
		low = dir * (radius - 70.0 * radius_scale) + Vector3.UP * BASE_Y
		high = dir * radius + Vector3.UP * ridge
		if k > 0:
			_band(kit, prev_low, low, high, prev_high, VillagePalette.MIST, colour, -dir)
		prev_low = low
		prev_high = high


## The landmark: a silhouette (offset along the ridge, height) turned to face
## the village, with a ridge line pulled toward the viewer so the east faces
## catch the light and the west faces are in shade.
func _peak(kit: MeshKit) -> void:
	var center: Vector3 = Vector3(peak_position.x, 0, peak_position.y)
	var toward: Vector3 = -center.normalized()
	var along: Vector3 = Vector3(toward.z, 0, -toward.x)  # to the viewer's right (east)
	# Silhouette, west to east: shoulder, notch, summit, a small step, slope.
	var outline: Array[Vector2] = [
		Vector2(-1.0, -0.2), Vector2(-0.72, 0.32), Vector2(-0.52, 0.56),
		Vector2(-0.38, 0.68), Vector2(-0.24, 0.7), Vector2(-0.14, 0.62),
		Vector2(-0.07, 0.8), Vector2(0.0, 1.0), Vector2(0.06, 0.9),
		Vector2(0.15, 0.84), Vector2(0.24, 0.7), Vector2(0.5, 0.42),
		Vector2(0.78, 0.16), Vector2(1.0, -0.2),
	]
	var points: Array[Vector3] = []
	for p: Vector2 in outline:
		var y: float = BASE_Y + (peak_height - BASE_Y) * p.y if p.y > 0.0 else BASE_Y
		points.append(center + along * p.x * peak_half_width + Vector3.UP * maxf(y, BASE_Y))
	# The spine: from the summit down toward the viewer.
	var summit: Vector3 = points[7]
	var foot: Vector3 = center + toward * 150.0 * radius_scale + Vector3.UP * BASE_Y
	var spine_mid: Vector3 = summit.lerp(foot, 0.45) + toward * 20.0
	var mist: Color = VillagePalette.MIST
	var lit: Color = VillagePalette.PEAK_LIT
	var shaded: Color = VillagePalette.PEAK_SHADED
	for i: int in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var face: Color = lit if i >= 7 else shaded
		var a_col: Color = _peak_colour(a, face, mist)
		var b_col: Color = _peak_colour(b, face, mist)
		# Each step of the outline meets the spine.
		_coloured_tri(kit, a, b, spine_mid, a_col, b_col, _peak_colour(spine_mid, face, mist), toward)
	# Below the spine, two faces down to the foot.
	_coloured_tri(kit, points[0], spine_mid, foot, mist, _peak_colour(spine_mid, shaded, mist),
			mist, toward)
	var last: int = points.size() - 1
	_coloured_tri(kit, points[last], spine_mid, foot, mist, _peak_colour(spine_mid, lit, mist),
			mist, toward)


## Peak colour: the face colour high up, fading to mist near the foot.
func _peak_colour(p: Vector3, face: Color, mist: Color) -> Color:
	var t: float = clampf((p.y - BASE_Y) / (peak_height - BASE_Y), 0.0, 1.0)
	return mist.lerp(face, smoothstep(0.0, 0.7, t))


func _coloured_tri(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color, outward: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		var swap_p: Vector3 = b
		b = c
		c = swap_p
		var swap_c: Color = cb
		cb = cc
		cc = swap_c
		normal = -normal
	kit.vertices.append_array(PackedVector3Array([a, b, c]))
	kit.normals.append_array(PackedVector3Array([normal, normal, normal]))
	kit.colors.append_array(PackedColorArray(
			[ca, cb, cc]))


## A quad whose bottom edge is mist coloured and top edge is the ridge colour
## (split in two rows so the colour fades through the middle).
func _band(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		bottom: Color, top: Color, inward: Vector3) -> void:
	var out: Vector3 = inward + Vector3.UP * 0.2
	var mid_ad: Vector3 = a.lerp(d, 0.55)
	var mid_bc: Vector3 = b.lerp(c, 0.55)
	var mid_colour: Color = bottom.lerp(top, 0.75)
	_coloured_quad(kit, a, b, mid_bc, mid_ad, bottom, bottom, mid_colour, mid_colour, out)
	_coloured_quad(kit, mid_ad, mid_bc, c, d, mid_colour, mid_colour, top, top, out)


## MeshKit colours a whole face at once; ridges want a gradient, so this adds
## the two triangles with per-vertex colours directly.
func _coloured_quad(kit: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color, outward: Vector3) -> void:
	for tri: Array in [[a, b, c, ca, cb, cc], [a, c, d, ca, cc, cd]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var c0: Color = tri[3]
		var c1: Color = tri[4]
		var c2: Color = tri[5]
		var normal: Vector3 = (p2 - p0).cross(p1 - p0).normalized()
		if normal.dot(outward) < 0.0:
			var swap_p: Vector3 = p1
			p1 = p2
			p2 = swap_p
			var swap_c: Color = c1
			c1 = c2
			c2 = swap_c
			normal = -normal
		kit.vertices.append_array(PackedVector3Array([p0, p1, p2]))
		kit.normals.append_array(PackedVector3Array([normal, normal, normal]))
		kit.colors.append_array(PackedColorArray(
				[c0, c1, c2]))


## Flat rings of mist low between the mountain rings: clear at both edges,
## thickest in the middle, so the valleys look misty and the village does not.
func _mist_rings() -> ArrayMesh:
	var kit := MeshKit.new()
	var segments: int = 48
	for raw: Vector3 in MIST_BANDS:
		if raw.x < mist_min_radius:
			continue
		var band: Vector3 = Vector3(raw.x * radius_scale, raw.y * radius_scale, raw.z * height_scale)
		var clear: Color = Color(VillagePalette.MIST, 0.0)
		var thick: Color = Color(VillagePalette.MIST, MIST_ALPHA)
		var radii: Array[float] = [band.x, lerpf(band.x, band.y, 0.5), band.y]
		var alphas: Array[Color] = [clear, thick, clear]
		var y: Vector3 = Vector3.UP * band.z
		for k: int in segments:
			var a0: float = TAU * float(k) / float(segments)
			var a1: float = TAU * float(k + 1) / float(segments)
			var d0: Vector3 = Vector3(sin(a0), 0, cos(a0))
			var d1: Vector3 = Vector3(sin(a1), 0, cos(a1))
			for r: int in 2:
				_coloured_quad(kit, d0 * radii[r] + y, d1 * radii[r] + y,
						d1 * radii[r + 1] + y, d0 * radii[r + 1] + y,
						alphas[r], alphas[r], alphas[r + 1], alphas[r + 1], Vector3.UP)
	return kit.commit(VillagePalette.mist_material())
