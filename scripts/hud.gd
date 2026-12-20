class_name Hud
extends CanvasLayer
## On-screen text: title, counters, edge indicators, toast, result panel.

var lv                          # the Level
var _root: Control
var _count: Label
var _time: Label
var _charges: Label
var _tide: Label
var _up: Label
var _down: Label
var _toast: Label
var _tween: Tween
var _pause_panel: Control


func setup(level) -> void:
	lv = level
	layer = 10
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = Game.ui_font()          # Geo for everything under the HUD root
	_root.theme = th
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 22)
	_root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 12)

	var title := _plain(_mk_label("%d-%d  %s" % [lv.world, lv.index, lv.data.title], 26))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_count = _plain(_mk_label("", 26))
	bar.add_child(_count)
	_charges = _plain(_mk_label("", 26))
	bar.add_child(_charges)
	_tide = _plain(_mk_label("", 26))
	bar.add_child(_tide)
	_time = _plain(_mk_label("", 26))
	bar.add_child(_time)
	bar.add_child(_mk_button("Zoom", lv.toggle_zoom))
	bar.add_child(_mk_button("Restart", lv.restart))
	bar.add_child(_mk_button("Pause", lv.toggle_pause))

	_up = _plain(_mk_label("", 28))
	_up.custom_minimum_size = Vector2(240, 0)
	_up.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_up)
	_up.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	_up.offset_top = 64.0
	_up.grow_horizontal = Control.GROW_DIRECTION_BOTH

	_down = _plain(_mk_label("", 28))
	_down.custom_minimum_size = Vector2(240, 0)
	_down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_down)
	_down.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 0)
	_down.offset_bottom = -16.0
	_down.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_down.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_toast = _mk_label("", 30)
	_toast.custom_minimum_size = Vector2(900, 0)
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_root.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 0)
	_toast.offset_bottom = -90.0
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Labels that carry numbers use the default font: Geo's digits are hard to read.
func _plain(l: Label) -> Label:
	l.add_theme_font_override("font", ThemeDB.fallback_font)
	return l


func _mk_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _mk_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func() -> void: Sfx.play("click"))
	b.pressed.connect(cb)
	return b


func refresh() -> void:
	var t: float = lv.time
	var par: float = lv.data.par
	var txt := "Target %d/%d" % [lv.special_got, lv.special_total]
	if lv.common_total > 0:
		txt += "   Pieces %d/%d" % [lv.common_got, lv.common_total]
	txt += "   Points %d" % lv.points
	_count.text = txt
	_tide.text = lv.tide_text()
	_charges.text = "Enthrall x%d" % lv.charges if lv.world >= 3 else ""
	_time.text = "%d:%02d / par %d:%02d" % [int(t) / 60, int(t) % 60, int(par) / 60, int(par) % 60]
	var e: Vector2i = lv.edge_counts()
	_up.text = ("^ %d more" % e.x) if e.x > 0 else ""
	_down.text = ("v %d more" % e.y) if e.y > 0 else ""


func toast(text: String, secs: float = 2.0) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(secs)
	_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


func show_result(stars: int, next: Vector2i, last_in_world: bool) -> void:
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var head := Label.new()
	head.text = "Level complete"
	head.add_theme_font_size_override("font_size", 36)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)

	var st := Label.new()
	st.text = "Stars  " + "*".repeat(stars) + "-".repeat(3 - stars)
	st.add_theme_font_size_override("font_size", 44)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(st)

	var pts := _plain(Label.new())
	pts.text = "Points  %d" % lv.points
	pts.add_theme_font_size_override("font_size", 28)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(pts)

	var t: float = lv.time
	var par: float = lv.data.par
	var notes := _plain(Label.new())
	notes.text = "1: escaped\n2: under par (%d:%02d), you took %d:%02d\n3: %s" % [
		int(par) / 60, int(par) % 60, int(t) / 60, int(t) % 60,
		("every piece taken (%d/%d)" % [lv.common_got, lv.common_total]) if lv.common_total > 0 else "no pieces here: finish in 80% of par",
	]
	notes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(notes)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	if next.x > 0:
		row.add_child(_mk_button("Next", Game.go_level.bind(next.x, next.y)))
	row.add_child(_mk_button("Replay", lv.restart))
	row.add_child(_mk_button("Menu", Game.go_menu))

	if last_in_world:
		# Education stays optional: one quiet link, nothing shown unless tapped.
		var link := LinkButton.new()
		link.text = "Is this fictional? Learn more >"
		link.focus_mode = Control.FOCUS_NONE
		link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		link.pressed.connect(_learn_more)
		box.add_child(link)


