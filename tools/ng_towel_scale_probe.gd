extends Node
## 二周目第一关「毛巾尺寸」对照探针（开发用，非 headless 才出图）。
##   godot --path . --resolution 1280x720 res://tools/ng_towel_scale_probe.tscn -- --tag=before
##
## 走真实流程（**不跳八音盒**）：跳过的话景会走 `_place_acts_for_save()` 的
## `done_box` 分支，进关就把毛巾换成折叠态，第 0 步那张「与背景融为一体的
## 搭沿毛巾」根本拍不到。
##
## 三张图：
##   0_draped   点击前：搭在盆沿的毛巾（BasinArt = IMG_2658 原图自带），即尺寸参照物。
##               Rig 此时是隐藏的，Rig/Cloth 默认那张 IMG_2661 没画出来，
##               所以报告里仍会打出 IMG_2661，不要误以为画面用的是半透明那张。
##   1_folded   点击后：实化成可拖动的折叠毛巾（IMG_2660）
##   2_dragging 按住拖到水盆的半路（确认拖动过程中尺寸不跳）
## 拍图前把气泡藏掉，否则护士那句正好盖在毛巾上。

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

	# ---- 八音盒：拖到柜面 + 点发条四下（照 ng_probe 的真鼠标路径）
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
	print("[towel-scale] box step=", box.get("_step_i"))

	# ---- 毛巾幕
	var it := await _until(&"ng01_towel")
	if it == null:
		_fail("毛巾没解锁")
		return
	await _until_clear()
	await _settle(0.7)
	_hide_bubbles()
	await _capture("towel_scale_%s_0_draped" % _tag)
	_report(it, "draped")

	# 点一下 → 换折叠贴图（实化）
	await _click(it.hint_center())
	await _settle(0.55)
	_hide_bubbles()
	await _capture("towel_scale_%s_1_folded" % _tag)
	_report(it, "folded")
	print("[towel-scale] step after click=", it.get("_step_i"))

	# 按住拖到水盆半路，不松手
	var water: Node2D = _entry.get_node("Acts/Basin/Targets/BasinWater")
	var from: Vector2 = it.hint_center()
	await _drag_press(from, from.lerp(water.global_position, 0.55), 10)
	_hide_bubbles()
	await _capture("towel_scale_%s_2_dragging" % _tag)

	# 松手落位：方块跟着 Rig 到水盆中心，检查顶边会不会顶出画框上沿
	_move(water.global_position)
	await get_tree().process_frame
	_release(water.global_position)
	await _settle(0.45)
	_hide_bubbles()
	await _capture("towel_scale_%s_3_dipped" % _tag)
	_report(it, "dipped")

	_restore_save_backup()
	print("[towel-scale] DONE")
	get_tree().quit(0)


func _report(it: Node, label: String) -> void:
	var cloth := it.get_node("Rig/Cloth") as Sprite2D
	var rig := it.get_node("Rig") as Node2D
	var tex: Texture2D = cloth.texture
	var basin := _entry.get_node_or_null("Acts/Basin/BasinArt") as Sprite2D
	var basin_tex := "(none)"
	if basin != null and basin.texture != null:
		basin_tex = basin.texture.resource_path.get_file()
	print("[towel-scale] ", label,
			" cloth_tex=", tex.resource_path.get_file(),
			" rig_visible=", rig.visible,
			" basin_tex=", basin_tex,
			" size=", tex.get_size(),
			" scale=", cloth.scale,
			" cloth_pos=", cloth.position,
			" rig=", rig.global_position,
			" body_hit=", it.get("body_hit"))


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


## 只按下 + 拖到半路，不松手（截图时手势还活着）
func _drag_press(from: Vector2, to: Vector2, steps: int) -> void:
	_move(from)
	await get_tree().process_frame
	_press(from)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / float(steps)))
		await get_tree().process_frame
	await _settle(0.15)


func _capture(name: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[towel-scale] headless，跳过 ", name)
		return
	var path := "res://docs/shots/%s.png" % name
	img.save_png(path)
	print("[towel-scale] shot -> ", path)


func _fail(msg: String) -> void:
	printerr("[towel-scale] FAIL: " + msg)
	_restore_save_backup()
	get_tree().quit(1)


func _restore_save_backup() -> void:
	GameGlobal.restore_wiped_backup()
