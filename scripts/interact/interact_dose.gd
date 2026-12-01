class_name InteractDose
extends BaseInteract
## 交互预制体 · 吃药
##
## 四步一步接一步，全部靠「手上的动作」：
##   1. 点一下瓶盖 —— 画面切到药瓶特写（DoseCapFocus），在俯视角里绕着盖子
##      逆时针走，拧满四圈盖子才脱扣浮走。这一下不在卧室的小图上做：
##      侧面看的盖子在原地打转不像在拧，特写里才有「螺纹把它顶上来」的实感。
##   2. 回到卧室，药片才从瓶口里弹出来：先在瓶身后面一路升到瓶口，越过瓶口
##      那一帧翻到前面、瓶口散开一小圈暖光，再抛起、落下，正好停在它自己那一格。
##      盖着的时候场上没有这颗药 —— 它不在场上，也就点不到它。
##   3. 把药片拖进摊开的掌心，松手就化在手心里。
##   4. 再把糖拖进掌心。
##
## 顺序不对（药还没吃就去抓糖、盖子还没开就伸手）时，东西只是轻轻弹回去，
## 不扣分、不锁死 —— 妈妈会说一句「先把药吃了」，然后玩家再试。
##
## 它不知道这是第几关、下一个交互是谁；文案与音效全从 InteractData 来。

@export_group("Bottle Cap")
## 瓶盖的中心与可抓半径（本地坐标）
@export var cap_center: Vector2 = Vector2(0.0, -84.0)
@export var cap_radius: float = 64.0

@export_group("Items")
## 每样东西的可抓半径
@export var item_radius: float = 54.0
## 松手时离掌心多近算放稳了
@export var snap_radius: float = 165.0
## 掌心在 Hand 贴图里的位置（相对贴图中心的像素偏移）
@export var palm_uv: Vector2 = Vector2(-4.0, 26.0)
## 药片落进掌心之后缩到多小（0 = 完全消失）
@export var pill_end_scale: float = 0.18

@export_group("Pill Pop")
## 药片藏在瓶子里的那一点（本地坐标）：在瓶口下面一截，正好被瓶身挡住。
## 它在这个位置是看不见的，要一路升到瓶口才露头 —— 这就是「从瓶子里出来」。
@export var pill_inside: Vector2 = Vector2(0.0, -30.0)
## 弹出路线冲到的最高点（本地坐标）。瓶子里的药片先从这里过一手，再往自己那一格落。
@export var pill_apex: Vector2 = Vector2(34.0, -150.0)
## 瓶口那条线（本地 y）。药片的底边越过它才算真的从瓶子里冒出来：
## 之前藏在瓶身后面，越过那一帧翻到瓶身前面。
@export var pill_mouth_y: float = -76.0
## 冒出瓶口 / 冲过顶点 / 落回柜面各用多久。
## 第一段最长：从瓶子里升到瓶口要看得见，太快就成了「凭空出现在瓶口」。
@export var pill_pop_out: float = 0.32
@export var pill_pop_up: float = 0.18
@export var pill_pop_fall: float = 0.44

## 药片是第几件（0 = 瓶里的药片，1 = 糖）
const PILL_INDEX := 0
## 药片刚冒头时缩到多小 —— 它得先小到能从瓶口里出来
const PILL_START_K := 0.55
## 越过瓶口那一下，瓶口散开的一小圈暖光持续多久
const POP_BURST_TIME := 0.42

var _items: Array[Sprite2D] = []
var _rest: Array[Vector2] = []
var _opts: Array[InteractOption] = []
var _hover_k: Array[float] = []
var _hover_idx: int = -1
## 每一件「在不在场上」。糖一直都在；药片要等瓶盖开了、从瓶口弹出来才置真 ——
## 不在场上的东西既不画、也点不到（见 _index_at / _apply_state_look）。
var _present: Array[bool] = []

var _cap: Sprite2D = null
var _cap_open: bool = false

## 特写那一段（挂在预制体上的 CapFocus/Field）。拧盖的全部操作都在它里面完成。
var _focus: DoseCapFocus = null
## 特写正占着画面：这时卧室里的这一件不接受任何操作，也不许存档。
var _focus_hold: bool = false

