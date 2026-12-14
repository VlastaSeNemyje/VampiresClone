extends CharacterBody2D

@export var movement_speed = 20
@export var hp = 10
@export var knockback_recovery = 3.5
@export var experience: float = 1.0
@export var enemy_damage = 1
## Enemies with this on are never moved back to the screen edge or pulled to the player by the spawner.
@export var ignore_recycle := false
## Endless mode raises hp and damage of every new enemy each cycle. Off for the Nemesis.
@export var scales_with_difficulty := true
var knockback = Vector2.ZERO

@export var flash_duration: float = 0.3

@export var death_particle_amount: int = 20
@export var death_particle_spread: float = 60.0  # cone width, in degrees, away from player

@export var use_sprite_color_for_particles: bool = true
@export var death_particle_color: Color = Color(1, 1, 1, 1)  # used when the toggle above is false

@onready var player = get_tree().get_first_node_in_group("player")
@onready var loot_base = get_tree().get_first_node_in_group("loot")
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var snd_hit = $snd_hit
@onready var hitBox = $HitBox

var is_dead = false
var exp_gem = preload("res://Scenes/exp_gem.tscn")
var flash_shader = preload("res://Shaders/hit_flash_instance.gdshader")
var flash_material: ShaderMaterial

var slow_multiplier := 1.0
var slow_time_left := 0.0

## Set to false to make this enemy immune to stun (e.g. a boss).
@export var can_be_stunned := true
@export var stun_tint := Color(1.0, 1.0, 0.55)
var stun_time_left := 0.0
var _mask_before_stun := 0

const WATER_LAYER := 64        # swamp water, see swamp_water.gd
const DETOUR_TIME := 0.5       # keep walking along the shore this long after touching it
const DETOUR_FORGET := 1.5     # after this long away from water, pick a side afresh
var _detour_direction := Vector2.ZERO
var _detour_time := 0.0
var _detour_side := 0.0        # which way round the water, 0 = not chosen
var _dry_time := 0.0

# 4x4 white square used as the death-particle texture, built once and reused
static var pixel_texture: ImageTexture
# One material shared by every enemy (the flash amount is a per-instance shader parameter)
static var shared_flash_material: ShaderMaterial
# Average sprite colour per texture, so the image is read back only once per sprite
static var _color_cache: Dictionary = {}
# Death particle systems alive right now; new ones are skipped past the cap
static var active_death_particles := 0
const MAX_DEATH_PARTICLES := 24

var _flash_tween: Tween

signal remove_from_array(object)

func _ready():
	add_to_group("enemy")
	collision_mask |= WATER_LAYER
	hitBox.damage = enemy_damage

	if shared_flash_material == null:
		shared_flash_material = ShaderMaterial.new()
		shared_flash_material.shader = flash_shader
	flash_material = shared_flash_material
	animated_sprite_2d.material = flash_material

	if pixel_texture == null:
		var img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 1))
		pixel_texture = ImageTexture.create_from_image(img)

# Endless mode: called by the spawner right after the enemy was added to the tree.
func apply_difficulty(hp_mult: float, damage_mult: float):
	if not scales_with_difficulty:
		return
	hp = ceili(hp * hp_mult)
	enemy_damage *= damage_mult
	hitBox.damage = enemy_damage

func apply_slow(multiplier: float, duration: float):
	slow_multiplier = multiplier if slow_time_left <= 0.0 else minf(slow_multiplier, multiplier)
	slow_time_left = maxf(slow_time_left, duration)
	animated_sprite_2d.modulate = Color(0.7, 1.0, 0.7)   # green tint = rooted

# A stunned enemy cannot move or deal contact damage and slides through other enemies,
# so a push is never blocked by the crowd.
func apply_stun(duration: float):
	if not can_be_stunned or is_dead:
		return
	if stun_time_left <= 0.0:
		_mask_before_stun = collision_mask
		collision_mask &= WATER_LAYER   # still no walking (or being pushed) onto water
		hitBox.damage = 0
	stun_time_left = maxf(stun_time_left, duration)
	animated_sprite_2d.modulate = stun_tint

func _end_stun():
	collision_mask = _mask_before_stun
	hitBox.damage = enemy_damage
	animated_sprite_2d.modulate = Color(0.7, 1.0, 0.7) if slow_time_left > 0.0 else Color.WHITE

# Launches the enemy so it slides roughly `distance` pixels along `direction`.
func apply_push(direction: Vector2, distance: float):
	knockback = direction * sqrt(2.0 * knockback_recovery * Engine.physics_ticks_per_second * maxf(distance, 0.0))

## Direction this enemy wants to walk in. Override for enemies that do not simply chase the player.
func _get_move_direction() -> Vector2:
	return global_position.direction_to(player.global_position)

