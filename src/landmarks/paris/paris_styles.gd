extends RefCounted
## Surface styles for Paris landmarks. UV2.x of every body vertex is an index into ROWS.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE, DIAMOND_GLASS, VAULT_GLASS}
## name: [bay, window w, floor h, window h, kind, share lit at night, warmth 0 cool..1 warm, metallic, roughness,
##        spandrel shade, floodlight rgb]
const ROWS := {
	"stone":         [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.0,  0.84, 1.0, 1.00, 0.82, 0.50],
	"limestone":     [2.4, 0.0, 1.15, 0.0, BLOCK,        0.0,  0.0, 0.0,  0.82, 1.0, 1.00, 0.84, 0.52],
	"granite":       [1.8, 0.0, 0.95, 0.0, BLOCK,        0.0,  0.0, 0.0,  0.86, 1.0, 1.00, 0.82, 0.54],
	"gothic":        [1.4, 0.0, 1.0, 0.0, FLUTE,         0.0,  0.0, 0.0,  0.84, 1.0, 1.00, 0.80, 0.46],
	"palace":        [3.8, 1.7, 5.2, 3.2, PUNCH,         0.48, 0.94, 0.0, 0.82, 1.0, 1.00, 0.84, 0.52],
	"cathedral":     [4.2, 1.6, 7.0, 4.4, PUNCH,         0.38, 0.95, 0.0, 0.84, 1.0, 1.00, 0.82, 0.48],
	"slate":         [0.6, 0.0, 1.0, 0.0, SEAM,          0.0,  0.0, 0.12, 0.56, 1.0, 0.88, 0.86, 0.80],
	"copper":        [1.1, 0.0, 1.0, 0.0, SEAM,          0.0,  0.0, 0.30, 0.50, 1.0, 0.92, 0.88, 0.72],
	"iron_brown":    [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.42, 0.48, 1.0, 1.00, 0.74, 0.30],
	"steel":         [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.38, 0.46, 1.0, 0.96, 0.88, 0.74],
	"gold":          [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.88, 0.24, 1.0, 1.00, 0.82, 0.34],
	"bronze":        [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.65, 0.38, 1.0, 1.00, 0.82, 0.50],
	"obelisk":       [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.08, 0.62, 1.0, 1.00, 0.84, 0.56],
	"roof":          [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.0,  0.92, 1.0, 0.90, 0.85, 0.78],
	"glass_pyramid": [2.2, 0.0, 2.2, 0.0, DIAMOND_GLASS, 0.0,  0.0, 0.45, 0.10, 1.0, 1.00, 0.76, 0.36],
	"glass_vault":   [6.0, 0.0, 2.6, 0.0, VAULT_GLASS,   0.0,  0.0, 0.35, 0.14, 1.0, 1.00, 0.78, 0.40],
	"water_basin":   [1.0, 0.0, 1.0, 0.0, PLAIN,         0.0,  0.0, 0.25, 0.08, 1.0, 0.85, 0.88, 0.95],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
