shader_type spatial;
// One quad: painted sheet metal behind, glass tube standing off it. See neon_text.gd for the field channels.
render_mode cull_disabled;
#include "neon_common.gdshaderinc"
#include "res://src/atmosphere/shaders/music.gdshaderinc"
uniform sampler2D field : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 size = vec2(1.0);        // Metres.
uniform float reach = 0.2;            // Metres at field.r = 1.
uniform float radius = 0.024;         // Tube radius, metres.
uniform vec3 color_a : source_color = vec3(1.0, 0.1, 0.5);
uniform vec3 color_b : source_color = vec3(1.0, 0.85, 0.7);
uniform vec3 color_c : source_color = vec3(0.1, 0.75, 1.0);
uniform vec3 board : source_color = vec3(0.022, 0.020, 0.030);
uniform float contour = 0.0;          // > 0 cuts the board to this distance around the tubes.
uniform float power = 1.0;            // 0 off .. 1 lit; in between the letters catch one by one.
uniform float energy = 5.0;
uniform float day_level = 0.55;       // Brightness kept in daylight.
uniform float standoff = 2.6;         // Tube axis in front of the board, in tube radii.
uniform float appear = 1.0;           // Dissolve.
uniform float breathe = 1.0;

vec3 slot_color(float s) { return s < 0.5 ? mix(color_a, color_c, clamp(s * 2.0, 0.0, 1.0)) : mix(color_c, color_b, clamp(s * 2.0 - 1.0, 0.0, 1.0)); }

void fragment() {
	if (appear < 0.999) {
		float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (n > appear) { discard; }
	}
	vec2 mx = dFdx(UV) * size;
	vec2 my = dFdy(UV) * size;
	float px = max(length(mx), length(my));
	float wide = min(length(mx), length(my)) + 1e-5;
	px = mix(px, wide, 0.4);
	// The tube floats in front of the board, so it slides against it with the viewing angle.
	vec3 v = normalize(VIEW);
	vec2 slide = vec2(dot(v, TANGENT), -dot(v, BINORMAL)) / max(abs(dot(v, NORMAL)), 0.25) * radius * standoff / size;
	if (!FRONT_FACING) { slide = vec2(0.0); }
	vec4 f = texture(field, UV - slide);
	float d = f.r * reach;
	vec4 back = texture(field, UV);
	float edge = back.r * reach;
	if (contour > 0.0 && min(edge, d) > contour) { discard; }

	float day = mix(day_level, 1.0, night);
	float beat = mix(1.0, music_breathe(), breathe);
	float lit = neon_level(f.g, f.b, TIME) * neon_ignite(power, f.b) * day * beat;
	float lit_b = neon_level(back.g, back.b, TIME) * neon_ignite(power, back.b) * day * beat;
	lit *= f.a > 0.25 ? (f.a > 0.75 ? 0.62 : 0.55) : 1.0;   // Title leads; border and artist sit back.
	vec3 tint = slot_color(f.a);
	vec3 tint_b = slot_color(back.a);
	vec4 t = neon_tube(d, radius * (f.a > 0.75 ? 0.7 : 1.0), px);
	// Near light on the sheet, plus the wide glow taken from a blurred copy of the field.
	float near = exp(-max(edge - radius, 0.0) / (radius * 2.4)) * (1.0 - smoothstep(0.75, 1.0, back.r));
	float blur = 1.0 - textureLod(field, UV, 4.5).r;
	float wide_glow = blur * blur * 0.9;
	vec3 sheet = board * (0.85 + 0.3 * fract(sin(floor(UV.x * size.x / 1.22) * 57.0) * 917.0));
	float seam = smoothstep(0.012 + px, 0.0, abs(fract(UV.x * size.x / 1.22) - 0.5) * 1.22 - 0.0);
	sheet *= 1.0 - 0.5 * seam;
	vec3 emit = tint_b * (near * 0.55 + wide_glow * 0.10) * energy * 0.32 * lit_b;
	// The glass throws a soft shadow by day.
	sheet *= 1.0 - 0.45 * (1.0 - night) * smoothstep(radius * 2.0, 0.0, edge);

	vec3 glass = mix(vec3(0.42), tint, 0.30) * 0.55;
	ALBEDO = mix(sheet, glass * (0.45 + 0.55 * t.y), t.x);
	EMISSION = mix(emit, neon_color(tint, t.z) * energy * lit * t.w, t.x * smoothstep(0.0, 0.05, lit + 0.02)) ;
	ROUGHNESS = mix(0.45, 0.10, t.x);
	SPECULAR = 0.5;
	// Round glass: tilt the normal across the tube by the slope of the field.
	if (t.x > 0.0 && px < radius * 1.5) {
		vec2 e = vec2(radius * 0.35) / size;
		vec2 g = vec2(texture(field, UV - slide + vec2(e.x, 0.0)).r - texture(field, UV - slide - vec2(e.x, 0.0)).r,
			texture(field, UV - slide + vec2(0.0, e.y)).r - texture(field, UV - slide - vec2(0.0, e.y)).r);
		float l = length(g);
		g = l > 1e-4 ? g / l : g;
		NORMAL = normalize(NORMAL * max(t.y, 0.2) + (TANGENT * g.x - BINORMAL * g.y) * sqrt(1.0 - t.y * t.y) * t.x);
	}
	if (!FRONT_FACING) {
		ALBEDO = sheet; EMISSION = vec3(0.0); ROUGHNESS = 0.6;
	}
}
