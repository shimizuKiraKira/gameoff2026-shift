extends BaseInteract
## 二周目第三关 · 三轮抢救（重建版，独立场景专用，不复用旧第三关任何脚本）。
##
## 三轮共用同一批弹窗节点（场景里只建一套），由 Stage 调 begin_round(n) 开新的一轮：
##   第一轮（3 件，音乐砸下来为止）：推车 → 开药瓶 → 注射药剂
##   第二轮（5 件，10 秒）：前 3 件同上，注射完成后同时弹出【输液】+【记录】，
##          两件都做完才算过（顺序自由）
##   第三轮（6 件，10 秒）：前 5 件同上，记录做完再弹【监护仪】；
##          推车 / 药瓶 / 注射完成时各弹一张黑底白字台词框（只有第三轮有）；
##          六件做完弹窗**不消失**（后续抢救要接着盖上去）
##
## 各件交互（用户确认过的素材与做法）：
##   1.【推车子】弹窗底 IMG_2745，车 IMG_2744 横推到小边框最右（有阻力、有箭头）
##   2.【开药瓶】弹窗底 IMG_2754，点 IMG_2749→2752、IMG_2750→2751，
##      差分与原瓶同比例、瓶底像素级不动（见 _apply_bottle_diff），点击一声玻璃破碎
##   3.【注射药剂】2756 是筒身+针头（固定不动）、2755 是活塞杆：按住活塞柄沿轴向**右上推**，
##      把活塞杆送进针筒；只能沿轴拖、中途松手不回弹；三根都推到位才算完成。
##      方向按用户标注的红箭头：箭尾=活塞柄、箭尖=针筒（原实现误做成筒身向下滑）。
##      终点较旧版下移、略左移，杆头刚好卡进针筒即触发完成，不再顶到过高位置。
##      三根针的起始位置按用户标注图的三条红箭头反解：箭尾=活塞柄、箭尖=针尖。
##      整组再 ×1.2 定稿为 0.6048（0.42 → 0.504 → 0.6048），三针阶梯收到 0.52 倍
##      并整组右上移，令起始态包围盒落在弹窗内偏右上：
##      x856.37..1174.35 / y347.63..657.78，四边余量 L46/T4/R20/B4（黑边内沿 y343..662）。
##   4.【输液】弹窗底 IMG_2769，输液管 IMG_2770，滚轮夹 IMG_2771 沿管子从滴壶旁
##      往下拖到管中段（夹子在管子图层**底下**，拖动有阻力）
##   5.【记录】弹窗底 IMG_2772，纸 IMG_2773，笔 IMG_2775 在本框内自由拖：
##      拖到上面方框松手 → 对勾 2774；再拖到下面方框松手 → 第二个对勾，完成
##   6.【监护仪】两张整图直出：ng03_monitor_off（纸框+旋钮+黑条）/ ng03_monitor_on（同一张图+三个点）。
##      点左侧旋钮 → 贴图整体换成 on（不拼小图，旋钮/纸框位置零误差）
##
## 引导一律用通用素材 ng_guide_art 的箭头（不画虚线圆），弹窗是白纸所以传墨色。
## 只有第一轮的三件（推车 / 药瓶 / 注射）给箭头；第二、三轮一件都不给，
## 后两轮要在没有任何提示的情况下自己找到该怎么救。

const NgGuideArt := preload("res://scripts/levels_ng/ng_guide_art.gd")

signal rescue_unlocked          # Stage：交互被解锁（开场 3 秒之后）
signal rescue_cleared           # Stage：本轮要求的件数全部做完

enum Phase { IDLE, CART, BOTTLES, SYRINGE, DRIP, PEN, MONITOR, CLEARED }

const GUIDE_INK := Color(0.10, 0.10, 0.12)
## 一次性音效的电平：用户要求「音效整体小一点」，且必须明显低于音乐
const SFX_DB := -20.0
## 掰瓶那一记单独高 4dB：素材是瞬态很重的碎玻璃，按 RMS 听着比同级轻，
## 提上来才「脆」；仍然远低于 -3dB 的音乐，不会盖过抢救曲。
const GLASS_DB := -16.0
## 推车阻力：指针位移 × 这个系数才是物件位移（< 1 = 推着费劲）
const DRAG_EASE_CART := 0.8
const SPRING_BACK := 0.3

## 注射器沿轴滑动的实测参数（量自 2755/2756 两张素材与用户给的开始/结束参考图）：
##   两件素材主轴夹角 0.64°（可视为同轴），主轴方向即下方 SYR_AXIS；
##   向上推改活塞杆（含柄）沿轴右上移、筒身原地不动。
##   把参考图的活塞杆/针筒两素材分别模板匹配回 2755/2756：
##     起始态杆心相对筒心 (-140.0,+143.0) 纹理 px → 世界 (-84.7,+86.5)；
##     结束态杆心相对筒心 (-36.1,+39.3) 纹理 px → 世界 (-21.8,+23.8)。
##   因此行程取 88.8 世界 px（原 112 会让杆多推进约 23px）。
##   三针阶梯收到 0.52 倍并整组右上移；中间那根按用户要求删除，三阶段只留左右两根。
##   起始态包围盒 x856.37..1174.35 / y347.63..657.78，四边余量 L46/T4/R20/B4
##   （黑边内沿 x810..1194 / y343..662）。
const SYR_AXIS := Vector2(0.7132, -0.7010)   ## 右上：活塞柄 → 针筒
const SYR_TRAVEL := 88.8
## 到位时整组轻微下移、略左移：避免向上推完针尖顶到弹窗上沿。
## 筒身与活塞同步加这个偏移，卡位关系（杆头插进筒口多少）保持不变。
const SYR_SEAT_OFFSET := Vector2(-18.0, 22.0)
const SYR_END_EPS := 0.02
## 三根针的点击半径随素材再放大 1.2 倍（88 × 1.2 ≈ 105.6）
const SYR_HIT := 105.6

