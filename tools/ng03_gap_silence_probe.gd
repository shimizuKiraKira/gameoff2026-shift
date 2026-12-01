extends Node
## 二周目第三关·阶段间全静探针（开发用，headless 也能跑）。
##   godot --path . res://tools/ng03_gap_silence_probe.tscn
##
## 守的是用户 2026-12-01 定的音乐/警报规则：
##   完成交互后——音乐渐弱到 -60 后**真 stop**（AudioDirector.stop_music），
##   警报短渐弱（EARLY_CLEAR_FADE=0.9s）后**真 stop**（_alarm_fade_out）；
##   阶段之间（组合2_前 +「妈妈在」完成画面）音乐与警报都不许在播。
##   下一阶段：警报重新响起（playing 出现 false→true 的上升沿）。
##
## 做法：自动做完第一轮三件 → 每 0.2s 采样主声道与警报，断言——
##   1. 做完 3s 内警报停止（playing=false）；
##   2. 做完 3s 内音乐停止（playing=false）；
##   3. 轮间窗口（警报停了之后、下一轮警报起之前）两者全程不在播、电平 ≤ -55dB；
##   4. 第二轮警报上升沿出现（说明上一条警报确实停干净了）。
## 输出前缀 [ng03gap]，全部 PASS 才算过（退出码 0）。

const LEVEL_KEY := &"ng_03_rescue"
const INTERACT := &"ng03v2_rescue_1"
## 完成交后允许「渐弱 + stop」落地的宽限
const SETTLE_SEC := 3.0
## 阶段间窗口采样的总时长上限（组合2_前 +「妈妈在」约 12s，留足余量）
const GAP_WATCH_SEC := 25.0

var _entry: Node = null
var _fails: Array[String] = []


func _ready() -> void:
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	var rescue: Node = await _until_unlocked(INTERACT, 30.0)
	if rescue == null:
		_bail("ng03v2_rescue_1 没解锁")
		return

	var cart: Node2D = _entry.get_node("Interacts/Rescue1/PopupCart") as Node2D
	if not await _wait_until(func() -> bool: return cart.visible and cart.modulate.a > 0.5, 15.0):
		_bail("第一轮弹窗没出现")
		return
	await _solve_round1()
	print("[ng03gap] 第一轮做完，开始盯阶段间窗口")
	_run_check()


# ---------------------------------------------------------------- 主检查

func _run_check() -> void:
	var music: AudioStreamPlayer = AudioDirector.get("_music")
	var alarm: AudioStreamPlayer = _entry.get_node_or_null("Alarm") as AudioStreamPlayer
	if music == null or alarm == null:
		_bail("主声道或警报节点找不到")
		return

	var alarm_stopped_at := -1.0
	var music_stopped_at := -1.0
	var t0 := Time.get_ticks_msec() / 1000.0
	# 第一段：等两边都 stop（各给 SETTLE_SEC）
	while Time.get_ticks_msec() / 1000.0 - t0 < SETTLE_SEC:
		if alarm_stopped_at < 0.0 and not alarm.playing:
			alarm_stopped_at = Time.get_ticks_msec() / 1000.0 - t0
		if music_stopped_at < 0.0 and not music.playing:
			music_stopped_at = Time.get_ticks_msec() / 1000.0 - t0
		if alarm_stopped_at >= 0.0 and music_stopped_at >= 0.0:
			break
		await get_tree().create_timer(0.05, false).timeout

	_check("警报做完后真 stop", alarm_stopped_at >= 0.0,
			"%.2fs 内未停" % SETTLE_SEC if alarm_stopped_at < 0.0
			else "停于完成后 %.2fs" % alarm_stopped_at)
	_check("音乐做完后真 stop", music_stopped_at >= 0.0,
			"%.2fs 内未停" % SETTLE_SEC if music_stopped_at < 0.0
			else "停于完成后 %.2fs" % music_stopped_at)

	# 第二段：盯轮间窗口——两边都不许再响，直到第二轮警报上升沿
	var gap_dirty := false
	var gap_start := Time.get_ticks_msec() / 1000.0
	var alarm_rise_at := -1.0
	var alarm_was := alarm.playing
	t0 = Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - t0 < GAP_WATCH_SEC:
		if alarm.playing and not alarm_was:
			alarm_rise_at = Time.get_ticks_msec() / 1000.0 - t0
			break
		alarm_was = alarm.playing
		if music.playing or alarm.playing \
				or music.volume_db > -55.0 or alarm.volume_db > -55.0:
			gap_dirty = true
			print("[ng03gap] 轮间发现响声 t=+%.2fs：music playing=%s %.1fdB / alarm playing=%s %.1fdB"
					% [Time.get_ticks_msec() / 1000.0 - t0,
					"1" if music.playing else "0", music.volume_db,
					"1" if alarm.playing else "0", alarm.volume_db])
		await get_tree().create_timer(0.2, false).timeout

	_check("第二轮警报重新响起", alarm_rise_at >= 0.0,
			"%.1fs 内无上升沿" % GAP_WATCH_SEC if alarm_rise_at < 0.0
			else "轮间静默 %.2fs 后警报起" % (alarm_rise_at - 0.0))
	_check("轮间窗口音乐与警报全程全静", not gap_dirty,
			"窗口内有响声" if gap_dirty else "全程 playing=false 且 ≤ -55dB")

	_finish()


