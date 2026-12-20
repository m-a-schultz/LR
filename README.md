# Loot Rocket (working title)

Lode Runner remake in Godot 4.3+ (GDScript), built from the design plan. All art is
drawn in code as coloured placeholders, so the game runs with no assets.

## Run

Install Godot 4.3 or newer, then either open this folder in the project manager or run:

```bash
godot --path /Users/schultz/Documents/Side/LR
```

Keys: arrows/WASD move, Z/X (or Q/E) dig down-left/down-right, Space enthrall (world 3+),
Tab zoom out, R restart, Esc menu. Touch buttons are on screen; the mouse emulates touch.

**Status:** loads and runs headless on Godot 4.7.2 with no script errors. A scripted run of
level 1-2 (dig, fall, collect, climb, exit, result screen) passes. Guards, enthrall and the
touch UI have not been exercised yet.

## What is built

- Six-world data (palettes, text, learn-more cards) from the design doc.
- Text level format (`levels/*.txt`, legend in `scripts/level_data.gd`), 20 columns wide,
  any height. Five sample levels: w1_01 to w1_03, w2_01 (alcove), w3_01 (enthrall and door).
- Grid movement: run, ladders, bars, falling, diagonal dig beam, holes that open, shrink
  and refill. A rendezvous point (`E` in the level file) goes live once required treasure is collected; step on it and the ship beams you up. It can sit anywhere, so levels no longer need a ladder to the top.
- Aliens: workers carry treasure home and help trapped friends out; guards stay within a
  leash around a nursery, hesitate, then chase. Contact means the ship pulls you out.
  Nothing dies: a refilling hole or collision phases an alien out and it respawns elsewhere.
- Enthrall ray (world 3+, 3 charges): sends an alien to a pressure plate (opens alien-only
  doors) or toward another alien (both phase out on contact).
- Alcoves hide the player from guards.
- Vertical-scrolling camera, level fly-through (tap to skip), zoom-out toggle, edge
  indicators for off-screen treasure, three-star scoring, saved progress, level select.
- End beat: aliens cry, the player celebration shrinks from world 1 to 6, greedy ship line (ship messages are kept rare: arrival on 1-1, point live, level end, when caught), then the result panel. Last level of a world shows a departure placeholder and
  a "learn more >" card.

## Choices I made where the doc was open

- Engine Godot 4.3, viewport 1280x720, 64 px tiles, 20x11 visible, landscape.
- Enthrall limits: 3 charges per level, no cooldown. Override per level with `charges: N`.
- Star 3 needs all bonus relics. A level with no relics needs 80% of par instead.
- Workers only carry treasure within 5 steps of them, then walk it back to where they started.
- A trapped alien climbs out after 3.5 s, or 0.6 s if another alien stands above it.
- The player can climb out of a hole with Up (a classic trap would be too harsh on phones).
- Guard leash is 6 tiles around the nearest nursery and is drawn as a faint circle
  (`Game.show_leash`).
- Levels unlock in order: finishing a level (any stars) opens the next one, across worlds. The level select has a Continue button and an "Unlock all levels (testing)" switch (saved with progress, off by default).
- Pause: the Pause button or Esc during play (also when the app loses focus) opens Resume / Restart / Zoom / Level select.

## Guard types

Set by the letter in the level file. Uppercase falls into holes, lowercase is wary and
waits for a hole to refill instead of stepping over it.

| Letters | Behaviour |
| --- | --- |
| `G` / `g` | Patrol: wanders near its nursery, chases inside the 6-tile leash |
| `K` / `k` | Sentry: holds its post, chases inside 5 tiles, then walks back |
| `T` / `t` | Tracker: no leash, chases anywhere once you are visible (not in an alcove) |

Placeholder looks: gold, blue and red helmets; wary guards get a white ring. Sample: `w2_02`.

## Helping out of holes

