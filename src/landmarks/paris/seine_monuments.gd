extends RefCounted
## Seine & Civic Paris Monuments:
##  1. Notre-Dame de Paris (twin 69m Gothic west towers, glowing West Rose Window, flying buttresses, 96m spire)
##  2. Grand Palais (Beaux-Arts limestone colonnade, glowing vaulted iron-and-glass nave, golden quadrigas)
##  3. Pont Alexandre III (4 limestone pylons with gilded winged Pegasus statues, riveted arch, Art Nouveau globe lamps)
##  4. Dôme des Invalides (classical drum & gleaming gilded Baroque dome, 107m, completing the Pont Alexandre III vista!)
const M := preload("res://src/landmarks/paris/paris_mesh.gd")

const LIMESTONE := Color(0.83, 0.78, 0.68)
const GOTHIC_STONE := Color(0.77, 0.73, 0.65)
const SLATE := Color(0.24, 0.27, 0.32)
const COPPER_GREEN := Color(0.32, 0.48, 0.42)
const GOLD := Color(0.98, 0.80, 0.28)
const BRONZE := Color(0.20, 0.24, 0.22)
const IRON_RESEDA := Color(0.34, 0.48, 0.43)
const WARM_LIGHT := Color(1.0, 0.78, 0.40)
const ROSE_GLASS := Color(1.0, 0.42, 0.56)
const ROSE_CORE := Color(1.0, 0.78, 0.32)

static func _deck_y(deck: PackedVector2Array, t: float) -> float:
	if deck.is_empty():
		return 9.2
	if t <= deck[0].x:
		return deck[0].y
	for i in deck.size() - 1:
		if t <= deck[i + 1].x:
			var f := (t - deck[i].x) / maxf(deck[i + 1].x - deck[i].x, 0.01)
			return lerpf(deck[i].y, deck[i + 1].y, f)
	return deck[deck.size() - 1].y

