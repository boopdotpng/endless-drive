extends RefCounted
## Meshes and materials that turn the shared city kit into Dubai. Main thread, once.
const DIR := "res://src/worlds/dubai/shaders/"

static func shader(name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + name + ".gdshader")
	return m

static func std(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func apply(kit: RefCounted, data_dir: String) -> void:
	var m: Dictionary = kit.mats
	m.merge({
		"pale": std(Color(0.62, 0.58, 0.51), 0.75), "ivory": std(Color(0.78, 0.72, 0.62), 0.7), "gold": std(Color(0.83, 0.60, 0.26), 0.28, 0.9),
		"raw": std(Color(0.40, 0.385, 0.36), 0.9), "hoarding": std(Color(0.30, 0.42, 0.52), 0.6), "crane": std(Color(0.80, 0.42, 0.06), 0.55),
		"glow_warm": kit._glow(Color(1.0, 0.74, 0.42), 1.5, 0.0), "glow_cool": kit._glow(Color(0.80, 0.92, 1.0), 1.4, 0.0), "bridge_glass": kit._glow(Color(0.62, 0.80, 0.95), 0.34, 0.0),
		"glow_blue": kit._glow(Color(0.16, 0.42, 1.0), 2.4, 0.0), "glow_green": kit._glow(Color(0.25, 1.0, 0.55), 2.2, 0.0),
		"flood": kit._glow(Color(1.0, 0.80, 0.52), 2.0, 0.0), "concrete": std(Color(0.50, 0.475, 0.43), 0.82),
	}, true)
	m["sidewalk"] = _variant(CityMaterials.sidewalk(), [])
	m["facade"] = _facade()
	m["lod"] = m["facade"]
	var s := shader("signs")
	s.set_shader_parameter("atlas", _atlas(data_dir + "/signs.dat"))
	s.set_shader_parameter("road_atlas", _atlas(data_dir + "/roadsigns.dat"))
	m["signs"] = s
	kit.lamp = _lamp()
	Plants.prepare()
	for lod in 3:
		Plants.material("date_palm", lod).set_shader_parameter("fairy", 1.0)

## The shared facade without brick, with glazed lobbies in place of most shopfronts and plain garden walls round villas.
static func _facade() -> Material:
	return _variant(CityMaterials.facade(), [
		["step(rs.w, 0.6);", "0.0;"],
		["float open = step(sh.x, 0.62);", "float lobby = max(step(0.36, fract(seed * 0.377)), glassy * step(0.12, fract(seed * 0.377))); float villa = (1.0 - glassy) * step(b_dim.x, 11.5); float open = max(step(sh.x, 0.62), lobby);"],
		["float sg = sw *", "sw *= 1.0 - villa * step(0.22, sh.y); float sg = sw *"],
		["float sign_m = ", "float sign_m = (1.0 - lobby) * (1.0 - villa) * "],
		["gem += hue * 0.8 *", "gem += (1.0 - lobby) * (1.0 - villa) * hue * 0.8 *"],
		["sh, 1.0, 1.0, hue)", "sh, 1.0, 1.0 - lobby, hue)"],
	])

## A shared material with small changes to its code. Falls back to the original if the shared shader has moved on.
## Light thrown back from the street is warm white here, not neon.
static func _variant(base: ShaderMaterial, edits: Array) -> Material:
	var code := base.shader.code
	for r: Array in edits:
		if not code.contains(r[0]):
			push_warning("Dubai: the shared shader changed near '%s'" % r[0])
			return base
		code = code.replace(r[0], r[1])
	var head := code.find("varying")
	if head > 0 and code.contains("street_glow("):
		code = code.replace("street_glow(", "street_white(")
		code = code.insert(head, "vec3 street_white(vec2 p) { float g = dot(street_glow(p), vec3(0.34)); return mix(vec3(1.0, 0.84, 0.62), vec3(0.80, 0.90, 1.0), smoothstep(0.2, 0.8, fract(sin(dot(floor(p / 160.0), vec2(12.9, 78.2))) * 437.5))) * g * 0.9; }\n")
	var sh := Shader.new()              # built in memory, so includes need full paths
	sh.code = code.replace("#include \"common", "#include \"" + CityMaterials.SHADERS + "common").replace("#include \"music", "#include \"" + CityMaterials.SHADERS + "music")
	var out: ShaderMaterial = base.duplicate()
	out.shader = sh
	return out

static func _atlas(path: String) -> ImageTexture:
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _quad(st: SurfaceTool, p: Array, n: Vector3, uv: Array, c: Color) -> void:
	var flip: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0
	for i: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.set_normal(n)
		st.set_uv(uv[i])
		st.set_color(c)
		st.add_vertex(p[i])

static func _finish(st: SurfaceTool, m: Material) -> ArrayMesh:
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	return mesh

static func box(st: SurfaceTool, at: Vector3, size: Vector3, c: Color) -> void:
	var h := size * 0.5
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := at + n * h[ax]
			_quad(st, [o - u - v, o + u - v, o + u + v, o - u + v], n, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], c)

