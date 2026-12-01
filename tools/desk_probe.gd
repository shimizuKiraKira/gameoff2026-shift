extends Node
## 书桌做风筝关卡探针（开发用）：跑一遍完整流程，逐拍断言 / 截图。
##
##   godot --headless --path . res://tools/desk_probe.tscn
##   godot --path . --resolution 1280x720 res://tools/desk_probe.tscn -- --shots --lang=zh
##
## 断言顺序就是玩家的顺序：
##   进关 → 底部对话框先出第 1 句糖糖内心 OS（此时拖不动）
##   → 点掉台词、气泡消失 → 拖第 1 件材料进中央 canvas 制作区 → 出现成品
##   → 第 2 句 OS → 点掉 → 拖第 2 件 …… 共 5 步
##   → 收尾台词 → 切到下一关
## 任何一步卡住都会 timeout 退出，不会静默挂死。

const OUT := "res://docs/shots/"
const TIMEOUT := 12.0

var _shots: bool = false
var _fail: int = 0


func _ready() -> void:
	_shots = _has("--shots")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			Settings.set_language(a.substr(7))
	await LevelDirector.ensure_ready()
	var panel := LevelDirector.get("_panel") as SpeechPanel
	if panel == null:
		_fail_and_quit("底部对话框 SpeechPanel 没装好")
		return
	await _panel_interrupt_check(panel)
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	LevelDirector.start_game(&"memory_06")
	await _wait_key(&"memory_06")
	await _wait(1.4)
	print("[desk] 交互表 = ", (LevelDirector.get("_interacts") as Dictionary).keys())

	var craft := _craft()
	if craft == null:
		_fail_and_quit("拿不到 mem06_craft 交互")
		return
	var items: Array = craft.get("_items")
	var queue: Array = craft.get("_queue")
	var st: Vector2 = craft.get("station")
	var drop: Vector2 = craft.to_global(st)
	print("[desk] 落点 = ", drop, "  制作步数 = ", queue.size())
	_expect(queue.size() == 5, "制作序列不是 5 步")
	_expect(bool(craft.get("gated_steps")), "分步台词门控没打开")
	_expect(bool(panel.get("compact")), "底部气泡没用草图的紧凑版式")
	# 2026-11-06 正式美术替换：绿框 / canvas 制作区 / dialogueBox / 材料等比
	_expect(bool(panel.get("art_box")), "书桌关没启用 dialogueBox 贴图底框")
	var frame: Node = LevelDirector.get("_frame")
	_expect(frame != null and int(frame.get("_style")) == 4, "书桌关没切到绿色手绘框")
	var mat := craft.get_node_or_null("CanvasMat") as Sprite2D
	_expect(mat != null and mat.texture != null, "中央制作区 canvas 贴图没挂上")
	_expect(not bool(craft.get("draw_station_box")), "红虚线框还在和 canvas 叠着")
	for it in items:
		var s: Vector2 = (it as Sprite2D).scale
		_expect(absf(s.x - s.y) < 0.0005, "材料被非等比拉伸：" + (it as Node).name)
	# canvas.PNG 的内容区（alpha>0）是 (32,44)-(548,362)，四边有透明留白。
	# 2026-11-06 第二次调版：板子下移、对话框放大，两者**允许重叠**（参考图里
	# 对话框就压在切割垫下半上）。这里只守两条底线：
	#   ① 垫子顶部要露出来 —— 框顶不能高过垫子顶，否则整块板子被吃掉
	#   ② 对话框下沿不能越出绿框内缘 (y=674)
	var m := mat as Sprite2D
	var mat_top: float = m.global_position.y + (44.0 - m.texture.get_height() * 0.5) * m.scale.y
	var box: Rect2 = SpeechPanel.ART_BOX
	_expect(box.position.y > mat_top + 40.0, "字幕框顶得太高，把 canvas 制作区压住了")
	_expect(box.end.y <= 674.0, "字幕框下沿越出绿框内缘")
	_expect(absf(box.size.x / box.size.y - 777.0 / 254.0) < 0.01, "dialogueBox 被非等比拉伸")

	# ① 进关第一句 OS：气泡在、门控锁着、hit_test 一律拒绝
	if not await _wait_until(func() -> bool: return bool(craft.get("_gated")), TIMEOUT):
		_fail_and_quit("进关没有先播糖糖的内心 OS")
		return
	await _wait(0.45)
	_expect(bool(panel.call("is_showing")), "第一句 OS 没出现在底部对话框")
	var local_item: Vector2 = craft.to_local((items[0] as Sprite2D).global_position)
	_expect(not bool(craft.call("_hit_test", local_item)), "台词还没收掉就能拿起材料")
	await _shot("desk_01_os")

	# ①b 清单 2.1：交互开始前的父子开场；按 data.intro_lines 实际条数点完
	#（2026-12-01：数据里已扩到 8 句，探针以前写死 4 次会卡在「父子四句没播完」）
	var intro_data: InteractData = craft.get("data") as InteractData
	var intro_count: int = intro_data.intro_lines.size() if intro_data != null else 4
	for i in range(intro_count):
		await _wait(0.35)
		# 2026-12-01：父子共用同一只白框，靠字色分人 —— 糖糖原墨色、爸爸深棕
		if i == 1:
			_expect(not bool(panel.get("_brown_speaker")), "糖糖的开场台词不该走深棕字")
		elif i == 3:
			_expect(bool(panel.get("_brown_speaker")), "爸爸的开场台词没有走深棕字")
			await _shot("desk_01b_papa")
		panel.call("reveal_all")   # 第一下只补全，第二下才推进；这里替玩家补全
		await _wait(0.26)          # DialogueGate 有 220ms 点击冷却
		_click(Vector2(640, 300))
		await _wait(0.3)
	if not await _wait_until(func() -> bool: return bool(craft.get("_intro_finished")), TIMEOUT):
		_fail_and_quit("2.1 父子四句没有播完")
		return
	# 2026-12-01：第一步那句「今天学校教我们做风筝……」已删，
	# mem06_craft.tres 的 step_lines[0] = null，_run_os(0) 直接放行 ——
	# 父子四句播完之后不再有 OS，材料立刻可拖。
	await _wait(0.45)
	_expect(not bool(craft.get("_gated")), "第一步 OS 已删，门控却还锁着")
	_expect(not bool(panel.call("is_showing")), "第一步 OS 已删，底部对话框却还有字")
	var wrong := _wrong_index(craft)
	print("[desk] 拖错 i=", wrong, " step=", craft.get("_step"),
			" pos=", (items[wrong] as Sprite2D).global_position if wrong >= 0 else "n/a")
	if wrong >= 0:
		await _drag((items[wrong] as Sprite2D).global_position, drop)
		await _wait(0.42)
		_expect(bool(panel.call("is_showing")), "拖错材料的安抚台词没画出来")
		_expect(panel.modulate.a > 0.95,
				"拖错材料的台词停在半透明（alpha=%.2f）" % panel.modulate.a)
		await _shot("desk_02b_miss")
		_click(Vector2(640, 300))
		await _wait(0.55)
		_expect(not bool(panel.call("is_showing")), "安抚台词点不掉")
	_expect(int(craft.get("_step")) == 0,
			"拖错材料把制作进度推进了（step=%d）" % int(craft.get("_step")))
	await _shot("desk_02_ready")

	# ③ 五步：每步之前一句 OS，材料必须拖进框心才算数
	for k in range(queue.size()):
		if k > 0:
			if not await _wait_until(func() -> bool: return bool(craft.get("_gated")), TIMEOUT):
				_fail_and_quit("第 %d 步之后没有播下一句 OS" % (k + 1))
				return
			await _wait(0.32)
			_expect(bool(panel.call("is_showing")), "第 %d 句 OS 没画出来" % (k + 1))
			if k == 1:
				await _shot("desk_04_os2")
			await _dismiss(craft, panel, "第 %d 句" % (k + 1))
		var sprite := items[int(queue[k])] as Sprite2D
		print("[desk] 第 ", k + 1, " 步 ", sprite.global_position, " → ", drop)
		await _drag(sprite.global_position, drop)
		if not await _wait_until(func() -> bool:
				return int(craft.get("_step")) == k + 1, 6.0):
			_fail_and_quit("第 %d 步拖进红框后没有推进" % (k + 1))
			return
		await _wait(0.75)
		_expect((craft.get("_made") as Array).size() >= 1, "第 %d 步没出现成品" % (k + 1))
		if k == 0:
			await _shot("desk_03_frame")
		elif k == 2:
			await _shot("desk_05_painted")
		elif k == 4:
			await _shot("desk_06_kite")

	# ④ 收尾：成品留在框心，点掉完成台词与关卡收尾台词后切关
	_expect(int(craft.get("_step")) == queue.size(), "五步没走完")
	await _shot("desk_07_end")
	for i in range(12):
		if _key() != &"memory_06":
			break
		_click(Vector2(640, 300))
		await _wait(0.62)
	if _key() == &"memory_06":
		_fail_and_quit("台词都点完了，这一关还没结束")
		return
	print("[desk] OK  fail=", _fail, "  next=", _key())
	get_tree().quit(0 if _fail == 0 else 1)