var _hand: Sprite2D = null
var _palm: Vector2 = Vector2.ZERO
var _taken: Array[bool] = []
var _dragging: int = -1
var _drag_pos: Vector2 = Vector2.ZERO
var _glow: Sprite2D = null
## 光晕原本的位置与大小（弹出闪一下之后要还回去）
var _glow_home: Vector2 = Vector2.ZERO
var _glow_base: Vector2 = Vector2.ONE
var _resolving: bool = false
## 药片正在从瓶口往外弹。这段时间不给点、也不许存档：
## 停在半空的那一帧存下来，读回去没有「落地」可以接。
var _popping: bool = false
## 瓶口那圈爆点还剩多久（药片越过瓶口的那一帧点火）
var _burst: float = 0.0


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
		_hover_k.append(0.0)
		_taken.append(false)
		# 开局只有药片不在场上：它在瓶子里，盖子还没开
		_present.append(i != PILL_INDEX)
		if i < _opts.size():
			var tex := tex_of(_opts[i].art_id)
			if tex != null:
				node.texture = tex
			node.scale = Vector2.ONE * _opts[i].scale_k
		else:
			node.visible = false
		i += 1

	_cap = get_node_or_null("Cap") as Sprite2D
	if _cap != null:
		_cap.texture = Stage3Assets.tex(Stage3Assets.CAP)
		_cap.position = cap_center

	_hand = get_node_or_null("Hand") as Sprite2D
	if _hand != null:
		_hand.texture = Stage3Assets.tex(Stage3Assets.HAND_OPEN)
		_palm = _hand.position + palm_uv * _hand.scale

	_glow = get_node_or_null("Glow") as Sprite2D
	if _glow != null:
		_glow.modulate.a = 0.0
		_glow_home = _glow.position
		_glow_base = _glow.scale

	# 特写是这一件自己的景，跟预制体一起挂着，不额外实例化、也不认识关卡
	var field := get_node_or_null("CapFocus/Field") as DoseCapFocus
	if field != null:
		_focus = field
		if not _focus.cap_off.is_connected(_on_focus_released):
			_focus.cap_off.connect(_on_focus_released)
		if not _focus.closed.is_connected(_on_focus_closed):
			_focus.closed.connect(_on_focus_closed)

	# 开局这一眼：盖子是盖着的，药片还躺在瓶子里，场上只有瓶子和糖
	_apply_state_look()


func _on_unlock() -> void:
	# 轮到自己时把「盖子还盖着」摆正 —— 不是所有东西都一上来就在场上
	if _popping:
		return
	_apply_state_look()


## 第三关的物件放在 assets/art/stage3/ 下（前缀 s3_），基类只认识 ArtAssets。
## 在子类里补一条路由，既不改基类，也不往 ArtAssets 里塞别人的东西。
func tex_of(art_id: StringName) -> Texture2D:
	if String(art_id).begins_with("s3_"):
		return Stage3Assets.tex(art_id)
	return super.tex_of(art_id)


func _on_process(delta: float) -> void:
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta)
	if _focus_hold:
		return
	var follow: float = Vfx.follow(delta, 18.0)
	_hover_idx = -1 if _dragging >= 0 else _index_at(mouse)
	for i in range(_items.size()):
		if i >= _opts.size():
			continue
		if i == _dragging:
			var node := _items[i]
			node.position = node.position.lerp(_drag_pos, Vfx.follow(delta, 26.0))
			continue
		if _taken[i]:
			continue
		# 还在瓶子里的药片不参加呼吸：它的位置归弹出补间管
		if not _present[i]:
			continue
		var want: float = 1.0 if i == _hover_idx else 0.0
		_hover_k[i] = lerpf(_hover_k[i], want, follow)
		var bob: float = sin(t * 1.25 + float(i) * 2.1) * 2.6
		_items[i].position = Vector2(_rest[i].x, _rest[i].y + bob) \
				- Vector2(0.0, 5.0 * _hover_k[i])
		_items[i].scale = Vector2.ONE * _opts[i].scale_k * (1.0 + 0.07 * _hover_k[i])

	if _cap != null and not _cap_open:
		_cap.position = cap_center + Vector2(0.0, -2.0 * sin(t * 2.0))
	if _glow != null:
		_glow.modulate.a = (0.30 + 0.16 * Vfx.breathe(t, 0.36)) if _cap_open else 0.0


# ---------------------------------------------------------------- 命中

func _hit_test(p: Vector2) -> bool:
	if _resolving or _focus_hold:
		return false
	if not _cap_open and p.distance_to(cap_center) <= cap_radius:
		return true
	return _index_at(p) >= 0


func _index_at(p: Vector2) -> int:
	for i in range(_items.size()):
		if i >= _opts.size() or _taken[i] or not _present[i]:
			continue
		if p.distance_to(_items[i].position) <= item_radius:
			return i
	return -1


# ---------------------------------------------------------------- 输入

