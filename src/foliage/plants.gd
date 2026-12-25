class_name Plants
## The one plant kit. Every world plants from here, so a tree looks like the same painter's tree everywhere.
##
##   Plants.prepare()                                   once, main thread, before anything else
##   var buf := PackedFloat32Array()
##   Plants.put(buf, x, y, z, scale, yaw)               x, y, z relative to the tile; y = ground
##   var tile := Plants.place("plane", buf)             any thread; 16 floats per plant, as in MultiMesh.buffer
##   tile.position = tile_corner; add_child(tile)       main thread; queue_free() it like any node
##
## place() sorts a tile (64 to 256 m wide is best) into the whole chain by itself: painted mesh, light mesh (which also
## casts the shadow), far card; each plant cross-fades by its own distance, so nothing pops. Trunks are solid near the car
## without any further work (plant_trunks.gd). Existing MultiMesh buffers with custom data can be passed as they are.
## Options: {"view": metres, "shadow": true, "solid": true, "stride": 16 or 12, "scale": 1.0, "set": ""}
## Heights at scale 1 are in SPECIES (h). Plants.scale_for("maple", 12.0) gives the scale for a 12 m maple.
## Seasons: Plants.set_season(1.0) turns deciduous trees everywhere; -1 blossom, 0 summer, 1 peak autumn, 2 bare.
## Grass: Plants.grass_material(dry, green) with Plants.grass_mesh(); instances of about 1 m, INSTANCE_CUSTOM.x dry..green.
## After changing a shape here or in plant_build.gd: tools/run.sh gpu res://tests/foliage_bake.tscn (repaints the far cards).

const DIR := "res://src/foliage/"
const VARIANTS := 4
const B := preload("res://src/foliage/plant_build.gd")
const Tile := preload("res://src/foliage/plant_tile.gd")
const NEAR_CELL := 32.0
const MID_CELL := 64.0

