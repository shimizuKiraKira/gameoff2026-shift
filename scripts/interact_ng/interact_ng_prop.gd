class_name InteractNgProp
extends BaseInteract
## 二周目「一件东西」的多步交互。
##
## 与一周目的预制体最大的区别：**屏幕上不出现任何文字**。
## 玩家能看到的只有三样东西 —— 物件发光（全局高亮）、手形光标、以及
## 空中那圈虚线框（拖动目标）。所以每一步「现在该做什么」必须靠画面本身说清楚：
## 虚线框只在该拖的时候出现，擦拭的方向线只在该擦的时候出现，发条只在该转的时候有光圈。
##
## 动作本身不写死在这里，来自 InteractData.steps（NgStep 的序列）：
##   click     点一下（盒盖 / 发条 / 夹口 / 夹背）
##   drag_snap 按住拖到虚线框里松手（盒身 / 毛巾 / 夹子 / 被子）
##   wind      按住顺时针绕圈（发条）
##   wipe      按住沿一个方向擦够距离，擦 N 次（前臂）
##   hold      在目标上按住 N 秒（被子盖到胸口之后）
##
## 存档：除了基类的三个标记，还记「做到第几步」和「这件东西此刻在哪」。

enum Mode { NONE, DRAG, WIND, WIPE, HOLD }

## 箭头 / 虚线圆圈提示素材的绘制助手（唯一的箭头、圆圈图像来源）
const NgGuideArt := preload("res://scripts/levels_ng/ng_guide_art.gd")

## 推进一步时喊一声（step = 新的步号）。
## 关卡的景靠它换贴图：毛巾点一下之后要从「搭在盆沿」换成「叠好的方块」，
## 这一步发生在交互内部，景不该去轮询 step。
signal step_advanced(interact_id: StringName, step: int)
## 计数类步骤（擦 / 绕）每完成一次喊一声，index 是这一次做完后的累计次数。
## 策划书要求「第一次擦完一个来回」就出台词，而不是等三次全做完 ——
## 那句话的时机只能从这里拿。
signal step_counted(interact_id: StringName, index: int, count: int)

## 会被拖动的本体
@export var body_path: NodePath
## 本体的抓取半径（吸附区按策划书 ≥ 96×96，这里默认就比它宽）
@export var body_radius_px: float = 82.0
## 本体的抓取矩形（半宽 × 半高，以本体中心为准）。
## 填了就用矩形，不填才退回 body_radius_px 的圆。
## 毛巾 170×110、被子 700×200 这类长条，圆半径必然盖不住四个角 ——
## 玩家捏住角拖不动，会以为"这个东西点不动"。
@export var body_hit: Vector2 = Vector2.ZERO
## 上发条时跟着转的那个节点（发条的指针 / 钥匙）
@export var spin_path: NodePath
## 第一步做完要掀开的那个铰链（盒盖）。留空就不掀。
##
## 盒盖在画面上是一片 160×60 的薄片。让它绕后缘转 100° 是物理正确的，
## 但正交视角下它就变成一块 160 高的竖板，像块飘在天上的木板。
## 所以这里不转，改成「抬起一点 + 纵向压扁」—— 正交视角里"掀开"就是
## 盒盖朝远处倒下去、只看得见一条边，压扁 0.34 正好是那个形状。
@export var hinge_path: NodePath
@export var hinge_lift_px: float = 20.0
@export var hinge_squash: float = 0.34
## 可开合的夹口（血氧夹的上颚）：挂在一个铰链节点下，绕它转。
@export var jaw_path: NodePath
@export var jaw_open_deg: float = -13.0
## 拖错地方时回到哪（留空 = 回到初始位置）
@export var home_path: NodePath
## 全部做完之后本体该停在哪（留空 = 停在原地）。
## 毛巾擦完会停在手背上，正好压住下一件要夹的血氧夹 —— 所以它要回水盆里。
@export var rest_path: NodePath

## 「拖到这儿」那支箭头：默认全部走素材（`NgGuideArt`）。
##
## **例外：开头八音盒的「箭头」**（用户指定这一处不换）——
## 挂了 `drag_arrow_tex` 且 `legacy_arrow = true` 的预制体仍走旧箭头路径：
## 拖动箭头用那张手绘贴图（`arrow_drag.png`），发条的方向尖仍是代码画的
## 空心三角。**虚线圆圈（落点圈 / 收拢圈 / 招手环 / 进度轨）一律用素材**，
## 不受这个开关影响 —— 用户明确要求圈还是新的。
@export var legacy_arrow: bool = false

## 闲置时的两类圈：招手那圈不会动的虚线圆（`_draw_idle_glow`），
## 以及点击步骤钉在部件上的「点这里」收拢圈（`_draw_tap_pip`）。
##
## 开头八音盒关掉这一项：用户指定它闲置时不画任何圈 —— 只保留
## 拖动步骤柜面上的落点小虚线圈和那支手绘箭头。其余交互默认照旧。
## 注意这只关「画圈」：闲置压暗与箭头提亮的内部状态（_glow/_ping）
## 不受影响，招手机制照常运转，只是不再把圈画出来。
@export var idle_rings: bool = true

## 只关「圈」、不关箭头：NG2 的点击交互（仪器 / 护士 / 手）闲置时会冒出
## 两类虚线圈（静止招手圈 + 呼吸环），用户点名不要；糖罐本体那圈也不要。
## 关掉后压暗 / 箭头提亮照常，点击判定完全不受影响。
## 拖动目标圈是另一条分支（`_draw_snap_frame`），由 `snap_ring_visible` 单独管。
@export var ambient_rings: bool = true

## 拖动落点圈画不画。NG2 柜面的目标圈要保留（且圈底与桌顶线相切），
## 所以只把本体周围的圈关掉，不动这一个。
@export var snap_ring_visible: bool = true

## 目标圈相对判定点的画位偏移。判定仍用 CabTop 原位置（落点更宽容）；
## 只把画出来的圈抬起来跟桌顶线相切。
@export var snap_ring_draw_offset: Vector2 = Vector2.ZERO

@export var drag_arrow_tex: Texture2D
@export var drag_arrow_tip_px: Vector2 = Vector2(21, 244)
@export var drag_arrow_angle_deg: float = 127.7
@export var drag_arrow_len_px: float = 283.0
## 画到画面上时箭头多长、朝哪个方向（度，屏幕坐标 y 向下）——
## 150° = 朝左下。落点圈在目标左下方时用它，箭尖正好落在圈外沿。
@export var drag_arrow_len: float = 132.0
@export var drag_arrow_point_deg: float = 150.0

## 被子专用：把「按住随便拖」收成「只沿引导箭头往上拉一段」。
##
## 打开之后，拖动时本体 x 恒等于这一步的起手 x（被子 871），y 最多到
## `_slide_dest()` —— 也就是画面里那支虚线箭头与终点横线标出的高度
## （初始 606 往上 `span_px` 100px = 506）。再继续往上拖就停在那个上限。
## 下限不动：往下拖仍是原来的行为；松手判定、补间、按住盖到胸口那一步也都不变。
##
## 其余预制体（八音盒 / 毛巾 / 血氧夹 / 抢救关的拖动件）一律不开这个开关，
## 保持可以任意方向拖动。
@export var drag_lock_vertical: bool = false

## 拖动时允许从这一步起手点**向下**超出多少 px（0 = 不限制，其余交互不变）。
##
## 被子要它：起手位置就是床上的自然位置，再往下拖，被子上沿会离开
## 手臂/手腕的静态画稿，露出一截不该露的床单，穿帮。策划给的极限是
## 往下约 75px（被子上沿从 y≈476 落到 y≈550，再低就不行）。
@export var drag_down_limit_px: float = 0.0

## 吸附落位时本体额外要挪多少（留零 = 判定圆心就是本体中心）。
##
## 判定圆心画的是「这块地方」，本体的重心未必在那儿：八音盒的盒底在中心下方
## 63 px，柜面上的落点圈却要和柜面**相切**，圆心就抬到了柜面上方 ——
## 不加这个偏移，盒子会悬在柜面上一截。填 (0, 17) 让它落下去踩在柜沿上。
@export var land_offset: Vector2 = Vector2.ZERO

