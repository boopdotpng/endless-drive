shader_type spatial;
// Luminous milky-turquoise Swiss Alpine glacial lake water (Rhonegletschersee & alpine tarns).
// COLOR.r = 1 near rocky shoreline, 0 in deep glacial basin.
global uniform float night;
global uniform vec4 sun_dir_g;
global uniform vec4 sky_zenith_g;
global uniform vec4 sky_horizon_g;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = wp.xz / 38.0 + vec2(TIME * 0.012, -TIME * 0.008);
	vec2 uv2 = wp.xz / 15.0 + vec2(-TIME * 0.016, TIME * 0.011);
	vec4 n1 = texture(noise_tex, uv1);
	vec4 n2 = texture(noise_tex, uv2);
	float shore = clamp(COLOR.r, 0.0, 1.0);

	// Classic glacial rock-flour colour: milky aquamarine shallows -> deep alpine turquoise-cobalt
	vec3 shallow = vec3(0.14, 0.52, 0.52);
	vec3 deep = vec3(0.032, 0.19, 0.27);
	vec3 glacial = mix(deep, shallow, smoothstep(0.0, 0.85, shore) * 0.85 + n1.b * 0.15);
	// Subtle pale mineral foam/silt right along the glacial shore
	float rim = smoothstep(0.72, 0.98, shore + (n2.a - 0.5) * 0.18);
	glacial = mix(glacial, vec3(0.58, 0.72, 0.76), rim * 0.45);

	// Gentle wind-rippled normal
	vec2 d = (vec2(n1.r, n1.g) - 0.5) * 0.10 + (vec2(n2.r, n2.g) - 0.5) * 0.06;
	vec3 wn = normalize(vec3(d.x, 1.0, d.y));
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wp);
	float fresnel = pow(1.0 - clamp(dot(wn, vdir), 0.0, 1.0), 3.2);

	// Reflect alpine sky + warm alpenglow horizon on the water mirror
	vec3 sky_ref = mix(sky_zenith_g.rgb, sky_horizon_g.rgb, clamp(fresnel * 1.15, 0.0, 1.0));
	vec3 col = mix(glacial, sky_ref * 0.85, clamp(fresnel * 0.72, 0.08, 0.78));

	ALBEDO = col;
	ROUGHNESS = mix(0.08, 0.24, rim);
	SPECULAR = 0.85;
	METALLIC = 0.06;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
