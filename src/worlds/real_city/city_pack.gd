extends RefCounted
## Reads the zstd blobs written by tools/mapdata/build_city.py. Safe to call from worker threads.
var index := {}
var _file: FileAccess              ## Held open, so a new bake never mixes with this index.
var _lock := Mutex.new()

const MapStore := preload("res://src/core/map_store.gd")

func _init(path: String) -> void:
	_file = FileAccess.open(MapStore.resolve(path + ".bin"), FileAccess.READ)
	index = JSON.parse_string(FileAccess.get_file_as_string(MapStore.resolve(path + ".json")))

func has(key: String) -> bool:
	return index.has(key)

## {name: PackedByteArray}, empty if the key does not exist.
func read(key: String) -> Dictionary:
	if not index.has(key):
		return {}
	var e: Array = index[key]
	_lock.lock()
	_file.seek(int(e[0]))
	var z := _file.get_buffer(int(e[1]))
	_lock.unlock()
	var b := z.decompress(int(e[2]), FileAccess.COMPRESSION_ZSTD)
	var out := {}
	if b.size() != int(e[2]):
		push_error("City data is damaged: " + key)
		return out
	var p := 4
	for i in b.decode_u32(0):
		var n := b.decode_u32(p)
		var name := b.slice(p + 4, p + 4 + n).get_string_from_ascii()
		p += 4 + n + posmod(-n, 4)
		var l := b.decode_u32(p)
		out[name] = b.slice(p + 4, p + 4 + l)
		p += 4 + l + posmod(-l, 4)
	return out

## Mesh with one surface per name prefix; materials come from `mats` by the same name.
static func mesh(data: Dictionary, names: Array, mats: Dictionary) -> ArrayMesh:
	var m := ArrayMesh.new()
	for n: String in names:
		if not data.has(n + ".v"):
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = data[n + ".v"].to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = data[n + ".n"].to_vector3_array()
		if data.has(n + ".u"):
			a[Mesh.ARRAY_TEX_UV] = data[n + ".u"].to_vector2_array()
		if data.has(n + ".w"):
			a[Mesh.ARRAY_TEX_UV2] = data[n + ".w"].to_vector2_array()
		if data.has(n + ".c"):
			a[Mesh.ARRAY_COLOR] = data[n + ".c"].to_color_array()
		a[Mesh.ARRAY_INDEX] = data[n + ".i"].to_int32_array()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(m.get_surface_count() - 1, mats[n])
	return m
