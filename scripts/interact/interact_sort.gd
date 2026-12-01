class_name InteractSort
extends BaseInteract
## 交互预制体 · 排序（晾衣架）
##
## 把四件衣物按「由短到长」拖成一行。排对之后不是直接结束，而是一小段收尾：
##   1. 指尖旁边冒出一只气泡，说一声「哎呀」；
##   2. 气泡散了，指尖上已经多出一只夹子；
##   3. 玩家自己把夹子点掉 —— 指尖亮起一点红光，这一关才算做完。
##
## 最后那一下为什么一定要玩家自己点：这一关真正要被记住的是「指尖上多出来的东西」。
## 自动播完的动画只会被当成过场，自己动手才留得下印象。
##
## 判定依据是贴图高度（换美术后依然成立），件数与美术都来自 InteractData。

## 收尾分成几个明确的阶段。同一时刻只做一件事，
## 输入判定按阶段开关 —— 拖衣服、点夹子、播动画不会互相抢。
enum Phase {
	SORTING,      ## 还在排序（只有衣物可拖）
	CRY,          ## 排好了，气泡正在说「哎呀」（什么都不能点）
	PEG_READY,    ## 夹子已经夹在指尖上，等玩家点
	PEG_FLYING,   ## 夹子被打飞（不可再点）
	DONE,         ## 已上报完成
}

@export_group("Layout")
## 每个槽位的 x（预制体摆在关卡原点，用屏幕坐标即可）
@export var slot_xs: Array[float] = [310.0, 530.0, 750.0, 970.0]
@export var swap_threshold: float = 26.0
@export var drag_min_x: float = 240.0
@export var drag_max_x: float = 1030.0
## 进关的乱序：items 的第 i 件 → 第 initial_slots[i] 个槽
@export var initial_slots: Array[int] = [2, 0, 3, 1]

@export_group("Rope")
## 正式美术把晾衣绳画成了一张贴图（assets/art/laundry_line.png），
## 由关卡自己摆；这时把这里关掉，别在贴图上再叠一条代码画的线。
@export var draw_rope: bool = true
@export var rope_from: Vector2 = Vector2(52.0, 226.0)
@export var rope_to: Vector2 = Vector2(1228.0, 226.0)
@export var rope_sag: float = 12.0

@export_group("Peg")
## 手贴图里食指尖的 uv（把这个点换算成世界坐标，夹子就夹在那里）
@export var hand_tip_uv: Vector2 = Vector2(0.475, 0.045)
@export var pick_pad: float = 12.0
## 夹子相对指尖的落点与角度（长轴顺着食指的方向夹上去，别横在指头上）
@export var peg_offset: Vector2 = Vector2(2.0, -26.0)
@export var peg_rotation: float = 0.22
## 点夹子的判定半径（比夹子本身大一整圈，指尖在动也点得中）
@export var peg_hit_radius: float = 56.0
## 夹子的显示大小（贴图 40×92，1.4 大约等于食指那么长）
@export var peg_scale: float = 1.4
## 气泡相对指尖的位置 —— 气泡身子要真的盖住指尖（夹子就藏在它后面）
@export var bubble_offset: Vector2 = Vector2(-6.0, 22.0)

@export_group("Timing")
## 排好之后先安静多久，让衣服落定
@export var settle_before_cry: float = 0.45
## 气泡停留多久
@export var cry_hold: float = 1.35
## 一直没人点夹子，多久之后浮一句提示
@export var hint_after: float = 7.0

var _items: Array[Sprite2D] = []
var _opts: Array[InteractOption] = []
var _slot_of_item: Array[int] = []
var _x: Array[float] = []

var _phase: int = Phase.SORTING
var _drag_item: int = -1
var _drag_x: float = 0.0
var _sorted_ok: bool = false

var _hand: Sprite2D = null
var _peg: Sprite2D = null
var _bubble: SpeechBubble = null
var _red_glow: Sprite2D = null
var _red_core: Sprite2D = null
var _finger_tip: Vector2 = Vector2.ZERO
var _hand_home_rot: float = 0.0
var _hand_tw: Tween = null

## 夹子出现 / 被打飞的进度（0 = 还没有，1 = 完全在）
var _peg_k: float = 0.0
var _peg_rot_home: float = 0.0
## 夹子已经离开：逐帧刷新不许再把它刷回可见
var _peg_gone: bool = false
var _glow_k: float = 0.0
var _ring_phase: float = 0.0