## 1. Notre-Dame de Paris — heading 292 deg (-Z faces the West Parvis Plaza, +Z runs east down the nave to the apse).
static func notre_dame(m: M) -> void:
	m.tint = GOTHIC_STONE
	m.flood = Vector2(1.15, 1.40)

	# Stepped Gothic stone parvis base
	m.prism(M.rect(46.0, 126.0, 0.0, 6.0), -2.5, 0.5, "limestone", "stone")

	# ---- Twin Iconic 69 m West Bell Towers (Tour Nord & Tour Sud at z = -46 m, x = +-14.2 m)
	for sx: float in [-14.2, 14.2]:
		m.tint = GOTHIC_STONE
		m.flood = Vector2(1.2, 1.55)
		m.prism(M.rect(13.4, 15.2, sx, -46.0), 0.5, 69.0, "gothic", "stone")
		# Rhythmic horizontal Gothic stringcourses & Gallery of Kings + open belfry crown
		m.cornice(M.rect(13.6, 15.4, sx, -46.0), 18.0, 1.3, 0.85, "stone")
		m.cornice(M.rect(13.6, 15.4, sx, -46.0), 39.5, 1.4, 0.95, "stone")
		m.cornice(M.rect(13.8, 15.6, sx, -46.0), 67.5, 1.8, 1.15, "stone")
		# Vertical corner buttress piers giving crisp silhouette depth
		if m.lod < 2:
			for bx: float in [-6.8, 6.8]:
				m.box(Vector3(sx + bx, 34.0, -53.8), Vector3(1.6, 66.0, 1.4), "limestone")
		# Recessed dark belfry louver openings (y = 46..63 m)
		m.tint = Color(0.18, 0.17, 0.19)
		m.flood = Vector2(0.2, 0.2)
		for lx: float in [-2.6, 2.6]:
			m.box(Vector3(sx + lx, 54.5, -53.7), Vector3(2.8, 15.0, 0.4), "stone")
		m.tint = GOTHIC_STONE
		m.flood = Vector2(1.2, 1.55)
		# Warm golden tower crown uplights
		m.pt(Vector3(sx, 67.2, -54.0), 1.3, WARM_LIGHT, 10.5)

	# Central West Facade Bay between the towers (y = 0.5..43.5 m, z = -46 m)
	m.prism(M.rect(15.6, 14.2, 0.0, -46.0), 0.5, 43.0, "gothic", "stone")
	m.cornice(M.rect(42.2, 15.8, 0.0, -46.0), 19.5, 2.4, 0.95, "limestone") # Gallery of Kings
	m.cornice(M.rect(42.2, 15.8, 0.0, -46.0), 39.5, 2.0, 0.95, "limestone") # Grand Arcade

	# Three Recessed Pointed Gothic Portals on the West Facade
	if m.lod < 2:
		m.tint = Color(0.22, 0.20, 0.21)
		for px: float in [-14.2, 0.0, 14.2]:
			m.box(Vector3(px, 6.5, -53.75), Vector3(6.4 if px == 0.0 else 5.2, 12.2, 0.8), "stone")
		m.tint = GOTHIC_STONE
		m.pool(Vector3(0.0, 0.8, -55.0), Vector3(22.0, 0, 0), Vector3(0, 0, 8.0), WARM_LIGHT, 1.25)

	# Iconic Glowing West Rose Window (r = 5.0 m at y = 29.5 m, z = -53.5 m)!
	m.gdisc(Vector3(0.0, 29.5, -53.4), Vector3(0, 0, -1), 5.0, 16, ROSE_GLASS, 2.2, 5.0)
	m.gdisc(Vector3(0.0, 29.5, -53.5), Vector3(0, 0, -1), 2.5, 12, ROSE_CORE, 2.8, 5.0)
	m.pt(Vector3(0.0, 29.5, -53.9), 1.2, ROSE_CORE, 5.0)

	# ---- Main Cathedral Nave, Transepts, Apse & Pitched Lead Roof (z = -38..+54 m)
	m.tint = GOTHIC_STONE
	m.flood = Vector2(0.95, 1.15)
	m.prism(M.rect(32.0, 92.0, 0.0, 8.0), 0.5, 33.0, "cathedral", "")
	# Semi-circular eastern apse / chevet
	m.prism(M.ngon(12, 16.0, 0.0, 54.0), 0.5, 33.0, "cathedral", "slate")
	# Pitched lead-slate nave roof
	m.tint = SLATE
	m.frustum(M.rect(30.0, 92.0, 0.0, 8.0), 33.0, M.rect(2.4, 88.0, 0.0, 8.0), 44.5, "slate", "slate")
	# North & South Transepts (x = +-26 m, z = +10 m) with glowing transept rose windows!
	m.tint = GOTHIC_STONE
	m.prism(M.rect(52.0, 18.0, 0.0, 10.0), 0.5, 35.5, "cathedral", "")
	m.tint = SLATE
	m.frustum(M.rect(50.0, 16.0, 0.0, 10.0), 35.5, M.rect(46.0, 2.2, 0.0, 10.0), 45.5, "slate", "slate")
	for sx: float in [-1.0, 1.0]:
		m.gdisc(Vector3(sx * 26.2, 23.0, 10.0), Vector3(sx, 0, 0), 5.6, 16, ROSE_GLASS, 3.0, 5.0)
		m.gdisc(Vector3(sx * 26.3, 23.0, 10.0), Vector3(sx, 0, 0), 2.6, 12, ROSE_CORE, 3.8, 5.0)

	# Iconic Rhythmic Flying Buttresses flanking the nave & choir!
	if m.lod < 2:
		m.tint = GOTHIC_STONE
		m.flood = Vector2(1.0, 1.15)
		for z_b: float in [-30.0, -20.0, -10.0, 24.0, 34.0, 44.0]:
			for sx: float in [-1.0, 1.0]:
				# Outer pinnacle pier
				m.box(Vector3(sx * 22.5, 13.0, z_b), Vector3(2.8, 26.0, 2.4), "limestone")
				m.pyramid(sx * 22.5, z_b, 2.6, 2.6, 26.0, 31.5, "limestone")
				# Sweeping stone flying-buttress arches
				m.bar(Vector3(sx * 22.0, 22.5, z_b), Vector3(sx * 15.5, 30.5, z_b), 1.35, "limestone")
				m.bar(Vector3(sx * 22.0, 14.5, z_b), Vector3(sx * 15.5, 22.0, z_b), 1.25, "limestone")

	# ---- Viollet-le-Duc 96 m Crossing Spire (flèche) at x = 0, z = 10 m!
	m.tint = SLATE
	m.flood = Vector2(1.25, 1.65)
	m.prism(M.ngon(8, 3.8, 0.0, 10.0), 43.0, 58.0, "slate", "slate")
	m.frustum(M.ngon(8, 3.4, 0.0, 10.0), 58.0, M.ngon(8, 0.35, 0.0, 10.0), 93.0, "slate")
	m.tint = GOLD
	m.bar(Vector3(0.0, 92.0, 10.0), Vector3(0.0, 96.5, 10.0), 0.35, "gold")
	m.pt(Vector3(0.0, 96.5, 10.0), 0.9, GOLD, 10.0)

