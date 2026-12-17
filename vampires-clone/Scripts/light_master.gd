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

@export_group("Phases")
## Phase 2 starts when his health falls to this share (0.66 = 66%). He gets a second beam.
@export_range(0.0, 1.0, 0.01) var phase2_health: float = 0.66
## Phase 3 starts when his health falls to this share. The beams start circling round him.
@export_range(0.0, 1.0, 0.01) var phase3_health: float = 0.33
## From phase 2 on the searching sweep is this much faster (1.2 = 20% faster).
@export var phase2_sweep_multiplier: float = 1.2
## Phase 3: seconds between the beams circling round him.
@export var spin_interval: float = 7.0
## Phase 3: seconds one full circle takes. A beam that holds the player does not circle, only the searching ones.
@export var spin_duration: float = 1.5

## Colour and thickness of the lines that split the health bar into phases (thickness is in bar texture pixels).
@export var phase_divider_color: Color = Color(0.05, 0.03, 0.03, 1.0)
@export var phase_divider_width: float = 1.5

@export_group("Call Deckers")
## The enemy he calls. Leave empty to turn calling off.
@export var decker_scene: PackedScene = preload("res://Scenes/enemy_decker.tscn")
## Seconds of fight between calls (the first call comes after this many seconds too).
@export var call_interval: float = 20.0
## How many Deckers each call brings.
@export var deckers_per_call: int = 2
## How far from the boss the Deckers appear, in pixels.
@export var call_spread: float = 40.0
## Seconds before a call that the light beams flicker as a warning.
@export var call_warning_time: float = 1.5
## How fast the beams flicker at the start of the warning, flickers per second. It speeds up until the call.
@export var flicker_speed_start: float = 6.0
## And how fast right before the call.
@export var flicker_speed_end: float = 20.0
## How dark the beams get in the dark part of a flicker (0 = fully off, 1 = no flicker).
@export_range(0.0, 1.0, 0.05) var flicker_dim: float = 0.15

@export_group("Overheat")
## Seconds the light can hold the player in one go. Then the lamp overheats: the beams go out,
## the player is let go and the boss is stunned. Getting out of the light early starts the count again.
@export var overheat_time: float = 4.0
## When the lamp overheats the beams first flicker wildly for this many seconds (the player is already let go)...
@export var overheat_flicker_time: float = 1.0
## ...and then stay off for this many seconds. The boss is stunned for both, so this is the window to get close.
@export var overheat_off_time: float = 3.0
## Flickers per second while the lamp overheats.
@export var overheat_flicker_speed: float = 14.0
## The holding beam slowly turns this colour as it gets close to overheating.
@export var overheat_color: Color = Color(1.0, 0.35, 0.2, 1.0)

@export_group("Weak Point")
## Damage multiplier for hits that hit the back of his lamp (1.5 = 50% more).
@export var back_hit_multiplier: float = 1.5
## How wide the weak spot is, in degrees, around the direction directly behind his main beam.
@export_range(10.0, 360.0) var back_hit_arc: float = 120.0

@export_group("Light Feel")
## Strength of the soft glow on the ground where a beam lands (0 = no glow).
@export_range(0.0, 1.0, 0.05) var glow_strength: float = 0.35
## Seconds the beams flicker after he is hit.
@export var hurt_flicker_time: float = 0.25
## How dark the beams get in the dark part of that flicker (1 = no flicker).
@export_range(0.0, 1.0, 0.05) var hurt_flicker_dim: float = 0.55
## How dark the edges of the screen get while the light holds the player (0 = no vignette).
@export_range(0.0, 1.0, 0.05) var vignette_strength: float = 0.55
## Seconds the vignette takes to fade in and out.
@export var vignette_fade_time: float = 0.35
@export var vignette_color: Color = Color(0.06, 0.04, 0.0, 1.0)

