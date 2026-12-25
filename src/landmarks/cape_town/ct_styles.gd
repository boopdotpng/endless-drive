extends RefCounted
## Surface styles for Cape Town landmarks (UV2.x indexes ROWS).
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE, STRIPE}
## name: [bay, win_w, floor_h, win_h, kind, share_lit, warmth, metallic, roughness, spandrel, flood_r, flood_g, flood_b]
const ROWS := {
	"sandstone":   [2.6, 0.0, 1.2, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.86, 1.0, 1.00, 0.78, 0.46],
	"plaster":     [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.78, 1.0, 1.00, 0.86, 0.58],
	"membrane":    [4.2, 0.0, 1.0, 0.0, FLUTE,   0.0,  0.0, 0.04, 0.38, 1.0, 0.96, 0.97, 1.00],
	"stadium_rib": [1.8, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.35, 0.40, 1.0, 0.95, 0.96, 1.00],
	"lh_stripe":   [3.4, 0.0, 1.0, 0.0, STRIPE,  0.0,  0.0, 0.0,  0.65, 1.0, 1.00, 0.88, 0.62],
	"cable_glass": [3.2, 2.7, 4.2, 3.2, CURTAIN, 0.86, 0.94, 0.35, 0.10, 0.55, 1.00, 0.84, 0.48],
	"pavilion_win":[3.4, 2.4, 4.0, 2.8, PUNCH,   0.85, 0.96, 0.0,  0.72, 1.0, 1.00, 0.80, 0.44],
	"timber":      [0.45,0.0, 1.0, 0.0, SEAM,    0.0,  0.0, 0.0,  0.62, 1.0, 1.00, 0.82, 0.50],
	"steel":       [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.55, 0.34, 1.0, 0.96, 0.94, 0.90],
	"roof":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.88, 1.0, 0.95, 0.85, 0.72],
	"hull":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.08, 0.28, 1.0, 1.00, 0.90, 0.70],
	"turf":        [1.0, 0.0, 1.0, 0.0, PLAIN,   0.0,  0.0, 0.0,  0.92, 1.0, 0.75, 0.95, 0.65],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
