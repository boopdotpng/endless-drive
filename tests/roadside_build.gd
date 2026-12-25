extends SceneTree
## Headless: builds every kind in every region at three LODs; prints triangles and times.
func _init() -> void:
	NeonText.words_texture()
	var worst := 0
	for kind in RoadsideKit.KINDS:
		var line := "%-13s" % kind
		for lod in 3:
			var tris := 0
			var most := 0
			for i in RoadsideKit.REGIONS.size():
				var t0 := Time.get_ticks_usec()
				var b := RoadsideKit.build(kind, RoadsideKit.REGIONS[i], 7 + i, lod)
				var ms := (Time.get_ticks_usec() - t0) / 1000
				most = maxi(most, ms)
				var n: int = b.surfaces[0][Mesh.ARRAY_INDEX].size() / 3 + (b.surfaces[1][Mesh.ARRAY_INDEX].size() / 3 if b.surfaces[1].size() else 0)
				tris = maxi(tris, n)
				for v: Vector3 in b.surfaces[0][Mesh.ARRAY_VERTEX]:
					if not v.is_finite(): print("BAD vertex in ", kind); break
			line += "  L%d %6d tris %4d ms" % [lod, tris, most]
		print(line)
	print("words used ", NeonText._words.size(), " of ", NeonText.LAYERS)
	quit()
