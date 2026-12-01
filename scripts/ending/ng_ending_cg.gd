class_name NgEndingCG
extends Control
## 二周目结局 CG —— 从独立工程《甜梦 · R3.6 结局字幕版》整体移植。
##
## 演出：医生告知 → 爸爸回应 → 医生换句 → 把「别让她受苦了。」拖进妈妈的
## 对话框 → 白光 → 三段道别 CG → 黑场医疗声明 → 制作名单 → 感谢游玩。
## 「感谢游玩」之后再点一下，finished 信号发出，LevelDirector
## 收到后淡出、记通关（finish_run(2)）、回主菜单（has_cleared(2) → 背景 3）。
##
## 移植时改掉的接缝（演出逻辑一行没动）：
##   · 贴图 → res://assets/art/ending/（原工程平铺在 assets/art 根下）
##   · 音乐 → 不在这里播。由本关 EnvironmentState.music_path 交给
##     AudioDirector，玩家的「音乐」滑杆对它生效（原版自建
##     AudioStreamPlayer 走 Master 总线，绕过了设置）
##   · 文案 → 全部走 Loc（ng_end.* 前缀，见 strings.json），不再在脚本里
##     硬编码中英两套；L 键（隐藏快捷键，界面上没有按钮）与 ESC→设置
##     都改调 Settings.set_language（会落盘），
##     刷新统一挂在 Loc.language_changed 上
##   · 时序启动 → _ready() 只搭景，_begin()（LevelDirector 白幕退干净后）
##     才开跑，第一句在画面露出来之后 0.72s 才浮出（原版从 _ready 起算，
##     直接搬过来会有一句在黑幕里白播）
##   · 收尾 → 加 signal finished：原版停在「感谢游玩」等点击，现在点击
##     之后把整段交给 LevelDirector
##   · canvas_transform 复位：挂在世界层下，上一关若有残留的镜头变换，
##     这里的全屏 Control 会被画偏 —— 进场先归零一次
##
## 注意：本脚本的台词时序（4.25s 一拍的医生/爸爸交叉）是演出本身，
## 不走 LevelData.opening_lines 的旁白分镜表 —— 那套表驱动的是 NarrationBox，
## 而这一段的三个人各自有独立的对话框与呼吸节奏。

signal finished

const DESIGN_SIZE := Vector2(1280.0, 720.0)
## 帘子贴图内容只画在左半边，摆动矩形右移时左缘会露出没画到的空白。
## 两段摆幅上限分别是 17px（对话）和 19px（CG），统一左移 20px 保证最坏右摆帧
## 主帘左缘仍在画面外；淡影子跟着一起移，保持原本的相对错位。
const CURTAIN_LEFT_BIAS := -20.0
const FONT_REGULAR := preload("res://assets/fonts/PFanHuTuTi.ttf")
const TEX_CURTAIN := preload("res://assets/art/ending/curtain.png")
const TEX_WINDOW := preload("res://assets/art/ending/window.png")
const TEX_DOCTOR_BUBBLE := preload("res://assets/art/ending/doctor_bubble.png")
const TEX_FATHER_BUBBLE := preload("res://assets/art/ending/dad_bubble.png")
const TEX_MOTHER_BUBBLE := preload("res://assets/art/ending/mother_bubble.png")
const TEX_CG_BACKGROUND := preload("res://assets/art/ending/cg_background.png")
const TEX_CG_BED := preload("res://assets/art/ending/cg_bed.png")
const TEX_CG_SHADOW_DETAILS := preload("res://assets/art/ending/cg_shadow_details.png")
const TEX_CG_WOMAN_SITTING := preload("res://assets/art/ending/cg_woman_sitting.png")
const TEX_CG_WOMAN_LEANING := preload("res://assets/art/ending/cg_woman_leaning.png")
const TEX_CG_FAMILY := preload("res://assets/art/ending/cg_family.png")
const TEX_CG_CURTAIN := preload("res://assets/art/ending/cg_curtain.png")

const INK := Color("#171717")
const PAPER := Color("#ffffff")
const GLOW := Color(1.0, 1.0, 1.0, 0.96)

const DOCTOR_BUBBLE := Rect2(842.0, 18.0, 378.0, 196.0)
const FATHER_BUBBLE := Rect2(864.0, 224.0, 313.0, 134.0)
const MOTHER_BUBBLE := Rect2(148.0, 421.0, 786.0, 270.0)
const MOTHER_TARGET := Rect2(184.0, 494.0, 716.0, 112.0)

## 医生的中文台词框：中心 y=109 对准的是气泡**本体**的中心（描边 25..191），
## 不是 DOCTOR_BUBBLE 矩形（18..214，底部把尾巴也算进去了）。
## 只有两行的 01c / 04 以前贴在上沿，改垂直居中后按这个中心落位，
## 上下留白 67/49 → 58/59，看着才真正居中。
const DOCTOR_TEXT_RECT := Rect2(878.0, 46.0, 307.0, 126.0)
const FATHER_TEXT_RECT := Rect2(892.0, 259.0, 257.0, 80.0)
const MOTHER_TEXT_RECT := Rect2(203.0, 509.0, 676.0, 92.0)
## 道别字幕：旧版 472px 单行右对齐会把中文后半句顶出画面；左移后按两行排版。
const FAREWELL_TEXT_RECT := Rect2(640.0, 38.0, 600.0, 88.0)
const FAREWELL_TEXT_RECT_EN := Rect2(560.0, 34.0, 680.0, 112.0)
## 英文的字母行比中文更贴气泡左下弧线，尤其医生的 01c 与爸爸的问句；
## 向右上平移一点进入安全区。尺寸不动，自动换行结果保持一致。
const DOCTOR_TEXT_RECT_EN := Rect2(894.0, 44.0, 307.0, 126.0)
const FATHER_TEXT_RECT_EN := Rect2(906.0, 251.0, 257.0, 80.0)

