extends RefCounted
## Sydney Opera House on Bennelong Point — Jørn Utzon's gleaming spherical-ribbed ceramic shells
## perched on a monumental stepped warm Hawkesbury sandstone podium, softly uplighted in warm ivory-gold.
## Model frame: -Z points NNW out into Sydney Harbour (heading ~348°), +Z points SSE toward Macquarie St / Forecourt.
const M := preload("res://src/landmarks/sydney/sydney_mesh.gd")

const SHELL_IVORY := Color(0.95, 0.92, 0.86)     # Glazed cream-white & matte Swedish ceramic tiles
const SHELL_RIB := Color(0.82, 0.77, 0.69)       # Warm precast concrete vault ribs & interior soffit
const GLASS_BRONZE := Color(0.24, 0.18, 0.12)    # Laminated topaz-bronze curtain glass walls in shell mouths
const SANDSTONE := Color(0.80, 0.69, 0.53)       # Warm Hawkesbury honey-sandstone podium & grand steps
const PODIUM_DARK := Color(0.42, 0.36, 0.30)     # Shadowed harbourside undercroft & bronze mullions
const WARM_GLOW := Color(1.0, 0.78, 0.44)        # Warm concert-foyer interior glow & uplights

## Builds one iconic solid ribbed spherical sail shell (double-curved Utzon vault).
## cx, cz: springing heel on podium; y0: podium deck height; w: half-width; len_z: projection along local Z;
## h: peak height above y0; dir_z: +1 opens toward +Z (south/forecourt), -1 opens toward -Z (north/harbour).
static func _shell(m: M, cx: float, cz: float, y0: float, w: float, len_z: float, h: float, dir_z: float, seg_u := 14, seg_v := 12) -> void:
	if m.lod == 1:
		seg_u = 9; seg_v = 8
	elif m.lod == 2:
		seg_u = 6; seg_v = 5

	var st_shell := m.style("opera_shell")
	var st_rib := m.style("opera_rib")
	var st_glass := m.style("opera_glass")

	# Parametric closed spherical-sail surface:
	#   u in [0, 1]: from back springing heel grounded solidly on podium (u=0) up & forward to soaring pointed lip (u=1)
	#   v in [-1, 1]: across the pointed gothic-spherical vault from west foot (-1) over sharp ridge crest (0) to east foot (+1)
	var grid := []
	for iu in seg_u + 1:
		var u := float(iu) / seg_u
		var row := PackedVector3Array()
		# Keel spine rises smoothly from podium (y0 - 0.5) at u=0 up to crisp soaring prow (y0 + h) at u=1
		var ridge_y := (y0 - 0.5) + (h + 0.5) * pow(sin(u * PI * 0.5), 0.72)
		# Forward sweep from heel (cz) to proud projecting mouth prow (cz + dir_z * len_z)
		var ridge_z := cz + dir_z * len_z * (u * 1.15 - 0.15 * u * u)
		# Full spherical sail width billowing broadly near u = 0.65..1.0 so nested sails interlock seamlessly!
		var half_w := w * pow(sin(clampf(u * 0.78 + 0.14, 0.0, 1.0) * PI * 0.58), 0.68)
		# Mouth lip curves gently backward from the forward-leaning prow toward the podium feet
		var foot_pull := dir_z * len_z * 0.34 * pow(u, 1.25)
		for iv in seg_v + 1:
			var v := -1.0 + 2.0 * float(iv) / seg_v
			var av := absf(v)
			# Pointed Utzon arch profile: sharp proud keel at v=0, curving down to podium at |v|=1
			var arch_y := lerpf(ridge_y, y0 - 0.6, pow(av, 1.48))
			var arch_x := cx + signf(v) * half_w * pow(av, 0.80) * (1.0 + 0.16 * sin(av * PI))
			var arch_z := ridge_z - foot_pull * pow(av, 1.35)
			row.append(Vector3(arch_x, arch_y, arch_z))
		grid.append(row)

	# 1. Exterior glazed cream-ivory ceramic shell (smooth normals + sculpted gradient dusk uplight!)
	m.tint = SHELL_IVORY
	var col := Color(m.tint.r, m.tint.g, m.tint.b, m.seed)
	for iu in seg_u:
		var u0 := float(iu) / seg_u
		var u1 := float(iu + 1) / seg_u
		# Rich sculptural gradient: stronger warm uplight near the podium base, softer ivory sheen near the crest!
		var f0 := lerpf(0.86, 0.42, u0)
		var f1 := lerpf(0.86, 0.42, u1)
		for iv in seg_v:
			var a: Vector3 = grid[iu][iv]
			var b: Vector3 = grid[iu][iv + 1]
			var c: Vector3 = grid[iu + 1][iv + 1]
			var d: Vector3 = grid[iu + 1][iv]
			var n := (b - a).cross(d - a)
			if n.length_squared() < 1e-8:
				n = (c - b).cross(d - b)
			if n.length_squared() < 1e-8:
				continue
			n = n.normalized()
			var ctr := (a + b + c + d) * 0.25
			if n.dot(ctr - Vector3(cx, y0 - 6.0, cz + dir_z * len_z * 0.4)) < 0.0:
				n = -n
			var v0 := float(iv) / seg_v * w * 2.4
			var v1 := float(iv + 1) / seg_v * w * 2.4
			m.quad(m.body, a, b, c, d, [n],
				[Vector2(v0, u0 * h), Vector2(v1, u0 * h), Vector2(v1, u1 * h), Vector2(v0, u1 * h)],
				[Vector2(st_shell, f0), Vector2(st_shell, f0), Vector2(st_shell, f1), Vector2(st_shell, f1)], col)

	# 2. Thickened cream concrete vault lip & continuous solid bronze-glass curtain mouth sealing the entire arch!
	var lip: PackedVector3Array = grid[seg_u]
	var z_inset := -dir_z * minf(len_z * 0.16, 3.6)
	var mouth_n := Vector3(0.0, -0.18, dir_z).normalized()
	m.tint = SHELL_RIB
	var col_rib := Color(m.tint.r, m.tint.g, m.tint.b, m.seed)
	m.tint = GLASS_BRONZE
	var col_gl := Color(m.tint.r, m.tint.g, m.tint.b, m.seed)
	# Slant the bronze glass curtain wall gracefully inward from the arched shell lip down to the podium deck
	for iv in seg_v:
		var p0 := lip[iv]
		var p1 := lip[iv + 1]
		var q0 := p0 + Vector3(0.0, -0.65, z_inset)
		var q1 := p1 + Vector3(0.0, -0.65, z_inset)
		# Crisp sculpted cream vault arch soffit lip
		m.quad(m.body, p0, p1, q1, q0, [Vector3(0, -0.75, dir_z * 0.65).normalized()],
			[Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)],
			[Vector2(st_rib, 0.58)], col_rib)
		# Continuous slanted topaz-bronze curtain glass wall closing the ENTIRE arch cleanly down to the podium!
		var b0 := Vector3(q0.x * 0.94 + cx * 0.06, y0 - 0.5, q0.z - dir_z * minf((q0.y - y0) * 0.14, 5.5))
		var b1 := Vector3(q1.x * 0.94 + cx * 0.06, y0 - 0.5, q1.z - dir_z * minf((q1.y - y0) * 0.14, 5.5))
		m.quad(m.body, b0, b1, q1, q0, [mouth_n],
			[Vector2(b0.x, 0.0), Vector2(b1.x, 0.0), Vector2(q1.x, q1.y - y0), Vector2(q0.x, q0.y - y0)],
			[Vector2(st_glass, 0.42)], col_gl)

