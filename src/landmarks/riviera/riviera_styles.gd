extends RefCounted
## Surface styles for French Riviera landmarks (UV2.x indexes ROWS).
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE}
## name: [bay, win_w, floor_h, win_h, kind, share_lit, warmth, metallic, roughness, spandrel, flood_r, flood_g, flood_b]
const ROWS := {
	"limestone":   [2.4, 0.0, 1.1, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.80, 1.0, 1.00, 0.84, 0.52],
	"fortress":    [2.0, 0.0, 0.9, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.86, 1.0, 1.00, 0.78, 0.44],
	"stucco":      [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.82, 1.0, 1.00, 0.82, 0.50],
	"pilaster":    [1.6, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.76, 1.0, 1.00, 0.86, 0.56],
	"casino_win":  [3.6, 1.8, 5.2, 3.6, PUNCH,   0.78, 0.96, 0.0, 0.76, 1.0, 1.00, 0.84, 0.48],
	"palace_win":  [3.4, 1.5, 4.4, 2.8, PUNCH,   0.52, 0.94, 0.0, 0.82, 1.0, 1.00, 0.80, 0.46],
	"copper":      [0.8, 0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.32, 0.44, 1.0, 0.90, 0.95, 0.82],
	"terracotta":  [0.5, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.0,  0.86, 1.0, 1.00, 0.76, 0.46],
	"gold":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.85, 0.24, 1.0, 1.00, 0.86, 0.42],
	"marble":      [1.8, 0.0, 1.8, 0.0, BLOCK,   0.0,  0.0, 0.04, 0.36, 1.0, 1.00, 0.88, 0.62],
	"roof":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.90, 1.0, 0.95, 0.85, 0.72],
	"yacht_hull":  [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.10, 0.22, 1.0, 1.00, 0.92, 0.76],
	"yacht_teak":  [0.35, 0.0, 1.0, 0.0, SEAM,   0.0,  0.0, 0.0,  0.55, 1.0, 1.00, 0.82, 0.50],
	"yacht_glass": [2.2, 1.9, 2.4, 1.8, CURTAIN, 0.82, 0.92, 0.35, 0.10, 0.55, 1.00, 0.84, 0.52],
	"steel":       [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.45, 0.35, 1.0, 0.96, 0.94, 0.90],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