const SRC_DOCTOR_BUBBLE := Rect2(104.0, 40.0, 320.0, 166.0)
const SRC_FATHER_BUBBLE := Rect2(43.0, 264.0, 302.0, 129.0)
const SRC_MOTHER_BUBBLE := Rect2(33.0, 47.0, 629.0, 216.0)

## 台词表：只存 key，句子在 resources/localization/strings.json。
## 顺序即演出顺序；index 9 是拖拽句。
## 01b 太长，拆出 01c 单独一拍（放表尾，省得把后面父亲/妈妈/拖拽的行号
## 全部后移）；爸爸 / 妈妈的两句沉默英文都是 "..."，用编号 key 才不会撞。
const LINE_KEYS := [
	"ng_end.line.01_doctor",
	"ng_end.line.01b_doctor",
	"ng_end.line.02_father",
	"ng_end.line.03_doctor",
	"ng_end.line.04_doctor",
	"ng_end.line.05_doctor",
	"ng_end.line.06_father_silent",
	"ng_end.line.07_mother_silent",
	"ng_end.line.08_doctor",
	"ng_end.line.09_mother_drop",
	"ng_end.line.01c_doctor",   # 01b 的后半句，单独一拍；占位在表尾
]
## 拆句在 LINE_KEYS 里的下标（别直接写 10，改表时这里要一起改）
const DOCTOR_SPLIT_LINE := 10

const FAREWELL_KEY := "ng_end.farewell"
const CREDITS_KEY := "ng_end.credits"
const DISCLAIMER_KEY := "ng_end.disclaimer"
const THANKS_KEY := "ng_end.thanks"

enum Phase {
	INTRO,
	FIRST_LINES,
	CROSSFADE,
	READING,
	DRAG,
	RESOLVED,
	WHITE_FLASH,
	CG_ONE,
	CG_TWO,
	CG_THREE,
	COMPLETE,
	FADE_TO_BLACK,
	DISCLAIMER,
	CREDITS,
	THANKS
}
enum DragState { IDLE, PRESSED, DRAGGING, SNAPPING }

var _started: bool = false
var _phase: Phase = Phase.INTRO
var _phase_time := 0.0
var _step := 0
var _ambient_time := 0.0
var _transitioning := false
var _exchange_stage := 0
var _finish_requested := false

var _doctor_alpha := 0.0
var _father_alpha := 0.0
var _mother_alpha := 0.0
var _mother_target_glow := 0.0

var _doctor_label: Label
var _father_label: Label
var _mother_label: Label
var _farewell_label: Label
var _phrase_control: Control
var _phrase_label: Label
var _phrase_home := Vector2(377.0, 317.0)
var _phrase_drag_offset := Vector2.ZERO
var _drag_state: DragState = DragState.IDLE
var _drop_completed := false

var _doctor_current_line := 0
var _father_current_line := -1
var _mother_current_line := -1
var _doctor_text_alpha := 1.0
var _father_text_alpha := 1.0
var _mother_text_alpha := 1.0
var _white_flash_alpha := 0.0
var _cg_scene_alpha := 0.0
var _cg_sitting_alpha := 0.0
var _cg_leaning_alpha := 0.0
var _cg_family_alpha := 0.0
var _black_alpha := 0.0
var _white_flash_rect: ColorRect
var _black_rect: ColorRect
var _ending_card: Label


func _ready() -> void:
	custom_minimum_size = DESIGN_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 上一关（病房）如果有残留的镜头变换，这块全屏 Control 会整个画偏；
	# 结局段自己没有相机，进场先归零一次。
	get_viewport().canvas_transform = Transform2D()
	_build_labels()
	Loc.language_changed.connect(_on_language_changed)
	queue_redraw()


func _exit_tree() -> void:
	if Loc.language_changed.is_connected(_on_language_changed):
		Loc.language_changed.disconnect(_on_language_changed)


## 由 CutsceneEntry 子类在 LevelDirector 白幕退干净之后调用（play_cutscene）。
## 时间轴从这里起算：第一句 0.72s 后浮出，此时画面已经完全是白的。
func _begin() -> void:
	if _started:
		return
	_started = true
	_phase_time = 0.0


func _process(delta: float) -> void:
	_ambient_time += delta
	if _started:
		_phase_time += delta
	queue_redraw()

	if not _started:
		return
	if _phase == Phase.INTRO and _phase_time >= 0.72:
		_begin_first_lines()
	elif _phase == Phase.FIRST_LINES:
		if not _transitioning and _phase_time >= 4.25:
			# R3.5 顺序：医生第一句 → 医生第二句 → 爸爸问 → 其余医生台词
			match _exchange_stage:
				0:
					_crossfade_to_second_doctor_line()
				1:
					_crossfade_to_split_doctor_line()
				2:
					_show_father_reply()
				3:
					_enter_reading()


func _build_labels() -> void:
	_doctor_label = _make_dialogue_label(_dialogue_text_rect(DOCTOR_TEXT_RECT, DOCTOR_TEXT_RECT_EN), 21)
	_apply_doctor_text_alignment()
	_father_label = _make_dialogue_label(_dialogue_text_rect(FATHER_TEXT_RECT, FATHER_TEXT_RECT_EN), 20)
	_mother_label = _make_dialogue_label(MOTHER_TEXT_RECT, 23)
	_mother_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mother_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_farewell_label = Label.new()
	var farewell_rect := _farewell_text_rect()
	_farewell_label.position = farewell_rect.position
	_farewell_label.size = farewell_rect.size
	_farewell_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_farewell_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_farewell_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_farewell_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_farewell_label.add_theme_font_override("font", FONT_REGULAR)
	_farewell_label.add_theme_font_size_override("font_size", 25)
	_farewell_label.add_theme_color_override("font_color", INK)
	_farewell_label.add_theme_color_override("font_outline_color", GLOW)
	_farewell_label.add_theme_constant_override("outline_size", 8)
	_farewell_label.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.34))
	_farewell_label.add_theme_constant_override("shadow_outline_size", 14)
	_farewell_label.add_theme_constant_override("line_spacing", 6)
	_farewell_label.visible = false
	_farewell_label.modulate.a = 0.0
	add_child(_farewell_label)

	_build_drag_phrase()
	_build_fx_overlay()
	_build_ending_card()