## shape, h height, r trunk radius (metres). dark / light: linear leaf colours. See plant_build.gd for the rest.
static var SPECIES := {
	# ---- conifers
	"redwood": {"shape": "conifer", "h": 30.0, "r": 0.62, "w": 5.0, "bole": 0.13, "step": 0.98, "whorl": 6, "droop": 0.42, "taper": 0.66, "ragged": 1.0, "cells": [8, 7], "fill": 0.34, "flare": 1.9, "ferns": true,
		"dark": Color(0.012, 0.030, 0.016), "light": Color(0.085, 0.150, 0.050), "wood": Color(0.17, 0.075, 0.042), "stiff": 1.6, "vary": 0.4, "glow": 0.25},
	"spruce": {"shape": "conifer", "h": 18.0, "r": 0.27, "w": 3.1, "bole": 0.07, "step": 0.78, "whorl": 6, "droop": 0.34, "taper": 0.85, "cells": [8, 7], "fill": 0.36, "ferns": true,
		"dark": Color(0.010, 0.026, 0.020), "light": Color(0.062, 0.118, 0.066), "wood": Color(0.10, 0.075, 0.060), "stiff": 1.4, "vary": 0.4, "glow": 0.2},
	"white_pine": {"shape": "conifer", "h": 19.0, "r": 0.32, "w": 4.0, "bole": 0.26, "step": 1.35, "whorl": 5, "droop": -0.12, "taper": 0.55, "ragged": 1.0, "cells": [9, 9], "broad": 0.42, "fill": 0.52,
		"dark": Color(0.014, 0.034, 0.022), "light": Color(0.095, 0.155, 0.078), "wood": Color(0.11, 0.085, 0.07), "glow": 0.3},
	"aus_pine": {"shape": "conifer", "h": 19.0, "r": 0.30, "w": 3.4, "bole": 0.16, "step": 1.25, "whorl": 4, "droop": -0.25, "taper": 0.5, "ragged": 1.0, "cells": [9, 9], "broad": 0.46, "fill": 0.55,
		"dark": Color(0.028, 0.045, 0.026), "light": Color(0.150, 0.185, 0.095), "wood": Color(0.15, 0.115, 0.09), "stiff": 0.7, "glow": 0.5},
	"monterey_cypress": {"shape": "broad", "h": 11.5, "r": 0.46, "w": 7.2, "bole": 0.44, "outline": "flat", "puffs": 13, "puff": 2.1, "squash": 0.36, "cards": 9, "card": 1.55, "tall": 0.62, "cells": [7], "lean": 0.16, "bend": 1.6, "crook": 0.16, "rise": 0.55, "wood_shade": 0.75, "core": false,
		"dark": Color(0.010, 0.026, 0.014), "light": Color(0.080, 0.128, 0.042), "wood": Color(0.20, 0.165, 0.135), "stiff": 1.8, "vary": 0.35, "glow": 0.2},
	"italian_cypress": {"shape": "column", "h": 7.0, "r": 0.10, "w": 0.62, "cells": [7], "solid": 0.16,
		"dark": Color(0.010, 0.026, 0.014), "light": Color(0.062, 0.112, 0.042), "wood": Color(0.13, 0.10, 0.08), "glow": 0.15},
	# ---- broadleaf
	"live_oak": {"shape": "broad", "h": 9.5, "r": 0.42, "w": 6.8, "bole": 0.24, "outline": "dome", "puffs": 14, "puff": 2.3, "cards": 9, "card": 1.35, "cells": [1, 1, 0], "bend": 1.3, "crook": 0.18, "rise": 0.6, "lean": 0.05,
		"dark": Color(0.018, 0.034, 0.012), "light": Color(0.120, 0.150, 0.045), "wood": Color(0.13, 0.11, 0.095), "vary": 0.35, "glow": 0.3},
	"eucalyptus": {"shape": "broad", "h": 21.0, "r": 0.42, "w": 5.4, "bole": 0.38, "outline": "loose", "puffs": 13, "puff": 2.3, "squash": 1.0, "cards": 9, "card": 1.65, "tall": 1.15, "cells": [4], "bend": 1.0, "crook": 0.12, "rise": 1.2, "lean": 0.05, "core": false, "wood_shade": 0.95,
		"dark": Color(0.032, 0.050, 0.030), "light": Color(0.170, 0.205, 0.105), "wood": Color(0.46, 0.39, 0.31), "bark": 3.0, "stiff": 0.8, "glow": 0.6},
	"plane": {"shape": "broad", "h": 13.5, "r": 0.27, "w": 4.6, "bole": 0.27, "outline": "oval", "puffs": 12, "puff": 2.1, "cards": 9, "card": 1.35, "cells": [2, 0], "falls": 1.0,
		"dark": Color(0.026, 0.052, 0.014), "light": Color(0.150, 0.215, 0.050), "wood": Color(0.25, 0.235, 0.18), "bark": 2.0, "fall_a": Color(0.42, 0.27, 0.05), "fall_b": Color(0.32, 0.16, 0.045), "glow": 0.65},
	"honey_locust": {"shape": "broad", "h": 11.0, "r": 0.17, "w": 4.6, "bole": 0.32, "outline": "vase", "puffs": 12, "puff": 1.8, "squash": 0.6, "cards": 8, "card": 1.45, "cells": [3], "falls": 1.0, "rise": 1.0, "core": false,
		"dark": Color(0.045, 0.075, 0.016), "light": Color(0.215, 0.275, 0.060), "wood": Color(0.12, 0.10, 0.085), "fall_a": Color(0.58, 0.42, 0.05), "fall_b": Color(0.50, 0.33, 0.04), "glow": 0.9},
	"ginkgo": {"shape": "broad", "h": 12.0, "r": 0.19, "w": 3.1, "bole": 0.24, "outline": "cone", "puffs": 13, "puff": 1.55, "cards": 8, "card": 1.10, "cells": [5], "falls": 1.0, "rise": 0.9,
		"dark": Color(0.042, 0.075, 0.018), "light": Color(0.195, 0.265, 0.062), "wood": Color(0.17, 0.15, 0.125), "fall_a": Color(0.66, 0.46, 0.04), "fall_b": Color(0.62, 0.40, 0.03), "glow": 0.85},
	"willow_oak": {"shape": "broad", "h": 16.0, "r": 0.44, "w": 6.6, "bole": 0.23, "outline": "oval", "puffs": 15, "puff": 2.5, "cards": 9, "card": 1.55, "cells": [23, 0], "falls": 1.0,
		"dark": Color(0.022, 0.044, 0.012), "light": Color(0.135, 0.190, 0.045), "wood": Color(0.13, 0.115, 0.10), "fall_a": Color(0.40, 0.23, 0.05), "fall_b": Color(0.30, 0.13, 0.04), "glow": 0.5},
	"maple": {"shape": "broad", "h": 14.0, "r": 0.28, "w": 4.9, "bole": 0.22, "outline": "oval", "puffs": 14, "puff": 2.1, "cards": 9, "card": 1.35, "cells": [2], "falls": 1.0,
		"dark": Color(0.022, 0.048, 0.012), "light": Color(0.130, 0.200, 0.042), "wood": Color(0.14, 0.125, 0.11), "fall_a": Color(0.58, 0.22, 0.035), "fall_b": Color(0.42, 0.055, 0.030), "vary": 0.6, "glow": 0.65},
	"tulip_poplar": {"shape": "broad", "h": 21.0, "r": 0.34, "w": 4.5, "bole": 0.30, "outline": "oval", "puffs": 15, "puff": 2.2, "cards": 9, "card": 1.45, "cells": [2, 0], "falls": 1.0, "rise": 1.0,
		"dark": Color(0.030, 0.056, 0.014), "light": Color(0.160, 0.225, 0.050), "wood": Color(0.16, 0.145, 0.125), "fall_a": Color(0.60, 0.40, 0.05), "fall_b": Color(0.46, 0.25, 0.04), "vary": 0.6, "glow": 0.65},
	"zelkova": {"shape": "broad", "h": 13.0, "r": 0.25, "w": 5.2, "bole": 0.25, "outline": "vase", "puffs": 14, "puff": 1.95, "cards": 9, "card": 1.25, "cells": [23, 1], "falls": 1.0, "rise": 1.3,
		"dark": Color(0.028, 0.052, 0.014), "light": Color(0.150, 0.215, 0.052), "wood": Color(0.16, 0.145, 0.13), "fall_a": Color(0.50, 0.25, 0.045), "fall_b": Color(0.36, 0.11, 0.035), "glow": 0.6},
	"cherry": {"shape": "broad", "h": 7.5, "r": 0.20, "w": 4.6, "bole": 0.24, "outline": "dome", "puffs": 13, "puff": 1.7, "cards": 9, "card": 1.05, "cells": [6], "falls": 1.0, "bend": 1.2, "crook": 0.14, "rise": 0.8,
		"dark": Color(0.028, 0.050, 0.014), "light": Color(0.140, 0.195, 0.050), "wood": Color(0.105, 0.075, 0.065), "flower": Color(0.90, 0.60, 0.68), "blooms": -0.5, "fall_a": Color(0.55, 0.20, 0.04), "fall_b": Color(0.42, 0.10, 0.04), "glow": 0.7},
	"jacaranda": {"shape": "broad", "h": 9.5, "r": 0.24, "w": 5.4, "bole": 0.30, "outline": "vase", "puffs": 13, "puff": 1.85, "squash": 0.65, "cards": 9, "card": 1.25, "cells": [6, 6, 3], "bend": 1.2, "crook": 0.15, "core": false,
		"dark": Color(0.035, 0.060, 0.020), "light": Color(0.170, 0.220, 0.070), "wood": Color(0.15, 0.125, 0.105), "flower": Color(0.36, 0.24, 0.72), "glow": 0.7},
	"ficus": {"shape": "broad", "h": 8.0, "r": 0.24, "w": 3.7, "bole": 0.30, "outline": "round", "puffs": 12, "puff": 1.75, "cards": 10, "card": 0.98, "cells": [1],
		"dark": Color(0.016, 0.036, 0.012), "light": Color(0.105, 0.160, 0.045), "wood": Color(0.23, 0.205, 0.175), "vary": 0.3, "glow": 0.35},
	"mesquite": {"shape": "broad", "h": 5.0, "r": 0.15, "w": 3.6, "bole": 0.20, "outline": "dome", "puffs": 10, "puff": 1.35, "cards": 7, "card": 1.0, "cells": [3], "stems": 3, "bend": 1.4, "crook": 0.2, "core": false,
		"dark": Color(0.045, 0.062, 0.022), "light": Color(0.200, 0.225, 0.080), "wood": Color(0.115, 0.085, 0.07), "glow": 0.6},
	"garden_tree": {"shape": "broad", "h": 5.2, "r": 0.10, "w": 2.1, "bole": 0.32, "outline": "round", "puffs": 9, "puff": 1.05, "cards": 8, "card": 0.70, "cells": [0, 1],
		"dark": Color(0.024, 0.048, 0.014), "light": Color(0.140, 0.200, 0.050), "wood": Color(0.17, 0.145, 0.12), "glow": 0.55},
	"sapling": {"shape": "broad", "h": 4.6, "r": 0.045, "w": 1.5, "bole": 0.25, "outline": "oval", "puffs": 6, "puff": 0.85, "cards": 5, "card": 0.66, "cells": [0, 2], "falls": 1.0, "solid": 0.0,
		"dark": Color(0.030, 0.058, 0.014), "light": Color(0.165, 0.230, 0.050), "wood": Color(0.12, 0.10, 0.085), "fall_a": Color(0.56, 0.30, 0.04), "fall_b": Color(0.40, 0.08, 0.03), "vary": 0.6, "glow": 0.75},
	# ---- palms
	"coconut": {"shape": "palm", "h": 9.5, "r": 0.17, "len": 4.1, "fronds": 21, "lean": 0.17, "droop": 1.45, "high": 1.2, "low": -0.75, "broad": 0.19, "fruit": "nuts",
		"dark": Color(0.026, 0.056, 0.014), "light": Color(0.180, 0.235, 0.050), "wood": Color(0.27, 0.225, 0.175), "flower": Color(0.20, 0.17, 0.05), "bark": 1.0, "glow": 0.75, "stiff": 0.7},
	"fan_palm": {"shape": "palm", "fan": true, "h": 21.0, "r": 0.19, "len": 1.45, "fronds": 38, "lean": 0.02, "high": 1.35, "low": -0.75, "bulge": 0.9, "skirt": 18, "skirt_len": 1.9,
		"dark": Color(0.026, 0.050, 0.016), "light": Color(0.150, 0.205, 0.060), "wood": Color(0.25, 0.215, 0.175), "flower": Color(0.36, 0.245, 0.125), "bark": 1.0, "glow": 0.5, "stiff": 1.2},
	"date_palm": {"shape": "palm", "h": 9.0, "r": 0.27, "len": 3.9, "fronds": 34, "lean": 0.01, "droop": 1.15, "high": 1.35, "low": -0.45, "broad": 0.125, "fold": 0.6, "bulge": 0.35, "thin": 0.92, "fruit": "dates",
		"dark": Color(0.030, 0.050, 0.022), "light": Color(0.155, 0.190, 0.080), "wood": Color(0.20, 0.150, 0.105), "flower": Color(0.62, 0.30, 0.06), "bark": 1.0, "glow": 0.5},
	"royal_palm": {"shape": "palm", "column": true, "h": 12.5, "r": 0.27, "len": 3.9, "fronds": 16, "lean": 0.005, "droop": 1.5, "high": 1.3, "low": -0.25, "broad": 0.21,
		"dark": Color(0.024, 0.056, 0.014), "light": Color(0.150, 0.225, 0.055), "wood": Color(0.46, 0.43, 0.39), "glow": 0.65},
	"sabal": {"shape": "palm", "fan": true, "h": 7.5, "r": 0.20, "len": 1.75, "fronds": 32, "lean": 0.02, "high": 1.3, "low": -0.9, "bulge": 0.2, "thin": 0.95, "skirt": 6, "skirt_len": 0.3,
		"dark": Color(0.028, 0.054, 0.018), "light": Color(0.155, 0.215, 0.068), "wood": Color(0.22, 0.19, 0.155), "flower": Color(0.33, 0.24, 0.13), "bark": 1.0, "glow": 0.55},
	"palmetto": {"shape": "palm", "fan": true, "h": 0.35, "r": 0.12, "len": 1.15, "fronds": 18, "high": 1.3, "low": 0.0, "solid": 0.0,
		"dark": Color(0.030, 0.056, 0.020), "light": Color(0.160, 0.215, 0.075), "wood": Color(0.2, 0.17, 0.13), "glow": 0.55},
	# ---- bushes and ground plants
	"rhododendron": {"shape": "bush", "h": 2.2, "r": 0.0, "w": 1.6, "puffs": 17, "card": 0.62, "cells": [10], "bloom": 0.22, "blooms": 0.3, "stalks": 4, "tufts": 3,
		"dark": Color(0.014, 0.034, 0.014), "light": Color(0.085, 0.140, 0.045), "wood": Color(0.11, 0.085, 0.07), "flower": Color(0.62, 0.24, 0.46), "glow": 0.3},
	"mangrove": {"shape": "bush", "h": 3.8, "r": 0.0, "w": 2.3, "puffs": 20, "card": 0.95, "cells": [10, 10, 1], "stalks": 5, "roots": 10,
		"dark": Color(0.018, 0.040, 0.014), "light": Color(0.115, 0.180, 0.045), "wood": Color(0.17, 0.11, 0.085), "glow": 0.45},
	"shrub": {"shape": "bush", "h": 1.35, "r": 0.0, "w": 1.05, "puffs": 13, "card": 0.46, "cells": [1, 0], "tufts": 3,
		"dark": Color(0.022, 0.044, 0.014), "light": Color(0.130, 0.185, 0.050), "wood": Color(0.12, 0.10, 0.08), "glow": 0.45},
	"flowering_shrub": {"shape": "bush", "h": 1.4, "r": 0.0, "w": 1.1, "puffs": 14, "card": 0.46, "cells": [1], "bloom": 0.55, "tufts": 3,
		"dark": Color(0.024, 0.046, 0.014), "light": Color(0.130, 0.185, 0.050), "wood": Color(0.12, 0.10, 0.08), "flower": Color(0.78, 0.15, 0.40), "glow": 0.55},
	"scrub": {"shape": "bush", "h": 1.5, "r": 0.0, "w": 1.35, "puffs": 13, "card": 0.62, "cells": [1, 3, 7], "tufts": 4,
		"dark": Color(0.045, 0.055, 0.026), "light": Color(0.190, 0.200, 0.085), "wood": Color(0.14, 0.11, 0.085), "glow": 0.35, "vary": 0.7},
	"creosote": {"shape": "crossed", "h": 1.35, "r": 0.0, "w": 0.85, "leaves": 4, "cells": [15],
		"dark": Color(0.060, 0.062, 0.022), "light": Color(0.250, 0.245, 0.085), "wood": Color(0.13, 0.10, 0.08), "glow": 0.4, "vary": 0.6},
	"fern": {"shape": "crossed", "h": 0.62, "r": 0.0, "w": 0.52, "leaves": 3, "cells": [19], "falls": 0.0,
		"dark": Color(0.026, 0.058, 0.014), "light": Color(0.150, 0.225, 0.050), "glow": 0.6},
	"reeds": {"shape": "crossed", "h": 1.5, "r": 0.0, "w": 0.75, "leaves": 4, "cells": [17, 16],
		"dark": Color(0.060, 0.060, 0.024), "light": Color(0.300, 0.260, 0.110), "glow": 0.5},
	"hedge": {"shape": "hedge", "h": 1.0, "r": 0.0, "w": 0.36, "cells": [1],
		"dark": Color(0.018, 0.040, 0.012), "light": Color(0.110, 0.170, 0.042), "glow": 0.35, "vary": 0.2},
	"flowering_hedge": {"shape": "hedge", "h": 1.0, "r": 0.0, "w": 0.38, "cells": [1], "bloom": 0.45,
		"dark": Color(0.020, 0.042, 0.012), "light": Color(0.120, 0.175, 0.045), "flower": Color(0.80, 0.14, 0.38), "glow": 0.45, "vary": 0.2},
	# ---- desert
	"joshua": {"shape": "joshua", "h": 4.6, "r": 0.20, "cells": [22],
		"dark": Color(0.045, 0.060, 0.026), "light": Color(0.200, 0.225, 0.100), "wood": Color(0.19, 0.145, 0.105), "flower": Color(0.28, 0.21, 0.12), "glow": 0.3, "stiff": 3.0},
	"saguaro": {"shape": "cactus", "h": 6.0, "r": 0.24, "dark": Color(0.05, 0.07, 0.03), "light": Color(0.18, 0.21, 0.09), "wood": Color(0.115, 0.150, 0.068), "bark": 4.0, "stiff": 9.0},
	"agave": {"shape": "agave", "h": 0.85, "r": 0.0, "w": 0.85,
		"dark": Color(0.050, 0.085, 0.060), "light": Color(0.215, 0.290, 0.205), "glow": 0.15, "stiff": 9.0},
}