## 2. Grand Palais — heading 4.5 deg (runs N-S along Avenue Winston-Churchill, glowing vaulted glass nave!).
static func grand_palais(m: M) -> void:
	m.tint = LIMESTONE
	m.flood = Vector2(1.05, 1.25)

	# Monumental Beaux-Arts Limestone Perimeter Wing (82m wide x 204m long x 20.5m cornice)
	m.prism(M.rect(82.0, 204.0), -2.0, 20.5, "palace", "roof")
	m.cornice(M.rect(82.4, 204.4), 19.6, 1.8, 1.25, "limestone")

	# Grand Ionic Colonnade & Triple-Arched Entrance Portico on the East Facade (x = +41 m facing Pont Alexandre III!)
	if m.lod < 2:
		m.tint = LIMESTONE
		m.flood = Vector2(1.3, 1.5)
		m.prism(M.rect(8.0, 54.0, 42.5, 0.0), -1.0, 23.0, "limestone", "stone")
		m.cornice(M.rect(8.4, 54.4, 42.5, 0.0), 22.0, 2.0, 1.2, "limestone")
		for k in range(-9, 10):
			m.column(Vector2(45.2, k * 8.2), 1.5, 19.6, 0.72, 8, "limestone")
		# Warm golden architectural uplighting along the Grand Palais colonnade
		for k in range(-4, 5):
			m.pt(Vector3(46.2, 4.5, k * 18.0), 1.5, WARM_LIGHT, 10.0)
			m.pool(Vector3(46.8, 0.5, k * 18.0), Vector3(6.5, 0, 0), Vector3(0, 0, 9.0), WARM_LIGHT, 0.95)

	# Corner Pavilions crowned with gleaming gilded bronze Quadriga chariot statues!
	for sx: float in [-37.0, 37.0]:
		for sz: float in [-96.0, 96.0]:
			m.tint = LIMESTONE
			m.prism(M.rect(14.0, 16.0, sx, sz), 20.0, 25.0, "limestone", "stone")
			m.tint = COPPER_GREEN
			m.frustum(M.rect(12.0, 14.0, sx, sz), 25.0, M.rect(8.0, 10.0, sx, sz), 27.5, "copper", "copper")
			m.tint = GOLD
			m.flood = Vector2(1.6, 2.0)
			m.box(Vector3(sx, 29.8, sz), Vector3(5.4, 4.6, 6.2), "gold")
			m.pt(Vector3(sx, 32.5, sz), 1.15, GOLD, 10.5)

	# ---- Soaring Vaulted Glass-and-Iron Nave (184 m long x 46 m wide, barrel vault y = 20.5..43.5 m)!
	m.tint = IRON_RESEDA
	m.flood = Vector2(1.5, 1.8)
	var v_segs := 10 if m.lod < 2 else 6
	var half_w := 23.0
	var half_l := 88.0
	for i in v_segs:
		var a0 := PI * i / v_segs
		var a1 := PI * (i + 1) / v_segs
		var x0 := -cos(a0) * half_w
		var x1 := -cos(a1) * half_w
		var y0 := 20.5 + sin(a0) * 21.5
		var y1 := 20.5 + sin(a1) * 21.5
		var n := Vector3(-cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0.0).normalized()
		m.bq(Vector3(x0, y0, -half_l), Vector3(x0, y0, half_l), Vector3(x1, y1, half_l), Vector3(x1, y1, -half_l), n, "glass_vault")
	# North & South semicircular glazed gable ends of the nave
	for sz: float in [-1.0, 1.0]:
		var z_end := sz * half_l
		for i in v_segs:
			var a0 := PI * i / v_segs
			var a1 := PI * (i + 1) / v_segs
			var x0 := -cos(a0) * half_w
			var x1 := -cos(a1) * half_w
			var y0 := 20.5 + sin(a0) * 21.5
			var y1 := 20.5 + sin(a1) * 21.5
			m.bq(Vector3(x0, 20.5, z_end), Vector3(x1, 20.5, z_end), Vector3(x1, y1, z_end), Vector3(x0, y0, z_end), Vector3(0, 0, sz), "glass_vault")

	# Central Cruciform Glass Dome & Lantern crowning the Nave (y = 38..54 m)!
	m.dome(0.0, 0.0, 36.0, 22.5, 15.5, 14 if m.lod < 2 else 8, "glass_vault", 7)
	m.tint = GOLD
	m.bar(Vector3(0.0, 51.0, 0.0), Vector3(0.0, 56.5, 0.0), 0.55, "gold")
	m.pt(Vector3(0.0, 44.0, 0.0), 2.4, WARM_LIGHT, 5.0)
	m.pt(Vector3(0.0, 56.8, 0.0), 0.7, GOLD, 5.0)

