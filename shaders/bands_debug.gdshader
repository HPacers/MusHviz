shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// Тестовый режим: 5 HDR-столбцов на параметрах AudioAnalyzer (uniform'ы).
// Эмиссивные значения намеренно выше 1.0, чтобы worked HDR Glow (bloom).

uniform float sub_bass = 0.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float highs = 0.0;
uniform float energy = 0.0;
uniform float beat = 0.0;

varying vec2 uv;

float bar_mask(float x, float center, float half_width, float height) {
	float inside_x = 1.0 - step(half_width, abs(x - center));
	float inside_y = step(uv.y, height);
	return inside_x * inside_y;
}

void vertex() {
	uv = UV;
}

void fragment() {
	float peak = max(max(sub_bass, bass), max(mids, highs));
	float m = 0.0;
	m += bar_mask(uv.x, 0.1, 0.06, sub_bass);
	m += bar_mask(uv.x, 0.3, 0.06, bass);
	m += bar_mask(uv.x, 0.5, 0.06, mids);
	m += bar_mask(uv.x, 0.7, 0.06, highs);
	m += bar_mask(uv.x, 0.9, 0.06, peak);
	float beat_flash = beat * 0.25 * (1.0 - uv.y);
	vec3 col = mix(vec3(0.2, 1.5, 3.0), vec3(3.0, 0.4, 1.2), uv.x);
	ALBEDO = col * (m + beat_flash);
	ALPHA = 1.0;
}
