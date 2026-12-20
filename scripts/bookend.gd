class_name Bookend
extends CanvasLayer
## Arrival and departure shots. A world opens with the complex full and lit, and
## closes with the same view looted: about 40% saturation, dig scars, empty
## pedestals, lights out, no explosions. Placeholder art drawn in code.
##
## Real art: drop assets/world<N>/arrival.png and departure.png (1280x720 or any
## 16:9). If present they are shown instead of the placeholder drawing.

signal finished

const VW := 1280.0
const VH := 720.0

var world := 1
var departing := false
var pal: Dictionary
var _t := 0.0
var _done := false
var _draw_node: Control
var _lit := true
var _ext := 400.0               # how far scenery runs past the 1280 frame (0 for the inset)
var _tex: Texture2D
var _min_time := 0.9
var _dur := 4.6


func setup(w: int, depart: bool) -> void:
	world = w
	departing = depart
	pal = Worlds.get_world(w)
	layer = 30
	_dur = 5.2 if depart else 4.2
	_tex = Art.tile(w, "departure" if depart else "arrival")
	_draw_node = Control.new()
	_draw_node.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_draw_node)
	_draw_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_draw_node.draw.connect(_on_draw)
	_draw_node.gui_input.connect(_on_input)


func _process(delta: float) -> void:
	_t += delta
	_draw_node.queue_redraw()
	if _t >= _dur and not _done:
		_finish()


func _on_input(e: InputEvent) -> void:
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed)
	if press and _t >= _min_time:
		_finish()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and _t >= _min_time:
		_finish()
		get_viewport().set_input_as_handled()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


# ---- colour helpers -----------------------------------------------------

## Departure palette: about 40% of the saturation, slightly darker.
func _c(c: Color, glow := false) -> Color:
	if _lit:
		return c
	var g := (c.r + c.g + c.b) / 3.0
	var out := Color(lerpf(g, c.r, 0.4), lerpf(g, c.g, 0.4), lerpf(g, c.b, 0.4), c.a)
	return out.darkened(0.35 if glow else 0.12)


func _poly(pts: Array, col: Color) -> void:
	_draw_node.draw_colored_polygon(PackedVector2Array(pts), col)


func _rect(x: float, y: float, w: float, h: float, col: Color) -> void:
	_draw_node.draw_rect(Rect2(x, y, w, h), col)


func _circ(x: float, y: float, r: float, col: Color) -> void:
	_draw_node.draw_circle(Vector2(x, y), r, col)


func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	_draw_node.draw_line(a, b, col, w)


func _ellipse(x: float, y: float, rx: float, ry: float, col: Color) -> void:
	var pts: Array = []
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(Vector2(x + cos(a) * rx, y + sin(a) * ry))
	_poly(pts, col)


func _hill(y: float, amp: float, wl: float, col: Color, phase := 0.0) -> void:
	var pts: Array = [Vector2(-_ext, VH), Vector2(-_ext, y)]
	var x := -_ext
	while x <= VW + _ext + 20.0:
		pts.append(Vector2(x, y + sin(x / wl + phase) * amp))
		x += 20.0
	pts.append(Vector2(VW + _ext, VH))
	_poly(pts, col)


func _sky(top: Color, bottom: Color) -> void:
	var n := 14
	for i in n:
		var k := float(i) / (n - 1)
		var y0 := VH * i / n
		_rect(-_ext, y0, VW + _ext * 2.0, VH / n + 2.0, _c(top.lerp(bottom, k)))


func _alien(x: float, y: float, s: float, cloth: Color, look_up := false, kid := false) -> void:
	if kid:
		s *= 0.6
	var skin := _c(Color(0.55, 0.85, 0.75))
	_rect(x - 9 * s, y - 34 * s, 18 * s, 26 * s, _c(cloth))
	_rect(x - 8 * s, y - 10 * s, 6 * s, 10 * s, skin)
	_rect(x + 2 * s, y - 10 * s, 6 * s, 10 * s, skin)
	var hx := x + (3.0 * s if look_up else 0.0)
	_circ(hx, y - 44 * s, 11 * s, skin)
	_poly([Vector2(hx - 11 * s, y - 46 * s), Vector2(hx - 20 * s, y - 50 * s), Vector2(hx - 11 * s, y - 40 * s)], skin)
	_poly([Vector2(hx + 11 * s, y - 46 * s), Vector2(hx + 20 * s, y - 50 * s), Vector2(hx + 11 * s, y - 40 * s)], skin)
	var ey := y - (49.0 if look_up else 45.0) * s
	_circ(hx - 4 * s, ey, 1.8 * s, Color(0.1, 0.1, 0.15))
	_circ(hx + 4 * s, ey, 1.8 * s, Color(0.1, 0.1, 0.15))


