class_name Alien
extends Actor
## One species, two roles.
##  WORKER: scenery. Wanders near home; shoved over if the player runs by. No effect on play.
##  GUARD:  stays near a nursery (leash) and, if the player is inside the
##          leash, chases. Touching the player means the ship pulls you out.
## Nobody dies: a refilled hole or a collision "phases out" an alien and it
## respawns elsewhere.

const WORKER := 0
const GUARD := 1

# Guard types (level file letter, uppercase = falls into holes, lowercase = wary):
#  WARDEN    G/g  tied to a nursery by a leash: hunts inside it, wanders back outside it
#  SENTRY    K/k  a stationary warden: stands at its post, short leash
#  HUNTER    T/t  chases by shortest path, always knows where you are (alcoves do not hide you)
#  PATROLLER Q/q  shuttles along its corridor; chases only on sight (6 tiles), then returns
# The old names stay as constants.
const PATROL := 0
const SENTRY := 1
const TRACKER := 2
const PATROLLER := 3
const WARDEN := 0
const HUNTER := 2
const SIGHT := 6.0






const PHASE_OUT_T := 0.7
const PHASE_IN_T := 0.6

var kind := WORKER
var brain := PATROL
var wary := false              # path finding avoids open holes
var home := Vector2i.ZERO
var anchor := Vector2i.ZERO    # guards: nearest nursery
var leash := Defs.LEASH
var cry_style := 0
var comfort_partner: Alien = null
var comforting := false
var carry := ""                # "", "special" or "common"
var mode := "idle"             # idle, enthralled, trapped, phase_out, phase_in
var mode_t := 0.0
var trap_t := 0.0
var enthrall_t := 0.0
var chasing := false
var help_seen := false               # trapped: someone is standing over us
var help_cd := 0.0                   # worker: do not pick a new rescue before this time
var help_goal := Vector2i(-1, -1)    # worker: cell above a trapped alien we are going to help
var brace_cell := Vector2i(-1, -1)   # helper: walking to this cell to become a step
var brace_t := 0.0
var wait_a := Vector2i.ZERO          # climber: where to wait for a helper
var wait_until := 0.0
var chain_cd := 0.0
var patrol_dir := 1
var lost_t := 0.0
var shove_t := 0.0
var shove_dir := 1
var aiming := false            # winding up a net or sling shot
var weapon_cd := 0.0
var alert_t := 0.0             # an alarm shrine drew us toward alert_cell
var alert_cell := Vector2i.ZERO
var wander_goal := Vector2i(-1, -1)
var wander_until := 0.0
var cloth := Color.WHITE
var _t_anim := 0.0


func setup(lv, k: int, start: Vector2i, b := PATROL, is_wary := false) -> void:
	level = lv
	kind = k
	brain = b
	wary = is_wary or k == WORKER      # workers know to avoid holes
	home = start
	anchor = start
	if kind == GUARD:
		if brain == SENTRY:
			leash = 5.0                       # guards its post
		elif brain == TRACKER or brain == PATROLLER:
			leash = -1.0                      # no leash
		else:
			anchor = lv.nearest_nursery(start)
			leash = Defs.LEASH if not lv.nurseries.is_empty() else 5.0
	cloth = lv.pal["cloth"]
	place(start)


func can_enthrall() -> bool:
	return mode == "idle"                  # guards and workers (workers open plate doors)


## A worker is knocked flat by the player running past, then gets up. Scenery only.
func shove(dir: int) -> void:
	if kind != WORKER or mode != "idle" or crying:
		return
	mode = "shoved"
	shove_t = 1.3
	shove_dir = dir
	moving = false
	busy_t = 0.0
	level._sfx_near("hit", cell)


func enthrall(secs: float) -> void:
	mode = "enthralled"
	enthrall_t = secs
	chasing = false
	wander_goal = Vector2i(-1, -1)


func alert(at: Vector2i, secs: float) -> void:
	alert_cell = at
	alert_t = secs


## End-of-level beat. Style 0 kneels and weeps, style 1 hides its face in its hands.
func cry(style := 0) -> void:
	if mode == "shoved":
		mode = "idle"
	crying = true
	cry_style = style


