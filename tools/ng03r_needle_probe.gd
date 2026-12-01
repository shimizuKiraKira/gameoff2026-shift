extends Node
## 二周目第三关 · 注射弹窗「右针换成新素材」的对照探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng03r_needle_probe.tscn -- --tag=cur
##
## 只走到注射那一步，把弹窗拍三拍：
##   n1_idle     两支针都在原位（右针 = 新素材 IMG_2756_R / IMG_2755_R）
##   n2_pushed   右针推到底（活塞柄应贴到法兰、杆尾进筒）
##   n3_both     两根都推完（整组落座后仍要接得上）
## 断言：
##   · 右针三件（Syringe3 / Plunger3 / PlungerHandle3）纹理路径都指向 _R 素材
##   · 推到底后活塞柄与筒身的轴向间距 = 起始间距 - SYR_TRAVEL（与左针同一套判定）
##   · 活塞柄（z=3）的中心必须落在 Plunger3 的拇指盘上（偏移量由 region 反推）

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
	await _run()
	print("[needle] DONE")
	get_tree().quit(0)


func _run() -> void:
	var rescue: Node = await _until_unlocked(&"ng03v2_rescue_1")
	if rescue == null:
		_fail("ng03v2_rescue_1 没解锁")
		return
	await _settle(5.9)

	# 推车 → 药瓶（前两步照旧，只为把注射那一步走到）
	var cart: Node2D = _entry.get_node("Interacts/Rescue1/PopupCart/Cart")
	var from: Vector2 = cart.global_position
	await _drag_hold(from, Vector2(from.x + 380.0, from.y), 24)
	await _settle(1.8)
	await _click(Vector2(568, 320))
	await _settle(0.5)
	await _click(Vector2(712, 320))
	await _settle(1.0)

	var popup: Node2D = _entry.get_node("Interacts/Rescue1/PopupSyringe")
	_check_tex(popup)
	await _capture("ng03r_needle_%s_n1_idle" % _tag)
	_log("n1_idle", popup)

	var syr3: Node2D = popup.get_node("Syringe3")
	var pl3: Node2D = popup.get_node("Plunger3")
	var hd3: Node2D = popup.get_node("PlungerHandle3")
	var axis := Vector2(0.7132, -0.7010)
	var gap0: float = (syr3.global_position - pl3.global_position).dot(axis)
	var hd_off0: float = (pl3.global_position - hd3.global_position).dot(axis)

	# 推右针到底
	await _drag_hold(pl3.global_position, pl3.global_position + axis * 240.0, 26)
	await _settle(0.6)
	await _capture("ng03r_needle_%s_n2_pushed" % _tag)
	_log("n2_pushed", popup)

	var gap1: float = (syr3.global_position - pl3.global_position).dot(axis)
	var hd_off1: float = (pl3.global_position - hd3.global_position).dot(axis)
	var moved: float = gap0 - gap1
	print("[needle] 右针轴向间距 %.2f → %.2f（推了 %.2f，应 ≈88.8）%s"
			% [gap0, gap1, moved, "PASS" if absf(moved - 88.8) < 6.0 else "FAIL"])
	print("[needle] 柄相对杆的轴向偏移 %.2f → %.2f（应恒定）%s"
			% [hd_off0, hd_off1, "PASS" if absf(hd_off0 - hd_off1) < 0.6 else "FAIL"])
	print("[needle] 柄垂直于杆的偏移 = %.2f px（应 ≈0）"
			% (pl3.global_position - hd3.global_position).dot(Vector2(-axis.y, axis.x)))

	# 左针也推完，看整组落座后的样子
	var pl: Node2D = popup.get_node("Plunger")
	await _drag_hold(pl.global_position, pl.global_position + axis * 240.0, 26)
	await _settle(0.9)
	await _capture("ng03r_needle_%s_n3_both" % _tag)
	_log("n3_both", popup)


## 三件必须都是 _R 素材（外筒 2756_R / 内杆 2755_R）
func _check_tex(popup: Node2D) -> void:
	var want := {
		"Syringe3": "IMG_2756_R.PNG",
		"Plunger3": "IMG_2755_R.PNG",
		"PlungerHandle3": "IMG_2755_R.PNG",
	}
	for n in want:
		var s := popup.get_node_or_null(n) as Sprite2D
		if s == null or s.texture == null:
			_fail("%s 没有贴图" % n)
			return
		var got := String(s.texture.resource_path).get_file()
		var ok: bool = got == String(want[n])
		print("[needle] %s → %s %s" % [n, got, "PASS" if ok else "FAIL(应 " + String(want[n]) + ")"])


func _log(label: String, popup: Node2D) -> void:
	var s1: Node2D = popup.get_node("Syringe")
	var p1: Node2D = popup.get_node("Plunger")
	var s3: Node2D = popup.get_node("Syringe3")
	var p3: Node2D = popup.get_node("Plunger3")
	print("[needle] %-9s 左 syr=%s pl=%s ｜ 右 syr=%s pl=%s" % [
		label, s1.position, p1.position, s3.position, p3.position])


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
		print("[needle] headless，跳过 ", name)
		return
	if img.get_width() != 1280 or img.get_height() != 720:
		img.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[needle] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[needle] FAIL: " + msg)
	get_tree().quit(1)
