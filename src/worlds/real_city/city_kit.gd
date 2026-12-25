extends RefCounted
## Materials and small shared meshes for real cities. Build once on the main thread.
var mats := {}
var lamp: ArrayMesh
var signal_head: ArrayMesh
var tree: ArrayMesh                      ## Set both only to replace the plant kit with meshes of your own.
var tree_far: ArrayMesh
var trees := ["plane", "honey_locust", "maple", "plane", "ginkgo"] ## Species from src/foliage/plants.gd, by street.
var tree_height := 10.5
var tank: ArrayMesh
var quad: QuadMesh

const PROP_SHADER := """shader_type spatial;
global uniform float night;
global uniform float wetness;
// COLOR.rgb albedo; COLOR.a < 0.5 marks a lit part.
// UV2.x: 0 lamp, 1..3 red/amber/green signal. UV2.y: 0 cast-iron/steel, 1 weathered cedar, 2 matte housing, 3 glass/lens.
varying flat vec4 inst;
varying flat float kind;
varying flat float mat_hint;
varying vec3 loc_p;
void vertex() {
	inst = INSTANCE_CUSTOM;
	kind = UV2.x;
	mat_hint = UV2.y;
	loc_p = VERTEX;
}
void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.48;
	float metal = 0.36;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - ndv, 3.0);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	// Grounded ambient occlusion near street base.
	float g_ao = smoothstep(0.0, 1.05, loc_p.y);
	AO = mix(0.55, 1.0, g_ao);

	if (mat_hint > 2.5) {
		rough = 0.14;
		metal = 0.05;
	} else if (mat_hint > 1.5) {
		rough = 0.72;
		metal = 0.10;
	} else if (mat_hint > 0.5) {
		// Weathered cedar staves: warm matte timber.
		rough = 0.88;
		metal = 0.0;
	} else {
		// Cast iron & painted steel poles/hoops.
		rough = 0.46;
		metal = 0.38;
	}

	vec3 em = vec3(0.0);
	if (COLOR.a < 0.5) {
		if (kind < 0.5) {
			vec3 sodium = vec3(1.0, 0.50, 0.14);
			vec3 mercury = vec3(0.58, 0.96, 0.86);
			float lit = step(0.03, fract(inst.y * 7.7)) * smoothstep(0.15, 0.5, night + inst.y * 0.2);
			vec3 lcol = mix(sodium, mercury, step(0.5, inst.x));
			// Soft glass diffuser glow hotter at center, warm glass sheen by day.
			em = lcol * (9.5 * lit * (0.78 + 0.35 * ndv));
			c = mix(vec3(0.78, 0.76, 0.72), lcol, lit);
			rough = 0.16;
			metal = 0.0;
		} else {
			float t = fract(TIME / 36.0 + inst.x * 0.5 + inst.y * 0.15);
			float state = t < 0.44 ? 3.0 : (t < 0.5 ? 2.0 : 1.0);
			float on = step(abs(state - kind), 0.5);
			em = c * on * 7.8 * (0.75 + 0.35 * ndv);
			c *= 0.16;
			rough = 0.14;
			metal = 0.05;
		}
	} else if (night > 0.001) {
		// Subtle sky/sodium rim sheen so cast-iron poles, visors & rooftop cedar tanks stay legible at dusk/night.
		float up = smoothstep(-0.15, 0.55, r.y);
		float hor = exp(-abs(r.y - 0.12) * 5.0);
		vec3 sky_r = vec3(0.06, 0.085, 0.20) * up * 0.45 + vec3(0.24, 0.15, 0.09) * hor * 0.55;
		float sheen = (mat_hint < 0.5) ? 0.52 : 0.12;
		em = (c * vec3(0.075, 0.072, 0.105) * (0.35 + 0.65 * max(wn.y, 0.0)) + sky_r * fr * sheen) * night;
	}
	ALBEDO = c;
	ROUGHNESS = mix(rough, rough * 0.62, wetness * 0.55);
	METALLIC = metal;
	EMISSION = em;
}"""