## Walks to a crying alien on the same row and puts an arm around it.
func comfort(partner: Alien) -> void:
	comfort_partner = partner


func phase_out() -> void:
	if mode == "phase_out":
		return
	_drop_carry(cell + Vector2i.UP)
	aiming = false
	help_goal = Vector2i(-1, -1)
	brace_cell = Vector2i(-1, -1)
	wait_until = 0.0
	level._sfx_near("phase_out", cell)
	mode = "phase_out"
	mode_t = 0.0
	moving = false
	busy_t = 0.0
	chasing = false


func _respawn() -> void:
	# Guards return at their post (a puzzle variable); scenery workers appear anywhere safe.
	var c: Vector2i = home if kind == GUARD else level.pick_respawn(self)
	place(c)
	level._sfx_near("phase_in", cell)
	mode = "phase_in"
	mode_t = 0.0
	alpha = 0.0
	wander_goal = Vector2i(-1, -1)


func _drop_carry(at: Vector2i) -> void:
	if carry != "":
		level.drop_treasure(at, carry)
		carry = ""


func tick(delta: float) -> void:
	_t_anim += delta
	mode_t += delta
	weapon_cd = maxf(0.0, weapon_cd - delta)
	alert_t = maxf(0.0, alert_t - delta)
	if mode == "phase_out":
		alpha = clampf(1.0 - mode_t / PHASE_OUT_T, 0.0, 1.0)
		var wait: float = maxf(Defs.RESPAWN_DELAY, PHASE_OUT_T) if kind == GUARD else PHASE_OUT_T
		if mode_t >= wait:
			_respawn()
		queue_redraw()
		return
	if mode == "phase_in":
		alpha = clampf(mode_t / PHASE_IN_T, 0.0, 1.0)
		if mode_t >= PHASE_IN_T:
			mode = "idle"
			alpha = 1.0
		queue_redraw()
		return
	if mode == "shoved":
		shove_t -= delta
		if shove_t <= 0.0:
			mode = "idle"
		queue_redraw()
		return
	if mode == "braced":
		brace_t -= delta
		if level.alien_above(self) != null:
			brace_t = minf(brace_t, 1.0)       # someone is climbing over: hold, then release
		if brace_t <= 0.0:
			mode = "idle"
		queue_redraw()
		return
	if mode == "trapped":
		_tick_trapped(delta)
		queue_redraw()
		return
	if mode == "enthralled":
		enthrall_t -= delta
		if enthrall_t <= 0.0:
			mode = "idle"
			wander_goal = Vector2i(-1, -1)
	super.tick(delta)
	queue_redraw()


func _tick_trapped(delta: float) -> void:
	trap_t += delta
	var helper = level.alien_above(self)
	if helper != null:
		if not help_seen:
			level._sfx_near("help", cell)
		help_seen = true
		if trap_t >= 0.15:
			helper.make_room()          # step aside so we do not drop into the hole when it climbs out
	var need := Defs.HELP_T if help_seen else Defs.ESCAPE_T
	if trap_t >= need:
		# Wait while someone is on (or stepping onto) our head, but not forever.
		if level.head_occupied(self) and trap_t < need + 1.5:
			return
		var up := cell + Vector2i.UP
		var ok: bool = level.passable(up, true)
		if ok:
			mode = "idle"
			start_move(Vector2i.UP, 0.35, "climb")


## Helper stands above a trapped alien: move to a safe neighbouring cell
## (solid floor below, not over another open hole).
func make_room() -> void:
	if mode != "idle" or moving:
		return
	help_goal = Vector2i(-1, -1)
	help_cd = level.time + 2.0
	for dx in [-facing, facing]:
		var n := cell + Vector2i(dx, 0)
		var ok: bool = level.passable(n, true) and level.is_floor(n + Vector2i.DOWN) \
				and level.trapped_alien_at(n, self) == null
		if ok:
			facing = dx
			start_move(Vector2i(dx, 0), Defs.ALIEN_RUN_G, "run")
			return


func on_arrive() -> void:
	level.on_actor_arrive(self)
	var in_hole: bool = level.is_open_hole(cell)
	var floor_below: bool = level.is_floor(cell + Vector2i.DOWN)
	if in_hole and floor_below:
		mode = "trapped"
		mode_t = 0.0
		trap_t = 0.0
		help_seen = false
		anim = "trapped"
		level._sfx_near("trapped", cell)
		_drop_carry(cell + Vector2i.UP)


