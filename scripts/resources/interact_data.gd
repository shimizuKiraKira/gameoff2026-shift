class_name InteractData
extends Resource
## 单个交互的全部内容配置。
##
## 策划改这里，不改脚本：提示语、选项、正解、二周目隐喻注释、音效、完成后的音画反应。
## 交互预制体本身不知道自己在第几关、也不知道下一个交互是谁。

## 全局唯一 ID（存档标记用它，不用节点名）
@export var interact_id: StringName = &""

## 回忆手记里的条目标题（英语）
@export var title: String = ""

## 没做之前屏幕上那句很轻的提示
@export_multiline var prompt: String = ""

## 多步交互：第一步做完之后换上的那句提示（留空 = 一直用 prompt）
@export_multiline var prompt_after: String = ""

## 可选项列表（Array[InteractOption]，子资源写在 .tres 里）
@export var options: Array[Resource] = []

## 拼句类交互的每一轮（Array[SpellRound]）；其他类型的交互留空
@export var rounds: Array[Resource] = []

## 二周目「多步物件」的步骤序列（Array[NgStep]）。
## 一周目的交互一律留空 —— 它们的动作写在自己的预制体里。
@export var steps: Array[Resource] = []

## 每一步之前先念一句（Array[DialogueLine]）—— 书桌做风筝的糖糖内心 OS。
## 由 InteractCraft.gated_steps 打开；第 n 句对应第 n 步，读档不重播。
@export var step_lines: Array[Resource] = []

## 交互刚解锁、第一步之前念的对话（书桌关 2.1 父子四句）。
## 与 step_lines 不共用下标：这里只管开场，后面仍按制作步数一一对齐。
@export var intro_lines: Array[Resource] = []

## 完成时依次说的话（Array[DialogueLine]）
@export var completion_lines: Array[Resource] = []

## 完成动作「做完之后」再说的那几句（比如东西终于落到指尖之后）
@export var tail_lines: Array[Resource] = []

## 做错几次之后那句安抚（避免玩家卡住，不带惩罚）
@export_multiline var nudge_text: String = ""

## 触发安抚需要错几次
@export var nudge_after_misses: int = 2

@export_group("Sentence Template")
## 填词类交互的句子模板：空位左边/右边的字（其他类型的交互留空）
@export var template_head: String = ""
@export var template_tail: String = ""

@export_group("Audio")
## 多步交互的第一步（比如把八音盒举起来）；留空则不响
@export var sfx_pick: StringName = &""
## 开始时/成功时/选错时的音效 ID（对应 assets/audio/sfx_<id>.wav）
@export var sfx_open: StringName = &"chime"
@export var sfx_success: StringName = &"chime"
@export var sfx_miss: StringName = &"paper"
## 完成动作里第二声（可为空）
@export var sfx_tail: StringName = &""

## 多步点击类交互的音效序列（比如八音盒那五个音符）：
## 第 n 步播第 n 个，按顺序取；留空则退回 sfx_open。
## 每一项对应 assets/audio/sfx_<id>.wav —— 换正式音效时同名覆盖文件即可。
@export var sfx_sequence: Array[StringName] = []

## 成功后是否让现实层（ICU 监护仪）轻轻抬一下
@export var reality_pulse: bool = false

## 成功后是否改表层音乐音量
@export var change_music: bool = false
@export_range(-40.0, 0.0, 0.5) var music_db: float = -12.0

## 成功后把院子的蝉鸣收掉，只留八音盒（策划书 4:25–4:40「环境声淡出，只留音乐盒」）
@export var stop_cicada: bool = false
@export_range(0.0, 8.0, 0.1) var cicada_fade: float = 2.4

@export_group("Sort")
## 排序做完时指尖旁边那只气泡里的一句话（如「哎呀！」）。留空 = 不出气泡。
@export_multiline var cry_text: String = ""

@export_group("Sky Rest")
## 「躺下看云」进关时画在左格下方的一行小字（不进门控，不吞点击）
@export_multiline var intro_text: String = ""
## 点凉席之后，奶奶话框里依次说的那几句（Array[DialogueLine]）。
## 一句一句换上去，最后一句不主动收掉 —— 等云从下沿升上来把它盖过去。
@export var scene_lines: Array[Resource] = []

@export_group("Timing")
## 完成后等多久再解锁下一个交互
@export_range(0.0, 12.0, 0.05) var settle: float = 0.8

@export_group("Rescue")
## 这一轮抢救的总时长（秒）。只有三轮抢救的交互填；留 0 = 不限时。
## 策划书 4.5：20 / 12 / 6.5，逐轮缩短。
@export_range(0.0, 60.0, 0.1) var rescue_seconds: float = 0.0

@export_group("Card")
## 卡片 / 弹窗上那颗按钮的字（留空 = 这张卡没有按钮）。
## 「妈妈在」与「别让她受苦了」都走这里 —— 按钮是这一关唯一允许出字的地方。
@export var action_label: String = ""


## 取选项的强类型视图（.tres 里存的是 Array[Resource]）
func option_list() -> Array[InteractOption]:
	var out: Array[InteractOption] = []
	for r in options:
		var o := r as InteractOption
		if o != null:
			out.append(o)
	return out


## 取完成台词的强类型视图
func line_list() -> Array[DialogueLine]:
	return _as_lines(completion_lines)


func tail_list() -> Array[DialogueLine]:
	return _as_lines(tail_lines)


## 取「躺下看云」奶奶那几句的强类型视图
func scene_list() -> Array[DialogueLine]:
	return _as_lines(scene_lines)


## 取拼句轮的强类型视图
func round_list() -> Array[SpellRound]:
	var out: Array[SpellRound] = []
	for r in rounds:
		var rd := r as SpellRound
		if rd != null:
			out.append(rd)
	return out


func _as_lines(raw: Array) -> Array[DialogueLine]:
	var out: Array[DialogueLine] = []
	for r in raw:
		var l := r as DialogueLine
		if l != null:
			out.append(l)
	return out


func correct_option() -> InteractOption:
	for o in option_list():
		if o.correct:
			return o
	return null


## 取二周目步骤的强类型视图（.tres 里存的是 Array[Resource]）
func step_list() -> Array[NgStep]:
	var out: Array[NgStep] = []
	for r in steps:
		var s := r as NgStep
		if s != null:
			out.append(s)
	return out

