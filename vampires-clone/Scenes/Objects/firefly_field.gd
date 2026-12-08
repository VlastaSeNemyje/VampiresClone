extends Node2D
## Ambient fireflies: every so often a LightBug pops up near the camera, flies a small circle
## while flickering, then fades out. Purely visual, no collisions.
## Draw order comes from this node's own Z Index (keep it below the forest strips, which use 2).

## The firefly sprite.
@export var texture: Texture2D = preload("res://Textures/Sprites/LightBug.png")

@export_group("Spawning")
## Seconds between two spawns (a random value between min and max).
@export var spawn_interval_min: float = 0.15
@export var spawn_interval_max: float = 0.6
## Most fireflies alive at once.
@export var max_fireflies: int = 25
## Fireflies appear inside the visible screen grown by this margin (pixels).
@export var screen_margin: float = 40.0
## Fireflies only appear between these world Y values (keep it inside the clearing between the forests).
@export var min_y: float = -160.0
@export var max_y: float = 180.0

@export_group("Lifetime")
## How long one firefly lives, in seconds (random between min and max).
@export var lifetime_min: float = 2.0
@export var lifetime_max: float = 3.0
## Seconds spent fading in at the start and fading out at the end.
@export var fade_in_time: float = 0.4
@export var fade_out_time: float = 0.6

@export_group("Circle Movement")
## Radius of the circle each firefly flies (pixels, random between min and max).
@export var radius_min: float = 6.0
@export var radius_max: float = 18.0
## Laps per second around the circle (random between min and max; direction is random).
@export var laps_per_second_min: float = 0.3
@export var laps_per_second_max: float = 0.7
## How much the radius breathes in and out (0 = perfect circle).
@export_range(0.0, 1.0, 0.01) var radius_wobble: float = 0.25
## Slow drift of the whole circle, pixels per second.
@export var drift_speed: float = 8.0

@export_group("Flicker")
## Flickers per second (random between min and max).
@export var flicker_speed_min: float = 3.0
@export var flicker_speed_max: float = 7.0
## How dark a flicker dips (0 = steady light, 1 = goes fully dark).
@export_range(0.0, 1.0, 0.01) var flicker_strength: float = 0.6
## Extra random twinkle on top of the flicker (0 = none).
@export_range(0.0, 1.0, 0.01) var flicker_jitter: float = 0.25

@export_group("Look")
## Tint of the light.
@export var color: Color = Color(1.0, 0.95, 0.55, 1.0)
## Sprite scale (random between min and max).
@export var scale_min: float = 0.8
@export var scale_max: float = 1.3
## Add the light on top of what's below (glow) instead of normal blending.
@export var additive: bool = true

var _flies: Array = []
var _spawn_timer: float = 0.0
var _material: CanvasItemMaterial

func _ready() -> void:
	_material = CanvasItemMaterial.new()
	_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_spawn_timer = randf_range(spawn_interval_min, spawn_interval_max)

func _process(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = randf_range(spawn_interval_min, maxf(spawn_interval_min, spawn_interval_max))
		if _flies.size() < max_fireflies:
			_spawn()

	for i in range(_flies.size() - 1, -1, -1):
		var f: Dictionary = _flies[i]
		f.age += delta
		var sprite: Sprite2D = f.sprite
		if f.age >= f.life or not is_instance_valid(sprite):
			if is_instance_valid(sprite):
				sprite.queue_free()
			_flies.remove_at(i)
			continue

		# circle
		f.center += f.drift * delta
		var angle: float = f.phase + f.age * f.lap_speed * TAU
		var r: float = f.radius * (1.0 + radius_wobble * sin(f.age * f.wobble_speed + f.phase))
		sprite.position = f.center + Vector2(cos(angle), sin(angle) * 0.7) * r

		# fade in / out
		var fade := 1.0
		if fade_in_time > 0.0:
			fade = minf(fade, f.age / fade_in_time)
		if fade_out_time > 0.0:
			fade = minf(fade, (f.life - f.age) / fade_out_time)
		fade = clampf(fade, 0.0, 1.0)

		# flicker
		var wave := 0.5 + 0.5 * sin(f.age * f.flicker_speed * TAU + f.phase)
		var flick := 1.0 - flicker_strength * wave
		flick -= randf() * flicker_jitter
		sprite.modulate.a = color.a * fade * clampf(flick, 0.0, 1.0)

func _spawn() -> void:
	var screen := _screen_rect().grow(screen_margin)
	var top := maxf(screen.position.y, min_y)
	var bottom := minf(screen.end.y, max_y)
	if bottom <= top:
		return
	var center := Vector2(randf_range(screen.position.x, screen.end.x), randf_range(top, bottom))

	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.modulate = Color(color.r, color.g, color.b, 0.0)
	var s := randf_range(scale_min, maxf(scale_min, scale_max))
	sprite.scale = Vector2(s, s)
	if additive:
		sprite.material = _material
	add_child(sprite)
	sprite.global_position = center

	var dir := 1.0 if randf() < 0.5 else -1.0
	_flies.append({
		"sprite": sprite,
		"center": to_local(center),
		"age": 0.0,
		"life": randf_range(lifetime_min, maxf(lifetime_min, lifetime_max)),
		"radius": randf_range(radius_min, maxf(radius_min, radius_max)),
		"lap_speed": dir * randf_range(laps_per_second_min, maxf(laps_per_second_min, laps_per_second_max)),
		"wobble_speed": randf_range(1.0, 3.0),
		"flicker_speed": randf_range(flicker_speed_min, maxf(flicker_speed_min, flicker_speed_max)),
		"phase": randf() * TAU,
		"drift": Vector2.from_angle(randf() * TAU) * drift_speed,
	})

# The part of the world the camera currently shows.
func _screen_rect() -> Rect2:
	var viewport := get_viewport()
	return viewport.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, viewport.get_visible_rect().size)
