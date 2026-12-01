extends Node
## 二周目第一关「擦胳膊」阶段探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng_wipe_probe.tscn -- --tag=before
##
## 走真实流程（不跳八音盒）。出三组图：
##   a_rest   第 3 步静置：毛巾回位 + 擦拭指示箭头
##   b_afterN 每擦完一次松手之后：毛巾自动回到哪
##   c_t*     擦满三次之后的转场逐帧：抬手素材 / 半透明交叉淡化 / 残留
## 每次出图都把气泡关掉，免得台词盖住箭头；节点可见性同步打在日志里。

const LEVEL_KEY := &"ng_01_hands"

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

	LevelDirector.start_game(LEVEL_KEY, 2)
	await _wait_level()

	# ---- 八音盒（真鼠标路径，跳关会让景提前把毛巾换成折叠态）
	var box := await _until(&"ng01_musicbox")
	if box == null:
		_fail("八音盒没解锁")
		return
	var slot: Node2D = _entry.get_node("Acts/Cabinet/Targets/CabinetSlot")
	var key: Node2D = box.get_node("Rig/Key/Hit")
	await _drag(box.hint_center(), slot.global_position, 22)
	await _settle(0.5)
	for i in range(4):
		await _click(key.global_position)
		await _settle(0.45)

	# ---- 毛巾：点击 → 蘸水 → 上手臂
	var it := await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没解锁")
		return
	await _until_clear()
	await _settle(0.6)
	await _click(it.hint_center())
	await _settle(0.4)
	var water: Node2D = _entry.get_node("Acts/Basin/Targets/BasinWater")
	var arm: Node2D = _entry.get_node("Acts/Basin/Targets/Forearm")
	await _drag(it.hint_center(), water.global_position, 18)
	await _settle(0.4)
	await _drag(it.hint_center(), arm.global_position, 16)
	await _settle(0.5)
	print("[wipe] step before wipe=", it.get("_step_i"),
			" step_home=", it.get("_step_home"),
			" body=", (it.get_node("Rig") as Node2D).position)

	# ---- 静置：箭头的位置
	_hide_bubbles()
	await _capture("wipe_%s_a_rest" % _tag)
	_report("rest", it)

	# ---- 三次擦拭：每擦完一次拍回位
	for i in range(3):
		await _drag(arm.global_position, arm.global_position + Vector2(170, 20), 12)
		await _settle(0.45)
		_hide_bubbles()
		await _capture("wipe_%s_b_after%d" % [_tag, i + 1])
		_report("after%d" % (i + 1), it)

	# ---- 转场逐帧（第三次擦完开始计时）
	var marks := [0.0, 0.35, 0.9, 1.6, 2.4, 3.4, 4.6, 6.0]
	var last := 0.0
	for m in marks:
		await _settle(m - last)
		last = m
		_hide_bubbles()
		await _capture("wipe_%s_c_t%s" % [_tag, str(m).replace(".", "p")])
		_report("t%s" % m, it)

	_restore_save_backup()
	print("[wipe] DONE")
	get_tree().quit(0)


func _report(label: String, it: Node) -> void:
	var rig := it.get_node_or_null("Rig") as Node2D
	var cloth := it.get_node_or_null("Rig/Cloth") as Sprite2D
	var basin_art := _entry.get_node_or_null("Acts/Basin/BasinArt") as CanvasItem
	var ripple := _entry.get_node_or_null("Acts/Basin/Ripple") as CanvasItem
	# Raised（2675+2674 抬手幕）第七轮已整段删除。这里仍查一次：
	# 改前报告应是 1/a…，改后必须是 "-"（节点不存在），当作删除断言用。
	var raised := _entry.get_node_or_null("Acts/Basin/Raised") as CanvasItem
	var banner := _entry.get_node_or_null("Acts/Basin/Banner") as CanvasItem
	var oxi := _entry.get_node_or_null("Acts/Arm/Interacts/Oximeter") as CanvasItem
	var bubble := _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
	var black := _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect
	print("[wipe] ", label,
			" step=", it.get("_step_i"),
			" home=", it.get("_step_home"),
			" rig=", rig.position if rig != null else Vector2.ZERO,
			" cloth_tex=", cloth.texture.resource_path.get_file() if cloth != null and cloth.texture != null else "?",
			" | basin=", _vis(basin_art),
			" ripple=", _vis(ripple),
			" raised=", _vis(raised),
			" banner=", _vis(banner),
			" towel=", _vis(it as CanvasItem),
			" oxi=", _vis(oxi),
			" bubble=", _vis(bubble),
			" black_a=", snappedf(black.color.a, 0.01) if black != null else -1.0,
			" acts=", _shown_act())


func _vis(n: CanvasItem) -> String:
	if n == null:
		return "-"
	return "%s/a%.2f" % ["1" if n.visible else "0", n.modulate.a]


func _shown_act() -> String:
	var acts := _entry.get_node_or_null("Acts") as Node2D
	if acts == null:
		return "?"
	for c in acts.get_children():
		if c is CanvasItem and (c as CanvasItem).visible:
			return c.name
	return "none"


func _hide_bubbles() -> void:
	var b: CanvasItem = _entry.get_node_or_null("Overlay/Bubble") as CanvasItem
	if b != null:
		if b.has_method("clear_now"):
			b.call("clear_now")
		b.visible = false
	var stack: CanvasItem = _entry.get_node_or_null("Overlay/Bubbles") as CanvasItem
	if stack != null:
		stack.visible = false


func _until_clear() -> void:
	var blk: ColorRect = _entry.get_node_or_null("BlackoutLayer/Black") as ColorRect
	for i in range(400):
		if blk != null and blk.color.a < 0.02:
			return
		await get_tree().create_timer(0.05, false).timeout


func _wait_level() -> void:
	for i in range(300):
		_entry = LevelDirector.get("_current_entry")
		if _entry != null:
			await _settle(0.4)
			return
		await get_tree().create_timer(0.05, false).timeout
	_fail("关卡没装进来")


func _until(id: StringName) -> Node:
	for i in range(600):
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
		print("[wipe] headless，跳过 ", name)
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[wipe] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[wipe] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
