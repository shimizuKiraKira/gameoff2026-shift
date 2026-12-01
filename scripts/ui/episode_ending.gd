class_name EpisodeEnding
extends Node2D
## 结局页 · 一周目最后那一页。
##
## 上一关「睡吧」自己把画面压到全黑、把音乐交出去之后，就落在这里。
## 现在这一页**只有纯黑与正中一行纯白文字**（白纸对话框与更早的黑白病床都已撤掉）：
##   1. 一进来就是全黑、全静（上一关已经把画面压黑，这里接着黑，不能有白光）
##   2. 静默数秒之后，黑里传来妈妈的哭声 —— 画面还是黑的
##   3. 哭声之后，正中那行白字浮出来：「家属，节哀吧。」
##      —— Wane 从这一拍起淡入，死讯被听见时黑里只剩这一首
##   4. 再等一拍，允许点走（**页面上不再有任何提示语**，整页只有那一行白字）
##   5. 点一下，回到开始界面 —— 二态菜单沿用这一首 Wane，同一条流继续放，
##      直到玩家点「开始陪护」进关，第一关才把音乐收掉（发条拧好再起 MissDream）
##
## 它不碰存档、不碰关卡：清音、放音效、回菜单都走 AudioDirector / LevelDirector 的公开接口。

## 黑底上的字：纯白（纸框撤掉之后整页只剩这一行，墨色不能再压暗）
const TEXT_COLOR := Color(1, 1, 1)
const SUBTITLE_SIZE := 40

@export var ending_data: EpisodeEndingData

@onready var subtitle: Label = $Subtitle

var _can_leave: bool = false
var _leaving: bool = false


func _ready() -> void:
	# 上一关的音乐 / 环境声还在响（卧室那条），结局一开始必须是全静 ——
	# 策划书要求黑屏段「完全静默，至少保留 3 秒」。
	AudioDirector.silence_all(1.0)
	subtitle.modulate.a = 0.0
	# 字走 Label（要自动折行），字体 / 字号 / 墨色在这里统一给，
	# 场景里只摆位置 —— 换语言时 _apply_text() 只换字，不重排。
	subtitle.add_theme_font_override("font", Fonts.story())
	subtitle.add_theme_font_size_override("font_size", SUBTITLE_SIZE)
	subtitle.add_theme_color_override("font_color", TEXT_COLOR)
	_apply_text()
	Loc.language_changed.connect(_on_language_changed)
	_play_sequence()


func _play_sequence() -> void:
	var d := ending_data
	var hold: float = 5.0 if d == null else d.black_hold
	var lead: float = 0.7 if d == null else d.sob_lead
	var fade: float = 2.6 if d == null else d.reveal_time
	var sub_delay: float = 1.2 if d == null else d.subtitle_delay
	var prompt_delay: float = 2.4 if d == null else d.prompt_delay
	var sob_again: float = 3.4 if d == null else d.sob_again_delay

	# 1) 黑着，什么都不发生
	await _wait(hold)
	if not is_inside_tree():
		return

	# 2) 黑里的第一声哭 —— 画面仍然全黑
	AudioDirector.play_sfx(&"sob")
	# 第二声不挡住后面的显影：它自己数着时间，画面照常化开
	if sob_again > 0.0:
		_sob_again_later(sob_again)

	# 3) 哭声之后：Wane 起，正中那行白字浮出来 —— 死讯就在这一拍上被说出口
	await _wait(lead)
	if not is_inside_tree():
		return
	AudioDirector.play_wane()
	await _wait(sub_delay)
	if not is_inside_tree():
		return
	# 旧版是「纸先到 0.2 个 fade、字随后落上去」；纸框撤掉后把那段空等
	# 保留成 tween_interval —— 字的起淡时刻、淡入时长与旧版逐帧一致。
	var tw := create_tween()
	tw.tween_interval(fade * 0.2)
	tw.tween_property(subtitle, "modulate:a", 1.0, fade * 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	if not is_inside_tree():
		return

	# 4) 允许点走
	# 页面上不给任何提示语了：只在时间轴上留住原来的那一拍，
	# 让玩家看完这行白字再点，不至于刚淡完就被误触带走。
	await _wait(prompt_delay)
	if not is_inside_tree():
		return
	_can_leave = true


## 第二声哭：更轻、更远，不占时间轴
func _sob_again_later(delay: float) -> void:
	await _wait(delay)
	if not is_inside_tree():
		return
	AudioDirector.play_sfx(&"sob", -19.0)


## 换语言时把这一行字换掉（版式不动）
func _apply_text() -> void:
	if ending_data == null:
		return
	subtitle.text = Loc.t(ending_data.subtitle)


func _on_language_changed(_code: String) -> void:
	_apply_text()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


# ---------------------------------------------------------------- 离开

func _unhandled_input(event: InputEvent) -> void:
	if not _can_leave or _leaving:
		return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_leaving = true
		LevelDirector.return_to_menu()
