class_name Level
extends Node2D
## One playable level: grid, holes, treasure, actors, camera, win/lose flow.
## Everything is drawn here with placeholder shapes; real art overrides via Art.

class Overlay extends Node2D:
	var level
	func _draw() -> void:
		if level != null:
			level.draw_overlay(self)


const T := Defs.TILE
const W := Defs.COLS * Defs.TILE
const INTRO_DUR := 2.4
const WON_DUR := 2.4
const CAUGHT_DUR := 1.1

var world := 1
var index := 1
var data: LevelData
var pal: Dictionary = {}
var rows := 0
var grid := PackedInt32Array()
var treasures := {}                 # Vector2i -> "special" (required) | "common" (points)
var holes := {}                     # Vector2i -> {"age": float, "life": float}
var flashes: Array = []
var nurseries: Array[Vector2i] = []
var rv_cell := Vector2i(-1, -1)      # rendezvous point (E): beam-up spot, live once the hold is full
var plates: Array[Vector2i] = []
var safe_cells: Array[Vector2i] = []
var exit_open := false
var doors_open := false
var special_total := 0               # specials (*): required to open the beam-up point
var special_got := 0
var common_total := 0                # commons ($): points, and the third star
var common_got := 0
var points := 0
var charges := 0
var state := Defs.S_INTRO
var time := 0.0
var player: Player
var aliens: Array = []
var cam: Camera2D
var hud: Hud
var touch: TouchControls
var ray_fx := {}
var zoom_out := false
var paused := false
var tide_rows := 0
var tide_period := 18.0
var tide_high := 5.0
var weapons := false
var chains := false
var braced_cells := {}              # Vector2i -> true: helpers acting as a step
var shrines: Array[Vector2i] = []
var shrine_rung := {}               # Vector2i -> seconds still ringing
var shrine_radius := 10.0
var projectiles: Array = []         # {"pos": Vector2, "dir": float, "kind": String}
var overlay: Overlay

var _rng := RandomNumberGenerator.new()
var _intro_t := 0.0
var _end_t := 0.0
var _focus_y := 0.0
var _player_start := Vector2i.ZERO
var _win_y := 0.0
var _last_tide_phase := 0


func _ready() -> void:
	world = Game.current_world
	index = Game.current_level
	_rng.randomize()
	pal = Worlds.get_world(world)
	data = LevelData.load_file(Game.level_path(world, index))
	if data == null:
		push_error("Level file missing or empty: " + Game.level_path(world, index))
		Game.go_menu.call_deferred()
		return
	tide_rows = data.tide_rows
	tide_period = maxf(data.tide_period, 4.0)
	tide_high = clampf(data.tide_high, 1.0, tide_period - 3.0)
	shrine_radius = data.shrine_radius
	weapons = data.weapons == 1      # off unless a level asks (nets and slings are shelved)
	chains = data.chains == 1 or (data.chains < 0 and world >= 6)
	_build_grid()
	Sfx.reset_duck()
	Sfx.play_music(world)
	overlay = Overlay.new()
	overlay.level = self
	overlay.z_index = 5
	add_child(overlay)
	charges = data.charges if data.charges >= 0 else (3 if world >= 3 else 0)

	cam = Camera2D.new()
	add_child(cam)
	cam.position = Vector2(W * 0.5, 0.0)
	cam.make_current()

	_compute_safe_cells()

	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	touch = TouchControls.new()
	add_child(touch)
	touch.setup(world)

	var short_level := rows * T <= get_viewport_rect().size.y
	_intro_t = INTRO_DUR - 0.5 if short_level else 0.0
	_focus_y = 0.0
	if special_total == 0:
		_open_exit()
	if index == 1 and not Game.skip_bookends:
		_show_bookend(false)


# ---- building -----------------------------------------------------------

func _build_grid() -> void:
	rows = data.rows.size()
	grid.resize(Defs.COLS * rows)
	var worker_starts: Array[Vector2i] = []
	var guard_starts: Array = []        # [cell, brain, wary]
	for y in rows:
		var line: String = data.rows[y]
		for x in Defs.COLS:
			var ch := line[x] if x < line.length() else "."
			var c := Vector2i(x, y)
			var t := Defs.EMPTY
			if Defs.RAMP_CHARS.find(ch) >= 0 and ch != "":
				t = Defs.RAMP_STEEP_R + Defs.RAMP_CHARS.find(ch)
			elif ch == "#":
				t = Defs.DIG
			elif ch == "X":
				t = Defs.SOLID
			elif ch == "H":
				t = Defs.LADDER
			elif ch == "-":
				t = Defs.BAR
			elif ch == "$":
				treasures[c] = "common"
			elif ch == "*":
				treasures[c] = "special"
			elif ch == "P":
				_player_start = c
			elif ch == "A":
				worker_starts.append(c)
			elif ch in "GgKkTtQq":
				# Case = wary (will not step into open holes). Letter = behaviour.
				var brain := Alien.PATROL
				if ch == "K" or ch == "k":
					brain = Alien.SENTRY
				elif ch == "T" or ch == "t":
					brain = Alien.TRACKER
				elif ch == "Q" or ch == "q":
					brain = Alien.PATROLLER
				guard_starts.append([c, brain, ch == "g" or ch == "k" or ch == "t" or ch == "q"])
			elif ch == "N":
				nurseries.append(c)
			elif ch == "R":
				shrines.append(c)
			elif ch == "E":
				rv_cell = c
			elif ch == "D":
				t = Defs.DOOR
			elif ch == "a":
				t = Defs.ALCOVE
			elif ch == "p":
				t = Defs.PLATE
				plates.append(c)
			grid[y * Defs.COLS + x] = t
	for k in treasures.values():
		if k == "special":
			special_total += 1
		else:
			common_total += 1

	player = Player.new()
	player.level = self
	add_child(player)
	player.place(_player_start)
	for c in worker_starts:
		_spawn_alien(c, Alien.WORKER)
	for gs in guard_starts:
		_spawn_alien(gs[0], Alien.GUARD, gs[1], gs[2])


func _spawn_alien(c: Vector2i, kind: int, brain := 0, wary := false) -> void:
	var a := Alien.new()
	a.level = self
	add_child(a)
	a.setup(self, kind, c, brain, wary)
	aliens.append(a)


func _compute_safe_cells() -> void:
	for y in rows:
		for x in Defs.COLS:
			var c := Vector2i(x, y)
			var t := raw(c)
			if t != Defs.EMPTY and t != Defs.LADDER and t != Defs.ALCOVE and not Defs.is_ramp(t):
				continue
			if is_floor(c + Vector2i.DOWN) or t == Defs.LADDER or Defs.is_ramp(t):
				safe_cells.append(c)


