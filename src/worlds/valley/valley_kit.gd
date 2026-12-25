extends RefCounted
## Materials and prop meshes of the Valley, made once on the main thread. Every prop is one surface with one shared material.
const DIR := "res://src/worlds/valley/"
## Metres at which each kind stops being drawn.
const REACH := {"palm": 1300.0, "queen": 700.0, "ficus": 900.0, "jacaranda": 900.0, "oak": 900.0, "euca": 1000.0, "cypress": 700.0, "shrub": 380.0, "pole": 520.0, "light": 620.0,
	"sedan": 330.0, "wagon": 330.0, "van": 330.0, "coupe": 330.0, "wall": 520.0, "rail": 380.0, "krail": 620.0, "bulb": 400.0, "bike": 90.0}
const NO_SHADOW := ["bulb", "bike", "rail", "shrub"]

var mats := {}
var props := {}                    ## kind -> ArrayMesh
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _w := PackedVector2Array()

func _init() -> void:
	CityMaterials.ensure_globals()
	mats.prop = shader("prop")
	mats.prop.set_shader_parameter("leaves", texture("leaves.png"))
	mats.ground = shader("ground")
	mats.shop = shader("shop")
	mats.vsign = shader("sign")
	mats.vsign.set_shader_parameter("atlas", texture("signs.png"))
	mats.wire = shader("wire")
	_palm()
	_queen()
	_crown("ficus", 2, 6.4, 3.3, 2.6, 14, 0.22, Color(0.30, 0.26, 0.21))
	_crown("jacaranda", 4, 6.8, 3.9, 2.0, 14, 0.2, Color(0.25, 0.21, 0.17))
	_crown("oak", 3, 5.2, 4.8, 2.3, 17, 0.34, Color(0.13, 0.11, 0.09))
	_crown("euca", 5, 14.0, 3.4, 6.0, 17, 0.3, Color(0.52, 0.45, 0.37))
	_cypress()
	_shrub()
	_pole()
	_light()
	props.sedan = ParkedCars.build("sedan", mats.prop, "valley")
	props.wagon = ParkedCars.build("wagon", mats.prop, "valley")
	props.van = ParkedCars.build("buzz", mats.prop, "valley")
	props.coupe = ParkedCars.build("coupe", mats.prop, "valley")
	_box(Vector3(0, 0.5, 0), Vector3(0.24, 1.0, 3.86), Color(0.30, 0.255, 0.205), 6.0)
	_box(Vector3(0, 1.03, 0), Vector3(0.36, 0.08, 3.86), Color(0.33, 0.29, 0.24), 6.0)
	_box(Vector3(0, -0.6, 0), Vector3(0.24, 1.2, 3.86), Color(0.40, 0.36, 0.31), 0.0)
	_done("wall")
	_box(Vector3(0, 0.56, 0), Vector3(0.06, 0.31, 3.83), Color(0.27, 0.28, 0.28), 0.0)
	_box(Vector3(0, 0.05, 0), Vector3(0.15, 1.2, 0.15), Color(0.22, 0.15, 0.09), 0.0)
	_done("rail")
	for e: Array in [[-0.1, 0.6, 0.3, 0.3], [0.32, 0.32, 0.3, 0.17], [0.5, 0.5, 0.17, 0.1]]:
		var y0: float = e[0] if e[0] < 0.0 else e[1]
		var y1: float = 0.32 if e[0] < 0.0 else (0.5 if e[0] < 0.4 else 0.92)
		for s: float in [-1.0, 1.0]:
			_quad([Vector3(s * e[2], y0, -1.96), Vector3(s * e[2], y0, 1.96), Vector3(s * e[3], y1, 1.96), Vector3(s * e[3], y1, -1.96)], Vector3(s, 0.2, 0).normalized(), Color(0.36, 0.34, 0.31), 9.0)
	_box(Vector3(0, 0.92, 0), Vector3(0.2, 0.02, 3.92), Color(0.38, 0.36, 0.33), 9.0)
	_done("krail")
	_box(Vector3.ZERO, Vector3(0.16, 0.2, 0.16), Color(1, 0.8, 0.5), 5.0)
	_box(Vector3(0, -1.5, 0), Vector3(0.05, 3.0, 0.05), Color(0.2, 0.2, 0.2), 0.0)
	_done("bulb")
	_bike()

