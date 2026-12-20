extends SceneTree
## Puzzle analyzer: classification, par estimate, chokes, difficulty. Run from the project folder:
##
##   godot --headless --path . --script res://tools/analyze.gd
##   godot --headless --path . --script res://tools/analyze.gd -- levels/w1_02.txt
##
## It works on a directed movement graph (nodes are cells the player can stand,
## hang or climb in; edges are moves with time costs), as the schema doc describes:
##   M class  M0 static map, M1 needs doors, M2 needs digs (optimistic), Fail
##   O class  O0 free order, O1 ordered (one-way drops), Ox broken (needs two runs)
##   G class  from three guard tests: F (all guards frozen as statues), S (mobile
##            guards deleted), R (removable guards deleted)
##   chokes   cells every route must pass, grouped into regions
##   par      fastest route through the required items, times 1.5 plus 3 s
##   record   d, t, m and D = d + 2(t - 1) + 4/m, with a tier report card
## Everything here is a quick heuristic, not a proof. Respawn and guard helping are
## ignored, digs are treated as permanent, and the chain count is an estimate.
## Writes LEVEL_REPORT.md next to project.godot.

const RUN := 0.2
const BAR := 0.333
const CLIMB := 0.2
const FALL := 0.09
const DIG_COST := 0.3
const INF := 1.0e9

const PATTERNS := {
	1: "TTTTCCXXFF", 2: "TTCCCXXXFF", 3: "TTTCCXXXFF",
	4: "TTCCCXXXFF", 5: "TTCCCXXXFF", 6: "TCCCXXXFFF",
}
# tier: [d_min, d_max, t_min, t_max, chains_min, margin_min, D_min, D_max]
const BANDS := {
	"T": [2, 4, 1, 2, 1, 3.0, 0.0, 8.0],
	"C": [4, 6, 2, 2, 2, 2.0, 8.0, 13.0],
	"X": [6, 10, 3, 4, 2, 1.5, 13.0, 18.0],
	"F": [8, 12, 4, 99, 2, 1.0, 18.0, 25.0],
}


class Model:
	var rows := 0
	var g: Array = []
	var start := Vector2i.ZERO
	var specials: Array[Vector2i] = []
	var commons: Array[Vector2i] = []
	var rv := Vector2i(-1, -1)
	var guards: Array = []            # {cell, kind: "warden"|"sentry"|"hunter"|"patroller"}
	var nurseries: Array[Vector2i] = []
	var has_doors := false

	func load_rows(lines: Array) -> void:
		rows = lines.size()
		for y in rows:
			var line: String = lines[y]
			var r: Array = []
			for x in Defs.COLS:
				var ch := line[x] if x < line.length() else "."
				var c := Vector2i(x, y)
				if ch == "P":
					start = c
					ch = "."
				elif ch == "*":
					specials.append(c)
					ch = "."
				elif ch == "$":
					commons.append(c)
					ch = "."
				elif ch == "E":
					rv = c
					ch = "."
				elif ch == "N":
					nurseries.append(c)
					ch = "."
				elif ch in "GgKkTtQq":
					var k := "warden"
					if ch in "Kk":
						k = "sentry"
					elif ch in "Tt":
						k = "hunter"
					elif ch in "Qq":
						k = "patroller"
					guards.append({"cell": c, "kind": k})
					ch = "."
				elif ch in "AR":
					ch = "."
				elif ch == "D":
					has_doors = true
				r.append(ch)
			g.append(r)

	func inb(c: Vector2i) -> bool:
		return c.x >= 0 and c.x < Defs.COLS and c.y >= 0 and c.y < rows

	func tile(c: Vector2i, dug: Dictionary) -> String:
		if dug.has(c):
			return "."
		if c.x < 0 or c.x >= Defs.COLS or c.y >= rows:
			return "X"
		if c.y < 0:
			return "."
		var ch: String = g[c.y][c.x]
		if ch == "D":
			return "."          # doors are assumed open
		return ch

	func is_ramp(t: String) -> bool:
		return t.length() == 1 and "/\\1234".find(t) >= 0

	func edges_of(t: String) -> Vector2:
		match t:
			"/": return Vector2(0.0, 1.0)
			"\\": return Vector2(1.0, 0.0)
			"1": return Vector2(0.0, 0.5)
			"2": return Vector2(0.5, 1.0)
			"3": return Vector2(1.0, 0.5)
			"4": return Vector2(0.5, 0.0)
		return Vector2.ZERO

	func downhill(t: String) -> int:
		var e := edges_of(t)
		return -1 if e.x < e.y else 1

	func edge_abs(c: Vector2i, side: int, dug: Dictionary) -> float:
		var t := tile(c, dug)
		var h := 0.0
		if is_ramp(t):
			var e := edges_of(t)
			h = e.y if side > 0 else e.x
		return -float(c.y + 1) + h

	func passable(c: Vector2i, dug: Dictionary) -> bool:
		if not inb(c):
			return false
		var t := tile(c, dug)
		return t != "#" and t != "X" and not is_ramp_solid(t)

	func is_ramp_solid(_t: String) -> bool:
		return false

	func is_floor(c: Vector2i) -> bool:
		if c.y >= rows:
			return true
		var t := tile(c, {})
		return t == "#" or t == "X" or t == "H"

	func supported(c: Vector2i, dug: Dictionary) -> bool:
		var t := tile(c, dug)
		if t == "H" or t == "-" or is_ramp(t):
			return true
		return is_floor(c + Vector2i.DOWN)

	func walk(c: Vector2i, dx: int, dug: Dictionary) -> Vector2i:
		for dy in [1, 0, -1]:
			var n := c + Vector2i(dx, dy)
			if passable(n, dug) and absf(edge_abs(c, dx, dug) - edge_abs(n, -dx, dug)) < 0.01:
				return Vector2i(dx, dy)
		return Vector2i.ZERO

	## Moves out of c: [[target, cost, tech], ...]. tech: "" plain, "L" ladder, "B" bar, "R" ramp, "Dd" dug cell.
	func nexts(c: Vector2i, dug: Dictionary, blocked: Dictionary) -> Array:
		var out: Array = []
		var below := c + Vector2i.DOWN
		var t := tile(c, dug)
		if not supported(c, dug):
			if passable(below, dug):
				out.append([below, FALL, ""])
		else:
			for d in [-1, 1]:
				var dd := walk(c, d, dug)
				if dd == Vector2i.ZERO:
					continue
				var n := c + dd
				var cost := RUN
				var tech := ""
				if t == "-":
					cost = BAR
					tech = "B"
				var f := maxf(1.4142 if t in ["/", "\\"] else (1.118 if is_ramp(t) else 1.0), 1.4142 if tile(n, dug) in ["/", "\\"] else (1.118 if is_ramp(tile(n, dug)) else 1.0))
				if f > 1.0:
					cost *= f
					tech = "R"
				out.append([n, cost, tech])
			var up := c + Vector2i.UP
			if dug.has(c) and passable(up, dug):
				out.append([up, 0.5, ""])
			if t == "H" and tile(up, dug) in ["H", "-"]:
				out.append([up, CLIMB, "L"])
			if passable(below, dug):
				out.append([below, CLIMB if t == "H" else FALL, "L" if t == "H" else ""])
		var res: Array = []
		for e in out:
			var n: Vector2i = e[0]
			if blocked.has(n):
				continue
			var cost: float = e[1]
			var tech: String = e[2]
			if dug.has(n):
				cost += DIG_COST
				tech = "Dd"
			res.append([n, cost, tech])
		return res

	## Flood from a cell. With dig on, grows a set of dug cells until nothing changes.
	func reach(from: Vector2i, dig: bool, blocked: Dictionary) -> Dictionary:
		var dug := {}
		var seen := {}
		while true:
			seen = flood(from, dug, blocked)
			if not dig:
				break
			var changed := false
			for k in seen.keys():
				var c: Vector2i = k
				if not supported(c, dug):
					continue
				for d in [-1, 1]:
					var side := c + Vector2i(d, 0)
					var below := c + Vector2i(d, 1)
					var st := tile(side, dug)
					if st != "." and st != "a" and st != "p":
						continue
					var bt := tile(below, dug)
					if bt == "#" and not blocked.has(below) and not dug.has(below):
						dug[below] = true
						changed = true
			if not changed:
				break
		return {"seen": seen, "dug": dug}

	func flood(from: Vector2i, dug: Dictionary, blocked: Dictionary) -> Dictionary:
		var seen := {from: true}
		var stack: Array[Vector2i] = [from]
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			for e in nexts(c, dug, blocked):
				var n: Vector2i = e[0]
				if not seen.has(n):
					seen[n] = true
					stack.append(n)
		return seen

	## Dijkstra from a cell over the given dug set. Returns {dist, prev, tech}.
	func dijkstra(from: Vector2i, dug: Dictionary, blocked: Dictionary, banned_tech := "") -> Dictionary:
		var dist := {from: 0.0}
		var prev := {}
		var tech := {}
		var open: Array[Vector2i] = [from]
		var done := {}
		while not open.is_empty():
			var bi := 0
			for i in open.size():
				if float(dist[open[i]]) < float(dist[open[bi]]):
					bi = i
			var c: Vector2i = open[bi]
			open.remove_at(bi)
			if done.has(c):
				continue
			done[c] = true
			for e in nexts(c, dug, blocked):
				var n: Vector2i = e[0]
				if banned_tech != "" and e[2] == banned_tech:
					continue
				var nd: float = float(dist[c]) + float(e[1])
				if not dist.has(n) or nd < float(dist[n]) - 1.0e-6:
					dist[n] = nd
					prev[n] = c
					tech[n] = e[2]
					open.append(n)
		return {"dist": dist, "prev": prev, "tech": tech}


var _report := PackedStringArray()
var _hints := {}


func _initialize() -> void:
	var paths: Array[String] = []
	for a in OS.get_cmdline_user_args():
		paths.append(a)
	if paths.is_empty():
		for w in range(1, 13):
			for l in range(1, 100):
				var lp := "res://levels/w%d_%02d.txt" % [w, l]
				if not FileAccess.file_exists(lp):
					break
				paths.append(lp)
	_report.append("# Level report\n")
	_report.append("Generated by tools/analyze.gd. Heuristic: see the header of that file.\n")
	_report.append("| level | title | size | M | O | G (goal / 3rd star) | chokes | chains | par (file / fast / suggest) | d | t | m | D | tier | hint | flags |")
	_report.append("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for p in paths:
		_analyze(p)
	var hf := FileAccess.open(ProjectSettings.globalize_path("res://levels/hints.json"), FileAccess.WRITE)
	if hf != null:
		hf.store_string(JSON.stringify(_hints, "  "))
		hf.close()
	var out := ProjectSettings.globalize_path("res://LEVEL_REPORT.md")
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_report) + "\n")
		f.close()
	print("wrote ", out)
	quit()


func _tier(world: int, index: int) -> String:
	var pat: String = PATTERNS.get(world, "")
	if index >= 1 and index <= pat.length():
		return pat[index - 1]
	return "?"


func _goal_ok(seen: Dictionary, m: Model, with_commons: bool) -> bool:
	for s in m.specials:
		if not seen.has(s):
			return false
	if m.rv.x >= 0 and not seen.has(m.rv):
		return false
	if with_commons:
		for c in m.commons:
			if not seen.has(c):
				return false
	return true


func _statues(m: Model, which: Array) -> Dictionary:
	var b := {}
	for gd in which:
		var c: Vector2i = gd["cell"]
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				b[c + Vector2i(dx, dy)] = true
	b.erase(m.start)
	return b


func _guard_range(m: Model, gd: Dictionary, full: Dictionary) -> Dictionary:
	var c: Vector2i = gd["cell"]
	var kind: String = gd["kind"]
	var seen_from: Dictionary = m.flood(c, full["dug"], {})
	var out := {}
	if kind == "hunter":
		return seen_from
	if kind == "patroller":
		out[c] = true
		for d in [-1, 1]:
			var cur := c
			while true:
				var dd := m.walk(cur, d, full["dug"])
				if dd == Vector2i.ZERO or not m.supported(cur + dd, full["dug"]):
					break
				cur += dd
				out[cur] = true
		return out
	var anchor := c
	var radius := 5.0
	if kind == "warden" and not m.nurseries.is_empty():
		var bd := 1.0e9
		for n in m.nurseries:
			var d := Vector2(n - c).length()
			if d < bd:
				bd = d
				anchor = n
		radius = 6.0
	for k in seen_from.keys():
		var cc: Vector2i = k
		if Vector2(cc - anchor).length() <= radius:
			out[cc] = true
	return out


## "trap", "alcove" or "" for a guard.
func _removable(m: Model, gd: Dictionary, range_cells: Dictionary, player_seen: Dictionary, dug: Dictionary) -> String:
	for k in range_cells.keys():
		var s: Vector2i = k
		var below := s + Vector2i.DOWN
		var bt := m.tile(below, {})
		for d in [-1, 1]:
			var from := s - Vector2i(d, 0)
			var ok_tile: bool = bt == "#" or (m.is_ramp(bt) and m.downhill(bt) == d)
			if ok_tile and player_seen.has(from) and m.supported(from, {}):
				return "trap"
	# A dug ramp tile: the guard walks into the ramp cell, dug from the top facing downhill.
	for k in range_cells.keys():
		var rc: Vector2i = k
		var rt := m.tile(rc, {})
		if m.is_ramp(rt):
			var dd := m.downhill(rt)
			var from_c := rc - Vector2i(dd, 1)
			if player_seen.has(from_c) and m.supported(from_c, {}) and m.passable(Vector2i(rc.x, rc.y - 1), {}):
				return "trap"
	if gd["kind"] != "hunter":
		for k in range_cells.keys():
			var c: Vector2i = k
			if m.tile(c, {}) == "a":
				return "alcove"
	return ""


func _route(m: Model, dug: Dictionary, blocked: Dictionary, banned := "") -> Dictionary:
	# Fastest order through the specials, then the rendezvous point.
	var best := {"time": INF, "path": [] as Array}
	var order_src: Array[Vector2i] = m.specials.duplicate()
	var orders: Array = []
	if order_src.size() <= 1:
		orders = [order_src]
	else:
		orders = [order_src, [order_src[1], order_src[0]]]
	var cache := {}
	for order in orders:
		var pts: Array[Vector2i] = [m.start]
		for o in order:
			pts.append(o)
		if m.rv.x >= 0:
			pts.append(m.rv)
		var total := 0.0
		var path: Array[Vector2i] = [m.start]
		var tech_seq: Array[String] = []
		var ok := true
		for i in range(pts.size() - 1):
			var a: Vector2i = pts[i]
			var key := "%d,%d" % [a.x, a.y]
			if not cache.has(key):
				cache[key] = m.dijkstra(a, dug, blocked, banned)
			var r: Dictionary = cache[key]
			var b: Vector2i = pts[i + 1]
			if not r["dist"].has(b):
				ok = false
				break
			total += float(r["dist"][b])
			var seg: Array[Vector2i] = []
			var cur := b
			while cur != a:
				seg.append(cur)
				tech_seq.append(String(r["tech"][cur]))
				cur = r["prev"][cur]
			seg.reverse()
			path.append_array(seg)
		if ok and total < float(best["time"]):
			best = {"time": total, "path": path, "techs": tech_seq}
	return best


func _analyze(path: String) -> void:
	var ld := LevelData.load_file(path)
	if ld == null:
		return
	var base := path.get_file().get_basename()           # w1_02
	var world := int(base.substr(1, 1))
	var index := int(base.substr(3, 2))
	var m := Model.new()
	m.load_rows(ld.rows)
	var tier := _tier(world, index)
	var flags: Array[String] = []

	# --- M class
	var r0: Dictionary = m.reach(m.start, false, {})
	var r2: Dictionary = m.reach(m.start, true, {})
	var mcls := "Fail"
	if _goal_ok(r0["seen"], m, false):
		mcls = "M0" if not m.has_doors else "M1"
	elif _goal_ok(r2["seen"], m, false):
		mcls = "M2"
	if mcls == "Fail":
		flags.append("UNSOLVABLE")
	var dug: Dictionary = r2["dug"] if mcls == "M2" else {}
	var full: Dictionary = m.reach(m.start, mcls == "M2", {})

	# --- O class (strongly connected components over the passing graph)
	var ocls := _flow_class(m, full["seen"], dug)

	# --- G class
	var gcls_goal := _guard_class(m, full, dug, false)
	var gcls_star := _guard_class(m, full, dug, true)
	var gtxt := "%s / %s" % [gcls_goal, gcls_star]

	# --- route, par, chokes, chains
	var rt: Dictionary = _route(m, dug, {})
	var fast := float(rt["time"]) if float(rt["time"]) < INF else 0.0
	var par_suggest := int(ceil(fast * 1.5 + 3.0))
	var chokes := _chokes(m, rt, dug)
	var chains := _chains(m, rt, dug)

	# --- record: d, t, m
	var route_path: Array = rt["path"]
	var techs: Array = rt.get("techs", [])
	var digs := 0
	var dug_idx: Array[int] = []
	for i in route_path.size():
		if dug.has(route_path[i]):
			digs += 1
			dug_idx.append(i)
	var blockers := 0
	if gcls_goal != "G0":
		for gd in m.guards:
			var st := _statues(m, [gd])
			for c in route_path:
				if st.has(c):
					blockers += 1
					break
	var runs := 0
	var tech_set := {}
	var last := ""
	for tt in techs:
		if tt == "L" or tt == "B":
			tech_set[tt] = true
			if tt != last:
				runs += 1
		last = String(tt)
	if digs > 0:
		tech_set["Dd"] = true
	if blockers > 0:
		tech_set["Ds"] = true
	var d := digs + 2 * blockers + runs
	var t := tech_set.size()
	var t_need := 0.0
	if not dug_idx.is_empty():
		t_need = 1.0      # dig, step in, step out; digs on different floors are not simultaneous
	var margin := 6.0 - t_need if (digs > 0 or blockers > 0) else 6.0
	var dscore := float(d) + 2.0 * float(maxi(t - 1, 0)) + 4.0 / maxf(margin, 0.25)

	# --- report card
	if tier != "?" and mcls != "Fail":
		var band: Array = BANDS[tier]
		if dscore < float(band[6]) - 0.01 or dscore > float(band[7]) + 0.01:
			flags.append("D outside %s band" % tier)
		if margin < float(band[5]):
			flags.append("margin below %.1f" % float(band[5]))
		if chains < int(band[4]):
			flags.append("chains below %d" % int(band[4]))
		if (tier == "T" or tier == "C") and gcls_goal in ["G3", "G4"]:
			flags.append("guard class too high for tier")
	# Respawn heuristic: a guard returns at its post after 1.5 s, so a post close to the
	# route means removing the guard only moves it somewhere worse (m = rho + d/g).
	for gd in m.guards:
		var post: Vector2i = gd["cell"]
		var near := 99
		for c in route_path:
			near = mini(near, absi(c.x - post.x) + absi(c.y - post.y))
		if near <= 3:
			flags.append("guard post %d tiles from route (respawn margin %.1f s)" % [near, 1.5 + float(near) / 3.0])
			break
	if ld.par > 0.0 and fast > 0.0 and ld.par < fast:
		flags.append("par below fastest route")
	var hint := _hint(rt, dug)
	if hint != "":
		_hints[base] = hint
	var rows_txt := "%dx%d" % [Defs.COLS, m.rows]
	var line := "| %s | %s | %s | %s | %s | %s | %s | %d | %d / %.1f / %d | %d | %d | %.1f | %.1f | %s | %s | %s |" % [
		base, ld.title, rows_txt, mcls, ocls, gtxt, chokes, chains,
		int(ld.par), fast, par_suggest, d, t, margin, dscore, tier, hint, ", ".join(flags)]
	_report.append(line)
	print("%s  %-22s M:%s O:%s G:%s  chokes:%s chains:%d  fast:%.1fs par:%d  d%d t%d m%.1f D%.1f [%s] %s" % [
		base, ld.title, mcls, ocls, gtxt, chokes, chains, fast, int(ld.par), d, t, margin, dscore, tier, ", ".join(flags)])


## First step of the fastest chain, as a hint to show after repeated failures.
func _hint(rt: Dictionary, dug: Dictionary) -> String:
	var path: Array = rt["path"]
	var techs: Array = rt.get("techs", [])
	for i in path.size():
		if dug.has(path[i]):
			var c: Vector2i = path[i]
			return "dig the floor at column %d" % c.x
		if i > 0 and i - 1 < techs.size() and techs[i - 1] == "L":
			var lc: Vector2i = path[i]
			return "climb the ladder at column %d" % lc.x
	if path.size() > 1:
		var last: Vector2i = path[-1]
		return "head for column %d" % last.x
	return ""


func _flow_class(m: Model, seen: Dictionary, dug: Dictionary) -> String:
	# Tarjan's algorithm over the reachable cells.
	var index := {}
	var low := {}
	var on_stack := {}
	var stack: Array[Vector2i] = []
	var comp := {}
	var counter := [0, 0]            # next index, next component id
	var adj := {}
	for k in seen.keys():
		var c: Vector2i = k
		var list: Array[Vector2i] = []
		for e in m.nexts(c, dug, {}):
			if seen.has(e[0]):
				list.append(e[0])
		adj[c] = list
	var strong := func(v: Vector2i, self_ref: Callable) -> void:
		index[v] = counter[0]
		low[v] = counter[0]
		counter[0] += 1
		stack.append(v)
		on_stack[v] = true
		for w in adj[v]:
			if not index.has(w):
				self_ref.call(w, self_ref)
				low[v] = mini(int(low[v]), int(low[w]))
			elif on_stack.has(w):
				low[v] = mini(int(low[v]), int(index[w]))
		if low[v] == index[v]:
			while true:
				var w: Vector2i = stack.pop_back()
				on_stack.erase(w)
				comp[w] = counter[1]
				if w == v:
					break
			counter[1] += 1
	for k in seen.keys():
		if not index.has(k):
			strong.call(k, strong)
	# Required items and the exit.
	var items: Array[Vector2i] = []
	items.append_array(m.specials)
	if m.rv.x >= 0:
		items.append(m.rv)
	var comps := {}
	for it in items:
		if comp.has(it):
			comps[comp[it]] = true
	var start_comp: int = comp.get(m.start, -1)
	var all_in_start := true
	for it in m.specials:
		if comp.get(it, -2) != start_comp:
			all_in_start = false
	if all_in_start:
		return "O0"
	# Ordered if the item components form a chain: for any two, one reaches the other.
	var ids: Array = comps.keys()
	ids.append(start_comp)
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if not _comp_reaches(adj, comp, int(ids[i]), int(ids[j])) and not _comp_reaches(adj, comp, int(ids[j]), int(ids[i])):
				return "Ox"
	return "O1"


func _comp_reaches(adj: Dictionary, comp: Dictionary, a: int, b: int) -> bool:
	if a == b:
		return true
	var seen_c := {a: true}
	var frontier: Array[int] = [a]
	var by_comp := {}
	for k in adj.keys():
		var cid: int = comp[k]
		if not by_comp.has(cid):
			by_comp[cid] = []
		by_comp[cid].append(k)
	while not frontier.is_empty():
		var cur: int = frontier.pop_back()
		for v in by_comp.get(cur, []):
			for w in adj[v]:
				var cw: int = comp[w]
				if cw == b:
					return true
				if not seen_c.has(cw):
					seen_c[cw] = true
					frontier.append(cw)
	return false


func _guard_class(m: Model, full: Dictionary, dug: Dictionary, with_commons: bool) -> String:
	if m.guards.is_empty():
		return "G0"
	var dig := not dug.is_empty()
	var f_ok := _goal_ok(m.reach(m.start, dig, _statues(m, m.guards))["seen"], m, with_commons)
	if f_ok:
		return "G0"
	var mobile: Array = []
	var sentries: Array = []
	for gd in m.guards:
		if gd["kind"] == "hunter" or gd["kind"] == "patroller":
			mobile.append(gd)
		else:
			sentries.append(gd)
	var s_ok := _goal_ok(m.reach(m.start, dig, _statues(m, sentries))["seen"], m, with_commons)
	var frozen: Array = []
	for gd in m.guards:
		var rng := _guard_range(m, gd, full)
		if _removable(m, gd, rng, full["seen"], dug) == "":
			frozen.append(gd)
	var r_ok := _goal_ok(m.reach(m.start, dig, _statues(m, frozen))["seen"], m, with_commons)
	if s_ok and r_ok:
		return "G1"
	if not s_ok and r_ok:
		return "G2"
	if s_ok and not r_ok:
		return "G3"
	return "G4"


func _chokes(m: Model, rt: Dictionary, dug: Dictionary) -> String:
	var path: Array = rt["path"]
	if path.is_empty():
		return "-"
	var targets: Array[Vector2i] = []
	targets.append_array(m.specials)
	if m.rv.x >= 0:
		targets.append(m.rv)
	var choke := {}
	for c in path:
		if c == m.start or c in targets:
			continue
		var r: Dictionary = m.flood(m.start, dug, {c: true})
		var broken := false
		for tg in targets:
			if not r.has(tg):
				broken = true
		if broken:
			choke[c] = true
	# Group neighbouring choke cells into regions.
	var seen := {}
	var regions := 0
	var dig_regions := 0
	for k in choke.keys():
		if seen.has(k):
			continue
		regions += 1
		var has_dig := false
		var stack: Array = [k]
		seen[k] = true
		while not stack.is_empty():
			var cur: Vector2i = stack.pop_back()
			if dug.has(cur):
				has_dig = true
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					var n := cur + Vector2i(dx, dy)
					if choke.has(n) and not seen.has(n):
						seen[n] = true
						stack.append(n)
		if has_dig:
			dig_regions += 1
	return "%d (%d dig)" % [regions, dig_regions]


## Distinct technique sets found by banning each technique the fastest route uses.
func _chains(m: Model, rt: Dictionary, dug: Dictionary) -> int:
	var techs: Array = rt.get("techs", [])
	var sets := {}
	sets[_tech_key(techs, dug, rt)] = true
	var used := {}
	for t in techs:
		if t != "":
			used[t] = true
	for ban in used.keys():
		var use_dug := dug
		if ban == "Dd":
			use_dug = {}
		var alt := _route(m, use_dug, {}, "" if ban == "Dd" else String(ban))
		if float(alt["time"]) < INF:
			sets[_tech_key(alt.get("techs", []), use_dug, alt)] = true
	return sets.size()


func _tech_key(techs: Array, dug: Dictionary, rt: Dictionary) -> String:
	var s := {}
	for t in techs:
		if t != "":
			s[t] = true
	var keys: Array = s.keys()
	keys.sort()
	return ",".join(keys)
