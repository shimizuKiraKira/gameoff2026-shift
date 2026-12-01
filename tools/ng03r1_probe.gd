extends Node
## 二周目第三关「抢救（重建版）」整段探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03r1_probe.tscn -- --tag=cur
##   godot --path . --resolution 1280x720 res://tools/ng03r1_probe.tscn -- --tag=fail
##
## tag=cur  走真实流程完整通关：开场 3 秒 → 警报 → 白滤镜 + 推车 → 药瓶 →
##          注射 → 弹窗齐淡 → 音乐重击处背景切组合2_前 →「妈妈在」→ finish
##   s1_cart      推车弹窗 + 横向箭头
##   s2_bottles   药瓶弹窗（两只未点）
##   s3_bottles   两只都点完（2752/2751 差分叠瓶颈）
##   s4_syringe   注射弹窗 + 左下箭头
##   s5_cleared   三件做完弹窗齐淡
##   s6_mom       背景已切 + 「妈妈在」气泡
##   s7_done      气泡收掉、交互 finish
##
## tag=fail 什么都不做，验证超时回环：重击处没做完 → 黑屏 → 回到报警之前 →
##          静止 3 秒 → 警报 → 抢救重来（弹窗重新出现）
##   f1_black     黑屏（回环中）
##   f2_reset     回到组合1_前 静止画面（滤镜已清）
##   f3_retry     重来后的推车弹窗（警报+白滤镜再次就位）

var _entry: Node = null
var _tag := "cur"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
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
	print("[ng03r1] entry=", _entry.name)

	if _tag == "fail":
		await _run_fail()
	else:
		await _run_success()
	_restore_save_backup()
	print("[ng03r1] DONE")
	get_tree().quit(0)


# ---------------------------------------------------------------- 成功路径

func _run_success() -> void:
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_fail("ng03v2_rescue_1 没解锁")
		return
	# 开场 3 秒 + 警报 1.5 秒 + 弹窗淡入 0.5
	await _settle(5.9)
	await _capture("ng03r1_%s_s1_cart" % _tag)
	_log("s1_cart")

	# 推车：从左下角推到小边框最右边（CART_SPEED=88px/s，按住也至少 1.7 秒才滑到底）
	var cart: Node2D = _entry.get_node("Interacts/Rescue1/PopupCart/Cart")
	var from: Vector2 = cart.global_position
	var to: Vector2 = Vector2(from.x + 380.0, from.y)
	await _drag_hold(from, to, 24)
	await _settle(1.8)   # 松手后车还在以 88px/s 滑完剩下的行程（总需 1.7s）
	await _capture("ng03r1_%s_s2_bottles" % _tag)
	_log("s2_bottles")

	# 药瓶：分别点两只（2749→叠2752、2750→叠2751）
	await _click(Vector2(568, 320))
	await _settle(0.5)
	await _click(Vector2(712, 320))
	await _settle(1.0)
	await _capture("ng03r1_%s_s3_bottles" % _tag)
	_log("s3_bottles")

	# 注射：活塞杆沿自身轴线往右上推（只认轴向投影），拖满行程即完成
	var syr: Node2D = _entry.get_node("Interacts/Rescue1/PopupSyringe/Plunger")
	var home: Vector2 = syr.global_position
	var axis := Vector2(0.7132, -0.7010)
	var perp := Vector2(-axis.y, axis.x)
	# ① 垂直于轴线拖：一步都不许动
	await _drag_hold(home, home + perp * 130.0, 14)
	await _settle(0.4)
	print("[ng03r1] 垂直拖 130px 后位移 = %.2f px（应为 0）"
			% syr.global_position.distance_to(home))
	# ② 沿轴拖 60px 松手：停在原处，不回弹
	await _drag_hold(home, home + axis * 60.0, 14)
	await _settle(0.3)
	var half: Vector2 = syr.global_position
	await _settle(0.9)
	print("[ng03r1] 半程松手 位移=%.2f px，1 秒后漂移=%.2f px（应为 60 / 0）"
			% [half.distance_to(home), syr.global_position.distance_to(half)])
	# ②' 活塞真动了就必须起推注声（真实录音 ng_push，不是那记「嗒」）
	_check_last_sfx(&"ng_push", "推活塞")
	# ③ 接着拖到底完成左针，再把右针也推到底（中间针已删，两根完成才过）
	await _drag_hold(syr.global_position, syr.global_position + axis * 240.0, 26)
	await _settle(0.3)
	var syr3: Node2D = _entry.get_node("Interacts/Rescue1/PopupSyringe/Plunger3")
	await _drag_hold(syr3.global_position, syr3.global_position + axis * 240.0, 26)
	await _settle(0.9)
	await _capture("ng03r1_%s_s5_cleared" % _tag)
	_log("s5_cleared")

	# 前两轮现在做完就收：模糊真正起来时音乐应远早于重拍 13.14s（不再等曲子）
	var t0 := Time.get_ticks_msec()
	var blur_at := -1.0
	while Time.get_ticks_msec() - t0 < 12000:
		if _blur_strength() > 0.04:
			blur_at = AudioDirector.music_position()
			break
		await get_tree().process_frame
	var early := blur_at >= 0.0 and blur_at < 13.14 - 0.5
	print("[ng03r1] 模糊起 → 音乐位置 = %.3fs（应早于 13.140s 重拍）%s"
			% [blur_at, "PASS" if early else "FAIL"])
	await _capture("ng03r1_%s_s55_blur" % _tag)
	_log("s55_blur")
	await _settle(4.65)
	await _capture("ng03r1_%s_s6_mom" % _tag)
	_log("s6_mom")
	await _settle(4.6)
	await _capture("ng03r1_%s_s7_done" % _tag)
	_log("s7_done")
	await _wait_solved(&"ng03v2_rescue_1", 20.0)


## 整屏模糊的强度（0 = 不糊）；模糊层还没显示时返回 0
func _blur_strength() -> float:
	if not is_instance_valid(_entry):
		return 0.0
	var bl := _entry.get_node_or_null("Blur") as CanvasLayer
	if bl == null or not bl.visible:
		return 0.0
	var r := bl.get_node_or_null("Rect") as ColorRect
	if r == null or not (r.material is ShaderMaterial):
		return 0.0
	return float((r.material as ShaderMaterial).get_shader_parameter(&"strength"))


# ---------------------------------------------------------------- 失败回环

func _run_fail() -> void:
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_fail("ng03v2_rescue_1 没解锁")
		return
	# 什么都不做：警报 1.5s + 重击 13.13s + 黑屏压进 0.5s（解锁已等过开场 3s）
	await _settle(15.0)
	await _capture("ng03r1_%s_f1_black" % _tag)
	_log("f1_black")
	await _settle(1.6)
	await _capture("ng03r1_%s_f2_reset" % _tag)
	_log("f2_reset")
	# 静止 3 秒 → 警报 1.5 秒 → 弹窗再弹出
	await _settle(5.9)
	await _capture("ng03r1_%s_f3_retry" % _tag)
	_log("f3_retry")
	var cart: Node2D = _entry.get_node("Interacts/Rescue1/PopupCart/Cart")
	if cart == null:
		_fail("重开后找不到车")
		return
	print("[ng03r1] retry cart at ", cart.global_position,
			" visible=", cart.get_parent().visible)
	# 重来这一轮音乐必须是从 0 重放的：位置该是个小数字，
	# 若还是继承上一轮（>13s）说明 replay_music 没生效
	print("[ng03r1] 重来轮的音乐位置 = %.2fs（应远小于 13.14s）"
			% AudioDirector.music_position())


# ---------------------------------------------------------------- 等待工具

## 校验「刚刚响的那一记」是哪个音效：SFX 池是环形发牌，
## 最后发出去的那只 player 上挂的就是最近一次 play_sfx 的 stream。
func _check_last_sfx(want: StringName, label: String) -> void:
	var pool: Array = AudioDirector.get("_pool")
	var bank: Dictionary = AudioDirector.get("_bank")
	if pool.is_empty() or not bank.has(want):
		_fail("%s：音效池或 %s 没注册" % [label, want])
		return
	var i := (int(AudioDirector.get("_pool_idx")) - 1 + pool.size()) % pool.size()
	var p: AudioStreamPlayer = pool[i]
	var got: String = ""
	if p != null and p.stream != null:
		got = String(p.stream.resource_path).get_file()
	if p != null and p.stream == bank[want]:
		print("[ng03r1] %s → %s 起来 PASS（%s）" % [label, want, got])
	else:
		_fail("%s 之后最后响的是 %s，应为 %s" % [label, got, want])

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
			print("[ng03r1] ", id, " solved")
			return
		# 关卡整段结束会被卸载：以存档标记为准
		if GameGlobal.is_interact_done(id, 2):
			print("[ng03r1] ", id, " solved（关卡已收尾，存档已记）")
			return
		await _settle(0.1)
		t += 0.1
	_fail(String(id) + " 没判完成")


func _log(label: String) -> void:
	if not is_instance_valid(_entry):
		print("[ng03r1] %s <关卡已释放>" % label)
		return
	var filter: ColorRect = _entry.get_node_or_null("WhiteFilter") as ColorRect
	var veil: ColorRect = _entry.get_node_or_null("Veil") as ColorRect
	var bubble: Node2D = _entry.get_node_or_null("BubbleMom") as Node2D
	var bg2: Sprite2D = _entry.get_node_or_null("Backdrop2") as Sprite2D
	print("[ng03r1] %-10s filter=%.2f veil=%.2f bg2=%.2f bubble=%s" % [
		label,
		filter.modulate.a if filter != null else -1.0,
		veil.modulate.a if veil != null else -1.0,
		bg2.modulate.a if bg2 != null else -1.0,
		"1" if bubble != null and bubble.visible else "0"])
	_dbg(label)


func _dbg(label: String) -> void:
	if not is_instance_valid(_entry):
		print("[ng03r1]   dbg %s <关卡已释放>" % label)
		return
	var r := _entry.get_node_or_null("Interacts/Rescue1")
	if r == null:
		return
	var cart: Node2D = r.get_node_or_null("PopupCart/Cart")
	var syr: Node2D = r.get_node_or_null("PopupSyringe/Syringe")
	var ca: Sprite2D = r.get_node_or_null("PopupBottles/CapA")
	var cb: Sprite2D = r.get_node_or_null("PopupBottles/CapB")
	print("[ng03r1]   dbg %s cart=%s p1=%s p2=%s p3=%s capA=%s capB=%s syr=%s phase=%s" % [
		label,
		cart.position if cart != null else Vector2(-1, -1),
		"1" if r.get_node("PopupCart").visible else "0",
		"1" if r.get_node("PopupBottles").visible else "0",
		"1" if r.get_node("PopupSyringe").visible else "0",
		"1" if ca != null and ca.visible else "0",
		"1" if cb != null and cb.visible else "0",
		syr.position if syr != null else Vector2(-1, -1),
		r.get("phase")])


# ---------------------------------------------------------------- 流程工具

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


## 按住不放的一整段拖拽（中途不松手 —— 松手会弹回）
func _drag_hold(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	# 到位后交互会在 _on_process 就地判完成；再松一次手收尾
	_release(to)
	await get_tree().process_frame


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[ng03r1] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng03r1] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng03r1] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
