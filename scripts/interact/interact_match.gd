class_name InteractMatch
extends BaseInteract
## 交互预制体 · 三选一
## 一位长辈把东西递过来，玩家拿走其中一样。选错不惩罚：东西晃一下、说一句很轻的话，可以再选。
## 摆几样、摆什么、正解是谁，全在 InteractData 里；位置由场景里的 Item0..3 决定。
##
## 两种拿走的方式，由 drag_to_take 开关：
##   false —— 点一下就拿到（默认，向后兼容）
##   true  —— 把正解拖到自己手上，松手时吸附进掌心（策划书里「把西瓜拖到自己手里」）

@export var pick_radius: float = 88.0
@export var lift_height: float = 26.0
@export var bob_amplitude: float = 4.0

@export_group("Drag to Hand")
## 正解那件东西要拖到手上，而不是点一下就拿走
@export var drag_to_take: bool = false
## 松手时离掌心多近算「放稳了」
@export var snap_radius: float = 150.0
## 放进掌心那一刻缩到多大（相对选项自己的 scale_k）。1.0 = 到手不缩小。
## 只影响「到手之后」，盆里摆放的大小不变。
## 西瓜的凉：策划要求放大 1.5 倍后原样托在手上，所以预制体里设 1.0。
@export_range(0.2, 1.0, 0.01) var held_scale: float = 0.94
## 掌心在 Hand 贴图里的位置（相对贴图中心的像素偏移，原点 = 贴图中心）。
## 落点 = Hand 节点的 position + 这个偏移。西瓜的凉把 Hand 摆到两手之间
## （640,200 的交互节点里是 20,345 → 屏幕 660,545），所以西瓜最后是
## 被两只手一起托住的，不是落在一只手上。
@export var palm_uv: Vector2 = Vector2(0.0, 40.0)
## 预制体自己那只「伸进来接东西」的手要不要出场。
## 西瓜的凉里糖糖的手是常驻的景（另一个 Sprite），这里只借用它的掌心坐标当落点，
## 所以关掉 —— 否则画面上会同时出现两双手。
## 关掉时还有一层含义：那只常驻的手不会退场，东西吸附后就留在她掌心里，
## 不再跟着一只看不见的手沉出画面（见 _hand_leave）。
@export var show_hand: bool = true

var _items: Array[Sprite2D] = []
var _rest: Array[Vector2] = []
var _opts: Array[InteractOption] = []
var _wobble: Array[float] = []
## 每样东西当前的「浮起量」0..1：hover 时平滑推到 1，移开再平滑落回。
## 直接乘 1.06 会让物件在鼠标进出的那一帧整块跳大一圈，看着像掉帧。
var _hover_k: Array[float] = []
var _hover_idx: int = -1
var _solved_k: float = 0.0
var _glow: Sprite2D = null

## 手（只在拖拽模式下出场）：从画面外伸进来接东西
var _hand: Sprite2D = null
var _hand_rest: Vector2 = Vector2.ZERO
var _hand_rot: float = 0.0
var _hand_shown: bool = false
## 掌心那一点（本地坐标）。按手「落稳之后」的姿势算一次就固定下来 ——
## 手伸进来的那 0.4 秒里位置还在变，落点不能跟着飘。
var _palm: Vector2 = Vector2.ZERO
## 正被手接管的那一件：拖拽中 = 跟着鼠标，放下后 = 躺在掌心
var _held_idx: int = -1
var _dragging: bool = false
var _drag_pos: Vector2 = Vector2.ZERO
## 手正托着东西退场：这时光晕交给补间淡出，_on_process 不许再每帧把它写回来
var _leaving: bool = false


