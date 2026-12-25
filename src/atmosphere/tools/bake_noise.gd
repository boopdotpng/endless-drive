extends SceneTree
## Run: tools/.venv/bin/python src/atmosphere/tools/bake_noise.py DIR
##      tools/run.sh cpu -s res://src/atmosphere/tools/bake_noise.gd -- DIR
func _init() -> void:
	for n in ["noise", "asphalt", "waves"]:
		var img := Image.load_from_file(OS.get_cmdline_user_args()[0].path_join(n + ".png"))
		img.generate_mipmaps()
		print(n, " ", ResourceSaver.save(ImageTexture.create_from_image(img), "res://src/atmosphere/textures/%s.res" % n, ResourceSaver.FLAG_COMPRESS))
	quit()