func _make_dialogue_label(rect: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_override("font", FONT_REGULAR)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_color_override("font_outline_color", GLOW)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.32))
	label.add_theme_constant_override("shadow_outline_size", 12)
	label.add_theme_constant_override("line_spacing", 6)
	label.modulate.a = 0.0
	add_child(label)
	return label


func _dialogue_text_rect(zh_rect: Rect2, en_rect: Rect2) -> Rect2:
	return en_rect if Loc.language() == "en" else zh_rect


func _farewell_text_rect() -> Rect2:
	return _dialogue_text_rect(FAREWELL_TEXT_RECT, FAREWELL_TEXT_RECT_EN)


## 中文医生台词在气泡里整块垂直居中：01c / 04 这类两行的句子不再贴着气泡上沿
## （旧版顶部对齐，2 行的块心比气泡心高约 30px）。行数 2/3 变的是一拍一拍淡入
## 淡出，每块各自居中，视觉基准线反而比顶部对齐更稳。
## 英文保持顶部对齐：DOCTOR_TEXT_RECT_EN 是行数更多的英文手调过的上偏位置，
## 改成居中会把整块顶到气泡上弧线外面。
func _apply_doctor_text_alignment() -> void:
	if not is_instance_valid(_doctor_label):
		return
	_doctor_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER \
			if Loc.language() == "zh" else VERTICAL_ALIGNMENT_TOP


func _apply_dialogue_text_layout() -> void:
	if not is_instance_valid(_doctor_label):
		return
	_apply_doctor_text_alignment()
	var doctor_rect := _dialogue_text_rect(DOCTOR_TEXT_RECT, DOCTOR_TEXT_RECT_EN)
	_doctor_label.position = doctor_rect.position
	_doctor_label.size = doctor_rect.size
	var father_rect := _dialogue_text_rect(FATHER_TEXT_RECT, FATHER_TEXT_RECT_EN)
	_father_label.position = father_rect.position
	_father_label.size = father_rect.size
	if is_instance_valid(_farewell_label):
		var farewell_rect := _farewell_text_rect()
		_farewell_label.position = farewell_rect.position
		_farewell_label.size = farewell_rect.size


func _build_drag_phrase() -> void:
	_phrase_control = Control.new()
	_phrase_control.position = _phrase_home
	_phrase_control.size = Vector2(455.0, 62.0)
	_phrase_control.mouse_filter = Control.MOUSE_FILTER_STOP
	_phrase_control.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_phrase_control.visible = false
	_phrase_control.gui_input.connect(_on_phrase_gui_input)

	_phrase_label = Label.new()
	_phrase_label.position = Vector2.ZERO
	_phrase_label.size = _phrase_control.size
	_phrase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phrase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phrase_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phrase_label.add_theme_font_override("font", FONT_REGULAR)
	_phrase_label.add_theme_font_size_override("font_size", 29)
	_phrase_label.add_theme_color_override("font_color", INK)
	_phrase_label.add_theme_color_override("font_outline_color", Color(1.0, 1.0, 1.0, 1.0))
	_phrase_label.add_theme_constant_override("outline_size", 13)
	_phrase_label.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.38))
	_phrase_label.add_theme_constant_override("shadow_outline_size", 20)
	_phrase_control.add_child(_phrase_label)
	add_child(_phrase_control)


func _build_ending_card() -> void:
	_ending_card = Label.new()
	_ending_card.position = Vector2(120.0, 120.0)
	_ending_card.size = Vector2(1040.0, 480.0)
	_ending_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ending_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ending_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ending_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ending_card.add_theme_font_override("font", FONT_REGULAR)
	_ending_card.add_theme_font_size_override("font_size", 30)
	_ending_card.add_theme_color_override("font_color", Color.WHITE)
	_ending_card.add_theme_constant_override("line_spacing", 20)
	_ending_card.visible = false
	_ending_card.modulate.a = 0.0
	add_child(_ending_card)


## 白闪 / 压黑必须画在**字幕之上**。
##
## 旧版把这两层放在 _draw() 里：Godot 先画父节点的 _draw，再画所有子节点，
## 而气泡里的台词、道别字幕都是挂在父节点下的 Label —— 于是白闪扫过来时
## 背景、床帘、气泡全被白光吞掉，台词却清清楚楚浮在上面，直到白闪顶点
## _hide_dialogue_scene() 才一起消失（用户截图里的残字就是这个瞬间）。
## 改成真正的 ColorRect：入树顺序排在全部台词之后、白字卡之前，
## 白闪 / 黑场自然盖住字幕与气泡；「感谢游玩」等白字卡仍画在黑场之上。
## mouse_filter 必须 IGNORE：最后一下「点击继续」不能点在这层幕布上。
func _build_fx_overlay() -> void:
	_white_flash_rect = ColorRect.new()
	_white_flash_rect.position = Vector2.ZERO
	_white_flash_rect.size = DESIGN_SIZE
	_white_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_white_flash_rect)

	_black_rect = ColorRect.new()
	_black_rect.position = Vector2.ZERO
	_black_rect.size = DESIGN_SIZE
	_black_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	add_child(_black_rect)


func _begin_first_lines() -> void:
	if _phase != Phase.INTRO:
		return
	_phase = Phase.FIRST_LINES
	_phase_time = 0.0
	_exchange_stage = 0
	_doctor_current_line = 0
	_father_current_line = -1
	_mother_current_line = -1
	_refresh_all_texts()
	_doctor_text_alpha = 0.0
	_father_text_alpha = 0.0
	_doctor_label.modulate.a = 0.0
	_father_label.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_doctor_alpha, 0.0, 1.0, 0.92)
	tween.tween_method(_set_doctor_text_alpha, 0.0, 1.0, 0.92)