# ---------------------------------------------------------------- 第一轮解法

func _solve_round1() -> void:
	var r1: Node = _entry.get_node("Interacts/Rescue1")
	var cart: Node2D = r1.get_node("PopupCart/Cart")
	await _drag_hold(cart.global_position, cart.global_position + Vector2(560, 0), 22)
	await _settle(0.5)
	var a: Node2D = r1.get_node("PopupBottles/BottleA")
	var b: Node2D = r1.get_node("PopupBottles/BottleB")
	await _click(a.global_position)
	await _settle(0.3)
	await _click(b.global_position)
	await _settle(0.4)
	var syr: Node2D = r1.get_node("PopupSyringe/Plunger")
	var syr3: Node2D = r1.get_node("PopupSyringe/Plunger3")
	var axis := Vector2(0.7132, -0.7010)
	await _drag_hold(syr.global_position, syr.global_position + axis * 280.0, 20)
	await _settle(0.3)
	await _drag_hold(syr3.global_position, syr3.global_position + axis * 280.0, 20)
	await _settle(0.4)


# ---------------------------------------------------------------- 断言 / 工具

func _check(label: String, ok: bool, detail: String) -> void:
	if ok:
		print("[ng03gap] PASS %s：%s" % [label, detail])
	else:
		print("[ng03gap] FAIL %s：%s" % [label, detail])
		_fails.append(label)


func _fail(msg: String) -> void:
	print("[ng03gap] FAIL ", msg)
	_fails.append(msg)


func _bail(msg: String) -> void:
	_fail(msg)
	_finish()


func _finish() -> void:
	GameGlobal.restore_wiped_backup()
	if _fails.is_empty():
		print("[ng03gap] 全部 PASS")
		get_tree().quit(0)
	else:
		print("[ng03gap] %d 条 FAIL：%s" % [_fails.size(), ", ".join(_fails)])
		get_tree().quit(1)


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await _settle(0.1)
		t += 0.1
	return false


func _until_unlocked(id: StringName, timeout: float) -> Node:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await _settle(0.1)
		t += 0.1
	return null


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout


func _settle(sec: float) -> void:
	if sec > 0.0:
		await get_tree().create_timer(sec, false).timeout


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _press(pos: Vector2) -> void:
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
	_move(pos)
	await get_tree().process_frame
	_press(pos)
	await get_tree().process_frame
	_release(pos)
	await get_tree().process_frame


func _drag_hold(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame
