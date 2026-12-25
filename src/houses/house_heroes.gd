class_name HouseHeroes
## Houses composed by hand, each with its own massing, windows, garden and night light.
## Local frame: +x right seen from the street, +z to the street, front wall near z = 0, floor heights in metres.

const S := preload("res://src/houses/house_style.gd")
const F := 0
const R := 1
const B := 2
const L := 3
const WARM := 1.0
const ORANGE := 0.9961

## lot_w and lot_d are the least lot that holds the house and its garden.
const LIST := {
	"little_ranch": {"name": "The perfect little ranch", "regions": ["valley"], "lot_w": 20.0, "lot_d": 34.0, "setback": 9.0, "w": 15.0, "d": 9.5},
	"split_orange": {"name": "Split-level with the orange kitchen", "regions": ["valley", "charlotte"], "lot_w": 22.0, "lot_d": 34.0, "setback": 9.0, "w": 17.5, "d": 9.0},
	"spanish_court": {"name": "Spanish courtyard house", "regions": ["valley", "miami"], "lot_w": 25.0, "lot_d": 38.0, "setback": 8.0, "w": 19.0, "d": 17.0},
	"glass_box": {"name": "Glass box over the Valley", "regions": ["valley"], "lot_w": 28.0, "lot_d": 34.0, "setback": 11.0, "w": 22.0, "d": 9.0},
	"board_concrete": {"name": "Cantilevered concrete house", "regions": ["valley", "miami"], "lot_w": 24.0, "lot_d": 34.0, "setback": 9.0, "w": 18.0, "d": 12.0},
	"white_stair": {"name": "White modern with the stair tower", "regions": ["valley", "miami"], "lot_w": 23.0, "lot_d": 34.0, "setback": 9.0, "w": 17.0, "d": 11.0},
	"tudor_lane": {"name": "Tudor with the round tower", "regions": ["valley", "charlotte"], "lot_w": 24.0, "lot_d": 34.0, "setback": 10.0, "w": 17.5, "d": 10.0},
	"hill_mansion": {"name": "Hillside mansion", "regions": ["valley"], "lot_w": 42.0, "lot_d": 60.0, "setback": 19.0, "w": 34.0, "d": 15.0},
	"bay_villa": {"name": "Bayfront villa with a dock", "regions": ["miami"], "lot_w": 32.0, "lot_d": 58.0, "setback": 13.0, "w": 25.0, "d": 13.0},
	"deco_cottage": {"name": "Art Deco cottage", "regions": ["miami"], "lot_w": 18.0, "lot_d": 28.0, "setback": 6.5, "w": 12.5, "d": 11.0},
	"craftsman": {"name": "Craftsman", "regions": ["valley", "charlotte", "blue_ridge"], "lot_w": 18.0, "lot_d": 32.0, "setback": 8.5, "w": 12.0, "d": 13.0},
	"brick_columns": {"name": "Brick house with columns", "regions": ["charlotte"], "lot_w": 30.0, "lot_d": 44.0, "setback": 16.0, "w": 22.0, "d": 11.0},
	"a_frame": {"name": "A-frame", "regions": ["blue_ridge"], "lot_w": 18.0, "lot_d": 30.0, "setback": 10.0, "w": 9.0, "d": 12.0},
	"ridge_lodge": {"name": "Stone and timber lodge", "regions": ["blue_ridge"], "lot_w": 30.0, "lot_d": 40.0, "setback": 13.0, "w": 22.0, "d": 11.0},
	"butterfly": {"name": "Butterfly roof", "regions": ["valley"], "lot_w": 24.0, "lot_d": 34.0, "setback": 9.0, "w": 19.0, "d": 10.0},
	"folded_plate": {"name": "Folded-plate beach house", "regions": ["miami"], "lot_w": 22.0, "lot_d": 32.0, "setback": 8.0, "w": 16.0, "d": 10.0},
	"cedar_angles": {"name": "Cedar angles, 1984", "regions": ["valley", "charlotte"], "lot_w": 22.0, "lot_d": 34.0, "setback": 9.0, "w": 16.0, "d": 11.0},
	"queen_anne": {"name": "Queen Anne with a turret", "regions": ["charlotte"], "lot_w": 20.0, "lot_d": 34.0, "setback": 8.5, "w": 13.0, "d": 12.0},
	"pilotis": {"name": "Concrete and glass on stilts", "regions": ["miami"], "lot_w": 24.0, "lot_d": 36.0, "setback": 10.0, "w": 17.0, "d": 11.0},
}

static func pick(lot_w: float, lot_d: float, region: String, seed: int) -> String:
	var fit: Array[String] = []
	for id: String in LIST:
		var h: Dictionary = LIST[id]
		if region in h.regions and h.lot_w <= lot_w and h.lot_d <= lot_d:
			fit.append(id)
	return "" if fit.is_empty() else fit[posmod(hash(seed), fit.size())]

static func build(id: String, lod: int, into: HouseBatch, xform: Transform3D) -> HouseBatch:
	var h := H.new(id, lod)
	var me: Object = load("res://src/houses/house_heroes.gd")
	me.call("_" + id, h)
	h.finish()
	if into == null and xform == Transform3D.IDENTITY:
		return h.b
	if into == null:
		into = HouseBatch.new()
	into.append(h.b, xform)
	return into

static func col(hex: String, a := 0.3) -> Color:
	var c := Color.html(hex)
	c.a = a
	return c

class H:
	var b := HouseBatch.new()
	var lod := 0
	var p := {}
	var wall: HouseBatch.Surf
	var roof: HouseBatch.Surf
	var glass: HouseBatch.Surf
	var land: HouseBatch.Surf
	var ops: Array = []

	func _init(id: String, l: int) -> void:
		lod = l
		wall = b.s[HouseBatch.WALL]
		roof = b.s[HouseBatch.ROOF]
		glass = b.s[HouseBatch.OPENING]
		land = b.s[HouseBatch.GROUND]
		var none := RandomNumberGenerator.new()
		var r := HouseStyle.rules("minimal", "valley", none, none, 0)
		r.merge({"front": -1, "wains": -1, "gable_wall": -1, "corner": false, "deco": "", "porch": "", "recess": false, "casing": true, "sills": true}, true)
		p = {"style": "hero", "r": r, "f": Vector2(0, 1), "rt": Vector2(1, 0), "poly": PackedVector2Array(), "area": 100.0, "seed": hash(id) & 0xffff, "info": {}, "vols": [], "ops": ops, "garage": {}, "door": {},
			"porch": {}, "y": 0.0, "base": 0.2, "drop": 0.9, "hs": 21, "chim": [], "carport": 0.0, "floors": 1}

	## Main colours: wall kind and colour, roof kind and colour, trim, door.
	func look(wk: int, wc: String, rk: int, rc: String, trim: String, door: String) -> void:
		p.r.wall = wk
		p.r.body = Color.html(wc)
		p.r.roof = rk
		p.r.roof_c = Color.html(rc)
		p.r.trim = Color.html(trim)
		p.r.door_c = Color.html(door)

	func finish() -> void:
		HouseBuild.emit(p, lod, b)

	func rect(x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0)])

	## A volume. Rectangle edges are F, R, B, L. gables: edges that stand up as gables. o: pitch, eave, roof, roof_c, col, kinds {edge: kind}, cols, gable, gable_c, flat, parapet, trim.
	func vol(poly: PackedVector2Array, y0: float, y1: float, gables := [], o := {}) -> int:
		var n := poly.size()
		var d := PackedVector2Array()
		var nn := PackedVector2Array()
		var len := PackedFloat32Array()
		var w := PackedFloat32Array()
		var kinds := PackedInt32Array()
		for i in n:
			var e := poly[(i + 1) % n] - poly[i]
			len.append(e.length())
			e = e.normalized()
			d.append(e)
			nn.append(Vector2(-e.y, e.x))
			w.append(0.0 if i in gables else 1.0)
			kinds.append(o.get("kinds", {}).get(i, o.get("wall", p.r.wall)))
		var v := {"poly": poly, "d": d, "n": nn, "len": len, "y0": y0, "y1": y1, "form": "flat" if o.get("flat", false) else "gable", "kinds": kinds, "over": o.get("eave", 0.45), "tmax": 1e9,
			"parapet": o.get("parapet", 0.0), "weights": w, "pitch": o.get("pitch", 0.4), "under": true}
		v.merge(o)
		p.vols.append(v)
		return p.vols.size() - 1

	func win(v: int, e: int, u: float, y: float, w: float, h: float, kind: int, flags := 0, lit := 0.0, c: Variant = null) -> void:
		ops.append([v, e, u, y, w, h, kind, flags, lit, c])

	func door(v: int, e: int, u: float, w := 1.0, h := 2.1, kind := 10, flags := 1) -> void:
		var vv: Dictionary = p.vols[v]
		ops.append([v, e, u, 0.0, w, h, kind, flags, WARM, p.r.door_c])
		p.door = {"p": vv.poly[e] + vv.d[e] * u, "n": vv.n[e], "d": vv.d[e], "w": w, "v": v, "e": e, "u": u, "x0": u - 1.0, "x1": u + 1.0}

	func garage(v: int, e: int, u: float, w := 4.9, kind := 11, c: Variant = null) -> void:
		var vv: Dictionary = p.vols[v]
		ops.append([v, e, u, -p.base + 0.05, w, 2.2, kind, 1 if p.r.casing else 0, 0.0, c])
		p.garage = {"p": vv.poly[e] + vv.d[e] * u, "w": w, "n": vv.n[e], "side": 1.0}

	func box(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, kind: int, c: Color, faces := 31) -> void:
		wall.box(Vector3((x0 + x1) * 0.5, p.base + y0, (z0 + z1) * 0.5), Vector3((x1 - x0) * 0.5, 0, 0), Vector3(0, 0, (z1 - z0) * 0.5), y1 - y0, c, Vector2(kind, 50), faces)

	func post(x: float, z: float, y0: float, h: float, r: float, c: Color, sides := 10) -> void:
		wall.post(Vector3(x, p.base + y0, z), r, r * 0.9, h, sides if lod == 0 else 5, c, Vector2(7, 50))

	## Glass or a door between two points, left to right seen from outside.
	func pane(a: Vector2, c: Vector2, y: float, h: float, kind: int, lit := 0.0, frame := Color(0.1, 0.1, 0.1)) -> void:
		var d := (c - a).normalized()
		var w := a.distance_to(c)
		var o := Vector2(-d.y, d.x) * 0.03
		var g := Color(frame.r, frame.g, frame.b, lit if lit > 0.0 else fposmod(a.x * 0.37 + c.y * 0.61 + y, 0.9))
		var u := Vector3(0, h, 0)
		var q := Vector3(a.x + o.x, p.base + y, a.y + o.y)
		var e := Vector3(c.x + o.x, p.base + y, c.y + o.y)
		glass.quad(q, e, e + u, q + u, Vector3(-d.y, 0, d.x), g, Rect2(0, 0, w, h), Vector2(kind * 64.0 + w, p.hs * 32.0 + h))

	## Curved wall, from angle a0 down to a1 in degrees (90 faces the street).
	func curve(cx: float, cz: float, r: float, a0: float, a1: float, y0: float, y1: float, kind: int, c: Color, opening := -1, lit := 0.0) -> void:
		var n := maxi(3, int(absf(a0 - a1) / (15.0 if lod == 0 else 30.0)))
		for i in n:
			var t0 := deg_to_rad(lerpf(a0, a1, float(i) / n))
			var t1 := deg_to_rad(lerpf(a0, a1, float(i + 1) / n))
			var q0 := Vector2(cx + cos(t0) * r, cz + sin(t0) * r)
			var q1 := Vector2(cx + cos(t1) * r, cz + sin(t1) * r)
			if opening >= 0:
				pane(q0, q1, y0, y1 - y0, opening, lit, c)
				continue
			var s := wall.v.size()
			var l := q0.distance_to(q1)
			var m := Vector3(cos((t0 + t1) * 0.5), 0, sin((t0 + t1) * 0.5))
			wall.quad(Vector3(q0.x, p.base + y0, q0.y), Vector3(q1.x, p.base + y0, q1.y), Vector3(q1.x, p.base + y1, q1.y), Vector3(q0.x, p.base + y1, q0.y), m, c, Rect2(i * l, y0, l, y1 - y0), Vector2(kind, y1))
			for k: Array in [[0, t0], [1, t1], [2, t1], [3, t0]]:
				wall.n[s + k[0]] = Vector3(cos(k[1]), 0, sin(k[1]))

	func disc(cx: float, cz: float, r: float, y: float, kind: int, c: Color, up := true) -> void:
		var q := PackedVector2Array()
		for i in 20:
			q.append(Vector2(cx + cos(TAU * i / 20.0) * r, cz + sin(TAU * i / 20.0) * r))
		(roof if up else wall).flat(q, p.base + y, c, Vector2(kind, 50), up)

	func cone(cx: float, cz: float, r: float, y: float, h: float, kind: int, c: Color) -> void:
		var n := 14 if lod == 0 else 8
		for i in n:
			var t0 := TAU * i / n
			var t1 := TAU * (i + 1) / n
			var a := Vector3(cx + cos(t1) * r, p.base + y, cz + sin(t1) * r)
			var e := Vector3(cx + cos(t0) * r, p.base + y, cz + sin(t0) * r)
			var m := (t0 + t1) * 0.5
			var l := sqrt(r * r + h * h)
			var w := a.distance_to(e)
			roof.tri(a, e, Vector3(cx, p.base + y + h, cz), Vector3(cos(m) * h, r, sin(m) * h).normalized(), c, Vector2(i * w, 0), Vector2((i + 1) * w, 0), Vector2((i + 0.5) * w, l), Vector2(kind, 0))

	## A sloping plane: bottom left, bottom right, top right, top left seen from outside.
	func slope(a: Vector3, e: Vector3, c: Vector3, d: Vector3, kind: int, k: Color) -> void:
		var u := Vector3(0, p.base, 0)
		var n := (e - a).cross(d - a).normalized()
		if n.y < 0.0: n = -n
		roof.quad(a + u, e + u, c + u, d + u, n, k, Rect2(0, 0, a.distance_to(e), a.distance_to(d)), Vector2(kind, 0))

	## A thick sloping plane with fascia all round (for butterfly, folded and shed roofs).
	func plate(a: Vector3, e: Vector3, c: Vector3, d: Vector3, th: float, kind: int, k: Color, edge: Color) -> void:
		slope(a, e, c, d, kind, k)
		var u := Vector3(0, p.base, 0)
		var t := Vector3(0, -th, 0)
		var q := [a + u, e + u, c + u, d + u]
		for i in 4:
			var m: Vector3 = q[i]
			var o: Vector3 = q[(i + 1) % 4]
			var n := (o - m).cross(Vector3.UP).normalized()
			wall.quad(m + t, o + t, o, m, n, edge, Rect2(0, 0, m.distance_to(o), th), Vector2(7, 50))
		var n2 := -(e - a).cross(d - a).normalized()
		if n2.y > 0.0: n2 = -n2
		wall.quad(q[3] + t, q[2] + t, q[1] + t, q[0] + t, n2, edge, Rect2(0, 0, 1, 1), Vector2(7, 50))

	func tri(a: Vector3, e: Vector3, c: Vector3, kind: int, k: Color) -> void:
		var u := Vector3(0, p.base, 0)
		var n := (e - a).cross(c - a).normalized()
		wall.tri(a + u, e + u, c + u, n, k, Vector2(a.x + a.z, a.y), Vector2(e.x + e.z, e.y), Vector2(c.x + c.z, c.y), Vector2(kind, 50))

	func quad(a: Vector3, e: Vector3, c: Vector3, d: Vector3, kind: int, k: Color) -> void:
		var u := Vector3(0, p.base, 0)
		wall.quad_uv(a + u, e + u, c + u, d + u, (e - a).cross(d - a).normalized(), k, Vector2(0, a.y), Vector2(a.distance_to(e), e.y), Vector2(a.distance_to(e), c.y), Vector2(0, d.y), Vector2(kind, 50))

	## Garden, all at ground level.
	func pave(x0: float, x1: float, z0: float, z1: float, kind: int, c: Color, up := 0.06, extra := 0.0) -> void:
		land.quad(Vector3(x0, up, z1), Vector3(x1, up, z1), Vector3(x1, up, z0), Vector3(x0, up, z0), Vector3.UP, c, Rect2(0, 0, x1 - x0, z1 - z0), Vector2(kind, extra))

	func lawn(id: String, dry := 0.15) -> void:
		var i: Dictionary = LIST[id]
		pave(-i.lot_w * 0.5, i.lot_w * 0.5, i.setback - i.lot_d, i.setback, 0, Color(0.33, 0.46, 0.19, dry), 0.03)

	func pool(q: PackedVector2Array, up := 0.0) -> void:
		var c := Vector2.ZERO
		for k in q:
			c += k / q.size()
		for g: Array in [[1.5, 0.055, 1, Color("cbbfa9")], [0.28, 0.10, 9, Color("ece4d4")]]:
			for ring: PackedVector2Array in Geometry2D.offset_polygon(q, g[0], Geometry2D.JOIN_ROUND):
				land.flat(HouseRoof.clean(ring), up + g[1], g[3], Vector2(g[2], 0))
		land.flat(q, up + 0.13, Color.WHITE, Vector2(4, 0))
		b.lights.append([Vector3(c.x, up + 0.7, c.y), Color(0.2, 0.9, 1.0), 9.0])

	func hedge(x0: float, z0: float, x1: float, z1: float, h: float, flower := 0, half := 0.32) -> void:
		var a := Vector2(x0, z0)
		var e := Vector2(x1, z1)
		var d := (e - a).normalized()
		var m := (a + e) * 0.5
		b.s[HouseBatch.LEAF].box(Vector3(m.x, -0.1, m.y), Vector3(d.x, 0, d.y) * a.distance_to(e) * 0.5, Vector3(-d.y, 0, d.x) * half, h + 0.1, Color("4b6733"), Vector2(flower, 0), 31)

	func prop(name: String, x: float, z: float, s := 1.0, yaw := 0.0, tint := Color.WHITE, y := 0.0) -> void:
		if lod > 0 and not (name in HouseProps.TREES or name in HouseProps.CARS):
			return
		b.prop(name, Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3(s, s, s)), Vector3(x, y, z)), tint)

	func shrubs(x0: float, x1: float, z: float, kinds: Array, step := 0.9, s := 1.0) -> void:
		if lod > 0:
			return
		pave(x0 - 0.3, x1 + 0.3, z - 0.55, z + 0.55, 3, Color("5b4230"), 0.055)
		var n := int((x1 - x0) / step)
		for i in n + 1:
			var x := lerpf(x0, x1, float(i) / maxf(n, 1))
			prop(kinds[i % kinds.size()], x, z + 0.12 * sin(i * 2.7), s * (0.85 + 0.25 * absf(sin(i * 1.9))), i * 71.0)

	func lamp(x: float, y: float, z: float, n := Vector2(0, 1), big := 1.6, c := Color(1.0, 0.72, 0.42)) -> void:
		c.a = 40.0 / 63.0 # A seed whose lantern burns late.
		var d3 := Vector3(n.y, 0, -n.x)
		var n3 := Vector3(n.x, 0, n.y)
		var q := Vector3(x, p.base + y, z)
		if lod == 0:
			wall.box(q + n3 * 0.09, d3 * 0.065, n3 * 0.065, 0.24, c, Vector2(13, 50), 31)
			wall.box(q + n3 * 0.09 + Vector3(0, 0.24, 0), d3 * 0.09, n3 * 0.09, 0.04, Color(0.08, 0.07, 0.06, 0), Vector2(7, 50), 31)
		HouseBuild._halo(b, q + Vector3(0, 0.1, 0), Vector2(n.y, -n.x), n, big, c)
		if lod == 0:
			b.s[HouseBatch.GLOW].quad(Vector3(q.x, 0.1, q.z) + n3 * 3.2 - d3 * 2.4, Vector3(q.x, 0.1, q.z) + n3 * 3.2 + d3 * 2.4, Vector3(q.x, 0.1, q.z) + d3 * 2.4, Vector3(q.x, 0.1, q.z) - d3 * 2.4, Vector3.UP, c, Rect2(-1, -1, 2, 1.35), Vector2(1, 0))
		b.lights.append([q + n3 * 0.5, c, 6.5])

	## Garden spotlight washing up a wall that faces n.
	func wash(x: float, z: float, h: float, w: float, n := Vector2(0, 1), c := Color(1.0, 0.70, 0.40), y := 0.0) -> void:
		var d3 := Vector3(n.y, 0, -n.x) * w * 0.5
		var q := Vector3(x + n.x * 0.07, p.base + y, z + n.y * 0.07)
		var u := Vector3(0, h, 0)
		b.s[HouseBatch.GLOW].quad(q - d3, q + d3, q + d3 + u, q - d3 + u, Vector3(n.x, 0, n.y), c, Rect2(-1, -1, 2, 2), Vector2(3, 0))

	func neon(x0: float, x1: float, z: float, y: float, c: Color, n := Vector2(0, 1)) -> void:
		c.a = 0.2
		var m := Vector3((x0 + x1) * 0.5, p.base + y, z)
		var d3 := Vector3(n.y, 0, -n.x) * (x1 - x0) * 0.5
		var n3 := Vector3(n.x, 0, n.y)
		wall.box(m, d3, n3 * 0.03, 0.05, c, Vector2(12, 50), 49)
		var u := Vector3(0, 0.9, 0)
		b.s[HouseBatch.GLOW].quad(m - d3 - u, m + d3 - u, m + d3 + u, m - d3 + u, n3, c, Rect2(-1, -1, 2, 2), Vector2(2, 0))

	func rail(a: Vector2, c: Vector2, y: float, k: Color, h := 0.95) -> void:
		pane(a, c, y, h, 19, 0.5, k)

	func steps(x: float, z: float, w: float, rise: float, c: Color, kind := 4) -> void:
		var n := int(roundf(rise / 0.17))
		for i in n:
			box(x - w * 0.5, x + w * 0.5, z + i * 0.32, z + (i + 1) * 0.32, -p.base - 0.2, rise - p.base - (i + 1) * rise / (n + 1) + 0.0, kind, c, 29)

