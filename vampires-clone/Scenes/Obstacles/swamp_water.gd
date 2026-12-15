@tool
extends Node2D
## Generates patches of swamp water around the player. Players and enemies cannot walk over them.
## The world is split into chunks that are built as the player gets close, so the water never runs out.
## A chunk always looks the same for the same `layout_seed`, so walking back finds the same ponds.
## The art is the brown patch of Tileswamp.png, cut into 8x8 pieces so it can take any shape.

const WATER_LAYER := 64        # physics layer 7, "Water"
const PLAYER_WATER_LAYER := 128 # physics layer 8, "PlayerWater"
# The player's collision shape sits at head height, but it is their feet that must stay dry,
# so the player gets a copy of the water moved up by the distance between the two.
const PLAYER_SHIFT := Vector2(1, -13)
const CELL := 16               # size of one water cell in pixels
const QUAD := 8                # every cell is drawn as four 8x8 pieces
const CHUNK := 64              # cells per chunk side (1024 px), big enough for the largest lake
const MARGIN := 2              # cells kept dry along chunk edges, so there is always a way through
const GAP := 3                 # minimum number of dry cells between two patches
const LOAD_RADIUS := 1         # chunks built in every direction around the player
const TILESET_TEXTURE := preload("res://Textures/Tiles/Tileswamp.png")
const REFLECTION_MATERIAL := preload("res://Shaders/swamp_water.tres")   # animates the water
const LEAF_TEXTURE := preload("res://Textures/Sprites/Swamp leaf.png")
const LEAF_SHADER := preload("res://Shaders/swamp_leaf.gdshader")   # sways every leaf on the GPU
const CELLS_PER_STEP := 300    # cells turned into tiles per frame, so a new chunk does not make a hitch
const LEAF_CHANCE := 0.12      # share of open water cells that get a leaf
const GROUND_COLOR := Color8(59, 71, 41)   # the green of the tile set, made see-through
const WATER_COLOR := Color8(111, 92, 48)
const INNER_ROW := 12          # atlas row holding the four inner corners made in code

## 0 = a new layout every run.
@export var layout_seed: int = 0:
	set(value):
		layout_seed = value
		_queue_rebuild()
## Average size of a patch, 1 = normal. Patches still differ from each other around this size.
@export_range(0.5, 2.0, 0.05) var average_scale: float = 1.0:
	set(value):
		average_scale = value
		_queue_rebuild()
## Patches tried per 512x512 area. Fewer fit when they are large.
@export_range(0, 20) var patches_per_chunk: int = 5:
	set(value):
		patches_per_chunk = value
		_queue_rebuild()
## No water this close to the start point.
@export var clear_radius: float = 140.0:
	set(value):
		clear_radius = value
		_queue_rebuild()

var _seed := 1
var _cells := {}    # chunk -> {cell: true}, cells are in world cell coordinates
var _nodes := {}    # chunk -> Node2D holding the tiles and the collision
var _tile_set: TileSet
var _center := Vector2i.ZERO
var _queue: Array[Vector2i] = []   # chunks waiting to be built, nearest first
var _pending := false
var _player: Node2D
var _leaf_material: ShaderMaterial
var _job: Dictionary = {}   # the chunk being filled with tiles: chunk, node, tiles, cells, list, next

func _ready():
	add_to_group("water_field")
	_tile_set = _build_tile_set()
	_leaf_material = ShaderMaterial.new()
	_leaf_material.shader = LEAF_SHADER
	_rebuild()

func _process(_delta):
	var center := _player_chunk()
	if center != _center:
		_center = center
		_update_chunks()
	_build_step()

func _queue_rebuild():
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()

func _rebuild():
	_pending = false
	_seed = layout_seed
	if _seed == 0:
		_seed = 1 if Engine.is_editor_hint() else randi()
	for node in _nodes.values():
		node.queue_free()
	_nodes.clear()
	_cells.clear()
	_job = {}
	_center = _player_chunk()
	_update_chunks()
	while not _queue.is_empty() or not _job.is_empty():   # nothing is on screen yet, so build it all at once
		_build_step(true)

