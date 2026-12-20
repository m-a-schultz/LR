extends Control
## Level select. Built in code so there is no layout to maintain.


func _ready() -> void:
	Sfx.stop_music()
	Sfx.reset_duck()
	Sfx.set_paused(false)
	var bg := ColorRect.new()
	bg.color = Color("#272C54")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)

	box.add_child(_label("LOOT ROCKET", 56))
	box.add_child(_label("Working title. Placeholder art. Keys: arrows/WASD move, Z/X (Q/E) dig, Space enthrall, Tab zoom, R restart.", 18))

	var nxt := Game.first_unfinished()
	if nxt.x > 0:
		var cont := Button.new()
		cont.text = "Continue: %d-%d" % [nxt.x, nxt.y]
		cont.custom_minimum_size = Vector2(0, 64)
		cont.add_theme_font_size_override("font_size", 26)
		cont.pressed.connect(Game.go_level.bind(nxt.x, nxt.y))
		box.add_child(_spacer(6))
		box.add_child(cont)

	for w in range(1, 7):
		var info: Dictionary = Worlds.get_world(w)
		box.add_child(_spacer(10))
		box.add_child(_label("World %d: %s  (%s)" % [w, info["name"], info["kind"]], 30))
		box.add_child(_label(String(info["mechanic"]), 18))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		flow.add_theme_constant_override("v_separation", 10)
		box.add_child(flow)
		var n := Game.level_count(w)
		if n == 0:
			flow.add_child(_label("(no levels yet)", 18))
		for l in range(1, n + 1):
			var s := Game.stars_for(w, l)
			var b := Button.new()
			var open := Game.is_unlocked(w, l)
			var name := "V%d" % (l - Game.MAIN_LEVELS) if l > Game.MAIN_LEVELS else "%d" % l
			b.text = ("%s   %s" % [name, "*".repeat(s) + "-".repeat(3 - s)]) if open else "%s   locked" % name
			if l > Game.MAIN_LEVELS and not open:
				b.text = "%s   %d/%d stars" % [name, Game.world_stars(w), Game.VAULT_STARS]
			b.custom_minimum_size = Vector2(130, 64)
			b.add_theme_font_size_override("font_size", 22)
			b.disabled = not open
			b.pressed.connect(Game.go_level.bind(w, l))
			flow.add_child(b)

	box.add_child(_spacer(20))
	var cheat := CheckButton.new()
	cheat.text = "Unlock all levels (testing)"
	cheat.button_pressed = Game.unlock_all
	cheat.toggled.connect(func(on: bool) -> void:
		Game.unlock_all = on
		Game._save()
		get_tree().reload_current_scene())
	box.add_child(cheat)
	var reset := Button.new()
	reset.text = "Reset progress"
	reset.pressed.connect(func() -> void:
		Game.reset_progress()
		get_tree().reload_current_scene())
	box.add_child(reset)


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
