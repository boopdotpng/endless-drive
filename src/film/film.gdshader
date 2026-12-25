shader_type canvas_item;
render_mode unshaded, blend_disabled;
// One print of the finished frame: lens (weave, fringe, mist), stock (halation, colour, grain), optional tape.
// Runs after temporal upscaling and tonemapping. Sizes are in units of 1/1080 of the picture height.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D near_tex : filter_linear, repeat_disable, hint_default_black; // film_light.gd
uniform sampler2D far_tex : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D grain_tex : filter_linear, repeat_enable; // zero-mean soft noise around 0.5, one layer per dye
uniform sampler2D glow_tex : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D haze_tex : filter_linear, repeat_disable, hint_default_black;
uniform float amount = 1.0;        // dissolve
uniform float dark = 1.0;          // 0 day .. 1 night
uniform vec2 weave = vec2(0.0);    // picture offset
uniform vec4 grain_shift = vec4(0.0);
uniform vec4 dust = vec4(0.0);     // xy position in heights, z radius, w strength (signed)
uniform float bar = 0.0;           // letterbox, fraction of height per side
uniform float clock = 0.0;
uniform vec2 track = vec2(-1.0, 0.0); // tracking band: height, strength

uniform float exposure = 1.0;
uniform float contrast = 0.3;
uniform float saturation = 1.0;
uniform vec3 lift : source_color = vec3(0.03);
uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 light_tint = vec3(1.0);
uniform float sodium = 0.3;
uniform float mist = 0.15;
uniform float glow = 1.0;
uniform float halation = 0.5;
uniform float grain = 0.05;
uniform float fringe = 0.6;
uniform float vignette = 0.25;
uniform float soft = 0.6;
uniform float tape = 0.0;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

vec3 lin(vec3 c) { return c * c * (0.3 + 0.7 * c); }            // cheap sRGB decode
vec3 enc(vec3 c) { return sqrt(max(c, 0.0)) * 1.13 - 0.13 * c; } // display curve the grade works in

// Four bilinear taps make a B-spline, so the small pictures never show their texels.
vec4 wide(sampler2D tex, vec2 uv) {
	vec2 size = vec2(textureSize(tex, 0));
	vec2 p = uv * size - 0.5;
	vec2 f = fract(p);
	p -= f;
	vec2 f2 = f * f, f3 = f2 * f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 g0 = w0 + w1, g1 = 1.0 - g0;
	vec2 a = (p + w1 / g0 - 0.5) / size;
	vec2 b = (p + w3 / g1 + 1.5) / size;
	return g0.y * (textureLod(tex, a, 0.0) * g0.x + textureLod(tex, vec2(b.x, a.y), 0.0) * g1.x)
		+ g1.y * (textureLod(tex, vec2(a.x, b.y), 0.0) * g0.x + textureLod(tex, b, 0.0) * g1.x);
}

