extends "res://Scripts/enemy.gd"
## World one boss. Repeats: walk -> throw traps -> aim -> charge -> recover.
## All his settings are in the Inspector of the BossBeastHunter node. Health, walking speed, contact damage
## and experience are the usual enemy settings (hp, movement_speed, enemy_damage, experience).

@export_group("Stances")
## First stance: he carries the cage and has the grey bar, its health is the usual hp setting.
## When it runs out he drops the cage and starts the second stance.
@export var second_stance_hp: float = 300.0
## Walking and charge speed in the second stance (1.3 = 30% faster).
@export var second_stance_speed_multiplier: float = 1.3
## Number of traps per throw in the second stance (1.2 = 20% more on average).
@export var second_stance_trap_multiplier: float = 1.2
## Health bar fill during the first stance. The second stance uses the HealthBar node's own texture.
@export var first_stance_bar_texture: Texture2D
## Left on the ground where he drops it.
@export var cage_scene: PackedScene
## Animation of the AnimatedSprite2D used after he dropped the cage.
@export var second_stance_animation: StringName = &"run_free"

@export_group("Entrance")
## Right after he spawns he runs this much faster, so he gets on screen quickly (3 = triple speed).
@export var entrance_speed_multiplier: float = 3.0
## Seconds the fast entrance lasts.
@export var entrance_time: float = 2.5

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

@export_group("Whistle")
## Who answers the whistle. Leave empty to turn the whistle off.
@export var hunter_scene: PackedScene
## Seconds after he appears until the first whistle.
@export var first_whistle_delay: float = 10.0
## Seconds between whistles.
@export var whistle_interval: float = 10.0
@export var hunters_per_whistle: int = 3
## Most called Hunters alive at the same time. 0 = no limit.
@export var max_called_hunters: int = 0
## How far from the player the Hunters appear. 0 = just off screen.
@export var call_distance: float = 0.0
## How far apart the called Hunters appear. Keep it small so they arrive as a pack.
@export var hunter_group_spread: float = 20.0

@export_subgroup("Whistle Look And Sound")
## Optional sound of the whistle.
@export var whistle_sound: AudioStream
@export_range(-40.0, 12.0) var whistle_volume_db: float = 0.0
## Colour of the notes shown above him when he whistles.
@export var whistle_color: Color = Color(1.0, 0.9, 0.4)
## Where the notes start, measured from the boss.
@export var whistle_text_offset: Vector2 = Vector2(-10, -62)
## How far the notes float up while fading.
@export var whistle_text_rise: float = 16.0
## Seconds the notes stay visible.
@export var whistle_text_time: float = 1.0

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
## Blink speed while the line follows the player (bigger = faster).
@export var aim_blink_speed: float = 8.0
## Blink speed once the direction is locked.
@export var aim_locked_blink_speed: float = 20.0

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
var _whistle_countdown := 0.0
var _called_hunters: Array = []

## Move, resize or hide it by editing the HealthBar node of the boss scene.
@onready var health_bar: TextureProgressBar = $HealthBar
var _max_hp := 0.0
var stance := 1
var _run_animation: StringName = &"run"
var _speed_multiplier := 1.0
var _alive_time := 0.0
var _trap_multiplier := 1.0
var _hp_difficulty := 1.0
var _second_stance_bar_texture: Texture2D
## The dropped cage, Leshy gets out of it when the boss dies.
var cage: Node2D

func _ready():
	super()
	_max_hp = hp
	_second_stance_bar_texture = health_bar.texture_progress
	if first_stance_bar_texture != null:
		health_bar.texture_progress = first_stance_bar_texture
	_update_health_bar()
	_whistle_countdown = first_whistle_delay
	_aim_line = Line2D.new()
	_aim_line.width = aim_width
	_aim_line.points = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	_aim_line.show_behind_parent = true
	_aim_line.visible = false
	add_child(_aim_line)

func _physics_process(delta):
	_alive_time += delta
	# runs on its own clock, whatever attack he is in
	_whistle_countdown -= delta
	if _whistle_countdown <= 0.0:
		_whistle_countdown = whistle_interval
		_whistle()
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
	if state == State.WALK and _alive_time < entrance_time:
		return super() * entrance_speed_multiplier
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
		animated_sprite_2d.play(_run_animation)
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
	_update_health_bar()

func apply_difficulty(hp_mult: float, damage_mult: float):
	super(hp_mult, damage_mult)
	if scales_with_difficulty:
		_hp_difficulty = hp_mult
	_max_hp = hp
	_update_health_bar()

func _update_health_bar():
	health_bar.max_value = _max_hp
	health_bar.value = hp

# --- Stances ---