const LAWN := 0
const PAVE := 1
const BRICKP := 2
const FLAGS := 5
const DG := 7
const DECK := 8

static func _little_ranch(h: H) -> void:
	h.look(S.BATTEN, "ecd58f", S.SHAKE, "7b6247", "f6f1e4", "b5402c")
	h.p.r.shutter = 1.0
	# Long body, a gabled bedroom wing to the left, the garage to the right.
	var body := h.vol(h.rect(-7.5, 7.2, -9.0, -1.4), 0, 2.65, [R, L], {"pitch": 0.38, "eave": 0.65, "gable": S.LAP})
	var wing := h.vol(h.rect(-7.5, -3.0, -8.0, 0.6), 0, 2.65, [F], {"pitch": 0.38, "eave": 0.5, "gable": S.SHINGLE_W, "gable_c": col("f6f1e4")})
	var trim := HousePlan.TRIM | HousePlan.SILL | HousePlan.SHUT
	h.win(wing, F, 2.25, 0.85, 1.7, 1.35, S.HUNG, trim, WARM)
	h.win(body, F, 6.6, 0.55, 2.7, 1.65, S.PICTURE, HousePlan.TRIM | HousePlan.SILL, WARM)
	h.door(body, F, 8.9)
	h.garage(body, F, 12.2, 2.75, S.GARAGE, Color("f6f1e4"))
	h.win(body, B, 4.0, 0.05, 2.4, 2.05, S.PATIO, 1)
	h.win(body, R, 3.5, 0.95, 1.2, 1.1, S.HUNG, trim)
	h.win(wing, L, 3.0, 0.95, 1.2, 1.1, S.HUNG, trim)
	h.p.chim = [Vector2(-0.2, -5.2), Vector2(1, 0), 0.85, 0.38, S.BRICK, false]
	var white := col("f6f1e4")
	var brick := col("a4573f")
	# Porch under the main roof line.
	h.slope(Vector3(-3.0, 2.12, 0.55), Vector3(3.2, 2.12, 0.55), Vector3(3.2, 2.72, -1.5), Vector3(-3.0, 2.72, -1.5), S.SHAKE, col("7b6247"))
	h.box(-3.0, 3.2, 0.42, 0.55, 1.95, 2.14, S.PAINT, white, 63)
	h.box(-2.9, 3.2, -1.4, 0.5, -0.4, -0.02, S.BRICK, brick)
	h.box(-2.95, 1.0, -1.42, -1.33, -0.1, 0.5, S.BRICK, brick)
	h.box(-7.45, -3.05, 0.6, 0.68, -0.3, 0.72, S.BRICK, brick)
	for x: float in [-0.9, 1.2, 3.1]:
		h.box(x - 0.06, x + 0.06, 0.36, 0.48, 0, 1.96, S.PAINT, white)
	if h.lod == 0:
		h.rail(Vector2(-2.95, 0.42), Vector2(1.15, 0.42), 0, white, 0.8)
		# Cupola with a weather vane.
		h.box(4.6, 5.4, -5.6, -4.8, 3.9, 4.75, S.LOUVER, white)
		h.cone(5.0, -5.2, 0.72, 4.72, 0.6, S.SHAKE, col("5d4a37"))
		h.box(4.985, 5.015, -5.215, -5.185, 5.3, 5.9, S.PAINT, col("2a2520"))
		h.box(4.75, 5.3, -5.21, -5.19, 5.66, 5.72, S.PAINT, col("2a2520"), 63)
	h.lamp(2.05, 1.65, -1.38)
	h.lawn("little_ranch", 0.0)
	h.pave(3.3, 6.4, -1.4, 9.4, PAVE, col("bdb6a8"), 0.06, 3.1)
	h.pave(1.0, 1.95, 0.5, 9.0, BRICKP, col("a0614a"))
	h.shrubs(-7.0, -3.4, 1.35, ["shrub_flower", "shrub"], 0.8, 0.75)
	h.shrubs(-2.6, 0.6, 1.1, ["shrub", "shrub_flower", "shrub"], 0.8, 0.6)
	for i in 9: # White picket fence, broken at the path.
		var x := -10.0 + i * 1.22
		if h.lod == 0: h.rail(Vector2(x, 8.7), Vector2(x + 1.16, 8.7), -0.2, white, 0.85)
	h.prop("tree_small", -8.6, 4.6, 1.25, 0, Color(1, 1, 0.92))
	h.prop("tree_tall", -8.0, -12.0, 1.0)
	h.prop("car_wagon", 4.8, 4.2, 1.0, 180, Color("7f9aa8"), 0.07)
	h.prop("mailbox", 2.6, 8.4)

static func _split_orange(h: H) -> void:
	h.look(S.GROOVE, "8c5f3c", S.ASPHALT, "594d42", "efe5d0", "e07a1f")
	h.p.base = 0.25
	var cream := col("e9dfc8")
	# Two half storeys on the right over the garage, the living wing half a level up on the left.
	var tall := h.vol(h.rect(1.6, 9.0, -8.6, 0.0), 0, 5.35, [F, B], {"pitch": 0.3, "eave": 0.75, "col": cream, "wall": S.STUCCO, "kinds": {F: S.STUCCO}, "gable": S.STUCCO, "gable_c": cream})
	var low := h.vol(h.rect(-8.6, 1.6, -8.0, -0.9), 0, 3.75, [L], {"pitch": 0.3, "eave": 0.75, "gable": S.GROOVE})
	h.garage(tall, F, 3.0, 4.9, S.GARAGE_WOOD, Color("8c5f3c"))
	h.win(tall, F, 2.4, 3.35, 3.0, 1.35, S.SHEET, 1, WARM)
	h.win(tall, F, 5.9, 3.35, 1.2, 1.35, S.SHEET, 1)
	# The kitchen: a deep box window glowing orange.
	h.win(low, F, 7.6, 1.75, 2.3, 1.35, S.SHEET, HousePlan.TRIM, ORANGE, Color("f2ead8"))
	h.box(-2.25, 0.25, -0.9, -0.42, 3.15, 3.27, S.PAINT, col("efe5d0"), 63)
	h.win(low, F, 3.1, 1.05, 4.2, 2.35, S.SHEET, 0, WARM, Color("3a2c22"))
	h.win(low, B, 5.0, 1.1, 2.4, 2.1, S.PATIO, 1)
	h.win(low, L, 3.5, 1.9, 1.6, 1.1, S.SLIDER, 1)
	h.win(tall, R, 4.0, 3.5, 1.5, 1.1, S.SLIDER, 1)
	var stone := col("b59f80")
	h.box(-8.75, -6.9, -4.6, -0.55, -0.4, 5.1, S.STONE, stone)
	# Floating stair to the front door.
	h.pane(Vector2(0.42, -0.9), Vector2(1.42, -0.9), 1.0, 2.1, S.DOOR_FLUSH, WARM, Color("e07a1f"))
	h.box(0.1, 1.75, -0.9, 0.5, 0.82, 0.98, S.CONCRETE, col("c9c3b6"), 63)
	for i in 5:
		h.box(0.2, 1.55, 0.5 + i * 0.34, 0.5 + i * 0.34 + 0.3, 0.72 - i * 0.19, 0.78 - i * 0.19, S.CONCRETE, col("c9c3b6"), 63)
	h.box(0.55, 1.2, 0.0, 2.1, -0.4, 0.1, S.CONCRETE, col("8d877c"))
	h.rail(Vector2(0.14, -0.9), Vector2(0.14, 0.5), 0.98, col("2f2620"))
	h.box(-0.1, 1.7, -0.9, 0.9, 3.35, 3.5, S.PAINT, col("5a3d28"), 63)
	h.box(1.32, 1.42, 0.7, 0.8, 0.98, 3.35, S.PAINT, col("5a3d28"))
	h.lamp(1.55, 2.6, -0.86, Vector2(0, 1), 1.8)
	h.wash(-7.8, -0.55, 4.6, 2.4)
	h.lawn("split_orange", 0.35)
	h.pave(1.9, 7.3, 0, 9.4, PAVE, col("bcb4a5"), 0.06, 5.4)
	h.pave(0.2, 1.7, 2.1, 5.2, FLAGS, col("b3a48c"))
	h.shrubs(-6.4, -0.6, 0.0, ["agave", "shrub", "palm_short", "shrub"], 1.0, 0.8)
	h.hedge(-10.6, 0, -10.6, 8.4, 1.2)
	h.prop("tree_tall", -9.0, -11.0, 1.0)
	h.prop("palm_tall", -4.6, 6.6, 0.9)
	h.prop("palm_tall", -3.6, 5.9, 0.72)
	h.prop("car_coupe", 3.3, 4.0, 1.0, 180, Color("c99a2a"), 0.07)
	h.prop("antenna", 5.2, -4.0, 1.0, 40, Color.WHITE, 6.4)

