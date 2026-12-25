class_name NavGrid
extends RefCounted
## Coarse walkability grid for group pathfinding (brief 22 M3, 23).
## Buildings and walls block cells; a Gate is open only for its owner.
## One A* search per group order; every member follows the same path with
## its own formation offset, so 100 soldiers cost one search, not 100.

const CELL := 2.0
const FREE := -1
const BLOCKED := -2

var half: float = 96.0
var n: int = 96
var cells := PackedInt32Array()   # FREE, BLOCKED, or gate owner id (>= 0)


func setup(map_half: float) -> void:
	half = map_half
	n = int(ceil(map_half * 2.0 / CELL))
	cells.resize(n * n)
	cells.fill(FREE)


func rebuild(buildings: Array) -> void:
	cells.fill(FREE)
	for b in buildings:
		mark(b, true)


func mark(b: SimBuilding, on: bool) -> void:
	var h := b.footprint * 0.5 + 0.2
	var a := to_cell(b.pos - Vector2(h, h))
	var c := to_cell(b.pos + Vector2(h, h))
	var v := FREE
	if on:
		v = b.owner if b.type == "gate" else BLOCKED
	for z in range(a.y, c.y + 1):
		for x in range(a.x, c.x + 1):
			cells[z * n + x] = v


func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x + half) / CELL), 0, n - 1), clampi(int((p.y + half) / CELL), 0, n - 1))


func to_world(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * CELL - half, (float(c.y) + 0.5) * CELL - half)


func passable(c: Vector2i, pid: int) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= n or c.y >= n:
		return false
	var v := cells[c.y * n + c.x]
	return v == FREE or v == pid


func walkable_at(p: Vector2, pid: int) -> bool:
	return passable(to_cell(p), pid)


## Straight walk possible between two points (grid ray march)?
func line_clear(a: Vector2, b: Vector2, pid: int) -> bool:
	var d := b - a
	var steps := int(ceil(d.length() / (CELL * 0.5)))
	for i in range(1, steps):
		if not passable(to_cell(a + d * (float(i) / float(steps))), pid):
			return false
	return true


## Nearest passable cell centre to p (spiral search), or p itself.
func nearest_free(p: Vector2, pid: int) -> Vector2:
	var c := to_cell(p)
	if passable(c, pid):
		return p
	for r in range(1, 12):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dz) != r:
					continue
				var cc := c + Vector2i(dx, dz)
				if passable(cc, pid):
					return to_world(cc)
	return p


## A* path from a to b for player pid. Returns smoothed waypoints ending at b
## (or the nearest reachable point). Empty when a straight walk is clear.
func find_path(a: Vector2, b: Vector2, pid: int, max_nodes: int = 12000) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line_clear(a, b, pid):
		return out
	var start := to_cell(a)
	var goal := to_cell(nearest_free(b, pid))
	var start_i := start.y * n + start.x
	var goal_i := goal.y * n + goal.x
	var g := {start_i: 0.0}
	var came := {}
	var heap: Array = [[_h(start, goal), start_i]]
	var closed := {}
	var best_i := start_i
	var best_h := _h(start, goal)
	var expanded := 0
	while not heap.is_empty() and expanded < max_nodes:
		var cur: int = _pop(heap)[1]
		if closed.has(cur):
			continue
		closed[cur] = true
		expanded += 1
		if cur == goal_i:
			best_i = cur
			break
		var cc := Vector2i(cur % n, cur / n)
		var hh := _h(cc, goal)
		if hh < best_h:
			best_h = hh
			best_i = cur
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var nc := cc + Vector2i(dx, dz)
				if not passable(nc, pid) and nc != start:
					continue
				if dx != 0 and dz != 0 and (not passable(cc + Vector2i(dx, 0), pid) or not passable(cc + Vector2i(0, dz), pid)):
					continue  # no corner cutting
				var ni := nc.y * n + nc.x
				var ng: float = g[cur] + (1.4142 if dx != 0 and dz != 0 else 1.0)
				if ng < float(g.get(ni, INF)):
					g[ni] = ng
					came[ni] = cur
					_push(heap, [ng + _h(nc, goal), ni])
	# Rebuild and smooth (keep only turning points with line of sight).
	var raw: Array[Vector2] = []
	var i := best_i
	while i != start_i and came.has(i):
		raw.push_front(to_world(Vector2i(i % n, i / n)))
		i = came[i]
	if raw.is_empty():
		return out
	if best_i == goal_i:
		raw[raw.size() - 1] = b if walkable_at(b, pid) else raw[raw.size() - 1]
	var anchor := a
	var k := 0
	while k < raw.size():
		var far := k
		for j in range(raw.size() - 1, k, -1):
			if line_clear(anchor, raw[j], pid):
				far = j
				break
		out.append(raw[far])
		anchor = raw[far]
		k = far + 1
	return out


static func _h(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dz := absi(a.y - b.y)
	return float(maxi(dx, dz)) + 0.4142 * float(mini(dx, dz))


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t: Array = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	var size := heap.size()
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < size and heap[l][0] < heap[m][0]:
			m = l
		if r < size and heap[r][0] < heap[m][0]:
			m = r
		if m == i:
			break
		var t: Array = heap[m]
		heap[m] = heap[i]
		heap[i] = t
		i = m
	return top