## 衣服的「风」时钟。它不跟解锁走，关卡装上的那一刻就已经在走 ——
## 于是在遮罩还没退干净时衣服就在摇，玩家看见的第一帧是摇到一半的样子，
## 而不是四件一起摆正、等解锁那一帧再齐刷刷起步（那一下就是「卡顿」的来源）。
## 相位取自真实时间：每次进门的起点都不一样，风本来就不该从同一个姿势开始。
var _sway_t: float = 0.0


func _ready() -> void:
	super()
	# 衣服是院子里的景，不是「轮到才动」的选项：解锁之前也得在风里。
	# BaseInteract 在锁着的时候会关掉 process（没人点就不必算），这里再打开，
	# 让 _sway_t 从装上的那一帧起一直往前走。
	set_process(true)


func _on_ready() -> void:
	# 先给风定个相位：衣服一露面就得是「摇到一半」，不能全站着不动。
	# 取真实时间（秒），_on_process 接手后接着往上加。
	_sway_t = fmod(float(Time.get_ticks_msec()) * 0.001, 1000.0)

	if data != null:
		_opts = data.option_list()

	var i := 0
	while true:
		var node := get_node_or_null("Item%d" % i) as Sprite2D
		if node == null:
			break
		_items.append(node)
		_x.append(0.0)
		if i < _opts.size():
			var tex := tex_of(_opts[i].art_id)
			if tex != null:
				node.texture = tex
			node.scale = Vector2.ONE * _opts[i].scale_k
			node.visible = true
		else:
			node.visible = false
		i += 1

	_slot_of_item.resize(_items.size())
	for idx in range(_items.size()):
		_slot_of_item[idx] = idx
	for slot in range(mini(initial_slots.size(), _items.size())):
		_slot_of_item[initial_slots[slot]] = slot
	# 没被 initial_slots 覆盖到的，顺次补到空槽
	for idx in range(_items.size()):
		if initial_slots.find(idx) < 0:
			for slot in range(_items.size()):
				if _slot_of_item.find(slot) < 0:
					_slot_of_item[idx] = slot
					break

	for idx in range(_items.size()):
		_x[idx] = _slot_x(_slot_of_item[idx])
		_apply_garment(idx)
		# 场景里摆的是「有序」的初始位置，真正的摆位在 _on_process 里刷新，
		# 而第一帧画出来时 _on_process 还没跑过 —— 不在这里先摆好，玩家会先看见
		# 排好的一排、僵直的一排，下一帧才跳成打乱 + 在风里。
		# 进关的第一帧就必须既是打乱的、也已经在摇。
		_place_garment(idx)

	_hand = get_node_or_null("Hand") as Sprite2D
	_peg = get_node_or_null("Peg") as Sprite2D
	_bubble = get_node_or_null("CryBubble") as SpeechBubble
	_red_glow = get_node_or_null("RedGlow") as Sprite2D
	_red_core = get_node_or_null("RedCore") as Sprite2D

	if _hand != null:
		_hand_home_rot = _hand.rotation
		var hs := _hand.texture.get_size() if _hand.texture != null else Vector2.ZERO
		_finger_tip = _hand.position \
				+ (Vector2(hs.x * hand_tip_uv.x, hs.y * hand_tip_uv.y) - hs * 0.5) \
				.rotated(_hand.rotation)

	if _peg != null:
		_peg.position = _finger_tip + peg_offset
		_peg_rot_home = peg_rotation
		_peg.rotation = peg_rotation
		_peg.visible = false
		_peg.modulate.a = 0.0
	if _bubble != null:
		_bubble.position = _finger_tip + bubble_offset
		_bubble.hide_now()
	if _red_glow != null:
		_red_glow.position = _finger_tip
		_red_glow.modulate.a = 0.0
	if _red_core != null:
		_red_core.position = _finger_tip
		_red_core.modulate.a = 0.0

	queue_redraw()


# ---------------------------------------------------------------- 槽位工具

func _slot_x(slot: int) -> float:
	return slot_xs[clampi(slot, 0, slot_xs.size() - 1)]


func _item_in_slot(slot: int) -> int:
	for idx in range(_slot_of_item.size()):
		if _slot_of_item[idx] == slot:
			return idx
	return -1


## 排序依据：贴图实际高度（「由短到长」）。
## 用高度而不是宽度 —— T 恤袖子张开比吊带裙还宽，按宽度判会排错。
func _length_of(idx: int) -> float:
	var node := _items[idx]
	if node == null or node.texture == null:
		return 0.0
	return float(node.texture.get_height()) * node.scale.y