# ---- AI -----------------------------------------------------------------

func think() -> void:
	if comfort_partner != null:
		_think_comfort()
		return
	if crying or comforting:
		return
	if brace_cell.x >= 0:
		_go_brace()
		return
	if mode == "enthralled":
		_think_enthralled()
	elif kind == GUARD:
		_think_guard()
	else:
		_think_worker()


func _think_comfort() -> void:
	var p := comfort_partner
	if p == null or p.cell.y != cell.y:
		comfort_partner = null
		return
	var dx := p.cell.x - cell.x
	if absi(dx) <= 1:
		comforting = true
		comfort_partner = null
		if dx != 0:
			facing = signi(dx)
		return
	var step := signi(dx)
	var n := cell + Vector2i(step, 0)
	if level.passable(n, true) and level.is_floor(n + Vector2i.DOWN):
		facing = step
		start_move(Vector2i(step, 0), 0.2, "run")
	else:
		comfort_partner = null


func _think_patroller() -> void:
	var pc: Vector2i = level.player.cell
	var sees: bool = level.player_targetable() and level.can_see(cell, pc, SIGHT)
	if sees:
		if not chasing:
			chasing = true
			busy_t = Defs.HESITATE
			return
		lost_t = 1.5
	elif chasing:
		lost_t -= 0.2
		if lost_t <= 0.0:
			chasing = false                    # lost you: back to the route
	if chasing and level.player_targetable() and _pursue(pc, Vector2i.ZERO, -1.0):
		return
	if cell.y != home.y:
		if _step_toward(home, Vector2i.ZERO, -1.0):
			return
	var n := cell + Vector2i(patrol_dir, 0)
	var ok: bool = level.passable(n, true) and (level.is_floor(n + Vector2i.DOWN) or level.tile_at(n) == Defs.LADDER or level.tile_at(n) == Defs.BAR) \
			and level.trapped_alien_at(n, self) == null and not level.is_open_hole(n + Vector2i.DOWN) and not level.is_open_hole(n)
	if ok:
		facing = patrol_dir
		start_move(Vector2i(patrol_dir, 0), Defs.ALIEN_RUN_G, "run")
	else:
		patrol_dir = -patrol_dir
		busy_t = 0.25


func _think_guard() -> void:
	if brain == PATROLLER:
		_think_patroller()
		return
	var targetable: bool = level.player_targetable() or (brain == TRACKER and level.state == Defs.S_PLAY)
	var pc: Vector2i = level.player.cell
	var inside := leash < 0.0 or Vector2(pc - anchor).length() <= leash
	if targetable and inside:
		if not chasing:
			chasing = true
			busy_t = Defs.HESITATE        # hesitate before giving chase
			return
		if level.weapons and weapon_cd <= 0.0 and _try_aim(pc):
			return
		if _pursue(pc, anchor, leash):
			return
	else:
		chasing = false
	# Help a trapped guard out when the player is not close.
	if help_goal.x >= 0:
		var tr = level.trapped_alien_at(help_goal + Vector2i.DOWN, self)
		if chasing or tr == null or tr.mode != "trapped" or not level.player_far_from(tr.cell):
			help_goal = Vector2i(-1, -1)
		elif cell == help_goal:
			busy_t = 0.3
			return
		elif _step_toward(help_goal, Vector2i.ZERO, -1.0):
			return
		else:
			help_goal = Vector2i(-1, -1)
	elif not chasing and alert_t <= 0.0 and level.time >= help_cd:
		var g: Vector2i = level.help_target(self)
		if g.x >= 0:
			help_goal = g
			return
	if alert_t > 0.0 and cell != alert_cell and _pursue(alert_cell, Vector2i.ZERO, -1.0):
		return
	if brain == SENTRY:
		if cell != anchor and _step_toward(anchor, anchor, -1.0):
			return
		busy_t = 0.3                      # hold the post
		return
	if brain == TRACKER:
		_wander(home, -1.0)
		return
	_wander(anchor, leash)


## Defensive only: aims when you are in the guard zone, in line, 2-5 tiles away,
## with a clear shot. The wind-up is visible and the weapon never hurts.
func _try_aim(pc: Vector2i) -> bool:
	var d := pc.x - cell.x
	if pc.y != cell.y or absi(d) < 2 or absi(d) > 5:
		return false
	var step := signi(d)
	for i in range(1, absi(d)):
		var t: int = level.tile_at(cell + Vector2i(step * i, 0))
		if t == Defs.DIG or t == Defs.SOLID or Defs.is_ramp(t) or (t == Defs.DOOR and not level.doors_open):
			return false
	facing = step
	aiming = true
	busy_t = Defs.AIM_WINDUP
	anim = "aim"
	return true


func on_busy_done() -> void:
	if aiming:
		aiming = false
		weapon_cd = Defs.WEAPON_CD
		if mode == "idle" and not crying:
			level.fire(self, "sling" if brain == SENTRY else "net")


func _think_worker() -> void:
	_wander(home, 6.0)


func _think_enthralled() -> void:
	var goal := Vector2i(-1, -1)
	if not level.plates.is_empty():
		goal = level.nearest_of(cell, level.plates)
	else:
		goal = level.nearest_alien_cell(cell, self)
	if goal.x >= 0:
		if goal == cell:
			busy_t = 0.15                 # stand on the plate
			return
		if _step_toward(goal, Vector2i.ZERO, -1.0):
			return
	_wander(home, 4.0)                    # dazed


func _wander(center: Vector2i, radius: float) -> void:
	if radius >= 0.0 and Vector2(cell - center).length() > radius:
		if _step_toward(center, Vector2i.ZERO, -1.0):    # drifted out (alarm): head back
			return
	var lvl_time: float = level.time
	if wander_goal.x < 0 or cell == wander_goal or lvl_time > wander_until:
		wander_goal = level.random_reachable(cell, center, radius, wary)
		wander_until = lvl_time + 4.0
		if wander_goal.x < 0:
			busy_t = 0.5
			return
	if not _step_toward(wander_goal, center, radius):
		wander_goal = Vector2i(-1, -1)
		busy_t = 0.3


func _go_brace() -> void:
	if cell == brace_cell:
		mode = "braced"                  # become a step for someone else
		brace_t = 6.0
		brace_cell = Vector2i(-1, -1)
		return
	if not _step_toward(brace_cell, Vector2i.ZERO, -1.0):
		brace_cell = Vector2i(-1, -1)


## Walk toward goal. If a ledge is in the way and chains are on, ask another
## alien to brace so we can climb over it.
func _pursue(goal: Vector2i, center: Vector2i, radius: float) -> bool:
	if _step_toward(goal, center, radius):
		return true
	if not level.chains or goal == cell:
		return false
	if wait_until > level.time:
		if cell != wait_a:
			_step_toward(wait_a, Vector2i.ZERO, -1.0)
		else:
			busy_t = 0.2
		return true
	if level.time < chain_cd:
		return false
	chain_cd = level.time + 1.5
	var plan: Dictionary = level.plan_boost(self, goal, center, radius)
	if plan.is_empty():
		return false
	var helper: Alien = plan["helper"]
	helper.brace_cell = plan["b"]
	wait_a = plan["a"]
	wait_until = level.time + 8.0
	return true


func _step_toward(goal: Vector2i, center: Vector2i, radius: float) -> bool:
	var dir: Vector2i = level.next_step(cell, goal, true, center, radius, wary)
	if dir == Vector2i.ZERO:
		return false
	var tgt := cell + dir
	var blocker = level.trapped_alien_at(tgt, self)
	if blocker != null:
		return false
	if dir.x != 0:
		facing = dir.x
	if dir.y < 0 and dir.x != 0:
		wait_until = 0.0                  # climbing over a helper
	var dur := Defs.ALIEN_RUN_G if kind == GUARD else Defs.ALIEN_RUN_W
	var a := "run"
	if dir.x == 0 and dir.y != 0:
		dur = Defs.ALIEN_CLIMB
		a = "climb"
	elif level.tile_at(cell) == Defs.BAR:
		dur /= 0.6                        # a bar is 60% of running speed, for guards too
		a = "hang"
	start_move(dir, dur, a)
	return true


