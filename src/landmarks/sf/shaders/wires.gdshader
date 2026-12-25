shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Ropes as camera-facing ribbons. VERTEX end point, NORMAL direction, UV (side, metres along the rope),
// UV2 (radius + 8 * lamp steps, 8192 * mode + metres along the bridge), COLOR paint + flood share.
#include "res://src/atmosphere/shaders/music.gdshaderinc"
global uniform float night;
varying float side;
varying float alpha;
varying vec3 across;
varying flat vec3 paint;
varying flat float lit;
varying flat float lamp;
varying flat float mode;
varying float along;
varying float y;
varying float px;
varying float rpx;
void vertex() {
	float k = floor(UV2.x / 8.0);
	float rad = UV2.x - k * 8.0;
	lamp = k / 4.0;
	mode = floor(UV2.y / 8192.0);
	along = UV2.y - mode * 8192.0;
	side = UV.x; y = UV.y; lit = COLOR.a;
	paint = pow(COLOR.rgb, vec3(2.2));
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 t = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	across = normalize(cross(t, v.xyz) + vec3(1e-5, 0.0, 0.0));
	px = abs(v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));   // [1][1] is negative here
	// Drawn a pixel wider than it is; the fragment works out exact coverage, so thin ropes stay smooth lines.
	rpx = max(rad / px, lamp > 0.0 ? 0.55 : 0.36);
	float r = (rpx + 0.8) * px;
	alpha = pow(clamp(rad / (rpx * px), 0.0, 1.0), lamp > 0.0 ? mix(1.0, 0.45, night) : 0.8);
	v.xyz += across * side * r;
	VERTEX = v.xyz;
	NORMAL = normalize(-v.xyz);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = abs(side) * (rpx + 0.8);
	float cover = clamp(rpx + 0.5 - d, 0.0, 1.0) * min(rpx * 2.0, 1.0);
	float q = clamp(side * (rpx + 0.8) / max(rpx, 0.5), -1.0, 1.0);
	vec3 to_eye = normalize(-VERTEX);
	NORMAL = normalize(normalize(across) * q + to_eye * sqrt(max(1.0 - q * q, 0.02)));
	ALBEDO = paint;
	ROUGHNESS = 0.6;
	vec3 e = paint * vec3(1.0, 0.72, 0.46) * lit * night * 1.6;
	if (lamp > 0.0) {
		// Lamps every 1.5 m melt into a line of light with distance.
		float bead = mix(smoothstep(0.30, 0.12, abs(fract(y / 1.5) - 0.5)) * 2.6, 1.0, smoothstep(0.08, 0.5, px));
		float level = 0.62;
		if (mode > 0.5) {   // Slow swells travel along the bridge; the music lifts them. Well below 1 Hz.
			float w = sin(along * 0.011 - TIME * 0.42 + 0.8 * sin(y * 0.045 + TIME * 0.19)) * 0.5 + 0.5;
			float v = sin(along * 0.0043 + TIME * 0.23 + y * 0.03) * 0.5 + 0.5;
			float m = music_band(fract(along / 700.0) * 0.8 + 0.1);
			level = 0.12 + 0.75 * w * (0.45 + 0.55 * v) + music_active * 0.55 * smoothstep(0.15, 0.8, m) * w;
		}
		e += vec3(1.0, 0.95, 0.86) * lamp * level * bead * night;
	}
	EMISSION = e;
	ALPHA = alpha * cover;
}