## 3. Pont Alexandre III — heading 4.5 deg, synced to solved OSM deck via opts.deck & opts.half!
## Four 17m limestone corner pylons topped with gilded winged Pegasus statues, ornate single-span arch,
## and Art Nouveau candelabra globe streetlamps along both parapets.
static func pont_alexandre_iii(m: M) -> void:
	var deck: PackedVector2Array = m.opts.get("deck", PackedVector2Array())
	var road_half: float = maxf(float(m.opts.get("half", 11.0)), 10.5)
	var side_x := road_half + 1.6          # Parapet & candelabra line cleanly outside carriageway!
	var pylon_x := road_half + 4.4         # Corner pylons flanking both approaches cleanly
	var half_len := 64.0                   # Bridge span from z = -64..+64 m (128 m total)

	# ---- 1. Four Iconic 17 m Rusticated Limestone Pylons with Gilded Winged Pegasus Statues!
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px := sx * pylon_x
			var pz := sz * half_len
			var yd := _deck_y(deck, -pz)
			# Solid stone river-bank pedestal & tall classical pylon shaft (y = -3..yd+16.5 m)
			m.tint = LIMESTONE
			m.flood = Vector2(1.25, 1.55)
			m.prism(M.rect(6.2, 6.2, px, pz), -3.0, yd + 3.2, "limestone", "stone")
			m.prism(M.rect(4.6, 4.6, px, pz), yd + 3.2, yd + 15.8, "limestone", "stone")
			m.cornice(M.rect(4.8, 4.8, px, pz), yd + 15.2, 1.35, 0.9, "limestone")
			# Gilded Winged Pegasus (Fame) sculpture crowning the pylon (y = yd+16.5..yd+22.2 m)!
			m.tint = GOLD
			m.flood = Vector2(1.9, 2.3)
			var py := yd + 16.8
			# Sculpted rearing body + swept-back wings + raised banner silhouette
			m.box(Vector3(px, py + 1.4, pz), Vector3(1.8, 2.6, 3.6), "gold")
			m.box(Vector3(px, py + 3.4, pz - sz * 1.1), Vector3(1.1, 2.0, 1.6), "gold")
			# Sweeping gilded wings flaring outwards & upwards
			m.bar(Vector3(px - 0.6, py + 2.2, pz), Vector3(px - 2.6, py + 4.8, pz + sz * 1.6), 0.75, "gold", 1.8)
			m.bar(Vector3(px + 0.6, py + 2.2, pz), Vector3(px + 2.6, py + 4.8, pz + sz * 1.6), 0.75, "gold", 1.8)
			m.pt(Vector3(px, py + 3.8, pz), 0.75, GOLD, 5.2)
			m.pool(Vector3(px - sx * 2.5, yd + 0.18, pz), Vector3(6.5, 0, 0), Vector3(0, 0, 7.5), WARM_LIGHT, 0.75)

	# ---- 2. Graceful Single-Span Low-Profile Steel Arch + Gilded Centerpiece Medallions
	var steps := 16 if m.lod < 2 else 8
	for sx: float in [-side_x, side_x]:
		var prev := Vector3.ZERO
		for i in steps + 1:
			var u := float(i) / steps
			var zz := lerpf(-half_len, half_len, u)
			var yd := _deck_y(deck, -zz)
			var arch_y := 2.4 + sin(u * PI) * (yd - 3.6)
			var cur := Vector3(sx, arch_y, zz)
			if i > 0:
				m.tint = Color(0.28, 0.30, 0.32)
				m.bar(prev, cur, 0.85, "steel", 1.45)
				# Deck fascia cornice beam
				var zz0 := lerpf(-half_len, half_len, float(i - 1) / steps)
				var yd0 := _deck_y(deck, -zz0)
				m.bar(Vector3(sx, yd0 - 0.35, zz0), Vector3(sx, yd - 0.35, zz), 0.65, "steel", 1.1)
				# Ornate cast-iron balustrade railing above deck
				m.tint = BRONZE
				m.panel(Vector3(sx, yd + 0.1, zz0), Vector3(sx, yd + 0.1, zz), Vector3(sx, yd + 1.25, zz), Vector3(sx, yd + 1.25, zz0), Vector3(signf(sx), 0, 0), 3.0, 1.0, 1, 0.22, 0.55)
			# Vertical spandrel struts between arch & deck
			if i > 0 and i < steps and yd - arch_y > 1.1:
				m.tint = Color(0.28, 0.30, 0.32)
				m.bar(cur, Vector3(sx, yd - 0.5, zz), 0.35, "steel")
			prev = cur
		# Gilded centerpiece Nymphs of the Seine medallion at mid-span (z = 0)!
		var y_mid := _deck_y(deck, 0.0)
		m.tint = GOLD
		m.flood = Vector2(1.7, 2.0)
		m.box(Vector3(sx + signf(sx) * 0.45, y_mid - 0.3, 0.0), Vector3(0.65, 2.6, 5.2), "gold")
		m.pt(Vector3(sx + signf(sx) * 0.8, y_mid + 0.2, 0.0), 1.35, GOLD, 10.0)

	# ---- 3. Iconic Art Nouveau Candelabra Globe Streetlamps marching down both sides!
	for k in range(-3, 4):
		var zz := k * 17.5
		var yd := _deck_y(deck, -zz)
		for sx: float in [-side_x, side_x]:
			# Sculpted dark-bronze Art Nouveau lamp pedestal & post
			m.tint = BRONZE
			m.flood = Vector2(0.8, 0.9)
			m.prism(M.ngon(6, 0.48, sx, zz), yd, yd + 1.6, "bronze", "bronze")
			m.bar(Vector3(sx, yd + 1.5, zz), Vector3(sx, yd + 5.2, zz), 0.24, "bronze")
			# Four-globe luminous cluster (central top globe + 3 branching Art Nouveau globes!)
			m.tint = GOLD
			m.pt(Vector3(sx, yd + 5.65, zz), 0.42, Color(1.0, 0.88, 0.58), 5.2)
			if m.lod < 2:
				for ga: float in [0.0, TAU / 3.0, 2.0 * TAU / 3.0]:
					var gp := Vector3(sx + cos(ga) * 0.72, yd + 4.75, zz + sin(ga) * 0.72)
					m.bar(Vector3(sx, yd + 4.35, zz), gp, 0.10, "bronze")
					m.pt(gp, 0.30, Color(1.0, 0.84, 0.50), 4.0)
			# Warm golden light pool onto the bridge deck!
			m.pool(Vector3(sx - signf(sx) * 3.2, yd + 0.15, zz), Vector3(5.5, 0, 0), Vector3(0, 0, 8.5), WARM_LIGHT, 0.65)

