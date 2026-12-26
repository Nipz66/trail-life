class_name TrailPath
extends RefCounted
## A trail's centre line as pure data (no nodes): the smooth curve through
## TrailData's control points, resampled every SAMPLE_STEP metres along its
## length, with the profile height of every sample. It answers "where is the
## path at distance s", "which way does it go there" and "how far is this
## point from the path". Shared by the terrain, the features and the tests.
## Axes: x east, z south, heights in metres.

const SAMPLE_STEP: float = 1.0
## Side of the square buckets that make nearby-sample lookups fast.
const BUCKET_SIZE: float = 8.0
## Coarse lookups (wide searches) use every COARSE_STRIDE-th sample in bigger
## buckets.
const COARSE_STRIDE: int = 5
const COARSE_BUCKET_SIZE: float = 32.0

var length: float = 0.0
## Centre line samples (x, z), SAMPLE_STEP apart (the last one at `length`).
var points: PackedVector2Array = PackedVector2Array()
## Profile height of each sample.
var heights: PackedFloat32Array = PackedFloat32Array()

var _trail: TrailData = null
var _buckets: Dictionary = {}
var _coarse_buckets: Dictionary = {}


func _init(trail: TrailData) -> void:
	_trail = trail
	_resample(_smooth_line(trail.control_points, 0.25))
	for i: int in points.size():
		heights.append(trail.elevation_at(distance_of(i)))
	for i: int in points.size():
		_add_to_bucket(_buckets, _bucket_of(points[i]), i)
		if i % COARSE_STRIDE == 0:
			_add_to_bucket(_coarse_buckets, _coarse_bucket_of(points[i]), i)


## Every COARSE_STRIDE-th sample within `radius` of (x, z).
func coarse_samples_near(x: float, z: float, radius: float) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var low: Vector2i = _coarse_bucket_of(Vector2(x - radius, z - radius))
	var high: Vector2i = _coarse_bucket_of(Vector2(x + radius, z + radius))
	var radius_sq: float = radius * radius
	for bj: int in range(low.y, high.y + 1):
		for bi: int in range(low.x, high.x + 1):
			var bucket: Variant = _coarse_buckets.get(Vector2i(bi, bj))
			if bucket == null:
				continue
			for index: int in bucket as PackedInt32Array:
				var p: Vector2 = points[index]
				var dx: float = p.x - x
				var dz: float = p.y - z
				if dx * dx + dz * dz < radius_sq:
					result.append(index)
	return result


## Packed arrays are values, so the changed list is stored back.
static func _add_to_bucket(buckets: Dictionary, key: Vector2i, index: int) -> void:
	var list: PackedInt32Array = buckets.get(key, PackedInt32Array())
	list.append(index)
	buckets[key] = list


func _coarse_bucket_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / COARSE_BUCKET_SIZE)), int(floor(p.y / COARSE_BUCKET_SIZE)))


func get_trail() -> TrailData:
	return _trail


## Distance along the path of sample i.
func distance_of(index: int) -> float:
	return minf(float(index) * SAMPLE_STEP, length)


## Centre line point at distance s (clamped to the path).
func position_at(s: float) -> Vector2:
	s = clampf(s, 0.0, length)
	var f: float = s / SAMPLE_STEP
	var i: int = mini(int(floor(f)), points.size() - 2)
	var span: float = distance_of(i + 1) - distance_of(i)
	var t: float = clampf((s - distance_of(i)) / maxf(span, 0.0001), 0.0, 1.0)
	return points[i].lerp(points[i + 1], t)


## Unit direction of travel (start toward campsite) at distance s, smoothed
## over a few metres.
func tangent_at(s: float) -> Vector2:
	var a: Vector2 = position_at(s - 2.0)
	var b: Vector2 = position_at(s + 2.0)
	return (b - a).normalized()


## Unit vector to the right of a hiker walking toward the campsite.
func right_at(s: float) -> Vector2:
	var t: Vector2 = tangent_at(s)
	return Vector2(-t.y, t.x)


## The point `offset` metres to the right (negative: left) of the path at s.
func offset_point(s: float, offset: float) -> Vector2:
	return position_at(s) + right_at(s) * offset


