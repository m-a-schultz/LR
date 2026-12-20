extends Node
## Autoload "Game". Progress, scene changes, input actions.

const SAVE_PATH := "user://save.json"
## Testing switch (checkbox in the level select). Off by default so the
## real unlocking rules apply; saved with progress.
var unlock_all := false

## Shows each nursery's guard leash as a faint circle (helps read safe zones).
var show_leash := true

## Tests and tools set this to skip the arrival and departure shots.
var skip_bookends := false

## Which shrine slot was empty at the last level end, so it never repeats back to back.
var last_missing := -1

## Times each level has been caught this session; after 3 a hint is shown.
var fails := {}
const HINT_AFTER := 3

var current_world := 1
var current_level := 1
var stars := {}   # "w1_01" -> 0..3

const SHIP_LINES := [
	"Acquisition value up %d%%",
	"Projected resale: excellent",
	"Cargo yield exceeds forecast",
	"Hold capacity filling nicely",
	"Another record quarter",
	"Margins improving",
]


func _ready() -> void:
	_setup_input()
	_load()
	_load_tuning()


func _setup_input() -> void:
	var defs := {
		"move_left": [KEY_LEFT, KEY_A],
		"move_right": [KEY_RIGHT, KEY_D],
		"move_up": [KEY_UP, KEY_W],
		"move_down": [KEY_DOWN, KEY_S],
		"dig_left": [KEY_Z, KEY_Q],
		"dig_right": [KEY_X, KEY_E],
		"enthrall": [KEY_SPACE, KEY_C],
		"zoom_toggle": [KEY_TAB, KEY_M],
		"restart": [KEY_R],
		"back": [KEY_ESCAPE],
	}
	for action in defs.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in defs[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


## Letter spacing (pixels) added between glyphs in the Geo HUD font.
const FONT_SPACING := 2
var _ui_font: Font


## The HUD font: Geo with wide tracking. Falls back to the default font if the file is missing.
func ui_font() -> Font:
	if _ui_font == null:
		var base: Font = null
		if ResourceLoader.exists("res://assets/fonts/Geo-Regular.ttf"):
			base = load("res://assets/fonts/Geo-Regular.ttf")
		if base == null:
			return ThemeDB.fallback_font
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = FONT_SPACING
		fv.spacing_space = FONT_SPACING * 2
		_ui_font = fv
	return _ui_font


func ship_line() -> String:
	var line: String = SHIP_LINES[randi() % SHIP_LINES.size()]
	if line.contains("%d"):
		return line % (5 + randi() % 20)
	return line


# ---- levels -------------------------------------------------------------

func level_id(w: int, l: int) -> String:
	return "w%d_%02d" % [w, l]


func level_path(w: int, l: int) -> String:
	return "res://levels/%s.txt" % level_id(w, l)


func level_count(w: int) -> int:
	var n := 0
	while FileAccess.file_exists(level_path(w, n + 1)):
		n += 1
	return n


## Each world has 10 main levels; any files after that are optional vaults.
const MAIN_LEVELS := 10
const VAULT_STARS := 20


func main_count(w: int) -> int:
	return mini(level_count(w), MAIN_LEVELS)


func vault_count(w: int) -> int:
	return maxi(level_count(w) - MAIN_LEVELS, 0)


func world_stars(w: int) -> int:
	var s := 0
	for l in range(1, MAIN_LEVELS + 1):
		s += stars_for(w, l)
	return s


func go_level(w: int, l: int) -> void:
	current_world = w
	current_level = l
	get_tree().change_scene_to_file("res://scenes/level.tscn")


func go_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# ---- progress -----------------------------------------------------------

func stars_for(w: int, l: int) -> int:
	return int(stars.get(level_id(w, l), 0))


## Linear order: every level unlocks once the one before it is finished
## (any star count). World boundaries are crossed; empty worlds are skipped.
func prev_level(w: int, l: int) -> Vector2i:
	if l > 1:
		return Vector2i(w, mini(l - 1, MAIN_LEVELS))
	var pw := w - 1
	while pw >= 1:
		var n := main_count(pw)
		if n > 0:
			return Vector2i(pw, n)
		pw -= 1
	return Vector2i(0, 0)


## The level after this one, or (0, 0) when it was the last.
func next_level(w: int, l: int) -> Vector2i:
	if l >= MAIN_LEVELS:
		if l > MAIN_LEVELS and FileAccess.file_exists(level_path(w, l + 1)):
			return Vector2i(w, l + 1)             # next vault
		if l > MAIN_LEVELS:
			return Vector2i(0, 0)
	elif FileAccess.file_exists(level_path(w, l + 1)):
		return Vector2i(w, l + 1)
	if l > MAIN_LEVELS:
		return Vector2i(0, 0)
	for nw in range(w + 1, 7):
		if main_count(nw) > 0:
			return Vector2i(nw, 1)
	return Vector2i(0, 0)


func is_unlocked(w: int, l: int) -> bool:
	if unlock_all:
		return true
	if l > MAIN_LEVELS:
		return world_stars(w) >= VAULT_STARS
	var p := prev_level(w, l)
	if p.x == 0:
		return true
	return stars_for(p.x, p.y) > 0


## First unlocked level that has no stars yet (for the Continue button).
func first_unfinished() -> Vector2i:
	for w in range(1, 7):
		for l in range(1, main_count(w) + 1):
			if stars_for(w, l) == 0 and is_unlocked(w, l):
				return Vector2i(w, l)
	return Vector2i(0, 0)


func record(w: int, l: int, s: int) -> void:
	var id := level_id(w, l)
	if s > int(stars.get(id, 0)):
		stars[id] = s
		_save()


func reset_progress() -> void:
	stars = {}
	_save()


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"stars": stars, "unlock_all": unlock_all}))


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if parsed is Dictionary and parsed.has("stars"):
		stars = parsed["stars"]
		unlock_all = bool(parsed.get("unlock_all", false))


# ---- tuning -------------------------------------------------------------
# key, label, min, max, step. Defaults are read from the code on first run.

const TUNING := [
	["run_dur", "Player run (s/tile)", 0.08, 0.30, 0.01],
	["climb_dur", "Player climb (s/tile)", 0.10, 0.40, 0.01],
	["bar_dur", "Player bar (s/tile)", 0.10, 0.40, 0.01],
	["dig_time", "Dig time (s)", 0.1, 1.0, 0.05],
	["hole_life", "Hole lasts (s)", 3.0, 12.0, 0.5],
	["worker_run", "Worker speed (s/tile)", 0.15, 0.80, 0.01],
	["guard_run", "Guard speed (s/tile)", 0.15, 0.80, 0.01],
	["alien_climb", "Alien climb (s/tile)", 0.2, 0.9, 0.01],
	["escape_t", "Trapped escape (s)", 1.0, 8.0, 0.25],
	["help_t", "Escape with helper (s)", 0.2, 2.0, 0.1],
	["hesitate", "Guard hesitation (s)", 0.0, 1.0, 0.05],
	["enthrall_secs", "Enthrall lasts (s)", 2.0, 15.0, 0.5],
	["leash", "Guard leash (tiles)", 3.0, 10.0, 0.5],
	["aim_windup", "Weapon aim time (s)", 0.3, 1.5, 0.05],
	["weapon_cd", "Weapon cooldown (s)", 1.0, 6.0, 0.25],
	["net_pin", "Net holds (s)", 0.5, 3.0, 0.1],
]
const TUNING_PATH := "user://tuning.json"
var tuning_defaults := {}
var tuning_values := {}


func tune_get(k: String) -> float:
	match k:
		"run_dur": return Defs.RUN_DUR
		"climb_dur": return Defs.CLIMB_DUR
		"bar_dur": return Defs.BAR_DUR
		"dig_time": return Defs.DIG_TIME
		"hole_life": return Defs.HOLE_LIFE
		"worker_run": return Defs.ALIEN_RUN_W
		"guard_run": return Defs.ALIEN_RUN_G
		"alien_climb": return Defs.ALIEN_CLIMB
		"escape_t": return Defs.ESCAPE_T
		"help_t": return Defs.HELP_T
		"hesitate": return Defs.HESITATE
		"enthrall_secs": return Defs.ENTHRALL_SECS
		"leash": return Defs.LEASH
		"aim_windup": return Defs.AIM_WINDUP
		"weapon_cd": return Defs.WEAPON_CD
		"net_pin": return Defs.NET_PIN
	return 0.0


func tune_set(k: String, v: float) -> void:
	match k:
		"run_dur": Defs.RUN_DUR = v
		"climb_dur": Defs.CLIMB_DUR = v
		"bar_dur": Defs.BAR_DUR = v
		"dig_time": Defs.DIG_TIME = v
		"hole_life": Defs.HOLE_LIFE = v
		"worker_run": Defs.ALIEN_RUN_W = v
		"guard_run": Defs.ALIEN_RUN_G = v
		"alien_climb": Defs.ALIEN_CLIMB = v
		"escape_t": Defs.ESCAPE_T = v
		"help_t": Defs.HELP_T = v
		"hesitate": Defs.HESITATE = v
		"enthrall_secs": Defs.ENTHRALL_SECS = v
		"leash": Defs.LEASH = v
		"aim_windup": Defs.AIM_WINDUP = v
		"weapon_cd": Defs.WEAPON_CD = v
		"net_pin": Defs.NET_PIN = v


func _capture_defaults() -> void:
	if tuning_defaults.is_empty():
		for row in TUNING:
			tuning_defaults[row[0]] = tune_get(row[0])


func _load_tuning() -> void:
	_capture_defaults()
	if not FileAccess.file_exists(TUNING_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	if parsed is Dictionary:
		for k in parsed.keys():
			if tuning_defaults.has(k):
				tune_set(k, float(parsed[k]))


func save_tuning() -> void:
	_capture_defaults()
	var out := {}
	for row in TUNING:
		var k: String = row[0]
		if not is_equal_approx(tune_get(k), float(tuning_defaults[k])):
			out[k] = tune_get(k)
	var f := FileAccess.open(TUNING_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out))


func reset_tuning() -> void:
	_capture_defaults()
	for k in tuning_defaults.keys():
		tune_set(k, float(tuning_defaults[k]))
	save_tuning()
