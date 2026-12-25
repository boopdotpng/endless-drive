shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Everything planted, parked or bolted down. UV2.x part: 0 solid COLOR, 1 body paint (instance tint), 2 leaf card (UV in the
// atlas, COLOR.a sway), 3 glass, 4 sodium lamp, 5 string bulb, 6 block wall, 8 chrome, 9 freeway barrier. Instance custom: tint, seed.
global uniform float night;
global uniform float wetness;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec4 inst;
varying flat float part;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 wp;

void vertex() {
	inst = INSTANCE_CUSTOM;
	part = floor(UV2.x + 0.5);
	local = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (part == 2.0) {
		float ph = inst.w * 6.28;
		float t = TIME * 1.1 + ph;
		VERTEX.xz += (vec2(sin(t), cos(t * 0.83)) * 0.16 + vec2(sin(TIME * 3.7 + VERTEX.y * 1.3 + ph), 0.0) * 0.03) * COLOR.a;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	float dusk = smoothstep(0.02, 0.35, night);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	if (part == 2.0) {
		vec4 t = texture(leaves, UV);
		float lod = textureQueryLod(leaves, UV).x;
		ALPHA = clamp(t.a * (1.0 + max(lod, 0.0) * 0.3), 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = 0.45;
		c = t.rgb * COLOR.rgb * mix(vec3(0.82, 0.9, 0.85), vec3(1.2, 1.1, 0.85), inst.w);
		BACKLIGHT = c * 0.7;
		if (!FRONT_FACING) NORMAL = -NORMAL;
	} else {
		if (!FRONT_FACING) NORMAL = -NORMAL;
		if (part == 1.0) { c = inst.rgb * COLOR.rgb; ROUGHNESS = 0.32; SPECULAR = 0.5; CLEARCOAT = 0.4; }
		else if (part == 3.0) { ROUGHNESS = 0.08; SPECULAR = 0.7; }
		else if (part == 4.0) { float on = step(0.03, fract(inst.w * 17.3)); EMISSION = vec3(1.0, 0.47, 0.13) * 11.0 * on * dusk; }
		else if (part == 5.0) EMISSION = vec3(1.0, 0.72, 0.36) * 9.0 * max(dusk, 0.15);
		else if (part == 6.0) {   // split-face block, streaked by winters
			vec2 q = vec2(local.z / 0.4, wp.y / 0.2);
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 f = fwidth(q);
			float fine = 1.0 - smoothstep(0.25, 0.8, max(f.x, f.y));
			vec2 e = abs(fract(q) - 0.5);
			float joint = smoothstep(0.44, 0.48, max(e.x, e.y * 0.96)) * fine;
			vec4 n = texture(noise_tex, wp.xz * 0.11 + wp.y * 0.23);
			float streak = texture(noise_tex, vec2((wp.x + wp.z) * 0.19, wp.y * 0.02)).r;
			c *= (0.72 + 0.4 * n.r) * (0.62 + 0.55 * streak) * (1.0 - 0.45 * joint) * (0.9 + 0.2 * fract(sin(dot(floor(q), vec2(12.9, 78.2))) * 437.5) * fine);
			ROUGHNESS = 0.95;
		}
		else if (part == 9.0) {   // freeway barrier: rubber marks low down
			vec4 n = texture(noise_tex, vec2((wp.x + wp.z) * 0.05, wp.y * 0.4));
			c *= (0.75 + 0.4 * n.r) * (1.0 - 0.45 * smoothstep(0.55, 0.25, local.y) * n.g);
		}
		else if (part == 8.0) { METALLIC = 0.9; ROUGHNESS = 0.25; }
	}
	ALBEDO = c;
}