## The imported texture, or the picture itself when the import is missing or stale (it was just rebaked).
static func texture(file: String) -> Texture2D:
	var t: Texture2D = null
	if ResourceLoader.exists(DIR + file) and not OS.get_cmdline_user_args().has("--raw-textures"):
		t = load(DIR + file)
	if t == null:
		var im := Image.new()
		if im.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + file)) != OK:
			push_error("Valley texture unreadable: " + file)
			return null
		im.generate_mipmaps()
		t = ImageTexture.create_from_image(im)
	return t

func shader(name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "shaders/" + name + ".gdshader")
	m.set_shader_parameter("noise_tex", load(CityMaterials.TEXTURES + "noise.res"))
	m.set_shader_parameter("asphalt_tex", load(CityMaterials.TEXTURES + "asphalt.res"))
	return m

func _done(kind: String) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _u
	a[Mesh.ARRAY_TEX_UV2] = _w
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, mats.prop)
	props[kind] = m
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_c = PackedColorArray()
	_u = PackedVector2Array()
	_w = PackedVector2Array()

## Corners in order around the face; n is the outward normal and fixes the winding.
func _quad(p: Array, n: Vector3, c: Color, part: float, uv := Rect2(0, 0, 1, 1)) -> void:
	var t := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	var flip: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0
	for i: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		_v.append(p[i])
		_n.append(n)
		_c.append(c)
		_u.append(t[i])
		_w.append(Vector2(part, 0))

func _box(c: Vector3, s: Vector3, col: Color, part: float) -> void:
	var h := s / 2.0
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := c + n * h[ax]
			_quad([o - u - v, o + u - v, o + u + v, o - u + v], n, col, part)

func _tube(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.FORWARD if absf(d.y) > 0.8 else Vector3.UP).normalized()
	var y := x.cross(d)
	for i in sides:
		var p := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var q := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		_quad([a + p * r0, a + q * r0, b + q * r1, b + p * r1], (p + q).normalized(), col, 0.0)

func _cell(i: int) -> Rect2:
	return Rect2((i % 4) / 4.0, (i / 4) / 2.0, 0.25, 0.5)

## A leaf card. x points right, y up; the normal is rounded away from `heart`.
func _card(c: Vector3, x: Vector3, y: Vector3, cell: int, heart: Vector3, shade := 1.0, sway := 1.0) -> void:
	var from := _v.size()
	_quad([c - x + y, c + x + y, c + x - y, c - x - y], x.cross(y).normalized(), Color(shade, shade, shade, sway), 2.0, _cell(cell))
	for i in range(from, _v.size()):
		_n[i] = ((_v[i] - heart).normalized() + Vector3(0, 0.45, 0)).normalized()

