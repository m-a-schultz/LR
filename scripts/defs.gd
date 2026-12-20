class_name Defs
extends RefCounted
## Shared constants. Tile ids, level states and timing.

const TILE := 64            # pixels per tile (placeholder art is drawn at this size)
const COLS := 20            # level width in tiles
const VIEW_ROWS := 11       # rows visible on a phone in landscape (design doc)

# Tile ids
const EMPTY := 0
const DIG := 1              # diggable by the beam
const SOLID := 2            # ordinary stone, beam cannot dig it
const LADDER := 3
const BAR := 4              # hand-over-hand bar / rope
const DOOR := 6             # alien-only door (opens while an alien stands on a plate)
const ALCOVE := 7           # hiding niche (world 2 mechanic)
const PLATE := 8            # pressure plate that holds doors open

# Ramps (walkable, diggable like flat floor, block sight). Letters in the level file:
#   /  steep, rises to the right      \  steep, rises to the left     (45 degrees)
#   1 2  shallow, rises to the right: 1 is the lower wedge, 2 the upper    (about 27 degrees)
#   3 4  shallow, rises to the left:  3 is the upper wedge, 4 the lower
const RAMP_STEEP_R := 10
const RAMP_STEEP_L := 11
const RAMP_SH_R1 := 12
const RAMP_SH_R2 := 13
const RAMP_SH_L1 := 14      # "3": upper wedge, left
const RAMP_SH_L2 := 15      # "4": lower wedge, right
const RAMP_CHARS := "/\\1234"


static func is_ramp(t: int) -> bool:
	return t >= RAMP_STEEP_R and t <= RAMP_SH_L2


## Surface height (0..1 of a tile) at the left and right edge of a ramp tile.
static func ramp_edges(t: int) -> Vector2:
	match t:
		RAMP_STEEP_R: return Vector2(0.0, 1.0)
		RAMP_STEEP_L: return Vector2(1.0, 0.0)
		RAMP_SH_R1: return Vector2(0.0, 0.5)
		RAMP_SH_R2: return Vector2(0.5, 1.0)
		RAMP_SH_L1: return Vector2(1.0, 0.5)
		RAMP_SH_L2: return Vector2(0.5, 0.0)
	return Vector2.ZERO


## Direction you walk to go down this ramp (-1 left, +1 right).
static func ramp_downhill(t: int) -> int:
	var e := ramp_edges(t)
	return -1 if e.x < e.y else 1


## Time per tile across, relative to flat ground: sqrt(1 + rise^2).
static func ramp_factor(t: int) -> float:
	if t == RAMP_STEEP_R or t == RAMP_STEEP_L:
		return 1.4142
	if is_ramp(t):
		return 1.1180
	return 1.0

# Level states
const S_INTRO := 0
const S_PLAY := 1
const S_CAUGHT := 2
const S_WON := 3
const S_DONE := 4

# Holes
static var DIG_TIME := 0.3       # seconds the beam takes to open a hole
static var HOLE_LIFE := 6.0      # seconds until the hole is fully refilled
const HOLE_SHRINK := 1.2    # last seconds, the hole visibly closes

# Movement, seconds per tile
static var FALL_DUR := 0.09
static var RUN_DUR := 0.2          # 5 tiles/s
static var BAR_DUR := 0.333        # 3 tiles/s (60% of the player's run)
static var CLIMB_DUR := 0.2

# Guards stay within this many tiles of their nursery
static var LEASH := 6.0

# Other feel values (all adjustable live from the pause menu's Tuning panel)
static var ENTHRALL_SECS := 6.0     # how long an enthralled alien follows the ray's lead
static var HESITATE := 0.3          # guard pause before giving chase
static var AIM_WINDUP := 0.7        # weapon aim time before firing (world 5)
static var WEAPON_CD := 3.0         # weapon cooldown
static var NET_PIN := 1.3           # seconds a net holds the player

# Alien speeds (seconds per tile) and holes
static var ALIEN_RUN_W := 0.34
static var ALIEN_RUN_G := 0.333       # guards: 3 tiles/s
static var ALIEN_CLIMB := 0.42
static var ESCAPE_T := 3.5          # seconds before a trapped alien climbs out alone
static var RESPAWN_DELAY := 1.5     # guards: seconds from phasing out to returning at their post
static var CLOSE := 6.0             # tiles: "close" to the player (guards walk over a trapped guard)
static var HELPER_RANGE := 4        # tiles: a free guard this near helps a trapped one
static var HELP_T := 0.6            # ... or with a friend standing above

# Points
const POINTS_COMMON := 100
const POINTS_SPECIAL := 500