func _show_father_reply() -> void:
	if _phase != Phase.FIRST_LINES or _exchange_stage != 2 or _transitioning:
		return
	_exchange_stage = 3
	_phase_time = 0.0
	_father_current_line = 2
	_refresh_all_texts()
	_father_text_alpha = 0.0
	_father_label.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_father_alpha, 0.0, 1.0, 0.78)
	tween.tween_method(_set_father_text_alpha, 0.0, 1.0, 0.78)


func _advance_first_exchange() -> void:
	if _phase != Phase.FIRST_LINES or _transitioning:
		return
	match _exchange_stage:
		0:
			_crossfade_to_second_doctor_line()
		1:
			_crossfade_to_split_doctor_line()
		2:
			_show_father_reply()
		3:
			_enter_reading()


func _crossfade_to_split_doctor_line() -> void:
	if _phase != Phase.FIRST_LINES or _exchange_stage != 1 or _transitioning:
		return
	_phase = Phase.CROSSFADE
	_exchange_stage = 2
	_transitioning = true
	_doctor_current_line = DOCTOR_SPLIT_LINE
	var fade_out := create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_method(_set_doctor_text_alpha, 1.0, 0.0, 0.48)
	fade_out.tween_callback(_refresh_all_texts)
	fade_out.tween_method(_set_doctor_text_alpha, 0.0, 1.0, 0.58)
	fade_out.finished.connect(_finish_split_line_crossfade)


func _finish_split_line_crossfade() -> void:
	_transitioning = false
	_phase = Phase.FIRST_LINES
	_phase_time = 0.0


func _crossfade_to_second_doctor_line() -> void:
	if _phase != Phase.FIRST_LINES or _transitioning:
		return
	_phase = Phase.CROSSFADE
	_transitioning = true
	_doctor_current_line = 1
	var fade_out := create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_method(_set_doctor_text_alpha, 1.0, 0.0, 0.48)
	fade_out.tween_callback(_refresh_all_texts)
	fade_out.tween_method(_set_doctor_text_alpha, 0.0, 1.0, 0.58)
	fade_out.finished.connect(_finish_second_line_crossfade)


func _finish_second_line_crossfade() -> void:
	_transitioning = false
	_phase = Phase.FIRST_LINES
	_phase_time = 0.0
	# 医生第二句已经念完，下一拍才轮到爸爸问句；READING 延后到问句之后
	# 才进入，后面的 step1..7 演出顺序保持不变。
	_exchange_stage = 1


func _enter_reading() -> void:
	_phase = Phase.READING
	_phase_time = 0.0
	_step = 1


func advance_dialogue() -> void:
	if _phase != Phase.READING or _transitioning or _drop_completed:
		return
	if _step >= 7:
		return
	_transitioning = true
	_phase = Phase.CROSSFADE
	_step += 1
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_doctor_text_alpha, _doctor_text_alpha, 0.0, 0.25)
	tween.tween_callback(_apply_sequence_step)
	tween.tween_method(_set_doctor_text_alpha, 0.0, 1.0, 0.32)
	tween.finished.connect(_finish_step_transition)


func _apply_sequence_step() -> void:
	match _step:
		1:
			# 医生第二句已拆成两拍自动播完，这里接后半句（01c）。
			_doctor_current_line = DOCTOR_SPLIT_LINE
		2:
			_doctor_current_line = 3
		3:
			_doctor_current_line = 4
		4:
			_doctor_current_line = 5
		5:
			_doctor_current_line = -1
			_father_current_line = 6
			_set_father_text_alpha(1.0)
		6:
			_father_current_line = -1
			_mother_current_line = 7
			_set_mother_text_alpha(0.0)
			var tween := create_tween().set_parallel(true)
			tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_method(_set_doctor_alpha, _doctor_alpha, 0.0, 0.38)
			tween.tween_method(_set_father_alpha, _father_alpha, 0.0, 0.38)
			tween.tween_method(_set_mother_alpha, 0.0, 1.0, 0.55)
			tween.tween_method(_set_mother_text_alpha, 0.0, 1.0, 0.55)
		7:
			_mother_current_line = 7
			var reveal := create_tween().set_parallel(true)
			reveal.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			reveal.tween_method(_set_doctor_alpha, 0.0, 1.0, 0.45)
			reveal.tween_method(_set_mother_alpha, _mother_alpha, 1.0, 0.35)
	_refresh_all_texts()


func _finish_step_transition() -> void:
	_transitioning = false
	if _step >= 7:
		_enter_drag_stage()
	else:
		_phase = Phase.READING
		_phase_time = 0.0


func _enter_drag_stage() -> void:
	_phase = Phase.DRAG
	_phase_time = 0.0
	_doctor_current_line = 8
	_father_current_line = -1
	_mother_current_line = 7
	_refresh_all_texts()
	_set_doctor_alpha(1.0)
	_set_doctor_text_alpha(1.0)
	_set_mother_alpha(1.0)
	_set_mother_text_alpha(1.0)
	_phrase_control.visible = true
	_phrase_control.modulate.a = 0.0
	_phrase_control.position = _phrase_home
	_set_drag_phrase_text()
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_phrase_control, "modulate:a", 1.0, 0.55)
	tween.tween_method(_set_mother_target_glow, 0.0, 1.0, 0.8)


func _on_phrase_gui_input(event: InputEvent) -> void:
	if _phase != Phase.DRAG or _drop_completed:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_state = DragState.DRAGGING
			# 用事件自带的 viewport 坐标，不用 get_global_mouse_position()：
			# 后者查的是系统鼠标指针 —— 自动化探针的合成事件动不了它，
			# 真机上的触屏 / 远程桌面也可能漂。结局段没有相机、
			# canvas 即屏幕，viewport 坐标与全局坐标一一对应。
			_phrase_drag_offset = (event as InputEventMouse).global_position \
					- _phrase_control.global_position
			_phrase_control.move_to_front()
			_phrase_control.modulate.a = 1.0
			accept_event()
		else:
			if _drag_state == DragState.DRAGGING:
				_try_drop_phrase()
			accept_event()
	elif event is InputEventMouseMotion and _drag_state == DragState.DRAGGING:
		_phrase_control.global_position = (event as InputEventMouse).global_position \
				- _phrase_drag_offset
		accept_event()


