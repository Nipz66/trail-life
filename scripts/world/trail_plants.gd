class_name TrailPlants
extends RefCounted
## Plant and rock shapes for the trail (step 8B2), as prototypes: a
## Dictionary {v, n, c} of a mesh's vertices, normals and colours, built once
## and stamped many times into one big mesh with stamp() (native array maths,
## so thousands of plants build quickly and cost one draw call). Same palette
## and flat shading as the village; the village tree shapes are reused.

static var _cache: Dictionary = {}


## Adds a copy of `proto` placed by `xform` to `kit`. Normals are turned with
## the rotation only (close enough for the gentle scaling used here).
static func stamp(kit: MeshKit, proto: Dictionary, xform: Transform3D) -> void:
	kit.vertices.append_array(xform * (proto["v"] as PackedVector3Array))
	kit.normals.append_array(Transform3D(xform.basis.orthonormalized(), Vector3.ZERO) \
			* (proto["n"] as PackedVector3Array))
	kit.colors.append_array(proto["c"] as PackedColorArray)


## Triangles in a prototype.
static func triangles(proto: Dictionary) -> int:
	return (proto["v"] as PackedVector3Array).size() / 3


static func _from_kit(kit: MeshKit) -> Dictionary:
	return {"v": kit.vertices, "n": kit.normals, "c": kit.colors}


static func _from_mesh(mesh: Mesh) -> Dictionary:
	var arrays: Array = mesh.surface_get_arrays(0)
	return {"v": arrays[Mesh.ARRAY_VERTEX], "n": arrays[Mesh.ARRAY_NORMAL],
			"c": arrays[Mesh.ARRAY_COLOR]}


static func _cached(key: StringName, make: Callable) -> Dictionary:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


# ---- Trees (village shapes) ------------------------------------------------------

static func round_tree() -> Dictionary:
	return _cached(&"round", func() -> Dictionary: return _from_mesh(VillagePlants.forest_round_mesh()))


static func eucalyptus() -> Dictionary:
	return _cached(&"eucalyptus", func() -> Dictionary: return _from_mesh(VillagePlants.eucalyptus_mesh()))


static func pine() -> Dictionary:
	return _cached(&"pine", func() -> Dictionary: return _from_mesh(VillagePlants.pine_mesh()))


# ---- New shapes ------------------------------------------------------------------

## A tree fern: a slim dark trunk (2.6 m) and a crown of arching fronds.
static func tree_fern() -> Dictionary:
	return _cached(&"tree_fern", func() -> Dictionary:
		var kit := MeshKit.new()
		kit.column(Transform3D.IDENTITY, 5, 0.16, 0.12, 2.6,
				VillagePalette.shade(VillagePalette.Swatch.WOOD, -0.25))
		var top: Vector3 = Vector3(0, 2.6, 0)
		var count: int = 9
		for k: int in count:
			var angle: float = TAU * float(k) / float(count)
			var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
			var side: Vector3 = Vector3(-dir.z, 0, dir.x)
			var reach: float = 1.7 if k % 2 == 0 else 1.45
			var mid: Vector3 = top + dir * reach * 0.55 + Vector3.UP * 0.45
			var tip: Vector3 = top + dir * reach + Vector3.DOWN * 0.35
			var colour: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.1) if k % 2 == 0 \
					else VillagePalette.shade(VillagePalette.Swatch.TEA, 0.18)
			for face: Vector3 in [Vector3.UP, Vector3.DOWN]:
				kit.tri(top, mid + side * 0.32, mid - side * 0.32, colour, face)
				kit.tri(mid + side * 0.32, tip, mid - side * 0.32, colour, face)
		return _from_kit(kit))


## A clump of bamboo: seven tall, slightly leaning culms with leafy tops.
static func bamboo() -> Dictionary:
	return _cached(&"bamboo", func() -> Dictionary:
		var kit := MeshKit.new()
		var culm: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.1)
		var leaf: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.08)
		var leaf_top: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.12)
		for k: int in 7:
			var angle: float = TAU * float(k) / 7.0 + 0.3
			var base: Vector3 = Vector3(cos(angle), 0, sin(angle)) * (0.35 + 0.12 * float(k % 3))
			var lean: Vector3 = Vector3(cos(angle), 0, sin(angle)) * 0.12
			var height: float = 5.2 + 0.5 * float(k % 3)
			var up: Vector3 = (Vector3.UP + lean).normalized()
			var axis: Vector3 = Vector3.UP.cross(up).normalized()
			var basis := Basis(axis, Vector3.UP.angle_to(up))
			kit.column(Transform3D(basis, base), 4, 0.07, 0.05, height, culm)
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 1.5, 1.4)), Vector3(0, 5.4, 0)), leaf, leaf_top)
		kit.ball(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.1, 1.0)), Vector3(0.6, 4.5, -0.4)), leaf, leaf_top)
		return _from_kit(kit))