func _player_chunk() -> Vector2i:
	if Engine.is_editor_hint():
		return Vector2i.ZERO
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player == null:
			return Vector2i.ZERO
	return Vector2i((to_local(_player.global_position) / (CELL * CHUNK)).floor())

# Frees what is out of range and queues what is missing.
func _update_chunks():
	for chunk in _nodes.keys():
		if _distance(chunk) > LOAD_RADIUS:
			_nodes[chunk].queue_free()
			_nodes.erase(chunk)
			if not _job.is_empty() and _job.chunk == chunk:
				_job = {}
	for chunk in _cells.keys():   # a layout can be remade from the seed, so keep only nearby ones
		if _distance(chunk) > LOAD_RADIUS + 1:
			_cells.erase(chunk)
	_queue.clear()
	for x in range(_center.x - LOAD_RADIUS, _center.x + LOAD_RADIUS + 1):
		for y in range(_center.y - LOAD_RADIUS, _center.y + LOAD_RADIUS + 1):
			var chunk := Vector2i(x, y)
			if not _nodes.has(chunk):
				_queue.append(chunk)
	_queue.sort_custom(func(a, b): return (a - _center).length_squared() < (b - _center).length_squared())

# One piece of work per frame (a layout, or the nodes of a chunk), so walking does not stutter.
# New chunks are about a chunk away, far off screen, so a few frames of delay go unseen.
func _build_step(all_at_once := false):
	if not _job.is_empty():
		_fill_tiles(all_at_once)
		return
	if _queue.is_empty():
		return
	var chunk := _queue[0]
	if chunk != _center and not _cells.has(chunk):
		_chunk_cells(chunk)
		return
	_queue.remove_at(0)
	_build_chunk(chunk)

func _distance(chunk: Vector2i) -> int:
	return maxi(absi(chunk.x - _center.x), absi(chunk.y - _center.y))

# --- Questions other scripts ask ---

func is_water(world_pos: Vector2) -> bool:
	return _has_cell(_cell_at(world_pos))

func _cell_at(world_pos: Vector2) -> Vector2i:
	return Vector2i((to_local(world_pos) / CELL).floor())

## `world_pos` if it is dry, with a cell of room around it, otherwise the closest such spot.
func nearest_land(world_pos: Vector2) -> Vector2:
	if _is_dry(world_pos):
		return world_pos
	for ring in range(1, CHUNK):
		for i in 16:
			var pos := world_pos + Vector2.from_angle(TAU * i / 16.0) * ring * CELL
			if _is_dry(pos):
				return pos
	return world_pos

func _is_dry(world_pos: Vector2) -> bool:
	var cell := _cell_at(world_pos)   # a step of one cell lands exactly on the neighbouring cell
	for x in range(-1, 2):
		for y in range(-1, 2):
			if _has_cell(cell + Vector2i(x, y)):
				return false
	return true

func _has_cell(cell: Vector2i) -> bool:
	var chunk := Vector2i((Vector2(cell) / CHUNK).floor())
	return _chunk_cells(chunk).has(cell)

# --- Layout ---

func _chunk_cells(chunk: Vector2i) -> Dictionary:
	if _cells.has(chunk):
		return _cells[chunk]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, chunk.x, chunk.y])
	var cells := {}
	var blocked := {}   # the patches plus GAP cells around them
	var origin := chunk * CHUNK
	var placed := 0
	var attempts := 0
	var wanted := patches_per_chunk * (CHUNK / 32) * (CHUNK / 32)
	while placed < wanted and attempts < wanted * 8:
		attempts += 1
		var shape := _make_patch(rng)
		var bounds := Rect2i(shape.keys()[0], Vector2i.ONE)
		for c in shape:
			bounds = bounds.expand(c).expand(c + Vector2i.ONE)
		var room := Vector2i.ONE * (CHUNK - MARGIN * 2) - bounds.size
		if room.x < 0 or room.y < 0:
			continue
		var shift := origin + Vector2i.ONE * MARGIN - bounds.position \
				+ Vector2i(rng.randi_range(0, room.x), rng.randi_range(0, room.y))
		if not _fits(shape, shift, blocked):
			continue
		# filling holes is slow and only adds cells, so do it just for patches that fit so far
		_close_holes(shape)
		if not _fits(shape, shift, blocked):
			continue
		for c in shape:
			cells[c + shift] = true
		_block(shape, shift, blocked)
		placed += 1
	_cells[chunk] = cells
	return cells

