class_name MenuDecor
extends Control
## 开始界面（第一态）的画外点缀：两朵云 + 一只燕子风筝 + 一角西瓜。
##
## 分工只有两条：
##   云  —— 透明度很低，慢到几乎看不出在动，只让画面喘气；永远排在选项图层下面。
##   风筝 / 西瓜 —— 自带一圈暖光晕（呼吸）+ 很小的位置抖动 / 转角抖动，
##                 像被风吹着挂在画上，但不抢字。
##
## 基准透明度、基准位置全部读场景里摆好的值（modulate / position），
## 这里只叠一层偏移 —— 所以美术挪图时不用改脚本。

## 云横向漂移幅度（px，峰值）
@export var cloud_sway: float = 7.0
## 云透明度呼吸幅度（相对基准值的比例，0.12 = ±12%）
@export var cloud_breath: float = 0.12
## 风筝 / 西瓜的位置抖动幅度（px，峰值）
@export var shake_px: float = 1.8
## 风筝 / 西瓜的转角抖动幅度（度，峰值）
@export var shake_deg: float = 1.1
## 光晕呼吸下限（相对基准 alpha，1.0 = 不呼吸）
@export var glow_floor: float = 0.55
## 光晕的缩放呼吸幅度（相对基准值的比例）
@export var glow_puff: float = 0.07

@onready var _cloud_a: TextureRect = $CloudA
@onready var _cloud_b: TextureRect = $CloudB
@onready var _kite: Control = $Kite
@onready var _melon: Control = $Melon

var _t: float = 0.0
var _cloud_home: Array[Vector2] = []
var _cloud_alpha: Array[float] = []
var _shake_home: Array[Vector2] = []
var _glow: Array[TextureRect] = [null, null]
var _glow_alpha: Array[float] = [1.0, 1.0]
var _glow_scale: Array[float] = [1.0, 1.0]


func _ready() -> void:
	_cloud_home = [_cloud_a.position, _cloud_b.position]
	_cloud_alpha = [_cloud_a.modulate.a, _cloud_b.modulate.a]
	_shake_home = [_kite.position, _melon.position]

	# 光晕挂在各自的 Control 下面，按名字取，不依赖子节点顺序
	var hosts: Array[Control] = [_kite, _melon]
	for i in range(hosts.size()):
		var glow := hosts[i].get_node_or_null("Glow") as TextureRect
		if glow == null:
			continue
		glow.pivot_offset = glow.size * 0.5
		_glow[i] = glow
		_glow_alpha[i] = glow.modulate.a
		_glow_scale[i] = glow.scale.x


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_drift_cloud(0, 0.0)
	_drift_cloud(1, 2.6)
	_shake_node(0, 0.0)
	_shake_node(1, 1.7)
	_breathe_glow(0, 0.0)
	_breathe_glow(1, 1.1)


## 云：两个不同周期的正弦叠在一起，横着慢慢晃，顺带上下浮一点
func _drift_cloud(i: int, phase: float) -> void:
	var node: TextureRect = _cloud_a if i == 0 else _cloud_b
	var home: Vector2 = _cloud_home[i]
	var t := _t + phase
	node.position = home + Vector2(
			sin(t * 0.13) * cloud_sway,
			sin(t * 0.09 + 0.8) * cloud_sway * 0.35)
	node.modulate.a = _cloud_alpha[i] * (1.0 + sin(t * 0.07) * cloud_breath)


## 风筝 / 西瓜：位置和转角各用两条不同频率的正弦，避免看出「周期感」
func _shake_node(i: int, phase: float) -> void:
	var node: Control = _kite if i == 0 else _melon
	var home: Vector2 = _shake_home[i]
	var t := _t + phase
	node.position = home + Vector2(
			sin(t * 1.9) * 0.6 + sin(t * 3.3) * 0.4,
			cos(t * 1.5) * 0.6 + cos(t * 2.8) * 0.4) * shake_px
	node.rotation = deg_to_rad(shake_deg) * (
			sin(t * 1.3) * 0.62 + sin(t * 2.9) * 0.38)


func _breathe_glow(i: int, phase: float) -> void:
	var glow := _glow[i]
	if glow == null:
		return
	var t := _t + phase
	var k: float = 0.5 + 0.5 * sin(t * 1.05)
	glow.modulate.a = _glow_alpha[i] * (glow_floor + (1.0 - glow_floor) * k)
	var s: float = _glow_scale[i] * (1.0 + glow_puff * (k - 0.5) * 2.0)
	glow.scale = Vector2(s, s)