## 回归（2026-11-08）：底部对话框「淡出没走完，下一句就来了」。
## 旧版 say() 只在 alpha<0.02 时新建淡入补间，上一句 dismiss() 的 0.42 秒淡出
## 会继续把 alpha 拖到 0 —— 新句写进去了却只有一成不透明度（玩家报的「看不清词」）。
func _panel_interrupt_check(panel: SpeechPanel) -> void:
	panel.say("探针 A", "", 0.24)
	await _wait(0.3)
	panel.dismiss()
	await _wait(0.05)
	panel.say("探针 B", "", 0.24)
	await _wait(0.7)
	_expect(panel.modulate.a > 0.95, "换句没顶掉淡出补间：对话框停在半透明（alpha=%.2f）"
			% panel.modulate.a)
	_expect(panel.is_showing(), "换句后底部对话框不可见")
	_expect(panel.text_label != null and panel.text_label.text.contains("B"),
			"换句后文字没换成新的一句")
	panel.clear_now()
	await _wait(0.1)


## 点一下收掉当前这句，等气泡真的淡干净再放行
func _dismiss(craft: Node, panel: Control, tag: String, shot: String = "") -> void:
	_click(Vector2(640, 300))
	if not await _wait_until(func() -> bool: return not bool(craft.get("_gated")), 6.0):
		_fail_and_quit(tag + " OS 点不掉")
		return
	await _wait(0.52)
	_expect(not bool(panel.call("is_showing")), tag + " 收掉后对话框没消失")
	if not shot.is_empty():
		await _shot(shot)


