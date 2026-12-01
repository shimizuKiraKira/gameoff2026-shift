extends Node
## 二周目第三关三轮抢救整段探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03r2_probe.tscn -- --tag=all
##
## 一路跑到关底：第一轮 3 件 → 组合2 +「妈妈在」→ 第二轮 5 件 → 组合3 →
## 第三轮 6 件（含三张台词框）→ R3.4 文字弹窗 + 推白 → finish。
## 关键帧落在 docs/shots/ng03r2_*.png。

var _entry: Node = null
var _tag := "all"
var _mode := "all"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--mode="):
			_mode = a.substr(7)
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(&"ng_03_rescue", 2)
	await _wait_level()
	print("[ng03r2] entry=", _entry.name)

	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_fail("没解锁")
		return
	if _mode == "reset":
		var ok := await _check_reset_music(rescue)
		_restore_save_backup()
		get_tree().quit(0 if ok else 1)
		return

	# ---- 第一轮 ----
	await _settle(5.6)
	await _capture("ng03r2_%s_r1_start" % _tag)
	await _solve_round(1)
	await _settle(0.6)
	await _capture("ng03r2_%s_r1_done" % _tag)
	_log("r1_done")

	# ---- 第二轮 ----
	if not await _wait_round(2, 25.0):
		_fail("第二轮没开始")
		return
	await _settle(0.6)
	await _capture("ng03r2_%s_r2_start" % _tag)
	await _solve_round(2)
	await _settle(0.4)
	await _capture("ng03r2_%s_r2_drip_pen" % _tag)
	_log("r2_done")

	# ---- 第三轮 ----
	if not await _wait_round(3, 40.0):
		_fail("第三轮没开始")
		return
	await _settle(0.6)
	await _capture("ng03r2_%s_r3_start" % _tag)
	await _solve_round(3)
	await _settle(0.8)
	await _capture("ng03r2_%s_r3_dialogs" % _tag)
	_log("r3_done")

	# ---- R3.4：三轮三张 + 收尾五张原尺寸弹窗 = 8 个；不再推白，直接黑转场 ----
	await _wait_until(func() -> bool: return _dialog_count() >= 8, 30.0)
	await _settle(0.5)
	await _capture("ng03r2_%s_r34_popups" % _tag)
	print("[ng03r2] 台词框 = %d" % _dialog_count())
	print("[ng03r2] whiteout = %.2f（应为 0，直黑转场）" % _white())
	await _wait_solved(&"ng03v2_rescue_1", 25.0)

	_restore_save_backup()
	print("[ng03r2] DONE")
	get_tree().quit(0)


# ---------------------------------------------------------------- 驱动