@export_group("Intro")
## When he appears the game freezes, the screen goes dark and his light searches for the player.
@export var play_intro := true
## Seconds the screen stays dark before his light comes on.
@export var intro_dark_time: float = 2.0
## Longest his light searches before it finds the player.
@export var intro_search_time: float = 2.5
## How far to the side of the player he appears. Keep it below search_length and caught_length.
@export var intro_distance: float = 100.0
## How black the screen gets (1 = nothing to see).
@export_range(0.0, 1.0, 0.01) var intro_darkness: float = 0.97
## Seconds the screen takes to go dark, and to light up again.
@export var intro_fade_time: float = 0.4
## Baba Yaga's hut, it shows up once the light is back. Leave empty for none.
@export var hut_scene: PackedScene = preload("res://Scenes/baba_yaga_hut.tscn")
## Where the hut stands, measured from the player. x is away from the boss.
@export var hut_offset: Vector2 = Vector2(90, -30)

@export_group("Death")
## Seconds the beams take to collapse into a dot when he dies.
@export var death_collapse_time: float = 0.5
## Size of the bright dot, in pixels.
@export var death_dot_size: float = 36.0
## Extra experience gems dropped on top of his normal one, and what each is worth.
@export var death_bonus_gems: int = 8
@export var death_bonus_gem_experience: float = 5.0
## How far from him the bonus gems land, in pixels.
@export var death_gem_spread: float = 30.0

const ARENA_BOUNDS_LAYER := 16
const GLOW_TEXTURE_SIZE := 64
## Where on the beam its ground glow sits (1 = at the far end).
const GLOW_POSITION := 0.8
## Rows of the cone art: the widest row, and the last row of the rounded end. The whole art, rounded end
## included, is stretched to fit inside the light's reach, so nothing is drawn past it.
const CONE_ART_WIDEST_ROW := 53
const CONE_ART_END_ROW := 62

## Move, resize or hide it by editing the HealthBar node of the boss scene.
@onready var health_bar: TextureProgressBar = $HealthBar

## One beam of light. The boss has one, and gets a second in phase 2.
class Beam:
	var sprite: Sprite2D
	## Soft glow on the ground where the beam lands.
	var glow: Sprite2D
	var angle := 0.0
	## Where in the swing this beam is, so the two beams do not sweep in step.
	var sweep_offset := 0.0
	## True while this beam holds the player.
	var holding := false
	## Radians still left of the circle it is making round the boss (0 = not circling).
	var spin_left := 0.0
	## What was last applied to the sprites, so unchanged beams cost nothing.
	var applied_angle := INF
	var applied_length := -1.0
	var applied_color := Color(-1, -1, -1, -1)
	var applied_hidden := true
	var applied_glow_visible := false

var caught := false
var phase := 1
var _max_hp := 0.0
var _alive_time := 0.0
var _sweep_time := 0.0
var _beams: Array[Beam] = []
var _out_of_light_time := 0.0
var _recatch_time := 0.0
var _call_timer := 0.0
var _flicker_phase := 0.0
var _flicker_mult := 1.0
var _spin_timer := 0.0
var _held_time := 0.0
## Seconds left of the overheat: first the flicker, then the beams stay off.
var _overheat_left := 0.0
var _hurt_flicker_left := 0.0
var _vignette: ColorRect
var _vignette_amount := 0.0
var _intro_running := false
var _dark: ColorRect
## Baba Yaga's hut, once it is in the world. When he dies the win scene plays on it (the spawner looks for "cage").
var cage: Node2D

static var _glow_texture: GradientTexture2D

func _ready():
	super()
	# backing away must not take him into the forest past the edges of the arena
	collision_mask |= ARENA_BOUNDS_LAYER
	_max_hp = hp
	_update_health_bar()
	_add_phase_dividers()
	_add_vignette()
	# starts pointing away from the player, so it has to swing round to find him
	_add_beam((global_position - player.global_position).angle(), 0.0)
	_update_cone_look()
	if play_intro:
		_intro_running = true
		_play_intro.call_deferred()

