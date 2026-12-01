class_name DialogueBubble
extends CanvasLayer
## 全局对话框（layer 21）：白底、粗黑手绘边的气泡，摆在画面右侧。
##
## 只在 LevelData.dialogue_box = true 的关卡出场（目前是「西瓜的凉」）——
## 其余关卡仍然用底部那行旁白。两者共用同一套 DialogueLine 数据，
## 区别只在「这句话画在哪儿」。
##
## 两种显示方式：
##   · say()      自动模式（零散氛围提示用）：逐字 → 停 hold 秒 → 自己淡出
##   · present()  门控模式（多段对话用）：逐字 → **停在那里**，等 DialogueGate
##                让玩家点一下补全、再点一下才换句。没有定时器会收走它。
## 被下一句打断时，上一句的协程靠 _token 自己退出。

## 每个字的间隔（秒）。中文一句十几个字，0.03 大约半秒读完。
const CHAR_DELAY := 0.03
const FADE_IN := 0.18
const FADE_OUT := 0.45

@onready var box: Control = $Root
@onready var body: Label = $Root/Bubble/Text
@onready var tag: Control = $Root/Tag
@onready var who: Label = $Root/Tag/Name

var _token: int = 0
var _raw: String = ""
var _raw_who: String = ""
## 这一句是否已经完整显示（逐字打完 / 被 reveal_all 补全）
var _complete: bool = false
var _gated: bool = false
var _alpha_tw: Tween = null


func _ready() -> void:
	layer = 21
	box.visible = false
	box.modulate.a = 0.0
	body.text = ""
	Loc.language_changed.connect(_on_language_changed)


func _begin(text: String, speaker: String) -> void:
	_raw = text
	_raw_who = speaker
	_complete = false
	body.text = Loc.t(text)
	body.visible_characters = 0
	who.text = Loc.t(speaker)
	# 人物说的话才挂左上名牌；内心旁白（speaker 为空）不画
	tag.visible = not speaker.strip_edges().is_empty()
	box.visible = true
	box.modulate.a = 0.0
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	_alpha_tw = create_tween()
	_alpha_tw.tween_property(box, "modulate:a", 1.0, FADE_IN) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 自动模式：说一句自己淡出。零散旁白 / 选错安抚走这里。
func say(text: String, speaker: String = "", hold: float = 2.6) -> void:
	_token += 1
	var my := _token
	_gated = false
	_begin(text, speaker)
	var n := body.text.length()
	for i in range(1, n + 1):
		if my != _token:
			return
		body.visible_characters = i
		await get_tree().create_timer(CHAR_DELAY, false).timeout
	if my != _token:
		return
	_complete = true
	await get_tree().create_timer(hold, false).timeout
	if my != _token:
		return
	await _fade_out()


## 门控模式：显示这一句，打完字就停住，绝不自己淡出或换句
func present(line: DialogueLine) -> void:
	_token += 1
	var my := _token
	_gated = true
	_begin(line.text, line.speaker)
	var n := body.text.length()
	for i in range(1, n + 1):
		if my != _token:
			return
		body.visible_characters = i
		await get_tree().create_timer(CHAR_DELAY, false).timeout
	if my != _token:
		return
	_complete = true


func is_complete() -> bool:
	return _complete


## 逐字没打完时玩家点的那一下：立刻补全，但不推进
func reveal_all() -> void:
	_token += 1
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	box.modulate.a = 1.0
	body.visible_characters = body.text.length()
	_complete = true


## 整串台词点完之后由推进器收掉（这是玩家点掉的，不是定时器自动关的）
func dismiss() -> void:
	_token += 1
	var my := _token
	_gated = false
	_complete = false
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	_alpha_tw = create_tween()
	_alpha_tw.tween_property(box, "modulate:a", 0.0, FADE_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _alpha_tw.finished
	# 这 0.45 秒里可能已经开演下一句（玩家点得快 / 下一句紧跟着来），
	# 旧协程不能把新气泡关掉 —— 否则字幕会莫名其妙消失。
	if my != _token:
		return
	box.visible = false


func clear_now() -> void:
	_token += 1
	_raw = ""
	_raw_who = ""
	_complete = false
	_gated = false
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	box.visible = false
	box.modulate.a = 0.0
	body.text = ""


func _fade_out() -> void:
	var my := _token
	if _alpha_tw != null and _alpha_tw.is_valid():
		_alpha_tw.kill()
	_alpha_tw = create_tween()
	_alpha_tw.tween_property(box, "modulate:a", 0.0, FADE_OUT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _alpha_tw.finished
	if my != _token:
		return
	box.visible = false


## 换语言时，屏幕上这句也跟着换。
## 门控模式下不重新开一次自动播放（那会偷偷把字幕淡出），只把全文换掉。
func _on_language_changed(_code: String) -> void:
	if _raw.is_empty() or not box.visible:
		return
	if _gated:
		body.text = Loc.t(_raw)
		body.visible_characters = body.text.length()
		who.text = Loc.t(_raw_who)
		_complete = true
	else:
		say(_raw, _raw_who, 2.0)
