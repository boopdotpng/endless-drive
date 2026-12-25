class_name RouteData extends RefCounted
## Reads the files that tools/mapdata/build_route.py writes. Read-only after open(), so safe on any thread.
## Map coordinates are metres held as doubles or integers; anything in a Vector3 is relative to some origin.

const TILE_BIAS := 1 << 19

var dir := ""
var meta := {}
var count := 0                     ## Stations along the centreline.
var step := 3.0                    ## Metres between stations.
var half := 4.35                   ## Half width of the pavement.
var lane_x := 1.8                  ## Lane centre, metres from the centreline.
var xyz := PackedInt32Array()      ## Millimetres.
var bank := PackedInt32Array()     ## Cross slope x 1e4, + drops to the right.
var curve := PackedInt32Array()    ## Curvature x 1e6 per metre, + turns right.
var sh_l := PackedByteArray()      ## Shoulder width, decimetres.
var sh_r := PackedByteArray()
var flags := PackedByteArray()     ## 1 rail left, 2 rail right, 4 bridge.
var tiles := {}                    ## key -> [offset, bytes, base, min_y, max_y]
var trees := {}                    ## Vector2i -> [offset, count]

func open(folder: String) -> bool:
	dir = folder.path_join("")
	var f := FileAccess.open(dir + "route.bin", FileAccess.READ)
	if f == null:
		push_error("Route data missing: %s. Run tools/mapdata/build_route.py" % dir)
		return false
	meta = JSON.parse_string(FileAccess.get_file_as_string(dir + "route.json"))
	f.get_32()
	count = f.get_32()
	xyz = f.get_buffer(count * 12).to_int32_array()
	bank = f.get_buffer(count * 4).to_int32_array()
	curve = f.get_buffer(count * 4).to_int32_array()
	sh_l = f.get_buffer(count)
	sh_r = f.get_buffer(count)
	flags = f.get_buffer(count)
	step = meta.step
	half = meta.half
	lane_x = meta.lane * 0.5
	var idx := FileAccess.get_file_as_bytes(dir + "tiles.idx").to_int32_array()
	for i in range(0, idx.size(), 8):
		tiles[key(idx[i], idx[i + 1], idx[i + 2])] = [idx[i + 3], idx[i + 4], idx[i + 5], idx[i + 6] * 0.1, idx[i + 7] * 0.1]
	idx = FileAccess.get_file_as_bytes(dir + "trees.idx").to_int32_array()
	for i in range(0, idx.size(), 4):
		trees[Vector2i(idx[i], idx[i + 1])] = [idx[i + 2], idx[i + 3]]
	return true

static func key(level: int, ix: int, iz: int) -> int:
	return (level << 40) | ((ix + TILE_BIAS) << 20) | (iz + TILE_BIAS)

func x(i: int) -> float: return xyz[i * 3] * 0.001
func y(i: int) -> float: return xyz[i * 3 + 1] * 0.001
func z(i: int) -> float: return xyz[i * 3 + 2] * 0.001

## Station position relative to an integer map origin.
func rel(i: int, ox: int, oz: int) -> Vector3:
	return Vector3((xyz[i * 3] - ox * 1000) * 0.001, xyz[i * 3 + 1] * 0.001, (xyz[i * 3 + 2] - oz * 1000) * 0.001)

## Unit direction of travel (start to end), including the grade.
func tangent(i: int) -> Vector3:
	var a := maxi(i - 1, 0) * 3
	var b := mini(i + 1, count - 1) * 3
	return Vector3(xyz[b] - xyz[a], xyz[b + 1] - xyz[a + 1], xyz[b + 2] - xyz[a + 2]).normalized()

## Unit vector to the right of travel, tilted by the banking.
func right(i: int) -> Vector3:
	var t := tangent(i)
	var h := Vector2(t.x, t.z).normalized()
	return Vector3(-h.y, -bank[i] * 1e-4, h.x)

func shoulder(i: int, side: int) -> float:
	return (sh_r[i] if side > 0 else sh_l[i]) * 0.1

func is_bridge(i: int) -> bool:
	return flags[i] & 4 != 0

## Nearest station to a map position. With a hint only the neighbourhood is searched.
func nearest(mx: float, mz: float, hint := -1) -> int:
	var lo := 0
	var hi := count - 1
	var stride := 16
	if hint >= 0:
		lo = maxi(hint - 60, 0)
		hi = mini(hint + 60, count - 1)
		stride = 4
	var best := lo
	var bd := INF
	for i in range(lo, hi + 1, stride):
		var dx := xyz[i * 3] * 0.001 - mx
		var dz := xyz[i * 3 + 2] * 0.001 - mz
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = i
	for i in range(maxi(best - stride, 0), mini(best + stride, count - 1) + 1):
		var dx := xyz[i * 3] * 0.001 - mx
		var dz := xyz[i * 3 + 2] * 0.001 - mz
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = i
	return best

func read(file: String, offset: int, size: int) -> PackedByteArray:
	var f := FileAccess.open(dir + file, FileAccess.READ)
	f.seek(offset)
	return f.get_buffer(size)
