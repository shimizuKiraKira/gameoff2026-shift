class_name NarrationBox
extends CanvasLayer
## 全局旁白层（layer 20）：只做「说一句话」。
## 关卡场景里没有字幕节点 —— 旁白永远由 LevelDirector 的下行调用驱动。
##
## 两种显示方式，和右侧对话框共用同一套接口给 DialogueGate 调：
##   · narrate()  自动模式（零散氛围提示）：淡入 → 停 hold 秒 → 自己淡出
##   · present()  门控模式（多段对话）：淡入 → **停在那里**，等玩家点一下才收
## 被新的一句打断时旧的立刻让位（_token）。

@onready var caption: Label = $Caption

var _token: int = 0
## 字色档位：0 = 梦境默认的暖褐；1 = 二周目这种浅底场景用的深墨。
## 一周目的背景是彩色的暖调，浅色的字压得住；病房是整片白，
## 同一句暖褐色放上去就快看不见了。
var _ink: float = 0.0
## 这一句的原文 key：换语言时不必等下一句，屏幕上这句也能立刻换过来
var _raw: String = ""
var _complete: bool = false
var _gated: bool = false
var _alpha_tw: Tween = null


func _ready() -> void:
	layer = 20
	caption.modulate.a = 0.0
	caption.text = ""
	Loc.language_changed.connect(_on_language_changed)


func _begin(text: String, big: bool) -> int:
	_token += 1
	_raw = text
	_complete = false
	caption.add_theme_font_size_override("font_size", 32 if big else 25)
	caption.add_theme_color_override("font_color", _ink_color(big))
	caption.text = Loc.t(text)
	caption.modulate.a = 0.0
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	_alpha_tw = create_tween()
	_alpha_tw.tween_property(caption, "modulate:a", 1.0, 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return _token


## 自动模式：说一句自己淡出
func narrate(text: String, hold: float = 3.0, big: bool = true) -> void:
	var my := _begin(text, big)
	_gated = false
	# 第二参数 false：暂停时这句话也停在原地，不会被暂停界面后面的时间推着走
	await get_tree().create_timer(0.7 + hold, false).timeout
	if my != _token:
		return
	_complete = true
	await _fade_out()


## 门控模式：淡入完就停住，没有定时器会收走它
func present(line: DialogueLine) -> void:
	var my := _begin(line.text, line.big)
	_gated = true
	# 不等 tween 的 finished：reveal_all() 会 kill 这个 tween，
	# 被 kill 的 tween 不发 finished，等它就会把协程永远挂住。
	await get_tree().create_timer(0.7, false).timeout
	if my != _token:
		return
	_complete = true


func is_complete() -> bool:
	return _complete


## 淡入还没完时玩家点的那一下：立刻显示完整，但不推进
func reveal_all() -> void:
	_token += 1
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	caption.modulate.a = 1.0
	_complete = true


## 整串点完之后由推进器收掉
func dismiss() -> void:
	_token += 1
	_gated = false
	_complete = false
	_fade_out()


func _fade_out() -> void:
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	_alpha_tw = create_tween()
	_alpha_tw.tween_property(caption, "modulate:a", 0.0, 1.0) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _alpha_tw.finished
	caption.text = ""


## 换墨色档位（0..1）。LevelDirector 每进一关按 EnvironmentState 设一次。
func set_ink(k: float) -> void:
	_ink = clampf(k, 0.0, 1.0)


func _ink_color(big: bool) -> Color:
	var soft := Color(0.34, 0.25, 0.19) if big else Color(0.46, 0.37, 0.30)
	var deep := Color(0.09, 0.09, 0.10) if big else Color(0.15, 0.15, 0.16)
	return soft.lerp(deep, _ink)


func clear_now() -> void:
	_token += 1
	_raw = ""
	_complete = false
	_gated = false
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	caption.text = ""
	caption.modulate.a = 0.0


func _on_language_changed(_code: String) -> void:
	if not _raw.is_empty() and caption.modulate.a > 0.01:
		caption.text = Loc.t(_raw)
