class_name MenuWhiteout
extends ColorRect
## 主界面「再次回忆」（三态）的模糊泛白过渡层。
##
## 一整块挂菜单最上层的 ColorRect：平时整层不可见（采样 screen_texture
## 的节点只要可见就付一次 backbuffer 拷贝，见 menu_whiteout.gdshader），
## 点了「再次回忆」才显出来，把整页先糊掉、再推成白，白透之后由
## MainMenu 在白里换状态，然后原路退掉 —— 露出来的就是一周目封面。
##
## 泛白必须走自己这块幕布而不是 GlobalTransition：那条只有一层纯色，
## 带不出「先糊后白」的观感；而且白里要换背景，动作得归菜单管。

const COVER_TIME := 1.8
const REVEAL_TIME := 1.4

@onready var _mat: ShaderMaterial = material as ShaderMaterial

var _tw: Tween = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 糊掉 + 泛白，推到全白为止（await 到白透）
func cover(dur: float = COVER_TIME) -> void:
	_kill()
	visible = true
	_set_params(0.0, 0.0)
	_tw = create_tween().set_parallel(true)
	_tw.tween_method(_set_strength, 0.0, 1.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tw.tween_method(_set_whiteness, 0.0, 1.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _tw.finished


## 白里换完状态后调用：退掉模糊与白，回到正常画面（await 到退完）
func reveal(dur: float = REVEAL_TIME) -> void:
	_kill()
	var strength := _get_strength()
	var whiteness := _get_whiteness()
	_tw = create_tween().set_parallel(true)
	_tw.tween_method(_set_strength, strength, 0.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 白先退、糊后清：让「草坡」从亮里显出来，而不是从糊里显出来
	_tw.tween_method(_set_whiteness, whiteness, 0.0, dur * 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _tw.finished
	_kill()
	visible = false
	_set_params(0.0, 0.0)


func _set_params(s: float, w: float) -> void:
	_set_strength(s)
	_set_whiteness(w)


func _set_strength(v: float) -> void:
	_mat.set_shader_parameter("strength", v)


func _set_whiteness(v: float) -> void:
	_mat.set_shader_parameter("whiteness", v)


func _get_strength() -> float:
	return float(_mat.get_shader_parameter("strength"))


func _get_whiteness() -> float:
	return float(_mat.get_shader_parameter("whiteness"))


func _kill() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null