static var _lock := Mutex.new()
static var _mesh := {}               ## "name:variant:detail" -> ArrayMesh
static var _box := {}                ## name -> [atlas cell, width, height, sink] of the far card
static var _mats := {}               ## set -> name -> [near, mid, card]
static var _tex := {}
static var _ready := false

# ---------------------------------------------------------------- setup

static func prepare(which := "") -> void:
	if not _ready:
		_ready = true
		CityMaterials.ensure_globals()
		RenderingServer.global_shader_parameter_add(&"plant_season", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 0, 1000, 0))
		_tex.leaves = texture("leaves.png")
		_tex.noise = load("res://src/atmosphere/textures/noise.res")
		if FileAccess.file_exists(DIR + "textures/cards.json"):
			_box = JSON.parse_string(FileAccess.get_file_as_string(DIR + "textures/cards.json"))
			_tex.cards = texture("cards.png")
			_tex.cards_n = texture("cards_n.png")
		for name: String in SPECIES:
			var p: Dictionary = SPECIES[name]
			p.name = name
			p.near = clampf(p.h * 3.4, 14.0, 46.0)
			p.mid = clampf(p.h * 8.5, 40.0, 105.0)
	if not _mats.has(which):
		var out := {}
		for name: String in SPECIES:
			out[name] = make_materials(name, "_" + which if which != "" else "")
		_mats[which] = out

