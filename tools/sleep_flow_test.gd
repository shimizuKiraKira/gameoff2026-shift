extends Node
## 无渲染的逻辑自检：按 3.1→3.8 走一遍，把每一步的完成情况打印出来。
## 用法：godot --headless --path . tools/sleep_flow_test.tscn

func _ready() -> void:
	await get_tree().process_frame
	# 工具跑的是 user://sweet_dream_dev.json（见 GameGlobal._is_dev_run），
	# 每回都从「一周目、什么都没做」起步：上一趟跑完会把 next_run 翻到 2，
	# 而 memory_08 是第一周目的关，留在 2 上会直接「关卡键无效」。
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	# 3.1 不再是「等 11.6 秒」，而是**等玩家点灯**：灯亮到 LAMP_DIM 之后景会
	# release_intro_now()，这一件才轮到自己。点一下，等两句念完 + 黑场化开
	# （settle 9.6），毛巾才解锁。
	await _wait_live(&"mem08b_light")
	print("step0 unlock: ", _live_ids())
	await _click(Vector2(238, 186))
	await _wait(9.8)
	print("after light: ", _live_ids())

	var hov := get_viewport().gui_get_hovered_control()
	_move(Vector2(944, 206))
	await get_tree().process_frame
	await get_tree().process_frame
	print("hover=", get_viewport().gui_get_hovered_control())
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null:
			for c in b.get_children():
				if c is Sprite2D:
					print("  ", b.name, " sprite vis=", c.visible, " nodevis=", b.visible,
							" a=", b.modulate.a, " pos=", c.position,
							" size=", c.texture.get_size() if c.texture else "none")
	await _drag(Vector2(944, 206), Vector2(322, 246))
	await _wait(1.2)
	print("after towel: ", _live_ids())

	# 3.3 → 3.4：右下角那只气泡化尽的**同一帧**药这件就该解锁、高亮就该是满的。
	# 不再按死 10.4 秒去熬 settle —— 那正是「卡一下才能点」的老毛病。
	var handoff_med := await _check_handoff()
	print("step1 unlock: ", _live_ids())

	# 开瓶改成「点一下瓶盖 → 红瓶盖原地淡化消失 → 药片自己弹出」：
	# 盖子淡化 0.5s + 药片弹出 ≈1.1s，等 2.6s 药片肯定已落在柜面上。
	# 这一点紧跟着解锁，顺带验证「解锁当帧就可点」。
	await _click(Vector2(806, 222))
	await _wait(0.12)
	print("[handoff] 首击即开盖 = ",
			handoff_med.get("_opened") if handoff_med != null else "n/a")
	await _wait(2.5)
	# 先故意把药片丢在空白处：松手后它应该滑回**柜面落点** PILL_LAND (909,306)，
	# 不是爬回瓶口（对齐 3.7 后整组拆件平移 (+19,-51)，落点跟着柜面走）
	await _drag(Vector2(909, 306), Vector2(760, 620))
	await _wait(1.0)
	var med := _beat(&"mem08b_medicine")
	var pill: Sprite2D = med.get("_pill") if med != null else null
	if pill != null:
		print("bad drop -> pill at ", pill.position)
	await _drag(Vector2(909, 306), Vector2(266, 342))
	await _wait(1.2)
	print("after medicine: ", _live_ids())
	await _wait(6.0)
	print("step2 unlock: ", _live_ids())

	# 三张字块沿左格下沿排一行（sleep_beat.gd 的 homes）
	for p in [Vector2(150, 648), Vector2(302, 648), Vector2(452, 648)]:
		await _click(p)
		await _wait(0.6)
	await _wait(2.4)
	print("after words: ", _live_ids())
	await _wait(5.0)
	print("step3 unlock: ", _live_ids())

	for i in 4:
		# 发条热区 WIND_RING_RECT (1159.5,195.8,58.3,80.2)：点环中心，(1170,300) 已偏出
		await _click(Vector2(1188, 236))
		await _wait(0.5)
	await _wait(1.4)
	print("after wind: ", _live_ids())
	await _wait(5.0)
	print("step4 unlock: ", _live_ids())

	# 拉绳是夜景自带那根的逐像素副本，摆在 SWITCH_POS (774,226)、scale 1；
	# 3.7 只认**向下拉**（PULL_TRAVEL 46px）。点一下、只蹭 8px 都不许换状态：
	# 这两下之后 mem08b_lamp 必须还挂在 live 列表里、完成标记必须是 false。
	await _click(Vector2(774, 226))
	await _wait(0.35)
	print("lamp after tap: done=", GameGlobal.is_interact_done(&"mem08b_lamp"),
			" ", _live_ids())
	await _drag(Vector2(774, 226), Vector2(774, 232))
	await _wait(0.35)
	print("lamp after light touch: done=", GameGlobal.is_interact_done(&"mem08b_lamp"),
			" ", _live_ids())
	await _drag(Vector2(774, 226), Vector2(774, 288))
	await _wait(1.2)
	print("after lamp pull: done=", GameGlobal.is_interact_done(&"mem08b_lamp"),
			" ", _live_ids())
	await _wait(3.6)
	print("step5 unlock: ", _live_ids())

	# 3.8「睡吧」的落点（见 sleep_beat.gd 的 SLEEP_POS）：比原来压低一截、带一点倾角
	await _drag(Vector2(800, 380), Vector2(650, 570))
	await _wait(4.0)
	print("after sleep: ", _live_ids())
	print("ALL DONE: ", _all_done())
	# 等一下再退出：最后一拍的补间还在跑，立刻 quit 会让 Godot 在退出报告里
	# 列出几个「还在用的对象」（tween 攥着节点），看着像泄漏，其实只是收尾没走完。
	await get_tree().create_timer(0.6, false).timeout
	get_tree().quit()