## Cuts the health bar into one section per phase with a dark line where each phase starts.
func _add_phase_dividers():
	var bar_size := health_bar.size
	if health_bar.texture_under != null:
		bar_size = health_bar.texture_under.get_size()
	for share in [phase2_health, phase3_health]:
		var divider := ColorRect.new()
		divider.color = phase_divider_color
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		divider.size = Vector2(phase_divider_width, bar_size.y)
		divider.position = Vector2(bar_size.x * share - phase_divider_width * 0.5, 0.0)
		health_bar.add_child(divider)

func _add_beam(angle: float, sweep_offset: float):
	var beam := Beam.new()
	beam.angle = angle
	beam.sweep_offset = sweep_offset
	var cone := Sprite2D.new()
	cone.texture = cone_texture
	cone.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cone.centered = false
	# the art's tip is at the top middle, this puts the tip on the point it turns around
	if cone_texture != null:
		cone.offset = Vector2(-cone_texture.get_width() * 0.5, -1)
	cone.position = cone_origin
	cone.show_behind_parent = true
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	cone.material = light
	add_child(cone)
	beam.sprite = cone
	var glow := Sprite2D.new()
	glow.texture = _get_glow_texture()
	glow.material = light
	# drawn with the ground, not on top of the enemies
	glow.z_as_relative = false
	glow.z_index = 0
	add_child(glow)
	beam.glow = glow
	_beams.append(beam)

static func _get_glow_texture() -> GradientTexture2D:
	if _glow_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = gradient
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = GLOW_TEXTURE_SIZE
		_glow_texture.height = GLOW_TEXTURE_SIZE
	return _glow_texture

# --- Vignette: the screen edges darken while the light holds the player ---

func _add_vignette():
	if vignette_strength <= 0.0:
		return
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(tint.rgb, smoothstep(0.2, 0.75, d) * strength);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", vignette_color)
	_vignette = ColorRect.new()
	_vignette.material = mat
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.visible = false
	# goes in the player's GUI layer, at the back, so it darkens the world but not the menus and bars
	var gui_layer := player.get_node_or_null("GUILayer")
	if gui_layer != null:
		gui_layer.add_child(_vignette)
		gui_layer.move_child(_vignette, 0)
	else:
		var layer := CanvasLayer.new()
		get_tree().current_scene.add_child(layer)
		layer.add_child(_vignette)
		_vignette.tree_exited.connect(layer.queue_free)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _update_vignette(delta: float):
	if _vignette == null:
		return
	var target := vignette_strength if caught else 0.0
	# idle: nothing to fade, so no shader update at all
	if _vignette_amount == target:
		return
	_vignette_amount = move_toward(_vignette_amount, target, vignette_strength / maxf(vignette_fade_time, 0.01) * delta)
	_vignette.visible = _vignette_amount > 0.0
	(_vignette.material as ShaderMaterial).set_shader_parameter("strength", _vignette_amount)

func _fade_out_vignette():
	if _vignette == null:
		return
	var rect := _vignette
	_vignette = null
	var mat := rect.material as ShaderMaterial
	var tween := rect.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_method(func(v): mat.set_shader_parameter("strength", v), _vignette_amount, 0.0, vignette_fade_time)
	tween.tween_callback(rect.queue_free)

func _exit_tree():
	if is_instance_valid(_dark):
		_dark.queue_free()
	if is_instance_valid(_vignette):
		_vignette.queue_free()

func _physics_process(delta):
	if _intro_running:
		return
	_alive_time += delta
	super(delta)
	if is_dead:
		return
	_hurt_flicker_left = maxf(_hurt_flicker_left - delta, 0.0)
	_overheat_left = maxf(_overheat_left - delta, 0.0)
	_update_vignette(delta)
	_process_phase(delta)
	_process_light(delta)
	_process_call(delta)

# --- Intro: darkness, the light finds the player, the screen comes back ---