const ARCH_SHADER := """shader_type spatial;
// World-space architectural concrete, stone & bridge steel: gentle painterly variation + dusk/night bounce (never crushes to black).
global uniform float night;
global uniform float wetness;
global uniform vec4 world_origin;
uniform vec3 base_col : source_color = vec3(0.49, 0.475, 0.445);
uniform float rough_val = 0.86;
uniform float metal_val = 0.0;
uniform float weather_amp = 0.16;
varying vec3 wp;
varying vec3 wn;

float wave_noise(vec3 p) {
	float a = sin(p.x * 0.17 + sin(p.z * 0.13) * 1.4) * cos(p.z * 0.19 + p.y * 0.23);
	float b = sin(p.x * 0.61 - p.y * 0.47) * cos(p.z * 0.53 + p.y * 0.37);
	return a * 0.62 + b * 0.38;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wn);
	float top = smoothstep(0.45, 0.85, n.y);
	float var = wave_noise(wp);
	// Subtle vertical weathering: parapet tops and upper beams read slightly warmer & cleaner than damp lower faces.
	float tone = 1.0 + var * weather_amp;
	vec3 warm_shift = mix(vec3(0.95, 0.94, 0.93), vec3(1.05, 1.03, 0.98), top);
	vec3 alb = base_col * tone * warm_shift;
	// Wetness darkens porous concrete slightly and tightens roughness.
	float damp = wetness * (0.45 + 0.55 * top) * (1.0 - metal_val * 0.5);
	alb *= mix(1.0, 0.74, damp);
	float rough = mix(rough_val, max(rough_val * 0.45, 0.16), damp);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = pow(1.0 - ndv, 3.0);
	// Balanced dusk & night sky/sodium bounce so bridge concrete parapets stay warm-grey at dusk without glowing at midnight.
	float twilight = smoothstep(0.04, 0.45, night);
	vec3 sky_bounce = vec3(0.042, 0.052, 0.088) * (0.35 + 0.65 * max(n.y, 0.0));
	vec3 sodium_bounce = vec3(0.082, 0.054, 0.030) * (1.0 - 0.55 * top);
	vec3 em = alb * (sky_bounce + sodium_bounce) * (0.50 + 0.50 * night) * twilight;
	if (metal_val > 0.2 && night > 0.001) {
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float hor = exp(-abs(r.y - 0.12) * 5.0);
		em += vec3(0.14, 0.10, 0.08) * hor * fr * metal_val * 0.36 * night;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal_val;
	SPECULAR = 0.48;
	EMISSION = em;
}"""

const SIGN_SHADER := """shader_type spatial;
render_mode shadows_disabled; // One quad per side, so text never shows from behind.
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying flat float seed;
void vertex() { seed = fract(sin(dot(floor(VERTEX.xz * 0.5), vec2(12.9, 78.2))) * 4375.5); }
void fragment() {
	vec4 t = texture(atlas, UV);
	float flick = seed > 0.93 ? step(0.25, fract(sin(floor(TIME * 9.0)) * 437.5)) : 1.0;
	ALBEDO = mix(vec3(0.012), t.rgb * 0.5, t.a * 0.6);
	EMISSION = t.rgb * t.a * t.a * mix(1.0, 4.5, night) * flick;
	ROUGHNESS = 0.4;
}"""
const GLOW_SHADER := """shader_type spatial;
render_mode shadows_disabled;
global uniform float night;
uniform vec3 tint : source_color = vec3(1.0);
uniform float energy = 4.0;
uniform float blink = 0.0;
uniform float always = 0.0;
void fragment() {
	vec3 w = floor((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz / 24.0);
	float ph = fract(sin(w.x * 3.7 + w.z * 9.1) * 91.3);
	float b = mix(1.0, smoothstep(0.55, 0.8, sin((TIME / 1.8 + ph) * 6.2832)), blink);
	ALBEDO = tint * 0.3;
	EMISSION = tint * energy * b * max(always, night);
}"""

var _arch_shader: Shader

