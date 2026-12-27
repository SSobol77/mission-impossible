// Shadow of the aircraft on the hangar floor (M8-48): `shape` is the model seen from below, `contact` only what
// comes close to the floor (the wheels). Both are blurred here, the shape more than the wheels.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D shape : repeat_disable, filter_linear;
uniform sampler2D contact : repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.62;

const int TAPS = 24;

float blurred(sampler2D picture, vec2 at, float radius) {
	float sum = 0.0;
	float weight = 0.0;
	for (int i = 0; i < TAPS; i++) {
		// Points on a sunflower spiral, denser and heavier in the middle.
		float r = sqrt((float(i) + 0.5) / float(TAPS));
		float a = float(i) * 2.39996;
		float w = 1.0 - 0.7 * r;
		sum += texture(picture, at + vec2(cos(a), sin(a)) * r * radius).a * w;
		weight += w;
	}
	return sum / weight;
}

void fragment() {
	// The pictures are taken from below: their upper edge is the rear edge of the plane.
	vec2 at = vec2(UV.x, 1.0 - UV.y);
	float under = blurred(shape, at, 0.045);
	float wheels = blurred(contact, at, 0.012);
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - (1.0 - under * strength) * (1.0 - min(wheels * 1.4, 1.0) * 0.8);
}
