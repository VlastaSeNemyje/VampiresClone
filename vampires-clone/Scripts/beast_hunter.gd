extends "res://Scripts/enemy.gd"
## World one boss. Repeats: walk -> throw traps -> aim -> charge -> recover.
## All his settings are in the Inspector of the BossBeastHunter node. Health, walking speed, contact damage
## and experience are the usual enemy settings (hp, movement_speed, enemy_damage, experience).

@export_group("Attack Cycle")
## Seconds he walks towards the player between attacks.
@export var walk_time: float = 3.0
## He only starts an attack when the player is this close.
@export var attack_range: float = 260.0

@export_group("Traps")
@export var trap_scene: PackedScene
@export var min_traps: int = 3
@export var max_traps: int = 5
## Traps land between these distances from the player.
@export var trap_min_distance: float = 40.0
@export var trap_max_distance: float = 80.0
## Smallest distance between two traps.
@export var trap_spacing: float = 24.0
## Width in degrees of the side around the player that never gets a trap.
@export_range(0.0, 180.0) var escape_gap_degrees: float = 110.0
## How many traps are aimed where a walking player is heading.
@export var traps_ahead: int = 2
## How far to each side (degrees) of the walking direction those traps can land.
@export_range(0.0, 90.0) var traps_ahead_spread_degrees: float = 25.0
## Seconds he stands still while throwing.
@export var throw_time: float = 0.8

@export_subgroup("Trap Effect")
## Player speed while trapped (0.5 = half speed).
@export_range(0.0, 1.0, 0.05) var trap_slow_multiplier: float = 0.5
## Seconds the player stays slowed.
@export var trap_slow_duration: float = 2.0
## The player triggers a trap when closer than this to its middle.
@export var trap_trigger_radius: float = 10.0
## Seconds a trap flies from the boss to its spot.
@export var trap_flight_time: float = 0.4
## How high the throw arcs, in pixels.
@export var trap_flight_height: float = 30.0
## Seconds after landing before a trap can be triggered.
@export var trap_arm_time: float = 1.0

@export_subgroup("Trap Look")
## Trap art. Leave empty to use the simple drawn trap.
@export var trap_texture: Texture2D
## Circle under an armed trap.
@export var trap_ready_color: Color = Color(1.0, 0.25, 0.2, 0.35)

@export_group("Aim")
## Total seconds he stands and aims before charging.
@export var aim_time: float = 1.2
## For this many last seconds of aiming the line stops following the player.
@export var aim_lock_time: float = 0.5
@export var aim_width: float = 22.0
@export var aim_color: Color = Color(1.0, 0.3, 0.2, 0.2)
@export var aim_locked_color: Color = Color(1.0, 0.15, 0.1, 0.5)
## Colour he blinks while aiming.
@export var aim_blink_color: Color = Color(1.0, 0.45, 0.4)

@export_group("Charge")
@export var charge_speed: float = 220.0
## How far past the player's position he keeps running.
@export var charge_overshoot: float = 80.0
@export var charge_damage: float = 10.0
## The charge hits when he passes closer than this to the player.
@export var charge_hit_radius: float = 16.0
## How much faster the running animation plays during a charge.
@export var charge_animation_speed: float = 2.0

@export_group("Recover")
## Seconds he stands still after a charge.
@export var recover_time: float = 1.5

enum State { WALK, THROW, AIM, CHARGE, RECOVER }

var state := State.WALK
var _state_time := 0.0
var _charge_direction := Vector2.RIGHT
var _charge_length := 0.0
var _charge_travelled := 0.0
var _charge_has_hit := false
var _aim_line: Line2D
var _traps: Array = []   # his own traps, so two bosses (debug spawner) do not clear each other's

func _ready():
	super()
	_aim_line = Line2D.new()
	_aim_line.width = aim_width
	_aim_line.points = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	_aim_line.show_behind_parent = true
	_aim_line.visible = false
	add_child(_aim_line)

func _physics_process(delta):
	match state:
		State.WALK:
			super(delta)
			if stun_time_left > 0.0:
				return
			_state_time += delta
			if _state_time >= walk_time and global_position.distance_to(player.global_position) <= attack_range:
				_throw_traps()
				_set_state(State.THROW)
		State.THROW:
			super(delta)
			_state_time += delta
			if _state_time >= throw_time:
				_start_aim()
		State.AIM:
			_state_time += delta
			_process_aim()
		State.CHARGE:
			_process_charge(delta)
		State.RECOVER:
			_state_time += delta
			if _state_time >= recover_time:
				_set_state(State.WALK)

func _get_move_direction() -> Vector2:
	if state == State.THROW:
		return Vector2.ZERO
	return super()

func _set_state(new_state: State):
	state = new_state
	_state_time = 0.0
	# the spawner must not move him back to the screen edge in the middle of an attack
	ignore_recycle = state != State.WALK
	# the sprite holds still while he aims and rests
	if state == State.AIM or state == State.RECOVER:
		animated_sprite_2d.pause()
	else:
		animated_sprite_2d.play("run")
	animated_sprite_2d.speed_scale = charge_animation_speed if state == State.CHARGE else 1.0

# While aiming, charging and recovering he cannot be stunned, slowed or pushed
func _is_unstoppable() -> bool:
	return state == State.AIM or state == State.CHARGE or state == State.RECOVER