func _pedestal(x: float, y: float, full: bool, gem: Color) -> void:
	_rect(x - 18, y - 22, 36, 22, _c(Color(0.55, 0.5, 0.45)))
	_rect(x - 24, y - 28, 48, 8, _c(Color(0.7, 0.65, 0.58)))
	if full:
		_poly([Vector2(x, y - 62), Vector2(x + 13, y - 44), Vector2(x, y - 28), Vector2(x - 13, y - 44)], _c(gem))


func _lamp(x: float, y: float, h: float, lit: bool) -> void:
	_line(Vector2(x, y), Vector2(x, y - h), _c(Color(0.35, 0.28, 0.2)), 5.0)
	if lit and _lit:
		_circ(x, y - h, 22.0, Color(1.0, 0.8, 0.4, 0.18))
		_circ(x, y - h, 12.0, Color(1.0, 0.85, 0.5, 0.35))
	_circ(x, y - h, 7.0, Color(1.0, 0.9, 0.6) if (lit and _lit) else _c(Color(0.3, 0.28, 0.26)))


func _ship(x: float, y: float) -> void:
	var col := Color(0.78, 0.82, 0.9)
	_ellipse(x, y, 120, 26, col)
	_ellipse(x, y - 14, 60, 22, Color(0.55, 0.75, 0.95))
	for i in 7:
		var lx := x - 90.0 + i * 30.0
		var blink := 0.6 + 0.4 * sin(_t * 4.0 + i)
		_circ(lx, y + 10, 4.0, Color(1.0, 0.95, 0.7, blink))
	if departing:
		_poly([Vector2(x - 40, y + 20), Vector2(x + 40, y + 20), Vector2(x + 90, y + 160), Vector2(x - 90, y + 160)],
				Color(1.0, 0.95, 0.75, 0.08))


# ---- drawing ------------------------------------------------------------

func _on_draw() -> void:
	var sz := _draw_node.size
	var sc := sz.y / VH
	var ox := (sz.x - VW * sc) * 0.5
	_draw_node.draw_rect(Rect2(Vector2.ZERO, sz), Color.BLACK)
	if _tex != null:
		var r := Rect2(Vector2.ZERO, sz)
		_draw_node.draw_texture_rect(_tex, r, false)
	else:
		_draw_node.draw_set_transform(Vector2(ox, 0.0), 0.0, Vector2(sc, sc))
		_lit = not departing
		_ext = 400.0
		_scene(world)
		if departing and world == 6:
			_before_inset()
		_draw_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Caption and hint.
	var font: Font = Game.ui_font()
	if _t >= _min_time + 0.6:
		var hint := "tap to continue"
		var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_draw_node.draw_string(font, Vector2(sz.x - hw - 24, sz.y - 22), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.55))
	# Fade in from black; fade out at the end.
	var fade := clampf(1.0 - _t / 0.8, 0.0, 1.0)
	fade = maxf(fade, clampf((_t - (_dur - 0.6)) / 0.6, 0.0, 1.0))
	if fade > 0.0:
		_draw_node.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, fade))


func _scene(w: int) -> void:
	match w:
		1: _w1()
		2: _w2()
		3: _w3()
		4: _w4()
		5: _w5()
		6: _w6()
	var sy := 118.0
	if not departing:
		sy = lerpf(40.0, 118.0, clampf(_t / 3.0, 0.0, 1.0))       # the ship arrives from above
	if _ext > 0.0:
		_ship(930.0, sy)


func _before_inset() -> void:
	# World 6 shows the full before alongside the after.
	_draw_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Frame in virtual coordinates: scale the scene by 0.26 into the top-left corner.
	var sz := _draw_node.size
	var sc := sz.y / VH
	var ox := (sz.x - VW * sc) * 0.5
	var k := 0.26
	var fx := 28.0
	var fy := 28.0
	_draw_node.draw_rect(Rect2(ox + (fx - 4) * sc, (fy - 4) * sc, (VW * k + 8) * sc, (VH * k + 8) * sc), Color(1, 1, 1, 0.85))
	_draw_node.draw_set_transform(Vector2(ox + fx * sc, fy * sc), 0.0, Vector2(sc * k, sc * k))
	_lit = true
	_ext = 0.0
	var was := departing
	departing = false
	_scene(6)
	departing = was
	_ext = 400.0
	_lit = false


