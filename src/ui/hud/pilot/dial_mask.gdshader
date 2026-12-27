// Keeps the moving ball of the artificial horizon inside its round window (M8-41). `centre` is the middle of the
// window in the coordinates of the ball, so the ball is drawn once and then only moved.
shader_type canvas_item;

uniform vec2 centre = vec2(0.0);
uniform float radius = 90.0;

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	COLOR.a *= 1.0 - smoothstep(radius - 1.0, radius + 0.5, distance(at, centre));
}