func apply_stun(duration: float):
	if not _is_unstoppable():
		super(duration)

func apply_slow(multiplier: float, duration: float):
	if not _is_unstoppable():
		super(multiplier, duration)

func apply_push(direction: Vector2, distance: float):
	if not _is_unstoppable():
		super(direction, distance)

func _on_hurt_box_hurt(damage, angle, knockback_amount):
	super(damage, angle, knockback_amount)
	if _is_unstoppable():
		knockback = Vector2.ZERO

# --- Traps ---

func _throw_traps():
	if trap_scene == null:
		return
	# old traps go first, so they can never close the new escape gap
	_clear_traps()
	for spot in _pick_trap_spots(randi_range(min_traps, max_traps)):
		var trap = trap_scene.instantiate()
		trap.start_position = global_position
		trap.target_position = spot
		trap.slow_multiplier = trap_slow_multiplier
		trap.slow_duration = trap_slow_duration
		trap.trigger_radius = trap_trigger_radius
		trap.flight_time = trap_flight_time
		trap.flight_height = trap_flight_height
		trap.arm_time = trap_arm_time
		trap.texture = trap_texture
		trap.ready_color = trap_ready_color
		get_tree().current_scene.add_child(trap)
		_traps.append(trap)

## Spots around the player. One side stays free; for a walking player it is never the side ahead.
func _pick_trap_spots(count: int) -> Array:
	var center: Vector2 = player.global_position
	var moving: bool = player.velocity.length() > 1.0
	var heading: float = player.velocity.angle() if moving else randf() * TAU
	var half_gap = deg_to_rad(escape_gap_degrees) * 0.5
	var gap_angle = randf() * TAU
	if moving:
		gap_angle = heading + randf_range(PI * 0.5, PI * 1.5)
	var spots: Array = []
	var attempts = 0
	while spots.size() < count and attempts < 100:
		attempts += 1
		var angle = randf() * TAU
		if moving and spots.size() < traps_ahead and attempts < 30:
			var spread = deg_to_rad(traps_ahead_spread_degrees)
			angle = heading + randf_range(-spread, spread)
		if absf(angle_difference(angle, gap_angle)) < half_gap:
			continue
		var spot = center + Vector2.from_angle(angle) * randf_range(trap_min_distance, trap_max_distance)
		if spots.any(func(other): return other.distance_to(spot) < trap_spacing):
			continue
		spots.append(spot)
	return spots

func _clear_traps():
	for trap in _traps:
		if is_instance_valid(trap):
			trap.remove()
	_traps.clear()

# --- Aim and charge ---

func _start_aim():
	# an attack that has started cannot be held back by an earlier stun, slow or push
	if stun_time_left > 0.0:
		stun_time_left = 0.0
		_end_stun()
	slow_time_left = 0.0
	slow_multiplier = 1.0
	animated_sprite_2d.modulate = Color.WHITE
	knockback = Vector2.ZERO
	velocity = Vector2.ZERO
	_set_state(State.AIM)
	_aim_line.visible = true
	_point_at_player()

func _point_at_player():
	var to_player: Vector2 = player.global_position - global_position
	if to_player.length() > 1.0:
		_charge_direction = to_player.normalized()
	_charge_length = to_player.length() + charge_overshoot
	_aim_line.set_point_position(1, _charge_direction * _charge_length)
	animated_sprite_2d.flip_h = _charge_direction.x < 0.0

func _process_aim():
	var locked = _state_time >= aim_time - aim_lock_time
	if not locked:
		_point_at_player()
	_aim_line.default_color = aim_locked_color if locked else aim_color
	# red blinking, faster once the direction is locked
	var blink = 20.0 if locked else 8.0
	animated_sprite_2d.self_modulate = aim_blink_color if sin(_state_time * blink) > 0.0 else Color.WHITE
	if _state_time >= aim_time:
		_start_charge()

func _start_charge():
	_aim_line.visible = false
	animated_sprite_2d.self_modulate = Color.WHITE
	_charge_travelled = 0.0
	_charge_has_hit = false
	# runs through the crowd, and the charge does its own damage instead of the contact hit box
	_mask_before_stun = collision_mask
	collision_mask = 0
	hitBox.damage = 0
	hitBox.set_deferred("monitorable", false)
	_set_state(State.CHARGE)

func _process_charge(delta):
	var from = global_position
	var step = minf(charge_speed * delta, _charge_length - _charge_travelled)
	global_position += _charge_direction * step
	_charge_travelled += step
	if not _charge_has_hit:
		# checks the whole path of this frame, so a fast charge cannot skip over the player
		var closest = Geometry2D.get_closest_point_to_segment(player.global_position, from, global_position)
		if closest.distance_to(player.global_position) <= charge_hit_radius:
			_charge_has_hit = true
			player._on_hurt_box_hurt(charge_damage, _charge_direction, 0)
	if _charge_travelled >= _charge_length - 0.01:
		_end_charge()

func _end_charge():
	collision_mask = _mask_before_stun
	hitBox.damage = enemy_damage
	hitBox.set_deferred("monitorable", true)
	_set_state(State.RECOVER)

func death():
	if is_dead:
		return
	_aim_line.visible = false
	_clear_traps()
	super()
