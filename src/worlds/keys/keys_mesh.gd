extends RouteMesh
## RouteMesh with a placement transform and a surface kind for build.gdshader (UV2 = kind, seed; UV = metres).

enum {STUCCO, CLAPBOARD, METAL, THATCH, WINDOW, LAMP, SHUTTER, PLANK, NEON}
var kind := STUCCO
var rand := 0.0
var xf := Transform3D.IDENTITY

func _init() -> void:
	use_uv2 = true

func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, _t := Rect2()) -> void:
	var k := Vector2(kind, rand)
	var w := p0.distance_to(p1)
	var h := p0.distance_to(p3)
	super.quad(xf * p0, xf * p1, xf * p2, xf * p3, col, Rect2(0, 0, w, h))
	uv2.append_array([k, k, k, k, k, k])

func tri(p0: Vector3, p1: Vector3, p2: Vector3, col: Color) -> void:
	var k := Vector2(kind, rand)
	super.tri(xf * p0, xf * p1, xf * p2, col)
	uv2.append_array([k, k, k])
	var a := v.size() - 3
	uv[a] = Vector2(p0.x + p0.z, p0.y)
	uv[a + 1] = Vector2(p1.x + p1.z, p1.y)
	uv[a + 2] = Vector2(p2.x + p2.z, p2.y)

## Upright box from its bottom centre, sizes in full metres.
func box(c: Vector3, sx: float, sy: float, sz: float, col: Color, k := -1) -> void:
	var old := kind
	if k >= 0:
		kind = k
	post(c, sy, Vector3(sx * 0.5, 0, 0), Vector3(0, 0, -sz * 0.5), col)
	kind = old

## Gable roof over w x d with the ridge along z. Overhang o. Ends are closed in the wall colour.
func gable(c: Vector3, w: float, d: float, rise: float, o: float, col: Color, wall: Color) -> void:
	var hw := w * 0.5 + o
	var hd := d * 0.5 + o
	var drop := rise * o / (w * 0.5)
	var a := c + Vector3(-hw, -drop, -hd)
	var b := c + Vector3(hw, -drop, -hd)
	var e := c + Vector3(-hw, -drop, hd)
	var f := c + Vector3(hw, -drop, hd)
	var r0 := c + Vector3(0, rise, -hd)
	var r1 := c + Vector3(0, rise, hd)
	quad(e, a, r0, r1, col)
	quad(b, f, r1, r0, col)
	quad(a, e, r1, r0, col * Color(0.4, 0.4, 0.4, 1))
	quad(f, b, r0, r1, col * Color(0.4, 0.4, 0.4, 1))
	var old := kind
	kind = CLAPBOARD
	for s: float in [-1.0, 1.0]:
		var z := s * d * 0.5
		var p := c + Vector3(-w * 0.5, 0, z)
		var q := c + Vector3(w * 0.5, 0, z)
		var t := c + Vector3(0, rise, z)
		if s > 0.0:
			tri(p, t, q, wall)
		else:
			tri(q, t, p, wall)
	kind = old

## Four-sided hip or pyramid roof.
func hip(c: Vector3, w: float, d: float, rise: float, o: float, col: Color) -> void:
	var hw := w * 0.5 + o
	var hd := d * 0.5 + o
	var run := maxf(hw, hd) - minf(hw, hd)
	var rx := run if hw > hd else 0.0
	var rz := run if hd > hw else 0.0
	var a := c + Vector3(-hw, 0, -hd)
	var b := c + Vector3(hw, 0, -hd)
	var e := c + Vector3(-hw, 0, hd)
	var f := c + Vector3(hw, 0, hd)
	var ra := c + Vector3(-rx, rise, -rz)
	var rb := c + Vector3(rx, rise, rz)
	var top_n := [ra, rb] if hw > hd else [ra, ra]
	var top_s := [ra, rb] if hw > hd else [rb, rb]
	quad(b, a, top_n[0], top_n[1], col)
	quad(e, f, top_s[1], top_s[0], col)
	quad(a, e, rb if hw <= hd else ra, ra, col)
	quad(f, b, rb if hw > hd else ra, rb, col)
	quad(a, b, f, e, col * Color(0.4, 0.4, 0.4, 1))

## A framed window on the wall whose outward normal is +z or -z (s), centre c.
func window(c: Vector3, w: float, h: float, s: float, frame: Color, shutter := Color(0, 0, 0, 0)) -> void:
	_pane(c + Vector3(0, 0, 0.03 * s), w + 0.22, h + 0.22, s, frame, STUCCO)
	_pane(c + Vector3(0, 0, 0.05 * s), w, h, s, Color(0.05, 0.07, 0.09, 1), WINDOW)
	if shutter.a > 0.0:
		for q: float in [-1.0, 1.0]:
			_pane(c + Vector3(q * (w * 0.5 + 0.33), 0, 0.06 * s), 0.42, h + 0.1, s, shutter, SHUTTER)

func _pane(c: Vector3, w: float, h: float, s: float, col: Color, k: int) -> void:
	var old := kind
	kind = k
	var x := Vector3(w * 0.5 * s, 0, 0)
	var y := Vector3(0, h * 0.5, 0)
	quad(c - x + y, c + x + y, c + x - y, c - x - y, col)
	kind = old

func side_pane(c: Vector3, w: float, h: float, s: float, col: Color, k: int) -> void:
	var old := kind
	kind = k
	var x := Vector3(0, 0, -w * 0.5 * s)
	var y := Vector3(0, h * 0.5, 0)
	quad(c - x + y, c + x + y, c + x - y, c - x - y, col)
	kind = old