# ---- worlds -------------------------------------------------------------

func _w1() -> void:
	_sky(Color("#9ED3EE"), Color("#EAF6EF"))
	if _lit:
		_circ(240, 150, 54, Color(1, 0.95, 0.7, 0.35))
		_circ(240, 150, 34, Color(1, 0.97, 0.78))
	_hill(400, 26, 140.0, Color("#9CCB8A"), 1.0)
	_hill(470, 34, 110.0, Color("#7DB36E"), 3.0)
	if not _lit:
		# Hills hollowed out and ringed by spoil heaps.
		for hx in [150.0, 520.0, 860.0]:
			_ellipse(hx, 440, 90, 24, _c(Color("#4A3A2A")))
			_ellipse(hx, 436, 72, 16, _c(Color("#2E2118")))
			for m in 4:
				var mx: float = hx - 105.0 + m * 70.0
				_poly([Vector2(mx - 30, 452), Vector2(mx, 424), Vector2(mx + 30, 452)], _c(Color("#C98F5B")))
	_rect(-_ext, 560, VW + _ext * 2.0, VH - 560, _c(Color("#6E9E5E")))
	for i in 5:
		var px := 120.0 + i * 230.0
		_line(Vector2(px, 560), Vector2(px, 410), _c(Color("#6B4F37")), 8.0)
		_line(Vector2(px - 40, 420), Vector2(px + 40, 420), _c(Color("#6B4F37")), 6.0)
		for j in 3:
			var cx := px - 30.0 + j * 30.0
			var sway := sin(_t * 3.0 + i + j) * (8.0 if _lit else 0.0)
			_line(Vector2(cx, 420), Vector2(cx + sway * 0.4, 450), _c(Color("#8C6A4A")), 2.0)
			_poly([Vector2(cx + sway * 0.4, 448), Vector2(cx + 7 + sway * 0.4, 464), Vector2(cx + sway * 0.4, 480), Vector2(cx - 7 + sway * 0.4, 464)],
					_c(Color("#F2C14E")) if _lit else Color(0.5, 0.5, 0.5))
			if _lit and int(_t * 2.0 + i + j) % 5 == 0:
				_draw_node.draw_arc(Vector2(cx + sway * 0.4, 464), 20.0, -2.4, -0.7, 10, Color(1, 0.95, 0.6, 0.5), 2.0)
	if _lit:
		for i in 3:
			_alien(300.0 + i * 70.0 + sin(_t * 2.0 + i) * 8.0, 640.0, 1.0, Color("#E8DCC0"), false, true)
		_alien(640, 620, 1.3, Color("#E8DCC0"))
		_alien(720, 620, 1.3, Color("#E8DCC0"))
	else:
		_alien(560, 630, 1.3, Color("#E8DCC0"), true)
		_alien(640, 630, 1.3, Color("#E8DCC0"), true)


func _w2() -> void:
	_sky(Color("#0B0E22"), Color("#14172E"))
	# Cave mouth.
	_ellipse(640, 470, 520, 380, _c(Color("#2B3A67")))
	_ellipse(640, 500, 330, 290, _c(Color("#0A0C1C")))
	if _lit:
		for i in 6:
			_ellipse(640, 520, 300 - i * 42, 260 - i * 36, Color(1.0, 0.7 + i * 0.03, 0.3, 0.1))
	_rect(-_ext, 600, VW + _ext * 2.0, VH - 600, _c(Color("#5B4B8A")))
	# Crystals.
	var spots := [140.0, 230.0, 330.0, 960.0, 1060.0, 1150.0]
	for i in spots.size():
		var cx: float = spots[i]
		var col := Color("#4DE1D0") if i % 2 == 0 else Color("#E05CC2")
		if _lit:
			_circ(cx, 580, 56, Color(col, 0.16))
			_poly([Vector2(cx - 16, 600), Vector2(cx, 520 - i % 3 * 12), Vector2(cx + 16, 600)], col)
			_poly([Vector2(cx + 8, 600), Vector2(cx + 24, 550), Vector2(cx + 36, 600)], col.lightened(0.15))
		else:
			_poly([Vector2(cx - 14, 600), Vector2(cx - 4, 584), Vector2(cx + 12, 600)], _c(Color("#2B3A67")))     # stumps
			_ellipse(cx + 40, 612, 30, 8, _c(Color("#14172E")))                                                  # scars
	if _lit:
		_alien(600, 640, 1.2, Color("#8A95D6"))
		_alien(680, 640, 1.2, Color("#8A95D6"), false, true)
	else:
		# Only the ship's lights: a cone and a few lamps along the rock.
		_alien(640, 640, 1.2, Color("#8A95D6"), true)
		_poly([Vector2(870, 150), Vector2(990, 150), Vector2(1120, 640), Vector2(760, 640)], Color(1, 0.95, 0.75, 0.07))