## 拖动途中把歪斜的画稿逐渐扶正（二周目第二关的糖罐）。
##
## 填初始歪角（度，与 Godot 旋转同号）：本体还在起手点时全歪，越接近
## 落点越正，吸附落位那一刻正好立直。进度按「本体离落点多近」算，并把
## `land_offset` 那一段落位补间也算进全程 —— 松手没够着弹回起手点时，
## 画稿会跟着歪回去；拖到一半的每一帧都是连续的，没有跳变。
## 旋转作用在 `straighten_path` 指向的节点（留空 = 整个能力关闭）。
@export var straighten_deg: float = 0.0
@export var straighten_path: NodePath

## 擦拭方向箭头的落点微调（只作用在这一件的 wipe 步骤上）。
##
## 折叠方块的贴图中心比 Rig 低一截（毛巾约 31px），直接拿目标圈心画箭头，
## 线就从方块上半截穿过去，看着「箭头指着别处」。这里把整支箭头压到
## 方块／前臂的视觉中线；别的预制体留零，行为不变。
@export var wipe_arrow_offset: Vector2 = Vector2.ZERO

## 用物件上的「某一尖端」而不是本体中心去碰判定圈：填尖端相对本体中心的偏移。
##
## 血氧夹是唯一开这个开关的：要夹的是食指头，真正该碰到那个点的是夹口伸出来
## 的那根针，不是把整个夹子拖过去盖住它。填 (-30,-32) 之后，松手时判的是
## `本体中心 + (-30,-32)` 离目标圈有多远；而 `land_offset (30,32)` 正好是它的
## 反向，落位补间结束时针头就精确停在圈心，判定和画面是同一个点。
##
## 留零 = 退回老行为（本体中心对圈心），八音盒 / 毛巾 / 被子都不受影响。
@export var tip_judge_offset: Vector2 = Vector2.ZERO

## 推进一步时本体「提亮」的幅度（0 = 关掉这一下提亮）。
##
## 默认 0.35：modulate 短暂冲到 1.35 再回落，告诉玩家「刚才那下算数」。
## 在浅底画稿上这一下读起来就是「整件东西白了一下」—— 被子不要它：
## 成功之后与过渡期间，被子要一直保持原本的美术样式（策划反馈）。
@export var pulse_brighten: float = 0.35

## 当前这批步骤（由关卡在场景里赋 InteractData，steps 从 data 里取）
var _steps: Array[NgStep] = []

var _body: Node2D = null
var _straighten: Node2D = null
var _spin: Node2D = null
var _hinge: Node2D = null
var _hinge_home: Vector2 = Vector2.ZERO
var _hinged: bool = false
var _jaw: Node2D = null
var _jaw_open: bool = false
## 这一步要"亮"出来的那件景（水盆 / 手臂）
var _hl_node: CanvasItem = null
var _hl_was: CanvasItem = null
## 正在念「做完这一下」的台词：这时候不允许存档（中间态存下来读回去接不上）
var _resolving: bool = false
var _home: Vector2 = Vector2.ZERO
## 当前这一步开始时本体在哪 —— 拖错了、擦完了都回到这里
var _step_home: Vector2 = Vector2.ZERO
var _step_i: int = 0
var _counter: int = 0
var _wound: float = 0.0
var _hold_t: float = 0.0
## 按住时按下的那一点（进度圈画在这里，不画在本体中心）
var _hold_anchor: Vector2 = Vector2.ZERO
## 按住开始时本体的位置（hold_move 从这里起算）
var _hold_home: Vector2 = Vector2.ZERO
var _mode: Mode = Mode.NONE

var _drag_ok: bool = false
var _grab_off: Vector2 = Vector2.ZERO
var _last_angle: float = 0.0
var _wipe_origin: Vector2 = Vector2.ZERO
var _wipe_best: float = 0.0
## 本体在动的时候用补间归位；同一属性只允许一条补间活着
var _move_tw: Tween = null


# ---------------------------------------------------------------- 引导
#
# 二周目一个字的提示都不给，卡住时唯一的救兵是画面自己动起来。
# 这里管两套东西：
#   1) 常驻的「方向箭头」—— 能转的部件画一圈顺时针弧箭头，能拖的画一支直线箭头
#   2) 闲置 5 秒之后的「自己招手」—— 部件压暗 + 一圈静止虚线圆 + 箭头提到最实
# 阈值 / 表现 / 解除条件写死在下面这几个常量里，也抄在
# docs/二周目_前两关_引导说明.md —— 改这里等于改规格。

## 闲置多少秒开始招手（从解锁 / 换步 / 最后一次有效操作起算）
const IDLE_AFTER := 5.0
## 一次招手演多久（里面三拍）
const IDLE_BEAT := 1.4
## 招过一次之后，仍然没动就每隔这么久再招一次
const IDLE_REPEAT := 6.0
## 最多招几次；招满还没动，就留一层很轻的常亮微光（不再重复 ping）
const IDLE_MAX_PINGS := 3
## 招手时本体最深压到多少。白纸墨线里「亮」只能靠压暗表达 ——
## 加法白光在这个画风里等于没画（和 _sync_highlight 里那条注释同一个理由）。
const IDLE_DIM := 0.16
## 箭头的常驻透明度 / 招手时的上限
const ARROW_IDLE_A := 0.50
const ARROW_GLOW_A := 0.92

## 闲置计时（秒）
var _idle: float = 0.0
## 正在招手时 = 这次演到第几秒；-1 = 没在演
var _ping: float = -1.0
## 这一步招过几次手
var _pings: int = 0
## 招手结束后留下的余辉（0..1）
var _glow: float = 0.0
## 推进一步时那一下提亮（0..1，逐帧衰减）。
## 以前这里是一条补间，现在和闲置发光共用同一个逐帧赋值 —— 两条补间抢
## 同一个 modulate 的时候，先起的那条会把后起的那条按回白色。
var _pulse_v: float = 0.0


func _ready() -> void:
	_body = get_node_or_null(body_path) as Node2D
	_straighten = get_node_or_null(straighten_path) as Node2D
	_spin = get_node_or_null(spin_path) as Node2D
	_hinge = get_node_or_null(hinge_path) as Node2D
	if _hinge != null:
		_hinge_home = _hinge.position
	_jaw = get_node_or_null(jaw_path) as Node2D
	_home = _body.position if _body != null else Vector2.ZERO
	_step_home = _home
	if data != null:
		_steps = data.step_list()
	if _steps.is_empty():
		push_error("[ng] %s 的 InteractData 没有 steps" % name)
	super()

	# 这一件在本周目里已经做完了（自动进度 / 读档后重进这一关）：
	# 直接摆成做完的样子。不这么做的话，读档回来会看见八音盒又躺回被子上 ——
	# 玩家会以为刚才那一步白做了。
	if data != null and GameGlobal.is_interact_done(data.interact_id, LevelDirector.current_run()):
		_apply_completed_look()


## 把「已经做完」的画面直接摆好（不演、不发声）
func _apply_completed_look() -> void:
	solved = true
	unlocked = false
	_completed = true
	set_process(false)
	visible = not hide_on_complete
	modulate.a = 0.0 if hide_on_complete else 1.0
	_place_at_rest()
	_open_hinge_now()
	_sync_straighten()


## 逐帧同步「扶正」进度（straighten_deg ≠ 0 且挂了 straighten_path 才生效）。
## 没有当前步骤（全部做完 / 念收尾台词中）= 完全立直。
func _sync_straighten() -> void:
	if _straighten == null or is_zero_approx(straighten_deg):
		return
	var p := 1.0
	var step := _current()
	if step != null and _body != null and step.has_target():
		var tgt := _target_pos(step)
		var total := _step_home.distance_to(tgt)
		# land_offset 那一段也是「还差一点才到位」：把落位补间算进全程，
		# 松手吸附时画稿正好从歪到正走完最后一段，不会停在半路的角度。
		var seat := land_offset.length()
		var span := maxf(total - seat, 1.0)
		p = clampf(1.0 - (_body.position.distance_to(tgt) - seat) / span, 0.0, 1.0)
	_straighten.rotation = deg_to_rad(straighten_deg) * (1.0 - p)


