extends Node
## 二周目 R2.8 续「护士站缴费」探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng02c_nurse_probe.tscn -- --tag=cur
##
## 按参考图的四个状态 + 中间几拍共拍九张：
##   n1_page    空镜：护士站底图 + 黑框
##   n2_why     「为什么……」整句一起浮在屏幕随机位置（不再拆单字）
##   n3_dad     爸爸其余六句也走脑内浮字，多句此起彼伏，全程无对话框
##   n4_wallet  钱包淡入（轻浮动）
##   n5_card    点过钱包、银行卡已经抽出来
##   n6_drag    按住卡拖到窗口上方（目标虚线圆亮着）
##   n7_after   松手吸附、卡与钱包一起淡掉之后
##   n8_line    护士那句（停住等点）
##   n9_receipt 回执纸升到位
## 另：--glyphcheck 等第一句整句露面再冻住，验「一起出现 + 字号减半 + 无气泡」；
##     --bubblecheck 手动摆最长一句的中/英折行排版（爸爸气泡已下线）；
##     --thoughtcheck 统计七句是否都走浮字、气泡是否全程 idle；
##     --overlap 逐帧采样所有在场浮字矩形，断言任意两块永不相交，
##               并打印七句落位验证种子撒得够开；
##     --lang=en 让整条流程走英文。
##     --motion 逐帧采样飘字位置，断言上浮平滑（无白噪声跳变）。
##
## 点击与拖动都用合成事件直接喂 Stage._unhandled_input，走的是真实判定分支。

const LEVEL_KEY := &"ng_02c_nurse"

