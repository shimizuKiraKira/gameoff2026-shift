class_name SoftSlider
extends Control
## 一条很安静的滑杆：细线 + 一点暖色 + 会呼吸的圆点。
## 没有现成素材，全部在这里画 —— 与游戏的「柔和、无硬边」保持一致。

signal value_changed(value: float)
signal drag_ended

const HEIGHT := 30.0
const PAD := 9.0

var value: float = 0.5

var _dragging: bool = false
var _hover: bool = false
var _track: StyleBoxFlat = null
var _fill: StyleBoxFlat = null


func _ready() -> void:
	custom_minimum_size = Vector2(120.0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_track = StyleBoxFlat.new()
	_track.bg_color = Color(0.45, 0.40, 0.36, 0.16)
	_track.corner_radius_top_left = 2
	_track.corner_radius_top_right = 2
	_track.corner_radius_bottom_left = 2
	_track.corner_radius_bottom_right = 2

	_fill = _track.duplicate() as StyleBoxFlat
	_fill.bg_color = Color(0.74, 0.58, 0.42, 0.68)

	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))


func set_value(v: float) -> void:
	value = clampf(v, 0.0, 1.0)
	queue_redraw()


func _on_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _track_rect() -> Rect2:
	var w: float = maxf(size.x - PAD * 2.0, 1.0)
	return Rect2(PAD, size.y * 0.5 - 2.0, w, 4.0)


func _knob_pos() -> Vector2:
	var r := _track_rect()
	return Vector2(r.position.x + r.size.x * value, size.y * 0.5)


func _set_from_x(x: float) -> void:
	var r := _track_rect()
	var v := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	if is_equal_approx(v, value):
		return
	value = v
	value_changed.emit(value)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_dragging = true
			_set_from_x(mb.position.x)
		else:
			_dragging = false
			drag_ended.emit()
		accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		_set_from_x(mm.position.x)
		accept_event()


func _draw() -> void:
	var r := _track_rect()
	draw_style_box(_track, r)
	var filled := Rect2(r.position, Vector2(r.size.x * value, r.size.y))
	if filled.size.x > 0.5:
		draw_style_box(_fill, filled)

	var p := _knob_pos()
	var glow_a: float = 0.16 if _hover or _dragging else 0.10
	draw_circle(p, 15.0, Color(1.0, 0.86, 0.60, glow_a))
	draw_circle(p, 7.0, Color(0.63, 0.48, 0.34, 0.96))
	draw_circle(p + Vector2(-1.5, -1.5), 2.2, Color(1.0, 0.98, 0.92, 0.75))