func _init(sign_atlas: String) -> void:
	_arch_shader = Shader.new()
	_arch_shader.code = ARCH_SHADER
	mats = {
		"road": CityMaterials.road(), "sidewalk": CityMaterials.sidewalk(), "terrain": CityMaterials.terrain(), "facade": CityMaterials.facade(), "lod": CityMaterials.facade(),
		"concrete": _arch(Color(0.50, 0.485, 0.455), 0.86, 0.0, 0.16),
		"stone": _arch(Color(0.46, 0.41, 0.35), 0.88, 0.0, 0.18),
		"wood": _std(Color(0.28, 0.20, 0.13), 0.85),
		"paint": _std(Color(0.56, 0.55, 0.52), 0.6),
		"cable": _arch(Color(0.32, 0.33, 0.34), 0.46, 0.62, 0.08),
		"copper": _arch(Color(0.26, 0.44, 0.37), 0.58, 0.35, 0.14),
		"steel_grey": _arch(Color(0.40, 0.42, 0.44), 0.48, 0.56, 0.10),
		"steel_blue": _arch(Color(0.28, 0.41, 0.53), 0.46, 0.52, 0.10),
		"steel_tan": _arch(Color(0.50, 0.44, 0.35), 0.52, 0.42, 0.12),
		"steel_bright": _arch(Color(0.58, 0.60, 0.63), 0.36, 0.72, 0.08),
		"neon_a": CityMaterials.neon(Color(1.0, 0.12, 0.38), 5.0), "neon_b": CityMaterials.neon(Color(0.1, 0.8, 1.0), 4.5), "neon_c": CityMaterials.neon(Color(1.0, 0.55, 0.12), 5.0), "neon_d": CityMaterials.neon(Color(0.6, 0.25, 1.0), 5.0),
		"bulb": _glow(Color(0.85, 0.95, 1.0), 7.0, 0.0), "beacon": _glow(Color(1.0, 0.04, 0.02), 22.0, 1.0), "flood": _glow(Color(1.0, 0.86, 0.62), 1.3, 0.0),
	}
	mats.paint.uv1_scale = Vector3.ONE
	if FileAccess.file_exists(sign_atlas):
		var im := Image.new()
		im.load_png_from_buffer(FileAccess.get_file_as_bytes(sign_atlas))
		im.generate_mipmaps()
		var sm := _shader(SIGN_SHADER)
		sm.set_shader_parameter("atlas", ImageTexture.create_from_image(im))
		mats["signs"] = sm
	else:
		mats["signs"] = mats.neon_a
	var pm := _shader(PROP_SHADER)
	lamp = _lamp(pm)
	signal_head = _signal(pm)
	Plants.prepare()
	tank = _tank(pm)
	quad = QuadMesh.new()
	quad.material = CityMaterials.billboard()

func _std(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _arch(c: Color, rough: float, metal: float, weather := 0.14) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _arch_shader
	m.set_shader_parameter("base_col", c)
	m.set_shader_parameter("rough_val", rough)
	m.set_shader_parameter("metal_val", metal)
	m.set_shader_parameter("weather_amp", weather)
	return m

func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m

func _glow(c: Color, energy: float, blink: float) -> ShaderMaterial:
	var m := _shader(GLOW_SHADER)
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("blink", blink)
	return m

## Box or tapered prism between two heights. `sides` 4 gives a box.
static func _prism(st: SurfaceTool, at: Vector3, r0: float, r1: float, h: float, sides: int, c: Color, kind := 0.0, cap := true, turn := PI / 4.0, mat_hint := 0.0, bot_cap := false) -> void:
	for i in sides:
		var a := turn + TAU * i / sides
		var b := turn + TAU * (i + 1) / sides
		var p := [at + Vector3(cos(a) * r0, 0, sin(a) * r0), at + Vector3(cos(b) * r0, 0, sin(b) * r0), at + Vector3(cos(b) * r1, h, sin(b) * r1), at + Vector3(cos(a) * r1, h, sin(a) * r1)]
		var m := (a + b) / 2.0
		_quad(st, p, Vector3(cos(m), (r0 - r1) / maxf(h, 0.01), sin(m)).normalized(), c, kind, mat_hint)
		if cap:
			_tri(st, [p[3], p[2], at + Vector3(0, h, 0)], Vector3.UP, c, kind, mat_hint)
		if bot_cap:
			_tri(st, [p[0], p[1], at], Vector3.DOWN, c, kind, mat_hint)

static func _box(st: SurfaceTool, center: Vector3, size: Vector3, c: Color, kind := 0.0, mat_hint := 0.0) -> void:
	var h := size / 2.0
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := center + n * h[ax]
			_quad(st, [o - u - v, o + u - v, o + u + v, o - u + v], n, c, kind, mat_hint)

## Tapered strut/beam connecting any two 3D points (for curved davit arms, truss rods & water-tank X-bracing).
static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, c: Color, mat_hint := 0.0) -> void:
	var d := b - a
	if d.length_squared() < 0.00001: return
	var fwd := d.normalized()
	var ref := Vector3.RIGHT if absf(fwd.x) < 0.9 else Vector3.FORWARD
	var u := fwd.cross(ref).normalized()
	var v := fwd.cross(u).normalized()
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var d0 := u * cos(t0) + v * sin(t0)
		var d1 := u * cos(t1) + v * sin(t1)
		var n := (d0 + d1).normalized()
		_quad(st, [a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1], n, c, 0.0, mat_hint)