## 输液滚轮夹：一开始就卡在点滴壶脖上（图里那颗环），沿管子往下拖到管身中段。
## 起止两点量自策划标注：壶脖环心 tube(79.8,146.5) → 中段环心 tube(107.9,198.2)
## （管贴图 240×294，逐像素对齐后的贴图内坐标），故轴向 (0.477,0.879)、行程 58.9。
const DRIP_AXIS := Vector2(0.4771, 0.8789)
const DRIP_TRAVEL := 58.9
const DRAG_EASE_DRIP := 0.7

## 记录的笔：自由拖，笔尖落在方框里松手才算
const PEN_EASE := 0.82
const PEN_BOX_R := 46.0

@export var popup_cart_path: NodePath
@export var cart_frame_path: NodePath
@export var popup_bottles_path: NodePath
@export var popup_syringe_path: NodePath
@export var popup_drip_path: NodePath
@export var popup_pen_path: NodePath
@export var popup_monitor_path: NodePath
@export var cart_path: NodePath
@export var bottle_a_path: NodePath
@export var cap_a_path: NodePath
@export var bottle_b_path: NodePath
@export var cap_b_path: NodePath
@export var syringe_path: NodePath
@export var plunger_path: NodePath
## 第二、三套针筒（用户要求：右下角放三份，三根都推完才算完）
@export var syringe2_path: NodePath
@export var syringe3_path: NodePath
@export var plunger2_path: NodePath
@export var plunger3_path: NodePath
@export var clamp_path: NodePath          ## 2771 滚轮夹
@export var pen_path: NodePath            ## 2775 圆珠笔
@export var check_a_path: NodePath        ## 2774 对勾（上方框）
@export var check_b_path: NodePath        ## 2774 对勾（下方框）
@export var box_a_path: NodePath          ## 上方方框（纸上的位置，空节点）
@export var box_b_path: NodePath          ## 下方方框
@export var monitor_screen_path: NodePath ## 监护仪整图（纸框+旋钮+黑条都烤在图里，不拼件）
@export var monitor_off_tex: Texture2D    ## 没点亮：ng03_monitor_off（只有旋钮）
@export var monitor_on_tex: Texture2D     ## 点亮：ng03_monitor_on（同一张图 + 三个点）
@export var knob_path: NodePath           ## 旋钮热区（Marker2D，落在整图里那颗旋钮的圆心）
@export var dialog_root_path: NodePath    ## 台词框容器（D1..D3）

var _popups: Array[Node2D] = []
var _cart: Node2D = null
var _cart_frame: Sprite2D = null
var _bottle_a: Node2D = null
var _cap_a: Node2D = null
var _bottle_b: Node2D = null
var _cap_b: Node2D = null
var _syringe: Node2D = null
var _plunger: Node2D = null
var _syringe2: Node2D = null
var _plunger2: Node2D = null
var _syringe3: Node2D = null
var _plunger3: Node2D = null
## 活塞柄（2755 的 region）：必须与活塞杆同步位移，否则推到位只剩半截杆
var _handle: Node2D = null
var _handle2: Node2D = null
var _handle3: Node2D = null
var _clamp: Node2D = null
var _pen: Node2D = null
var _check_a: Node2D = null
var _check_b: Node2D = null
var _box_a: Node2D = null
var _box_b: Node2D = null
var _mon_screen: Sprite2D = null
## 引导单独一层：交互节点自己的 _draw 会被白纸弹窗（z 10..15）盖住
var _guide_layer: Node2D = null
var _knob: Node2D = null
var _dialogs: Array[Node2D] = []

var _round: int = 1
var _phase: int = Phase.IDLE
var _dragging: bool = false
var _drag_target: int = 0        ## 0=无 1=推车 2/6/7=三根注射器 3=滚轮夹 4=笔

var _cart_home: Vector2 = Vector2.ZERO
var _cart_target_x: float = 0.0
var _last_mouse: Vector2 = Vector2.ZERO

var _syr_home: Vector2 = Vector2.ZERO
var _syr_home2: Vector2 = Vector2.ZERO
var _syr_home3: Vector2 = Vector2.ZERO
## 活塞杆 / 活塞柄的初始位置：向上推时这两件一起动，筒身留在 _syr_home* 不动
var _plunger_home: Vector2 = Vector2.ZERO
var _plunger_home2: Vector2 = Vector2.ZERO
var _plunger_home3: Vector2 = Vector2.ZERO
var _handle_home: Vector2 = Vector2.ZERO
var _handle_home2: Vector2 = Vector2.ZERO
var _handle_home3: Vector2 = Vector2.ZERO
var _syr_t: float = 0.0
var _syr_t2: float = 0.0
var _syr_t3: float = 0.0
var _syr_done: bool = false
var _syr_done2: bool = false
var _syr_done3: bool = false

var _drip_home: Vector2 = Vector2.ZERO
var _drip_t: float = 0.0
var _drip_done: bool = false

var _pen_home: Vector2 = Vector2.ZERO
var _pen_done: bool = false
var _pen_a: bool = false
var _pen_b: bool = false

var _mon_done: bool = false
var _a_done: bool = false
var _b_done: bool = false

var _spring: Tween = null
var _deny: float = 0.0
var _faded: bool = false

func _on_ready() -> void:
	_popups = [
		get_node_or_null(popup_cart_path) as Node2D,
		get_node_or_null(popup_bottles_path) as Node2D,
		get_node_or_null(popup_syringe_path) as Node2D,
		get_node_or_null(popup_drip_path) as Node2D,
		get_node_or_null(popup_pen_path) as Node2D,
		get_node_or_null(popup_monitor_path) as Node2D,
	]
	_cart = get_node_or_null(cart_path) as Node2D
	_cart_frame = get_node_or_null(cart_frame_path) as Sprite2D
	_bottle_a = get_node_or_null(bottle_a_path) as Node2D
	_cap_a = get_node_or_null(cap_a_path) as Node2D
	_bottle_b = get_node_or_null(bottle_b_path) as Node2D
	_cap_b = get_node_or_null(cap_b_path) as Node2D
	_syringe = get_node_or_null(syringe_path) as Node2D
	_plunger = get_node_or_null(plunger_path) as Node2D
	_syringe2 = get_node_or_null(syringe2_path) as Node2D
	_plunger2 = get_node_or_null(plunger2_path) as Node2D
	_syringe3 = get_node_or_null(syringe3_path) as Node2D
	_plunger3 = get_node_or_null(plunger3_path) as Node2D
	var syr_popup := get_node_or_null(popup_syringe_path)
	if syr_popup != null:
		_handle = syr_popup.get_node_or_null("PlungerHandle") as Node2D
		_handle2 = syr_popup.get_node_or_null("PlungerHandle2") as Node2D
		_handle3 = syr_popup.get_node_or_null("PlungerHandle3") as Node2D
	_clamp = get_node_or_null(clamp_path) as Node2D
	_pen = get_node_or_null(pen_path) as Node2D
	_check_a = get_node_or_null(check_a_path) as Node2D
	_check_b = get_node_or_null(check_b_path) as Node2D
	_box_a = get_node_or_null(box_a_path) as Node2D
	_box_b = get_node_or_null(box_b_path) as Node2D
	_mon_screen = get_node_or_null(monitor_screen_path) as Sprite2D
	_knob = get_node_or_null(knob_path) as Node2D
	var droot := get_node_or_null(dialog_root_path)
	if droot != null:
		for c in droot.get_children():
			if c is Node2D:
				_dialogs.append(c as Node2D)
	for p in _popups:
		if p != null:
			p.visible = false
	for d in _dialogs:
		d.visible = false
	if _cap_a != null:
		_cap_a.visible = false
	if _cap_b != null:
		_cap_b.visible = false
	_remember_homes()
	_make_guide_layer()


## 引导（虚线圈 / 箭头）单独一层，z 介于白纸弹窗（10..15）和台词框（40）之间。
## 之前画在交互节点自己身上，整层都被弹窗的白纸盖住 —— 玩家其实一直看不到提示。
func _make_guide_layer() -> void:
	if _guide_layer != null:
		return
	var layer := Node2D.new()
	layer.name = "GuideLayer"
	layer.z_index = 30
	layer.draw.connect(_draw_guide.bind(layer))
	add_child(layer)
	_guide_layer = layer


func _remember_homes() -> void:
	if _cart != null:
		_cart_home = _cart.position
		if _cart_frame != null:
			var car_half := 100.0
			var spr := _cart as Sprite2D
			if spr != null and spr.texture != null:
				car_half = spr.texture.get_size().x * spr.scale.x * 0.5
			var frame_half: float = _cart_frame.texture.get_size().x \
					* _cart_frame.scale.x * 0.5 if _cart_frame.texture != null else 200.0
			_cart_target_x = _cart_frame.position.x + frame_half - 26.0 - car_half
	if _syringe != null:
		_syr_home = _syringe.position
	if _syringe2 != null:
		_syr_home2 = _syringe2.position
	if _syringe3 != null:
		_syr_home3 = _syringe3.position
	if _plunger != null:
		_plunger_home = _plunger.position
	if _plunger2 != null:
		_plunger_home2 = _plunger2.position
	if _plunger3 != null:
		_plunger_home3 = _plunger3.position
	if _handle != null:
		_handle_home = _handle.position
	if _handle2 != null:
		_handle_home2 = _handle2.position
	if _handle3 != null:
		_handle_home3 = _handle3.position
	if _clamp != null:
		_drip_home = _clamp.position
	if _pen != null:
		_pen_home = _pen.position