func _play_intro():
	# an open level-up or pause screen is finished first
	while get_tree().paused:
		await get_tree().process_frame
	# freezes the player, the enemies and the countdown; only he keeps running
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	var side: float = [-1.0, 1.0].pick_random()
	global_position = _on_land(player.global_position + Vector2(side * intro_distance, 0.0))
	animated_sprite_2d.flip_h = side > 0.0
	animated_sprite_2d.pause()
	_show_beams(false)
	_add_darkness()

	var fade := create_tween()
	fade.tween_method(_set_dark_value.bind(&"darkness"), 0.0, intro_darkness, intro_fade_time)
	await fade.finished
	await create_tween().tween_interval(intro_dark_time).finished

	await _search_for_player()

	_beams[0].holding = true
	_set_caught(true)
	_update_cone_look()
	var light_up := create_tween()
	light_up.tween_method(_set_dark_value.bind(&"darkness"), intro_darkness, 0.0, intro_fade_time)
	await light_up.finished
	_dark.queue_free()
	_add_hut(side)

	animated_sprite_2d.play()
	process_mode = Node.PROCESS_MODE_INHERIT
	_intro_running = false
	get_tree().paused = false

## The light comes on pointing away from the player and swings round until it touches him.
func _search_for_player():
	var beam := _beams[0]
	var to_player: Vector2 = player.global_position - (global_position + cone_origin)
	_show_beams(true)
	var time := 0.0
	while true:
		var progress := minf(time / maxf(intro_search_time, 0.01), 1.0)
		var swing := deg_to_rad(160.0) + sin(progress * TAU * 1.5) * deg_to_rad(35.0)
		beam.angle = wrapf(to_player.angle() + swing * (1.0 - progress), -PI, PI)
		_update_cone_look()
		_aim_darkness_hole(beam)
		_set_dark_value(minf(time / 0.25, 1.0), &"reveal")
		if progress >= 1.0 or (time > 0.25 and _is_in_light(beam, to_player)):
			return
		await get_tree().process_frame
		time += get_process_delta_time()

func _show_beams(value: bool):
	for beam in _beams:
		beam.sprite.visible = value
		beam.glow.visible = value and glow_strength > 0.0
		beam.applied_hidden = not value
		beam.applied_glow_visible = beam.glow.visible

