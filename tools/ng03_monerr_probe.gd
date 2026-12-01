extends Node
## 第三轮监护仪「点三次才亮」专用探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03_monerr_probe.tscn -- --tag=cur
##
## 不跑完整三轮：起关卡 → 等解锁 → 直接把交互推到 Phase.MONITOR，
## 这样每次改监护仪那段只要十几秒。
##
## 断言四件事：
##   1. 点一次旋钮 → 黑框出现，且黑块的实心矩形完整包住旋钮点击圆（半径 46）
##   2. 框还在时再点旋钮原位 → 什么都不发生（框不关、图不换）
##   3. 点叉 → 框关掉，回到可点状态
##   4. 第三次点旋钮 → 贴图换成 on（三个点）
##
## 关键帧：
##   monerr_1_popup    黑框压住旋钮
##   monerr_2_closed   叉掉之后，旋钮重新露出来
##   monerr_3_lit      第三次点完，监护仪点亮

var _entry: Node = null
var _tag := "cur"
var _fails := 0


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
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1", 30.0)
	if rescue == null:
		_fail("ng03v2_rescue_1 没解锁")
		print("[monerr] DONE fails=", _fails)
		get_tree().quit(1)
		return
	await _run(rescue)
	print("[monerr] DONE fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _run(r1: Node) -> void:
	# 直接跳到最后一件：第三轮 + 监护仪弹窗
	r1.call("begin_round", 3)
	await _settle(0.3)
	var cart_popup: Node2D = r1.get_node("PopupCart")
	if cart_popup != null:
		cart_popup.visible = false
	r1.set("_phase", 6)              # Phase.MONITOR
	r1.call("_show_popup", 5)        # PopupMonitor
	await _settle(0.7)
	var knob: Node2D = r1.get_node("PopupMonitor/Knob")
	var err: Node2D = r1.get_node("MonitorError")
	var cross: Node2D = r1.get_node("MonitorError/Cross")
	var screen: Sprite2D = r1.get_node("PopupMonitor/Screen")
	var tex_off := screen.texture

	# ① 第一次点旋钮：应弹框
	print("[monerr] pre-click1 clicks=", r1.get("_mon_clicks"),
			" done=", r1.get("_mon_done"), " phase=", r1.get("_phase"),
			" knob=", knob.global_position,
			" hit=", r1.call("_hit_test", knob.global_position),
			" live=", r1.call("is_live"))
	await _mon_click(r1, knob.global_position)
	await _settle(0.5)
	print("[monerr] click1 err_visible=", err.visible, " err_pos=", err.global_position)
	if not err.visible:
		_fail("第一次点旋钮没有弹框")
	if screen.texture != tex_off:
		_fail("第一次点旋钮就换图了（应该只是被拒）")
	_report_cover(err, knob)
	await _capture("monerr_%s_1_popup" % _tag)

	# ② 框还在时再点旋钮原位：必须无效
	var ph: int = int(r1.get("_phase"))
	await _mon_click(r1, knob.global_position)
	await _settle(0.35)
	print("[monerr] click-through: err_visible=", err.visible, " phase=", ph)
	if not err.visible:
		_fail("黑框开着时点旋钮把框关掉了")
	if screen.texture != tex_off:
		_fail("黑框开着时点旋钮把图换了")

	# ③ 点叉：框关掉
	await _mon_click(r1, cross.global_position)
	await _settle(0.4)
	print("[monerr] after cross err_visible=", err.visible)
	if err.visible:
		_fail("点叉之后黑框还看得见")
	await _capture("monerr_%s_2_closed" % _tag)

	# ④ 第二次点：又弹一次，再叉掉
	await _mon_click(r1, knob.global_position)
	await _settle(0.45)
	print("[monerr] click2 err_visible=", err.visible)
	if not err.visible:
		_fail("第二次点旋钮没有弹框")
	if screen.texture != tex_off:
		_fail("第二次点旋钮就换图了（应该还是被拒）")
	await _mon_click(r1, cross.global_position)
	await _settle(0.4)

	# ⑤ 第三次点：点亮
	await _mon_click(r1, knob.global_position)
	await _settle(0.6)
	print("[monerr] click3 tex=", screen.texture.resource_path,
			" err_visible=", err.visible, " phase=", int(r1.get("_phase")))
	if screen.texture == tex_off:
		_fail("第三次点旋钮没有点亮")
	if err.visible:
		_fail("点亮之后黑框还留着")
	await _capture("monerr_%s_3_lit" % _tag)


## 量一下黑块实心区到底有没有把旋钮点击圆整个盖住。
## 素材 IMG_2779 是 322×191，但透明留白占了四周 —— 只用不透明包围盒算。
func _report_cover(err: Node2D, knob: Node2D) -> void:
	var frame := err.get_node_or_null("Frame") as Sprite2D
	if frame == null or frame.texture == null:
		_fail("MonitorError 缺 Frame")
		return
	var img := frame.texture.get_image()
	if img == null:
		_fail("拿不到黑框贴图")
		return
	var used := img.get_used_rect()
	var size := frame.texture.get_size()
	# 贴图中心 = 节点原点；used 是像素坐标，换成以中心为原点的世界偏移
	var tl := err.global_position + (Vector2(used.position) - size * 0.5) * frame.scale
	var br := tl + Vector2(used.size) * frame.scale
	var c := knob.global_position
	var r := 46.0
	var covered: bool = tl.x <= c.x - r and br.x >= c.x + r \
			and tl.y <= c.y - r and br.y >= c.y + r
	print("[monerr] 黑块实心 %s..%s （%.0f×%.0f），旋钮圆心 %s r=%.0f → 覆盖 %s"
			% [tl, br, br.x - tl.x, br.y - tl.y, c, r, "OK" if covered else "失败"])
	print("[monerr]   余量 左 %.1f 右 %.1f 上 %.1f 下 %.1f"
			% [c.x - r - tl.x, br.x - (c.x + r), c.y - r - tl.y, br.y - (c.y + r)])
	if not covered:
		_fail("黑块没有完全盖住旋钮点击圆")


func _fail(msg: String) -> void:
	_fails += 1
	print("[monerr] FAIL: ", msg)


# ---------------------------------------------------------------- 工具

func _wait_level(timeout := 40.0) -> void:
	var t := 0.0
	while t < timeout:
		_entry = LevelDirector.get("_level")
		if _entry != null:
			return
		await _settle(0.1)
		t += 0.1


func _until_unlocked(id: StringName, timeout := 30.0) -> Node:
	var t := 0.0
	while t < timeout:
		var acts: Dictionary = LevelDirector.get("_interacts")
		var n := acts.get(id) as Node
		if n != null and bool(n.get("unlocked")):
			return n
		await _settle(0.1)
		t += 0.1
	return null


func _settle(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "res://docs/shots/%s.png" % name
	img.save_png(ProjectSettings.globalize_path(path))
	print("[monerr] shot -> ", path)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)


func _press(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)


func _release(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)


## 探针把交互硬跳到第三轮，Stage 却还在按第一轮的时钟走，
## 一到 13.14s 就调 lock_input() 把交互锁死 —— 那一轮之后所有点击都不生效。
## 所以每次点之前先把锁复位（只影响探针，不动正式逻辑）。
func _mon_click(r1: Node, p: Vector2) -> void:
	r1.set("_locked", false)
	await _click(p)


func _click(p: Vector2) -> void:
	_move(p)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame
