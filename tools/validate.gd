extends SceneTree
## Level validator. Run from the project folder:
##
##   godot --headless --path . --script res://tools/validate.gd
##   godot --headless --path . --script res://tools/validate.gd -- levels/w1_02.txt
##
## Exit code is 1 if any level has an ERROR. Warnings do not fail.
##
## Reachability is optimistic: the player may dig any diggable tile they can
## dig from a reachable cell, holes never refill, and alien-only doors count
## as open when the level has both a plate and an alien. So a pass means
## "not obviously broken", not "solved". Solve it by hand before shipping.

const LEGEND := ".#XH-$*PAGgKkTtQqNEDapR/\\1234"

var _errors := 0
var _warnings := 0


func _initialize() -> void:
	var paths: Array[String] = []
	for a in OS.get_cmdline_user_args():
		paths.append(a)
	if paths.is_empty():
		for w in range(1, 13):
			for l in range(1, 100):
				var lp := _level_path(w, l)
				if not FileAccess.file_exists(lp):
					break
				paths.append(lp)
	for p in paths:
		_check(p)
	print("")
	print("%d level(s), %d error(s), %d warning(s)" % [paths.size(), _errors, _warnings])
	quit(1 if _errors > 0 else 0)


func _level_path(w: int, l: int) -> String:
	return "res://levels/w%d_%02d.txt" % [w, l]


func _err(msg: String) -> void:
	_errors += 1
	print("  ERROR  ", msg)


func _warn(msg: String) -> void:
	_warnings += 1
	print("  warn   ", msg)


func _info(msg: String) -> void:
	print("  info   ", msg)


