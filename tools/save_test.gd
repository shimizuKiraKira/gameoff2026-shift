extends Node
## 存档 / 读档 / 暂停 / 设置 回归测试（开发用，不参与正式流程）
##   godot --headless --path . res://tools/save_test.tscn
##
## 重点验证的是「读档回到的是具体小交互页面，而不是周目或章节起点」：
##   1. 第一关八音盒还没点开时存档（这一关的第一件事没做）
##   2. 把这一关做完，走进下一关
##   3. 读档回来 —— 必须仍在第一关、仍停在八音盒、且盒子还是关着的
##
## 八音盒现在是一次点完（靠近 + 开盖同一个动作），开盖途中 `is_resolving()` 不给存，
## 所以它没有「做到一半」的可存档状态；真正的中途存档由 `_test_melody_save()`
## 用五个音符来验（点两颗、存、读回来仍是两颗）。
##
## 顺带把 ESC 暂停、语言切换、音量写总线一起跑一遍。

const TIME_SCALE := 5.0

var _fails: int = 0


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = TIME_SCALE
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	Settings.set_language("en")

	await _enter_first_level()
	var box := _live_node()
	if box == null:
		_fail("第一关没有解锁的交互")
		_report()
		return

	# --- 存档点：盒子还关着，这一关一件都还没做 ---
	_expect("盒子还关着", float(box.get("_k")) <= 0.01)
	_expect("此刻允许存档", LevelDirector.can_save())
	var snap := LevelDirector.build_snapshot()
	_expect("快照指向第一关", String(snap.get("level_key", "")) == "memory_04")
	_expect("快照指向八音盒", String(snap.get("interact_id", "")) == "mem04_musicbox")
	_expect("快照记下了「还没开」",
			float((snap.get("states", {}) as Dictionary).get("mem04_musicbox", {}).get("k", -1.0)) <= 0.01)

	GameGlobal.delete_slot(0)
	_expect("位子已清空", not GameGlobal.has_slot(0))
	_expect("写档成功", GameGlobal.write_slot(0, snap))
	_expect("位子读得到", GameGlobal.has_slot(0))
	print("[save] 位子信息 = ", GameGlobal.slot_info(0))

	# --- 点开八音盒，再把这一关做完走进下一关 ---
	_click(box.hint_center())
	await _wait(2.6)
	_expect("一次点击就打开了", float(box.get("_k")) >= 0.99)
	_expect("只做完八音盒还没过关", _current_key() == "memory_04")
	var melody := await _wait_live(&"mem04_notes", 8.0)
	_expect("八音盒做完之后轮到音符", melody != null)
	if melody != null:
		melody.call("finish")
	await _wait_for_level("memory_01", 10.0)
	_expect("已经走到第二关", _current_key() == "memory_01")
	_expect("八音盒被记为已完成", GameGlobal.is_interact_done(&"mem04_musicbox"))
	_expect("音符被记为已完成", GameGlobal.is_interact_done(&"mem04_notes"))

	# --- 读档：必须回到第一关的八音盒，且盒子还是关着的 ---
	var loaded := GameGlobal.read_slot(0)
	var ok: bool = await LevelDirector.restore_snapshot(loaded)
	_expect("读档成功", ok)
	_expect("回到第一关", _current_key() == "memory_04")
	_expect("八音盒不再算已完成", not GameGlobal.is_interact_done(&"mem04_musicbox"))

	var box2 := _node("mem04_musicbox")
	_expect("读档后八音盒还在", box2 != null)
	if box2 != null:
		_expect("八音盒没被判成已完成", not bool(box2.get("solved")))
		_expect("八音盒重新解锁了", bool(box2.get("unlocked")))
		_expect("八音盒仍是关着的", float(box2.get("_k")) <= 0.01)
		var d: InteractData = box2.get("data")
		var want := Loc.t(d.prompt)
		var label: Label = box2.get("prompt_label")
		_expect("提示语是第一句", label != null and label.text == want)
		print("[save] 读档后提示 = ", label.text if label != null else "<无>")

	_expect("读档后仍可继续存档", LevelDirector.can_save())

	# --- 正在演「做完这一下」时不给存（存下来的是没有 finish 的中间态） ---
	if box2 != null:
		box2.set("_busy", true)
		_expect("正在演出时不给存", not LevelDirector.can_save())
		box2.set("_busy", false)
		_expect("演完又能存了", LevelDirector.can_save())

	await _test_melody_save()
	await _test_pause()
	await _test_settings()

	GameGlobal.delete_slot(0)
	_report()


# ---------------------------------------------------------------- 流程

