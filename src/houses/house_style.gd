class_name HouseStyle
## Picks an architectural style from era, region, size and use, then fills in its rules and colours.

# Wall kinds (wall.gdshader).
const STUCCO := 0
const LAP := 1
const BATTEN := 2
const BRICK := 3
const CONCRETE := 4
const BLOCK := 5
const STONE := 6
const PAINT := 7
const SHINGLE_W := 8
const METAL := 9
const GROOVE := 10
const LOUVER := 11
const NEON := 12
const LAMP := 13
const TERRAZZO := 14
const BREEZE := 15
# Roof kinds (roof.gdshader).
const ASPHALT := 0
const CLAY := 1
const SHAKE := 2
const GRAVEL := 3
const SEAM := 4
const FLAT_TILE := 5
# Opening kinds (opening.gdshader).
const HUNG := 0
const SLIDER := 1
const PICTURE := 2
const CASEMENT := 3
const JALOUSIE := 4
const SHEET := 5
const PORTHOLE := 6
const GLASSBLOCK := 7
const ARCHED := 8
const PATIO := 9
const DOOR := 10
const GARAGE := 11
const STORE := 12
const LEADED := 13
const DOOR_FLUSH := 14
const GARAGE_WOOD := 15
const DOOR_ARCH := 16
const DARK := 17
const GRID_WALL := 18
const RAIL := 19

const STYLES := ["ranch", "minimal", "spanish", "midcentury", "split", "eighties", "tudor", "colonial", "med", "mansion",
	"concrete", "dingbat", "apartment", "deco", "deco_house", "mimo", "mimo_house", "tower", "bungalow", "brick_ranch", "cabin", "shop", "shed"]

static func hexes(a: Array) -> PackedColorArray:
	var o := PackedColorArray()
	for x: String in a:
		o.append(Color.html(x))
	return o

static func weighted(rng: RandomNumberGenerator, d: Array) -> String:
	var t := 0.0
	for i in range(1, d.size(), 2):
		t += d[i]
	var x := rng.randf() * t
	for i in range(1, d.size(), 2):
		x -= d[i]
		if x <= 0.0:
			return d[i - 1]
	return d[0]

static func pick(info: Dictionary, area: float, height: float, rng: RandomNumberGenerator) -> String:
	if info.has("style") and info.style in STYLES:
		return info.style
	var region: String = info.get("region", "valley")
	var year: int = info.get("year", 0)
	var tag: String = info.get("tag", "yes")
	var units: int = info.get("units", 1)
	if area < 62.0 and height < 5.5 or tag in ["shed", "garage", "carport", "roof", "garages"]:
		return "shed"
	if tag in ["retail", "commercial", "supermarket", "school", "office", "industrial", "warehouse", "church", "college", "kiosk"]:
		return "tower" if height > 24.0 else "shop"
	var home := tag in ["house", "detached", "residential", "semidetached_house"] or (tag == "yes" and area < 330.0 and height < 9.5)
	if region == "miami":
		if height > 26.0:
			return "tower"
		if home and height < 11.0:
			if area > 520.0:
				return weighted(rng, ["med", 5, "mansion", 3, "concrete", 2])
			return weighted(rng, ["spanish", 4, "mimo_house", 4, "deco_house", 2, "med", 2, "minimal", 1.5])
		if tag == "yes" and area > 1500.0 and height < 9.0:
			return "shop"
		return weighted(rng, ["deco", 7, "mimo", 3.5, "apartment", 1.0])
	if height > 22.0:
		return "tower"
	if tag in ["apartments", "hotel", "dormitory"] or units > 3 or (not home and area > 330.0):
		if tag == "yes" and height < 7.0:
			return "shop"
		if region != "valley":
			return "apartment"
		return "dingbat" if year >= 1948 and year < 1974 and height < 10.5 and rng.randf() < 0.75 else "apartment"
	if region == "blue_ridge":
		return weighted(rng, ["cabin", 6, "bungalow", 3, "minimal", 1.5, "brick_ranch", 1.5])
	if region == "charlotte":
		if year == 0:
			year = [1928, 1938, 1948, 1958, 1968, 1984][rng.randi() % 6]
		if area > 430.0:
			return weighted(rng, ["colonial", 5, "tudor", 2, "mansion", 1])
		if year < 1942:
			return weighted(rng, ["bungalow", 6, "colonial", 2, "tudor", 2])
		if year < 1955:
			return weighted(rng, ["minimal", 5, "brick_ranch", 3, "bungalow", 2])
		return weighted(rng, ["brick_ranch", 6, "split", 2, "colonial", 2])
	# The Valley.
	if year == 0:
		year = 1948 + rng.randi() % 20
	if area > 470.0:
		if year >= 1998:
			return weighted(rng, ["mansion", 5, "concrete", 2, "med", 3, "colonial", 1])
		return weighted(rng, ["mansion", 3, "ranch", 3, "midcentury", 2, "tudor", 1.2, "colonial", 1.2, "med", 1.5])
	var two := height > 6.6
	if year < 1942:
		return weighted(rng, ["spanish", 5, "tudor", 2, "minimal", 3, "colonial", 1.2 if two else 0.0])
	if year < 1951:
		return weighted(rng, ["minimal", 5, "ranch", 4, "spanish", 1.0, "colonial", 1.5 if two else 0.0])
	if year < 1966:
		return weighted(rng, ["ranch", 7, "midcentury", 0.0 if two else 1.6, "minimal", 1.0, "split", 2.5 if two else 0.0])
	if year < 1979:
		return weighted(rng, ["ranch", 4, "split", 3 if two else 1, "eighties", 1.5, "med", 1.5, "tudor", 0.8])
	if year < 1998:
		return weighted(rng, ["eighties", 5, "med", 5, "ranch", 1])
	return weighted(rng, ["med", 5, "concrete", 1.6, "eighties", 2, "ranch", 1.5])

