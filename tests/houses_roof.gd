extends SceneTree
## Sweeps every real footprint. cpu: tools/run.sh cpu -s res://tests/houses_roof.gd -- [valley|miami]
var stats := []
func _init() -> void:
	for region in ["valley", "miami"]:
		var list := load_polys(region)
		var res := []
		res.resize(list.size())
		var t0 := Time.get_ticks_msec()
		var g := WorkerThreadPool.add_group_task(func(k: int) -> void:
			var p := HouseRoof.clean(list[k])
			if p.size() < 3 or Geometry2D.triangulate_polygon(p).is_empty():
				res[k] = [0, 0, 0.0, 0]
				return
			var w := PackedFloat32Array()
			w.resize(p.size())
			w.fill(1.0)
			var u0 := Time.get_ticks_usec()
			var r := HouseRoof.sweep(p, w)
			var u1 := Time.get_ticks_usec()
			res[k] = [p.size(), 1 if r.ok else 2, HouseRoof.covered(r) / -HouseRoof.area(p), u1 - u0, r.faces.size()], list.size())
		WorkerThreadPool.wait_for_group_task_completion(g)
		var bad := 0; var fail := 0; var inv := 0; var us := 0; var small := 0; var usmall := 0; var nf := 0; var nv := 0
		var ex := []
		for k in res.size():
			var r: Array = res[k]
			if r[1] == 0: inv += 1; continue
			if r[1] == 2: fail += 1
			if absf(r[2] - 1.0) > 0.01:
				bad += 1
				if ex.size() < 8: ex.append([k, r])
			us += r[3]
			if r[0] <= 14: small += 1; usmall += r[3]; nf += r[4]; nv += r[0]
		print(region, " n=", res.size(), " invalid=", inv, " guard=", fail, " area_off=", bad, " ms=", Time.get_ticks_msec() - t0, " us/sweep=", us / res.size(), " us(<=14v)=", usmall / small, " verts=", float(nv) / small, " faces=", float(nf) / small)
		print(ex)
	quit()

static func load_polys(region: String) -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mapdata/raw/%s/buildings.json" % region))
	var out := []
	for e: Dictionary in d.elements:
		var g: Variant = e.get("geometry")
		if g == null:
			for m: Dictionary in e.get("members", []):
				if m.role == "outer" and m.has("geometry"):
					g = m.geometry
					break
		if g == null or g.size() < 4: continue
		var k := 111320.0 * cos(deg_to_rad(g[0].lat))
		var p := PackedVector2Array()
		for q: Dictionary in g:
			p.append(Vector2((q.lon - g[0].lon) * k, -(q.lat - g[0].lat) * 110950.0))
		out.append(p)
	return out
