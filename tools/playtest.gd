extends Node
## 真实点击回放：用视口鼠标事件把整个梦玩一遍，验证「玩家真的点得中」。
##
## 和 smoke.tscn 的区别：smoke 直接 call("finish") 跳过判定，
## 这里全部通过 push_input 发真的鼠标事件，走 _hit_test / _on_press 那条路。
## 任何坐标错位、命中区写错、关卡被跳过，这里都会当场露出来。
##
## 跑法：
##   Godot --path . res://tools/playtest.tscn
##   Godot --path . res://tools/playtest.tscn -- --from=memory_04

const MENU_SCENE := preload("res://scenes/menu/MainMenu.tscn")
const BUDGET := 200.0

var _t: float = 0.0
var _fails: int = 0
var _seen_levels: Array[StringName] = []
## 第一关先故意放偏一次：确认「没放稳会落回篮子」这条路真的走得到
var _tried_miss: bool = false
## 一次拖拽/绕圈还没松手。回放是「每个 tick 试一下」，不挡住的话
## 会在同一个手上叠第二条拖拽（绕圈要 90 帧，比 tick 还长）。
var _gesture: bool = false


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	LevelDirector.level_started.connect(func(k: StringName) -> void:
		_seen_levels.append(k)
		print("[play] 进入关卡 ", k))
	LevelDirector.level_finished.connect(func(k: StringName) -> void:
		print("[play] 关卡结束 ", k))

	GameGlobal.wipe_save()

	var from_key := _arg("--from")
	if from_key.is_empty():
		await _boot_menu()
	else:
		await LevelDirector.ensure_ready()
		print("[play] 直接从 ", from_key, " 开始")
		GameGlobal.begin_new_dream()
		LevelDirector.start_game(StringName(from_key))

	await _play_until_ending()
	_report()


# ---------------------------------------------------------------- 菜单

func _boot_menu() -> void:
	await LevelDirector.ensure_ready()
	var menu: Node = MENU_SCENE.instantiate()
	get_tree().root.add_child(menu)
	await _wait(2.8)

	var items: Array = menu.get("_items")
	print("[play] 菜单条目数 = ", items.size())
	if items.is_empty():
		_fail("菜单一条都没有")
		return

	# 第一条 = Enter the Dream，用真鼠标点它
	var first: Control = items[0]
	var center: Vector2 = first.get_global_rect().get_center()
	_click(center)
	await _wait(2.4)
	if LevelDirector.is_dream_running():
		print("[play] 菜单点击生效，梦境已启动")
	else:
		_fail("点「Enter the Dream」没有任何反应")


# ---------------------------------------------------------------- 主循环

func _play_until_ending() -> void:
	while _t < BUDGET:
		var key := _current_key()
		if key == &"":
			if GameGlobal.has_cleared():
				print("[play] 抵达结局")
				return
			# 还在转场/装关，等它
			await _wait(0.2)
			continue
		if not _solve_once():
			await _wait(0.2)
		else:
			await _wait(0.35)
		_t += 0.2
	_fail("超时：%d 秒还没走完" % int(BUDGET))


func _current_key() -> StringName:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return (d as LevelData).level_key


## 找当前可以操作的交互，按类型走对应的真实操作。成功返回 true（本帧做了事）
func _solve_once() -> bool:
	if _gesture:
		return false
	var live := _live_interact()
	if live == null:
		return false

	if live is InteractMatch:
		return _do_match(live)
	if live is InteractFillWord:
		return _do_fill(live)
	if live is InteractSort:
		return _do_sort(live)
	if live is InteractCraft:
		return _do_craft(live)
	if live is InteractChoose:
		return _do_choose(live)
	if live is InteractSpell:
		return _do_spell(live)
	if live is InteractReel:
		return _do_reel(live)
	if live is InteractTouch:
		_click(live.hint_center())
		return true
	# 五个八分音符：按顺序一颗一颗点，位置用交互自己那五个静止点
	if live is InteractMelody:
		return _do_melody(live)
	if live is InteractListen:
		_click(live.hint_center())
		return true
	# 躺下看云：只点右边那张凉席，剩下的（女主 / 奶奶话框 / 云盖满）不用操作
	if live is InteractLieDown:
		_click(live.hint_center())
		return true
	# InteractTake 只有一个动作：点自己手里那件东西
	if live is InteractTake:
		_click(live.hint_center())
		return true
	# 递糖（07b 公园）：点一下手里的糖就送出去
	if live is InteractOffer:
		print("[play] 把糖递过去 @ ", live.hint_center())
		_click(live.hint_center())
		return true
	# 08「睡吧」七段合成手势（SleepBeat）：按 beat 走各自那一下
	if live is SleepBeat:
		return _do_sleep(live)
	return false


func _live_interact() -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	for id in map:
		var node: Node = map[id]
		if is_instance_valid(node) and node.is_live():
			return node
	return null


