shader_type spatial;
// Iconic Rio de Janeiro Portuguese-stone mosaic promenade (Calçadão de Copacabana & Ipanema)!
// UV = (metres_across_from_road, metres_along_promenade). COLOR.r > 0.5: Copacabana black-and-white sine waves;
// COLOR.r <= 0.5: Ipanema geometric black-and-white Portuguese-stone pattern.
#include "res://src/atmosphere/shaders/common.gdshaderinc"
varying vec3 wp;
varying vec2 puv;
varying float is_copa;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(world_origin.x, 0.0, world_origin.y);
	puv = UV;
	is_copa = COLOR.r;
}

void fragment() {
	vec2 p = puv;
	vec4 big = texture(noise_tex, wp.xz / 40.0);
	vec4 mid = texture(noise_tex, wp.xz / 5.0 + 0.17);
	vec4 fine = texture(asphalt_tex, wp.xz * 1.4);

	float fw = max(fwidth(p.x) + fwidth(p.y), 0.02);
	float dark_band = 0.0;

	if (is_copa > 0.5) {
		// World-famous Copacabana Largo waves: sweeping black & white sinusoidal bands along Avenida Atlântica!
		float wave = sin(p.y * 0.44) * 1.18 + sin(p.y * 0.88 + 0.5) * 0.10;
		float u = (p.x + wave) * 0.42;
		float stripe = abs(fract(u) - 0.5);
		dark_band = smoothstep(0.25 - fw * 0.25, 0.25 + fw * 0.25, stripe);
		// Crisp dark border edge strips along road curb & beach edge
		float border = step(p.x, 0.35) + step(8.65, p.x);
		dark_band = max(dark_band, clamp(border, 0.0, 1.0));
	} else {
		// Classic Ipanema / Leblon geometric black-and-white mosaic waves
		float u = fract(p.x * 0.38);
		float v = fract(p.y * 0.38);
		float d1 = abs((u - 0.5) + (v - 0.5));
		float d2 = abs((u - 0.5) - (v - 0.5));
		float ring = smoothstep(0.26, 0.30, max(d1, d2)) * (1.0 - smoothstep(0.38, 0.42, max(d1, d2)));
		dark_band = ring;
	}

	// Portuguese limestone white vs dark basalt cobblestone (warm painterly 1986 film tone)
	vec3 white_stone = vec3(0.68, 0.64, 0.56) * (0.90 + 0.18 * (mid.r - 0.5) + 0.10 * fine.b);
	vec3 black_stone = vec3(0.055, 0.058, 0.072) * (0.88 + 0.24 * fine.b);
	// Subtle hand-laid cobblestone micro-joint variation
	float cobble = 0.94 + 0.10 * hash12(floor(p * 11.0));
	vec3 col = mix(white_stone, black_stone, dark_band) * cobble * (0.94 + 0.12 * (big.r - 0.5));

	// Sunset/night coastal humidity & warm sodium streetlamp sheen
	float puddle = smoothstep(0.86 - 0.35 * wetness, 0.90 - 0.35 * wetness, big.r * 0.6 + mid.r * 0.4) * smoothstep(0.05, 0.3, wetness);
	float damp = wetness * 0.65;
	col *= mix(1.0, 0.62, damp * 0.55);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.82, 0.42, damp), 0.06, puddle);
	SPECULAR = 0.48;
	EMISSION = street_glow(wp.xz) * col * (night + 0.12) * 0.34 * (0.6 + 0.5 * big.r);
}