## 夹口开合。单击夹口 → 张开；夹到手指后单击夹背 → 合拢。
func _set_jaw(open: bool, instant: bool = false) -> void:
	if _jaw == null or _jaw_open == open:
		return
	_jaw_open = open
	var to := deg_to_rad(jaw_open_deg) if open else 0.0
	if instant:
		_jaw.rotation = to
		return
	var tw := create_tween()
	tw.tween_property(_jaw, "rotation", to, 0.24) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 这一步有没有要"亮"出来的景。步骤一换就把它换过来，别留下上一件还在亮。
func _sync_highlight() -> void:
	var step := _current()
	var want: CanvasItem = null
	if step != null and not String(step.highlight_path).is_empty():
		want = get_node_or_null(step.highlight_path) as CanvasItem
	_hl_was = _hl_node
	_hl_node = want
	if _hl_was != null and _hl_was != want:
		_hl_was.modulate = Color.WHITE
	if want != null:
		# 白底上"变亮"是看不见的，所以高亮 = 轻轻压暗（0.86..1.0 呼吸）
		var k := 0.5 + 0.5 * sin(t * 3.4)
		want.modulate = Color(1.0 - 0.14 * k, 1.0 - 0.14 * k, 1.0 - 0.14 * k)


## 掀盖：抬起一点、纵向压扁（正交视角里"朝远处倒下去"的样子）
func _open_hinge(instant: bool) -> void:
	if _hinge == null or _hinged:
		return
	_hinged = true
	var to_pos := _hinge_home - Vector2(0.0, hinge_lift_px)
	var to_scale := Vector2(1.0, clampf(hinge_squash, 0.05, 1.0))
	if instant:
		_hinge.position = to_pos
		_hinge.scale = to_scale
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_hinge, "position", to_pos, 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_hinge, "scale", to_scale, 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _place_at_rest() -> void:
	if _body == null:
		return
	var rest := get_node_or_null(rest_path) as Node2D
	if rest == null:
		return
	_body.position = to_local(rest.global_position) + land_offset
	_step_home = _body.position


func _open_hinge_now() -> void:
	_open_hinge(true)


func hint_center() -> Vector2:
	if _body != null:
		return _body.global_position
	return super()


func _current() -> NgStep:
	if _step_i < 0 or _step_i >= _steps.size():
		return null
	return _steps[_step_i]


func _target(step: NgStep) -> Node2D:
	if step == null or not step.has_target():
		return _body
	return get_node_or_null(step.target_path) as Node2D


func _target_pos(step: NgStep) -> Vector2:
	var n := _target(step)
	if n == null:
		return Vector2.ZERO
	return to_local(n.global_position)


func _radius(step: NgStep) -> float:
	return step.radius_px if step != null else 60.0


## 画出来的那圈虚线框用多大。0 = 和判定半径一样（大多数步骤都是这样）。
func _draw_radius(step: NgStep) -> float:
	if step != null and step.draw_radius_px > 0.0:
		return step.draw_radius_px
	return _radius(step)


## 这一步是不是「沿方向滑一段」而不是「拖到某个点」。
## 被子这种没有明确落点、只有"拉到胸口"的交互用它，避免在画面外画一个够不着的虚线框。
func _is_slide(step: NgStep) -> bool:
	return step.span_px > 0.0 and step.dir.length() > 0.01 and not step.kind == "wipe"


func _slide_dest(step: NgStep) -> Vector2:
	return _step_home + step.dir.normalized() * step.span_px


func _near(p: Vector2, step: NgStep, use_body: bool = false) -> bool:
	var c := _target_pos(step)
	var r := _radius(step)
	if use_body:
		return _in_body(p)
	return p.distance_to(c) <= r


## 这一步的"起手点"：
##   有 target_path → 点在**目标**上（呼吸机的气流图标、血氧夹的夹口）
##   没有          → 点在**本体**上（被子、毛巾、盒盖）
## 不能一律用本体矩形：目标在几百像素外的展开层里时，本体判定永远点不中。
func _at_grab(p: Vector2, step: NgStep) -> bool:
	if step.has_target():
		return p.distance_to(_target_pos(step)) <= _radius(step)
	return _in_body(p)


## 点在不在「本体」上。长条物件走矩形，其余走半径。
func _in_body(p: Vector2) -> bool:
	if _body == null:
		return false
	if body_hit.x > 0.0 and body_hit.y > 0.0:
		var d := p - _body.position
		return absf(d.x) <= body_hit.x and absf(d.y) <= body_hit.y
	return p.distance_to(_body.position) <= body_radius_px


# ---------------------------------------------------------------- 输入

## 这一步现在能不能点。
##
## 默认能。只有「目标藏在展开层里」的交互（呼吸机只读面板）要覆盖它 ——
## 层还没展开时，里面的图标不该被点到。
func _hit_allowed(_step: NgStep) -> bool:
	return true


func _hit_test(p: Vector2) -> bool:
	var step := _current()
	# 整幕被藏起来的时候不能点得到：二周目第一关的被子在它那一幕出场之前就解锁了，
	# 玩家看着护士那只手的时候，落到「被子」那块看不见的地方一样会拖起来。
	if not is_visible_in_tree():
		return false
	if step == null or _mode != Mode.NONE:
		return _mode != Mode.NONE
	if not _hit_allowed(step):
		return false
	match step.kind:
		"click":
			return _near(p, step)
		"drag_snap":
			return _near(p, step, true)
		"wind":
			return _near(p, step, false)
		"wipe":
			return _near(p, step)
		"hold":
			return _at_grab(p, step)
	return false


func _on_press(p: Vector2) -> void:
	var step := _current()
	if step == null or _mode != Mode.NONE:
		return
	if not _hit_allowed(step):
		return
	match step.kind:
		"click":
			if _near(p, step):
				_play(step.sfx)
				_pulse()
				_advance()
		"drag_snap":
			if _near(p, step, true):
				_mode = Mode.DRAG
				_grab_off = _body.position - p
				_drag_ok = false
				_play(&"ng_pick")
		"wind":
			if _near(p, step):
				_mode = Mode.WIND
				_last_angle = (p - _target_pos(step)).angle()
				AudioDirector.restart_music()
		"wipe":
			if _near(p, step):
				_mode = Mode.WIPE
				_wipe_origin = p
				_wipe_best = 0.0
		"hold":
			if _at_grab(p, step):
				_mode = Mode.HOLD
				_hold_t = 0.0
				_hold_anchor = p
				_hold_home = _body.position if _body != null else Vector2.ZERO


## 手势一旦开始（DRAG / WIND / WIPE / HOLD），后续的移动与**松开**都改在
## _input 这一层接：_unhandled_input 会被任何 Control 截走，
## 而只要漏掉一次松开，_mode 就会永远停在 DRAG，这件东西从此点不动 ——
## 这是二周目第一关最容易出现的"卡住"。
func _input(event: InputEvent) -> void:
	if _mode == Mode.NONE or not is_live():
		return
	if event is InputEventMouseMotion:
		_on_motion(to_local((event as InputEventMouseMotion).position))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_on_release(to_local(mb.position))
			get_viewport().set_input_as_handled()


## 切出去 / 窗口失焦：手上还按着的东西要放下，否则回来时手势是"半截"的。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			cancel_gesture()


func _on_motion(p: Vector2) -> void:
	var step := _current()
	if step == null:
		return
	match _mode:
		Mode.DRAG:
			if _body != null:
				var want := p + _grab_off
				if drag_lock_vertical:
					# 水平锁死：光标怎么左右跑，本体都留在这一步的起手 x 上。
					want.x = _step_home.x
					# 向上只认一个上限：这一步的滑动终点（屏幕 y 越小越高）。
					# 不是 slide 的步骤没有终点，就不额外限高。
					if _is_slide(step):
						want.y = maxf(want.y, _slide_dest(step).y)
					# 下限：从起手点最多再向下拖 drag_down_limit_px（被子：再低就穿帮）
					if drag_down_limit_px > 0.0:
						want.y = minf(want.y, _step_home.y + drag_down_limit_px)
				_body.position = want
		Mode.WIND:
			var a := (p - _target_pos(step)).angle()
			var d := wrapf(a - _last_angle, -PI, PI)
			_last_angle = a
			# 只认顺时针（屏幕坐标 y 向下，所以角度增大 = 顺时针），
			# 且忽略那些「鼠标跳到另一边」的大跳变
			if d > 0.0 and d < 0.7:
				_wound += d
				_spin_visual()
				_wind_audio()
				if _wound >= float(step.count) * TAU:
					_play(step.sfx)
					_pulse()
					_advance()
		Mode.WIPE:
			if _body != null:
				_body.position = p
			var dir := step.dir.normalized()
			_wipe_best = maxf(_wipe_best, (p - _wipe_origin).dot(dir))