## Yaw (radians about Y) of a body facing along the path at s. A node turned
## by it has its back (+Z) toward the start, so a sign's front (+Z) faces an
## approaching hiker.
func yaw_at(s: float) -> float:
	var t: Vector2 = tangent_at(s)
	return atan2(-t.x, -t.y)


## Profile height at distance s.
func elevation_at(s: float) -> float:
	return _trail.elevation_at(clampf(s, 0.0, length))


## Indices of the samples within `radius` of (x, z), every `stride`-th sample
## only (stride 2 gives samples 2 m apart).
func samples_near(x: float, z: float, radius: float, stride: int = 1) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var low: Vector2i = _bucket_of(Vector2(x - radius, z - radius))
	var high: Vector2i = _bucket_of(Vector2(x + radius, z + radius))
	var radius_sq: float = radius * radius
	for bj: int in range(low.y, high.y + 1):
		for bi: int in range(low.x, high.x + 1):
			var bucket: Variant = _buckets.get(Vector2i(bi, bj))
			if bucket == null:
				continue
			for index: int in bucket as PackedInt32Array:
				if stride > 1 and index % stride != 0:
					continue
				var p: Vector2 = points[index]
				var dx: float = p.x - x
				var dz: float = p.y - z
				if dx * dx + dz * dz < radius_sq:
					result.append(index)
	return result


## Distance from (x, z) to the nearest centre line segment, searching up to
## `max_radius` (returns INF if nothing is that close). Also gives the
## distance along the path of the nearest point through `nearest_s` if a
## one-element array is passed.
func distance_to(x: float, z: float, max_radius: float = 40.0,
		nearest_s: PackedFloat32Array = PackedFloat32Array()) -> float:
	var best: float = INF
	var best_s: float = 0.0
	var p: Vector2 = Vector2(x, z)
	for index: int in samples_near(x, z, max_radius + SAMPLE_STEP):
		for other: int in [index - 1, index]:
			if other < 0 or other + 1 >= points.size():
				continue
			var a: Vector2 = points[other]
			var b: Vector2 = points[other + 1]
			var ab: Vector2 = b - a
			var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
			var d: float = p.distance_to(a + ab * t)
			if d < best:
				best = d
				best_s = lerpf(distance_of(other), distance_of(other + 1), t)
	if nearest_s.size() > 0:
		nearest_s[0] = best_s
	return best if best <= max_radius else INF


func _bucket_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / BUCKET_SIZE)), int(floor(p.y / BUCKET_SIZE)))


## Catmull-Rom curve through the control points, about `step` metres apart.
static func _smooth_line(control: PackedVector2Array, step: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	if control.size() < 2:
		return control
	result.append(control[0])
	var last: int = control.size() - 1
	for i: int in last:
		var p0: Vector2 = control[maxi(i - 1, 0)]
		var p1: Vector2 = control[i]
		var p2: Vector2 = control[i + 1]
		var p3: Vector2 = control[mini(i + 2, last)]
		var count: int = maxi(1, int(ceil(p1.distance_to(p2) / step)))
		for k: int in range(1, count + 1):
			var t: float = float(k) / float(count)
			result.append(0.5 * (2.0 * p1 + (p2 - p0) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	return result


## Points exactly SAMPLE_STEP apart along the dense line (the last one at its end).
func _resample(dense: PackedVector2Array) -> void:
	var cumulative: PackedFloat32Array = PackedFloat32Array([0.0])
	for i: int in range(1, dense.size()):
		cumulative.append(cumulative[i - 1] + dense[i].distance_to(dense[i - 1]))
	length = cumulative[cumulative.size() - 1]
	points.clear()
	var j: int = 0
	var s: float = 0.0
	while s < length:
		while j < dense.size() - 2 and cumulative[j + 1] < s:
			j += 1
		var span: float = cumulative[j + 1] - cumulative[j]
		var t: float = clampf((s - cumulative[j]) / maxf(span, 0.000001), 0.0, 1.0)
		points.append(dense[j].lerp(dense[j + 1], t))
		s += SAMPLE_STEP
	points.append(dense[dense.size() - 1])
	# The last step is shorter; distance_of() clamps to the length.