A trapped alien climbs out alone after 3.5 s, or in 0.6 s if another alien is standing idle
directly above it. Idle workers now walk over and stand there on purpose, but only if they
can arrive before the alien would escape anyway, and only one worker goes per trapped alien.
A helper steps aside just before the trapped alien climbs out, so it does not drop into the
hole. A freed worker then goes on to help the next one, so rescues cascade. Aliens can walk
across the heads of trapped aliens, so a 2-wide pit (two adjacent holes) can be crossed. Guards help only if
they happen to be standing there. Workers avoid open holes, so only guards (uppercase `G`,
`K`, `T`) tend to fall in.

## World mechanics

- **Tides (world 4).** Header `tide: <rows> <period> <high>`, for example `tide: 3 18 5`
  floods the bottom 3 rows for 5 s of every 18 s, with a 2 s rising warning first. Anyone
  below the line when it goes high is swept: aliens phase out and respawn on dry ground, and
  the player is pulled out. A dotted wave line marks the tide height. Sample: `w4_01`.
- **Weapons (world 5, or `weapons: on`).** A guard in its zone, level with you and 2 to 5
  tiles away with a clear shot, winds up for 0.7 s (visible) and fires. Patrol and tracker
  guards throw a net that pins you for 1.3 s; sentries use a sling that knocks you back a
  tile, or down a rung on a ladder. 3 s between shots, never lethal. Sample: `w5_01`.
- **Alarm shrines (`R`).** Lifting a treasure within `shrine_radius` (default 10) of a
  shrine rings it for 6 s. Nearby aliens, workers included, walk to where it was lifted.
  Sample: `w6_01`.
- **Chains (world 6, or `chains: on`).** An alien stuck behind a one-tile ledge asks a nearby
  idle alien to brace at the foot of it. The helper crouches, the climber steps onto its
  shoulders and over, then the helper is released (or after 6 s). Works for guards chasing you
  and for aliens answering a shrine. Only one-tile ledges for now, no stacking. Sample: `w6_02`.

## Not built yet

The optional "optimisation tips" layer, audio, real level content for worlds 4 to 6
(24 to 60 rows), arrival and departure shots, learn-more tiers and sources, and the
stacked (two-tile) chains. Treasure types, clothing-by-role and the upgrade
question are still open in the doc.

## Checking levels

```bash
godot --headless --path . --script res://tools/validate.gd
godot --headless --path . --script res://tools/validate.gd -- levels/w1_02.txt
```

Checks row widths, unknown characters, one `P`, exactly one rendezvous point `E` that is reachable, doors without
plates, guards without a nursery, unreachable treasure or relics, and whether the level can be solved. It reports "solvable without digging" or "needs digging".
Reachability is optimistic (holes never refill, doors count as open when an alien and a plate
exist), so a pass means "not obviously broken", not "solved". Exit code 1 on any error.

## Adding your art

Put PNGs in `assets/world<N>/<name>.png` (checked first) or `assets/common/<name>.png`.
Anything missing falls back to the placeholder. Tiles are 64x64.

`tile_dig`, `tile_solid`, `tile_ladder`, `tile_bar`, `tile_door`, `tile_plate`,
`tile_alcove`, `hole_1` (digging), `hole_2` (open), `hole_3` (shrinking), `treasure`,
`relic`, `nursery`, and actor sprites `player_<anim>` and `alien_<anim>` where anim is
one of idle, run, climb, fall, hang, dig, zap, trapped (a missing anim falls back to
`player_idle` or `alien_idle`). Actors are 64x64 with the feet at the bottom centre, and
are flipped by facing. Empty pedestals, children, crying and phase-out sprites are
placeholders for later.

For export, include `*.txt` in the export filter so the level files ship.

## Layout

- `scripts/level.gd`: grid, holes, rules, camera, drawing
- `scripts/actor.gd`, `player.gd`, `alien.gd`: movement and AI
- `scripts/hud.gd`, `touch_controls.gd`, `menu.gd`: UI
- `scripts/game.gd` (autoload): progress, input actions, scene changes
- `scripts/worlds.gd`: per-world palette and text
- `levels/`: level files

