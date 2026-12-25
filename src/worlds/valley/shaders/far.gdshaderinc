// Everything past six kilometres is drawn closer in, along the same line of sight, to fit the camera's range.
uniform vec3 haze = vec3(0.6, 0.4, 0.3);
uniform float fog = 0.00016;
vec3 squeeze(vec3 v) {
	float l = length(v);
	return l > 5000.0 ? v / l * (5000.0 + 3600.0 * (1.0 - exp(-(l - 5000.0) / 11000.0))) : v;
}
float haze_at(float l) { return 1.0 - exp(-fog * (min(l, 3500.0) + max(l - 3500.0, 0.0) * 0.45)); }