func _try_drop_phrase() -> void:
	var center := _phrase_control.get_global_rect().get_center()
	if MOTHER_TARGET.has_point(center):
		_resolve_drop()
	else:
		_drag_state = DragState.IDLE
		var tween := create_tween()
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_phrase_control, "position", _phrase_home, 0.38)


func _resolve_drop() -> void:
	if _drop_completed:
		return
	_drop_completed = true
	_drag_state = DragState.SNAPPING
	_phase = Phase.RESOLVED
	var target_position := Vector2(
		MOTHER_BUBBLE.get_center().x - _phrase_control.size.x * 0.5,
		MOTHER_BUBBLE.get_center().y - _phrase_control.size.y * 0.5
	)
	_set_mother_target_glow(0.0)
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_phrase_control, "position", target_position, 0.32)
	tween.tween_property(_phrase_control, "modulate:a", 0.0, 0.42).set_delay(0.12)
	_mother_current_line = 9
	_refresh_all_texts()
	_set_mother_text_alpha(0.0)
	_set_mother_alpha(1.0)
	tween.tween_method(_set_mother_text_alpha, 0.0, 1.0, 0.48).set_delay(0.30)
	var continuation := create_tween()
	continuation.tween_interval(1.18)
	continuation.tween_callback(_begin_white_transition)


func _begin_white_transition() -> void:
	if _phase != Phase.RESOLVED:
		return
	_phase = Phase.WHITE_FLASH
	_transitioning = true
	# 气泡与台词跟白光同一拍退场：白幕布已经保证盖得住子节点，这里再把两层
	# 透明度收到 0（同一时长 / 同一曲线），让「字幕 · 对话框 · 背景」真正同时消失，
	# 而不是白的先走、黑字最后没。
	var dialogue_fade := create_tween().set_parallel(true)
	dialogue_fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	dialogue_fade.tween_method(_set_doctor_alpha, _doctor_alpha, 0.0, 0.68)
	dialogue_fade.tween_method(_set_father_alpha, _father_alpha, 0.0, 0.68)
	dialogue_fade.tween_method(_set_mother_alpha, _mother_alpha, 0.0, 0.68)
	dialogue_fade.tween_method(_set_doctor_text_alpha, _doctor_text_alpha, 0.0, 0.68)
	dialogue_fade.tween_method(_set_father_text_alpha, _father_text_alpha, 0.0, 0.68)
	dialogue_fade.tween_method(_set_mother_text_alpha, _mother_text_alpha, 0.0, 0.68)
	var flash := create_tween()
	flash.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	flash.tween_method(_set_white_flash_alpha, 0.0, 1.0, 0.68)
	flash.tween_callback(_enter_cg_one)
	flash.tween_method(_set_white_flash_alpha, 1.0, 0.0, 0.92)


func _enter_cg_one() -> void:
	_phase = Phase.CG_ONE
	_transitioning = true
	_hide_dialogue_scene()
	_cg_scene_alpha = 0.0
	_cg_sitting_alpha = 1.0
	_cg_leaning_alpha = 0.0
	_cg_family_alpha = 0.0
	_farewell_label.text = Loc.t(FAREWELL_KEY)
	_farewell_label.visible = true
	_farewell_label.modulate.a = 0.0
	var reveal := create_tween().set_parallel(true)
	reveal.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	reveal.tween_method(_set_cg_scene_alpha, 0.0, 1.0, 0.92)
	reveal.tween_property(_farewell_label, "modulate:a", 1.0, 0.82).set_delay(0.22)
	reveal.finished.connect(_finish_cg_one_reveal)


func _finish_cg_one_reveal() -> void:
	_phase = Phase.CG_ONE
	_transitioning = false
	queue_redraw()


func _hide_dialogue_scene() -> void:
	_doctor_label.modulate.a = 0.0
	_father_label.modulate.a = 0.0
	_mother_label.modulate.a = 0.0
	_phrase_control.visible = false
	_phrase_control.modulate.a = 0.0


func _advance_cg_scene() -> void:
	if _transitioning:
		return
	if _phase == Phase.CG_ONE:
		_show_cg_two()
	elif _phase == Phase.CG_TWO:
		_show_cg_three()


func _show_cg_two() -> void:
	if _phase != Phase.CG_ONE:
		return
	_phase = Phase.CG_TWO
	_transitioning = true
	var change_pose := create_tween().set_parallel(true)
	change_pose.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	change_pose.tween_method(_set_cg_sitting_alpha, 1.0, 0.0, 0.44)
	change_pose.tween_method(_set_cg_leaning_alpha, 0.0, 1.0, 0.58)
	change_pose.finished.connect(_finish_cg_two)


func _finish_cg_two() -> void:
	_transitioning = false
	queue_redraw()


func _show_cg_three() -> void:
	if _phase != Phase.CG_TWO:
		return
	_phase = Phase.CG_THREE
	_transitioning = true
	var family_enter := create_tween()
	family_enter.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	family_enter.tween_method(_set_cg_family_alpha, 0.0, 1.0, 0.78)
	family_enter.finished.connect(_finish_cg_three)


func _finish_cg_three() -> void:
	_phase = Phase.COMPLETE
	_transitioning = false
	queue_redraw()
	# 留出最后一眼道别的时间，再自动沉入黑场；点击可以提前继续。
	var hold_timer := get_tree().create_timer(2.6)
	hold_timer.timeout.connect(_start_ending_cards_if_complete)


