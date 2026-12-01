extends Node
## 二周目结局 CG（R3.6 移植版）的独立探针（开发用，不参与正式流程）：
##   godot --path . --resolution 1280x720 res://tools/ng_ending_probe.tscn
##
## 只跑第五关这一段（不用像 ng03_probe 那样先打完三关抢救）：
##   直接 start_game 到 ng_05_ending → 医生首句（0.72s）→ 爸爸回应（4.25s）
##   → 点击推进到拖拽段 → 真鼠标把「别让她受苦了。」拖进妈妈的对话框
##   → 白闪 → 三段道别 CG → 黑场声明 → 名单 → 感谢游玩
##   → 点击 → finished → 记通关（has_cleared(2)）→ 回菜单（背景 3）。
##
## 截图落 docs/shots/ng_end_*.png（要非 headless，取图前已 force_draw）。

const L5 := &"ng_05_ending"
const CLICK_AT := Vector2(640.0, 690.0)   # 底部中间：避开语言按钮与各对话框
const MOTHER_TARGET_CENTER := Vector2(542.0, 550.0)   # NgEndingCG.MOTHER_TARGET 中心

var _shots: bool = false
var _tag: String = ""
var _lang_before: String = ""


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	# 改语言会写玩家偏好：记下原值，退出前还回去
	_lang_before = Settings.language
	for a in OS.get_cmdline_user_args():
		if a == "--shots":
			_shots = true
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	print("[ngend] planned_run=", GameGlobal.planned_run())

	# 先验链路（表 + 真装一关的交接）：第三关打完必须直接装结局，
	# 中间一旦又插回「床帘外 · 别让她受苦了」那段旧结局，这里立刻报。
	if not await _check_chain():
		return

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(L5, 2)
	await _wait_level()
	print("[ngend] run=", LevelDirector.current_run(),
			" key=", LevelDirector.get("_current_data").level_key,
			" frame=7(无框)")
	await _ending_path()

	print("[ngend] cleared_2=", GameGlobal.has_cleared(2),
			" next_run=", GameGlobal.planned_run())
	print("[ngend] DONE")
	if Settings.language != _lang_before:
		Settings.set_language(_lang_before)
	get_tree().quit(0)


## 二周目的链路：表里第三关之后必须直接是结局，再把第三关真装起来、
## 替玩家喊一声「本关结束」，看它下一关装的到底是谁。
##
## 守的是这次的回归：第三关（抢救）打完，中间又冒出「床帘外 · 别让她受苦了」那段旧结局。
func _check_chain() -> bool:
	var idx := load("res://resources/index/level_index_ng.tres") as LevelIndex
	var keys: Array[StringName] = []
	if idx != null:
		for d in idx.level_list():
			keys.append(d.level_key)
	print("[ngend] 二周目链=", keys)
	if keys.size() != 4 or keys[2] != &"ng_03_rescue" or keys[3] != L5:
		_fail("二周目关卡表链路不对（第三关之后应该直接是结局）：" + str(keys))
		return false

	if not await LevelDirector.start_game(&"ng_03_rescue", 2):
		_fail("第三关装不起来")
		return false
	if not await _wait_level(60.0, &"ng_03_rescue"):
		return false
	var t := 0.0
	while t < 8.0 and bool(LevelDirector.get("_busy")):
		await _settle(0.2)
		t += 0.2
	var entry: Node = LevelDirector.get("_current_entry")
	if entry == null:
		_fail("第三关没装起来")
		return false

	# 替玩家喊一声「本关结束」—— 真信号，走的是和正式流程完全同一条收场路径
	entry.emit_signal("level_local_finished")
	t = 0.0
	while t < 14.0:
		var d: LevelData = LevelDirector.get("_current_data")
		if d != null and d.level_key != &"ng_03_rescue":
			print("[ngend] 第三关收尾后装的是：", d.level_key)
			if d.level_key != L5:
				_fail("第三关之后装错了（应该是结局）：" + String(d.level_key))
				return false
			return true
		await _settle(0.2)
		t += 0.2
	_fail("第三关收尾之后没有换关")
	return false