func _on_release(p: Vector2) -> void:
	var step := _current()
	if step == null:
		_mode = Mode.NONE
		return
	match _mode:
		Mode.DRAG:
			_end_drag(step)
		Mode.WIND:
			_mode = Mode.NONE
		Mode.WIPE:
			_end_wipe(step)
		Mode.HOLD:
			_mode = Mode.NONE
			_hold_t = 0.0
		Mode.NONE:
			pass


func _end_drag(step: NgStep) -> void:
	_mode = Mode.NONE
	if _body == null:
		return
	if _is_slide(step):
		var travelled := (_body.position - _step_home).dot(step.dir.normalized())
		if travelled >= step.span_px * 0.8:
			_move_body(_slide_dest(step), 0.22)
			_play(&"ng_sheet")
			_pulse()
			_advance(_slide_dest(step))
		else:
			_move_body(_step_home, 0.3)
		return
	var target := _target_pos(step)
	# 「拖到目标上」按玩家手里实际抓着的东西判：本体中心或自带的针尖，
	# 哪个压进圈里都算。旧版只认针尖，血氧夹的针尖在本体左上 (-30,-32)，
	# 玩家把夹子整个盖在红圈上反而差 44px 被判失败 —— 实报「拖到指尖没反应」。
	# 没有 tip_judge_offset 的物件两个点重合，行为完全不变。
	var tip := _body.position + tip_judge_offset
	var err := minf(_body.position.distance_to(target), tip.distance_to(target))
	if err <= _radius(step):
		# 落位点 + 偏移：盒底压到柜面上，而不是盒子中心停在圈心
		var seat := target + land_offset
		_move_body(seat, 0.18)
		_play(&"ng_snap")
		_pulse()
		_advance(seat)
	else:
		# 放歪了：本体弹回去，同时把目标圈亮一下。
		# 没有文字可以解释「不是这里」，只有这一下亮能纠正玩家。
		_deny = 1.0
		_play(&"ng_miss")
		_move_body(_step_home, 0.3)


func _end_wipe(step: NgStep) -> void:
	_mode = Mode.NONE
	if _wipe_best >= step.span_px:
		_counter += 1
		_play(step.sfx)
		# 每擦完一次单独响一声：一关里同一件东西通常没有别的确认反馈，
		# 玩家得知道"这一下算数、还剩两下"。
		_play(&"ng_tick")
		step_counted.emit(data.interact_id if data != null else &"",
				_counter, maxi(step.count, 1))
		if _counter >= maxi(step.count, 1):
			_advance()
		else:
			_mode = Mode.NONE
	else:
		# 擦得太短：毛巾弹回水盆，把方向线亮一下
		_deny = maxf(_deny, 0.7)
	if _body != null:
		_move_body(_step_home, 0.26)


func _on_process(delta: float) -> void:
	# 扶正要先于「没有步骤就返回」：最后一步落位的 0.18s 补间发生时
	# 步号已经越界，那一段的角度也得继续跟着本体走完。
	_sync_straighten()
	var step := _current()
	if step == null:
		return
	if _mode == Mode.DRAG and _body != null:
		if _is_slide(step):
			_drag_ok = (_body.position - _step_home).dot(step.dir.normalized()) >= step.span_px * 0.8
		else:
			# 和 _end_drag 用同一把尺：本体或针尖，谁压到圈里都算「拖对了」
			var tgt := _target_pos(step)
			var tip := _body.position + tip_judge_offset
			_drag_ok = minf(_body.position.distance_to(tgt),
					tip.distance_to(tgt)) <= _radius(step)
	elif _mode == Mode.HOLD:
		_hold_t += delta
		# 「按住时被子继续盖上来」：挪动量跟着按住进度走，松手由
		# cancel_gesture 弹回起手点。ease 用 smoothstep —— 起手轻、收尾轻。
		if _body != null and step.hold_move.length_squared() > 0.0:
			var hk := clampf(_hold_t / maxf(step.hold_seconds, 0.01), 0.0, 1.0)
			hk = hk * hk * (3.0 - 2.0 * hk)
			_body.position = _hold_home + step.hold_move * hk
		if _hold_t >= step.hold_seconds:
			_mode = Mode.NONE
			_hold_t = 0.0
			_play(step.sfx)
			_pulse()
			_advance()
	_sync_highlight()
	_tick_guide(delta)
	_apply_body_tint()
	if _deny > 0.0:
		_deny = maxf(0.0, _deny - delta * 0.85)


# ---------------------------------------------------------------- 引导：闲置与招手

## 闲置计时 + 招手的起落。只在「轮到这一件、且没做完」的时候走。
func _tick_guide(delta: float) -> void:
	_pulse_v = maxf(0.0, _pulse_v - delta / 0.42)
	if not is_live():
		return
	# 幕被整块藏起来的时候（二周目第一关：被子在还没轮到的那一幕里就解锁了），
	# 招手的三道环和那一声「哒」都不该发生 —— 玩家看的是另一幕，
	# 声音却从画面外面飘过来，只会以为卡了。
	if not is_visible_in_tree():
		return
	if _mode != Mode.NONE:
		# 手上正按着 = 玩家在操作，闲置直接清零
		_idle = 0.0
	if _ping >= 0.0:
		_ping += delta
		if _ping >= IDLE_BEAT:
			# 这一拍演完：留一点余辉（箭头比常态更实），计时从头再来。
			# 招满 IDLE_MAX_PINGS 次还不动，就停在常亮那一档，不再 ping ——
			# 一直闪会变成噪音，反而让玩家以为是 bug。
			_ping = -1.0
			_idle = 0.0
			_glow = 0.42 if _pings < IDLE_MAX_PINGS else 0.55
		return
	if _pings >= IDLE_MAX_PINGS:
		return
	_idle += delta
	if _idle >= (IDLE_AFTER if _pings == 0 else IDLE_REPEAT):
		_start_ping()


func _start_ping() -> void:
	_pings += 1
	_idle = 0.0
	_ping = 0.0
	# 第一步的招手格外轻地"哒"一声：眼睛在看别处的时候，声音比画面先到。
	# 只响第一下，后面几声不再打扰（玩家可能已经听见了，只是还在犹豫）。
	if _pings == 1:
		AudioDirector.play_sfx(&"ng_tick", -26.0)


## 玩家「下手」了：闲置从头算、余辉立刻收掉、招手次数归零。
##
## 只认按下 / 按键 / 换步 —— **鼠标移动不算**。玩家一边漫无目的地晃光标、
## 一边卡在这儿的时候，提示正该出来；光标在屏幕上溜达不代表他找到了东西。
func _mark_activity() -> void:
	_idle = 0.0
	_ping = -1.0
	_pings = 0
	_glow = 0.0


## 这一刻的"招手表"强度（0..1）：招手期间是三拍正弦，招完之后是余辉。
func _glow_strength() -> float:
	if _ping >= 0.0:
		var p := clampf(_ping / IDLE_BEAT, 0.0, 1.0)
		# 三拍，一拍比一拍弱一点（3 * PI 正好三个鼓包）
		return maxf(_glow, absf(sin(p * PI * 3.0)) * (1.0 - 0.22 * p))
	return _glow


## 箭头的透明度：常态偏淡（不抢画面），招手时提到最实。
func _arrow_alpha() -> float:
	return lerpf(ARROW_IDLE_A, ARROW_GLOW_A, clampf(_glow_strength(), 0.0, 1.0))


## 本体的明暗：推进那一下提亮，招手那三拍压暗。两件事叠在同一个 modulate 上，
## 所以只能有一处写它（这里），不能各起一条补间。
func _apply_body_tint() -> void:
	if _body == null:
		return
	# 轮不到自己了（做完了 / 被锁）：明暗一律还原。
	# 有的预制体（面板）做完之后还要留着 process 画波形，这里不还原就会
	# 把那层"招手压暗"永远停在物件上。
	if not is_live():
		_body.modulate = Color.WHITE
		return
	var k := 1.0 + pulse_brighten * _pulse_v - IDLE_DIM * _glow_strength()
	_body.modulate = Color(k, k, k, 1.0)


