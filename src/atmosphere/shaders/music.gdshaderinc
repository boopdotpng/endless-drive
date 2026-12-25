// Live music, published by music.gd. Everything is neutral when music_active is 0.
global uniform float music_active;
global uniform float music_bass;
global uniform float music_level;
global uniform float music_beat;
global uniform vec4 music_tint : source_color;
global uniform sampler2D music_spectrum : filter_linear, repeat_disable;

// Slow breathing with the bass and a small lift on beats, within +-35 %.
float music_breathe() {
	return 1.0 + music_active * clamp(0.18 * (music_bass - 0.45) + 0.05 * music_beat, -0.08, 0.12);
}
float music_band(float x) { return textureLod(music_spectrum, vec2(clamp(x, 0.03, 0.97), 0.5), 0.0).r; }