## Mexican fan palm: thirty metres of nothing and a small head with a dead skirt.
func _palm() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var bark := Color(0.30, 0.265, 0.225)
	var top := Vector3(0.35, 21.0, 0.1)
	_tube(Vector3(0, -0.6, 0), Vector3(0.05, 1.2, 0), 0.30, 0.19, 7, bark * 0.8)
	_tube(Vector3(0.05, 1.2, 0), Vector3(0.12, 11.0, 0.05), 0.19, 0.15, 7, bark)
	_tube(Vector3(0.12, 11.0, 0.05), top, 0.15, 0.13, 7, bark * 1.1)
	for i in 22:
		var a := i * 2.4
		var lift := lerpf(1.25, -0.75, i / 21.0)
		var o := Vector3(cos(a) * cos(lift), sin(lift), sin(a) * cos(lift))
		var l := rng.randf_range(1.05, 1.3)
		var s := Vector3(-sin(a), 0, cos(a)) * 0.95
		_card(top + o * l + Vector3(0, 0.1, 0), s, o * l, 0, top - Vector3(0, 0.8, 0), lerpf(1.1, 0.75, i / 21.0))
	for i in 9:
		var a := i * TAU / 9.0
		var o := Vector3(cos(a), 0, sin(a))
		_quad([top + o * 0.2, top + Vector3(-o.z, 0, o.x) * 0.35 + o * 0.3, top + o * 0.42 + Vector3(-o.z, 0, o.x) * 0.3 - Vector3(0, 2.3, 0), top + o * 0.36 - Vector3(0, 2.5, 0)], o, Color(0.34, 0.25, 0.15), 0.0)
	_done("palm")

func _queen() -> void:
	var top := Vector3(0.1, 7.6, 0)
	_tube(Vector3(0, -0.5, 0), top, 0.24, 0.15, 6, Color(0.36, 0.33, 0.29))
	for i in 13:
		var a := i * 2.4
		var o := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-o.z, 0, o.x) * 0.95
		var up := lerpf(1.3, 0.1, i / 12.0)
		var p0 := top
		var p1 := top + o * 1.5 + Vector3(0, up, 0)
		var p2 := top + o * 2.9 + Vector3(0, up - 1.5, 0)
		var k := lerpf(1.15, 0.8, i / 12.0)
		for q: Array in [[p0, p1, 0.25, 0.25], [p1, p2, 0.0, 0.25]]:
			var from := _v.size()
			_quad([q[1] - s, q[1] + s, q[0] + s, q[0] - s], Vector3.UP, Color(k, k, k, 1), 2.0, Rect2(0.25, q[2], 0.25, q[3]))
			for j in range(from, _v.size()):
				_n[j] = (o * 0.5 + Vector3.UP).normalized()
	_done("queen")

