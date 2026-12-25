shader_type spatial;
render_mode cull_back;
// Pedestrian signals: a dark box whose face shows one of two lit legends. INSTANCE_CUSTOM as in signal_head.gdshader.
global uniform float wetness;
global uniform float night;
uniform sampler2D faces : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 walk;              // Atlas cells: u, v, du, dv
uniform vec4 dont;
uniform float clock = 0.0;
uniform float late = 0.0;
varying flat float w;
varying flat float d;
void vertex() {
	int flags = int(INSTANCE_CUSTOM.w + 0.5);
	float t = mod(clock - INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.z);
	float g = INSTANCE_CUSTOM.y;
	float off = (flags & 16) != 0 || (late > 0.5 && (flags & 2) != 0) ? 0.0 : 1.0;
	float stop = max(g - 7.0, 3.0);
	w = smoothstep(1.0, 1.2, t) * (1.0 - smoothstep(stop, stop + 0.25, t)) * off;
	float slow = t > stop && t < g ? 0.35 + 0.65 * smoothstep(-0.3, 0.3, sin((t - stop) * 5.0)) : 1.0;    // 0.8 Hz
	d = (1.0 - w) * slow * off;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.5, 0.2, wetness);
	if (UV2.x > 0.5) {
		vec4 a = texture(faces, walk.xy + UV * walk.zw);
		vec4 b = texture(faces, dont.xy + UV * dont.zw);
		ALBEDO = vec3(0.012) + a.rgb * a.a * 0.03 + b.rgb * b.a * 0.03;
		EMISSION = (a.rgb * a.a * w * 2.2 + b.rgb * b.a * d * 3.0) * mix(0.8, 1.0, night);
	}
}
