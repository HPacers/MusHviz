shader_type sky;

// Orbital / Gaia: звёздное небо (hash-звёзды с мерцанием) + лёгкий бит-пульс.
// beat — uniform, обновляется AudioAnalyzer.push_to_material().

uniform float beat = 0.0;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = hash(floor(dir * 300.0));
	float star = step(0.997, h);
	float twinkle = 0.7 + 0.3 * sin(TIME * 2.0 + h * 100.0);
	vec3 col = vec3(0.005, 0.008, 0.02);
	col += vec3(0.8, 0.9, 1.2) * star * twinkle;
	col += vec3(0.05, 0.02, 0.1) * beat;
	COLOR = col;
}
