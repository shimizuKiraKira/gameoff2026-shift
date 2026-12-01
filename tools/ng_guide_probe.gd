extends Node
## 二周目前两关「引导层」的验收探针（开发用）。
##   godot --path . --resolution 1280x720 res://tools/ng_guide_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/ng_guide_probe.tscn -- --ng02
##   godot --path . --resolution 1280x720 res://tools/ng_guide_probe.tscn -- --long
##
## 它不验流程，只验引导本身：
##   1) 方向箭头在不在（截图）
##   2) 闲置 5 秒之后招不招手、按下之后收不收（读 _idle / _pings / _glow）
##
## 三个数字是规格（见 docs/二周目_前两关_引导说明.md）：
##   首次 5.0 s ｜ 之后每 6.0 s 一次 ｜ 共 3 次，招满转常亮

const LEVEL1 := &"ng_01_hands"
const LEVEL2 := &"ng_02_fall"

## 首次招手阈值（和 InteractNgProp.IDLE_AFTER 对齐；探针独立写一份，
## 这样改了代码但忘了改文档，探针会当场把差值叫出来）
const WANT_FIRST := 5.0
const WANT_BEAT := 1.4

var _entry: Node = null
var _ng02: bool = false
var _long: bool = false


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	for a in OS.get_cmdline_user_args():
		if a == "--ng02":
			_ng02 = true
		elif a == "--long":
			_long = true

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()

	LevelDirector.start_game(LEVEL2 if _ng02 else LEVEL1, 2)
	await _wait_level()

	if _ng02:
		await _level2()
	else:
		await _level1()

	print("[guide] DONE")
	_restore_save_backup()
	get_tree().quit(0)


# ---------------------------------------------------------------- 第一关：发条的方向与招手

func _level1() -> void:
	var box := await _until(&"ng01_musicbox")
	if box == null:
		_fail("八音盒没有解锁")
		return
	var key: Node2D = box.get_node("Rig/Key/Hit")
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")

	# 第 1 步（拖盒身到柜子）：一支横跨画面的**实心弯箭头** —— 这张就是验收它会不会太脏
	await _settle(1.0)
	await _capture("g01_drag_arrow")
	print("[guide] 常态 alpha 应在 %.2f 左右（给的是 _arrow_alpha）" % box._arrow_alpha())

	await _drag(box.hint_center(), slot.global_position, 22)
	await _settle(0.6)
	_expect_step(box, 1, "拖盒身到柜子")

	# 第 2 步起是发条：点一下 → 转 90°（两种形态来回切）
	await _settle(0.5)
	await _capture("g02_key_pip")
	await _click(key.global_position)
	await _settle(0.6)
	_expect_step(box, 2, "点第一下发条")

	# 4 秒：还没到阈值，不该有任何招手
	await _settle(4.0)
	_expect_idle(box, 0, "4.0 s 不该招手")
	await _capture("g03_key_4s")

	# 再 1.6 秒（共 5.6 s）：招手正在进行
	await _settle(1.6)
	_expect_pinging(box, "5.6 s 应该正在招手")
	await _capture("g04_key_ping")

	# 招手演完：余辉留下，箭头比常态实
	await _settle(WANT_BEAT)
	if box._ping >= 0.0:
		_fail("招手没有在一拍之内演完（_ping=%.2f）" % box._ping)
		return
	if box._glow <= 0.1:
		_fail("招手结束后没有留下余辉（_glow=%.2f）" % box._glow)
		return
	print("[guide] ok  招手演完 _glow=%.2f alpha=%.2f" % [box._glow, box._arrow_alpha()])
	await _capture("g05_key_after")

	# 解除条件：随便按一下（哪怕是空白处）就该收
	await _click(Vector2(640, 60))
	await _settle(0.3)
	if box._pings != 0 or box._glow > 0.001 or box._ping >= 0.0:
		_fail("按下之后没有解除（pings=%d glow=%.2f ping=%.2f）"
				% [box._pings, box._glow, box._ping])
		return
	print("[guide] ok  一次按下就解除（pings=0 glow=0）")
	await _capture("g06_after_press")

	if _long:
		await _check_cap(box)


## 一直不动：第 1/2/3 次招手都该出现，第 3 次之后停在常亮、不再 ping
func _check_cap(box: Node) -> void:
	var seen := 0
	var clock := 0.0
	while clock < 26.0:
		await _settle(0.25)
		clock += 0.25
		if int(box._pings) > seen:
			seen = int(box._pings)
			print("[guide] 第 %d 次招手 @ %.2f s" % [seen, clock])
	if seen != 3:
		_fail("26 s 内应招 3 次，实际 %d 次" % seen)
		return
	if box._ping >= 0.0:
		_fail("招满 3 次之后还在原地打转")
		return
	print("[guide] ok  三次之后停在常亮 _glow=%.2f" % box._glow)
	await _capture("g07_cap")
	await _click(Vector2(640, 60))
	await _settle(0.3)


# ---------------------------------------------------------------- 第二关：按住箭头的指向

func _level2() -> void:
	# 开场是窗外 5 秒 + 黑屏 0.5 秒，等它自己切进病房
	var vent := await _until(&"ng02_vent")
	if vent == null:
		_fail("呼吸机没有解锁")
		return
	await _settle(1.6)
	await _capture("g10_vent_ready")

	await _click(vent.hint_center())
	await _settle(0.9)
	_expect_step(vent, 1, "点开呼吸机屏幕")
	await _capture("g11_vent_overlay")

	# 第 2 步是「按住气流」：没按下去的时候应该有一支箭头指着图标
	await _settle(1.2)
	await _capture("g12_flow_arrow")
	# 等它真的开始招手再拍（5 秒阈值 + 一拍 1.4 秒，拍早了只剩余辉）
	var waited := 0.0
	while float(vent.get("_ping")) < 0.25 and waited < 12.0:
		await _settle(0.1)
		waited += 0.1
	if int(vent._pings) < 1:
		_fail("第二关没有招手（pings=%d idle=%.2f）" % [vent._pings, vent._idle])
		return
	print("[guide] ok  第二关招手 pings=%d ping=%.2f" % [vent._pings, vent._ping])
	await _capture("g13_flow_ping")


# ---------------------------------------------------------------- 工具

func _expect_step(it: Node, want: int, what: String) -> void:
	var got := int(it.get("_step_i"))
	if got < want:
		_fail("%s 没有推进（step=%d）" % [what, got])
	else:
		print("[guide] ok  ", what, " step=", got)


func _expect_idle(it: Node, want: int, what: String) -> void:
	if int(it.get("_pings")) != want:
		_fail("%s（pings=%d idle=%.2f）" % [what, it.get("_pings"), it.get("_idle")])
	else:
		print("[guide] ok  ", what, " idle=%.2f" % it.get("_idle"))


func _expect_pinging(it: Node, what: String) -> void:
	if int(it.get("_pings")) < 1 or float(it.get("_ping")) < 0.0:
		_fail("%s（pings=%d ping=%.2f idle=%.2f）"
				% [what, it.get("_pings"), it.get("_ping"), it.get("_idle")])
		return
	print("[guide] ok  ", what, " pings=%d ping=%.2f glow=%.2f"
			% [it.get("_pings"), it.get("_ping"), it.get("_glow")])


func _until(id: StringName) -> Node:
	var spins := 0
	while spins < 600:
		spins += 1
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


func _wait_level() -> void:
	var spins := 0
	while spins < 300:
		spins += 1
		await get_tree().process_frame
		var e: Node = LevelDirector.get("_current_entry")
		if e != null:
			_entry = e
			await _settle(0.4)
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
	print("[guide] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[guide] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
