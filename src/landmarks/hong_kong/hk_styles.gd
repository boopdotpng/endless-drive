extends RefCounted
## Surface styles for the Hong Kong landmark body shader. UV2.x of every body vertex is an index into ROWS.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE, PORTHOLE}
## name: [bay, window w, floor h, window h, kind, share lit at night, warmth 0 cool..1 warm, metallic, roughness,
##        spandrel shade, floodlight rgb]
const ROWS := {
	"stone":          [1.0, 0.0, 1.0, 0.0, PLAIN,    0.0,  0.0, 0.0,  0.82, 1.0, 1.00, 0.86, 0.62],
	"granite":        [2.0, 0.0, 1.0, 0.0, BLOCK,    0.0,  0.0, 0.05, 0.72, 1.0, 1.00, 0.86, 0.66],
	"red_brick":      [1.2, 0.0, 0.45, 0.0, BLOCK,   0.0,  0.0, 0.0,  0.86, 1.0, 1.00, 0.80, 0.52],
	"steel":          [1.0, 0.0, 1.0, 0.0, PLAIN,    0.0,  0.0, 0.48, 0.36, 1.0, 0.90, 0.94, 1.00],
	"dark_steel":     [1.0, 0.0, 1.0, 0.0, PLAIN,    0.0,  0.0, 0.42, 0.42, 1.0, 0.82, 0.90, 1.00],
	"silver_steel":   [1.4, 0.0, 1.0, 0.0, SEAM,     0.0,  0.0, 0.65, 0.26, 1.0, 0.92, 0.96, 1.00],
	"gold_metal":     [1.2, 0.0, 1.0, 0.0, SEAM,     0.0,  0.0, 0.78, 0.26, 1.0, 1.00, 0.86, 0.42],
	"roof":           [1.0, 0.0, 1.0, 0.0, PLAIN,    0.0,  0.0, 0.0,  0.94, 1.0, 0.90, 0.88, 0.82],
	"boc_glass":      [2.2, 2.0, 4.1, 3.1, CURTAIN,  0.48, 0.25, 0.52, 0.12, 0.78, 0.88, 0.95, 1.00],
	"ifc_glass":      [2.1, 1.9, 4.2, 3.1, CURTAIN,  0.50, 0.30, 0.55, 0.12, 0.76, 0.88, 0.96, 1.00],
	"hsbc_glass":     [2.4, 2.2, 3.9, 3.1, CURTAIN,  0.62, 0.42, 0.45, 0.14, 0.72, 0.90, 0.95, 1.00],
	"lippo_glass":    [2.0, 1.85, 3.7, 2.8, CURTAIN, 0.48, 0.28, 0.62, 0.10, 0.68, 0.68, 0.88, 1.00],
	"plaza_gold":     [2.2, 2.0, 4.0, 2.9, CURTAIN,  0.52, 0.68, 0.58, 0.14, 0.78, 1.00, 0.86, 0.45],
	"center_glass":   [2.1, 1.9, 4.1, 3.0, CURTAIN,  0.50, 0.36, 0.50, 0.14, 0.72, 0.88, 0.92, 1.00],
	"jardine_port":   [2.5, 1.75, 3.4, 1.75, PORTHOLE, 0.52, 0.46, 0.25, 0.32, 0.88, 0.96, 0.96, 0.94],
	"peak_glass":     [2.8, 2.5, 4.4, 3.5, CURTAIN,  0.86, 0.82, 0.30, 0.18, 0.64, 1.00, 0.84, 0.52],
	"clock_win":      [2.8, 1.3, 4.2, 2.5, PUNCH,    0.55, 0.92, 0.0,  0.84, 1.0, 1.00, 0.82, 0.48],
	"shop":           [3.2, 2.8, 4.0, 3.2, CURTAIN,  0.90, 0.74, 0.12, 0.36, 0.50, 1.00, 0.80, 0.55],
}

static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
