class_name SunReveal
extends Node2D
## 关卡自己的「景」：纸面上的词填上之后，草地尽头的天里浮出一轮太阳。
##
## 它属于这一关的美术，所以放在关卡场景里；它不碰交互判定，
## 只是订阅 LevelDirector 的全局信号，听见对应 interact_id 就自己演。
## 二周目想换个颜色？那由交互带出来的 variant 决定（数据里的选项说了算）。
##
## 订阅的是 interact_answered（选对的那一刻），不是 interact_completed（台词念完）——
## 词落进空格，太阳就该同时爬起来，而不是等两句字幕说完才动。
##
## 绿太阳是「可以反悔的一眼」：演完交互会 emit interact_reverted，
## 这里收到就把太阳收回去、把颜色让回红色，下一次选 warm 还能再爬一遍。

@export var watch_interact_id: StringName = &""
@export var variant_green: StringName = &"green"
## 开场那轮「无颜色太阳」。正式美术里三张太阳（outline / red / green）画布与内容框完全一致，
## 所以换色不是「盖一张新图上去」，而是这一轮退、那一轮进 —— 交叉淡化，尺寸始终一样。
@export var outline_path: NodePath = ^"../../SunOutline"
## 「甜的」那条支线不归这里管：太阳不该跟着升起来，甜甜圈由 SweetReveal 自己演。
## 它同样是 hold_preview，回退时也不许把正在演的太阳一起拽下来。
@export var variant_sweet: StringName = &"sweet"
## 彩蛋分支用的贴图（正解用场景里本来那张）
@export var green_texture: Texture2D
@export var warm_halo: Color = Color(1.0, 0.55, 0.34, 1.0)
@export var green_halo: Color = Color(0.44, 0.92, 0.55, 1.0)
@export var warm_rays: Color = Color(1.0, 0.76, 0.52, 1.0)
@export var green_rays: Color = Color(0.58, 0.95, 0.64, 1.0)
@export var warm_wash: Color = Color(1.0, 0.72, 0.42, 1.0)
@export var green_wash: Color = Color(0.48, 0.90, 0.58, 1.0)
@export var final_scale: float = 1.0
@export var rise_duration: float = 1.4
## 收回去用多久（比升起来短一点，像光退得快）
@export var retract_duration: float = 0.9

var _sun: Sprite2D = null
var _halo: Sprite2D = null
var _rays: Sprite2D = null
var _wash: Sprite2D = null
## 场景里那轮无颜色的原太阳：新太阳浮起来的同时它退下去
var _outline: Sprite2D = null
## 这一轮是不是「已经把原太阳压下去了」——只有压过才负责还原，
## 免得和 SweetReveal（甜甜圈那条支线）抢同一个 alpha
var _outline_dimmed: bool = false
## 场景里原本那张（正解用的红太阳）—— 绿过一次之后要能还回来
var _warm_texture: Texture2D = null

var _t: float = 0.0
var _k: float = 0.0
var _revealed: bool = false
var _is_green: bool = false
## 升降只用一条补间：起新的之前必须先 kill 旧的，否则两条会抢同一个 _k
var _tw: Tween = null


func _ready() -> void:
	_sun = get_node_or_null("Sun") as Sprite2D
	_halo = get_node_or_null("Halo") as Sprite2D
	_rays = get_node_or_null("Rays") as Sprite2D
	_wash = get_node_or_null("Wash") as Sprite2D
	_outline = get_node_or_null(outline_path) as Sprite2D

	if _sun != null:
		_warm_texture = _sun.texture
		_sun.modulate.a = 0.0
	for s in [_halo, _rays, _wash]:
		var sp := s as Sprite2D
		if sp != null:
			sp.modulate.a = 0.0

	LevelDirector.interact_answered.connect(_on_interact_answered)
	LevelDirector.interact_reverted.connect(_on_interact_reverted)


