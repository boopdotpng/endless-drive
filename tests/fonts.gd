extends Control
func _ready() -> void:
	get_window().size = Vector2i(1728, 1080)
	var bg := ColorRect.new()
	bg.color = Color("241a35")
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	var songs := [["Visages - Idéal Mental", "Lorien Testard"], ["Calm After the Storm", "Chris Remo"], ["夜に駆ける (Midnight)", "Test, Björk"]]
	var y := 24
	for f: Array in [["Bodoni 72", true, 400], ["Didot", true, 400], ["Snell Roundhand", false, 700], ["SignPainter", false, 400], ["Savoye LET", false, 400], ["Hoefler Text", true, 400], ["Futura", false, 500]]:
		for i in 3:
			var c := SongCard.new()
			c.title_font = SongCard.make_font([f[0]], f[2], f[1])
			c.position = Vector2(30 + i * 570, y)
			add_child(c)
			c.show_song(songs[i][0], songs[i][1] + "   [" + f[0] + "]")
			c._t = 2.5
			c._title.size.x = 530
		y += 148
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/fonts.png")
	get_tree().quit()