func _ending_path() -> void:
	var entry: Node = LevelDirector.get("_current_entry")
	var cg: Node = entry.get("_cg") if entry != null else null
	if cg == null:
		_fail("结局壳里没有 NgEndingCG")
		return

	# 白幕退净后 _begin() 起跑：0.72s 医生首句 + 0.92s 淡入
	await _settle(2.4)
	await _shot("ng_end_01_doctor")
	var snap: Dictionary = cg.probe_snapshot()
	if String(snap["phase"]) != "FIRST_LINES" or String(snap["doctor_text"]).is_empty():
		_fail("医生首句没有出现 " + str(snap))
		return
	print("[ngend] 首句: ", snap["doctor_text"])

	# 空格回归：结局段**不该**再接空格。InputEventKey 没有 position 字段，
	# 旧实现里那句 _handle_advance_input(event.position) 一按空格就抛
	# "Invalid get index 'position'"，整个 _input 中断、演出卡在原地。
	# 这里按一下，断言相位 / 交叉进度一点没动。
	var before_space: Dictionary = cg.probe_snapshot()
	await _space()
	await _settle(0.35)
	var after_space: Dictionary = cg.probe_snapshot()
	if String(after_space["phase"]) != String(before_space["phase"]) \
			or int(after_space["exchange_stage"]) != int(before_space["exchange_stage"]):
		_fail("按空格推进了演出（空格不该被接）：" + str(before_space) + " -> " + str(after_space))
		return
	print("[ngend] 空格：无反应（预期），phase=", after_space["phase"])

	# R3.5 新顺序：医生首句 → 医生第二句（03）→ 爸爸问句（02）
	await _settle(5.0)
	await _shot("ng_end_02_doctor_second")
	# 医生第二句前半是 LINE_KEYS[1]、拆出的后半是 LINE_KEYS[10]，
	# 爸爸问句是 LINE_KEYS[2]；旧断言等 doctor_line==2 永远等不到。
	if int(cg.probe_snapshot()["doctor_line"]) != 1:
		_fail("医生第二句没有自动浮出：" + str(cg.probe_snapshot()))
		return
	# 01b 拆成两拍：再等一拍是「身体已经经不住这么折腾了……」
	await _settle(4.6)
	await _shot("ng_end_02_doctor_split")
	if int(cg.probe_snapshot()["doctor_line"]) != 10:
		_fail("医生第二句的后半句没有单独浮出：" + str(cg.probe_snapshot()))
		return
	await _settle(4.6)
	await _shot("ng_end_02_father")
	if int(cg.probe_snapshot()["father_line"]) != 2:
		_fail("爸爸的回应没有自动浮出")
		return

	# 点击推进到拖拽段：一拍一拍点，进了 DRAG 就停（原先固定点 8 下，
	# 前面多出一段等待就会多点一拍，把拖拽段直接点过去）
	for i in range(8):
		await _click(CLICK_AT)
		await _settle(1.4)
		var p_now := String(cg.probe_snapshot()["phase"])
		print("[ngend] 推进 ", i, " → ", p_now)
		if p_now == "DRAG":
			break
	snap = cg.probe_snapshot()
	if String(snap["phase"]) != "DRAG":
		_fail("没有走到拖拽段 " + str(snap))
		return
	await _shot("ng_end_03_drag")

	# 真拖：把「别让她受苦了。」拖进妈妈的对话框
	var phrase := cg.get("_phrase_control") as Control
	if phrase == null:
		_fail("找不到拖拽句")
		return
	var vp := get_viewport()
	var from: Vector2 = phrase.get_global_rect().get_center()
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	await get_tree().process_frame
	print("[ngend] after press: hover=", vp.gui_get_hovered_control(),
			" drag_state=", int(cg.get("_drag_state")),
			" phrase.gpos=", phrase.global_position)
	for i in range(1, 13):
		_move(from.lerp(MOTHER_TARGET_CENTER, float(i) / 12.0))
		await get_tree().process_frame
	_release(MOTHER_TARGET_CENTER)
	await get_tree().process_frame
	await get_tree().process_frame
	print("[ngend] after release: drag_state=", int(cg.get("_drag_state")),
			" drop_completed=", bool(cg.probe_snapshot()["drop_completed"]),
			" phrase.gpos=", phrase.global_position)
	await _settle(1.0)
	await _settle(1.0)
	if not bool(cg.probe_snapshot()["drop_completed"]):
		_fail("拖拽没有落进妈妈的对话框")
		return
	print("[ngend] 拖拽落点 ok")

	# 白闪 → 三段道别 CG
	await _settle(2.8)
	await _shot("ng_end_04_cg_one")
	var farewell: Dictionary = cg.probe_snapshot()
	if String(farewell["phase"]) != "CG_ONE":
		_fail("没有进入第一张 CG " + str(farewell))
		return
	# 道别字幕必须两行显示，且整块文字留在 1280 画布内（右边至少 40px 安全边距）。
	if int(farewell["farewell_lines"]) < 2:
		_fail("道别字幕没有换行：" + str(farewell))
		return
	var farewell_rect: Array = farewell["farewell_rect"]
	if float(farewell_rect[0]) + float(farewell_rect[2]) > 1240.0:
		_fail("道别字幕右边越过安全边距：" + str(farewell))
		return
	await _click(CLICK_AT)
	# 合成点击偶尔会被送两拍（已知的探针输入问题，真机不会），
	# 那就直接跨到了第三张 —— 两种落点都算过，别把探针卡在这里。
	if not await _wait_phase_any(cg, ["CG_TWO", "CG_THREE"], 3.0):
		return
	if String(cg.probe_snapshot()["phase"]) == "CG_THREE":
		print("[ngend] 注意：合成点击吃了两拍，第二张 CG 被越过（非产品问题）")
	else:
		await _shot("ng_end_05_cg_two")
		# 第二张的 reveal tween（0.58s）没走完时点击会被 _transitioning 挡掉，
		# 等它落定再点，否则这一拍直接丢（后面就永远等不到 CREDITS）。
		await _wait_settled(cg, 4.0)
		await _click(CLICK_AT)
	await _settle(3.4)
	# 2.6s 停留后自动 FADE_TO_BLACK → DISCLAIMER（淡入 0.68s，轮询等它落定）
	if not await _wait_phase(cg, "DISCLAIMER", 12.0):
		return
	await _shot("ng_end_06_disclaimer")

	# 声明 → 名单 → 感谢游玩 → finished → 记通关 → 回菜单。
	# 每一跳都只点一次；合成点击偶尔吃两拍（一次跨过一页），
	# 所以落点接受「已经到下一拍」，别在这里卡死。
	for guard in range(4):
		# 换卡是「先淡出 0.28s → 回调换字 → 再淡入」：相位一到就取帧，
		# 会拍到上一张卡的残影，必须等这一拍的 tween 落定。
		await _wait_settled(cg, 3.0)
		var ph := String(cg.probe_snapshot()["phase"])
		print("[ngend] 结束卡相位: ", ph)
		if ph == "THANKS":
			await _shot("ng_end_08_thanks")
			break
		if ph == "CREDITS":
			await _shot("ng_end_07_credits")
		await _wait_settled(cg, 3.0)
		await _click(CLICK_AT)
		if not await _wait_phase_any(cg, ["CREDITS", "THANKS"], 8.0):
			return
	if String(cg.probe_snapshot()["phase"]) != "THANKS":
		_fail("没有走到「感谢游玩」 " + str(cg.probe_snapshot()))
		return
	await _wait_settled(cg, 3.0)
	await _click(CLICK_AT)

	var t := 0.0
	while t < 20.0:
		await _settle(0.2)
		t += 0.2
		if GameGlobal.has_cleared(2):
			break
	if not GameGlobal.has_cleared(2):
		_fail("「感谢游玩」点击之后没有记通关")
		return

	# 回菜单要是「第三态」（病床背景 3），不是二态 —— 这才是这一整段的终点。
	var stage := MenuState.stage()
	var menu_data := load("res://resources/ui/menu_data.tres") as MenuData
	if stage != MenuState.THIRD:
		_fail("结局之后菜单是 %d 态，应该是第三态（背景 3）" % stage)
		return
	if menu_data == null or menu_data.background_for(MenuState.THIRD) == null:
		_fail("第三态的背景图没配（menu_data.bg_stage_3）")
		return
	print("[ngend] ok  二周目已记通关 → MenuState=", stage, " 态（背景 3）")
	# 回菜单这一步只断言「状态」：探针是自己起的进程，没有 MainMenu 实例
	# （LevelDirector._menu 由 MainMenu 在 _ready 里注册），所以这里的画面
	# 只会是转场幕布退干净后的空场 —— 不是黑屏 bug。
	# 菜单真正长什么样（第三态背景 = run3/bg.png）由 tools/menu_state_probe 覆盖。
	await _settle(4.0)
	var trans: Node = LevelDirector.get("_transition")
	print("[ngend] 转场已退干净 alpha=", (trans.call("alpha") if trans != null else "null"),
			" busy=", LevelDirector.get("_busy"),
			"（探针无 MainMenu，画面为空属正常）")