## A black screen with a hole where his light falls, so the light shows what is under it.
func _add_darkness():
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float darkness = 0.0;
uniform float reveal = 0.0;
uniform vec2 rect_size;
uniform vec2 origin;
uniform vec2 direction;
uniform float reach;
uniform float half_width;
uniform float widest_share;
void fragment() {
	vec2 p = UV * rect_size - origin;
	float along = dot(p, direction);
	float across = abs(p.x * direction.y - p.y * direction.x);
	float widest = reach * widest_share;
	float half_at = half_width * clamp(along / (widest * 0.75), 0.0, 1.0);
	if (along > widest) {
		half_at *= 1.0 - 0.5 * (along - widest) / max(reach - widest, 0.001);
	}
	float lit = step(0.0, along) * (1.0 - smoothstep(reach - 6.0, reach, along))
			* (1.0 - smoothstep(half_at - 4.0, half_at + 4.0, across));
	float lamp = 1.0 - smoothstep(12.0, 34.0, length(p));
	COLOR = vec4(0.0, 0.0, 0.0, darkness * (1.0 - max(lit, lamp) * reveal));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("darkness", 0.0)
	mat.set_shader_parameter("reveal", 0.0)
	mat.set_shader_parameter("widest_share", CONE_ART_WIDEST_ROW / float(CONE_ART_END_ROW))
	_dark = ColorRect.new()
	_dark.material = mat
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# at the back of the player's GUI layer: covers the world, not the bars and the timer
	var gui_layer := player.get_node("GUILayer")
	gui_layer.add_child(_dark)
	gui_layer.move_child(_dark, 0)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _set_dark_value(value: float, parameter: StringName):
	(_dark.material as ShaderMaterial).set_shader_parameter(parameter, value)

func _aim_darkness_hole(beam: Beam):
	var view := get_viewport().get_canvas_transform()
	var zoom := view.get_scale().x
	_set_dark_param("rect_size", _dark.size)
	_set_dark_param("origin", view * (global_position + cone_origin))
	_set_dark_param("direction", Vector2.from_angle(beam.angle))
	_set_dark_param("reach", _light_length(beam) * zoom)
	_set_dark_param("half_width", cone_width * 0.5 * zoom)

func _set_dark_param(parameter: String, value: Variant):
	(_dark.material as ShaderMaterial).set_shader_parameter(parameter, value)

func _add_hut(boss_side: float):
	if hut_scene == null:
		return
	cage = hut_scene.instantiate()
	cage.global_position = _on_land(player.global_position + Vector2(-boss_side * hut_offset.x, hut_offset.y))
	cage.modulate.a = 0.0
	cage.get_node("AnimatedSprite2D").flip_h = boss_side > 0.0
	get_parent().add_child(cage)
	cage.create_tween().tween_property(cage, "modulate:a", 1.0, intro_fade_time)

# Swamp water must not swallow him or the hut
func _on_land(pos: Vector2) -> Vector2:
	var water := get_tree().get_first_node_in_group("water_field")
	return pos if water == null else water.nearest_land(pos)

# --- Calling Deckers ---

func _process_call(delta: float):
	if decker_scene == null or call_interval <= 0.0:
		return
	_call_timer += delta
	_update_flicker(delta)
	if _call_timer < call_interval:
		return
	_call_timer -= call_interval
	_flicker_phase = 0.0
	_flicker_mult = 1.0
	for i in deckers_per_call:
		var decker = decker_scene.instantiate()
		decker.global_position = global_position + Vector2.from_angle(randf() * TAU) * randf_range(0.0, call_spread)
		get_parent().add_child(decker)

## Flickers the beams during the last seconds before a call, faster and faster.
func _update_flicker(delta: float):
	var left := call_interval - _call_timer
	if call_warning_time <= 0.0 or left > call_warning_time:
		_flicker_mult = 1.0
		return
	var progress := 1.0 - left / call_warning_time
	_flicker_phase += lerpf(flicker_speed_start, flicker_speed_end, progress) * delta
	_flicker_mult = 1.0 if fposmod(_flicker_phase, 1.0) < 0.5 else flicker_dim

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

func _process_phase(delta: float):
	var share: float = float(hp) / _max_hp if _max_hp > 0.0 else 1.0
	var wanted := 1
	if share <= phase3_health:
		wanted = 3
	elif share <= phase2_health:
		wanted = 2
	if wanted > phase:
		phase = wanted
		# the second beam comes in on the opposite side and swings the other way
		if _beams.size() < 2:
			_add_beam(_beams[0].angle + PI, PI)
		_spin_timer = 0.0
	if phase >= 3 and spin_interval > 0.0:
		_spin_timer += delta
		if _spin_timer >= spin_interval:
			_spin_timer -= spin_interval
			# only the searching beams circle, a beam that holds the player keeps following him
			for beam in _beams:
				if not beam.holding:
					beam.spin_left = TAU

func _process_light(delta: float):
	# stunned (overheated, or stopped by a weapon): the beams are out, nobody is held
	if stun_time_left > 0.0 or _overheat_left > 0.0:
		if caught:
			_get_holder().holding = false
			_set_caught(false)
		for beam in _beams:
			beam.spin_left = 0.0
		_update_cone_look()
		return
	var to_player: Vector2 = player.global_position - (global_position + cone_origin)
	var sweep_mult := phase2_sweep_multiplier if phase >= 2 else 1.0
	_sweep_time += delta * sweep_mult
	if not caught:
		_recatch_time -= delta

	for beam in _beams:
		if beam.spin_left > 0.0:
			# circling round the boss, ignores the player until it has made the full turn
			var step := minf(TAU / maxf(spin_duration, 0.1) * delta, beam.spin_left)
			beam.angle = wrapf(beam.angle + step, -PI, PI)
			beam.spin_left -= step
		elif beam.holding:
			beam.angle = rotate_toward(beam.angle, to_player.angle(), deg_to_rad(caught_turn_speed) * delta)
		else:
			var target := to_player.angle() + sin(_sweep_time * sweep_speed + beam.sweep_offset) * deg_to_rad(sweep_degrees) * 0.5
			beam.angle = rotate_toward(beam.angle, target, deg_to_rad(search_turn_speed) * delta)

	# a searching beam that touches the player takes hold of him (one beam at a time holds him)
	if not caught and _recatch_time <= 0.0:
		for beam in _beams:
			if _is_in_light(beam, to_player):
				beam.holding = true
				beam.spin_left = 0.0
				_set_caught(true)
				break
	if caught:
		var holder := _get_holder()
		_held_time += delta
		if overheat_time > 0.0 and _held_time >= overheat_time:
			_overheat(holder)
		elif _is_in_light(holder, to_player):
			_out_of_light_time = 0.0
			player.apply_slow(caught_slow_multiplier, 0.1, player_tint)
			player.drain_health(drain_per_second * delta)
		else:
			_out_of_light_time += delta
			if _out_of_light_time >= escape_time:
				holder.holding = false
				_set_caught(false)
	_update_cone_look()

## He held the player too long: the lamp overheats, the player is let go and the boss is stunned.
func _overheat(holder: Beam):
	holder.holding = false
	_set_caught(false)
	flash_white()
	_overheat_left = overheat_flicker_time + overheat_off_time
	apply_stun(_overheat_left)

func _get_holder() -> Beam:
	for beam in _beams:
		if beam.holding:
			return beam
	return null

func _set_caught(value: bool):
	caught = value
	_out_of_light_time = 0.0
	_held_time = 0.0
	# the spawner must not move him back to the screen edge while he has the player
	ignore_recycle = caught
	if not caught:
		_recatch_time = recatch_delay

func _light_length(beam: Beam) -> float:
	return caught_length if beam.holding else search_length

# Same shape as the art: widens from the tip and is at full width for the last quarter
func _is_in_light(beam: Beam, to_player: Vector2) -> bool:
	var length := _light_length(beam)
	var forward := Vector2.from_angle(beam.angle)
	var along := to_player.dot(forward)
	if along <= 0.0 or along > length + player_radius:
		return false
	# widens from the tip, full width at the widest row of the art, then narrows round the end
	var widest := length * CONE_ART_WIDEST_ROW / float(CONE_ART_END_ROW)
	var half_width := cone_width * 0.5 * minf(along / (widest * 0.75), 1.0)
	if along > widest:
		half_width *= 1.0 - 0.5 * (along - widest) / (length - widest)
	return absf(forward.cross(to_player)) <= half_width + player_radius

func _update_cone_look():
	if cone_texture == null:
		return
	# the lit part of the 64x64 art is 34 px wide and reaches 62 px below its tip, rounded end included
	var brightness := _flicker_mult
	var stunned := stun_time_left > 0.0
	if _overheat_left > 0.0:
		if _overheat_left > overheat_off_time:
			# overheating: the beams stutter wildly, then go out
			stunned = false
			var t := overheat_flicker_time - (_overheat_left - overheat_off_time)
			brightness = 1.0 if fposmod(t * overheat_flicker_speed, 1.0) < 0.5 else 0.1
		else:
			stunned = true
	if _hurt_flicker_left > 0.0 and fposmod(_hurt_flicker_left * 40.0, 1.0) < 0.5:
		brightness *= hurt_flicker_dim
	var glow_on := glow_strength > 0.0
	for beam in _beams:
		# beams that are off (stunned) need nothing but being hidden, once
		if stunned:
			if not beam.applied_hidden:
				beam.sprite.visible = false
				beam.glow.visible = false
				beam.applied_glow_visible = false
				beam.applied_hidden = true
			continue
		if beam.applied_hidden:
			beam.applied_hidden = false
			beam.sprite.visible = true
		if beam.applied_glow_visible != glow_on:
			beam.applied_glow_visible = glow_on
			beam.glow.visible = glow_on
		var length := _light_length(beam)
		var moved := beam.angle != beam.applied_angle or length != beam.applied_length
		if moved:
			beam.applied_angle = beam.angle
			beam.applied_length = length
			beam.sprite.scale = Vector2(cone_width / 34.0, length / float(CONE_ART_END_ROW))
			beam.sprite.rotation = beam.angle - PI * 0.5
			if glow_on:
				beam.glow.position = cone_origin + Vector2.from_angle(beam.angle) * length * GLOW_POSITION
				beam.glow.scale = Vector2.ONE * (cone_width * 1.3 / GLOW_TEXTURE_SIZE)
		var color := caught_color if beam.holding else search_color
		if beam.holding and overheat_time > 0.0:
			color = color.lerp(overheat_color, clampf(_held_time / overheat_time, 0.0, 1.0))
		color.a *= brightness
		if color != beam.applied_color:
			beam.applied_color = color
			beam.sprite.modulate = color
			if glow_on:
				color.a *= glow_strength
				beam.glow.modulate = color

# --- Damage and death ---

func _on_hurt_box_hurt(damage, angle, knockback_amount):
	if _is_back_hit(angle):
		damage *= back_hit_multiplier
	_hurt_flicker_left = hurt_flicker_time
	super(damage, angle, knockback_amount)
	_update_health_bar()

## The lamp's back is the side away from where his main beam points. `angle` is the direction the hit
## travels, so a hit travelling the same way as the beam came from behind him.
func _is_back_hit(angle) -> bool:
	if _beams.is_empty() or back_hit_multiplier == 1.0:
		return false
	var hit_direction: Vector2 = angle
	if hit_direction == Vector2.ZERO:
		return false
	var forward := Vector2.from_angle(_beams[0].angle)
	return hit_direction.normalized().dot(forward) >= cos(deg_to_rad(back_hit_arc * 0.5))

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
	_play_death_light()
	for beam in _beams:
		beam.sprite.visible = false
		beam.glow.visible = false
	health_bar.visible = false
	_fade_out_vignette()
	player.animated_sprite_2d.self_modulate = Color.WHITE
	_drop_bonus_gems()
	super()

## The beams shrink back into the lamp, which flares up as a bright dot and then goes out.
func _play_death_light():
	var fx := Node2D.new()
	fx.z_index = z_index
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene.add_child(fx)
	fx.global_position = global_position + cone_origin
	var tween := fx.create_tween().set_parallel(true)
	for beam in _beams:
		if not beam.sprite.visible:
			continue
		var cone := beam.sprite.duplicate() as Sprite2D
		cone.position = Vector2.ZERO
		cone.show_behind_parent = false
		fx.add_child(cone)
		tween.tween_property(cone, "scale:y", 0.0, death_collapse_time).set_ease(Tween.EASE_IN)
		tween.tween_property(cone, "scale:x", cone.scale.x * 0.25, death_collapse_time)
	var dot := Sprite2D.new()
	dot.texture = _get_glow_texture()
	dot.material = beam_material()
	dot.modulate = Color(1.0, 0.97, 0.8, 1.0)
	dot.scale = Vector2.ZERO
	fx.add_child(dot)
	tween.tween_property(dot, "scale", Vector2.ONE * (death_dot_size / GLOW_TEXTURE_SIZE), death_collapse_time).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(dot, "scale", Vector2.ZERO, 0.35).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(fx.queue_free)

func beam_material() -> CanvasItemMaterial:
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return light

func _drop_bonus_gems():
	for i in death_bonus_gems:
		var gem = exp_gem.instantiate()
		gem.global_position = global_position + Vector2.from_angle(randf() * TAU) * randf_range(6.0, death_gem_spread)
		gem.experience = death_bonus_gem_experience
		loot_base.call_deferred("add_child", gem)
