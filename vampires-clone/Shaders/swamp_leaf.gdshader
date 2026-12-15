shader_type canvas_item;

// Sways the swamp leaves (Scenes/Obstacles/swamp_water.gd) so no script has to move them.
// Per leaf (INSTANCE_CUSTOM): x = sway in pixels, y = seconds for one full swing,
// z = start phase 0..1, w = resting rotation in radians.

void vertex() {
	float s = sin((TIME / INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z) * TAU);
	float a = INSTANCE_CUSTOM.w + s * 0.25;
	float c = cos(a);
	float n = sin(a);
	VERTEX = vec2(VERTEX.x * c - VERTEX.y * n, VERTEX.x * n + VERTEX.y * c);
	VERTEX.x += s * INSTANCE_CUSTOM.x;
}
