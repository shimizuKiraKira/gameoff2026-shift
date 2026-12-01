class_name SwayFollower
extends Node2D
## 让一层东西跟着景一起做那一下极轻的呼吸。
##
## 第三大关的屋子是活的：背景四层按景深各自偏一点（`BedroomStage._process`），
## 而交互层 —— 妈妈递毛巾的那只手、柜上的药和糖、上发条的八音盒、摊开等着接东西的手 ——
## 原本钉死在原地。屋子在呼吸、摆在上面的东西不动，一眼就看得出画面是两层贴在一起的。
##
## 这里不自己定节奏：幅度 / 频率 / 相位全部从景的 `layer_offset()` 取，
## 也就是背景正在用的那一段呼吸本身。改景里的 `breathe_px` / `breathe_hz`，
## 背景和交互层会一起变，永远错不开。
##
## 只跟「呼吸」，不跟鼠标视差：视差是镜头在动。交互件若跟着鼠标跑，
## 玩家越想把指针挪到那件东西上，它越往旁边让 —— 点击手感会变差。
##
## 挂法：挂在装交互件的那个容器上（`Interacts`），**不要**挂到交互件自己身上 ——
## 那会把预制体根节点的 position 变成每帧覆盖，和它们自己的位移补间抢同一个属性。
## 整层一起平移，命中判定（`to_local`）与高亮中心（`hint_center`）会一起跟着走，
## 所以点下去还是原来那件东西，点击区域不变。

## 景在哪（默认：与容器同级的 `Stage`）
@export var stage_path: NodePath = ^"../Stage"
## 这一层坐在哪个景深：与景里的 `DEPTH_*` 同一套数字（1.0 = 最靠前的那一层）
@export_range(0.0, 1.5, 0.05) var depth: float = 1.0

## 景只按「有没有 layer_offset()」认，不认具体是哪个脚本 —— 换个关也能借去用
var _stage: Node2D = null
var _base: Vector2 = Vector2.ZERO


func _ready() -> void:
	_base = position
	var node := get_node_or_null(stage_path)
	if node is Node2D and node.has_method("layer_offset"):
		_stage = node as Node2D
		# 排在景后面跑：读到的才是这一帧的呼吸，不是上一帧的
		process_priority = 1
		return
	# 找不到会呼吸的景就老老实实待着 —— 这个脚本被别的关借去时不该把东西顶飞
	set_process(false)


func _process(_delta: float) -> void:
	var offset: Vector2 = _stage.call("layer_offset", depth)
	position = _base + offset