func _rope_y(x: float) -> float:
	var span: float = maxf(rope_to.x - rope_from.x, 1.0)
	var k: float = clampf((x - rope_from.x) / span, 0.0, 1.0)
	return lerpf(rope_from.y, rope_to.y, k) + sin(PI * k) * rope_sag


func _apply_garment(idx: int) -> void:
	var node := _items[idx]
	if node == null:
		return
	var h: float = 0.0
	if node.texture != null:
		h = float(node.texture.get_height()) * node.scale.y
	node.offset = Vector2(0.0, h * 0.5)


## 风：四件各自错开相位，幅度与周期跟原来完全一样（±1.8px / ±0.012rad）。
func _sway_x(idx: int) -> float:
	return sin(_sway_t * 0.9 + float(idx) * 1.7) * 1.8


func _sway_rot(idx: int) -> float:
	return sin(_sway_t * 0.7 + float(idx)) * 0.012


## 把一件衣服摆到它此刻该在的地方：槽位 x + 风的偏移，角度同步。
## 进关 / 读档时也走这里 —— 「还没开始跑 process 的那一帧」同样得是摇曳中的姿势，
## 否则第一帧是僵直的一排，下一帧才跳进风里，看起来就像刚加载完。
func _place_garment(idx: int) -> void:
	var node := _items[idx]
	if node == null:
		return
	var px: float = _x[idx] + _sway_x(idx)
	node.position = Vector2(px, _rope_y(px))
	node.rotation = _sway_rot(idx)


# ---------------------------------------------------------------- 每帧

func _on_process(delta: float) -> void:
	_sway_t += delta

	for idx in range(_items.size()):
		var slot := _slot_of_item[idx]
		if idx == _drag_item:
			_x[idx] = _drag_x
		else:
			_x[idx] = lerpf(_x[idx], _slot_x(slot), minf(1.0, delta * 13.0))

	for idx in range(_items.size()):
		var node := _items[idx]
		if idx == _drag_item:
			# 被拖住的那件不跟着风走，只跟手
			node.position = Vector2(_drag_x, _rope_y(_drag_x))
			node.rotation = _sway_rot(idx)
		else:
			_place_garment(idx)

	_ring_phase += delta

	if _peg != null and _peg_k > 0.0 and not _peg_gone:
		_peg.visible = true
		_peg.modulate.a = clampf(_peg_k * 1.6, 0.0, 1.0)
		# 等玩家去点的时候，夹子轻轻一起一伏 —— 别让它像贴上去的一张纸
		var bob: float = sin(t * 3.4) * 0.02 if _phase == Phase.PEG_READY else 0.0
		_peg.scale = Vector2.ONE * peg_scale * (0.55 + 0.45 * Vfx.pop_in(_peg_k) + bob)
		_peg.rotation = _peg_rot_home + (sin(t * 3.4) * 0.03 if _phase == Phase.PEG_READY else 0.0)

	if _glow_k > 0.0:
		_update_red_glow()


func _update_red_glow() -> void:
	var beat: float = 0.65 + 0.35 * pow(Vfx.breathe(t, 0.85), 2.0)
	if _red_glow != null:
		_red_glow.modulate.a = 0.46 * _glow_k * beat
		_red_glow.scale = Vector2.ONE * (148.0 * (1.0 + 0.06 * beat) / 256.0)
	if _red_core != null:
		_red_core.modulate.a = 1.0 * _glow_k * beat
		_red_core.scale = Vector2.ONE * (0.17 * (1.0 + 0.10 * beat))


# ---------------------------------------------------------------- 输入

func _hit_test(p: Vector2) -> bool:
	if _phase == Phase.PEG_READY:
		return _peg_point().distance_to(p) <= peg_hit_radius
	if _phase != Phase.SORTING:
		return false
	for idx in range(_items.size()):
		if _garment_rect(idx).has_point(p):
			return true
	return false


func _garment_rect(idx: int) -> Rect2:
	var node := _items[idx]
	if node == null or node.texture == null:
		return Rect2()
	var w: float = float(node.texture.get_width()) * node.scale.x
	var h: float = float(node.texture.get_height()) * node.scale.y
	var p := node.position
	return Rect2(p.x - w * 0.5 - pick_pad, p.y - 18.0,
			w + pick_pad * 2.0, h + 30.0)


func _on_press(p: Vector2) -> void:
	if _phase == Phase.PEG_READY:
		if _peg_point().distance_to(p) <= peg_hit_radius:
			_knock_peg()
		return
	if _phase != Phase.SORTING:
		return
	for idx in range(_items.size()):
		if _garment_rect(idx).has_point(p):
			_drag_item = idx
			_drag_x = _x[idx]
			if data != null and not data.sfx_open.is_empty():
				AudioDirector.play_sfx(data.sfx_open)
			return


