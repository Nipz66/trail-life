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
## shortest_route pulls the route straight over at most this many cells at a time.
const LOOK_AHEAD: int = 60


## Scans `size` cells from `origin` (x, z), `step` metres apart, starting the
## search at `start`. `include` (optional, (x, z) -> bool) limits the scan to
## part of the map. Returns {start_walkable: bool, reach: int (cells
## reachable), reached: Dictionary (their cell indices), traps:
## PackedStringArray (cells reachable but not escapable)}.
static func find_traps(space: PhysicsDirectSpaceState3D, origin: Vector2, size: Vector2i,
		step: float, start: Vector3, ray_top: float, ray_bottom: float,
		include: Callable = Callable()) -> Dictionary:
	var grid: Dictionary = scan_grid(space, origin, size, step, ray_top, ray_bottom, include)
	return find_traps_in(grid, start)


## Samples the ground on the grid once (shared by find_traps_in and
## shortest_route). Returns the grid dictionary those functions take.
static func scan_grid(space: PhysicsDirectSpaceState3D, origin: Vector2, size: Vector2i,
		step: float, ray_top: float, ray_bottom: float,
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
	return {"space": space, "origin": origin, "size": size, "step": step,
			"heights": heights, "walkable": walkable, "open": {}}


## The trap check on a scanned grid (see find_traps).
static func find_traps_in(grid: Dictionary, start: Vector3) -> Dictionary:
	var start_index: int = cell_of(grid, Vector2(start.x, start.z))
	var walkable: PackedByteArray = grid["walkable"]
	var heights: PackedFloat32Array = grid["heights"]
	var size: Vector2i = grid["size"]
	var origin: Vector2 = grid["origin"]
	var step: float = grid["step"]
	var result: Dictionary = {"start_walkable": walkable[start_index] == 1, "reach": 0,
			"traps": PackedStringArray()}
	if walkable[start_index] == 0:
		return result
	var reach: Dictionary = _flood(grid, start_index, REACH_CLIMB, false)
	var escape: Dictionary = _flood(grid, start_index, ESCAPE_CLIMB, true)
	var traps: PackedStringArray = PackedStringArray()
	for index: int in reach:
		if not escape.has(index):
			traps.append("(%.1f, %.1f, %.1f)" % [origin.x + float(index % size.x) * step,
					heights[index], origin.y + float(index / size.x) * step])
	result["reach"] = reach.size()
	result["reached"] = reach
	result["traps"] = traps
	return result


## Index of the grid cell nearest to (x, z).
static func cell_of(grid: Dictionary, p: Vector2) -> int:
	var size: Vector2i = grid["size"]
	var origin: Vector2 = grid["origin"]
	var step: float = grid["step"]
	var i: int = clampi(int(round((p.x - origin.x) / step)), 0, size.x - 1)
	var j: int = clampi(int(round((p.y - origin.y) / step)), 0, size.y - 1)
	return j * size.x + i


static func _cell_point(grid: Dictionary, index: int) -> Vector2:
	var size: Vector2i = grid["size"]
	var origin: Vector2 = grid["origin"]
	return origin + Vector2(float(index % size.x), float(index / size.x)) * float(grid["step"])


## The shortest walkable route between two points on a scanned grid: a
## search over the 8 neighbours of every cell (climbing up to REACH_CLIMB,
## like getting somewhere in find_traps; a diagonal step also needs both side
## cells), then pulled straight wherever a straight line stays on walkable,
## open cells. Returns {found: bool, length: float (metres on the map, x and
## z), points: PackedVector2Array}.
static func shortest_route(grid: Dictionary, from: Vector2, to: Vector2) -> Dictionary:
	var size: Vector2i = grid["size"]
	var step: float = grid["step"]
	var heights: PackedFloat32Array = grid["heights"]
	var walkable: PackedByteArray = grid["walkable"]
	var start: int = _nearest_walkable(grid, cell_of(grid, from))
	var goal: int = _nearest_walkable(grid, cell_of(grid, to))
	var result: Dictionary = {"found": false, "length": INF, "points": PackedVector2Array()}
	if start < 0 or goal < 0:
		return result
	var count: int = size.x * size.y
	var best: PackedFloat32Array = PackedFloat32Array()
	best.resize(count)
	best.fill(INF)
	var came: PackedInt32Array = PackedInt32Array()
	came.resize(count)
	came.fill(-1)
	var done: PackedByteArray = PackedByteArray()
	done.resize(count)
	var heap_cost: PackedFloat32Array = PackedFloat32Array()
	var heap_cell: PackedInt32Array = PackedInt32Array()
	best[start] = 0.0
	_heap_push(heap_cost, heap_cell, 0.0, start)
	var diagonal: float = step * sqrt(2.0)
	var goal_point: Vector2 = _cell_point(grid, goal)
	while heap_cell.size() > 0:
		var current: int = heap_cell[0]
		_heap_pop(heap_cost, heap_cell)
		if done[current] == 1:
			continue
		done[current] = 1
		if current == goal:
			break
		var ci: int = current % size.x
		var cj: int = current / size.x
		for dj: int in [-1, 0, 1]:
			for di: int in [-1, 0, 1]:
				if di == 0 and dj == 0:
					continue
				var ni: int = ci + di
				var nj: int = cj + dj
				if ni < 0 or nj < 0 or ni >= size.x or nj >= size.y:
					continue
				var next: int = nj * size.x + ni
				if done[next] == 1 or walkable[next] == 0:
					continue
				if heights[next] - heights[current] > REACH_CLIMB:
					continue
				if di != 0 and dj != 0:
					var side_a: int = cj * size.x + ni
					var side_b: int = nj * size.x + ci
					if walkable[side_a] == 0 or walkable[side_b] == 0 \
							or not _is_open(grid, current, side_a) or not _is_open(grid, current, side_b) \
							or not _is_open(grid, side_a, next) or not _is_open(grid, side_b, next):
						continue
				elif not _is_open(grid, current, next):
					continue
				var cost: float = best[current] + (diagonal if di != 0 and dj != 0 else step)
				if cost < best[next]:
					best[next] = cost
					came[next] = current
					var estimate: float = _cell_point(grid, next).distance_to(goal_point)
					_heap_push(heap_cost, heap_cell, cost + estimate, next)
	if came[goal] < 0 and goal != start:
		return result
	var cells: PackedInt32Array = PackedInt32Array([goal])
	while cells[cells.size() - 1] != start:
		cells.append(came[cells[cells.size() - 1]])
	cells.reverse()
	# Pull the route straight: from each kept cell, jump to the furthest later
	# cell that a straight line reaches.
	var points: PackedVector2Array = PackedVector2Array([_cell_point(grid, cells[0])])
	var at: int = 0
	while at < cells.size() - 1:
		# The furthest cell (up to LOOK_AHEAD on) a straight line reaches.
		var furthest: int = at + 1
		var k: int = mini(at + LOOK_AHEAD, cells.size() - 1)
		while k > at + 1:
			if _line_is_clear(grid, cells[at], cells[k]):
				furthest = k
				break
			k -= 2
		points.append(_cell_point(grid, cells[furthest]))
		at = furthest
	var length: float = 0.0
	for p: int in range(1, points.size()):
		length += points[p - 1].distance_to(points[p])
	result["found"] = true
	result["length"] = length
	result["grid_length"] = best[goal]
	result["points"] = points
	return result


## True when walking straight from cell a to cell b crosses only walkable,
## open cells (sampled every half cell) and never climbs more than
## REACH_CLIMB between neighbouring samples.
static func _line_is_clear(grid: Dictionary, a: int, b: int) -> bool:
	var walkable: PackedByteArray = grid["walkable"]
	var heights: PackedFloat32Array = grid["heights"]
	var step: float = grid["step"]
	var pa: Vector2 = _cell_point(grid, a)
	var pb: Vector2 = _cell_point(grid, b)
	var samples: int = maxi(1, int(ceil(pa.distance_to(pb) / (step * 0.5))))
	var previous: int = a
	for k: int in range(1, samples + 1):
		var cell: int = cell_of(grid, pa.lerp(pb, float(k) / float(samples)))
		if cell == previous:
			continue
		if walkable[cell] == 0 or heights[cell] - heights[previous] > REACH_CLIMB:
			return false
		if not _is_open(grid, previous, cell):
			return false
		previous = cell
	return true


static func _nearest_walkable(grid: Dictionary, index: int) -> int:
	var walkable: PackedByteArray = grid["walkable"]
	var size: Vector2i = grid["size"]
	if walkable[index] == 1:
		return index
	for radius: int in range(1, 6):
		for dj: int in range(-radius, radius + 1):
			for di: int in range(-radius, radius + 1):
				var i: int = index % size.x + di
				var j: int = index / size.x + dj
				if i >= 0 and j >= 0 and i < size.x and j < size.y and walkable[j * size.x + i] == 1:
					return j * size.x + i
	return -1


static func _heap_push(costs: PackedFloat32Array, cells: PackedInt32Array, cost: float, cell: int) -> void:
	costs.append(cost)
	cells.append(cell)
	var i: int = costs.size() - 1
	while i > 0:
		var parent: int = (i - 1) / 2
		if costs[parent] <= costs[i]:
			break
		var c: float = costs[parent]
		costs[parent] = costs[i]
		costs[i] = c
		var n: int = cells[parent]
		cells[parent] = cells[i]
		cells[i] = n
		i = parent


static func _heap_pop(costs: PackedFloat32Array, cells: PackedInt32Array) -> void:
	var last: int = costs.size() - 1
	costs[0] = costs[last]
	cells[0] = cells[last]
	costs.resize(last)
	cells.resize(last)
	var i: int = 0
	while true:
		var l: int = i * 2 + 1
		var r: int = l + 1
		var smallest: int = i
		if l < last and costs[l] < costs[smallest]:
			smallest = l
		if r < last and costs[r] < costs[smallest]:
			smallest = r
		if smallest == i:
			break
		var c: float = costs[smallest]
		costs[smallest] = costs[i]
		costs[i] = c
		var n: int = cells[smallest]
		cells[smallest] = cells[i]
		cells[i] = n
		i = smallest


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