## A 3 m length of tea hedge (0.95 m wide, 0.65 m tall) along local +X, with a
## fresh green top and darker sides; its base sits on y = 0.
static func tea_row() -> Dictionary:
	return _cached(&"tea_row", func() -> Dictionary:
		var kit := MeshKit.new()
		var side_colour: Color = VillagePalette.shade(VillagePalette.Swatch.TEA, 0.12)
		var top_colour: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.06)
		var profile: Array[Vector2] = [Vector2(-0.47, -0.1), Vector2(-0.42, 0.55), Vector2(0.42, 0.55),
				Vector2(0.47, -0.1)]
		var xs: Array[float] = [-1.5, 0.0, 1.5]
		var lift: Array[float] = [0.0, 0.08, 0.0]
		for seg: int in 2:
			for f: int in 3:
				var a: Vector2 = profile[f]
				var b: Vector2 = profile[f + 1]
				var p0 := Vector3(xs[seg], a.y + (lift[seg] if a.y > 0.0 else 0.0), a.x)
				var p1 := Vector3(xs[seg + 1], a.y + (lift[seg + 1] if a.y > 0.0 else 0.0), a.x)
				var p2 := Vector3(xs[seg + 1], b.y + (lift[seg + 1] if b.y > 0.0 else 0.0), b.x)
				var p3 := Vector3(xs[seg], b.y + (lift[seg] if b.y > 0.0 else 0.0), b.x)
				var out: Vector3 = [Vector3(0, 0.3, -1), Vector3.UP, Vector3(0, 0.3, 1)][f]
				kit.quad(p0, p1, p2, p3, top_colour if f == 1 else side_colour, out)
		for end: int in 2:
			var x: float = xs[0] if end == 0 else xs[2]
			var out: Vector3 = Vector3.LEFT if end == 0 else Vector3.RIGHT
			kit.quad(Vector3(x, profile[0].y, profile[0].x), Vector3(x, profile[1].y, profile[1].x),
					Vector3(x, profile[2].y, profile[2].x), Vector3(x, profile[3].y, profile[3].x),
					side_colour, out)
		return _from_kit(kit))


## A low ground fern (about 0.5 m tall, 1.3 m across).
static func fern() -> Dictionary:
	return _cached(&"fern", func() -> Dictionary:
		var kit := MeshKit.new()
		for k: int in 5:
			var angle: float = TAU * float(k) / 5.0
			var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
			var side: Vector3 = Vector3(-dir.z, 0, dir.x)
			var colour: Color = VillagePalette.shade(VillagePalette.Swatch.GRASS, -0.08) if k % 2 == 0 \
					else VillagePalette.shade(VillagePalette.Swatch.TEA, 0.22)
			var tip: Vector3 = dir * 0.68 + Vector3.UP * 0.22
			var mid: Vector3 = dir * 0.32 + Vector3.UP * 0.5
			for face: Vector3 in [Vector3.UP, Vector3.DOWN]:
				kit.tri(Vector3.UP * 0.02, mid + side * 0.2, mid - side * 0.2, colour, face)
				kit.tri(mid + side * 0.2, tip, mid - side * 0.2, colour, face)
		return _from_kit(kit))


## A tuft of tall dry grass (about 0.7 m), for the windy ridge.
static func grass_tuft() -> Dictionary:
	return _cached(&"grass_tuft", func() -> Dictionary:
		var kit := MeshKit.new()
		var colours: Array[Color] = [VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.2),
				VillagePalette.shade(VillagePalette.Swatch.WALL_CREAM, -0.28),
				VillagePalette.shade(VillagePalette.Swatch.GRASS, 0.05)]
		for k: int in 4:
			var angle: float = TAU * float(k) / 4.0 + 0.4
			var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
			var side: Vector3 = Vector3(-dir.z, 0, dir.x) * 0.09
			var tip: Vector3 = dir * 0.35 + Vector3.UP * (0.65 + 0.08 * float(k % 2))
			for face: Vector3 in [dir, -dir]:
				kit.tri(side, -side, tip, colours[k % 3], face)
		return _from_kit(kit))
