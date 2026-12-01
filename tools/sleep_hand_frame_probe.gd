extends Node
## 回归：3.2 妈妈的手不得越过右格上沿的墨线 —— 四周边框必须始终在最上。
##
## 背景：RightHand（345×347，摆在 y=10）的顶部本来就画到右格上沿的墨线之外，
## 3.3 手往上撤的 24px 更会越到格外的黑纸上。相框（FrameSplit/FrameTall）
## 在格线以外是**不透明**的深棕纸边（手的整段 x 860–1205 至少盖到 y18），
## 所以只要相框 z 高于手（14），越界部分就被纸边盖住。
## 2026-12-01 修复：相框 z 8 → 15（见 level_memory_08_sleep_v2.tscn 与
## sleep_panel_stage.gd 顶部注释）。
##
## 用法（必须非 headless，出图）：
##   godot --path . --resolution 1280x720 res://tools/sleep_hand_frame_probe.tscn -- --z=15
##   --z=8  摆回旧层级（改前对照）；--z=15 是修好后的层级（默认）。
## 各拍一张 PNG 到 docs/shots/，并在越界区两个断言点上验像素：
## 改前 = 手的肤色（穿模可见），改后 = 纸边深棕。

const OUT := "res://docs/shots/"
## 断言点：手稿与纸边在这里都不透明，两种层级的像素颜色应当截然不同
const PROBE_POINTS := [Vector2i(1000, 12), Vector2i(1080, 15)]
## 纸边深棕（s3b_frame_split 纸边的不透明色）
const PAPER_RGB := Vector3(93, 73, 63)


func _ready() -> void:
	var z := 15
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--z="):
			z = int(a.substr(4))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	await get_tree().process_frame
	GameGlobal.wipe_save()
	GameGlobal.begin_new_dream()
	await LevelDirector.start_game(&"memory_08")
	# 3.1：等灯亮到 LAMP_DIM、提示语上来之后点灯（与 sleep_probe 同一拍）
	await _wait(4.2)
	await _click(Vector2(238, 186))
	# 等毛巾解锁 = 3.2 两格亮起、妈妈的手已经在画面上
	await _wait_live(&"mem08b_towel")
	# 毛巾解锁有 1.3s 淡入，等它实了再拍
	await _wait(1.4)
	# 按参数摆层级：8 = 改前（穿模可见），15 = 改后（纸边盖住）
	for node_name in ["FrameSplit", "FrameTall"]:
		var sp := get_tree().root.find_child("Stage", true, false) \
				.get_node_or_null(NodePath(node_name)) as Sprite2D
		if sp != null:
			sp.z_index = z
	print("probe: frame z -> ", z)
	RenderingServer.force_draw(true, 1.0 / 60.0)
	var img := get_viewport().get_texture().get_image()
	var tag := "handframe_z%d" % z
	if img != null:
		img.save_png(OUT + tag + ".png")
	var fails := 0
	for p in PROBE_POINTS:
		var c := img.get_pixel(p.x, p.y)
		var ok := absf(c.r * 255.0 - PAPER_RGB.x) < 24.0 \
				and absf(c.g * 255.0 - PAPER_RGB.y) < 24.0 \
				and absf(c.b * 255.0 - PAPER_RGB.z) < 24.0
		if not ok:
			fails += 1
		print("probe: point %s -> (%d,%d,%d) %s" % [p,
				roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0),
				"OK 纸边" if ok else "FAIL 手露在纸边外"])
	var want_fail := z <= 8   # 改前层级本来就应当 FAIL（对照用）
	if want_fail:
		print("probe: z=%d（改前对照）断言失败 %d/2 属预期" % [z, fails])
		print("probe: PASS" if fails > 0 else "probe: WARN 旧层级竟然没露手，对照无效")
	else:
		print("probe: PASS" if fails == 0 else "probe: FAILED %d/2" % fails)
	await get_tree().create_timer(0.3, false).timeout
	get_tree().quit()


func _wait_live(id: StringName, timeout: float = 12.0) -> void:
	var t := 0.0
	while t < timeout:
		var b := _beat(id)
		if b != null and b.is_live():
			return
		await get_tree().create_timer(0.05, false).timeout
		t += 0.05
	print("probe: 等不到 ", id, " 解锁")


func _beat(id: StringName) -> SleepBeat:
	for n in get_tree().root.find_children("*", "Node2D", true, false):
		var b := n as SleepBeat
		if b != null and b.data != null and b.data.interact_id == id:
			return b
	return null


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


func _click(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	mv.relative = Vector2(2, 2)
	_send(mv)
	await get_tree().process_frame
	_press(p)
	await get_tree().process_frame
	_release(p)
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout
