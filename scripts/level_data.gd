class_name LevelData
extends RefCounted
## Parses a level text file.
##
## Header lines "key: value" (title, par, charges), then a line "---",
## then the grid. Rows are padded or cut to Defs.COLS.
##
## Legend:
##   .  empty           #  diggable          X  solid stone
##   H  ladder          -  bar               $  common artifact (points, 3rd star)
##   *  special artifact (required to open the beam-up point; use one or two)     P  player start      A  worker alien
##   G  patrol guard    N  nursery marker    E  rendezvous (beam-up point)
##   K  sentry (stationary warden)   T  hunter   Q  patroller (shuttles, chases on sight)
##   Guard letters: UPPERCASE falls into holes, lowercase (g k t) is wary and will not.
##   D  alien-only door a  hiding alcove     p  pressure plate
##   R  alarm shrine (rings when a treasure is lifted nearby)
##
## Optional headers: tide: <rows> <period> <high>   weapons: on (shelved)   chains: on|off   shrine_radius: <tiles>

var title := ""
var par := 60.0
var charges := -1            # -1 = world default (3 from world 3, else 0)
var tide_rows := 0           # world 4: how many bottom rows flood (0 = no tide)
var tide_period := 18.0      # seconds per full cycle
var tide_high := 5.0         # seconds the water stays high (a 2 s warning comes before)
var weapons := -1            # 1 on, 0 off, -1 = off
var chains := -1             # 1 on, 0 off, -1 = world default (on in world 6)
var shrine_radius := 10.0    # world 6: how far an alarm shrine hears a lifted treasure
var rows: Array[String] = []


static func load_file(path: String) -> LevelData:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var ld := LevelData.new()
	var in_grid := false
	for raw_line in text.split("\n"):
		var line := raw_line.trim_suffix("\r")
		if not in_grid:
			if line.strip_edges() == "---":
				in_grid = true
				continue
			var kv := line.split(":", true, 1)
			if kv.size() == 2:
				var key := kv[0].strip_edges().to_lower()
				var val := kv[1].strip_edges()
				if key == "title":
					ld.title = val
				elif key == "par":
					ld.par = float(val)
				elif key == "charges":
					ld.charges = int(val)
				elif key == "tide":
					var parts := val.split(" ", false)
					if parts.size() >= 1:
						ld.tide_rows = int(parts[0])
					if parts.size() >= 2:
						ld.tide_period = float(parts[1])
					if parts.size() >= 3:
						ld.tide_high = float(parts[2])
				elif key == "weapons":
					ld.weapons = 1 if val.to_lower() == "on" else 0
				elif key == "chains":
					ld.chains = 1 if val.to_lower() == "on" else 0
				elif key == "shrine_radius":
					ld.shrine_radius = float(val)
		else:
			if line.strip_edges() == "":
				continue
			ld.rows.append(line)
	if ld.rows.is_empty():
		return null
	return ld