var _entry: Node = null
var _tag := "cur"
## --bubblecheck：冻时间轴，只摆爸爸气泡的长句，验换皮肤后文字垂直位置
var _bubblecheck := false
## --glyphcheck：等第一句整句露面后冻住，验只出现一块、是完整句子、无气泡
var _glyphcheck := false
## --thoughtcheck：整段爸爸台词七句都走浮字、对话框一次都不出现
var _thoughtcheck := false
## --overlap：逐帧采样所有在场浮字矩形，验任意两块永不相交
var _overlapcheck := false
## --motion：逐帧采样飘字 position，验相邻帧位移连续（旧版白噪声抖会跳变）
var _motioncheck := false
## --lang=en：整条流程用英文
var _lang := "zh"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--bubblecheck":
			_bubblecheck = true
		elif a == "--glyphcheck":
			_glyphcheck = true
		elif a == "--thoughtcheck":
			_thoughtcheck = true
		elif a == "--overlap":
			_overlapcheck = true
		elif a == "--motion":
			_motioncheck = true
		elif a.begins_with("--lang="):
			_lang = a.substr(7)

	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()
	Loc.set_language(_lang)

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()
	print("[nurse] entry=", _entry.name)
	# 刷卡提示音：素材缺失时 play_sfx 会静默吞掉（_bank 里没这条就直接 return），
	# 于是「刷了卡但没声」不会有任何报错 —— 探针这一层先把它喊出来。
	if AudioDirector._bank.has(&"ng_card"):
		print("[nurse] sfx ng_card OK ",
				AudioDirector._bank[&"ng_card"].get_length(), "s")
	else:
		printerr("[nurse] FAIL: sfx_ng_card 没进库"
				+ "（assets/audio/sfx_ng_card.wav 缺失或没 import）")
	_report_geometry()

	# --bubblecheck：爸爸气泡已下线，这里改验「最长一句脑内浮字」的中/英折行排版。
	# 冻时间轴让自然流程停住，再手动摆一句、把 alpha 提到全亮后截图。
	if _bubblecheck:
		await _settle(2.0)
		Engine.time_scale = 0.0
		var floats := _entry.get_node_or_null("Overlay/FloatRoot")
		for pair in [["n3b_thought_long_zh", "爸爸挣钱你还没花到呢……"],
				["n3c_thought_long_en",
				"Daddy earned all that money... and you never even got to spend it..."]]:
			for c in floats.get_children():
				c.visible = false
			_entry.call("_spawn_thought", String(pair[1]))
			# 冻帧下补间仍会每帧把 alpha 写回 0，先 kill 掉再手动提亮，
			# 否则第一张会拍到「字被补间抹掉」的空画面。
			for tw in get_tree().get_processed_tweens():
				tw.kill()
			var mains: Array = []
			var halos: Array = []
			for c in floats.get_children():
				if c is Label and c.visible:
					if (c as Label).has_meta("glyph_halo"):
						halos.append(c)
					else:
						mains.append(c)
			var lab := mains.back() as Label
			lab.modulate.a = 1.0
			for h in halos:
				(h as Label).modulate.a = 0.22
			# 新建的 Control 要多走一帧才进绘制队列，否则第一张会拍到空画面
			await get_tree().process_frame
			print("[nurse] %s font=%d size=%s pos=%s scale=%s" % [pair[0],
					lab.get_theme_font_size("font_size"), lab.size,
					lab.position, lab.scale])
			await _capture(String(pair[0]))
		Engine.time_scale = 1.0
		_restore_save_backup()
		get_tree().quit(0)
		return

	# --thoughtcheck：整段爸爸台词里，七句都该走脑内浮字、对话框一次都不出现。
	# 采样到钱包淡入为止（钱包进场就说明七句全放完了）。
	if _thoughtcheck:
		var floats := _entry.get_node_or_null("Overlay/FloatRoot")
		var bubble := _entry.get_node_or_null("Overlay/Bubble")
		var seen := {}
		var bubble_ever_shown := false
		var t := 0.0
		while t < 40.0:
			await _settle(0.08)
			t += 0.08
			if floats != null:
				for c in floats.get_children():
					if c is Label and not (c as Label).has_meta("glyph_halo"):
						seen[(c as Label).text] = true
			if bubble != null and not bool(bubble.call("is_idle")):
				bubble_ever_shown = true
			if bool(_entry.get_node("Page/Props/Wallet").get("visible")):
				break
		var ok := seen.size() == 7 and not bubble_ever_shown
		print("[nurse] thoughtcheck lang=%s lines=%d bubble_shown=%s -> %s" % [
				_lang, seen.size(), bubble_ever_shown, "PASS" if ok else "FAIL"])
		for k in seen.keys():
			print("[nurse]   thought: ", k)
		_restore_save_backup()
		get_tree().quit(0 if ok else 1)
		return

	# --overlap：逐帧采样所有在场浮字的「显示矩形」，断言任意两块永不相交。
	# 尺寸读节点上的 thought_disp（折行后的真实字块），不能用 Label.size ——
	# 那是 600×3 的超采样画布宽，会把右侧空白也算进矩形，误报一堆重叠。
	if _overlapcheck:
		var floats := _entry.get_node_or_null("Overlay/FloatRoot")
		var max_overlap := 0.0
		var overlap_frames := 0
		var peak := 0
		var first_pos := {}
		var t := 0.0
		while t < 40.0:
			await _settle(0.05)
			t += 0.05
			var boxes: Array[Rect2] = []
			for c in floats.get_children():
				if c is Label and c.visible and not (c as Label).has_meta("glyph_halo") \
						and (c as Label).has_meta("thought_disp") \
						and (c as Label).modulate.a > 0.02:
					var lb := c as Label
					var d: Vector2 = lb.get_meta("thought_disp")
					boxes.append(Rect2(lb.position, d))
					if not first_pos.has(lb.text):
						first_pos[lb.text] = lb.get_meta("thought_start")
			peak = maxi(peak, boxes.size())
			for i in range(boxes.size()):
				for j in range(i + 1, boxes.size()):
					if boxes[i].intersects(boxes[j]):
						var inter := boxes[i].intersection(boxes[j])
						max_overlap = maxf(max_overlap, inter.get_area())
						overlap_frames += 1
			if bool(_entry.get_node("Page/Props/Wallet").get("visible")):
				break
		var ok := overlap_frames == 0 and max_overlap <= 0.01
		print("[nurse] overlap lang=%s peak=%d frames=%d max_area=%.1f seeds=%d -> %s" % [
				_lang, peak, overlap_frames, max_overlap, first_pos.size(),
				"PASS" if ok else "FAIL"])
		for k in first_pos.keys():
			print("[nurse]   seed at %s : %s" % [first_pos[k], k])
		_restore_save_backup()
		get_tree().quit(0 if ok else 1)
		return

	# --motion：逐帧采样飘字 position，证明上浮是连续函数而非白噪声抖。
	# 判据：单帧位移不出现大跳变（旧版 randf 抖可达 10px+/帧），
	# 且 dx 方向不会频繁反转（白噪声约半数帧反向，连续正弦只有几次）。
	if _motioncheck:
		var floats := _entry.get_node_or_null("Overlay/FloatRoot")
		var wait := 0.0
		var lab: Label = null
		while wait < 20.0 and lab == null:
			await _settle(0.1)
			wait += 0.1
			if floats != null:
				# 柔晕层带 glyph_halo meta，只追主字
				for c in floats.get_children():
					if c is Label and not (c as Label).has_meta("glyph_halo"):
						lab = c
						break
		if lab == null:
			printerr("[nurse] motion FAIL：飘字没出现")
			get_tree().quit(1)
			return
		var prev := lab.position
		var max_step := 0.0
		var reversals := 0
		var last_dx := 0.0
		var frames := 0
		for i in range(220):
			await get_tree().process_frame
			if not is_instance_valid(lab):
				break
			var p: Vector2 = lab.position
			var d := p - prev
			max_step = maxf(max_step, d.length())
			if absf(d.x) > 0.05 and absf(last_dx) > 0.05 and signf(d.x) != signf(last_dx):
				reversals += 1
			last_dx = d.x
			prev = p
			frames += 1
		var smooth := max_step < 6.0 and reversals < 15
		print("[nurse] motion frames=%d max_step=%.2fpx dx_reversals=%d -> %s" % [
				frames, max_step, reversals, "SMOOTH" if smooth else "JUMPY(FAIL)"])
		_restore_save_backup()
		get_tree().quit(0 if smooth else 1)
		return

	# --glyphcheck：第一句「为什么……」整句一起露面后冻住，
	# 验「只有一块、是完整句子、字号已减半、气泡没出现」
	if _glyphcheck:
		var floats := _entry.get_node_or_null("Overlay/FloatRoot")
		var bubble := _entry.get_node_or_null("Overlay/Bubble")
		var t := 0.0
		var mains: Array = []
		while t < 30.0 and mains.is_empty():
			await _settle(0.1)
			t += 0.1
			mains.clear()
			if floats != null:
				for c in floats.get_children():
					# 每句是「柔晕(glyph_halo) + 主字」两个 Label，只数主字
					if c is Label and not (c as Label).has_meta("glyph_halo"):
						mains.append(c)
		await _settle(0.20)
		Engine.time_scale = 0.0
		var parts: Array[String] = []
		for c in mains:
			var lb := c as Label
			parts.append(lb.text)
			print("[nurse] thought '%s' font=%d pos=%s scale=%s size=%s" % [
					lb.text, lb.get_theme_font_size("font_size"),
					lb.position, lb.scale, lb.size])
		var idle := bubble == null or bool(bubble.call("is_idle"))
		print("[nurse] thought lang=%s blocks=%d parts=%s bubble_idle=%s" % [
				_lang, parts.size(), parts, idle])
		await _capture("n2g_why_%s" % _lang)
		Engine.time_scale = 1.0
		var ok := parts.size() == 1 and idle
		if ok:
			ok = not parts[0].is_empty()
		_restore_save_backup()
		get_tree().quit(0 if ok else 1)
		return

	# 空镜：CUTSCENE_LEAD_IN 还没走完，此时一句都没浮
	await _settle(0.35)
	await _capture("n1_page")

	var floats := _entry.get_node_or_null("Overlay/FloatRoot")
	var bubble := _entry.get_node_or_null("Overlay/Bubble")

	# 第一句「为什么……」整句一起浮出（不再拆单字），顺带断言气泡没出现
	for i in range(400):
		var shown := false
		for c in floats.get_children():
			if c is Label and not (c as Label).has_meta("glyph_halo") \
					and (c as Label).modulate.a > 0.55:
				shown = true
				break
		if shown:
			break
		await _settle(0.05)
	await _settle(0.25)
	await _capture("n2_why")
	var n2_idle := bubble == null or bool(bubble.call("is_idle"))
	print("[nurse] n2 bubble_idle=", n2_idle)

	# 爸爸其余六句：多句此起彼伏地浮在随机位置，全程无对话框
	var multi := 0
	for i in range(400):
		multi = 0
		for c in floats.get_children():
			if c is Label and not (c as Label).has_meta("glyph_halo") \
					and (c as Label).modulate.a > 0.25:
				multi += 1
		if multi >= 2:
			break
		await _settle(0.05)
	# 等第二句淡入到接近全亮再拍，样张才看得出「念头叠着浮」的完整观感
	await _settle(0.45)
	var n3_idle := bubble == null or bool(bubble.call("is_idle"))
	print("[nurse] n3 concurrent_thoughts=", multi, " bubble_idle=", n3_idle)
	await _capture("n3_dad")

	# 等钱包淡入
	for i in range(800):
		if bool(_entry.get_node("Page/Props/Wallet").get("visible")):
			break
		await _settle(0.05)
	await _settle(0.8)
	await _capture("n4_wallet")

	# 点钱包（合成左键按下/抬起）
	var wallet: Node2D = _entry.get_node("Page/Props/Wallet")
	var wc := wallet.position + Vector2(27.0, 78.0) + Vector2(304.0, 225.0) * 0.5
	_click(wc)
	await _settle(0.9)
	await _capture("n5_card")

	# 按住卡拖到窗口中心
	var card: Node2D = _entry.get_node("Page/Props/Card")
	var cc := card.position + Vector2(41.0, 47.0) + Vector2(211.0, 147.0) * 0.5
	var glass := Vector2(456.0, 327.0) + Vector2(366.0, 212.0) * 0.5
	_press(cc)
	await _settle(0.1)
	_move(cc + Vector2(90.0, -40.0))
	await _settle(0.2)
	_move(glass)
	await _settle(0.5)
	print("[nurse] drag: dragging=%s cardpos=%s" % [
			_entry.get("_dragging"), card.position])
	await _capture("n6_drag")

	# 松手：吸附 → 两个都淡掉；护士那句停着等点
	LevelDirector.set_dialogue_auto_advance(false)
	_release(glass)
	await _settle(1.4)
	await _capture("n7_after")

	for i in range(300):
		var b := _entry.get_node_or_null("Overlay/Bubble")
		if b != null and bool(b.call("is_complete")):
			break
		await _settle(0.05)
	await _capture("n8_line")

	# 放行这句 → 回执升起。注意 set_auto_advance() 只影响「本次会话开始时」
	# 有没有起自动循环；会话中途把它从 false 改 true 不会补起循环，
	# 所以这里必须真的走一次门控的「补全后推进」分支把会话收掉。
	# （用 gate 的 _on_click 而不是合成鼠标事件，避开 120ms 点击冷却。）
	LevelDirector.dialogue_gate().call("_on_click")
	await _settle(3.0)
	await _capture("n9_receipt")

	_restore_save_backup()
	get_tree().quit(0)


# ---------------------------------------------------------------- 合成输入

func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	_entry.call("_unhandled_input", e)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = p
	e.global_position = p
	_entry.call("_unhandled_input", e)


func _move(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	_entry.call("_unhandled_input", m)


func _click(p: Vector2) -> void:
	_press(p)
	await get_tree().process_frame
	_release(p)


# ---------------------------------------------------------------- 记录 / 工具

func _report_geometry() -> void:
	for pair in [["wallet", "Page/Props/Wallet", Rect2(27, 78, 304, 225)],
			["card", "Page/Props/Card", Rect2(41, 47, 211, 147)],
			["receipt", "Page/Props/Receipt", Rect2(44, 61, 531, 262)]]:
		var sp := _entry.get_node(pair[1]) as Sprite2D
		var inner := pair[2] as Rect2
		var pos := sp.position + inner.position * sp.scale
		print("[nurse] %s content at (%.1f,%.1f) size (%.1f,%.1f)" % [
				pair[0], pos.x, pos.y, inner.size.x * sp.scale.x, inner.size.y * sp.scale.y])
	print("[nurse] glass  x=456..822  y=327..539")


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.2)
			return
		await get_tree().create_timer(0.05, false).timeout
	printerr("[nurse] FAIL: 关卡没装进来")
	get_tree().quit(1)


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[nurse] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s_%s.png" % [name, _tag]
	img.save_png(path)
	print("[nurse] shot -> ", path)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