func _crown(kind: String, cell: int, h: float, width: float, tall: float, cards: int, r: float, bark: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = cell * 7 + 1
	var fork := Vector3(rng.randf_range(-0.3, 0.3), h * (0.42 if kind != "euca" else 0.5), rng.randf_range(-0.3, 0.3))
	_tube(Vector3(0, -0.8, 0), fork, r, r * 0.75, 6, bark)
	var heart := Vector3(0, h * 0.72, 0)
	for i in cards:
		var a := i * 2.4
		var q := sqrt((i + 0.5) / cards)
		var c := Vector3(cos(a) * width * q * 0.7, heart.y + (rng.randf_range(-0.45, 0.55) + 0.35 * (1.0 - q)) * tall, sin(a) * width * q * 0.7)
		if i % 3 == 0:
			_tube(fork, c, r * 0.5, 0.05, 4, bark)
		var s := width * rng.randf_range(0.46, 0.64)
		var yaw := rng.randf() * TAU
		var x := Vector3(cos(yaw), rng.randf_range(-0.15, 0.15), sin(yaw)).normalized() * s
		var tilt := rng.randf_range(0.25, 1.3)
		var u := (Vector3.UP * sin(tilt) + Vector3(-sin(yaw), 0, cos(yaw)) * cos(tilt)).normalized() * s * 0.9
		_card(c, x, u, cell, heart - Vector3(0, tall * 0.6, 0), rng.randf_range(0.8, 1.15) * (0.8 + 0.3 * clampf((c.y - heart.y) / tall + 0.5, 0, 1)))
	_done(kind)

func _cypress() -> void:
	for i in 3:
		var a := PI * i / 3.0
		_card(Vector3(0, 4.4, 0), Vector3(cos(a), 0, sin(a)) * 3.3, Vector3(0, 4.7, 0), 7, Vector3(0, 3, 0), 1.0, 0.3)
	_done("cypress")

func _shrub() -> void:
	for i in 6:
		var a := TAU * i / 6.0 + 0.2
		var o := Vector3(cos(a), 0, sin(a))
		_card(o * 0.45 + Vector3(0, 0.62, 0), Vector3(-o.z, 0, o.x) * 1.25, (Vector3.UP + o * 0.4).normalized() * 0.95, 6 if i % 3 else 3, Vector3(0, -0.4, 0), 0.9, 0.2)
	_done("shrub")

func _pole() -> void:
	var wood := Color(0.24, 0.17, 0.115)
	_tube(Vector3(0, -0.8, 0), Vector3(0, 11.0, 0), 0.17, 0.11, 7, wood)
	_box(Vector3(0, 10.2, 0), Vector3(2.5, 0.12, 0.1), wood, 0.0)
	_box(Vector3(0, 9.3, 0), Vector3(1.7, 0.1, 0.09), wood, 0.0)
	for x: float in [-1.05, 0.0, 1.05]:
		_tube(Vector3(x, 10.25 if x != 0.0 else 10.9, 0), Vector3(x, 10.42 if x != 0.0 else 11.08, 0), 0.05, 0.03, 5, Color(0.35, 0.42, 0.40))
	_tube(Vector3(0.3, 8.0, 0), Vector3(0.3, 8.95, 0), 0.23, 0.23, 8, Color(0.44, 0.46, 0.46))
	_done("pole")

func _light() -> void:
	var c := Color(0.42, 0.43, 0.42)
	_tube(Vector3(0, -0.5, 0), Vector3(0, 7.9, 0), 0.11, 0.07, 6, c)
	_tube(Vector3(0, 7.8, 0), Vector3(0, 8.6, -1.0), 0.05, 0.045, 4, c)
	_tube(Vector3(0, 8.6, -1.0), Vector3(0, 8.7, -2.0), 0.045, 0.04, 4, c)
	_box(Vector3(0, 8.68, -2.3), Vector3(0.3, 0.16, 0.7), c, 0.0)
	_box(Vector3(0, 8.57, -2.32), Vector3(0.24, 0.07, 0.5), Color(1, 0.7, 0.4), 4.0)
	_done("light")

## Dropped on its side on the grass.
func _bike() -> void:
	var y := 0.09
	for c: Vector3 in [Vector3(-0.42, y, 0), Vector3(0.42, y, 0)]:
		for t in 10:
			var a := Vector3(cos(TAU * t / 10.0), 0, sin(TAU * t / 10.0)) * 0.25
			var b := Vector3(cos(TAU * (t + 1) / 10.0), 0, sin(TAU * (t + 1) / 10.0)) * 0.25
			_tube(c + a, c + b, 0.022, 0.022, 3, Color(0.03, 0.03, 0.03))
	for e: Array in [[Vector3(-0.42, y, 0), Vector3(-0.1, y, 0.05)], [Vector3(-0.1, y, 0.05), Vector3(0.28, y, -0.28)], [Vector3(-0.15, y, -0.28), Vector3(0.28, y, -0.28)], [Vector3(-0.1, y, 0.05), Vector3(-0.17, y, -0.38)], [Vector3(-0.42, y, 0), Vector3(-0.15, y, -0.28)], [Vector3(0.42, y, 0), Vector3(0.24, y, -0.46)]]:
		var from := _v.size()
		_tube(e[0], e[1], 0.02, 0.02, 4, Color.WHITE)
		for i in range(from, _v.size()):
			_w[i] = Vector2(1, 0)
	_box(Vector3(0.24, 0.14, -0.48), Vector3(0.06, 0.42, 0.05), Color(0.1, 0.1, 0.1), 0.0)
	_box(Vector3(-0.17, y, -0.42), Vector3(0.24, 0.1, 0.07), Color(0.04, 0.04, 0.04), 0.0)
	_done("bike")
