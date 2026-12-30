// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Blades of a turning propeller as an open shutter sees them (M8-87, PropellerVisual): arcs that grow with the
// revolutions, bright as metal in the sun, because dark ones cannot be seen against the ground. Every ray of the disc is dark for the share of the time in which a blade covers it.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float blades = 3.0;
uniform float first_blade = 0.0;
// Angle (rad) that a blade sweeps while the shutter is open.
uniform float blur = 0.5;
// Strength: a sheen over slow solid blades, all of the picture for fast ones.
uniform float share = 1.0;
uniform float hub = 0.2;
uniform vec3 paint : source_color = vec3(0.72, 0.75, 0.78);
uniform vec3 tip_paint : source_color = vec3(0.98, 0.8, 0.2);

// Width of a blade as a share of the radius.
const float CHORD = 0.13;

void fragment() {
	// The quad of Godot looks along +Z, x to the right and y up in the axes of the propeller.
	vec2 at = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float radius = length(at);
	float pitch = TAU / blades;
	float angle = atan(at.y, at.x) - first_blade;
	float off = abs(mod(angle + 0.5 * pitch, pitch) - 0.5 * pitch);
	float blade = CHORD / max(radius, hub);
	// Time share of a blade over this ray: a box of the blade swept over a box of the shutter.
	float reach = 0.5 * (blade + blur);
	float flat_part = 0.5 * abs(blur - blade);
	float cover = min(blade / max(blur, 0.001), 1.0) * (1.0 - smoothstep(flat_part, reach + 0.02, off));
	// Arcs that overlap the next blade add up to an even disc.
	float even = clamp(blade / pitch, 0.0, 1.0);
	cover = mix(cover, even, smoothstep(0.6, 1.2, blur / pitch) * 0.55);
	float edge = smoothstep(1.0, 0.97, radius) * smoothstep(hub * 0.8, hub * 1.1, radius);
	ALBEDO = mix(paint, tip_paint, smoothstep(0.88, 0.92, radius) * 0.85);
	ALPHA = clamp(pow(cover, 0.75) * 0.95, 0.0, 0.95) * edge * share;
}
