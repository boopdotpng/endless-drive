extends RefCounted
## Surface styles for Rio de Janeiro landmarks (UV2.x indexes ROWS).
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE}
## name: [bay, win_w, floor_h, win_h, kind, share_lit, warmth, metallic, roughness, spandrel, flood_r, flood_g, flood_b]
const ROWS := {
	"soapstone":     [1.2, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.64, 1.0, 1.00, 0.92, 0.72],
	"travertine":    [2.4, 0.0, 1.1, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.78, 1.0, 1.00, 0.86, 0.56],
	"granite":       [2.2, 0.0, 1.2, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.88, 1.0, 0.96, 0.84, 0.62],
	"palace_stucco": [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.76, 1.0, 1.00, 0.86, 0.56],
	"pilaster":      [1.5, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.72, 1.0, 1.00, 0.88, 0.60],
	"palace_win":    [3.4, 1.7, 3.8, 2.5, PUNCH,   0.76, 0.96, 0.0, 0.74, 1.0, 1.00, 0.84, 0.50],
	"cable_red":     [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.28, 0.28, 1.0, 1.00, 0.72, 0.54],
	"cable_glass":   [1.6, 1.4, 2.0, 1.6, CURTAIN, 0.92, 0.95, 0.30, 0.08, 0.55, 1.00, 0.86, 0.54],
	"steel":         [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.55, 0.34, 1.0, 0.96, 0.92, 0.84],
	"gold":          [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.86, 0.22, 1.0, 1.00, 0.86, 0.44],
	"wood":          [0.4, 0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.0,  0.66, 1.0, 1.00, 0.80, 0.48],
	"roof":          [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.88, 1.0, 0.96, 0.84, 0.68],
	"boat_hull":     [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.12, 0.22, 1.0, 1.00, 0.92, 0.76],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