func _w3() -> void:
	_sky(Color("#183C2D"), Color("#F29E4C") if _lit else Color("#4A5A4E"))
	for i in 7:
		var tx := 60.0 + i * 190.0
		_rect(tx - 14, 80, 28, 480, _c(Color("#3B2A1A")))
		_circ(tx, 90, 110, _c(Color("#1F4D3A")))
	_rect(-_ext, 560, VW + _ext * 2.0, VH - 560, _c(Color("#3A2B1B")))
	for i in 3:
		var hx := 230.0 + i * 330.0
		_rect(hx - 60, 400, 120, 90, _c(Color("#C69C6D")))
		_poly([Vector2(hx - 80, 400), Vector2(hx, 340), Vector2(hx + 80, 400)], _c(Color("#8A6238")))
		_rect(hx - 8, 490, 6, 70, _c(Color("#5B3F26")))
		_rect(hx + 40, 490, 6, 70, _c(Color("#5B3F26")))
		_rect(hx - 20, 420, 40, 70, _c(Color("#20140B")))
		if _lit:
			_poly([Vector2(hx, 432), Vector2(hx + 9, 450), Vector2(hx, 468), Vector2(hx - 9, 450)], Color("#F29E4C"))
		# Lantern string.
		for j in 4:
			var lx := hx - 90.0 + j * 60.0
			_circ(lx, 380 + sin(j * 1.7) * 6.0, 9.0, Color(1.0, 0.85, 0.5) if _lit else _c(Color(0.35, 0.3, 0.28)))
			if _lit:
				_circ(lx, 380, 24.0, Color(1.0, 0.8, 0.4, 0.2))
	if _lit:
		for i in 4:
			_alien(180.0 + i * 300.0 + sin(_t * 2.5 + i) * 14.0, 650.0, 1.0, Color("#E8644A"), false, true)
	else:
		for i in 6:
			_alien(480.0 + i * 54.0, 640.0 + (i % 2) * 14.0, 1.1, Color("#E8644A"), true, i % 3 == 0)


func _w4() -> void:
	_sky(Color("#1D4E89"), Color("#F4A582") if _lit else Color("#6B7B8C"))
	_rect(-_ext, 470, VW + _ext * 2.0, VH - 470, _c(Color("#1D4E89")).darkened(0.1))
	for i in 3:
		var ty := 380.0 + i * 64.0
		var tx := -_ext + i * 160.0
		_rect(tx, ty, 700.0 - i * 120.0 + _ext, 64, _c(Color("#D9C28F")))
		_rect(tx, ty, 700.0 - i * 120.0 + _ext, 8, _c(Color("#A89060")))
	_rect(560, 560, 760, 22, _c(Color("#8A7556")))               # quay
	for i in 5:
		_lamp(600.0 + i * 140.0, 560, 70, true)
	if _lit:
		for i in 2:
			var bx := 700.0 + i * 300.0
			var bob := sin(_t * 1.5 + i) * 4.0
			_poly([Vector2(bx - 60, 620 + bob), Vector2(bx + 60, 620 + bob), Vector2(bx + 40, 650 + bob), Vector2(bx - 40, 650 + bob)], Color("#2A9D8F"))
			_line(Vector2(bx, 620 + bob), Vector2(bx, 540 + bob), Color("#E9D8A6"), 4.0)
			_poly([Vector2(bx, 545 + bob), Vector2(bx + 40, 610 + bob), Vector2(bx, 610 + bob)], Color("#F4F1EC"))
		_alien(960, 550, 0.9, Color("#2A9D8F"))
	else:
		for i in 7:
			_ellipse(60.0 + i * 95.0, 420.0 + (i % 3) * 64.0 + 18.0, 26, 8, _c(Color("#4A3F28")))   # dig holes
		_alien(900, 550, 0.9, Color("#2A9D8F"), true)