func _craft() -> Node:
	var map: Dictionary = LevelDirector.get("_interacts")
	return map.get(&"mem06_craft")


## 随便挑一件「不是这一步正解」的原料（用来制造一次拖错）
func _wrong_index(craft: Node) -> int:
	var queue: Array = craft.get("_queue")
	var items: Array = craft.get("_items")
	var step: int = craft.get("_step")
	if step >= queue.size():
		return -1
	var need := int(queue[step])
	for i in range(items.size()):
		if i != need and i < queue.size():
			return i
	return -1


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = from
	down.global_position = from
	down.pressed = true
	get_viewport().push_input(down, true)
	for i in range(1, 9):
		_move(from.lerp(to, float(i) / 8.0))
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = to
	up.global_position = to
	up.pressed = false
	get_viewport().push_input(up, true)


func _move(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)


func _click(pos: Vector2) -> void:
	_move(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.position = pos
	down.global_position = pos
	down.pressed = true
	get_viewport().push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = pos
	up.global_position = pos
	up.pressed = false
	get_viewport().push_input(up, true)


# ---------------------------------------------------------------- 工具

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _wait_until(check: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < timeout * 1000.0:
		if bool(check.call()):
			return true
		await get_tree().process_frame
	return false


func _wait_key(key: StringName, timeout: float = 40.0) -> void:
	await _wait_until(func() -> bool: return _key() == key, timeout)


func _key() -> StringName:
	var d: Variant = LevelDirector.get("_current_data")
	if d == null:
		return &""
	return (d as LevelData).level_key


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(OUT + shot_name + ".png")
	print("[desk] shot ", shot_name, " -> ", err)


func _expect(ok: bool, msg: String) -> void:
	if ok:
		return
	_fail += 1
	printerr("[desk] FAIL: " + msg)


func _fail_and_quit(msg: String) -> void:
	printerr("[desk] FAIL: " + msg)
	get_tree().quit(1)


func _has(arg: String) -> bool:
	return OS.get_cmdline_user_args().has(arg)
