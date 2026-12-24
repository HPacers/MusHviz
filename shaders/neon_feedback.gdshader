shader_type canvas_item;

// Xbox 360 Neon: ping-pong фидбек. Каждый кадр один SubViewport смешивает
// текущий кадр источника с предыдущим кадром фидбека (зум + вращение + затухание).
// Глобальные параметры: sub_bass, bass, mids, highs, energy, beat.

uniform sampler2D screen_tex : filter_linear, repeat_disable;
uniform sampler2D prev_tex : filter_linear, repeat_disable;
uniform float zoom = 0.99;
uniform float rotation_speed = 0.004;
uniform float fade = 0.93;
uniform float swirl = 0.0;

void fragment() {
	vec2 uv = UV - 0.5;
	float ang = rotation_speed + swirl + beat * 0.01;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	uv = rot * uv / zoom;
	vec3 prev = texture(prev_tex, uv + 0.5).rgb * fade;
	vec3 scr = texture(screen_tex, UV).rgb;
	vec3 col = max(scr, prev);
	col += vec3(0.1, 0.2, 0.4) * beat * 0.2;
	COLOR = vec4(col, 1.0);
}
