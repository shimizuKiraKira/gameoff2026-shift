class_name GameFrame
extends CanvasLayer
## 全局画框（layer 5）：压在世界之上、旁白（20）/ 对话框（21）/ 暂停（40）之下。
##
## 七张贴图按关卡切换，永远是「只显示一张」：
##   · SketchKite   第二关「放风筝」正式美术蓝框 —— 交互3 那套，memory_07 专用
##   · SketchSky    天蓝速写框 —— 躺下看天 / 风筝飞走 CG
##   · SketchGreen  绿色手绘框 —— 书桌做风筝（memory_06）专用正式美术
##   · SketchInk    黑色速写框 —— 「睡吧」memory_08b_sleep（纯黑，不是灰黑）
##   · SketchPaper5 细墨线白框（交互5 那套）—— 掉眼泪 / 给糖（memory_07c 之前那一场）
##   · SketchBorder 棕色速写漫画分镜框 —— 全篇默认
##   · Border       旧的灰色装裱边 + 细墨线 —— 只作 frame_style = 0 的备选
## 由 LevelData.frame_style 决定；默认 1，所以除第二关外的关卡都是棕色速写框。
## 想换哪一套框，只覆盖对应 PNG；关卡场景里不再各摆一份。
## 框外不透明，所以八音盒开盖甩出画幅的部分是真的被切掉的。
## 画框内缘（尤其下沿）不能留一圈半透明的「喷溅边」：画框压在草地上时，
## 绿色会从那圈半透明像素里透出来，看着像框和背景之间有绿缝。
## ui_sketch_frame_5.png 的下沿 2026-12-01 已改成不透明硬边（2px 抗锯齿），别回退。

@onready var border: TextureRect = $Border
@onready var sketch_border: TextureRect = $SketchBorder
@onready var sketch_sky: TextureRect = $SketchSky
@onready var sketch_ink: TextureRect = $SketchInk
@onready var sketch_green: TextureRect = $SketchGreen
@onready var sketch_paper5: TextureRect = $SketchPaper5
@onready var sketch_kite: TextureRect = $SketchKite

var _style: int = 1   # 和 LevelData.frame_style 的默认值保持一致
var _all: Array[TextureRect] = []


func _ready() -> void:
	layer = 5
	_all = [border, sketch_border, sketch_sky, sketch_ink, sketch_green, sketch_paper5,
			sketch_kite]
	for r in _all:
		if r != null:
			r.modulate.a = 0.0
	_apply_style()


## 装关时由 LevelDirector 传入（0 灰 / 1 棕 / 2 天蓝 / 3 墨线 / 4 绿手绘 /
## 5 细墨白框 / 6 放风筝蓝框 / 7 不画框）。转场幕布还盖着，切这一下不会闪。
func set_style(style: int) -> void:
	_style = clampi(style, 0, 7)
	_apply_style()


func _apply_style() -> void:
	# 装关有可能赶在 _ready() 之前：记下 _style 就行，_ready() 会再套一次
	if _all.is_empty() or _all.any(func(r): return r == null):
		return
	border.visible = _style == 0
	sketch_border.visible = _style == 1
	sketch_sky.visible = _style == 2
	sketch_ink.visible = _style == 3
	sketch_green.visible = _style == 4
	sketch_paper5.visible = _style == 5
	sketch_kite.visible = _style == 6


func _active() -> TextureRect:
	# 7 = 不画框：「睡吧」现行版把双格相框摆进了关卡场景里，全局这一层必须让位，
	# 否则同一个画面会同时套着两副框。
	if _style == 7:
		return null
	match _style:
		0:
			return border
		2:
			return sketch_sky
		3:
			return sketch_ink
		4:
			return sketch_green
		5:
			return sketch_paper5
		6:
			return sketch_kite
		_:
			return sketch_border


## 进关时淡入（转场是白/黑遮着的，通常 dur = 0 直接给满）
func show_frame(dur: float = 0.0) -> void:
	var b := _active()
	if b == null:
		hide_now()
		return
	visible = true
	for other in _all:
		if other != null and other != b:
			other.modulate.a = 1.0
	if dur <= 0.0:
		b.modulate.a = 1.0
		return
	var tw := create_tween()
	tw.tween_property(b, "modulate:a", 1.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 回主菜单立刻收掉 —— 菜单是整页排版，不该套画框
func hide_now() -> void:
	visible = false
	for r in _all:
		if r != null:
			r.modulate.a = 0.0