## The imported texture, or the picture itself when it was only just repainted.
static func texture(file: String) -> Texture2D:
	if ResourceLoader.exists(DIR + "textures/" + file):
		var t: Texture2D = load(DIR + "textures/" + file)
		if t:
			return t
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + "textures/" + file))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

## [near, mid, card] for one species. suffix picks other shader files, e.g. "_aerial".
static func make_materials(name: String, suffix := "") -> Array:
	var p: Dictionary = SPECIES[name]
	var out := []
	for lod in 3:
		var m := ShaderMaterial.new()
		m.shader = load(DIR + "shaders/%s%s.gdshader" % ["plant_card" if lod == 2 else "plant_mesh", suffix])
		_paint(m, p)
		var a: float = p.near
		var b: float = p.mid
		if lod == 0:
			m.set_shader_parameter("lod_out", Vector2(a * 0.82, a))
		elif lod == 1:
			m.set_shader_parameter("lod_in", Vector2(a * 0.82, a))
			m.set_shader_parameter("lod_out", Vector2(b * 0.84, b))
		else:
			m.set_shader_parameter("lod_in", Vector2(b * 0.84, b))
			if _box.has(name):
				var q: Array = _box[name]
				m.set_shader_parameter("cards", _tex.cards)
				m.set_shader_parameter("cards_n", _tex.cards_n)
				m.set_shader_parameter("first", float(q[0]))
				m.set_shader_parameter("card", Vector2(q[1], q[2]))
				m.set_shader_parameter("sink", float(q[3]))
				m.set_shader_parameter("grid", Vector2(_box["_grid"][0], _box["_grid"][1]))
		out.append(m)
	return out

