// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// The thin upper clouds (M8-99, M8-100): the sky draws them for an eye below them, the quad of the lower clouds for an eye
// above them, where they lie in front of the ground.

const float UPPER_WIDTH = 26000.0;

// `at` = place in the sheet, the wind already taken off; result 0 (clear) to 1.
float upper_body(sampler2D map, vec2 at, float share) {
	vec4 sky = texture(map, at / UPPER_WIDTH);
	float fine = texture(map, at / (UPPER_WIDTH * 0.23)).a;
	float body = clamp((sky.b - 1.0 + share + 0.22 * (fine - 0.5)) / 0.5, 0.0, 1.0);
	return body * (0.35 + 0.35 * sky.a + 0.3 * fine);
}

// The sheet is too thin to be seen from inside: an aircraft crosses it without an edge.
float upper_apart(float gap) {
	return smoothstep(60.0, 700.0, abs(gap));
}