# ---- placeholder art ----------------------------------------------------

func _draw() -> void:
	if level == null:
		return
	if draw_sprite_if_any("alien_" + ("trapped" if mode == "trapped" else anim)):
		return
	var a := alpha
	if mode == "phase_out" or mode == "phase_in":
		a *= 0.6 + 0.4 * sin(_t_anim * 30.0)
	var body := cloth if kind == WORKER else cloth.darkened(0.45)
	body.a = a
	var skin := Color(0.55, 0.85, 0.75, a)
	var dark := Color(0.1, 0.1, 0.15, a)
	var yo := 0.0
	if crying:
		yo = 8.0
	elif comforting:
		yo = 4.0
	var bob := 0.0
	if moving and anim != "fall":
		bob = sin(_t_anim * 16.0) * 2.0
	if mode == "shoved":
		var up := clampf(shove_t / 0.4, 0.0, 1.0)         # gets back up over the last 0.4 s
		draw_set_transform(Vector2.ZERO, 1.45 * shove_dir * up, Vector2.ONE)
	elif mode == "trapped" or mode == "braced":
		draw_set_transform(Vector2(0, 0), 0.0, Vector2(1.0, 0.72 if mode == "trapped" else 0.85))
	draw_rect(Rect2(-14, -44 + yo + bob, 28, 34), body)
	draw_rect(Rect2(-12, -12 + yo, 9, 12), skin)
	draw_rect(Rect2(3, -12 + yo, 9, 12), skin)
	draw_circle(Vector2(0, -54 + yo + bob), 13, skin)
	var f := float(facing)
	draw_circle(Vector2(f * 5.0 - 4.0, -56 + yo + bob), 2.5, dark)
	draw_circle(Vector2(f * 5.0 + 4.0, -56 + yo + bob), 2.5, dark)
	if kind == GUARD:
		var hc := Color(0.9, 0.75, 0.3, a)               # patrol: gold
		if brain == SENTRY:
			hc = Color(0.45, 0.6, 0.85, a)               # sentry: blue
		elif brain == TRACKER:
			hc = Color(0.9, 0.3, 0.3, a)                 # hunter: red
		elif brain == PATROLLER:
			hc = Color(0.7, 0.45, 0.85, a)               # patroller: violet
		draw_rect(Rect2(-14, -68 + yo + bob, 28, 8), hc)
		if wary:
			draw_arc(Vector2(0, -54 + yo + bob), 17.0, 0.0, TAU, 20, Color(1, 1, 1, a * 0.9), 2.0)
	if aiming:
		var wc := Color(1.0, 0.9, 0.4, a) if brain == SENTRY else Color(0.85, 0.85, 0.8, a)
		draw_line(Vector2(f * 10.0, -36), Vector2(f * 36.0, -40), wc, 5.0)
		draw_circle(Vector2(f * 38.0, -40), 5.0 + 3.0 * sin(_t_anim * 20.0), wc)
	if crying:
		var drop := fmod(_t_anim * 24.0, 12.0)
		var blue := Color(0.4, 0.7, 1.0, a)
		draw_line(Vector2(-7, -52 + yo), Vector2(-7, -46 + yo + drop), blue, 3.0)
		draw_line(Vector2(7, -52 + yo), Vector2(7, -46 + yo + drop), blue, 3.0)
		if cry_style == 1:
			# Face in hands.
			draw_line(Vector2(-12, -38 + yo), Vector2(-6, -52 + yo), skin, 5.0)
			draw_line(Vector2(12, -38 + yo), Vector2(6, -52 + yo), skin, 5.0)
	if comforting:
		# An arm around the crying one's shoulders.
		draw_line(Vector2(f * 10.0, -38 + yo), Vector2(f * 38.0, -34 + yo), skin, 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if mode == "braced":
		draw_rect(Rect2(-18, -52, 36, 6), skin)       # cupped hands: a step up
	if carry != "":
		var gem := Color(0.95, 0.8, 0.3, a) if carry == "common" else Color(0.9, 0.4, 0.8, a)
		draw_circle(Vector2(0, -78 + yo), 6, gem)