# ---- grid queries -------------------------------------------------------

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < Defs.COLS and c.y >= 0 and c.y < rows


func raw(c: Vector2i) -> int:
	if c.x < 0 or c.x >= Defs.COLS or c.y >= rows:
		return Defs.SOLID
	if c.y < 0:
		return Defs.EMPTY
	return grid[c.y * Defs.COLS + c.x]


func hole_open(c: Vector2i) -> bool:
	if not holes.has(c):
		return false
	var age: float = holes[c]["age"]
	return age >= Defs.DIG_TIME


func is_open_hole(c: Vector2i) -> bool:
	var t := raw(c)
	return (t == Defs.DIG or Defs.is_ramp(t)) and hole_open(c)


func tile_at(c: Vector2i) -> int:
	var t := raw(c)
	if (t == Defs.DIG or Defs.is_ramp(t)) and hole_open(c):
		return Defs.EMPTY
	return t


## Height of the standing point inside a ramp cell, in tiles above the cell's bottom.
func ramp_center(c: Vector2i) -> float:
	var t := tile_at(c)
	if Defs.is_ramp(t):
		var e := Defs.ramp_edges(t)
		return (e.x + e.y) * 0.5
	return 0.0


## Absolute height of a cell's surface at its left (-1) or right (+1) edge. Two
## neighbouring cells connect when these match.
func edge_abs(c: Vector2i, side: int) -> float:
	var t := tile_at(c)
	var h := 0.0
	if Defs.is_ramp(t):
		var e := Defs.ramp_edges(t)
		h = e.y if side > 0 else e.x
	return -float(c.y + 1) + h


## The move (dx, dy) that walking in direction dx takes from c, following ramps,
## or (0, 0) if there is none. Prefers stepping down a ramp, then level, then up.
func walk_delta(c: Vector2i, dx: int, alien: bool) -> Vector2i:
	for dy in [1, 0, -1]:
		var n := c + Vector2i(dx, dy)
		if not passable(n, alien):
			continue
		if absf(edge_abs(c, dx) - edge_abs(n, -dx)) < 0.01:
			return Vector2i(dx, dy)
	return Vector2i.ZERO


func slope_factor(a: Vector2i, b: Vector2i) -> float:
	return maxf(Defs.ramp_factor(tile_at(a)), Defs.ramp_factor(tile_at(b)))


func passable(c: Vector2i, alien: bool) -> bool:
	if not in_bounds(c):
		return false
	var t := tile_at(c)
	if t == Defs.DIG or t == Defs.SOLID:
		return false
	if t == Defs.DOOR:
		return alien or doors_open
	return true


func is_floor(c: Vector2i) -> bool:
	if c.y >= rows:
		return true
	var t := tile_at(c)
	return t == Defs.DIG or t == Defs.SOLID or t == Defs.LADDER


func actor_supported(a: Actor, c: Vector2i) -> bool:
	var t := tile_at(c)
	if t == Defs.LADDER or t == Defs.BAR or Defs.is_ramp(t):
		return true
	var below := c + Vector2i.DOWN
	if is_floor(below):
		return true
	return trapped_alien_at(below, a) != null


func trapped_alien_at(c: Vector2i, except: Actor) -> Alien:
	for al in aliens:
		if al != except and (al.mode == "trapped" or al.mode == "braced") and al.cell == c:
			return al
	return null


func alien_above(a: Alien) -> Alien:
	var up := a.cell + Vector2i.UP
	for al in aliens:
		if al != a and al.mode == "idle" and not al.moving and al.cell == up:
			return al
	return null


func alien_in_cell(c: Vector2i) -> bool:
	for al in aliens:
		if al.cell == c or al.moving_into() == c:
			return true
	return false


func nearest_nursery(c: Vector2i) -> Vector2i:
	var best := c
	var best_d := 1.0e9
	for n in nurseries:
		var d := Vector2(n - c).length()
		if d < best_d:
			best_d = d
			best = n
	return best


# ---- path finding -------------------------------------------------------

