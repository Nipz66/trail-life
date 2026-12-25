@tool
class_name DistantScenery
extends Node3D
## Layered hill-country mountains around the map, fading into mist: three
## rings of ridges (each further one higher and paler), coloured from the
## ridge line down to mist white at the base, plus one soft mist band low in
## the valleys. Unshaded, no collision, no shadows. The south has a low "gap"
## in the near ridge, like the Ella Gap, so the far layers show through.

const SEGMENTS: int = 96
const BASE_Y: float = -30.0
## radius, lowest ridge height, highest ridge height, noise seed.
const LAYERS: Array[Vector4] = [
	Vector4(230.0, 45.0, 85.0, 11.0),
	Vector4(330.0, 75.0, 135.0, 23.0),
	Vector4(460.0, 110.0, 185.0, 37.0),
]
const MIST_INNER: float = 150.0
const MIST_OUTER: float = 420.0
const MIST_Y: float = 20.0
const MIST_ALPHA: float = 0.55

var _generated: Array[Node] = []


func _ready() -> void:
	build()


func build() -> void:
	for node: Node in _generated:
		if is_instance_valid(node):
			node.free()
	_generated.clear()

	var colours: Array[Color] = [
		VillagePalette.MOUNTAIN_NEAR, VillagePalette.MOUNTAIN_MID, VillagePalette.MOUNTAIN_FAR,
	]
	var kit := MeshKit.new()
	for index: int in LAYERS.size():
		_ridge_ring(kit, LAYERS[index], colours[index], index == 0)
	var mountains := MeshInstance3D.new()
	mountains.name = "Mountains"
	mountains.mesh = kit.commit(VillagePalette.distant_material())
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mountains)

	var mist := MeshInstance3D.new()
	mist.name = "Mist"
	mist.mesh = _mist_ring()
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mist)


func _add(node: Node) -> void:
	add_child(node)
	_generated.append(node)


## One ring: a sloped band from the base (mist coloured, nearer) up to the
## ridge line (layer coloured), facing the centre.
func _ridge_ring(kit: MeshKit, layer: Vector4, colour: Color, has_gap: bool) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = int(layer.w)
	noise.frequency = 0.9
	noise.fractal_octaves = 3
	var radius: float = layer.x
	var low: Vector3
	var high: Vector3
	var prev_low: Vector3 = Vector3.ZERO
	var prev_high: Vector3 = Vector3.ZERO
	for k: int in SEGMENTS + 1:
		var angle: float = TAU * float(k % SEGMENTS) / float(SEGMENTS)
		var dir: Vector3 = Vector3(sin(angle), 0, cos(angle))
		var n: float = noise.get_noise_1d(float(k % SEGMENTS) / float(SEGMENTS) * 8.0) * 0.5 + 0.5
		var ridge: float = lerpf(layer.y, layer.z, pow(n, 1.4))
		if has_gap:
			# Lower the near ridge around due south (+z).
			var from_south: float = minf(angle, TAU - angle)
			ridge *= lerpf(0.35, 1.0, smoothstep(0.15, 0.6, from_south))
		low = dir * (radius - 70.0) + Vector3.UP * BASE_Y
		high = dir * radius + Vector3.UP * ridge
		if k > 0:
			var inward: Vector3 = -dir
			var base_colour: Color = VillagePalette.MIST
			_band(kit, prev_low, low, high, prev_high, base_colour, colour, inward)
		prev_low = low
		prev_high = high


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
				[c0.srgb_to_linear(), c1.srgb_to_linear(), c2.srgb_to_linear()]))


## A flat ring of mist: clear at the inner edge, thickest in the middle.
func _mist_ring() -> ArrayMesh:
	var kit := MeshKit.new()
	var clear: Color = Color(VillagePalette.MIST, 0.0)
	var thick: Color = Color(VillagePalette.MIST, MIST_ALPHA)
	var thin: Color = Color(VillagePalette.MIST, MIST_ALPHA * 0.5)
	var radii: Array[float] = [MIST_INNER, lerpf(MIST_INNER, MIST_OUTER, 0.45), MIST_OUTER]
	var alphas: Array[Color] = [clear, thick, thin]
	var segments: int = 48
	for k: int in segments:
		var a0: float = TAU * float(k) / float(segments)
		var a1: float = TAU * float(k + 1) / float(segments)
		var d0: Vector3 = Vector3(sin(a0), 0, cos(a0))
		var d1: Vector3 = Vector3(sin(a1), 0, cos(a1))
		for r: int in 2:
			var y: Vector3 = Vector3.UP * MIST_Y
			_coloured_quad(kit, d0 * radii[r] + y, d1 * radii[r] + y,
					d1 * radii[r + 1] + y, d0 * radii[r + 1] + y,
					alphas[r], alphas[r], alphas[r + 1], alphas[r + 1], Vector3.UP)
	return kit.commit(VillagePalette.mist_material())
