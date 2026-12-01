class_name InteractSwitch
extends BaseInteract
## 交互预制体 · 开关
##
## 只做一件事：点一下，把它按下去。
## 这一关里它是台灯开关 —— 但预制体自己不知道；它只知道「按下去之后要黑一下」，
## 真正的光（房间泛白、灯光变冷）由关卡自己的景去演。
##
## 为什么不用 InteractTouch：那一个是「先举起来、再开盖」的两步式，
## 台灯只有一个动作，多出来的第一步会让玩家对着开关点两次却看不出发生了什么。

@export var hit_radius: float = 74.0
## 拨杆按下去的位移与角度
@export var lever_travel: Vector2 = Vector2(0.0, 12.0)
@export var lever_tilt: float = 0.30
## 按下去之后等多久再算完成（把「灯灭」那一下留给画面）
@export var settle_time: float = 0.55

var _plate: Sprite2D = null
var _lever: Node2D = null
var _k: float = 0.0
var _resolving: bool = false


func _on_ready() -> void:
	_plate = get_node_or_null("Plate") as Sprite2D
	if _plate != null:
		_plate.texture = Stage3Assets.tex(Stage3Assets.SWITCH)
	_lever = get_node_or_null("Lever") as Node2D


func _on_process(_delta: float) -> void:
	if _lever != null:
		_lever.position = lever_travel * _k
		_lever.rotation = lever_tilt * _k


func _hit_test(p: Vector2) -> bool:
	if _resolving:
		return false
	return p.length() <= hit_radius


func _on_press(p: Vector2) -> void:
	if _resolving or not _hit_test(p):
		return
	_press()


func _press() -> void:
	_resolving = true
	unlocked = false
	hide_prompt()
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	AudioDirector.play_sfx(&"switch")

	var tw := create_tween()
	tw.tween_property(self, "_k", 1.0, 0.16) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished

	announce_answered(&"off")
	cue_success()
	await get_tree().create_timer(settle_time, false).timeout
	if data != null:
		await speak(data.line_list())
	finish()


func save_state() -> Dictionary:
	var s := super.save_state()
	s["k"] = _k
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_k = float(state.get("k", 0.0))
	_resolving = false
	if _lever != null:
		_lever.position = lever_travel * _k
		_lever.rotation = lever_tilt * _k


func _restore_solved() -> void:
	_k = 1.0
	_resolving = false
	if _lever != null:
		_lever.position = lever_travel * _k
		_lever.rotation = lever_tilt * _k


func is_resolving() -> bool:
	return _resolving


func _draw() -> void:
	_draw_lever()
	if not is_live() or _resolving:
		return
	var a: float = 0.10 + 0.05 * Vfx.breathe(t, 0.34)
	draw_arc(Vector2.ZERO, hit_radius, 0.0, TAU, 48, Color(1.0, 0.97, 0.88, a), 2.0, true)


## 拨杆：一小块圆角塑料，按下去时往下走一点、同时低头
func _draw_lever() -> void:
	var w: float = 30.0
	var h: float = 56.0
	var tilt: float = -lever_tilt * _k
	draw_set_transform(lever_travel * _k, tilt, Vector2.ONE)
	draw_colored_polygon(Art.rrect(Rect2(-w * 0.5, -h * 0.5, w, h), 9.0),
			Color(0.90, 0.89, 0.85, 0.98))
	var hi := Art.rrect(Rect2(-w * 0.5 + 4.0, -h * 0.5 + 4.0, w - 8.0, h * 0.42), 7.0)
	draw_colored_polygon(hi, Color(1.0, 1.0, 0.99, 0.55))
	var pts := Art.rrect(Rect2(-w * 0.5, -h * 0.5, w, h), 9.0)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.60, 0.58, 0.54, 0.45), 1.6, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
