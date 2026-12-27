// Fire below the menus (M8-46): glow and low flames at the lower edge and sparks that rise from them. Added to the
// picture behind it. Everything is computed from the clock, so it needs no particles and no nodes.
// Lengths are shares of the screen height, `p.y` goes up from the lower edge.
shader_type canvas_item;
render_mode blend_add, unshaded;

// Smooth seamless noise, 0..1.
uniform sampler2D noise : repeat_enable, filter_linear;
// Width / height of the screen.
uniform float aspect = 1.777;
// Sheets of sparks, far to near.
uniform int sheets : hint_range(1, 5) = 5;
// 0 = steady glow, 1 = full flicker.
uniform float flicker : hint_range(0.0, 1.0) = 1.0;
uniform float strength : hint_range(0.0, 2.0) = 1.0;

vec3 random3(vec2 cell) {
	vec3 q = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// Colour of glowing matter: 0 = dying red, 1 = white-hot.
vec3 heat(float t) {
	return vec3(1.0, 0.16, 0.02) * smoothstep(0.0, 0.45, t)
		+ vec3(0.0, 0.42, 0.05) * smoothstep(0.2, 0.75, t)
		+ vec3(0.0, 0.32, 0.55) * smoothstep(0.65, 1.0, t);
}

// How much burns under this place: most at the corners, little under the middle.
float hearth(float x) {
	float side = abs(x / aspect - 0.5) * 2.0;
	return mix(0.25, 1.0, smoothstep(0.25, 0.95, side));
}

// One sheet of sparks: a grid that rises column by column, with at most one spark in a cell.
vec3 sparks(vec2 p, float cell, float speed, float seed) {
	float drift = texture(noise, vec2(p.x * 0.35 + seed * 0.17, p.y * 0.6 - TIME * 0.05)).r - 0.5;
	vec2 q = vec2(p.x + drift * 0.16 * smoothstep(0.0, 0.6, p.y), p.y) / cell;
	float column = floor(q.x);
	float rise = speed * mix(0.65, 1.35, random3(vec2(column, seed)).x) / cell;
	q.y -= TIME * rise;
	vec2 id = vec2(column, floor(q.y));
	vec3 r = random3(id + seed * 19.7);
	vec3 s = random3(id.yx + seed * 7.3 + 41.0);
	vec2 spot = 0.5 + (r.xy - 0.5) * 0.5;
	// Height of this spark now, and the height at which it burns out.
	float height = (id.y + spot.y + TIME * rise) * cell;
	float reach = mix(0.12, 1.05, s.x * s.x);
	float life = 1.0 - smoothstep(reach * 0.35, reach, height);
	float lit = step(r.z, 0.8 * hearth((column + 0.5) * cell));
	vec2 d = fract(q) - spot;
	// Fast sparks draw a short streak that leans with the wind.
	d.x += d.y * drift * 1.6;
	d.y *= mix(0.32, 0.6, s.y);
	float size = mix(0.024, 0.058, s.z);
	float dist = length(d);
	float core = smoothstep(size, size * 0.25, dist);
	float halo = exp(-dist * dist / (size * size * 9.0)) * 0.4;
	float twinkle = 1.0 - flicker * 0.45 * (0.5 + 0.5 * sin(TIME * mix(5.0, 13.0, r.x) + r.y * 6.28));
	float glow = lit * life * twinkle * smoothstep(0.5, 0.36, abs(d.x));
	return (heat(0.35 + 0.6 * life) * core * 1.7 + heat(0.3 + 0.2 * life) * halo) * glow;
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, 1.0 - UV.y);
	float bed = hearth(p.x);
	vec3 light = vec3(0.0);
	// Glow of the fire on the metal, breathing slowly.
	float breath = mix(0.75, texture(noise, vec2(TIME * 0.11, p.x * 0.08)).r + 0.25, flicker);
	light += vec3(0.62, 0.19, 0.035) * exp(-p.y * 4.2 / (0.45 + bed)) * bed * breath * 0.5;
	// Low flames: two layers of noise that rise at different speeds, cut off higher where more burns.
	float low = texture(noise, vec2(p.x * 0.9, p.y * 0.55 - TIME * 0.22)).r;
	float high = texture(noise, vec2(p.x * 2.9 + 0.37 + low * 0.18, p.y * 1.3 - TIME * 0.52)).r;
	float flame = low * 0.56 + high * 0.44 - p.y * (3.2 / (0.25 + bed)) - 0.18;
	float hot = smoothstep(0.0, 0.42, flame);
	light += heat(hot * 0.8) * hot * bed * 0.85;
	float cell = 0.075;
	for (int i = 0; i < sheets; i++) {
		light += sparks(p, cell, 0.1 + 0.055 * float(i), float(i) + 1.0) * (0.55 + 0.13 * float(i));
		cell *= 1.38;
	}
	COLOR = vec4(light * strength, 1.0);
}