# ---------------------------------------------------------------- 推进

## home：这一步做完后本体的落位（留给下一步当起手点）。
## 不传就用当前坐标 —— 拖动是"补间过去"的，补间还没走完时当前坐标还在半路，
## 传进来才记得准（否则下一次放歪弹回会弹到半路那个点）。
func _advance(home: Variant = null) -> void:
	var done := _current()
	# 换了一步 = 问了一个新问题，闲置重新从 0 数起
	_mark_activity()
	_step_i += 1
	step_advanced.emit(data.interact_id if data != null else &"", _step_i)
	_counter = 0
	_wound = 0.0
	_mode = Mode.NONE
	_drag_ok = false
	if _body != null:
		# 拖动是「补间过去」的：调用这一刻 _body.position 还在松手那一点，
		# 不是补间终点。以前这里把 home 入参丢了，_step_home 就记成半路坐标 ——
		# 擦完一次回位会一次比一次偏（毛巾每擦一下往上飘 12px）。
		# 传了终点就认终点，没传才退回当前坐标。
		_step_home = home if home is Vector2 else _body.position
	if done != null and done.hinge == "open":
		_open_hinge(false)
	if done != null and done.announce:
		# 「点对了」要当场喊一声：关卡的景（爸爸的手）不能等台词念完才动
		announce_answered()
	if done != null:
		match done.jaw:
			"open":
				_set_jaw(true)
			"close":
				_set_jaw(false)
	_sync_highlight()
	if _step_i >= _steps.size():
		var rest := get_node_or_null(rest_path) as Node2D
		if rest != null:
			_step_home = to_local(rest.global_position) + land_offset
			_move_body(_step_home, 0.5)
		_scale_upgrade_done()
		return
	_pulse()


## 最后一步做完：音乐回到原速、念完这件东西的那句话，再交给 LevelDirector。
## 台词念完之前不 finish —— 否则「做完这一下」的那句话会被下一次解锁顶掉。
func _scale_upgrade_done() -> void:
	AudioDirector.set_music_pitch(1.0, 0.6)
	cue_success()
	_resolving = true
	var lines: Array = data.line_list() if data != null else []
	if not lines.is_empty():
		await LevelDirector.play_lines(lines)
	_resolving = false
	if is_inside_tree():
		# 走人之前把明暗还原：process 一关就再没人写 modulate 了，
		# 招手压暗到一半收尾的话，这件东西会永远留着一层灰。
		if _body != null:
			_body.modulate = Color.WHITE
		finish()


func is_resolving() -> bool:
	return _resolving


func _home_pos() -> Vector2:
	var n := get_node_or_null(home_path) as Node2D
	if n != null:
		return to_local(n.global_position)
	return _step_home