func neighbors(c: Vector2i, alien: bool, avoid_holes := false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var below := c + Vector2i.DOWN
	var t := tile_at(c)
	# Path finding is deliberately blind to open holes (as in the original):
	# a guard plans across a hole and falls in, which is how the trap works.
	var supported := t == Defs.LADDER or t == Defs.BAR or Defs.is_ramp(t) or is_floor(below) or raw(below) == Defs.DIG or braced_cells.has(below)
	if not supported:
		if passable(below, alien):
			out.append(below)
		return out
	for dx in [-1, 1]:
		var d := walk_delta(c, dx, alien)
		if d == Vector2i.ZERO:
			continue
		var n := c + d
		if not braced_cells.has(n) and not (avoid_holes and _over_open_hole(n)):
			out.append(n)
	# Chain: step up onto the shoulders of a braced helper next to us.
	for dx in [-1, 1]:
		var h := c + Vector2i(dx, 0)
		if braced_cells.has(h) and passable(h + Vector2i.UP, alien):
			out.append(h + Vector2i.UP)
	var up := c + Vector2i.UP
	if t == Defs.LADDER and (tile_at(up) == Defs.LADDER or tile_at(up) == Defs.BAR):
		out.append(up)
	if passable(below, alien) and not braced_cells.has(below) and not (avoid_holes and is_open_hole(below)):
		out.append(below)
	return out


## True if stepping onto c would drop the actor into an open hole.
func _over_open_hole(c: Vector2i) -> bool:
	var t := tile_at(c)
	if t == Defs.LADDER or t == Defs.BAR or Defs.is_ramp(t):
		return false
	var below := c + Vector2i.DOWN
	var step := trapped_alien_at(below, null)
	if step != null:
		# A braced helper is a safe step. A trapped alien is only safe while it is
		# staying put: not when someone is helping it or it is about to climb out.
		if step.mode == "braced":
			return false
		return step.help_seen or Defs.ESCAPE_T - step.trap_t < 1.0
	return is_open_hole(below)


## Breadth-first search. radius < 0 means unbounded; otherwise cells farther
## than radius from center are skipped (the start cell is always allowed).
func bfs(start: Vector2i, alien: bool, center := Vector2i.ZERO, radius := -1.0, avoid_holes := false) -> Dictionary:
	var parent := {}
	var dist := {}
	parent[start] = start
	dist[start] = 0
	var queue: Array[Vector2i] = [start]
	var qi := 0
	while qi < queue.size() and queue.size() < 2000:
		var c: Vector2i = queue[qi]
		qi += 1
		for n in neighbors(c, alien, avoid_holes):
			if parent.has(n):
				continue
			if radius >= 0.0 and Vector2(n - center).length() > radius:
				continue
			parent[n] = c
			dist[n] = int(dist[c]) + 1
			queue.append(n)
	return {"parent": parent, "dist": dist}


## First step (as a direction) on a shortest path from start to goal, or ZERO.
func next_step(start: Vector2i, goal: Vector2i, alien: bool, center := Vector2i.ZERO, radius := -1.0, avoid_holes := false) -> Vector2i:
	if start == goal:
		return Vector2i.ZERO
	var r := bfs(start, alien, center, radius, avoid_holes)
	var parent: Dictionary = r["parent"]
	if not parent.has(goal):
		return Vector2i.ZERO
	var c: Vector2i = goal
	var guard := 0
	while parent[c] != start and guard < 4000:
		c = parent[c]
		guard += 1
	return c - start


func random_reachable(start: Vector2i, center: Vector2i, radius: float, avoid_holes := false) -> Vector2i:
	var r := bfs(start, true, center, radius, avoid_holes)
	var dist: Dictionary = r["dist"]
	var pool: Array[Vector2i] = []
	for k in dist.keys():
		var c: Vector2i = k
		if int(dist[k]) >= 2 and (is_floor(c + Vector2i.DOWN) or tile_at(c) == Defs.LADDER):
			pool.append(c)
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[_rng.randi() % pool.size()]


func nearest_of(start: Vector2i, cells: Array) -> Vector2i:
	var r := bfs(start, true)
	var dist: Dictionary = r["dist"]
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for c in cells:
		if dist.has(c) and int(dist[c]) < best_d:
			best_d = int(dist[c])
			best = c
	return best


func nearest_treasure_within(start: Vector2i, max_d: int) -> Vector2i:
	var r := bfs(start, true)
	var dist: Dictionary = r["dist"]
	var best := Vector2i(-1, -1)
	var best_d := max_d + 1
	for k in treasures.keys():
		if dist.has(k) and int(dist[k]) < best_d:
			best_d = int(dist[k])
			best = k
	return best


func nearest_alien_cell(start: Vector2i, except: Alien) -> Vector2i:
	var cells: Array = []
	for al in aliens:
		if al != except and al.kind == Alien.GUARD and (al.mode == "idle" or al.mode == "enthralled"):
			cells.append(al.cell)
	return nearest_of(start, cells)


func pick_respawn(a: Alien) -> Vector2i:
	var min_d := 4.0 if a.kind == Alien.GUARD else 8.0
	var pool: Array[Vector2i] = []
	for c in safe_cells:
		if a.kind == Alien.GUARD and a.leash >= 0.0 and Vector2(c - a.anchor).length() > a.leash:
			continue
		if Vector2(c - player.cell).length() < min_d:
			continue
		if tide_rows > 0 and c.y >= rows - tide_rows:
			continue
		pool.append(c)
	if pool.is_empty():
		pool = safe_cells
	if pool.is_empty():
		return a.home
	return pool[_rng.randi() % pool.size()]


# ---- rules --------------------------------------------------------------

## Line of sight within a range, blocked by terrain (stone, diggable floor, closed doors).
func can_see(a: Vector2i, b: Vector2i, rng: float) -> bool:
	if Vector2(a - b).length() > rng:
		return false
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in range(1, steps):
		var c := Vector2i(roundi(lerpf(a.x, b.x, float(i) / steps)), roundi(lerpf(a.y, b.y, float(i) / steps)))
		var t: int = tile_at(c)
		if t == Defs.DIG or t == Defs.SOLID or Defs.is_ramp(t) or (t == Defs.DOOR and not doors_open):
			return false
	return true


func player_targetable() -> bool:
	return state == Defs.S_PLAY and not player.is_hiding


func dig(c: Vector2i) -> void:
	holes[c] = {"age": 0.0, "life": Defs.HOLE_LIFE}


func drop_treasure(at: Vector2i, kind: String) -> void:
	var tries: Array[Vector2i] = [
		at, at + Vector2i.UP, at + Vector2i.LEFT, at + Vector2i.RIGHT,
		at + Vector2i(-2, 0), at + Vector2i(2, 0), at + Vector2i(0, -2),
	]
	for c in tries:
		if not in_bounds(c) or treasures.has(c):
			continue
		var t := tile_at(c)
		if t == Defs.DIG or t == Defs.SOLID or t == Defs.DOOR or is_open_hole(c):
			continue
		treasures[c] = kind
		return
	# Nowhere to put it: it stays with whoever dropped it being unlucky; keep it safe.
	treasures[at] = kind


func on_actor_arrive(a: Actor) -> void:
	var c := a.cell
	if a.is_player:
		if treasures.has(c):
			_collect(c)
		if c == rv_cell and exit_open and state == Defs.S_PLAY:
			_win()


func _collect(c: Vector2i) -> void:
	var kind: String = treasures[c]
	treasures.erase(c)
	_ring_shrines(c)
	if kind == "special":
		special_got += 1
		points += Defs.POINTS_SPECIAL
		Sfx.play("relic")
		if special_got >= special_total:
			_open_exit()
	else:
		common_got += 1
		points += Defs.POINTS_COMMON
		Sfx.play("collect", -3.0, 1.0 + 0.03 * mini(common_got, 8))


func _open_exit() -> void:
	if exit_open:
		return
	exit_open = true
	if special_total > 0:
		Sfx.play("live")
	if special_total > 0:
		hud.toast("Target secured. Beam-up point is live.", 3.0)


# ---- helping trapped aliens ---------------------------------------------

## The cell directly above the nearest trapped alien that nobody is helping,
## or (-1, -1). Workers go and stand there to pull it out.
## True if another alien is standing on, or stepping onto, the cell above a
## trapped alien (it must not climb out and drop them into the hole).
func head_occupied(al: Alien) -> bool:
	var up := al.cell + Vector2i.UP
	for o in aliens:
		if o == al or o.mode == "phase_out" or o.mode == "phase_in":
			continue
		if o.cell == up or o.moving_into() == up:
			return true
	return false


## True when the player is further than "close" from a cell.
func player_far_from(c: Vector2i) -> bool:
	return Vector2(c - player.cell).length() > Defs.CLOSE


func help_target(w: Alien) -> Vector2i:
	var r := bfs(w.cell, true)
	var dist: Dictionary = r["dist"]
	var best := Vector2i(-1, -1)
	var best_d := Defs.HELPER_RANGE + 1
	for al in aliens:
		if al == w or al.kind != Alien.GUARD or al.mode != "trapped" or al.help_seen or alien_above(al) != null:
			continue
		if not player_far_from(al.cell):
			continue
		var above: Vector2i = al.cell + Vector2i.UP
		if not dist.has(above) or int(dist[above]) >= best_d:
			continue
		# Only worth going if we can arrive before it would climb out alone.
		if float(dist[above]) * Defs.ALIEN_RUN_G + 0.3 > Defs.ESCAPE_T - al.trap_t:
			continue
		var claimed := false
		for o in aliens:
			if o != w and o.kind == Alien.GUARD and o.help_goal == above:
				claimed = true
		if claimed:
			continue
		best = above
		best_d = int(dist[above])
	return best


# ---- world 6: chains ----------------------------------------------------

## Find a one-tile ledge the climber could get over if another alien braced at its
## foot. Returns {"b": brace cell, "a": climber waiting cell, "helper": Alien} or {}.
func plan_boost(climber: Alien, goal: Vector2i, center: Vector2i, radius: float) -> Dictionary:
	var r := bfs(climber.cell, true, center, radius)
	var parent0: Dictionary = r["parent"]
	if parent0.has(goal):
		return {}                          # no help needed
	var dist: Dictionary = r["dist"]
	var cands: Array = []
	for k in dist.keys():
		var b: Vector2i = k
		if not is_floor(b + Vector2i.DOWN) or braced_cells.has(b):
			continue
		for d in [-1, 1]:
			var s := b + Vector2i(d, 0)
			var st := tile_at(s)
			if st != Defs.DIG and st != Defs.SOLID:
				continue
			if not (passable(b + Vector2i.UP, true) and passable(s + Vector2i.UP, true)):
				continue
			var a := b - Vector2i(d, 0)
			if dist.has(a):
				cands.append([int(dist[a]), b, a])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var tested := 0
	for cd in cands:
		if tested >= 6:
			break
		tested += 1
		var bb: Vector2i = cd[1]
		braced_cells[bb] = true
		var r2 := bfs(climber.cell, true, center, radius)
		braced_cells.erase(bb)
		var p2: Dictionary = r2["parent"]
		if not p2.has(goal):
			continue
		var helper := _find_helper(climber, bb)
		if helper != null:
			return {"b": bb, "a": cd[2], "helper": helper}
	return {}


func _find_helper(climber: Alien, b: Vector2i) -> Alien:
	var best: Alien = null
	var best_d := 15
	for al in aliens:
		if al == climber or al.kind != Alien.GUARD or al.mode != "idle" or al.crying or al.brace_cell.x >= 0:
			continue
		var r := bfs(al.cell, true)
		var dist: Dictionary = r["dist"]
		if dist.has(b) and int(dist[b]) < best_d:
			best_d = int(dist[b])
			best = al
	return best


# ---- world 4: tides -----------------------------------------------------

## 0 low, 1 rising (warning), 2 high (flooding).
func tide_phase() -> int:
	if tide_rows <= 0:
		return 0
	var t := fmod(time, tide_period)
	var high_start := tide_period - tide_high
	if t >= high_start:
		return 2
	if t >= high_start - 2.0:
		return 1
	return 0


func tide_row() -> int:
	return rows - tide_rows


func tide_text() -> String:
	if tide_rows <= 0:
		return ""
	var t := fmod(time, tide_period)
	var high_start := tide_period - tide_high
	var ph := tide_phase()
	if ph == 2:
		return "TIDE HIGH  %ds" % ceili(tide_period - t)
	if ph == 1:
		return "Tide rising!"
	return "Tide low  high in %ds" % ceili(high_start - t)


func _update_tide() -> void:
	if tide_rows > 0:
		var ph := tide_phase()
		if ph != _last_tide_phase:
			if ph == 1:
				Sfx.play("tide_warn")
			elif ph == 2:
				Sfx.play("tide_rise")
			_last_tide_phase = ph
	if tide_rows <= 0 or tide_phase() != 2:
		return
	var line := tide_row()
	for al in aliens:
		if al.mode == "phase_out" or al.mode == "phase_in":
			continue
		if al.cell.y >= line or al.moving_into().y >= line:
			al.phase_out()                   # swept out, respawns on dry ground
	if player.cell.y >= line or player.moving_into().y >= line:
		caught()


# ---- world 5: guard weapons --------------------------------------------

func fire(g: Alien, wtype: String) -> void:
	var dir := float(g.facing)
	_sfx_near("net" if wtype == "net" else "sling", g.cell)
	projectiles.append({"pos": g.position + Vector2(dir * 30.0, -34.0), "dir": dir, "kind": wtype})


func _update_projectiles(delta: float) -> void:
	var keep: Array = []
	for p in projectiles:
		var pos: Vector2 = p["pos"]
		var dir: float = p["dir"]
		pos.x += dir * 520.0 * delta
		p["pos"] = pos
		var c := Vector2i(int(floor(pos.x / T)), int(floor(pos.y / T)))
		if not in_bounds(c):
			continue
		var t := tile_at(c)
		if t == Defs.DIG or t == Defs.SOLID or (t == Defs.DOOR and not doors_open):
			continue
		if not player.is_hiding and absf(pos.x - player.position.x) < 26.0 \
				and absf(pos.y - (player.position.y - 30.0)) < 36.0:
			player.apply_hit(p["kind"], dir)
			continue
		keep.append(p)
	projectiles = keep


# ---- world 6: alarm shrines --------------------------------------------

func _ring_shrines(at: Vector2i) -> void:
	for sh in shrines:
		if Vector2(sh - at).length() > shrine_radius:
			continue
		if not shrine_rung.has(sh):
			Sfx.play("shrine", -4.0)
		shrine_rung[sh] = 6.0
		for al in aliens:
			if (al.mode == "idle" or al.mode == "enthralled") and not al.crying \
					and Vector2(al.cell - sh).length() <= shrine_radius * 1.6:
				al.alert(at, 6.0)


func _update_shrines(delta: float) -> void:
	for k in shrine_rung.keys():
		shrine_rung[k] = float(shrine_rung[k]) - delta
		if float(shrine_rung[k]) <= 0.0:
			shrine_rung.erase(k)


func try_enthrall(p: Player) -> bool:
	if charges <= 0:
		return false
	var best: Alien = null
	for i in range(1, 6):
		var c := p.cell + Vector2i(p.facing * i, 0)
		if not in_bounds(c):
			break
		var t := tile_at(c)
		if t == Defs.DIG or t == Defs.SOLID or (t == Defs.DOOR and not doors_open):
			break
		for al in aliens:
			if al.cell == c and al.can_enthrall():
				best = al
				break
		if best != null:
			break
	if best == null:
		return false
	charges -= 1
	Sfx.play("enthrall")
	best.enthrall(Defs.ENTHRALL_SECS)
	ray_fx = {
		"from": p.position + Vector2(0, -34),
		"to": best.position + Vector2(0, -34),
		"t": 0.25,
	}
	return true


func caught_progress() -> float:
	return clampf(_end_t / CAUGHT_DUR, 0.0, 1.0)


func caught() -> void:
	if state != Defs.S_PLAY:
		return
	state = Defs.S_CAUGHT
	_end_t = 0.0
	hud.toast("Asset retrieved. Redeploying.", 2.0)
	Sfx.play("caught")
	var id: String = Game.level_id(world, index)
	Game.fails[id] = int(Game.fails.get(id, 0)) + 1


## Victory jingle stays bright; the music ducks out as the aliens fall crying.
func _win_audio() -> void:
	if state != Defs.S_WON:
		return
	Sfx.play("jingle", -2.0)
	Sfx.duck(true, 0.8)
	for n in mini(_criers, 4):
		get_tree().create_timer(0.25 + 0.35 * n).timeout.connect(func() -> void:
			Sfx.play("cry", -6.0, randf_range(0.85, 1.2)))


var _criers := 0


## Who cries changes every time: a random share of the aliens weep (kneeling, or
## face in hands), one of the others walks over to comfort a crier on its row, and
## a different piece is missing from the shrine each time.
func _start_crying_beat() -> void:
	var live: Array[Alien] = []
	for a in aliens:
		if a.mode == "idle" or a.mode == "enthralled" or a.mode == "shoved":
			live.append(a)
	live.shuffle()
	var n_cry := 0
	if not live.is_empty():
		n_cry = clampi(int(round(live.size() * randf_range(0.5, 1.0))), 1, live.size())
	_criers = n_cry
	var criers: Array[Alien] = []
	var others: Array[Alien] = []
	for i in live.size():
		if i < n_cry:
			live[i].cry(randi() % 2)
			criers.append(live[i])
		else:
			others.append(live[i])
	# One alien comforts another: prefer a non-crier, else one of the criers switches.
	var pool: Array[Alien] = others if not others.is_empty() else criers
	var done := false
	for helper in pool:
		for c in criers:
			if c == helper or c.cell.y != helper.cell.y:
				continue
			var d := absi(c.cell.x - helper.cell.x)
			if d < 1 or d > 5 or not _clear_row(helper.cell, c.cell):
				continue
			helper.crying = false
			helper.comfort(c)
			done = true
			break
		if done:
			break
	hud.show_shrine()


func _clear_row(a: Vector2i, b: Vector2i) -> bool:
	var step := signi(b.x - a.x)
	var x := a.x
	while x != b.x:
		x += step
		var c := Vector2i(x, a.y)
		if not passable(c, true) or not is_floor(c + Vector2i.DOWN):
			return false
	return true


func _sfx_near(name: String, c: Vector2i) -> void:
	Sfx.play_near(name, Vector2(c - player.cell).length())


func _win() -> void:
	if state != Defs.S_PLAY:
		return
	state = Defs.S_WON
	_end_t = 0.0
	_win_y = player.position.y
	Sfx.play("beam")
	get_tree().create_timer(1.0).timeout.connect(_win_audio)
	_start_crying_beat()
	hud.toast(Game.ship_line(), 2.4)


func restart() -> void:
	get_tree().reload_current_scene.call_deferred()


func toggle_pause() -> void:
	if state != Defs.S_PLAY and not paused:
		return                       # only pause while playing
	paused = not paused
	Sfx.set_paused(paused)
	hud.show_pause(paused)


func _notification(what: int) -> void:
	# Losing focus (phone call, app switch, alt-tab) pauses instead of letting guards catch you.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == Defs.S_PLAY and not paused:
		toggle_pause()


func toggle_zoom() -> void:
	zoom_out = not zoom_out


func edge_counts() -> Vector2i:
	var vp := get_viewport_rect().size
	var half_h := vp.y / (2.0 * cam.zoom.y)
	var top := cam.position.y - half_h
	var bot := cam.position.y + half_h
	var up := 0
	var down := 0
	for k in treasures.keys():
		if treasures[k] != "special":
			continue
		var cc: Vector2i = k
		var py := float(cc.y * T)
		if py + T < top:
			up += 1
		elif py > bot:
			down += 1
	return Vector2i(up, down)


# ---- per-frame ----------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if state != Defs.S_INTRO:
		return
	var press: bool = (e is InputEventScreenTouch and e.pressed) \
		or (e is InputEventMouseButton and e.pressed) \
		or (e is InputEventKey and e.pressed)
	if press:
		_intro_t = INTRO_DUR


func _process(delta: float) -> void:
	if data == null:
		return
	delta = minf(delta, 0.05)
	if Input.is_action_just_pressed("zoom_toggle"):
		toggle_zoom()
	if Input.is_action_just_pressed("restart"):
		restart()
		return
	if Input.is_action_just_pressed("back"):
		if state == Defs.S_PLAY or paused:
			toggle_pause()
		else:
			Game.go_menu()
		return
	if _bookend != null and state == Defs.S_INTRO:
		_update_camera(delta)
		hud.refresh()
		return                           # arrival shot is up: hold the level
	if paused:
		_update_camera(delta)
		hud.refresh()
		return
	if state == Defs.S_INTRO:
		_tick_intro(delta)
	elif state == Defs.S_PLAY:
		_tick_play(delta)
	elif state == Defs.S_CAUGHT:
		_end_t += delta
		player.position.y -= 160.0 * delta      # the ship pulls you up
		player.queue_redraw()
		if _end_t >= CAUGHT_DUR:
			restart()
	elif state == Defs.S_WON:
		_end_t += delta
		# Beamed up: glide into the ship, fading out.
		var k := clampf((_end_t - 0.35) / 1.6, 0.0, 1.0)
		player.position.y = _win_y - 520.0 * k * k
		player.position.x = lerpf(player.position.x, rv_cell.x * T + T * 0.5, 1.0 - exp(-12.0 * delta))
		player.modulate.a = 1.0 - k
		for a in aliens:
			a.tick(delta)
		player.queue_redraw()
		if _end_t >= WON_DUR:
			_finish()
	_update_camera(delta)
	hud.refresh()
	queue_redraw()
	overlay.queue_redraw()


var _bookend: Bookend


func _show_bookend(depart: bool, then := Callable()) -> void:
	_bookend = Bookend.new()
	add_child(_bookend)
	_bookend.setup(world, depart)
	_bookend.finished.connect(func() -> void:
		_bookend = null
		if then.is_valid():
			then.call())


## After repeated failures the ship offers the first step of the shortest chain.
func _hint_text() -> String:
	var id: String = Game.level_id(world, index)
	if int(Game.fails.get(id, 0)) < Game.HINT_AFTER:
		return ""
	if not FileAccess.file_exists("res://levels/hints.json"):
		return ""
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://levels/hints.json"))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has(id):
		return ""
	return "Hint: " + String(parsed[id])


func _tick_intro(delta: float) -> void:
	_intro_t += delta
	var k := clampf(_intro_t / INTRO_DUR, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	_focus_y = lerpf(0.0, player.position.y, e)
	player.queue_redraw()
	if _intro_t >= INTRO_DUR:
		state = Defs.S_PLAY
		var hint := _hint_text()
		if hint != "":
			hud.toast(hint, 6.0)
		else:
			hud.toast(Worlds.briefing(world, index), 5.0)      # the ship states the goal


func _tick_play(delta: float) -> void:
	time += delta
	braced_cells.clear()
	for al in aliens:
		if al.mode == "braced":
			braced_cells[al.cell] = true
	_update_holes(delta)
	_update_doors()
	player.tick(delta)
	if state != Defs.S_PLAY:
		return
	for a in aliens:
		a.tick(delta)
	_check_catch()
	_shove_workers()
	_check_enthrall_collisions()
	_update_tide()
	_update_projectiles(delta)
	_update_shrines(delta)
	if not ray_fx.is_empty():
		ray_fx["t"] = float(ray_fx["t"]) - delta
		if float(ray_fx["t"]) <= 0.0:
			ray_fx = {}


func _update_holes(delta: float) -> void:
	var done: Array[Vector2i] = []
	for k in holes.keys():
		var h: Dictionary = holes[k]
		h["age"] = float(h["age"]) + delta
		if float(h["age"]) >= float(h["life"]):
			done.append(k)
	for c in done:
		_refill(c)
	for f in flashes:
		f["t"] = float(f["t"]) + delta
	flashes = flashes.filter(func(f): return float(f["t"]) < 0.25)


func _refill(c: Vector2i) -> void:
	holes.erase(c)
	_sfx_near("refill", c)
	flashes.append({"cell": c, "t": 0.0})
	if treasures.has(c):
		var k: String = treasures[c]
		treasures.erase(c)
		drop_treasure(c + Vector2i.UP, k)
	for al in aliens:
		if al.mode != "phase_out" and (al.cell == c or al.moving_into() == c):
			al.phase_out()
	if player.cell == c or player.moving_into() == c:
		caught()


func _update_doors() -> void:
	var was_open := doors_open
	doors_open = false
	for al in aliens:
		if al.mode != "phase_out" and not al.moving and plates.has(al.cell):
			doors_open = true
			break
	if doors_open != was_open:
		Sfx.play("door")


## Workers are scenery: the player running past knocks them flat. No effect on play.
func _shove_workers() -> void:
	if not player.moving or player.anim != "run":
		return
	for al in aliens:
		if al.kind == Alien.WORKER and al.mode == "idle" and al.cell.y == player.cell.y \
				and absf(al.position.x - player.position.x) < 44.0:
			al.shove(1 if al.position.x >= player.position.x else -1)


func _check_catch() -> void:
	for al in aliens:
		if player.is_hiding and al.brain != Alien.TRACKER:
			continue                            # alcoves hide you from sight-based guards only
		if al.kind == Alien.GUARD and al.mode == "idle" and not al.crying \
				and al.position.distance_to(player.position) < 40.0:
			caught()
			return


func _check_enthrall_collisions() -> void:
	for a in aliens:
		if a.mode != "enthralled":
			continue
		for b in aliens:
			if b == a or not (b.mode == "idle" or b.mode == "enthralled"):
				continue
			if a.position.distance_to(b.position) < 44.0:
				a.phase_out()
				b.phase_out()
				break


func _finish() -> void:
	state = Defs.S_DONE
	var stars := 1
	if time <= data.par:
		stars = 2
	var three := false
	if common_total > 0:
		three = common_got >= common_total   # every common piece taken
	else:
		three = time <= data.par * 0.8       # no commons here: a faster par instead
	if stars >= 2 and three:
		stars = 3
	Game.record(world, index, stars)
	var nxt := Game.next_level(world, index)
	var world_end: bool = index == Game.main_count(world)        # the last main level, not a vault
	if world_end and not Game.skip_bookends:
		# Last level of the world: the departure shot comes first, then the result panel
		# (with the optional "learn more" link, never inside the crying beat).
		_show_bookend(true, func() -> void: hud.show_result(stars, nxt, true))
	else:
		hud.show_result(stars, nxt, world_end)


func _update_camera(delta: float) -> void:
	var vp := get_viewport_rect().size
	var lvl_h := float(rows * T)
	var fit := maxf(minf(1.0, vp.y / lvl_h), 0.2)
	var zt := fit if zoom_out else 1.0
	var z := lerpf(cam.zoom.x, zt, 1.0 - exp(-10.0 * delta))
	cam.zoom = Vector2(z, z)
	var half_h := vp.y / (2.0 * z)
	var focus := _focus_y
	if state != Defs.S_INTRO:
		focus = player.position.y - 40.0
	var y := focus
	if lvl_h <= half_h * 2.0 or zoom_out:
		y = lvl_h * 0.5
	else:
		y = clampf(focus, half_h, lvl_h - half_h)
	if state == Defs.S_INTRO:
		cam.position.y = y
	else:
		cam.position.y = lerpf(cam.position.y, y, 1.0 - exp(-8.0 * delta))
	cam.position.x = W * 0.5


# ---- drawing (placeholder art) -----------------------------------------

func _tex(tex_name: String) -> Texture2D:
	return Art.tile(world, tex_name)


func _draw() -> void:
	if data == null or cam == null:
		return
	var vp := get_viewport_rect().size
	var half := vp / (2.0 * cam.zoom.x)
	var tl := cam.position - half
	var br := cam.position + half
	var bg: Color = pal["bg"]
	draw_rect(Rect2(tl - Vector2(80, 80), (half * 2.0) + Vector2(160, 160)), bg.darkened(0.6))
	draw_rect(Rect2(0, 0, W, rows * T), bg)
	var y0 := maxi(0, int(floor(tl.y / T)))
	var y1 := mini(rows - 1, int(floor(br.y / T)))
	for n in nurseries:
		_draw_nursery(n)
	for al in aliens:
		if al.kind == Alien.GUARD and al.mode == "phase_out" and al.mode_t > 0.3:
			_draw_post_shimmer(al)
	for sh in shrines:
		_draw_shrine(sh)
	for y in range(y0, y1 + 1):
		for x in Defs.COLS:
			_draw_tile(Vector2i(x, y))
	for k in treasures.keys():
		var c: Vector2i = k
		if c.y >= y0 and c.y <= y1:
			_draw_treasure(c, treasures[k])
	for f in flashes:
		var fc: Vector2i = f["cell"]
		var a := 0.6 * (1.0 - float(f["t"]) / 0.25)
		draw_rect(Rect2(fc.x * T, fc.y * T, T, T), Color(1, 1, 1, a))
	if not ray_fx.is_empty():
		draw_line(ray_fx["from"], ray_fx["to"], Color(1.0, 0.4, 0.9, 0.9), 6.0)
		draw_line(ray_fx["from"], ray_fx["to"], Color(1.0, 0.9, 1.0, 0.9), 2.0)


func _draw_tile(c: Vector2i) -> void:
	var t: int = grid[c.y * Defs.COLS + c.x]
	if t == Defs.EMPTY:
		return
	var r := Rect2(c.x * T, c.y * T, T, T)
	if t == Defs.DIG:
		if holes.has(c):
			_draw_hole(c, r)
		else:
			_draw_dig(r)
	elif Defs.is_ramp(t):
		if holes.has(c):
			_draw_hole(c, r)
		else:
			_draw_ramp(r, t)
	elif t == Defs.SOLID:
		_draw_solid(r)
	elif t == Defs.LADDER:
		_draw_ladder(r, 1.0)
	elif t == Defs.BAR:
		var tx := _tex("tile_bar")
		if tx != null:
			draw_texture_rect(tx, r, false)
		else:
			var lc: Color = pal["ladder"]
			draw_line(r.position + Vector2(0, 12), r.position + Vector2(T, 12), lc, 6.0)
	elif t == Defs.DOOR:
		var tx := _tex("tile_door")
		if tx != null:
			draw_texture_rect(tx, r, false, Color(1, 1, 1, 1.0 if not doors_open else 0.3))
		elif doors_open:
			draw_rect(r.grow(-4), Color(0.55, 0.3, 0.7, 0.35), false, 3.0)
		else:
			draw_rect(r.grow(-4), Color(0.55, 0.3, 0.7))
			draw_rect(r.grow(-4), Color(0.2, 0.1, 0.3), false, 4.0)
	elif t == Defs.ALCOVE:
		var tx := _tex("tile_alcove")
		if tx != null:
			draw_texture_rect(tx, r, false)
		else:
			var ac: Color = pal["accent"]
			draw_rect(r.grow(-4), Color(0, 0, 0, 0.5))
			draw_rect(r.grow(-4), Color(ac, 0.8), false, 3.0)
	elif t == Defs.PLATE:
		var tx := _tex("tile_plate")
		if tx != null:
			draw_texture_rect(tx, r, false)
		else:
			var occupied := doors_open
			var pc: Color = pal["accent"]
			draw_rect(Rect2(r.position + Vector2(8, 54), Vector2(48, 10)), pc if occupied else pc.darkened(0.4))


## A faint shimmer at the post of a guard that is phased out, for the whole delay.
func _draw_post_shimmer(al: Alien) -> void:
	var p := Vector2(al.home.x * T + T * 0.5, (al.home.y + 1) * T)
	var k := clampf((al.mode_t - 0.3) / maxf(Defs.RESPAWN_DELAY - 0.3, 0.1), 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(time * 12.0)
	var col := Color(0.8, 0.95, 1.0, 0.15 + 0.35 * k)
	draw_arc(p + Vector2(0, -30), 18.0 + 8.0 * pulse, 0.0, TAU, 24, col, 2.0)
	draw_arc(p + Vector2(0, -30), 10.0 + 14.0 * (1.0 - k), 0.0, TAU, 24, Color(col, 0.5), 2.0)
	draw_rect(Rect2(p.x - 14, p.y - 58, 28, 58), Color(0.8, 0.95, 1.0, 0.08 + 0.12 * pulse))


func _draw_ramp(r: Rect2, t: int) -> void:
	var e := Defs.ramp_edges(t)
	var p := r.position
	var pts := PackedVector2Array([
		p + Vector2(0, T), p + Vector2(0, T - e.x * T),
		p + Vector2(T, T - e.y * T), p + Vector2(T, T)])
	draw_colored_polygon(pts, pal["dig"])
	var lc: Color = pal["dig_line"]
	draw_line(pts[1], pts[2], lc, 4.0)
	# a few brick lines parallel to the slope
	for k in [0.33, 0.66]:
		var off := Vector2(0, k * T)
		draw_line(pts[1] + off, pts[2] + off, lc, 2.0)


func _draw_dig(r: Rect2) -> void:
	var tx := _tex("tile_dig")
	if tx != null:
		draw_texture_rect(tx, r, false)
		return
	draw_rect(r, pal["dig"])
	var lc: Color = pal["dig_line"]
	var p := r.position
	draw_line(p + Vector2(0, 21), p + Vector2(T, 21), lc, 2.0)
	draw_line(p + Vector2(0, 42), p + Vector2(T, 42), lc, 2.0)
	draw_line(p + Vector2(20, 0), p + Vector2(20, 21), lc, 2.0)
	draw_line(p + Vector2(44, 21), p + Vector2(44, 42), lc, 2.0)
	draw_line(p + Vector2(20, 42), p + Vector2(20, T), lc, 2.0)


func _draw_solid(r: Rect2) -> void:
	var tx := _tex("tile_solid")
	if tx != null:
		draw_texture_rect(tx, r, false)
		return
	draw_rect(r, pal["solid"])
	draw_rect(r.grow(-3), pal["solid_edge"], false, 6.0)


func _draw_ladder(r: Rect2, a: float) -> void:
	var tx := _tex("tile_ladder")
	if tx != null:
		draw_texture_rect(tx, r, false, Color(1, 1, 1, a))
		return
	var lc: Color = pal["ladder"]
	lc.a = a
	var p := r.position
	draw_line(p + Vector2(14, 0), p + Vector2(14, T), lc, 6.0)
	draw_line(p + Vector2(50, 0), p + Vector2(50, T), lc, 6.0)
	for i in 4:
		var yy := 8.0 + i * 16.0
		draw_line(p + Vector2(14, yy), p + Vector2(50, yy), lc, 5.0)


func _draw_hole(c: Vector2i, r: Rect2) -> void:
	var h: Dictionary = holes[c]
	var age: float = h["age"]
	var life: float = h["life"]
	var tx := _tex("hole_%d" % (1 if age < Defs.DIG_TIME else (3 if life - age < Defs.HOLE_SHRINK else 2)))
	if tx != null:
		draw_texture_rect(tx, r, false)
		return
	if age < Defs.DIG_TIME:
		_draw_dig(r)
		draw_rect(r.grow(-8), Color(0, 0, 0, 0.35 * age / Defs.DIG_TIME))
		return
	var bg: Color = pal["bg"]
	draw_rect(r, bg.darkened(0.55))
	var remaining := life - age
	if remaining < Defs.HOLE_SHRINK:
		var p := 1.0 - remaining / Defs.HOLE_SHRINK
		var hh := r.size.y * p
		draw_rect(Rect2(r.position.x, r.position.y + r.size.y - hh, r.size.x, hh), pal["dig"])


func _draw_treasure(c: Vector2i, kind: String) -> void:
	var ctr := Vector2(c.x * T + 32, c.y * T + 40 + sin(time * 3.0 + c.x) * 3.0)
	var tx := _tex("relic" if kind == "special" else "treasure")
	if tx != null:
		draw_texture_rect(tx, Rect2(ctr - Vector2(32, 40), Vector2(T, T)), false)
		return
	if kind == "special":
		# The target: larger, haloed star.
		var pulse := 0.5 + 0.5 * sin(time * 4.0)
		draw_circle(ctr, 34.0 + 4.0 * pulse, Color(pal["relic"], 0.16 + 0.08 * pulse))
		var pts := PackedVector2Array()
		for i in 10:
			var ang := -PI * 0.5 + i * PI / 5.0
			var rad := 26.0 if i % 2 == 0 else 12.0
			pts.append(ctr + Vector2(cos(ang), sin(ang)) * rad)
		draw_colored_polygon(pts, pal["relic"])
		pts.append(pts[0])
		draw_polyline(pts, Color(0, 0, 0, 0.45), 2.0)
	else:
		var d := PackedVector2Array([
			ctr + Vector2(0, -12), ctr + Vector2(9, 0),
			ctr + Vector2(0, 12), ctr + Vector2(-9, 0),
		])
		draw_colored_polygon(d, pal["treasure"])
		d.append(d[0])
		draw_polyline(d, Color(0, 0, 0, 0.45), 2.0)


func _draw_nursery(n: Vector2i) -> void:
	var ac: Color = pal["accent"]
	var base := Vector2(n.x * T, n.y * T)
	var tx := _tex("nursery")
	if tx != null:
		draw_texture_rect(tx, Rect2(base, Vector2(T, T)), false)
	else:
		for i in 3:
			var cx := 14.0 + i * 18.0
			draw_circle(base + Vector2(cx, 44), 6, Color(ac, 0.45))
			draw_rect(Rect2(base + Vector2(cx - 5, 50), Vector2(10, 14)), Color(ac, 0.45))
	if Game.show_leash:
		var ctr := base + Vector2(T * 0.5, T * 0.5)
		draw_circle(ctr, Defs.LEASH * T, Color(1.0, 0.3, 0.3, 0.05))
		draw_arc(ctr, Defs.LEASH * T, 0.0, TAU, 64, Color(1.0, 0.3, 0.3, 0.25), 2.0)


func _draw_shrine(c: Vector2i) -> void:
	var rung := shrine_rung.has(c)
	var tx := _tex("shrine_rung" if rung else "shrine_unrung")
	var base := Vector2(c.x * T, c.y * T)
	if tx != null:
		draw_texture_rect(tx, Rect2(base, Vector2(T, T)), false)
		return
	var col: Color = pal["accent"]
	var ctr := base + Vector2(32, 34)
	draw_rect(Rect2(base + Vector2(26, 44), Vector2(12, 20)), col.darkened(0.3))      # post
	draw_colored_polygon(PackedVector2Array([ctr + Vector2(-16, 12), ctr + Vector2(0, -20), ctr + Vector2(16, 12)]), col)  # bell
	if rung:
		var pulse := 0.5 + 0.5 * sin(time * 14.0)
		var glow := Color(1.0, 0.37, 0.36, 0.35 + 0.35 * pulse)
		draw_circle(ctr, 30.0 + 6.0 * pulse, glow)
		draw_arc(ctr, 40.0, 0.0, TAU, 32, Color(1.0, 0.37, 0.36, 0.8), 3.0)


## Drawn above the actors: water and shots.
func _draw_rendezvous(ci: CanvasItem) -> void:
	if rv_cell.x < 0:
		return
	var live := exit_open
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	var bx := rv_cell.x * T
	var by := (rv_cell.y + 1) * T          # pad sits on the floor below the cell
	var top := by - 14.0 * T
	if live:
		var w := T * (0.8 + 0.12 * pulse)
		ci.draw_rect(Rect2(bx + T * 0.5 - w * 0.5, top, w, by - top), Color(0.7, 0.95, 1.0, 0.26 + 0.1 * pulse))
		ci.draw_rect(Rect2(bx + T * 0.5 - w * 0.25, top, w * 0.5, by - top), Color(0.9, 1.0, 1.0, 0.22))
	else:
		ci.draw_line(Vector2(bx + T * 0.5, by - T * 2.0), Vector2(bx + T * 0.5, by), Color(0.7, 0.9, 1.0, 0.18), 3.0)
	var pad := Color(0.55, 0.9, 1.0, 0.95 if live else 0.35)
	ci.draw_rect(Rect2(bx + 6, by - 8, T - 12, 8), pad)
	ci.draw_arc(Vector2(bx + T * 0.5, by - 8), T * 0.38, PI, TAU, 24, pad, 3.0)


func draw_overlay(ci: CanvasItem) -> void:
	_draw_rendezvous(ci)
	if tide_rows > 0:
		var y0 := float(tide_row() * T)
		var h := float(tide_rows * T)
		var ph := tide_phase()
		var water := Color(0.1, 0.45, 0.85)
		if ph == 2:
			ci.draw_rect(Rect2(0, y0, W, h), Color(water, 0.55))
		elif ph == 1:
			ci.draw_rect(Rect2(0, y0, W, h), Color(water, 0.12 + 0.1 * sin(time * 12.0)))
		var pts := PackedVector2Array()
		for x in range(0, W + 16, 16):
			var amp := 5.0 if ph == 2 else 2.0
			pts.append(Vector2(x, y0 + sin(time * 3.0 + x * 0.05) * amp))
		ci.draw_polyline(pts, Color(water.lightened(0.4), 0.9 if ph > 0 else 0.35), 3.0)
	for p in projectiles:
		var pos: Vector2 = p["pos"]
		if p["kind"] == "net":
			ci.draw_circle(pos, 11.0, Color(0.85, 0.85, 0.8, 0.8))
			ci.draw_line(pos + Vector2(-9, -9), pos + Vector2(9, 9), Color(0.3, 0.3, 0.3), 2.0)
			ci.draw_line(pos + Vector2(-9, 9), pos + Vector2(9, -9), Color(0.3, 0.3, 0.3), 2.0)
		else:
			ci.draw_circle(pos, 7.0, Color(0.55, 0.4, 0.25))