## Ringed tube sweeping along a path of [pos, radius] points (smooth architectural curved arms).
static func _tube(st: SurfaceTool, pts: Array, sides: int, c: Color, mat_hint := 0.0) -> void:
	var rings: Array = []
	for k in pts.size():
		var p: Vector3 = pts[k][0]
		var rad: float = pts[k][1]
		var fwd: Vector3
		if k == 0: fwd = (pts[1][0] - p).normalized()
		elif k == pts.size() - 1: fwd = (p - pts[k - 1][0]).normalized()
		else: fwd = (pts[k + 1][0] - pts[k - 1][0]).normalized()
		var u := Vector3.RIGHT
		if absf(fwd.dot(u)) > 0.92: u = Vector3.UP
		u = (u - fwd * fwd.dot(u)).normalized()
		var v := fwd.cross(u).normalized()
		var ring: Array[Vector3] = []
		var dirs: Array[Vector3] = []
		for i in sides:
			var ang := TAU * i / sides
			var d := u * cos(ang) + v * sin(ang)
			ring.append(p + d * rad)
			dirs.append(d)
		rings.append([ring, dirs])
	for k in rings.size() - 1:
		var r0: Array = rings[k][0]
		var r1: Array = rings[k + 1][0]
		var d0: Array = rings[k][1]
		for i in sides:
			var j := (i + 1) % sides
			var n: Vector3 = (d0[i] + d0[j]).normalized()
			_quad(st, [r0[i], r0[j], r1[j], r1[i]], n, c, 0.0, mat_hint)

## Octagonal disc facing +Z (for circular traffic signal lenses).
static func _lens_z(st: SurfaceTool, center: Vector3, r: float, depth: float, c: Color, kind: float) -> void:
	var sides := 8
	var tip := center + Vector3(0.0, 0.0, depth)
	for i in sides:
		var a0 := TAU * i / sides + PI / 8.0
		var a1 := TAU * (i + 1) / sides + PI / 8.0
		var p0 := center + Vector3(cos(a0) * r, sin(a0) * r, 0.0)
		var p1 := center + Vector3(cos(a1) * r, sin(a1) * r, 0.0)
		var q0 := center + Vector3(cos(a0) * r * 0.72, sin(a0) * r * 0.72, depth)
		var q1 := center + Vector3(cos(a1) * r * 0.72, sin(a1) * r * 0.72, depth)
		var m := (a0 + a1) * 0.5
		_quad(st, [p0, p1, q1, q0], Vector3(cos(m) * 0.35, sin(m) * 0.35, 0.93).normalized(), c, kind, 3.0)
		_tri(st, [q0, q1, tip], Vector3.BACK, c, kind, 3.0)