## Slim curved LED mast, 8.4 m, arm along -Z as the shared street-light code expects.
static func _lamp() -> ArrayMesh:
	var st := _begin()
	var c := Color(0.55, 0.56, 0.56)
	var path: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 5.8, 0), Vector3(0, 7.4, -0.25), Vector3(0, 8.2, -0.95), Vector3(0, 8.42, -1.9)]
	for i in path.size() - 1:
		var r0 := 0.10 - 0.012 * i
		for k in 5:
			var a := TAU * k / 5.0
			var b := TAU * (k + 1) / 5.0
			var d := (path[i + 1] - path[i]).normalized()
			var fwd := d.cross(Vector3.RIGHT).normalized()
			var va := Vector3.RIGHT * cos(a) + fwd * sin(a)
			var vb := Vector3.RIGHT * cos(b) + fwd * sin(b)
			_quad(st, [path[i] + va * r0, path[i] + vb * r0, path[i + 1] + vb * (r0 - 0.012), path[i + 1] + va * (r0 - 0.012)], (va + vb).normalized(), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], c)
	box(st, Vector3(0, 8.44, -2.35), Vector3(0.26, 0.09, 1.0), c)
	box(st, Vector3(0, 8.36, -2.4), Vector3(0.20, 0.07, 0.8), Color(1, 1, 1, 0))
	box(st, Vector3(0, 0.3, 0), Vector3(0.34, 0.6, 0.34), c * 0.8)
	return _finish(st, shader("lamp"))

