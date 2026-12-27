// Painted sheet metal of aircraft and vehicles (M8-49): panels with seams, rivets, scuffed edges, grime drawn
// back by the airflow and slightly different panels. Everything follows from the position in model metres, so it
// is sharp at every distance and needs no texture. `px` = size of a pixel in metres; lines thinner than a pixel
// fade instead of turning into a black grid.

// The Compatibility renderer shades in sRGB values, the others in linear ones. The paint is mixed in linear values:
// `paint_linear` takes a colour in, `paint_shown` hands it to the renderer.
vec3 paint_linear(vec3 colour) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(pow((colour + 0.055) / 1.055, vec3(2.4)), colour / 12.92, lessThan(colour, vec3(0.04045)));
#else
	return colour;
#endif
}

vec3 paint_shown(vec3 colour) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(1.055 * pow(max(colour, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, colour * 12.92, lessThan(colour, vec3(0.0031308)));
#else
	return colour;
#endif
}

float paint_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float paint_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(paint_hash(i), paint_hash(i + vec2(1.0, 0.0)), t.x),
			mix(paint_hash(i + vec2(0.0, 1.0)), paint_hash(i + vec2(1.0)), t.x), t.y);
}

// Coverage of a line of half width `radius` at distance `d`, at most what it covers of a pixel.
float paint_line(float d, float radius, float px) {
	return (1.0 - smoothstep(max(radius - px, 0.0), radius + px, d)) * min(1.0, 2.0 * radius / px);
}

// Seam positions along the fuselage: one per frame, shifted a little.
float paint_frame(float i) {
	return (i + 0.36 * (paint_hash(vec2(i, 17.0)) - 0.5)) * 0.92;
}

struct Paint {
	vec3 tint;
	float rough;
	float bare; // Share of bare metal, 0..1.
	vec3 bump; // Added to the normal, model space.
};

Paint painted_metal(vec3 p, vec3 n, vec3 colour, float px) {
	vec3 an = abs(n);
	bool deck = an.y > max(an.x, an.z);
	bool front = !deck && an.z > an.x;
	// `along` runs with the airflow (z), `across` around the body or along the wing.
	float along = front ? p.x : p.z;
	float across = deck ? p.x : p.y;
	float near = 1.0 - smoothstep(0.004, 0.03, px);

	float i = floor(along / 0.92);
	if (along < paint_frame(i)) {
		i -= 1.0;
	} else if (along > paint_frame(i + 1.0)) {
		i += 1.0;
	}
	float to_frame = min(along - paint_frame(i), paint_frame(i + 1.0) - along);
	float side = deck ? 3.0 : 5.0;
	float pitch = mix(0.52, 0.95, paint_hash(vec2(i, side)));
	float shifted = across / pitch + paint_hash(vec2(i, side + 8.0));
	float j = floor(shifted);
	float to_stringer = min(shifted - j, 1.0 - shifted + j) * pitch;
	float seam_at = min(to_frame, to_stringer);
	float seam = paint_line(seam_at, 0.006, px);

	float panel = paint_hash(vec2(i * 3.0 + side, j));
	float cloud = paint_noise(vec2(along * 0.7, across * 0.9) + side);
	float grit = paint_noise(vec2(along, across) * 9.0);
	// Streaks: long noise along the airflow, stronger behind a frame.
	float streak = paint_noise(vec2(across * 11.0, along * 0.55 + side));
	float behind = exp(-(along - paint_frame(i)) * 2.6);
	float grime = smoothstep(0.42, 0.95, streak) * (0.35 + 0.65 * behind) + 0.35 * smoothstep(0.55, 0.9, cloud);

	Paint out_;
	out_.tint = colour * (0.95 + 0.1 * panel) * (0.93 + 0.14 * cloud);
	out_.tint = mix(out_.tint, out_.tint * vec3(0.56, 0.52, 0.47), grime * (n.y < -0.4 ? 0.62 : 0.42));
	// Sun-bleached upper sides.
	out_.tint = mix(out_.tint, vec3(dot(out_.tint, vec3(0.3, 0.55, 0.15))) * 1.12 + 0.02, 0.13 * max(n.y, 0.0) * cloud);

	float rivet_row = abs(seam_at - 0.03);
	float beat = abs(fract((to_frame < to_stringer ? across : along) / 0.075) - 0.5) * 0.075;
	float rivet = paint_line(length(vec2(rivet_row, beat)), 0.0062, px) * near;
	float chip = smoothstep(0.68, 0.9, grit + 0.28 * paint_noise(vec2(along, across) * 31.0) - 0.16)
			* (1.0 - smoothstep(0.004, 0.034, seam_at)) * near;
	out_.bare = clamp(chip * 0.6, 0.0, 1.0);
	out_.tint = mix(out_.tint, vec3(0.46, 0.47, 0.48), out_.bare);
	out_.tint *= 1.0 - 0.62 * seam;
	out_.tint *= 1.0 - 0.3 * rivet;
	out_.rough = 0.36 + 0.1 * (panel - 0.5) + 0.3 * grime + 0.12 * cloud - 0.06 * out_.bare;

	// The sheet dips towards a seam: light catches one edge and leaves the other.
	float slope = (1.0 - smoothstep(0.0, 0.028, seam_at)) * near * 0.3;
	float dir = 0.0;
	if (to_frame < to_stringer) {
		dir = along - paint_frame(i) < paint_frame(i + 1.0) - along ? -1.0 : 1.0;
		out_.bump = (front ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0)) * dir * slope;
	} else {
		dir = shifted - j < 0.5 ? -1.0 : 1.0;
		out_.bump = (deck ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)) * dir * slope;
	}
	// Thin sheet is never quite flat.
	out_.bump += (vec3(grit, cloud, streak) - 0.5) * 0.05 * near;
	return out_;
}