func _on_press(p: Vector2) -> void:
	if _resolving or _focus_hold:
		return
	if not _cap_open:
		if p.distance_to(cap_center) <= cap_radius:
			_enter_focus()
		return

	var i := _index_at(p)
	if i < 0:
		return
	# 药还没吃就抓糖：轻轻弹回去，让妈妈那句话把顺序说清楚
	if i > 0 and not _taken[i - 1]:
		_bounce(i)
		return
	_dragging = i
	_drag_pos = _items[i].position
	_items[i].z_index = 6


func _on_motion(p: Vector2) -> void:
	if _dragging >= 0:
		var vp := get_viewport_rect()
		var g := to_global(p)
		g.x = clampf(g.x, vp.position.x + 60.0, vp.end.x - 60.0)
		g.y = clampf(g.y, vp.position.y + 60.0, vp.end.y - 30.0)
		_drag_pos = to_local(g)


func _on_release(p: Vector2) -> void:
	if _dragging < 0:
		return
	var i := _dragging
	_dragging = -1
	if i >= _items.size():
		return
	_items[i].z_index = 2
	if p.distance_to(_palm) > snap_radius:
		# 没放进掌心：自己滑回柜面上，晃一下就好
		_bounce(i)
		return
	_accept(i)


# ---------------------------------------------------------------- 特写里拧盖

## 玩家一碰瓶盖，就把操作权交给特写：
## 卧室这一件先「按住不动」（锁掉输入与悬停，但不锁自己 —— 画面还要呼吸），
## 特写自己淡入、自己收手势，拧开了再喊 closed。
func _enter_focus() -> void:
	if _focus == null or _focus_hold or _cap_open:
		return
	_focus_hold = true
	unlocked = false          # 让 BaseInteract 不再抢光标、不再派发点击
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	hide_prompt()
	_focus.open(data.prompt if data != null else "",
			data.sfx_open if data != null else &"")


## 特写收干净了：把操作权拿回来，提示换成下一步。
func _on_focus_closed() -> void:
	if not _focus_hold:
		return
	_focus_hold = false
	_cap_open = true
	hovered = false
	if _cap != null:
		_cap.visible = false
	# 药片在这一刻才从瓶口弹出来。等「回到卧室」再弹，玩家才看得见它冒头；
	# 若在脱扣那一下就开始，整段会演在特写的暖白底下。
	_pop_pill()


## 盖子在特写里脱扣的那一刻：卧室这只立刻撤掉。
## 等 closed 再撤就晚了 —— 特写淡出的半秒里，玩家会看见它还好端端挂在瓶口上。
func _on_focus_released() -> void:
	_cap_open = true
	if _cap != null:
		_cap.visible = false
	if _glow != null:
		_glow.position = cap_center + Vector2(0.0, 20.0)


# ---------------------------------------------------------------- 药片出瓶

## 瓶盖开了：药片从瓶口弹出来，沿一条弧线落到它自己那一格。
##
## 三件事咬在同一帧上：
##   · 越过瓶口之前它在瓶身后面（z_index = -1，被挡住 = 还在瓶子里），
##     越过 pill_mouth_y 那一帧才翻到瓶身前面；
##   · 飞行途中 _present 一直是 false —— 看不见它就点不到它；
##   · 落地那一下才把 _present 置真、把提示放出来。
## 所以「出现」和「能拿」是同一刻，不会出现一颗在半空中就能被拖走的药。
func _pop_pill() -> void:
	if _popping:
		return
	var node := _pill_node()
	if node == null or _taken[PILL_INDEX]:
		# 没有药片这一件（或已经吃过了）：不演戏，直接把操作权交回去
		unlocked = true
		_show_after_prompt()
		return

	var full := Vector2.ONE * _opts[PILL_INDEX].scale_k
	_popping = true
	_present[PILL_INDEX] = false
	unlocked = false
	node.visible = true
	node.modulate.a = 1.0
	node.position = pill_inside
	node.scale = full * PILL_START_K
	node.rotation = 0.0
	node.z_index = -1

	# 瓶口那圈暖光跟着闪一下：它是「瓶里那点亮光漏出来了」，不是装饰
	if _glow != null:
		_glow.position = cap_center + Vector2(0.0, 20.0)
		var gt := create_tween()
		gt.tween_property(_glow, "scale", _glow_base * 1.5, 0.16) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		gt.tween_property(_glow, "scale", _glow_base, 0.62) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	AudioDirector.play_sfx(&"rattle", -17.0)

	var tw := create_tween()
	# 三段：冒出瓶口 → 冲过顶点 → 落回柜面。
	# 分三段是因为「从瓶口里推出来」和「被抛起来又落下」是两种速度：
	# 前者一路慢下来（手把它顶出来），后者越掉越快（重力说了算）。
	var clear := Vector2(pill_inside.x + 4.0, pill_mouth_y - 30.0)
	tw.tween_method(_set_pill_at.bind(node), pill_inside, clear, pill_pop_out) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "scale", full * 0.86, pill_pop_out) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_pill_at.bind(node), clear, pill_apex, pill_pop_up) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "scale", full * 1.06, pill_pop_up) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "rotation", 0.10, pill_pop_up) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_pill_at.bind(node), pill_apex, _rest[PILL_INDEX], pill_pop_fall) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(node, "scale", full, pill_pop_fall) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "rotation", -0.05, pill_pop_fall) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 落在柜面上：压一下、弹回来、摆正
	tw.tween_property(node, "scale", full * Vector2(1.12, 0.84), 0.08) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", full, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "rotation", 0.0, 0.22) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished

	_popping = false
	_present[PILL_INDEX] = true
	node.z_index = 2
	node.position = _rest[PILL_INDEX]
	node.scale = full
	node.rotation = 0.0
	# 落地这一帧才交回操作权：从这一刻起药片才真的「可以拿」
	unlocked = true
	hovered = false
	_show_after_prompt()