func _on_ready() -> void:
	if data != null:
		_opts = data.option_list()

	var i := 0
	while true:
		var node := get_node_or_null("Item%d" % i) as Sprite2D
		if node == null:
			break
		_items.append(node)
		_rest.append(node.position)
		_wobble.append(0.0)
		_hover_k.append(0.0)
		if i < _opts.size():
			var opt := _opts[i]
			var tex := tex_of(opt.art_id)
			if tex != null:
				node.texture = tex
			node.scale = Vector2.ONE * opt.scale_k
		else:
			node.visible = false
		i += 1

	_glow = get_node_or_null("WinGlow") as Sprite2D
	if _glow != null:
		_glow.modulate.a = 0.0

	_hand = get_node_or_null("Hand") as Sprite2D
	if _hand != null:
		_hand_rest = _hand.position
		_hand_rot = _hand.rotation
		_palm = _hand.transform * palm_uv
		_hand.visible = false
		_hand.modulate.a = 0.0


func _on_unlock() -> void:
	for node in _items:
		node.modulate.a = 1.0


func _hit_test(p: Vector2) -> bool:
	# 拖动中不要再把光标变回手形：这一下已经有主了
	if _dragging:
		return false
	return _index_at(p) >= 0


func _index_at(p: Vector2) -> int:
	var best := -1
	var best_d := pick_radius
	for i in range(_items.size()):
		var d: float = p.distance_to(_items[i].position)
		if d < best_d:
			best_d = d
			best = i
	return best


func _on_process(delta: float) -> void:
	for i in range(_wobble.size()):
		_wobble[i] = maxf(0.0, _wobble[i] - delta * 2.6)
	if solved:
		_solved_k = minf(1.0, _solved_k + delta * 2.0)

	_hover_idx = -1 if (solved or _dragging) else _index_at(mouse)
	var follow: float = Vfx.follow(delta, 18.0)
	for i in range(_hover_k.size()):
		var want: float = 1.0 if i == _hover_idx else 0.0
		_hover_k[i] = lerpf(_hover_k[i], want, follow)

	if _glow != null and not _leaving:
		var gk: float = _solved_k * (0.85 + 0.15 * Vfx.breathe(t, 0.4))
		_glow.modulate.a = 0.55 * gk
		_glow.scale = Vector2.ONE * (0.9 + 0.12 * _solved_k)

	for i in range(_items.size()):
		if i >= _opts.size():
			continue
		var node := _items[i]
		var opt := _opts[i]
		# 手里那件（正在拖 / 已经躺进掌心）交给拖拽与吸附补间，
		# 这里再刷一遍位置会把补间每帧覆盖掉，东西就永远落不下去。
		if i == _held_idx:
			if _dragging:
				node.position = node.position.lerp(_drag_pos, Vfx.follow(delta, 26.0))
				node.rotation = lerpf(node.rotation, 0.10, Vfx.follow(delta, 12.0))
			continue
		var bob: float = sin(t * 1.15 + float(i) * 1.9) * bob_amplitude
		var shake: float = sin(t * 34.0) * 13.0 * _wobble[i]
		var lift: float = -lift_height * _solved_k if (solved and opt.correct) else 0.0
		var hover: float = _hover_k[i] if i < _hover_k.size() else 0.0
		var k: float = opt.scale_k * (1.0 + 0.06 * hover)
		# 浮起 4px，和放大量一起走同一条平滑曲线
		node.position = Vector2(_rest[i].x + shake, _rest[i].y + bob + lift - 4.0 * hover)
		node.scale = Vector2.ONE * k
		# 拖偏了松手时把倾斜缓缓放平（没拖过的东西本来就是 0，这一步等于不动）
		node.rotation = lerpf(node.rotation, 0.0, Vfx.follow(delta, 10.0))
		if solved:
			node.modulate.a = 1.0 if opt.correct else lerpf(1.0, 0.26, _solved_k)


func _on_press(p: Vector2) -> void:
	var i := _index_at(p)
	if i < 0 or i >= _opts.size():
		return
	var opt := _opts[i]
	# 没有手可落（预制体没摆 Hand）就退回点击，不至于卡住
	if opt.correct and drag_to_take and _hand != null:
		_begin_drag(i)
		return
	if opt.correct or not opt.variant.is_empty():
		_accept(i, opt)
	else:
		_reject(i, opt)


