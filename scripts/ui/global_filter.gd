class_name GlobalFilter
extends CanvasLayer
## 全局梦境滤镜（layer 10）：失焦 / 冷白 / 去饱和 / 暗角 / 纸颗粒。
## 参数全部来自 EnvironmentState，脚本里没有任何硬编码的数值。
## 在菜单里整体隐藏 —— 菜单有自己的朦胧底色。

@onready var rect: ColorRect = $Rect

var _material: ShaderMaterial
## 开场对焦补间。挂在本层（常驻）而不是关卡里 —— 换关 / 回菜单时必须亲手掐掉，
## 否则上一关那条没跑完的 tween 会继续把 desat 写回旧值（二周目是 1.0），
## 下一周目的画面就会跟着被抽成黑白。
var _focus_tw: Tween = null


func _ready() -> void:
	layer = 10
	_material = rect.material as ShaderMaterial


func apply_state(env: EnvironmentState) -> void:
	if env == null or _material == null:
		return
	set_param(&"blur", env.blur)
	set_param(&"white", env.white)
	set_param(&"desat", env.desat)
	set_param(&"vignette", env.vignette)
	set_param(&"grain", env.grain)


## 从冷白失焦慢慢「对焦」到这一关的环境（开场用）
func focus_in(env: EnvironmentState) -> void:
	_kill_focus()
	if env == null or _material == null or env.focus_duration <= 0.0:
		apply_state(env)
		return
	set_param(&"blur", env.blur + 1.2)
	set_param(&"white", env.focus_from_white)
	set_param(&"desat", minf(env.desat + 0.42, 1.0))
	set_param(&"vignette", env.vignette)
	set_param(&"grain", env.grain)

	_focus_tw = create_tween().set_parallel(true)
	for pair in [
		[&"blur", env.blur],
		[&"white", env.white],
		[&"desat", env.desat],
	]:
		_focus_tw.tween_method(
			func(v: float) -> void: set_param(pair[0], v),
			value_of(pair[0]), float(pair[1]), env.focus_duration
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 换关 / 回菜单 / 回落一态：把补间与全部参数一次清到中性。
## 只切 visible 是不够的 —— 参数留在 shader 里，下一次任何一层把滤镜打开，
## 旧周目的黑白（或冷白 / 暗角）就会直接盖到新周目画面上。
func reset_state() -> void:
	_kill_focus()
	for p in [&"blur", &"white", &"desat", &"vignette", &"grain"]:
		set_param(p, 0.0)


func _kill_focus() -> void:
	if _focus_tw != null and _focus_tw.is_valid():
		_focus_tw.kill()
	_focus_tw = null


func set_param(param: StringName, value: float) -> void:
	if _material == null:
		return
	_material.set_shader_parameter(param, value)


func value_of(param: StringName) -> float:
	if _material == null:
		return 0.0
	return float(_material.get_shader_parameter(param))