func _move_body(to: Vector2, dur: float) -> void:
	if _body == null:
		return
	if _move_tw != null and _move_tw.is_valid():
		_move_tw.kill()
	_move_tw = create_tween()
	_move_tw.tween_property(_body, "position", to, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 把本体立刻钉在落点上（跳过落位补间）。
## 给「落位后本体要消失、换成画在底图上的那一只」的交互用（血氧夹）：
## 补间还在跑时直接藏掉，本体和底图会差几十像素 —— 夹子像跳了一下。
func snap_to_home() -> void:
	if _move_tw != null and _move_tw.is_valid():
		_move_tw.kill()
		_move_tw = null
	if _body != null:
		_body.position = _step_home


func _spin_visual() -> void:
	if _spin == null:
		return
	var step := _current()
	var total: float = maxf(float(step.count) * TAU, 0.001)
	_spin.rotation = clampf(_wound / total, 0.0, 1.0) * float(step.count) * TAU


## 绕得越多，旋律越"上紧"：音高从 0.82 推到 1.0
func _wind_audio() -> void:
	var step := _current()
	var total: float = maxf(float(step.count) * TAU, 0.001)
	var k := clampf(_wound / total, 0.0, 1.0)
	AudioDirector.set_music_pitch(lerpf(0.82, 1.0, k), 0.0)


func _play(id: StringName) -> void:
	if not id.is_empty():
		AudioDirector.play_sfx(id)


## 每推进一步，本体轻轻亮一下（没有文字，就靠这一下告诉玩家「刚才那下算数」）
func _pulse() -> void:
	_pulse_v = 1.0


func _on_unlock() -> void:
	_mode = Mode.NONE
	# 轮到自己 = 重新开始数 5 秒
	_mark_activity()
	if _body != null:
		_body.modulate = Color.WHITE
	queue_redraw()


## 任何一次"下手"都算玩家还在试 —— 空点一下白色背景也算。
## 拦在这里而不是 _on_press：_on_press 只在命中判定通过时才被基类调用，
## 而一个在错误位置反复乱点的玩家，恰恰最需要那个提示。
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey:
		_mark_activity()
	super(event)


# ---------------------------------------------------------------- 画面提示（全部无文字）

## 放歪了 / 没擦够时，把「该去哪」再亮一下。没有文字可以解释，只能靠这一下纠正。
var _deny: float = 0.0

## 引导线一律「深墨 + 淡白晕」。
##
## 二周目整片浅底：纯白的虚线圈画在白柜子、白被单上等于没画 ——
## 第一关最容易卡死的地方就是「目标点看不见」。所以这里不借一周目那套白光，
## 改成深墨线 + 一圈白晕，深底浅底都读得出来。
const GUIDE_INK := Color(0.10, 0.10, 0.12)
const GUIDE_HALO := Color(1.0, 1.0, 1.0)


## 引导线的两色。默认「深墨 + 白晕」—— 二周目整片浅底用这一套。
##
## 但呼吸机的放大层是深色面板（0.13–0.17 的黑），深墨线正好和底色一个明度，
## 整支箭等于没画。所以颜色做成可覆盖的：谁把自己变暗了，谁就反过来给浅线。
func _guide_ink() -> Color:
	return GUIDE_INK


func _guide_halo() -> Color:
	return GUIDE_HALO


func _guide_arc(c: Vector2, r: float, a0: float, a1: float,
		width: float, alpha: float) -> void:
	draw_arc(c, r, a0, a1, 64, Color(_guide_halo(), alpha * 0.45), width + 3.0, true)
	draw_arc(c, r, a0, a1, 64, Color(_guide_ink(), alpha), width, true)


func _guide_line(a: Vector2, b: Vector2, width: float, alpha: float) -> void:
	draw_line(a, b, Color(_guide_halo(), alpha * 0.45), width + 3.0, true)
	draw_line(a, b, Color(_guide_ink(), alpha), width, true)


func _guide_dot(p: Vector2, r: float, alpha: float) -> void:
	draw_circle(p, r + 1.8, Color(_guide_halo(), alpha * 0.45), true, -1.0, true)
	draw_circle(p, r, Color(_guide_ink(), alpha), true, -1.0, true)

## 按住进度圈的半径。固定值、跟着按下点走 —— 不能拿本体半径去推：
## 被子 700×200，按本体半径算出来的圈有 160，一半在屏幕外。
const HOLD_RING_R := 46.0


func _draw() -> void:
	if not unlocked:
		return
	var step := _current()
	if step == null:
		return
	# 极简引导（血氧夹）：世界层一处圆圈都不画。红色引导在
	# Overlay/OxiGuide（滤镜之上）画，画在这里会被 desat=1.0 抽成灰。
	if step.clean_guide:
		return
	# 毛巾：连圈也不留，整件交互只剩一支实线箭头
	if step.arrow_only:
		_draw_arrow_only_guide(step)
		return
	# 闲置时那圈静止虚线圆画在最下面：它只是"看这里"，别盖住真正指路的箭头。
	# 开头八音盒（idle_rings=false）不画 —— 用户指定它闲置时不出现任何圈。
	# 门槛用 _ping/_glow 而不是 _glow_strength()：招手三拍的强度正弦每拍都过零，
	# 拿它当门槛会让静态的圈跟着闪三下。圈要么一直在，要么在玩家下手时一起收掉。
	if ambient_rings and idle_rings and (_ping >= 0.0 or _glow > 0.01):
		_draw_idle_glow(step)
	# 上发条这一步**不要**那圈通用呼吸环：它和发条自己的进度圈几乎同半径，
	# 两个圈叠在一起分不清哪个是「该转了」。这一步只留进度圈。
	if ambient_rings and step.kind != "wind":
		_draw_hint_ring()
	_draw_step_highlight(step)
	match step.kind:
		"drag_snap":
			_draw_snap_frame(step)
		"wind":
			_draw_wind_arc(step)
		"wipe":
			_draw_wipe_guide(step)
		"hold":
			_draw_hold_arc(step)
		"click":
			if ambient_rings and idle_rings:
				_draw_tap_pip(step)


## 「箭头尖」默认走 `NgGuideArt.arrow()` 素材；只有 `legacy_arrow`
## （开头八音盒）仍用这支代码画的空心三角。
func _guide_head(apex: Vector2, dir: Vector2, size: float, alpha: float) -> void:
	var n := dir.normalized()
	var l := Vector2(-n.y, n.x)
	_guide_line(apex, apex - n * size + l * size * 0.55, 2.4, alpha)
	_guide_line(apex, apex - n * size - l * size * 0.55, 2.4, alpha)


## 闲置那圈静止虚线圆围着谁转：
##   要抓起来拖的东西 → 本体（先得看见它才抓得动）
##   其余              → 这一步的目标（点盒盖就围盒盖，绕发条就围发条）
func _guide_center(step: NgStep) -> Vector2:
	if step != null and step.has_target() and step.kind != "drag_snap":
		return _target_pos(step)
	return _body.position if _body != null else Vector2.ZERO


func _guide_radius(step: NgStep) -> float:
	return _draw_radius(step)


## 闲置招手：一圈**静止**的虚线圆（2026-11-08 策划：撤掉向外扩散的三道环，
## 也撤掉招满后的呼吸环，只留一个不动的圈表示「还在这儿」）。
##
## 出现 / 收起的时机不变（闲置阈值 → 招手 → 余辉 → 玩家下手清零），
## 但半径和透明度都是常量 —— 圈本身不再带任何时间项，就是画在那儿的一个记号。
## 大物件（被子）按真实半径画出去会有半圈在屏幕外，所以半径封顶、圆心夹回画面。
func _draw_idle_glow(step: NgStep) -> void:
	var c := _clamp_on_screen(_guide_center(step), 120.0)
	var r0 := minf(_guide_radius(step) + 26.0, 118.0)
	# 0.40 = 旧版外扩环起手那一档的透明度，取它当常亮值
	NgGuideArt.ring(self, c, r0, 0.40, _guide_ink())


## 「这个能转，往这边转」：一段顺时针的弧 + 箭头素材 + 沿途三个小箭。
##
## 只画四分之三圈，缺口留在 12 点：弧有头有尾，玩家才读得出那是
## 「从这儿转到那儿」，而不是一圈装饰。屏幕坐标 y 向下，所以**角度增大 = 顺时针**。
## 弧本身是「路径」不是箭头，保留代码画的实线弧；方向指示交给素材箭头，
## 沿切线摆正（等比缩放 + 旋转）。
func _draw_turn_arrow(c: Vector2, r: float, alpha: float) -> void:
	var a0 := -PI * 0.5
	var sweep := TAU * 0.75
	var a1 := a0 + sweep
	_guide_arc(c, r, a0, a1, 2.4, alpha)
	var n1 := Vector2(cos(a1), sin(a1))
	# 切向 = 顺时针
	if legacy_arrow:
		_guide_head(c + n1 * r, Vector2(-sin(a1), cos(a1)), 18.0, alpha)
	else:
		NgGuideArt.arrow(self, c + n1 * r, Vector2(-sin(a1), cos(a1)), 36.0, alpha)
	# 沿途三个小箭：弧太长，只有一个箭头的话眼睛会漏掉
	for i in range(3):
		var a := a0 + sweep * (0.16 + 0.26 * float(i))
		var n := Vector2(cos(a), sin(a))
		if legacy_arrow:
			_guide_head(c + n * r + Vector2(-sin(a), cos(a)) * 8.0,
					Vector2(-sin(a), cos(a)), 12.0, alpha * 0.8)
		else:
			NgGuideArt.arrow(self, c + n * r + Vector2(-sin(a), cos(a)) * 14.0,
					Vector2(-sin(a), cos(a)), 26.0, alpha * 0.8)
	# 一个沿弧走的光点：静态箭头说明方向，会动的点说明「要一路转过去」
	var mp := fposmod(t * 0.42, 1.0)
	var ma := a0 + sweep * mp
	_guide_dot(c + Vector2(cos(ma), sin(ma)) * r, 3.2, alpha * (0.55 + 0.45 * sin(mp * PI)))


## 「把它拖到那儿」：从本体指向落点的一支箭头。
## 之前只有一个目标虚线圈 —— 圈告诉玩家「放在这」，箭头才告诉「从哪来」。
##
## 默认只有一种样子：箭尖压在落点圈外沿、箭尾贴本体边缘，整支是
## `NgGuideArt` 的素材箭头（等比缩放 + 旋转）。**例外**：`legacy_arrow`
## 且挂了 `drag_arrow_tex` 的（开头八音盒）仍是那张手绘贴图箭头。
func _draw_drag_arrow(from: Vector2, to: Vector2, step: NgStep, alpha: float) -> void:
	var d := to - from
	var dist := d.length()
	if dist < 46.0:
		return	# 目标就在手边，箭头会糊在物件上
	# 开头八音盒（legacy_arrow + drag_arrow_tex）：保留原手绘贴图箭头
	# （注意：只是箭头。目标虚线圈仍然是素材，见 `_draw_snap_frame`）
	if step.solid_arrow and drag_arrow_tex != null:
		_draw_tex_arrow(to, step, alpha)
		return
	var n := d / dist
	var start_gap := minf(_body_edge_radius(), dist * 0.42) if step.solid_arrow \
			else minf(30.0, dist * 0.25)
	var tip_gap := (_draw_radius(step) + 7.0) if step.solid_arrow \
			else minf(_draw_radius(step), dist * 0.32) + 14.0
	var a := from + n * start_gap
	var b := to - n * tip_gap
	var len := b.distance_to(a)
	if len < 40.0:
		return
	NgGuideArt.arrow(self, b, n, len, alpha)


## 手绘箭头贴图（仅开头八音盒的 legacy 引导在用）：把「箭尖」这一像素
## 摆到圈外沿，再按想要的指向转过来。
##
## 贴图是「箭尖在某个像素、箭头自身有个固定角度」的一张画稿，所以：
##   缩放 = 想要多长 / 画稿里箭尾到箭尖多长
##   转角 = 想要的指向 − 画稿自身的指向
## 位置则反推：让旋转后的箭尖正好落在 tip 上（`draw_texture` 以左上角为原点）。
func _draw_tex_arrow(to: Vector2, step: NgStep, alpha: float) -> void:
	var ang := deg_to_rad(drag_arrow_point_deg)
	var dir := Vector2(cos(ang), sin(ang))
	var tip := to - dir * (_draw_radius(step) + 7.0)
	var s := drag_arrow_len / maxf(drag_arrow_len_px, 1.0)
	var rot := ang - deg_to_rad(drag_arrow_angle_deg)
	var origin := tip - (drag_arrow_tip_px * s).rotated(rot)
	# 画稿是白填充 + 黑描边，跟着 0.5 的常态 alpha 一起淡会糊成灰线；
	# 这张图本身就是「画在纸上的箭头」，按 1.0 画，只在拖动中随呼吸略降
	var a := clampf(alpha * 2.0, 0.0, 1.0)
	draw_set_transform(origin, rot, Vector2(s, s))
	draw_texture(drag_arrow_tex, Vector2.ZERO, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 本体的"边缘半径"：箭头从这里起步，才不会从物件身上钻出来。
func _body_edge_radius() -> float:
	if body_hit.x > 0.0 and body_hit.y > 0.0:
		return minf(maxf(body_hit.x, body_hit.y) * 0.72, 140.0)
	return clampf(body_radius_px * 0.8, 28.0, 140.0)


## 「点这里」：一小圈从外向内收的环 + 中心一点。
##
## 收拢的环就是「按下去」的手势形状，不需要文字。半径必须**小**：
## 盒盖/发条这种小零件外面已经有本体那圈呼吸环（半径 100 上下），
## 再画一个 40 的圈，屏幕上就成了三个同心圆，谁也读不出哪个是哪个。
func _draw_tap_pip(step: NgStep) -> void:
	if not step.has_target():
		return
	var a := _arrow_alpha()
	var c := _clamp_on_screen(_target_pos(step), 70.0)
	var r := clampf(_draw_radius(step) * 0.45, 16.0, 28.0)
	var cyc := fposmod(t * 0.62, 1.0)
	NgGuideArt.ring(self, c, r * lerpf(1.32, 0.68, cyc),
			(1.0 - cyc) * 0.62 * a, _guide_ink())
	_guide_dot(c, 2.6, 0.5 * a)


## 可操作时的一圈呼吸暗环。
##
## 一周目的高亮是加法柔光（HighlightEffect），在白被单上等于不存在；
## 二周目全篇浅底，所以这里另画一圈很淡的**暗**环 —— 这个画面里深浅比光更好读。
##
## `hint_radius_px = 0` = 这件东西不要这圈环（八音盒：它周围已经有落点虚线圈
## 和一支实心弯箭头，再套一圈大圆就是三个同心圆，谁也读不出哪个是哪个）。
func _draw_hint_ring() -> void:
	if _mode != Mode.NONE or hint_radius_px <= 0.0:
		return
	var c := _body.position if _body != null else Vector2.ZERO
	# 大物件（被子）的环会有一半在屏幕外 —— 半径封顶 120，再把圆心夹回
	# 视口，保证**整圈**都看得见。被截断的圆看起来像一个 bug，不像提示。
	var r := minf(hint_radius(), 120.0)
	var gp := to_global(c)
	var vp := get_viewport_rect().size
	gp.x = clampf(gp.x, r + 10.0, maxf(r + 10.0, vp.x - r - 10.0))
	gp.y = clampf(gp.y, r + 10.0, maxf(r + 10.0, vp.y - r - 10.0))
	var k := 0.5 + 0.5 * sin(t * 1.5)
	NgGuideArt.ring(self, to_local(gp), r, 0.14 + 0.16 * k, _guide_ink())


## 血氧夹的极简引导（红色虚线圈 + 短实线箭头）不画在这里：
## 世界层在 GlobalFilter(layer 10) 之下，病房环境 desat=1.0 会把红色抽成灰。
## 实现见 scripts/levels_ng/ng_oxi_guide.gd（挂在 Overlay / CanvasLayer 12）。


## 二周目第一关毛巾的「只留一支实线箭头」。
##
## 策划反馈：毛巾旁边两个大圆圈（本体呼吸环 + 闲置招手环），加上目标位置
## 那圈虚线，三个圈挤在一格里读不出该点哪儿。所以这一步把所有圆 / 环 /
## 虚线框全部关掉，只画**一支素材箭头**（`NgGuideArt`，等比缩放 + 旋转）。
##
## 深墨线在黑带上会融进背景：`_guide_line` 自带白晕，再补一根细白芯，
## 黑底白底都读得出（和 clean_guide 那支短箭头是同一套处理）。
func _draw_arrow_only_guide(step: NgStep) -> void:
	var alpha := clampf(maxf(0.62 + 0.30 * _deny, _arrow_alpha()), 0.0, 1.0)
	match step.kind:
		"click":
			# 没有外部目标：从盆内白区水平指到毛巾边缘，告诉玩家「点这块」。
			# 别从右上斜指 —— 那一带压着盆沿灰带，短箭头会淡得看不见。
			if _body != null:
				var c := _body.position
				_only_arrow(c + Vector2(-170.0, 0.0), c, alpha,
						0.0, maxf(_body_edge_radius(), 62.0))
		"drag_snap":
			# 拖动中本体跟手走，这时不画（和原来的虚线箭头同一个条件）
			if _body != null and _mode == Mode.NONE:
				if _is_slide(step):
					# 被子这种「往上拉一段」：箭头从本体指向滑动终点，
					# 只有这一支，终点横线与虚线段都不画（策划反馈：只留箭头）。
					# 箭头先作为占位，之后换成美术素材的箭头贴图。
					_only_arrow(_body.position, _slide_dest(step), alpha, 30.0, 0.0)
				else:
					_only_arrow(_body.position, _target_pos(step), alpha,
							maxf(_body_edge_radius(), 62.0), 40.0)
		"hold":
			# 被子盖到胸口这一步：等待时只有一支指向下的箭头，圆圈横线一律不画。
			if step.hold_seconds <= 0.0:
				return
			if _mode == Mode.HOLD:
				# 按住中：箭头收掉，只留一段从 12 点方向长出来的进度弧。
				# 不画底圈也不画填充（那是「圆圈」，这一步不要）——
				# 进度本身还有被子慢慢盖上来 + 收尾音效兜底。
				if _hold_t > 0.001:
					var c := _clamp_on_screen(_hold_anchor, HOLD_RING_R + 10.0)
					var k := clampf(_hold_t / step.hold_seconds, 0.0, 1.0)
					_guide_arc(c, HOLD_RING_R, -PI * 0.5, -PI * 0.5 + TAU * k, 3.0, 0.75)
				return
			var anchor := _target_pos(step) if step.has_target() \
					else (_body.position if _body != null else Vector2.ZERO)
			_only_arrow(anchor + Vector2(0, -150), anchor + Vector2(0, -16),
					alpha, 0.0, 0.0)
		"wipe":
			# 箭头压在手臂／方块的视觉中线上，不压在判定圈心（那里偏上）
			var c := _target_pos(step) + wipe_arrow_offset
			var d := step.dir.normalized()
			if d.length_squared() > 0.01:
				var half: float = maxf(step.span_px, 40.0) * 0.5
				_only_arrow(c - d * half * 0.62, c + d * half * 1.30,
						alpha, 0.0, 0.0)
		_:
			pass


## 「只留一支箭头」的提示：整支交给 `NgGuideArt` 的素材箭头（等比缩放 + 旋转），
## 不再画线。start_gap / tip_gap 让箭身避开本体贴图与落点中心。
func _only_arrow(from: Vector2, to: Vector2, alpha: float,
		start_gap: float, tip_gap: float) -> void:
	var d := to - from
	var dist := d.length()
	if dist < 40.0:
		return
	var n := d / dist
	var a := from + n * start_gap
	var b := to - n * tip_gap
	var len := b.distance_to(a)
	if len < 40.0:
		return
	NgGuideArt.arrow(self, b, n, len, alpha)


## 拖动目标：一圈虚线（在范围内变实线）+ 一层很淡的底 + 一支从本体指过来的箭头
func _draw_snap_frame(step: NgStep) -> void:
	if _is_slide(step):
		_draw_slide_guide(step)
		return
	# 判定点留在原地（手感 / 吸附范围不变），只把画出来的圈挪到视觉落点上：
	# NG2 的 CabTop 在桌沿那条线上，直接画会让整下半圈压进抽屉面 ——
	# 抬 r 这么多，圈底正好贴住桌沿。
	var hit_c := _target_pos(step)
	var c := hit_c + snap_ring_draw_offset
	var r := _draw_radius(step)
	if snap_ring_visible:
		draw_circle(c, r, Color(_guide_ink(), 0.05 + 0.09 * _deny), true, -1.0, true)
	if _drag_ok:
		if snap_ring_visible:
			NgGuideArt.ring(self, c, r, 0.9, _guide_ink())
		return
	var alpha := maxf(0.40 + 0.5 * _deny, _arrow_alpha())
	# 目标圈：虚线圆素材（八音盒也用新的，只有箭头是旧的）。
	# 本体此刻在哪，就从哪引一支箭头过来（拖动中跟着走，落点一直看得见）
	if snap_ring_visible:
		NgGuideArt.ring(self, c, r, alpha, _guide_ink())
	if _body != null and _mode == Mode.NONE:
		_draw_drag_arrow(_body.position, c, step, alpha)


## 「往上拉一段」：从原位到终点的一支素材箭头 + 终点横线（横线就是胸口那条边）。
## 早先的「虚线段 + 三角尖」撤了：箭头整体交给素材，横线是位置标记、保留。
func _draw_slide_guide(step: NgStep) -> void:
	var d := step.dir.normalized()
	var from := _step_home
	var to := _slide_dest(step)
	var alpha := 0.85 if _drag_ok else maxf(0.40 + 0.5 * _deny, _arrow_alpha())
	# 箭尖落在终点上，箭尾留 30px 不压到被子本来的位置
	if not _drag_ok:
		var len := maxf(to.distance_to(from) - 30.0, NgGuideArt.ARROW_MIN_LEN)
		NgGuideArt.arrow(self, to, d, len, alpha)
	var perp := Vector2(-d.y, d.x) * 70.0
	_guide_line(to - perp, to + perp, 2.4, alpha * 0.8)


## 上发条：一圈「顺时针」的弧箭头 + 外一圈很淡的进度轨（随绕圈收满）
func _draw_wind_arc(step: NgStep) -> void:
	if _spin == null:
		return
	var c := to_local(_spin.global_position)
	var total: float = maxf(float(step.count) * TAU, 0.001)
	var k := clampf(_wound / total, 0.0, 1.0)
	var r := _radius(step) + 16.0
	NgGuideArt.ring(self, c, r, 0.24, _guide_ink())
	if k > 0.001:
		_guide_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * k, 2.6, 0.6)
	# 方向：套在进度轨外面一圈顺时针弧箭头。只说「往这边转」，
	# 不说「转几圈」—— 圈数是需求里刻意不告诉玩家的。
	_draw_turn_arrow(c, r + 13.0, _arrow_alpha())


## 擦：目标处一圈淡虚线 + 一条「往这个方向擦」的线。
##
## 蘸完水之后玩家没有任何文字可读 —— 之前这一步只靠「毛巾自动回到手边」暗示，
## 谁也不知道该往哪儿走。方向线用的是和别处一样的深墨虚线，不引入新语汇。
##
## 进度不另画记号：轨道里被填上的那一段就是「已经擦了几次」，
## 和发条那圈是同一套语言（轨道 + 进度）。画三颗点是上一版的做法，
## 毛巾正好压在它们上面，看起来像三个洞。
func _draw_wipe_guide(step: NgStep) -> void:
	var c := _target_pos(step) + wipe_arrow_offset
	var d := step.dir.normalized()
	if d.length_squared() < 0.01:
		return
	var alpha := maxf(0.40 + 0.5 * _deny, _arrow_alpha())
	# 目标带：手腕这一带的淡淡一圈虚线（不是落点，只是「擦这附近」）
	NgGuideArt.ring(self, c, _radius(step) * 0.66,
			0.26 + 0.22 * _deny, _guide_ink())
	# 方向线：起点在手臂内侧、终点越过指尖一点（箭头要露在毛巾外面）
	var half: float = maxf(step.span_px, 40.0) * 0.5
	var from := c - d * half * 0.62
	var to := c + d * half * 1.30
	_guide_line(from, to, 1.6, 0.18 + 0.30 * _glow_strength())
	var need: int = maxi(step.count, 1)
	var k := clampf(float(_counter) / float(need), 0.0, 1.0)
	if k > 0.001:
		_guide_line(from, from.lerp(to, k), 2.6, 0.62)
	# 线头一支素材箭头（只朝外，不允许来回搓）。只有一个小尾巴的时候
	# 玩家会当成"一根线"，看不出来是"往那边擦" —— 箭头素材自带箭尖。
	NgGuideArt.arrow(self, to, d, 44.0, alpha)


## 这一步要用到的那件景：一圈呼吸虚线框。
## 毛巾放进水盆时框水盆、擦手臂时框手臂 —— 没有文字，就靠它指路。
func _draw_step_highlight(step: NgStep) -> void:
	if _hl_node == null or String(step.highlight_path).is_empty():
		return
	var sprite := _hl_node as Sprite2D
	if sprite == null:
		return
	var sz := sprite.get_rect().size * sprite.scale.abs()
	var c := to_local(sprite.global_position)
	var r := Rect2(c - sz * 0.5, sz).grow(7.0)
	var a := 0.30 + 0.28 * (0.5 + 0.5 * sin(t * 3.4))
	_dashed_rect(r, a)


func _dashed_rect(r: Rect2, alpha: float) -> void:
	var corners := [
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
	]
	for i in range(4):
		_dashed_line(corners[i], corners[(i + 1) % 4], alpha)


func _dashed_line(a: Vector2, b: Vector2, alpha: float) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var n := maxi(3, int(len / 13.0))
	for i in range(n):
		if i % 2 == 1:
			continue
		var p0 := a.lerp(b, float(i) / float(n))
		var p1 := a.lerp(b, float(i + 1) / float(n))
		_guide_line(p0, p1, 1.8, alpha)


## 按住：没按下时一支箭头指着「按这里」；按下去之后在**按下那一点**画进度圈，
## 半径固定、整圈留在屏幕内。
##
## 按下之前不画进度圈：以前这里直接拿 _hold_anchor 画，而它按下去之前是 ZERO，
## 于是每张截图左上角都挂着一圈没有主人的进度环。
func _draw_hold_arc(step: NgStep) -> void:
	if step.hold_seconds <= 0.0:
		return
	var a := _arrow_alpha()
	if _mode != Mode.HOLD:
		# 箭头指着"按这里"：有目标点就指目标，没有就指本体（被子那种一大片的）
		var anchor := Vector2.ZERO
		if step.has_target():
			anchor = _target_pos(step)
		elif _body != null:
			anchor = _body.position
		var p := _clamp_on_screen(anchor, HOLD_RING_R + 40.0)
		NgGuideArt.arrow(self, p + Vector2(0, -42.0), Vector2(0, 1), 48.0, a)
		return
	var c := _clamp_on_screen(_hold_anchor, HOLD_RING_R + 10.0)
	var k := clampf(_hold_t / step.hold_seconds, 0.0, 1.0)
	# 底圈：虚线圆素材（按住这里不动）；进度本身仍是实线弧
	NgGuideArt.ring(self, c, HOLD_RING_R, 0.24, _guide_ink())
	if k > 0.001:
		_guide_arc(c, HOLD_RING_R, -PI * 0.5, -PI * 0.5 + TAU * k, 3.0, 0.75)


## 把一个点夹回画面内（留出 pad），免得圈被屏幕边缘切掉
func _clamp_on_screen(p: Vector2, pad: float) -> Vector2:
	var gp := to_global(p)
	var vp := get_viewport_rect().size
	gp.x = clampf(gp.x, pad, maxf(pad, vp.x - pad))
	gp.y = clampf(gp.y, pad, maxf(pad, vp.y - pad))
	return to_local(gp)


# ---------------------------------------------------------------- 存档

func save_state() -> Dictionary:
	var s := super()
	s["step"] = _step_i
	if _body != null:
		s["body"] = [_body.position.x, _body.position.y]
	if _spin != null:
		s["spin"] = _spin.rotation
	return s


func restore_state(state: Dictionary) -> void:
	super(state)
	_step_i = int(state.get("step", 0))
	_counter = 0
	_wound = 0.0
	_mode = Mode.NONE
	if _body != null and state.has("body"):
		var b: Array = state["body"]
		if b.size() == 2:
			_body.position = Vector2(float(b[0]), float(b[1]))
	if _spin != null and state.has("spin"):
		_spin.rotation = float(state["spin"])
	# 读档回去时盒盖该是掀开的：那是已经发生过的一步，不能重演
	if _hinge_done():
		_open_hinge(true)
	# 夹子：夹口张开过、还没夹回去 → 读回来也该是张着的
	_set_jaw(_step_i >= 1 and _step_i < _steps.size(), true)


## 基类在「这一件已经做完」时调它（手动存档读回来）
## 「掀盖」那一步是不是已经走过了（读档要靠它决定盒盖该不该是开着的）
func _hinge_done() -> bool:
	for i in range(_steps.size()):
		if _steps[i].hinge == "open":
			return _step_i > i
	return false


func _restore_solved() -> void:
	_place_at_rest()
	_open_hinge_now()


func cancel_gesture() -> void:
	if _mode == Mode.DRAG:
		_move_body(_step_home, 0.2)
	_mode = Mode.NONE
	_hold_t = 0.0
	_drag_ok = false