static func _paint(m: ShaderMaterial, p: Dictionary) -> void:
	var rgb := func(c: Color) -> Vector3: return Vector3(c.r, c.g, c.b)
	m.set_shader_parameter("c_dark", rgb.call(p.dark))
	m.set_shader_parameter("c_light", rgb.call(p.light))
	for e: Array in [["wood", "c_wood"], ["flower", "c_flower"], ["fall_a", "c_fall_a"], ["fall_b", "c_fall_b"]]:
		if p.has(e[0]):
			m.set_shader_parameter(e[1], rgb.call(p[e[0]]))
	for e: Array in [["falls", "falls", 0.0], ["blooms", "blooms", 9.0], ["vary", "vary", 0.5], ["glow", "translucent", 0.5], ["bark", "bark_style", 0.0], ["stiff", "stiff", 1.0]]:
		m.set_shader_parameter(e[1], float(p.get(e[0], e[2])))
	m.set_shader_parameter("leaves", _tex.leaves)
	m.set_shader_parameter("noise_tex", _tex.noise)

## One material of a set, to change a uniform for one world: material("date_palm", 0).set_shader_parameter("fairy", 1.0).
static func material(name: String, lod: int, which := "") -> ShaderMaterial:
	return _mats[which][name][lod]

static func set_parameter(which: String, key: String, value: Variant) -> void:
	for name: String in _mats.get(which, {}):
		for m: ShaderMaterial in _mats[which][name]:
			m.set_shader_parameter(key, value)