func show_pause(on: bool) -> void:
	if _pause_panel:
		_pause_panel.queue_free()
		_pause_panel = null
	if not on:
		return
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel = center
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var head := Label.new()
	head.text = "Paused"
	head.add_theme_font_size_override("font_size", 40)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	for item in [["Resume", lv.toggle_pause], ["Restart", lv.restart],
			["Zoom", lv.toggle_zoom], ["Tuning", show_tuning], ["Level select", Game.go_menu]]:
		var b := _mk_button(item[0], item[1])
		b.custom_minimum_size = Vector2(280, 60)
		b.add_theme_font_size_override("font_size", 26)
		box.add_child(b)
	for row in [["Music", Sfx.music_vol, Sfx.set_music_vol], ["Effects", Sfx.sfx_vol, Sfx.set_sfx_vol]]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		box.add_child(hb)
		var nl := Label.new()
		nl.text = row[0]
		nl.custom_minimum_size = Vector2(90, 0)
		nl.add_theme_font_size_override("font_size", 22)
		hb.add_child(nl)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = row[1]
		sl.focus_mode = Control.FOCUS_NONE
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(190, 36)
		sl.value_changed.connect(row[2])
		hb.add_child(sl)


## Live sliders for every feel value. Saved to user://tuning.json (only values
## that differ from the defaults), so playtest tweaks survive restarts.
func show_tuning() -> void:
	show_pause(false)
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel = center
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	var head := Label.new()
	head.text = "Tuning (applies at once, saved automatically)"
	head.add_theme_font_size_override("font_size", 26)
	box.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var sliders := {}
	for row in Game.TUNING:
		var k: String = row[0]
		var name_l := Label.new()
		name_l.text = row[1]
		name_l.add_theme_font_size_override("font_size", 20)
		name_l.custom_minimum_size = Vector2(250, 0)
		grid.add_child(name_l)
		var sl := HSlider.new()
		sl.min_value = row[2]
		sl.max_value = row[3]
		sl.step = row[4]
		sl.value = Game.tune_get(k)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(300, 36)
		sl.focus_mode = Control.FOCUS_NONE
		grid.add_child(sl)
		var val := Label.new()
		val.add_theme_font_size_override("font_size", 20)
		val.custom_minimum_size = Vector2(56, 0)
		val.text = "%.2f" % sl.value
		grid.add_child(val)
		sliders[k] = [sl, val]
		sl.value_changed.connect(func(v: float) -> void:
			Game.tune_set(k, v)
			val.text = "%.2f" % v
			Game.save_tuning())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	row.add_child(_mk_button("Reset to defaults", func() -> void:
		Game.reset_tuning()
		for k in sliders.keys():
			sliders[k][0].value = Game.tune_get(k)))
	row.add_child(_mk_button("Back", func() -> void: show_pause(true)))