func _do_match(node: Node) -> bool:
	var items: Array = node.get("_items")
	var opts: Array = node.get("_opts")
	for i in range(mini(items.size(), opts.size())):
		var opt: InteractOption = opts[i]
		if opt.correct:
			var sprite: Sprite2D = items[i]
			# 第一关是「拖到自己手里」：真按下去、真拖过去、真松手
			if bool(node.get("drag_to_take")):
				var to: Vector2 = node.call("drop_point")
				if not _tried_miss:
					_tried_miss = true
					print("[play] 先故意放偏一次，应落回篮子")
					_drag(sprite.global_position, to + Vector2(-320.0, 0.0))
					return true
				print("[play] 把 ", opt.option_id, " 拖到手上 @ ", to)
				_drag(sprite.global_position, to)
			else:
				print("[play] 点篮子里的 ", opt.option_id, " @ ", sprite.global_position)
				_click(sprite.global_position)
			return true
	_fail("第一关找不到正解选项")
	return false


## 五个八分音符：一颗一颗出现，点掉一颗下一颗才冒头。
## 该点的那颗还没浮上来就先不动手（否则这条回放测的就不是「玩家真的点得中」了）。
## 落点用 hint_center()：音符在原地上下漂，静止点只是它的基准位置。
func _do_melody(node: Node) -> bool:
	var homes: PackedVector2Array = node.get("note_homes")
	var next: int = int(node.get("_next"))
	if next >= homes.size():
		return false
	var appear: Array = node.get("_appear_t")
	if next < appear.size() and float(appear[next]) < 0.55:
		return false
	var pos: Vector2 = node.hint_center()
	print("[play] 点第 ", next + 1, " 个音符 @ ", pos)
	_click(pos)
	return true


func _do_fill(node: Node) -> bool:
	var chips: Array = node.get("_chips")
	for i in range(chips.size()):
		var opt: InteractOption = chips[i]
		if opt.correct:
			var r: Rect2 = node._chip_rect(i)
			var pos: Vector2 = node.to_global(r.get_center())
			print("[play] 点词卡 ", opt.label, " @ ", pos)
			_click(pos)
			return true
	_fail("填词关找不到正解词")
	return false


func _do_sort(node: Node) -> bool:
	# 排好之后还有一段收尾：气泡「哎呀」→ 指尖上夹子 → 玩家自己点掉，关才算完
	if bool(node.call("peg_is_waiting")):
		var tip: Vector2 = node.call("peg_point")
		print("[play] 点指尖上的夹子 @ ", tip)
		_click(tip)
		return true
	if bool(node.call("is_resolving")):
		return false
	var items: Array = node.get("_items")
	if items.size() < 2:
		return false
	# 目标：按贴图实际高度从小到大排进槽位（判定就是 _length_of）
	var order: Array = []
	for i in range(items.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return float(node.call("_length_of", a)) < float(node.call("_length_of", b)))

	var slot_of: Array = node.get("_slot_of_item")
	for slot in range(order.size()):
		var idx: int = order[slot]
		if slot_of[idx] == slot:
			continue
		var sprite: Sprite2D = items[idx]
		var target_x: float = node._slot_x(slot)
		print("[play] 拖动件 ", idx, " -> 槽 ", slot)
		_drag(sprite.global_position, Vector2(target_x, sprite.global_position.y))
		return true
	return false


# ---------------------------------------------------------------- 第二关（书桌 / 公园）

