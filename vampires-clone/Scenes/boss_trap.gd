extends Node2D
## A trap thrown by the Beast Hunter. It flies to its spot, arms, and slows the player who steps in it.
## Only the player can trigger it, so the boss and other enemies walk over it freely.

const METAL := Color(0.65, 0.65, 0.7)
const METAL_DARK := Color(0.25, 0.22, 0.22)

# Settings: the boss fills these in before add_child.
# Change them on the BossBeastHunter node (Traps > Trap Effect / Trap Look).
var flight_time := 0.4
var flight_height := 30.0
var arm_time := 1.0
var trigger_radius := 10.0
var slow_multiplier := 0.5
var slow_duration := 2.0
var texture: Texture2D
var ready_color := Color(1.0, 0.25, 0.2, 0.35)

enum State { FLYING, ARMING, ARMED, SNAPPED }

var start_position := Vector2.ZERO    # set by the boss before add_child
var target_position := Vector2.ZERO   # set by the boss before add_child
var state := State.FLYING
var _time := 0.0

@onready var player = get_tree().get_first_node_in_group("player")

func _ready():
	add_to_group("boss_trap")
	global_position = start_position

func _physics_process(delta):
	_time += delta
	match state:
		State.FLYING:
			var t = clampf(_time / maxf(flight_time, 0.01), 0.0, 1.0)
			global_position = start_position.lerp(target_position, t) + Vector2.UP * sin(t * PI) * flight_height
			if t >= 1.0:
				_set_state(State.ARMING)
		State.ARMING:
			modulate.a = 0.45
			if _time >= arm_time:
				modulate.a = 1.0
				_set_state(State.ARMED)
		State.ARMED:
			if player.global_position.distance_to(global_position) <= trigger_radius:
				_snap()

func _set_state(new_state: State):
	state = new_state
	_time = 0.0
	queue_redraw()

func _snap():
	_set_state(State.SNAPPED)
	player.apply_slow(slow_multiplier, slow_duration)
	var tween = create_tween()
	tween.tween_interval(0.4)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(queue_free)

## Fades the trap out (the boss clears the old traps before throwing new ones).
func remove():
	if state == State.SNAPPED:
		return
	_set_state(State.SNAPPED)
	# still fades while the game is frozen for Leshy's escape
	process_mode = Node.PROCESS_MODE_ALWAYS
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(queue_free)

func _draw():
	if state == State.ARMED:
		draw_circle(Vector2.ZERO, trigger_radius, ready_color)
	if texture != null:
		draw_texture(texture, -texture.get_size() * 0.5)
		return
	if state == State.SNAPPED:
		# jaws closed: one bar with the teeth locked together
		draw_rect(Rect2(-8, -1, 16, 3), METAL_DARK)
		for x in range(-7, 7, 3):
			draw_rect(Rect2(x, -4, 2, 3), METAL)
		return
	# jaws open: two rows of teeth around a pressure plate
	draw_rect(Rect2(-8, -6, 16, 2), METAL_DARK)
	draw_rect(Rect2(-8, 4, 16, 2), METAL_DARK)
	draw_rect(Rect2(-10, -4, 2, 8), METAL_DARK)
	draw_rect(Rect2(8, -4, 2, 8), METAL_DARK)
	for x in range(-7, 7, 3):
		draw_rect(Rect2(x, -4, 2, 2), METAL)
		draw_rect(Rect2(x, 2, 2, 2), METAL)
	draw_rect(Rect2(-2, -1, 4, 2), METAL)