func _physics_process(delta):
	if stun_time_left > 0.0:
		stun_time_left -= delta
		if stun_time_left <= 0.0:
			_end_stun()
	if slow_time_left > 0.0:
		slow_time_left -= delta
		if slow_time_left <= 0.0:
			slow_multiplier = 1.0
			animated_sprite_2d.modulate = Color.WHITE
	knockback = knockback.move_toward(Vector2.ZERO, knockback_recovery)
	var direction = global_position.direction_to(player.global_position)
	velocity = _get_move_direction() * movement_speed * slow_multiplier
	if _detour_time > 0.0:
		_detour_time -= delta
		if velocity != Vector2.ZERO:
			velocity = _detour_direction * velocity.length()
	if stun_time_left > 0.0:
		velocity = Vector2.ZERO
	var walking := velocity != Vector2.ZERO
	velocity += knockback
	move_and_slide()
	if walking:
		_steer_around_water(direction, delta)

	if direction.x > 0.1:
		animated_sprite_2d.flip_h = false
	elif direction.x < -0.1:
		animated_sprite_2d.flip_h = true
		

# Chasing enemies walk straight at the player, so on touching water they follow its shore instead.
func _steer_around_water(to_player: Vector2, delta: float):
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var body := collision.get_collider() as Node
		if body == null or not body.is_in_group("water"):
			continue
		var along := collision.get_normal().orthogonal()
		if _detour_side == 0.0:
			var lean := along.dot(to_player)
			_detour_side = signf(lean) if absf(lean) > 0.15 else [-1.0, 1.0].pick_random()
		_detour_direction = along * _detour_side
		_detour_time = DETOUR_TIME
		_dry_time = 0.0
		return
	_dry_time += delta
	if _dry_time > DETOUR_FORGET:
		_detour_side = 0.0


func flash_white():
	if flash_material == null:
		return
	animated_sprite_2d.set_instance_shader_parameter("flash_amount", 1.0)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(
		func(v): animated_sprite_2d.set_instance_shader_parameter("flash_amount", v),
		1.0, 0.0, flash_duration
	)

func _get_average_sprite_color() -> Color:
	var frames = animated_sprite_2d.sprite_frames
	var anim = animated_sprite_2d.animation
	var frame = animated_sprite_2d.frame
	var texture = frames.get_frame_texture(anim, frame)
	if _color_cache.has(texture):
		return _color_cache[texture]

	var img = texture.get_image()
	if img == null:
		return Color(1, 1, 1, 1)

	img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var avg = img.get_pixel(0, 0)
	avg.a = 1.0
	_color_cache[texture] = avg
	return avg

func spawn_death_particles() -> CPUParticles2D:
	if active_death_particles >= MAX_DEATH_PARTICLES:
		return null
	active_death_particles += 1
	var particles = CPUParticles2D.new()
	particles.global_position = global_position
	particles.z_index = z_index
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = death_particle_amount
	particles.lifetime = 0.5

	# fire away from the player instead of in all directions
	var away_direction = Vector2.UP
	if player:
		away_direction = (global_position - player.global_position).normalized()
	particles.direction = away_direction
	particles.spread = death_particle_spread

	particles.initial_velocity_min = 40.0
	particles.initial_velocity_max = 100.0
	particles.gravity = Vector2.ZERO
	particles.damping_min = 60.0
	particles.damping_max = 90.0

	particles.scale_amount_min = 0.3
	particles.scale_amount_max = 0.4
	particles.angle_min = 0.0
	particles.angle_max = 360.0
	particles.angular_velocity_min = -180.0
	particles.angular_velocity_max = 180.0

	# tiny pixel-square texture, tinted either by the enemy's sprite color
	# or by a fixed color set in the Inspector
	particles.texture = pixel_texture
	if use_sprite_color_for_particles:
		particles.color = _get_average_sprite_color()
	else:
		particles.color = death_particle_color

	var gradient = Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var gradient_texture = GradientTexture1D.new()
	gradient_texture.gradient = gradient
	particles.color_ramp = gradient_texture

	get_tree().current_scene.add_child(particles)
	particles.emitting = true

	get_tree().create_timer(particles.lifetime + 0.2).timeout.connect(func():
		active_death_particles -= 1
		particles.queue_free())
	return particles

func death():
	if is_dead:
		return

	is_dead = true
	if player:
		player.add_score(experience)
	emit_signal("remove_from_array", self)
	velocity = Vector2.ZERO
	# a dying enemy no longer needs physics: stop moving/colliding while the death delay runs
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	hitBox.set_deferred("monitorable", false)
	hitBox.set_deferred("monitoring", false)

	await get_tree().create_timer(0.05).timeout

	spawn_death_particles()
	animated_sprite_2d.visible = false

	var new_gem = exp_gem.instantiate()
	new_gem.global_position = global_position
	new_gem.experience = experience
	loot_base.call_deferred("add_child", new_gem)

	await get_tree().create_timer(0.1).timeout
	queue_free()

func _on_hurt_box_hurt(damage, angle, knockback_amount):
	hp -= damage
	var new_knockback = angle * knockback_amount
	# a stunned enemy that is being pushed keeps the stronger push
	if stun_time_left <= 0.0 or new_knockback.length() > knockback.length():
		knockback = new_knockback
	snd_hit.play()
	flash_white()

	if hp <= 0:
		death()