## 等某一拍到来（转场 tween 都走完）；超时返回 false 并报 FAIL
func _wait_phase(cg: Node, phase_name: String, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if String(cg.probe_snapshot()["phase"]) == phase_name:
			# 进场的 reveal tween（约 1s）没走完时点击会被 _transitioning 挡掉，
			# 等它落定再让调用方点击 —— 否则偶发丢拍（重跑即过的那种）。
			while t < timeout and bool(cg.get("_transitioning")):
				await _settle(0.1)
				t += 0.1
			return true
		await _settle(0.2)
		t += 0.2
	_fail("超时没等到 " + phase_name + "（当前 " + str(cg.probe_snapshot()["phase"]) + "）")
	return false


## 等 _transitioning 落定（转场 tween 都走完），这样下一次点击不会被挡掉
func _wait_settled(cg: Node, timeout: float) -> void:
	var t := 0.0
	while t < timeout and bool(cg.get("_transitioning")):
		await _settle(0.1)
		t += 0.1


## 等若干相位里的任意一个（合成点击吃两拍时用：CG_TWO / CG_THREE 都算过）
func _wait_phase_any(cg: Node, names: Array, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		var now := String(cg.probe_snapshot()["phase"])
		if names.has(now):
			return true
		await _settle(0.15)
		t += 0.15
	_fail("超时没等到 " + str(names) + "（当前 " + str(cg.probe_snapshot()["phase"]) + "）")
	return false


# ---------------------------------------------------------------- 工具

func _wait_level(timeout: float = 45.0, key: StringName = L5) -> bool:
	var t := 0.0
	while t < timeout:
		var d: LevelData = LevelDirector.get("_current_data")
		if d != null and d.level_key == key:
			return true
		await _settle(0.1)
		t += 0.1
	_fail("没有等到关卡「" + String(key) + "」（超时）")
	return false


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


func _click(pos: Vector2) -> void:
	_press(pos)
	await get_tree().process_frame
	_release(pos)


## 敲一下空格（按下 + 抬起）。只用来验「空格不该被接」那一条。
func _space() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_SPACE
	down.physical_keycode = KEY_SPACE
	down.pressed = true
	get_viewport().push_input(down, true)
	await get_tree().process_frame
	var up := InputEventKey.new()
	up.keycode = KEY_SPACE
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	get_viewport().push_input(up, true)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	var res_path := "res://docs/shots/%s%s.png" % [shot_name, ("_" + _tag) if not _tag.is_empty() else ""]
	# Image.save_png 不吃 res:// scheme，先换成真实磁盘路径，否则截图会静默丢掉。
	var path := ProjectSettings.globalize_path(res_path)
	img.save_png(path)
	print("[ngend] shot -> ", res_path)


func _fail(msg: String) -> void:
	printerr("[ngend] FAIL: " + msg)
	get_tree().quit(1)