## Curved hooded sun-visor projecting +Z over a traffic signal lens.
static func _visor_z(st: SurfaceTool, center: Vector3, r: float, depth: float, c: Color) -> void:
	var segs := 5
	var t := 0.018
	for i in segs:
		var a0 := lerpf(-0.18, PI + 0.18, float(i) / segs)
		var a1 := lerpf(-0.18, PI + 0.18, float(i + 1) / segs)
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		# Tapered visor projection: longest at the top crown, swept back at the lower cheeks.
		var l0 := depth * (0.45 + 0.55 * maxf(sin(a0), 0.0))
		var l1 := depth * (0.45 + 0.55 * maxf(sin(a1), 0.0))
		var b0 := center + d0 * r
		var b1 := center + d1 * r
		var f0 := b0 + Vector3(0.0, 0.0, l0)
		var f1 := b1 + Vector3(0.0, 0.0, l1)
		var n := (d0 + d1).normalized()
		# Outer cowl & dark inner underside.
		_quad(st, [b0 + d0 * t, b1 + d1 * t, f1 + d1 * t, f0 + d0 * t], n, c, 0.0, 2.0)
		_quad(st, [b0, b1, f1, f0], -n, c * 0.55, 0.0, 2.0)
		_quad(st, [f0, f1, f1 + d1 * t, f0 + d0 * t], Vector3.BACK, c * 0.85, 0.0, 2.0)

static func _quad(st: SurfaceTool, p: Array, n: Vector3, c: Color, kind: float, mat_hint := 0.0) -> void:
	_tri(st, [p[0], p[1], p[2]], n, c, kind, mat_hint)
	_tri(st, [p[0], p[2], p[3]], n, c, kind, mat_hint)

static func _tri(st: SurfaceTool, p: Array, n: Vector3, c: Color, kind: float, mat_hint := 0.0) -> void:
	var flip: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_normal(n)
		st.set_color(c)
		st.set_uv2(Vector2(kind, mat_hint))
		st.add_vertex(p[i])

func _done(st: SurfaceTool, m: Material) -> ArrayMesh:
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	return mesh

func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## Architectural streetlamp: fluted octagonal cast-iron pedestal, slender shaft, curved davit arm, beveled cobra hood & diffuser dome.
func _lamp(m: Material) -> ArrayMesh:
	var st := _st()
	var iron := Color(0.20, 0.22, 0.21)
	var iron_hi := Color(0.25, 0.27, 0.26)
	var hood_c := Color(0.30, 0.32, 0.33)
	# Stepped octagonal plinth & molding collar.
	_prism(st, Vector3(0, 0.0, 0), 0.27, 0.24, 0.14, 8, iron * 0.92, 0.0, true, PI / 8.0)
	_prism(st, Vector3(0, 0.14, 0), 0.24, 0.20, 0.10, 8, iron_hi, 0.0, true, PI / 8.0)
	# Fluted tapered octagonal cast-iron pedestal (alternating facet shade simulates classical fluting cleanly).
	var f_sides := 8
	for i in f_sides:
		var a := PI / 8.0 + TAU * i / f_sides
		var b := PI / 8.0 + TAU * (i + 1) / f_sides
		var r0 := 0.205; var r1 := 0.145
		var p := [Vector3(cos(a) * r0, 0.24, sin(a) * r0), Vector3(cos(b) * r0, 0.24, sin(b) * r0),
			Vector3(cos(b) * r1, 1.02, sin(b) * r1), Vector3(cos(a) * r1, 1.02, sin(a) * r1)]
		var mid := (a + b) * 0.5
		var fc := iron * (0.86 if i % 2 == 0 else 1.12)
		_quad(st, p, Vector3(cos(mid), 0.08, sin(mid)).normalized(), fc, 0.0, 0.0)
	# Upper pedestal collar & astragal neck ring.
	_prism(st, Vector3(0, 1.02, 0), 0.165, 0.115, 0.14, 8, iron_hi, 0.0, true, PI / 8.0)
	# Slender tapered octagonal pole shaft + top neck collar.
	_prism(st, Vector3(0, 1.16, 0), 0.102, 0.058, 6.32, 8, iron, 0.0, true, PI / 8.0)
	_prism(st, Vector3(0, 7.36, 0), 0.072, 0.068, 0.12, 8, iron_hi, 0.0, true, PI / 8.0)
	# Gently curved architectural davit / cobra arm sweeping along -Z.
	var arm_pts := [
		[Vector3(0.0, 7.42, 0.0), 0.056],
		[Vector3(0.0, 7.96, -0.22), 0.050],
		[Vector3(0.0, 8.38, -0.64), 0.044],
		[Vector3(0.0, 8.60, -1.20), 0.040],
		[Vector3(0.0, 8.62, -1.78), 0.036],
		[Vector3(0.0, 8.53, -2.14), 0.034],
	]
	_tube(st, arm_pts, 6, iron, 0.0)
	# Slender architectural scroll strut bracing the curved arm.
	_strut(st, Vector3(0.0, 6.72, -0.05), Vector3(0.0, 8.40, -0.84), 0.024, 0.020, 5, iron_hi, 0.0)
	# Contoured beveled cobra-head luminaire hood (z = -2.06 .. -2.84).
	_box(st, Vector3(0.0, 8.49, -2.16), Vector3(0.18, 0.11, 0.22), hood_c, 0.0, 0.0)
	_box(st, Vector3(0.0, 8.47, -2.48), Vector3(0.36, 0.13, 0.54), hood_c, 0.0, 0.0)
	_box(st, Vector3(0.0, 8.55, -2.46), Vector3(0.26, 0.06, 0.44), hood_c * 1.12, 0.0, 0.0)
	_box(st, Vector3(0.0, 8.46, -2.79), Vector3(0.26, 0.10, 0.12), hood_c * 0.94, 0.0, 0.0)
	# Glowing faceted glass diffuser drop-dome protruding beneath the beveled hood.
	var glow_c := Color(1.0, 1.0, 1.0, 0.0)
	_box(st, Vector3(0.0, 8.37, -2.48), Vector3(0.27, 0.08, 0.46), glow_c, 0.0, 3.0)
	_box(st, Vector3(0.0, 8.30, -2.48), Vector3(0.19, 0.07, 0.34), glow_c, 0.0, 3.0)
	return _done(st, m)

