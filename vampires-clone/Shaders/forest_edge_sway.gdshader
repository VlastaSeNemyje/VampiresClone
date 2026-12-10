shader_type canvas_item;

// Gentle sway for the forest border strips (world 3). The strongest movement is at the
// foliage edge next to the playable area; it fades out towards the dense outer part.
// Whole-pixel shifts stepped at a low frame rate to keep the pixel-art look.

/// Image row (in the unflipped texture) where the foliage edge is.
uniform float edge_row = 70.0;
/// Rows above the edge over which the sway fades to nothing.
uniform float fade_rows = 60.0;
/// Maximum sideways shift in pixels at the edge.
uniform float amplitude = 3.0;
/// Animation steps per second.
uniform float fps = 6.0;
/// Sway speed.
uniform float speed = 1.1;
/// Horizontal wavelength of the ripple, in pixels.
uniform float wavelength = 180.0;

void fragment() {
	vec2 size = vec2(textureSize(TEXTURE, 0));
	vec2 p = UV * size;
	float row = mod(p.y, size.y);
	// 1 at/under the edge, 0 deep in the foliage
	float w = clamp(1.0 - (edge_row - row) / fade_rows, 0.0, 1.0);
	float t = floor(TIME * fps) / fps;
	float s = sin(t * speed + p.x * 6.2831 / wavelength + row * 0.03);
	float shift = floor(s * w * amplitude + 0.5);
	vec2 uv = UV - vec2(shift / size.x, 0.0);
	COLOR = texture(TEXTURE, uv);
}