## 按「这一步该用哪一样」按住拖进中央红虚线框再松手。
## 序列来自数据里的 produced_art 顺序；每步之前那句 OS 由门控自动推进，
## _gated 还没放开时这一轮不做动作，等下一个 tick 再试。
func _do_craft(node: Node) -> bool:
	var queue: Array = node.get("_queue")
	var items: Array = node.get("_items")
	var step: int = int(node.get("_step"))
	if step >= queue.size() or bool(node.get("_busy")) or bool(node.get("_gated")):
		return false
	var sprite: Sprite2D = items[int(queue[step])]
	var from: Vector2 = sprite.global_position
	var st: Vector2 = node.get("station")
	var to: Vector2 = node.to_global(st)
	print("[play] 做风筝第 ", step + 1, " 步 ", from, " → ", to)
	_move(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = from
	down.global_position = from
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in range(1, 5):
		_move(from.lerp(to, float(i) / 4.0))
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	up.global_position = to
	up.pressed = false
	get_viewport().push_input(up, true)
	return true


## 点正解那张卡片。雾 / 床是「只看一眼」的分支，回放不去点它们。
func _do_choose(node: Node) -> bool:
	var opts: Array = node.get("_opts")
	for i in range(opts.size()):
		var opt: InteractOption = opts[i]
		if not opt.correct:
			continue
		var r: Rect2 = node.call("_card_rect", i)
		var pos: Vector2 = node.to_global(r.get_center())
		print("[play] 选卡片 ", opt.label, " @ ", pos)
		_click(pos)
		return true
	_fail("选词关找不到正解卡片")
	return false


## 08「睡吧」是七段共用同一副骨架的合成交互（SleepBeat），按 beat 各走一下。
## 坐标沿用 tools/sleep_flow_test.gd 里已经跑通的那一套（视口本地坐标）。
func _do_sleep(node: Node) -> bool:
	if bool(node.get("_busy")):
		return false
	match int(node.get("beat")):
		6:  # LIGHT：黑场里点天花板灯
			print("[play] 点灯 @ (238,186)")
			_click(Vector2(238, 186))
		0:  # TOWEL：毛巾拖到额头
			print("[play] 毛巾 -> 额头")
			_drag(Vector2(944, 206), Vector2(322, 246))
		1:  # MEDICINE：先点开瓶盖，再把药片拖到掌心
			if not bool(node.get("_opened")):
				print("[play] 拧开瓶盖 @ (806,222)")
				_click(Vector2(806, 222))
			else:
				print("[play] 药片 -> 掌心")
				_drag(Vector2(909, 306), Vector2(266, 342))
		2:  # WORDS：三张字块各点一下
			var xs := [150, 302, 452]
			var p := Vector2(float(xs[mini(int(node.get("_placed")), 2)]), 648.0)
			print("[play] 点第 ", int(node.get("_placed")) + 1, " 张字块 @ ", p)
			_click(p)
		3:  # WIND：发条转四下
			print("[play] 拧发条 ", int(node.get("_turns")) + 1, "/4")
			_click(Vector2(1170, 300))
		4:  # LAMP：按住绳往下拽够一段
			print("[play] 拉灯绳")
			_drag(Vector2(774, 226), Vector2(774, 288))
		5:  # WORD_FILL：把「睡吧」拖进空位
			print("[play] 「睡吧」-> 空位")
			_drag(Vector2(800, 380), Vector2(650, 570))
	return true


## 把还没归位的字块拖回它该去的槽。散开动画没演完之前点了也没用，先等。
func _do_spell(node: Node) -> bool:
	var chips: Array = node.get("_chips")
	if chips.is_empty():
		return false
	if float(node.call("_scatter_k")) < 0.999:
		return false
	var slots: Array = node.get("_slot_of")
	for i in range(chips.size()):
		if int(slots[i]) == int(chips[i]):
			continue
		var from: Vector2 = node.to_global(node.call("_chip_center", i))
		var to: Vector2 = node.to_global(node.call("_slot_rect", int(chips[i])).get_center())
		print("[play] 拖字块 ", i, " -> 槽 ", chips[i])
		_drag(from, to)
		return true
	return false


## 按住轴绕圈：转够 turns_to_snap 圈就直接断线 —— 阈值到了不等松手，
## 所以这里故意多转半圈：既确认「到点就断」，也不会卡在阈值边缘。
func _do_reel(node: Node) -> bool:
	var center: Vector2 = node.to_global(node.get("_reel_home"))
	var radius: float = float(node.get("hit_radius")) * 0.55
	var turns: float = float(node.get("turns_to_snap"))
	var total: float = (turns + 0.5) * TAU
	print("[play] 绕圈放线 @ ", center, "：断线阈值 ", turns, " 圈")
	_circle_drag(center, radius, total, 90)
	return true


# ---------------------------------------------------------------- 输入注入

func _click(pos: Vector2) -> void:
	_move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _drag(from: Vector2, to: Vector2) -> void:
	_gesture = true
	_move(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = from
	down.global_position = from
	down.pressed = true
	get_viewport().push_input(down, true)

	for i in range(1, 9):
		_move(from.lerp(to, float(i) / 8.0))
		await get_tree().process_frame

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	up.global_position = to
	up.pressed = false
	get_viewport().push_input(up, true)
	_gesture = false


## 绕圈拖：按住、沿圆周一步步走、松开。绕圈放线只认「累计转过的角度」，
## 所以每步转角必须落在脚本的两个闸门之间（> 0.015 且 < 1.2 弧度）。
func _circle_drag(center: Vector2, radius: float, total: float, steps: int) -> void:
	_gesture = true
	var start := center + Vector2(radius, 0.0)
	_move(start)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = start
	down.global_position = start
	down.pressed = true
	get_viewport().push_input(down, true)

	var per := total / float(steps)
	var a := 0.0
	var p := start
	for i in range(steps):
		a += per
		p = center + Vector2(cos(a), sin(a)) * radius
		_move(p)
		await get_tree().process_frame

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = p
	up.global_position = p
	up.pressed = false
	get_viewport().push_input(up, true)
	_gesture = false


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _arg(prefix: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a: String = args[i]
		if a == prefix and i + 1 < args.size():
			return args[i + 1]
		if a.begins_with(prefix + "="):
			return a.substr(prefix.length() + 1)
		i += 1
	return ""


func _fail(msg: String) -> void:
	_fails += 1
	push_error("[play] FAIL " + msg)
	print("[play] FAIL ", msg)


func _report() -> void:
	print("[play] 走过的关卡 = ", _seen_levels)
	print("[play] 完成交互 = ", GameGlobal.get("_data").get("completed", {}).keys())
	if _fails == 0:
		print("[play] PASS")
	else:
		print("[play] FAILED = ", _fails)
	get_tree().quit(1 if _fails > 0 else 0)
