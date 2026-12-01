class_name InteractTake
extends BaseInteract
## 交互预制体 · 伸手接过来（第二关：爸爸手里的风筝线 / 摊开掌心里的那颗糖）
##
## 东西先在上方那只手里轻轻晃；点一下，手松开、收回去，东西落到自己手上，
## 掌心亮一下（手背的创可贴 / 糖纸的反光）。没有对错，只有「接住了」。
##
## 接的是什么、落在哪、要不要亮那一下，全在场景参数与 InteractData 里；
## 两处用同一个预制体，靠数据分叉。

@export_group("Layout")
## 东西落在哪里（预制体本地坐标；场景里摆 HandBottom 时对齐到它的掌心）
@export var land_at: Vector2 = Vector2(0.0, 132.0)
## 上方那只手松开后往哪儿退、退多远
@export var hand_retreat: Vector2 = Vector2(0.0, -210.0)
## 东西悬着时的上下浮动
@export var bob: float = 5.0
## 落下来用多久
@export var fall_duration: float = 0.72

@export_group("Glint")
## 掌心那一下反光的位置（本地坐标）；场景里没摆 Glint 就自动跳过
@export var glint_offset: Vector2 = Vector2(0.0, 8.0)
## 反光出现后停留多久
@export var glint_hold: float = 1.6

@export_group("Detail")
## 接住之后才出现的小东西（手背那张胶布）；留空 = 这一场不要
@export var detail_art: StringName = &""
## 它在本地坐标的哪儿（默认落在掌心偏右下，不贴屏幕底边）
@export var detail_at: Vector2 = Vector2(76.0, 210.0)
## 比掌心反光晚多久出现
@export var detail_delay: float = 1.2

@export var hit_radius: float = 120.0

var _item: Sprite2D = null
var _hand_top: Sprite2D = null
var _glint: Sprite2D = null
var _detail: Sprite2D = null
var _item_home: Vector2 = Vector2.ZERO
var _hand_home: Vector2 = Vector2.ZERO

var _taken: bool = false
var _busy: bool = false
var _hover_k: float = 0.0
## 这一件东西的原始缩放（每帧重算会一直分配数组，也容易把 hover 放大叠加丢）
var _scale_k: float = 1.0


func _on_ready() -> void:
	_item = get_node_or_null("Item") as Sprite2D
	_hand_top = get_node_or_null("HandTop") as Sprite2D
	_glint = get_node_or_null("Glint") as Sprite2D

	if _item != null:
		if data != null:
			var opts := data.option_list()
			if not opts.is_empty():
				var tex := Stage2Assets.tex(opts[0].art_id)
				if tex != null:
					_item.texture = tex
				_scale_k = opts[0].scale_k
				_item.scale = Vector2.ONE * _scale_k
		_item_home = _item.position
	if _hand_top != null:
		_hand_home = _hand_top.position
	if _glint != null:
		_glint.position = land_at + glint_offset
		_glint.modulate.a = 0.0
		_glint.visible = false

	if not String(detail_art).is_empty():
		var tex := Stage2Assets.tex(detail_art)
		if tex != null:
			_detail = Sprite2D.new()
			_detail.name = "Detail"
			_detail.texture = tex
			_detail.position = detail_at
			_detail.modulate.a = 0.0
			_detail.z_index = 5
			add_child(_detail)


func _hit_test(p: Vector2) -> bool:
	if _taken or _busy or _item == null:
		return false
	return p.distance_to(_item.position) < hit_radius


func hint_center() -> Vector2:
	if _item == null:
		return global_position + hint_offset
	return _item.global_position


func _on_process(delta: float) -> void:
	_hover_k = lerpf(_hover_k, 1.0 if hovered else 0.0, Vfx.follow(delta, 14.0))
	if _item != null and not _taken:
		_item.position = _item_home + Vector2(0.0, sin(t * 1.25) * bob)
		_item.rotation = sin(t * 0.9) * 0.03
		_item.scale = Vector2.ONE * (_scale_k * (1.0 + 0.05 * _hover_k))
	if _hand_top != null and not _taken:
		_hand_top.position = _hand_home + Vector2(0.0, sin(t * 0.8 + 0.6) * 2.0)


func _on_press(p: Vector2) -> void:
	if not _hit_test(p):
		return
	_take()


# ---------------------------------------------------------------- 接住

func _take() -> void:
	if _taken or data == null:
		return
	_taken = true
	_busy = true
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()

	if not data.sfx_pick.is_empty():
		AudioDirector.play_sfx(data.sfx_pick)
	elif not data.sfx_open.is_empty():
		AudioDirector.play_sfx(data.sfx_open)

	# 上方那只手松开、退回去
	if _hand_top != null:
		var th := create_tween().set_parallel(true)
		th.tween_property(_hand_top, "position", _hand_home + hand_retreat, 1.05) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		th.tween_property(_hand_top, "modulate:a", 0.0, 0.95) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# 东西跟着落进掌心
	if _item != null:
		var ti := create_tween().set_parallel(true)
		ti.tween_property(_item, "position", land_at, fall_duration) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ti.tween_property(_item, "rotation", 0.0, fall_duration) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await ti.finished

	_busy = false
	if _glint != null:
		_glint.visible = true
		var tg := create_tween()
		tg.tween_property(_glint, "modulate:a", 0.85, 0.22) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tg.tween_interval(glint_hold * 0.35)
		tg.tween_property(_glint, "modulate:a", 0.30, glint_hold * 0.65) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	cue_success()
	# 手背那张胶布比掌心反光晚一点才被看见 —— 正好接上「手背上一张胶布反着光」那句
	if _detail != null:
		var td := create_tween()
		td.tween_interval(detail_delay)
		td.tween_property(_detail, "modulate:a", 0.9, 0.9) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await speak(data.line_list())
	await speak(data.tail_list())
	finish()


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return _taken and not _completed


func save_state() -> Dictionary:
	var s := super.save_state()
	s["taken"] = _taken
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_taken = bool(state.get("taken", false))
	_busy = false
	if _taken:
		_apply_taken_pose()


func _restore_solved() -> void:
	_taken = true
	_busy = false
	_apply_taken_pose()


## 已经接过来了：手收掉、东西躺在掌心、反光留着
func _apply_taken_pose() -> void:
	if _hand_top != null:
		_hand_top.position = _hand_home + hand_retreat
		_hand_top.modulate.a = 0.0
	if _item != null:
		_item.position = land_at
		_item.rotation = 0.0
	if _glint != null:
		_glint.visible = true
		_glint.modulate.a = 0.45
	if _detail != null:
		_detail.modulate.a = 0.9


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if _taken or _item == null:
		return
	var pulse: float = 0.55 + 0.35 * Vfx.breathe(t, 0.42)
	draw_arc(_item.position + Vector2(0, 6), 74.0, 0.0, TAU, 52,
			Color(1.0, 0.97, 0.88, 0.12 * pulse), 2.0, true)
