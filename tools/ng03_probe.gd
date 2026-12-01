extends Node
## 二周目第三~五关的逐拍探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng03_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/ng03_probe.tscn -- --resume
##
## 走真鼠标：
##   第一轮抢救（5 步全做）→ 妈妈在 → 第二轮（6 步含推注）→ 妈妈在 ×2
##   → 第三轮**什么都不做**，验「别人接手」那一路 → 妈妈在
##   → 直接进 R3.6 结局 CG（医生告知 → 拖拽抉择 → 三段道别 → 声明 → 名单 → 感谢游玩）→ 回菜单背景 3。
##
## --resume 跑的是「中途重进这一关」：把第一轮标成已完成再进关，
## 应该直接落在第一次「妈妈在」，而且开场不重播。

const LEVEL_KEY := &"ng_03_rescue"
# 第三关之后直接是 R3.6 结局 CG（原第四关「床帘外」与第五关「告别」都不再进表）
const L5 := &"ng_05_ending"

var _entry: Node = null
var _resume: bool = false


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	for a in OS.get_cmdline_user_args():
		if a == "--resume":
			_resume = true

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	# begin_new_dream() 会清「当前这一段梦」的账，所以要放在它之后再标
	GameGlobal.begin_new_dream()
	if _resume:
		GameGlobal._data["completed_ng"] = {"ng03_iv_check": true, "ng03_rescue_1": true}
		GameGlobal.save_game()
	print("[ng3] planned_run=", GameGlobal.planned_run())

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	print("[ng3] order=", LevelDirector._current_data.interact_order,
			" run=", LevelDirector.current_run())

	if _resume:
		await _resume_path()
	else:
		await _full_path()

	print("[ng3] completed_ng=", GameGlobal.completed_count(2),
			" cleared_2=", GameGlobal.has_cleared(2))
	print("[ng3] DONE")
	_restore_save_backup()
	get_tree().quit(0)


# ---------------------------------------------------------------- 主路径

func _full_path() -> void:
	await _iv_check()
	await _round1()
	await _mom(&"ng03_mom_a", "glass", 0)
	await _round2()
	await _mom(&"ng03_mom_b", "mom_b", 0)
	await _mom(&"ng03_mom_c", "mom_c", 0)
	# 第三轮什么都不做：验「超时由别人接手，玩家看不到失败」
	print("[ng3] 第三轮故意不操作，等别人接手")
	await _round3_takeover()
	await _mom(&"ng03_mom_d", "mom_d", 0)

	# 第三关打完直接进结局 CG。
	# 「床帘外 · 别让她受苦了」是嫁接前的旧结局段，已从二周目关卡表摘除 ——
	# 这段戏（医生告知 + 把这句话交出去）现在由 R3.6 结局 CG 自己演。
	await _goodbye()


func _resume_path() -> void:
	await _settle(2.4)
	await _capture("ng03_r1_resume")
	var mom := await _until(&"ng03_mom_a", 20.0)
	if mom == null:
		# 超时不等于"卡住"：也可能是这一件在重进时被判成已完成（solved），
		# _until 只认"已解锁且未完成"，那样会一直等到超时。
		# 报出真实状态，免得下次又只能看到一句"没有直接落在妈妈在"。
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(&"ng03_mom_a") as Node
		_fail("重进后没有落在「妈妈在」（节点=%s unlocked=%s solved=%s）" % [
				"缺" if n == null else "在",
				"?" if n == null else str(n.get("unlocked")),
				"?" if n == null else str(n.get("solved"))])
		return
	print("[ng3] resume ok  直接落在第一次「妈妈在」，开场没重播")
	await _click(mom.hint_center())
	await _wait_solved(mom, 4.0, "妈妈在（resume）")
	await _settle(1.5)
	await _capture("ng03_r2_after_mom")
	var next := await _until(&"ng03_rescue_2", 12.0)
	if next == null:
		_fail("「妈妈在」之后第二轮没有解锁")
	else:
		print("[ng3] resume ok  第二轮已解锁")


# ---------------------------------------------------------------- 核对输液

## 策划书 4.3「药」：单击输液袋标签 1 次 → 按住标签 1.2 秒核对。
## 核对完的那一刻才是病情骤变，第一轮抢救在此之前不会解锁。
func _iv_check() -> void:
	var it := await _until(&"ng03_iv_check", 20.0)
	if it == null:
		_fail("核对输液没有解锁")
		return
	await _settle(0.5)
	await _capture("ng03_00_iv")
	await _click(it.hint_center())
	await _settle(0.4)
	_expect(it, 1, "核对输液 · 点标签")
	_press(it.hint_center())
	await _settle(1.35)
	_release(it.hint_center())
	await _settle(0.4)
	_expect(it, 2, "核对输液 · 按住 1.2 秒")
	await _wait_solved(it, 6.0, "核对输液")
	await _settle(1.6)


# ---------------------------------------------------------------- 第一轮

func _round1() -> void:
	var it := await _until(&"ng03_rescue_1", 30.0)
	if it == null:
		_fail("第一轮抢救没有解锁")
		return
	await _settle(0.4)
	await _capture("ng03_01_rescue1")

	await _click(_g(it, "Spots/Bell"))
	await _settle(0.25)
	_expect(it, 1, "第一轮 · 床铃")

	await _drag(_g(it, "Spots/Cart"), _g(it, "Spots/CartSlot"), 16)
	await _settle(0.45)
	_expect(it, 2, "第一轮 · 拖抢救车")
	await _capture("ng03_02_cart")

	await _click(_g(it, "Spots/Cart/Drawer"))
	await _settle(0.5)
	_expect(it, 3, "第一轮 · 开抽屉")
	await _capture("ng03_03_drawer")

	await _click(_g(it, "Spots/Cart/Syringe"))
	await _settle(0.3)
	_expect(it, 4, "第一轮 · 点起注射器")

	await _drag(_g(it, "Spots/Cart/Syringe"), _g(it, "Spots/Glove"), 16)
	await _settle(0.4)
	_expect(it, 5, "第一轮 · 注射器给到掌心")

	await _click(_g(it, "Spots/Board"))
	await _settle(0.5)
	_expect(it, 6, "第一轮 · 记录板盖章")
	await _capture("ng03_04_seal")

	await _wait_solved(it, 14.0, "第一轮")
	await _settle(1.2)


# ---------------------------------------------------------------- 第二轮

func _round2() -> void:
	var it := await _until(&"ng03_rescue_2", 25.0)
	if it == null:
		_fail("第二轮抢救没有解锁")
		return
	await _settle(0.35)
	await _capture("ng03_05_rescue2")

	await _click(_g(it, "Spots/Bell"))
	await _settle(0.2)
	_expect(it, 1, "第二轮 · 床铃")

	await _drag(_g(it, "Spots/Cart"), _g(it, "Spots/CartSlot"), 14)
	await _settle(0.35)
	_expect(it, 2, "第二轮 · 拖抢救车")

	await _click(_g(it, "Spots/Cart/Drawer"))
	await _settle(0.4)
	_expect(it, 3, "第二轮 · 开抽屉")

	await _click(_g(it, "Spots/Cart/Syringe"))
	await _settle(0.2)
	_expect(it, 4, "第二轮 · 点起注射器")

	await _drag(_g(it, "Spots/Cart/Syringe"), _g(it, "Spots/Port"), 14)
	await _settle(0.35)
	_expect(it, 5, "第二轮 · 注射器接到静脉接口")

	# 推注：按在接口上 1 秒
	var port := _g(it, "Spots/Port")
	_press(port)
	await _settle(0.55)
	await _capture("ng03_06_push")
	await _settle(0.7)
	_release(port)
	await _settle(0.4)
	_expect(it, 6, "第二轮 · 按住推注 1 秒")

	await _click(_g(it, "Spots/Board"))
	await _settle(0.4)
	_expect(it, 7, "第二轮 · 记录板")
	await _wait_solved(it, 14.0, "第二轮")
	await _settle(1.2)


# ---------------------------------------------------------------- 第三轮（不操作）

func _round3_takeover() -> void:
	var it := await _until(&"ng03_rescue_3", 25.0)
	if it == null:
		_fail("第三轮抢救没有解锁")
		return
	await _settle(0.3)
	await _capture("ng03_07_rescue3")
	# 什么也不点：6.5 秒到点之后，剩下的每一步都该被别人做掉
	await _wait_solved(it, 18.0, "第三轮（超时接手）")
	var step := int(it.get("_step_i"))
	print("[ng3] 第三轮由别人接手完成，step=", step)
	await _settle(1.6)
	await _capture("ng03_08_after_round3")


# ---------------------------------------------------------------- 「妈妈在」

func _mom(id: StringName, tag: String, wait_first: float) -> void:
	if wait_first > 0.0:
		await _settle(wait_first)
	var it := await _until(id, 30.0)
	if it == null:
		_fail(String(id) + " 没有解锁")
		return
	await _settle(1.3)
	await _capture("ng03_09_%s" % tag)
	await _click(it.hint_center())
	await _wait_solved(it, 4.0, String(id))
	await _settle(1.4)


