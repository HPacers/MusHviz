shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// PS3 Silk Waves: вершинная деформация шёлковых лент от частот + Fresnel/HDR-края.
// Параметры частот — обычные uniform'ы, обновляются AudioAnalyzer.push_to_material().
// Лёгкий value-noise без циклов — подходит для мобильного GPU.

uniform float sub_bass = 0.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float highs = 0.0;
uniform float energy = 0.0;
uniform float beat = 0.0;
uniform float layer_offset = 0.0;
uniform float layer_speed = 1.0;
uniform vec4 palette_a = vec4(0.2, 0.6, 1.0, 1.0);
uniform vec4 palette_b = vec4(0.2, 1.5, 3.0, 1.0);

varying vec2 v_uv;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y);
}

void vertex() {
	v_uv = UV;
	vec3 pos = VERTEX;
	float t = TIME * layer_speed;
	float w1 = sin(pos.x * 3.0 + t * (0.6 + highs * 2.0) + layer_offset) * (0.12 + bass * 0.45);
	float w2 = sin(pos.x * 7.0 - t * (0.4 + mids * 1.5) + pos.y * 2.0 + layer_offset) * (0.04 + sub_bass * 0.25);
	float n = noise(pos.xy * 2.0 + vec2(t * 0.15 + layer_offset, 0.0)) - 0.5;
	pos.z += w1 + w2 + n * (0.08 + energy * 0.35) + beat * 0.15;
	VERTEX = pos;
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 col = mix(palette_a.rgb, palette_b.rgb, v_uv.x);
	col *= 0.35 + fresnel * 2.2;
	col += palette_b.rgb * beat * 0.4;
	ALBEDO = col;
	ALPHA = clamp(0.22 + fresnel * 0.78, 0.0, 1.0);
}