func _solve_round(r: int) -> void:
	var r1: Node = _entry.get_node("Interacts/Rescue1")
	# 弹窗要等音乐真正响了才出现（第二三首有 1.875s 静音前奏）——先等它
	var cart_popup: Node2D = r1.get_node("PopupCart")
	if not await _wait_until(func() -> bool: return cart_popup.visible, 12.0):
		print("[ng03r2] round %d 弹窗没出现（音乐前奏等待超时）" % r)
	# 1 推车
	var cart: Node2D = r1.get_node("PopupCart/Cart")
	await _drag_hold(cart.global_position, cart.global_position + Vector2(520, 0), 22)
	await _settle(0.5)
	# 2 药瓶（第一轮应看到箭头 + 虚线圈；第二、三轮应什么提示都没有）
	await _capture("ng03r2_%s_r%d_bottles" % [_tag, r])
	var a: Node2D = r1.get_node("PopupBottles/BottleA")
	var b: Node2D = r1.get_node("PopupBottles/BottleB")
	await _click(a.global_position)
	await _settle(0.25)
	await _click(b.global_position)
	await _settle(0.4)
	# 3 注射（向上推：拖活塞杆，针筒固定；中间针已删除，只推左右两根）
	await _capture("ng03r2_%s_r%d_syringe" % [_tag, r])
	var pl: Node2D = r1.get_node("PopupSyringe/Plunger")
	var pl3: Node2D = r1.get_node("PopupSyringe/Plunger3")
	var axis := Vector2(0.7132, -0.7010)
	await _drag_hold(pl.global_position, pl.global_position + axis * 260.0, 20)
	await _settle(0.3)
	await _drag_hold(pl3.global_position, pl3.global_position + axis * 260.0, 20)
	await _settle(0.5)
	print("[ng03r2] plunger=%s/%s middle_vis=%s done=%s/%s/%s phase=%s" % [
		pl.global_position, pl3.global_position,
		r1.get_node("PopupSyringe/Plunger2").visible,
		r1.get("_syr_done"), r1.get("_syr_done2"), r1.get("_syr_done3"),
		r1.get("_phase")])
	if r < 2:
		return
	# 4 输液：滚轮夹从滴壶旁往下拖
	var clamp: Node2D = r1.get_node("PopupDrip/Clamp")
	var daxis := Vector2(0.42, 0.91)
	var cp: Vector2 = clamp.global_position
	await _drag_hold(cp, cp + daxis * 190.0, 20)
	await _settle(0.3)
	print("[ng03r2] drip: popup_vis=%s from=%s to=%s t=%s done=%s phase=%s" % [
		"1" if r1.get_node("PopupDrip").visible else "0", cp,
		clamp.global_position, r1.get("_drip_t"), r1.get("_drip_done"), r1.get("_phase")])
	# 5 记录：笔拖到两个方框各点一次
	var pen: Node2D = r1.get_node("PopupPen/Pen")
	var box_a: Node2D = r1.get_node("PopupPen/BoxA")
	var box_b: Node2D = r1.get_node("PopupPen/BoxB")
	var pp: Vector2 = pen.global_position
	# 回归：笔的静止位不能「按一下不动」就白送一个勾
	# （笔尖必须离两个方框都超过 PEN_BOX_R=46，否则一点就算写完）
	await _drag_hold(pp, pp, 4)
	await _settle(0.25)
	print("[ng03r2] pen0_deadclick: a=%s b=%s （都应为 false）" % [
		r1.get("_pen_a"), r1.get("_pen_b")])
	await _drag_hold(pp, box_a.global_position - Vector2(48, 89), 16)
	await _settle(0.3)
	print("[ng03r2] pen1: vis=%s from=%s to=%s boxA=%s a=%s b=%s phase=%s" % [
		"1" if r1.get_node("PopupPen").visible else "0", pp, pen.global_position,
		box_a.global_position, r1.get("_pen_a"), r1.get("_pen_b"), r1.get("_phase")])
	await _drag_hold(pen.global_position, box_b.global_position - Vector2(48, 89), 16)
	await _settle(0.4)
	print("[ng03r2] pen2: to=%s boxB=%s a=%s b=%s phase=%s" % [
		pen.global_position, box_b.global_position, r1.get("_pen_a"),
		r1.get("_pen_b"), r1.get("_phase")])
	if r < 3:
		return
	# 6 监护仪：点左侧旋钮
	var mon: Node2D = r1.get_node("PopupMonitor")
	if mon != null and mon.visible:
		var knob: Node2D = r1.get_node("PopupMonitor/Knob")
		await _click(knob.global_position)
	await _settle(0.4)


func _dialog_count() -> int:
	if not is_instance_valid(_entry):
		return 0
	var root: Node = _entry.get_node_or_null("Interacts/Rescue1/Dialogues")
	if root == null:
		return 0
	var n := 0
	for c in root.get_children():
		if c is Node2D and (c as Node2D).visible and (c as Node2D).modulate.a > 0.5:
			n += 1
	return n


func _white() -> float:
	if not is_instance_valid(_entry):
		return 0.0
	var w: ColorRect = _entry.get_node_or_null("WhiteOut") as ColorRect
	return w.modulate.a if w != null else 0.0


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		await _settle(0.1)
		t += 0.1
	return false