## Tuning

Pause > Tuning has live sliders for speeds, dig time, hole life, escape time, enthrall duration, guard leash and weapon timing. Changes apply at once and are saved to `user://tuning.json` (only values that differ from the defaults). The defaults live in `scripts/defs.gd`; copy the numbers you like back there when you are happy.

## Audio

`scripts/sfx.gd` (autoload `Sfx`) makes every sound at runtime as a placeholder, so there are no audio files yet. To replace one, drop a file named after it into `assets/audio/` (`.ogg`, `.wav` or `.mp3`). Sound names: click, dig, refill, collect, relic, live, trapped, phase_out, phase_in, enthrall, net, sling, hit, shrine, tide_warn, tide_rise, door, caught, beam, jingle, cry, help. Music is `assets/audio/music_w1.ogg` to `music_w6.ogg` (looping); otherwise a generated bed plays, thinner and slower by world 6. At level end the jingle plays, then the music ducks out while the aliens cry. Music and effects volume sliders are in the pause menu and are saved to `user://audio.json`. Sounds from aliens fade with distance from the player.

## Arrival and departure shots

Level 1 of every world opens with an arrival shot (full colour, lit, ship descending) and the last level of a world closes with a departure shot (same view at about 40% saturation, dig scars, empty pedestals, lights out, no explosions) before the result panel and its "learn more" link. Both are drawn in code by `scripts/bookend.gd` and are skippable by tap after about a second. World 6's departure also shows the "before" as an inset. To use real art, add `assets/world<N>/arrival.png` and `departure.png`. Tests and tools can set `Game.skip_bookends = true`.

## Font

The HUD uses Geo (SIL Open Font License, copy in `assets/fonts/`) with wider letter spacing, set by `Game.FONT_SPACING`. It is applied through a theme on the HUD root (`scripts/hud.gd`), so the level select, the "learn more" card and the in-level touch buttons keep the default font.

## Artifacts and scoring

Each level has one or two **special artifacts** (`*`, a larger haloed star, 500 points): they are the target the ship briefs you on, and taking them all makes the beam-up point live. The level also has several **common artifacts** (`$`, small gems, 100 points each) that only score points. Stars: 1 escape, 2 under par, 3 every common artifact taken as well as under par (levels with no commons use 80% of par instead). The validator requires at least one special, warns above two or with no commons, and checks that all of them are reachable.

## Learn-more cards

After the departure shot of each world's last level, a quiet "Is this fictional? Learn more >" link opens a quick, playful card ("Of course rayguns and interplanetary travel are fictional (for now), but..." plus two or three plain sentences). Its "Tell me more >" button opens the longer card with the full story and source links. The text is in `scripts/worlds.gd` (`case_tease`, `case_short`, `case_story`, `case_links`). The facts were checked against search summaries of the linked pages in December 2026, and some claims are phrased loosely where sources disagree (for example who first found Potosi's silver, or the exact dates of the Yuanmingyuan fire). Read each source in full before shipping.

## Crying beat

When the player is beamed up, a random half to all of the aliens cry (kneeling, or face in hands), one of the others walks over to comfort a crier on its row, and the village shrine at the top of the screen shows one empty slot that differs from the last time. It lasts 2.4 s and cannot be skipped. The shrine is a placeholder overlay for now.

## World 1 levels

World 1 now has all ten levels (`levels/w1_01.txt` to `w1_10.txt`), following the doc's structure: 1 to 3 teach walking, bars and the dig beam, 4 to 8 combine them (digging down through floors, a pit to trap a guard, ladders up, a tracker, two rooms linked by a bar), 9 is a harder two-room puzzle with a trap, and 10 is a tall four-floor finale with two special artifacts. All pass the validator. Par times and guard placement are first guesses and need play-testing. Ladders must extend one cell above each floor they pass through, or the validator reports the top as unreachable.

## Design docs integration (Dec 2026)