func _fits(shape: Dictionary, shift: Vector2i, blocked: Dictionary) -> bool:
	for c in shape:
		var cell: Vector2i = c + shift
		if blocked.has(cell) or (Vector2(cell) * CELL + Vector2.ONE * CELL * 0.5).length() < clear_radius:
			return false
	return true

# Marks a placed patch and the gap around it. Only the rim needs widening, the inside is covered.
func _block(shape: Dictionary, shift: Vector2i, blocked: Dictionary):
	for c in shape:
		var cell: Vector2i = c + shift
		blocked[cell] = true
		if shape.has(c + Vector2i.LEFT) and shape.has(c + Vector2i.RIGHT) \
				and shape.has(c + Vector2i.UP) and shape.has(c + Vector2i.DOWN):
			continue
		for x in range(-GAP, GAP + 1):
			for y in range(-GAP, GAP + 1):
				blocked[cell + Vector2i(x, y)] = true

# One patch of random kind, as a set of cells around (0, 0).
func _make_patch(rng: RandomNumberGenerator) -> Dictionary:
	var shape := {}
	var kind := rng.randf()
	if kind < 0.3:        # puddle
		_add_blob(shape, Vector2.ZERO, Vector2(rng.randf_range(1.0, 2.2), rng.randf_range(1.0, 1.8)) * average_scale)
	elif kind < 0.65:     # pond: a few blobs grown onto each other
		var pos := Vector2.ZERO
		for i in rng.randi_range(2, 4):
			_add_blob(shape, pos, Vector2(rng.randf_range(1.5, 3.5), rng.randf_range(1.5, 3.0)) * average_scale)
			pos += Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, 3.0) * average_scale
	elif kind < 0.88:     # winding channel
		var pos := Vector2.ZERO
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(1.1, 1.7) * average_scale
		for i in roundi(rng.randi_range(8, 18) * average_scale):
			_add_blob(shape, pos, Vector2(radius, radius))
			angle += rng.randf_range(-0.5, 0.5)
			pos += Vector2.from_angle(angle)
	else:                 # lake
		for i in rng.randi_range(4, 6):
			var pos := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 4.5) * average_scale
			_add_blob(shape, pos, Vector2(rng.randf_range(2.5, 5.0), rng.randf_range(2.0, 4.0)) * average_scale)
	return shape

func _add_blob(shape: Dictionary, center: Vector2, radius: Vector2):
	for x in range(floori(center.x - radius.x), ceili(center.x + radius.x) + 1):
		for y in range(floori(center.y - radius.y), ceili(center.y + radius.y) + 1):
			if ((Vector2(x, y) - center) / radius).length_squared() <= 1.0:
				shape[Vector2i(x, y)] = true
	shape[Vector2i(center.round())] = true

# Fills dry spots that are cut off from the outside, so nothing can get trapped inside a patch.
func _close_holes(shape: Dictionary):
	var bounds := Rect2i(shape.keys()[0], Vector2i.ONE)
	for c in shape:
		bounds = bounds.expand(c).expand(c + Vector2i.ONE)
	bounds = bounds.grow(1)
	var outside := {bounds.position: true}
	var todo: Array[Vector2i] = [bounds.position]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + step
			if bounds.has_point(n) and not shape.has(n) and not outside.has(n):
				outside[n] = true
				todo.append(n)
	for x in range(bounds.position.x, bounds.end.x):
		for y in range(bounds.position.y, bounds.end.y):
			if not outside.has(Vector2i(x, y)):
				shape[Vector2i(x, y)] = true

