extends SceneTree
## Headless: traces strings, writes the fields as a picture and prints timings.
func _init() -> void:
	var y := 0
	var sheet := Image.create_empty(1500, 1100, false, Image.FORMAT_RGBA8)
	for r: Array in [["script", "Midnight City"], ["script", "Café Björk Señorita"], ["jp", "真夜中のドア 駆ける"], ["casual", "Starlite Flamingo"], ["sans", "NO VACANCY MOTEL"], ["deco", "COLOR TV 24 HRS"], ["slab", "EAT ICE COLD"], ["italic", "Idéal Mental ÅØñ"]]:
		var t0 := Time.get_ticks_usec()
		var t := NeonText.trace(r[1], r[0])
		var t1 := Time.get_ticks_usec()
		var img := NeonText.paint(NeonText.place(t, Vector2(0.3, 0.6), 1.0, 0.0, 1, false), Vector2.ZERO, Vector2i(int((t.width + 0.6) * 80), 136), 80.0, 0.2)
		var t2 := Time.get_ticks_usec()
		var n := 0
		for s: PackedVector2Array in t.strokes: n += s.size()
		print("%-22s trace %d ms, paint %d ms, %d strokes, %d points, %.1f em" % [r[1], (t1 - t0) / 1000, (t2 - t1) / 1000, t.strokes.size(), n, t.width])
		for yy in img.get_height():
			for xx in img.get_width():
				var v := 1.0 - smoothstep(0.09, 0.16, img.get_pixel(xx, yy).r)
				img.set_pixel(xx, yy, Color(v, v, v))
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(0, y))
		y += 137
	sheet.save_png("res://shots/signs/trace.png")
	quit()