static func set_season(s: float, per_metre := 0.0, middle := 1000.0) -> void:
	if _ready:
		RenderingServer.global_shader_parameter_set(&"plant_season", Vector4(s, per_metre, middle, 0))

static func height(name: String) -> float:
	return SPECIES[name].h

static func scale_for(name: String, metres: float) -> float:
	return metres / float(SPECIES[name].h)

# ---------------------------------------------------------------- meshes

## detail 0 near, 1 mid. Any thread, after prepare().
static func mesh(name: String, variant := 0, detail := 0) -> ArrayMesh:
	var key := "%s:%d:%d" % [name, variant % VARIANTS, detail]
	_lock.lock()
	var m: ArrayMesh = _mesh.get(key)
	if m == null:
		var b := B.mesh(SPECIES[name], variant % VARIANTS, detail)
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.arrays())
		m.surface_set_material(0, _mats[""][name][detail])
		# Cards turn to the viewer, so the box allows for every direction.
		m.custom_aabb = AABB(Vector3(-b.reach, -1.0, -b.reach), Vector3(b.reach * 2.0, b.top + 1.5, b.reach * 2.0))
		_mesh[key] = m
	_lock.unlock()
	return m

static func card(name: String) -> ArrayMesh:
	if not _box.has(name):
		return null
	_lock.lock()
	var m: ArrayMesh = _mesh.get(name)
	if m == null:
		var q: Array = _box[name]
		var w: float = q[1] * 0.5
		var h: float = q[2]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w, h, 0), Vector3(w, h, 0), Vector3(w, 0, 0), Vector3(-w, 0, 0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, _mats[""][name][2])
		m.custom_aabb = AABB(Vector3(-w, -1.0, -w), Vector3(w * 2.0, h + 1.0, w * 2.0))
		_mesh[name] = m
	_lock.unlock()
	return m