## 五个音符点了一半时存档，读回来必须还是「已点两颗」。
## 这条路径最容易错：_next（点了几个）/ _appear_t（每颗浮现到哪）/ _out（收尾进度）
## 各自决定画面与可点闸门，任何一个没存都会读回一个卡住的半成品。
## 另外，第二颗要等第一颗那一声响过、浮上来了才点得中 —— 现在是点一颗、出一颗。
func _test_melody_save() -> void:
	var box := _node(&"mem04_musicbox")
	if box != null and not bool(box.get("solved")):
		box.call("finish")

	var mel := await _wait_live(&"mem04_notes", 8.0)
	if mel == null:
		_fail("做完八音盒之后音符没有解锁")
		return

	# 等五颗真的浮上来（_armed 置真才收点击）
	var t0 := Time.get_ticks_msec()
	while not bool(mel.get("_armed")) \
			and float(Time.get_ticks_msec() - t0) / 1000.0 < 8.0:
		await get_tree().process_frame

	var homes: PackedVector2Array = mel.get("note_homes")
	if homes.size() < 2:
		_fail("音符位置不足")
		return
	_click(mel.hint_center())
	await _wait(0.25)
	if not await _wait_note(mel, 1):
		_fail("第二颗音符一直没浮上来")
		return
	_click(mel.hint_center())
	await _wait(0.3)
	_expect("连点两颗都记上了", int(mel.get("_next")) == 2)

	_expect("点了一半也能存", LevelDirector.can_save())
	var snap := LevelDirector.build_snapshot()
	_expect("快照指向音符这一件", String(snap.get("interact_id", "")) == "mem04_notes")
	GameGlobal.delete_slot(0)
	_expect("音符存档写进去了", GameGlobal.write_slot(0, snap))

	var ok: bool = await LevelDirector.restore_snapshot(GameGlobal.read_slot(0))
	_expect("音符存档读得回来", ok)
	var mel2 := _node(&"mem04_notes")
	_expect("读回来还是两颗", mel2 != null and int(mel2.get("_next")) == 2)
	if mel2 != null:
		var appear2: Array = mel2.get("_appear_t")
		_expect("读回来第二颗是浮现完的",
				appear2.size() > 1 and float(appear2[1]) >= 0.99)
	if mel2 != null:
		_expect("读回来还能接着点",
				bool(mel2.get("unlocked")) and bool(mel2.get("_armed")))
	GameGlobal.delete_slot(0)


## 等第 idx 颗浮现到能点（_appear_t >= 0.55）
func _wait_note(node: Node, idx: int, budget: float = 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < budget:
		var appear: Array = node.get("_appear_t")
		if idx < appear.size() and float(appear[idx]) >= 0.55:
			return true
		await get_tree().process_frame
	return false


func _enter_first_level() -> void:
	LevelDirector.start_game()
	for i in range(60):
		await _wait(0.25)
		if _live_node() != null and not LevelDirector.is_busy():
			return
	_fail("等不到第一关解锁")


func _wait_for_level(key: String, budget: float) -> void:
	var t := 0.0
	while t < budget:
		await _wait(0.25)
		t += 0.25
		if _current_key() == key and not LevelDirector.is_busy():
			return


func _current_key() -> String:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return ""
	return String((d as LevelData).level_key)


func _live_node() -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	for id in map:
		var n: Node = map[id]
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
	return null


## 等某个交互真的轮到自己（解锁且还没做完）
func _wait_live(id: StringName, budget: float) -> Node:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < budget:
		var n := _node(id)
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().process_frame
	return null


func _node(id: StringName) -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	return map.get(id) as Node


# ---------------------------------------------------------------- 暂停

func _test_pause() -> void:
	var pause: Node = LevelDirector.get("_pause")
	if pause == null:
		_fail("全局层里没有暂停界面")
		return

	_expect("梦境在跑时可以暂停", LevelDirector.can_pause())
	_esc()
	await _wait(0.3)
	_expect("ESC 打开了暂停界面", bool(pause.call("is_open")))
	_expect("树已暂停", get_tree().paused)

	_esc()
	await _wait(0.4)
	_expect("再按 ESC 关掉", not bool(pause.call("is_open")))
	_expect("树已恢复", not get_tree().paused)


func _esc() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	get_viewport().push_input(ev)


# ---------------------------------------------------------------- 设置

func _test_settings() -> void:
	Settings.set_language("zh")
	var zh := Loc.t("ui.pause.title")
	Settings.set_language("en")
	var en := Loc.t("ui.pause.title")
	_expect("中英两版文案不同", zh != en)
	print("[save] 暂停标题 zh=", zh, " / en=", en)

	Settings.set_music(0.3)
	Settings.set_sfx(0.5)
	var music_db := AudioServer.get_bus_volume_db(
			AudioServer.get_bus_index(AudioDirector.BUS_MUSIC))
	_expect("音乐音量写进了总线",
			absf(music_db - linear_to_db(0.3)) < 0.01)
	_expect("设置可落盘", FileAccess.file_exists(Settings.PATH))
	Settings.set_music(0.8)
	Settings.set_sfx(0.85)


# ---------------------------------------------------------------- 工具

func _expect(name: String, cond: bool) -> void:
	if cond:
		print("[save] ok   ", name)
	else:
		_fail(name)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 发一对真实的按下 / 抬起（headless 下 push_input 照样会走 _unhandled_input）
func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pressed
		get_viewport().push_input(ev, true)


func _fail(msg: String) -> void:
	_fails += 1
	printerr("[save] FAIL " + msg)
	print("[save] FAIL ", msg)


func _report() -> void:
	if _fails == 0:
		print("[save] PASS")
	else:
		print("[save] FAILED = ", _fails)
	GameGlobal.restore_wiped_backup()
	get_tree().quit(1 if _fails > 0 else 0)
