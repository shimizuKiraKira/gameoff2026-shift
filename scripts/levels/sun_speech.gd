class_name SunSpeech
extends Node2D
## 「给太阳选词」里，主角心里冒出来的那句话（图 3 天空中那块粗黑边话框）。
##
## 这一关已经没有旁白字幕，收尾节奏全靠这段演出：
##   点中「暖的」 → 太阳升起并静静展示 reveal_delay 秒 → 话框淡入 →
##   再停 hold_duration 秒 → 放行关卡收尾 → 白屏切下一关。
## SunEntry 在喊 level_local_finished 之前 await wait_until_shown()，
## 所以白屏不会抢在话框前面。
##
## 彩蛋（绿 / 甜）不算正解，不触发；读档落在已完成状态也不触发。
## 它不碰交互判定，只订阅 LevelDirector.interact_answered。

signal speech_done

@export var watch_interact_id: StringName = &"mem03_sun"
@export var line_key: String = "Tangtang! Come give Grandma a hand!"
## 这句话是谁说的：名牌上写这个名字（配置表 1.3 是奶奶喊她）
@export var speaker_key: String = "Grandma"
## 彩蛋分支的 variant：选到它们时不上天空话框，改让糖糖在人物头顶说一句
@export var variant_sweet: StringName = &"sweet"
@export var variant_green: StringName = &"green"
## 从点中正解算起，先让太阳展示多久（SunReveal 的 1.4 秒升起动画也在这段里）
@export var reveal_delay: float = 2.0
@export var fade_in_duration: float = 0.45
## 话框完全显示之后再停多久才允许转场
@export var hold_duration: float = 1.2

@onready var label: Label = $Text
@onready var speaker: Label = get_node_or_null("Speaker") as Label

## 0 未触发 / 1 等太阳 / 2 淡入中 / 3 停留中 / 4 演完
var _phase: int = 0
var _elapsed: float = 0.0
var _started: bool = false
var _done: bool = false


func _ready() -> void:
	set_process(true)
	visible = false
	modulate.a = 0.0
	if label != null:
		label.add_theme_font_override("font", Fonts.title())
	if speaker != null:
		speaker.add_theme_font_override("font", Fonts.title())
	_loc_text()
	Loc.language_changed.connect(_on_language_changed)
	LevelDirector.interact_answered.connect(_on_interact_answered)
	LevelDirector.interact_reverted.connect(_on_interact_reverted)


func _exit_tree() -> void:
	if Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.disconnect(_on_language_changed)
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	if LevelDirector.interact_reverted.is_connected(_on_interact_reverted):
		LevelDirector.interact_reverted.disconnect(_on_interact_reverted)
	# 中途被卸载（读档 / 返回主菜单）也要把等着的关卡收尾放走，别挂死协程
	if _started and not _done:
		_done = true
		speech_done.emit()


func _on_interact_answered(interact_id: StringName, variant: StringName) -> void:
	if interact_id != watch_interact_id:
		return
	# 彩蛋分支（甜 / 绿）：不上天空话框，改让糖糖在人物头顶说一句
	if not variant.is_empty():
		_say_egg(variant)
		return
	if _started:
		return
	_started = true
	_phase = 1
	_elapsed = 0.0


## 彩蛋退回：把糖糖那句立刻收掉，不等 hold 走完
func _on_interact_reverted(interact_id: StringName, _variant: StringName) -> void:
	if interact_id != watch_interact_id:
		return
	var bubble := _bubble_node()
	if bubble != null:
		bubble.clear_now()


## 台词写在 InteractOption.lines 里（数据驱动），这里只负责按 variant 找出来交给气泡
func _say_egg(variant: StringName) -> void:
	var bubble := _bubble_node()
	if bubble == null:
		return
	var line := _option_line(variant)
	if line == null:
		return
	bubble.say(line.text, line.speaker, line.hold)


func _bubble_node() -> TangtangBubble:
	var root := get_parent()
	if root == null:
		return null
	return root.get_node_or_null("TangtangBubble") as TangtangBubble


func _option_line(variant: StringName) -> DialogueLine:
	var root := get_parent()
	var it := root.get_node_or_null("Interacts/Sun") if root != null else null
	var data := it.get("data") as InteractData if it != null else null
	if data == null:
		return null
	for raw in data.option_list():
		var opt := raw as InteractOption
		if opt == null or opt.variant != variant:
			continue
		var lines := opt.line_list()
		if not lines.is_empty():
			return lines[0]
	return null


func _process(delta: float) -> void:
	if _phase <= 0 or _phase >= 4:
		return
	_elapsed += delta
	if _phase == 1:
		if _elapsed >= reveal_delay:
			_phase = 2
			_elapsed = 0.0
			visible = true
			var tw := create_tween()
			tw.tween_property(self, "modulate:a", 1.0, fade_in_duration) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	elif _phase == 2:
		if _elapsed >= fade_in_duration:
			_phase = 3
			_elapsed = 0.0
	elif _phase == 3:
		if _elapsed >= hold_duration:
			_phase = 4
			_done = true
			speech_done.emit()


## 给关卡入口 await：没触发过（读档 / 彩蛋）就直接放行，
## 触发过就等这段演出走完再让白屏压上来。
func wait_until_shown() -> void:
	if not _started or _done:
		return
	await speech_done


func _on_language_changed(_code: String) -> void:
	_loc_text()


## 正文与名牌都按当前语言重取。中文用全角冒号，英文用半角 + 空格。
func _loc_text() -> void:
	if label != null:
		label.text = Loc.t(line_key)
	if speaker != null:
		var sep := "：" if Loc.language() != "en" else ": "
		speaker.text = Loc.t(speaker_key) + sep