## 4. Dôme des Invalides (Église du Dôme, 107 m) — gleaming gilded Baroque dome south of Pont Alexandre III!
static func invalides_dome(m: M) -> void:
	m.tint = LIMESTONE
	m.flood = Vector2(1.05, 1.35)

	# Classical limestone pavilion base (52 m x 52 m, y = -2..24 m)
	m.prism(M.rect(52.0, 52.0), -2.0, 24.0, "palace", "stone")
	m.cornice(M.rect(52.4, 52.4), 23.2, 1.8, 1.2, "limestone")
	# North Corinthian portico facing Esplanade des Invalides & Pont Alexandre III
	if m.lod < 2:
		for kx: float in [-12.0, -7.2, -2.4, 2.4, 7.2, 12.0]:
			m.column(Vector2(kx, -27.2), 0.5, 22.0, 0.75, 8, "limestone")
		m.prism(M.rect(28.0, 4.0, 0.0, -27.0), 21.8, 25.0, "limestone", "stone")
		m.frustum(M.rect(28.0, 4.0, 0.0, -27.0), 25.0, M.rect(2.0, 3.6, 0.0, -27.0), 30.5, "limestone", "stone")

	# Tall Double-Tiered Colonnaded Baroque Drum (y = 24..54 m)
	var segs := 16 if m.lod < 2 else 10
	m.prism(M.ngon(segs, 17.5), 24.0, 43.0, "palace", "stone")
	m.cornice(M.ngon(segs, 17.8), 42.4, 1.5, 1.1, "limestone")
	m.prism(M.ngon(segs, 15.6), 43.5, 53.5, "palace", "stone")
	m.cornice(M.ngon(segs, 15.9), 52.8, 1.4, 1.0, "limestone")

	# Iconic Gleaming Gilded Baroque Dome (y = 53.5..82 m) + Gilded Lantern Spire to 107 m!
	m.tint = GOLD
	m.flood = Vector2(1.85, 2.35)
	m.dome(0.0, 0.0, 53.5, 15.2, 26.5, segs, "gold", 9 if m.lod < 2 else 5)
	# Gilded cupola lantern & spire (y = 80..107 m)
	m.lathe(PackedVector2Array([
		Vector2(4.4, 79.0), Vector2(4.0, 88.0), Vector2(3.2, 91.5),
		Vector2(1.6, 96.0), Vector2(0.45, 104.5), Vector2(0.18, 107.0)
	]), 10 if m.lod < 2 else 6, "gold", 0.0, 0.0, true)
	# Radiant golden crown lights around the drum & lantern
	for i in 8:
		var a := TAU * i / 8.0
		m.pt(Vector3(cos(a) * 16.5, 54.5, sin(a) * 16.5), 1.45, GOLD, 12.0)
	m.pt(Vector3(0.0, 85.0, 0.0), 2.2, GOLD, 14.0)
	m.pt(Vector3(0.0, 107.2, 0.0), 1.0, GOLD, 11.0)
