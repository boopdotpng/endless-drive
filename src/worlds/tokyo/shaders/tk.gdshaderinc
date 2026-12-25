// Shared by Tokyo's own surfaces. Needs common.gdshaderinc first.
// Tunnel light: orange lamps every 8 m on both walls, painted in because real lights only reach the first 100 m.
vec3 tunnel_light(float along, float height) {
	float p = 0.5 + 0.5 * cos(along * 6.28318 / 8.0);
	return vec3(1.0, 0.47, 0.13) * (0.30 + 0.55 * p * p) * mix(0.75, 1.25, clamp(height / 5.0, 0.0, 1.0));
}
