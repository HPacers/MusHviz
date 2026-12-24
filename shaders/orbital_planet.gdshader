shader_type spatial;
render_mode unshaded, cull_back;

// Orbital / Gaia (PS3 Earth): планета с атмосферным Fresnel-ореолом,
// пульсирующими «огородними огнями» (noise) и energy-сеткой от частот.
// Параметры частот — uniform'ы, обновляются AudioAnalyzer.push_to_material().

uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float beat = 0.0;
uniform float flash = 0.0;
uniform vec4 atmosphere_color = vec4(0.2, 0.8, 3.0, 1.0);
uniform vec4 city_color = vec4(3.0, 1.5, 0.4, 1.0);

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
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float n = noise(v_uv * vec2(60.0, 30.0));
	float cities = step(0.82, n) * (0.5 + bass + beat * 0.8 + flash);
	float grid = pow(abs(sin(v_uv.x * 60.0) * sin(v_uv.y * 30.0)), 10.0) * (0.2 + mids * 0.6);
	vec3 col = vec3(0.02, 0.03, 0.08);
	col += atmosphere_color.rgb * fresnel * (1.1 + beat * 0.4 + flash);
	col += city_color.rgb * (cities + grid);
	ALBEDO = col;
	ALPHA = 1.0;
}
