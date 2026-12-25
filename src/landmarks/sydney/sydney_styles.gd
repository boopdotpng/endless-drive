extends RefCounted
## Surface styles for the Sydney landmark body shader. UV2.x of every body vertex is an index into ROWS.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE, CHEVRON}
## name: [bay, window w, floor h, window h, kind, share lit at night, warmth 0 cool..1 warm, metallic, roughness,
##        spandrel shade, floodlight rgb]
const ROWS := {
	"opera_shell":   [1.6, 0.0, 2.2, 0.0, CHEVRON, 0.0,  0.0, 0.06, 0.24, 1.0, 1.00, 0.92, 0.74],
	"opera_rib":     [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.02, 0.42, 1.0, 1.00, 0.90, 0.70],
	"opera_glass":   [2.0, 1.75, 4.4, 3.8, CURTAIN, 0.78, 0.92, 0.28, 0.14, 0.55, 1.00, 0.84, 0.52],
	"sandstone":     [2.2, 0.0, 1.0, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.80, 1.0, 1.00, 0.86, 0.58],
	"granite":       [2.0, 0.0, 1.0, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.84, 1.0, 1.00, 0.86, 0.62],
	"pylon_flute":   [1.6, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.80, 1.0, 1.00, 0.88, 0.66],
	"bridge_steel":  [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.42, 0.46, 1.0, 0.95, 0.90, 0.82],
	"tower_gold":    [1.4, 0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.86, 0.24, 1.0, 1.00, 0.84, 0.40],
	"tower_turret":  [2.2, 1.85, 3.8, 2.8, CURTAIN, 0.88, 0.82, 0.58, 0.18, 0.65, 1.00, 0.84, 0.44],
	"concrete":      [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.86, 1.0, 0.96, 0.92, 0.84],
	"crown_glass":   [2.1, 1.9, 3.8, 3.0, CURTAIN, 0.48, 0.42, 0.48, 0.12, 0.78, 0.86, 0.94, 1.00],
	"crown_fin":     [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.65, 0.28, 1.0, 0.96, 0.94, 0.90],
	"carnival":      [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.08, 0.56, 1.0, 1.00, 0.82, 0.48],
	"sand":          [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.94, 1.0, 1.00, 0.92, 0.74],
	"terracotta":    [0.7, 0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.0,  0.76, 1.0, 1.00, 0.84, 0.62],
	"roof":          [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.92, 1.0, 0.90, 0.86, 0.80],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
