extends RefCounted
## Surface styles for the San Francisco body shader. UV2.x of every body vertex is an index into ROWS.
## Kinds: PUNCH separate windows, STRIP windows and spandrels in vertical bands between piers, CURTAIN glass with mullions,
## BAND horizontal ribbons, PLAIN solid, BLOCK coursed stone or brick, SEAM ribbed metal, tiles or boards, FLUTE soft vertical hollows.
enum {PUNCH, STRIP, CURTAIN, BAND, PLAIN, BLOCK, SEAM, FLUTE}
## name: [bay, window w, floor h, window h, kind, share lit at night, warmth 0 fluorescent..1 tungsten, metallic, roughness,
##        spandrel shade, floodlight rgb]
const ROWS := {
	"stone": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.85, 1, 1.0, 0.86, 0.66],
	"paint": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.7, 1, 1.0, 0.82, 0.58],
	"plaster": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.9, 1, 1.0, 0.85, 0.6],
	"concrete": [4.0, 0, 2.4, 0, BLOCK, 0, 0, 0.0, 0.9, 1, 1.0, 0.82, 0.58],
	"block": [1.8, 0, 0.9, 0, BLOCK, 0, 0, 0.0, 0.88, 1, 1.0, 0.84, 0.62],
	"brickwall": [0.6, 0, 0.3, 0, BLOCK, 0, 0, 0.0, 0.92, 1, 1.0, 0.74, 0.42],
	"metal": [1, 0, 1, 0, PLAIN, 0, 0, 0.7, 0.38, 1, 0.92, 0.96, 1.0],
	"steelwork": [1, 0, 1, 0, PLAIN, 0, 0, 0.1, 0.55, 1, 1.0, 0.80, 0.55],
	"gg": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.62, 1, 0.80, 1.45, 1.35],
	"gg_flute": [1.07, 0, 1, 0, FLUTE, 0, 0, 0.0, 0.62, 1, 0.80, 1.45, 1.35],
	"gg_plate": [3.2, 0, 3.6, 0, BLOCK, 0, 0, 0.0, 0.62, 1, 0.80, 1.45, 1.35],
	"silver": [1, 0, 1, 0, PLAIN, 0, 0, 0.1, 0.55, 1, 0.95, 0.94, 0.90],
	"flute": [1.6, 0, 1, 0, FLUTE, 0, 0, 0.0, 0.85, 1, 1.0, 0.84, 0.6],
	"roof": [1, 0, 1, 0, PLAIN, 0, 0, 0.0, 0.95, 1, 1.0, 0.8, 0.6],
	"tiles": [0.36, 0, 1, 0, SEAM, 0, 0, 0.0, 0.7, 1, 1.0, 0.82, 0.55],
	"slate": [0.6, 0, 1, 0, SEAM, 0, 0, 0.05, 0.6, 1, 1.0, 0.86, 0.64],
	"boards": [0.3, 0, 1, 0, SEAM, 0, 0, 0.0, 0.85, 1, 1.0, 0.78, 0.5],
	"leaf": [0.7, 0, 0.6, 0, BLOCK, 0, 0, 0.0, 1.0, 1, 0.8, 0.9, 0.5],
	"gold": [1, 0, 1, 0, PLAIN, 0, 0, 0.75, 0.32, 1, 1.0, 0.80, 0.42],
	"lobby": [3.0, 2.8, 6.0, 5.4, CURTAIN, 0.9, 0.7, 0.3, 0.3, 0.4, 1.0, 0.8, 0.6],
	"shop": [4.0, 3.6, 4.2, 3.3, CURTAIN, 0.95, 0.6, 0.1, 0.4, 0.5, 1.0, 0.8, 0.6],
	"louver": [1.0, 0, 0.5, 0.25, BAND, 0, 0, 0.3, 0.6, 0.35, 1.0, 0.8, 0.6],
	"pyramid": [1.85, 1.15, 3.95, 1.75, PUNCH, 0.34, 0.3, 0.0, 0.72, 1, 1.0, 0.95, 0.86],
	"bofa": [2.0, 1.15, 4.0, 2.7, STRIP, 0.32, 0.25, 0.15, 0.42, 0.55, 1.0, 0.86, 0.7],
	"embarcadero": [2.9, 1.35, 3.75, 2.45, STRIP, 0.36, 0.25, 0.0, 0.75, 0.62, 1.0, 0.93, 0.8],
	"salesforce": [1.6, 1.5, 4.4, 3.1, CURTAIN, 0.34, 0.25, 0.35, 0.16, 0.95, 0.95, 0.97, 1.0],
	"hotel": [3.3, 1.35, 3.4, 1.9, PUNCH, 0.42, 0.95, 0.0, 0.85, 1, 1.0, 0.84, 0.58],
	"hotel_tall": [2.6, 1.3, 3.2, 1.75, STRIP, 0.42, 0.9, 0.0, 0.8, 0.72, 1.0, 0.86, 0.62],
	"civic": [4.2, 1.6, 7.0, 4.2, PUNCH, 0.42, 0.9, 0.0, 0.85, 1, 1.0, 0.88, 0.68],
	"flats": [3.2, 1.3, 3.3, 2.0, PUNCH, 0.42, 0.95, 0.0, 0.85, 1, 1.0, 0.84, 0.6],
	"works": [3.4, 2.1, 4.0, 2.5, PUNCH, 0.45, 0.95, 0.0, 0.9, 1, 1.0, 0.76, 0.45],
	"prison": [3.6, 1.5, 9.0, 6.0, PUNCH, 0.18, 0.8, 0.0, 0.92, 1, 1.0, 0.82, 0.55],
	"barracks": [3.4, 1.2, 3.6, 1.9, PUNCH, 0.14, 0.9, 0.0, 0.92, 1, 1.0, 0.82, 0.55],
	"glasshouse": [0.75, 0.68, 1.2, 1.12, CURTAIN, 0.0, 0.9, 0.0, 0.25, 1, 1.0, 0.9, 0.75],
	"casemate": [6.2, 0, 5.6, 0, BLOCK, 0, 0, 0.0, 0.92, 1, 1.0, 0.74, 0.42],
	"stand": [6.0, 3.6, 7.5, 4.6, PUNCH, 0.7, 0.9, 0.0, 0.92, 1, 1.0, 0.78, 0.48],
}
static func index(name: String) -> int: return ROWS.keys().find(name)
static func bay(name: String) -> float: return ROWS[name][0]
static func floor_h(name: String) -> float: return ROWS[name][2]
