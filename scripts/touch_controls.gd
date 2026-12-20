class_name TouchControls
extends CanvasLayer
## Thumb controls: movement on the left, dig and enthrall on the right.
## Each button fires an Input action, so keyboard and touch share one path.
## On desktop the mouse emulates touch (see project.godot).

class BtnVisual extends Node2D:
	var label := ""
	var radius := 55.0
	var btn: TouchScreenButton

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var pressed := btn != null and btn.is_pressed()
		draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, 0.32 if pressed else 0.12))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(1, 1, 1, 0.5), 3.0)
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(-radius, 9), label, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 24, Color(1, 1, 1, 0.9))


var _btns := {}
var _has_zap := false


func setup(world: int) -> void:
	layer = 8
	_add("move_left", "<", 52.0)
	_add("move_right", ">", 52.0)
	_add("move_up", "^", 52.0)
	_add("move_down", "v", 52.0)
	_add("dig_left", "DIG <", 58.0)
	_add("dig_right", "DIG >", 58.0)
	if world >= 3:
		_add("enthrall", "ZAP", 52.0)
		_has_zap = true
	get_viewport().size_changed.connect(_layout)
	_layout()


func _add(action: String, label: String, r: float) -> void:
	var b := TouchScreenButton.new()
	var s := CircleShape2D.new()
	s.radius = r
	b.shape = s
	b.action = action
	b.passby_press = true
	b.shape_visible = false
	var v := BtnVisual.new()
	v.label = label
	v.radius = r
	v.btn = b
	b.add_child(v)
	add_child(b)
	_btns[action] = b


func _place(action: String, p: Vector2) -> void:
	var b: TouchScreenButton = _btns[action]
	b.position = p


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var l := Vector2(190.0, vp.y - 170.0)
	_place("move_left", l + Vector2(-92, 0))
	_place("move_right", l + Vector2(92, 0))
	_place("move_up", l + Vector2(0, -88))
	_place("move_down", l + Vector2(0, 88))
	var r := Vector2(vp.x - 190.0, vp.y - 150.0)
	_place("dig_left", r + Vector2(-80, 20))
	_place("dig_right", r + Vector2(80, 20))
	if _has_zap:
		_place("enthrall", r + Vector2(0, -80))
