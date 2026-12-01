class_name GlobalTransition
extends CanvasLayer
## 全局白转场（layer 30，永远在最上面）。
## 由 LevelDirector 实例化到 root，既不属于菜单也不属于关卡。

@onready var rect: ColorRect = $Rect

## 当前这条转场补间。新的转场一来就把旧的掐掉 —— 否则「淡出到黑」和紧跟着的
## 「一记白闪」会同时改 rect.color，谁后写谁赢，闪出来的是一块脏灰。
var _tw: Tween = null


func _ready() -> void:
	layer = 30
	set_alpha(1.0)


func set_alpha(v: float) -> void:
	var c := rect.color
	c.a = clampf(v, 0.0, 1.0)
	rect.color = c


func alpha() -> float:
	return rect.color.a


## 柔和地推到目标不透明度（无弹跳）。颜色是全篇的白。
func fade_to(target: float, dur: float) -> void:
	await fade_to_color(target, dur, Color(1.0, 1.0, 1.0))


## 换一种颜色淡入淡出。第三关收尾要压黑，才不至于把「第一次黑屏」演成白光。
## 颜色在开始推之前就换好：换色是瞬间的，透明度才是被补间的那条曲线。
func fade_to_color(target: float, dur: float, color: Color) -> void:
	_kill()
	set_color(color)
	var from_alpha := alpha()
	_tw = create_tween()
	_tw.tween_method(set_alpha, from_alpha, clampf(target, 0.0, 1.0), maxf(dur, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _tw.finished


## 一记硬闪：把整块幕布从当前颜色推到 `color`（不透明），停 `hold`，再退回透明。
##
## 第三关收尾用：黑屏推进结局页的那一瞬间闪一下白，是全场唯一一次「过曝」。
## 只改 RGB 的那一段不算淡入 —— 幕布本来就不透明，所以看起来是一刀切过去的白，
## 而不是白光慢慢盖上来（那种更像换场，不像砸下来）。
func flash(color: Color, in_dur: float = 0.06, hold: float = 0.10,
		out_dur: float = 0.9) -> void:
	_kill()
	# 幕布必须不透明，否则「白」只是把下面的画面提亮一点，闪不出来
	rect.color = Color(rect.color.r, rect.color.g, rect.color.b, 1.0)
	_tw = create_tween()
	if in_dur > 0.001:
		_tw.tween_property(rect, "color", Color(color.r, color.g, color.b, 1.0), in_dur) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		rect.color = Color(color.r, color.g, color.b, 1.0)
	_tw.tween_interval(maxf(hold, 0.0))
	_tw.tween_method(set_alpha, 1.0, 0.0, maxf(out_dur, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _tw.finished


func _kill() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null


## 只改 RGB，透明度保持不动（否则换色的那一帧会整块闪一下）
func set_color(color: Color) -> void:
	var c := color
	c.a = alpha()
	rect.color = c