## The optional card for the world's real case, in two levels: a quick, playful
## one, then (only if asked) a longer one with the story and sources.
## The village shrine during the crying beat: three pieces, and a different one
## is missing each time. Placeholder drawing.
func show_shrine() -> void:
	var missing := randi() % 3
	if missing == Game.last_missing:
		missing = (missing + 1 + randi() % 2) % 3
	Game.last_missing = missing
	var pal: Dictionary = Worlds.get_world(lv.world)
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(240, 110)
	_root.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 0)
	c.offset_top = 72.0
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.modulate.a = 0.0
	create_tween().tween_property(c, "modulate:a", 1.0, 0.8)
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(0, 6, 240, 100), Color(0.1, 0.08, 0.14, 0.75))
		c.draw_rect(Rect2(0, 6, 240, 100), Color(0.9, 0.8, 0.5, 0.6), false, 2.0)
		var cols := [pal["treasure"], pal["relic"], pal["accent"]]
		for i in 3:
			var cx := 40.0 + i * 80.0
			c.draw_rect(Rect2(cx - 22, 84, 44, 14), Color(0.55, 0.5, 0.45))
			if i == missing:
				c.draw_arc(Vector2(cx, 66), 16.0, 0.0, TAU, 20, Color(1, 1, 1, 0.25), 2.0)   # the empty place
				continue
			var col: Color = cols[i]
			if i == 0:
				c.draw_colored_polygon(PackedVector2Array([Vector2(cx, 44), Vector2(cx + 14, 64), Vector2(cx, 84), Vector2(cx - 14, 64)]), col)
			elif i == 1:
				var pts := PackedVector2Array()
				for k in 10:
					var ang := -PI * 0.5 + k * PI / 5.0
					pts.append(Vector2(cx, 64) + Vector2(cos(ang), sin(ang)) * (20.0 if k % 2 == 0 else 9.0))
				c.draw_colored_polygon(pts, col)
			else:
				c.draw_circle(Vector2(cx, 64), 14.0, col))


func _learn_more() -> void:
	var w: Dictionary = Worlds.get_world(lv.world)
	_open_card(String(w["case_title"]), "Outcome: " + String(w["case_outcome"]), func(body: VBoxContainer, close: Callable) -> void:
		var tease := _plain(Label.new())
		tease.text = String(w["case_tease"])
		tease.add_theme_font_size_override("font_size", 24)
		tease.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tease.custom_minimum_size = Vector2(680, 0)
		body.add_child(tease)
		var t := _plain(Label.new())
		t.text = String(w["case_short"])
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(680, 0)
		t.add_theme_font_size_override("font_size", 22)
		body.add_child(t)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		body.add_child(row)
		row.add_child(_mk_button("Tell me more >", func() -> void:
			close.call()
			_learn_more_long()))
		row.add_child(_mk_button("Close", close)))


func _learn_more_long() -> void:
	var w: Dictionary = Worlds.get_world(lv.world)
	_open_card(String(w["case_title"]), "Outcome: " + String(w["case_outcome"]), func(body: VBoxContainer, close: Callable) -> void:
		var t := _plain(Label.new())
		t.text = String(w["case_story"])
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(680, 0)
		t.add_theme_font_size_override("font_size", 22)
		body.add_child(t)
		var note := _plain(Label.new())
		note.text = "Sources (open any link to read more):"
		note.add_theme_font_size_override("font_size", 20)
		note.modulate = Color(1, 1, 1, 0.75)
		body.add_child(note)
		for l in w["case_links"]:
			var lb := LinkButton.new()
			lb.text = l[0]
			lb.uri = l[1]
			lb.focus_mode = Control.FOCUS_NONE
			lb.add_theme_font_override("font", ThemeDB.fallback_font)
			lb.add_theme_font_size_override("font_size", 20)
			body.add_child(lb)
		body.add_child(_mk_button("Close", close)))


## Builds a modal card: dimmed backdrop, solid panel, title and subtitle, then
## whatever fill(body, close) adds.
func _open_card(title_text: String, sub_text: String, fill: Callable) -> void:
	var layer_root := Control.new()
	_root.add_child(layer_root)
	layer_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	layer_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1B1F3A")
	sb.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := _plain(Label.new())
	title.text = title_text
	title.add_theme_font_size_override("font_size", 28)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(680, 0)
	box.add_child(title)
	var sub := _plain(Label.new())
	sub.text = sub_text
	sub.add_theme_font_size_override("font_size", 20)
	sub.modulate = Color(1, 1, 1, 0.7)
	box.add_child(sub)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	box.add_child(body)
	fill.call(body, layer_root.queue_free)