func _start_ending_cards_if_complete() -> void:
	if _phase == Phase.COMPLETE and not _transitioning:
		_fade_to_ending_cards()


func _fade_to_ending_cards() -> void:
	if _phase != Phase.COMPLETE or _transitioning:
		return
	_phase = Phase.FADE_TO_BLACK
	_transitioning = true
	var farewell_fade := create_tween()
	farewell_fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	farewell_fade.tween_property(_farewell_label, "modulate:a", 0.0, 0.42)
	var blackout := create_tween()
	blackout.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	blackout.tween_method(_set_black_alpha, _black_alpha, 1.0, 1.08)
	blackout.finished.connect(_show_disclaimer_card)


## 黑场落定后的第一张卡：医疗声明（玩家要求排在制作名单之前）。
func _show_disclaimer_card() -> void:
	_phase = Phase.DISCLAIMER
	_set_black_alpha(1.0)
	_farewell_label.visible = false
	_ending_card.visible = true
	_ending_card.modulate.a = 0.0
	_apply_disclaimer_card()
	var reveal := create_tween()
	reveal.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	reveal.tween_property(_ending_card, "modulate:a", 1.0, 0.68)
	reveal.finished.connect(_finish_ending_card_transition)
	queue_redraw()


func _apply_disclaimer_card() -> void:
	_ending_card.add_theme_font_size_override("font_size", 30)
	_ending_card.add_theme_constant_override("line_spacing", 15)
	_ending_card.text = Loc.t(DISCLAIMER_KEY)


func _show_credits() -> void:
	if _phase != Phase.DISCLAIMER or _transitioning:
		return
	_phase = Phase.CREDITS
	_transitioning = true
	var fade_out := create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_property(_ending_card, "modulate:a", 0.0, 0.28)
	fade_out.tween_callback(_apply_credits_card)
	fade_out.tween_property(_ending_card, "modulate:a", 1.0, 1.05)
	fade_out.finished.connect(_finish_ending_card_transition)


func _apply_credits_card() -> void:
	_ending_card.add_theme_font_size_override("font_size", 30)
	_ending_card.add_theme_constant_override("line_spacing", 20)
	_ending_card.text = Loc.t(CREDITS_KEY)


func _show_thanks() -> void:
	if _phase != Phase.CREDITS or _transitioning:
		return
	_phase = Phase.THANKS
	_transitioning = true
	var fade_out := create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_property(_ending_card, "modulate:a", 0.0, 0.28)
	fade_out.tween_callback(_apply_thanks_card)
	fade_out.tween_property(_ending_card, "modulate:a", 1.0, 0.82)
	fade_out.finished.connect(_finish_ending_card_transition)


func _apply_thanks_card() -> void:
	_ending_card.add_theme_font_size_override("font_size", 38)
	_ending_card.add_theme_constant_override("line_spacing", 20)
	_ending_card.text = Loc.t(THANKS_KEY)


func _finish_ending_card_transition() -> void:
	_transitioning = false


## 「感谢游玩」之后的最后一下：整段演完，交给 LevelDirector
## （淡出 → finish_run(2) → 回主菜单，标题从此是背景 3）。
func _request_finish() -> void:
	if _transitioning or _finish_requested:
		return
	_finish_requested = true
	finished.emit()


func _refresh_ending_card_text() -> void:
	if not is_instance_valid(_ending_card):
		return
	if _phase == Phase.CREDITS:
		_ending_card.text = Loc.t(CREDITS_KEY)
	elif _phase == Phase.DISCLAIMER:
		_ending_card.text = Loc.t(DISCLAIMER_KEY)
	elif _phase == Phase.THANKS:
		_ending_card.text = Loc.t(THANKS_KEY)


func _toggle_language() -> void:
	# 切换交给 Settings（内部会同步 Loc 并落盘），刷新统一走 language_changed。
	Settings.set_language("en" if Loc.language() == "zh" else "zh")


func _on_language_changed(_code: String) -> void:
	_refresh_all_texts()
	_apply_dialogue_text_layout()
	_set_drag_phrase_text()
	if _phase >= Phase.CG_ONE:
		_farewell_label.text = Loc.t(FAREWELL_KEY)
	_refresh_ending_card_text()


func _refresh_all_texts() -> void:
	_doctor_label.text = _line_text(_doctor_current_line)
	_father_label.text = _line_text(_father_current_line)
	_mother_label.text = _line_text(_mother_current_line)
	if _doctor_current_line >= 0:
		_doctor_label.visible = true
	if _father_current_line >= 0:
		_father_label.visible = true
	if _mother_current_line >= 0:
		_mother_label.visible = true


func _line_text(index: int) -> String:
	if index < 0 or index >= LINE_KEYS.size():
		return ""
	return Loc.t(LINE_KEYS[index])


func _set_drag_phrase_text() -> void:
	if not is_instance_valid(_phrase_label):
		return
	_phrase_label.text = _line_text(9)
	if Loc.language() == "zh":
		_phrase_control.size = Vector2(455.0, 62.0)
		_phrase_label.add_theme_font_size_override("font_size", 29)
	else:
		_phrase_control.size = Vector2(610.0, 72.0)
		_phrase_label.add_theme_font_size_override("font_size", 24)
	_phrase_label.size = _phrase_control.size


func _set_doctor_alpha(value: float) -> void:
	_doctor_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_father_alpha(value: float) -> void:
	_father_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_mother_alpha(value: float) -> void:
	_mother_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_doctor_text_alpha(value: float) -> void:
	_doctor_text_alpha = clampf(value, 0.0, 1.0)
	_doctor_label.modulate.a = _doctor_text_alpha


func _set_father_text_alpha(value: float) -> void:
	_father_text_alpha = clampf(value, 0.0, 1.0)
	_father_label.modulate.a = _father_text_alpha


func _set_mother_text_alpha(value: float) -> void:
	_mother_text_alpha = clampf(value, 0.0, 1.0)
	_mother_label.modulate.a = _mother_text_alpha


