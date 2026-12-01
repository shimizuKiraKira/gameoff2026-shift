extends Node
## 二周目第二关「病房里的秋天」整关探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng02_stage_probe.tscn -- --tag=cur
##
## 走真实流程（不跳交互），按提示词的八段各拍一张：
##   w1_window    R2.1 黑遮罩里那一格窗（风筝在抖 + 线）
##   w2_break     R2.1 断线：2711 拆成 2713 留底 / 2712 跟着风筝飞走
##   d1_dad       R2.2 两格：左爹右糖糖 + IMG_2714 台词
##   d2_devices   R2.2 左格渐变切换成器材（呼吸机 + 监护仪 + 示数）
##   d3_nurse     R2.4 护士浮现在器材之上 + 镜像圆气泡
##   s1_hand      R2.5 左格风筝/云 + 右格主角的手
##   s2_held      R2.6 点手 → 父亲捧着她手 + 左侧带尾气泡
##   c1_slide     R2.6 手格滑入左格、右格渐变出柜子 + 八音盒 + 糖罐
##   c2_jar       R2.7 糖罐落柜面 + 新对话框（无勾）
##   f1_final     R2.8 新边框：左爸爸扶床 + 右天空（无风筝）
##   f2_nurse     R2.8 IMG_2736 气泡（上下左右颠倒）
##
## 每一步都把「哪一幕在显示 / 气泡贴图 / 黑场 alpha」打进日志，便于回归比对。

var _entry: Node = null
var _tag := "cur"
## --idle：在四处交互待命时多等 7 秒（过闲置招手阈值）再拍，
## 用来回归「闲置不画虚线圈」。默认 0，不改变原有流程时长。
var _idle_wait := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--idle":
			_idle_wait = 7.0
	LevelDirector.set_dialogue_auto_advance(true)
	Engine.time_scale = 1.0
	await LevelDirector.ensure_ready()

	GameGlobal.wipe_save()
	GameGlobal._data["cleared_run_1"] = true
	GameGlobal._data["next_run"] = 2
	GameGlobal.begin_new_dream()
	GameGlobal.save_game()

	LevelDirector.start_game(&"ng_02_fall", 2)
	await _wait_level()
	print("[ng02] entry=", _entry.name, " acts=", _shown_act())

	# ---- R2.1 窗：风筝飞着 / 断线
	# 时间轴（Stage._ready 起）：0.9 起风淡入 → 4.1 断线（飞走 1.5s）→ 5.7 转场压黑
	await _settle(2.4)
	_report("w1_window", "?")
	await _capture("ng02_%s_w1_window" % _tag)
	await _settle(2.2)
	_report("w2_break", "?")
	await _capture("ng02_%s_w2_break" % _tag)

	# ---- R2.2 两格：等机器解锁 + 左格台词念完（这时气泡空了、器材开始浮现）
	var machine := await _until(&"ng02a_machine")
	if machine == null:
		_fail("ng02a_machine 没解锁")
		return
	await _until_bubble_idle()
	await _settle(2.6 + _idle_wait)
	await _capture("ng02_%s_d1_dad" % _tag)
	_report("d1_dad", "ng02a_machine")

	# ---- R2.3 点仪器：示数出现 + 台词（台词是 prop 念的，solved 在台词之后才置真）
	await _click(machine.call("hint_center"))
	await _settle(2.2)
	await _capture("ng02_%s_d2_devices" % _tag)
	_report("d2_devices", "ng02a_machine")
	await _wait_solved(&"ng02a_machine")

	# ---- R2.4/R2.5 护士进格 + 镜像气泡
	var nurse := await _until(&"ng02a_nurse")
	if nurse == null:
		_fail("ng02a_nurse 没解锁")
		return
	await _until_bubble_idle()
	await _settle(1.0 + _idle_wait)
	await _capture("ng02_%s_d3_nurse" % _tag)
	_report("d3_nurse", "ng02a_nurse")

	# ---- 点护士 → prop 台词（宽对话框）→ 黑屏转场到「风筝 / 手」
	await _click(nurse.call("hint_center"))
	await _settle(1.4)
	await _capture("ng02_%s_d4_nurse_line" % _tag)
	await _wait_solved(&"ng02a_nurse")
	await _until_act("Sky")
	await _settle(1.8 + _idle_wait)
	await _capture("ng02_%s_s1_hand" % _tag)
	_report("s1_hand", "ng02a_hand")

	# ---- R2.6 点手 → 换「父亲捧着手」；台词播着的时候拍
	var hand := await _until(&"ng02a_hand")
	if hand == null:
		_fail("ng02a_hand 没解锁")
		return
	await _until_bubble_idle()
	await _click(hand.call("hint_center"))
	await _settle(1.6)
	await _capture("ng02_%s_s2_held" % _tag)
	_report("s2_held", "ng02a_hand")
	await _wait_solved(&"ng02a_hand")

	# ---- R2.6 末：手格滑到左格 + 右格变柜子
	var jar := await _until(&"ng02a_jar")
	if jar == null:
		_fail("ng02a_jar 没解锁（滑动没走完）")
		return
	await _until_bubble_idle()
	await _settle(0.9 + _idle_wait)
	await _capture("ng02_%s_c1_slide" % _tag)
	_report("c1_slide", "ng02a_jar")

	# ---- R2.7 把糖罐拖到柜面（落位后台词播着的时候拍）
	var cab_top: Node2D = _entry.get_node("Acts/Cabinet/CabCell/Targets/CabTop")
	# 手动分 24 步拖：拖到一半先停住拍一张，验证「随拖动逐渐扶正」的
	# 中途角度（`straighten_deg` 的进度是连续的，不是松手才一次性转正）。
	var from: Vector2 = jar.call("hint_center")
	var to: Vector2 = cab_top.global_position
	await _move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, 13):
		_move(from.lerp(to, float(i) / 24.0))
		await get_tree().process_frame
	await _settle(0.2)
	await _capture("ng02_%s_c15_drag_mid" % _tag)
	for i in range(13, 25):
		_move(from.lerp(to, float(i) / 24.0))
		await get_tree().process_frame
	_release(to)
	await get_tree().process_frame
	await _settle(2.0)
	await _capture("ng02_%s_c2_jar" % _tag)
	_report("c2_jar", "ng02a_jar")
	await _wait_solved(&"ng02a_jar")

	# ---- R2.8 关底：新边框 + 爸爸三句 → 护士两句
	await _until_act("Final")
	await _until_bubble_idle()
	await _settle(2.2)
	await _capture("ng02_%s_f1_final" % _tag)
	_report("f1_final", "?")
	# 爸爸三句也用 2736，等贴图没用——等气泡框换成护士的（宽 516）
	await _until_bubble_box_width(500.0)
	await _settle(1.2)
	await _capture("ng02_%s_f2_nurse" % _tag)
	_report("f2_nurse", "?")
	await _settle(16.0)
	await _capture("ng02_%s_f3_out" % _tag)
	_report("f3_out", "?")

	_restore_save_backup()
	print("[ng02] DONE")
	get_tree().quit(0)


