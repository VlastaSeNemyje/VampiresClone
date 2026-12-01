extends Node2D
## The cage the Beast Hunter drops. When the boss dies, Leshy gets out of it and leaves the screen.
## The art is in the AnimatedSprite2D: "idle" (locked in), "release" (getting out), "escape" (leaving).

@export_group("Release")
## Seconds after the boss dies before the camera starts moving to the cage.
@export var start_delay: float = 0.6
## Seconds the camera takes to move to the cage.
@export var camera_pan_time: float = 0.8
## Seconds the camera rests on the closed cage before it opens.
@export var open_delay: float = 0.4
## Seconds Leshy stands outside the cage before leaving.
@export var free_pause: float = 0.7

@export_group("Escape")
## How fast Leshy leaves, in pixels per second.
@export var escape_speed: float = 80.0
## Height of Leshy's steps on the way out, in pixels. 0 = glides.
@export var step_height: float = 3.0
## Steps per second.
@export var steps_per_second: float = 4.0
## How far Leshy is drawn to the side in the last "release" frame compared to the "escape" frame,
## in sprite pixels. Keeps Leshy from jumping when the animation changes.
@export var escape_frame_shift: float = 4.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

## Plays the whole scene while the game is paused. The camera stays where Leshy left.
func release_leshy(camera: Camera2D) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 10   # above the frozen crowd
	await _wait(start_delay)

	var pan = create_tween()
	pan.tween_property(camera, "offset", global_position - camera.global_position, camera_pan_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await pan.finished
	await _wait(open_delay)

	sprite.play(&"release")
	await sprite.animation_finished
	await _wait(free_pause)

	# he leaves on the side the door is on
	var side = -1.0 if sprite.flip_h else 1.0
	sprite.play(&"escape")
	sprite.position.x += side * escape_frame_shift * sprite.scale.x

	# far enough that the whole sprite is past the edge of the screen
	var frame_width = sprite.sprite_frames.get_frame_texture(&"escape", 0).get_width() * sprite.scale.x
	var distance = get_viewport_rect().size.x / camera.zoom.x * 0.5 + frame_width
	var duration = distance / maxf(escape_speed, 1.0)
	var start = sprite.position
	var walk = create_tween()
	walk.tween_method(func(t: float):
		var hop = absf(sin(t * duration * steps_per_second * PI)) * step_height
		sprite.position = start + Vector2(side * distance * t, -hop), 0.0, 1.0, duration)
	await walk.finished
	sprite.visible = false

func _wait(seconds: float) -> void:
	var tween = create_tween()
	tween.tween_interval(maxf(seconds, 0.01))
	await tween.finished
