shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Camera-facing thin iron struts and cables for Eiffel Tower spire and ornate bridge metalwork.
global uniform float night;
varying float side;
varying float alpha;
varying vec3 across;
varying flat vec3 paint;
varying flat float lit;
varying flat float lamp;
varying float y;
varying float px;
varying float rpx;
void vertex() {
	float k = floor(UV2.x / 8.0);
	float rad = UV2.x - k * 8.0;
	lamp = k / 4.0;
	side = UV.x; y = UV.y; lit = COLOR.a;
	paint = pow(COLOR.rgb, vec3(2.2));
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 t = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	across = normalize(cross(t, v.xyz) + vec3(1e-5, 0.0, 0.0));
	px = abs(v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	rpx = max(rad / px, lamp > 0.0 ? 0.55 : 0.38);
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
	ROUGHNESS = 0.52;
	vec3 e = paint * vec3(1.0, 0.72, 0.34) * lit * night * 1.9;
	if (lamp > 0.0) {
		float bead = mix(smoothstep(0.30, 0.12, abs(fract(y / 2.2) - 0.5)) * 2.4, 1.0, smoothstep(0.08, 0.5, px));
		e += vec3(1.0, 0.84, 0.48) * lamp * 0.75 * bead * night;
	}
	EMISSION = e;
	ALPHA = alpha * cover;
}
