class_name SpeechBubble
extends Node2D
## 指尖旁边那只小手绘气泡：一句很短的话 + 一条指着目标的小尾巴。
##
## 只负责「出现 / 消失」，说完之后发生什么由交互自己决定 ——
## 所以它可以被任何预制体复用（晾衣架上说了声「哎呀」，别处也一样用）。

## 气泡本体（本地坐标，节点摆在气泡中心附近）
@export var body: Rect2 = Rect2(-100.0, -94.0, 200.0, 116.0)
## 尾巴尖端（本地坐标）—— 一般正好指着指尖
@export var tail_tip: Vector2 = Vector2(56.0, 74.0)
## 尾巴在气泡下沿的宽度（中心 ± 这个值）
@export var tail_half: float = 20.0
@export var wobble: float = 2.4
@export var shape_seed: float = 2.3
@export var fill: Color = Color(1.0, 0.995, 0.97, 0.97)
@export var ink: Color = Color(0.30, 0.26, 0.22, 0.88)

var _key: String = ""
var _tw: Tween = null

@onready var label: Label = get_node_or_null("Text")


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	Loc.language_changed.connect(_on_language_changed)
	queue_redraw()


## 冒出来（先小后大，有一点回弹）
func pop(key: String, dur: float = 0.30) -> void:
	_key = key
	if label != null:
		label.text = Loc.t(key)
	visible = true
	_kill_tween()
	scale = Vector2.ONE * 0.68
	modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, dur * 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, dur * 1.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw = tw


## 收起来（收的时候往下缩一点，像被咽回去）
func dismiss(dur: float = 0.26) -> void:
	if not is_showing():
		visible = false
		return
	_kill_tween()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector2.ONE * 0.9, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw = tw
	# 等计时器而不是等补间：补间被 pop 顶掉时 finished 不会来
	await get_tree().create_timer(dur, false).timeout
	if _tw == tw:
		visible = false


func hide_now() -> void:
	_kill_tween()
	visible = false
	modulate.a = 0.0


func is_showing() -> bool:
	return visible and modulate.a > 0.02


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null


func _on_language_changed(_code: String) -> void:
	if label != null and not _key.is_empty():
		label.text = Loc.t(_key)


func _draw() -> void:
	var bottom := body.end.y
	var tail := PackedVector2Array([
		Vector2(tail_tip.x - tail_half, bottom - 5.0),
		tail_tip,
		Vector2(tail_tip.x + tail_half, bottom - 5.0),
	])

	var blob := Art.wobble_rrect(body, 26.0, wobble, shape_seed, 16.0)
	draw_colored_polygon(blob, fill)
	var closing := blob.duplicate()
	closing.append(blob[0])
	draw_polyline(closing, ink, 3.0, true)

	# 尾巴后画：先用同色填掉底边那一小段，再只描两条斜边 —— 接缝处不留横线
	# tail_half <= 0 = 这只气泡不画尾巴（它整个身子就压在目标上，不需要指）
	if tail_half > 0.5:
		draw_colored_polygon(tail, fill)
		draw_line(tail[0], tail[1], ink, 3.0, true)
		draw_line(tail[1], tail[2], ink, 3.0, true)