## Traffic signal: tapered mast & truss arm, beveled housings, curved sun-visors over each lens, and pedestrian signal box.
func _signal(m: Material) -> ArrayMesh:
	var st := _st()
	var pole := Color(0.18, 0.20, 0.19)
	var pole_hi := Color(0.24, 0.26, 0.25)
	var housing := Color(0.56, 0.37, 0.05)
	var dark := Color(0.09, 0.095, 0.10)
	# Bolted octagonal base plinth & tapered mast pole + finial cap.
	_prism(st, Vector3(0, 0.0, 0), 0.23, 0.20, 0.14, 8, pole * 0.92, 0.0, true, PI / 8.0)
	_prism(st, Vector3(0, 0.14, 0), 0.18, 0.14, 0.26, 8, pole_hi, 0.0, true, PI / 8.0)
	_prism(st, Vector3(0, 0.40, 0), 0.135, 0.095, 5.58, 8, pole, 0.0, true, PI / 8.0)
	_prism(st, Vector3(0, 5.98, 0), 0.11, 0.03, 0.16, 8, pole_hi, 0.0, true, PI / 8.0)
	# Heavy mast clamp + sleeker tapered horizontal cantilever arm + upper diagonal truss stay.
	_prism(st, Vector3(0, 5.56, 0), 0.135, 0.135, 0.28, 8, pole_hi, 0.0, true, PI / 8.0)
	_strut(st, Vector3(-0.08, 5.70, 0.0), Vector3(-4.78, 5.74, 0.0), 0.078, 0.048, 6, pole, 0.0)
	_strut(st, Vector3(-0.08, 5.95, 0.0), Vector3(-2.85, 5.75, 0.0), 0.030, 0.024, 5, pole_hi, 0.0)
	# Vertical drop hanger for the overhead signal head.
	_strut(st, Vector3(-4.60, 5.74, 0.02), Vector3(-4.60, 5.82, 0.05), 0.03, 0.03, 5, pole_hi, 0.0)
	_strut(st, Vector3(-4.60, 5.74, 0.05), Vector3(-4.60, 5.38, 0.05), 0.035, 0.035, 5, pole_hi, 0.0)
	# Bracket for lower mast-mounted signal head.
	_box(st, Vector3(-0.04, 3.30, 0.14), Vector3(0.08, 0.10, 0.18), pole_hi, 0.0, 0.0)
	# Two multi-element hooded signal heads (overhead & post-mounted).
	var lens_cols := [Color(1.0, 0.05, 0.03, 0.0), Color(1.0, 0.52, 0.03, 0.0), Color(0.05, 1.0, 0.45, 0.0)]
	for at: Vector3 in [Vector3(-4.60, 5.25, 0.05), Vector3(-0.05, 3.30, 0.28)]:
		# Matte black backplate border for crisp daylight silhouette contrast.
		_box(st, at + Vector3(0.0, 0.0, -0.02), Vector3(0.46, 1.18, 0.04), dark, 0.0, 2.0)
		# Beveled amber-yellow signal body + dark recessed front face.
		_box(st, at, Vector3(0.36, 1.08, 0.28), housing, 0.0, 0.0)
		_box(st, at + Vector3(0.0, 0.555, 0.0), Vector3(0.32, 0.04, 0.24), housing * 1.08, 0.0, 0.0)
		_box(st, at + Vector3(0.0, -0.555, 0.0), Vector3(0.32, 0.04, 0.24), housing * 0.85, 0.0, 0.0)
		_box(st, at + Vector3(0.0, 0.0, 0.14), Vector3(0.30, 1.02, 0.025), dark, 0.0, 2.0)
		for i in 3:
			var lc := at + Vector3(0.0, 0.335 - 0.335 * i, 0.152)
			_lens_z(st, lc, 0.115, 0.026, lens_cols[i], i + 1.0)
			_visor_z(st, lc + Vector3(0.0, 0.0, -0.005), 0.125, 0.22, dark)
	# Pedestrian signal box detail + street-level controller box on the mast.
	var ped := Vector3(-0.24, 2.48, 0.18)
	_box(st, Vector3(-0.12, 2.48, 0.10), Vector3(0.18, 0.06, 0.12), pole_hi, 0.0, 0.0)
	_box(st, ped, Vector3(0.32, 0.42, 0.22), dark, 0.0, 2.0)
	_box(st, ped + Vector3(0.0, 0.0, 0.115), Vector3(0.26, 0.36, 0.02), Color(0.05, 0.055, 0.06), 0.0, 2.0)
	_box(st, ped + Vector3(0.0, 0.19, 0.18), Vector3(0.30, 0.022, 0.14), dark, 0.0, 2.0)
	_box(st, ped + Vector3(0.0, -0.01, 0.17), Vector3(0.30, 0.018, 0.11), dark, 0.0, 2.0)
	_box(st, Vector3(0.21, 1.48, 0.0), Vector3(0.22, 0.44, 0.26), pole_hi, 0.0, 0.0)
	return _done(st, m)