# ---------------------------------------------------------------- 第五关：结局 CG（R3.6 移植版）

func _goodbye() -> void:
	var spins := 0
	while spins < 400:
		spins += 1
		var d: LevelData = LevelDirector.get("_current_data")
		if d != null and d.level_key == L5:
			break
		await _settle(0.1)
	var d2: LevelData = LevelDirector.get("_current_data")
	if d2 == null or d2.level_key != L5:
		_fail("没有进到结局 CG（当前 " + ("" if d2 == null else String(d2.level_key)) + "）")
		return
	var cg: Node = (LevelDirector.get("_current_entry") as Node).get("_cg")
	if cg == null:
		_fail("结局壳里没有 NgEndingCG")
		return

	print("[ng3] 进入结局 CG，等开场")
	# 白幕退干净后 _begin() 起跑：0.72s 医生首句 + 0.92s 淡入
	await _settle(2.4)
	_capture("ng03_12_ending_doctor")
	var snap: Dictionary = cg.probe_snapshot()
	if String(snap["phase"]) != "FIRST_LINES" or String(snap["doctor_text"]).is_empty():
		_fail("医生首句没有出现 " + str(snap))
		return
	await _settle(5.0)
	_capture("ng03_13_ending_father")
	if int(cg.probe_snapshot()["father_line"]) != 1:
		_fail("爸爸的回应没有自动浮出")
		return

	# READING 之后全靠点击推进；连点直到进入拖拽段
	for i in range(8):
		await _click(Vector2(640.0, 690.0))
		await _settle(1.4)
	snap = cg.probe_snapshot()
	if String(snap["phase"]) != "DRAG":
		_fail("没有走到拖拽段 " + str(snap))
		return
	_capture("ng03_14_ending_drag")

	# 真拖：把「别让她受苦了。」拖进妈妈的对话框（MOTHER_TARGET 中心）
	var phrase := cg.get("_phrase_control") as Control
	if phrase == null:
		_fail("找不到拖拽句")
		return
	await _drag(phrase.get_global_rect().get_center(), Vector2(542.0, 550.0), 12)
	await _settle(1.0)
	if not bool(cg.probe_snapshot()["drop_completed"]):
		_fail("拖拽没有落进妈妈的对话框")
		return

	# 白闪 → 三段道别 CG（点击切换）→ 黑场声明 → 名单 → 感谢游玩
	await _settle(2.6)
	_capture("ng03_15_ending_cg_one")
	for i in range(6):
		await _click(Vector2(640.0, 690.0))
		await _settle(1.8)

	# 结尾：「感谢游玩」之后点击 → finished → 记通关 → 回菜单（背景 3）
	var t := 0.0
	while t < 30.0:
		await _click(Vector2(640.0, 690.0))
		await _settle(1.0)
		t += 1.0
		if GameGlobal.has_cleared(2):
			break
	if not GameGlobal.has_cleared(2):
		_fail("二周目没有走到结尾")
	else:
		print("[ng3] ok  二周目已经记为通关")
	await _settle(5.0)
	await _capture("ng03_16_black")
	await _settle(2.0)
	await _capture("ng03_17_back_to_menu")


# ---------------------------------------------------------------- 工具

func _g(it: Node, path: String) -> Vector2:
	var n := it.get_node_or_null(path) as Node2D
	if n == null:
		_fail("找不到热点：" + path)
		return Vector2.ZERO
	return n.global_position


func _until(id: StringName, limit: float = 20.0) -> Node:
	var t := 0.0
	while t < limit:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	return null


func _wait_solved(it: Node, limit: float, what: String) -> void:
	var t := 0.0
	while t < limit:
		if bool(it.get("solved")):
			print("[ng3] ", what, " solved=true")
			return
		await get_tree().create_timer(0.1, false).timeout
		t += 0.1
	_fail(what + " 没有完成")


func _expect(it: Node, want: int, what: String) -> void:
	var got := int(it.get("_step_i"))
	if got < want:
		_fail("%s 没有推进（step=%d，期望 >= %d）" % [what, got, want])
	else:
		print("[ng3] ok  ", what, " step=", got)


func _wait_level() -> void:
	var spins := 0
	while spins < 240:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.5)
			return
	_fail("关卡没有装进来")


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
	_move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


func _click(pos: Vector2, wait: float = 0.0) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	if wait > 0.0:
		await _settle(wait)


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


func _capture(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng3] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng3] FAIL: " + msg)
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
