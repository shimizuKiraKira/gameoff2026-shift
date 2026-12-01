class_name TangtangBubble
extends Node2D
## 糖糖的对话气泡（「给太阳选词」的甜 / 绿彩蛋用）。
##
## 视觉和奶奶那块人物对话框是同一套：白底、粗黑手绘边、左上名牌，
## 只是位置固定在人物头顶上方，形状收成横版 —— 人物上方只有一格宽、两百多像素高，
## 竖版 248×406 塞不进去。描边粗细、圆角、抖动手感与竖版同一套参数。
##
## 右下角**不画**「继续小勾」：它不可点，只会让人误以为要按在它上面
## （全局对话框的同一处早已去掉，这里跟着删干净）。
##
## 台词从 strings.json 取（key 由 SunSpeech 按 variant 传进来），逐字出现；
## 念完停 hold 秒自己淡出。彩蛋退回时 SunSpeech 会调 clear_now() 立刻收掉，
## 所以它不需要知道「一眼看完了」这件事。

const CHAR_DELAY := 0.03
const FADE_IN := 0.18
const FADE_OUT := 0.35

@onready var body: Label = $Text
@onready var tag: Node2D = $Tag
@onready var who: Label = $Tag/Name

var _token: int = 0
var _tw: Tween = null
var _raw_text: String = ""
var _raw_who: String = ""


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	body.text = ""
	Loc.language_changed.connect(_on_language_changed)


## 冒出一句：逐字 → 停 hold 秒 → 淡出
func say(text_key: String, speaker_key: String, hold: float = 2.2) -> void:
	_token += 1
	var my := _token
	_raw_text = text_key
	_raw_who = speaker_key

	_kill_tween()
	body.text = Loc.t(text_key)
	who.text = Loc.t(speaker_key)
	_fit_font()
	body.visible_characters = 0
	tag.visible = not speaker_key.strip_edges().is_empty()
	visible = true

	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 1.0, FADE_IN) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var total: int = body.text.length()
	var shown := 0
	while shown < total:
		await get_tree().create_timer(CHAR_DELAY, false).timeout
		if my != _token:
			return
		shown += 1
		body.visible_characters = shown
	body.visible_characters = -1

	await get_tree().create_timer(hold, false).timeout
	if my != _token:
		return
	_fade_out()


## 彩蛋退回 / 换关：立刻收掉，不等 hold 走完
func clear_now() -> void:
	_token += 1
	_kill_tween()
	visible = false
	modulate.a = 0.0
	body.visible_characters = -1


func _fade_out() -> void:
	var my := _token
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, FADE_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# 不用 await _tw.finished：tween 被 clear_now / 下一句 kill 掉时那个信号永远不来，
	# 协程会挂在这里。按时间轮询，顺便能被 _token 打断。
	var t := 0.0
	while t < FADE_OUT:
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
		if my != _token:
			return
	visible = false


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null


## 按字数挑字号：正文区固定 268×106，一句越长越要收小，否则顶出那张 320×160 的贴图。
## 用字数而不是实测行高 —— 不依赖排版什么时候刷新的，中英文都稳。
func _fit_font() -> void:
	if body == null:
		return
	# 台词在 strings.json 里已按语义断好行（\n 也计入 length）。
	# 目标是每行 ≤ 268px：中文一行约 12 字 @22px，英文一行约 29 字符 @18px。
	# 只按总长分档，不依赖排版刷新时机，中英文都稳。
	var n := body.text.length()
	var size := 22
	if n > 50:
		size = 18
	elif n > 30:
		size = 20
	body.add_theme_font_size_override("font_size", size)


func _on_language_changed(_code: String) -> void:
	if not visible or _raw_text.is_empty():
		return
	body.text = Loc.t(_raw_text)
	who.text = Loc.t(_raw_who)
	_fit_font()
	body.visible_characters = -1
