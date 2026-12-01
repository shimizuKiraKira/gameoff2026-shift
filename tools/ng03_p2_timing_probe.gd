extends Node
## 二周目第三关·第二阶段（第二轮抢救）进场时序探针（开发用，headless 也能跑）。
##   godot --path . res://tools/ng03_p2_timing_probe.tscn
##
## 守的是用户 2026-11-10 点的那三条：
##   1. 阶段触发后 **警报先响**：警报按下那一刻，上一轮「妈妈在」的曲子必须已经收到 -60dB
##      （以前是 -20dB 还在放，听感就是「音乐早就响着、警报后插进来」）；
##   2. **音乐只能在警报响了之后起**：换曲时刻必须晚于警报起播；
##   3. **弹窗与音乐启动同帧**：曲子跳过 1.875s 静音前奏起播，交互框在起播这一帧开始淡入
##      （不许早、也不许晚）。
##
## 量两遍：第一次进第二阶段，以及第二阶段失败回环（黑屏 → 静止 3 秒）重来的那一次。
## 输出前缀 [ng03p2]，全部 PASS 才算过（退出码 0）。

const LEVEL_KEY := &"ng_03_rescue"
const INTERACT := &"ng03v2_rescue_1"
## 同帧判定容差：60fps 下一帧 ≈ 16.7ms，留两帧余量
const SAME_FRAME_MS := 40
## 音乐静音前奏（起播即跳过它，见 ng_rescue01_stage.MUSIC_LEAD）
const MUSIC_LEAD := 1.875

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
	print("[ng03p2] 第一轮做完，开始量第二阶段")

	if await _measure("首进"):
		# 第二阶段什么都不做 → 音乐砸下来时没做完 → 黑屏回环 → 重来
		await _measure("回环重来")
	_finish()


## 量一次第二阶段进场：警报起 → 换曲 → 弹窗淡入
func _measure(tag: String) -> bool:
	var stage: Node = _entry.get_node_or_null("Stage")
	var alarm: AudioStreamPlayer = _entry.get_node_or_null("Alarm") as AudioStreamPlayer
	var cart: Node2D = _entry.get_node("Interacts/Rescue1/PopupCart") as Node2D
	if stage == null or alarm == null:
		_fail(tag + "：节点找不到")
		return false

	# 1) 等警报起来（false → true）
	var t0 := Time.get_ticks_msec()
	var alarm_was := alarm.playing
	while Time.get_ticks_msec() - t0 < 45000:
		if alarm.playing and not alarm_was:
			break
		alarm_was = alarm.playing
		await get_tree().process_frame
	if not alarm.playing:
		_fail(tag + "：警报没响")
		return false
	var t_alarm := Time.get_ticks_msec()
	var music := AudioDirector.get("_music") as AudioStreamPlayer
	var db_at_alarm := music.volume_db if music != null else 0.0
	var pos_before := AudioDirector.music_position()
	print("[ng03p2] %s 警报起：上一轮曲子 %+.1fdB pos=%.2fs" % [tag, db_at_alarm, pos_before])

	# 2) 等换曲：只认「音乐电平从 -60 被拉起来」这一下。
	# （不看播放位置：曲子循环到 18.63s 会绕回 0，那也能撞出「位置变小」，是假信号。）
	var t_music := -1
	var t_popup := -1
	# 弹窗「开始淡入」的判据只看 alpha 由不动到往上走那一下：
	# begin_round 里 _reset_round 先把 alpha 打回 0、再 _fade_in 往 1 拉，
	# 所以起播那一帧 alpha=0、下一帧就开始涨（掉到低位本身不算，涨才是）。
	var prev_alpha := cart.modulate.a
	var prev_db := music.volume_db if music != null else -60.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000:
		var m := AudioDirector.get("_music") as AudioStreamPlayer
		var db := m.volume_db if m != null else -60.0
		if t_music < 0 and alarm.playing and db > -55.0 and prev_db <= -55.0:
			t_music = Time.get_ticks_msec()
			print("[ng03p2] %s 换曲：alarm pos=%.2fs / 音乐 %+.1fdB pos=%.3fs"
					% [tag, alarm.get_playback_position(), db, AudioDirector.music_position()])
		prev_db = db
		var a := cart.modulate.a
		if t_popup < 0 and cart.visible and a > prev_alpha + 0.0005 and a < 0.6:
			t_popup = Time.get_ticks_msec()
			print("[ng03p2] %s 弹窗淡入：alpha=%.3f / 音乐 pos=%.3fs"
					% [tag, a, AudioDirector.music_position()])
		prev_alpha = a
		if t_music > 0 and t_popup > 0:
			break
		await get_tree().process_frame

	if t_music < 0 or t_popup < 0:
		_fail(tag + "：换曲或弹窗没等到（music=%d popup=%d）" % [t_music, t_popup])
		return false

	var d_music := t_music - t_alarm
	var d_popup := t_popup - t_music
	var pos_at_popup := AudioDirector.music_position()
	_check(tag + " 警报响时音乐已收静", db_at_alarm <= -55.0,
			"%.1fdB（须 ≤ -55）" % db_at_alarm)
	_check(tag + " 音乐晚于警报", d_music > 300,
			"%+dms（须 > 300）" % d_music)
	_check(tag + " 换曲时警报在响", alarm.playing,
			"alarm playing=%s" % ("1" if alarm.playing else "0"))
	_check(tag + " 弹窗与音乐同帧", absi(d_popup) <= SAME_FRAME_MS,
			"%+dms（须 ≤ %d）" % [d_popup, SAME_FRAME_MS])
	_check(tag + " 弹窗时音乐已过静音前奏", pos_at_popup >= MUSIC_LEAD - 0.05,
			"%.3fs（须 ≥ %.2fs）" % [pos_at_popup, MUSIC_LEAD - 0.05])
	return true


# ---------------------------------------------------------------- 第一轮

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
		print("[ng03p2] PASS %s：%s" % [label, detail])
	else:
		print("[ng03p2] FAIL %s：%s" % [label, detail])
		_fails.append(label)


func _fail(msg: String) -> void:
	print("[ng03p2] FAIL ", msg)
	_fails.append(msg)


func _bail(msg: String) -> void:
	_fail(msg)
	_finish()


func _finish() -> void:
	GameGlobal.restore_wiped_backup()
	if _fails.is_empty():
		print("[ng03p2] 全部 PASS")
		get_tree().quit(0)
	else:
		print("[ng03p2] %d 条 FAIL：%s" % [_fails.size(), ", ".join(_fails)])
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