## 把药片摆到路上的一点，并判断它有没有越过瓶口：
## 之前它在瓶身后面（被挡住 = 还在瓶子里），越过之后翻到瓶身前面。
## 翻转与瓶口爆点用同一个判断 —— 「它出来了」这一帧只算一次。
func _set_pill_at(pos: Vector2, node: Sprite2D) -> void:
	node.position = pos
	if node.z_index < 0 and _pill_bottom(pos, node.scale.y) <= pill_mouth_y:
		node.z_index = 2
		_burst = POP_BURST_TIME


## 药片的底边（本地 y）。按当前缩放算 —— 它是「有没有从瓶口出来」的唯一判据。
func _pill_bottom(pos: Vector2, scale_y: float) -> float:
	var node := _pill_node()
	if node == null or node.texture == null:
		return pos.y
	return pos.y + node.texture.get_height() * 0.5 * scale_y


func _pill_node() -> Sprite2D:
	if PILL_INDEX >= _items.size() or PILL_INDEX >= _opts.size():
		return null
	return _items[PILL_INDEX]


## 提示语换成下一步。药片没落地之前不放它 —— 那时场上还没有可以拿的东西。
func _show_after_prompt() -> void:
	if data != null:
		show_prompt(data.prompt_after)


# ---------------------------------------------------------------- 拖进掌心

func _accept(i: int) -> void:
	_resolving = true
	var opt := _opts[i]
	var node := _items[i]
	var is_last := i >= _items.size() - 1

	var tw := create_tween().set_parallel(true)
	tw.tween_property(node, "position", _palm, 0.42) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if is_last:
		# 糖：落在掌心就留在那儿
		tw.tween_property(node, "scale", Vector2.ONE * opt.scale_k * 0.9, 0.30)
	else:
		# 药片：落在掌心就化掉
		tw.tween_property(node, "modulate:a", 0.0, 0.34).set_delay(0.12)
		tw.tween_property(node, "scale", Vector2.ONE * opt.scale_k * pill_end_scale, 0.6) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished

	_taken[i] = true

	if not is_last:
		node.visible = false
		AudioDirector.play_sfx(opt.sfx_step if not opt.sfx_step.is_empty() else &"swallow")
		# 药下去了：音乐短暂变暖一下（策划书「吞咽后音乐短暂变暖」）
		if data != null and data.change_music:
			AudioDirector.set_music_volume(data.music_db, 1.2)
		_resolving = false
		hovered = false
		if data != null:
			show_prompt(data.prompt_after)
		return

	# 最后一件：糖进了掌心，这一段就算做完了
	unlocked = false
	solved = true
	hide_prompt()
	hovered = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	AudioDirector.play_sfx(opt.sfx_step if not opt.sfx_step.is_empty() else &"wrapper")
	override_success_sfx(&"chime")
	cue_success()
	if data != null:
		await speak(data.line_list())
	finish()


func _bounce(i: int) -> void:
	if i < 0 or i >= _items.size():
		return
	miss(i)
	var node := _items[i]
	var tw := create_tween()
	tw.tween_property(node, "position", _rest[i] + Vector2(0.0, -16.0), 0.10) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position", Vector2(_rest[i].x, _rest[i].y), 0.42) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var opt := _opts[i] if i < _opts.size() else null
	if opt != null and not opt.miss_text.strip_edges().is_empty():
		say(opt.miss_text, 3.2, false)
	await get_tree().create_timer(1.5, false).timeout
	maybe_nudge()


