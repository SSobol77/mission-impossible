// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Water of every map (M8-70): the river of the border and the lakes and seas of the biomes. Four trains of waves give a
// slope, the engine reflects the sky in it, so the water follows the weather and the night by itself. Waves smaller
// than a pixel (px) are left out: they would flicker from the height of a bomber. No textures, no extra pass.

float water_seed(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Smooth noise in -0.5..0.5 (x) and its slope along both axes (yz).
vec3 water_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = water_seed(i);
	float b = water_seed(i + vec2(1.0, 0.0));
	float c = water_seed(i + vec2(0.0, 1.0));
	float d = water_seed(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y - 0.5,
			du * (vec2(b - a, c - a) + k * u.yx));
}

// Waves of `length_m` metres that run along `way`, wider across it than along it.
vec3 water_train(vec2 at, vec2 way, float length_m, float speed, float t, float px) {
	float shown = 1.0 - smoothstep(0.18, 0.55, px / length_m);
	if (shown <= 0.0) {
		return vec3(0.0);
	}
	vec2 side = vec2(-way.y, way.x);
	vec2 local = vec2(dot(at, way) - speed * t, dot(at, side) * 0.45) / length_m;
	vec3 wave = water_noise(local);
	return vec3(wave.x, way * wave.y + side * wave.z * 0.45) * shown;
}

// Colour (rgb) and roughness (a) of the water at `at` (metres). `shore_m`: metres from the edge of the water,
// `depth`: 0 at the edge to 1 where the bottom is out of sight, `flow`: direction of current or wind,
// `swell`: 0 a calm river, 1 the open sea. `normal` is the surface in the space of the world.
vec4 water_look(vec2 at, vec2 flow, float shore_m, float depth, float swell, vec3 shallow, vec3 deep, float t, float px,
		out vec3 normal) {
	vec2 turned = vec2(flow.x * 0.82 - flow.y * 0.57, flow.x * 0.57 + flow.y * 0.82);
	vec2 back = vec2(flow.x * 0.91 + flow.y * 0.42, -flow.x * 0.42 + flow.y * 0.91);
	vec3 waves = water_train(at, turned, mix(21.0, 38.0, swell), mix(1.6, 5.0, swell), t, px) * mix(0.5, 1.1, swell);
	waves += water_train(at + 31.0, back, mix(8.5, 15.0, swell), mix(1.9, 3.4, swell), t, px) * 0.62;
	waves += water_train(at - 17.0, flow, 3.4, 1.5, t, px) * 0.42;
	waves += water_train(at + 7.0, turned, 1.3, 0.9, t, px) * 0.24;
	float calm = smoothstep(0.0, 0.25, depth);
	// From high above the long waves alone would look like stripes.
	waves *= mix(1.0, 0.4, smoothstep(0.08, 0.9, px));
	vec2 slope = waves.yz * mix(0.19, 0.2, swell) * mix(0.45, 1.0, calm);
	normal = normalize(vec3(-slope.x, 1.0, -slope.y));

	// Light that comes back out of the water: greener where it is thin, on crests and over the shoals.
	float shoal = water_noise(at * 0.013 + 3.7).x;
	vec3 tint = mix(shallow, deep, smoothstep(0.0, 1.0, depth + shoal * 0.35));
	tint *= 1.0 + waves.x * 0.75;
	tint += shallow * 0.35 * smoothstep(0.25, 0.75, waves.x);

	// Lines of foam that roll in and break up at the edge, and white caps on the open sea.
	float ragged = water_noise(at * 0.35 + flow * t * 0.2).x + 0.6 * water_noise(at * 1.1 - flow * t * 0.35).x;
	float roll = 0.5 + 0.5 * sin(shore_m * 1.5 + t * 1.1 + ragged * 5.0);
	float reach = mix(2.2, 7.0, swell);
	float foam = (1.0 - smoothstep(0.0, reach, shore_m)) * smoothstep(0.45, 0.95, roll + ragged * 0.7);
	foam = max(foam, (1.0 - smoothstep(0.0, 0.9, shore_m + ragged)) * mix(0.3, 0.85, swell));
	foam = max(foam, swell * calm * smoothstep(0.62, 0.95, waves.x + ragged * 0.55) * 0.8);
	foam *= 1.0 - smoothstep(0.7, 3.5, px) * 0.6;
	// Far away the waves that are too small to draw spread the reflection instead.
	float rough = mix(0.07, 0.24, smoothstep(0.05, 3.0, px));
	return vec4(mix(tint, vec3(0.72, 0.79, 0.80), clamp(foam, 0.0, 1.0)), mix(rough, 0.7, clamp(foam, 0.0, 1.0)));
}