The puzzle schema and build handoff brief were merged into the build. Decisions:

- **Speeds:** player 5 tiles/s, guards 3 tiles/s, bars 60% of running speed (3 tiles/s for the player, 1.8 for guards). Hole life 6 s, guard respawn 1.5 s at their post with a shimmer marker. All still tunable in the Tuning panel.
- **Guard types:** Hunter (`T`/`t`, always knows where you are, alcoves do not hide you), Patroller (`Q`/`q`, shuttles along its corridor, chases on sight within 6 tiles, then returns), Warden (`G`/`g`, tied to its nursery by a leash) and Sentry (`K`/`k`, a stationary warden). Uppercase falls into holes, lowercase is wary. Alcoves hide you from Patrollers, Wardens and Sentries only.
- **Guards help each other:** when the player is more than 6 tiles from a trapped guard, a free guard within 4 tiles walks over and helps it out. Workers (`A`) are scenery: they wander, and a worker the player runs past is knocked flat for a moment, with no effect on play.
- **Weapons are shelved:** no nets or slings. The `weapons: on` header still enables the old code for experiments.
- **Ramps:** `/` and `\` are steep (45 degrees, 1.41x travel time), `1 2` rise to the right and `3 4` rise to the left (shallow, about 27 degrees, 1.12x). They are walkable, diggable only while facing downhill, and block sight. First used in `w1_05` (shallow) and `w2_03` (steep). Hunter pathfinding stays simple and greedy: it does not weigh slope cost (decided).
- **Levels:** the doc's two teaching puzzles are appended as `w1_11` and `w1_12` (the buried treasure was dropped). Levels may be any height.

### Analyzer

`tools/analyze.gd` is the first version of the solver and classifier from the schema doc:

```bash
godot --headless --path . --script res://tools/analyze.gd
```

It builds a movement graph per level and reports map class (M0/M1/M2), flow class (O0/O1/Ox from strongly connected components), guard class (G0 to G4 from the F, S and R tests), chokes, an estimated chain count, the fastest route and a suggested par, and d, t, m and D with a tier report card. It writes `LEVEL_REPORT.md` and `levels/hints.json`; after three catches on a level the game shows that level's hint. It is a heuristic: digs are permanent, guard helping is ignored, and chains are estimated by banning one technique at a time. Respawn gets one cheap check: it flags a guard whose post is within 3 tiles of the fastest route. It is deliberately simple.

Not built yet: vault puzzles, the alien exposure ladder, Hunter slope-cost pathfinding, and any of the plate/door and sensor checks beyond treating doors as open.

## Levels and vaults

Every world has 10 main levels plus 2 optional vaults (files `w<N>_11` and `w<N>_12`). A vault unlocks when the world's 10 main levels hold 20 stars (`Game.VAULT_STARS`). Vaults are not part of the linear unlock chain, never trigger the departure shot, and the level after a vault is the next vault or the menu.

Hand-made: `w1_01` and `w1_02` (the doc's teaching puzzles), `w2_01` to `w2_03`, `w3_02`, `w4_01`, `w5_01`, `w6_01` and `w6_02`. The other 62 were produced by `tools/gen_levels.py`: it stacks floors joined by ladders and diggable sections, then adds bars, hills, alcoves, nurseries, guards, shrines and tides per the table at the top of that file. It writes six seeded candidates per level, `tools/analyze.gd` scores them, and `pick` keeps the best (solvable, sensible guard class, a real route). Pars are 2 x the fastest route + 10 s. To change a generated level, edit the file by hand and rerun the validator and analyzer; to regenerate, edit the spec in `gen_levels.py` (this overwrites the level files).

These are first drafts. They pass the validator (72 levels, 0 errors) and every level loads and runs, but nobody has played them. Expect to tune pars, guard counts and difficulty after play-testing. Known gaps: the generator does not build plate/door puzzles, so alien-only doors appear only in `w3_02`; wardens in `w3_04` and `w4_06` have no nursery; tide levels are not checked against the tide timing.