# ---------------------------------------------------------------- planting

static func hash3(x: int, z: int, s: int) -> float:
	var v := (x * 374761393 + z * 668265263 + s * 974634777) & 0xffffffff
	v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
	return ((v ^ (v >> 16)) & 0xffffff) / 16777216.0

## Appends one plant to a buffer. tall stretches the height only.
static func put(buf: PackedFloat32Array, x: float, y: float, z: float, scale := 1.0, yaw := 0.0, tall := 1.0) -> void:
	var c := cos(yaw) * scale
	var s := sin(yaw) * scale
	buf.append_array(PackedFloat32Array([c, 0, s, x, 0, scale * tall, 0, y, -s, 0, c, z, 0, 0, 0, 0]))

static func put_xform(buf: PackedFloat32Array, t: Transform3D) -> void:
	var b := t.basis
	buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z, 0, 0, 0, 0]))

## One tile of one species, ready to add to the scene. See the top of this file.
static func place(name: String, buf: PackedFloat32Array, opts := {}) -> Node3D:
	var p: Dictionary = SPECIES[name]
	var which: String = opts.get("set", "")
	var stride: int = opts.get("stride", 16)
	var grow: float = opts.get("scale", 1.0)
	var shadow: bool = opts.get("shadow", p.h > 1.2)
	var far: float = opts.get("view", clampf(p.h * 110.0, 90.0, 2300.0))
	var tile := Tile.new()
	tile.name = name
	var count := buf.size() / stride
	if count == 0:
		return tile
	var solid: float = p.get("solid", p.r) if opts.get("solid", true) else 0.0
	# Sort into cells. Neighbours in a thin cell share a shape, so street trees do not cost a draw call each.
	var mids := {}
	for i in count:
		var o := i * stride
		var key := Vector2i(floori(buf[o + 3] / MID_CELL), floori(buf[o + 11] / MID_CELL))
		if not mids.has(key):
			mids[key] = PackedInt32Array()
		mids[key].append(i)
	var all := PackedFloat32Array()
	all.resize(count * 16)
	for key: Vector2i in mids:
		var list: PackedInt32Array = mids[key]
		var kinds := 1 if list.size() <= 10 else (2 if list.size() <= 24 else VARIANTS)
		var first := int(hash3(key.x, key.y, hash(name) & 0xffff) * VARIANTS)
		var dense := list.size() > 20
		var near := {}
		var mid := {}
		for i in list:
			var o := i * stride
			var x := buf[o + 3]
			var z := buf[o + 11]
			var v := (first + int(hash3(roundi(x * 4.0), roundi(z * 4.0), 3) * kinds)) % VARIANTS
			var w := i * 16
			for k in 12:
				all[w + k] = buf[o + k] * (grow if k % 4 != 3 else 1.0)
			all[w + 15] = (v + 1) / 8.0
			var row := all.slice(w, w + 16)
			if not mid.has(v):
				mid[v] = PackedFloat32Array()
			mid[v].append_array(row)
			var nk := Vector3i(floori(x / NEAR_CELL), floori(z / NEAR_CELL), v) if dense else Vector3i(key.x, key.y, v)
			if not near.has(nk):
				near[nk] = PackedFloat32Array()
			near[nk].append_array(row)
			if solid > 0.0:
				var size := Vector3(all[w], all[w + 4], all[w + 8]).length()
				tile.add_trunk(x, buf[o + 7], z, maxf(solid * size * 1.12, 0.07))
		for nk: Vector3i in near:
			_group(tile, mesh(name, nk.z, 0), near[nk], _mats[which][name][0], p.near, false)
		for v: int in mid:
			_group(tile, mesh(name, v, 1), mid[v], _mats[which][name][1], minf(p.mid, far), shadow)
	var q := card(name)
	if q and far > p.mid:
		var mi := _group(tile, q, all, _mats[which][name][2], far, shadow and p.h > 4.0)
		mi.visibility_range_end_margin = 0.0
	return tile

