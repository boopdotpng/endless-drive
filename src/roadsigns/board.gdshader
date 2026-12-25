shader_type spatial;
render_mode cull_back;
// Sign faces. INSTANCE_CUSTOM = atlas cell (u, v, du, dv); COLOR = background for legends, a = random per sign.
// Retroreflective: sheeting sends the car's own headlights straight back, so a sign blazes when faced and dies off-axis.
global uniform float wetness;
global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D legend : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float use_legend = 0.0;
uniform vec3 beam_from = vec3(0.0);  // Headlights, scene space, set every frame by road_controls.gd.
uniform vec3 beam_dir = vec3(0.0, 0.0, -1.0);
uniform float beam_power = 0.0;
varying flat vec4 cell;
varying flat vec4 tint;
varying flat float back;
varying flat vec3 facing;
varying vec3 wp;
varying vec2 local;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	cell = INSTANCE_CUSTOM;
	tint = COLOR;
	back = UV2.x;
	local = UV;
	UV = cell.xy + UV * cell.zw;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	float seed = tint.a;
	vec3 col;
	if (use_legend > 0.5) {
		float ink = smoothstep(0.25, 0.75, texture(legend, UV).r);
		vec3 on = dot(tint.rgb, vec3(0.33)) > 0.5 ? vec3(0.02, 0.05, 0.22) : vec3(0.86, 0.87, 0.84);
		col = mix(tint.rgb, on, ink);
	} else {
		vec4 t = texture(atlas, UV);
		// Alpha grows a little with distance so small signs do not thin out.
		if (t.a < 0.45) { discard; }
		col = t.rgb;
	}
	if (back > 0.5) {
		ALBEDO = vec3(0.30, 0.31, 0.32) * (0.8 + 0.3 * noise(local * 7.0 + seed * 40.0));
		METALLIC = 0.6;
		ROUGHNESS = mix(0.5, 0.25, wetness);
	} else {
		// Age: most are fine, a few are bleached by the sun; all have a little grime below and streaks from the bolts.
		float old = smoothstep(0.72, 1.0, seed);
		float grime = noise(local * vec2(5.0, 3.0) + seed * 91.0) * smoothstep(0.2, 1.0, local.y);
		float streak = smoothstep(0.75, 1.0, noise(vec2(local.x * 34.0 + seed * 17.0, local.y * 1.5))) * local.y;
		float grey = dot(col, vec3(0.3, 0.55, 0.15));
		col = mix(col, mix(vec3(grey), vec3(0.72, 0.68, 0.62), 0.35), old * 0.5);
		col *= 1.0 - 0.28 * grime - 0.22 * streak * (0.4 + old);
		ALBEDO = col * 0.82;
		ROUGHNESS = mix(0.48, 0.14, wetness * (0.6 + 0.4 * noise(local * 60.0)));
		SPECULAR = 0.45;
		if (beam_power > 0.0) {
			vec3 v = wp - beam_from;
			float d = max(length(v), 1.0);
			vec3 l = v / d;
			float ahead = dot(l, beam_dir);
			float side = length(l.xz / max(length(l.xz), 0.001) - beam_dir.xz / max(length(beam_dir.xz), 0.001));
			float rise = l.y - beam_dir.y;
			float beam = exp(-side * side * 7.0) * step(0.0, ahead) * mix(1.0, 0.3, smoothstep(0.0, 0.13, rise));
			float face = max(dot(facing, -l), 0.0);
			float sheet = smoothstep(0.55, 0.93, face) * (0.94 + 0.06 * noise(local * 240.0));
			float reach = 1.0 / (1.0 + pow(d / 95.0, 2.0)) * smoothstep(3.0, 14.0, d);
			EMISSION = col * col * beam * sheet * reach * beam_power * mix(1.0, 0.75, old) * 2.4;
		}
	}
}