func _set_mother_target_glow(value: float) -> void:
	_mother_target_glow = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_white_flash_alpha(value: float) -> void:
	_white_flash_alpha = clampf(value, 0.0, 1.0)
	if is_instance_valid(_white_flash_rect):
		_white_flash_rect.color.a = _white_flash_alpha
	queue_redraw()


func _set_cg_scene_alpha(value: float) -> void:
	_cg_scene_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_cg_sitting_alpha(value: float) -> void:
	_cg_sitting_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_cg_leaning_alpha(value: float) -> void:
	_cg_leaning_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_cg_family_alpha(value: float) -> void:
	_cg_family_alpha = clampf(value, 0.0, 1.0)
	queue_redraw()


func _set_black_alpha(value: float) -> void:
	_black_alpha = clampf(value, 0.0, 1.0)
	if is_instance_valid(_black_rect):
		_black_rect.color.a = _black_alpha
	queue_redraw()


## 只认两样：L 键切语言（隐藏快捷键：ESC → 设置里也能切）、左键推进。
## 空格**不接**：InputEventKey 没有 position 字段，早先那句
## `_handle_advance_input(event.position)` 一按空格就报
## "Invalid get index 'position'" 直接崩；而且推进本来就该是点击。
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_L:
			_toggle_language()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_advance_input(event.position)


func _handle_advance_input(_screen_pos: Vector2) -> void:
	if _phase == Phase.FIRST_LINES:
		_advance_first_exchange()
	elif _phase == Phase.CG_ONE or _phase == Phase.CG_TWO:
		_advance_cg_scene()
	elif _phase == Phase.COMPLETE:
		_fade_to_ending_cards()
	elif _phase == Phase.DISCLAIMER:
		_show_credits()
	elif _phase == Phase.CREDITS:
		_show_thanks()
	elif _phase == Phase.THANKS:
		_request_finish()
	elif _drag_state != DragState.DRAGGING:
		advance_dialogue()


## 探针用：一拍快照，不改变任何状态。
func probe_snapshot() -> Dictionary:
	return {
		"phase": Phase.find_key(_phase),
		"step": _step,
		"exchange_stage": _exchange_stage,
		"started": _started,
		"drop_completed": _drop_completed,
		"finish_requested": _finish_requested,
		"doctor_line": _doctor_current_line,
		"father_line": _father_current_line,
		"mother_line": _mother_current_line,
		"doctor_text": _doctor_label.text,
		"father_text": _father_label.text,
		"mother_text": _mother_label.text,
		"farewell_text": _farewell_label.text,
		"farewell_lines": _farewell_label.get_line_count(),
		"farewell_rect": [
			_farewell_label.position.x,
			_farewell_label.position.y,
			_farewell_label.size.x,
			_farewell_label.size.y,
		],
	}


func _draw() -> void:
	if _phase >= Phase.CG_ONE:
		_draw_cg_scene()
	else:
		_draw_dialogue_scene()
	_draw_grain()
	# 白闪 / 黑场不在这里画：_draw 在子节点之下，盖不住 Label 台词。
	# 两层幕布是真正的 ColorRect 子节点（见 _build_fx_overlay）。


func _draw_dialogue_scene() -> void:
	_draw_paper()
	# 窗框在床帘后面；随后绘制的半透明床帘会随呼吸般摆动。
	_draw_window()
	_draw_curtains()
	if _doctor_alpha > 0.001:
		_draw_bubble(TEX_DOCTOR_BUBBLE, SRC_DOCTOR_BUBBLE, DOCTOR_BUBBLE, _doctor_alpha)
	if _father_alpha > 0.001:
		_draw_bubble(TEX_FATHER_BUBBLE, SRC_FATHER_BUBBLE, FATHER_BUBBLE, _father_alpha)
	if _mother_alpha > 0.001:
		_draw_bubble(TEX_MOTHER_BUBBLE, SRC_MOTHER_BUBBLE, MOTHER_BUBBLE, _mother_alpha)
	if _phase == Phase.DRAG and _mother_target_glow > 0.001:
		_draw_target_glow()


func _draw_cg_scene() -> void:
	var full_rect := Rect2(Vector2.ZERO, DESIGN_SIZE)
	draw_rect(full_rect, Color.WHITE, true)
	var scene_tint := Color(1.0, 1.0, 1.0, _cg_scene_alpha)
	draw_texture_rect(TEX_CG_BACKGROUND, full_rect, false, scene_tint)
	draw_texture_rect(TEX_CG_BED, full_rect, false, scene_tint)
	# 从完整参考 CG 中抽出的静态铅笔明暗与地面投影；人物姿态仍由独立层切换。
	draw_texture_rect(TEX_CG_SHADOW_DETAILS, full_rect, false, scene_tint)
	if _cg_sitting_alpha > 0.001:
		draw_texture_rect(TEX_CG_WOMAN_SITTING, full_rect, false, Color(1.0, 1.0, 1.0, _cg_scene_alpha * _cg_sitting_alpha))
	if _cg_leaning_alpha > 0.001:
		draw_texture_rect(TEX_CG_WOMAN_LEANING, full_rect, false, Color(1.0, 1.0, 1.0, _cg_scene_alpha * _cg_leaning_alpha))
	if _cg_family_alpha > 0.001:
		draw_texture_rect(TEX_CG_FAMILY, full_rect, false, Color(1.0, 1.0, 1.0, _cg_scene_alpha * _cg_family_alpha))
	_draw_cg_curtain()


func _draw_paper() -> void:
	# 纯白底，不使用任何暖黄色纸面滤镜。
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), PAPER)
	for i in range(42):
		var x := _hash01(i * 13 + 3) * DESIGN_SIZE.x
		var y := _hash01(i * 31 + 7) * DESIGN_SIZE.y
		var length := 8.0 + _hash01(i * 17 + 11) * 44.0
		var alpha := 0.010 + _hash01(i * 7 + 5) * 0.014
		draw_line(Vector2(x, y), Vector2(x + length, y + (_hash01(i + 91) - 0.5) * 1.5), Color(0.10, 0.10, 0.10, alpha), 0.7)


