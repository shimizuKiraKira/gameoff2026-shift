class_name LevelData
extends Resource
## 一个关卡的配置：场景引用、开篇/结尾旁白、交互解锁顺序、环境状态。
##
## 关卡脚本里既没有下一关的路径，也没有交互顺序数组 —— 全在这份资源里。
## 想调顺序、换环境、改旁白，改 .tres 即可，不用碰任何 .gd。

## 关卡唯一键（LevelDirector.start_game 用它）
@export var level_key: StringName = &""

## 关卡标题（回忆手记、结局页用；英语）
@export var title: String = ""

## 关卡场景（编辑器里可直接双击打开这一关）
@export var scene: PackedScene

## 交互解锁顺序：InteractData.interact_id 的序列
@export var interact_order: Array[StringName] = []

## 进关时依次说的话
@export var opening_lines: Array[Resource] = []

## 全部交互做完、转场之前说的话
@export var closing_lines: Array[Resource] = []

## 这一关的环境状态
@export var environment: EnvironmentState

@export_group("Dialogue")
## 这一关的台词画在「对话框」里，而不是屏幕底部那行小字。
## 近景关卡（西瓜的凉：奶奶捧着盆说话）用对话框；有景深、要看画面的关卡留在底部。
@export var dialogue_box: bool = false

## 对话框摆在屏幕底下（左边立绘 + 右边宽气泡），而不是右侧那只竖长气泡。
## 需要「人和景同框、话说在画面下沿」的关卡用这一档；默认仍是右侧竖气泡。
@export var dialogue_bottom: bool = false

## 底部气泡用草图里那条较窄、居中的版式（书桌关），不铺满整条下沿。
@export var dialogue_compact: bool = false

## 底部气泡改用正式美术贴图 ui_dialogue_box.png（书桌做风筝这一关专用），
## 不再用 Art.wobble_rrect 现画手绘框；其余关卡保持原有的代码画气泡。
@export var dialogue_art_box: bool = false

@export_group("Frame")
## 画框样式：1 = 棕色速写漫画分镜框（全篇默认），2 = 天蓝速写框（第二大关），
## 3 = 墨线速写框（睡吧旧版），4 = 绿色手绘框（书桌做风筝的正式美术），
## 5 = 细墨白框，6 = 放风筝蓝框，7 = 不画框（睡吧现行版：双格相框由关卡自己摆），
## 0 = 旧的灰色装裱边（预留）。个别关想换框，只在那一份 .tres 里设，脚本不认关卡键。
@export_enum("Matte:0", "Sketch:1", "SketchSky:2", "SketchInk:3", "SketchGreen:4", "SketchPaper5:5", "SketchKite:6", "None:7") var frame_style: int = 1

@export_group("Run")
## 这一关属于第几周目：1 = 一周目（八关），2 = 二周目（病房三关）。
## LevelDirector 用它挑「整关是否已做完」的那本账，也用它决定收尾走哪个结局。
@export var run_kind: int = 1

@export_group("Transition")
## 收尾时把画面压到黑（而不是全篇默认的白）。
## 只有第三大关「睡吧」用到：策划书要求全片第一次真正的黑屏发生在这里，
## 前面的快乐与自由都用白光转场连着，直到这一关才黑。
@export var fade_out_black: bool = false
## 进场时从黑里淡出（而不是全篇默认的白）。
## 二周目三关全部为 true —— 策划书 1.5：上一关结束音收住的同一帧切黑，
## 黑屏 1.0–1.5 秒，再出现下一关第一帧。
@export var fade_in_black: bool = false

@export_group("Intro")
## 开场演出占据的时长（秒）。这段时间里**不把第一件交互交给玩家**。
##
## 一周目各关都是 0：进门就该能点。
## 二周目第二关不行 —— 它的开场是窗外那只风筝（5 秒），人还不在病房里，
## 这时候解锁呼吸机，玩家会在看天空的时候点到一个不在画面上的东西。
@export_range(0.0, 20.0, 0.1) var intro_ready_delay: float = 0.0

@export_group("Comic")
## 画在画面内、由关卡自己的气泡一句句播的台词（不进 DialogueGate，不吞点击）。
## 漫画分镜关用：台词要和分镜格子的滑动严格对齐，不能交给玩家点一下才推进。
## 空 = 这一关没有画面内台词，仍走 opening_lines / closing_lines 那套门控。
@export var comic_lines: Array[Resource] = []


func line_list(field: StringName) -> Array[DialogueLine]:
	return _as_lines(opening_lines if field == &"opening" else closing_lines)


func opening_list() -> Array[DialogueLine]:
	return line_list(&"opening")


func closing_list() -> Array[DialogueLine]:
	return line_list(&"closing")


func comic_list() -> Array[DialogueLine]:
	return _as_lines(comic_lines)


func _as_lines(raw: Array) -> Array[DialogueLine]:
	var out: Array[DialogueLine] = []
	for r in raw:
		var l := r as DialogueLine
		if l != null:
			out.append(l)
	return out