# ---------------------------------------------------------------- 拖到手上

## 按住正解：把手伸进来，东西跟着鼠标走。松手才决定成不成。
func _begin_drag(i: int) -> void:
	if _dragging or _held_idx >= 0:
		return
	_dragging = true
	_held_idx = i
	_drag_pos = _items[i].position
	_items[i].z_index = 4          # 拎起来的东西要压在篮子和手上面
	_reveal_hand()


func _reveal_hand() -> void:
	if _hand == null or _hand_shown or not show_hand:
		return
	_hand_shown = true
	_hand.visible = true
	_hand.position = _hand_rest + Vector2(0.0, 34.0)
	_hand.rotation = _hand_rot
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_hand, "position", _hand_rest, 0.42) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_hand, "modulate:a", 1.0, 0.30) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 没放稳：手收回去（下次再伸进来）
func _hand_retreat() -> void:
	if _hand == null or not _hand_shown:
		return
	_hand_shown = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_hand, "position", _hand_rest + Vector2(0.0, 30.0), 0.5) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_hand, "modulate:a", 0.0, 0.45) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# 收起的过程中玩家可能又按住了：只有「确实还是收着」才允许把它藏掉
	tw.chain().tween_callback(_hide_hand_if_retreated)


func _hide_hand_if_retreated() -> void:
	if _hand != null and not _hand_shown:
		_hand.visible = false


## 掌心那一点（预制体本地坐标）
func _palm_point() -> Vector2:
	return _palm


## 手接住东西的位置（世界坐标）：回放与截图工具用它算落点
func drop_point() -> Vector2:
	return to_global(_palm_point())


func _on_motion(p: Vector2) -> void:
	if not _dragging:
		return
	# 拖出画面就没得放了：把跟随点夹在视口里，东西不会跑到屏幕外找不回来
	var vp := get_viewport_rect()
	var g := to_global(p)
	g.x = clampf(g.x, vp.position.x + 70.0, vp.end.x - 70.0)
	g.y = clampf(g.y, vp.position.y + 70.0, vp.end.y - 30.0)
	_drag_pos = to_local(g)


func _on_release(p: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	var i := _held_idx
	if i < 0 or i >= _items.size():
		return
	if p.distance_to(_palm_point()) > snap_radius:
		# 放偏了：自己落回篮子里。不惩罚、不说教，晃一下就够了。
		_held_idx = -1
		_items[i].z_index = 2
		_wobble[i] = 0.8
		_hand_retreat()
		return
	_accept_drag(i, _opts[i])


## 吸附：先把东西吸到掌心，再响、再说台词，最后手带着它退出画面
func _accept_drag(i: int, opt: InteractOption) -> void:
	# 一松手就把这一条锁掉：吸附还有 0.36s，这期间不该再被按第二次
	_lock_in()
	# 光晕先挪到掌心，别让它这 0.36s 还亮在篮子左边
	if _glow != null:
		_glow.position = _palm_point() + Vector2(0, 8)
	var node := _items[i]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(node, "position", _palm_point(), 0.36) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "rotation", 0.16, 0.36) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE * opt.scale_k * held_scale, 0.30) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished

	if _hand != null:
		var th := create_tween()
		th.tween_property(_hand, "rotation", _hand_rot - 0.05, 0.10)
		th.tween_property(_hand, "rotation", _hand_rot, 0.38) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_cue_success_at(_palm_point(), opt)
	await speak(_lines_for(opt))
	await _hand_leave(i)
	finish(opt.variant)