func _draw_window() -> void:
	# 竖窗放在床帘后侧，只保留很淡的框线，让空间关系仍然成立。
	var window_rect := Rect2(42.0, 61.0, 251.0, 383.0)
	draw_texture_rect_region(
		TEX_WINDOW,
		window_rect,
		Rect2(46.0, 0.0, 272.0, 513.0),
		Color(1.0, 1.0, 1.0, 0.72)
	)


func _draw_curtains() -> void:
	# 以顶端为视觉锚点做较明显的横向呼吸和轻微拉伸，让床帘真正“飘”起来。
	var wave := sin(_ambient_time * 0.92)
	var sway := sin(_ambient_time * 1.08) * 11.0 + sin(_ambient_time * 0.47 + 1.3) * 6.0
	var width := DESIGN_SIZE.x * (1.018 + wave * 0.018)
	var height := DESIGN_SIZE.y * (1.008 + cos(_ambient_time * 0.73) * 0.009)
	var top := -4.0 + sin(_ambient_time * 0.61) * 3.0
	# 很淡的错位影子增加布料层次。
	draw_texture_rect(
		TEX_CURTAIN,
		Rect2(Vector2(sway + 14.0 + CURTAIN_LEFT_BIAS, top + 3.0), Vector2(width, height)),
		false,
		Color(1.0, 1.0, 1.0, 0.10)
	)
	draw_texture_rect(
		TEX_CURTAIN,
		Rect2(Vector2(sway + CURTAIN_LEFT_BIAS, top), Vector2(width, height)),
		false,
		Color(1.0, 1.0, 1.0, 0.975)
	)


func _draw_cg_curtain() -> void:
	# 道别 CG 使用单独的床帘层，摆幅比正篇更明显，但始终从画面顶部垂下。
	var wave := sin(_ambient_time * 0.84 + 0.4)
	var sway := sin(_ambient_time * 0.96 + 0.7) * 13.0 + sin(_ambient_time * 0.39) * 6.0
	var width := DESIGN_SIZE.x * (1.025 + wave * 0.020)
	var height := DESIGN_SIZE.y * (1.012 + sin(_ambient_time * 0.63 + 0.8) * 0.011)
	var top := -6.0 + cos(_ambient_time * 0.55) * 3.0
	draw_texture_rect(
		TEX_CG_CURTAIN,
		Rect2(Vector2(sway + 12.0 + CURTAIN_LEFT_BIAS, top + 4.0), Vector2(width, height)),
		false,
		Color(1.0, 1.0, 1.0, _cg_scene_alpha * 0.11)
	)
	draw_texture_rect(
		TEX_CG_CURTAIN,
		Rect2(Vector2(sway + CURTAIN_LEFT_BIAS, top), Vector2(width, height)),
		false,
		Color(1.0, 1.0, 1.0, _cg_scene_alpha * 0.98)
	)


func _draw_bubble(texture: Texture2D, source: Rect2, destination: Rect2, alpha: float) -> void:
	# 白底对话框，只保留中性灰投影和手绘铅笔线条。
	draw_texture_rect_region(
		texture,
		Rect2(destination.position + Vector2(0.0, 4.0), destination.size),
		source,
		Color(0.08, 0.08, 0.08, alpha * 0.07)
	)
	draw_texture_rect_region(
		texture,
		destination,
		source,
		Color(1.0, 1.0, 1.0, alpha)
	)


func _draw_target_glow() -> void:
	var pulse := 0.30 + sin(_ambient_time * 3.3) * 0.10
	var glow_color := Color(1.0, 1.0, 1.0, pulse * _mother_target_glow)
	for expansion in [8.0, 4.0, 1.0]:
		var r := MOTHER_TARGET.grow(expansion)
		_draw_dashed_rect(r, Color(glow_color, glow_color.a * (1.1 - expansion / 18.0)), 1.3)
	# 很轻的白色外晕，不出现任务提示框。
	var inner := MOTHER_TARGET.grow(-2.0)
	draw_rect(inner, Color(1.0, 1.0, 1.0, 0.025 * _mother_target_glow), true)


func _draw_dashed_rect(rect: Rect2, color: Color, width: float) -> void:
	var dash := 12.0
	var gap := 9.0
	var sides := [
		[rect.position, Vector2(rect.end.x, rect.position.y)],
		[Vector2(rect.end.x, rect.position.y), rect.end],
		[rect.end, Vector2(rect.position.x, rect.end.y)],
		[Vector2(rect.position.x, rect.end.y), rect.position]
	]
	for side in sides:
		var start: Vector2 = side[0]
		var finish: Vector2 = side[1]
		var length := start.distance_to(finish)
		var direction := (finish - start).normalized()
		var cursor := 0.0
		while cursor < length:
			draw_line(start + direction * cursor, start + direction * minf(cursor + dash, length), color, width, true)
			cursor += dash + gap


func _draw_grain() -> void:
	# 仅保留极淡的中性灰颗粒，不改变纯白底色。
	for i in range(16):
		var alpha := 0.0044 * (16 - i)
		draw_rect(Rect2(0, i * 3, DESIGN_SIZE.x, 3), Color(0.1, 0.08, 0.06, alpha), true)
		draw_rect(Rect2(0, DESIGN_SIZE.y - (i + 1) * 3, DESIGN_SIZE.x, 3), Color(0.1, 0.08, 0.06, alpha), true)


func _hash01(value: int) -> float:
	var x := value
	x = (x ^ 61) ^ (x >> 16)
	x = x + (x << 3)
	x = x ^ (x >> 4)
	x = x * 0x27d4eb2d
	x = x ^ (x >> 15)
	return float(x & 0x7fffffff) / float(0x7fffffff)
