class_name NgOxiGuide
extends Node2D
## 二周目第一关 R1.6 血氧夹的引导：手指上一枚虚线圆 + 一颗圆点。
##
## 2026-12-01 起：本节点从 Overlay（CanvasLayer 12）挪进世界层
## `Acts/Arm`，z_index=25 —— 夹在画稿手（z=0）之上、血氧夹本体
## （Interacts/Oximeter，z=30）之下。这样血氧夹拖到指尖时能**遮住**
## 提示圈；同时本层在 GlobalFilter（CanvasLayer 10，病房环境
## `env_ng_ward.tres` 的 `desat = 1.0`）之下，两张红色素材会被自动
## 抽成灰阶，整屏保持黑白。
##
## 素材仍是用户提供的两张手绘图（`n_office_stage2/交互一/`）：
## `red_circle.png` = 虚线圆，`red_light.png` = 白心圆点。原代码画的
## 光点和那一支短箭头都删了 —— 这一屏只剩「圈 + 点」两种提示元素。
##
## 圆心必须钉在指尖上：两张素材是同一块 166×175 的画布、内容同心
## （逐像素量得：圈内容 119×119、中心 (80.0, 88.0)；点 34×32、中心
## (80.5, 87.5)，取 (80.0, 88.0) 当锚）。绘制时把这个内容中心对齐
## `Targets/Finger` (807,209) —— 也就是画稿夹子的中心、落位判定点，
## 圈心 = 指尖 = 夹子落点，三点重合。素材按 0.5 缩放使用（见 ART_SCALE）。
##
## 显隐：解锁且未落位时才显示。夹子一落位就收掉提示，圈和点只是
## 「往哪儿拖」，再叠在夹好的手指上看不清落位。solved 要等收尾那句
## 台词念完才置上，所以同时看 _step_i，别让圈多留三秒。
## 本节点 z=25 压在画稿之上、夹子之下：R1.6 那句台词气泡在 Overlay
## （layer 12），仍然压得住它。

## 两张素材的内容锚点：以这个画布内坐标对齐指尖
const ART_CENTER := Vector2(80.0, 88.0)
## 素材整体缩放。用户看过实机后要求「缩小一倍」——圈径 119→59.5，
## 圆点 34→17，比旧版代码圈（r35）略小一圈，落在指尖上不抢戏。
const ART_SCALE := 0.5
## 圈/点的圆心相对 Finger 的偏移。`Targets/Finger` (807,209) 是**画稿夹子
## 的中心**（= 血氧夹落位判定点，动了会和底图上画好的夹子错位）；但缩小
## 后圆点太小，玩家看的是「点在不在指尖上」，而画稿的视觉指尖在锚点
## 右下约 29px 处（网格图量得肉垫 ≈ (831,225)）。所以只挪提示，不挪锚。
const RING_OFFSET := Vector2(24.0, 16.0)
const RING_ALPHA := 0.90

const TEX_RING := preload("res://assets/art/n_office_stage2/交互一/red_circle.png")
const TEX_DOT := preload("res://assets/art/n_office_stage2/交互一/red_light.png")

var _finger: Node2D
var _oxi: Node


## 惰性解析兄弟节点（都在父节点 Acts/Arm 之下）。不赶在 ready 一次解析，
## 挂载首帧没拿到就下一帧再试，稳。
func _ensure_refs() -> bool:
	if _finger == null:
		_finger = get_node_or_null("../Targets/Finger") as Node2D
	if _oxi == null:
		_oxi = get_node_or_null("../Interacts/Oximeter") as Node
	return _finger != null and _oxi != null


func _process(_delta: float) -> void:
	if not _ensure_refs():
		return
	# 解锁 / 换幕 / 做完都是运行时才变的状态，逐帧重画最省心
	queue_redraw()


func _draw() -> void:
	if _finger == null or _oxi == null:
		return
	if not bool(_oxi.get("unlocked")) or bool(_oxi.get("solved")):
		return
	if bool(_oxi.get("solved")) or int(_oxi.get("_step_i")) >= 1:
		return

	# 圈心 = 视觉指尖：Finger 锚点 + RING_OFFSET。素材内容中心 ART_CENTER
	# 对齐这个点，锚点跟着缩放走，否则缩小后圆心会偏到左上。
	var c := to_local(_finger.global_position) + RING_OFFSET
	var ring_rect := Rect2(c - ART_CENTER * ART_SCALE, TEX_RING.get_size() * ART_SCALE)
	draw_texture_rect(TEX_RING, ring_rect, false,
			Color(1.0, 1.0, 1.0, RING_ALPHA))

	# 指尖上的圆点：同一块画布、同心，只让透明度慢慢呼吸
	var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
	draw_texture_rect(TEX_DOT, ring_rect, false,
			Color(1.0, 1.0, 1.0, 0.72 + 0.28 * k))