func _check(path: String) -> void:
	print(path)
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		_err("file missing or empty")
		return
	var ld := LevelData.load_file(path)
	if ld == null:
		_err("no grid found (needs a line with --- before the rows)")
		return
	var rows := ld.rows.size()
	if rows < 3:
		_warn("only %d rows" % rows)
	if ld.par <= 0.0:
		_err("par must be positive")

	# Parse
	var g: Array = []        # rows of char arrays, padded to 20
	var player := Vector2i(-1, -1)
	var n_player := 0
	var treasures: Array[Vector2i] = []
	var relics: Array[Vector2i] = []
	var exits: Array[Vector2i] = []
	var guards: Array[Vector2i] = []
	var patrols: Array[Vector2i] = []
	var workers: Array[Vector2i] = []
	var nurseries: Array[Vector2i] = []
	var plates: Array[Vector2i] = []
	var doors: Array[Vector2i] = []
	for y in rows:
		var line: String = ld.rows[y]
		if line.length() != Defs.COLS:
			_err("row %d is %d chars wide, expected %d" % [y, line.length(), Defs.COLS])
		var row: Array = []
		for x in Defs.COLS:
			var ch := line[x] if x < line.length() else "."
			if LEGEND.find(ch) < 0:
				_err("row %d col %d: unknown character '%s'" % [y, x, ch])
				ch = "."
			var c := Vector2i(x, y)
			if ch == "P":
				player = c
				n_player += 1
			elif ch == "*":
				treasures.append(c)          # specials: required
			elif ch == "$":
				relics.append(c)             # commons: points
			elif ch == "E":
				exits.append(c)
			elif ch in "GgKkTtQq":
				guards.append(c)
				if ch != "T" and ch != "t" and ch != "K" and ch != "k" and ch != "Q" and ch != "q":
					patrols.append(c)
			elif ch == "A":
				workers.append(c)
			elif ch == "N":
				nurseries.append(c)
			elif ch == "p":
				plates.append(c)
			elif ch == "D":
				doors.append(c)
			row.append(ch)
		g.append(row)

	if n_player != 1:
		_err("needs exactly one P, found %d" % n_player)
	if treasures.is_empty():
		_err("no special artifact (*): it is the required target, use one or two")
	elif treasures.size() > 2:
		_warn("%d special artifacts (*); one or two is the plan" % treasures.size())
	if relics.is_empty():
		_warn("no common artifacts ($): there are no points to collect and the 3rd star needs a faster par instead")
	if exits.is_empty():
		_err("no rendezvous point (E)")
	elif exits.size() > 1:
		_err("needs exactly one rendezvous point (E), found %d" % exits.size())
	if not doors.is_empty() and plates.is_empty():
		_warn("doors (D) but no pressure plate (p): they can never open")
	if doors.is_empty() and not plates.is_empty():
		_warn("plates (p) but no doors (D)")
	if not patrols.is_empty() and nurseries.is_empty():
		_warn("patrol guards (G/g) but no nursery (N): they patrol a 5-tile leash around their start")
	if not nurseries.is_empty() and patrols.is_empty():
		_info("nursery without a patrol guard (G/g)")
	if not doors.is_empty() and not plates.is_empty() and workers.is_empty() and guards.is_empty():
		_warn("doors and plates but no alien to stand on the plate")
	var shrine_count := 0
	for row in g:
		for ch in row:
			if ch == "R":
				shrine_count += 1
	if shrine_count > 0:
		_info("%d alarm shrine(s), radius %.0f" % [shrine_count, ld.shrine_radius])
		if workers.is_empty() and guards.is_empty():
			_warn("alarm shrines but no aliens to answer them")
	if ld.tide_rows > 0:
		var line := rows - ld.tide_rows
		_info("tide floods rows %d to %d; %.0fs cycle, %.0fs high" % [line, rows - 1, ld.tide_period, ld.tide_high])
		if ld.tide_rows >= rows - 3:
			_warn("tide floods nearly the whole level")
		if player.y >= line:
			_warn("player starts in the flood zone")
		var wet := 0
		for c in treasures + relics:
			if c.y >= line:
				wet += 1
		if wet > 0:
			_info("%d treasure(s) sit in the flood zone: check the low-tide window is long enough" % wet)
		if ld.tide_period - ld.tide_high - 2.0 < 6.0:
			_warn("low tide lasts under 6s")
	var any_alien := not workers.is_empty() or not guards.is_empty()
	var doors_ok := not plates.is_empty() and any_alien

	if player.x < 0 or exits.is_empty():
		return

	# Reachability, first without digging, then with the optimistic dig closure.
	var dug := {}
	var needs_dig := false
	var reach := _reach(g, rows, player, false, doors_ok, dug, false)
	var reach2 := _reach(g, rows, player, true, doors_ok, dug, false)
	if not _all_ok(exits[0], reach, reach2, treasures, relics):
		needs_dig = true
		dug = {}
		reach = _reach(g, rows, player, false, doors_ok, dug)
		reach2 = _reach(g, rows, player, true, doors_ok, dug)
	for c in treasures:
		if not reach.has(c):
			_err("special artifact at (%d,%d) is unreachable" % [c.x, c.y])
	for c in relics:
		if not reach.has(c):
			_err("common artifact at (%d,%d) is unreachable, so the 3rd star is impossible" % [c.x, c.y])
	if not reach2.has(exits[0]):
		_err("the rendezvous point (E) is unreachable even with all treasure collected")
	if needs_dig:
		_info("needs digging to finish (checked optimistically: holes never refill; confirm the route by hand)")
	else:
		_info("solvable without digging")
	# Starting cell sanity.
	if _tile(g, rows, player) == "#":
		_err("player starts inside a diggable tile")


## Cell kind with the same meaning as Level: out of range below is solid.
func _tile(g: Array, rows: int, c: Vector2i) -> String:
	if c.x < 0 or c.x >= Defs.COLS or c.y >= rows:
		return "X"
	if c.y < 0:
		return "."
	return g[c.y][c.x]


func _reach(g: Array, rows: int, start: Vector2i, exit_open: bool, doors_ok: bool, dug: Dictionary, allow_dig := true) -> Dictionary:
	var seen := {}
	var changed := allow_dig
	seen = _flood(g, rows, start, exit_open, doors_ok, dug)
	while changed:
		changed = false
		seen = _flood(g, rows, start, exit_open, doors_ok, dug)
		for k in seen.keys():
			var c: Vector2i = k
			if not _supported(g, rows, c, exit_open, dug):
				continue
			for d in [-1, 1]:
				var side := c + Vector2i(d, 0)
				var below := c + Vector2i(d, 1)
				var st := _t(g, rows, side, exit_open, doors_ok, dug)
				if st != "." and st != "a" and st != "p":
					continue
				var bt := _t(g, rows, below, exit_open, doors_ok, dug)
				if bt == "#":                # ramps are dug to trap guards, not for access
					dug[below] = true
					changed = true
	return seen