func _on_motion(p: Vector2) -> void:
	if _drag_item < 0 or _phase != Phase.SORTING:
		return
	_drag_x = clampf(p.x, drag_min_x, drag_max_x)

	var guard := 0
	while guard < 8:
		guard += 1
		var slot := _slot_of_item[_drag_item]
		var moved := false
		if slot > 0 and _drag_x < _slot_x(slot - 1) + swap_threshold:
			_swap_slots(_drag_item, _item_in_slot(slot - 1))
			moved = true
		elif slot < _items.size() - 1 and _drag_x > _slot_x(slot + 1) - swap_threshold:
			_swap_slots(_drag_item, _item_in_slot(slot + 1))
			moved = true
		if not moved:
			break


func _swap_slots(item_a: int, item_b: int) -> void:
	if item_a < 0 or item_b < 0:
		return
	var sa := _slot_of_item[item_a]
	_slot_of_item[item_a] = _slot_of_item[item_b]
	_slot_of_item[item_b] = sa


func _on_release(_p: Vector2) -> void:
	if _drag_item < 0:
		return
	_drag_item = -1
	if _phase == Phase.SORTING and _is_sorted():
		_begin_finale()


func _is_sorted() -> bool:
	for slot in range(_items.size() - 1):
		var a := _item_in_slot(slot)
		var b := _item_in_slot(slot + 1)
		if a < 0 or b < 0:
			return false
		if _length_of(a) > _length_of(b):
			return false
	return true


# ---------------------------------------------------------------- 收尾：哎呀 → 夹子 → 点掉

func _begin_finale() -> void:
	if _phase != Phase.SORTING:
		return
	_sorted_ok = true
	_phase = Phase.CRY
	_drag_item = -1
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	cue_success()

	# 1) 让衣服先落定，指尖才「发现」自己被夹了一下
	await get_tree().create_timer(settle_before_cry, false).timeout
	if _phase != Phase.CRY:
		return
	_hand_jolt(0.05, 0.16)

	# 2) 气泡说一声「哎呀」—— 气泡的身子正好盖住指尖
	var cry := "" if data == null else data.cry_text
	if not cry.strip_edges().is_empty() and _bubble != null:
		await get_tree().create_timer(0.14, false).timeout
		_bubble.pop(cry, 0.30)
		# 等气泡完全张开（回弹结束）再把夹子放上去：
		# 早放会在气泡还小的时候从边上漏出来，那就不是「悄摸摸」了
		await get_tree().create_timer(0.40, false).timeout
		_place_peg_silently()
		await get_tree().create_timer(cry_hold, false).timeout
		# 气泡散开的那一帧，玩家才看见夹子已经夹在指尖上了
		await _bubble.dismiss(0.26)
		if _phase != Phase.CRY:
			return
		await get_tree().create_timer(0.16, false).timeout
	else:
		await _show_peg()

	if _phase == Phase.CRY:
		_phase = Phase.PEG_READY
		_arm_peg_hint()


## 把夹子直接摆到指尖上（不播出现动画）—— 只在气泡挡着的时候用。
## 气泡一散，它就已经在那里了：玩家记住的是「指尖上忽然多了个东西」，
## 而不是「有个夹子飞过来了」。
func _place_peg_silently() -> void:
	if _peg == null:
		return
	_peg.position = _peg_point()
	_peg.rotation = _peg_rot_home
	_peg.visible = true
	_peg.modulate.a = 1.0
	_peg_k = 1.0
	_peg_gone = false


## 夹子出现：从指尖「长」出来，同时手被夹得一颤
func _show_peg() -> void:
	if _peg == null:
		_phase = Phase.PEG_READY
		return
	_peg.position = _peg_point()
	_peg.rotation = _peg_rot_home
	_peg.visible = true
	_peg.modulate.a = 0.0
	_peg_k = 0.0
	_peg_gone = false
	var tw := create_tween()
	tw.tween_property(self, "_peg_k", 1.0, 0.30) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if data != null and not data.sfx_tail.is_empty():
		AudioDirector.play_sfx(data.sfx_tail, -13.0)
	_hand_jolt(-0.03, 0.10)
	await get_tree().create_timer(0.30, false).timeout


