class_name InteractOffer
extends BaseInteract
## 交互预制体 · 掌心里的那颗糖（第二关 2.5）。
##
## 和「伸手接过来」（InteractTake）的区别只有一件事：**这里没有搬运**。
## 糖本来就躺在爸爸摊开的那只手上，玩家点一下，糖就没了 —— 被拿走 / 化在指缝里，
## 没有落点、没有那条从上方落到掌心的抛物线。所以它是单独一只预制体。
##
## 爸爸那只手收不收回去、糖没了之后说什么，都不归它管：
## 它只把糖抹掉、喊一声 taken，然后等场景把话说完（reply 这个 Callable），再说 finish。
## 这样「糖消失」和「关卡结束」之间就隔着一整段台词，不会点完就切关。

## 糖被拿走了（场景用它收手、接台词）
signal taken

@export_group("Hit")
@export var hit_radius: float = 92.0

@export_group("Art")
## 本关单独放大的糖：> 0 时盖掉 InteractData.option.scale_k。
## mem07_candy.tres 是共享资源（凉亭那一关还要用 0.28 的小糖），
## 所以「掌心里的糖按示意图放大到原尺寸」只在这一份实例上生效。
@export var art_scale: float = -1.0

@export_group("Vanish")
## 糖消失用多久：先轻轻胀一下，再化掉 —— 不是「啪」地隐藏
@export var vanish_duration: float = 0.42
## 胀到多大
@export var vanish_swell: float = 1.18

## 场景在 _ready 里塞进来的「把话说完」协程。为空 = 点完立刻完成。
var reply: Callable = Callable()

var _item: Sprite2D = null
var _scale_k: float = 1.0
var _taken: bool = false
var _busy: bool = false
var _hover_k: float = 0.0


func _on_ready() -> void:
	_item = get_node_or_null("Item") as Sprite2D
	if _item == null or data == null:
		return
	var opts := data.option_list()
	if opts.is_empty():
		return
	var tex := Stage2Assets.tex(opts[0].art_id)
	if tex != null:
		_item.texture = tex
	_scale_k = opts[0].scale_k
	if art_scale > 0.0:
		_scale_k = art_scale
	_item.scale = Vector2.ONE * _scale_k


func hint_center() -> Vector2:
	if _item == null:
		return global_position + hint_offset
	return _item.global_position


func _hit_test(p: Vector2) -> bool:
	if _taken or _busy or _item == null:
		return false
	return p.distance_to(_item.position) < hit_radius


func _on_process(delta: float) -> void:
	_hover_k = lerpf(_hover_k, 1.0 if hovered else 0.0, Vfx.follow(delta, 14.0))
	if _item == null or _taken:
		return
	# 悬停时轻轻提一下：整段画面是静的，这一点动静就是「这里能点」
	_item.scale = Vector2.ONE * (_scale_k * (1.0 + 0.07 * _hover_k))
	_item.position.y = sin(t * 1.4) * 1.6


func _on_press(p: Vector2) -> void:
	if not _hit_test(p):
		return
	_take()


# ---------------------------------------------------------------- 拿走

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

	# 糖：轻轻胀一下 → 化掉。不落到任何地方，因为它是被拿走的。
	if _item != null:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_item, "scale",
				Vector2.ONE * (_scale_k * vanish_swell), vanish_duration * 0.45) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(_item, "modulate:a", 0.0, vanish_duration) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(_item, "position:y", _item.position.y - 10.0, vanish_duration) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	taken.emit()
	_busy = false

	# 糖没了之后那几句（爸爸的、糖糖的）由场景念；念完才 finish
	if reply.is_valid():
		await reply.call()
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


func _apply_taken_pose() -> void:
	if _item != null:
		_item.modulate.a = 0.0
		_item.visible = false


# ---------------------------------------------------------------- 绘制

## 这里**不画任何提示圈**：掌心里的糖那么大一颗，自己再套一圈暗环会被当成
## 画面上的脏线（策划也明确要求这一场只有糖和手）。
## 「这里能点」只靠两件事：糖的呼吸、以及全局 HighlightEffect 那团加法柔光。