## Iconic NYC rooftop water tank: cross-braced steel tower, weathered cedar staves, iron hoops & shingled conical cap.
func _tank(m: Material) -> ArrayMesh:
	var st := _st()
	var steel := Color(0.15, 0.16, 0.17)
	var steel_hi := Color(0.21, 0.22, 0.24)
	var cedar := Color(0.34, 0.22, 0.14)
	var cap_c := Color(0.20, 0.17, 0.15)
	var hoop_c := Color(0.14, 0.15, 0.16)
	var c_pts := [Vector3(1.12, 0.0, 1.12), Vector3(-1.12, 0.0, 1.12), Vector3(-1.12, 0.0, -1.12), Vector3(1.12, 0.0, -1.12)]
	# 4 corner steel tower columns + base pads.
	for p: Vector3 in c_pts:
		_box(st, p + Vector3(0.0, 0.05, 0.0), Vector3(0.32, 0.10, 0.32), steel_hi, 0.0, 0.0)
		_box(st, p + Vector3(0.0, 1.58, 0.0), Vector3(0.16, 3.16, 0.16), steel, 0.0, 0.0)
	# Horizontal steel tie beams & diagonal X-bracing struts across all 4 sides (2 tiers).
	for i in 4:
		var a: Vector3 = c_pts[i]
		var b: Vector3 = c_pts[(i + 1) % 4]
		_strut(st, a + Vector3(0, 1.55, 0), b + Vector3(0, 1.55, 0), 0.055, 0.055, 4, steel_hi, 0.0)
		_strut(st, a + Vector3(0, 3.06, 0), b + Vector3(0, 3.06, 0), 0.070, 0.070, 4, steel_hi, 0.0)
		# Lower bay X-brace.
		_strut(st, a + Vector3(0, 0.15, 0), b + Vector3(0, 1.52, 0), 0.032, 0.032, 4, steel, 0.0)
		_strut(st, b + Vector3(0, 0.15, 0), a + Vector3(0, 1.52, 0), 0.032, 0.032, 4, steel, 0.0)
		# Upper bay X-brace.
		_strut(st, a + Vector3(0, 1.58, 0), b + Vector3(0, 3.02, 0), 0.032, 0.032, 4, steel, 0.0)
		_strut(st, b + Vector3(0, 1.58, 0), a + Vector3(0, 3.02, 0), 0.032, 0.032, 4, steel, 0.0)
	# Insulated central riser pipe & timber dunnage platform joists.
	_prism(st, Vector3(0, 0.0, 0), 0.22, 0.22, 3.22, 8, cedar * 0.72, 0.0, false, PI / 8.0, 1.0)
	for j in [-1.05, -0.35, 0.35, 1.05]:
		_box(st, Vector3(0.0, 3.16, j), Vector3(3.65, 0.14, 0.16), cedar * 0.78, 0.0, 1.0)
	# Warm weathered cedar staves barrel (14 sides with per-stave tonal variation).
	var sides := 14
	var r_bot := 1.92
	var r_top := 1.76
	var y_bot := 3.22
	var h_bar := 3.44
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var p := [
			Vector3(cos(a) * r_bot, y_bot, sin(a) * r_bot),
			Vector3(cos(b) * r_bot, y_bot, sin(b) * r_bot),
			Vector3(cos(b) * r_top, y_bot + h_bar, sin(b) * r_top),
			Vector3(cos(a) * r_top, y_bot + h_bar, sin(a) * r_top),
		]
		var mid := (a + b) * 0.5
		var stave_k := 0.88 + 0.24 * fposmod(sin(float(i) * 4.3 + 1.1) * 43.0, 1.0)
		_quad(st, p, Vector3(cos(mid), (r_bot - r_top) / h_bar, sin(mid)).normalized(), cedar * stave_k, 0.0, 1.0)
	# 6 horizontal galvanized-iron tension hoop bands (tighter near bottom where hydrostatic pressure is highest).
	for hy: float in [3.44, 3.80, 4.24, 4.78, 5.44, 6.22]:
		var frac := (hy - y_bot) / h_bar
		var hr := lerpf(r_bot, r_top, frac) + 0.032
		_prism(st, Vector3(0.0, hy, 0.0), hr, hr, 0.068, sides, hoop_c, 0.0, false, 0.0, 0.0)
	# Overhanging conical shingled cap with dark underside eaves soffit, 2 shingle tiers & metal finial.
	var y_cap := y_bot + h_bar - 0.04
	var r_eave := 2.18
	_prism(st, Vector3(0.0, y_cap, 0.0), r_eave, r_eave * 0.56, 0.72, sides, cap_c, 0.0, false, 0.0, 1.0, true)
	_prism(st, Vector3(0.0, y_cap + 0.70, 0.0), r_eave * 0.58, 0.08, 0.74, sides, cap_c * 0.90, 0.0, true, 0.0, 1.0)
	_prism(st, Vector3(0.0, y_cap + 1.42, 0.0), 0.14, 0.03, 0.30, 8, steel_hi, 0.0, true, PI / 8.0, 0.0)
	# Slender steel maintenance ladder up the +X flank.
	for lz: float in [-0.18, 0.18]:
		_strut(st, Vector3(r_bot + 0.14, 3.16, lz), Vector3(r_top + 0.18, y_cap + 0.05, lz), 0.022, 0.022, 4, steel_hi, 0.0)
	for k in 8:
		var t := (k + 0.5) / 8.0
		var lx := lerpf(r_bot + 0.14, r_top + 0.18, t)
		var ly := lerpf(3.26, y_cap - 0.05, t)
		_strut(st, Vector3(lx, ly, -0.18), Vector3(lx, ly, 0.18), 0.015, 0.015, 4, steel_hi, 0.0)
	return _done(st, m)
