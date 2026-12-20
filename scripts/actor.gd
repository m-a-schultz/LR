class_name Actor
extends Node2D
## Grid-based mover shared by the player and the aliens.
## The Level calls tick(delta) every frame (nothing runs on its own).
## Origin of the node is the bottom-centre of its cell.

var level                      # the Level node (untyped on purpose)
var is_player := false
var cell := Vector2i.ZERO      # cell it is standing in, or leaving while moving
var moving := false
var facing := 1
var anim := "idle"
var busy_t := 0.0              # locked out of acting (digging, zapping, hesitating)
var alpha := 1.0
var crying := false

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _target := Vector2i.ZERO
var _t := 0.0
var _dur := 0.15


static func cell_pos(c: Vector2i) -> Vector2:
	return Vector2(c.x * Defs.TILE + Defs.TILE * 0.5, (c.y + 1) * Defs.TILE)


## Where an actor stands in a cell: ramp cells raise it to the middle of the slope.
func stand_pos(c: Vector2i) -> Vector2:
	return cell_pos(c) - Vector2(0.0, level.ramp_center(c) * Defs.TILE)


func place(c: Vector2i) -> void:
	cell = c
	position = stand_pos(c)
	moving = false
	busy_t = 0.0


func start_move(dir: Vector2i, dur: float, anim_name: String) -> void:
	moving = true
	_t = 0.0
	_from = position
	_target = cell + dir
	_to = stand_pos(_target)
	_dur = dur * (level.slope_factor(cell, _target) if dir.x != 0 else 1.0)
	anim = anim_name


func moving_into() -> Vector2i:
	return _target if moving else cell


func tick(delta: float) -> void:
	if busy_t > 0.0:
		busy_t -= delta
		if busy_t <= 0.0:
			on_busy_done()
		return
	if moving:
		_t += delta
		var k := clampf(_t / _dur, 0.0, 1.0)
		position = _from.lerp(_to, k)
		if k < 1.0:
			return
		moving = false
		cell = _target
		position = _to
		on_arrive()
		if moving or busy_t > 0.0:
			return
	decide()


func decide() -> void:
	anim = "idle"
	var sup: bool = level.actor_supported(self, cell)
	if not sup:
		var below := cell + Vector2i.DOWN
		var can_fall: bool = level.passable(below, not is_player)
		if can_fall:
			start_move(Vector2i.DOWN, Defs.FALL_DUR, "fall")
		return
	if level.tile_at(cell) == Defs.BAR:
		anim = "hang"
	think()


# Subclasses override these.
func think() -> void:
	pass


func on_busy_done() -> void:
	pass


func on_arrive() -> void:
	level.on_actor_arrive(self)


# ---- placeholder drawing helpers ---------------------------------------

func sprite(tex_name: String) -> Texture2D:
	return Art.tile(level.world, tex_name)


func draw_sprite_if_any(tex_name: String) -> bool:
	var tx := sprite(tex_name)
	if tx == null:
		tx = sprite(tex_name.get_slice("_", 0) + "_idle")
	if tx == null:
		return false
	var sc := Vector2(float(facing), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, sc)
	draw_texture_rect(tx, Rect2(-Defs.TILE * 0.5, -Defs.TILE, Defs.TILE, Defs.TILE), false, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true
