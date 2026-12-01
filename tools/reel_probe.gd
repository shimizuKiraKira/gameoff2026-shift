extends Node
## 一次性诊断探针（开发用）：进第七关 → 真鼠标绕着线轴转 → 每一步打印
## 转过的圈数 / 线放出去多少 / 有没有断，确认四件事：
##   1. **逆时针空转什么都不发生**：圈数 / 线量 / 轮子角度停在原地（方向只认顺时针）；
##   2. 线早就放满（turns_needed）之后轴还能接着转，不会提前结算；
##   3. 只有累计到 turns_to_snap 才断，而且**鼠标一直按着**（不等松手）；
##   4. 轴上没有任何跟进度走的东西（两只时刻各存一张图对比）。
##
##   godot --path . --resolution 1280x720 res://tools/reel_probe.tscn

const LEVEL := &"memory_07"

var _down: bool = false
var _fails: int = 0


func _ready() -> void:
	# 回归工具不等玩家点击：字幕打完自动推进，保持原有跑批节奏
	LevelDirector.set_dialogue_auto_advance(true)
	await LevelDirector.ensure_ready()
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(LEVEL)

	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		var ids_now := LevelDirector.get("_interacts") as Dictionary
		if ids_now != null and ids_now.has(&"mem07_reel"):
			break
		await get_tree().process_frame

	var reel := (LevelDirector.get("_interacts") as Dictionary).get(&"mem07_reel") as Node
	if reel == null:
		push_error("[reel] 没有线轴")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	reel.call("unlock")
	await get_tree().process_frame

	var center: Vector2 = reel.call("hint_center")
	var snap_turns: float = float(reel.get("turns_to_snap"))
	var line_turns: float = float(reel.get("turns_needed"))
	print("[reel] 阈值 turns_to_snap=%.2f 圈，放满 turns_needed=%.2f 圈" % [snap_turns, line_turns])

	# 真按下，并且到断线为止都不松开
	var r: float = 58.0
	_move(center + Vector2(r, 0.0))
	_press(center + Vector2(r, 0.0))
	await get_tree().process_frame

	var per: float = TAU / 32.0          # 每步 0.196 rad：落在 0.015 ~ 1.2 的闸门中间
	var a: float = 0.0

	# --- 先逆时针空转整两圈：轮子不转、线不延伸、圈数不许涨 ---
	# 反着转也是「按住轴绕圈」，如果方向判定退回到取绝对值，这里会立刻涨到 2 圈。
	var spin0: float = float(reel.get("_spin"))
	for i in range(64):
		a -= per
		_move(center + Vector2(cos(a), sin(a)) * r)
		await get_tree().process_frame
	var ccw_turns: float = float(reel.call("turns_done"))
	var ccw_out: float = float(reel.call("line_out"))
	var ccw_spin: float = float(reel.get("_spin"))
	print("[reel] 逆时针两圈后：turns=%.4f out=%.4f spin=%.4f snapped=%s" % [
			ccw_turns, ccw_out, ccw_spin, str(reel.get("_snapped"))])
	_check(ccw_turns <= 0.001, "逆时针不该累计圈数（实测 %.4f）" % ccw_turns)
	_check(ccw_out <= 0.001, "逆时针不该把线放出去（实测 %.4f）" % ccw_out)
	_check(absf(ccw_spin - spin0) <= 0.001, "逆时针不该转轮子（实测 Δ%.4f）" % (ccw_spin - spin0))
	_check(not bool(reel.get("_snapped")), "逆时针不该断线")

	# --- 再顺时针转：从 0 开始，第一帧不许把刚才逆时针那两圈补进来 ---
	var steps: int = int((snap_turns + 1.5) * 32.0)
	var shot_a: bool = false
	var shot_b: bool = false
	var snap_at: float = -1.0
	var snapped_while_down: bool = false
	for i in range(steps):
		a += per
		_move(center + Vector2(cos(a), sin(a)) * r)
		await get_tree().process_frame
		var turns: float = float(reel.call("turns_done"))
		var snapped: bool = bool(reel.get("_snapped"))
		var out: float = float(reel.call("line_out"))
		# 换向那一帧：只该走这一步，不该把反着转的角度一次性补回来
		if i == 0:
			_check(turns <= per / TAU * 1.5,
					"换回顺时针的第一帧不该补偿逆时针的角度（实测 %.3f 圈）" % turns)
		if not snapped and turns >= line_turns - 0.05 and not shot_a:
			shot_a = true
			await _shot("a_line_full")
			print("[reel] 线已放满：turns=%.2f out=%.2f snapped=%s" % [turns, out, snapped])
		if not snapped and turns >= snap_turns - 0.15 and not shot_b:
			shot_b = true
			await _shot("b_just_before_snap")
			print("[reel] 逼近阈值：turns=%.2f out=%.2f snapped=%s" % [turns, out, snapped])
		if snapped and snap_at < 0.0:
			snap_at = turns
			snapped_while_down = _down
			print("[reel] 断线：turns=%.3f out=%.2f 鼠标还按着=%s" % [turns, out, snapped_while_down])
		if i % 8 == 7 and not snapped:
			print("[reel] turns=%.2f out=%.2f snapped=%s" % [turns, out, snapped])

	_check(snap_at >= 0.0, "应该已经断线")
	_check(snap_at >= snap_turns - 0.02, "断线不能早于阈值（实测 %.3f）" % snap_at)
	_check(snap_at <= snap_turns + 0.25, "断线不能晚太多（实测 %.3f）" % snap_at)
	_check(snapped_while_down, "断线时鼠标应该还按着 —— 不等松手")
	_check(float(reel.call("line_out")) >= 0.999, "断线时线应该已经放满")
	_check(float(reel.get("_turned")) / TAU < snap_turns + 0.6, "断了之后不该再累计角度")

	# 松开之后不该再有任何结算
	_release(center + Vector2(r, 0.0))
	for i in range(10):
		await get_tree().process_frame
	print("[reel] 松开后 turns=%.2f solved=%s" % [
			float(reel.call("turns_done")), str(reel.get("solved"))])

	print("[reel] 图：%s / %s" % [
			ProjectSettings.globalize_path("user://reel_probe_a_line_full.png"),
			ProjectSettings.globalize_path("user://reel_probe_b_just_before_snap.png")])
	print("[reel] FAILED = %d" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("[reel] OK   ", msg)
		return
	_fails += 1
	push_error("[reel] FAIL " + msg)
	print("[reel] FAIL ", msg)


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://reel_probe_%s.png" % tag)
	await get_tree().process_frame


# ---------------------------------------------------------------- 输入注入
# push_input 必须 in_local_coords = true：手写的事件坐标就是视口坐标，
# 不让它再换一次，否则整圈会偏到画面外去。

func _press(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	_down = true
	get_viewport().push_input(ev, true)


func _release(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = false
	_down = false
	get_viewport().push_input(ev, true)


func _move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	get_viewport().push_input(ev, true)
