class_name MapData
extends RefCounted
## Pure data description of a generated map. Built by MapGenerator from a seed;
## the same seed + settings always gives an identical MapData (brief 14, 23).
## World coordinates: X/Z in metres, map centred on the origin, spanning
## [-size_m/2, +size_m/2] on both axes. Y is up.

enum Ground { GRASS, DIRT, SAND, ROCK, RIVERBED, FIELD_GRASS, FOREST_FLOOR }

var seed_value: int = 0
var type_id: String = "continent"
var size_id: String = "medium"
var player_count: int = 2
var size_m: float = 256.0
var cell_m: float = 2.0
var res: int = 0                           # vertices per side

var heights := PackedFloat32Array()        # res*res, metres
var ground := PackedByteArray()            # res*res, Ground enum
var water := PackedFloat32Array()          # res*res, 0 = dry, 1 = river centre
var tint := PackedFloat32Array()           # res*res, 0..1 colour variation

var starts: Array[Vector2] = []            # one per player, world XZ
var rivers: Array[PackedVector2Array] = [] # centre-lines, world XZ
var river_width_m: float = 0.0
var oases: Array[Vector2] = []
# Resource nodes: {kind: "forest"|"ore_deposit", pos: Vector2, radius: float,
#                  slots: int, rich: bool, owner_hint: int (-1 = neutral)}
var nodes: Array[Dictionary] = []
var rich_spots: Array[Vector2] = []
# Decorations: {kind: String, pos: Vector2, rot: float, scale: float}
var decorations: Array[Dictionary] = []


func half() -> float:
	return size_m * 0.5


func index(ix: int, iz: int) -> int:
	return iz * res + ix


func vertex_pos(ix: int, iz: int) -> Vector2:
	return Vector2(-half() + ix * cell_m, -half() + iz * cell_m)


func in_bounds(p: Vector2, margin: float = 0.0) -> bool:
	var h := half() - margin
	return p.x >= -h and p.x <= h and p.y >= -h and p.y <= h


## Bilinear height lookup at a world XZ position.
func height_at(p: Vector2) -> float:
	var fx := clampf((p.x + half()) / cell_m, 0.0, res - 1.001)
	var fz := clampf((p.y + half()) / cell_m, 0.0, res - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[index(ix, iz)]
	var h10 := heights[index(ix + 1, iz)]
	var h01 := heights[index(ix, iz + 1)]
	var h11 := heights[index(ix + 1, iz + 1)]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func water_at(p: Vector2) -> float:
	var ix := clampi(int(round((p.x + half()) / cell_m)), 0, res - 1)
	var iz := clampi(int(round((p.y + half()) / cell_m)), 0, res - 1)
	return water[index(ix, iz)]


## Every point of the map is walkable: rivers are shallow (brief 14).
func is_walkable(p: Vector2) -> bool:
	return in_bounds(p)


func distance_to_river(p: Vector2) -> float:
	var best := INF
	for line in rivers:
		for i in line.size() - 1:
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p))
	return best


func nodes_of(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in nodes:
		if n.kind == kind:
			out.append(n)
	return out


## Stable fingerprint used by determinism tests and save validation.
func checksum() -> int:
	var h := hash([seed_value, type_id, size_id, player_count, res])
	h = hash([h, heights.to_byte_array().hex_encode().hash()])
	h = hash([h, ground.hex_encode().hash()])
	h = hash([h, str(starts).hash(), str(nodes).hash(), decorations.size()])
	return h
