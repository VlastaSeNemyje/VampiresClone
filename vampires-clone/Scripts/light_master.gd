extends "res://Scripts/enemy.gd"
## World three boss, the Light Master. He sweeps a cone of light looking for the player. Once the light
## catches him it sticks: it turns after him, drains his health and slows him down, and the boss comes faster.
## The only way out is to get away from the light (outrun its reach, or circle close around the boss).
## All his settings are in the Inspector of the Boss2_LightMaster node. Health, walking speed, contact damage
## and experience are the usual enemy settings (hp, movement_speed, enemy_damage, experience).

@export_group("Entrance")
## Right after he spawns he runs this much faster, so he gets on screen quickly (3 = triple speed).
@export var entrance_speed_multiplier: float = 3.0
## Seconds the fast entrance lasts.
@export var entrance_time: float = 2.5

@export_group("Distance")
## He stays this far from the player: comes closer when further away, backs off when the player approaches.
## Keep it below the search and caught reach of the light.
@export var keep_distance: float = 130.0
## He stands still within this many pixels inside keep_distance, so he does not jitter.
@export var distance_slack: float = 12.0

@export_group("Light Cone")
## The light cone art. The tip must be at the top middle, pointing down.
@export var cone_texture: Texture2D
## Where the light starts, measured from the boss.
@export var cone_origin: Vector2 = Vector2(0, -6)
## Width of the light at its widest, in pixels.
@export var cone_width: float = 90.0
## How far around the player's middle the light still counts as touching him.
@export var player_radius: float = 5.0

@export_group("Searching")
## Reach of the light while he looks for the player.
@export var search_length: float = 150.0
## The light swings this many degrees in total around the direction of the player.
@export_range(0.0, 360.0) var sweep_degrees: float = 150.0
## How fast it swings back and forth (bigger = faster).
@export var sweep_speed: float = 1.3
## How fast the light can turn while searching, in degrees per second.
@export var search_turn_speed: float = 70.0
@export var search_color: Color = Color(1.0, 0.97, 0.85, 0.7)

@export_group("Caught")
## Reach of the light once it has the player. Getting further than this breaks free.
@export var caught_length: float = 190.0
## How fast the light follows the player, in degrees per second.
@export var caught_turn_speed: float = 90.0
## Health the player loses every second inside the light. Armor does not help.
@export var drain_per_second: float = 10.0
## Player speed inside the light (0.8 = 20% slower, 1 = no slow).
@export_range(0.0, 1.0, 0.05) var caught_slow_multiplier: float = 0.8
## Boss walking speed while he has the player in the light (1.2 = 20% faster).
@export var caught_speed_multiplier: float = 1.2
## Seconds the player must stay out of the light before it lets go of him.
@export var escape_time: float = 0.6
## Seconds after letting go before the light can catch him again.
@export var recatch_delay: float = 1.5
@export var caught_color: Color = Color(1.0, 0.85, 0.3, 1.0)
## Colour of the player while the light holds him.
@export var player_tint: Color = Color(1.0, 0.9, 0.45)

const ARENA_BOUNDS_LAYER := 16

## Move, resize or hide it by editing the HealthBar node of the boss scene.
@onready var health_bar: TextureProgressBar = $HealthBar

var caught := false
var _max_hp := 0.0
var _alive_time := 0.0
var _cone: Sprite2D
var _cone_angle := 0.0
var _out_of_light_time := 0.0
var _recatch_time := 0.0

func _ready():
	super()
	# backing away must not take him into the forest past the edges of the arena
	collision_mask |= ARENA_BOUNDS_LAYER
	_max_hp = hp
	_update_health_bar()
	_cone = Sprite2D.new()
	_cone.texture = cone_texture
	_cone.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cone.centered = false
	# the art's tip is at the top middle, this puts the tip on the point it turns around
	if cone_texture != null:
		_cone.offset = Vector2(-cone_texture.get_width() * 0.5, -1)
	_cone.position = cone_origin
	_cone.show_behind_parent = true
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_cone.material = light
	add_child(_cone)
	# starts pointing away from the player, so it has to swing round to find him
	_cone_angle = (global_position - player.global_position).angle()
	_update_cone_look()

func _physics_process(delta):
	_alive_time += delta
	super(delta)
	if is_dead:
		return
	_process_light(delta)

func _get_move_direction() -> Vector2:
	var distance := global_position.distance_to(player.global_position)
	var direction := Vector2.ZERO
	if distance > keep_distance:
		direction = super()
	elif distance < keep_distance - distance_slack:
		direction = -super()
	if _alive_time < entrance_time and distance > keep_distance:
		return direction * entrance_speed_multiplier
	return direction * (caught_speed_multiplier if caught else 1.0)

# --- Light ---

func _process_light(delta: float):
	var to_player: Vector2 = player.global_position - (global_position + cone_origin)
	var target := to_player.angle()
	var turn_speed := caught_turn_speed
	if not caught:
		target += sin(_alive_time * sweep_speed) * deg_to_rad(sweep_degrees) * 0.5
		turn_speed = search_turn_speed
		_recatch_time -= delta
	_cone_angle = rotate_toward(_cone_angle, target, deg_to_rad(turn_speed) * delta)

	var lit := _is_in_light(to_player)
	if lit and not caught and _recatch_time <= 0.0:
		_set_caught(true)
	if caught:
		if lit:
			_out_of_light_time = 0.0
			player.apply_slow(caught_slow_multiplier, 0.1, player_tint)
			player.drain_health(drain_per_second * delta)
		else:
			_out_of_light_time += delta
			if _out_of_light_time >= escape_time:
				_set_caught(false)
	_update_cone_look()

func _set_caught(value: bool):
	caught = value
	_out_of_light_time = 0.0
	# the spawner must not move him back to the screen edge while he has the player
	ignore_recycle = caught
	if not caught:
		_recatch_time = recatch_delay

func _light_length() -> float:
	return caught_length if caught else search_length

# Same shape as the art: widens from the tip and is at full width for the last quarter
func _is_in_light(to_player: Vector2) -> bool:
	var length := _light_length()
	var forward := Vector2.from_angle(_cone_angle)
	var along := to_player.dot(forward)
	if along <= 0.0 or along > length + player_radius:
		return false
	var half_width := cone_width * 0.5 * minf(along / (length * 0.75), 1.0)
	return absf(forward.cross(to_player)) <= half_width + player_radius

func _update_cone_look():
	if cone_texture == null:
		return
	# the lit part of the 64x64 art is 34 px wide and reaches 59 px below its tip
	_cone.scale = Vector2(cone_width / 34.0, _light_length() / 59.0)
	_cone.rotation = _cone_angle - PI * 0.5
	_cone.modulate = caught_color if caught else search_color

# --- Damage and death ---

func _on_hurt_box_hurt(damage, angle, knockback_amount):
	super(damage, angle, knockback_amount)
	_update_health_bar()

func apply_difficulty(hp_mult: float, damage_mult: float):
	super(hp_mult, damage_mult)
	_max_hp = hp
	_update_health_bar()

func _update_health_bar():
	health_bar.max_value = _max_hp
	health_bar.value = hp

func death():
	if is_dead:
		return
	_cone.visible = false
	health_bar.visible = false
	super()