# ---------------------------------------------------------------- 等待工具

## 台词气泡空了（不显示 / 全透明）再点下一件 —— 否则那一下会被
## LevelDirector 的对白推进吃掉，交互根本收不到。
func _until_bubble_idle(timeout := 40.0) -> void:
	var t := 0.0
	while t < timeout:
		var b: CanvasItem = _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
		if b == null or not b.visible or b.modulate.a <= 0.02:
			return
		await _settle(0.1)
		t += 0.1


func _until_act(act: String, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		if _shown_act() == act:
			return
		await _settle(0.1)
		t += 0.1
	_fail("没等到幕 %s（现在 %s）" % [act, _shown_act()])


func _until_bubble_tex(suffix: String, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		var b: CanvasItem = _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
		var art: Sprite2D = null
		if b != null:
			art = b.get("_art") as Sprite2D
		if art != null and art.texture != null \
				and art.texture.resource_path.contains(suffix):
			return
		await _settle(0.1)
		t += 0.1
	_fail("没等到气泡贴图 " + suffix)


func _until_bubble_box_width(min_w: float, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		var b: CanvasItem = _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
		if b != null:
			var box: Rect2 = b.get("_box")
			if box.size.x >= min_w:
				return
		await _settle(0.1)
		t += 0.1
	_fail("没等到气泡框宽 >= %s" % min_w)


func _wait_solved(id: StringName, timeout := 30.0) -> void:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("solved")):
			return
		await _settle(0.1)
		t += 0.1
	_fail(String(id) + " 没判完成（点击没吃进去？）")


# ---------------------------------------------------------------- 报告

func _report(label: String, id: StringName) -> void:
	if not is_instance_valid(_entry):
		print("[ng02] %s  act=<已切换，关卡场景已释放>" % label)
		return
	var bubble: CanvasItem = _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
	var black: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect
	var tex := "-"
	var box := Rect2()
	var art: Sprite2D = null
	if bubble != null:
		art = bubble.get("_art") as Sprite2D
		if art != null and art.texture != null:
			tex = art.texture.resource_path.get_file()
		box = bubble.get("_box")
	var it: Node = null
	if id != &"?":
		var acts: Dictionary = LevelDirector.get("_interacts")
		it = acts.get(id)
	print("[ng02] %-10s act=%-8s black_a=%.2f bubble=%s vis=%s box=%s unlocked=%s solved=%s" % [
		label, _shown_act(),
		black.color.a if black != null else -1.0,
		tex,
		"1" if bubble != null and bubble.visible else "0",
		box,
		str(it != null and bool(it.get("unlocked"))) if it != null else "-",
		str(it != null and bool(it.get("solved"))) if it != null else "-"])


func _shown_act() -> String:
	var acts := _entry.get_node_or_null("Acts") as Node2D
	if acts == null:
		return "?"
	for c in acts.get_children():
		if c is CanvasItem and (c as CanvasItem).visible:
			return String(c.name)
	return "none"


# ---------------------------------------------------------------- 流程工具

func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.3)
			return
		await get_tree().create_timer(0.05, false).timeout
	_fail("关卡没装进来")


func _until(id: StringName) -> Node:
	for i in range(900):
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")) and not bool(n.get("solved")):
			return n
		await get_tree().create_timer(0.05, false).timeout
	return null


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


func _drag(from: Vector2, to: Vector2, steps: int) -> void:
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
		print("[ng02] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[ng02] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[ng02] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