static func _arch_wall(h: H, x0: float, x1: float, z: float, y: float, top: float, n: int, k: Color, dep := 0.35) -> void:
	var bay := (x1 - x0) / n
	var rad := bay * 0.5 - 0.2
	var spring := top - 0.35 - rad
	for j in n:
		var c := x0 + bay * (j + 0.5)
		for s: float in [-1.0, 1.0]:
			h.box(minf(c + s * rad, c + s * bay * 0.5), maxf(c + s * rad, c + s * bay * 0.5), z - dep, z, y, top, S.STUCCO, k, 15)
		var seg := 8 if h.lod == 0 else 4
		for q in seg:
			var t0 := PI * q / seg
			var t1 := PI * (q + 1) / seg
			var a := Vector3(c - cos(t0) * rad, spring + sin(t0) * rad, z)
			var e := Vector3(c - cos(t1) * rad, spring + sin(t1) * rad, z)
			h.quad(a, e, Vector3(e.x, top, z), Vector3(a.x, top, z), S.STUCCO, k)
			var d := Vector3(0, 0, -dep)
			h.quad(a + d, e + d, e, a, S.STUCCO, k.darkened(0.12))
			h.quad(e + d, a + d, Vector3(a.x, top, z - dep), Vector3(e.x, top, z - dep), S.STUCCO, k)

static func _spanish_court(h: H) -> void:
	h.look(S.STUCCO, "f3e7d0", S.CLAY, "b4623e", "5a3b26", "5a3620")
	h.p.r.casing = false
	h.p.r.recess = true
	var cream := col("f3e7d0")
	var o := {"pitch": 0.36, "eave": 0.4}
	# U plan round a forecourt.
	var back := h.vol(h.rect(-9.5, 9.5, -16.0, -9.6), 0, 3.0, [], o)
	var left := h.vol(h.rect(-9.5, -4.6, -10.5, 0.0), 0, 2.9, [F], {"pitch": 0.36, "eave": 0.35})
	var right := h.vol(h.rect(4.4, 9.5, -10.5, -1.0), 0, 5.4, [F], {"pitch": 0.36, "eave": 0.35})
	h.win(left, F, 2.45, 0.7, 1.7, 1.95, S.ARCHED, 0, WARM)
	h.win(left, R, 3.2, 0.8, 1.1, 1.6, S.CASEMENT)
	h.win(left, R, 7.0, 0.8, 1.1, 1.6, S.CASEMENT, 0, WARM)
	h.garage(right, F, 2.55, 3.4, S.GARAGE_WOOD, Color("6b4426"))
	h.win(right, F, 2.55, 3.0, 1.5, 1.9, S.ARCHED, 0, WARM)
	h.win(right, L, 3.0, 3.3, 1.0, 1.4, S.CASEMENT, 0, WARM)
	h.win(right, L, 6.8, 0.8, 1.1, 1.6, S.CASEMENT)
	h.win(right, R, 4.0, 3.3, 1.0, 1.4, S.CASEMENT)
	h.win(back, B, 5.0, 0.05, 2.4, 2.1, S.PATIO, 0, WARM)
	h.win(back, B, 13.0, 0.05, 2.4, 2.1, S.PATIO)
	# Iron balcony over the garage.
	h.box(5.6, 8.3, -1.0, -0.2, 2.72, 2.88, S.STUCCO, cream, 63)
	h.rail(Vector2(5.65, -0.25), Vector2(8.25, -0.25), 2.88, col("1f1a17"))
	h.rail(Vector2(5.65, -1.0), Vector2(5.65, -0.25), 2.88, col("1f1a17"))
	h.rail(Vector2(8.25, -0.25), Vector2(8.25, -1.0), 2.88, col("1f1a17"))
	# Round entry tower in the inner corner.
	h.curve(-3.3, -9.2, 1.9, 200, -20, -0.4, 4.7, S.STUCCO, cream)
	h.cone(-3.3, -9.2, 2.2, 4.62, 1.5, S.CLAY, col("b4623e"))
	h.box(-3.95, -2.65, -7.62, -7.18, -0.2, 2.75, S.STUCCO, cream.lightened(0.05))
	h.pane(Vector2(-3.8, -7.18), Vector2(-2.8, -7.18), 0, 2.35, S.DOOR_ARCH, WARM, Color("5a3620"))
	h.p.r.recess = true
	h.pane(Vector2(-3.65, -7.29), Vector2(-2.95, -7.29), 3.1, 1.0, S.ARCHED, WARM, Color("5a3b26"))
	# Arcade across the court.
	_arch_wall(h, -1.1, 4.4, -7.6, 0.0, 2.6, 3, cream)
	h.slope(Vector3(-1.4, 2.55, -7.35), Vector3(4.4, 2.55, -7.35), Vector3(4.4, 3.35, -9.7), Vector3(-1.4, 3.35, -9.7), S.CLAY, col("b4623e"))
	h.pane(Vector2(-0.6, -9.58), Vector2(4.0, -9.58), 0.05, 2.3, S.CASEMENT, WARM, Color("5a3b26"))
	# Court wall with a gate, tiled floor, fountain.
	_arch_wall(h, -1.3, 1.1, 0.0, -0.2, 2.55, 1, cream)
	h.box(-4.6, -1.3, -0.32, 0.0, -0.4, 1.55, S.STUCCO, cream)
	h.box(1.1, 4.4, -0.32, 0.0, -0.4, 1.55, S.STUCCO, cream)
	for x: Array in [[-4.6, -1.3], [1.1, 4.4]]:
		h.slope(Vector3(x[0], 1.52, 0.1), Vector3(x[1], 1.52, 0.1), Vector3(x[1], 1.68, -0.16), Vector3(x[0], 1.68, -0.16), S.CLAY, col("b4623e"))
		h.slope(Vector3(x[1], 1.52, -0.42), Vector3(x[0], 1.52, -0.42), Vector3(x[0], 1.68, -0.16), Vector3(x[1], 1.68, -0.16), S.CLAY, col("b4623e"))
	h.lawn("spanish_court", 0.1)
	h.pave(-4.6, 4.4, -9.6, 0.0, BRICKP, col("a8654a"))
	h.curve(0.6, -4.2, 1.15, 360, 0, -0.2, 0.35, S.TERRAZZO, col("d9b48a"))
	h.disc(0.6, -4.2, 1.15, 0.35, S.GRAVEL, col("d8c9ae"))
	h.land.flat(HouseRoof.clean(PackedVector2Array([Vector2(0.6, -3.2), Vector2(1.3, -3.5), Vector2(1.6, -4.2), Vector2(1.3, -4.9), Vector2(0.6, -5.2), Vector2(-0.1, -4.9), Vector2(-0.4, -4.2), Vector2(-0.1, -3.5)])), 0.6, Color.WHITE, Vector2(4, 0))
	h.post(0.6, -4.2, 0.2, 1.0, 0.14, col("d9b48a"))
	h.box(0.15, 1.05, -4.65, -3.75, 1.15, 1.27, S.TERRAZZO, col("d9b48a"), 63)
	h.b.lights.append([Vector3(0.6, 1.2, -4.2), Color(0.3, 0.85, 1.0), 6.0])
	h.pave(4.8, 9.3, -1.0, 8.4, BRICKP, col("a8654a"), 0.06, 4.5)
	h.pave(-0.9, 0.7, 0.0, 8.0, BRICKP, col("a8654a"))
	h.lamp(-1.7, 1.75, 0.0)
	h.lamp(1.5, 1.75, 0.0)
	h.lamp(-2.45, 2.2, -7.2, Vector2(0, 1), 1.9)
	h.wash(-8.6, 0.0, 2.8, 1.8)
	h.wash(4.75, -1.0, 5.0, 1.8)
	h.prop("palm_tall", -6.4, 4.6, 0.85)
	h.prop("palm_coco", 2.6, -2.2, 0.8, 200)
	h.prop("cypress", -4.0, 0.9, 0.7)
	h.prop("cypress", 3.8, 0.9, 0.7)
	h.shrubs(-9.0, -5.0, 0.75, ["agave", "shrub_flower"], 1.0, 0.9)
	h.shrubs(-3.6, -1.9, 0.6, ["shrub_flower"], 0.8, 0.9)
	h.shrubs(1.7, 3.6, 0.6, ["shrub_flower"], 0.8, 0.9)
	h.prop("car_sedan", 7.0, 4.0, 1.0, 0, Color("6e2a2a"), 0.07)

static func _glass_box(h: H) -> void:
	h.look(S.PAINT, "e9e4d8", S.GRAVEL, "d8d2c4", "26231f", "d9641e")
	h.p.base = 0.35
	h.p.r.casing = false
	var steel := col("26231f")
	var white := col("efeae0")
	# A solid carport block on the left; the rest is one glass room under a long white roof.
	h.vol(h.rect(-11.0, -5.2, -8.6, -0.6), 0, 2.95, [], {"flat": true, "eave": 0.0, "wall": S.STONE, "col": col("a89478"), "hidden": true})
	h.box(-11.6, 11.8, -10.0, 1.9, 2.95, 3.27, S.PAINT, white, 63)
	h.disc(0.4, -4.0, 0.2, 3.28, S.GRAVEL, col("d8d2c4"))
	h.pave(-11.4, 11.6, -9.8, 1.7, 1, col("d0cabd"), h.p.base + 3.29)
	h.box(-5.2, 11.0, -8.8, 0.9, -0.5, 0.0, S.CONCRETE, col("c2bcb0"), 29)
	h.pane(Vector2(-5.2, 0.0), Vector2(10.4, 0.0), 0.02, 2.93, S.SHEET, WARM, Color("26231f"))
	h.pane(Vector2(10.4, 0.0), Vector2(10.4, -8.6), 0.02, 2.93, S.SHEET, WARM, Color("26231f"))
	h.pane(Vector2(10.4, -8.6), Vector2(-5.2, -8.6), 0.02, 2.93, S.SHEET, WARM, Color("26231f"))
	for i in 7: # Steel posts outside the glass.
		var x := -5.1 + i * 2.6
		h.box(x - 0.05, x + 0.05, 0.75, 0.87, -0.3, 2.96, S.METAL, steel, 15)
		h.box(x - 0.05, x + 0.05, -8.8, -8.68, -0.3, 2.96, S.METAL, steel, 15)
	h.box(-1.4, 0.2, -6.4, -5.4, 0, 4.3, S.STONE, col("a89478")) # Hearth through the roof.
	h.garage(0, F, 2.9, 4.9, S.GARAGE_WOOD, Color("7a5236"))
	h.pane(Vector2(-6.3, -0.55), Vector2(-5.3, -0.55), 0, 2.4, S.DOOR_FLUSH, WARM, Color("d9641e"))
	h.lawn("glass_box", 0.7)
	# Terrace and the long pool in front.
	h.pave(-5.6, 13.0, 0.9, 7.6, 1, col("cfc7b7"), 0.06)
	h.pool(PackedVector2Array([Vector2(-1.5, 6.4), Vector2(11.4, 6.4), Vector2(11.4, 2.6), Vector2(-1.5, 2.6)]))
	h.pave(-11.0, -5.8, -0.6, 11.4, 1, col("b9b2a4"), 0.07, 5.2)
	h.steps(-4.4, 0.9, 1.8, 0.35, col("c2bcb0"))
	h.lamp(-5.0, 2.35, 0.02, Vector2(0, 1), 1.6, Color(1.0, 0.8, 0.55))
	h.wash(-8.0, -0.6, 2.8, 6.0)
	for i in 3:
		h.prop("lounger", 1.5 + i * 2.6, 1.6, 1.0, 180, Color.WHITE, 0.06)
	h.prop("umbrella", 9.4, 1.6, 1.0, 0, Color.WHITE, 0.06)
	h.shrubs(-5.0, 12.6, 8.4, ["agave", "agave", "palm_short"], 1.6, 0.9)
	h.prop("palm_tall", 12.6, -4.0, 0.9)
	h.prop("palm_tall", -12.4, 3.0, 1.0)
	h.prop("palm_tall", -12.0, 5.0, 0.76)
	h.prop("tree_small", 12.6, 5.4, 1.1)
	h.prop("car_coupe", -8.2, 4.0, 1.0, 180, Color("e4e0d6"), 0.08)

static func _board_concrete(h: H) -> void:
	h.look(S.CONCRETE, "c9c5bc", S.GRAVEL, "aca79c", "262524", "8a5a34")
	h.p.r.casing = false
	h.p.base = 0.15
	var con := col("c9c5bc")
	var wood := col("8f6138")
	# Recessed ground floor of wood and glass; a concrete bar slides forward and left over it.
	h.vol(h.rect(-4.5, 8.0, -11.0, -3.0), 0, 2.85, [], {"flat": true, "eave": 0.0, "wall": S.GROOVE, "col": wood, "hidden": true})
	var bar := h.vol(h.rect(-9.6, 6.6, -8.6, 0.8), 2.85, 6.1, [], {"flat": true, "eave": 0.0, "parapet": 0.35})
	h.vol(h.rect(6.6, 9.2, -10.6, -1.2), 0, 7.2, [], {"flat": true, "eave": 0.0, "parapet": 0.3})
	h.win(0, F, 2.6, 0.05, 4.2, 2.65, S.SHEET, 0, WARM)
	h.garage(0, F, 9.4, 4.9, S.GARAGE_WOOD, Color("8f6138"))
	h.door(0, F, 5.7, 1.2, 2.5, S.DOOR_FLUSH, 0)
	# One wide window and three slots.
	h.win(bar, F, 5.2, 3.35, 7.4, 2.0, S.SHEET, 0, WARM, Color("262524"))
	for i in 3:
		h.win(bar, F, 11.2 + i * 1.5, 3.3, 0.45, 2.1, S.SHEET, 0, WARM, Color("262524"))
	h.win(bar, L, 4.5, 3.35, 6.0, 2.0, S.SHEET, 0, WARM, Color("262524"))
	h.win(bar, B, 8.0, 3.2, 9.0, 2.3, S.SHEET, 0, 0.0, Color("262524"))
	h.pane(Vector2(7.5, -1.17), Vector2(8.3, -1.17), 0.4, 6.2, S.GLASSBLOCK, WARM, con)
	# Deep frame round the wide window.
	h.box(-8.3, -0.6, 0.8, 1.25, 5.42, 5.58, S.CONCRETE, con, 63)
	h.box(-8.3, -0.6, 0.8, 1.25, 3.12, 3.28, S.CONCRETE, con, 63)
	h.box(-8.46, -8.3, 0.8, 1.25, 3.12, 5.58, S.CONCRETE, con, 63)
	h.box(-0.6, -0.44, 0.8, 1.25, 3.12, 5.58, S.CONCRETE, con, 63)
	h.box(-9.3, -8.9, -7.8, -0.6, -0.4, 2.85, S.CONCRETE, con, 15) # Fin that carries the bar.
	h.lawn("board_concrete", 0.05)
	h.pave(2.3, 7.7, -3.0, 9.4, 1, col("a9a49a"), 0.06, 5.4)
	for i in 6:
		h.pave(-0.4, 1.9, 0.6 + i * 1.35, 1.75 + i * 1.35, 1, col("c4bfb4"), 0.08)
	h.pave(-8.8, -0.6, -3.0, 2.2, DG, col("a39a88"), 0.05)
	h.pool(PackedVector2Array([Vector2(-8.2, 0.2), Vector2(-5.2, 0.2), Vector2(-5.2, -6.6), Vector2(-8.2, -6.6)]))
	h.box(-9.8, -1.2, 5.6, 5.85, -0.3, 0.95, S.CONCRETE, con)
	h.wash(-3.4, 5.85, 0.9, 5.0)
	h.wash(7.0, -1.2, 5.5, 1.2)
	h.wash(1.0, -3.0, 2.6, 2.4)
	h.b.lights.append([Vector3(1.6, 2.4, -1.6), Color(1.0, 0.72, 0.42), 7.0])
	h.shrubs(-9.0, -1.8, 4.9, ["agave"], 1.0, 1.0)
	h.prop("tree_small", -4.0, 3.5, 1.35)
	h.prop("cypress", 10.4, -2.0, 1.0)
	h.prop("cypress", 10.4, -4.0, 1.05)
	h.prop("cypress", 10.4, -6.0, 0.95)
	h.prop("car_coupe", 5.0, 3.0, 1.0, 180, Color("1e1f21"), 0.07)

