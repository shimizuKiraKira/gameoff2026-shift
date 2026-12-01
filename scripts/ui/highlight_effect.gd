class_name HighlightEffect
extends Node2D
## 全局「高亮组件」：一团会呼吸的柔光，始终罩在当前可以操作的那件东西上。
## 由 LevelDirector 挂到 root 并 attach 目标，关卡与预制体都不知道它存在。
## 无硬边、无描边、无箭头 —— 只是一点点「这里更亮」的暗示。

const HOVER_ALPHA := 0.20

var _target: Node2D = null
var _radius: float = 130.0
var _alpha: float = 0.0
var _t: float = 0.0
var _halo: Sprite2D = null
var _tw: Tween = null
## 这一件东西自己的强度倍率（由交互的 hint_alpha_scale() 给）。
## 书桌那种「中间本来就亮、桌面又是浅色纸」的关要压低它 ——
## 柔光叠在浅底上会直接烧成一片白，摆在上面的原料反而糊掉。
var _scale: float = 1.0


func _ready() -> void:
	z_index = 6
	_halo = Sprite2D.new()
	_halo.texture = ArtAssets.tex(ArtAssets.FX_GLOW)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo.material = mat
	_halo.modulate = Color(1.0, 0.97, 0.90, 0.0)
	add_child(_halo)
	visible = false


func attach(target: Node2D) -> void:
	_target = target
	_scale = 1.0
	if target != null and target.has_method("hint_radius"):
		_radius = float(target.call("hint_radius"))
	if target != null and target.has_method("hint_alpha_scale"):
		_scale = maxf(0.0, float(target.call("hint_alpha_scale")))
	visible = true
	_tween_alpha(1.0, 1.0)


func detach() -> void:
	_target = null
	_tween_alpha(0.0, 0.7)


func _tween_alpha(to_alpha: float, dur: float) -> void:
	# 同一个属性只允许一条补间活着：淡出还没走完就 attach 下一件时，
	# 旧的 finished 回调会把刚亮起来的光晕又按灭
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(_set_alpha, _alpha, to_alpha, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if to_alpha <= 0.001:
		_tw.finished.connect(func() -> void:
			if _alpha <= 0.001:
				visible = false)


func _set_alpha(v: float) -> void:
	_alpha = v


## 立刻把柔光给到指定强度，不留淡入。
## 用在「演出收尾的那一帧就要交到玩家手里」的解锁：attach() 那 1 秒淡入
## 会让刚收掉的气泡与亮起来的道具之间多出一段看得见的等待。
func force_alpha(v: float) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_set_alpha(clampf(v, 0.0, 1.0))
	visible = _alpha > 0.001
	if _halo != null:
		_halo.modulate.a = _alpha * HOVER_ALPHA * _scale


func _process(delta: float) -> void:
	_t += delta
	if _target != null and is_instance_valid(_target):
		if _target.has_method("hint_center"):
			global_position = _target.call("hint_center")
		else:
			global_position = _target.global_position

	var breath: float = 0.82 + 0.18 * Vfx.breathe(_t, 0.22)
	var k: float = (_radius * 2.6) / 256.0
	_halo.scale = Vector2.ONE * k * (1.0 + 0.05 * breath)
	_halo.modulate.a = _alpha * HOVER_ALPHA * _scale * breath
