class_name Player
extends Actor
## The spaceman. Reads input only when it is standing still on a cell.

var is_hiding := false            # inside an alcove: guards ignore the player
var enthrall_buf := 0.0
var pinned_t := 0.0            # netted or stunned: no input
var dig_dir := 1
var _t_anim := 0.0


func _init() -> void:
	is_player = true


func tick(delta: float) -> void:
	_t_anim += delta
	if Input.is_action_just_pressed("enthrall"):
		enthrall_buf = 0.3
	enthrall_buf = maxf(0.0, enthrall_buf - delta)
	pinned_t = maxf(0.0, pinned_t - delta)
	var in_alcove: bool = level.tile_at(cell) == Defs.ALCOVE
	is_hiding = in_alcove and not moving
	super.tick(delta)
	queue_redraw()


func apply_hit(kind: String, dirx: float) -> void:
	Sfx.play("hit")
	if kind == "net":
		pinned_t = Defs.NET_PIN                    # snared for a moment
		return
	pinned_t = 0.3                        # sling: knocked back, never hurt
	if moving:
		return
	var dd := Vector2i(int(dirx), 0)
	var below := cell + Vector2i.DOWN
	if level.tile_at(cell) == Defs.LADDER and level.passable(below, false):
		start_move(Vector2i.DOWN, 0.12, "fall")        # down a rung
	elif level.passable(cell + dd, false) and level.trapped_alien_at(cell + dd, null) == null:
		start_move(dd, 0.1, "run")


func think() -> void:
	if pinned_t > 0.0:
		return
	if Input.is_action_pressed("dig_left"):
		if _try_dig(-1):
			return
	if Input.is_action_pressed("dig_right"):
		if _try_dig(1):
			return
	if enthrall_buf > 0.0:
		var ok: bool = level.try_enthrall(self)
		if ok:
			enthrall_buf = 0.0
			busy_t = 0.22
			anim = "zap"
			return
	var ix := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var iy := int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up"))
	if ix != 0:
		facing = ix
		if _try_move(Vector2i(ix, 0)):
			return
	if iy != 0:
		_try_move(Vector2i(0, iy))


func _try_move(dir: Vector2i) -> bool:
	var tgt := cell + dir
	if dir.y < 0:
		var on_ladder: bool = level.tile_at(cell) == Defs.LADDER and (level.tile_at(tgt) == Defs.LADDER or level.tile_at(tgt) == Defs.BAR)
		var from_hole: bool = level.is_open_hole(cell) and level.passable(tgt, false)
		if not (on_ladder or from_hole):
			return false
		start_move(dir, Defs.CLIMB_DUR, "climb")
		return true
	if dir.x != 0:
		dir = level.walk_delta(cell, dir.x, false)
		if dir == Vector2i.ZERO:
			return false
		tgt = cell + dir
	var ok: bool = level.passable(tgt, false)
	if not ok:
		return false
	var blocker = level.trapped_alien_at(tgt, null)
	if blocker != null:
		return false
	if dir.x == 0 and dir.y > 0:
		var a := "climb" if level.tile_at(cell) == Defs.LADDER else "fall"
		start_move(dir, Defs.CLIMB_DUR if a == "climb" else Defs.FALL_DUR, a)
		return true
	if level.tile_at(cell) == Defs.BAR:
		start_move(dir, Defs.BAR_DUR, "hang")
	else:
		start_move(dir, Defs.RUN_DUR, "run")
	return true


func _try_dig(d: int) -> bool:
	facing = d
	var side := cell + Vector2i(d, 0)
	var below := cell + Vector2i(d, 1)
	var side_tile: int = level.tile_at(side)
	if side_tile != Defs.EMPTY and side_tile != Defs.ALCOVE and side_tile != Defs.PLATE:
		return false
	var bt: int = level.raw(below)
	var diggable: bool = bt == Defs.DIG or (Defs.is_ramp(bt) and Defs.ramp_downhill(bt) == d)   # ramps: only facing downhill
	if not diggable or level.holes.has(below):
		return false
	var someone: bool = level.alien_in_cell(side)
	if someone:
		return false
	level.dig(below)
	Sfx.play("dig")
	dig_dir = d
	busy_t = 0.28
	anim = "dig"
	return true


func _draw() -> void:
	if level == null:
		return
	var st: int = level.state
	if st == Defs.S_PLAY or st == Defs.S_INTRO:
		if draw_sprite_if_any("player_" + anim):
			return
	var a := alpha
	if st == Defs.S_CAUGHT:
		a = clampf(1.0 - level.caught_progress(), 0.0, 1.0)
	var bob := 0.0
	if moving and anim != "fall":
		bob = sin(_t_anim * 18.0) * 2.0
	var jump := 0.0
	var arms_up := false
	if st == Defs.S_WON:
		# The celebration shrinks with every world: big and goofy, then a hesitant nod.
		var amp := lerpf(1.0, 0.1, float(level.world - 1) / 5.0)
		jump = absf(sin(_t_anim * 8.0)) * 26.0 * amp
		arms_up = amp > 0.3
	var yo := bob - jump
	var f := float(facing)
	var suit := Color(0.93, 0.95, 1.0, a)
	var visor := Color(0.25, 0.55, 0.95, a)
	draw_rect(Rect2(-14, -44 + yo, 28, 34), suit)                       # body
	draw_rect(Rect2(-14, -12 + yo, 10, 12), suit)                       # legs
	draw_rect(Rect2(4, -12 + yo, 10, 12), suit)
	draw_circle(Vector2(0, -54 + yo), 14, suit)                         # helmet
	draw_rect(Rect2(f * 2.0 - 8.0, -60 + yo, 16, 10), visor)            # visor
	if arms_up:
		draw_line(Vector2(-14, -38 + yo), Vector2(-24, -62 + yo), suit, 6.0)
		draw_line(Vector2(14, -38 + yo), Vector2(24, -62 + yo), suit, 6.0)
	if is_hiding:
		draw_rect(Rect2(-18, -70, 36, 70), Color(0, 0, 0, 0.35))
	if pinned_t > 0.35:
		var net := Color(0.85, 0.85, 0.8, 0.9)
		draw_rect(Rect2(-20, -68, 40, 68), net, false, 2.0)
		for i in range(1, 4):
			draw_line(Vector2(-20 + i * 10, -68), Vector2(-20 + i * 10, 0), net, 1.5)
			draw_line(Vector2(-20, -68 + i * 17), Vector2(20, -68 + i * 17), net, 1.5)
	if anim == "dig" and busy_t > 0.0:
		var p0 := Vector2(f * 10.0, -34)
		var p1 := Vector2(dig_dir * float(Defs.TILE), 32)
		draw_line(p0, p1, Color(1.0, 0.65, 0.2, 0.9), 6.0)
		draw_line(p0, p1, Color(1.0, 0.95, 0.6, 0.9), 2.0)
