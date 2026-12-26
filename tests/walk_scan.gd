extends RefCounted
## Shared walkability scan for map tests (not a test file itself). Samples the
## ground on a grid and checks that every spot the player can get to
## (climbing up to REACH_CLIMB) can also be left again (climbing at most
## ESCAPE_CLIMB). Obstacles between cells are found with rays at knee and
## chest height. A cell is walkable when its floor is not too steep and a
## standing player there touches nothing (PlayerMovement.is_start_clear).

const MovementScript: GDScript = preload("res://scripts/player/player_movement.gd")

## The jump is treated as reaching 1.6 m when getting somewhere, but only
## 0.9 m when getting back out (a safe margin).
const REACH_CLIMB: float = 1.6
const ESCAPE_CLIMB: float = 0.9
const MAX_FLOOR_ANGLE_COS: float = 0.7071


## Scans `size` cells from `origin` (x, z), `step` metres apart, starting the
## search at `start`. `include` (optional, (x, z) -> bool) limits the scan to
## part of the map. Returns {start_walkable: bool, reach: int (cells
## reachable), traps: PackedStringArray (cells reachable but not escapable)}.
static func find_traps(space: PhysicsDirectSpaceState3D, origin: Vector2, size: Vector2i,
		step: float, start: Vector3, ray_top: float, ray_bottom: float,
		include: Callable = Callable()) -> Dictionary:
	var count: int = size.x * size.y
	var heights: PackedFloat32Array = PackedFloat32Array()
	var walkable: PackedByteArray = PackedByteArray()
	heights.resize(count)
	walkable.resize(count)
	for j: int in size.y:
		for i: int in size.x:
			var x: float = origin.x + float(i) * step
			var z: float = origin.y + float(j) * step
			if include.is_valid() and not include.call(x, z):
				continue
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(x, ray_top, z), Vector3(x, ray_bottom, z)))
			var index: int = j * size.x + i
			if hit.is_empty():
				continue
			var feet: Vector3 = hit["position"]
			heights[index] = feet.y
			if (hit["normal"] as Vector3).y >= MAX_FLOOR_ANGLE_COS \
					and MovementScript.is_start_clear(space, feet):
				walkable[index] = 1

	var si: int = clampi(int(round((start.x - origin.x) / step)), 0, size.x - 1)
	var sj: int = clampi(int(round((start.z - origin.y) / step)), 0, size.y - 1)
	var start_index: int = sj * size.x + si
	var result: Dictionary = {"start_walkable": walkable[start_index] == 1, "reach": 0,
			"traps": PackedStringArray()}
	if walkable[start_index] == 0:
		return result
	var grid: Dictionary = {"space": space, "origin": origin, "size": size, "step": step,
			"heights": heights, "walkable": walkable, "open": {}}
	var reach: Dictionary = _flood(grid, start_index, REACH_CLIMB, false)
	var escape: Dictionary = _flood(grid, start_index, ESCAPE_CLIMB, true)
	var traps: PackedStringArray = PackedStringArray()
	for index: int in reach:
		if not escape.has(index):
			traps.append("(%.1f, %.1f, %.1f)" % [origin.x + float(index % size.x) * step,
					heights[index], origin.y + float(index / size.x) * step])
	result["reach"] = reach.size()
	result["traps"] = traps
	return result


## Breadth-first search over the grid. Forward: cells reachable from start.
## Reverse: cells from which start is reachable. Moving up more than `climb`
## is not allowed; moving down is always allowed.
static func _flood(grid: Dictionary, start: int, climb: float, reverse: bool) -> Dictionary:
	var size: Vector2i = grid["size"]
	var heights: PackedFloat32Array = grid["heights"]
	var walkable: PackedByteArray = grid["walkable"]
	var seen: Dictionary = {start: true}
	var queue: Array[int] = [start]
	var head: int = 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		var ci: int = current % size.x
		var cj: int = current / size.x
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni: int = ci + offset.x
			var nj: int = cj + offset.y
			if ni < 0 or nj < 0 or ni >= size.x or nj >= size.y:
				continue
			var next: int = nj * size.x + ni
			if seen.has(next) or walkable[next] == 0:
				continue
			var rise: float = heights[current] - heights[next] if reverse \
					else heights[next] - heights[current]
			if rise > climb:
				continue
			if not _is_open(grid, current, next):
				continue
			seen[next] = true
			queue.append(next)
	return seen


static func _is_open(grid: Dictionary, a: int, b: int) -> bool:
	var cache: Dictionary = grid["open"]
	var key: Vector2i = Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	var size: Vector2i = grid["size"]
	var origin: Vector2 = grid["origin"]
	var step: float = grid["step"]
	var heights: PackedFloat32Array = grid["heights"]
	var space: PhysicsDirectSpaceState3D = grid["space"]
	var top: float = maxf(heights[a], heights[b])
	var pa: Vector2 = origin + Vector2(float(a % size.x), float(a / size.x)) * step
	var pb: Vector2 = origin + Vector2(float(b % size.x), float(b / size.x)) * step
	var open: bool = true
	for lift: float in [0.5, 1.2]:
		var query := PhysicsRayQueryParameters3D.create(
				Vector3(pa.x, top + lift, pa.y), Vector3(pb.x, top + lift, pb.y))
		if not space.intersect_ray(query).is_empty():
			open = false
			break
	cache[key] = open
	return open