## 手托着东西沉出画面
func _hand_leave(i: int) -> void:
	if _hand == null:
		return
	_leaving = true
	# 手是常驻的景（show_hand=false）：东西已经放在糖糖的右手里了，
	# 只把成功光晕收掉，别把它搬走或淡掉 —— 画面上要看得见「东西在她手上」。
	if not show_hand:
		if _glow != null:
			create_tween().tween_property(_glow, "modulate:a", 0.0, 0.6)
		await get_tree().create_timer(0.6, false).timeout
		return
	var carry := Vector2(8.0, 150.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_hand, "position", _hand_rest + carry, 1.15) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(_hand, "modulate:a", 0.0, 0.85) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if i >= 0 and i < _items.size():
		tw.tween_property(_items[i], "position", _palm_point() + carry, 1.15) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(_items[i], "modulate:a", 0.0, 0.85) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# 光晕跟着手一起收掉，不然它会留在空地上亮着
	if _glow != null:
		tw.tween_property(_glow, "modulate:a", 0.0, 0.8) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished


# ---------------------------------------------------------------- 完成

## 把这一条锁掉：从这一刻起不能再点（两条成功路径共用）
func _lock_in() -> void:
	solved = true
	unlocked = false
	hide_prompt()
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## 成功的光与声 —— 等东西真的到手之后再放，别在它还在飞的路上就响
func _cue_success_at(pos: Vector2, opt: InteractOption) -> void:
	if _glow != null:
		_glow.position = pos + Vector2(0, 8)
	if not opt.sfx_override.is_empty():
		override_success_sfx(opt.sfx_override)
	cue_success()


func _lines_for(opt: InteractOption) -> Array:
	var lines := opt.line_list()
	if lines.is_empty() and data != null:
		lines = data.line_list()
	return lines


func _accept(i: int, opt: InteractOption) -> void:
	_lock_in()
	_cue_success_at(_items[i].position, opt)
	await speak(_lines_for(opt))
	finish(opt.variant)


func _reject(i: int, opt: InteractOption) -> void:
	_wobble[i] = 1.0
	miss(i)
	if not opt.miss_text.strip_edges().is_empty():
		if not opt.miss_speaker.strip_edges().is_empty():
			# 选错也要让「人」来接话：人物对话框 + 左上名牌（小勾已去掉），
			# 而且说完不自动关，等玩家点一下才算这段结束。
			await say_speaker(opt.miss_text, opt.miss_speaker, 3.0, false)
		else:
			# 其他关卡没配说话人，保持原来的自动提示节奏
			say(opt.miss_text, 3.0, false)
			await get_tree().create_timer(1.6, false).timeout
	maybe_nudge()


# ---------------------------------------------------------------- 存档状态

## 正在拖 / 手正托着东西：这是「做完这一下」的中间态，不让存
func is_resolving() -> bool:
	return _dragging or (_held_idx >= 0 and not _completed)


## 暂停时松开：东西落回篮子，手收回去。mouse up 永远不会来了。
func cancel_gesture() -> void:
	if not _dragging:
		return
	_dragging = false
	var i := _held_idx
	_held_idx = -1
	if i >= 0 and i < _items.size():
		_items[i].z_index = 2
		_wobble[i] = 0.8
	_hand_retreat()


func _restore_solved() -> void:
	_dragging = false
	_leaving = false
	_held_idx = -1
	_solved_k = 1.0
	if _hand != null:
		_hand.visible = false
		_hand.modulate.a = 0.0
		_hand_shown = false
	for i in range(mini(_items.size(), _opts.size())):
		var node := _items[i]
		var correct := _opts[i].correct
		node.modulate.a = 1.0 if correct else 0.26
		# 拖到手里这一型：读档回来正解就该躺在掌心、保持到手时的大小，
		# 别缩回盆里 —— 否则「已经拿到手」这件事在画面上会被抹掉。
		if correct and drag_to_take and _hand != null:
			node.position = _palm_point()
			node.rotation = 0.16
			node.scale = Vector2.ONE * _opts[i].scale_k * held_scale
			node.z_index = 4
		else:
			node.position = _rest[i] + (Vector2(0.0, -lift_height) if correct else Vector2.ZERO)
			node.rotation = 0.0
			node.scale = Vector2.ONE * _opts[i].scale_k
		if correct and _glow != null:
			_glow.position = node.position + Vector2(0, 8)
	if _glow != null:
		_glow.modulate.a = 0.55
