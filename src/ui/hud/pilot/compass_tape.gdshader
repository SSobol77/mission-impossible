// Scale of the compass (M8-21): drawn once, then only moved. Bends with the lower edge of the band and fades out
// towards its ends; `outer` keeps only the ends (letters of the directions between N, E, S and W).
shader_type canvas_item;

uniform float middle = 0.0;
uniform float half_width = 353.0;
uniform float sag = 14.0;
uniform bool outer = false;

varying float off;

void vertex() {
	off = (VERTEX.x - middle) / half_width;
	VERTEX.y += sag * max(1.0 - off * off, 0.0);
}

void fragment() {
	float side = abs(off);
	COLOR.a *= 1.0 - smoothstep(0.6, 0.97, side);
	if (outer) {
		COLOR.a *= smoothstep(0.66, 0.78, side);
	}
}
