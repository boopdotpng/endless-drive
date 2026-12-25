extends SceneTree
## tools/run.sh cpu -s res://src/atmosphere/tools/bake_words.gd -- DIR   (after bake_words.py DIR)
func _init() -> void:
	var img := Image.load_from_file(OS.get_cmdline_user_args()[0].path_join("words.png"))
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	print("words ", ResourceSaver.save(ImageTexture.create_from_image(img), "res://src/atmosphere/textures/words.res", ResourceSaver.FLAG_COMPRESS))
	quit()