func _wait_round(r: int, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if is_instance_valid(_entry):
			var r1: Node = _entry.get_node_or_null("Interacts/Rescue1")
			if r1 != null and int(r1.get("_round")) == r \
					and int(r1.get("_phase")) > 0:
				return true
		await _settle(0.1)
		t += 0.1
	return false


## --mode=reset：第一轮什么都不做，验「失败重置必须等本轮曲子放到素材尾」。
func _check_reset_music(rescue: Node) -> bool:
	var popup: Node2D = rescue.get_node("PopupCart")
	if not await _wait_until(func() -> bool: return popup.visible, 12.0):
		printerr("[ng03reset] FAIL 弹窗没出现")
		return false
	print("[ng03reset] 弹窗出现 round=%s phase=%s unlocked=%s solved=%s"
			% [rescue.get("_round"), rescue.get("_phase"),
			rescue.get("unlocked"), rescue.get("solved")])
	var veil: ColorRect = _entry.get_node_or_null("Veil") as ColorRect
	var total := AudioDirector.music_length()
	if not await _wait_until(func() -> bool: return AudioDirector.music_position() >= 13.6, 20.0):
		printerr("[ng03reset] FAIL 音乐没走到重拍")
		return false
	var db := AudioDirector.music_db()
	var va := veil.modulate.a if veil != null else -1.0
	var phase := int(rescue.get("_phase"))
	print("[ng03reset] 重拍后 music=%.2fs / len=%.2fs db=%.1f veil=%.2f phase=%d"
			% [AudioDirector.music_position(), total, db, va, phase])
	if db < -10.0 or va > 0.1 or phase == 0:
		printerr("[ng03reset] FAIL 重拍处就抢跑进重置")
		return false
	var prev := AudioDirector.music_position()
	var wrapped := false
	for i in range(240):
		await _settle(0.05)
		var pos := AudioDirector.music_position()
		if not wrapped and pos + 1.0 < prev:
			wrapped = true
			var end_db := AudioDirector.music_db()
			var end_veil := veil.modulate.a if veil != null else -1.0
			print("[ng03reset] 曲尾回绕 music=%.3fs db=%.1f veil=%.2f phase=%d"
					% [pos, end_db, end_veil, int(rescue.get("_phase"))])
			if end_db > -50.0 or end_veil > 0.1:
				printerr("[ng03reset] FAIL 曲尾未收干净就进重置")
				return false
		if not wrapped and veil != null and veil.modulate.a > 0.1:
			printerr("[ng03reset] FAIL 曲尾前就黑屏")
			return false
		if not wrapped and int(rescue.get("_phase")) == 0:
			printerr("[ng03reset] FAIL 曲尾前就 reset_rescue")
			return false
		prev = pos
		if wrapped:
			break
	if not wrapped:
		printerr("[ng03reset] FAIL 等不到曲尾回绕")
		return false
	if not await _wait_until(func() -> bool: return veil != null and veil.modulate.a > 0.5, 3.0):
		printerr("[ng03reset] FAIL 曲尾后没进黑屏")
		return false
	print("[ng03reset] PASS 曲尾收干净后才进黑屏重置")
	return true


# ---------------------------------------------------------------- 工具

func _until_unlocked(id: StringName, timeout := 30.0) -> Node:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await _settle(0.1)
		t += 0.1
	return null


func _wait_solved(id: StringName, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("solved")):
			print("[ng03r2] ", id, " solved")
			return
		if GameGlobal.is_interact_done(id, 2):
			print("[ng03r2] ", id, " solved（关卡已收尾，存档已记）")
			return
		await _settle(0.1)
		t += 0.1
	_fail(String(id) + " 没判完成")


func _log(label: String) -> void:
	if not is_instance_valid(_entry):
		print("[ng03r2] %s <关卡已释放>" % label)
		return
	var filter: ColorRect = _entry.get_node_or_null("WhiteFilter") as ColorRect
	var bg2: Sprite2D = _entry.get_node_or_null("Backdrop2") as Sprite2D
	var bg3: Sprite2D = _entry.get_node_or_null("Backdrop3") as Sprite2D
	var soft: Sprite2D = _entry.get_node_or_null("Backdrop3Soft") as Sprite2D
	var r1: Node = _entry.get_node_or_null("Interacts/Rescue1")
	print("[ng03r2] %-9s filter=%.2f bg2=%.2f bg3=%.2f soft=%.2f round=%s phase=%s" % [
		label,
		filter.modulate.a if filter != null else -1.0,
		bg2.modulate.a if bg2 != null else -1.0,
		bg3.modulate.a if bg3 != null else -1.0,
		soft.modulate.a if soft != null else -1.0,
		r1.get("_round") if r1 != null else "?",
		r1.get("_phase") if r1 != null else "?"])
	if r1 != null:
		var syr: Node2D = r1.get_node_or_null("PopupSyringe/Syringe")
		var syr2: Node2D = r1.get_node_or_null("PopupSyringe/Syringe2")
		var syr3: Node2D = r1.get_node_or_null("PopupSyringe/Syringe3")
		var pl: Node2D = r1.get_node_or_null("PopupSyringe/Plunger")
		var ca: Node2D = r1.get_node_or_null("PopupPen/CheckA")
		var cb: Node2D = r1.get_node_or_null("PopupPen/CheckB")
		print("[ng03r2]   syr=%s/%s/%s plunger_vis=%s checkA=%s checkB=%s" % [
			syr.position if syr != null else Vector2(-1, -1),
			syr2.position if syr2 != null else Vector2(-1, -1),
			syr3.position if syr3 != null else Vector2(-1, -1),
			"1" if pl != null and pl.visible else "0",
			"1" if ca != null and ca.visible else "0",
			"1" if cb != null and cb.visible else "0"])


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout
	_fail("关卡没装进来")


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


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[ng03r2] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng03r2] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng03r2] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
