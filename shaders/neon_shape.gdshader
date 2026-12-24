shader_type spatial;
render_mode unshaded, cull_disabled;

// Неоновые фигуры Neon-режима: HDR-эмиссия (>1.0) от частот и битов.
// Параметры частот — uniform'ы, обновляются AudioAnalyzer.push_to_material().

uniform float mids = 0.0;
uniform float beat = 0.0;
uniform vec4 neon_color = vec4(0.2, 1.5, 3.0, 1.0);
uniform float flash = 0.0;

void fragment() {
	float pulse = 0.6 + mids * 0.8 + beat * 0.6 + flash;
	ALBEDO = neon_color.rgb * pulse;
	ALPHA = 1.0;
}
