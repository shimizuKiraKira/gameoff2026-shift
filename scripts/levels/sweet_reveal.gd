class_name SweetReveal
extends Node2D
## 关卡自己的「景」：填词关里选「甜的」，太阳该在的地方浮出一只甜甜圈。
##
## 它和 SunReveal 是一对：同一件交互（mem03_sun）的两种 variant 各演各的 ——
## SunReveal 管 warm / green，这里只管 sweet。
##
## 「甜的」是一条 hold_preview 支线（和绿太阳一样是「可以反悔的一眼」）：
## 词落进空格、甜甜圈浮起来、两句台词念完，交互 emit interact_reverted，
## 这里收到就把它收回去，选择权交回玩家。下一次再选它，照样从 _k = 0 重新弹一遍 ——
## 所以升降都用补间走 _k，而不是直接切 visible，来回选也不会留下残余。
##
## 甜甜圈不参与判定，也不碰交互状态：它只订阅 LevelDirector 的全局信号。

@export var watch_interact_id: StringName = &""
@export var variant_sweet: StringName = &"sweet"
## 开场那轮「无颜色太阳」。选甜的时它退下去、甜甜圈浮上来 —— 交叉淡化，
## 不是把甜甜圈直接盖在太阳上（绿太阳那条支线也是这么做的，见 sun_reveal.gd）。
@export var outline_path: NodePath = ^"../../SunOutline"

## 贴图是 320×320；和太阳一样按 1:1 摆，换过去的时候不会有「缩小了一号」的感觉
@export_range(0.1, 2.0, 0.01) var final_scale: float = 1.0
@export var rise_duration: float = 1.0
## 收回去比浮起来快一点，像糖化掉
@export var retract_duration: float = 0.7
## 悬浮的幅度（像素）与频率（Hz）：停在那里也不会死板
@export var bob_px: float = 4.0
@export var bob_hz: float = 0.9
@export var wobble: float = 0.05

@export_group("Halo")
@export var halo_size_px: float = 430.0
@export var halo_alpha: float = 0.34
@export var halo_color: Color = Color(1.0, 0.80, 0.78, 1.0)

var _donut: Sprite2D = null
var _halo: Sprite2D = null
## 场景里那轮无颜色的原太阳：甜甜圈浮起来的同时它退下去
var _outline: Sprite2D = null
## 只有自己压过才负责还原，别和 SunReveal 抢同一个 alpha
var _outline_dimmed: bool = false

var _t: float = 0.0
## 0 = 完全收起，1 = 完全浮起
var _k: float = 0.0
var _shown: bool = false
## 只用一条补间：起新的之前先 kill 旧的，否则两条会抢同一个 _k
var _tw: Tween = null


func _ready() -> void:
	_donut = get_node_or_null("Donut") as Sprite2D
	_halo = get_node_or_null("Halo") as Sprite2D
	_outline = get_node_or_null(outline_path) as Sprite2D

	for s in [_donut, _halo]:
		var sp := s as Sprite2D
		if sp != null:
			sp.modulate.a = 0.0
			sp.visible = false

	LevelDirector.interact_answered.connect(_on_interact_answered)
	LevelDirector.interact_reverted.connect(_on_interact_reverted)


func _exit_tree() -> void:
	if LevelDirector.interact_answered.is_connected(_on_interact_answered):
		LevelDirector.interact_answered.disconnect(_on_interact_answered)
	if LevelDirector.interact_reverted.is_connected(_on_interact_reverted):
		LevelDirector.interact_reverted.disconnect(_on_interact_reverted)


# ---------------------------------------------------------------- 信号

func _on_interact_answered(interact_id: StringName, variant: StringName) -> void:
	if interact_id != watch_interact_id or variant != variant_sweet:
		return
	_shown = true
	_rise()


func _on_interact_reverted(interact_id: StringName, variant: StringName) -> void:
	if interact_id != watch_interact_id or variant != variant_sweet:
		return
	if not _shown:
		return
	_shown = false
	_retract()


# ---------------------------------------------------------------- 升降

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


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
	_t += delta
	# 原太阳退、甜甜圈进：交叉淡化，和太阳换色用的是同一套（同一位置、同一尺寸）
	if _outline != null:
		if _k > 0.001:
			_outline.modulate.a = clampf(1.0 - _k, 0.0, 1.0)
			_outline_dimmed = true
		elif _outline_dimmed:
			_outline.modulate.a = 1.0
			_outline_dimmed = false
	if _k <= 0.001:
		# 收干净了才关掉：留着 visible=true 会继续参与每帧的变换
		if _donut != null and _donut.visible:
			_donut.visible = false
		if _halo != null and _halo.visible:
			_halo.visible = false
		return

	var fade: float = clampf(_k, 0.0, 1.0)

	if _donut != null:
		_donut.visible = true
		# 不再从 0.18 弹大：太阳退到哪儿、甜甜圈就长到哪儿，中间没有「缩一号」的跳变
		_donut.scale = Vector2.ONE * final_scale
		_donut.modulate.a = fade
		_donut.position = Vector2(0.0, sin(_t * TAU * bob_hz) * bob_px * _k)
		_donut.rotation = sin(_t * TAU * bob_hz * 0.6) * wobble * _k

	if _halo != null:
		_halo.visible = true
		var breath: float = Vfx.breathe(_t, 0.28)
		var w: float = maxf(float(_halo.texture.get_width()) if _halo.texture != null else 256.0, 1.0)
		_halo.scale = Vector2.ONE * (halo_size_px * (1.0 + 0.035 * breath) / w)
		_halo.modulate = Color(halo_color.r, halo_color.g, halo_color.b,
				halo_alpha * _k * (0.82 + 0.18 * breath))
