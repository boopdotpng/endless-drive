extends RefCounted
## Materials used only by the procedural worlds. warm() must run on the main thread;
## worker threads then read the finished dictionary.

static var all := {}
static var _shaders := {}

## Emissive strip. COLOR.rgb colour, UV = (energy, anim): 0 steady, 1 flicker, 2 slow blink.
const GLOW := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
global uniform float night;
varying flat vec2 k;
void vertex(){
	k = UV;
	if (UV.y > 1.5) k.x *= step(0.55, fract(TIME * 0.6 + COLOR.a * 7.0)) * 0.95 + 0.05;
	else if (UV.y > 0.5) k.x *= 0.75 + 0.25 * step(0.12, fract(sin(floor(TIME * 14.0 + COLOR.a * 50.0) * 12.9898) * 43758.5));
	k.x *= mix(0.45, 1.0, night);
}
void fragment(){ ALBEDO = COLOR.rgb * k.x; }"""

## Vertex coloured solid. UV = (roughness, metallic).
const PROP := """shader_type spatial;
global uniform float wetness;
void fragment(){
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(UV.x, UV.x * 0.6, wetness);
	METALLIC = UV.y;
}"""

## Atlas sign. UV atlas, COLOR.rgb tint, COLOR.a flicker seed, UV2.x energy, UV2.y chance of a dying tube.
const SIGN := """shader_type spatial;
render_mode unshaded, shadows_disabled;
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying flat float e;
void vertex(){
	e = UV2.x * mix(0.4, 1.0, night);
	if (UV2.y > 0.5) e *= 0.35 + 0.65 * step(0.3, fract(sin(floor(TIME * 11.0 + COLOR.a * 90.0) * 12.9898) * 43758.5));
}
void fragment(){
	vec3 t = texture(atlas, UV).rgb;
	float l = dot(t, vec3(0.333));
	ALBEDO = (t * COLOR.rgb + pow(l, 5.0) * 0.35) * e + vec3(0.004);
}"""

## Additive hologram from the billboard atlas.
const HOLO := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
varying float h;
varying float seed;
void vertex(){
	seed = COLOR.a;
	h = VERTEX.y;
	float g = step(0.965, fract(sin(floor(TIME * 9.0 + seed * 40.0)) * 4375.8));
	VERTEX.x += g * sin(VERTEX.y * 3.0 + TIME * 40.0) * 0.5;
	VERTEX.y += sin(TIME * 0.5 + seed * 6.3) * 0.35;
}
void fragment(){
	vec3 t = texture(atlas, UV).rgb;
	float scan = 0.65 + 0.35 * sin(h * 26.0 - TIME * 5.0);
	float band = 1.0 + 0.7 * smoothstep(0.9, 1.0, fract(h * 0.07 - TIME * 0.13 + seed));
	float far = smoothstep(650.0, 250.0, length(VERTEX));
	ALBEDO = t * COLOR.rgb * scan * band * UV2.x * mix(0.25, 1.0, night) * far;
	ALPHA = 1.0;
}"""

## Additive pool of light lying on a surface. UV -1..1, COLOR colour, UV2.x energy.
const POOL := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float night;
global uniform float wetness;
void vertex(){
	// Slide towards the eye: same pixel, never z-fights with the ground.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.996;
}
void fragment(){
	float r = clamp(1.0 - dot(UV, UV), 0.0, 1.0);
	float far = smoothstep(700.0, 200.0, length(VERTEX));
	ALBEDO = COLOR.rgb * r * r * r * UV2.x * max(night, UV2.y) * far * mix(1.0, 0.55, wetness);
	ALPHA = 1.0;
}"""

## Rising steam. Every corner stores the vent position; UV picks the corner. UV2 = (width, height).
const STEAM := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
global uniform float night;
uniform sampler2D noise : repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture;
varying float seed;
void vertex(){
	seed = COLOR.a;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - w));
	w += right * (UV.x - 0.5) * UV2.x * mix(0.35, 1.0, UV.y) + vec3(UV.y * UV.y * 1.3, UV.y * UV2.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment(){
	vec2 p = UV * vec2(0.45, 0.4) + vec2(seed * 7.0, seed * 3.0 - TIME * 0.11);
	float n = texture(noise, p).r * 0.65 + texture(noise, p * 2.3 + vec2(0.0, -TIME * 0.1)).r * 0.5;
	float edge = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	float a = edge * smoothstep(0.0, 0.08, UV.y) * pow(1.0 - UV.y, 1.4) * smoothstep(0.38, 0.85, n);
	float d = texture(depth_tex, SCREEN_UV).x;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	a *= clamp((v.z / v.w - VERTEX.z) * -0.8, 0.0, 1.0) * smoothstep(1.5, 6.0, -VERTEX.z);
	ALBEDO = mix(vec3(0.55), COLOR.rgb * 0.5, night);
	ALPHA = a * 0.55;
}"""

## Point light that never shrinks below about a pixel. Every corner stores the lamp position, UV the corner (-1..1),
## UV2 = (radius m, travel m), NORMAL = direction of travel. Travelling sparks loop over their own gap,
## so a row of them reads as endless traffic. COLOR.a = brightness / 16.
const SPARK := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float night;
varying float e;
void vertex(){
	vec3 c = VERTEX + NORMAL * UV2.y * fract(TIME * 23.0 / max(UV2.y, 1.0));
	vec4 v = MODELVIEW_MATRIX * vec4(c, 1.0);
	float d = max(-v.z, 0.1);
	float least = d * 2.2 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float r = max(UV2.x, least);
	e = COLOR.a * 16.0 * mix(1.0, UV2.x / r, 0.72) * night * exp(-d / 5200.0) * smoothstep(1.0, 9.0, d);
	v.xy += UV * r * 2.2;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment(){
	float r = dot(UV, UV);
	ALBEDO = COLOR.rgb * e * (exp(-r * 9.0) + smoothstep(0.25, 0.1, r));
	ALPHA = 1.0;
}"""

## Neon colours used as whole-surface neon() materials, so they follow the music.
const STRIPS := {
	"strip_cyan": Color(0.05, 0.75, 1.0), "strip_pink": Color(1.0, 0.08, 0.5),
	"strip_amber": Color(1.0, 0.42, 0.06), "strip_violet": Color(0.5, 0.15, 1.0),
	"strip_white": Color(0.75, 0.88, 1.0), "strip_mint": Color(0.1, 1.0, 0.6),
}

static func warm() -> Dictionary:
	if not all.is_empty():
		return all
	var m := {
		"road": CityMaterials.road(), "facade": CityMaterials.facade(), "sidewalk": CityMaterials.sidewalk(),
		"water": CityMaterials.water(), "terrain": CityMaterials.terrain(),
	}
	for k in STRIPS:
		m[k] = CityMaterials.neon(STRIPS[k], 4.0)
	m["screen"] = CityMaterials.billboard()
	m["glow"] = _shader(GLOW)
	m["prop"] = _shader(PROP)
	m["pool"] = _shader(POOL)
	m["spark"] = _shader(SPARK)
	m["sign"] = _shader(SIGN)
	m["holo"] = _shader(HOLO)
	m["steam"] = _shader(STEAM)
	var atlas: Texture2D = load("res://src/worlds/shared_gen/signs.png")
	m["sign"].set_shader_parameter("atlas", atlas)
	m["holo"].set_shader_parameter("atlas", atlas)
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	nt.noise = fn
	m["steam"].set_shader_parameter("noise", nt)
	m["holo"].render_priority = 2
	m["steam"].render_priority = 3
	all = m
	return all

static func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m
