// Aircraft with a picture (atlas) of their own (M8-49): the picture gives the colours, the rest is added from the
// position on the airframe: panels, rivets, grime and scuffs (pal_neu_paint), a two-tone camouflage in the clan
// colour, the clan badge, soot behind the exhausts, clear canopies. Dark parts (tyres, blades) stay as painted.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

#include "res://assets/palette/pal_neu_paint.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Darker patches on the coloured upper sides.
uniform float camouflage : hint_range(0.0, 1.0) = 0.6;
// Badge on both sides of the body: z, y, radius; on the wings: distance from the middle, z, radius. 0 = none.
uniform vec3 body_badge = vec3(0.0);
uniform vec3 wing_badge = vec3(0.0);
// End of the exhaust pipes on the nose: z, y, length of the soot behind them. 0 = none.
uniform vec3 exhaust = vec3(0.0);
// Grey-blue areas of the picture are glass.
uniform float glass : hint_range(0.0, 1.0) = 1.0;

varying vec3 rest_position;
varying vec3 rest_normal;

void vertex() {
	rest_position = VERTEX;
	rest_normal = NORMAL;
}

// Ring with the chevron of the clans, 1 inside the lines. `at` in badge radii, y up.
float badge(vec2 at, float soft) {
	float r = length(at);
	float ring = 1.0 - smoothstep(0.09 - soft, 0.09 + soft, abs(r - 0.88));
	vec2 arm = vec2(abs(at.x), at.y + 0.42);
	vec2 along = normalize(vec2(0.55, 0.92));
	float t = clamp(dot(arm, along), 0.0, 0.92);
	float chevron = 1.0 - smoothstep(0.13 - soft, 0.13 + soft, length(arm - along * t));
	return max(ring, chevron * step(r, 0.8));
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb;
	vec3 p = rest_position;
	vec3 n = normalize(rest_normal);
	float px = max(0.0001, length(fwidth(p)) * 0.6);
	float high = max(colour.r, max(colour.g, colour.b));
	float low = min(colour.r, min(colour.g, colour.b));
	float saturation = (high - low) / max(high, 0.001);

	// Glass: a dull blue between the clear paint and the greys (linear values).
	float is_glass = glass * step(colour.r * 1.7, colour.b) * step(colour.b, 0.24) * step(colour.b * 0.42, colour.g)
			* smoothstep(0.35, 0.55, saturation);
	float is_paint = smoothstep(0.035, 0.09, high) * (1.0 - is_glass);
	float coloured = smoothstep(0.55, 0.8, saturation) * is_paint;

	float patches = paint_noise(p.xz * 0.62 + vec2(p.y * 0.4, 3.0)) * 0.7 + paint_noise(p.xz * 1.9 + 11.0) * 0.3;
	float dark = smoothstep(0.49, 0.53, patches) * smoothstep(-0.55, -0.2, n.y);
	colour *= mix(vec3(1.0), vec3(0.47, 0.5, 0.56), dark * coloured * camouflage);

	float mark = 0.0;
	if (body_badge.z > 0.0 && abs(n.x) > 0.55) {
		vec2 at = (vec2(p.z * -sign(n.x), p.y) - vec2(body_badge.x * -sign(n.x), body_badge.y)) / body_badge.z;
		mark = badge(at, px / body_badge.z);
	}
	if (wing_badge.z > 0.0 && abs(n.y) > 0.6) {
		vec2 at = (vec2(abs(p.x), -p.z) - vec2(wing_badge.x, -wing_badge.y)) / wing_badge.z;
		mark = max(mark, badge(at, px / wing_badge.z));
	}
	// Light on the colour, dark on the light underside.
	float pale = smoothstep(0.36, 0.44, low);
	colour = mix(colour, mix(vec3(0.8, 0.77, 0.68), vec3(0.05, 0.09, 0.2), pale), mark * is_paint);

	Paint metal = painted_metal(p, n, colour, px);
	vec3 tint = mix(colour, metal.tint, is_paint);
	float rough = mix(0.62, metal.rough, is_paint);
	if (exhaust.z > 0.0) {
		float back = (p.z - exhaust.x) / exhaust.z;
		float spread = 0.07 + 0.16 * max(back, 0.0);
		float off = (p.y - exhaust.y + 0.1 * max(back, 0.0)) / spread;
		float soot = smoothstep(-0.25, 0.05, back) * (1.0 - smoothstep(0.15, 1.0, back)) * exp(-off * off)
				* step(0.12, abs(p.x)) * smoothstep(0.1, 0.5, abs(n.x));
		soot *= 0.6 + 0.6 * paint_noise(vec2(p.y * 24.0, p.z * 1.5));
		tint = mix(tint, vec3(0.018, 0.016, 0.015), clamp(soot, 0.0, 0.85));
		rough = mix(rough, 0.85, soot);
	}
	if (is_glass > 0.5) {
		// Frames of the canopy, darker glass with a bright upper edge.
		tint = mix(vec3(0.012, 0.03, 0.045), vec3(0.09, 0.2, 0.28), clamp(0.2 + 0.6 * n.y, 0.0, 1.0));
		rough = 0.07;
	}
	vec3 bump = metal.bump * is_paint;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz * (FRONT_FACING ? 1.0 : -1.0));
	ALBEDO = tint;
	ROUGHNESS = rough;
	METALLIC = metal.bare * is_paint * 0.7;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 mirrored = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	EMISSION = lacquer_shine(mirrored, facing, rough) * mix(0.4, 1.0, max(is_paint, is_glass));
}