## 过一会儿还没人点，浮一句「点它」；玩家一动就撤掉
func _arm_peg_hint() -> void:
	if data == null or data.prompt_after.strip_edges().is_empty():
		return
	var serial := _phase
	await get_tree().create_timer(hint_after, false).timeout
	if _phase == serial and _phase == Phase.PEG_READY:
		show_prompt(data.prompt_after)


func _knock_peg() -> void:
	if _phase != Phase.PEG_READY or _peg == null:
		return
	_phase = Phase.PEG_FLYING
	_peg_gone = true
	hide_prompt()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if data != null and not data.sfx_tail.is_empty():
		AudioDirector.play_sfx(data.sfx_tail, -4.0)
	_hand_jolt(-0.07, 0.12)

	# 夹子被指尖弹开：向右下方翻着掉出画面
	var from := _peg.position
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_peg, "position", from + Vector2(96.0, 190.0), 0.95) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_peg, "rotation", _peg_rot_home + 2.6, 0.95) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(_peg, "modulate:a", 0.0, 0.55).set_delay(0.30)

	# 指尖那点红光跟着亮起来 —— 现实里是血氧夹，游戏里一字不提
	_glow_k = 0.0
	var tw_glow := create_tween()
	tw_glow.tween_property(self, "_glow_k", 1.0, 1.1) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	AudioDirector.clue_pulse()

	await get_tree().create_timer(0.9, false).timeout
	_peg.visible = false
	await speak(data.line_list() if data != null else [])
	finish()


## 手一抖：绕手腕方向轻轻偏一下再回来（不改变静止姿势）
func _hand_jolt(amount: float, dur: float) -> void:
	if _hand == null:
		return
	if _hand_tw != null and _hand_tw.is_valid():
		_hand_tw.kill()
	_hand_tw = create_tween()
	_hand_tw.tween_property(_hand, "rotation", _hand_home_rot + amount, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_hand_tw.tween_property(_hand, "rotation", _hand_home_rot, dur * 1.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 夹子此刻在哪（本地 / 全局）—— playtest 用它点
func _peg_point() -> Vector2:
	return _finger_tip + peg_offset


func peg_point() -> Vector2:
	return to_global(_peg_point())


func peg_is_waiting() -> bool:
	return _phase == Phase.PEG_READY


# ---------------------------------------------------------------- 存档状态

func is_resolving() -> bool:
	return _sorted_ok and not _completed


## 暂停时松手：drag 标记清掉，衣服自己滑回最近的槽
func cancel_gesture() -> void:
	_drag_item = -1


func save_state() -> Dictionary:
	var s := super.save_state()
	var slots: Array[int] = []
	for v in _slot_of_item:
		slots.append(int(v))
	s["slots"] = slots
	s["sorted"] = _sorted_ok
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return

	var slots: Variant = state.get("slots", [])
	if slots is Array and (slots as Array).size() == _slot_of_item.size():
		for i in range(_slot_of_item.size()):
			_slot_of_item[i] = int((slots as Array)[i])
			_x[i] = _slot_x(_slot_of_item[i])
			if i < _items.size():
				_place_garment(i)
		queue_redraw()


func _restore_solved() -> void:
	_sorted_ok = true
	_phase = Phase.DONE
	_drag_item = -1
	_peg_gone = true
	_peg_k = 0.0
	_glow_k = 1.0
	for idx in range(_items.size()):
		_place_garment(idx)
	if _peg != null:
		_peg.visible = false
		_peg.modulate.a = 0.0
	if _bubble != null:
		_bubble.hide_now()
	_update_red_glow()
	queue_redraw()


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	# 晾衣绳：挂在院子里那根木杆下面一点，微微下垂
	if draw_rope:
		var rope := Art.sag_line(rope_from, rope_to, rope_sag, 40)
		draw_polyline(rope, Color(0.62, 0.52, 0.40, 0.80), 2.4, true)
		draw_polyline(rope, Color(0.42, 0.34, 0.24, 0.28), 1.0, true)

	# 绳上的夹子由美术自带（四件衣服的贴图顶部已经画好了木夹子），
	# 这里不再用代码补画 —— 否则每件衣服顶上会多出一对白夹子。
	# 等玩家点夹子：指尖上浮一圈呼吸光，告诉玩家「这儿可以动」
	if _phase == Phase.PEG_READY:
		var pulse: float = 0.5 + 0.5 * Vfx.breathe(t, 0.75)
		draw_arc(_peg_point(), peg_hit_radius * (0.70 + 0.26 * pulse), 0.0, TAU, 48,
				Color(1.0, 0.52, 0.44, 0.50 * pulse), 2.4, true)