# Damage left over from the blow that ends the first stance is lost
func _start_second_stance():
	stance = 2
	hp = ceili(second_stance_hp * _hp_difficulty)
	_max_hp = hp
	health_bar.texture_progress = _second_stance_bar_texture
	_drop_cage()
	_speed_multiplier = second_stance_speed_multiplier
	_trap_multiplier = second_stance_trap_multiplier
	movement_speed *= _speed_multiplier
	_run_animation = second_stance_animation
	# changing the animation keeps it paused if he is aiming or resting
	var was_playing = animated_sprite_2d.is_playing()
	animated_sprite_2d.animation = _run_animation
	if was_playing:
		animated_sprite_2d.play()

# The cage lines up with the one in his sprite, so it stays exactly where he carried it
func _drop_cage():
	if cage_scene == null:
		return
	cage = cage_scene.instantiate()
	get_parent().add_child(cage)
	cage.global_position = global_position
	var sprite = cage.get_node_or_null("AnimatedSprite2D")
	if sprite != null:
		sprite.flip_h = animated_sprite_2d.flip_h

# --- Traps ---

func _throw_traps():
	if trap_scene == null:
		return
	# old traps go first, so they can never close the new escape gap
	_clear_traps()
	# the random part rounds fractions up or down, so the average is exactly the multiplier
	var count = floori(randi_range(min_traps, max_traps) * _trap_multiplier + randf())
	for spot in _pick_trap_spots(count):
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

# --- Whistle ---

## Calls a pack of Hunters. They appear together just off screen and ignore the spawner's enemy cap.
func _whistle():
	if hunter_scene == null:
		return
	var count = hunters_per_whistle
	if max_called_hunters > 0:
		_called_hunters = _called_hunters.filter(func(h): return is_instance_valid(h) and not h.is_dead)
		count = mini(count, max_called_hunters - _called_hunters.size())
		# no whistle when there is no room for another Hunter
		if count <= 0:
			return
	_show_whistle()
	var center = _get_call_position()
	for i in count:
		var hunter = hunter_scene.instantiate()
		hunter.global_position = center + Vector2.from_angle(randf() * TAU) * randf_range(0.0, hunter_group_spread)
		get_parent().add_child(hunter)
		_called_hunters.append(hunter)

func _get_call_position() -> Vector2:
	var distance = call_distance
	if distance <= 0.0:
		if get_parent().has_method("get_random_position"):
			return get_parent().get_random_position()
		# not a child of the EnemySpawner (debug spawner)
		distance = 350.0
	return player.global_position + Vector2.from_angle(randf() * TAU) * distance

# The notes are drawn here because the pixel font has no music symbols (they were
# missing in the web build, which cannot borrow them from a system font).
const WHISTLE_NOTES := [
	"...##.....######",
	"...###....######",
	"...#.##...#....#",
	"...#..#...#....#",
	"...#......#....#",
	".###....###..###",
	"####...####.####",
	".##.....##...##.",
]


func _make_notes_texture() -> ImageTexture:
	var image = Image.create_empty(WHISTLE_NOTES[0].length(), WHISTLE_NOTES.size(), false, Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			if WHISTLE_NOTES[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(image)


# Notes that float up from his head and fade, plus the sound if one is set
func _show_whistle():
	var notes = Sprite2D.new()
	notes.texture = _make_notes_texture()
	notes.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	notes.centered = false
	notes.scale = Vector2(2, 2)
	notes.modulate = whistle_color
	notes.position = whistle_text_offset
	add_child(notes)
	var tween = notes.create_tween()
	tween.tween_property(notes, "position:y", notes.position.y - whistle_text_rise, whistle_text_time)
	tween.parallel().tween_property(notes, "modulate:a", 0.0, whistle_text_time).set_ease(Tween.EASE_IN)
	tween.tween_callback(notes.queue_free)
	if whistle_sound != null:
		var audio = AudioStreamPlayer2D.new()
		audio.stream = whistle_sound
		audio.volume_db = whistle_volume_db
		audio.bus = &"AttackVFX"
		audio.finished.connect(audio.queue_free)
		add_child(audio)
		audio.play()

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
	var blink = aim_locked_blink_speed if locked else aim_blink_speed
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
	var step = minf(charge_speed * _speed_multiplier * delta, _charge_length - _charge_travelled)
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
	if stance == 1:
		_start_second_stance()
		return
	_aim_line.visible = false
	health_bar.visible = false
	_clear_traps()
	super()

# His death burst keeps moving while the game is frozen for Leshy's escape
func spawn_death_particles() -> CPUParticles2D:
	var particles = super()
	if particles != null:
		particles.process_mode = Node.PROCESS_MODE_ALWAYS
	return particles
