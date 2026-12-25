// Vertices with UV.x = 1 turn around the pop-up hinge (y, z in car space).
uniform vec2 hinge = vec2(0.5, -1.4);
uniform float popup : hint_range(0.0, 1.0) = 0.0;
vec3 pop_dir(vec3 v, float f) {
	float a = 0.5 * popup * f;
	float c = cos(a), s = sin(a);
	return vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z);
}
vec3 pop_pos(vec3 v, float f) {
	vec3 o = vec3(0.0, hinge);
	return pop_dir(v - o, f) + o;
}