func _w5() -> void:
	_sky(Color("#2B1838"), Color("#C98B73") if _lit else Color("#5C4A56"))
	# Arcade.
	_rect(120, 330, 1040, 170, _c(Color("#E0CFBC")))
	for i in 8:
		var ax := 160.0 + i * 125.0
		_rect(ax, 360, 80, 140, _c(Color("#2A2630")))
		_ellipse(ax + 40, 360, 40, 36, _c(Color("#2A2630")))
		if _lit:
			_rect(ax + 10, 380, 60, 110, Color(1.0, 0.82, 0.5, 0.75))
			_ellipse(ax + 40, 380, 30, 24, Color(1.0, 0.82, 0.5, 0.75))
	if not _lit:
		for i in 3:
			var dx := 300.0 + i * 280.0
			_poly([Vector2(dx, 380), Vector2(dx + 36, 392), Vector2(dx + 36, 500), Vector2(dx, 500)], _c(Color("#B49E86")))   # doors hanging open
		_line(Vector2(1010, 330), Vector2(1030, 250), Color(0.6, 0.6, 0.62, 0.35), 10.0)                                 # thin smoke
		_line(Vector2(1030, 250), Vector2(1010, 170), Color(0.6, 0.6, 0.62, 0.22), 14.0)
	# Pool and gardens.
	_rect(-_ext, 500, VW + _ext * 2.0, VH - 500, _c(Color("#3E5A3A")))
	_rect(220, 540, 840, 80, _c(Color("#1F7A83")))
	if _lit:
		for i in 8:
			var ax := 160.0 + i * 125.0
			if ax > 215.0 and ax < 1000.0:
				_rect(ax + 10, 550, 60, 50 + sin(_t * 2.0 + i) * 4.0, Color(1.0, 0.82, 0.5, 0.25))
		for i in 26:
			var fx := 20.0 + i * 50.0
			_circ(fx, 640.0 + (i % 3) * 18.0, 7.0, [Color("#E8B4A0"), Color("#F2D08A"), Color("#9CC7D6")][i % 3])
	else:
		for i in 9:
			_ellipse(60.0 + i * 140.0, 650.0 + (i % 2) * 20.0, 36, 9, _c(Color("#2A2630")))    # trampled beds
		_alien(1140, 650, 1.0, Color("#E8B4A0"), true)


func _w6() -> void:
	_sky(Color("#1A1030"), Color("#6A3A5A") if _lit else Color("#3A3040"))
	_hill(470, 14, 220.0, _c(Color("#1B1426")), 0.5)
	# Stepped temple.
	for i in 5:
		var w := 760.0 - i * 120.0
		_rect(640 - w * 0.5, 330 + i * 56, w, 56, _c(Color("#C9A77C")).darkened(i * 0.04))
		_rect(640 - w * 0.5, 330 + i * 56, w, 6, _c(Color("#E8B94A")) if _lit else _c(Color("#8E7249")))
	for i in 4:
		_rect(500.0 + i * 90.0, 250, 26, 80, _c(Color("#E0CFBC")))
	_rect(480, 236, 330, 16, _c(Color("#C9A77C")))
	if _lit:
		_circ(640, 300, 110, Color(1.0, 0.8, 0.4, 0.18))
		_circ(640, 300, 60, Color(1.0, 0.85, 0.5, 0.25))
	_pedestal(640, 330, _lit, Color("#E8B94A"))
	if not _lit:
		for i in 6:
			_ellipse(420.0 + i * 90.0, 450.0 + (i % 2) * 40.0, 24, 7, _c(Color("#1B1426")))   # scars on the steps
	_rect(-_ext, 610, VW + _ext * 2.0, VH - 610, _c(Color("#241830")))
	if _lit:
		for i in 7:
			_alien(420.0 + i * 70.0, 640.0, 1.0, Color("#A63D40"), false, i % 3 == 0)
	else:
		_alien(640, 650, 1.2, Color("#A63D40"), true)
