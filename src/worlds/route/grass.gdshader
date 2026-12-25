shader_type spatial;
render_mode cull_disabled;
// Grass blades as plain triangles; they shrink into the ground with distance.
global uniform float wetness;
uniform vec2 focus;
uniform float reach = 70.0;
uniform vec3 c_dry; uniform vec3 c_green;
varying vec3 col;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float f = 1.0 - smoothstep(reach * 0.55, reach, distance(o.xz, focus));
	float h = VERTEX.y;
	VERTEX.y *= f;
	VERTEX.x += (sin(TIME * 2.1 + INSTANCE_CUSTOM.y * 6.28) * 0.09 + sin(TIME * 0.7 + INSTANCE_CUSTOM.y * 3.0) * 0.07) * h * h;
	if (f <= 0.01) VERTEX = vec3(0.0, -2.0, 0.0);
	col = mix(c_dry, c_green, INSTANCE_CUSTOM.x) * (0.45 + 1.1 * h) * (0.8 + 0.4 * COLOR.r);
	NORMAL = normalize(vec3(NORMAL.x * 0.35, 1.0, NORMAL.z * 0.35));
}

void fragment() {
	ALBEDO = col * (1.0 - 0.3 * wetness);
	ROUGHNESS = mix(0.9, 0.55, wetness);
	SPECULAR = 0.2;
	BACKLIGHT = col * 0.5;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