# ---------------------------------------------------------------- 生命周期

func _on_unlock() -> void:
	visible = true
	rescue_unlocked.emit()


## Stage：警报放完，本轮抢救开始（round = 1/2/3）
func begin_round(round_no: int) -> void:
	_round = round_no
	_reset_round()
	_phase = Phase.CART
	_show_popup(0)


## 兼容旧调用
func begin_rescue() -> void:
	begin_round(1)


## Stage：砸下来了还没做完 —— 本轮重来
func reset_rescue() -> void:
	_phase = Phase.IDLE
	_reset_round()


func is_cleared() -> bool:
	return _phase == Phase.CLEARED


func current_round() -> int:
	return _round


func _reset_round() -> void:
	_dragging = false
	_drag_target = 0
	_deny = 0.0
	_kill_spring()
	for p in _popups:
		if p != null:
			p.visible = false
			p.modulate.a = 1.0
	for d in _dialogs:
		d.visible = false
		d.modulate.a = 1.0
	if _cart != null:
		_cart.position = _cart_home
	if _syringe != null:
		_syringe.modulate.a = 1.0
	_syr_t = 0.0
	_place_syringe(0)
	_syr_t2 = 0.0
	_place_syringe(1)
	_syr_t3 = 0.0
	_place_syringe(2)
	if _plunger != null:
		_plunger.visible = true
	if _plunger2 != null:
		_plunger2.visible = false   # 中间那根已删，保持隐藏
	if _plunger3 != null:
		_plunger3.visible = true
	if _bottle_a != null:
		_bottle_a.visible = true
	if _bottle_b != null:
		_bottle_b.visible = true
	if _cap_a != null:
		_cap_a.visible = false
	if _cap_b != null:
		_cap_b.visible = false
	if _clamp != null:
		_clamp.position = _drip_home
		_clamp.modulate.a = 1.0
	_drip_t = 0.0
	if _pen != null:
		_pen.position = _pen_home
		_pen.modulate.a = 1.0
	if _check_a != null:
		_check_a.visible = false
	if _check_b != null:
		_check_b.visible = false
	# 监护仪：一张整图直出（纸框/旋钮/黑条都烤在贴图里，不再拿小图拼，避免旋钮位置偏）。
	# 默认 = 没点亮那张（只有旋钮）；旋钮按下去才换成「+三个点」那张。
	# 2026-11-08 策划纠：原来默认亮、按一下反而灭，方向是反的。
	if _mon_screen != null and monitor_off_tex != null:
		_mon_screen.texture = monitor_off_tex
	_a_done = false
	_b_done = false
	_syr_done = false
	# 中间那根已按用户要求删除（三阶段都只留左右两根）：直接当作已完成，
	# 命中/引导/过关判定都跳过它，避免残留 invisible 节点抢点击。
	_syr_done2 = true
	_syr_done3 = false
	_drip_done = false
	_pen_done = false
	_pen_a = false
	_pen_b = false
	_mon_done = false
	_faded = false
	queue_redraw()


# ---------------------------------------------------------------- 推进

func _show_popup(i: int) -> void:
	if i >= 0 and i < _popups.size() and _popups[i] != null:
		_popups[i].visible = true
		_fade_in(_popups[i], 0.45)


func _next_phase() -> void:
	match _phase:
		Phase.CART:
			_phase = Phase.BOTTLES
			_show_popup(1)
		Phase.BOTTLES:
			_phase = Phase.SYRINGE
			_show_popup(2)
		Phase.SYRINGE:
			if _round >= 2:
				# 第四、第五个弹窗在注射完成后一起出来（提示词：叠加在先前的上面）
				_phase = Phase.DRIP
				_show_popup(3)
				_show_popup(4)
				if _round >= 3:
					_show_dialog(0)      # 没心跳了
			else:
				_phase = Phase.CLEARED
				rescue_cleared.emit()
		Phase.DRIP:
			# 输液 + 记录都做完（顺序自由）
			if _drip_done and _pen_done:
				if _round >= 3:
					_phase = Phase.MONITOR
					_show_popup(5)
				else:
					_phase = Phase.CLEARED
					rescue_cleared.emit()
		Phase.MONITOR:
			_phase = Phase.CLEARED
			rescue_cleared.emit()
		_:
			pass
	queue_redraw()


## 音乐迸发的那一刻由 Stage 调用：所有弹窗一起淡出
func dismiss_popups() -> void:
	if _faded:
		return
	_faded = true
	for p in _popups:
		if p != null and p.visible:
			_fade_out(p, 0.35)
	for d in _dialogs:
		if d.visible:
			_fade_out(d, 0.35)


## 收尾（R3.4）：连台词框一起淡掉
func hide_all_popups(dur: float = 0.9) -> void:
	_faded = true
	for p in _popups:
		if p != null and p.visible:
			_fade_out(p, dur)
	for d in _dialogs:
		if d.visible:
			_fade_out(d, dur)


