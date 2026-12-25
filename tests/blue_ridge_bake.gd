extends Node
## Renders the kit's near trees into raw card images: tools/run.sh gpu res://tests/blue_ridge_bake.tscn
## then tools/.venv/bin/python tools/mapdata/blue_ridge/finish_cards.py
const SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D atlas : filter_linear_mipmap_anisotropic;
uniform sampler2D mist_noise : repeat_enable, filter_linear_mipmap;
uniform float bare;
varying float up;
void vertex() { up = VERTEX.y; if (bare > 0.5 && COLOR.b > 0.75 && UV2.x < 0.5) VERTEX = vec3(0.0, -50.0, 0.0); }
void fragment() {
	vec3 o = vec3(COLOR.r * (0.45 + 0.5 * texture(mist_noise, UV * vec2(1.0, 0.3)).b), 0.5, 1.0);
	float a = 1.0;
	if (COLOR.b > 0.25) {
		vec4 c = texture(atlas, UV);
		a = c.a;
		o = vec3(COLOR.r * (0.35 + 0.65 * c.r), clamp(c.g * 0.7 + COLOR.g * 0.3, 0.0, 1.0), c.b);
	}
	if (a < 0.45 || up < 0.0) discard;
	ALBEDO = o;
}"

func _ready() -> void:
	CityMaterials.ensure_globals()
	var kit := MountainKit.new()
	MountainTrees.prepare(kit)
	var vp := SubViewport.new()
	vp.size = Vector2i(6 * 512, 2 * 768)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(vp)
	var sh := Shader.new()
	sh.code = SHADER
	for row in 2:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("atlas", load(MountainKit.DIR + "textures/foliage.png"))
		m.set_shader_parameter("mist_noise", load(MountainKit.DIR + "textures/noise.png"))
		m.set_shader_parameter("bare", float(row))
		for k in 6:
			var mi := MeshInstance3D.new()
			mi.mesh = MountainTrees.near[k]
			mi.material_override = m
			mi.position = Vector3((k + 0.5) * 13.0, 19.5 * (1 - row), 0)
			vp.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 39.0
	cam.position = Vector3(39.0, 19.5, 50)
	vp.add_child(cam)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/br_cards_raw.png")
	for k in 6:
		print("tree %d: %d triangles" % [k, MountainTrees.near[k].surface_get_array_len(0) / 3])
	get_tree().quit()