# --- Building the nodes ---

func _build_chunk(chunk: Vector2i):
	var cells := _chunk_cells(chunk)
	var node := Node2D.new()
	node.position = Vector2(chunk * CHUNK * CELL)
	add_child(node)
	_nodes[chunk] = node

	var tiles := TileMapLayer.new()
	tiles.tile_set = _tile_set
	tiles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tiles.material = REFLECTION_MATERIAL
	tiles.collision_enabled = false    # the merged bodies below do the blocking
	tiles.navigation_enabled = false
	tiles.rendering_quadrant_size = 32   # fewer, bigger draw pieces
	node.add_child(tiles)
	_job = {"chunk": chunk, "node": node, "tiles": tiles, "cells": cells, "list": cells.keys(), "next": 0}

# Sets the tiles of the current chunk, a slice per frame, then adds the leaves and the collision.
func _fill_tiles(all_at_once: bool):
	var cells: Dictionary = _job.cells
	var list: Array = _job.list
	var tiles: TileMapLayer = _job.tiles
	var chunk: Vector2i = _job.chunk
	var origin := chunk * CHUNK
	var i: int = _job.next
	var stop := list.size() if all_at_once else mini(i + CELLS_PER_STEP, list.size())
	while i < stop:
		var cell: Vector2i = list[i]
		for qx in 2:
			for qy in 2:
				var quad: Vector2i = (cell - origin) * 2 + Vector2i(qx, qy)
				tiles.set_cell(quad, 0, _atlas_coords(cells, cell, qx, qy))
		i += 1
	_job.next = i
	if i < list.size():
		return
	var node: Node2D = _job.node
	_job = {}
	_add_leaves(node, cells, origin, chunk)

	var rects := _merge_cells(cells, origin)
	var shapes: Array[RectangleShape2D] = []   # shared by both bodies
	for rect in rects:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(rect.size * CELL)
		shapes.append(shape)
	_add_body(node, rects, shapes, WATER_LAYER, Vector2.ZERO)           # enemies and stumps
	_add_body(node, rects, shapes, PLAYER_WATER_LAYER, PLAYER_SHIFT)    # the player

# Scatters leaves over open water (cells with water on all sides) that drift gently side to side.
func _add_leaves(node: Node2D, cells: Dictionary, origin: Vector2i, chunk: Vector2i):
	if Engine.is_editor_hint():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, chunk.x, chunk.y, "leaves"])
	var positions: Array[Vector2] = []
	var customs: Array[Color] = []
	for cell in cells:
		var open := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if not cells.has(cell + Vector2i(dx, dy)):
					open = false
		if not open or rng.randf() > LEAF_CHANCE:
			continue
		var pos := Vector2((cell - origin) * CELL) + Vector2.ONE * CELL * 0.5
		var rot := rng.randf_range(-0.4, 0.4)
		var sway := rng.randf_range(2.0, 4.0)
		var time := rng.randf_range(2.5, 4.5)
		positions.append(pos)
		customs.append(Color(sway, time * 4.0, rng.randf(), rot))   # sway, seconds per swing, phase, rotation
	if positions.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = LEAF_TEXTURE.get_size()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = positions.size()
	for i in positions.size():
		multimesh.set_instance_transform_2d(i, Transform2D(0.0, positions[i]))
		multimesh.set_instance_custom_data(i, customs[i])
	var leaves := MultiMeshInstance2D.new()
	leaves.multimesh = multimesh
	leaves.texture = LEAF_TEXTURE
	leaves.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	leaves.material = _leaf_material
	node.add_child(leaves)