## Date palm, about 9 m to the crown.
static func _palm(fronds: int, segs: int, sides: int) -> ArrayMesh:
	var st := _begin()
	var top := 6.9
	for i in (3 if sides > 4 else 1):
		var n := 3 if sides > 4 else 1
		var y0 := top * i / n
		var y1 := top * (i + 1) / n
		var r0 := lerpf(0.23, 0.165, y0 / top)
		var r1 := lerpf(0.23, 0.165, y1 / top)
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var va := Vector3(cos(a), 0, sin(a))
			var vb := Vector3(cos(b), 0, sin(b))
			_quad(st, [va * r0 + Vector3(0, y0, 0), vb * r0 + Vector3(0, y0, 0), vb * r1 + Vector3(0, y1, 0), va * r1 + Vector3(0, y1, 0)], (va + vb).normalized(),
				[Vector2(float(k) / sides, y0 / top), Vector2(float(k + 1) / sides, y0 / top), Vector2(float(k + 1) / sides, y1 / top), Vector2(float(k) / sides, y1 / top)], Color(0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for f in fronds:
		var a := f * 2.39996 + rng.randf() * 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var lift := lerpf(1.35, -0.25, float(f) / fronds)          # inner fronds stand, outer ones hang
		var length := rng.randf_range(2.9, 3.7)
		var p := Vector3(0, top - 0.1, 0) + out * 0.12
		var dir := (out + Vector3.UP * lift).normalized()
		for i in segs:
			var q := p + dir * length / segs
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var w0 := 0.62 * sin(PI * clampf(t0 * 0.85 + 0.12, 0, 1)) * (1.0 if segs > 2 else 1.15)
			var w1 := 0.62 * sin(PI * clampf(t1 * 0.85 + 0.12, 0, 1)) * (1.0 if segs > 2 else 1.15)
			var n := side.cross(dir).normalized()
			n = n if n.y > 0.0 else -n
			if segs < 3:                                             # far away one flat blade will do
				_quad(st, [p - side * w0, p + side * w0, q + side * w1, q - side * w1], (n + Vector3.UP * 0.3).normalized(), [Vector2(-1, t0), Vector2(1, t0), Vector2(1, t1), Vector2(-1, t1)], Color(1, 0, 0))
				p = q
				dir = (dir + Vector3.DOWN * 1.55 / segs).normalized()
				continue
			for s: float in [-1.0, 1.0]:                            # a shallow V across the rib
				var e0 := side * s * w0 - n * w0 * 0.55
				var e1 := side * s * w1 - n * w1 * 0.55
				_quad(st, [p, p + e0, q + e1, q], (n + side * s * 0.45 + Vector3.UP * 0.3).normalized(), [Vector2(0, t0), Vector2(s, t0), Vector2(s, t1), Vector2(0, t1)], Color(1, 0, 0))
			p = q
			dir = (dir + Vector3.DOWN * 1.55 / segs).normalized()
	return _finish(st, shader("palm"))

## One 17 m metro car, nose towards -Z when `nose` is set; floor at y = 0.2 above the deck.
static func train_car() -> ArrayMesh:
	var st := _begin()
	var w := 1.35
	var l := 8.4
	var ring: Array[Vector2] = [Vector2(-w, 0.35), Vector2(-w - 0.08, 1.6), Vector2(-w * 0.86, 2.95), Vector2(-w * 0.45, 3.4), Vector2(w * 0.45, 3.4), Vector2(w * 0.86, 2.95), Vector2(w + 0.08, 1.6), Vector2(w, 0.35)]
	for i in ring.size() - 1:
		var a := ring[i]
		var b := ring[i + 1]
		var n := Vector3(-(b.y - a.y), b.x - a.x, 0).normalized()
		var c := Color(1, 0, 0) if absf(n.x) > 0.6 else Color(0, 0, 0)
		_quad(st, [Vector3(a.x, a.y, -l), Vector3(a.x, a.y, l), Vector3(b.x, b.y, l), Vector3(b.x, b.y, -l)], n, [Vector2(0, a.y), Vector2(l * 2.0, a.y), Vector2(l * 2.0, b.y), Vector2(0, b.y)], c)
	for s: float in [-1.0, 1.0]:
		for i in range(1, 6):
			var a := ring[i]
			var b := ring[i + 1]
			_quad(st, [Vector3(0, 0.35, s * l), Vector3(a.x, a.y, s * l), Vector3(b.x, b.y, s * l), Vector3(0, 0.35, s * l)], Vector3(0, 0, s), [Vector2(0, 0.35), Vector2(0, a.y), Vector2(0, b.y), Vector2(0, 0.35)], Color(0.5, 0, 0))
	return _finish(st, shader("train"))

## Motor yacht of unit length, bow towards -Z, waterline at y = 0.
static func yacht() -> ArrayMesh:
	var st := _begin()
	var white := Color(0.86, 0.87, 0.88)
	var hull: Array[Vector2] = [Vector2(0, -0.5), Vector2(0.09, -0.28), Vector2(0.12, 0.0), Vector2(0.115, 0.5), Vector2(-0.115, 0.5), Vector2(-0.12, 0.0), Vector2(-0.09, -0.28)]
	var none := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		var n := Vector3(-(b.y - a.y), 0, b.x - a.x).normalized()
		n = n if n.dot(Vector3(a.x + b.x, 0, a.y + b.y)) > 0.0 else -n
		_quad(st, [Vector3(a.x * 0.8, -0.02, a.y * 0.9), Vector3(b.x * 0.8, -0.02, b.y * 0.9), Vector3(b.x, 0.085, b.y), Vector3(a.x, 0.085, a.y)], n, none, white)
		_quad(st, [Vector3(a.x, 0.085, a.y), Vector3(b.x, 0.085, b.y), Vector3(0, 0.09, 0), Vector3(0, 0.09, 0)], Vector3.UP, none, Color(0.45, 0.33, 0.22))
	for d: Array in [[0.115, 0.05, 0.19, 0.5, 0.05], [0.165, 0.09, 0.15, 0.34, 0.045]]:       # height, z, width, length, thickness
		box(st, Vector3(0, d[0], d[1]), Vector3(d[2], d[4], d[3]), white)
		box(st, Vector3(0, d[0] + 0.004, d[1]), Vector3(d[2] + 0.004, d[4] * 0.45, d[3] * 0.94), Color(0.03, 0.04, 0.05, 0.0))
	box(st, Vector3(0, 0.215, 0.12), Vector3(0.13, 0.008, 0.2), white)
	box(st, Vector3(0, 0.25, 0.14), Vector3(0.012, 0.07, 0.02), white)
	var m := Shader.new()
	m.code = """shader_type spatial;
global uniform float night;
varying flat float seed;
void vertex() {
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(0.129, 0.782))) * 437.5);
	VERTEX.y += sin(TIME * 0.8 + seed * 30.0) * 0.003;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = COLOR.a < 0.5 ? 0.06 : 0.3;
	EMISSION = COLOR.a < 0.5 ? mix(vec3(1.0, 0.72, 0.42), vec3(0.8, 0.9, 1.0), step(0.6, seed)) * 1.3 * night * step(0.25, seed) : vec3(0.0);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = m
	return _finish(st, mat)

## Crossed cards of unit size standing on the water.
static func jet() -> ArrayMesh:
	var st := _begin()
	for a: float in [0.3, 0.3 + PI / 2.0]:
		var u := Vector3(cos(a), 0, sin(a))
		_quad(st, [-u, u, u + Vector3.UP, -u + Vector3.UP], Vector3(-u.z, 0, u.x), [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Color.WHITE)
	return _finish(st, shader("fountain"))