# ---------------------------------------------------------------- 存档

func _prompt_source() -> String:
	if data == null:
		return ""
	if _cap_open:
		return data.prompt_after if not data.prompt_after.strip_edges().is_empty() else data.prompt
	return data.prompt


func save_state() -> Dictionary:
	var s := super.save_state()
	s["cap_open"] = _cap_open
	s["taken"] = _taken.duplicate()
	return s


func restore_state(state: Dictionary) -> void:
	super.restore_state(state)
	if state.is_empty():
		return
	_cap_open = bool(state.get("cap_open", false))
	var raw: Variant = state.get("taken", [])
	if raw is Array:
		for i in range(mini(_taken.size(), (raw as Array).size())):
			_taken[i] = bool((raw as Array)[i])
	_resolving = false
	_dragging = -1
	_focus_hold = false
	_popping = false
	_apply_state_look()


func _restore_solved() -> void:
	_cap_open = true
	for i in range(_taken.size()):
		_taken[i] = true
	_resolving = false
	_dragging = -1
	_focus_hold = false
	_popping = false
	_apply_state_look()


## 把「盖子开没开 / 东西吃没吃」翻译成画面。开局、解锁、读档都走这一条，
## 免得三处各写一份、各自漏一个字段。
func _apply_state_look() -> void:
	if PILL_INDEX < _present.size():
		_present[PILL_INDEX] = _cap_open and not _taken[PILL_INDEX] and not _popping
	if _cap != null:
		_cap.visible = not _cap_open
		_cap.modulate.a = 1.0
	if _glow != null:
		_glow.scale = _glow_base
		if _cap_open:
			_glow.position = cap_center + Vector2(0.0, 20.0)
		else:
			_glow.position = _glow_home
	for i in range(_items.size()):
		var node := _items[i]
		var gone: bool = i < _taken.size() and _taken[i]
		var here: bool = i < _present.size() and _present[i]
		# 糖（最后一件）吃完也留在掌心，读档回来要看得见
		node.visible = here and (not gone or i == _items.size() - 1)
		node.position = _palm if gone else _rest[i]
		node.scale = Vector2.ONE * (_opts[i].scale_k if i < _opts.size() else 1.0)
		node.rotation = 0.0
		node.modulate.a = 1.0
		node.z_index = 2


## 特写正占着画面时也算「演到一半」：这时候存档会存下一个没有 closed 可接的中间态。
## 药片飞在半空也一样 —— 存下来读回去，没有「落地」那一下可以接。
func is_resolving() -> bool:
	return _resolving or _dragging >= 0 or _focus_hold or _popping


func cancel_gesture() -> void:
	if _focus != null:
		_focus.release_grab()
	if _dragging < 0:
		return
	var i := _dragging
	_dragging = -1
	if i >= 0 and i < _items.size():
		_items[i].position = _rest[i]
		_items[i].z_index = 2


func _draw() -> void:
	# 瓶口的爆点先画：药片飞出去的时候，这一件还不是「活的」，不能因此不画它
	_draw_burst()
	if not is_live() or _cap_open or _focus_hold:
		return
	# 瓶盖上的一圈提示：告诉玩家「这一圈是可以按的」
	var r: float = cap_radius + 2.0
	var a: float = 0.10 + 0.05 * Vfx.breathe(t, 0.3)
	draw_arc(cap_center, r, 0.0, TAU, 48, Color(1.0, 0.97, 0.88, a), 2.0, true)


## 药片越过瓶口的那一帧，从这里散开一小圈暖光。
## 它只有半秒，作用是让「刚才它还在瓶子里」这件事有一个看得见的出口 ——
## 不然一颗凭空出现在瓶口上方的药，看起来只是被摆上去的。
func _draw_burst() -> void:
	if _burst <= 0.0:
		return
	var k: float = 1.0 - _burst / POP_BURST_TIME
	var c := Vector2(pill_inside.x, pill_mouth_y)
	for i in range(2):
		var kk: float = clampf(k * 1.15 - float(i) * 0.18, 0.0, 1.0)
		if kk <= 0.0 or kk >= 1.0:
			continue
		var r: float = 10.0 + 38.0 * Vfx.ease_out(kk)
		var a: float = 0.34 * (1.0 - kk) * (1.0 - 0.45 * float(i))
		draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 0.94, 0.80, a),
				2.6 - float(i) * 0.9, true)