func _add_body(node: Node2D, rects: Array[Rect2i], shapes: Array[RectangleShape2D], layer: int, shift: Vector2):
	var body := StaticBody2D.new()
	body.position = shift
	body.collision_layer = layer
	body.collision_mask = 0
	body.add_to_group("water")
	node.add_child(body)
	for i in rects.size():
		var col := CollisionShape2D.new()
		col.shape = shapes[i]
		col.position = Vector2(rects[i].position * CELL) + shapes[i].size * 0.5
		body.add_child(col)

# Which piece of the tile set draws one quarter of a cell, judged by the neighbours on that side.
func _atlas_coords(cells: Dictionary, cell: Vector2i, qx: int, qy: int) -> Vector2i:
	var dx := qx * 2 - 1
	var dy := qy * 2 - 1
	var side := cells.has(cell + Vector2i(dx, 0))
	var vert := cells.has(cell + Vector2i(0, dy))
	# the water block of the tile set spans quarters 2..9, its straight edges 3..8
	var edge_x := 2 if qx == 0 else 9
	var edge_y := 2 if qy == 0 else 9
	var run_x := 3 + posmod(cell.x * 2 + qx, 6)
	var run_y := 3 + posmod(cell.y * 2 + qy, 6)
	if not side and not vert:
		return Vector2i(edge_x, edge_y)     # outer corner
	if not vert:
		return Vector2i(run_x, edge_y)      # top or bottom shore
	if not side:
		return Vector2i(edge_x, run_y)      # left or right shore
	if not cells.has(cell + Vector2i(dx, dy)):
		return Vector2i(qx + qy * 2, INNER_ROW)   # inner corner
	return Vector2i(4, 4)                   # open water

# Turns the cells into as few rectangles as is easy: rows first, then equal rows stacked.
func _merge_cells(cells: Dictionary, origin: Vector2i) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	var open := {}   # Vector2i(start x, width) -> index in rects
	for y in CHUNK:
		var next_open := {}
		var x := 0
		while x < CHUNK:
			if not cells.has(origin + Vector2i(x, y)):
				x += 1
				continue
			var start := x
			while x < CHUNK and cells.has(origin + Vector2i(x, y)):
				x += 1
			var key := Vector2i(start, x - start)
			if open.has(key):
				rects[open[key]].size.y += 1
				next_open[key] = open[key]
			else:
				next_open[key] = rects.size()
				rects.append(Rect2i(start, y, x - start, 1))
		open = next_open
	return rects

func _build_tile_set() -> TileSet:
	var source_image := TILESET_TEXTURE.get_image()
	source_image.convert(Image.FORMAT_RGBA8)
	var image := Image.create(96, 96 + QUAD, false, Image.FORMAT_RGBA8)
	image.blit_rect(source_image, Rect2i(0, 0, 96, 96), Vector2i.ZERO)
	for x in 96:
		for y in 96:
			if image.get_pixel(x, y).is_equal_approx(GROUND_COLOR):
				image.set_pixel(x, y, Color.TRANSPARENT)
	# inner corners: the little bit of shore where a horizontal and a vertical edge piece overlap
	for qx in 2:
		for qy in 2:
			var horizontal := Vector2i(4, 2 if qy == 0 else 9) * QUAD
			var vertical := Vector2i(2 if qx == 0 else 9, 4) * QUAD
			var target := Vector2i(qx + qy * 2, INNER_ROW) * QUAD
			for x in QUAD:
				for y in QUAD:
					var a := image.get_pixelv(horizontal + Vector2i(x, y))
					var b := image.get_pixelv(vertical + Vector2i(x, y))
					var shore := not a.is_equal_approx(WATER_COLOR) and not b.is_equal_approx(WATER_COLOR)
					image.set_pixelv(target + Vector2i(x, y), a if shore else WATER_COLOR)

	var atlas := TileSetAtlasSource.new()
	atlas.texture = ImageTexture.create_from_image(image)
	atlas.texture_region_size = Vector2i(QUAD, QUAD)
	for x in 12:
		for y in 13:
			atlas.create_tile(Vector2i(x, y))
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(QUAD, QUAD)
	tile_set.add_source(atlas, 0)
	return tile_set