void fragment() {
	float px = 1.0 / (1080.0 * SCREEN_PIXEL_SIZE.y); // output pixels per unit
	vec2 unit = SCREEN_PIXEL_SIZE * px;
	vec2 uv = SCREEN_UV;
	vec2 pos = uv - 0.5;
	pos.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r2 = dot(pos, pos);

	uv += weave * unit;
	if (tape > 0.001) {
		float line = floor(uv.y * 480.0);
		float band = exp(-pow((uv.y - track.x) * 22.0, 2.0)) * track.y;
		uv.x += tape * unit.x * (sin(line * 0.05 + clock * 0.9) * 0.35 + band * (7.0 + 3.0 * sin(line * 0.9 + clock * 5.0)));
	}

	// Lens
	// Four taps soften the digital edge; red leans on the outer pair and blue on the inner one.
	vec2 fr = (uv - 0.5) * r2 * fringe * 0.006;
	vec2 s = unit * soft;
	vec3 t0 = textureLod(screen, uv + fr + vec2(0.35, 0.9) * s, 0.0).rgb;
	vec3 t1 = textureLod(screen, uv + fr - vec2(0.35, 0.9) * s, 0.0).rgb;
	vec3 t2 = textureLod(screen, uv - fr + vec2(0.9, -0.35) * s, 0.0).rgb;
	vec3 t3 = textureLod(screen, uv - fr - vec2(0.9, -0.35) * s, 0.0).rgb;
	vec3 enc_c = (t0 + t1) * vec3(0.5, 0.25, 0.0) + (t2 + t3) * vec3(0.0, 0.25, 0.5);
	if (tape > 0.001) {
		// Colour has a fraction of the luma bandwidth and lags to the right.
		vec3 ch = (enc_c + textureLod(screen, uv - vec2(unit.x * 3.0, unit.y), 0.0).rgb + textureLod(screen, uv - vec2(unit.x * 6.0, -unit.y), 0.0).rgb) / 3.0;
		enc_c = mix(enc_c, max(vec3(dot(enc_c, LUMA)) + ch - dot(ch, LUMA), 0.0), tape);
	}
	vec3 c = lin(enc_c);
	vec4 near = wide(near_tex, uv);
	vec4 far = wide(far_tex, uv);
	c = mix(c, near.rgb * 0.45 + far.rgb * 0.55, mist);

	// Bright sources bloom in their own colour; this stands in for the Environment's glow, which is off meanwhile.
	vec3 hue = near.rgb / (max(near.r, max(near.g, near.b)) + 0.02);
	vec3 halo = wide(glow_tex, uv).rgb;
	vec3 tail = wide(haze_tex, uv).rgb;
	vec3 bloom = hue * hue * near.a * 0.07 + halo * 0.26 + tail * 0.42;
	float peak = max(bloom.r, max(bloom.g, bloom.b)) + 1e-4;
	float grey = smoothstep(0.35, 0.8, min(bloom.r, min(bloom.g, bloom.b)) / peak);
	bloom *= mix(vec3(1.0), vec3(1.15, 0.74, 0.40), grey * sodium * dark); // uncoloured lamps glow amber
	bloom *= glow * mix(0.5, 1.0, dark); // sunlit glitter needs less
	bloom /= 1.0 + peak;
	c = 1.0 - (1.0 - min(c, vec3(1.0))) * (1.0 - bloom);
	// Light that went through the stock and came back into the red layer. Shows most where the picture is dark.
	const vec3 RED_LAYER = vec3(0.62, 0.34, 0.04);
	float ring = near.a * dot(hue, RED_LAYER) * 0.6 + dot(halo, RED_LAYER) * 0.9 + dot(tail, RED_LAYER) * 0.6;
	c += vec3(1.0, 0.23, 0.045) * 0.65 * (1.0 - exp(-ring * halation * 0.5)) * (1.0 - 0.9 * clamp(dot(c, LUMA) * 1.5, 0.0, 1.0));

	// Stock
	c *= exposure * mix(1.0, 1.4, dark); // pushed half a stop at night so the road stays readable
	vec3 g = min(enc(c), vec3(1.6));
	float l = dot(g, LUMA);
	float sat = max(g.r, max(g.g, g.b)) - min(g.r, min(g.g, g.b));
	// Uncoloured lamps drift to sodium amber after dark.
	float lamp = smoothstep(0.25, 0.8, l) * (1.0 - smoothstep(0.1, 0.45, sat)) * sodium * dark;
	g *= mix(vec3(1.0), vec3(1.14, 0.89, 0.60), lamp);
	// Dyes: reds go dense, greens lean to olive.
	float red = max(g.r - max(g.g, g.b), 0.0);
	float green = max(g.g - max(g.r, g.b), 0.0);
	g *= 1.0 - red * vec3(0.06, 0.2, 0.14);
	g += green * vec3(0.24, -0.04, -0.06);
	l = dot(g, LUMA);
	g = l + (g - l) * saturation * (1.0 - 0.3 * smoothstep(0.7, 1.1, l));
	g = max(g, 0.0);
	vec3 g1 = min(g, vec3(1.0));
	g += (g1 * g1 * (3.0 - 2.0 * g1) - g1) * contrast * mix(1.0, 0.55, dark);
	g *= mix(shadow_tint, light_tint, smoothstep(0.08, 0.72, l));
	g *= 1.0 - vignette * smoothstep(0.12, 1.15, r2);
	vec3 base = lift * mix(1.0, 0.72, dark);
	g = base + g * (1.0 - base);
	vec3 over = max(g - 0.75, 0.0);
	g = min(g, vec3(0.75)) + 0.27 * (1.0 - exp(-over / 0.27)); // soft shoulder

	// Grain sits in the mid greys and stays out of clean highlights and deep blacks.
	vec2 gp = SCREEN_UV / unit / 256.0;
	// Two turned layers hide the texel lattice.
	vec3 n = texture(grain_tex, mat2(vec2(0.62, 0.36), vec2(-0.36, 0.62)) * gp + grain_shift.xy).rgb
		+ texture(grain_tex, mat2(vec2(0.44, -0.23), vec2(0.23, 0.44)) * gp + grain_shift.zw).rgb - 1.0;
	n = mix(vec3(n.g), n, 0.35);
	l = clamp(dot(g, LUMA), 0.0, 1.0);
	g += n * grain * (0.3 + 2.8 * l * (1.0 - l) * (1.0 - 0.5 * l));

	if (dust.w != 0.0) {
		vec2 d = pos - dust.xy;
		float e = length(d) + (texture(grain_tex, d * 9.0).r - 0.5) * dust.z * 1.2;
		g += dust.w * (1.0 - smoothstep(dust.z * 0.5, dust.z, e));
	}
	if (tape > 0.001) {
		float period = max(round(2.25 * px), 2.0);
		g *= 1.0 - tape * 0.035 * (0.5 + 0.5 * cos(TAU * FRAGCOORD.y / period));
		float band = exp(-pow((SCREEN_UV.y - track.x) * 30.0, 2.0)) * track.y;
		g += tape * band * (0.03 + n.g * 0.12);
	}
	float inside = smoothstep(0.0, SCREEN_PIXEL_SIZE.y * 1.5, 0.5 - bar - abs(SCREEN_UV.y - 0.5));
	if (amount < 0.999) {
		g = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, g, amount);
	}
	COLOR = vec4(g * (bar > 0.0 ? inside : 1.0), 1.0);
}