## Several species in one buffer, changing every 64 m or so as streets do. metres is the usual height. Returns a list of tiles.
static func place_mixed(names: Array, buf: PackedFloat32Array, metres: float, opts := {}) -> Array[Node3D]:
	var stride: int = opts.get("stride", 16)
	var parts := {}
	for i in range(0, buf.size(), stride):
		var h := hash3(floori(buf[i + 3] / MID_CELL), floori(buf[i + 11] / MID_CELL), names.size())
		var name: String = names[int(h * names.size())]
		if not parts.has(name):
			parts[name] = PackedFloat32Array()
		parts[name].append_array(buf.slice(i, i + stride))
	var out: Array[Node3D] = []
	for name: String in parts:
		var o := opts.duplicate()
		o.scale = scale_for(name, metres) * float(opts.get("scale", 1.0))
		out.append(place(name, parts[name], o))
	return out

## A MultiMesh around its own middle, because visibility ranges are measured from there.
static func _group(tile: Node3D, m: Mesh, buf: PackedFloat32Array, mat: Material, reach: float, shadow: bool) -> MultiMeshInstance3D:
	var count := buf.size() / 16
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in count:
		var at := Vector3(buf[i * 16 + 3], buf[i * 16 + 7], buf[i * 16 + 11])
		lo = lo.min(at)
		hi = hi.max(at)
	var c := (lo + hi) * 0.5
	for i in count:
		buf[i * 16 + 3] -= c.x
		buf[i * 16 + 7] -= c.y
		buf[i * 16 + 11] -= c.z
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = count
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = c
	if mat != m.surface_get_material(0):
		mi.material_override = mat
	mi.visibility_range_end = reach + (hi - lo).length() * 0.5 + 6.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.add_child(mi)
	return mi

# ---------------------------------------------------------------- grass

## About 1 m of meadow: three painted tufts that turn a little to the viewer.
static func grass_mesh() -> ArrayMesh:
	_lock.lock()
	var m: ArrayMesh = _mesh.get("grass")
	if m == null:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		var ix := PackedInt32Array()
		for i in 3:
			var a := PI * i / 3.0 + 0.3
			var x := Vector3(cos(a), 0, sin(a)) * 0.62
			var o := Vector3(-sin(a), 0, cos(a)) * (0.16 * (i - 1))
			var s := v.size()
			for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, 0), Vector2(-1, 0)]:
				v.append(o + x * q.x + Vector3(0, q.y * 0.62 - 0.04, 0) + Vector3(-sin(a), 0, cos(a)) * 0.2 * q.y * (i - 1))
				n.append(Vector3.UP)
				u.append(Vector2(q.x * 0.5 + 0.5, 1.0 - q.y))
			ix.append_array(PackedInt32Array([s, s + 1, s + 2, s, s + 2, s + 3]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_INDEX] = ix
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_mesh["grass"] = m
	_lock.unlock()
	return m

## Main thread. Colours are linear. flowers 0..1 is the share of flowering patches.
static func grass_material(dry: Color, green: Color, flower := Color(0.85, 0.50, 0.10), flowers := 0.1) -> ShaderMaterial:
	prepare()
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "shaders/plant_grass.gdshader")
	m.set_shader_parameter("leaves", _tex.leaves)
	m.set_shader_parameter("c_dry", Vector3(dry.r, dry.g, dry.b))
	m.set_shader_parameter("c_green", Vector3(green.r, green.g, green.b))
	m.set_shader_parameter("c_petal", Vector3(flower.r, flower.g, flower.b))
	m.set_shader_parameter("flowers", flowers)
	return m