func _t(g: Array, rows: int, c: Vector2i, exit_open: bool, doors_ok: bool, dug: Dictionary) -> String:
	if dug.has(c):
		return "."
	var ch := _tile(g, rows, c)
	if ch in "$*PAGgKkTtNpRE":
		return "." if ch != "p" else "p"
	if ch == "D":
		return "." if doors_ok else "X"
	return ch


func _is_ramp(t: String) -> bool:
	return t.length() == 1 and "/\\1234".find(t) >= 0


func _ramp_edges(t: String) -> Vector2:
	match t:
		"/": return Vector2(0.0, 1.0)
		"\\": return Vector2(1.0, 0.0)
		"1": return Vector2(0.0, 0.5)
		"2": return Vector2(0.5, 1.0)
		"3": return Vector2(1.0, 0.5)
		"4": return Vector2(0.5, 0.0)
	return Vector2.ZERO


func _downhill(t: String) -> int:
	var e := _ramp_edges(t)
	return -1 if e.x < e.y else 1


func _edge_abs(g: Array, rows: int, c: Vector2i, side: int, exit_open: bool, doors_ok: bool, dug: Dictionary) -> float:
	var t := _t(g, rows, c, exit_open, doors_ok, dug)
	var h := 0.0
	if _is_ramp(t):
		var e := _ramp_edges(t)
		h = e.y if side > 0 else e.x
	return -float(c.y + 1) + h


## Mirror of Level.walk_delta: the move a horizontal step takes, following ramps.
func _walk(g: Array, rows: int, c: Vector2i, dx: int, exit_open: bool, doors_ok: bool, dug: Dictionary) -> Vector2i:
	for dy in [1, 0, -1]:
		var n := c + Vector2i(dx, dy)
		if not _in(rows, n) or not _passable(_t(g, rows, n, exit_open, doors_ok, dug)):
			continue
		if absf(_edge_abs(g, rows, c, dx, exit_open, doors_ok, dug) - _edge_abs(g, rows, n, -dx, exit_open, doors_ok, dug)) < 0.01:
			return Vector2i(dx, dy)
	return Vector2i.ZERO


func _passable(t: String) -> bool:
	return t != "#" and t != "X"


func _floor(g: Array, rows: int, c: Vector2i, exit_open: bool, dug: Dictionary) -> bool:
	if c.y >= rows:
		return true
	# Dug tiles still count as floor to stand on: holes are temporary.
	var t := _t(g, rows, c, exit_open, true, {})
	return t == "#" or t == "X" or t == "H"


func _supported(g: Array, rows: int, c: Vector2i, exit_open: bool, dug: Dictionary) -> bool:
	var t := _t(g, rows, c, exit_open, true, dug)
	if t == "H" or t == "-" or _is_ramp(t):
		return true
	return _floor(g, rows, c + Vector2i.DOWN, exit_open, dug)


func _flood(g: Array, rows: int, start: Vector2i, exit_open: bool, doors_ok: bool, dug: Dictionary) -> Dictionary:
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		var nexts: Array[Vector2i] = []
		var below := c + Vector2i.DOWN
		if not _supported(g, rows, c, exit_open, dug):
			if _in(rows, below) and _passable(_t(g, rows, below, exit_open, doors_ok, dug)):
				nexts.append(below)
		else:
			for d in [-1, 1]:
				var dd := _walk(g, rows, c, d, exit_open, doors_ok, dug)
				if dd != Vector2i.ZERO:
					nexts.append(c + dd)
			var up := c + Vector2i.UP
			if dug.has(c) and _in(rows, up) and _passable(_t(g, rows, up, exit_open, doors_ok, dug)):
				nexts.append(up)    # climb out of a hole
			if _t(g, rows, c, exit_open, doors_ok, dug) == "H" and _t(g, rows, up, exit_open, doors_ok, dug) in ["H", "-"]:
				nexts.append(up)
			if _in(rows, below) and _passable(_t(g, rows, below, exit_open, doors_ok, dug)):
				nexts.append(below)
		for n in nexts:
			if not seen.has(n):
				seen[n] = true
				stack.append(n)
	return seen


func _in(rows: int, c: Vector2i) -> bool:
	return c.x >= 0 and c.x < Defs.COLS and c.y >= 0 and c.y < rows


func _all_ok(rv: Vector2i, reach: Dictionary, reach_open: Dictionary, treasures: Array[Vector2i], relics: Array[Vector2i]) -> bool:
	for c in treasures:
		if not reach.has(c):
			return false
	for c in relics:
		if not reach.has(c):
			return false
	return reach_open.has(rv)