func _fade_in(n: CanvasItem, dur: float) -> void:
	n.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(n, "modulate:a", 1.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _fade_out(n: CanvasItem, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(n, "modulate:a", 0.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## 第三轮：推车 / 药瓶 / 注射 完成时各弹一张黑底白字台词框
func _show_dialog(i: int) -> void:
	if i < 0 or i >= _dialogs.size():
		return
	var d := _dialogs[i]
	if d.visible:
		return
	d.visible = true
	d.modulate.a = 0.0
	d.scale = Vector2(0.92, 0.92)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(d, "modulate:a", 1.0, 0.22)
	tw.tween_property(d, "scale", Vector2.ONE, 0.26) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## R3.4：不断弹出新的文字弹窗（都是「孩子挺住」），盖掉旧的
func pop_extra_dialog(index: int) -> void:
	if index < 3 or index >= _dialogs.size():
		return
	# ICU 的紧迫氛围：立即出现，不做缓出动画（用户明确要求）
	var d := _dialogs[index]
	var label := d.get_node_or_null("Text") as Label
	if label != null and index <= 8:
		label.text = Loc.t("ng_rescue.dialog.%d" % index)
	d.visible = true
	d.modulate.a = 1.0
	AudioDirector.play_sfx(&"ng_stamp", -23.0)


# ---------------------------------------------------------------- 输入

func _hit_test(p: Vector2) -> bool:
	match _phase:
		Phase.CART:
			return _cart != null and not _cart_done_reached() \
					and p.distance_to(_cart.global_position) <= 120.0
		Phase.BOTTLES:
			return _bottle_hit(p) != null
		Phase.SYRINGE:
			return _syringe_hit(p) >= 0
		Phase.DRIP:
			if not _drip_done and _clamp != null \
					and p.distance_to(_clamp.global_position) <= 70.0:
				return true
			return not _pen_done and _pen != null \
					and p.distance_to(_pen.global_position) <= 95.0
		Phase.MONITOR:
			# 只有左侧旋钮那一块算数（用户要求：先判定按钮区域，点它才亮）
			return not _mon_done and _knob != null \
					and p.distance_to(_knob.global_position) <= 46.0
	return false


## 找到点中的针：0/1/2 = 左/中/右，-1 = 没点中。
## 中间那根已删除（_syr_done2 恒 true），实际只会拿到 0 或 2；
## 两根挨得近，按“最近的一根”判，避免点右针时被左针的大半径抢走。
func _syringe_hit(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	# 向上推：可拖的是活塞杆 / 活塞柄，针筒固定，点针筒不再起手
	var units := [_plunger, _plunger2, _plunger3]
	var handles := [_handle, _handle2, _handle3]
	var dones := [_syr_done, _syr_done2, _syr_done3]
	for i in units.size():
		var n := units[i] as Node2D
		if n == null or bool(dones[i]):
			continue
		var d := p.distance_to(n.global_position)
		var h := handles[i] as Node2D
		if h != null:
			d = minf(d, p.distance_to(h.global_position))
		if d <= SYR_HIT and d < best_d:
			best = i
			best_d = d
	return best


func _bottle_hit(p: Vector2) -> Node2D:
	if not _a_done and _bottle_a != null \
			and p.distance_to(_bottle_a.global_position) <= 85.0:
		return _bottle_a
	if not _b_done and _bottle_b != null \
			and p.distance_to(_bottle_b.global_position) <= 85.0:
		return _bottle_b
	return null


func _on_press(p: Vector2) -> void:
	match _phase:
		Phase.CART:
			if _cart != null:
				_start_drag(1, p)
		Phase.BOTTLES:
			var b := _bottle_hit(p)
			if b != null:
				_open_bottle(b)
		Phase.SYRINGE:
			var unit := _syringe_hit(p)
			if unit >= 0:
				var target := 2 if unit == 0 else (6 if unit == 1 else 7)
				_start_drag(target, p)
		Phase.DRIP:
			if not _drip_done and _clamp != null \
					and p.distance_to(_clamp.global_position) <= 70.0:
				_start_drag(3, p)
			elif not _pen_done and _pen != null \
					and p.distance_to(_pen.global_position) <= 95.0:
				_start_drag(4, p)
		Phase.MONITOR:
			if not _mon_done and _knob != null \
					and p.distance_to(_knob.global_position) <= 46.0:
				_finish_monitor()


func _start_drag(target: int, p: Vector2) -> void:
	_dragging = true
	_drag_target = target
	_last_mouse = p
	_kill_spring()
	_play(&"ng_pick")


## 手势在 _input 层收尾（拖拽中途松手不能漏）
func _input(event: InputEvent) -> void:
	if not _dragging or not is_live():
		return
	if event is InputEventMouseMotion:
		_on_drag(to_local((event as InputEventMouseMotion).position))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_on_release(to_local(mb.position))
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			cancel_gesture()


func _on_drag(p: Vector2) -> void:
	if not _dragging:
		return
	var d: Vector2 = p - _last_mouse
	_last_mouse = p
	match _drag_target:
		1:
			_cart.position.x = clampf(_cart.position.x + d.x * DRAG_EASE_CART,
					_cart_home.x, _cart_target_x)
		2, 6, 7:
			# 2→第一根、6→第二根、7→第三根（沿用 6 保持旧探针/存档兼容）
			var unit := 0 if _drag_target == 2 else (1 if _drag_target == 6 else 2)
			var step: float = d.dot(SYR_AXIS) / SYR_TRAVEL
			if unit == 0:
				_syr_t = clampf(_syr_t + step, 0.0, 1.0)
			elif unit == 1:
				_syr_t2 = clampf(_syr_t2 + step, 0.0, 1.0)
			else:
				_syr_t3 = clampf(_syr_t3 + step, 0.0, 1.0)
			_place_syringe(unit)
			if _syringe_seated(unit):
				_finish_syringe(unit)
		3:
			var step2: float = d.dot(DRIP_AXIS) / DRIP_TRAVEL
			_drip_t = clampf(_drip_t + step2 * DRAG_EASE_DRIP, 0.0, 1.0)
			_place_clamp()
		4:
			var lim := Vector2(190.0, 150.0)
			_pen.position = Vector2(
					clampf(_pen.position.x + d.x * PEN_EASE,
							_pen_home.x - lim.x, _pen_home.x + lim.x),
					clampf(_pen.position.y + d.y * PEN_EASE,
							_pen_home.y - lim.y, _pen_home.y + lim.y))


func _on_release(_p: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	match _drag_target:
		1:
			if _cart_done_reached():
				_play(&"ng_cart")
				if _round >= 3:
					_show_dialog(0)      # 没心跳了
				_next_phase()
			else:
				_deny = 1.0
				_spring_back(_cart, _cart_home)
		2, 6, 7:
			var unit := 0 if _drag_target == 2 else (1 if _drag_target == 6 else 2)
			if _syringe_seated(unit):
				_finish_syringe(unit)
			elif _syringe_t(unit) <= SYR_END_EPS:
				_deny = 1.0
		3:
			if _drip_t >= 0.85:
				_finish_drip()
		4:
			_try_pen_drop()
	_drag_target = 0


func _cart_done_reached() -> bool:
	return _cart != null and _cart.position.x >= _cart_target_x - 2.0


func _syringe_node(unit: int) -> Node2D:
	match unit:
		1:
			return _syringe2
		2:
			return _syringe3
		_:
			return _syringe


## 向上推的被拖物：活塞杆 + 活塞柄（针筒固定）
func _syringe_plunger_node(unit: int) -> Node2D:
	match unit:
		1:
			return _plunger2
		2:
			return _plunger3
		_:
			return _plunger


func _syringe_handle_node(unit: int) -> Node2D:
	match unit:
		1:
			return _handle2
		2:
			return _handle3
		_:
			return _handle


func _syringe_home_of(unit: int) -> Vector2:
	match unit:
		1:
			return _syr_home2
		2:
			return _syr_home3
		_:
			return _syr_home


func _plunger_home_of(unit: int) -> Vector2:
	match unit:
		1:
			return _plunger_home2
		2:
			return _plunger_home3
		_:
			return _plunger_home


func _handle_home_of(unit: int) -> Vector2:
	match unit:
		1:
			return _handle_home2
		2:
			return _handle_home3
		_:
			return _handle_home


func _syringe_t(unit: int) -> float:
	match unit:
		1:
			return _syr_t2
		2:
			return _syr_t3
		_:
			return _syr_t


func _syringe_done(unit: int) -> bool:
	match unit:
		1:
			return _syr_done2
		2:
			return _syr_done3
		_:
			return _syr_done


func _place_syringe(unit: int) -> void:
	# 活塞杆与柄沿轴右上推；筒身原位只吃整组的落座偏移，杆头刚好卡进针筒
	var t: float = _syringe_t(unit)
	var push := SYR_AXIS * (SYR_TRAVEL * t)
	var seat := SYR_SEAT_OFFSET * t
	var b := _syringe_node(unit)
	if b != null:
		b.position = _syringe_home_of(unit) + seat
	var p := _syringe_plunger_node(unit)
	if p != null:
		p.position = _plunger_home_of(unit) + push + seat
	var h := _syringe_handle_node(unit)
	if h != null:
		h.position = _handle_home_of(unit) + push + seat


## 完成判定：不能只看进度，还要确认活塞杆确实顶到针筒尾部的设计卡位。
## 起点间隙 - 行程 = 终点卡位；留 6px 容差， Slide 到位即算，不再顶过头。
func _syringe_seated(unit: int) -> bool:
	if _syringe_t(unit) < 1.0 - SYR_END_EPS:
		return false
	var p := _syringe_plunger_node(unit)
	var b := _syringe_node(unit)
	if p == null or b == null:
		return true
	var gap_now: float = (b.global_position - p.global_position).dot(SYR_AXIS)
	var gap_target: float = (_syringe_home_of(unit) - _plunger_home_of(unit)).dot(SYR_AXIS) - SYR_TRAVEL
	return gap_now <= gap_target + 6.0


func _finish_syringe(unit: int) -> void:
	if _syringe_done(unit):
		return
	match unit:
		1:
			_syr_done2 = true
			_syr_t2 = 1.0
		2:
			_syr_done3 = true
			_syr_t3 = 1.0
		_:
			_syr_done = true
			_syr_t = 1.0
	_dragging = false
	_drag_target = 0
	_place_syringe(unit)
	# 活塞杆始终在：筒身压住杆、柄在筒身之上，推到底也看得见柄（用户要求）
	_play(&"ng_syringe")
	# 只留左右两根：两根都推完才算过（中间针已删除，_syr_done2 恒 true）
	if not (_syr_done and _syr_done2 and _syr_done3):
		queue_redraw()
		return
	if _round >= 3:
		_show_dialog(2)              # 再推一支！
	_next_phase()


func _place_clamp() -> void:
	if _clamp != null:
		_clamp.position = _drip_home + DRIP_AXIS * (DRIP_TRAVEL * _drip_t)


func _finish_drip() -> void:
	if _drip_done:
		return
	_drip_done = true
	_dragging = false
	_drag_target = 0
	_drip_t = 1.0
	_place_clamp()
	_play(&"ng_drip")
	_next_phase()


## 笔尖落点是不是落在某个方框里；是两个框都点过就算完成
func _try_pen_drop() -> void:
	if _pen == null:
		return
	var tip := _pen.global_position + _pen_tip()
	if not _pen_a and _box_a != null \
			and tip.distance_to(_box_a.global_position) <= PEN_BOX_R:
		_pen_a = true
		_reveal_check(_check_a, _box_a)
		_play(&"ng_tick")
		_snap_pen(_box_a)
	elif not _pen_b and _box_b != null \
			and tip.distance_to(_box_b.global_position) <= PEN_BOX_R:
		_pen_b = true
		_reveal_check(_check_b, _box_b)
		_play(&"ng_tick")
		_snap_pen(_box_b)
	else:
		_deny = 0.8
		return
	if _pen_a and _pen_b:
		_pen_done = true
		_next_phase()


func _reveal_check(c: Node2D, box: Node2D) -> void:
	if c == null:
		return
	c.visible = true
	c.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.18)


## 笔尖相对笔中心的偏移（贴图像素 × 缩放，笔尖在素材右下方）
func _pen_tip() -> Vector2:
	var spr := _pen as Sprite2D
	if spr == null or spr.texture == null:
		return Vector2(30, 60)
	var usable := _used_rect(spr.texture)
	var size := spr.texture.get_size()
	var tip := Vector2(usable.position.x + usable.size.x * 0.88,
			usable.position.y + usable.size.y * 0.96) - size * 0.5
	return tip * spr.scale


func _snap_pen(box: Node2D) -> void:
	if _pen == null or box == null:
		return
	var par := _pen.get_parent() as Node2D
	var to := box.global_position - _pen_tip()
	if par != null:
		to = par.to_local(to)
	var tw := create_tween()
	tw.tween_property(_pen, "position", to, 0.14) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _finish_monitor() -> void:
	if _mon_done:
		return
	_mon_done = true
	_play(&"ng_beep", -18.0)
	# 点亮：整图换底（off → on），一次 swap、零重影、零位移。
	# 两张图除了那三个点以外逐像素相同，所以不存在「拼件错位」的可能。
	if _mon_screen != null and monitor_on_tex != null:
		_mon_screen.texture = monitor_on_tex
	_next_phase()


func _open_bottle(b: Node2D) -> void:
	# 掰断安瓿瓶颈：一声玻璃破碎（外部 CC0 素材 sfx_ng_glass）
	_play(&"ng_glass", GLASS_DB)
	var cap := _cap_a if b == _bottle_a else _cap_b
	if cap != null:
		_apply_bottle_diff(b, cap)
		b.visible = false
		cap.visible = true
		cap.modulate.a = 0.0
		create_tween().tween_property(cap, "modulate:a", 1.0, 0.15)
	if b == _bottle_a:
		_a_done = true
	else:
		_b_done = true
	if _a_done and _b_done:
		if _round >= 3:
			_show_dialog(1)          # 孩子挺住！
		_next_phase()


## 差分贴图（2752/2751）就是原瓶（2749/2750）**掰掉上半截**的那一张：
## 实测从瓶底往上 110px 之内，两者逐行等宽（比值 1.000），只有再往上才是断口。
## 所以这里**一点都不缩放**，只把「瓶底那一点」搬到原瓶的同一个位置上。
func _apply_bottle_diff(body: Node2D, cap: Sprite2D) -> void:
	var bs := body as Sprite2D
	if bs == null or bs.texture == null or cap.texture == null:
		return
	cap.scale = bs.scale
	var a := _base_anchor(bs.texture) - Vector2(bs.texture.get_size()) * 0.5
	var b := _base_anchor(cap.texture) - Vector2(cap.texture.get_size()) * 0.5
	cap.position = body.position + (a - b) * bs.scale


## 素材「瓶底」的基准点（贴图像素坐标）
func _base_anchor(tex: Texture2D) -> Vector2:
	var used := _used_rect(tex)
	var img := tex.get_image()
	if img == null:
		return Vector2(used.position.x + used.size.x * 0.5,
				float(used.position.y + used.size.y))
	if img.is_compressed():
		img.decompress()
	var bottom: int = used.position.y + used.size.y - 1
	var x0 := INF
	var x1 := -INF
	for y in range(bottom, maxi(bottom - 3, used.position.y) - 1, -1):
		for x in range(used.position.x, used.position.x + used.size.x):
			if img.get_pixel(x, y).a > 0.12:
				x0 = minf(x0, float(x))
				x1 = maxf(x1, float(x))
	if x1 < x0:
		return Vector2(used.position.x + used.size.x * 0.5, float(bottom + 1))
	return Vector2((x0 + x1 + 1.0) * 0.5, float(bottom + 1))


func _used_rect(tex: Texture2D) -> Rect2i:
	var img := tex.get_image()
	if img == null:
		return Rect2i(Vector2i.ZERO, Vector2i(tex.get_size()))
	return img.get_used_rect()


func _spring_back(n: Node2D, home: Vector2) -> void:
	_kill_spring()
	_spring = create_tween()
	_spring.tween_property(n, "position", home, SPRING_BACK) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _kill_spring() -> void:
	if _spring != null and _spring.is_valid():
		_spring.kill()
	_spring = null


func _on_process(delta: float) -> void:
	if _guide_layer != null:
		_guide_layer.queue_redraw()
	if _deny > 0.0:
		_deny = maxf(0.0, _deny - delta * 0.85)
	if _dragging and _drag_target == 1 and _cart_done_reached():
		_dragging = false
		_drag_target = 0
		_play(&"ng_cart")
		if _round >= 3:
			_show_dialog(0)
		_next_phase()


# ---------------------------------------------------------------- 绘制（引导）

func _draw_guide(ci: CanvasItem) -> void:
	# 硬闸门：第二、三轮不画任何交互提示。下面各 Phase 的绘制只服务于第一轮。
	if not unlocked or _round != 1 or _phase == Phase.IDLE or _phase == Phase.CLEARED:
		return
	var k := 0.5 + 0.5 * sin(t * 3.0)
	match _phase:
		Phase.CART:
			if _dragging:
				return
			# _cart_target_x / _cart_home 都是弹窗本地坐标：先换全局，箭头才不会画到别处
			var cart_owner := _cart.get_parent() as Node2D
			var target_g: Vector2 = cart_owner.to_global(
					Vector2(_cart_target_x, _cart_home.y)) if cart_owner != null else _cart.global_position
			var tip := to_local(target_g) + Vector2(-14, 0)
			var from := to_local(_cart.global_position) + Vector2(70, 0)
			NgGuideArt.arrow(ci, tip, Vector2.RIGHT,
					maxf(tip.x - from.x, 60.0), 0.5 + 0.3 * k, GUIDE_INK)
		Phase.BOTTLES:
			for pair in [[_bottle_a, _a_done], [_bottle_b, _b_done]]:
				var n: Node2D = pair[0]
				if n != null and not bool(pair[1]):
					# 第一轮的第二件交互也要箭头：从瓶子上方点下来，
					# 箭尖压在瓶身上沿，尾端留在白纸框里，不越过弹窗边框。
					var c := to_local(n.global_position)
					NgGuideArt.arrow(ci, c + Vector2(0.0, -14.0), Vector2.DOWN,
							76.0, 0.44 + 0.26 * k, GUIDE_INK)
		Phase.SYRINGE:
			var unit := 0 if not _syr_done else (1 if not _syr_done2 else 2)
			var cur := _syringe_plunger_node(unit)
			var cur_t := _syringe_t(unit)
			var all_done: bool = _syr_done and _syr_done2 and _syr_done3
			if _dragging or cur == null or all_done:
				return
			# 箭头从活塞柄指向右上方的针筒（用户标注的红色箭头方向）
			var left: float = SYR_TRAVEL * (1.0 - cur_t)
			NgGuideArt.arrow(ci, to_local(cur.global_position) + SYR_AXIS * (left + 40.0),
					SYR_AXIS, maxf(left * 0.8, 60.0), 0.5 + 0.3 * k, GUIDE_INK)
		# 第四、五、六件只在第二、三轮出现，那一轮整个引导层都关着，不画任何东西。


func _play(id: StringName, db: float = SFX_DB) -> void:
	if not id.is_empty():
		AudioDirector.play_sfx(id, db)


# ---------------------------------------------------------------- 存档 / 杂项

func is_resolving() -> bool:
	return unlocked and not _faded


func cancel_gesture() -> void:
	if not _dragging:
		return
	_dragging = false
	# 注射器 / 滚轮夹 / 笔 松手或失焦都停在原处（物理规律），只有推车回位
	if _drag_target == 1:
		_spring_back(_cart, _cart_home)
	_drag_target = 0


func hint_center() -> Vector2:
	match _phase:
		Phase.CART:
			return _cart.global_position if _cart != null else global_position
		Phase.BOTTLES:
			return _bottle_a.global_position if _bottle_a != null else global_position
		Phase.SYRINGE:
			for unit in 3:
				if not _syringe_done(unit):
					var n := _syringe_plunger_node(unit)
					return n.global_position if n != null else global_position
		Phase.DRIP:
			if not _drip_done and _clamp != null:
				return _clamp.global_position
			if _pen != null:
				return _pen.global_position
		Phase.MONITOR:
			return _knob.global_position if _knob != null else global_position
	return global_position