func _exit_tree() -> void:
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	if LevelDirector.interact_reverted.is_connected(_on_interact_reverted):
		LevelDirector.interact_reverted.disconnect(_on_interact_reverted)


func _on_interact_answered(interact_id: StringName, variant: StringName) -> void:
	if interact_id != watch_interact_id:
		return
	if variant == variant_sweet:
		return
	var is_green: bool = variant == variant_green
	_apply_tint(is_green)
	# 已经升起来了（绿 → 红）：只换色，不再爬第二遍
	if _revealed and _k >= 0.999:
		return
	_revealed = true
	_rise()


func _on_interact_reverted(interact_id: StringName, variant: StringName) -> void:
	if interact_id != watch_interact_id:
		return
	if variant == variant_sweet:
		return
	# 只收回自己这一眼：万一回退的是别的分支，别把正在演的太阳也拽下来
	if _revealed and _is_green != (variant == variant_green):
		return
	_revealed = false
	_retract()


func _rise() -> void:
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(self, "_k", 1.0, rise_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _retract() -> void:
	_kill_tween()
	_tw = create_tween()
	_tw.tween_property(self, "_k", 0.0, retract_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _kill_tween() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = null


## 换色：贴图 + 光晕 / 光线 / 地面反光的色调。alpha 一律从 0 起，
## 具体透明度交给 _process 按 _k 算，免得换色的一帧整体闪一下。
func _apply_tint(is_green: bool) -> void:
	_is_green = is_green
	if _sun != null:
		var tex: Texture2D = _warm_texture
		if is_green and green_texture != null:
			tex = green_texture
		if tex != null:
			_sun.texture = tex
	if _halo != null:
		var h := green_halo if is_green else warm_halo
		_halo.modulate = Color(h.r, h.g, h.b, _halo.modulate.a)
	if _rays != null:
		var r := green_rays if is_green else warm_rays
		_rays.modulate = Color(r.r, r.g, r.b, _rays.modulate.a)
	if _wash != null:
		var w := green_wash if is_green else warm_wash
		_wash.modulate = Color(w.r, w.g, w.b, _wash.modulate.a)


func _process(delta: float) -> void:
	_t += delta
	# 原太阳 → 新太阳是交叉淡化：同一时刻一退一进，两张图同尺寸、同一位置，
	# 看上去是那轮太阳自己变了颜色，而不是凭空盖上来一张新图。
	if _outline != null:
		if _k > 0.001:
			_outline.modulate.a = clampf(1.0 - _k, 0.0, 1.0)
			_outline_dimmed = true
		elif _outline_dimmed:
			_outline.modulate.a = 1.0
			_outline_dimmed = false
	if _k <= 0.001:
		if _sun != null and _sun.visible:
			# 收干净了才关掉：留着 visible=true 会让它继续参与每帧的变换
			_sun.visible = false
			for s in [_halo, _rays, _wash]:
				var sp := s as Sprite2D
				if sp != null:
					sp.visible = false
		return
	var breath: float = Vfx.breathe(_t, 0.28)

	if _sun != null:
		_sun.visible = true
		# 不缩不弹：和原太阳 1:1 对上，淡化才有「同一轮太阳」的错觉
		_sun.scale = Vector2.ONE * final_scale
		_sun.modulate.a = clampf(_k, 0.0, 1.0)
	if _halo != null:
		_halo.visible = true
		_halo.scale = Vector2.ONE * (520.0 * (1.0 + 0.035 * breath) / 256.0)
		_halo.modulate.a = 0.50 * _k * (0.82 + 0.18 * breath)
	if _rays != null:
		_rays.visible = true
		_rays.rotation += delta * (0.05 + 0.07 * _k)
		_rays.scale = Vector2.ONE * (760.0 * (1.0 + 0.02 * breath) / 512.0)
		_rays.modulate.a = 0.26 * _k * (0.72 + 0.28 * breath)
	if _wash != null:
		_wash.visible = true
		_wash.modulate.a = 0.17 * _k * (0.86 + 0.14 * breath)

