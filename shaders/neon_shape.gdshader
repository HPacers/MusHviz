shader_type spatial;
render_mode unshaded, cull_disabled;

// Неоновые фигуры Neon-режима: HDR-эмиссия (>1.0) от частот и битов.
// Глобальные параметры: sub_bass, bass, mids, highs, energy, beat.

uniform vec4 neon_color = vec4(0.2, 1.5, 3.0, 1.0);
uniform float flash = 0.0;

void fragment() {
	float pulse = 0.6 + mids * 0.8 + beat * 0.6 + flash;
	ALBEDO = neon_color.rgb * pulse;
	ALPHA = 1.0;
}
