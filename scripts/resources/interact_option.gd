class_name InteractOption
extends Resource
## 一个可选项：竹篮里的一件东西、纸面上的一张词卡、晾衣绳上的一件衣物。
## 选项的文案与美术 ID 全在这里，交互预制体只负责把它摆出来、判定、给反馈。

## 选项 ID（同一交互内唯一，存档/分支判断用）
@export var option_id: StringName = &""

## 选项上显示的字（英语）。纯图形选项可以留空。
@export_multiline var label: String = ""

## ArtAssets 里的贴图 ID（如 "prop_watermelon"）；纯文字选项留空
@export var art_id: StringName = &""

## 贴图缩放（美术大小差异用它调，不用改预制体）
@export_range(0.1, 3.0, 0.01) var scale_k: float = 1.0

## 是否是正解
@export var correct: bool = false

## 选它时对外广播的分支标记（如绿太阳 egg）；正解一般留空
@export var variant: StringName = &""

## 选错时那句不吓人的提示（可为空）
@export_multiline var miss_text: String = ""

## 这句话是谁说的（英语 key）。留空 = 无名牌的旁白式提示；
## 填了（如 "Grandma"）= 人物对话框：左上名牌（不画右下小勾），且要玩家点一下才收。
@export var miss_speaker: String = ""

## 这个选项自己专用的成功音效（留空 = 用 InteractData.sfx_success）
@export var sfx_override: StringName = &""

## 选它之后说的话（Array[DialogueLine]）；留空 = 用 InteractData.completion_lines
@export var lines: Array[Resource] = []

@export_group("Preview")
## 只看一眼，不算做完：选中它照常演（台词 + variant 广播），演完自己退回选择状态。
## 绿太阳（填词）与雾 / 床（选词）都是这种「可以反悔的分支」——
## 回退时 announce_reverted 会让关卡的景把自己的东西收回去。
@export var hold_preview: bool = false

## 这句台词交给关卡自己的对话气泡（人物头顶那种）去说：
## 不走底部旁白、也不用玩家点，展示 InteractFillWord.silent_preview_hold 秒后自动退回。
## 太阳关的甜 / 绿用它。关掉则仍走 speak() + 点击推进。
@export var preview_bubble: bool = false

## 演完这一眼之后要不要说「话说完了，再选一次」，留空则不说话
@export_multiline var preview_hint: String = ""

@export_group("Craft")
## 这一下自己的音效（做风筝：簌簌 / 沙沙 / 涂抹 / 剪 / 粘）；留空则不响
@export var sfx_step: StringName = &""

## 这一步做完之后出现在台上的成品贴图 id（做风筝序列用；其他交互留空）
@export var produced_art: StringName = ""


func line_list() -> Array[DialogueLine]:
	var out: Array[DialogueLine] = []
	for r in lines:
		var l := r as DialogueLine
		if l != null:
			out.append(l)
	return out
