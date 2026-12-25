extends RefCounted
## Surface styles for the London landmark body shader. UV2.x of every body vertex is an index into ROWS.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE}
## name: [bay, window w, floor h, window h, kind, share lit at night, warmth 0 cool..1 warm, metallic, roughness,
##        spandrel shade, floodlight rgb]
const ROWS := {
	"stone":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.84, 1.0, 1.00, 0.84, 0.56],
	"portland":     [2.2, 0.0, 1.1, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.82, 1.0, 1.00, 0.88, 0.64],
	"granite":      [1.8, 0.0, 0.9, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.88, 1.0, 1.00, 0.82, 0.56],
	"gothic":       [1.4, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.84, 1.0, 1.00, 0.80, 0.44],
	"westminster":  [3.4, 1.5, 4.6, 3.1, PUNCH,   0.46, 0.92, 0.0, 0.84, 1.0, 1.00, 0.80, 0.46],
	"palace":       [3.8, 1.7, 5.0, 3.0, PUNCH,   0.42, 0.94, 0.0, 0.82, 1.0, 1.00, 0.86, 0.60],
	"cathedral":    [4.4, 1.7, 7.2, 4.5, PUNCH,   0.32, 0.95, 0.0, 0.84, 1.0, 1.00, 0.88, 0.62],
	"tower_win":    [2.8, 0.85, 5.2, 2.7, PUNCH,  0.34, 0.92, 0.0, 0.85, 1.0, 1.00, 0.84, 0.54],
	"slate":        [0.55, 0.0, 1.0, 0.0, SEAM,   0.0,  0.0, 0.08, 0.58, 1.0, 0.88, 0.84, 0.78],
	"lead_dome":    [1.1, 0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.25, 0.52, 1.0, 0.95, 0.90, 0.76],
	"steel":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.35, 0.45, 1.0, 0.95, 0.92, 0.88],
	"tower_blue":   [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.20, 0.48, 1.0, 0.78, 0.92, 1.00],
	"paint":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.05, 0.65, 1.0, 1.00, 0.88, 0.70],
	"gold":         [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.82, 0.28, 1.0, 1.00, 0.82, 0.38],
	"bronze":       [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.68, 0.40, 1.0, 1.00, 0.84, 0.56],
	"roof":         [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.94, 1.0, 0.90, 0.85, 0.78],
	"shard_glass":  [1.9, 1.75, 4.0, 3.0, CURTAIN, 0.42, 0.38, 0.45, 0.14, 0.82, 0.82, 0.92, 1.00],
	"gherkin_glass":[2.4, 2.1, 4.1, 2.9, CURTAIN, 0.44, 0.35, 0.40, 0.16, 0.65, 0.88, 0.94, 1.00],
	"city_glass":   [2.2, 1.95, 4.2, 3.1, CURTAIN, 0.46, 0.32, 0.42, 0.15, 0.72, 0.92, 0.94, 1.00],
	"sky_garden":   [2.6, 2.4, 5.2, 4.6, CURTAIN, 0.85, 0.82, 0.30, 0.18, 0.60, 1.00, 0.86, 0.62],
	"shop":         [3.6, 3.2, 4.2, 3.4, CURTAIN, 0.92, 0.68, 0.12, 0.36, 0.48, 1.00, 0.82, 0.58],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
