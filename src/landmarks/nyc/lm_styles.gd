extends RefCounted
## Surface styles for the landmark body shader. UV2.x of every body vertex is an index into ROWS.
## Kinds: PUNCH masonry with separate windows, STRIP windows and dark spandrels in vertical bands between piers,
## CURTAIN glass wall with mullions, BAND horizontal ribbons, PLAIN solid, BLOCK coursed stone, SEAM ribbed metal or tile.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM}
## name: [bay, window w, floor h, window h,  kind, share lit at night, warmth 0 fluorescent..1 tungsten, metallic,
##        roughness, spandrel shade, floodlight rgb]
const ROWS := {
	"stone": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.85, 1, 1.0, 0.86, 0.66],
	"block": [1.5, 0, 0.75, 0, BLOCK, 0, 0, 0.0, 0.88, 1, 1.0, 0.84, 0.62],
	"granite": [2.4, 0, 1.0, 0, BLOCK, 0, 0, 0.0, 0.86, 1, 1.0, 0.74, 0.40],
	"metal": [1, 0, 1, 0, PLAIN, 0, 0, 0.78, 0.34, 1, 0.92, 0.96, 1.0],
	"steelwork": [1, 0, 1, 0, PLAIN, 0, 0, 0.22, 0.54, 1, 1.0, 0.82, 0.54],
	"copper": [0.6, 0, 1, 0, SEAM, 0, 0, 0.24, 0.58, 1, 0.96, 0.94, 0.78],
	"gold": [0.9, 0, 1, 0, SEAM, 0, 0, 0.88, 0.28, 1, 1.0, 0.86, 0.54],
	"roof": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.95, 1, 1.0, 0.8, 0.6],
	"lobby": [3.0, 2.8, 6.0, 5.6, CURTAIN, 1.0, 0.85, 0.3, 0.3, 0.4, 1.0, 0.8, 0.6],
	"shop": [4.0, 3.5, 5.0, 3.6, CURTAIN, 0.8, 0.6, 0.1, 0.4, 0.5, 1.0, 0.8, 0.6],
	"louver": [1.0, 0, 0.5, 0.25, BAND, 0, 0, 0.3, 0.6, 0.35, 1.0, 0.8, 0.6],
	"esb": [2.85, 1.72, 3.72, 2.0, STRIP, 0.30, 0.45, 0.0, 0.8, 0.42, 0.92, 0.96, 1.0],
	"esb_lit": [2.85, 1.72, 3.72, 2.0, STRIP, 0.12, 0.45, 0.0, 0.8, 0.5, 0.92, 0.96, 1.0],
	"chrysler": [2.75, 1.45, 3.62, 1.9, PUNCH, 0.30, 0.5, 0.0, 0.75, 1, 1.0, 0.95, 0.85],
	"chrysler_v": [2.75, 1.75, 3.62, 1.9, STRIP, 0.34, 0.5, 0.0, 0.75, 0.33, 1.0, 0.95, 0.85],
	"nickel": [0.55, 0, 1, 0, SEAM, 0, 0, 0.92, 0.22, 1, 0.90, 0.96, 1.0],
	"wtc": [1.0163, 0.56, 3.66, 2.05, STRIP, 0.42, 0.22, 0.45, 0.42, 0.72, 1.0, 0.85, 0.65],
	"wtc_black": [3.0, 2.7, 3.8, 1.9, BAND, 0.45, 0.25, 0.3, 0.4, 0.5, 1.0, 0.85, 0.65],
	"gothic": [2.2, 1.25, 3.7, 2.35, STRIP, 0.28, 0.55, 0.0, 0.7, 0.72, 1.0, 0.86, 0.62],
	"office30": [2.6, 1.35, 3.6, 1.95, PUNCH, 0.26, 0.5, 0.0, 0.85, 1, 1.0, 0.84, 0.6],
	"brick_apt": [3.4, 1.5, 3.25, 1.8, PUNCH, 0.42, 0.95, 0.0, 0.9, 1, 1.0, 0.82, 0.55],
	"hotel": [3.3, 1.35, 3.6, 2.1, PUNCH, 0.45, 0.95, 0.0, 0.85, 1, 1.0, 0.86, 0.62],
	"rock": [2.75, 1.6, 3.66, 2.0, STRIP, 0.34, 0.4, 0.0, 0.8, 0.5, 1.0, 0.88, 0.68],
	"precast": [1.83, 1.2, 3.85, 1.95, PUNCH, 0.40, 0.25, 0.0, 0.75, 1, 1.0, 0.9, 0.75],
	"citi": [1.5, 1.45, 3.9, 1.95, BAND, 0.42, 0.2, 0.55, 0.33, 1, 1.0, 0.95, 0.88],
	"un_glass": [1.22, 1.13, 3.66, 3.4, CURTAIN, 0.27, 0.25, 0.35, 0.16, 0.6, 1.0, 0.9, 0.8],
	"bronze": [1.42, 1.28, 3.66, 3.3, CURTAIN, 0.50, 0.55, 0.55, 0.3, 0.55, 1.0, 0.8, 0.5],
	"lever": [1.42, 1.32, 3.6, 2.3, CURTAIN, 0.45, 0.2, 0.35, 0.16, 0.85, 1.0, 0.9, 0.8],
	"ribbon": [1.6, 1.6, 3.9, 2.2, BAND, 0.35, 0.3, 0.0, 0.7, 1, 1.0, 0.85, 0.65],
	"arcade": [3.3, 2.2, 5.0, 3.9, PUNCH, 0.8, 0.9, 0.0, 0.8, 0.5, 1.0, 0.85, 0.65],
	"wfc_granite": [2.4, 1.35, 3.85, 2.05, PUNCH, 0.38, 0.35, 0.05, 0.76, 1, 1.0, 0.86, 0.64],
	"wfc_glass": [2.4, 1.95, 3.85, 2.55, CURTAIN, 0.42, 0.32, 0.45, 0.16, 0.72, 1.0, 0.90, 0.72],
	"wfc_copper": [0.65, 0, 1.0, 0, SEAM, 0, 0, 0.32, 0.52, 1, 0.94, 0.96, 0.82],
	"deco_brick": [3.2, 1.55, 3.30, 1.85, PUNCH, 0.46, 0.95, 0.0, 0.86, 1, 1.0, 0.82, 0.52],
}
static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