## Rules for a style. a is stable for the tract (shared plans and palette), v is the house itself.
static func rules(style: String, region: String, a: RandomNumberGenerator, v: RandomNumberGenerator, index: int) -> Dictionary:
	var r := {
		"wall": STUCCO, "front": -1, "wains": -1, "gable_wall": -1, "roof": ASPHALT, "form": "hip", "pitch": 0.36, "over": 0.55,
		"floor_h": 2.65, "win": SLIDER, "big": PICTURE, "win_w": 1.5, "win_h": 1.15, "sill": 0.95, "door": DOOR, "garage": GARAGE,
		"casing": true, "shutter": 0.0, "sills": false, "recess": false, "porch": "", "chimney": 0.6, "chim": BRICK, "corner": false,
		"walls": [], "roofs": [], "trims": ["f0ece2", "e8e0d0", "5a4636"], "doors": ["7a2f22", "2f4a3c", "5b3b24", "2d3f55", "c78a2c"], "base": 0.2, "deco": "", "pack": "",
	}
	match style:
		"ranch":
			r.merge({"front": [BATTEN, BRICK, STONE, LAP, -1][a.randi() % 5], "wains": [BRICK, STONE, BRICK, -1, -1][v.randi() % 5], "gable_wall": [LAP, BATTEN][a.randi() % 2],
				"roof": [SHAKE, SHAKE, ASPHALT, ASPHALT, ASPHALT][v.randi() % 5], "form": ["hip", "cross", "gable", "cross"][a.randi() % 4], "pitch": a.randf_range(0.27, 0.36), "over": 0.72,
				"shutter": 0.45, "win": [SLIDER, HUNG, CASEMENT][a.randi() % 3], "porch": "eave", "chimney": 0.75, "chim": [BRICK, STONE][a.randi() % 2],
				"walls": ["e9dcc0", "d9c7a3", "c9d0bd", "efe6d3", "b9a88c", "dcc9b6", "c2cdd0", "e6cf9f", "a98f73"], "roofs": ["6d5a49", "7c6a58", "5a5550", "816a52", "6a6660", "8a6350"], "garage": [GARAGE, GARAGE_WOOD][a.randi() % 2]}, true)
		"minimal":
			r.merge({"wall": [STUCCO, STUCCO, LAP][a.randi() % 3], "gable_wall": LAP, "form": ["cross", "gable", "hip"][a.randi() % 3], "pitch": a.randf_range(0.42, 0.55), "over": 0.32,
				"shutter": 0.5, "win": HUNG, "win_w": 1.1, "win_h": 1.35, "porch": ["stoop", "shed"][a.randi() % 2], "sills": true, "corner": true,
				"walls": ["ece7da", "d8dccb", "e9d9b4", "c8d3d8", "f1ede4", "d7c3b0", "b8c2ae", "e3c7b4"], "roofs": ["5b5754", "6b5a4d", "4f5558", "705f52"]}, true)
		"spanish":
			r.merge({"roof": CLAY, "form": ["cross", "hip", "flat", "cross"][a.randi() % 4], "pitch": 0.36, "over": 0.28, "win": CASEMENT, "big": ARCHED, "win_w": 1.05, "win_h": 1.4, "casing": false, "recess": true,
				"door": DOOR_ARCH, "garage": GARAGE_WOOD, "porch": ["arcade", "stoop"][a.randi() % 2], "chim": STUCCO, "chimney": 0.8, "deco": "spanish",
				"walls": ["f2e8d5", "efe0c4", "f5efe3", "e7cda6", "e9c3a2", "f0d9b8", "ddb893", "e8d3c0"], "roofs": ["b4623e", "a9573a", "bd7048", "9e5a40"], "trims": ["5a3b26", "3f4f44", "2f4a55", "6b4a30"], "doors": ["5a3620", "6b4426", "3c4d44"]}, true)
		"midcentury":
			r.merge({"wall": [STUCCO, GROOVE, BATTEN][a.randi() % 3], "front": [BLOCK, STONE, GROOVE, BRICK][a.randi() % 4], "roof": GRAVEL, "form": ["low", "flat", "low", "shed"][a.randi() % 4], "pitch": 0.13, "over": 1.05,
				"win": SHEET, "big": SHEET, "win_w": 1.8, "win_h": 1.0, "sill": 1.35, "casing": false, "door": DOOR_FLUSH, "garage": GARAGE_WOOD, "porch": "", "chimney": 0.7, "chim": [STONE, BLOCK, BRICK][a.randi() % 3], "deco": "beams",
				"walls": ["d8cbb2", "8f9a86", "c4b59b", "7d6450", "e4ddcd", "a9b0a4", "6f5a49"], "roofs": ["b9b2a4", "9c958a", "c9c3b6"], "trims": ["3f3028", "e9e3d6", "50382a"], "doors": ["d9641e", "e0a526", "2f8c8c", "c23b2c", "3b5c7a"]}, true)
		"split":
			r.merge({"front": [BATTEN, LAP, STONE, BRICK][a.randi() % 4], "gable_wall": BATTEN, "form": ["gable", "cross", "hip"][a.randi() % 3], "pitch": 0.32, "over": 0.65, "win": SLIDER, "wains": [BRICK, STONE, -1][v.randi() % 3],
				"roof": [SHAKE, ASPHALT][a.randi() % 2], "shutter": 0.35, "porch": "shed", "deco": "pop",
				"walls": ["d8c8a4", "c7b28b", "a9b39a", "e2d5bb", "9a8468", "c6a27c"], "roofs": ["66584b", "74614f", "57524d"], "trims": ["5d4433", "efe8d8", "6e553f"]}, true)
		"eighties":
			r.merge({"wall": [STUCCO, STUCCO, GROOVE][a.randi() % 3], "roof": [FLAT_TILE, ASPHALT, SHAKE][a.randi() % 3], "form": "shed", "pitch": a.randf_range(0.32, 0.5), "over": 0.3, "win": SHEET, "big": SHEET, "win_w": 1.2, "win_h": 1.6, "sill": 0.6,
				"casing": false, "door": DOOR_FLUSH, "deco": "block", "chimney": 0.7, "chim": STUCCO, "porch": "stoop", "floor_h": 2.8,
				"walls": ["efe9de", "e3d5c3", "d6bfae", "c9b8a8", "e8dcd4", "b6a694", "ddd6cc"], "roofs": ["8d6a55", "7a6f66", "9a7a62", "6d6259"], "trims": ["f1ece2", "8a7562", "6fa0a0"], "doors": ["2c8a8a", "c8553d", "6a4a36", "e6ddd0"]}, true)
		"tudor":
			r.merge({"wains": BRICK, "front": [BRICK, STUCCO][a.randi() % 2], "form": "cross", "pitch": a.randf_range(0.75, 0.95), "over": 0.35, "roof": [ASPHALT, SHAKE][a.randi() % 2], "win": LEADED, "big": LEADED, "win_w": 1.3, "win_h": 1.3,
				"deco": "timber", "chimney": 1.0, "porch": "gable", "walls": ["efe6d2", "e8dcc2", "f3ece0", "dccfb4"], "roofs": ["54483f", "625247", "4a4643"], "trims": ["3c2a1f", "4a3425"], "doors": ["4a2c1a", "5c3720"]}, true)
		"colonial":
			r.merge({"wall": [LAP, BRICK, LAP][a.randi() % 3], "form": ["gable", "hip"][a.randi() % 2], "pitch": 0.55, "over": 0.35, "win": HUNG, "big": HUNG, "win_w": 1.05, "win_h": 1.6, "sill": 0.75, "shutter": 1.0, "sills": true, "corner": true,
				"porch": "portico", "deco": "symmetry", "chimney": 1.0, "base": 0.4, "floor_h": 2.85,
				"walls": ["f3f0e8", "eee6d6", "dfe3e0", "e9ddc0"], "roofs": ["4c4d50", "5a5049", "47505a"], "doors": ["8a1f1c", "1f3a2c", "20314a", "1e1e1e"]}, true)
			if r.wall == BRICK:
				r.walls = ["9a5a44", "8c4d3c", "a5654c", "7d4638"]
		"med":
			r.merge({"roof": [CLAY, FLAT_TILE][a.randi() % 2], "form": "hip", "pitch": 0.38, "over": 0.45, "win": CASEMENT, "big": ARCHED, "win_w": 1.3, "win_h": 1.6, "sill": 0.75, "deco": "quoins", "porch": "arcade", "garage": GARAGE,
				"floor_h": 2.95, "chim": STUCCO, "walls": ["ecd9bf", "e5c9a8", "f0e4d0", "deb99a", "e9cdbb", "d9c2a0"], "roofs": ["b06a48", "a4614a", "ba7c56", "946050"], "trims": ["f5efe2", "efe4d0"], "doors": ["5a3a24", "6d4a30"]}, true)
		"mansion":
			var est: int = a.randi() % 3
			r = rules(["med", "colonial", "spanish"][est], region, a, v, index)
			r.merge({"floor_h": 3.2, "win_w": r.win_w * 1.15, "win_h": r.win_h * 1.15, "chimney": 1.0, "base": 0.5, "estate": true, "form": "hip", "over": 0.6}, true)
		"concrete":
			r.merge({"wall": [CONCRETE, STUCCO][a.randi() % 2], "front": [CONCRETE, GROOVE, METAL][v.randi() % 3], "roof": GRAVEL, "form": "flat", "pitch": 0.02, "over": [0.0, 0.9][a.randi() % 2], "win": SHEET, "big": SHEET, "win_w": 2.6, "win_h": 2.1, "sill": 0.3,
				"casing": false, "door": DOOR_FLUSH, "garage": GARAGE_WOOD, "chimney": 0.0, "floor_h": 3.1, "deco": "modern",
				"walls": ["d8d6d0", "c4c1ba", "efeee9", "a9a7a2"], "roofs": ["a8a49c"], "trims": ["2a2b2d", "3a3632"], "doors": ["6b4a30", "8a5a34", "2c2c2e"]}, true)
		"dingbat":
			r.merge({"roof": GRAVEL, "form": "flat", "over": 0.0, "win": SLIDER, "big": SLIDER, "win_w": 1.8, "win_h": 1.15, "casing": false, "chimney": 0.0, "deco": "dingbat", "front": [STONE, BLOCK, STUCCO, BATTEN][v.randi() % 4], "door": DOOR_FLUSH,
				"walls": ["e8dcc0", "bcd4cf", "ecc9b4", "d9d3a8", "f0ead8", "c8d6b8", "e2b98f"], "roofs": ["b5aea0", "9a948a"], "trims": ["f4efe2", "3f6a72", "7a3f2c"], "doors": ["d2762c", "2f7f7f", "b2402c", "e2b53a"], "pack": "units"}, true)
		"apartment":
			r.merge({"wall": [STUCCO, STUCCO, BRICK][a.randi() % 3], "roof": [GRAVEL, FLAT_TILE][a.randi() % 2], "form": "flat", "over": 0.0, "win": SLIDER, "big": PATIO, "win_w": 1.8, "win_h": 1.3, "casing": true, "chimney": 0.0, "deco": "balcony", "pack": "units",
				"walls": ["e6d6bc", "d4bfa2", "cbb8a4", "ddcfc0", "c2a489", "d9c0b2"], "roofs": ["aaa397", "938c82"], "trims": ["f1eadc", "6b5644"]}, true)
			if r.wall == BRICK:
				r.walls = ["9c6048", "8a5443", "a87258", "b08a70"]
		"deco":
			r.merge({"roof": GRAVEL, "form": "flat", "over": 0.0, "floor_h": 3.15, "win": CASEMENT, "big": CASEMENT, "win_w": 1.5, "win_h": 1.45, "sill": 0.95, "casing": false, "chimney": 0.0, "deco": "deco", "door": DOOR_FLUSH, "base": 0.5, "pack": "units",
				"walls": ["f6f1e6", "f5e3c9", "f4d6d0", "d3e8e2", "f7ecc0", "e2dcec", "fbf7f0", "cfe3ee"], "roofs": ["c9c4b8"], "trims": ["6fc3b8", "f08f86", "f2c14e", "7fb2dc", "e77fa6", "5fa79c", "b58fd0"], "doors": ["3f8f88", "d0685c", "3f6fa0"]}, true)
		"mimo":
			r.merge({"roof": GRAVEL, "form": "flat", "over": 0.0, "floor_h": 2.95, "win": JALOUSIE, "big": PATIO, "win_w": 2.2, "win_h": 1.3, "casing": false, "chimney": 0.0, "deco": "mimo", "front": [BREEZE, STONE, TERRAZZO][v.randi() % 3], "door": DOOR_FLUSH, "pack": "units",
				"walls": ["f7f3ea", "f3e6cf", "d8ebe6", "f6d9cc", "eef0e4"], "roofs": ["c9c4b8"], "trims": ["2f9c98", "e9774f", "efb63b", "4d86b8"], "doors": ["e2703a", "2f8f94", "e6b13c"]}, true)
		"mimo_house":
			r.merge({"roof": [GRAVEL, FLAT_TILE][v.randi() % 2], "form": ["low", "hip"][a.randi() % 2], "pitch": 0.2, "over": 0.9, "win": JALOUSIE, "big": JALOUSIE, "win_w": 1.9, "win_h": 1.2, "casing": false, "sills": true, "chimney": 0.0, "porch": "eave", "front": [BREEZE, STONE, -1][v.randi() % 3], "door": DOOR_FLUSH,
				"walls": ["f7f1e2", "f3d9c6", "cfe6df", "f5e6b8", "f0c9bd", "d6e3ee", "e9efd8"], "roofs": ["f0ebe0", "d9d3c6", "e6e0d4"], "trims": ["ffffff", "5fb0a8", "f0a080"], "doors": ["2f8f94", "e2703a", "e6b13c", "ffffff"]}, true)
		"deco_house":
			r.merge({"roof": GRAVEL, "form": "flat", "over": 0.0, "win": CASEMENT, "big": CASEMENT, "win_w": 1.6, "win_h": 1.3, "casing": false, "chimney": 0.0, "deco": "deco_small", "floor_h": 2.95, "door": DOOR_FLUSH,
				"walls": ["f7f2e8", "f5dccb", "d6eae4", "f8edc6", "f3cfd0", "dfe8f2"], "roofs": ["cfcabe"], "trims": ["6fc3b8", "f08f86", "f2c14e", "7fb2dc"], "doors": ["3f8f88", "d0685c", "3f6fa0"]}, true)
		"tower":
			r.merge({"wall": [CONCRETE, STUCCO][v.randi() % 2], "roof": GRAVEL, "form": "flat", "over": 0.0, "floor_h": 3.0, "chimney": 0.0, "deco": "tower", "casing": false,
				"walls": ["f1ede4", "e4d9c8", "d8cdbd", "f6f2ea", "e6cfc0"], "roofs": ["b0aa9e"], "trims": ["ffffff", "c9b9a4"], "pack": "units"}, true)
		"bungalow":
			r.merge({"wall": [LAP, SHINGLE_W, LAP][a.randi() % 3], "gable_wall": SHINGLE_W, "form": ["gable", "front"][a.randi() % 2], "pitch": 0.48, "over": 0.75, "win": HUNG, "big": HUNG, "win_w": 0.95, "win_h": 1.55, "sill": 0.7, "porch": "deep", "chimney": 0.9, "base": 0.75, "corner": true, "sills": true,
				"walls": ["8a9a7b", "d9c79c", "6f8791", "b9a27c", "e6dcc6", "9c6b4e", "7a8471"], "roofs": ["5a524c", "4d5350", "6a584a"], "doors": ["6b3a22", "8a2f22", "2f4a3c"]}, true)
		"brick_ranch":
			r.merge({"wall": BRICK, "gable_wall": LAP, "form": ["gable", "hip", "cross"][a.randi() % 3], "pitch": 0.4, "over": 0.45, "win": HUNG, "win_w": 1.05, "win_h": 1.35, "shutter": 0.85, "sills": true, "porch": ["shed", "stoop"][a.randi() % 2], "chimney": 0.7, "base": 0.45, "garage": GARAGE,
				"walls": ["94533f", "a3654d", "85493a", "b07d63", "9a7564"], "roofs": ["59544f", "68594e", "4d4f52"], "doors": ["8a1f1c", "1f3a2c", "20314a", "f0ece2"]}, true)
		"cabin":
			r.merge({"wall": [BATTEN, LAP, SHINGLE_W][a.randi() % 3], "gable_wall": BATTEN, "wains": STONE, "roof": [SEAM, SHAKE, ASPHALT][a.randi() % 3], "form": ["gable", "front"][a.randi() % 2], "pitch": 0.7, "over": 0.75, "win": HUNG, "big": SHEET, "win_w": 1.05, "win_h": 1.5, "porch": "deep", "chimney": 1.0, "chim": STONE, "base": 0.8,
				"walls": ["6d5138", "7f5f42", "594636", "8a7258", "75624c", "8c9384"], "roofs": ["6b3b2f", "3f4a42", "57534e", "4a4f55"], "trims": ["d8cba8", "4a3626", "e6ddc8"], "doors": ["7a2f22", "2f4a3c", "4a5f6d"]}, true)
		"shop":
			r.merge({"wall": [STUCCO, BRICK, BLOCK][v.randi() % 3], "roof": GRAVEL, "form": "flat", "over": 0.0, "floor_h": 3.9, "win": SLIDER, "big": STORE, "casing": false, "chimney": 0.0, "deco": "shop", "pack": "units",
				"walls": ["e0d0b4", "cfc0a6", "d9b89a", "bfb3a2", "e8e0d0"], "roofs": ["a39c90"], "trims": ["7a3f2c", "2f5f5a", "b06a2c", "3f4a6a"]}, true)
			if r.wall == BRICK:
				r.walls = ["9c6048", "8a5443", "a87258"]
		"shed":
			r.merge({"form": ["gable", "hip", "flat"][a.randi() % 3], "pitch": 0.35, "over": 0.3, "chimney": 0.0, "win_w": 0.9, "win_h": 0.8, "sill": 1.2, "base": 0.08, "floor_h": 2.5,
				"walls": ["e4d8c0", "d6c4a4", "c8ccba", "ece4d4"], "roofs": ["6a5c4e", "5d5853", "7c6a58"]}, true)
	r.style = style
	var pal := hexes(r.walls)
	# Neighbours walk through the tract palette, so two adjacent houses never share a wall colour.
	var step: int = a.randi() % pal.size()
	var c := pal[(step + index * 2 + index / pal.size()) % pal.size()]
	r.body = Color.from_hsv(fposmod(c.h + v.randf_range(-0.012, 0.012), 1.0), clampf(c.s * v.randf_range(0.8, 1.15), 0, 1), clampf(c.v * v.randf_range(0.93, 1.04), 0, 1))
	pal = hexes(r.roofs)
	r.roof_c = pal[v.randi() % pal.size()]
	pal = hexes(r.trims)
	r.trim = pal[v.randi() % pal.size()]
	pal = hexes(r.doors)
	r.door_c = pal[v.randi() % pal.size()]
	r.clad = {BRICK: Color("9a5f49"), STONE: Color("b7a283"), BLOCK: Color("cfc6b4"), CONCRETE: Color("bdb9b1"), GROOVE: Color("8a6547"), METAL: Color("4a4b4c"), TERRAZZO: Color("e8ddd0"), BREEZE: Color("f3efe6")}
	return r