static func build(m: M) -> void:
	# ---- 1. Monumental Stepped Hawkesbury Sandstone Podium on Bennelong Point
	m.tint = SANDSTONE
	m.flood = Vector2(0.32, 0.42)
	var seawall := PackedVector2Array([
		Vector2(-56.0, -98.0), Vector2(54.0, -94.0), Vector2(62.0, -24.0),
		Vector2(60.0, 62.0), Vector2(46.0, 96.0), Vector2(-52.0, 98.0),
		Vector2(-62.0, 44.0), Vector2(-60.0, -48.0),
	])
	m.prism(seawall, -2.8, 3.8, "sandstone", "sandstone")

	# Main elevated sculptural podium deck (y = 3.8..13.2 m)
	m.tint = SANDSTONE * Color(1.03, 1.01, 0.98)
	m.flood = Vector2(0.38, 0.52)
	var podium := PackedVector2Array([
		Vector2(-48.0, -86.0), Vector2(45.0, -82.0), Vector2(53.0, -18.0),
		Vector2(50.0, 56.0), Vector2(-50.0, 60.0), Vector2(-54.0, -34.0),
	])
	m.prism(podium, 3.8, 13.2, "sandstone", "sandstone")

	# Shadowed architectural ribbed undercroft & glass gallery bands along West & East harbour sides
	m.tint = PODIUM_DARK
	m.flood = Vector2(0.20, 0.28)
	for sx: float in [-1.0, 1.0]:
		var px := sx * 51.2
		m.box(Vector3(px, 6.2, -12.0), Vector3(1.6, 4.4, 118.0), "opera_glass")
		if m.lod < 2:
			for k in range(-6, 7):
				m.tint = SANDSTONE
				m.box(Vector3(sx * 52.0, 8.5, k * 9.5 - 12.0), Vector3(1.8, 9.4, 1.4), "sandstone")

	# Iconic Grand Monumental Steps sweeping up from the south Forecourt onto the podium!
	m.tint = SANDSTONE
	m.flood = Vector2(0.38, 0.48)
	var n_steps := 10 if m.lod < 2 else 5
	for i in n_steps:
		var t0 := float(i) / n_steps
		var t1 := float(i + 1) / n_steps
		var ya := lerpf(3.8, 13.2, t0)
		var yb := lerpf(3.8, 13.2, t1)
		var za := lerpf(94.0, 58.0, t0)
		var zb := lerpf(94.0, 58.0, t1)
		m.box(Vector3(-4.0, (ya + yb) * 0.5, (za + zb) * 0.5), Vector3(84.0, yb - ya, za - zb + 0.4), "sandstone")

	# ---- 2. CLUSTER A: CONCERT HALL (West Hall, x = -21.5 m — 4 tightly nested soaring sails peaking at 67.4m!)
	var py := 13.2
	# Solid warm acoustic hall core inside the lower vault bases so zero stray light ever leaks through!
	m.tint = SHELL_RIB
	m.flood = Vector2(0.25, 0.25)
	m.prism(M.rect(24.0, 56.0, -21.5, -10.0), py, py + 8.5, "opera_rib", "opera_rib")
	m.prism(M.rect(19.0, 50.0,  21.5, -10.0), py, py + 7.5, "opera_rib", "opera_rib")

	# South-opening nested sails (tightly overlapping heels so the silhouette is crisp, iconic billowing sails!)
	_shell(m, -21.5,  14.0, py, 21.0, 32.0, 32.0,  1.0)   # South entry sail
	_shell(m, -21.5,  -4.0, py, 24.0, 36.0, 44.5,  1.0)   # Mid-south auditorium sail
	_shell(m, -22.0, -24.0, py, 26.5, 40.0, 54.2,  1.0)   # Grand 67.4m peak Concert Hall sail!
	# Counter-curving north-opening harbour sails looking directly out over Sydney Harbour!
	_shell(m, -22.0, -18.0, py, 25.0, 38.0, 45.0, -1.0)   # North harbour-facing acoustic sail
	_shell(m, -21.5, -42.0, py, 20.5, 34.0, 31.0, -1.0)   # Northern Bennelong lounge sail!

	# ---- 3. CLUSTER B: JOAN SUTHERLAND THEATRE (East Hall, x = +21.5 m — 55m companion cluster!)
	_shell(m,  21.5,  12.0, py, 18.0, 28.0, 26.5,  1.0)
	_shell(m,  21.5,  -5.0, py, 20.5, 32.0, 36.0,  1.0)
	_shell(m,  21.5, -23.0, py, 22.5, 35.0, 43.0,  1.0)   # Peak 56.2m Joan Sutherland sail!
	_shell(m,  21.0, -18.0, py, 21.0, 34.0, 35.0, -1.0)   # North harbour-facing sail
	_shell(m,  20.5, -40.0, py, 17.0, 28.0, 24.0, -1.0)   # North tip harbour sail

	# ---- 4. CLUSTER C: BENNELONG RESTAURANT (Southwest Forecourt — twin iconic smaller sails!)
	_shell(m, -32.0,  46.0, py, 13.5, 22.0, 17.0,  1.0)
	_shell(m, -32.5,  54.0, py, 14.5, 23.0, 22.0, -1.0)

	# ---- 5. Harbourside Promenade Lamps & Subtle Warm Uplight Pools
	m.pool(Vector3(-21.5, py + 0.2, -10.0), Vector3(36.0, 0, 0), Vector3(0, 0, 62.0), WARM_GLOW, 0.72)
	m.pool(Vector3( 21.5, py + 0.2,  -8.0), Vector3(32.0, 0, 0), Vector3(0, 0, 56.0), WARM_GLOW, 0.68)
	m.pool(Vector3( -4.0,  8.5,  76.0),     Vector3(46.0, 0, 0), Vector3(0, 0, 22.0), WARM_GLOW, 0.65)
	var step_z := 18.0 if m.lod < 2 else 36.0
	var zz := -86.0
	while zz <= 86.0:
		m.pt(Vector3(-57.0, 5.2, zz), 0.52, WARM_GLOW, 6.5)
		m.pt(Vector3( 56.0, 5.2, zz), 0.52, WARM_GLOW, 6.5)
		zz += step_z
	for bx: float in [-42.0, -21.0, 0.0, 21.0, 42.0]:
		m.pt(Vector3(bx, 5.2, -92.0), 0.52, WARM_GLOW, 7.0)
		m.pt(Vector3(bx, 5.0,  94.0), 0.52, WARM_GLOW, 6.0)