## 3.3 → 3.4 衔接回归：等右下角那只气泡自己化尽，量出「气泡消失 → 药这件解锁」
## 隔了几毫秒，并检查解锁那一帧交互/高亮的透明度是不是已经写满（不留淡入）。
## 返回解锁的那件交互，调用方紧接着点瓶盖，验证「当帧可点」。
func _check_handoff() -> SleepBeat:
	var bubble := get_tree().root.find_child("Bubble33", true, false) as SleepBubble
	var med := _beat(&"mem08b_medicine")
	var seen_open := false
	var t_bubble := -1
	var t_unlock := -1
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 12000:
		if bubble != null and bubble.is_open():
			seen_open = true
		elif seen_open and t_bubble < 0:
			t_bubble = Time.get_ticks_msec()
		if med != null and med.is_live():
			t_unlock = Time.get_ticks_msec()
			break
		await get_tree().process_frame
	var gap := t_unlock - t_bubble if t_bubble > 0 and t_unlock > 0 else -1
	var hl = LevelDirector.get("_highlight")
	var hint_a := float(hl.get("_alpha")) if hl != null else -1.0
	var med_a := float(med.modulate.a) if med != null else -1.0
	print("[handoff] 气泡消失 -> 解锁 = %d ms; med.alpha=%.2f; hint.alpha=%.2f"
			% [gap, med_a, hint_a])
	if gap >= 0 and gap <= 100 and med_a > 0.99 and hint_a > 0.99:
		print("[handoff] OK  同帧解锁 / 无淡入 / 高亮已满")
	else:
		print("[handoff] FAIL 仍有可感知的等待或淡入")
	return med


func _beat(id: StringName) -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == id:
			return b
	return null


func _all_done() -> bool:
	for id in [&"mem08b_light", &"mem08b_towel", &"mem08b_medicine", &"mem08b_words",
			&"mem08b_wind", &"mem08b_lamp", &"mem08b_sleep"]:
		if not GameGlobal.is_interact_done(id):
			print("  missing: ", id)
			return false
	return true


## 等某一件交互真的轮到自己。3.1 的灯要等景把灯亮起来（release_intro_now），
## 按死秒数会踩在解锁的边上下不来。
func _wait_live(id: StringName, timeout: float = 12.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("flow: 等不到 ", id, " 解锁")


func _live_ids() -> Array:
	var out := []
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.is_live():
			out.append(String(b.data.interact_id))
	return out


## 注入输入统一走 push_input(…, true)：坐标按视口本地坐标直送，不做窗口→视口的拉伸换算。
## 之前用 Input.parse_input_event，headless 下 final_transform 会把 (944,206) 放大成
## (18880,3840)，所有 _hit_test 都落空 —— 看上去像「点了没反应」，其实点到了画外。
func _send(e: InputEvent) -> void:
	get_viewport().push_input(e, true)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	_send(e)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = 0
	e.pressed = false
	e.position = p
	e.global_position = p
	_send(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = Vector2(2, 2)
	_send(e)


func _click(p: Vector2) -> void:
	_move(p)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, 13):
		_move(from.lerp(to, float(i) / 12.0))
		await get_tree().create_timer(0.04, false).timeout
	_release(to)
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
