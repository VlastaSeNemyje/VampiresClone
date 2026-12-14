shader_type canvas_item;

// Animated reflection for the generated swamp water (Scenes/Obstacles/swamp_water.gd).
// The streak texture is repeated across the world and only drawn on open water, never on the
// shore. Rows sway sideways in whole pixels and out of phase, which reads as slow ripples.

uniform sampler2D reflection_tex : source_color, filter_nearest, hint_default_transparent;
/// The open-water colour of the tile set. Only pixels of this colour get reflections.
uniform vec4 water_color : source_color = vec4(0.4353, 0.3608, 0.1882, 1.0);
/// Animation steps per second. Low keeps it pixel-art and calm.
uniform float fps = 4.0;
/// Ripple speed.
uniform float speed = 1.6;
/// Phase difference between pixel rows; higher = choppier.
uniform float row_phase = 0.35;
/// Maximum sway in pixels.
uniform float amplitude = 2.0;
/// Slow current: how many pixels per second the whole reflection slides sideways.
uniform float drift = 1.0;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 col = base.rgb;
	if (base.a > 0.0 && distance(base.rgb, water_color.rgb) < 0.01) {
		vec2 size = vec2(textureSize(reflection_tex, 0));
		vec2 p = floor(world_pos);
		float t = floor(TIME * fps) / fps;
		float shift = floor(sin(t * speed + p.y * row_phase + p.x * 0.02) * amplitude + 0.5);
		shift += floor(t * drift);
		// every other repeat is offset sideways, so the tiling is harder to see
		float stagger = mod(floor(p.y / size.y), 2.0) * floor(size.x * 0.5);
		vec2 texel = mod(vec2(p.x - shift + stagger, p.y), size);
		vec4 r = texture(reflection_tex, (floor(texel) + 0.5) / size);
		if (r.a > 0.0) {
			col = r.rgb;
		}
	}
	COLOR = vec4(col, base.a);
}
