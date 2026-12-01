class_name InteractNgPopup
extends BaseInteract
## 二周目第三关 · 可点击的一张卡。
##
## 这是全篇唯一「交互本身出字」的地方（用户确认的破例）：
## 「妈妈在」五次、以及医生沟通里的「别让她受苦了」，都只是这张卡上的一颗按钮。
## 除了这颗按钮与那句台词，画面里其它东西仍然只有光、动作和声音 ——
## 引导环照旧无字。
##
## 它刻意做得很轻：不带动画序列、不消耗拖拽，进来、淡出、结束。
## 卡片的位置 / 大小 / 按钮比例都是场景里的导出参数，
## 因为策划书要求第三次「按钮缩小、更靠近画面下方」—— 那是演出，不是数据。

## 卡片的尺寸与中心（屏幕坐标）
@export var card_size: Vector2 = Vector2(560, 172)
@export var card_center: Vector2 = Vector2(640, 352)
## 背景压暗的程度（0 = 不压）
@export_range(0.0, 0.8, 0.01) var dim: float = 0.30
## 按钮的整体比例（第三次「妈妈在」用 0.72）
@export_range(0.3, 1.4, 0.01) var button_scale: float = 1.0
## 进来用多久、出去用多久（策划书：弹窗淡出 0.8 秒）
@export_range(0.1, 3.0, 0.05) var fade_in: float = 1.0
@export_range(0.1, 3.0, 0.05) var fade_out: float = 0.8
## 按钮要等多少秒才「能按」。
##
## 医生沟通那一张卡上，医生还在说话的时候按钮不该是可按的 ——
## 否则玩家一进来就按下去，会漏掉爸爸那句「她还有没有可能醒？」。
## 等的时候按钮画成很淡的一颗（看得见、按不动），到点了才变实。
@export_range(0.0, 40.0, 0.1) var armed_delay: float = 0.0

const BTN_SIZE := Vector2(212, 58)
const INK := Color(0.09, 0.09, 0.10)
const CARD := Color(0.972, 0.972, 0.966)
const BTN_FILL := Color(0.895, 0.895, 0.888)

var _a: float = 0.0
var _fade_tw: Tween = null
var _pressed: bool = false
var _hover: bool = false
var _arm_t: float = 0.0
var _armed: bool = true

var _line: Label = null
var _action: Label = null
var _line_key: String = ""
var _action_key: String = ""


func _on_ready() -> void:
	_line = get_node_or_null("Line") as Label
	_action = get_node_or_null("Action") as Label
	_line_key = data.prompt if data != null else ""
	_action_key = data.action_label if data != null else ""
	_a = 0.0
	modulate.a = 0.0
	_layout()
	_refresh_text()


## 卡片与两颗字都按导出参数摆好（分辨率变了也只在这里改一次）
func _layout() -> void:
	var r := _card_rect()
	if _line != null:
		_line.visible = not _line_key.is_empty()
		_line.position = r.position + Vector2(30, 26)
		_line.size = Vector2(r.size.x - 60, 62)
	if _action != null:
		var b := _btn_rect()
		_action.position = b.position
		_action.size = b.size
		_action.add_theme_font_size_override("font_size", int(24 * button_scale))
	queue_redraw()


func _card_rect() -> Rect2:
	# 没有台词的那几张卡（第一次「妈妈在」、还有「别让她受苦了」）只装一颗按钮 ——
	# 卡片就收成按钮那么高，别留一大块空白，那看起来像少画了东西。
	var h := card_size.y
	if _line_key.is_empty():
		h = BTN_SIZE.y * button_scale + 44.0
	var sz := Vector2(card_size.x, h)
	return Rect2(card_center - sz * 0.5, sz)


func _btn_rect() -> Rect2:
	var sz := BTN_SIZE * button_scale
	var r := _card_rect()
	var c := Vector2(r.get_center().x, r.end.y - sz.y * 0.5 - 22.0 * button_scale)
	return Rect2(c - sz * 0.5, sz)


func _refresh_text() -> void:
	if _line != null:
		_line.text = Loc.t(_line_key) if not _line_key.is_empty() else ""
	if _action != null:
		_action.text = Loc.t(_action_key) if not _action_key.is_empty() else ""


func _on_language_changed(code: String) -> void:
	super(code)
	_refresh_text()


# ---------------------------------------------------------------- 生命周期

func _on_unlock() -> void:
	modulate.a = 0.0
	_arm_t = 0.0
	_armed = armed_delay <= 0.0
	if _action != null:
		_action.modulate.a = 1.0 if _armed else 0.34
	_tween_alpha(1.0, fade_in)


func _on_process(delta: float) -> void:
	if not _armed:
		_arm_t += delta
		if _arm_t >= armed_delay:
			_armed = true
			if _action != null:
				_action.modulate.a = 1.0
			queue_redraw()
			return
	var over := _btn_rect().grow(8.0).has_point(mouse)
	if over != _hover:
		_hover = over
		Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)
		queue_redraw()


func _hit_test(p: Vector2) -> bool:
	return _armed and _btn_rect().grow(8.0).has_point(p)


func _on_press(p: Vector2) -> void:
	if _pressed or not _hit_test(p):
		return
	_pressed = true
	AudioDirector.play_sfx(&"ng_pick")
	cue_success()
	queue_redraw()
	_tween_alpha(0.0, fade_out)
	await get_tree().create_timer(fade_out, false).timeout
	if is_inside_tree():
		finish()


func _tween_alpha(to: float, dur: float) -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	_fade_tw = create_tween()
	_fade_tw.tween_method(_set_alpha, _a, to, maxf(dur, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_alpha(v: float) -> void:
	_a = v
	modulate.a = v
	queue_redraw()


## 按下去到淡完之前不给存档：这是一个没有 finish 的中间态
func is_resolving() -> bool:
	return _pressed


func cancel_gesture() -> void:
	pass


func hint_center() -> Vector2:
	return to_global(_btn_rect().get_center())


func hint_radius() -> float:
	return 90.0


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if _a <= 0.002:
		return
	if dim > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, dim * _a), true)
	var r := _card_rect()
	draw_rect(r.grow(6.0), Color(0, 0, 0, 0.16 * _a), true)
	draw_rect(r, Color(CARD, _a), true)
	draw_rect(r, Color(INK, 0.72 * _a), false, 1.8, true)
	var b := _btn_rect()
	var fill := BTN_FILL if not _hover else Color(0.845, 0.845, 0.838)
	var k := 1.0 if _armed else 0.34
	draw_rect(b, Color(fill, _a * k), true)
	draw_rect(b, Color(INK, (0.86 if _hover else 0.55) * _a * k), false, 1.6, true)
	if _pressed:
		draw_rect(b, Color(INK, 0.22 * _a), true)
