extends SceneTree
## Run: tools/.venv/bin/python src/atmosphere/tools/bake_pbr.py DIR
##      tools/run.sh cpu -s res://src/atmosphere/tools/bake_pbr.gd -- DIR
func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for n in ["asphalt_pbr", "facade_pbr", "sidewalk_pbr"]:
		var img := Image.load_from_file(dir.path_join(n + ".png"))
		img.generate_mipmaps()
		var err := ResourceSaver.save(ImageTexture.create_from_image(img), "res://src/atmosphere/textures/%s.res" % n, ResourceSaver.FLAG_COMPRESS)
		print(n, " ", img.get_width(), "x", img.get_height(), " mips=", img.get_mipmap_count(), " err=", err)
	quit()