// Sky and ground mirrored in the lacquer: cheap, and the same with every renderer.
vec3 lacquer_shine(vec3 reflected, float facing, float rough) {
	float fresnel = 0.035 + 0.965 * pow(1.0 - facing, 5.0);
	vec3 sky = mix(vec3(0.10, 0.095, 0.08), vec3(0.42, 0.55, 0.72), smoothstep(-0.12, 0.45, reflected.y));
	return sky * fresnel * (1.0 - rough) * 0.75;
}

// Autumn camouflage of the Red clans (M8-51): ochre, brown and olive patches with rust red ones between them,
// pale sand below. The patches follow the position in model metres, so they run on over seams of the picture.
vec3 autumn_camouflage(vec3 p, vec3 n, float light) {
	vec2 at = vec2(p.x + 0.35 * p.y, p.z + 0.5 * p.y);
	float large = paint_noise(at * 0.55 + vec2(5.0, 9.0)) * 0.68 + paint_noise(at * 1.7 + 21.0) * 0.32;
	float second = paint_noise(at * 0.48 + vec2(41.0, 3.0)) * 0.66 + paint_noise(at * 1.9 + 57.0) * 0.34;
	float third = paint_noise(at * 0.62 + vec2(13.0, 71.0)) * 0.7 + paint_noise(at * 2.1 + 87.0) * 0.3;
	vec3 tint = vec3(0.300, 0.180, 0.070);
	tint = mix(tint, vec3(0.115, 0.062, 0.030), smoothstep(0.53, 0.555, large));
	tint = mix(tint, vec3(0.135, 0.130, 0.048), smoothstep(0.55, 0.575, second));
	tint = mix(tint, vec3(0.300, 0.038, 0.018), smoothstep(0.61, 0.635, third));
	tint = mix(tint, vec3(0.330, 0.250, 0.150), smoothstep(0.35, 0.65, -n.y));
	return tint * light;
}

// Lower half of the Red aircraft: dark earth that fades into sand on the underside.
vec3 autumn_belly(vec3 p, vec3 n) {
	float cloud = paint_noise(p.xz * 0.9 + vec2(31.0, 6.0));
	return mix(vec3(0.150, 0.092, 0.050), vec3(0.330, 0.250, 0.150), smoothstep(0.1, 0.75, -n.y + 0.3 * (cloud - 0.5)));
}

// Tone of a splinter: 0 light, 1 middle, 2 dark; the shares follow the owner's picture.
vec3 splinter_tone(vec2 cell) {
	float h = paint_hash(cell + vec2(3.0, 19.0));
	if (h < 0.42) {
		return vec3(0.270, 0.368, 0.500);
	}
	return h < 0.68 ? vec3(0.110, 0.168, 0.245) : vec3(0.044, 0.071, 0.112);
}

// Winter camouflage of the Blue clans (M8-52): straight-edged splinters in light, middle and dark grey-blue, pale
// below, with a few yellow maintenance marks. Splinters = nearest of the scattered points of a slanted grid.
vec3 winter_camouflage(vec3 p, vec3 n, float light, float px) {
	vec2 at = mat2(vec2(0.80, 0.42), vec2(-0.36, 0.52)) * vec2(p.x + 0.55 * p.y, p.z - 0.6 * p.y) + vec2(7.3, 2.6);
	vec2 cell = floor(at);
	vec2 best = cell;
	vec2 next = cell;
	float near = 1e3;
	float after = 1e3;
	for (int i = 0; i < 9; i++) {
		vec2 there = cell + vec2(float(i % 3), float(i / 3)) - 1.0;
		vec2 point = there + 0.08 + 0.84 * vec2(paint_hash(there), paint_hash(there + vec2(37.0, 11.0)));
		float d = length(point - at);
		if (d < near) {
			after = near;
			next = best;
			near = d;
			best = there;
		} else if (d < after) {
			after = d;
			next = there;
		}
	}
	vec3 tint = mix(splinter_tone(next), splinter_tone(best), smoothstep(-px, px, after - near));
	vec2 plate = vec2(p.x, p.z) / vec2(0.9, 1.3);
	vec2 off = abs(fract(plate) - 0.5) * vec2(0.9, 1.3);
	float mark = step(0.74, paint_hash(floor(plate) + 5.0)) * step(0.6, n.y) * (1.0 - smoothstep(0.02, 0.05, px))
			* step(off.x, 0.055) * step(off.y, 0.03);
	tint = mix(tint, vec3(0.62, 0.40, 0.03), mark);
	tint = mix(tint, vec3(0.340, 0.415, 0.500), smoothstep(0.35, 0.65, -n.y));
	return tint * light;
}
