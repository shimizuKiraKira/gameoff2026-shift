extends Node
## 一次性检查（开发用）：填词关选「甜的」是否走完整条「看一眼再退回去」。
##   godot --headless --path . res://tools/check_sweet.tscn
##
## 盯四件事：
##   1. 选「甜的」→ 太阳那个位置浮出甜甜圈，而太阳自己没有升起来
##   2. 台词念完 → 交互自己回到「还没选」，甜甜圈收干净
##   3. 再选一次还能重演（可重复）
##   4. 之后选正解 warm 仍然能通关，甜甜圈不再冒头

const LEVEL_KEY := &"memory_03"
const INTERACT_ID := &"mem03_sun"
const TIME_SCALE := 4.0

var _fail := 0


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = TIME_SCALE
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(LEVEL_KEY)

	var node := await _wait_unlocked()
	if node == null:
		_finish("找不到 / 没能解锁 mem03_sun")

	var donut: Sprite2D = _part(node, "Scenery/SweetReveal/Donut")
	var sun: Sprite2D = _part(node, "Scenery/SunReveal/Sun")
	if donut == null or sun == null:
		_finish("关卡里缺甜甜圈或太阳节点")

	# ------------------------------------------------ 第一次：选「甜的」
	print("[sweet] --- 第 1 次选 sweet ---")
	if not _pick(node, &"sweet"):
		_finish("词卡里找不到 sweet")

	if not await _until(func() -> bool: return donut.visible and donut.modulate.a > 0.6, 8.0):
		_finish("甜甜圈没有浮起来（visible=%s a=%.2f）" % [donut.visible, donut.modulate.a])
	print("[sweet] 甜甜圈已浮起  a=%.2f scale=%.2f" % [donut.modulate.a, donut.scale.x])
	_expect(sun.modulate.a < 0.02, "选 sweet 时太阳不该跟着升起来（a=%.2f）" % sun.modulate.a)
	_expect(bool(node.get("_previewing")), "选 sweet 之后应处于预览态")
	_expect(not bool(node.get("solved")), "选 sweet 不该算完成")

	if not await _until(func() -> bool:
			return not bool(node.get("_previewing")) and not bool(node.get("_filled")), 30.0):
		_finish("预览没有自动退回到选词状态")
	print("[sweet] 已退回选词状态")
	_expect(not bool(node.get("_answered")), "回退后 _answered 应清掉")
	_expect(bool(node.get("unlocked")), "回退后应仍然可以再选")

	if not await _until(func() -> bool: return not donut.visible, 8.0):
		_finish("甜甜圈没有收回去（a=%.2f）" % donut.modulate.a)
	print("[sweet] 甜甜圈已收回")

	# ------------------------------------------------ 第二次：还能再演一遍
	print("[sweet] --- 第 2 次选 sweet（可重复）---")
	if not _pick(node, &"sweet"):
		_finish("第二次点不到 sweet 词卡")
	if not await _until(func() -> bool: return donut.visible and donut.modulate.a > 0.6, 8.0):
		_finish("第二次没有浮起来 —— 这条支线不可重复")
	print("[sweet] 第二次也浮起来了")
	if not await _until(func() -> bool:
			return not bool(node.get("_previewing")) and not bool(node.get("_filled")), 30.0):
		_finish("第二次预览没有退回")
	# 等它收干净再选正解：回退的瞬间 _filled 就为假了，
	# 但甜甜圈还在走收场补间 —— 这时候断言「不该出现」会误判成 bug
	if not await _until(func() -> bool: return not donut.visible, 8.0):
		_finish("第二次的甜甜圈没有收回去")

	# ------------------------------------------------ 正解仍然通得过
	print("[sweet] --- 选正解 warm ---")
	if not _pick(node, &"warm"):
		_finish("点不到 warm 词卡")
	if not await _until(func() -> bool: return bool(node.get("solved")), 20.0):
		_finish("选 warm 之后没有完成")
	_expect(not donut.visible, "正解不该把甜甜圈带出来")
	print("[sweet] warm 正常通关")

	_finish("")


# ---------------------------------------------------------------- 工具

func _finish(err: String) -> void:
	Engine.time_scale = 1.0
	if err.is_empty() and _fail == 0:
		print("[sweet] PASS")
		get_tree().quit(0)
		return
	if not err.is_empty():
		printerr("[sweet] FAIL: ", err)
	else:
		printerr("[sweet] FAIL: ", _fail, " 项不符合预期")
	get_tree().quit(1)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[sweet] 不符合预期 —— ", msg)


func _part(node: Node, path: String) -> Sprite2D:
	# node 挂在 Interacts 下，再往上是关卡根
	var root: Node = node.get_parent().get_parent()
	return root.get_node_or_null(path) as Sprite2D


## 按 option_id 找词卡 —— 正解 warm 的 variant 是空的（correct=true），
## 不能拿 variant 当选择器。
func _pick(node: Node, option_id: StringName) -> bool:
	var chips: Array = node.get("_chips")
	for i in range(chips.size()):
		var opt: InteractOption = chips[i]
		if opt.option_id != option_id:
			continue
		var r: Rect2 = node.call("_chip_rect", i)
		# 走玩家点词卡那条真实路径（_on_press），不是直接调 _preview
		node.call("_on_press", r.get_center())
		print("[sweet] 点词卡 ", opt.option_id, " @ ", r.get_center())
		return true
	return false


func _interact() -> Node:
	var ids: Dictionary = LevelDirector.get("_interacts")
	return ids.get(INTERACT_ID) as Node


func _wait_unlocked() -> Node:
	var deadline := 40.0
	var spent := 0.0
	while spent < deadline:
		var node := _interact()
		if node != null and bool(node.get("unlocked")):
			return node
		await get_tree().create_timer(0.1).timeout
		spent += 0.1
	return null


## 轮询到条件成立；超时返回 false。用真实时间算，不受 time_scale 影响。
func _until(cond: Callable, timeout_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < timeout_s:
		if bool(cond.call()):
			return true
		await get_tree().process_frame
	return false