static func _white_stair(h: H) -> void:
	h.look(S.STUCCO, "f4f1ea", S.GRAVEL, "cdc8bd", "f7f5ef", "2a8a8c")
	h.p.r.casing = false
	var white := col("f4f1ea")
	var teal := col("3fa3a3")
	var pink := col("e8a7a0")
	var low := h.vol(h.rect(-8.5, 7.6, -10.6, -1.6), 0, 3.0, [], {"flat": true, "eave": 0.0, "parapet": 0.9})
	var up := h.vol(h.rect(-2.2, 7.6, -10.0, -3.2), 3.0, 6.0, [], {"flat": true, "eave": 0.0, "parapet": 0.5})
	h.garage(low, F, 12.8, 4.9, S.GARAGE, Color("dfe3e0"))
	h.win(low, F, 3.0, 0.5, 4.4, 2.0, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(up, F, 5.8, 3.15, 4.2, 2.2, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(up, R, 3.0, 4.0, 1.6, 1.0, S.SHEET)
	h.win(low, B, 6.0, 0.05, 5.0, 2.4, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(up, B, 5.0, 4.0, 3.0, 1.2, S.SHEET, 0, 0.0, Color("d8d8d4"))
	h.pane(Vector2(5.9, -3.16), Vector2(6.6, -3.16), 4.0, 0.7, S.PORTHOLE, WARM, Color("3fa3a3"))
	# Stair tower: a white drum with a sweep of glass block.
	h.curve(-1.6, -1.9, 2.15, 215, 118, -0.4, 7.6, S.STUCCO, white)
	h.curve(-1.6, -1.9, 2.15, 62, -35, -0.4, 7.6, S.STUCCO, white)
	h.curve(-1.6, -1.9, 2.15, 118, 62, -0.4, 0.5, S.STUCCO, white)
	h.curve(-1.6, -1.9, 2.13, 118, 62, 0.5, 6.7, S.STUCCO, white, S.GLASSBLOCK, WARM)
	h.curve(-1.6, -1.9, 2.15, 118, 62, 6.7, 7.6, S.STUCCO, white)
	h.disc(-1.6, -1.9, 2.15, 7.55, S.GRAVEL, col("cdc8bd"))
	h.curve(-1.6, -1.9, 2.22, 215, -35, 7.2, 7.32, S.PAINT, teal)
	# Terrace rail in ship's pipe, a pink wall, a thin canopy on one column.
	for i in 3:
		h.box(0.9, 7.6, -1.68, -1.62, 4.05 + i * 0.22, 4.09 + i * 0.22, S.PAINT, col("f7f5ef"), 63)
	h.box(-9.0, -8.5, -1.7, 1.8, -0.4, 2.3, S.STUCCO, pink)
	h.box(0.6, 2.9, -1.6, 0.9, 2.55, 2.7, S.PAINT, teal, 63)
	h.post(2.6, 0.6, -0.1, 2.65, 0.08, col("f7f5ef"))
	h.pane(Vector2(0.95, -1.57), Vector2(2.05, -1.57), 0, 2.3, S.DOOR_FLUSH, WARM, Color("2a8a8c"))
	h.box(3.3, 7.6, -1.66, -1.56, 2.72, 2.8, S.PAINT, teal, 63)
	h.lamp(2.35, 1.8, -1.58)
	h.wash(-2.9, 0.0, 6.5, 1.6)
	h.wash(-0.2, -0.1, 6.5, 1.6)
	h.wash(-8.75, 1.8, 2.2, 1.4, Vector2(0, 1), Color(1.0, 0.45, 0.5))
	h.lawn("white_stair", 0.0)
	h.pave(1.8, 7.4, -1.6, 9.4, 1, col("cfcabf"), 0.06, 5.6)
	h.pave(0.4, 1.8, -1.6, 5.0, 1, col("cfcabf"), 0.06)
	h.hedge(-8.3, 0.4, -4.4, 0.4, 0.6)
	h.shrubs(-7.8, -4.6, 1.3, ["palm_short", "agave"], 1.1, 0.8)
	h.prop("palm_coco", -6.2, 3.8, 1.0, 30)
	h.prop("palm_coco", -4.9, 4.8, 0.8, 170)
	h.prop("palm_tall", 9.6, -5.0, 0.9)
	h.prop("car_coupe", 5.8, 3.6, 1.0, 180, Color("a3231f"), 0.07)

static func _tudor_lane(h: H) -> void:
	h.look(S.STUCCO, "efe5cf", S.ASPHALT, "4f443c", "3c2a1f", "4a2c1a")
	h.p.r.deco = "timber"
	h.p.base = 0.35
	var brick := col("96594a")
	var o := {"pitch": 0.95, "eave": 0.4}
	var main := h.vol(h.rect(-5.5, 8.5, -9.5, -1.6), 0, 3.0, [R, L], o)
	var tall := h.vol(h.rect(3.0, 8.0, -8.0, 0.2), 0, 4.7, [F], {"pitch": 1.15, "eave": 0.35, "kinds": {F: S.STUCCO}})
	var small := h.vol(h.rect(-0.2, 3.2, -4.0, 0.9), 0, 2.45, [F], {"pitch": 1.35, "eave": 0.3, "wall": S.BRICK, "col": brick, "gable": S.BRICK, "gable_c": brick})
	h.win(tall, F, 2.5, 0.7, 2.4, 1.5, S.LEADED, HousePlan.TRIM | HousePlan.BAY, WARM)
	h.win(tall, F, 2.5, 3.1, 1.6, 1.3, S.LEADED, 1, WARM)
	h.win(main, F, 1.8, 0.8, 1.7, 1.4, S.LEADED, 1, WARM)
	h.win(main, B, 5.0, 0.8, 2.0, 1.4, S.LEADED, 1)
	h.win(tall, R, 3.0, 0.9, 1.2, 1.3, S.LEADED, 1)
	h.door(small, F, 1.7, 1.15, 2.3, S.DOOR_ARCH, 0)
	h.box(2.95, 8.05, 0.2, 0.28, -0.6, 0.6, S.BRICK, brick)
	h.box(-5.5, -2.4, -1.6, -1.5, -0.6, 0.65, S.BRICK, brick)
	# Round stair tower with a candle-snuffer roof.
	h.curve(-1.5, -1.6, 1.55, 200, -10, -0.6, 5.0, S.STONE, col("b7a58a"))
	h.cone(-1.5, -1.6, 1.95, 4.9, 3.5, S.ASPHALT, col("4f443c"))
	for i in 3:
		var a := deg_to_rad(125.0 - i * 22.0)
		var e := deg_to_rad(111.0 - i * 22.0)
		h.pane(Vector2(-1.5 + cos(a) * 1.57, -1.6 + sin(a) * 1.57), Vector2(-1.5 + cos(e) * 1.57, -1.6 + sin(e) * 1.57), 1.2 + i * 1.0, 0.95, S.LEADED, WARM, Color("3c2a1f"))
	h.p.chim = [Vector2(8.9, -4.6), Vector2(0, -1), 1.0, 0.42, S.BRICK, true]
	h.p.r.clad[S.BRICK] = Color("96594a")
	h.lamp(2.5, 1.75, 0.92, Vector2(0, 1), 1.8)
	h.wash(-1.5, 0.0, 4.6, 1.9)
	h.lawn("tudor_lane", 0.0)
	h.pave(0.7, 2.3, 0.9, 10.4, FLAGS, col("a99c86"))
	h.pave(-11.4, -8.4, -9.0, 10.4, BRICKP, col("8d5b4a"), 0.05)
	h.shrubs(3.2, 7.8, 1.3, ["shrub", "shrub_flower", "shrub"], 0.85, 0.85)
	h.shrubs(-5.2, -3.4, -0.7, ["shrub"], 0.8, 0.8)
	h.hedge(-7.9, 9.2, 0.2, 9.2, 0.7)
	h.hedge(2.8, 9.2, 11.4, 9.2, 0.7)
	h.prop("tree_round", -4.0, -13.0, 1.4)
	h.prop("tree_tall", 9.8, 5.6, 0.95)
	h.prop("car_sedan", -9.9, 2.4, 1.0, 180, Color("24344f"), 0.06)

static func _hill_mansion(h: H) -> void:
	h.look(S.STUCCO, "eedcbf", S.CLAY, "b06a48", "f6f0e2", "5a3a24")
	h.p.base = 0.6
	h.p.r.recess = true
	h.p.r.casing = false
	var cream := col("eedcbf")
	var white := col("f6f0e2")
	var o := {"pitch": 0.36, "eave": 0.75}
	var core := h.vol(h.rect(-7.0, 7.0, -14.0, -1.0), 0, 6.8, [], o)
	var lw := h.vol(h.rect(-15.5, -7.0, -12.5, -3.0), 0, 3.5, [], o)
	var rw := h.vol(h.rect(7.0, 13.0, -12.5, -3.0), 0, 3.5, [], o)
	var gar := h.vol(h.rect(11.0, 17.0, -4.5, 7.0), 0, 3.3, [F], o)
	for u: float in [2.2, 4.6, 9.4, 11.8]:
		h.win(core, F, u, 4.05, 1.25, 1.9, S.CASEMENT, 0, WARM if u < 10.0 else 0.0)
		h.win(core, F, u, 0.2, 1.4, 2.6, S.ARCHED, 0, WARM)
	h.win(core, F, 7.0, 3.95, 2.2, 2.3, S.ARCHED, 0, WARM)
	for u: float in [1.6, 4.2, 6.8]:
		h.win(lw, F, u, 0.3, 1.4, 2.5, S.ARCHED, 0, WARM)
	h.win(rw, F, 1.6, 0.3, 1.4, 2.5, S.ARCHED, 0, WARM)
	for i in 3:
		h.win(gar, L, 2.0 + i * 3.6, -0.5, 2.8, 2.5, S.GARAGE_WOOD, 0, 0.0, Color("6d4a30"))
	h.win(gar, F, 3.0, 0.6, 1.5, 1.9, S.ARCHED, 0, WARM)
	for i in 4:
		h.win(core, B, 2.2 + i * 3.2, 0.05, 2.4, 2.7, S.PATIO, 0, WARM)
		h.win(core, B, 2.2 + i * 3.2, 4.0, 1.5, 1.8, S.CASEMENT)
	h.win(lw, B, 4.2, 0.05, 4.8, 2.6, S.SHEET, 0, WARM)
	# Entrance loggia: three arches under a balcony, coupled columns.
	h.box(-3.9, 3.9, -1.0, 1.7, -0.9, -0.02, S.TERRAZZO, col("dccfb8"))
	_arch_wall(h, -3.8, 3.8, 1.5, 0.0, 3.35, 3, cream, 0.45)
	h.box(-3.95, 3.95, -1.0, 1.65, 3.35, 3.62, S.PAINT, white, 63)
	h.rail(Vector2(-3.85, 1.55), Vector2(3.85, 1.55), 3.62, white, 1.0)
	h.rail(Vector2(-3.85, -1.0), Vector2(-3.85, 1.55), 3.62, white, 1.0)
	h.rail(Vector2(3.85, 1.55), Vector2(3.85, -1.0), 3.62, white, 1.0)
	h.pane(Vector2(-1.0, -0.95), Vector2(1.0, -0.95), 0, 2.8, S.DOOR_ARCH, WARM, Color("5a3a24"))
	h.steps(0, 1.7, 5.0, 0.6, col("dccfb8"), S.TERRAZZO)
	h.box(-7.1, 7.1, -14.1, -0.92, 3.5, 3.7, S.PAINT, white, 15)
	h.p.chim = [Vector2(-7.3, -8.0), Vector2(0, 1), 1.1, 0.45, S.STUCCO, true]
	# Motor court with a fountain.
	h.lawn("hill_mansion", 0.0)
	h.pave(-10.0, 10.5, 2.5, 15.0, BRICKP, col("b08a6c"), 0.05)
	h.pave(-19.0, -10.0, 9.0, 15.0, BRICKP, col("b08a6c"), 0.05)
	h.pave(-14.0, -9.0, 15.0, 19.4, BRICKP, col("b08a6c"), 0.05)
	h.pave(9.0, 14.0, 15.0, 19.4, BRICKP, col("b08a6c"), 0.05)
	h.curve(0, 9.0, 2.5, 360, 0, -0.7, 0.0, S.TERRAZZO, col("e4d8c2"))
	var ring := PackedVector2Array()
	for i in 16:
		ring.append(Vector2(cos(TAU * i / 16.0) * 2.3, 9.0 + sin(TAU * i / 16.0) * 2.3))
	h.land.flat(ring, 0.58, Color.WHITE, Vector2(4, 0))
	h.post(0, 9.0, -0.3, 1.5, 0.22, col("e4d8c2"))
	h.curve(0, 9.0, 0.95, 360, 0, 1.0, 1.25, S.TERRAZZO, col("e4d8c2"))
	h.disc(0, 9.0, 0.95, 1.22, S.GRAVEL, col("cfe0dc"))
	h.post(0, 9.0, 1.2, 0.8, 0.1, col("e4d8c2"))
	h.b.lights.append([Vector3(0, 1.8, 9.0), Color(0.35, 0.9, 1.0), 9.0])
	# The pool on the valley side.
	h.pave(-12.0, 9.0, -31.0, -14.0, FLAGS, col("c9b99c"), 0.045)
	var bean := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		bean.append(Vector2(cos(a) * 6.6, -22.5 + sin(a) * (3.1 + 0.9 * cos(a * 2.0))))
	h.pool(bean)
	for i in 4:
		h.prop("lounger", -4.5 + i * 2.6, -17.4, 1.0, 180, Color.WHITE, 0.06)
	h.prop("umbrella", 6.8, -18.0, 1.0, 0, Color.WHITE, 0.06)
	h.rail(Vector2(12.0, -31.0), Vector2(-14.0, -31.0), -0.5, white, 1.0)
	for x: float in [-9.6, -5.6, 5.6, 9.4]:
		h.prop("cypress", x, 0.6 if absf(x) < 8.0 else -1.4, 1.15)
	for x: float in [-17.0, -12.5, 12.5, 18.5]:
		h.prop("palm_tall", x, 11.5, 0.95 + 0.1 * sin(x))
	for x: float in [-14.5, -10.5, -6.2, 6.2]:
		h.wash(x, -3.0 if absf(x) > 7.0 else -1.0, 3.4 if absf(x) > 7.0 else 6.2, 2.0)
	h.hedge(-20.6, 18.2, -14.6, 18.2, 1.0)
	h.hedge(-8.4, 18.2, 8.4, 18.2, 1.0, 1)
	h.hedge(14.6, 18.2, 20.6, 18.2, 1.0)
	for x: float in [-14.4, -8.6, 8.6, 14.4]:
		h.box(x - 0.35, x + 0.35, 17.9, 18.6, -0.9, 1.4, S.STUCCO, cream)
		h.lamp(x, 1.4, 18.6, Vector2(0, 1), 1.4)
	h.lamp(-2.5, 2.2, 1.55, Vector2(0, 1), 1.8)
	h.lamp(2.5, 2.2, 1.55, Vector2(0, 1), 1.8)
	h.shrubs(-15.0, -8.0, -2.0, ["shrub", "shrub_flower"], 1.0)
	h.prop("car_sedan", 5.6, 5.6, 1.05, 70, Color("1e1f21"), 0.06)
	h.prop("car_coupe", -6.0, 6.0, 1.0, 120, Color("8c1f1c"), 0.06)
	h.prop("tree_round", -18.4, -18.0, 1.3)
	h.prop("tree_round", 16.0, -20.0, 1.3)

static func _bay_villa(h: H) -> void:
	h.look(S.STUCCO, "f2c4ae", S.CLAY, "bd7048", "fbf5ea", "2f7f7a")
	h.p.base = 0.55
	h.p.r.recess = true
	h.p.r.casing = false
	var coral := col("f2c4ae")
	var white := col("fbf5ea")
	var o := {"pitch": 0.34, "eave": 0.6}
	var core := h.vol(h.rect(-6.0, 5.0, -12.0, -1.5), 0, 6.5, [], o)
	var wing := h.vol(h.rect(5.0, 12.5, -11.0, 0.0), 0, 3.3, [F], o)
	var tower := h.vol(h.rect(-10.6, -6.0, -8.0, -3.2), 0, 8.6, [], {"pitch": 0.5, "eave": 0.7})
	h.garage(wing, F, 3.75, 4.9, S.GARAGE_WOOD, Color("2f7f7a"))
	for u: float in [1.8, 5.5, 9.2]:
		h.win(core, F, u, 3.95, 1.4, 2.0, S.ARCHED, 0, WARM)
	h.win(core, F, 1.6, 0.3, 1.5, 2.3, S.ARCHED, 0, WARM)
	h.win(core, F, 9.4, 0.3, 1.5, 2.3, S.ARCHED, 0, WARM)
	h.door(core, F, 5.5, 1.9, 2.6, S.DOOR_ARCH, 0)
	for e: int in [F, L, B]:
		var w := 4.6 if e != L else 4.8
		h.win(tower, e, w * 0.32, 6.0, 1.1, 1.8, S.ARCHED, 0, WARM)
		h.win(tower, e, w * 0.68, 6.0, 1.1, 1.8, S.ARCHED, 0, WARM)
	h.win(tower, F, 2.3, 0.4, 1.4, 2.2, S.ARCHED, 0, WARM)
	h.win(tower, F, 2.3, 3.6, 0.7, 0.7, S.PORTHOLE, 0, WARM)
	for i in 4:
		h.win(core, B, 1.6 + i * 2.6, 0.05, 2.1, 2.7, S.ARCHED, 0, WARM)
		h.win(core, B, 1.6 + i * 2.6, 3.95, 1.4, 1.9, S.CASEMENT, 0, WARM if i % 2 == 0 else 0.0)
	h.box(-2.0, 1.0, -1.5, 0.4, 3.0, 3.2, S.PAINT, white, 63)
	h.rail(Vector2(-1.95, 0.35), Vector2(0.95, 0.35), 3.2, white, 0.95)
	for x: float in [-1.8, 0.8]:
		h.post(x, 0.2, -0.1, 3.1, 0.16, white)
		h.wash(x, 0.36, 3.0, 0.8)
	h.steps(-0.5, 0.4, 3.0, 0.55, col("e4d8c2"), S.TERRAZZO)
	h.box(-2.0, 1.0, -1.5, 0.4, -0.8, -0.02, S.TERRAZZO, col("e4d8c2"))
	h.lawn("bay_villa", 0.0)
	h.pave(5.8, 11.6, 0.0, 13.4, BRICKP, col("c49a80"), 0.06, 5.8)
	h.pave(-1.6, 0.6, 1.4, 13.0, BRICKP, col("c49a80"))
	# Water side: terrace, pool, sea wall, dock and a boat.
	h.pave(-11.0, 11.0, -26.0, -12.0, BRICKP, col("d8b49c"), 0.05)
	h.pool(PackedVector2Array([Vector2(-7.0, -15.5), Vector2(6.0, -15.5), Vector2(6.0, -21.5), Vector2(-7.0, -21.5)]))
	h.box(-16.0, 16.0, -30.3, -29.9, -1.8, 0.1, S.CONCRETE, col("cfc8ba"))
	h.box(-1.2, 1.2, -44.5, -30.0, -0.75, -0.55, S.GROOVE, col("9a8468"), 63)
	h.box(-6.5, 1.2, -46.0, -44.0, -0.75, -0.55, S.GROOVE, col("9a8468"), 63)
	for i in 6:
		for x: float in [-1.15, 1.15]:
			h.post(x, -31.5 - i * 2.5, -3.0, 3.1, 0.12, col("7d6a52"), 7)
	for i in 3:
		h.lamp(1.15, 0.2, -33.0 - i * 5.0, Vector2(-1, 0), 1.0)
	_boat(h, 3.6, -38.0)
	for x: float in [-9.6, -4.4, 3.4]:
		h.wash(x, -3.2 if x < -6.0 else -1.5, 6.0, 2.0)
	h.lamp(-2.6, 2.0, -1.48)
	h.lamp(1.6, 2.0, -1.48)
	h.shrubs(-5.6, -2.6, -0.6, ["shrub_flower", "palm_short"], 0.9)
	h.shrubs(1.8, 4.6, -0.6, ["shrub_flower", "palm_short"], 0.9)
	h.hedge(-15.6, 12.2, -2.4, 12.2, 1.1, 1)
	for q: Array in [[-13.0, 6.0, 1.1, 20], [-8.0, 8.5, 0.95, 140], [-4.4, 6.0, 1.15, 250], [3.2, 9.5, 1.0, 80], [13.8, 5.0, 1.05, 300], [-12.0, -18.0, 1.1, 0], [12.5, -20.0, 1.0, 60], [9.0, -27.0, 0.9, 200], [-9.5, -27.0, 1.0, 100]]:
		h.prop("palm_coco", q[0], q[1], q[2], q[3])
	for i in 3:
		h.prop("lounger", -4.0 + i * 2.4, -14.0, 1.0, 180, Color.WHITE, 0.06)
	h.prop("umbrella", 4.6, -14.0, 1.0, 0, Color.WHITE, 0.06)
	h.prop("car_coupe", 8.6, 5.0, 1.0, 180, Color("f2efe6"), 0.07)

static func _boat(h: H, x: float, z: float) -> void:
	var white := col("f3f1ea")
	var y := -0.7
	var st := [[-4.6, 0.05, 0.75], [-2.6, 0.95, 0.55], [0.0, 1.25, 0.40], [3.6, 1.15, 0.35]] # z, half width, deck height
	for i in 3:
		var a: Array = st[i]
		var e: Array = st[i + 1]
		for m: float in [-1.0, 1.0]:
			var p0 := Vector3(x + m * a[1] * 0.45, y - 0.5, z + a[0])
			var p1 := Vector3(x + m * e[1] * 0.55, y - 0.5, z + e[0])
			var q0 := Vector3(x + m * a[1], y + a[2], z + a[0])
			var q1 := Vector3(x + m * e[1], y + e[2], z + e[0])
			if m > 0.0: h.quad(p1, p0, q0, q1, S.PAINT, white)
			else: h.quad(p0, p1, q1, q0, S.PAINT, white)
		h.quad(Vector3(x - e[1], y + e[2], z + e[0]), Vector3(x + e[1], y + e[2], z + e[0]), Vector3(x + a[1], y + a[2], z + a[0]), Vector3(x - a[1], y + a[2], z + a[0]), S.PAINT, col("dcc9a4"))
	h.box(x - 0.6, x + 0.6, z + 3.58, z + 3.62, y - 0.5, y + 0.35, S.PAINT, white, 1)
	h.box(x - 0.75, x + 0.75, z - 1.4, z + 0.6, y + 0.4, y + 1.25, S.PAINT, white)
	h.pane(Vector2(x - 0.7, z + 0.6), Vector2(x + 0.7, z + 0.6), y + 0.75, 0.4, S.SHEET, WARM)
	h.box(x - 0.8, x + 0.8, z - 0.9, z + 1.9, y + 2.1, y + 2.18, S.PAINT, col("2f7f7a"), 63)
	for s: Vector2 in [Vector2(-0.72, 0.5), Vector2(0.72, 0.5), Vector2(-0.72, 1.8), Vector2(0.72, 1.8)]:
		h.box(x + s.x - 0.02, x + s.x + 0.02, z + s.y - 0.02, z + s.y + 0.02, y + 0.35, y + 2.1, S.PAINT, white, 15)

static func _deco_cottage(h: H) -> void:
	h.look(S.STUCCO, "f8efdc", S.GRAVEL, "d6d0c4", "6fc3b8", "f08f86")
	h.p.r.casing = false
	h.p.base = 0.35
	var cream := col("f8efdc")
	var mint := col("6fc3b8")
	var pink := col("f2a199")
	h.vol(h.rect(-6.2, 6.2, -11.0, -2.2), 0, 3.3, [], {"flat": true, "eave": 0.0, "parapet": 0.5})
	h.vol(h.rect(-1.4, 6.2, -2.2, -0.4), 0, 3.3, [], {"flat": true, "eave": 0.0, "parapet": 0.5})
	# Left corner turns in a big curve of glass under an eyebrow.
	h.curve(-3.6, -2.2, 2.6, 180, 90, -0.6, 0.85, S.STUCCO, cream)
	h.curve(-3.6, -2.2, 2.58, 180, 90, 0.85, 2.35, S.STUCCO, mint, S.CASEMENT, WARM)
	h.curve(-3.6, -2.2, 2.6, 180, 90, 2.35, 3.8, S.STUCCO, cream)
	h.box(-3.6, -1.4, -2.2, 0.4, -0.6, 3.8, S.STUCCO, cream)
	h.disc(-3.6, -2.2, 2.6, 3.72, S.GRAVEL, col("d6d0c4"))
	for i in 3:
		h.curve(-3.6, -2.2, 2.66, 180, 90, 3.2 - i * 0.2, 3.28 - i * 0.2, S.PAINT, mint)
		h.box(-3.6, -1.4, 0.4, 0.46, 3.2 - i * 0.2, 3.28 - i * 0.2, S.PAINT, mint)
		h.box(1.7, 6.24, -0.4, -0.34, 3.2 - i * 0.2, 3.28 - i * 0.2, S.PAINT, mint)
	# Ziggurat entrance with a fluted surround.
	for i in 3:
		h.box(-1.35 + i * 0.32, 1.65 - i * 0.32, -0.6, 0.5 + i * 0.08, -0.6, 3.6 + i * 0.5, S.STUCCO, cream if i % 2 == 0 else pink)
	h.pane(Vector2(-0.4, 0.66), Vector2(0.7, 0.66), 0, 2.3, S.DOOR_FLUSH, WARM, Color("f08f86"))
	h.pane(Vector2(-0.2, 0.66), Vector2(0.5, 0.66), 2.85, 0.7, S.PORTHOLE, WARM, Color("6fc3b8"))
	h.box(-1.1, 1.4, 0.5, 1.8, 2.45, 2.6, S.PAINT, mint, 63)
	h.neon(-1.1, 1.4, 1.83, 2.5, Color(1.0, 0.18, 0.5))
	h.box(0.12, 0.18, 0.66, 0.72, 3.65, 5.1, S.NEON, Color(0.1, 0.85, 0.95, 0.2), 13)
	h.win(1, F, 5.0, 0.85, 2.6, 1.5, S.CASEMENT, HousePlan.BROW, WARM)
	h.win(0, R, 3.0, 0.9, 1.6, 1.3, S.CASEMENT)
	h.win(0, L, 5.0, 0.9, 1.6, 1.3, S.CASEMENT, 0, WARM)
	h.win(0, B, 4.0, 0.05, 2.4, 2.1, S.PATIO, 0, WARM)
	h.curve(-3.6, -2.2, 3.05, 180, 90, 2.42, 2.55, S.PAINT, mint)
	h.disc(-3.6, -2.2, 3.05, 2.55, S.GRAVEL, mint)
	h.disc(-3.6, -2.2, 3.05, 2.42, S.PAINT, mint, false)
	h.box(-1.2, 1.5, 0.5, 2.4, -0.6, -0.02, S.TERRAZZO, col("eadfd0"))
	h.steps(0.15, 2.4, 2.2, 0.35, col("eadfd0"), S.TERRAZZO)
	h.lawn("deco_cottage", 0.0)
	h.pave(-0.7, 1.0, 3.0, 6.9, 1, col("efb9ae"))
	h.pave(6.4, 9.0, -9.0, 6.9, 1, col("cfc7b8"), 0.06)
	h.shrubs(-5.8, -1.9, 1.3, ["palm_short", "shrub_flower"], 0.9, 0.8)
	h.shrubs(1.9, 5.8, 0.4, ["shrub_flower", "shrub"], 0.9, 0.8)
	h.wash(-2.4, 0.4, 3.4, 1.6, Vector2(0, 1), Color(1.0, 0.45, 0.55))
	h.wash(5.4, -0.4, 3.4, 1.6, Vector2(0, 1), Color(0.35, 0.9, 1.0))
	h.prop("palm_coco", -6.6, 3.8, 1.0, 10)
	h.prop("palm_coco", 4.4, 4.2, 0.85, 200)
	h.prop("car_sedan", 7.7, 2.6, 1.0, 0, Color("9fd0c8"), 0.07)

static func _craftsman(h: H) -> void:
	h.look(S.SHINGLE_W, "6f7a5a", S.ASPHALT, "4f4840", "e9dfc6", "8a3a22")
	h.p.base = 0.8
	var stone := col("a3937c")
	var trim := col("e9dfc6")
	var body := h.vol(h.rect(-6.0, 6.0, -13.0, -2.0), 0, 2.95, [F, B], {"pitch": 0.42, "eave": 0.9, "gable": S.SHINGLE_W, "gable_c": col("8c6b46")})
	h.vol(h.rect(-6.0, 1.6, -4.0, 0.8), 2.3, 2.6, [F], {"pitch": 0.42, "eave": 0.85, "gable": S.SHINGLE_W, "gable_c": col("8c6b46")})
	var fl := HousePlan.TRIM | HousePlan.SILL
	h.win(body, F, 2.6, 0.65, 3.2, 1.6, S.HUNG, fl, WARM)
	h.door(body, F, 5.6, 1.1, 2.15, S.DOOR)
	h.win(body, F, 9.6, 0.75, 2.6, 1.5, S.HUNG, fl, WARM)
	h.win(body, F, 6.0, 3.6, 1.8, 0.8, S.CASEMENT, fl, WARM)
	for u: float in [2.5, 5.5, 8.5]:
		h.win(body, R, u, 0.8, 1.0, 1.5, S.HUNG, fl)
		h.win(body, L, u, 0.8, 1.0, 1.5, S.HUNG, fl, WARM if u > 8.0 else 0.0)
	# Porch: river-stone piers and battered posts, open rafters.
	h.box(-6.0, 1.6, -2.0, 0.8, -1.1, -0.02, S.STONE, stone)
	for x: float in [-5.6, -2.2, 1.2]:
		h.box(x - 0.36, x + 0.36, 0.1, 0.82, -1.1, 1.0, S.STONE, stone)
		h.box(x - 0.42, x + 0.42, 0.04, 0.88, 1.0, 1.1, S.CONCRETE, col("c2bbad"))
		var y: float = h.p.base + 1.1
		for q: Array in [[-0.24, 0.24, -0.15, 0.15]]:
			h.wall.post(Vector3(x, y, 0.46), 0.33, 0.21, 1.25, 4, trim, Vector2(S.PAINT, 50), false)
	h.box(-6.1, 1.7, 0.3, 0.62, 2.28, 2.56, S.PAINT, trim, 63)
	h.rail(Vector2(-5.2, 0.5), Vector2(-2.6, 0.5), 0, trim, 0.8)
	if h.lod == 0:
		for i in 9:
			h.box(-6.8, -5.95, -12.4 + i * 1.3, -12.3 + i * 1.3, 2.62, 2.76, S.PAINT, trim, 63)
			h.box(5.95, 6.8, -12.4 + i * 1.3, -12.3 + i * 1.3, 2.62, 2.76, S.PAINT, trim, 63)
		for x: float in [-5.6, -2.2, 1.2]: # Knee braces under the gable.
			h.box(x - 0.05, x + 0.05, 0.8, 1.6, 2.5, 2.62, S.PAINT, trim, 63)
	h.steps(-0.5, 0.8, 1.8, 0.8, stone, S.STONE)
	h.p.chim = [Vector2(6.3, -6.0), Vector2(0, -1), 0.95, 0.42, S.STONE, true]
	h.p.r.clad[S.STONE] = Color("a3937c")
	h.lamp(0.45, 1.7, -1.98, Vector2(0, 1), 2.0, Color(1.0, 0.62, 0.28))
	h.b.lights.append([Vector3(-3.0, 2.6, -0.4), Color(1.0, 0.62, 0.28), 6.0])
	h.lawn("craftsman", 0.0)
	h.pave(-1.2, 0.2, 2.3, 8.9, 1, col("b0a898"))
	h.pave(6.8, 9.0, -14.0, 8.9, 1, col("aaa294"), 0.055)
	h.shrubs(-5.7, -2.0, 1.4, ["shrub", "shrub_flower"], 0.8, 0.8)
	h.shrubs(2.2, 5.8, -1.3, ["shrub", "shrub", "shrub_flower"], 0.8, 0.9)
	h.prop("tree_small", -7.4, 6.6, 1.3)
	h.prop("tree_tall", 4.0, -17.0, 1.1)
	h.prop("car_pickup", 7.9, 1.6, 1.0, 0, Color("5a6f7a"), 0.06)

static func _brick_columns(h: H) -> void:
	h.look(S.BRICK, "96543f", S.ASPHALT, "47474a", "f4f1e8", "1c1c1c")
	h.p.base = 0.7
	h.p.r.shutter = 1.0
	h.p.r.door_c = Color("1f2f27")
	var white := col("f4f1e8")
	var core := h.vol(h.rect(-7.5, 7.5, -10.0, 0.0), 0, 6.5, [R, L], {"pitch": 0.55, "eave": 0.4, "gable": S.BRICK})
	var wings := [h.vol(h.rect(-12.0, -7.5, -8.5, -1.5), 0, 3.0, [L], {"pitch": 0.55, "eave": 0.3, "gable": S.BRICK}), h.vol(h.rect(7.5, 12.0, -8.5, -1.5), 0, 3.0, [R], {"pitch": 0.55, "eave": 0.3, "gable": S.BRICK})]
	var fl := HousePlan.TRIM | HousePlan.SILL | HousePlan.SHUT
	for i in 5:
		var u := 1.7 + i * 2.9
		h.win(core, F, u, 4.0, 1.15, 1.75, S.HUNG, fl, WARM if i in [0, 3] else 0.0)
		if i != 2:
			h.win(core, F, u, 0.6, 1.15, 2.0, S.HUNG, fl, WARM)
		h.win(core, B, u, 4.0, 1.15, 1.6, S.HUNG, 3)
		h.win(core, B, u, 0.6, 1.15, 1.8, S.HUNG, 3)
	for w: int in wings:
		h.win(w, F, 2.25, 0.6, 1.3, 1.8, S.HUNG, fl, WARM)
	h.door(core, F, 7.5, 1.1, 2.4, S.DOOR)
	h.box(-1.3, -0.72, 0.0, 0.1, 0, 2.6, S.PAINT, white)
	h.box(0.72, 1.3, 0.0, 0.1, 0, 2.6, S.PAINT, white)
	h.box(-1.35, 1.35, 0.0, 0.16, 2.6, 2.95, S.PAINT, white)
	# Two-storey portico.
	h.box(-5.0, 5.0, 0.0, 3.0, -1.0, -0.02, S.BRICK, col("8a4d3b"))
	for i in 6:
		var x := -4.6 + i * 1.84
		h.wall.post(Vector3(x, h.p.base, 2.6), 0.27, 0.22, 6.1, 12 if h.lod == 0 else 6, white, Vector2(S.PAINT, 50), false)
		h.box(x - 0.34, x + 0.34, 2.26, 2.94, 0, 0.22, S.PAINT, white)
		h.box(x - 0.32, x + 0.32, 2.28, 2.92, 5.9, 6.1, S.PAINT, white, 63)
	h.box(-5.1, 5.1, 0.0, 3.05, 6.1, 6.75, S.PAINT, white, 63)
	h.slope(Vector3(-5.4, 6.7, 0.0), Vector3(-5.4, 6.7, 3.3), Vector3(0, 8.7, 3.3), Vector3(0, 8.7, -3.0), S.ASPHALT, col("47474a"))
	h.slope(Vector3(5.4, 6.7, 3.3), Vector3(5.4, 6.7, 0.0), Vector3(0, 8.7, -3.0), Vector3(0, 8.7, 3.3), S.ASPHALT, col("47474a"))
	h.tri(Vector3(-5.1, 6.75, 3.0), Vector3(5.1, 6.75, 3.0), Vector3(0, 8.6, 3.0), S.PAINT, white)
	h.pane(Vector2(-0.45, 3.0), Vector2(0.45, 3.0), 7.1, 0.9, S.PORTHOLE, WARM, Color("f4f1e8"))
	for s: float in [-1.0, 1.0]: # Raking cornice.
		var a := Vector3(s * 5.45, 6.62, 3.32)
		var c := Vector3(0, 8.62, 3.32)
		if s < 0.0: h.quad(a, c, c + Vector3(0, 0.25, 0), a + Vector3(0, 0.25, 0), S.PAINT, white)
		else: h.quad(c, a, a + Vector3(0, 0.25, 0), c + Vector3(0, 0.25, 0), S.PAINT, white)
	h.box(-7.6, 7.6, 0.0, 0.12, 6.05, 6.45, S.PAINT, white)
	h.steps(0, 3.0, 4.0, 0.7, col("8a4d3b"), S.BRICK)
	h.p.chim = [Vector2(-7.85, -5.0), Vector2(0, 1), 1.0, 0.4, S.BRICK, true]
	h.p.r.clad[S.BRICK] = Color("8f5140")
	h.box(7.5, 8.2, -5.7, -4.3, 2.5, 10.2, S.BRICK, col("8f5140"))
	h.box(-0.2, 0.2, 1.4, 1.8, 3.6, 4.2, S.LAMP, Color(1.0, 0.75, 0.45, 40.0 / 63.0), 63)
	h.b.lights.append([Vector3(0, 4.2, 1.6), Color(1.0, 0.75, 0.45), 9.0])
	for x: float in [-6.4, -3.0, 3.0, 6.4]:
		h.wash(x, 0.0, 6.0, 1.9)
	h.lamp(-1.75, 1.8, 0.02, Vector2(0, 1), 2.0)
	h.lamp(1.75, 1.8, 0.02, Vector2(0, 1), 2.0)
	h.lawn("brick_columns", 0.0)
	h.pave(-1.0, 1.0, 4.0, 16.4, BRICKP, col("8d5444"))
	h.pave(-14.6, -12.4, -10.0, 16.4, 1, col("aaa496"), 0.05)
	for s: float in [-1.0, 1.0]:
		h.hedge(s * 1.6, 5.0, s * 1.6, 14.5, 0.55, 0, 0.28)
		h.shrubs(minf(s * 5.4, s * 11.6), maxf(s * 5.4, s * 11.6), 0.75, ["shrub", "shrub_flower", "shrub"], 0.9, 0.9)
		h.prop("tree_tall", s * 12.4 + 0.6, 10.5 - 14.0 * float(s < 0.0), 1.2, s * 40.0)
	h.prop("tree_small", 6.4, 6.0, 1.2, 0, Color(1.0, 0.8, 0.9))
	h.prop("car_sedan", -13.5, -1.0, 1.0, 0, Color("5a1f22"), 0.06)
	h.prop("mailbox", -11.8, 15.4)

static func _a_frame(h: H) -> void:
	h.look(S.GROOVE, "7a5233", S.SHAKE, "5c4a3a", "7a2f22", "c2502c")
	h.p.base = 1.1
	var deck := col("8a6b4a")
	var W := 4.6
	var T := 8.4
	var c := col("5c4a3a")
	# The roof is the house.
	h.slope(Vector3(-W, -0.2, -10.5), Vector3(-W, -0.2, 1.3), Vector3(0, T, 1.3), Vector3(0, T, -10.5), S.SHAKE, c)
	h.slope(Vector3(W, -0.2, 1.3), Vector3(W, -0.2, -10.5), Vector3(0, T, -10.5), Vector3(0, T, 1.3), S.SHAKE, c)
	h.tri(Vector3(W - 0.25, 0, -10.0), Vector3(-W + 0.25, 0, -10.0), Vector3(0, T - 0.35, -10.0), S.GROOVE, col("7a5233"))
	# Glass front in stacked panes following the slope, with timber mullions.
	h.tri(Vector3(-W + 0.25, 0, -0.03), Vector3(W - 0.25, 0, -0.03), Vector3(0, T - 0.35, -0.03), S.GROOVE, col("7a5233"))
	for q: Array in [[0.05, 2.3, 3.0], [2.65, 1.75, 2.0], [4.65, 1.35, 1.05]]:
		h.pane(Vector2(-q[2], 0), Vector2(q[2], 0), q[0], q[1], S.SHEET, WARM, Color("5a3a24"))
	h.box(-3.6, 3.6, 0.0, 0.12, 2.38, 2.6, S.PAINT, col("5a3a24"))
	h.box(-0.07, 0.07, 0.0, 0.12, 0, 6.2, S.PAINT, col("5a3a24"))
	for s: float in [-1.0, 1.0]: # Red barge boards.
		var a := Vector3(s * W, -0.3, 1.32)
		var t := Vector3(0, T - 0.1, 1.32)
		if s < 0.0: h.quad(a, t, t + Vector3(0, 0.3, 0), a + Vector3(0, 0.3, 0), S.PAINT, col("8a3524"))
		else: h.quad(t, a, a + Vector3(0, 0.3, 0), t + Vector3(0, 0.3, 0), S.PAINT, col("8a3524"))
	h.pane(Vector2(3.05, 0.04), Vector2(3.95, 0.04), 0, 2.1, S.DOOR, WARM, Color("c2502c"))
	h.box(-5.6, 5.6, -10.6, 3.6, -0.22, -0.02, S.GROOVE, deck, 63)
	h.pave(-5.5, 5.5, 0.1, 3.5, DECK, col("8a6b4a"), h.p.base + 0.0)
	for x: float in [-5.2, -1.8, 1.8, 5.2]:
		for z: float in [3.2, -4.0, -10.2]:
			h.box(x - 0.09, x + 0.09, z - 0.09, z + 0.09, -2.2, -0.2, S.PAINT, col("5a4632"), 15)
	h.rail(Vector2(-5.5, 3.5), Vector2(1.6, 3.5), 0, col("6b4a30"))
	h.rail(Vector2(3.4, 3.5), Vector2(5.5, 3.5), 0, col("6b4a30"))
	h.rail(Vector2(-5.5, 0.1), Vector2(-5.5, 3.5), 0, col("6b4a30"))
	h.rail(Vector2(5.5, 3.5), Vector2(5.5, 0.1), 0, col("6b4a30"))
	h.steps(2.5, 3.6, 1.7, 1.1, deck, S.GROOVE)
	h.box(1.0, 2.1, -6.2, -5.2, 3.0, 9.6, S.STONE, col("8f877a"))
	h.lamp(4.15, 1.8, 0.04, Vector2(0, 1), 1.6, Color(1.0, 0.6, 0.26))
	h.b.lights.append([Vector3(0, 3.0, 2.2), Color(1.0, 0.62, 0.3), 9.0])
	h.lawn("a_frame", 0.2)
	h.pave(1.6, 3.4, 5.2, 10.4, DG, col("8f8474"))
	h.pave(4.6, 8.0, 4.4, 10.4, DG, col("8f8474"))
	for q: Array in [[-7.6, 5.0, 1.0], [-7.4, -4.0, 1.25], [7.6, -6.0, 1.15], [7.8, 1.0, 0.9], [-3.0, -15.0, 1.3], [4.0, -16.0, 1.1]]:
		h.prop("pine", q[0], q[1], q[2], q[0] * 40.0)
	h.shrubs(-5.0, 0.4, 4.4, ["shrub"], 1.2, 0.9)
	h.prop("lounger", -3.4, 2.0, 1.0, 180, Color.WHITE, 1.12)
	h.prop("car_wagon", 6.3, 7.4, 1.0, 180, Color("3f5a4c"), 0.06)

static func _ridge_lodge(h: H) -> void:
	h.look(S.LAP, "74543a", S.SEAM, "3f5148", "b98d5a", "7a2f22")
	h.p.base = 0.7
	var stone := col("8f887b")
	var log_c := col("a47a4c")
	var body := h.vol(h.rect(-11.0, 7.0, -10.0, -1.5), 0, 3.1, [L, R], {"pitch": 0.62, "eave": 0.9, "gable": S.BATTEN})
	var great := h.vol(h.rect(-3.6, 3.6, -9.0, 1.6), 0, 4.5, [F, B], {"pitch": 0.8, "eave": 1.0, "wall": S.STONE, "col": stone, "gable": S.BATTEN, "gable_c": col("74543a")})
	var gar := h.vol(h.rect(7.0, 11.5, -9.0, -0.5), 0, 2.9, [F], {"pitch": 0.62, "eave": 0.7, "gable": S.BATTEN})
	h.garage(gar, F, 2.25, 3.0, S.GARAGE_WOOD, Color("7a4f30"))
	h.win(great, F, 3.6, 0.1, 5.6, 2.6, S.SHEET, 1, WARM, Color("7a4f30"))
	h.win(great, F, 3.6, 3.0, 5.2, 1.5, S.SHEET, 1, WARM, Color("7a4f30"))
	h.win(great, F, 3.6, 4.75, 2.6, 1.2, S.SHEET, 1, WARM, Color("7a4f30"))
	h.win(body, F, 1.8, 0.8, 1.2, 1.5, S.HUNG, 3, WARM)
	h.win(body, F, 4.0, 0.8, 1.2, 1.5, S.HUNG, 3)
	h.door(body, F, 15.4, 1.1, 2.2, S.DOOR)
	h.win(body, B, 5.0, 0.05, 2.4, 2.1, S.PATIO, 1, WARM)
	# Log truss on the great gable, porch along the left.
	for s: float in [-1.0, 1.0]:
		h.post(s * 3.9, 2.5, -1.4, 4.9, 0.17, log_c)
	h.box(-4.5, 4.5, 2.35, 2.65, 3.45, 3.75, S.GROOVE, log_c, 63)
	h.box(-0.13, 0.13, 2.37, 2.63, 3.7, 6.7, S.GROOVE, log_c, 63)
	h.slope(Vector3(-11.4, 2.35, 1.0), Vector3(-3.6, 2.35, 1.0), Vector3(-3.6, 3.05, -1.6), Vector3(-11.4, 3.05, -1.6), S.SEAM, col("3f5148"))
	h.slope(Vector3(3.6, 2.35, 0.8), Vector3(7.0, 2.35, 0.8), Vector3(7.0, 3.05, -1.6), Vector3(3.6, 3.05, -1.6), S.SEAM, col("3f5148"))
	h.box(-11.0, 7.0, -1.5, 0.7, -1.4, -0.02, S.STONE, stone)
	for x: float in [-10.7, -7.2, 6.6]:
		h.post(x, 0.5, -0.1, 2.45, 0.12, log_c)
	h.box(-11.2, -3.6, 0.4, 0.62, 2.15, 2.34, S.GROOVE, log_c, 63)
	h.rail(Vector2(-10.7, 0.5), Vector2(-3.7, 0.5), 0, log_c, 0.85)
	h.steps(4.9, 0.7, 2.0, 0.7, stone, S.STONE)
	h.p.chim = [Vector2(-11.35, -5.8), Vector2(0, 1), 1.25, 0.5, S.STONE, true]
	h.p.r.clad[S.STONE] = Color("8f887b")
	h.lamp(5.3, 1.8, -1.48, Vector2(0, 1), 1.8, Color(1.0, 0.6, 0.26))
	h.lamp(-8.2, 1.8, -1.48, Vector2(0, 1), 1.8, Color(1.0, 0.6, 0.26))
	h.b.lights.append([Vector3(0, 2.6, 3.0), Color(1.0, 0.62, 0.3), 9.0])
	h.lawn("ridge_lodge", 0.25)
	h.pave(7.4, 11.2, -0.5, 13.4, DG, col("8f8474"), 0.05)
	h.pave(4.0, 5.8, 2.0, 13.0, FLAGS, col("8f887b"))
	for q: Array in [[-13.6, 9.0, 1.2], [-13.4, 1.0, 0.95], [13.4, -4.0, 1.3], [-13.0, -8.0, 1.3], [0.0, -17.0, 1.3], [8.0, -18.0, 1.1], [13.2, 6.0, 1.0]]:
		h.prop("pine", q[0], q[1], q[2], q[0] * 33.0)
	h.prop("tree_round", 12.8, 10.0, 0.9)
	h.shrubs(-10.4, -4.4, 1.5, ["shrub", "shrub_flower"], 1.0, 0.9)
	h.prop("car_pickup", 9.3, 4.2, 1.0, 180, Color("8c1f1c"), 0.06)

static func _butterfly(h: H) -> void:
	h.look(S.STUCCO, "efe6d3", S.GRAVEL, "dcd5c7", "4a3326", "1f8f94")
	h.p.r.casing = false
	var cream := col("efe6d3")
	var stone := col("b39a78")
	var white := col("f7f2e6")
	# Two low wings under one roof folded up like a wing, high over the living room.
	var XV := -1.8 # The valley.
	h.box(-9.2, 0.0, -9.6, -0.6, -0.4, 2.55, S.STUCCO, cream, 15)
	h.pane(Vector2(0.0, -0.6), Vector2(8.6, -0.6), 0.02, 2.5, S.SHEET, WARM, Color("4a3326"))
	h.pane(Vector2(8.6, -0.6), Vector2(8.6, -6.5), 0.02, 2.5, S.SHEET, WARM, Color("4a3326"))
	h.box(0.0, 8.6, -9.6, -9.4, -0.4, 2.55, S.STUCCO, cream, 3)
	h.box(8.3, 9.0, -9.6, -6.4, -0.4, 4.0, S.STONE, stone)
	h.plate(Vector3(XV, 2.55, 1.2), Vector3(10.4, 4.35, 1.2), Vector3(10.4, 4.35, -10.8), Vector3(XV, 2.55, -10.8), 0.24, S.GRAVEL, col("dcd5c7"), white)
	h.plate(Vector3(-10.6, 3.85, 1.2), Vector3(XV, 2.55, 1.2), Vector3(XV, 2.55, -10.8), Vector3(-10.6, 3.85, -10.8), 0.24, S.GRAVEL, col("dcd5c7"), white)
	# Clerestories fill the wedge between wall and roof.
	h.tri(Vector3(0.0, 2.52, -0.58), Vector3(8.6, 2.52, -0.58), Vector3(8.6, 3.85, -0.58), S.PAINT, col("4a3326"))
	h.pane(Vector2(3.2, -0.55), Vector2(8.5, -0.55), 2.62, 0.42, S.SHEET, WARM, Color("4a3326"))
	h.pane(Vector2(5.8, -0.54), Vector2(8.5, -0.54), 3.04, 0.36, S.SHEET, WARM, Color("4a3326"))
	h.tri(Vector3(-9.2, 2.52, -0.6), Vector3(XV, 2.33, -0.6), Vector3(-9.2, 3.42, -0.6), S.STUCCO, cream)
	h.tri(Vector3(8.6, 2.52, -9.6), Vector3(0, 2.52, -9.6), Vector3(8.6, 3.85, -9.6), S.STUCCO, cream)
	h.quad(Vector3(8.6, 2.52, -0.6), Vector3(8.6, 2.52, -9.6), Vector3(8.6, 3.88, -9.6), Vector3(8.6, 3.88, -0.6), S.STUCCO, cream)
	h.quad(Vector3(-9.2, 2.52, -9.6), Vector3(-9.2, 2.52, -0.6), Vector3(-9.2, 3.42, -0.6), Vector3(-9.2, 3.42, -9.6), S.STUCCO, cream)
	for i in 5: # Beams run through the glass.
		var x := 0.3 + i * 2.3
		h.box(x - 0.06, x + 0.06, -0.6, 1.1, 2.55 + (x - XV) * 0.1475 - 0.42, 2.55 + (x - XV) * 0.1475 - 0.22, S.PAINT, col("4a3326"), 63)
	# Turquoise door behind a breeze-block screen.
	h.pane(Vector2(-1.5, -0.56), Vector2(-0.3, -0.56), 0, 2.25, S.DOOR_FLUSH, WARM, Color("1f8f94"))
	h.box(-4.9, -2.1, 0.9, 1.1, -0.3, 2.35, S.BREEZE, col("f5f0e4"))
	h.b.lights.append([Vector3(-3.4, 1.4, 0.2), Color(1.0, 0.72, 0.4), 5.0])
	h.wash(-3.5, 1.1, 2.3, 2.6)
	h.p.garage = {"p": Vector2(-6.9, -0.6), "w": 4.4, "n": Vector2(0, 1), "side": -1.0}
	h.pane(Vector2(-9.0, -0.56), Vector2(-5.0, -0.56), -0.15, 2.3, S.GARAGE_WOOD, 0.3, Color("6b4a32"))
	h.lawn("butterfly", 1.0)
	h.pave(-12.0, 12.0, 1.2, 9.0, DG, col("cbb490"), 0.045)
	h.pave(-9.3, -4.7, -0.6, 9.4, 1, col("d2cabb"), 0.06, 4.6)
	for i in 5:
		h.pave(-1.9, 0.1, 1.6 + i * 1.5, 2.85 + i * 1.5, 1, col("ddd6c8"), 0.08)
	h.pool(PackedVector2Array([Vector2(2.0, -12.5), Vector2(9.0, -12.5), Vector2(9.0, -17.0), Vector2(2.0, -17.0)]))
	h.lamp(-0.1, 1.9, -0.56)
	for q: Array in [[2.0, 3.6, 1.2], [3.4, 5.6, 0.9], [5.8, 3.0, 1.3], [7.4, 6.2, 1.0], [9.4, 3.4, 1.1], [-3.4, 4.2, 1.0]]:
		h.prop("agave", q[0], q[1], q[2], q[0] * 50.0)
	h.prop("palm_tall", 6.4, 5.0, 0.7)
	h.prop("palm_tall", 7.6, 4.3, 0.9)
	h.prop("palm_tall", -10.8, 3.0, 0.8)
	h.prop("car_wagon", -7.0, 4.0, 1.0, 180, Color("5aa0a0"), 0.07)

static func _folded_plate(h: H) -> void:
	h.look(S.STUCCO, "f7f2e6", S.GRAVEL, "f3eee2", "ffffff", "ee7b5b")
	h.p.r.casing = false
	h.p.base = 0.4
	var white := col("fbf8f0")
	var coral := col("ee8f72")
	var aqua := col("8fd0c8")
	h.box(-8.0, 8.0, -9.4, -0.4, -0.6, 2.6, S.STUCCO, col("f7f2e6"), 15)
	# Six folds across the front.
	var n := 6
	var w := 17.6 / n
	for i in n:
		var x := -8.8 + i * w
		var lo := 2.62
		var hi := 3.75
		h.slope(Vector3(x, lo, -10.0), Vector3(x, lo, 1.4), Vector3(x + w * 0.5, hi, 1.4), Vector3(x + w * 0.5, hi, -10.0), S.GRAVEL, col("f3eee2"))
		h.slope(Vector3(x + w, lo, 1.4), Vector3(x + w, lo, -10.0), Vector3(x + w * 0.5, hi, -10.0), Vector3(x + w * 0.5, hi, 1.4), S.GRAVEL, col("f3eee2"))
		var a := Vector3(x, lo, 1.4)
		var t := Vector3(x + w * 0.5, hi, 1.4)
		var e := Vector3(x + w, lo, 1.4)
		var d := Vector3(0, -0.2, 0)
		h.quad(a + d, t + d, t, a, S.PAINT, white)
		h.quad(t + d, e + d, e, t, S.PAINT, white)
		h.tri(Vector3(x + 0.1, 2.58, -0.38), Vector3(x + w - 0.1, 2.58, -0.38), Vector3(x + w * 0.5, hi - 0.12, -0.38), S.PAINT, aqua if i % 2 else coral)
		h.b.s[HouseBatch.OPENING].tri(Vector3(x + 0.45, h.p.base + 2.62, -0.35), Vector3(x + w - 0.45, h.p.base + 2.62, -0.35), Vector3(x + w * 0.5, h.p.base + hi - 0.34, -0.35), Vector3(0, 0, 1), Color(0.95, 0.95, 0.92, 1.0), Vector2(0.3, 0.2), Vector2(w - 1.2, 0.2), Vector2((w - 0.9) * 0.5, 0.95), Vector2(S.SHEET * 64.0 + w - 0.9, h.p.hs * 32.0 + 1.2))
		if i > 0:
			h.box(x - 0.05, x + 0.05, 1.05, 1.15, -0.4, 2.5, S.PAINT, white, 15)
	h.pane(Vector2(-7.4, -0.36), Vector2(-3.2, -0.36), 0.7, 1.6, S.JALOUSIE, WARM, Color("e8e6de"))
	h.pane(Vector2(-1.0, -0.36), Vector2(0.4, -0.36), 0, 2.3, S.DOOR_FLUSH, WARM, Color("ee7b5b"))
	h.box(0.9, 3.1, -0.4, -0.22, -0.2, 2.5, S.BREEZE, white)
	h.pane(Vector2(3.5, -0.36), Vector2(7.7, -0.36), -0.3, 2.4, S.GARAGE, 0.3, Color("8fd0c8"))
	h.pane(Vector2(-8.02, -6.0), Vector2(-8.02, -3.0), 0.9, 1.3, S.JALOUSIE, WARM, Color("e8e6de"))
	h.pane(Vector2(6.0, -9.42), Vector2(-5.0, -9.42), 0.05, 2.4, S.SHEET, WARM, Color("e8e6de"))
	h.box(-3.0, 3.2, -0.4, 1.3, -0.7, -0.02, S.TERRAZZO, col("eadfd0"))
	h.steps(-0.3, 1.3, 2.4, 0.4, col("eadfd0"), S.TERRAZZO)
	h.lawn("folded_plate", 0.0)
	h.pave(3.2, 8.0, -0.4, 8.4, 1, col("d8d0c0"), 0.06, 4.8)
	h.pave(-1.4, 0.8, 1.9, 8.0, 1, col("f0c6b6"))
	h.lamp(0.65, 1.8, -0.36)
	h.wash(2.0, -0.2, 2.5, 2.2, Vector2(0, 1), Color(0.4, 0.9, 1.0))
	h.wash(-5.3, -0.4, 2.5, 5.0, Vector2(0, 1), Color(1.0, 0.62, 0.42))
	h.shrubs(-7.4, -3.4, 0.6, ["palm_short", "shrub_flower"], 1.0, 0.9)
	h.prop("palm_coco", -5.6, 4.4, 1.05, 40)
	h.prop("palm_coco", -7.8, 2.6, 0.85, 200)
	h.prop("palm_coco", 9.4, 3.0, 1.0, 120)
	h.prop("car_wagon", 5.6, 3.8, 1.0, 180, Color("e9c46a"), 0.07)
	h.prop("mailbox", 2.6, 7.4)

static func _cedar_angles(h: H) -> void:
	h.look(S.GROOVE, "a07a56", S.ASPHALT, "6a5a4c", "8a6a4a", "2c8a8a")
	h.p.r.casing = false
	var cedar := col("a07a56")
	# Two sheds leaning past each other, a skylight, a diagonal of glass.
	h.vol(h.rect(-2.0, 4.2, -10.5, 0.0), 0, 4.6, [], {"flat": true, "eave": 0.0, "hidden": true})
	h.vol(h.rect(-8.0, -2.0, -9.0, -1.8), 0, 2.7, [], {"flat": true, "eave": 0.0, "hidden": true})
	var gar := h.vol(h.rect(4.2, 9.4, -8.6, 1.2), 0, 2.8, [], {"flat": true, "eave": 0.0, "hidden": true})
	var rc := col("6a5a4c")
	var edge := col("7a5c40")
	# Tall shed: high to the left.
	h.quad(Vector3(-2.0, 4.6, 0.0), Vector3(4.2, 4.6, 0.0), Vector3(4.2, 4.65, 0.0), Vector3(-2.0, 7.9, 0.0), S.GROOVE, cedar)
	h.quad(Vector3(4.2, 4.6, -10.5), Vector3(-2.0, 4.6, -10.5), Vector3(-2.0, 7.9, -10.5), Vector3(4.2, 4.65, -10.5), S.GROOVE, cedar)
	h.quad(Vector3(-2.0, 4.6, -10.5), Vector3(-2.0, 4.6, 0.0), Vector3(-2.0, 7.9, 0.0), Vector3(-2.0, 7.9, -10.5), S.GROOVE, cedar)
	h.plate(Vector3(4.6, 4.5, 0.4), Vector3(4.6, 4.5, -10.9), Vector3(-2.35, 8.15, -10.9), Vector3(-2.35, 8.15, 0.4), 0.22, S.ASPHALT, rc, edge)
	# Low shed leaning the other way.
	h.tri(Vector3(-8.0, 2.7, -1.8), Vector3(-2.0, 2.7, -1.8), Vector3(-2.0, 5.3, -1.8), S.GROOVE, cedar)
	h.tri(Vector3(-2.0, 2.7, -9.0), Vector3(-8.0, 2.7, -9.0), Vector3(-2.0, 5.3, -9.0), S.GROOVE, cedar)
	h.plate(Vector3(-8.4, 2.62, -9.4), Vector3(-8.4, 2.62, -1.4), Vector3(-2.0, 5.42, -1.4), Vector3(-2.0, 5.42, -9.4), 0.22, S.ASPHALT, rc, edge)
	h.plate(Vector3(9.8, 2.75, 1.6), Vector3(9.8, 2.75, -9.0), Vector3(4.2, 4.5, -9.0), Vector3(4.2, 4.5, 1.6), 0.22, S.ASPHALT, rc, edge)
	h.tri(Vector3(4.2, 2.8, 1.2), Vector3(9.4, 2.8, 1.2), Vector3(4.2, 4.35, 1.2), S.GROOVE, cedar)
	h.tri(Vector3(9.4, 2.8, -8.6), Vector3(4.2, 2.8, -8.6), Vector3(4.2, 4.35, -8.6), S.GROOVE, cedar)
	h.quad(Vector3(4.2, 2.8, 0.0), Vector3(4.2, 2.8, 1.2), Vector3(4.2, 4.35, 1.2), Vector3(4.2, 4.35, 0.0), S.GROOVE, cedar)
	h.garage(gar, F, 2.6, 4.6, S.GARAGE_WOOD, Color("7a5c40"))
	# Stepped glazing up the tall front.
	for i in 3:
		h.pane(Vector2(-1.6 + i * 1.35, 0), Vector2(-0.4 + i * 1.35, 0), 2.85, 3.7 - i * 0.75, S.SHEET, WARM, Color("4a382a"))
	h.pane(Vector2(-7.4, -1.8), Vector2(-2.8, -1.8), 0.4, 2.0, S.SHEET, WARM, Color("4a382a"))
	h.pane(Vector2(-3.7, -1.79), Vector2(-2.5, -1.79), 2.9, 1.0, S.SHEET, WARM, Color("4a382a"))
	h.pane(Vector2(0.2, 0.0), Vector2(1.3, 0.0), 0, 2.3, S.DOOR_FLUSH, WARM, Color("2c8a8a"))
	h.pane(Vector2(1.5, 0.0), Vector2(2.3, 0.0), 0.1, 2.2, S.GLASSBLOCK, WARM)
	h.pane(Vector2(2.0, -10.5), Vector2(-1.0, -10.5), 0.05, 2.4, S.PATIO, WARM, Color("4a382a"))
	h.box(-0.3, 2.7, 0.0, 1.3, 2.5, 2.66, S.PAINT, edge, 63)
	h.box(2.5, 2.62, 1.05, 1.17, -0.2, 2.5, S.PAINT, edge, 15)
	h.box(-0.2, 0.9, -7.4, -6.3, 5.0, 9.0, S.GROOVE, cedar)
	h.lamp(-0.15, 1.9, 0.0)
	h.wash(-1.7, 0.0, 6.0, 1.5)
	h.wash(3.6, 0.0, 4.2, 1.3)
	h.lawn("cedar_angles", 0.1)
	h.pave(4.3, 9.3, 1.2, 9.4, 1, col("b6aea0"), 0.06, 5.0)
	h.pave(0.0, 1.5, 0.2, 5.4, BRICKP, col("8d5b4a"))
	h.pave(1.5, 4.4, 4.2, 5.4, BRICKP, col("8d5b4a"))
	h.shrubs(-7.6, -2.6, -1.0, ["shrub", "agave", "shrub"], 0.95, 0.9)
	h.prop("tree_small", -4.8, 3.2, 1.3)
	h.prop("tree_tall", -8.8, 4.8, 1.0)
	h.prop("palm_tall", 10.4, -4.0, 0.8)
	h.prop("car_sedan", 6.8, 5.0, 1.0, 180, Color("7d93a6"), 0.07)

static func _queen_anne(h: H) -> void:
	h.look(S.LAP, "9fb0a8", S.ASPHALT, "55504f", "f3ecd9", "8a2f2a")
	h.p.base = 0.9
	var rose := col("b5675c")
	var white := col("f3ecd9")
	var body := col("9fb0a8")
	var main := h.vol(h.rect(-3.6, 5.6, -12.0, -1.5), 0, 6.1, [B], {"pitch": 0.95, "eave": 0.45, "gable": S.SHINGLE_W, "gable_c": rose})
	var bay := h.vol(h.rect(0.6, 5.0, -4.0, 0.2), 0, 6.1, [F], {"pitch": 1.0, "eave": 0.45, "gable": S.SHINGLE_W, "gable_c": rose})
	var fl := HousePlan.TRIM | HousePlan.SILL
	h.win(bay, F, 1.3, 0.6, 0.95, 1.9, S.HUNG, fl, WARM)
	h.win(bay, F, 3.1, 0.6, 0.95, 1.9, S.HUNG, fl, WARM)
	h.win(bay, F, 2.2, 3.8, 1.6, 1.6, S.HUNG, fl, WARM)
	h.win(bay, F, 2.2, 6.7, 0.9, 1.0, S.ARCHED, 1, WARM)
	for u: float in [3.0, 6.5]:
		for y: float in [0.6, 3.8]:
			h.win(main, R, u, y, 0.95, 1.7, S.HUNG, fl)
			h.win(main, L, u, y, 0.95, 1.7, S.HUNG, fl, WARM if y > 3.0 and u < 4.0 else 0.0)
	h.door(main, F, 2.4, 1.1, 2.3, S.DOOR)
	# Corner turret with a witch's hat.
	h.curve(-3.7, -2.0, 1.95, 270, -60, 0.0, 3.0, S.LAP, body)
	h.curve(-3.7, -2.0, 1.97, 270, -60, 3.0, 3.75, S.SHINGLE_W, rose)
	h.curve(-3.7, -2.0, 1.95, 270, -60, 3.75, 6.6, S.LAP, body)
	h.curve(-3.7, -2.0, 1.95, 270, -60, -1.2, 0.0, S.BRICK, col("8a5443"))
	for i in 4:
		var a := deg_to_rad(205.0 - i * 45.0)
		var e := deg_to_rad(177.0 - i * 45.0)
		for y: float in [0.6, 4.1]:
			h.pane(Vector2(-3.7 + cos(a) * 1.97, -2.0 + sin(a) * 1.97), Vector2(-3.7 + cos(e) * 1.97, -2.0 + sin(e) * 1.97), y, 1.75, S.HUNG, WARM if (i + int(y)) % 3 else 0.2, Color("f3ecd9"))
	h.curve(-3.7, -2.0, 2.2, 360, 0, 6.5, 6.72, S.PAINT, white)
	h.disc(-3.7, -2.0, 2.2, 6.5, S.PAINT, white, false)
	h.cone(-3.7, -2.0, 2.35, 6.7, 4.0, S.ASPHALT, col("55504f"))
	h.box(-3.73, -3.67, -2.03, -1.97, 10.6, 11.4, S.PAINT, col("2a2520"))
	# Porch wrapping the turret.
	h.box(-7.0, 1.0, -1.6, 2.2, -1.2, -0.02, S.LAP, white)
	h.box(-7.0, -5.0, -6.0, -1.6, -1.2, -0.02, S.LAP, white)
	h.slope(Vector3(-7.4, 2.75, 2.6), Vector3(1.2, 2.75, 2.6), Vector3(1.2, 3.45, -0.2), Vector3(-5.2, 3.45, -0.2), S.ASPHALT, col("55504f"))
	h.slope(Vector3(-7.4, 2.75, -6.2), Vector3(-7.4, 2.75, 2.6), Vector3(-5.2, 3.45, -0.2), Vector3(-5.2, 3.45, -6.2), S.ASPHALT, col("55504f"))
	h.box(-7.3, 1.1, 2.3, 2.5, 2.45, 2.76, S.PAINT, white, 63)
	h.box(-7.3, -7.1, -6.1, 2.5, 2.45, 2.76, S.PAINT, white, 63)
	for q: Vector2 in [Vector2(-6.9, 2.0), Vector2(-4.8, 2.0), Vector2(-2.7, 2.0), Vector2(-0.7, 2.0), Vector2(0.85, 2.0), Vector2(-6.9, -1.0), Vector2(-6.9, -3.6), Vector2(-6.9, -5.8)]:
		h.post(q.x, q.y, 0.0, 2.5, 0.085, white, 8)
	h.rail(Vector2(-6.9, 2.05), Vector2(-2.7, 2.05), 0, white, 0.85)
	h.rail(Vector2(-6.95, -5.8), Vector2(-6.95, 2.0), 0, white, 0.85)
	h.steps(-1.7, 2.2, 1.9, 0.9, white, S.PAINT)
	h.p.chim = [Vector2(2.6, -7.5), Vector2(1, 0), 0.8, 0.4, S.BRICK, false]
	h.lamp(-0.4, 1.8, -1.48, Vector2(0, 1), 1.9, Color(1.0, 0.68, 0.36))
	h.b.lights.append([Vector3(-4.6, 2.9, 1.0), Color(1.0, 0.68, 0.36), 6.0])
	h.lawn("queen_anne", 0.0)
	h.pave(-2.5, -0.9, 3.9, 8.9, BRICKP, col("8d5444"))
	h.pave(6.8, 9.2, -12.0, 8.9, DG, col("a39a88"), 0.05)
	h.shrubs(-6.8, -3.0, 2.9, ["shrub", "shrub_flower"], 0.85, 0.85)
	h.shrubs(1.4, 5.2, 0.9, ["shrub_flower", "shrub"], 0.85, 0.85)
	h.prop("tree_tall", -6.6, -16.0, 1.15)
	h.prop("tree_round", 4.6, 5.2, 1.1)
	h.prop("car_wagon", 8.0, 1.0, 1.0, 0, Color("5a4632"), 0.06)
	for x: float in [-9.4, -7.8, -6.2, -4.6]:
		if h.lod == 0: h.rail(Vector2(x, 8.2), Vector2(x + 1.5, 8.2), -0.9, white, 0.8)

static func _pilotis(h: H) -> void:
	h.look(S.CONCRETE, "dcd8ce", S.GRAVEL, "c4bfb2", "f2efe8", "9a6a3e")
	h.p.r.casing = false
	h.p.base = 0.15
	var con := col("dcd8ce")
	var teak := col("9a6a3e")
	var main := h.vol(h.rect(-8.5, 8.5, -11.0, 0.0), 3.3, 6.6, [], {"flat": true, "eave": 0.0, "parapet": 0.5})
	h.vol(h.rect(-1.0, 7.5, -10.5, -4.0), 0, 3.3, [], {"flat": true, "eave": 0.0, "wall": S.GROOVE, "col": teak, "hidden": true})
	h.win(main, F, 6.3, 3.4, 11.0, 2.9, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(main, F, 14.6, 3.9, 2.8, 0.7, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(main, L, 5.0, 3.4, 8.0, 2.9, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(main, B, 8.0, 3.4, 14.0, 2.9, S.SHEET, 0, WARM, Color("d8d8d4"))
	h.win(1, F, 1.6, 0, 1.3, 2.6, S.DOOR_FLUSH, 0, WARM, Color("9a6a3e"))
	h.win(1, F, 4.0, 0.05, 2.4, 2.8, S.SHEET, 0, WARM, Color("d8d8d4"))
	# Sun-breaker fins and a balcony slab.
	h.box(-8.9, 3.6, 0.0, 1.5, 3.05, 3.28, S.CONCRETE, con, 63)
	h.box(-8.9, 3.6, 0.0, 1.5, 6.35, 6.6, S.CONCRETE, con, 63)
	for i in 8:
		var x := -8.7 + i * 1.72
		h.box(x - 0.05, x + 0.05, 1.0, 1.45, 3.28, 6.35, S.CONCRETE, con, 15)
	h.rail(Vector2(-8.8, 1.42), Vector2(3.5, 1.42), 3.28, col("f2efe8"), 0.9)
	for x: float in [-7.6, -4.4]:
		for z: float in [-0.8, -5.4, -10.0]:
			h.post(x, z, -0.4, 3.75, 0.2, con, 12)
	h.post(7.9, -0.8, -0.4, 3.75, 0.2, con, 12)
	# The lit stair.
	for i in 11:
		h.box(-3.4, -1.6, -2.0 - i * 0.3, -1.68 - i * 0.3, 0.18 + i * 0.28, 0.26 + i * 0.28, S.PAINT, col("f2efe8"), 63)
	h.neon(-3.4, -1.6, -1.66, 0.1, Color(1.0, 0.7, 0.4))
	h.b.lights.append([Vector3(-2.5, 2.4, -2.2), Color(1.0, 0.76, 0.5), 8.0])
	h.b.lights.append([Vector3(4.5, 2.6, -2.0), Color(1.0, 0.76, 0.5), 8.0])
	h.lawn("pilotis", 0.0)
	h.pave(-8.4, 8.4, -11.0, 0.6, 1, col("c9c3b5"), 0.05)
	h.pave(-8.2, -3.8, 0.6, 10.4, 1, col("c9c3b5"), 0.06, 4.4)
	for i in 6:
		h.pave(-0.6, 2.0, 1.0 + i * 1.5, 2.2 + i * 1.5, 1, col("d8d2c4"), 0.08)
	h.pool(PackedVector2Array([Vector2(3.6, 6.4), Vector2(9.6, 6.4), Vector2(9.6, 1.8), Vector2(3.6, 1.8)]))
	h.wash(3.0, -4.0, 3.0, 7.5)
	h.shrubs(2.8, 10.4, 8.0, ["palm_short", "shrub_flower", "agave"], 1.1, 1.0)
	h.prop("palm_coco", 10.6, 4.4, 1.2, 20)
	h.prop("palm_coco", 2.4, 7.4, 1.0, 220)
	h.prop("palm_coco", -10.2, 4.0, 1.15, 120)
	h.prop("palm_coco", -9.8, -6.0, 0.9, 300)
	h.prop("car_coupe", -6.0, -3.6, 1.0, 180, Color("e9e6df"), 0.06)
	h.prop("car_sedan", -6.0, 4.4, 1.0, 180, Color("24344f"), 0.07)
